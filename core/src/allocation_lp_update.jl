"""
The allocation LPs of all subnetworks, in the order of the allocation models, and which of the
subnetworks are secondary networks and which is the primary network, which is known when the
model is initialized.
"""
@kwdef struct AllocationLPs
    allocation_models::Vector{AllocationModel}
    lps::Vector{AllocationLP}
    # The indices of the secondary networks, in the order of their subnetwork IDs
    secondary_indices::Vector{Int} = sort!(
        findall(model -> !is_primary_network(model.subnetwork_id), allocation_models);
        by = i -> allocation_models[i].subnetwork_id,
    )
    secondary_networks::Vector{AllocationModel} = allocation_models[secondary_indices]
    # The index of the primary network, or 0 if there is none
    primary_index::Int =
        something(findfirst(model -> is_primary_network(model.subnetwork_id), allocation_models), 0)
end

function AllocationLPs(p_independent::ParametersIndependent)::AllocationLPs
    (; allocation_models) = p_independent.allocation
    lps = [AllocationLP(allocation_model, p_independent) for allocation_model in allocation_models]
    return AllocationLPs(; allocation_models, lps)
end

"""
Optimize the allocation LPs of all subnetworks for one allocation timestep, like `update_allocation!`
does with the JuMP problems, up to reading the results. The scaling factors and the linearization of
the flows are those of this timestep, see `update_scaling!` and `linearize_flows!`.

With a primary network, the secondary networks first find the demands they ask from the primary
network, then the primary network allocates, and then the secondary networks allocate what the
primary network allocated to them.

Returns the model status of HiGHS, and the subnetwork and stage of a failed solve or zeros.
"""
function optimize_allocation_lps!(
        allocation_lps::AllocationLPs,
        p::Parameters,
        t::Float64,
        Δt::Float64,
        linearization::FlowLinearization,
        t_known::Float64,
    )::Tuple{Int32, Int32, Int}
    (; allocation_models, lps, secondary_indices, secondary_networks, primary_index) =
        allocation_lps
    (; primary_network_connections) = p.p_independent.allocation

    # The results of the previous optimizations have been read, or the optimization failed,
    # so undo the hand-over of their stages before any bounds are updated
    foreach(release_allocation_lp_stages!, lps)

    for i in secondary_indices
        set_allocation_lp_values!(lps[i], allocation_models[i], p, t, Δt, linearization, t_known)
    end

    if !iszero(primary_index)
        # Collect the demands of the secondary networks on the primary network
        for i in secondary_indices
            lp = lps[i]
            allocation_model = allocation_models[i]
            (; subnetwork_id) = allocation_model
            preprocess_allocation_lp_demand_collection!(lp, allocation_model, p.p_independent)
            status, failed_stage = optimize_allocation_lp!(
                lp,
                allocation_model;
                primary_network_connections = primary_network_connections[subnetwork_id],
            )
            allocation_lp_is_optimal(status) || return status, subnetwork_id, failed_stage
            # The allocation to this network solves its LP again, with new flow bounds
            release_allocation_lp_stages!(lp)
        end

        set_allocation_lp_values!(
            lps[primary_index],
            allocation_models[primary_index],
            p,
            t,
            Δt,
            linearization,
            t_known;
            secondary_networks,
        )
    end

    # Allocate in all networks, starting with the primary network if it exists
    for (i, (lp, allocation_model)) in enumerate(zip(lps, allocation_models))
        status, failed_stage = optimize_allocation_lp!(lp, allocation_model)
        allocation_lp_is_optimal(status) ||
            return status, allocation_model.subnetwork_id, failed_stage
        i == primary_index &&
            allocate_allocation_lp_flows_to_subnetworks!(allocation_lps, primary_network_connections)
    end
    return HiGHS.kHighsModelStatusOptimal, Int32(0), 0
end

"""
Let the inlets of a secondary network take water from the primary network only, so that its demands
are collected up to the capacity of the inlets. This follows `preprocess_demand_collection!`.
"""
function preprocess_allocation_lp_demand_collection!(
        lp::AllocationLP,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; subnetwork_id) = allocation_model
    for link in p_independent.allocation.primary_network_connections[subnetwork_id]
        column = (AllocationLPColumn.flow, link)
        lower, upper = get_allocation_lp_bounds(lp, column)
        set_allocation_lp_bounds!(lp, column, max(0.0, lower), upper)
    end
    return nothing
end

"""
Set the demands that a secondary network asks from the primary network in the LP of the primary
network, like the demands of a node, see `set_allocation_lp_demands!`. This follows
`set_secondary_network_demands!`.
"""
function set_allocation_lp_secondary_network_demands!(
        lp::AllocationLP,
        primary_model::AllocationModel,
        secondary_model::AllocationModel,
        demand_priorities_all::Vector{Int32},
    )::Nothing
    (; secondary_network_demand, has_demand_priority) = secondary_model
    blocks = ALLOCATION_LP_FLOW_DEMAND_BLOCKS[3]
    scale = secondary_model.scaling.flow / primary_model.scaling.flow

    for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
        has_demand_priority[demand_priority_idx] || continue
        average_row = (AllocationLPRow.average_flow_unit_error_constraint, demand_priority)
        for (link, demands) in secondary_network_demand
            key = (link, demand_priority)
            d = demands[demand_priority_idx] * scale

            # Demand is upper bound of what is allocated
            set_allocation_lp_bounds!(lp, (blocks.allocated, key), 0.0, d)

            # d * error - slack + allocated = d
            row = (blocks.relative_error_constraint, key)
            set_allocation_lp_coefficient!(lp, row, (blocks.error_first, key), d)
            set_allocation_lp_rhs!(lp, row, d)

            # The definition of the average relative flow unit error
            set_allocation_lp_coefficient!(lp, average_row, (blocks.error_first, key), -d)
            add_to_allocation_lp_coefficient!(
                lp, average_row, (AllocationLPColumn.average_flow_unit_error, demand_priority), d
            )
        end
    end
    return nothing
end

"""
Fix the flow through the inlets of each secondary network at what the primary network allocated
to it. This follows `allocate_flows_to_subnetwork`.
"""
function allocate_allocation_lp_flows_to_subnetworks!(
        allocation_lps::AllocationLPs,
        primary_network_connections,
    )::Nothing
    (; allocation_models, lps, secondary_indices, primary_index) = allocation_lps
    primary_lp = lps[primary_index]
    primary_model = allocation_models[primary_index]

    for i in secondary_indices
        lp = lps[i]
        allocation_model = allocation_models[i]
        scale = primary_model.scaling.flow / allocation_model.scaling.flow
        for link in primary_network_connections[allocation_model.subnetwork_id]
            column = allocation_lp_column(primary_lp, AllocationLPColumn.flow, link)
            allocated = primary_lp.col_value[column] * scale
            set_allocation_lp_bounds!(lp, (AllocationLPColumn.flow, link), allocated, allocated)
        end
    end
    return nothing
end
