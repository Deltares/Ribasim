"""
Set the values of the allocation LP for one allocation timestep: the coefficients of the
matrix, the bounds of the rows and the bounds of the columns. The pattern of the matrix
doesn't change, see `AllocationModel`.

In order, these are the flow bounds, the data of the simulation (`set_allocation_lp_simulation_data!`),
the demands (`set_allocation_lp_demands!`), the flow bounds of the UserDemands, the normalization of
the demands in flow units (`normalize_allocation_lp_flow_demand!`), which nodes are controlled by
allocation (`set_allocation_lp_allocation_control!`), and last the stage costs with their factors
(`set_allocation_lp_stage_cost_scales!`). The bounds,
coefficients and costs that follow from the demands are derived from the demands directly, not
read back from the LP. All values are in physical units.

Not yet set are the values that follow from the solutions of other subnetworks, which are the
secondary network demands in the primary network and the allocated flows to the secondary networks.
"""
function set_allocation_lp_values!(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
        linearization::FlowLinearization,
        t_known::Float64;
        secondary_networks = (),
    )::Nothing
    # The flow bounds come before the simulation data, which fixes the flows of the FlowBoundaries
    update_allocation_lp_flow_bounds!(allocation_model, p, t, Δt_allocation)
    set_allocation_lp_simulation_data!(
        allocation_model, p, t, Δt_allocation, linearization, t_known
    )
    set_allocation_lp_demands!(allocation_model, p, t, Δt_allocation, secondary_networks)
    update_allocation_lp_user_demand_flow_bounds!(allocation_model, p, t, Δt_allocation)
    normalize_allocation_lp_flow_demand!(allocation_model)
    set_allocation_lp_allocation_control!(allocation_model, p.p_independent)
    update_allocation_lp_stage_costs!(allocation_model)
    set_allocation_lp_stage_cost_scales!(allocation_model)
    return nothing
end

"""
Whether a Pump, Outlet or TabulatedRatingCurve is controlled by allocation, which a DiscreteControl
node can switch.
"""
function is_allocation_controlled(p_independent::ParametersIndependent, node_id::NodeID)::Bool
    (; pump, outlet, tabulated_rating_curve) = p_independent
    return if node_id.type == NodeType.Pump
        pump.allocation_controlled[node_id.idx]
    elseif node_id.type == NodeType.Outlet
        outlet.allocation_controlled[node_id.idx]
    elseif node_id.type == NodeType.TabulatedRatingCurve
        tabulated_rating_curve.allocation_controlled[node_id.idx]
    else
        error("$node_id can't be controlled by allocation.")
    end
end

"""
A node on the edge of a subnetwork has no linearized flow-level relation in the LP, and a
TabulatedRatingCurve flowing from a Basin in another subnetwork no capacity bound, see
`allocation_lp_has_basins`. Whether such a node is controlled by allocation must not need these.
"""
function check_allocation_lp_allocation_control(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
        key::AllocationLPKey,
    )::Nothing
    node_id = key.node
    controlled = is_allocation_controlled(p_independent, node_id)
    row_block = if controlled
        node_id.type == NodeType.TabulatedRatingCurve || return nothing
        AllocationLPRowBlock.tabulated_rating_curve_capacity_constraint
    elseif node_id.type == NodeType.Pump
        AllocationLPRowBlock.pump_constraint
    elseif node_id.type == NodeType.Outlet
        AllocationLPRowBlock.outlet_constraint
    else
        AllocationLPRowBlock.tabulated_rating_curve_constraint
    end
    haskey(allocation_model.row_position[allocation_lp_block_index(row_block)], key) || error(
        "$node_id is $(controlled ? "" : "not ")controlled by allocation, which needs the storage of a Basin in another subnetwork.",
    )
    return nothing
end

function switch_off_allocation_lp_row!(allocation_model::AllocationModel, row)::Nothing
    i = allocation_lp_row(allocation_model, row...)
    allocation_model.lp.row_lower[i] = -Inf
    allocation_model.lp.row_upper[i] = Inf
    return nothing
end

"""
Switch the rows of the Pumps, Outlets and TabulatedRatingCurves between control by allocation and
their linearized flow-level relation, as their `allocation_controlled` says, which a DiscreteControl
node can switch. The rows that don't hold are free, and the columns that only these rows use are
fixed at 0. This way the pattern of the LP stays the same when a node is switched between control by
allocation and its flow-level relation. The rows that hold got their values before.

The weights of the flow change stage increase slightly over the nodes that are controlled by
allocation, in the order of their node types and IDs, so that ties between them are broken the same
way every time.
"""
function set_allocation_lp_allocation_control!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    # The linearized flow-level relation only holds without control by allocation
    for block in (
            AllocationLPRowBlock.tabulated_rating_curve_constraint,
            AllocationLPRowBlock.pump_constraint,
            AllocationLPRowBlock.outlet_constraint,
        )
        for key in allocation_lp_keys(allocation_model, block)
            is_allocation_controlled(p_independent, key.node) &&
                switch_off_allocation_lp_row!(allocation_model, (block, key))
        end
    end

    # The capacity of a TabulatedRatingCurve only holds with control by allocation
    for key in allocation_lp_keys(allocation_model, AllocationLPRowBlock.tabulated_rating_curve_capacity_constraint)
        is_allocation_controlled(p_independent, key.node) ||
            switch_off_allocation_lp_row!(allocation_model, (AllocationLPRowBlock.tabulated_rating_curve_capacity_constraint, key))
    end

    # The flow change only counts with control by allocation
    flow_change_ids = allocation_lp_keys(allocation_model, AllocationLPColumnBlock.flow_change)
    n_controlled = count(key -> is_allocation_controlled(p_independent, key.node), flow_change_ids)
    # Every LP has a flow change stage, which is the last one
    flow_change_stage = allocation_model.stages[findlast(stage -> stage.type == AllocationObjectiveType.flow_change, allocation_model.stages)::Int]
    i_controlled = 0
    for (k, key) in enumerate(flow_change_ids)
        node_id = key.node
        check_allocation_lp_allocation_control(allocation_model, p_independent, key)
        column = (AllocationLPColumnBlock.flow_change, key)
        if is_allocation_controlled(p_independent, node_id)
            i_controlled += 1
            set_allocation_lp_bounds!(allocation_model, column, 0.0, Inf)
            flow_change_stage.coefficients[k] =
                1.0 + FLOW_CHANGE_WEIGHT_SPREAD * (i_controlled - 1) / max(n_controlled - 1, 1)
        else
            set_allocation_lp_bounds!(allocation_model, column, 0.0, 0.0)
            for sign in (-1, 1)
                switch_off_allocation_lp_row!(allocation_model, (AllocationLPRowBlock.flow_change_constraint, (node_id, sign)))
            end
            flow_change_stage.coefficients[k] = 0.0
        end
    end
    return nothing
end

"""
Update the costs of the stages of the lexicographic optimization which follow the demands in flow
units, see `AllocationLPCostSource`.
"""
function update_allocation_lp_stage_costs!(allocation_model::AllocationModel)::Nothing
    (; flow_unit_demand, flow_unit_demand_total) = allocation_model
    for stage in allocation_model.stages
        (; cost_source, coefficients, source_columns, demand_priority_idx) = stage
        cost_source == AllocationLPCostSource.static && continue
        total = flow_unit_demand_total[demand_priority_idx]
        for (k, column) in enumerate(source_columns)
            d = flow_unit_demand[column]
            coefficients[k] = if cost_source == AllocationLPCostSource.normalized_demand
                # As in `normalize_allocation_lp_flow_demand!`
                iszero(total) ? d : d / total
            else
                iszero(d) ? 0.0 : 1.0
            end
        end
    end
    return nothing
end

"""
Set the factor of the costs of each stage: the power of two nearest to the inverse of its largest
cost, so that its largest cost is about 1 and multiplying by it is exact. HiGHS compares the reduced
costs with an absolute tolerance, and the costs of the stages differ by orders of magnitude.
"""
function set_allocation_lp_stage_cost_scales!(allocation_model::AllocationModel)::Nothing
    (; stages, stage_cost_scale) = allocation_model
    for (stage_idx, stage) in enumerate(stages)
        largest_cost = maximum(abs, stage.coefficients; init = 0.0)
        stage_cost_scale[stage_idx] = iszero(largest_cost) ? 1.0 : exp2(round(-log2(largest_cost)))
    end
    return nothing
end

# Setting and getting single values. These look up the position of the identifiers in a `Dict`,
# which doesn't allocate and takes a small part of an allocation step compared to HiGHS.

"The index in `A.nzval` of the entry in a row and column, or 0 if it isn't stored in the matrix"
function allocation_lp_slot(A::SparseMatrixCSC, row::Int, column::Int)::Int
    range = nzrange(A, column)
    # The row indices within a column are sorted
    i = searchsortedfirst(view(rowvals(A), range), row)
    return i ≤ length(range) && rowvals(A)[range[i]] == row ? range[i] : 0
end

function allocation_lp_slot(
        allocation_model::AllocationModel,
        (row_block, row_key),
        (column_block, column_key),
    )::Int
    slot = allocation_lp_slot(
        allocation_model.lp.A,
        allocation_lp_row(allocation_model, row_block, row_key),
        allocation_lp_column(allocation_model, column_block, column_key),
    )
    iszero(slot) && error(
        "The allocation LP has no entry in the row $row_block $row_key and the column $column_block $column_key.",
    )
    return slot
end

function set_allocation_lp_coefficient!(
        allocation_model::AllocationModel,
        row,
        column,
        value::Float64,
    )::Nothing
    nonzeros(allocation_model.lp.A)[allocation_lp_slot(allocation_model, row, column)] = value
    return nothing
end

function get_allocation_lp_coefficient(
        allocation_model::AllocationModel,
        row,
        column,
    )::Float64
    return nonzeros(allocation_model.lp.A)[allocation_lp_slot(allocation_model, row, column)]
end

"""
Set the right hand side of a row: both bounds for an equality, and the finite bound for an
inequality, see `ALLOCATION_LP_ROWS_GREATER` and `ALLOCATION_LP_ROWS_LESS`.
"""
function set_allocation_lp_rhs!(
        allocation_model::AllocationModel,
        (block, key),
        value::Float64,
    )::Nothing
    row = allocation_lp_row(allocation_model, block, key)
    allocation_model.lp.row_lower[row] = block in ALLOCATION_LP_ROWS_LESS ? -Inf : value
    allocation_model.lp.row_upper[row] = block in ALLOCATION_LP_ROWS_GREATER ? Inf : value
    return nothing
end

function set_allocation_lp_bounds!(
        allocation_model::AllocationModel,
        (block, key),
        lower::Float64,
        upper::Float64,
    )::Nothing
    column = allocation_lp_column(allocation_model, block, key)
    allocation_model.lp.col_lower[column] = lower
    allocation_model.lp.col_upper[column] = upper
    return nothing
end

function get_allocation_lp_bounds(
        allocation_model::AllocationModel,
        (block, key),
    )::Tuple{Float64, Float64}
    column = allocation_lp_column(allocation_model, block, key)
    return allocation_model.lp.col_lower[column], allocation_model.lp.col_upper[column]
end

"""
Transfer data about physical processes from the simulation to the LP.
`linearization` holds the linearized flows at the end of the allocation timestep, see
`linearize_flows!`.
"""
function set_allocation_lp_simulation_data!(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
        linearization::FlowLinearization,
        t_known::Float64,
    )::Nothing
    (; basin, flow_boundary, user_demand, tabulated_rating_curve) = p.p_independent

    # FlowBoundary flows are known at the intervention time, but LevelBoundary levels are
    # read with foresight at the end of the allocation timestep.
    t_level = t + Δt_allocation

    set_allocation_lp_simulation_data!(allocation_model, basin, p, Δt_allocation)
    set_allocation_lp_simulation_data!(allocation_model, flow_boundary, t_known)
    set_allocation_lp_linearized_connectors!(allocation_model, p.p_independent, linearization)
    set_allocation_lp_simulation_data!(allocation_model, tabulated_rating_curve, p, t_level)
    set_allocation_lp_simulation_data!(allocation_model, user_demand, t)
    set_allocation_lp_flow_change_rhs!(allocation_model, p.p_independent)
    return nothing
end

function set_allocation_lp_simulation_data!(
        allocation_model::AllocationModel,
        basin::Basin,
        p::Parameters,
        Δt_allocation::Float64,
    )::Nothing
    (;
        node_ids_in_subnetwork,
        explicit_positive_forcing_volume,
        implicit_negative_forcing_volume,
    ) = allocation_model
    (; basin_ids_subnetwork) = node_ids_in_subnetwork
    (; current_storage) = p.current_basin_properties

    for (k, basin_id) in enumerate(basin_ids_subnetwork)
        idx = basin_id.idx
        storage_now = current_storage[idx]

        # No upper bound: Basin profiles extrapolate above their top
        set_allocation_lp_bounds!(
            allocation_model, (AllocationLPColumnBlock.basin_storage_change, basin_id), -storage_now, Inf
        )

        A = get_area_from_storage(basin, idx, storage_now)
        (; vertical_flux) = basin
        explicit_positive_forcing_volume[k] =
            (
            vertical_flux.precipitation[idx] +
                vertical_flux.drainage[idx] +
                vertical_flux.surface_runoff[idx]
        ) * Δt_allocation
        implicit_negative_forcing_volume[k] =
            (
            A * vertical_flux.potential_evaporation[idx] +
                vertical_flux.infiltration[idx]
        ) * Δt_allocation

        # The semi-implicit discretization of the water balance
        row = (AllocationLPRowBlock.volume_conservation, basin_id)
        for other_id in basin.inflow_ids[idx]
            set_allocation_lp_coefficient!(
                allocation_model, row, (AllocationLPColumnBlock.flow, (other_id, basin_id)), -Δt_allocation
            )
        end
        for other_id in basin.outflow_ids[idx]
            set_allocation_lp_coefficient!(
                allocation_model, row, (AllocationLPColumnBlock.flow, (basin_id, other_id)), Δt_allocation
            )
        end
        set_allocation_lp_rhs!(allocation_model, row, explicit_positive_forcing_volume[k])
        set_allocation_lp_coefficient!(
            allocation_model,
            row,
            (AllocationLPColumnBlock.low_storage_factor, basin_id),
            implicit_negative_forcing_volume[k],
        )
    end
    return nothing
end

function set_allocation_lp_simulation_data!(
        allocation_model::AllocationModel,
        flow_boundary::FlowBoundary,
        t::Float64,
    )::Nothing
    (; node_ids_in_subnetwork) = allocation_model
    for node_id in node_ids_in_subnetwork.flow_boundary_ids_subnetwork
        flow_rate = boundary_flow_rate(flow_boundary, node_id.idx, t)
        link = flow_boundary.outflow_link[node_id.idx].link
        set_allocation_lp_bounds!(allocation_model, (AllocationLPColumnBlock.flow, link), flow_rate, flow_rate)
    end
    return nothing
end

"""
Set the linearized flow constraints of the connector nodes which are not controlled by
allocation: the flow at the linearization point plus its derivatives to the storage changes of the
Basins at both sides.
"""
function set_allocation_lp_linearized_connectors!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
        linearization::FlowLinearization,
    )::Nothing
    (; inflow_id, downlink_level_id, flow_ranges) = p_independent
    (; q0, ∂q_∂s_up, ∂q_∂s_down) = linearization

    for block in (
            AllocationLPRowBlock.linear_resistance_constraint,
            AllocationLPRowBlock.manning_resistance_constraint,
            AllocationLPRowBlock.tabulated_rating_curve_constraint,
            AllocationLPRowBlock.pump_constraint,
            AllocationLPRowBlock.outlet_constraint,
        )
        for key in allocation_lp_keys(allocation_model, block)
            node_id = key.node
            flow_idx = flow_ranges.horizontal[node_type_map[node_id.type]][node_id.idx]
            row = (block, node_id)
            upstream_id = inflow_id[flow_idx]
            downstream_id = downlink_level_id[flow_idx]
            q0_node = q0.flow[flow_idx]

            # The Basin whose low_storage_factor governs this flow, matching the
            # upstream/downstream selection in low_storage_factor_resistance_node.
            # The flow direction (and so this Basin) can flip between allocation steps, so
            # reset the coefficients of both candidates.
            relevant_id = q0_node > 0 ? upstream_id : downstream_id
            for basin_id in (upstream_id, downstream_id)
                basin_id.is_basin || continue
                set_allocation_lp_coefficient!(allocation_model, row, (AllocationLPColumnBlock.low_storage_factor, basin_id), 0.0)
            end
            if relevant_id.is_basin
                set_allocation_lp_coefficient!(
                    allocation_model, row, (AllocationLPColumnBlock.low_storage_factor, relevant_id), -q0_node
                )
                set_allocation_lp_rhs!(allocation_model, row, 0.0)
            else
                set_allocation_lp_rhs!(allocation_model, row, q0_node)
            end

            # Only linearize if the level comes from a Basin
            upstream_id.is_basin && set_allocation_lp_storage_derivative!(
                allocation_model, row, upstream_id, ∂q_∂s_up.flow[flow_idx]
            )
            downstream_id.is_basin && set_allocation_lp_storage_derivative!(
                allocation_model, row, downstream_id, ∂q_∂s_down.flow[flow_idx]
            )
        end
    end
    return nothing
end

function set_allocation_lp_storage_derivative!(
        allocation_model::AllocationModel,
        row,
        basin_id::NodeID,
        ∂q_∂s::Float64,
    )::Nothing
    set_allocation_lp_coefficient!(
        allocation_model, row, (AllocationLPColumnBlock.basin_storage_change, basin_id), -∂q_∂s
    )
    return nothing
end

"""
Bound the flow of allocation controlled TabulatedRatingCurves by their linearized capacity.
"""
function set_allocation_lp_simulation_data!(
        allocation_model::AllocationModel,
        tabulated_rating_curve::TabulatedRatingCurve,
        p::Parameters,
        t_level::Float64,
    )::Nothing
    (; current_area) = p.current_basin_properties
    (; interpolations, current_interpolation_index) = tabulated_rating_curve

    for key in allocation_lp_keys(allocation_model, AllocationLPRowBlock.tabulated_rating_curve_capacity_constraint)
        node_id = key.node
        row = (AllocationLPRowBlock.tabulated_rating_curve_capacity_constraint, node_id)
        inflow_id = tabulated_rating_curve.inflow_link[node_id.idx].link[1]
        h_a = get_level(NaN, p, inflow_id, t_level)
        qh = interpolations[current_interpolation_index[node_id.idx](t_level)]
        factor = level_reduction_factor(tabulated_rating_curve, node_id, p, t_level)
        capacity = factor * qh(h_a)
        # Treat what is left of the capacity as closed when it is negligible
        closed = is_negligible_capacity(factor, capacity)
        set_allocation_lp_rhs!(allocation_model, row, closed ? 0.0 : capacity)
        if inflow_id.type == NodeType.Basin
            set_allocation_lp_storage_derivative!(
                allocation_model,
                row,
                inflow_id,
                closed ? 0.0 : factor * forward_diff(qh, h_a) / current_area[inflow_id.idx],
            )
        end
    end
    return nothing
end

function set_allocation_lp_simulation_data!(
        allocation_model::AllocationModel,
        user_demand::UserDemand,
        t::Float64,
    )::Nothing
    (; inflow_links) = user_demand

    # The return factor is a rate, at the start of the time step.
    # The return-flow constraint is: return_flow = return_factor * Σ inflow
    for key in allocation_lp_keys(allocation_model, AllocationLPRowBlock.user_demand_return_flow)
        node_id = key.node
        return_factor = user_demand.return_factor[node_id.idx](t)
        for link_metadata in inflow_links[node_id.idx]
            set_allocation_lp_coefficient!(
                allocation_model,
                (AllocationLPRowBlock.user_demand_return_flow, node_id),
                (AllocationLPColumnBlock.flow, link_metadata.link),
                -return_factor,
            )
        end
    end

    # The return flow into a Junction node is the total return flow
    for key in allocation_lp_keys(allocation_model, AllocationLPRowBlock.user_demand_return_flow_junction)
        link = allocation_lp_link(key)
        return_factor = user_demand.return_factor[link[1].idx](t)
        for link_metadata in inflow_links[link[1].idx]
            set_allocation_lp_coefficient!(
                allocation_model,
                (AllocationLPRowBlock.user_demand_return_flow_junction, link),
                (AllocationLPColumnBlock.flow, link_metadata.link),
                -return_factor,
            )
        end
    end
    return nothing
end

"""
Set the flows of the previous allocation timestep in the flow change constraints
`flow_change ≥ ±(flow - previous_flow)`. The previous flow is the flow rate last set by
allocation, or at the start of the simulation the one from the input.
"""
function set_allocation_lp_flow_change_rhs!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; pump, outlet, tabulated_rating_curve) = p_independent

    for key in allocation_lp_keys(allocation_model, AllocationLPRowBlock.flow_change_constraint)
        node_id, sign = key.node, key.index
        # The flow rate per node type: a variable that holds one of these node types allocates
        previous_flow = if node_id.type == NodeType.Pump
            pump.flow_rate[node_id.idx]
        elseif node_id.type == NodeType.Outlet
            outlet.flow_rate[node_id.idx]
        else
            tabulated_rating_curve.flow_rate[node_id.idx]
        end
        # flow_change - sign * flow ≥ -sign * previous_flow
        set_allocation_lp_rhs!(allocation_model, (AllocationLPRowBlock.flow_change_constraint, (node_id, sign)), -sign * previous_flow)
    end
    return nothing
end

"""
Set the demands in the LP: the upper bounds of what is allocated to a demand and the errors with
respect to the demand. The demands in flow units are kept per column and summed per demand priority
and per UserDemand, for the normalization, the stage costs and the flow bounds of the UserDemands.
"""
function set_allocation_lp_demands!(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
        secondary_networks,
    )::Nothing
    (; node_ids_in_subnetwork, user_demand_total, flow_unit_demand_total) = allocation_model
    (; user_demand, flow_demand, level_demand) = p.p_independent

    fill!(user_demand_total, 0.0)
    fill!(flow_unit_demand_total, 0.0)

    # The coefficients of the average storage errors are the numbers of Basins with a LevelDemand,
    # set below for the priorities that have one. Every objective has its last stage once.
    for stage in allocation_model.stages
        stage.last_of_objective || continue
        (; type, demand_priority) = stage
        if type == AllocationObjectiveType.demand_storage
            for side in (:lower, :upper)
                set_allocation_lp_coefficient!(
                    allocation_model,
                    (AllocationLPRowBlock.average_storage_unit_error_constraint, (demand_priority, side)),
                    (allocation_lp_level_blocks(side).average, demand_priority),
                    0.0,
                )
            end
        end
    end

    set_allocation_lp_demands!(
        allocation_model,
        user_demand,
        node_ids_in_subnetwork.user_demand_ids_subnetwork,
        ALLOCATION_LP_FLOW_DEMAND_BLOCKS[1],
        p,
        t,
        Δt_allocation,
    )
    set_allocation_lp_demands!(
        allocation_model,
        flow_demand,
        node_ids_in_subnetwork.flow_demand_ids_subnetwork,
        ALLOCATION_LP_FLOW_DEMAND_BLOCKS[2],
        p,
        t,
        Δt_allocation,
    )
    set_allocation_lp_demands!(allocation_model, level_demand, p, t, Δt_allocation)

    # The primary network allocates to the demands that the secondary networks reported
    for secondary_network in secondary_networks
        set_allocation_lp_secondary_network_demands!(
            allocation_model, secondary_network, p.p_independent.allocation.demand_priorities_all
        )
    end
    return nothing
end

function set_allocation_lp_demands!(
        allocation_model::AllocationModel,
        node::Union{UserDemand, FlowDemand},
        demand_node_ids_subnetwork::Vector{NodeID},
        blocks::NamedTuple,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
    )::Nothing
    (; demand_priorities_all) = p.p_independent.allocation
    (; has_demand_priority, demand, demand_interpolation) = node
    (; user_demand_total, flow_unit_demand, flow_unit_demand_total) = allocation_model
    is_flow_demand = (node isa FlowDemand)

    allocated_block = blocks.allocated
    error_block = blocks.error_first
    row_block = blocks.relative_error_constraint

    for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
        any(
            has_demand_priority[node_id.idx, demand_priority_idx] for
                node_id in demand_node_ids_subnetwork
        ) || continue

        stage_idx = findfirst(stage -> stage.demand_priority == demand_priority, allocation_model.stages)
        (allocation_model.stages[stage_idx].type != AllocationObjectiveType.demand_flow) && continue

        for (i, node_id) in enumerate(demand_node_ids_subnetwork)
            !has_demand_priority[node_id.idx, demand_priority_idx] && continue

            # Update transient demands, using the demand value at the beginning of the allocation time step
            if is_flow_demand || node.demand_from_timeseries[node_id.idx]
                demand[node_id.idx, demand_priority_idx] =
                    demand_interpolation[node_id.idx][demand_priority_idx](t)
            end

            # The node that has the demand
            node_id_with_demand =
                is_flow_demand ? node.inflow_link[node_id.idx].link[2] : node_id
            key = (node_id_with_demand, demand_priority)

            d = demand[node_id.idx, demand_priority_idx]

            # Demand is upper bound of what is allocated
            lower = 0.0
            upper = d
            if is_flow_demand &&
                    demand_priority_idx == findfirst(view(has_demand_priority, node_id.idx, :))
                # Flow through a node with a flow demand can still be negative, so allow the
                # allocated amount for the earliest priority to account for this
                flow_lower, flow_upper = get_allocation_lp_bounds(
                    allocation_model, (AllocationLPColumnBlock.flow, node.inflow_link[node_id.idx].link)
                )
                lower = isfinite(flow_lower) ? min(0.0, flow_lower) : -Inf
                set_allocation_lp_bounds!(
                    allocation_model,
                    (AllocationLPColumnBlock.flow_demand_extra, node_id_with_demand),
                    0.0,
                    isfinite(flow_upper) ? max(0.0, flow_upper) : Inf,
                )
            end
            if !is_flow_demand
                # The demand priorities fill the capacity of the UserDemand in their order,
                # what does not fit is a shortage. Σ Q_in = Σ allocated, so this caps the
                # total inflow, also over multiple inflow links.
                capacity = user_demand_max_flow_rate(node, node_id, t, Δt_allocation)
                upper = clamp(capacity - user_demand_total[i], 0.0, d)
            end
            set_allocation_lp_bounds!(allocation_model, (allocated_block, key), lower, upper)

            # d * error + allocated ≥ d, so the error is at least the fraction of the
            # demand which is not allocated
            row = (row_block, key)
            set_allocation_lp_coefficient!(allocation_model, row, (error_block, key), d)
            set_allocation_lp_rhs!(allocation_model, row, d)

            flow_unit_demand[allocation_lp_column(allocation_model, error_block, key)] = d
            flow_unit_demand_total[demand_priority_idx] += d
            is_flow_demand || (user_demand_total[i] += d)
        end
    end
    return nothing
end

function set_allocation_lp_demands!(
        allocation_model::AllocationModel,
        level_demand::LevelDemand,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
    )::Nothing
    (; p_independent, current_basin_properties) = p
    (; current_level, current_area, current_storage) = current_basin_properties
    (; basin, allocation) = p_independent
    (; demand_priorities_all) = allocation
    (; has_demand_priority, min_level, max_level, storage_demand) = level_demand
    (
        ;
        node_ids_in_subnetwork,
        level_demand_area_sum,
        level_demand_count,
        level_demand_area_scale,
    ) = allocation_model
    (; basin_ids_subnetwork_with_level_demand) = node_ids_in_subnetwork

    # Normalize level errors with the mean current area of the basins participating
    # in each priority. This preserves the fairness objective while keeping its
    # coefficients near one for large basins.
    fill!(level_demand_area_sum, 0.0)
    fill!(level_demand_count, 0)
    fill!(level_demand_area_scale, 0.0)
    for basin_id in basin_ids_subnetwork_with_level_demand
        level_demand_id = basin.level_demand_id[basin_id.idx]
        A = current_area[basin_id.idx]
        for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
            !has_demand_priority[level_demand_id.idx, demand_priority_idx] && continue
            isfinite(A) && A > 0 || error(
                "LevelDemand Basin $basin_id has invalid area $A for demand priority $demand_priority.",
            )
            level_demand_area_sum[demand_priority_idx] += A
            level_demand_count[demand_priority_idx] += 1
        end
    end
    for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
        count = level_demand_count[demand_priority_idx]
        iszero(count) && continue
        level_demand_area_scale[demand_priority_idx] =
            level_demand_area_sum[demand_priority_idx] / count
        for side in (:lower, :upper)
            set_allocation_lp_coefficient!(
                allocation_model,
                (AllocationLPRowBlock.average_storage_unit_error_constraint, (demand_priority, side)),
                (allocation_lp_level_blocks(side).average, demand_priority),
                Float64(count),
            )
        end
    end

    for basin_id in basin_ids_subnetwork_with_level_demand
        level_demand_id = basin.level_demand_id[basin_id.idx]

        level_now = current_level[basin_id.idx]
        level_min_prev_priority = basin_bottom(basin, basin_id)
        level_max_prev_priority = Inf
        A = current_area[basin_id.idx]
        storage_now = current_storage[basin_id.idx]

        for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
            !has_demand_priority[level_demand_id.idx, demand_priority_idx] && continue
            key = (basin_id, demand_priority)

            # Use the min and max level at the end of the allocation time step
            level_min =
                min_level[level_demand_id.idx][demand_priority_idx](t + Δt_allocation)
            level_max =
                max_level[level_demand_id.idx][demand_priority_idx](t + Δt_allocation)

            target_storage_min = get_storage_from_level(basin, basin_id.idx, level_min)
            target_storage_max = get_storage_from_level(basin, basin_id.idx, level_max)

            d_in =
                get_storage_from_level(basin, basin_id.idx, level_min) -
                get_storage_from_level(
                basin,
                basin_id.idx,
                clamp(level_now, level_min_prev_priority, level_min),
            )
            d_in = isnan(d_in) ? 0.0 : d_in

            d_out =
                get_storage_from_level(
                basin,
                basin_id.idx,
                clamp(level_now, level_max, level_max_prev_priority),
            ) - get_storage_from_level(basin, basin_id.idx, level_max)
            d_out = isnan(d_out) ? 0.0 : d_out

            # Set current and starting storage in error constraints. Without a level on a side
            # its right hand side is -Inf, which leaves the row free.
            set_allocation_lp_rhs!(
                allocation_model,
                (AllocationLPRowBlock.storage_constraint_lower, key),
                target_storage_min - storage_now,
            )
            set_allocation_lp_rhs!(
                allocation_model,
                (AllocationLPRowBlock.storage_constraint_upper, key),
                storage_now - target_storage_max,
            )

            # Convert storage error to normalized level error for fairness.
            # The common priority-specific area scale preserves the objective order.
            A_scale = level_demand_area_scale[demand_priority_idx]
            for side in (:lower, :upper)
                set_allocation_lp_coefficient!(
                    allocation_model,
                    (AllocationLPRowBlock.level_demand_fairness_error_constraint, (basin_id, demand_priority, side)),
                    (allocation_lp_level_blocks(side).error_first, key),
                    -A_scale / A,
                )
            end

            storage_demand[basin_id][demand_priority_idx] = d_in - d_out

            level_min_prev_priority = level_min
            level_max_prev_priority = level_max
        end
    end
    return nothing
end

"""
Set the bounds of the flows, from the capacities of the nodes they connect.
"""
function update_allocation_lp_flow_bounds!(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
    )::Nothing
    (; flow_links_subnetwork) = allocation_model
    for flow_link in flow_links_subnetwork
        lower, upper = -Inf, Inf
        for node_id in flow_link
            node_lower, node_upper =
                connector_flow_capacity_bounds(node_id, p, t, Δt_allocation)
            lower = max(lower, node_lower)
            upper = min(upper, node_upper)
        end
        lower ≤ upper || error("Empty flow capacity interval [$lower, $upper] for $flow_link.")

        set_allocation_lp_bounds!(allocation_model, (AllocationLPColumnBlock.flow, flow_link), lower, upper)
    end
    return nothing
end

"""
The max_flow_rate of a UserDemand over an allocation timestep. Like for Pump and Outlet this is
the smallest over the timestep, since allocation assigns a single flow rate for the whole step.
"""
function user_demand_max_flow_rate(
        user_demand::UserDemand,
        node_id::NodeID,
        t::Float64,
        Δt_allocation::Float64,
    )::Float64
    max_flow_rate = user_demand.max_flow_rate[node_id.idx]
    return min(max_flow_rate(t), max_flow_rate(t + Δt_allocation))
end

function update_allocation_lp_user_demand_flow_bounds!(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
    )::Nothing
    (; node_ids_in_subnetwork, user_demand_total) = allocation_model
    (; user_demand_ids_subnetwork) = node_ids_in_subnetwork
    (; p_independent) = p
    (; user_demand, level_difference_threshold) = p_independent

    for (i, node_id) in enumerate(user_demand_ids_subnetwork)
        capacity = min(user_demand_total[i], user_demand_max_flow_rate(user_demand, node_id, t, Δt_allocation))
        min_level = user_demand.min_level[node_id.idx]
        for link_metadata in user_demand.inflow_links[node_id.idx]
            # The physical layer reduces the abstraction from a Basin in the
            # level_difference_threshold above the min_level, by multiplying the allocated flow
            # rate. Allocation reduces it one threshold higher, so that what it allocates can be
            # abstracted. This uses the level at the start of the timestep.
            # A Junction has no level, and its min_level is not used.
            source_id = link_metadata.link[1]
            f_reduction = 1.0
            if source_id.is_basin
                # Outside of automatic differentiation get_level ignores the storage argument
                source_level = get_level(0.0, p, source_id, t)
                # An allocated inflow can raise the level. Without this a UserDemand at its
                # min_level would never get a supply, since nothing would ask for the water.
                f_reduction = max(
                    reduction_factor(
                        source_level - min_level - level_difference_threshold,
                        level_difference_threshold,
                    ),
                    allocated_inflow_reduction_factor(source_id, p, t),
                )
            end
            set_allocation_lp_bounds!(
                allocation_model, (AllocationLPColumnBlock.flow, link_metadata.link), 0.0, capacity * f_reduction
            )
        end
        outflow_link = user_demand.outflow_link[node_id.idx].link
        set_allocation_lp_bounds!(allocation_model, (AllocationLPColumnBlock.flow, outflow_link), 0.0, capacity)
    end
    return nothing
end

"""
Normalize each flow-demand priority's first objective and average-error constraint, so that the
demand priorities weigh the same whatever the size of their demands: the coefficient of a first
error in the row of the average error is minus its demand divided by the total demand.
"""
function normalize_allocation_lp_flow_demand!(
        allocation_model::AllocationModel,
    )::Nothing
    (; column_axes, flow_unit_demand, flow_unit_demand_total) = allocation_model
    (; A) = allocation_model.lp
    entries = nonzeros(A)
    # Every objective has its last stage once
    for stage in allocation_model.stages
        stage.last_of_objective || continue
        (; type, demand_priority, demand_priority_idx) = stage
        type == AllocationObjectiveType.demand_flow || continue

        total = flow_unit_demand_total[demand_priority_idx]
        row = allocation_lp_row(allocation_model, AllocationLPRowBlock.average_flow_unit_error_constraint, demand_priority)
        for error_block in ALLOCATION_LP_FLOW_ERROR_BLOCKS
            # The columns of a block follow the order of its keys
            columns = column_axes[allocation_lp_block_index(error_block)]
            for (column, key) in zip(columns, allocation_lp_keys(allocation_model, error_block))
                key.demand_priority == demand_priority || continue
                d = flow_unit_demand[column]
                # Without a demand in this priority the weights are not normalized
                entries[allocation_lp_slot(A, row, column)] = iszero(total) ? -d : -d / total
            end
        end
    end
    return nothing
end
