"""Get the storage of a basin from its level."""
function get_storage_from_level(basin::Basin, state_idx::Int, level::AbstractFloat)::Float64
    level_to_area = basin.level_to_area[state_idx]
    return if level < level_to_area.t[1]
        0.0
    else
        integral(level_to_area, level)
    end
end

"""Compute the storages of the basins based on the water level of the basins."""
function get_storages_from_levels(basin::Basin, levels::AbstractVector)::Vector{Float64}
    errors = false
    state_length = length(levels)
    basin_length = length(basin.storage_to_level)
    if state_length != basin_length
        @error "Unexpected 'Basin / state' length." state_length basin_length
        errors = true
    end
    storages = zeros(state_length)

    for (i, level) in enumerate(levels)
        storage = get_storage_from_level(basin, i, level)
        bottom = first(basin_levels(basin, i))
        if level < bottom
            node_id = basin.node_id[i]
            @error "The initial level ($level) of $node_id is below the bottom ($bottom)."
            errors = true
        end
        storages[i] = storage
    end
    if errors
        error("Encountered errors while parsing the initial levels of basins.")
    end

    return storages
end

"""
Compute the level of a basin given its storage.
"""
function get_level_from_storage(basin::Basin, state_idx::Int, storage::T)::T where {T}
    return basin.storage_to_level[state_idx](storage)
end

"""
Compute the area of a basin given its storage.
"""
function get_area_from_storage(basin::Basin, state_idx::Int, storage::T)::T where {T}
    level = get_level_from_storage(basin, state_idx, storage)
    level_to_area = basin.level_to_area[state_idx]
    return level_to_area(level)
end

"""
Log an info message if a time series starts after the simulation start time,
meaning the first value is constant-extrapolated backward.
"""
function log_timeseries_backfilled(
        times::Vector{Float64},
        starttime::DateTime,
        node_id::NodeID,
        cyclic_time::Bool,
    )::Nothing
    if !cyclic_time && !isempty(times) && first(times) > 0
        first_time = datetime_since(first(times), starttime)
        @info "The input time series for $node_id starts at $first_time, which is after the simulation start time ($starttime). The first value is constant-extrapolated back to the start of the simulation."
    end
    return nothing
end

function get_scalar_interpolation(
        starttime::DateTime,
        time::AbstractVector,
        node_id::NodeID,
        param::Symbol;
        default_value::Float64 = 0.0,
        interpolation_type::Type{<:AbstractInterpolation} = ConstantInterpolation,
        cyclic_time::Bool = false,
    )::interpolation_type
    rows = searchsorted(time.node_id, node_id)
    parameter = getproperty(time, param)[rows]
    parameter = coalesce.(parameter, default_value)
    times = seconds_since.(time.time[rows], starttime)

    valid = valid_time_interpolation(times, parameter, node_id, cyclic_time)
    !valid && error("Invalid time series.")
    log_timeseries_backfilled(times, starttime, node_id, cyclic_time)
    return interpolation_type(
        parameter,
        times;
        extrapolation = cyclic_time ? Periodic : ConstantExtrapolation,
        cache_parameters = true,
    )
end

"""
Create a valid Qh ScalarLinearInterpolation.
Takes a node_id for validation logging, and a vector of level (h) and flow_rate (Q).
"""
function qh_interpolation(
        node_id::NodeID,
        level::Vector{Float64},
        flow_rate::Vector{Float64},
    )::CubicHermiteSpline
    errors = false
    n = length(level)
    if n < 2
        @error "At least two datapoints are needed." node_id n
        errors = true
    end
    Q0 = first(flow_rate)
    if Q0 != 0.0
        @error "The `flow_rate` must start at 0." node_id flow_rate = Q0
        errors = true
    end

    if any(diff(flow_rate) .< 0.0)
        @error "The `flow_rate` cannot decrease with increasing `level`." node_id
        errors = true
    end

    errors && error("Errors occurred when parsing $node_id.")

    # Make sure the smoothing is also correctly applied around the first level
    pushfirst!(level, first(level) - 1.0)
    pushfirst!(flow_rate, 0.0)

    return PCHIPInterpolation(
        flow_rate,
        level;
        extrapolation_left = ConstantExtrapolation,
        extrapolation_right = Linear,
        cache_parameters = true,
    )
end

"""
Find the index of element x in a sorted collection a.
Returns the index of x if it exists, or nothing if it doesn't.
If x occurs more than once, throw an error.
"""
function findsorted(a, x)::Union{Int, Nothing}
    r = searchsorted(a, x)
    return if isempty(r)
        nothing
    elseif length(r) == 1
        only(r)
    else
        error("Multiple occurrences of $x found.")
    end
end

"""
Get the current water level of a node ID.
The ID can belong to either a Basin, Junction or a LevelBoundary.
"""
function get_level(
        storage::Number,
        p::Parameters,
        node_id::NodeID,
        t::Number;
        force_evaluation::Bool = false,
    )::Number
    (; p_independent, p_mutable, current_basin_properties) = p
    (; basin) = p_independent
    (; storage_to_level) = basin

    return if node_id.is_basin
        if p_mutable.ad_active || force_evaluation
            if storage ≥ 0
                level = get_level_from_profile(basin, node_id.idx, storage)
                isnothing(level) ? storage_to_level[node_id.idx](storage) : level
            else
                # For negative storage mirror the Basin profile in the bottom
                2 * basin_bottom(basin, node_id) - storage_to_level[node_id.idx](-storage)
            end
        else
            current_basin_properties.current_level[node_id.idx]
        end
    elseif node_id.type == NodeType.LevelBoundary
        # Not cached, since multiple flows can evaluate the level of the same LevelBoundary
        # in parallel
        itp = p_independent.level_boundary.level[node_id.idx]
        itp(interpolation_time(itp, p, t))
    elseif node_id.type == NodeType.Terminal
        # Terminal is like a bottomless pit.
        # A level at -Inf ensures we don't hit `max_downstream_level` reduction factors.
        -Inf
    elseif node_id.is_routed
        # A Junction node is only downstream of connector nodes. Like Terminal it does not
        # limit the flow, and its inflow is passed on regardless of the level downstream.
        -Inf
    else
        error("Node ID $node_id is not a Basin, Junction, LevelBoundary or Terminal.")
    end
end

function get_area(
        level::Number,
        p::Parameters,
        node_id::NodeID,
    )
    @assert node_id.is_basin
    (; p_independent, current_basin_properties, p_mutable) = p
    (; level_to_area) = p_independent.basin
    return if p_mutable.ad_active
        area = get_area_from_profile(p_independent.basin, node_id.idx, level)
        isnothing(area) ? level_to_area[node_id.idx](level) : area
    else
        current_basin_properties.current_area[node_id.idx]
    end
end

"Return the bottom elevation of the Basin `node_id`"
function basin_bottom(basin::Basin, node_id::NodeID)::Float64
    @assert node_id.is_basin "$node_id is not a Basin"
    # the first level in the level(storage) vector represents the bottom
    return first(basin_levels(basin, node_id.idx))
end

"""
Replace the truth states in the logic mapping which contain wildcards with
all possible explicit truth states.
"""
function expand_logic_mapping(
        logic_mapping::Vector{OrderedDict{String, String}},
        node_ids::Vector{NodeID},
    )::Vector{OrderedDict{Vector{Bool}, String}}
    logic_mapping_expanded =
        [OrderedDict{Vector{Bool}, String}() for _ in eachindex(node_ids)]
    pattern = r"^[TF\*]+$"

    for node_id in node_ids
        for truth_state in keys(logic_mapping[node_id.idx])
            if !occursin(pattern, truth_state)
                error(
                    "Truth state \'$truth_state\' contains illegal characters or is empty.",
                )
            end

            control_state = logic_mapping[node_id.idx][truth_state]
            n_wildcards = count(==('*'), truth_state)

            substitutions = if n_wildcards > 0
                substitutions = Iterators.product(fill([true, false], n_wildcards)...)
            else
                [nothing]
            end

            # Loop over all substitution sets for the wildcards
            for substitution in substitutions
                truth_state_new = Bool[]
                s_index = 0

                # If a wildcard is found replace it, otherwise take the old truth value
                for truth_value in truth_state
                    if truth_value == '*'
                        s_index += 1
                        push!(truth_state_new, substitution[s_index])
                    else
                        push!(truth_state_new, truth_value == 'T')
                    end
                end

                if haskey(logic_mapping_expanded[node_id.idx], truth_state_new)
                    control_state_existing =
                        logic_mapping_expanded[node_id.idx][truth_state_new]
                    control_states = sort([control_state, control_state_existing])
                    msg = "Multiple control states found for $node_id for truth state `$(convert_truth_state(truth_state_new))`: $control_states."
                    @assert control_state_existing == control_state msg
                else
                    logic_mapping_expanded[node_id.idx][truth_state_new] = control_state
                end
            end
        end
    end
    return logic_mapping_expanded
end

"""
Function that goes smoothly from 0 to 1 in the interval [0,threshold],
and is constant outside this interval.
"""
function reduction_factor(x::T, threshold::Real)::T where {T <: Real}
    return if x < 0
        zero(T)
    elseif x < threshold
        x_scaled = x / threshold
        (-2 * x_scaled + 3) * x_scaled^2
    else
        one(T)
    end
end

"""
The product of the level based reduction factors of a TabulatedRatingCurve: one for the
level difference and one for `max_downstream_level`. Shared by the physical layer and
allocation.
"""
function level_reduction_factor(
        tabulated_rating_curve::TabulatedRatingCurve,
        node_id::NodeID,
        h_a::Number,
        h_b::Number,
        level_difference_threshold::Number,
    )::Number
    max_downstream_level = tabulated_rating_curve.max_downstream_level[node_id.idx]
    factor = reduction_factor(h_a - h_b, level_difference_threshold)
    factor *= reduction_factor(max_downstream_level - h_b, level_difference_threshold)
    return factor
end

"""
The product of the level based reduction factors of a Pump or Outlet: for `min_upstream_level`,
for `max_downstream_level` and, for an Outlet, for the level difference. Shared by the physical
layer and allocation.
"""
function level_reduction_factor(
        node::Union{Pump, Outlet},
        src_level::Number,
        dst_level::Number,
        min_upstream_level::Number,
        max_downstream_level::Number,
        level_difference_threshold::Number,
    )::Number
    factor =
        reduction_factor(src_level - min_upstream_level, level_difference_threshold) *
        reduction_factor(max_downstream_level - dst_level, level_difference_threshold)
    return if node isa Outlet
        reduction_factor(src_level - dst_level, level_difference_threshold) * factor
    else
        factor
    end
end

function get_low_storage_factor(
        storage::Number,
        p::Parameters,
        id::NodeID,
    )
    (; p_mutable, p_independent, current_basin_properties) = p
    p_mutable.skip_low_storage_factor && return one(eltype(storage))
    return if id.is_basin
        if p_mutable.ad_active
            low_storage_factor(storage, p_independent.basin, id.idx)
        else
            current_basin_properties.current_low_storage_factor[id.idx]
        end
    else
        one(eltype(storage))
    end
end

"""
The depth of water that an empty Basin keeps: 1% of `depth_threshold`, so 1 mm by default.

The low storage factor reaches 0 at this depth rather than at the bottom, so a Basin that
empties levels off at a small positive storage instead of approaching zero. Otherwise the
floating point rounding of the storage, which is computed from cumulative flows, can make an
empty Basin slightly negative, which the solver has to reject.
"""
low_storage_reserve_depth(depth_threshold::Real) = 0.01 * depth_threshold

"""
The factor with which outflows of Basin `i` are reduced at the given storage. It goes
smoothly from 0 at the reserve storage to 1 at the low storage threshold, see
`low_storage_reserve_depth` and `depth_threshold`.
"""
function low_storage_factor(storage::T, basin::Basin, i::Int)::T where {T <: Real}
    reserve = basin.low_storage_reserve[i]
    return reduction_factor(storage - reserve, basin.low_storage_threshold[i] - reserve)
end

"""
For resistance nodes, give a reduction factor based on the upstream node
as defined by the flow direction.
"""
function low_storage_factor_resistance_node(
        s_a::Number,
        s_b::Number,
        p::Parameters,
        q::Number,
        inflow_id::NodeID,
        outflow_id::NodeID,
    )
    return if q > 0
        get_low_storage_factor(s_a, p, inflow_id)
    else
        get_low_storage_factor(s_b, p, outflow_id)
    end
end

function has_primary_network(allocation::Allocation)::Bool
    return if !is_active(allocation)
        false
    else
        first(allocation.subnetwork_ids) == 1
    end
end

function is_primary_network(subnetwork_id::Int32)::Bool
    return subnetwork_id == 1
end

function get_all_demand_priorities(db::DB, config::Config)::Vector{Int32}
    demand_priorities = OrderedSet{Int32}()
    is_valid = true

    for table_type in table_types
        if !hasfield(table_type, :demand_priority)
            continue
        end

        data = load_structvector(db, config, table_type)
        demand_priority_default = schema_default(Schema.UserDemand.Static, Val(:demand_priority))
        demand_priority_col = data.demand_priority
        demand_priority_col = Int32.(coalesce.(demand_priority_col, demand_priority_default))
        if valid_demand_priorities(demand_priority_col, config.experimental.allocation)
            union!(demand_priorities, demand_priority_col)
        else
            is_valid = false
            table_name = sql_table_name(table_type)
            @error "Missing demand_priority parameter(s) for a $table_name node in the allocation problem."
        end
    end
    if is_valid
        return sort(collect(demand_priorities))
    else
        error("Missing demand priority parameter(s).")
    end
end

const control_type_mapping = OrderedDict{NodeType.T, ContinuousControlType.T}(
    NodeType.PidControl => ContinuousControlType.PID,
    NodeType.ContinuousControl => ContinuousControlType.Continuous,
)

function set_control_type!(node::AbstractParameterNode, graph::MetaGraph)::Nothing
    (; control_type, control_mapping) = node

    errors = false

    for node_id in node.node_id
        control_inneighbors =
            collect(inneighbor_labels_type(graph, node_id, LinkType.control))
        # FlowDemand acts directly in the physical layer or allocation, not control
        filter!(node_id -> node_id.type != NodeType.FlowDemand, control_inneighbors)

        control_type[node_id.idx] = if length(control_inneighbors) == 1
            control_inneighbor = only(control_inneighbors)
            get(control_type_mapping, control_inneighbor.type, ContinuousControlType.None)
        elseif length(control_inneighbors) > 1
            @error "$node_id has more than 1 control inneighbors."
            errors = true
            ContinuousControlType.None
        else
            ContinuousControlType.None
        end
    end

    errors && error("Errors encountered when parsing control type of $(typeof(node)).")

    return nothing
end

inflow_link(graph, node_id)::LinkMetadata = graph[inflow_id(graph, node_id), node_id]
outflow_link(graph, node_id)::LinkMetadata = graph[node_id, outflow_id(graph, node_id)]


"""
Convert a truth state in terms of a BitVector or Vector{Bool} into a string of 'T' and 'F'
"""
function convert_truth_state(boolean_vector)::String
    return String(UInt8.(ifelse.(boolean_vector, 'T', 'F')))
end

function NodeID(type::Symbol, value::Integer, p_independent::ParametersIndependent)::NodeID
    node_type = NodeType.T(type)
    node = getfield(p_independent, snake_case(type))
    idx = searchsortedfirst(node.node_id, NodeID(node_type, value, 0))
    return NodeID(node_type, value, idx)
end

function set_discrete_controlled_target_refs!(p_independent::ParametersIndependent)
    (;
        tabulated_rating_curve,
        linear_resistance,
        manning_resistance,
        pump,
        outlet,
        pid_control,
    ) = p_independent
    set_discrete_controlled_target_refs!(tabulated_rating_curve)
    set_discrete_controlled_target_refs!(linear_resistance)
    set_discrete_controlled_target_refs!(manning_resistance)
    set_discrete_controlled_target_refs!(pump)
    set_discrete_controlled_target_refs!(outlet)
    set_discrete_controlled_target_refs!(pid_control)
    return nothing
end

function set_discrete_controlled_target_refs!(
        node::AbstractParameterNode
    )
    (; control_mapping) = node

    for ((node_id, _), control_state_update) in control_mapping
        (; idx) = node_id

        (; scalar_update, itp_update_constant, itp_update_linear, itp_update_lookup) =
            control_state_update

        # References to scalar parameters
        for (i, parameter_update) in enumerate(scalar_update)
            field = getfield(node, parameter_update.name)
            scalar_update[i] = @set parameter_update.ref = Ref(field, idx)
        end

        # References to constant interpolation parameters
        for (i, parameter_update) in enumerate(itp_update_constant)
            field = getfield(node, parameter_update.name)
            itp_update_constant[i] = @set parameter_update.ref = Ref(field, idx)
        end

        # References to linear interpolation parameters
        for (i, parameter_update) in enumerate(itp_update_linear)
            field = getfield(node, parameter_update.name)
            itp_update_linear[i] = @set parameter_update.ref = Ref(field, idx)
        end

        # References to index interpolation parameters
        for (i, parameter_update) in enumerate(itp_update_lookup)
            field = getfield(node, parameter_update.name)
            itp_update_lookup[i] = @set parameter_update.ref = Ref(field, idx)
        end
    end

    return nothing
end

"""
Collect the control mappings of all controllable nodes in
the DiscreteControl object for easy access
"""
function collect_control_mappings!(p_independent::ParametersIndependent)::Nothing
    (; control_mappings) = p_independent.discrete_control

    for node_type in instances(NodeType.T)
        node_type == NodeType.Terminal && continue
        node_type == NodeType.Observation && continue
        node = getfield(p_independent, snake_case(node_type))
        if hasfield(typeof(node), :control_mapping)
            control_mappings[node_type] = node.control_mapping
        end
    end
    return
end

function basin_levels(basin::Basin, state_idx::Int)
    return basin.level_to_area[state_idx].t
end

function basin_areas(basin::Basin, state_idx::Int)
    return basin.level_to_area[state_idx].u
end

"Get the area at the top of the profile"
get_fixed_area(basin::Basin, state_idx::Int) = basin_areas(basin, state_idx)[end]

"""
The function f(x) = sign(x)*√(|x|) where for |x|<threshold a
polynomial is used so that the function is still differentiable
but the derivative is bounded at x = 0.
"""
function relaxed_root(x, threshold)
    return if abs(x) < threshold
        1 / 4 * (x / sqrt(threshold)) * (5 - (x / threshold)^2)
    else
        sign(x) * sqrt(abs(x))
    end
end

# Overloads for SparseConnectivityTracer
reduction_factor(x::GradientTracer, ::Real) = x
low_storage_factor_resistance_node(::Number, ::Number, ::Parameters, q::GradientTracer, ::NodeID, ::NodeID) = q
relaxed_root(x::GradientTracer, threshold::Real) = x
get_level(storage::GradientTracer, ::Parameters, ::NodeID, ::Number; kwargs...) = storage

function get_ns_flow_horizontal(nodes::NamedTuple)
    (;
        pump,
        outlet,
        tabulated_rating_curve,
        linear_resistance,
        manning_resistance,
        user_demand,
    ) = nodes
    return [
        length(pump),
        length(outlet),
        length(tabulated_rating_curve),
        length(linear_resistance),
        length(manning_resistance),
        mapreduce(length, +, user_demand.inflow_links; init = 0), # user_demand inflow
        length(user_demand), # user_demand outflow
    ]
end

function get_ns_flow_vertical(nodes::NamedTuple)
    return [
        length(nodes.basin), # evaporation
        length(nodes.basin), # infiltration
    ]
end

get_n_flow(nodes::NamedTuple) = sum(get_ns_flow_horizontal(nodes)) + sum(get_ns_flow_vertical(nodes))

function count_flow_ranges(nodes::Union{NamedTuple, ParametersIndependent})::FlowTuple
    ns_flow_horizontal = get_ns_flow_horizontal(nodes)
    ns_flow_vertical = get_ns_flow_vertical(nodes)

    horizontal = cvector_axes_from_lengths(
        state_horizontal_flow_components,
        ns_flow_horizontal,
    )
    vertical = cvector_axes_from_lengths(
        state_vertical_flow_components,
        ns_flow_vertical
    )
    return concatenate_axes((; horizontal), (; vertical))
end

"Create the axis of the state vector"
function count_state_ranges(nodes::Union{NamedTuple, ParametersIndependent})::RibasimStateTuple
    flow_ranges = count_flow_ranges(nodes)
    return concatenate_axes(
        (; flow = flow_ranges),
        (; pid_integral = 1:length(nodes.pid_control)),
    )
end

function set_flow_ids!(inflow_id, outflow_id, node::AbstractParameterNode)
    inflow_id .= [link.link[1] for link in node.inflow_link]
    outflow_id .= [link.link[2] for link in node.outflow_link]
    return nothing
end

function set_flow_ids!(inflow_id, outflow_id, user_demand::UserDemand)
    inflow_id .= [link.link[1] for link in vcat(user_demand.inflow_links...)]
    outflow_id .= [link.link[2] for link in user_demand.outflow_link]
    return nothing
end

function set_flow_ids!(inflow_id, outflow_id, basin::Basin)
    (; node_id) = basin
    inflow_id.evaporation .= node_id
    inflow_id.infiltration .= node_id
    outflow_id .= NodeID(NodeType.Terminal, 0, 0)
    return nothing
end

function get_flow_ids(nodes::NamedTuple, flow_ranges::FlowTuple)
    (;
        pump,
        outlet,
        tabulated_rating_curve,
        linear_resistance,
        manning_resistance,
        user_demand,
        basin,
    ) = nodes
    n_flows = get_n_flow(nodes)
    dummy_node = NodeID(:Terminal, 0, 0)

    inflow_id = CVector(fill(dummy_node, n_flows), flow_ranges)
    outflow_id = CVector(fill(dummy_node, n_flows), flow_ranges)
    state_id = CVector(fill(dummy_node, n_flows), flow_ranges)

    set_flow_ids!(inflow_id.horizontal.pump, outflow_id.horizontal.pump, pump)
    set_flow_ids!(inflow_id.horizontal.outlet, outflow_id.horizontal.outlet, outlet)
    set_flow_ids!(inflow_id.horizontal.tabulated_rating_curve, outflow_id.horizontal.tabulated_rating_curve, tabulated_rating_curve)
    set_flow_ids!(inflow_id.horizontal.linear_resistance, outflow_id.horizontal.linear_resistance, linear_resistance)
    set_flow_ids!(inflow_id.horizontal.manning_resistance, outflow_id.horizontal.manning_resistance, manning_resistance)
    set_flow_ids!(inflow_id.horizontal.user_demand_inflow, outflow_id.horizontal.user_demand_outflow, user_demand)
    set_flow_ids!(inflow_id.vertical, outflow_id.vertical, basin)

    # The UserDemand node itself is the outflow of its inflow state and the inflow of its outflow state
    outflow_id.horizontal.user_demand_inflow .=
        [node_id for (node_id, links) in zip(user_demand.node_id, user_demand.inflow_links) for _ in links]
    inflow_id.horizontal.user_demand_outflow .= user_demand.node_id

    state_id.horizontal.pump .= pump.node_id
    state_id.horizontal.outlet .= outlet.node_id
    state_id.horizontal.tabulated_rating_curve .= tabulated_rating_curve.node_id
    state_id.horizontal.linear_resistance .= linear_resistance.node_id
    state_id.horizontal.manning_resistance .= manning_resistance.node_id
    state_id.horizontal.user_demand_inflow .=
        [node_id for (node_id, links) in zip(user_demand.node_id, user_demand.inflow_links) for _ in links]
    state_id.horizontal.user_demand_outflow .= user_demand.node_id
    state_id.vertical.evaporation .= basin.node_id
    state_id.vertical.infiltration .= basin.node_id

    return inflow_id, outflow_id, state_id
end

"""
The node a state belongs to. `state_id` only covers the flow states, the PID integral
states that follow them belong to the PidControl nodes.
"""
function get_state_node_id(p_independent::ParametersIndependent, state_idx::Int)::NodeID
    (; state_id, state_ranges, pid_control) = p_independent
    return if state_idx in state_ranges.pid_integral
        pid_control.node_id[state_idx - first(state_ranges.pid_integral) + 1]
    else
        state_id[state_idx]
    end
end

"""
The incidence matrix M of the flows: -1 for the Basin a flow comes from, +1 for the Basin it goes to,
and the routing weights for the Basins a flow reaches via Junction nodes, see `set_routing!`.
"""
function get_incidence_matrix(
        inflow_id::FlowCVector{NodeID},
        outflow_id::FlowCVector{NodeID},
        routed_basins::Vector{Vector{Tuple{Int, Float64}}},
    )::SparseMatrixCSC
    n_flow = length(inflow_id)
    n_basin = length(inflow_id.vertical.evaporation)
    incidence_matrix = spzeros(Float64, n_basin, n_flow)

    for flow_idx in 1:n_flow
        in_id = inflow_id[flow_idx]
        out_id = outflow_id[flow_idx]

        in_id.is_basin && (incidence_matrix[in_id.idx, flow_idx] = -1.0)
        out_id.is_basin && (incidence_matrix[out_id.idx, flow_idx] = 1.0)
        for (basin_idx, weight) in routed_basins[flow_idx]
            incidence_matrix[basin_idx, flow_idx] += weight
        end
    end
    return incidence_matrix
end

"""
Set the routing weights of the Junction subgraphs: the flow over each routed link (see `Junction.routed_links`)
and the total inflow of each Junction node as a weighted sum of the flows that enter the subgraphs
(the states of connector nodes and UserDemand outflows, and the FlowBoundary flows), with the
inflows of the UserDemand nodes in the subgraphs subtracted. The weights are products of the
fractions along the way, and are constant since the fractions are.

Returns per flow state and per FlowBoundary the Basins they flow into via Junction nodes, with
the weights, and the indices of the flow states that have such Basins.
"""
function set_routing!(nodes::NamedTuple, flow_ranges::FlowTuple)
    (; junction, user_demand, flow_boundary) = nodes
    (;
        inflow_links,
        inflow_link_idx,
        outflow_link_idx,
        fraction,
        link_weights,
        inflow_weights,
        routed_links,
        user_demand_id,
        routed_subgraphs,
    ) = junction
    n_flow = get_n_flow(nodes)
    routed_basins = [Tuple{Int, Float64}[] for _ in 1:n_flow]
    routed_basins_boundary = [Tuple{Int, Float64}[] for _ in flow_boundary.node_id]
    isempty(junction.routed_ids) && return routed_basins, Int[], routed_basins_boundary

    # The flow state of a node that flows into a Junction node
    function entry_state_idx(id::NodeID)::Int
        return if id.type == NodeType.UserDemand
            flow_ranges.horizontal.user_demand_outflow[id.idx]
        else
            flow_ranges.horizontal[node_type_map[id.type]][id.idx]
        end
    end
    user_demand_inflow_idx(id::NodeID) =
        flow_ranges.horizontal.user_demand_inflow[user_demand.inflow_link_offsets[id.idx] + 1]

    link_state = [Dict{Int, Float64}() for _ in routed_links]
    link_boundary = [Dict{Int, Float64}() for _ in routed_links]
    # The subgraphs are in topological order, so the weights of the links into a Junction node are known
    for subgraph in routed_subgraphs, id in subgraph
        id.is_routed || continue
        state = Dict{Int, Float64}()
        boundary = Dict{Int, Float64}()
        for (link, idx) in zip(inflow_links[id.idx], inflow_link_idx[id.idx])
            if iszero(idx)
                source_id = link.link[1]
                if source_id.type == NodeType.FlowBoundary
                    boundary[source_id.idx] = get(boundary, source_id.idx, 0.0) + 1.0
                else
                    state_idx = entry_state_idx(source_id)
                    state[state_idx] = get(state, state_idx, 0.0) + 1.0
                end
            else
                mergewith!(+, state, link_state[idx])
                mergewith!(+, boundary, link_boundary[idx])
            end
        end
        inflow_weights[id.idx] = RoutingWeights(state, boundary)

        # The UserDemand abstracts before the remainder is divided over the outflow links
        remainder = copy(state)
        if user_demand_id[id.idx].type == NodeType.UserDemand
            state_idx = user_demand_inflow_idx(user_demand_id[id.idx])
            remainder[state_idx] = get(remainder, state_idx, 0.0) - 1.0
        end
        for (idx, link_fraction) in zip(outflow_link_idx[id.idx], fraction[id.idx])
            iszero(idx) && continue
            link_state[idx] = Dict(k => link_fraction * v for (k, v) in remainder)
            link_boundary[idx] = Dict(k => link_fraction * v for (k, v) in boundary)
            link_weights[idx] = RoutingWeights(link_state[idx], link_boundary[idx])
        end
    end

    # The Basins that the routed links flow into
    basin_state = [Dict{Int, Float64}() for _ in 1:n_flow]
    basin_boundary = [Dict{Int, Float64}() for _ in flow_boundary.node_id]
    for (idx, link) in enumerate(routed_links)
        target_id = link.link[2]
        target_id.is_basin || continue
        for (state_idx, weight) in link_state[idx]
            basin_state[state_idx][target_id.idx] = get(basin_state[state_idx], target_id.idx, 0.0) + weight
        end
        for (boundary_idx, weight) in link_boundary[idx]
            basin_boundary[boundary_idx][target_id.idx] = get(basin_boundary[boundary_idx], target_id.idx, 0.0) + weight
        end
    end
    for flow_idx in 1:n_flow
        routed_basins[flow_idx] = sort!([(k, v) for (k, v) in basin_state[flow_idx] if !iszero(v)])
    end
    for boundary_idx in eachindex(flow_boundary.node_id)
        routed_basins_boundary[boundary_idx] = sort!([(k, v) for (k, v) in basin_boundary[boundary_idx] if !iszero(v)])
    end
    routed_flow_idxs = findall(!isempty, routed_basins)
    return routed_basins, routed_flow_idxs, routed_basins_boundary
end

"""
Check whether any storages are negative given the state u.
"""
function isoutofdomain(u, p, t)
    set_current_storage!(p, u.flow, t)
    return any(<(0), p.current_basin_properties.current_storage)
end

function get_demand(user_demand, id, demand_priority_idx, t)::Float64
    (; demand_from_timeseries, demand_interpolation, demand) = user_demand
    return if demand_from_timeseries[id.idx]
        demand_interpolation[id.idx][demand_priority_idx](t)
    else
        demand[id.idx, demand_priority_idx]
    end
end

"""
Estimate the minimum reduction factor achieved over the last time step by
estimating the lowest storage achieved over the last time step. To make sure
it is an underestimate of the minimum, 2low_storage_threshold is subtracted from this lowest storage.
This is done to not be too strict in clamping the flow in the limiter
"""
function min_low_storage_factor(
        storage_now::AbstractVector{T},
        storage_prev,
        basin,
        id,
    ) where {T}
    return if id.is_basin
        low_storage_threshold = basin.low_storage_threshold[id.idx]
        low_storage_factor(
            min(storage_now[id.idx], storage_prev[id.idx]) - 2low_storage_threshold,
            basin,
            id.idx,
        )
    else
        one(T)
    end
end

"""
Wrap the data of a SubArray into a Vector.

This function is labeled unsafe because it will crash if pointer is not a valid memory
address to data of the requested length, and it will not prevent the input array A from
being freed.
"""
function unsafe_array(
        A::SubArray{Float64, 1, Vector{Float64}, Tuple{UnitRange{Int64}}, true},
    )::Vector{Float64}
    return GC.@preserve A unsafe_wrap(Array, pointer(A), length(A))
end

"""
Add the flows of a flow component to the Basins they flow out of or into,
see `aggregate_flows!`.
"""
function aggregate_link_flows!(
        aggregate::AbstractVector,
        flows,
        inflow_ids,
        outflow_ids,
        do_inflows::Bool,
        do_outflows::Bool,
        weight::Number,
    )
    for (flow_, id_in, id_out) in zip(flows, inflow_ids, outflow_ids)
        positive_flow = (flow_ > 0)

        if id_in.is_basin && ((!positive_flow && do_inflows) || (positive_flow && do_outflows))
            aggregate[id_in.idx] -= weight * flow_
        end

        if id_out.is_basin && ((positive_flow && do_inflows) || (!positive_flow && do_outflows))
            aggregate[id_out.idx] += weight * flow_
        end
    end
    return nothing
end

function aggregate_flows!(
        aggregate::AbstractVector,
        flow::FlowCVector,
        p_independent::ParametersIndependent;
        do_inflows::Bool = true,
        do_outflows::Bool = true,
        do_horizontal_flows::Bool = true,
        do_vertical_flows::Bool = true,
        weight::Number = true,
        from_zero::Bool = true,
        positive_vertical_forcing::Union{ExactVerticalFlowCVector, Nothing} = nothing,
        boundary_flow::Union{Vector{Float64}, Nothing} = nothing
    )
    (; flow_boundary, inflow_id, outflow_id, routed_basins, routed_flow_idxs, routed_basins_boundary) = p_independent

    from_zero && (aggregate .= 0)

    if do_horizontal_flows
        aggregate_link_flows!(
            aggregate, flow.horizontal, inflow_id.horizontal, outflow_id.horizontal,
            do_inflows, do_outflows, weight,
        )
        # The flows that reach Basins via Junction nodes
        for flow_idx in routed_flow_idxs
            flow_ = flow[flow_idx]
            positive_flow = (flow_ > 0)
            ((positive_flow && do_inflows) || (!positive_flow && do_outflows)) || continue
            for (basin_idx, routing_weight) in routed_basins[flow_idx]
                aggregate[basin_idx] += weight * routing_weight * flow_
            end
        end
    end

    if do_horizontal_flows && do_inflows && !isnothing(boundary_flow)
        for idx in eachindex(flow_boundary.node_id)
            downstream_id = flow_boundary.outflow_link[idx].link[2]
            if downstream_id.is_routed
                for (basin_idx, routing_weight) in routed_basins_boundary[idx]
                    aggregate[basin_idx] += routing_weight * boundary_flow[idx]
                end
            elseif downstream_id.is_basin
                aggregate[downstream_id.idx] += boundary_flow[idx]
            end
        end
    end

    if do_vertical_flows
        if do_inflows && !isnothing(positive_vertical_forcing)
            (; precipitation, drainage, surface_runoff) = positive_vertical_forcing
            @. aggregate += weight * (precipitation + drainage + surface_runoff)
        end
        if do_outflows
            @. aggregate -= weight * (flow.vertical.evaporation + flow.vertical.infiltration)
        end
    end
    return nothing
end

"""
Find the index of a symbol in an ordered set using iteration.

This replaces `findfirst(==(x), s)` which triggered this depwarn:
> indexing is deprecated for OrderedSet, please rewrite your code to use iteration
"""
function find_index(x::Symbol, s::OrderedSet{Symbol})
    for (i, s) in enumerate(s)
        s === x && return i
    end
    error(lazy"$x not found in $s.")
end

function get_timeseries_tstops(
        p_independent::ParametersIndependent,
        t_end::Float64,
    )::Vector{Vector{Float64}}
    (;
        basin,
        flow_boundary,
        flow_demand,
        level_boundary,
        level_demand,
        pid_control,
        pump,
        outlet,
        tabulated_rating_curve,
        user_demand,
        discrete_control,
        do_concentration,
    ) = p_independent
    tstops = Vector{Float64}[]

    # For nodes that have multiple timeseries associated with them defined in the same table
    # (e.g. multiple Basin forcings and multiple PID terms)
    # only one timeseries is used as all timeseries use the same timesteps
    get_timeseries_tstops!(tstops, t_end, basin.forcing.precipitation)
    get_timeseries_tstops!(tstops, t_end, flow_boundary.flow_rate)
    get_timeseries_tstops!(tstops, t_end, level_boundary.level)
    get_timeseries_tstops!.(Ref(tstops), t_end, flow_demand.demand_interpolation)
    get_timeseries_tstops!.(Ref(tstops), t_end, level_demand.min_level)
    get_timeseries_tstops!.(Ref(tstops), t_end, level_demand.max_level)
    get_timeseries_tstops!(tstops, t_end, pid_control.target)
    get_timeseries_tstops!(
        tstops,
        t_end,
        tabulated_rating_curve.current_interpolation_index,
    )
    get_timeseries_tstops!(tstops, t_end, user_demand.return_factor)
    get_timeseries_tstops!(tstops, t_end, user_demand.max_flow_rate)
    for row in user_demand.demand_interpolation
        get_timeseries_tstops!(tstops, t_end, row)
    end
    for compound_variables in discrete_control.compound_variables
        for compound_variable in compound_variables
            get_timeseries_tstops!(tstops, t_end, compound_variable.threshold_high)
        end
    end

    # Pump and Outlet transient flow rate and bounds
    # time_dependent_flow_rate may have undef elements (nodes with static flow rates)
    get_timeseries_tstops_assigned!(tstops, t_end, pump.time_dependent_flow_rate)
    get_timeseries_tstops_assigned!(tstops, t_end, outlet.time_dependent_flow_rate)
    get_timeseries_tstops!(tstops, t_end, pump.min_flow_rate)
    get_timeseries_tstops!(tstops, t_end, pump.max_flow_rate)
    get_timeseries_tstops!(tstops, t_end, pump.min_upstream_level)
    get_timeseries_tstops!(tstops, t_end, pump.max_downstream_level)
    get_timeseries_tstops!(tstops, t_end, outlet.min_flow_rate)
    get_timeseries_tstops!(tstops, t_end, outlet.max_flow_rate)
    get_timeseries_tstops!(tstops, t_end, outlet.min_upstream_level)
    get_timeseries_tstops!(tstops, t_end, outlet.max_downstream_level)

    if do_concentration
        (; concentration_data) = basin
        get_concentration_tstops!(tstops, t_end, concentration_data.concentration_drainage.itp)
        get_concentration_tstops!(tstops, t_end, concentration_data.concentration_precipitation.itp)
        get_concentration_tstops!(tstops, t_end, concentration_data.concentration_surface_runoff.itp)
        get_concentration_tstops!(tstops, t_end, concentration_data.loads.itp)
        get_concentration_tstops!(tstops, t_end, flow_boundary.concentration_itp)
        get_concentration_tstops!(tstops, t_end, level_boundary.concentration_itp)
        get_concentration_tstops!(tstops, t_end, user_demand.concentration_itp)
    end

    return tstops
end

"""
The tstops from the concentrations per node and substance, so that the concentrations are
constant over a timestep. Nearly all concentrations are constant, and don't add any tstops.
"""
function get_concentration_tstops!(
        tstops::Vector{Vector{Float64}},
        t_end::Float64,
        concentration_itp::Vector{Vector{ScalarConstantInterpolation}},
    )::Nothing
    for itp_node in concentration_itp, itp in itp_node
        all(==(first(itp.u)), itp.u) || push!(tstops, get_timeseries_tstops(itp, t_end))
    end
    return nothing
end

function get_timeseries_tstops!(
        tstops::Vector{Vector{Float64}},
        t_end::Float64,
        interpolations::AbstractArray{<:AbstractInterpolation},
    )::Nothing
    for itp in interpolations
        push!(tstops, get_timeseries_tstops(itp, t_end))
    end
    return nothing
end

"""
Like `get_timeseries_tstops!`, but skips unassigned elements in the vector.
This is needed for vectors initialized with `undef` where only some elements are set
(e.g. `Pump.time_dependent_flow_rate` which is only assigned for nodes with transient data).
"""
function get_timeseries_tstops_assigned!(
        tstops::Vector{Vector{Float64}},
        t_end::Float64,
        interpolations::AbstractArray{<:AbstractInterpolation},
    )::Nothing
    for i in eachindex(interpolations)
        if isassigned(interpolations, i)
            push!(tstops, get_timeseries_tstops(interpolations[i], t_end))
        end
    end
    return nothing
end

function get_timeseries_tstops(itp::AbstractInterpolation, t_end::Float64)::Vector{Float64}
    # Timepoints where the interpolation transitions to a new section
    transition_ts = get_transition_ts(itp)

    # The length of the period
    T = last(transition_ts) - first(transition_ts)

    # How many periods back from first(transition_ts) are needed
    nT_back = itp.extrapolation_left == Periodic ? Int(ceil((first(transition_ts)) / T)) : 0

    # How many periods forward from first(transition_ts) are needed
    nT_forward =
        itp.extrapolation_right == Periodic ?
        Int(ceil((t_end - first(transition_ts)) / T)) : 0

    tstops = Float64[]

    for i in (-nT_back):nT_forward
        # Append the timepoints of the interpolation shifted by an integer amount of
        # periods to the tstops, filtering out values outside the simulation period
        if i == nT_forward
            append!(tstops, filter(t -> 0 ≤ t ≤ t_end, transition_ts .+ i * T))
        else
            # Because of floating point errors last(transition_ts) = first(transition_ts) + T
            # does not always hold exactly, so to prevent that these become separate
            # very close tstops we only use the last time point of the period in the last period
            append!(tstops, filter(t -> 0 ≤ t ≤ t_end, transition_ts[1:(end - 1)] .+ i * T))
        end
    end

    return tstops
end

"""
Interpolate the values `u` over the times `t` (in seconds) with the given interpolation type.
Block interpolation is smoothed over `block_transition_period` seconds on either side of each
data point, see `SmoothedConstantInterpolation`.
"""
function time_interpolation(
        u::Vector{Float64},
        t::Vector{Float64},
        interpolation_type::InterpolationType.T,
        block_transition_period::Float64,
        extrapolation::ExtrapolationType.T,
    )::ScalarTimeInterpolation
    return if interpolation_type == InterpolationType.linear
        LinearInterpolation(u, t; cache_parameters = true, extrapolation)
    elseif iszero(block_transition_period)
        # Without smoothing, ConstantInterpolation gives the same result faster
        ConstantInterpolation(u, t; cache_parameters = true, extrapolation)
    else
        SmoothedConstantInterpolation(
            u,
            t;
            cache_parameters = true,
            extrapolation,
            d_max = block_transition_period,
        )
    end
end

"The interpolation type with the given name, or `nothing` if there is none."
function parse_interpolation_type(name::AbstractString)::Union{InterpolationType.T, Nothing}
    for interpolation_type in instances(InterpolationType.T)
        name == String(Symbol(interpolation_type)) && return interpolation_type
    end
    return nothing
end

"""
The interpolation type per node from the `interpolation` column of a Time table, or the
`default` for nodes without a value or not in the Time table. Interpolation types cannot
vary over time, so all rows of a node must have the same value.
Returns the interpolation types and whether they are all valid.
"""
function get_interpolation_types(
        time::StructVector,
        node_id::Vector{NodeID},
        default::InterpolationType.T,
    )::Tuple{Vector{InterpolationType.T}, Bool}
    interpolation_types = fill(default, length(node_id))
    valid = true

    for rows in group_ranges(time.node_id)
        idx = searchsortedfirst(node_id, time.node_id[first(rows)])
        # Rows of other node IDs are reported by the node ID validation
        (idx > length(node_id) || node_id[idx] != time.node_id[first(rows)]) && continue
        id = node_id[idx]

        name = time.interpolation[last(rows)]
        if any(i -> !isequal(time.interpolation[i], name), rows)
            @error "$id has multiple different values over time for 'interpolation', which does not support time-varying values."
            valid = false
        elseif !ismissing(name)
            interpolation_type = parse_interpolation_type(name)
            if isnothing(interpolation_type)
                options = join(Symbol.(instances(InterpolationType.T)), ", ")
                @error "$id has an invalid interpolation type '$name', the options are: $options."
                valid = false
            else
                interpolation_types[idx] = interpolation_type
            end
        end
    end
    return interpolation_types, valid
end

function check_new_t!(p::Parameters, t::Number)::Nothing
    (; time_dependent_cache, p_mutable) = p

    # Whether the time dependent cache must be renewed
    p_mutable.new_time_dependent_cache =
        !isassigned(time_dependent_cache.t_prev_call, 1) || (
        t != time_dependent_cache.t_prev_call[1] &&
            ForwardDiff.partials(t) ==
            ForwardDiff.partials(time_dependent_cache.t_prev_call[1])
    )
    time_dependent_cache.t_prev_call[1] = t
    update_time_dependent_cache!(p, t)
    return nothing
end

is_constant_in_time(itp::AbstractInterpolation)::Bool = all(==(first(itp.u)), itp.u)

"""
Evaluate the time series of Pumps, Outlets and TabulatedRatingCurves into the time dependent
cache when the right hand side is called at a new `t`. Most of these time series are constant
in time, so only the nodes with a time series that varies in time are evaluated, unless a
control state change replaced time series and set `p_mutable.refresh_time_dependent_cache`.
"""
function update_time_dependent_cache!(p::Parameters, t::Float64)::Nothing
    (; p_mutable, p_independent, time_dependent_cache) = p
    p_mutable.new_time_dependent_cache || return nothing
    refresh = p_mutable.refresh_time_dependent_cache
    (; pump, outlet, tabulated_rating_curve) = p_independent
    update_time_dependent_cache!(pump, time_dependent_cache.pump, p, t, refresh)
    update_time_dependent_cache!(outlet, time_dependent_cache.outlet, p, t, refresh)

    (; current_interpolation_index, interpolation_index, time_varying) = tabulated_rating_curve
    for idx in eachindex(current_interpolation_index)
        (refresh || time_varying[idx]) || continue
        itp = current_interpolation_index[idx]
        interpolation_index[idx] = itp(t)
        refresh && (time_varying[idx] = !is_constant_in_time(itp))
    end
    p_mutable.refresh_time_dependent_cache = false
    return nothing
end

# For the time derivative of Rosenbrock methods the cache is a separate copy with Dual numbers,
# where none of the Pump and Outlet values are evaluated yet
function update_time_dependent_cache!(p::Parameters, t::Number)::Nothing
    (; p_mutable, p_independent, time_dependent_cache) = p
    p_mutable.new_time_dependent_cache || return nothing
    update_time_dependent_cache!(p_independent.pump, time_dependent_cache.pump, p, t, true)
    update_time_dependent_cache!(p_independent.outlet, time_dependent_cache.outlet, p, t, true)
    return nothing
end

function update_time_dependent_cache!(
        node::Union{Pump, Outlet},
        cache::NamedTuple,
        p::Parameters,
        t::Number,
        refresh::Bool,
    )::Nothing
    (; time_dependent_flow_rate, time_varying) = node
    time_series = (
        (node.min_flow_rate, cache.current_min_flow_rate),
        (node.max_flow_rate, cache.current_max_flow_rate),
        (node.min_upstream_level, cache.current_min_upstream_level),
        (node.max_downstream_level, cache.current_max_downstream_level),
    )
    for idx in eachindex(time_varying)
        (refresh || time_varying[idx]) || continue
        varying = false
        for (interpolations, values) in time_series
            itp = interpolations[idx]
            values[idx] = itp(interpolation_time(itp, p, t))
            refresh && (varying |= !is_constant_in_time(itp))
        end
        if isassigned(time_dependent_flow_rate, idx)
            itp = time_dependent_flow_rate[idx]
            cache.current_flow_rate_setpoint[idx] = itp(interpolation_time(itp, p, t))
            refresh && (varying |= !is_constant_in_time(itp))
        end
        # The interpolations only change in a control state change, which sets `refresh`
        refresh && (time_varying[idx] = varying)
    end
    return nothing
end

function eval_time_interpolation(
        itp::AbstractInterpolation,
        cache::Vector,
        idx::Int,
        p::Parameters,
        t::Number,
    )
    (; new_time_dependent_cache) = p.p_mutable
    if new_time_dependent_cache
        @inbounds val = itp(interpolation_time(itp, p, t))
        cache[idx] = val
        return val
    else
        return cache[idx]
    end
end

"""
The time at which to evaluate a time series in the right hand side at time `t`.

A piecewise constant (block) time series jumps at its data points, which are tstops. The
timestep that ends at such a jump integrates the value from before it, but evaluating the
series at exactly the end of that step would give the value after it. An implicit solver
evaluates the right hand side at the end of the step, so it would see flows that change
abruptly within the step, which the error control cannot resolve by shrinking the timestep.
Therefore within a timestep, so after its start at `p_mutable.tprev`, these series
are evaluated left-continuously. Once the timestep is accepted, its end is the start of the
next one, so callbacks see the value after the jump.
"""
interpolation_time(::AbstractInterpolation, p::Parameters, t::Number) = t
function interpolation_time(::ConstantInterpolation, p::Parameters, t::Float64)::Float64
    return t > p.p_mutable.tprev ? prevfloat(t) : t
end

function trivial_constant_itp(; val = 0.0)
    return ConstantInterpolation([val, val], [0.0, 1.0]; extrapolation = ConstantExtrapolation)
end

function trivial_allocation_itp_fill(
        demand_priorities,
        node_id;
        val = 0.0,
    )::Vector{Vector{ScalarConstantInterpolation}}
    return [fill(trivial_constant_itp(; val), length(demand_priorities)) for _ in node_id]
end

function initialize_concentration_itp(
        n_substance,
        substance_idx_node_type;
        continuity_tracer = true,
    )::Vector{ScalarConstantInterpolation}
    # Default: concentration of 0
    concentration_itp = fill(zero_constant_itp, n_substance)

    # Set the concentration corresponding to the node type to 1, if it has a tracer
    if !isnothing(substance_idx_node_type)
        concentration_itp[substance_idx_node_type] = unit_constant_itp
    end
    if continuity_tracer
        # Set the concentration corresponding of the continuity tracer to 1
        concentration_itp[Substance.Continuity] = unit_constant_itp
    end
    return concentration_itp
end

function filtered_constant_interpolation(
        group,
        field::Symbol,
        cyclic_time::Bool,
        config::Config;
        node_id::Union{NodeID, Nothing} = nothing,
    )::ScalarConstantInterpolation
    values = getproperty.(group, field)
    times = getproperty.(group, :time)
    mask = map(!ismissing, values)
    return if any(mask)
        t = seconds_since.(times[mask], config.starttime)
        if !isnothing(node_id)
            log_timeseries_backfilled(t, config.starttime, node_id, cyclic_time)
        end
        ConstantInterpolation(
            values[mask],
            t;
            extrapolation = cyclic_time ? Periodic : ConstantExtrapolation,
        )
    else
        zero_constant_itp
    end
end

function build_state_vector(p_independent::ParametersIndependent)
    return zero(p_independent.u_prev_saveat)
end

function set_uplink_downlink_storage!(
        storage_uplink::AbstractVector,
        storage_downlink::AbstractVector,
        storage::AbstractVector,
        p_independent::ParametersIndependent,
    )
    (; inflow_id, downlink_level_id) = p_independent

    @threaded CHEAP_LOOP_MIN_CHUNK_SIZE for idx in eachindex(storage_uplink)
        in_id = inflow_id[idx]
        out_id = downlink_level_id[idx]
        storage_uplink[idx] = in_id.is_basin ? storage[in_id.idx] : zero(eltype(storage_uplink))
        storage_downlink[idx] = out_id.is_basin ? storage[out_id.idx] : zero(eltype(storage_downlink))
    end

    return nothing
end

function get_inflows(flow::FlowCVector, user_demand::UserDemand, idx::Integer)
    offset_1 = user_demand.inflow_link_offsets[idx]
    offset_2 = user_demand.inflow_link_offsets[idx + 1]
    return @view flow.horizontal.user_demand_inflow[(offset_1 + 1):offset_2]
end

function set_controlled_node_ids!(p_independent, node::Union{PidControl, ContinuousControl})
    (; graph, inflow_id, outflow_id, flow_ranges) = p_independent

    for id in node.node_id
        controlled_node_id = only(outneighbor_labels_type(graph, id, LinkType.control))
        node.controlled_node_id[id.idx] = controlled_node_id
        component = node_type_map[controlled_node_id.type]
        flow_idx = flow_ranges.horizontal[component][controlled_node_id.idx]

        node.inflow_id[id.idx] = inflow_id[flow_idx]
        node.outflow_id[id.idx] = outflow_id[flow_idx]
    end
    return nothing
end

"""
Set per connector node the node whose level is the downstream level: the node downstream, or
for a Junction node downstream the single Basin or LevelBoundary behind it (`Junction.level_node_id`).
A structure that flows into a Junction node that divides the flow has free outflow.
"""
function set_downstream_level_ids!(nodes::NamedTuple)::Nothing
    (; junction) = nodes
    for node in (nodes.pump, nodes.outlet, nodes.tabulated_rating_curve, nodes.linear_resistance, nodes.manning_resistance)
        for (idx, outflow_link) in enumerate(node.outflow_link)
            downstream_id = outflow_link.link[2]
            node.downstream_level_id[idx] =
                downstream_id.is_routed ? junction.level_node_id[downstream_id.idx] : downstream_id
        end
    end
    return nothing
end

"Per flow state the node whose level is the downstream level, see `set_downstream_level_ids!`."
function get_downlink_level_ids(nodes::NamedTuple, outflow_id::FlowCVector{NodeID})::FlowCVector{NodeID}
    downlink_level_id = copy(outflow_id)
    downlink_level_id.horizontal.pump .= nodes.pump.downstream_level_id
    downlink_level_id.horizontal.outlet .= nodes.outlet.downstream_level_id
    downlink_level_id.horizontal.tabulated_rating_curve .= nodes.tabulated_rating_curve.downstream_level_id
    downlink_level_id.horizontal.linear_resistance .= nodes.linear_resistance.downstream_level_id
    downlink_level_id.horizontal.manning_resistance .= nodes.manning_resistance.downstream_level_id
    return downlink_level_id
end

"Mark the UserDemand nodes that are part of a Junction subgraph."
function set_in_routed_subgraph!(user_demand::UserDemand, junction::Junction)::Nothing
    for subgraph in junction.routed_subgraphs, id in subgraph
        id.type == NodeType.UserDemand || continue
        user_demand.in_routed_subgraph[id.idx] = true
    end
    return nothing
end

# Total effective demand = min(allocated, demand) summed over priorities.
# When allocation is not running, allocated = Inf and this becomes the demand.
function get_effective_user_demand(p_independent::ParametersIndependent, node_idx::Int, t::Number)
    (; allocation, user_demand) = p_independent

    has_demand_priority = view(user_demand.has_demand_priority, node_idx, :)
    allocated = view(user_demand.allocated, node_idx, :)
    q_total_demand = 0.0
    for demand_priority_idx in eachindex(allocation.demand_priorities_all)
        !has_demand_priority[demand_priority_idx] && continue
        q_total_demand += min(
            allocated[demand_priority_idx],
            get_demand(user_demand, user_demand.node_id[node_idx], demand_priority_idx, t),
        )
    end
    return q_total_demand
end

"The max_flow_rate of a UserDemand in the timestep that ends at `t`, see `interpolation_time`."
function get_max_flow_rate(user_demand::UserDemand, node_idx::Int, p::Parameters, t::Number)::Float64
    itp = user_demand.max_flow_rate[node_idx]
    return itp(interpolation_time(itp, p, t))
end

"""
The factor that scales the abstraction of a UserDemand down to its max_flow_rate. The abstraction
before scaling is the allocated flow rate per inflow link, or else `equal_split` per link.
"""
function user_demand_capacity_factor(
        user_demand::UserDemand,
        node_idx::Int,
        equal_split::Float64,
        p::Parameters,
        t::Number,
    )::Float64
    max_flow_rate = get_max_flow_rate(user_demand, node_idx, p, t)
    q_total = sum(
        q -> isinf(q) ? equal_split : q,
        user_demand.inflow_link_allocated[node_idx];
        init = 0.0,
    )
    return q_total > max_flow_rate ? max_flow_rate / q_total : 1.0
end

"Copy the profile interpolations of all Basins into `basin.profiles`"
function set_basin_profiles!(basin::Basin)::Nothing
    (; profiles, storage_to_level, level_to_area) = basin
    for (storage_to_level_i, level_to_area_i) in zip(storage_to_level, level_to_area)
        @assert storage_to_level_i.u == level_to_area_i.t
        append!(profiles.storage, storage_to_level_i.t)
        append!(profiles.level, storage_to_level_i.u)
        append!(profiles.dS_dh, storage_to_level_i.itp.u)
        # There is one segment fewer than there are points
        append!(profiles.dS_dh_slope, storage_to_level_i.itp.p.slope, 0.0)
        append!(profiles.area, level_to_area_i.u)
        append!(profiles.area_slope, level_to_area_i.p.slope, 0.0)
        push!(
            profiles.top_level_slope,
            derivative(storage_to_level_i, last(storage_to_level_i.t)),
        )
        push!(profiles.offset, length(profiles.storage))
    end
    return nothing
end

"""
The last segment j in `first_idx:(last_idx - 1)` with `points[j] ≤ x`, as DataInterpolations finds it.
The tables are short, so a linear search from the start is faster than remembering the last segment.
"""
@inline function find_segment(x::Real, points::Vector{Float64}, first_idx::Int, last_idx::Int)::Int
    j = first_idx
    while j < last_idx - 1 && points[j + 1] <= x
        j += 1
    end
    return j
end

"""
The level of Basin i at a storage, the same as evaluating `storage_to_level`.
Returns `nothing` below the profile.
"""
@inline function basin_level(
        profiles::BasinProfiles,
        i::Int,
        storage::T,
    )::Union{Nothing, T} where {T <: Union{Float64, ForwardDiff.Dual}}
    (; offset, level, top_level_slope) = profiles
    first_idx = offset[i] + 1
    last_idx = offset[i + 1]
    storage < profiles.storage[first_idx] && return nothing
    if storage > profiles.storage[last_idx]
        # Same as the linear extrapolation of `storage_to_level`
        return level[last_idx] + top_level_slope[i] * (storage - profiles.storage[last_idx])
    end

    j = find_segment(storage, profiles.storage, first_idx, last_idx)
    # Same as `_interpolate` for a `LinearInterpolationIntInv` in DataInterpolations
    Δstorage = storage - profiles.storage[j]
    x = profiles.dS_dh[j]
    return level[j] + 2Δstorage / (x + sqrt(x^2 + profiles.dS_dh_slope[j] * 2Δstorage))
end

"""
The area of Basin i at a level, the same as evaluating `level_to_area`.
Returns `nothing` below the profile.
"""
@inline function basin_area(
        profiles::BasinProfiles,
        i::Int,
        h::T,
    )::Union{Nothing, T} where {T <: Union{Float64, ForwardDiff.Dual}}
    (; offset, level, area, area_slope) = profiles
    first_idx = offset[i] + 1
    last_idx = offset[i + 1]
    h < level[first_idx] && return nothing
    # Same as the constant extrapolation of `level_to_area`
    h > level[last_idx] && return area[last_idx] + zero(h)
    k = find_segment(h, level, first_idx, last_idx)
    return area[k] + area_slope[k] * (h - level[k])
end

"""
The level and area of Basin i at a storage, the same as evaluating `storage_to_level` and
`level_to_area`. Returns `nothing` below the profile.
"""
@inline function basin_level_and_area(
        profiles::BasinProfiles,
        i::Int,
        storage::Float64,
    )::Union{Nothing, Tuple{Float64, Float64}}
    h = basin_level(profiles, i, storage)
    isnothing(h) && return nothing
    # At or above the bottom of the profile, so not nothing
    return h, basin_area(profiles, i, h)::Float64
end

"Copy the Q(h) interpolations of all TabulatedRatingCurves into `tabulated_rating_curve.tables`"
function set_rating_curve_tables!(tabulated_rating_curve::TabulatedRatingCurve)::Nothing
    (; tables, interpolations) = tabulated_rating_curve
    for itp in interpolations
        append!(tables.level, itp.t)
        append!(tables.flow_rate, itp.u)
        append!(tables.dflow_rate, itp.du)
        # There is one segment fewer than there are points
        append!(tables.c₁, itp.p.c₁, 0.0)
        append!(tables.c₂, itp.p.c₂, 0.0)
        push!(tables.offset, length(tables.level))
    end
    return nothing
end

"""
The flow of a TabulatedRatingCurve at the upstream level `h`, the same as evaluating its Q(h)
interpolation.
"""
function rating_curve_flow(
        tabulated_rating_curve::TabulatedRatingCurve,
        node_idx::Int,
        h::Union{Float64, ForwardDiff.Dual},
    )::Number
    (; interpolations, interpolation_index, tables) = tabulated_rating_curve
    (; offset, level, flow_rate, dflow_rate, c₁, c₂) = tables
    k = interpolation_index[node_idx]
    first_idx = offset[k] + 1
    last_idx = offset[k + 1]
    # Outside the table the interpolation extrapolates
    (level[first_idx] <= h <= level[last_idx]) || return interpolations[k](h)

    j = find_segment(h, level, first_idx, last_idx)
    # Same as `_interpolate` for a `CubicHermiteSpline` in DataInterpolations
    Δt₀ = h - level[j]
    Δt₁ = h - level[j + 1]
    out = flow_rate[j] + Δt₀ * dflow_rate[j]
    out += Δt₀^2 * (c₁[j] + Δt₁ * c₂[j])
    return out
end

# Other number types, such as those for the sparsity detection, use the interpolation
function rating_curve_flow(tabulated_rating_curve::TabulatedRatingCurve, node_idx::Int, h::Number)::Number
    (; interpolations, interpolation_index) = tabulated_rating_curve
    return interpolations[interpolation_index[node_idx]](h)
end

get_level_from_profile(basin::Basin, i::Int, storage::Union{Float64, ForwardDiff.Dual}) =
    basin_level(basin.profiles, i, storage)
get_area_from_profile(basin::Basin, i::Int, level::Union{Float64, ForwardDiff.Dual}) =
    basin_area(basin.profiles, i, level)
# Other number types, such as those for the sparsity detection, use the interpolations
get_level_from_profile(::Basin, ::Int, ::Number) = nothing
get_area_from_profile(::Basin, ::Int, ::Number) = nothing
