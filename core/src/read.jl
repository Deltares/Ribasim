const conservative_nodetypes = OrderedSet{NodeType.T}(
    [
        NodeType.Pump,
        NodeType.Outlet,
        NodeType.TabulatedRatingCurve,
        NodeType.LinearResistance,
        NodeType.ManningResistance,
    ]
)

function initialize_allocation!(
        p_independent::ParametersIndependent,
        config::Config,
    )::Nothing
    (; graph, allocation, pump, outlet) = p_independent
    (; subnetwork_ids, allocation_models) = allocation
    allocation.flow_linearization[] = FlowLinearization(; p_independent.state_ranges)
    subnetwork_ids_ = sort(collect(keys(graph[].node_ids)))

    # If no subnetworks are defined, there is no allocation to initialize
    if isempty(subnetwork_ids_)
        allocation.networks[] = AllocationNetworks(p_independent)
        return nothing
    end

    # Detect connections between the primary network and secondary networks:
    # (upstream_id: pump or outlet in the primary network, node_id: node in the secondary network, generally a basin)
    collect_primary_network_connections!(allocation, graph, pump, outlet)

    non_positive_subnetwork_id(graph) && error("Allocation network initialization failed.")

    for subnetwork_id in subnetwork_ids_
        push!(subnetwork_ids, subnetwork_id)
    end

    # Make sure the primary network is initialized last if it exists
    for subnetwork_id in circshift(subnetwork_ids_, -1)
        push!(
            allocation_models,
            AllocationModel(subnetwork_id, p_independent),
        )
    end
    allocation_models .= reverse!(allocation_models)
    allocation.networks[] = AllocationNetworks(p_independent)
    return nothing
end

function set_external_flow_demand_nodes!(
        node::AbstractParameterNode,
        graph::MetaGraph,
    )::Nothing
    for id in node.node_id
        flow_demand_id = get_external_demand_id(graph, id)
        !isnothing(flow_demand_id) && (node.flow_demand_id[id.idx] = flow_demand_id)
    end
    return
end

# Get a number parameter value
function get_parameter_value(
        data_group,
        parameter,
        T::Type{<:Number},
        default,
        node_id::NodeID;
        from_static = true,
        parameter_name = nothing,
        kwargs...,
    )::Tuple{Union{Missing, T}, Bool}
    val = coalesce(parameter[last(data_group)], default)
    # Number parameters cannot vary over time, so all rows in a Time table must agree
    if !from_static && any(i -> !isequal(coalesce(parameter[i], default), val), data_group)
        @error "$node_id has multiple different values over time for '$parameter_name', which does not support time-varying values."
        return val, false
    end
    return val, true
end

# Get a NodeID parameter value
function get_parameter_value(
        data_group,
        parameter,
        ::Type{NodeID},
        args...;
        node_ids_all,
        kwargs...,
    )
    @assert !isnothing(node_ids_all) "Setting a NodeID parameter requires passing node_ids_all to parse_parameter!."
    return NodeID(parameter[last(data_group)], node_ids_all), true
end

# Map interpolation type -> constructor
make_itp(::Type{<:ConstantInterpolation}, u, t; extrapolation, kwargs...) =
    ConstantInterpolation(u, t; cache_parameters = true, extrapolation)
make_itp(
    ::Type{ScalarTimeInterpolation},
    u,
    t;
    extrapolation,
    interpolation_type = InterpolationType.block,
    block_transition_period = 0.0,
    kwargs...,
) = time_interpolation(u, t, interpolation_type, block_transition_period, extrapolation)

# Get interpolation parameter value
function get_parameter_value(
        data_group,
        parameter,
        ::Type{T},
        default,
        node_id::NodeID;
        from_static::Bool = true,
        take_first_columns::Tuple = (),
        time_column = nothing,
        config::Union{Nothing, Config} = nothing,
        cyclic_time::Bool = false,
        interpolation_type::InterpolationType.T = InterpolationType.block,
        kwargs...,
    )::Tuple{T, Bool} where {T <: AbstractInterpolation}
    u, t = if from_static
        val = coalesce(parameter[last(data_group)], default)
        [val, val], [0.0, prevfloat(Inf)]
    else
        if !isempty(take_first_columns)
            group = first(
                IterTools.groupby(i -> map(column -> column[i], take_first_columns), data_group),
            )
            data_group = first(group):last(group)
        end
        @assert !isnothing(time_column)
        parameter_values = map(i -> coalesce(parameter[i], default), data_group)
        times = map(i -> seconds_since(time_column[i], config.starttime), data_group)
        parameter_values, times
    end
    valid = valid_time_interpolation(t, u, node_id, cyclic_time)
    if !from_static
        log_timeseries_backfilled(t, config.starttime, node_id, cyclic_time)
    end
    itp = make_itp(
        T,
        u,
        t;
        extrapolation = cyclic_time ? Periodic : ConstantExtrapolation,
        interpolation_type,
        config.interpolation.block_transition_period,
    )
    return itp, valid
end

"""Collect groups of a StructVector by node_id. Returns nothing if the input is empty."""
function pregroup_by_node_id(sv::Union{StructVector, Nothing})
    (isnothing(sv) || isempty(sv)) && return nothing
    return collect(IterTools.groupby(row -> row.node_id, sv))
end

"""Create a lookup from node_id to grouped StructVector rows."""
function group_lookup_by_node_id(sv::Union{StructVector, Nothing})
    groups = pregroup_by_node_id(sv)
    lookup = OrderedDict{Int32, StructVector}()
    isnothing(groups) && return lookup
    for group in groups
        lookup[first(group).node_id] = StructVector(group)
    end
    return lookup
end

"""Create a lookup from compound_variable_id to grouped StructVector rows."""
function group_lookup_by_compound_variable_id(sv::StructVector)
    lookup = OrderedDict{Int32, StructVector}()
    isempty(sv) && return lookup
    for group in IterTools.groupby(row -> row.compound_variable_id, sv)
        lookup[first(group).compound_variable_id] = StructVector(group)
    end
    return lookup
end

"""Collect StructVector groups by compound_variable_id while preserving input order."""
function pregroup_by_compound_variable_id(sv::StructVector)
    isempty(sv) && return StructVector[]
    return StructVector.(IterTools.groupby(row -> row.compound_variable_id, sv))
end

"The value of a `Val`, which is a compile time constant"
val_value(::Val{V}) where {V} = V

"The schema type of the static table, or else of the time table, or else `nothing`."
table_type(::StructVector{T}, _) where {T} = T
table_type(::Nothing, ::StructVector{T}) where {T} = T
table_type(::Nothing, ::Nothing) = nothing

"""
Parse a single variable for a certain node type. The name of the variable is passed as a
`Val`, e.g. `Val(:flow_rate)`, so the column and field are known at compile time.

Keyword arguments:
- static: The static StructVector if it exists for the node type
- time: The time StructVector if it exists for the node type
- default: The default value inserted where the parameter is missing. Defaults to the
   default of the column in the schema of the static or time table, see `@schema`.
- is_complete: If true, the function errors if the parameter data is in neither static nor time
- is_controllable: Whether the parameter value can be updated by DiscreteControl
- node_id: The node IDs associated with the node. Defaults to node.node_id
- cyclic_times: A boolean per node whether the timeseries should be extrapolated periodically. Defaults to all false
- interpolation_types: The `InterpolationType` per node, for a parameter of type `ScalarTimeInterpolation`
- field_name: The `Val` of the name of the field of node if it differs from the parameter name in the input.
- take_first: The `Val` of a tuple of column names. If a certain parameter has to be duplicated because of the
   long input table format even though it cannot depend on other parameters that cause the need for repeating, list them here.
- node_ids_all: A vector of all node IDs in the model, need to convert Int32 node IDs to NodeID
"""
function parse_parameter!(
        node::Union{<:AbstractParameterNode, BasinForcing},
        config::Config,
        ::Val{parameter_name};
        static::Union{StructVector, Nothing} = nothing,
        time::Union{StructVector, Nothing} = nothing,
        default = schema_default(table_type(static, time), Val(parameter_name)),
        is_complete::Bool = true,
        is_controllable::Bool = true,
        node_id = node.node_id,
        cyclic_times = zeros(Bool, length(node)),
        interpolation_types::Vector{InterpolationType.T} = InterpolationType.T[],
        field_name::Val = Val(parameter_name),
        take_first::Val = Val(()),
        node_ids_all::Union{Vector{NodeID}, Nothing} = nothing,
        is_optional::Bool = false,
    )::Bool where {parameter_name}
    # The names are type parameters, so the field and column lookups are type-stable
    # Pass only the columns that are used, so the loop over the nodes below is compiled
    # for few combinations of types, instead of for each table type
    static_columns = if isnothing(static) || isempty(static)
        nothing
    else
        (static.node_id, getproperty(static, parameter_name))
    end
    time_columns = if isnothing(time) || isempty(time)
        nothing
    else
        (
            time.node_id,
            time.time,
            getproperty(time, parameter_name),
            map(name -> getproperty(time, name), val_value(take_first)),
        )
    end
    control_states = if is_controllable && node isa AbstractParameterNode &&
            !isnothing(static) && hasproperty(static, :control_state)
        (static.control_state, node.control_mapping)
    else
        nothing
    end

    return parse_parameter_values!(
        getfield(node, val_value(field_name)),
        node_id,
        cyclic_times,
        interpolation_types,
        static_columns,
        time_columns,
        control_states,
        default,
        config,
        node_ids_all,
        parameter_name,
        val_value(field_name),
        is_complete,
        is_optional,
    )
end

"The ranges of consecutive equal values in a sorted vector."
function group_ranges(values::Vector{Int32})::Vector{UnitRange{Int}}
    ranges = UnitRange{Int}[]
    start = 1
    for i in 2:(length(values) + 1)
        if i > length(values) || values[i] != values[start]
            push!(ranges, start:(i - 1))
            start = i
        end
    end
    return ranges
end

"Parse the values of a parameter per node from the columns of the static and time tables."
function parse_parameter_values!(
        param_vec::AbstractVector{T},
        node_id::Vector{NodeID},
        cyclic_times::Vector{Bool},
        interpolation_types::Vector{InterpolationType.T},
        static_columns::Union{Tuple, Nothing},
        time_columns::Union{Tuple, Nothing},
        control_states::Union{Tuple, Nothing},
        default,
        config::Config,
        node_ids_all::Union{Vector{NodeID}, Nothing},
        parameter_name::Symbol,
        field_name::Symbol,
        is_complete::Bool,
        is_optional::Bool,
    )::Bool where {T}
    has_default = !isnothing(default)
    is_itp = (T <: AbstractInterpolation)

    if has_default
        if is_itp
            itp_default = make_itp(
                T,
                [default, default],
                [0.0, prevfloat(Inf)];
                extrapolation = ConstantExtrapolation,
            )
        else
            @assert default isa T
        end
    end

    has_static = !isnothing(static_columns)
    has_time = !isnothing(time_columns)

    # The rows per node ID, and the index of the next group of rows to use
    if has_static
        static_node_id, static_parameter = static_columns
        static_groups = group_ranges(static_node_id)
    end
    if has_time
        time_node_id, time_column, time_parameter, take_first_columns = time_columns
        time_groups = group_ranges(time_node_id)
    end
    static_group_idx = 1
    time_group_idx = 1

    errors = false

    for (id, cyclic_time) in zip(node_id, cyclic_times)
        # Find out where to get the data from for this node
        in_static =
            has_static && static_group_idx <= length(static_groups) &&
            (static_node_id[first(static_groups[static_group_idx])] == id)
        in_time =
            has_time && time_group_idx <= length(time_groups) &&
            (time_node_id[first(time_groups[time_group_idx])] == id)
        static_group = in_static ? static_groups[static_group_idx] : 1:0
        time_group = in_time ? time_groups[time_group_idx] : 1:0
        use_default = false

        if in_static && in_time
            @error "Data for $id found in both Static and Time tables."
            errors = true
        elseif !in_static && !in_time
            if is_optional
                continue
            elseif is_complete
                @error "Data for $id found in neither Static nor Time table."
                errors = true
            else
                use_default = true
            end
        end

        # Obtain the data
        interpolation_type =
            isempty(interpolation_types) ? InterpolationType.block : interpolation_types[id.idx]
        data_args = (T, default, id)
        data_kwargs = (; config, cyclic_time, interpolation_type, node_ids_all, parameter_name)

        if use_default
            @assert has_default
            param_vec[id.idx] = is_itp ? itp_default : default
        elseif in_static
            # The initial value comes from the last row of the node, which is the row
            # without control_state if present (missing sorts last), otherwise the row of
            # the last control_state, see `valid_control_states`.
            val, valid =
                get_parameter_value(static_group, static_parameter, data_args...; data_kwargs...)
            if !valid
                @error "Invalid static parameter value $parameter_name = $val for $id"
                errors = true
            end
            param_vec[id.idx] = val
            isnothing(control_states) || parse_control_states!(
                control_states...,
                T,
                static_group,
                static_parameter,
                id,
                field_name,
            )
        elseif in_time
            val, valid = get_parameter_value(
                time_group,
                time_parameter,
                data_args...;
                data_kwargs...,
                take_first_columns,
                time_column,
                from_static = false,
            )
            if !valid
                @error "Invalid time parameter value $parameter_name = $val for $id"
                errors = true
            end
            param_vec[id.idx] = val
        end

        # Get next node ID group from the input data
        in_static && (static_group_idx += 1)
        in_time && (time_group_idx += 1)
    end

    return errors
end

"Add the parameter values per control state of a node to its control mapping."
function parse_control_states!(
        control_state::AbstractVector,
        control_mapping::AbstractDict,
        ::Type{T},
        static_group::AbstractVector{Int},
        parameter,
        node_id::NodeID,
        field_name::Symbol,
    ) where {T <: Union{<:Number, <:AbstractInterpolation}}
    for group in
        IterTools.groupby(i -> coalesce(control_state[i], nothing), static_group)
        control_state_group = control_state[first(group)]
        val = parameter[first(group)]
        (ismissing(control_state_group) || ismissing(val)) && continue
        if T <: ConstantInterpolation
            push!(
                control_mapping[(node_id, control_state_group)].itp_update_constant,
                ParameterUpdate(
                    field_name,
                    ConstantInterpolation(
                        [val, val],
                        [0.0, 1.0];
                        cache_parameters = true,
                        extrapolation = ConstantExtrapolation,
                    ),
                ),
            )
        elseif T <: LinearInterpolation
            push!(
                control_mapping[(node_id, control_state_group)].itp_update_linear,
                ParameterUpdate(
                    field_name,
                    LinearInterpolation(
                        [val, val],
                        [0.0, 1.0];
                        cache_parameters = true,
                        extrapolation = ConstantExtrapolation,
                    ),
                ),
            )
        else
            push!(
                control_mapping[(node_id, control_state_group)].scalar_update,
                ParameterUpdate(field_name, val),
            )
        end
    end
    return
end

parse_control_states!(
    ::AbstractVector,
    ::AbstractDict,
    ::Type{Bool},
    ::AbstractVector{Int},
    _,
    ::NodeID,
    ::Symbol,
) = nothing

"""
Add the control states of each node to its control mapping. Returns whether errors were found.

A node with multiple control states that is not controlled by DiscreteControl must have a
static row without control_state, which sets its parameters. Otherwise the initial parameters
come from the last control state.
"""
function initialize_control_mapping!(
        node::AbstractParameterNode,
        static::StructVector,
        config::Config,
        graph::MetaGraph,
    )::Bool
    isempty(static) && return false
    errors = false
    has_alloc_controlled = hasproperty(first(static), :allocation_controlled) && config.experimental.allocation
    node_has_alloc_controlled = hasfield(typeof(node), :allocation_controlled)
    static_groups = IterTools.groupby(row -> row.node_id, static)
    static_group, static_idx = iterate(static_groups)
    for node_id in node.node_id
        in_static = isempty(static) ? false : (first(static_group).node_id == node_id)
        if in_static
            n_control_states = 0
            has_missing_control_state = false
            for control_state_group in
                IterTools.groupby(row -> coalesce(row.control_state, nothing), static_group)
                first_row = first(control_state_group)
                control_state = first_row.control_state
                n_control_states += 1
                has_missing_control_state |= ismissing(control_state)

                # Read allocation_controlled from static data if available
                alloc_controlled = if has_alloc_controlled
                    coalesce(
                        first_row.allocation_controlled,
                        schema_default(eltype(static), Val(:allocation_controlled)),
                    )
                else
                    false
                end

                # Set the node's allocation_controlled flag if any row has it set,
                # so we always start with allocation enabled for all allocation controlled nodes
                if alloc_controlled && node_has_alloc_controlled
                    node.allocation_controlled[node_id.idx] = true
                end

                ismissing(control_state) && continue
                node.control_mapping[(node_id, control_state)] =
                    ControlStateUpdate(; allocation_controlled = alloc_controlled)
            end
            if n_control_states > 1 && !has_missing_control_state &&
                    !is_discrete_controlled(graph, node_id)
                @error "$node_id has multiple control states but is not controlled by DiscreteControl, add a row without control_state to define its parameters."
                errors = true
            end
            if static_idx[1]
                static_group, static_idx = iterate(static_groups, static_idx)
            end
        end
    end
    return errors
end

"Whether the node has a DiscreteControl node that sets its control state."
is_discrete_controlled(graph::MetaGraph, node_id::NodeID)::Bool =
    any(
    id -> id.type == NodeType.DiscreteControl,
    inneighbor_labels_type(graph, node_id, LinkType.control),
)

function set_inoutflow_links!(node::AbstractParameterNode, graph::MetaGraph; inflow = true)
    inflow && map!(node_id -> inflow_link(graph, node_id), node.inflow_link, node.node_id)
    map!(node_id -> outflow_link(graph, node_id), node.outflow_link, node.node_id)
    return nothing
end

function LinearResistance(db, config, graph)
    static = load_structvector(db, config, Schema.LinearResistance.Static)
    node_id = get_node_ids(db, NodeType.LinearResistance)

    linear_resistance = LinearResistance(; node_id)

    errors = initialize_control_mapping!(linear_resistance, static, config, graph)
    set_inoutflow_links!(linear_resistance, graph)
    set_external_flow_demand_nodes!(linear_resistance, graph)
    errors |= parse_parameter!(linear_resistance, config, Val(:resistance); static)
    errors |= parse_parameter!(linear_resistance, config, Val(:max_flow_rate); static)

    errors && error("Errors encountered when parsing LinearResistance data.")

    return linear_resistance
end

function TabulatedRatingCurve(db::DB, config::Config, graph::MetaGraph)
    static = load_structvector(db, config, Schema.TabulatedRatingCurve.Static)
    time = load_structvector(db, config, Schema.TabulatedRatingCurve.Time)
    node_id = get_node_ids(db, NodeType.TabulatedRatingCurve)
    cyclic_times = get_cyclic_time(db, "TabulatedRatingCurve")

    rating_curve = TabulatedRatingCurve(; node_id)

    errors = initialize_control_mapping!(rating_curve, static, config, graph)
    set_inoutflow_links!(rating_curve, graph)
    set_external_flow_demand_nodes!(rating_curve, graph)
    errors |= parse_parameter!(rating_curve, config, Val(:max_downstream_level); static, time)

    interpolation_index = 0

    if !isempty(static)
        static_groups = IterTools.groupby(row -> row.node_id, static)
        static_group, static_idx = iterate(static_groups)
    end
    if !isempty(time)
        time_groups = IterTools.groupby(row -> row.node_id, time)
        time_group, time_idx = iterate(time_groups)
    end

    for (id, cyclic_time) in zip(node_id, cyclic_times)
        in_static = isempty(static) ? false : (first(static_group).node_id == id)
        in_time = isempty(time) ? false : (first(time_group).node_id == id)

        if in_static && in_time
            @error "Data for $id found in both Static and Time tables."
            errors = true
        elseif !in_static && !in_time
            @error "Data for $id found in neither Static nor Time table."
            errors = true
        else
            if in_static
                for qh_group in IterTools.groupby(
                        row -> coalesce(row.control_state, nothing),
                        static_group,
                    )
                    interpolation_index += 1
                    control_state = first(qh_group).control_state
                    qh_table = StructVector(qh_group)
                    interpolation = qh_interpolation(id, qh_table.level, qh_table.flow_rate)
                    if !ismissing(control_state)
                        # let control swap out the static lookup object
                        index_lookup = static_lookup(interpolation_index)
                        rating_curve.control_mapping[(id, control_state)] =
                            ControlStateUpdate(;
                            itp_update_lookup = [
                                ParameterUpdate(
                                    :current_interpolation_index,
                                    index_lookup,
                                ),
                            ],
                        )
                    end
                    push!(rating_curve.interpolations, interpolation)
                end
                push!(
                    rating_curve.current_interpolation_index,
                    static_lookup(interpolation_index),
                )
            end
            if in_time
                lookup_time = Float64[]
                lookup_index = Int[]
                for time_time_group in IterTools.groupby(row -> row.time, time_group)
                    qh_table = StructVector(time_time_group)
                    interpolation = qh_interpolation(id, qh_table.level, qh_table.flow_rate)
                    interpolation_index += 1
                    push!(rating_curve.interpolations, interpolation)
                    push!(lookup_index, interpolation_index)
                    push!(
                        lookup_time,
                        seconds_since(first(qh_table).time, config.starttime),
                    )
                end

                if cyclic_time
                    itp_first = rating_curve.interpolations[first(lookup_index)]
                    itp_last = rating_curve.interpolations[last(lookup_index)]
                    if !((itp_first.t == itp_last.t) && (itp_first.u == itp_last.u))
                        @error "For $id with cyclic_time the first and last rating curves are not equal."
                        errors = true
                    end
                    lookup_index[end] = first(lookup_index)
                end

                push_constant_interpolation!(
                    rating_curve.current_interpolation_index,
                    lookup_index,
                    lookup_time,
                    id;
                    cyclic_time,
                )
            end
        end

        if in_static && static_idx[1]
            static_group, static_idx = iterate(static_groups, static_idx)
        end
        if in_time && time_idx[1]
            time_group, time_idx = iterate(time_groups, time_idx)
        end
    end

    set_control_type!(rating_curve, graph)

    errors && error("Errors occurred when parsing TabulatedRatingCurve data.")

    set_rating_curve_tables!(rating_curve)
    return rating_curve
end

function ManningResistance(
        db::DB,
        config::Config,
        graph::MetaGraph,
        basin::Basin,
        level_boundary::LevelBoundary,
    )
    static = load_structvector(db, config, Schema.ManningResistance.Static)
    node_id = get_node_ids(db, NodeType.ManningResistance)

    manning_resistance = ManningResistance(; node_id)

    errors = initialize_control_mapping!(manning_resistance, static, config, graph)
    set_inoutflow_links!(manning_resistance, graph)
    set_external_flow_demand_nodes!(manning_resistance, graph)
    errors |= parse_parameter!(manning_resistance, config, Val(:length); static)
    errors |= parse_parameter!(manning_resistance, config, Val(:manning_n); static)
    errors |= parse_parameter!(manning_resistance, config, Val(:profile_width); static)
    errors |= parse_parameter!(manning_resistance, config, Val(:profile_slope); static)

    errors |= !valid_manning_profile(
        node_id,
        manning_resistance.profile_width,
        manning_resistance.profile_slope,
        manning_resistance.control_mapping,
    )

    # The Junction nodes between a ManningResistance and its neighbors are removed from the
    # graph already, so the neighbors are a Basin or a LevelBoundary
    for id in node_id
        for (bottom, neighbor_id) in (
                (manning_resistance.upstream_bottom, inflow_id(graph, id)),
                (manning_resistance.downstream_bottom, outflow_id(graph, id)),
            )
            bottom[id.idx] = if neighbor_id.is_basin
                basin_bottom(basin, neighbor_id)
            else
                level_boundary.bottom[neighbor_id.idx]
            end
            if isnan(bottom[id.idx])
                @error "$neighbor_id is connected to $id, so it needs a bottom."
                errors = true
            end
        end
    end

    errors && error("Errors encountered when parsing ManningResistance data.")

    return manning_resistance
end

function LevelBoundary(db::DB, config::Config)
    static = load_structvector(db, config, Schema.LevelBoundary.Static)
    time = load_structvector(db, config, Schema.LevelBoundary.Time)
    concentration_time = load_structvector(db, config, Schema.LevelBoundary.Concentration)
    node_id = get_node_ids(db, NodeType.LevelBoundary)
    cyclic_times = get_cyclic_time(db, "LevelBoundary")

    substances = get_substances(db, config)
    concentration_itp = get_concentration_itp(
        concentration_time,
        node_id,
        substances,
        Substance.LevelBoundary,
        cyclic_times,
        config,
    )

    level_boundary = LevelBoundary(; node_id, concentration_itp)

    errors = parse_parameter!(level_boundary, config, Val(:level); static, time, cyclic_times)
    # Only needed for a connection to a ManningResistance, which checks that it is given
    errors |= parse_parameter!(
        level_boundary,
        config,
        Val(:bottom);
        static,
        time,
        default = NaN,
        is_optional = true,
    )
    errors |= !valid_concentrations(concentration_time, :concentration)

    errors && error("Errors encountered when parsing LevelBoundary data.")

    return level_boundary
end

function FlowBoundary(db::DB, config::Config, graph::MetaGraph)
    static = load_structvector(db, config, Schema.FlowBoundary.Static)
    time = load_structvector(db, config, Schema.FlowBoundary.Time)
    concentration_time = load_structvector(db, config, Schema.FlowBoundary.Concentration)
    node_id = get_node_ids(db, NodeType.FlowBoundary)
    cyclic_times = get_cyclic_time(db, "FlowBoundary")

    substances = get_substances(db, config)
    concentration_itp = get_concentration_itp(
        concentration_time,
        node_id,
        substances,
        Substance.FlowBoundary,
        cyclic_times,
        config,
    )

    # The interpolation type from the config, validated in `validate_config`, applies to
    # nodes that don't specify one
    default_interpolation_type =
        parse_interpolation_type(config.interpolation.flow_boundary)::InterpolationType.T
    interpolation_types, valid =
        get_interpolation_types(time, node_id, default_interpolation_type)
    errors = !valid

    flow_boundary = FlowBoundary(; node_id, concentration_itp)

    set_inoutflow_links!(flow_boundary, graph; inflow = false)
    errors |= parse_parameter!(
        flow_boundary,
        config,
        Val(:flow_rate);
        static,
        time,
        cyclic_times,
        interpolation_types,
    )

    if any(itp -> any(<(0.0), itp.u), flow_boundary.flow_rate)
        @error "Currently negative flow rates for FlowBoundary are not supported."
        errors = true
    end
    errors |= !valid_concentrations(concentration_time, :concentration)

    errors && error("Errors encountered when parsing FlowBoundary data.")

    return flow_boundary
end

function parse_pump_or_outlet_parameters!(
        node::Union{Pump, Outlet},
        config::Config,
        graph,
        static,
        time,
        node_id,
    )::Bool

    errors = initialize_control_mapping!(node, static, config, graph)
    set_control_type!(node, graph)
    set_inoutflow_links!(node, graph)
    set_external_flow_demand_nodes!(node, graph)

    # flow_rate can come from either static or time, and ends up in a different cache.
    # that is why we parse it once from static and store error_static and once from time and store error_time
    # It may be in either of them, so we parse them as optional parameters.
    errors |= parse_parameter!(node, config, Val(:flow_rate); static, is_optional = true)
    errors |= parse_parameter!(
        node,
        config,
        Val(:flow_rate);
        time,
        field_name = Val(:time_dependent_flow_rate),
        is_optional = true,
    )

    # Since flow_rate is parsed separately in the static and time case, we need to check whether
    # it was supplied in either but not in both afterwards (since it is not actually optional)
    static_node_ids = Set(static.node_id)
    time_node_ids = Set(time.node_id)
    for id in node_id
        in_static = id in static_node_ids
        in_time = id in time_node_ids
        if in_static && isnan(node.flow_rate[id.idx])
            @error "flow_rate for $id in the Static table is NaN; please provide a value."
            errors = true
        end
        if in_static && in_time
            @error "flow_rate for $id was supplied in both Static and Time tables."
            errors = true
        elseif !in_static && !in_time
            @error "flow_rate for $id was supplied in neither Static nor Time table."
            errors = true
        end
    end

    errors |= !valid_flow_rates(node_id, node.time_dependent_flow_rate, node.control_mapping)
    errors |= !valid_flow_rates(node_id, node.flow_rate, node.control_mapping)

    errors |= parse_parameter!(node, config, Val(:min_flow_rate); static, time)
    errors |= parse_parameter!(node, config, Val(:max_flow_rate); static, time)
    errors |= parse_parameter!(node, config, Val(:min_upstream_level); static, time)
    errors |= parse_parameter!(node, config, Val(:max_downstream_level); static, time)

    return errors
end

function Pump(db::DB, config::Config, graph::MetaGraph)
    static = load_structvector(db, config, Schema.Pump.Static)
    time = load_structvector(db, config, Schema.Pump.Time)
    node_id = get_node_ids(db, NodeType.Pump)

    pump = Pump(; node_id)
    errors = parse_pump_or_outlet_parameters!(pump, config, graph, static, time, node_id)
    errors && error("Errors encountered when parsing Pump data.")

    return pump
end

function Outlet(db::DB, config::Config, graph::MetaGraph)
    static = load_structvector(db, config, Schema.Outlet.Static)
    time = load_structvector(db, config, Schema.Outlet.Time)
    node_id = get_node_ids(db, NodeType.Outlet)

    outlet = Outlet(; node_id)
    errors = parse_pump_or_outlet_parameters!(outlet, config, graph, static, time, node_id)
    errors && error("Errors encountered when parsing Outlet data.")

    return outlet
end

function Terminal(db::DB)::Terminal
    node_id = get_node_ids(db, NodeType.Terminal)
    return Terminal(node_id)
end

# Constant interpolation that is always 0, used
# e.g. for unspecified standard tracers
const zero_constant_itp = ConstantInterpolation(
    [0.0, 0.0],
    [0.0, 1.0];
    extrapolation = ExtrapolationType.Constant,
)

# Constant interpolation that is always 1, used
# e.g. for boundary flow tracers
const unit_constant_itp = ConstantInterpolation(
    [1.0, 1.0],
    [0.0, 1.0];
    extrapolation = ExtrapolationType.Constant,
)

function ConcentrationData(
        concentration_time,
        loads_time,
        node_id::Vector{NodeID},
        db::DB,
        config::Config,
    )::ConcentrationData
    n_basin = length(node_id)
    cyclic_times = get_cyclic_time(db, "Basin")

    concentration_state_data =
        load_structvector(db, config, Schema.Basin.ConcentrationState)

    substances = get_substances(db, config)
    n_substance = length(substances)

    concentration_state = zeros(n_substance, n_basin)
    concentration_state[Substance.Continuity, :] .= 1.0
    concentration_state[Substance.Initial, :] .= 1.0
    set_concentrations!(concentration_state, concentration_state_data, substances, node_id)
    mass = copy(concentration_state)

    concentration_itp_drainage =
        [initialize_concentration_itp(n_substance, Substance.Drainage) for _ in node_id]
    concentration_itp_precipitation = [
        initialize_concentration_itp(n_substance, Substance.Precipitation) for _ in node_id
    ]
    concentration_itp_surface_runoff = [
        initialize_concentration_itp(n_substance, Substance.SurfaceRunoff) for _ in node_id
    ]
    loads_itp = [
        fill(zero_constant_itp, n_substance) for _ in node_id
    ]

    node_id_lookup = Dict(id.value => id for id in node_id)
    cyclic_time_lookup = Dict(id.value => cyclic_time for (id, cyclic_time) in zip(node_id, cyclic_times))

    for data_id in values(group_lookup_by_node_id(concentration_time))
        id_value = first(data_id).node_id
        id = get(node_id_lookup, id_value, nothing)
        isnothing(id) && continue
        cyclic_time = cyclic_time_lookup[id_value]
        for group in IterTools.groupby(row -> row.substance, data_id)
            first_row = first(group)
            substance_idx = find_index(Symbol(first_row.substance), substances)
            concentration_itp_drainage[id.idx][substance_idx] =
                filtered_constant_interpolation(group, :drainage, cyclic_time, config; node_id = id)
            concentration_itp_precipitation[id.idx][substance_idx] =
                filtered_constant_interpolation(group, :precipitation, cyclic_time, config; node_id = id)
            concentration_itp_surface_runoff[id.idx][substance_idx] =
                filtered_constant_interpolation(group, :surface_runoff, cyclic_time, config; node_id = id)
        end
    end

    for data_id in values(group_lookup_by_node_id(loads_time))
        id_value = first(data_id).node_id
        id = get(node_id_lookup, id_value, nothing)
        isnothing(id) && continue
        cyclic_time = cyclic_time_lookup[id_value]
        for group in IterTools.groupby(row -> row.substance, data_id)
            first_row = first(group)
            substance_idx = find_index(Symbol(first_row.substance), substances)
            loads_itp[id.idx][substance_idx] =
                filtered_constant_interpolation(group, :load, cyclic_time, config; node_id = id)
        end
    end

    errors = !valid_concentrations(concentration_state_data, :concentration)
    errors |= !valid_concentrations(
        concentration_time,
        :drainage,
        :precipitation,
        :surface_runoff,
    )

    concentration_external_data =
        load_structvector(db, config, Schema.Basin.ConcentrationExternal)

    concentration_external = [OrderedDict{String, ScalarConstantInterpolation}() for _ in node_id]
    for data_id in values(group_lookup_by_node_id(concentration_external_data))
        id_value = first(data_id).node_id
        id = get(node_id_lookup, id_value, nothing)
        isnothing(id) && continue
        cyclic_time = cyclic_time_lookup[id_value]
        concentration_external_id = concentration_external[id.idx]
        for group in IterTools.groupby(row -> row.substance, data_id)
            first_row = first(group)
            substance = first_row.substance
            itp = get_scalar_interpolation(
                config.starttime,
                StructVector(group),
                NodeID(:Basin, first_row.node_id, 0),
                :concentration;
                cyclic_time,
                interpolation_type = ConstantInterpolation,
            )
            concentration_external_id["concentration_external.$substance"] = itp
            if any(itp.u .< 0)
                errors = true
                @error "Found negative concentration(s) in `Basin / concentration_external`." node_id =
                    id, substance
            end
        end
    end

    if errors
        error("Errors encountered when parsing Basin concentration data.")
    end

    return ConcentrationData(;
        config.solver.evaporate_mass,
        concentration_state,
        concentration_drainage = ForcingConcentration(concentration_itp_drainage, n_substance),
        concentration_precipitation = ForcingConcentration(concentration_itp_precipitation, n_substance),
        concentration_surface_runoff = ForcingConcentration(concentration_itp_surface_runoff, n_substance),
        loads = ForcingConcentration(loads_itp, n_substance),
        mass,
        concentration_external,
        substances,
    )
end

function Basin(db::DB, config::Config, graph::MetaGraph)::Basin
    static = load_structvector(db, config, Schema.Basin.Static)
    time = load_structvector(db, config, Schema.Basin.Time)
    state = load_structvector(db, config, Schema.Basin.State)
    concentration_time = load_structvector(db, config, Schema.Basin.Concentration)
    loads_time = load_structvector(db, config, Schema.Basin.MassLoad)
    node_id = get_node_ids(db, NodeType.Basin)
    cyclic_times = get_cyclic_time(db, "Basin")
    concentration_data = ConcentrationData(concentration_time, loads_time, node_id, db, config)

    basin = Basin(; node_id, concentration_data)

    parse_forcing!(parameter_name) = parse_parameter!(
        basin.forcing,
        config,
        parameter_name;
        static,
        time,
        node_id,
        default = NaN,
        is_complete = false,
        cyclic_times,
    )

    errors = parse_forcing!(Val(:precipitation))
    errors |= parse_forcing!(Val(:surface_runoff))
    errors |= parse_forcing!(Val(:potential_evaporation))
    errors |= parse_forcing!(Val(:drainage))
    errors |= parse_forcing!(Val(:infiltration))
    errors |= !valid_basin_forcing(node_id, basin.forcing)

    profiles = load_structvector(db, config, Schema.Basin.Profile)

    errors |= !validate_consistent_basin_initialization(profiles)
    errors && error("Errors encountered when parsing Basin data.")

    areas, levels, storage, node_ids = interpolate_basin_profile!(basin, profiles)
    set_basin_profiles!(basin)

    if config.logging.verbosity == Debug
        dir = joinpath(config.dir, config.results_dir)
        output_basin_profiles(levels, areas, storage, node_ids, dir)
    end

    # Inflow and outflow links
    map!(id -> collect(inflow_ids(graph, id)), basin.inflow_ids, node_id)
    map!(id -> collect(outflow_ids(graph, id)), basin.outflow_ids, node_id)

    # Ensure the initial data is loaded at t0 for BMI
    update_basin!(basin, 0.0)

    storage0 = get_storages_from_levels(basin, state.level)
    basin.storage0 .= storage0
    basin.storage_prev_dt .= storage0
    basin.storage_prev_saveat .= storage0
    basin.concentration_data.mass .*= storage0'  # was initialized by concentration_state, resulting in mass

    for id in node_id
        # Compute the low storage threshold as the disk of water between the bottom
        # and `depth_threshold` meters above the bottom
        bottom = basin_bottom(basin, id)
        basin.low_storage_threshold[id.idx] =
            get_storage_from_level(basin, id.idx, bottom + config.solver.depth_threshold)
        basin.low_storage_reserve[id.idx] = get_storage_from_level(
            basin,
            id.idx,
            bottom + low_storage_reserve_depth(config.solver.depth_threshold),
        )

        # Cache the connected LevelDemand node if applicable
        level_demand_id = get_external_demand_id(graph, id)
        !isnothing(level_demand_id) && (basin.level_demand_id[id.idx] = level_demand_id)
    end

    return basin
end

function get_threshold!(
        threshold::Vector{<:AbstractInterpolation},
        conditions_compound_variable,
        starttime::DateTime,
        cyclic_time::Bool;
        field = :threshold_high,
    )::Nothing
    (; node_id) = first(conditions_compound_variable)

    for condition_group in
        IterTools.groupby(row -> row.condition_id, conditions_compound_variable)
        condition_group = StructVector(condition_group)
        push_constant_interpolation!(
            threshold,
            field == :threshold_high ? condition_group.threshold_high :
                coalesce.(condition_group.threshold_low, condition_group.threshold_high),
            seconds_since.(condition_group.time, starttime),
            NodeID(:UserDemand, node_id, 0);
            cyclic_time,
        )
    end
    return nothing
end

"""
Parse the `function` of a subvariable, one of "identity", "exponential", "inverse"
or "power(n)" with n a number. Returns the function and the power.
"""
function parse_subvariable_function(
        name::AbstractString,
        node_id::NodeID,
    )::Tuple{VariableFunction.T, Float64}
    name = strip(name)
    name == "identity" && return VariableFunction.Identity, 1.0
    name == "exponential" && return VariableFunction.Exponential, 1.0
    name == "inverse" && return VariableFunction.Inverse, 1.0
    if startswith(name, "power(") && endswith(name, ")")
        power = tryparse(Float64, chopsuffix(chopprefix(name, "power("), ")"))
        if !isnothing(power) && isfinite(power)
            return VariableFunction.Power, power
        end
    end
    @error "Unsupported variable function `$name` for $node_id, must be \"identity\", \"exponential\", \"inverse\" or \"power(n)\" with n a number."
    error("Invalid `function`.")
end

"""
Get a CompoundVariable object given its definition in the input data.
References to listened parameters are added later.
"""
function CompoundVariable(
        variables_compound_variable,
        node_type::NodeType.T,
        node_ids_all::Vector{NodeID};
        conditions_compound_variable = nothing,
        starttime = nothing,
        cyclic_time = false,
        definitions = Dict{Int32, StructVector}(),
        stack = (),
    )::CompoundVariable
    # The ID of the node listening to this CompoundVariable
    node_id =
        NodeID(node_type, only(unique(variables_compound_variable.node_id)), node_ids_all)

    # Most compound variables do not refer to others. Those share one empty vector, since
    # every object that is allocated here spreads the data of the control nodes in memory.
    has_nested = any(startswith(NESTED_VARIABLE_PREFIX), variables_compound_variable.variable)
    nested = has_nested ? CompoundVariable[] : NO_NESTED_COMPOUND_VARIABLES
    compound_variable = CompoundVariable(; node_id, nested)
    (; subvariables, threshold_high, threshold_low) = compound_variable
    # Without this the first push! reserves space for 4 subvariables, where most have 1
    sizehint!(subvariables, length(variables_compound_variable))

    # Each row defines a subvariable
    for row in variables_compound_variable
        variable = row.variable
        type = listen_variable_type(variable)
        if isnothing(type)
            @error "Unsupported listen variable, the options are level, storage, flow_rate, concentration.<substance>, concentration_external.<substance>, compound_variable.<id> and one" node_id variable
            error("Invalid `variable`.")
        end
        is_nested = type == ListenVariableType.CompoundVariable
        # A reference to a compound variable and the constant `one` are not obtained from a node
        has_listen_node = !is_nested && type != ListenVariableType.One
        if !has_listen_node && !ismissing(row.listen_node_id)
            @error "The variable `$variable` is not obtained from a node, so its `listen_node_id` must be empty." node_id
            error("Invalid `listen_node_id`.")
        elseif has_listen_node && ismissing(row.listen_node_id)
            @error "Missing `listen_node_id`." node_id variable
            error("Invalid `listen_node_id`.")
        end
        listen_node_id =
            has_listen_node ? NodeID(row.listen_node_id, node_ids_all) : node_id
        if listen_node_id.type == NodeType.Junction && variable != "flow_rate"
            @error "Can only listen to the flow_rate of a Junction node" listen_node_id node_id variable
            error("Invalid `listen_node_id`.")
        end
        weight = coalesce(row.weight, schema_default(typeof(row), Val(:weight)))
        look_ahead = coalesce(row.look_ahead, schema_default(typeof(row), Val(:look_ahead)))
        if !has_listen_node && !iszero(look_ahead)
            @error "The variable `$variable` cannot have a `look_ahead`. For a reference to a compound variable, set it on the variables of that compound variable." node_id
            error("Invalid `look_ahead`.")
        end
        coefficient =
            coalesce(row.coefficient, schema_default(typeof(row), Val(:coefficient)))
        offset = coalesce(row.offset, schema_default(typeof(row), Val(:offset)))
        func, power = parse_subvariable_function(
            coalesce(getproperty(row, :function), schema_default(typeof(row), Val(:function))),
            node_id,
        )

        nested_idx = 0
        if is_nested
            nested_id = tryparse(Int32, chopprefix(variable, NESTED_VARIABLE_PREFIX))
            if isnothing(nested_id) || !haskey(definitions, nested_id)
                @error "Variable refers to a compound variable that is not defined." node_id variable
                error("Invalid `variable`.")
            end
            # Only numbered compound variables can be referred to, so only those are in the stack
            compound_variable_id = first(variables_compound_variable).compound_variable_id
            stack_nested =
                ismissing(compound_variable_id) ? stack : (stack..., compound_variable_id)
            if nested_id in stack_nested
                @error "Compound variables refer to each other in a cycle." node_id variable
                error("Invalid `variable`.")
            end
            push!(
                nested,
                CompoundVariable(
                    definitions[nested_id],
                    node_type,
                    node_ids_all;
                    definitions,
                    stack = stack_nested,
                ),
            )
            nested_idx = length(nested)
        end

        subvariable = SubVariable(;
            listen_node_id, variable, weight, look_ahead, type, func, power, coefficient, offset,
            nested = nested_idx,
        )
        push!(subvariables, subvariable)
    end

    # Build threshold ConstantInterpolation objects
    !isnothing(conditions_compound_variable) &&
        get_threshold!(threshold_high, conditions_compound_variable, starttime, cyclic_time)
    !isnothing(conditions_compound_variable) && get_threshold!(
        threshold_low,
        conditions_compound_variable,
        starttime,
        cyclic_time;
        field = :threshold_low,
    )
    constant_value(itp) = is_constant_in_time(itp) ? first(itp.u) : NaN
    append!(compound_variable.threshold_high_value, constant_value.(threshold_high))
    append!(compound_variable.threshold_low_value, constant_value.(threshold_low))
    return compound_variable
end

"""
Parse compound variables that are only defined to be referred to, to validate them.
Those that nothing refers to are otherwise not parsed.
"""
function validate_definitions(
        definitions::AbstractDict,
        node_type::NodeType.T,
        node_ids_all::Vector{NodeID},
    )::Nothing
    for variables in values(definitions)
        CompoundVariable(variables, node_type, node_ids_all; definitions)
    end
    return nothing
end

function parse_variables_and_conditions(ids::Vector{Int32}, db::DB, config::Config)
    condition = load_structvector(db, config, Schema.DiscreteControl.Condition)
    compound_variable = load_structvector(db, config, Schema.DiscreteControl.Variable)
    compound_variables = [CompoundVariable[] for _ in ids]
    cyclic_times = get_cyclic_time(db, "DiscreteControl")
    errors = false

    node_ids_all = get_node_ids(db, config)

    id_index_lookup = Dict(id => i for (i, id) in pairs(ids))
    cyclic_time_lookup = Dict(id => cyclic_time for (id, cyclic_time) in zip(ids, cyclic_times))
    variable_groups_lookup = group_lookup_by_node_id(compound_variable)

    # Parse by condition node groups to avoid repeatedly scanning all node IDs.
    for conditions_node in values(group_lookup_by_node_id(condition))
        id = first(conditions_node).node_id
        node_idx = get(id_index_lookup, id, 0)
        if iszero(node_idx)
            errors = true
            @error "Condition data references unknown DiscreteControl node." node_id = id
            continue
        end

        cyclic_time = cyclic_time_lookup[id]
        variables_node = get(variable_groups_lookup, id, compound_variable[1:0])
        variable_by_compound = group_lookup_by_compound_variable_id(variables_node)

        condition_groups = pregroup_by_compound_variable_id(conditions_node)
        # Compound variables without conditions can only be referred to by others
        if length(variable_by_compound) > length(condition_groups)
            condition_ids = [first(group).compound_variable_id for group in condition_groups]
            without_conditions = filter(pair -> first(pair) ∉ condition_ids, variable_by_compound)
            validate_definitions(without_conditions, NodeType.DiscreteControl, node_ids_all)
        end

        for conditions_compound_variable in condition_groups
            compound_variable_id = first(conditions_compound_variable).compound_variable_id
            variables_compound_variable = get(
                variable_by_compound,
                compound_variable_id,
                compound_variable[1:0],
            )

            if isempty(variables_compound_variable)
                errors = true
                @error "compound_variable_id $compound_variable_id for DiscreteControl #$id in condition table but not in variable table"
                continue
            end

            push!(
                compound_variables[node_idx],
                CompoundVariable(
                    variables_compound_variable,
                    NodeType.DiscreteControl,
                    node_ids_all;
                    conditions_compound_variable,
                    config.starttime,
                    cyclic_time,
                    definitions = variable_by_compound,
                ),
            )
        end
    end
    # Reading leaves the compound variables scattered over the heap, between objects that are
    # no longer needed. DiscreteControl goes over all of them at every evaluation, which is
    # much faster on a copy, where they are next to each other in that order.
    return deepcopy(compound_variables), !errors
end

function DiscreteControl(db::DB, config::Config, graph::MetaGraph)::DiscreteControl
    node_id = get_node_ids(db, NodeType.DiscreteControl)
    ids = Int32.(node_id)
    compound_variables, valid = parse_variables_and_conditions(ids, db, config)

    if !valid
        error("Problems encountered when parsing DiscreteControl variables and conditions.")
    end

    # Initialize the logic mappings
    logic = load_structvector(db, config, Schema.DiscreteControl.Logic)
    logic_mapping = [OrderedDict{String, String}() for _ in eachindex(node_id)]

    for (node_id, truth_state, control_state_) in
        zip(logic.node_id, logic.truth_state, logic.control_state)
        logic_mapping[findsorted(ids, node_id)][truth_state] = control_state_
    end

    logic_mapping = expand_logic_mapping(logic_mapping, node_id)

    # Initialize the truth state per DiscreteControl node
    truth_state = Vector{Bool}[]
    for i in eachindex(node_id)
        if isempty(compound_variables)
            error("Missing data for $(node_id[i]).")
        end
        truth_state_length =
            sum(length(var.threshold_high) for var in compound_variables[i])
        push!(truth_state, fill(false, truth_state_length))
    end

    controlled_nodes =
        collect.(outneighbor_labels_type.(Ref(graph), node_id, LinkType.control))

    return DiscreteControl(;
        node_id,
        controlled_nodes,
        compound_variables,
        truth_state,
        logic_mapping,
        config.solver.min_discrete_control_interval,
    )
end

function continuous_control_functions(db, config, ids)
    # Avoid using the variable name `function` as that is recognized as a keyword
    func = load_structvector(db, config, Schema.ContinuousControl.Function)
    errors = false
    # Parse the function table
    # Create linear interpolation objects out of the provided functions
    functions = ScalarPCHIPInterpolation[]
    controlled_variables = String[]

    # Loop over the IDs of the ContinuousControl nodes
    for id in ids
        # Get the function data for this node
        function_rows = filter(row -> row.node_id == id, func)
        unique_controlled_variable = unique(function_rows.controlled_variable)

        # Error handling
        if length(function_rows) < 2
            @error "There must be at least 2 data points in a ContinuousControl function."
            errors = true
            # No interpolation can be constructed, the errors are thrown by the caller
            continue
        elseif length(unique_controlled_variable) !== 1
            @error "There must be a unique 'controlled_variable' in a ContinuousControl function."
            errors = true
        else
            push!(controlled_variables, only(unique_controlled_variable))
        end

        input = collect(function_rows.input)
        output = collect(function_rows.output)

        # PCHIPInterpolation cannot handle having only 2 data points:
        # https://github.com/SciML/DataInterpolations.jl/issues/446
        if length(function_rows) == 2
            insert!(input, 2, sum(input) / 2)
            insert!(output, 2, sum(output) / 2)
        end

        function_itp = PCHIPInterpolation(
            output,
            input;
            extrapolation = Linear,
            cache_parameters = true,
        )

        push!(functions, function_itp)
    end

    return functions, controlled_variables, errors
end

function continuous_control_compound_variables(db::DB, config::Config, ids)
    node_ids_all = get_node_ids(db, config)

    data = load_structvector(db, config, Schema.ContinuousControl.Variable)
    compound_variables = CompoundVariable[]

    # Loop over the ContinuousControl node IDs
    for id in ids
        variable_data = filter(row -> row.node_id == id, data)
        node_id = NodeID(NodeType.ContinuousControl, id, node_ids_all)
        push!(
            compound_variables,
            continuous_control_compound_variable(variable_data, node_id, node_ids_all),
        )
    end
    return compound_variables
end

"The compound variable a ContinuousControl node listens to, from its rows of the Variable table."
function continuous_control_compound_variable(
        variable_data::StructVector,
        node_id::NodeID,
        node_ids_all::Vector{NodeID},
    )::CompoundVariable
    # Rows without compound_variable_id define the compound variable used by the node,
    # rows with an ID define compound variables that those can refer to
    root_data = filter(row -> ismissing(row.compound_variable_id), variable_data)
    if isempty(root_data)
        @error "$node_id has no rows without a `compound_variable_id` in the Variable table. Those define the compound variable that the node listens to, rows with a `compound_variable_id` can only be referred to."
        error("Invalid `compound_variable_id`.")
    end
    definitions = Dict{Int32, StructVector}()
    for row_id in unique(skipmissing(variable_data.compound_variable_id))
        definitions[row_id] =
            filter(row -> isequal(row.compound_variable_id, row_id), variable_data)
    end
    validate_definitions(definitions, NodeType.ContinuousControl, node_ids_all)
    return CompoundVariable(root_data, NodeType.ContinuousControl, node_ids_all; definitions)
end

function ContinuousControl(db::DB, config::Config)::ContinuousControl
    compound_variable = load_structvector(db, config, Schema.ContinuousControl.Variable)

    node_id = get_node_ids(db, NodeType.ContinuousControl)
    ids = Int32.(node_id)

    # Avoid using `function` as a variable name as that is recognized as a keyword
    func, controlled_variable, errors = continuous_control_functions(db, config, ids)
    compound_variable = continuous_control_compound_variables(db, config, ids)

    if errors
        error("Errors encountered when parsing ContinuousControl data.")
    end

    return ContinuousControl(; node_id, compound_variable, controlled_variable, func)
end

function PidControl(db::DB, config::Config, graph::MetaGraph)
    static = load_structvector(db, config, Schema.PidControl.Static)
    time = load_structvector(db, config, Schema.PidControl.Time)
    node_id = get_node_ids(db, NodeType.PidControl)
    node_ids_all = get_node_ids(db, config)

    pid_control = PidControl(; node_id)

    errors = initialize_control_mapping!(pid_control, static, config, graph)
    errors |= parse_parameter!(
        pid_control,
        config,
        Val(:listen_node_id);
        static,
        time,
        node_ids_all,
        is_controllable = false,
    )
    errors |= parse_parameter!(pid_control, config, Val(:target); static, time)
    errors |= parse_parameter!(pid_control, config, Val(:proportional); static, time)
    errors |= parse_parameter!(pid_control, config, Val(:integral); static, time)
    errors |= parse_parameter!(pid_control, config, Val(:derivative); static, time)

    errors && error("Errors encountered when parsing LinearResistance data.")

    pid_control.has_derivative_term .=
        [compute_has_derivative_term(pid_control, idx) for idx in eachindex(node_id)]

    return pid_control
end

function parse_demand!(
        node::AbstractDemandNode,
        static,
        time,
        cyclic_times,
        demand_priorities,
        config,
    )::Bool
    if !isempty(static)
        static_groups = IterTools.groupby(row -> row.node_id, static)
        static_group, static_idx = iterate(static_groups)
    end
    if !isempty(time)
        time_groups = IterTools.groupby(row -> row.node_id, time)
        time_group, time_idx = iterate(time_groups)
    end

    errors = false

    for (id, cyclic_time) in zip(node.node_id, cyclic_times)
        in_static = isempty(static) ? false : (first(static_group).node_id == id)
        in_time = isempty(time) ? false : (first(time_group).node_id == id)

        if in_static && in_time
            @error "Data for $id found in both Static and Time tables."
            errors = true
        elseif !(in_static || in_time)
            @error "Data for $id found in neither Static nor Time table."
            errors = true
        else
            if in_static
                node isa UserDemand && (node.demand_from_timeseries[id.idx] = false)
                parse_static_demand_data!(node, id, static_group, demand_priorities, config)
            elseif in_time
                parse_time_demand_data!(
                    node,
                    id,
                    time_group,
                    demand_priorities,
                    cyclic_time,
                    config,
                )
            end
        end

        if in_static && static_idx[1]
            static_group, static_idx = iterate(static_groups, static_idx)
        end
        if in_time && time_idx[1]
            time_group, time_idx = iterate(time_groups, time_idx)
        end
    end

    return errors
end

"""
Replace missing demand priorities by the default, since `demand_priority` is optional in all
demand node tables. This happens right after loading, so that the parsing can rely on it.
"""
function fill_demand_priority!(table::StructVector)::StructVector
    default = schema_default(Schema.UserDemand.Static, Val(:demand_priority))
    table.demand_priority .= coalesce.(table.demand_priority, default)
    return table
end

function parse_static_demand_data!(
        node::Union{UserDemand, FlowDemand},
        id::NodeID,
        static_group,
        demand_priorities,
        ::Config,
    )::Nothing
    if node isa UserDemand
        node.demand_from_timeseries[id.idx] = false
    end
    for row in static_group
        demand_priority_idx = findsorted(demand_priorities, row.demand_priority)
        node.has_demand_priority[id.idx, demand_priority_idx] = true
        demand_row = coalesce(row.demand, schema_default(typeof(row), Val(:demand)))
        demand_interpolation = trivial_constant_itp(; val = demand_row)
        node.demand_interpolation[id.idx][demand_priority_idx] = demand_interpolation
        node.demand[id.idx, demand_priority_idx] = demand_row
    end
    return nothing
end

function parse_time_demand_data!(
        node::Union{UserDemand, FlowDemand},
        id::NodeID,
        time_group,
        demand_priorities,
        cyclic_time::Bool,
        config::Config,
    )
    if node isa UserDemand
        node.demand_from_timeseries[id.idx] = true
    end
    for time_priority_group in IterTools.groupby(row -> row.demand_priority, time_group)
        demand_priority_idx =
            findsorted(demand_priorities, first(time_priority_group).demand_priority)
        node.has_demand_priority[id.idx, demand_priority_idx] = true
        demand_interpolation = get_scalar_interpolation(
            config.starttime,
            StructVector(time_priority_group),
            id,
            :demand;
            cyclic_time,
        )
        node.demand_interpolation[id.idx][demand_priority_idx] = demand_interpolation
        node.demand[id.idx, demand_priority_idx] =
            last(node.demand_interpolation[id.idx])(0.0)
    end
    return nothing
end

function UserDemand(db::DB, config::Config, graph::MetaGraph)
    static = fill_demand_priority!(load_structvector(db, config, Schema.UserDemand.Static))
    time = fill_demand_priority!(load_structvector(db, config, Schema.UserDemand.Time))
    concentration_time = load_structvector(db, config, Schema.UserDemand.Concentration)
    node_id = get_node_ids(db, NodeType.UserDemand)
    cyclic_times = get_cyclic_time(db, "UserDemand")
    demand_priorities = get_all_demand_priorities(db, config)

    substances = get_substances(db, config)
    concentration_itp = get_concentration_itp(
        concentration_time,
        node_id,
        substances,
        nothing,
        cyclic_times,
        config;
        continuity_tracer = false,
    )

    user_demand = UserDemand(;
        node_id,
        concentration_itp,
        demand_priorities,
        return_mass = zeros(length(substances), length(node_id)),
    )


    for (i, id) in enumerate(user_demand.node_id)
        # multi inflow link bookkeeping
        user_demand.inflow_links[i] = get_inflow_links(graph, id)
        n_links = length(user_demand.inflow_links[i])
        user_demand.inflow_link_offsets[i + 1] =
            user_demand.inflow_link_offsets[i] + n_links
        user_demand.inflow_link_allocated[i] = fill(Inf, n_links)
    end
    set_inoutflow_links!(user_demand, graph; inflow = false)
    errors = !valid_user_demand_parameters(static)
    errors |= !valid_user_demand_parameters(time)
    errors |= parse_parameter!(
        user_demand,
        config,
        Val(:return_factor);
        static,
        time,
        cyclic_times,
        take_first = Val((:demand_priority,)),
    )
    errors |= parse_parameter!(user_demand, config, Val(:min_level); static, time)
    errors |= parse_parameter!(
        user_demand,
        config,
        Val(:max_flow_rate);
        static,
        time,
        cyclic_times,
        take_first = Val((:demand_priority,)),
    )
    errors |= parse_demand!(user_demand, static, time, cyclic_times, demand_priorities, config)
    errors |=
        !valid_demand(
        user_demand.node_id,
        user_demand.demand_interpolation,
        user_demand.demand_priorities,
    )

    user_demand.allocated[.!user_demand.has_demand_priority] .= 0
    errors && error("Errors encountered when parsing UserDemand data.")
    return user_demand
end

function parse_static_demand_data!(
        level_demand::LevelDemand,
        id::NodeID,
        static_group,
        demand_priorities,
        ::Config,
    )::Nothing
    for row in static_group
        demand_priority_idx = findsorted(demand_priorities, row.demand_priority)
        level_demand.has_demand_priority[id.idx, demand_priority_idx] = true
        level_demand.min_level[id.idx][demand_priority_idx] = trivial_constant_itp(;
            val = coalesce(row.min_level, schema_default(typeof(row), Val(:min_level))),
        )
        level_demand.max_level[id.idx][demand_priority_idx] = trivial_constant_itp(;
            val = coalesce(row.max_level, schema_default(typeof(row), Val(:max_level))),
        )
    end
    return nothing
end

function parse_time_demand_data!(
        level_demand::LevelDemand,
        id::NodeID,
        time_group,
        demand_priorities,
        cyclic_time::Bool,
        config::Config,
    )::Nothing
    T = eltype(time_group)
    for time_priority_group in IterTools.groupby(row -> row.demand_priority, time_group)
        demand_priority_idx =
            findsorted(demand_priorities, first(time_priority_group).demand_priority)
        level_demand.has_demand_priority[id.idx, demand_priority_idx] = true
        min_level = get_scalar_interpolation(
            config.starttime,
            StructVector(time_priority_group),
            id,
            :min_level;
            default_value = schema_default(T, Val(:min_level)),
            cyclic_time,
        )
        level_demand.min_level[id.idx][demand_priority_idx] = min_level
        max_level = get_scalar_interpolation(
            config.starttime,
            StructVector(time_priority_group),
            id,
            :max_level;
            default_value = schema_default(T, Val(:max_level)),
            cyclic_time,
        )
        level_demand.max_level[id.idx][demand_priority_idx] = max_level
    end
    return nothing
end

function LevelDemand(db::DB, config::Config, graph::MetaGraph)
    static = fill_demand_priority!(load_structvector(db, config, Schema.LevelDemand.Static))
    time = fill_demand_priority!(load_structvector(db, config, Schema.LevelDemand.Time))
    node_id = get_node_ids(db, NodeType.LevelDemand)
    cyclic_times = get_cyclic_time(db, "LevelDemand")
    demand_priorities = get_all_demand_priorities(db, config)
    n_demand_priorities = length(demand_priorities)

    level_demand = LevelDemand(; node_id, demand_priorities)

    errors = parse_demand!(level_demand, static, time, cyclic_times, demand_priorities, config)

    # Validate demands
    for id in node_id
        ts = invalid_nested_interpolation_times(
            level_demand.min_level[id.idx];
            interpolations_max = level_demand.max_level[id.idx],
        )

        if !isempty(ts)
            errors = true
            times = datetime_since.(ts, config.starttime)
            @error "The minimum and maximum levels for subsequent LevelDemand demand priorities do not define nested windows" id times
        end
    end
    errors && error("Errors encountered when parsing LevelDemand data.")

    for id in node_id
        basin_ids = collect(outneighbor_labels_type(graph, id, LinkType.control))
        push!(level_demand.basins_with_demand, basin_ids)
        for basin_id in basin_ids
            level_demand.storage_demand[basin_id] = zeros(n_demand_priorities)
            level_demand.storage_prev[basin_id] = 0.0
        end
    end

    return level_demand
end

function FlowDemand(db::DB, config::Config, graph::MetaGraph)
    static = fill_demand_priority!(load_structvector(db, config, Schema.FlowDemand.Static))
    time = fill_demand_priority!(load_structvector(db, config, Schema.FlowDemand.Time))
    node_id = get_node_ids(db, NodeType.FlowDemand)
    cyclic_times = get_cyclic_time(db, "FlowDemand")
    demand_priorities = get_all_demand_priorities(db, config)

    flow_demand = FlowDemand(; node_id, demand_priorities)

    for id in node_id
        flow_demand.inflow_link[id.idx] =
            inflow_link(graph, only(outneighbor_labels_type(graph, id, LinkType.control)))
    end

    errors =
        parse_demand!(flow_demand, static, time, cyclic_times, demand_priorities, config)
    errors && error("Errors encountered when parsing FlowDemand data.")

    return flow_demand
end

"""
Find the connected components of Junction and UserDemand nodes connected by flow links.
UserDemand nodes without a Junction inneighbor (i.e. at the start of a tree) are excluded.
"""
function get_routed_subgraphs(
        graph::ModelGraph,
        routed_ids::Vector{NodeID},
    )::Vector{Vector{NodeID}}
    in_subgraph(id::NodeID) =
        id.is_routed || (
        id.type == NodeType.UserDemand && any(
            inneighbor_id -> inneighbor_id.is_routed,
            inneighbor_labels_type(graph, id, LinkType.flow),
        )
    )

    visited = Set{NodeID}()
    subgraphs = Vector{NodeID}[]
    # Every subgraph contains a Junction node, so starting from those finds all subgraphs
    for start_id in routed_ids
        start_id in visited && continue
        subgraph = NodeID[]
        stack = [start_id]
        push!(visited, start_id)
        while !isempty(stack)
            id = pop!(stack)
            push!(subgraph, id)
            for neighbor_id in Iterators.flatten(
                    (
                        inneighbor_labels_type(graph, id, LinkType.flow),
                        outneighbor_labels_type(graph, id, LinkType.flow),
                    )
                )
                if neighbor_id ∉ visited && in_subgraph(neighbor_id)
                    push!(visited, neighbor_id)
                    push!(stack, neighbor_id)
                end
            end
        end
        push!(subgraphs, topological_sort_subgraph(graph, subgraph))
    end
    return subgraphs
end

"""
Sort the nodes of a subgraph (Kahn's algorithm) such that every node comes after all nodes
its flow depends on:
- the upstream nodes in the subgraph;
- for a Junction node, the UserDemand nodes downstream of its upstream Junction nodes,
  since those UserDemand nodes take precedence and the Junction nodes divide the remaining flow.
Ties are broken by NodeID for a deterministic order.
"""
function topological_sort_subgraph(graph::ModelGraph, subgraph::Vector{NodeID})::Vector{NodeID}
    node_set = Set(subgraph)
    dependencies = Dict(id => Set{NodeID}() for id in subgraph)
    for id in subgraph, upstream_id in inflow_ids(graph, id)
        upstream_id in node_set || continue
        push!(dependencies[id], upstream_id)
        if id.is_routed && upstream_id.is_routed
            for sibling_id in outflow_ids(graph, upstream_id)
                sibling_id.type == NodeType.UserDemand && push!(dependencies[id], sibling_id)
            end
        end
    end
    dependents = Dict(id => NodeID[] for id in subgraph)
    for (id, deps) in dependencies, dep_id in deps
        push!(dependents[dep_id], id)
    end

    n_dependencies = Dict(id => length(deps) for (id, deps) in dependencies)
    ready = sort!(filter(id -> n_dependencies[id] == 0, subgraph); rev = true)
    sorted = NodeID[]
    while !isempty(ready)
        id = pop!(ready)
        push!(sorted, id)
        for dependent_id in dependents[id]
            n_dependencies[dependent_id] -= 1
            if n_dependencies[dependent_id] == 0
                push!(ready, dependent_id)
                sort!(ready; rev = true)
            end
        end
    end
    if length(sorted) != length(subgraph)
        error("Cyclic flow dependency detected in Junction subgraph containing nodes $(sort(subgraph)).")
    end
    return sorted
end

function Junction(db::DB, config::Config, graph::ModelGraph)::Junction
    static = load_structvector(db, config, Schema.Junction.Static)
    node_id = get_junction_ids(db, config)
    # Only the routed Junction nodes are in the graph, the others were removed by `simplify_graph!`
    routed_ids = filter(id -> id.is_routed, node_id)
    inflow_links = [id.is_routed ? get_inflow_links(graph, id) : LinkMetadata[] for id in node_id]
    outflow_links = [id.is_routed ? get_outflow_links(graph, id) : LinkMetadata[] for id in node_id]

    # The links out of Junction nodes are routed: their flow is a weighted sum of the flows
    # into the subgraph, see `set_routing!`. The flow towards a UserDemand node is the UserDemand
    # inflow state.
    routed_links = sort!(
        [link for link in Iterators.flatten(outflow_links) if link.link[2].type != NodeType.UserDemand]
    )

    n_substance = length(get_substances(db, config))
    junction = Junction(;
        node_id,
        inflow_links,
        outflow_links,
        routed_subgraphs = get_routed_subgraphs(graph, routed_ids),
        routed_links,
        inflow_link_idx = [[routed_link_index(routed_links, link) for link in links] for links in inflow_links],
        outflow_link_idx = [[routed_link_index(routed_links, link) for link in links] for links in outflow_links],
        link_mass = zeros(n_substance, length(routed_links)),
        source_mass = zeros(n_substance),
        concentration = zeros(n_substance, length(node_id)),
    )
    (; fraction) = junction
    has_fraction = [falses(length(links)) for links in outflow_links]

    errors = false
    invalid_fraction_rows = NamedTuple{(:node_id, :to_node_id), Tuple{Int32, Int32}}[]
    unknown_link_rows = NamedTuple{(:node_id, :to_node_id), Tuple{Int32, Int32}}[]
    duplicate_rows = NamedTuple{(:node_id, :to_node_id), Tuple{Int32, Int32}}[]
    divided_rows = NamedTuple{(:node_id, :to_node_id), Tuple{Int32, Int32}}[]
    divided_ids = Set{NodeID}()
    for row in static
        row_ids = (; node_id = row.node_id, to_node_id = row.to_node_id)
        id = NodeID(NodeType.Junction, row.node_id, node_id)
        # The fractions divide the flow over the outflow links, except the link to a UserDemand node
        link_idx = findfirst(
            link -> link.link[2].value == row.to_node_id && link.link[2].type != NodeType.UserDemand,
            outflow_links[id.idx],
        )
        if isnothing(link_idx)
            # The row may name a Junction without rows, which `simplify_graph!` replaced by links
            # from this node to the nodes behind it. The row is for that link, if there is one.
            targets = replaced_link_targets(graph, id, row.to_node_id)
            if length(targets) == 1
                link_idx = findfirst(link -> link.link[2] == only(targets), outflow_links[id.idx])
            elseif length(targets) > 1
                push!(divided_rows, row_ids)
                push!(divided_ids, id)
                continue
            end
        end
        if isnothing(link_idx)
            push!(unknown_link_rows, row_ids)
        elseif has_fraction[id.idx][link_idx]
            push!(duplicate_rows, row_ids)
        elseif ismissing(row.fraction)
            continue
        elseif !(0 <= row.fraction <= 1)
            push!(invalid_fraction_rows, row_ids)
        else
            fraction[id.idx][link_idx] = row.fraction
            has_fraction[id.idx][link_idx] = true
        end
    end
    if !isempty(unknown_link_rows)
        @error "Junction fractions can only be given for flow links out of the Junction node, except the link to a UserDemand node." unknown_link_rows
        errors = true
    end
    if !isempty(divided_rows)
        @error "These rows name a Junction without rows in Junction / static that divides the flow over several nodes. Give that Junction rows with fractions as well, or name those nodes in these rows." divided_rows
        errors = true
    end
    if !isempty(duplicate_rows)
        @error "Duplicate Junction fractions for the same link." duplicate_rows
        errors = true
    end
    if !isempty(invalid_fraction_rows)
        @error "Junction fractions must be between 0 and 1 (inclusive)." invalid_fraction_rows
        errors = true
    end

    for id in node_id
        # The fractions of this node are already wrong, so do not report follow-up errors
        id in divided_ids && continue
        divided_idxs =
            findall(link -> link.link[2].type != NodeType.UserDemand, outflow_links[id.idx])
        isempty(divided_idxs) && continue

        specified = has_fraction[id.idx][divided_idxs]
        fraction_sum = sum(fraction[id.idx][divided_idxs][specified]; init = 0.0)
        missing_idxs = divided_idxs[.!specified]

        if isempty(missing_idxs)
            if !isapprox(fraction_sum, 1.0)
                @error "The fractions of the outflow links of $id must sum to 1 (got $fraction_sum)."
                errors = true
            end
        elseif length(missing_idxs) > 1
            @error "$id can have at most one outflow link with an unspecified fraction."
            errors = true
        elseif fraction_sum > 1
            @error "The fractions of the outflow links of $id must sum to at most 1 when one fraction is unspecified (got $fraction_sum)."
            errors = true
        else
            fraction[id.idx][only(missing_idxs)] = 1.0 - fraction_sum
        end
    end

    # A UserDemand downstream of a Junction node takes precedence over the other outneighbors,
    # which receive the flow that is not abstracted
    for id in routed_ids
        user_demand_ids = filter(id -> id.type == NodeType.UserDemand, outflow_ids(graph, id) |> collect)
        if isone(length(user_demand_ids))
            junction.user_demand_id[id.idx] = only(user_demand_ids)
        end
    end
    errors && error("Errors encountered when parsing Junction data.")

    # The level seen by structures upstream: the single node behind a chain of Junction nodes that do
    # not divide the flow. The subgraphs are in topological order, so go through them backwards.
    for subgraph in junction.routed_subgraphs, id in Iterators.reverse(subgraph)
        id.is_routed || continue
        targets = [link.link[2] for link in outflow_links[id.idx] if link.link[2].type != NodeType.UserDemand]
        if isone(length(targets))
            target = only(targets)
            junction.level_node_id[id.idx] = target.is_routed ? junction.level_node_id[target.idx] : target
        end
    end

    return junction
end

"Create and push a ConstantInterpolation to the constant_interpolations."
function push_constant_interpolation!(
        constant_interpolations::Vector{<:ConstantInterpolation{uType, tType}},
        output::uType,
        input::tType,
        node_id::NodeID;
        cyclic_time::Bool = false,
    ) where {uType, tType}
    valid = valid_time_interpolation(input, output, node_id, cyclic_time)
    !valid && error("Invalid time series.")
    itp = ConstantInterpolation(
        output,
        input;
        extrapolation = cyclic_time ? Periodic : ConstantExtrapolation,
        cache_parameters = true,
    )
    return push!(constant_interpolations, itp)
end

"Create an interpolation object that always returns `lookup_index`."
function static_lookup(lookup_index::Int)::IndexLookup
    return ConstantInterpolation(
        [lookup_index],
        [0.0];
        extrapolation = ConstantExtrapolation,
        cache_parameters = true,
    )
end

function Subgrid(db::DB, config::Config, basin::Basin)
    static = load_structvector(db, config, Schema.Basin.Subgrid)
    time = load_structvector(db, config, Schema.Basin.SubgridTime)
    cyclic_times = get_cyclic_time(db, "Basin")

    subgrid = Subgrid()

    errors = false

    node_to_basin = Dict{Int32, NodeID}(id.value => id for id in basin.node_id)

    for group in IterTools.groupby(row -> row.subgrid_id, static)
        first_row = first(group)
        subgrid_id = first_row.subgrid_id
        node_id = first_row.node_id
        basin_level = getproperty.(group, :basin_level)
        subgrid_level = getproperty.(group, :subgrid_level)

        if valid_subgrid(subgrid_id, node_id, node_to_basin)
            hh_itp = LinearInterpolation(
                subgrid_level,
                basin_level;
                extrapolation_left = ConstantExtrapolation,
                extrapolation_right = Linear,
                cache_parameters = true,
            )

            push!(subgrid.subgrid_id_static, subgrid_id)
            push!(subgrid.basin_id_static, node_to_basin[node_id])
            push!(subgrid.interpolations_static, hh_itp)
            push!(subgrid.level, NaN)
        else
            @error "Invalid Basin static subgrid table for $node_id."
            errors = true
        end
    end

    interpolation_index = 0

    for group in IterTools.groupby(row -> row.subgrid_id, time)
        first_row = first(group)
        subgrid_id = first_row.subgrid_id
        node_id = first_row.node_id
        if !haskey(node_to_basin, node_id)
            @error "The node_id of the Basin / subgrid_time does not exist." node_id subgrid_id
            errors = true
            continue
        end
        cyclic_time = cyclic_times[node_to_basin[node_id].idx]

        # Push the new subgrid_id and basin ID and extend level
        push!(subgrid.subgrid_id_time, subgrid_id)
        push!(subgrid.basin_id_time, node_to_basin[node_id])
        push!(subgrid.level, NaN)

        # Initialize index_lookup contents
        lookup_time = Float64[]
        lookup_index = Int[]

        for group_time in IterTools.groupby(row -> row.time, group)
            interpolation_index += 1
            t = first(group_time).time
            basin_level = getproperty.(group_time, :basin_level)
            subgrid_level = getproperty.(group_time, :subgrid_level)

            hh_itp = LinearInterpolation(
                subgrid_level,
                basin_level;
                extrapolation_left = ConstantExtrapolation,
                extrapolation_right = Linear,
                cache_parameters = true,
            )
            push!(lookup_index, interpolation_index)
            push!(lookup_time, seconds_since(t, config.starttime))
            push!(subgrid.interpolations_time, hh_itp)
        end

        if cyclic_time
            itp_first = subgrid.interpolations_time[first(lookup_index)]
            itp_last = subgrid.interpolations_time[last(lookup_index)]
            if !((itp_first.t == itp_last.t) && (itp_first.u == itp_last.u))
                @error "For $node_id with cyclic_time the first and last h(h) relations for subgrid_id $subgrid_id are not equal."
                errors = true
            end
            pop!(subgrid.interpolations_time)
            lookup_index[end] = first(lookup_index)
            interpolation_index -= 1
        end

        # Push the completed index_lookup of the previous subgrid_id
        push_constant_interpolation!(
            subgrid.current_interpolation_index,
            lookup_index,
            lookup_time,
            node_to_basin[node_id];
            cyclic_time,
        )
    end

    # Find the level indices
    subgrid_ids = sort(vcat(subgrid.subgrid_id_static, subgrid.subgrid_id_time))
    append!(
        subgrid.level_index_static,
        findsorted.(Ref(subgrid_ids), subgrid.subgrid_id_static),
    )
    append!(
        subgrid.level_index_time,
        findsorted.(Ref(subgrid_ids), subgrid.subgrid_id_time),
    )

    errors && error("Errors encountered when parsing Basin subgrid data.")

    return subgrid
end

"""
The allocation `dtmin` and `dtmax`, limited to the intervention interval.
"""
function allocation_timestep_bounds(config::Config)::Tuple{Float64, Float64}
    (; dtmin, dtmax, intervention_interval) = config.allocation
    return min(dtmin, intervention_interval), min(dtmax, intervention_interval)
end

function AllocationTime(config::Config)
    (; saveat) = config.solver
    (; dt, intervention_interval) = config.allocation
    dtmin, dtmax = allocation_timestep_bounds(config)

    return AllocationTime(;
        adaptive = isnothing(dt),
        dt_fixed = min(something(dt, 0.0), intervention_interval),
        dtmin,
        dtmax,
        dt = dtmin,
        t_end = seconds_since(config.endtime, config.starttime),
        intervention_interval,
        saveat,
    )
end

function Allocation(db::DB, config::Config, graph::MetaGraph)::Allocation
    return Allocation(;
        demand_priorities_all = get_all_demand_priorities(db, config),
        subnetwork_ids = sort(collect(keys(graph[].node_ids))),
        current_basin_properties = CurrentBasinProperties(; n = 0),
        config
    )
end

function Parameters(db::DB, config::Config)::Parameters
    graph = create_graph(db, config)
    allocation = Allocation(db, config, graph)

    if !valid_links(graph)
        error("Invalid link(s) found.")
    end
    if !valid_n_neighbors(graph)
        error("Invalid number of connections for certain node types.")
    end

    basin = Basin(db, config, graph)
    level_boundary = LevelBoundary(db, config)
    nodes = (;
        basin,
        linear_resistance = LinearResistance(db, config, graph),
        manning_resistance = ManningResistance(db, config, graph, basin, level_boundary),
        tabulated_rating_curve = TabulatedRatingCurve(db, config, graph),
        level_boundary,
        flow_boundary = FlowBoundary(db, config, graph),
        pump = Pump(db, config, graph),
        outlet = Outlet(db, config, graph),
        terminal = Terminal(db),
        junction = Junction(db, config, graph),
        discrete_control = DiscreteControl(db, config, graph),
        continuous_control = ContinuousControl(db, config),
        pid_control = PidControl(db, config, graph),
        user_demand = UserDemand(db, config, graph),
        level_demand = LevelDemand(db, config, graph),
        flow_demand = FlowDemand(db, config, graph),
    )

    set_in_routed_subgraph!(nodes.user_demand, nodes.junction)
    set_downstream_level_ids!(nodes)

    subgrid = Subgrid(db, config, basin)
    flow_ranges = count_flow_ranges(nodes)
    state_ranges = count_state_ranges(nodes)

    inflow_id, outflow_id, state_id = get_flow_ids(nodes, flow_ranges)
    downlink_level_id = get_downlink_level_ids(nodes, outflow_id)
    routed_basins, routed_flow_idxs, routed_basins_boundary = set_routing!(nodes, flow_ranges)
    incidence_matrix = get_incidence_matrix(inflow_id, outflow_id, routed_basins)

    p_independent = ParametersIndependent(;
        config.starttime,
        config.solver.reltol,
        graph,
        allocation,
        nodes...,
        subgrid,
        inflow_id,
        outflow_id,
        downlink_level_id,
        state_id,
        routed_basins,
        routed_flow_idxs,
        routed_basins_boundary,
        config.solver.water_balance_abstol,
        config.solver.water_balance_reltol,
        flow_ranges,
        state_ranges,
        do_concentration = config.experimental.concentration,
        do_subgrid = config.results.subgrid,
        incidence_matrix,
        reduced_implicit_solve = use_reduced_implicit_solve(config.solver),
        config.solver.level_difference_threshold,
        config.solver.max_depth,
    )

    set_discrete_controlled_target_refs!(p_independent)
    collect_control_mappings!(p_independent)
    set_controlled_node_ids!(p_independent, nodes.pid_control)
    set_controlled_node_ids!(p_independent, nodes.continuous_control)

    # Allocation data structures
    if config.experimental.allocation
        initialize_allocation!(p_independent, config)
    end

    return Parameters(; p_independent)
end

function get_node_ids_int32(db::DB, node_type)::Vector{Int32}
    sql = "SELECT node_id FROM Node WHERE node_type = $(esc_id(node_type)) ORDER BY node_id"
    return only(execute(columntable, db, sql))
end

function get_node_ids_types(
        db::DB,
    )::@NamedTuple{node_id::Vector{Int32}, node_type::Vector{NodeType.T}}
    sql = "SELECT node_id, node_type FROM Node ORDER BY node_id"
    table = execute(columntable, db, sql)
    # convert from String to NodeType
    node_type = NodeType.T.(table.node_type)
    return (; table.node_id, node_type)
end

"""
The nodes behind a Junction without rows in `Junction / static` that `node_id` flows into:
`simplify_graph!` removed that Junction, and replaced the flow link from `node_id` to it by
links from `node_id` to these nodes. Empty if there is no such flow link.
"""
function replaced_link_targets(graph::ModelGraph, node_id::NodeID, to_node_id::Int32)::Vector{NodeID}
    (; external_flow_links, internal_flow_links, flow_link_map) = graph[]
    external_idx = findfirst(
        link -> link.link[1] == node_id && is_plain_junction(link.link[2]) && link.link[2].value == to_node_id,
        external_flow_links,
    )
    isnothing(external_idx) && return NodeID[]
    return [
        internal_flow_links[internal_idx].link[2] for
            internal_idx in findall(!iszero, flow_link_map[external_idx, :]) if
            internal_flow_links[internal_idx].link[1] == node_id
    ]
end

"""
The IDs of the Junction nodes that divide the flow or supply a UserDemand: those with rows in
`Junction / static`. They stay in the simulation as nodes, see `NodeID.is_routed`.
"""
function routed_junction_ids(db::DB, config::Config)::Set{Int32}
    static = load_data(db, config, Schema.Junction.Static)
    return isnothing(static) ? Set{Int32}() : Set{Int32}(static.node_id)
end

function get_node_ids(db::DB, config::Config)::Vector{NodeID}
    nt = get_node_ids_types(db)
    routed = routed_junction_ids(db, config)
    node_ids = Vector{NodeID}(undef, length(nt.node_id))
    count = counter(NodeType.T)
    for (i, (; node_id, node_type)) in enumerate(Tables.rows(nt))
        index = inc!(count, node_type)
        node_ids[i] = NodeID(node_type, node_id, index, node_type == NodeType.Junction && node_id in routed)
    end
    return node_ids
end

# Convenience method for tests
function get_node_ids(toml_path::String)::Vector{NodeID}
    config = Config(toml_path)
    db_path = database_path(config)
    db = SQLite.DB(db_path)
    node_ids = get_node_ids(db, config)
    close(db)
    return node_ids
end

"""
The IDs of the nodes of a type. Whether a Junction node has rows in `Junction / static` is part
of its ID, and that table can be outside the database, so the Junction IDs need the config.
"""
function get_node_ids(db::DB, node_type, routed::Set{Int32} = Set{Int32}())::Vector{NodeID}
    node_type = NodeType.T(node_type)
    node_ints = get_node_ids_int32(db, node_type)
    node_ids = Vector{NodeID}(undef, length(node_ints))
    for (index, node_int) in enumerate(node_ints)
        node_ids[index] = NodeID(node_type, node_int, index, node_int in routed)
    end
    return node_ids
end

get_junction_ids(db::DB, config::Config)::Vector{NodeID} =
    get_node_ids(db, NodeType.Junction, routed_junction_ids(db, config))

function get_cyclic_time(db::DB, node_type::String)::Vector{Bool}
    sql = "SELECT cyclic_time FROM Node WHERE node_type = $(esc_id(node_type)) ORDER BY node_id"
    return only(execute(columntable, db, sql))
end

function exists(db::DB, tablename::String)
    query = execute(
        db,
        "SELECT name FROM sqlite_master WHERE type='table' AND name=$(esc_id(tablename)) COLLATE NOCASE",
    )
    return !isempty(query)
end

"""
    seconds(period::Millisecond)::Float64

Convert a period of type Millisecond to a Float64 in seconds.
You get Millisecond objects when subtracting two DateTime objects.
Dates.value returns the number of milliseconds.
"""
seconds(period::Millisecond)::Float64 = 0.001 * Dates.value(period)

"""
    seconds_since(t::DateTime, t0::DateTime)::Float64

Convert a DateTime to a float that is the number of seconds since the start of the
simulation. This is used to convert between the solver's inner float time, and the calendar.
"""
seconds_since(t::DateTime, t0::DateTime)::Float64 = seconds(t - t0)

"""
    datetime_since(t::Real, t0::DateTime)::DateTime

Convert a Real that represents the seconds passed since the simulation start to the nearest
DateTime. This is used to convert between the solver's inner float time, and the calendar.
"""
datetime_since(t::Real, t0::DateTime)::DateTime = t0 + Millisecond(round(1000 * t))

"""
    load_netcdf(table_path::String, table_type::Type{<:Table})::OrderedDict{Symbol, AbstractVector}

Load a table from a NetCDF file. The data is stored as multi-dimensional arrays, and
converted to a table for compatibility with the rest of the internals.
"""
function load_netcdf(
        table_path::String,
        table_type::Type{<:Table},
    )::OrderedDict{Symbol, AbstractVector}
    table = OrderedDict{Symbol, AbstractVector}()
    NCDataset(table_path) do ds
        names = fieldnames(table_type)
        data_varnames = filter(x -> !(String(x) in nc_dim_names), names)

        # Each table has a node_id dimension, some have priority and time dimensions
        node_id = timeseries_ids(ds)
        time_var = findcoord(ds, is_time_coord)
        priority_var = findcoord(ds, is_priority_coord)

        # Get the size of each dimension.
        # We treat missing dimensions as having length 1 for simplicity,
        # since repeating something once has no effect.
        # This also helps us when e.g. Delft-FEWS adds a time dimension of length 1
        # to variables that do not need it, like Basin / state.
        n_node_id = length(node_id)
        n_time = time_var === nothing ? 1 : length(time_var)
        n_priority = priority_var === nothing ? 1 : length(priority_var)

        # `repeat` allows us to expand dimensions to make it fit the tabular format.
        # The `inner` keyword is used to add a dimension before the array.
        # The `outer` keyword is used to add a dimension after the array.
        # Use nested repeat calls to add multiple dimensions on one side.

        # repeat (stations) to (stations, priority, time)
        table[:node_id] = repeat(repeat(node_id; outer = n_priority); outer = n_time)

        if priority_var !== nothing
            priority = Int32.(Array(priority_var))
            # repeat (priority) to (stations, priority, time)
            table[:demand_priority] = repeat(priority; inner = n_node_id, outer = n_time)
        end

        if time_var !== nothing
            time = DateTime.(Array(time_var))
            # repeat (time) to (stations, priority, time)
            table[:time] = repeat(repeat(time; inner = n_priority); inner = n_node_id)
        end

        n = n_node_id * n_time * n_priority
        for data_varname in data_varnames
            column_type = fieldtype(table_type, data_varname)
            if !haskey(ds, String(data_varname))
                # Optional columns can be left out, such as columns added in a newer version
                Missing <: column_type ||
                    error("Variable $data_varname not found in NetCDF file $table_path.")
                table[data_varname] = Vector{column_type}(missing, n)
                continue
            end
            var = ds[data_varname]
            # For most tables, each data variable has all dimensions of the table.
            # For "UserDemand / time", variables are either:
            # - (stations, priority, time) for demand
            # - (stations, time) for return_factor
            # - (stations) for min_level
            # So we have to repeat the 1D and 2D variables to fit the full table.
            # Note that Delft-FEWS also adds time to min_level.
            if table_type == Ribasim.Schema.UserDemand.Time
                if ndims(var) == 1
                    # repeat (stations) to (stations, priority, time)
                    arr = Array(var)
                    data = repeat(repeat(arr; outer = n_priority); outer = n_time)
                elseif ndims(var) == 2
                    # repeat (stations, time) to (stations, priority, time)
                    arr = vec(Array(var))
                    data = repeat(arr; outer = n_priority)
                else
                    data = Array(var)
                end
            else
                data = Array(var)
            end
            if column_type == Union{Missing, String}
                # NetCDF has no missing strings. Python writes them as empty strings, or as
                # NaN values if they are all missing.
                data = Union{Missing, String}[
                    x isa AbstractString && !isempty(x) ? String(x) : missing for x in data
                ]
            end
            table[data_varname] = vec(data)
        end

        # Drop rows where all data variables are missing (happens with NetCDF dense grids)
        mask = trues(n)
        for i in 1:n
            if all(name -> ismissing(table[name][i]), data_varnames)
                mask[i] = false
            end
        end
        for (name, col) in pairs(table)
            table[name] = col[mask]
        end
    end
    # check lengths, since OrderedDict does not validate them
    n = length(first(values(table)))
    for (name, col) in pairs(table)
        if length(col) != n
            error("Inconsistent lengths in NetCDF file $table_path for variable $name")
        end
    end

    return table
end

function check_attrib(var::CFVariable, attname::String, attval::String)::Bool
    if attname in NCDatasets.attribnames(var)
        return NCDatasets.attrib(var, attname) == attval
    end
    return false
end

function is_time_coord(var::CFVariable)::Bool
    check_attrib(var, "axis", "T") && return true
    check_attrib(var, "standard_name", "time") && return true
    NCDatasets.name(var) == "time" && return true
    return false
end

function is_node_id_coord(var::CFVariable)::Bool
    check_attrib(var, "cf_role", "timeseries_id") && return true
    NCDatasets.name(var) == "node_id" && return true
    return false
end

function is_priority_coord(var::CFVariable)::Bool
    check_attrib(var, "standard_name", "realization") && return true
    NCDatasets.name(var) == "realization" && return true
    return false
end

"Find coordinate variable based on some condition"
function findcoord(ds::NCDataset, f::Function)::Union{CFVariable, Nothing}
    # more generic NCDatasets.varbyattrib function
    for coord_var_name in keys(ds)
        coord_var = ds[coord_var_name]
        f(coord_var) && return coord_var
    end
    return nothing
end

"""
Get the variable by name or by cf_role attribute
Delft-FEWS uses `char station_id(stations, char_leng_id)`
"""
function timeseries_ids(ds::NCDataset)::Vector{Int32}
    id_var = findcoord(ds, is_node_id_coord)

    # Support NetCDF3 Char Matrix or anything that can convert to Vector{Int32}
    id_arr = Array(id_var)
    if eltype(id_arr) == Char && ndims(id_arr) == 2
        # strip nulls
        # assumes first dimension is the character length
        n_char, n_id = size(id_arr)
        id_vec = Vector{Int32}(undef, n_id)
        for i in 1:n_id
            for c in 1:n_char
                if id_arr[c, i] == '\0'
                    str = String(id_arr[1:(c - 1), i])
                    id_vec[i] = parse(Int32, str)
                    break
                elseif c == n_char
                    str = String(id_arr[:, i])
                    id_vec[i] = parse(Int32, str)
                end
            end
        end
        return id_vec
    else
        return id_arr
    end
end

"""
    load_data(db::DB, config::Config, nodetype::Symbol, kind::Symbol)::Union{NamedTuple, Nothing}

Load data from NetCDF files if available, otherwise the database.
Returns either a `NamedTuple` of Vectors or `nothing` if the data is not present.
"""
function load_data(
        db::DB,
        config::Config,
        table_type::Type{<:Table},
    )::Union{NamedTuple, Nothing}
    toml = getfield(config, :toml)
    section_name = snake_case(node_type(table_type))
    section = getproperty(toml, section_name)
    kind = table_name(table_type)
    sql_name = sql_table_name(table_type)

    path = hasproperty(section, kind) ? getproperty(section, kind) : nothing

    return if !isnothing(path)
        # the TOML specifies a file outside the database
        path = getproperty(section, kind)
        table_path = input_path(config, path)
        # check suffix and read with NCDatasets
        ext = lowercase(splitext(table_path)[2])
        if ext == ".nc"
            dict = load_netcdf(table_path, table_type)
            return typed_columntable(dict, table_type)
        else
            error("Unsupported file format: $table_path. Only '.nc' is supported.")
        end
    else
        if exists(db, sql_name)
            query = execute(prepare(db, "select * from $(esc_id(sql_name))"), (), strict = true)
            dict = OrderedDict{Symbol, AbstractVector}(pairs(columntable(query)))
            parse_time_strings!(dict, config.starttime)
            return typed_columntable(dict, table_type)
        else
            return nothing
        end
    end
end

"Parse SQLite time strings to DateTime in-place."
function parse_time_strings!(dict::OrderedDict{Symbol, AbstractVector}, starttime::DateTime)::Nothing
    if haskey(dict, :time)
        df = dateformat"yyyy-mm-dd HH:MM:SS.s"
        dict[:time] = [
            ismissing(val) ? DateTime(starttime) :
                DateTime(replace(val, r"(\.\d{3})\d+$" => s"\1"), df) for val in dict[:time]
        ]
    end
    return nothing
end

"""
    typed_columntable(table, ::Type{T})::NamedTuple

Convert a dict-like column table to a typed `NamedTuple` matching the field types of `T`.
Replaces columns whose element type doesn't match the schema in-place before constructing
the final NamedTuple.
"""
function typed_columntable(table, ::Type{T})::NamedTuple where {T <: Table}
    names_T = fieldnames(T)
    types_T = fieldtypes(T)
    n_row = isempty(table) ? 0 : length(first(values(table)))
    for (name, target_type) in zip(names_T, types_T)
        if !haskey(table, name)
            if Missing <: target_type
                table[name] = fill(missing, n_row)
            else
                throw(ArgumentError("Missing required column $(name) for table $(T)."))
            end
        end
        col = table[name]
        if eltype(col) !== target_type
            if !(Missing <: target_type) && any(ismissing, col)
                throw(ArgumentError("Missing values in required column $(name) for table $(T)."))
            end
            target = Vector{target_type}(undef, length(col))
            target .= col
            table[name] = target
        end
    end
    return NamedTuple{names_T}(ntuple(i -> table[names_T[i]], length(names_T)))
end

"""
    load_structvector(db::DB, config::Config, ::Type{T})::StructVector{T}

Load data from NetCDF files if available, otherwise the database.
Always returns a StructVector of the given struct type T, which is empty if the table is
not found. This function validates the schema, and enforces the required sort order.
"""
function load_structvector(
        db::DB,
        config::Config,
        ::Type{T},
    )::StructVector{T} where {T <: Table}
    nt = load_data(db, config, T)

    if nt === nothing
        return StructVector{T}(undef, 0)
    end

    table = sorted_table!(StructVector{T}(nt))
    valid_unique_rows(table) || error("Invalid $(sql_table_name(T)) table.")
    return table
end

"""
Compute the finite difference approximation of the vector `f` with respect to vector `x`.

Taking the derivative of an n-sized vector f, give us a n-1 sized derivative vector dfdx,
since the computed derivatives are located in between x_i and x_i+1.

Mapping these derivatives to an n-sized vector dfdx requires choosing a value at the lower bound (dfdx₀).

As default we use dfdx = const = dfdx[0] = dfdx[1] =  (f[2] - f[1]) / (x[2] - x[1]),
"""
function finite_difference(
        f::Vector{Float64},
        x::Vector{Float64},
        dfdx₀::Float64 = (f[2] - f[1]) / (x[2] - x[1]),
    )::Vector{Float64}
    dfdx = zeros(Float64, length(x))
    dfdx[1] = dfdx₀  # Set the first derivative value

    for i in 1:(length(x) - 1)
        Δf = f[i + 1] - f[i]
        Δx = x[i + 1] - x[i]
        dfdx[i + 1] = 2 * Δf / Δx - dfdx[i]
    end
    return dfdx
end

"""trapezoidal integration"""
function trapz_integrate(dfdx::Vector{Float64}, x::Vector{Float64})::Vector{Float64}
    n = length(dfdx)
    f = zeros(Float64, n)

    for i in 1:(n - 1)
        Δx = x[i + 1] - x[i]
        f[i + 1] = f[i] + 0.5 * (dfdx[i + 1] + dfdx[i]) * Δx
    end
    return f
end

"Determine all substances present in the input over multiple tables"
function get_substances(db::DB, config::Config)::OrderedSet{Symbol}
    # Hardcoded tracers
    substances = OrderedSet{Symbol}(Symbol.(instances(Substance.T)))
    for table in [
            Schema.Basin.ConcentrationState,
            Schema.Basin.Concentration,
            Schema.Basin.MassLoad,
            Schema.FlowBoundary.Concentration,
            Schema.LevelBoundary.Concentration,
            Schema.UserDemand.Concentration,
        ]
        data = load_structvector(db, config, table)
        for row in data
            push!(substances, Symbol(row.substance))
        end
    end
    return substances
end

"Set values in wide concentration matrix from a long input table."
function set_concentrations!(
        concentration,
        concentration_data,
        substances,
        node_ids::Vector{NodeID};
        concentration_column = :concentration,
    )
    for substance in unique(concentration_data.substance)
        data_sub = filter(row -> row.substance == substance, concentration_data)
        sub_idx = find_index(Symbol(substance), substances)
        for group in IterTools.groupby(row -> row.node_id, data_sub)
            first_row = first(group)
            value = getproperty(first_row, concentration_column)
            ismissing(value) && continue
            node_idx = findfirst(node_id -> node_id == first_row.node_id, node_ids)
            concentration[sub_idx, node_idx] = value
        end
    end
    return
end

function interpolate_basin_profile!(
        basin::Basin,
        profiles::StructVector{Schema.Basin.Profile},
    )
    areas = Vector{Vector{Float64}}()
    levels = Vector{Vector{Float64}}()
    storage = Vector{Vector{Float64}}()

    node_ids = Vector{Int32}()
    for (i, group) in enumerate(IterTools.groupby(row -> row.node_id, profiles))
        push!(node_ids, first(group).node_id)
        group_area = getproperty.(group, :area)
        group_level = getproperty.(group, :level)
        group_storage = getproperty.(group, :storage)

        # If there is no storage as input, we integrate A(h)
        if all(ismissing, group_storage)
            group_storage = trapz_integrate(group_area, group_level)
        end

        # We always differentiate storage with respect to level such that we can use invert_integral
        # We treat level-area and storage-level as independent relations.
        dS_dh = if ismissing(group_area[1])
            finite_difference(group_storage, group_level)
        else
            finite_difference(group_storage, group_level, group_area[1])
        end

        for j in 1:(length(dS_dh) - 1)
            if dS_dh[j + 1] < 0
                error(
                    (
                        "Invalid profile for $(basin.node_id[i]). The step from (h=$(group_level[j]), S=$(group_storage[j])) to (h=$(group_level[j + 1]), S=$(group_storage[j + 1])) implies a decreasing area compared to lower points in the profile, which is not allowed."
                    ),
                )
            end
        end

        # Left extension extrapolation is cheap equivalent of linear extrapolation for informative gradients
        # during the nonlinear solve for negative storage
        level_to_area = LinearInterpolation(
            dS_dh,
            group_level;
            extrapolation_left = ExtrapolationType.Extension,
            extrapolation_right = ConstantExtrapolation,
            cache_parameters = true,
        )

        # Left linear extrapolation for usable gradients by the nonlinear solver for negative storages
        # Right linear extrapolation corresponds with constant extrapolation of area
        try
            basin.storage_to_level[i] = invert_integral(
                level_to_area;
                extrapolation_left = ExtrapolationType.Linear,
                extrapolation_right = ExtrapolationType.Linear,
            )
        catch e
            error(
                "Failed to construct a storage to level interpolation for $(basin.node_id[i]): $(sprint(showerror, e))",
            )
        end

        if !all(ismissing, group_area)
            # if all data is present for area, we use it
            level_to_area = LinearInterpolation(
                group_area,
                group_level;
                extrapolation = ConstantExtrapolation,
                cache_parameters = true,
            )
        else
            # else the differentiated storage is used
            group_area = dS_dh
        end
        basin.level_to_area[i] = level_to_area

        push!(areas, group_area)
        push!(levels, group_level)
        push!(storage, group_storage)
    end

    return areas, levels, storage, node_ids
end
