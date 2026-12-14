"""
Read the results of the allocation LPs of one allocation timestep: the allocations to the demands,
the flows for the output, and the flow rates of the nodes that are controlled by allocation.

The columns and rows fixed by the hand-over between stages are released first, so that the bounds
which are hit are those of the allocation data. The solution doesn't change by that.
"""
function read_allocation_lp_results!(
        networks::AllocationNetworks,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
        Δt_supplied::Union{Float64, Nothing},
    )::Nothing
    (; pump, outlet, tabulated_rating_curve) = p.p_independent
    for allocation_model in networks.allocation_models
        release_allocation_lp_fixed_bounds!(allocation_model)
        parse_allocation_lp_allocations!(p, t, allocation_model, Δt_allocation, Δt_supplied)
        save_allocation_lp_flows!(p, t, allocation_model, Δt_allocation)
        apply_control_from_allocation_lp!(pump, allocation_model, p, t)
        apply_control_from_allocation_lp!(outlet, allocation_model, p, t)
        apply_control_from_allocation_lp!(tabulated_rating_curve, allocation_model, p, t)
    end
    return nothing
end

"The value of a column in the latest solution"
allocation_lp_value(allocation_model::AllocationModel, block::AllocationLPColumnBlock.T, key)::Float64 =
    allocation_model.solution.col_value[allocation_lp_column(allocation_model, block, key)]

"""
Count an allocation timestep that failed and is retried with half the timestep, for the subnetwork
whose LP failed, since an allocation timestep is shared by all subnetworks.
"""
function reject_allocation_timestep!(allocation::Allocation, failure::AllocationFailure)::Nothing
    for allocation_model in allocation.allocation_models
        if allocation_model.subnetwork_id == failure.subnetwork_id
            allocation_model.statistics.rejected_timesteps += 1
        end
    end
    return nothing
end

"""
Record the statistics of each subnetwork since the previous record, of the allocation from `t` to
`t + Δt`, see `AllocationStatsRecordDatum`. `start` is the time (ns) at the previous record, or at
the start of the intervention interval. The time of allocation that isn't of one subnetwork is
shared equally. Returns the time of this record (ns).
"""
function record_allocation_stats!(allocation::Allocation, t::Float64, Δt::Float64, start::UInt64)::UInt64
    (; allocation_models, record_stats) = allocation
    now = time_ns()
    isempty(allocation_models) && return now
    # The time (s) of the subnetworks themselves, and the rest shared equally
    own_time = 0.0
    for model in allocation_models
        own_time += model.statistics.computation_time - model.statistics_recorded[].computation_time
    end
    shared_time = max((now - start) / 1.0e9 - own_time, 0.0) / length(allocation_models)
    for allocation_model in allocation_models
        (; statistics, statistics_recorded, subnetwork_id) = allocation_model
        s, s0 = statistics, statistics_recorded[]
        accepted_timesteps = s.accepted_timesteps - s0.accepted_timesteps
        push!(
            record_stats,
            AllocationStatsRecordDatum(
                t,
                subnetwork_id,
                (s.computation_time - s0.computation_time + shared_time) * 1000.0,
                accepted_timesteps,
                s.rejected_timesteps - s0.rejected_timesteps,
                Δt / accepted_timesteps,
                s.lp_solves - s0.lp_solves,
                s.fallback_constrained - s0.fallback_constrained,
                s.fallback_relaxed - s0.fallback_relaxed,
                s.fallback_no_presolve - s0.fallback_no_presolve,
                s.fallback_loose_tolerance - s0.fallback_loose_tolerance,
                s.failed_stages - s0.failed_stages,
                s.simplex_iterations - s0.simplex_iterations,
                (s.solve_time - s0.solve_time) * 1000.0,
            ),
        )
        statistics_recorded[] = deepcopy(statistics)
    end
    return now
end

"""
Whether the value of a column is at its lower and upper bound. The solver can return a value a few
ulps short of an active bound, in the units of the scaled LP, see `scale_allocation_lp!`.
"""
function allocation_lp_bounds_hit(
        allocation_model::AllocationModel,
        block::AllocationLPColumnBlock.T,
        key,
    )::Tuple{Bool, Bool}
    column = allocation_lp_column(allocation_model, block, key)
    lower, upper = allocation_model.lp.col_lower[column], allocation_model.lp.col_upper[column]
    value = allocation_model.solution.col_value[column]
    unit = allocation_model.scaling.col_scale[column]
    tol(bound) = 1.0e-9 * max(unit, abs(bound))
    return isfinite(lower) && value ≤ lower + tol(lower),
        isfinite(upper) && value ≥ upper - tol(upper)
end

function parse_allocation_lp_allocations!(
        p::Parameters,
        t::Float64,
        allocation_model::AllocationModel,
        Δt_allocation::Float64,
        Δt_supplied::Union{Float64, Nothing},
    )::Nothing
    (; user_demand, flow_demand, level_demand) = p.p_independent
    args = (p, t, allocation_model)
    parse_allocation_lp_allocations!(args..., user_demand, Δt_supplied)
    parse_allocation_lp_allocations!(args..., flow_demand, Δt_supplied)
    parse_allocation_lp_allocations!(args..., level_demand, Δt_allocation, Δt_supplied)
    return nothing
end

function parse_allocation_lp_allocations!(
        p::Parameters,
        t::Float64,
        allocation_model::AllocationModel,
        node::Union{UserDemand, FlowDemand},
        Δt_supplied::Union{Float64, Nothing},
    )::Nothing
    (; p_independent) = p
    (;
        subnetwork_id,
        user_demand_supplied_volume,
        flow_demand_supplied_volume,
        node_ids_in_subnetwork,
    ) = allocation_model
    (; record_demand, demand_priorities_all) = p_independent.allocation
    (; demand, has_demand_priority) = node
    is_user_demand = (node isa UserDemand)
    node_ids_subnetwork, allocated_block = if is_user_demand
        node_ids_in_subnetwork.user_demand_ids_subnetwork, AllocationLPColumnBlock.user_demand_allocated
    else
        node_ids_in_subnetwork.node_ids_subnetwork_with_flow_demand,
            AllocationLPColumnBlock.flow_demand_allocated
    end

    # Store the flow rate (m³/s) per inflow link of the UserDemand so the physics can split
    # the inflow across source basins exactly as the allocation decided
    if is_user_demand
        for node_id in node_ids_subnetwork
            inflow_links = node.inflow_links[node_id.idx]
            isempty(inflow_links) && continue
            link_alloc = node.inflow_link_allocated[node_id.idx]
            for (i, link_metadata) in enumerate(inflow_links)
                flow = allocation_lp_value(allocation_model, AllocationLPColumnBlock.flow, link_metadata.link)
                link_alloc[i] = max(0.0, flow)
            end
        end
    end

    for (i, node_id) in enumerate(node_ids_subnetwork)
        demand_id = is_user_demand ? node_id : get_external_demand_id(p_independent, node_id)
        supplied_volume =
            is_user_demand ? sum(user_demand_supplied_volume[i]) : flow_demand_supplied_volume[i]

        for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
            !has_demand_priority[demand_id.idx, demand_priority_idx] && continue
            allocated = allocation_lp_value(allocation_model, allocated_block, (node_id, demand_priority))
            allocated_flow = max(0.0, allocated)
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
                    supplied_flow_rate(supplied_volume, Δt_supplied),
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
        allocation_model::AllocationModel,
        level_demand::LevelDemand,
        Δt_allocation::Float64,
        Δt_supplied::Union{Float64, Nothing},
    )::Nothing
    (; p_independent, current_basin_properties) = p
    (; current_storage) = current_basin_properties
    (; allocation, basin) = p_independent
    (; record_demand, demand_priorities_all) = allocation
    (; has_demand_priority, storage_prev, storage_demand) = level_demand
    (; subnetwork_id, node_ids_in_subnetwork) = allocation_model

    for node_id in node_ids_in_subnetwork.basin_ids_subnetwork_with_level_demand
        supplied_basin_volume = current_storage[node_id.idx] - storage_prev[node_id]
        storage_change_basin =
            allocation_lp_value(allocation_model, AllocationLPColumnBlock.basin_storage_change, node_id)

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

"Save the flows of the allocation for output"
function save_allocation_lp_flows!(
        p::Parameters,
        t::Float64,
        allocation_model::AllocationModel,
        Δt_allocation::Float64,
    )::Nothing
    (;
        subnetwork_id,
        node_ids_in_subnetwork,
        flow_links_subnetwork,
        explicit_positive_forcing_volume,
        implicit_negative_forcing_volume,
        horizontal_flow_record,
    ) = allocation_model
    (; graph, allocation) = p.p_independent
    (; internal_flow_links, external_flow_links, flow_link_map) = graph[]
    (; record_flow) = allocation

    # The links between the primary network and a secondary network are recorded once, by the
    # primary network
    connections = get(allocation.primary_network_connections, subnetwork_id, ())

    # Horizontal flows
    empty!(horizontal_flow_record)
    for internal_flow_link in flow_links_subnetwork
        !is_primary_network(subnetwork_id) && internal_flow_link in connections && continue
        internal_flow_link_idx = findfirst(x -> x.link == internal_flow_link, internal_flow_links)

        flow_value = allocation_lp_value(allocation_model, AllocationLPColumnBlock.flow, internal_flow_link)
        # A FlowBoundary flow is given rather than optimized, so its fixed column hits no bounds
        is_given = internal_flow_link[1].type == NodeType.FlowBoundary
        hit_lower_bound, hit_upper_bound = is_given ? (false, false) :
            allocation_lp_bounds_hit(allocation_model, AllocationLPColumnBlock.flow, internal_flow_link)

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
    for (k, node_id) in enumerate(node_ids_in_subnetwork.basin_ids_subnetwork)
        low_storage_factor = allocation_lp_value(allocation_model, AllocationLPColumnBlock.low_storage_factor, node_id)
        hit_lower_bound, hit_upper_bound =
            allocation_lp_bounds_hit(allocation_model, AllocationLPColumnBlock.low_storage_factor, node_id)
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
                    explicit_positive_forcing_volume[k] -
                        implicit_negative_forcing_volume[k] * low_storage_factor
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
allocation to their flow in the allocation.
"""
function apply_control_from_allocation_lp!(
        node::Union{Pump, Outlet, TabulatedRatingCurve},
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
    )::Nothing
    (; graph, allocation) = p.p_independent
    (; record_control) = allocation
    (; subnetwork_id) = allocation_model

    for (node_id, inflow_link) in zip(node.node_id, node.inflow_link)
        in_subnetwork = (graph[node_id].subnetwork_id == subnetwork_id)
        if in_subnetwork && node.allocation_controlled[node_id.idx]
            flow_rate = allocation_lp_value(allocation_model, AllocationLPColumnBlock.flow, inflow_link.link)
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
starts.
"""
function update_allocation_lp_storage!(
        storage::Vector{Float64},
        allocation_model::AllocationModel,
    )::Nothing
    (; node_ids_in_subnetwork) = allocation_model
    for basin_id in node_ids_in_subnetwork.basin_ids_subnetwork
        storage_change = allocation_lp_value(allocation_model, AllocationLPColumnBlock.basin_storage_change, basin_id)
        storage[basin_id.idx] = max(0.0, storage[basin_id.idx] + storage_change)
    end
    return nothing
end

"""
The name of a column or row in a file, which is the name of its block and its identifier. Spaces and
brackets are replaced by underscores and a minus sign is spelled out, since HiGHS rejects
those characters in LP file names.
"""
allocation_lp_name(block, key::AllocationLPKey)::String =
    replace(string(Symbol(block), "[", key, "]"), " " => "_", "[" => "_", "]" => "_", "-" => "minus_")

"""
Write the allocation LP to a file, with its current cost and bounds and the names of its columns and
rows, in physical units, not scaled like HiGHS solves it. The format follows from the extension of
`path`, see `Highs_writeModel`.
"""
function write_allocation_lp(allocation_model::AllocationModel, path::String)::Nothing
    (; highs) = allocation_model
    pass_allocation_lp!(allocation_model; scaled = false)
    column_names, row_names = allocation_lp_names(allocation_model)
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
        networks::AllocationNetworks,
        subnetwork_id::Int32,
        stage_idx::Int,
        status::Integer,
        config::Config,
        t::Float64;
        can_retry::Bool,
    )::Nothing
    status_name = allocation_lp_status_name(status)
    can_retry && throw(AllocationFailure(subnetwork_id, t, status_name))

    i = findfirst(model -> model.subnetwork_id == subnetwork_id, networks.allocation_models)
    allocation_model = networks.allocation_models[i]
    lp_path = results_path(config, RESULTS_FILENAME.allocation_infeasible_problem)
    write_allocation_lp(allocation_model, lp_path)
    scaling_path = results_path(config, RESULTS_FILENAME.allocation_analysis_scaling)
    analyze_allocation_lp_scaling(allocation_model, scaling_path)

    analysis = if status in
            (HiGHS.kHighsModelStatusInfeasible, HiGHS.kHighsModelStatusUnboundedOrInfeasible)
        iis = allocation_lp_iis(allocation_model)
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

    stage = iszero(stage_idx) ? "a feasible point" : allocation_lp_stage_description(allocation_model.stages[stage_idx])
    error(
        """
        Allocation optimization for subnetwork $subnetwork_id at t = $t s is $status_name, when optimizing for $stage.
        $analysis
        The LP is written to $lp_path, and the ranges of its coefficients to $scaling_path.
        Fixed columns of previous stages: $(length(allocation_model.hand_over.bounds_before_fixing))
        Fixed rows of previous stages:    $(length(allocation_model.hand_over.row_bounds_before_fixing))
        Constrained previous stages:      $(length(allocation_model.hand_over.constrained_stages))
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
