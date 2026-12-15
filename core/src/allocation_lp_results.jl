"""
Read the results of the allocation LPs of one allocation timestep: the allocations to the demands,
the flows for the output, and the flow rates of the nodes that are controlled by allocation. These
follow `parse_allocations!`, `save_flows!` and `apply_control_from_allocation!`.

The columns fixed by the hand-over between stages are released first, so that the bounds which
are hit are those of the allocation data. The solution doesn't change by that.
"""
function read_allocation_lp_results!(
        allocation_lps::AllocationLPs,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
        Δt_supplied::Union{Float64, Nothing},
    )::Nothing
    (; pump, outlet, tabulated_rating_curve) = p.p_independent
    for (lp, allocation_model) in zip(allocation_lps.lps, allocation_lps.allocation_models)
        release_allocation_lp_fixed_columns!(lp)
        parse_allocation_lp_allocations!(p, t, lp, allocation_model, Δt_allocation, Δt_supplied)
        save_allocation_lp_flows!(p, t, lp, allocation_model, Δt_allocation)
        apply_control_from_allocation_lp!(pump, lp, allocation_model, p, t)
        apply_control_from_allocation_lp!(outlet, lp, allocation_model, p, t)
        apply_control_from_allocation_lp!(tabulated_rating_curve, lp, allocation_model, p, t)
    end
    return nothing
end

"The value of a column in the latest solution"
allocation_lp_value(lp::AllocationLP, block::AllocationLPColumn.T, key)::Float64 =
    lp.col_value[allocation_lp_column(lp, block, key)]

"""
Whether the value of a column is at its lower and upper bound. The solver can return a value a few
ulps short of an active bound. This follows `get_bounds_hit`.
"""
function allocation_lp_bounds_hit(
        lp::AllocationLP,
        block::AllocationLPColumn.T,
        key,
    )::Tuple{Bool, Bool}
    column = allocation_lp_column(lp, block, key)
    lower, upper = lp.col_lower[column], lp.col_upper[column]
    value = lp.col_value[column]
    tol(bound) = 1.0e-9 * max(1.0, abs(bound))
    return isfinite(lower) && value ≤ lower + tol(lower),
        isfinite(upper) && value ≥ upper - tol(upper)
end

function parse_allocation_lp_allocations!(
        p::Parameters,
        t::Float64,
        lp::AllocationLP,
        allocation_model::AllocationModel,
        Δt_allocation::Float64,
        Δt_supplied::Union{Float64, Nothing},
    )::Nothing
    (; user_demand, flow_demand, level_demand) = p.p_independent
    args = (p, t, lp)
    parse_allocation_lp_allocations!(args..., user_demand, allocation_model, Δt_supplied)
    parse_allocation_lp_allocations!(args..., flow_demand, allocation_model, Δt_supplied)
    parse_allocation_lp_allocations!(
        args..., level_demand, allocation_model, Δt_allocation, Δt_supplied
    )
    return nothing
end

function parse_allocation_lp_allocations!(
        p::Parameters,
        t::Float64,
        lp::AllocationLP,
        node::Union{UserDemand, FlowDemand},
        allocation_model::AllocationModel,
        Δt_supplied::Union{Float64, Nothing},
    )::Nothing
    (; p_independent) = p
    (; subnetwork_id, cumulative_supplied_volume, scaling, node_ids_in_subnetwork) =
        allocation_model
    (; record_demand, demand_priorities_all) = p_independent.allocation
    (; demand, has_demand_priority) = node
    is_user_demand = (node isa UserDemand)
    node_ids_subnetwork, allocated_block = if is_user_demand
        node_ids_in_subnetwork.user_demand_ids_subnetwork, AllocationLPColumn.user_demand_allocated
    else
        node_ids_in_subnetwork.node_ids_subnetwork_with_flow_demand,
            AllocationLPColumn.flow_demand_allocated
    end

    # Store the flow rate (m³/s) per inflow link of the UserDemand so the physics can split
    # the inflow across source basins exactly as the allocation decided
    if is_user_demand
        for node_id in node_ids_subnetwork
            inflow_links = node.inflow_links[node_id.idx]
            isempty(inflow_links) && continue
            link_alloc = node.inflow_link_allocated[node_id.idx]
            for (i, link_metadata) in enumerate(inflow_links)
                flow = allocation_lp_value(lp, AllocationLPColumn.flow, link_metadata.link)
                link_alloc[i] = max(0.0, flow * scaling.flow)
            end
        end
    end

    for node_id in node_ids_subnetwork
        demand_id = is_user_demand ? node_id : get_external_demand_id(p_independent, node_id)

        for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
            !has_demand_priority[demand_id.idx, demand_priority_idx] && continue
            allocated = allocation_lp_value(lp, allocated_block, (node_id, demand_priority))
            allocated_flow = max(0.0, allocated * scaling.flow)
            push!(
                record_demand,
                DemandRecordDatum(
                    t,
                    subnetwork_id,
                    string(node_id.type),
                    Int32(node_id),
                    demand_priority,
                    demand[demand_id.idx, demand_priority_idx],
                    allocated_flow,
                    # NOTE: The supplied amount lags one intervention interval behind
                    supplied_flow_rate(
                        get_supplied_volume(node, demand_id, cumulative_supplied_volume),
                        Δt_supplied,
                    ),
                ),
            )
            if is_user_demand
                node.allocated[node_id.idx, demand_priority_idx] = allocated_flow
            end
        end
    end
    return nothing
end

function parse_allocation_lp_allocations!(
        p::Parameters,
        t::Float64,
        lp::AllocationLP,
        level_demand::LevelDemand,
        allocation_model::AllocationModel,
        Δt_allocation::Float64,
        Δt_supplied::Union{Float64, Nothing},
    )::Nothing
    (; p_independent, current_basin_properties) = p
    (; current_storage) = current_basin_properties
    (; allocation, basin) = p_independent
    (; record_demand, demand_priorities_all) = allocation
    (; has_demand_priority, storage_prev, storage_demand) = level_demand
    (; subnetwork_id, node_ids_in_subnetwork, scaling) = allocation_model

    for node_id in node_ids_in_subnetwork.basin_ids_subnetwork_with_level_demand
        supplied_basin_volume = current_storage[node_id.idx] - storage_prev[node_id]
        storage_change_basin =
            allocation_lp_value(lp, AllocationLPColumn.basin_storage_change, node_id) *
            scaling.storage

        for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
            level_demand_id = basin.level_demand_id[node_id.idx]
            !has_demand_priority[level_demand_id.idx, demand_priority_idx] && continue
            demand_volume = storage_demand[node_id][demand_priority_idx]
            demand = demand_volume / Δt_allocation
            allocated_basin_volume = if demand_volume > 0
                min(storage_change_basin, demand_volume)
            else
                max(storage_change_basin, demand_volume)
            end
            storage_change_basin -= allocated_basin_volume
            push!(
                record_demand,
                DemandRecordDatum(
                    t,
                    subnetwork_id,
                    string(node_id.type),
                    Int32(node_id),
                    demand_priority,
                    demand,
                    allocated_basin_volume / Δt_allocation,
                    # NOTE: The supplied amount lags one intervention interval behind
                    supplied_flow_rate(supplied_basin_volume, Δt_supplied),
                ),
            )
        end
    end
    return nothing
end

"Save the flows of the allocation for output. This follows `save_flows!`."
function save_allocation_lp_flows!(
        p::Parameters,
        t::Float64,
        lp::AllocationLP,
        allocation_model::AllocationModel,
        Δt_allocation::Float64,
    )::Nothing
    (;
        subnetwork_id,
        scaling,
        node_ids_in_subnetwork,
        flow_links_subnetwork,
        explicit_positive_forcing_volume,
        implicit_negative_forcing_volume,
    ) = allocation_model
    (; graph, allocation) = p.p_independent
    (; internal_flow_links, external_flow_links, flow_link_map) = graph[]
    (; record_flow) = allocation

    # The links between the primary network and a secondary network are recorded once, by the
    # primary network
    connections = get(allocation.primary_network_connections, subnetwork_id, Tuple{NodeID, NodeID}[])

    # Horizontal flows
    horizontal_flow_record = OrderedDict{Tuple{NodeID, NodeID}, FlowRecordDatum}()
    for internal_flow_link in flow_links_subnetwork
        !is_primary_network(subnetwork_id) && internal_flow_link in connections && continue
        internal_flow_link_idx = findfirst(x -> x.link == internal_flow_link, internal_flow_links)

        flow_value = allocation_lp_value(lp, AllocationLPColumn.flow, internal_flow_link) * scaling.flow
        # A FlowBoundary flow is given rather than optimized, so its fixed column hits no bounds
        is_given = internal_flow_link[1].type == NodeType.FlowBoundary
        hit_lower_bound, hit_upper_bound = is_given ? (false, false) :
            allocation_lp_bounds_hit(lp, AllocationLPColumn.flow, internal_flow_link)

        for nz_idx in nzrange(flow_link_map, internal_flow_link_idx)
            external_flow_link = external_flow_links[rowvals(flow_link_map)[nz_idx]]
            # A flow against the direction of the external link swaps its bounds
            sign = nonzeros(flow_link_map)[nz_idx]
            external_flow_value = sign * flow_value
            external_hit_lower_bound = sign > 0 ? hit_lower_bound : hit_upper_bound
            external_hit_upper_bound = sign > 0 ? hit_upper_bound : hit_lower_bound
            if haskey(horizontal_flow_record, external_flow_link.link)
                datum = horizontal_flow_record[external_flow_link.link]
                datum.flow_rate += external_flow_value
                datum.lower_bound_hit |= external_hit_lower_bound
                datum.upper_bound_hit |= external_hit_upper_bound
            else
                horizontal_flow_record[external_flow_link.link] = FlowRecordDatum(
                    t,
                    external_flow_link.id,
                    string(external_flow_link.link[1].type),
                    Int32(external_flow_link.link[1]),
                    string(external_flow_link.link[2].type),
                    Int32(external_flow_link.link[2]),
                    subnetwork_id,
                    external_flow_value,
                    external_hit_lower_bound,
                    external_hit_upper_bound,
                )
            end
        end
    end
    append!(record_flow, values(horizontal_flow_record))

    # Vertical flows
    for node_id in node_ids_in_subnetwork.basin_ids_subnetwork
        low_storage_factor = allocation_lp_value(lp, AllocationLPColumn.low_storage_factor, node_id)
        hit_lower_bound, hit_upper_bound =
            allocation_lp_bounds_hit(lp, AllocationLPColumn.low_storage_factor, node_id)
        push!(
            record_flow,
            FlowRecordDatum(
                t,
                0,
                string(NodeType.Basin),
                Int32(node_id),
                string(NodeType.Basin),
                Int32(node_id),
                subnetwork_id,
                (
                    explicit_positive_forcing_volume[node_id] -
                        implicit_negative_forcing_volume[node_id] * low_storage_factor
                ) / Δt_allocation,
                hit_lower_bound,
                hit_upper_bound,
            ),
        )
    end
    return nothing
end

"""
Set the flow rate of the Pumps, Outlets and TabulatedRatingCurves that are controlled by
allocation to their flow in the allocation. This follows `apply_control_from_allocation!`.
"""
function apply_control_from_allocation_lp!(
        node::Union{Pump, Outlet, TabulatedRatingCurve},
        lp::AllocationLP,
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
    )::Nothing
    (; graph, allocation) = p.p_independent
    (; record_control) = allocation
    (; subnetwork_id, scaling) = allocation_model

    for (node_id, inflow_link) in zip(node.node_id, node.inflow_link)
        in_subnetwork = (graph[node_id].subnetwork_id == subnetwork_id)
        if in_subnetwork && node.allocation_controlled[node_id.idx]
            flow_rate = allocation_lp_value(lp, AllocationLPColumn.flow, inflow_link.link) * scaling.flow
            node.flow_rate[node_id.idx] = flow_rate
            push!(
                record_control,
                AllocationControlRecordDatum(t, Int32(node_id), string(node_id.type), flow_rate),
            )
        end
    end
    return nothing
end

"""
The Basin storages at the end of the allocation timestep, from which the next allocation timestep
starts. This follows `update_allocation_storage!`.
"""
function update_allocation_lp_storage!(
        storage::Vector{Float64},
        lp::AllocationLP,
        allocation_model::AllocationModel,
    )::Nothing
    (; scaling, node_ids_in_subnetwork) = allocation_model
    for basin_id in node_ids_in_subnetwork.basin_ids_subnetwork
        storage_change = allocation_lp_value(lp, AllocationLPColumn.basin_storage_change, basin_id)
        storage[basin_id.idx] = max(0.0, storage[basin_id.idx] + storage_change * scaling.storage)
    end
    return nothing
end

"""
The name of a column or row in a file, which is the name of its block and its identifier. Spaces and
brackets are replaced by underscores as JuMP did and a minus sign is spelled out, since HiGHS rejects
those characters in LP file names.
"""
allocation_lp_name(block, key::AllocationLPKey)::String =
    replace(string(Symbol(block), "[", key, "]"), " " => "_", "[" => "_", "]" => "_", "-" => "minus_")

"""
Write the allocation LP to a file, with its current cost and bounds and the names of its columns and
rows. The format follows from the extension of `path`, see `Highs_writeModel`.
"""
function write_allocation_lp(lp::AllocationLP, path::String)::Nothing
    (; highs) = lp
    pass_allocation_lp!(lp)
    column_names, row_names = allocation_lp_names(lp)
    for (column, name) in enumerate(column_names)
        HiGHS.Highs_passColName(highs.ptr, column - 1, name)
    end
    for (row, name) in enumerate(row_names)
        HiGHS.Highs_passRowName(highs.ptr, row - 1, name)
    end
    status = HiGHS.Highs_writeModel(highs.ptr, path)
    # With invalid names HiGHS warns and writes generic ones, which still gives a usable file
    status == HiGHS.kHighsStatusError && error("Could not write the allocation LP to $path.")
    return nothing
end

"The names of the model statuses of HiGHS, for messages"
const ALLOCATION_LP_STATUS_NAMES = Dict{Int, String}(
    HiGHS.kHighsModelStatusOptimal => "optimal",
    HiGHS.kHighsModelStatusInfeasible => "infeasible",
    HiGHS.kHighsModelStatusUnboundedOrInfeasible => "unbounded or infeasible",
    HiGHS.kHighsModelStatusUnbounded => "unbounded",
    HiGHS.kHighsModelStatusTimeLimit => "time limit reached",
    HiGHS.kHighsModelStatusUnknown => "unknown",
    # HiGHS stopped before solving, for instance on an invalid option
    HiGHS.kHighsModelStatusNotset => "not solved, since HiGHS could not run",
)

allocation_lp_status_name(status::Integer)::String =
    get(ALLOCATION_LP_STATUS_NAMES, Int(status), "HiGHS model status $status")

"""
Handle a failed solve of an allocation LP. If it can be retried with a smaller timestep, throw an
`AllocationFailure`. Otherwise write the LP and an analysis of it to the results, and give an error.
The analysis has the ranges of the coefficients, and for an infeasible LP the rows and bounds that
contradict each other, see `allocation_lp_iis`.
"""
function allocation_lp_failure(
        allocation_lps::AllocationLPs,
        subnetwork_id::Int32,
        stage_idx::Int,
        status::Integer,
        config::Config,
        t::Float64;
        can_retry::Bool,
    )::Nothing
    status_name = allocation_lp_status_name(status)
    can_retry && throw(AllocationFailure(subnetwork_id, t, status_name))

    i = findfirst(model -> model.subnetwork_id == subnetwork_id, allocation_lps.allocation_models)
    lp = allocation_lps.lps[i]
    lp_path = results_path(config, RESULTS_FILENAME.allocation_infeasible_problem)
    write_allocation_lp(lp, lp_path)
    scaling_path = results_path(config, RESULTS_FILENAME.allocation_analysis_scaling)
    analyze_allocation_lp_scaling(lp, scaling_path)

    analysis = if status in
            (HiGHS.kHighsModelStatusInfeasible, HiGHS.kHighsModelStatusUnboundedOrInfeasible)
        iis = allocation_lp_iis(lp)
        iis_path = results_path(config, RESULTS_FILENAME.allocation_analysis_infeasibility)
        write(iis_path, "Set of incompatible constraints, with their violations:\n", join(iis, '\n'))
        if isempty(iis)
            "HiGHS found no set of contradicting rows and bounds, which points to numerical issues."
        else
            @error "Set of incompatible constraints found:\n$(join(iis, '\n'))"
            "The rows and bounds that contradict each other are written to $iis_path."
        end
    else
        "Ribasim doesn't have a way to resolve this status automatically. Consider tightening flow bounds (min_flow_rate, max_flow_rate) for applicable nodes."
    end

    stage = iszero(stage_idx) ? "a feasible point" : allocation_lp_stage_description(lp.stages[stage_idx])
    error(
        """
        Allocation optimization for subnetwork $subnetwork_id at t = $t s is $status_name, when optimizing for $stage.
        $analysis
        The LP is written to $lp_path, and the ranges of its coefficients to $scaling_path.
        Fixed columns of previous stages: $(length(lp.bounds_before_fixing))
        Constrained previous stages:      $(length(lp.constrained_stages))
        """,
    )
end

function allocation_lp_stage_description(stage::AllocationLPStage)::String
    (; type, demand_priority) = stage
    return if type in (AllocationObjectiveType.demand_flow, AllocationObjectiveType.demand_storage)
        "the demands of priority $demand_priority"
    else
        string(type)
    end
end
