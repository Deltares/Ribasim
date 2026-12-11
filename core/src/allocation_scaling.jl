"""
The blocks of columns and rows in flow units (m³/s) and in storage units (m³). The other blocks
are dimensionless: the low storage factors, the errors of the demands in flow units, which are
fractions of their demands, and the rows of these errors. The rows `objective_constraint` are in the
units of the costs of their stage, see `set_allocation_lp_scaling!`.
"""
const ALLOCATION_LP_FLOW_COLUMNS = (
    AllocationLPColumnBlock.flow,
    AllocationLPColumnBlock.user_demand_allocated,
    AllocationLPColumnBlock.flow_demand_allocated,
    AllocationLPColumnBlock.flow_demand_extra,
    AllocationLPColumnBlock.secondary_network_allocated,
    AllocationLPColumnBlock.flow_change,
)
const ALLOCATION_LP_STORAGE_COLUMNS = (
    AllocationLPColumnBlock.basin_storage_change,
    AllocationLPColumnBlock.level_demand_error_lower_first,
    AllocationLPColumnBlock.level_demand_error_lower_second,
    AllocationLPColumnBlock.level_demand_error_upper_first,
    AllocationLPColumnBlock.level_demand_error_upper_second,
    AllocationLPColumnBlock.average_storage_unit_error_lower,
    AllocationLPColumnBlock.average_storage_unit_error_upper,
)
const ALLOCATION_LP_FLOW_ROWS = (
    AllocationLPRowBlock.flow_conservation_pump,
    AllocationLPRowBlock.flow_conservation_outlet,
    AllocationLPRowBlock.flow_conservation_linear_resistance,
    AllocationLPRowBlock.flow_conservation_manning_resistance,
    AllocationLPRowBlock.flow_conservation_tabulated_rating_curve,
    AllocationLPRowBlock.flow_conservation_junction_pump,
    AllocationLPRowBlock.flow_conservation_junction_outlet,
    AllocationLPRowBlock.flow_conservation_junction_linear_resistance,
    AllocationLPRowBlock.flow_conservation_junction_manning_resistance,
    AllocationLPRowBlock.flow_conservation_junction_tabulated_rating_curve,
    AllocationLPRowBlock.linear_resistance_constraint,
    AllocationLPRowBlock.manning_resistance_constraint,
    AllocationLPRowBlock.tabulated_rating_curve_constraint,
    AllocationLPRowBlock.pump_constraint,
    AllocationLPRowBlock.outlet_constraint,
    AllocationLPRowBlock.tabulated_rating_curve_capacity_constraint,
    AllocationLPRowBlock.junction_outflow,
    AllocationLPRowBlock.user_demand_allocated_sum_constraint,
    AllocationLPRowBlock.user_demand_relative_error_constraint,
    AllocationLPRowBlock.user_demand_return_flow,
    AllocationLPRowBlock.user_demand_return_flow_junction,
    AllocationLPRowBlock.flow_demand_allocated_sum_constraint,
    AllocationLPRowBlock.flow_demand_relative_error_constraint,
    AllocationLPRowBlock.secondary_network_allocated_sum_constraint,
    AllocationLPRowBlock.secondary_network_relative_error_constraint,
    AllocationLPRowBlock.flow_change_constraint,
)
const ALLOCATION_LP_STORAGE_ROWS = (
    AllocationLPRowBlock.volume_conservation,
    AllocationLPRowBlock.storage_constraint_lower,
    AllocationLPRowBlock.storage_constraint_upper,
    AllocationLPRowBlock.average_storage_unit_error_constraint,
    AllocationLPRowBlock.level_demand_fairness_error_constraint,
)

"The power of two nearest to `x` on a logarithmic scale, so that scaling by it is exact"
nearest_power_of_two(x::Float64)::Float64 = exp2(round(log2(x)))

"""
The unit of the columns or rows of a block: `flow` if it is in flow units, `storage` if it is in
storage units, and 1 otherwise.
"""
function allocation_lp_block_unit(
        block::Union{AllocationLPColumnBlock.T, AllocationLPRowBlock.T},
        flow::Float64,
        storage::Float64,
    )::Float64
    return if block in ALLOCATION_LP_FLOW_COLUMNS || block in ALLOCATION_LP_FLOW_ROWS
        flow
    elseif block in ALLOCATION_LP_STORAGE_COLUMNS || block in ALLOCATION_LP_STORAGE_ROWS
        storage
    else
        1.0
    end
end

"""
The flow scale (m³/s) and storage scale (m³) of the `subnetwork` scaling strategy. The storage scale
is the mean of the half maximum storage and the current storage of the Basins of the subnetwork, and
the flow scale that storage over the allocation timestep `Δt`. A subnetwork without Basins is scaled
by its flows instead, see `typical_boundary_flow`, and keeps its previous flow scale if these are
all zero.
"""
function allocation_lp_subnetwork_scales(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt::Float64,
        t_known::Float64,
    )::Tuple{Float64, Float64}
    (; p_independent, current_basin_properties) = p
    (; basin) = p_independent
    (; current_storage) = current_basin_properties
    (; node_ids_in_subnetwork, boundary_flows, scaling) = allocation_model
    (; basin_ids_subnetwork) = node_ids_in_subnetwork

    if isempty(basin_ids_subnetwork)
        flow = typical_boundary_flow(p_independent, node_ids_in_subnetwork, boundary_flows, t, t_known)
        isnothing(flow) || (scaling.subnetwork_flow[] = flow)
        return scaling.subnetwork_flow[], scaling.subnetwork_flow[] * Δt
    else
        n_basin = length(basin_ids_subnetwork)
        mean_half_max_storage =
            sum(id -> basin.storage_to_level[id.idx].t[end], basin_ids_subnetwork) / (2 * n_basin)
        mean_storage = sum(id -> current_storage[id.idx], basin_ids_subnetwork) / n_basin
        storage = (mean_half_max_storage + mean_storage) / 2
        return storage / Δt, storage
    end
end

"""
Set the factors of the scaled LP for the allocation timestep from `t` to `t + Δt`, from the values
of the LP in physical units, see `AllocationLPScaling`. They hold for all stages, and are set after
`set_allocation_lp_values!` has set the values of the LP. `t_known` is the intervention time, see
`update_allocation!`.

A unit of a column of the scaled LP is `col_scale` physical units, so `col_scale` is the magnitude of
a column, and a row is divided by its magnitude. The costs of a stage are scaled such that the
largest is 1 in the scaled LP, and the row `objective_constraint` of a stage is scaled like its
costs.
"""
function set_allocation_lp_scaling!(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt::Float64,
        t_known::Float64,
    )::Nothing
    (; scaling, column_axes, row_axes, stages) = allocation_model
    (; strategy, col_scale, row_scale, stage_cost_scale) = scaling

    if strategy == AllocationLPScalingStrategy.subnetwork
        flow, storage = nearest_power_of_two.(allocation_lp_subnetwork_scales(allocation_model, p, t, Δt, t_known))
        for block in instances(AllocationLPColumnBlock.T)
            columns = column_axes[allocation_lp_block_index(block)]
            view(getdata(col_scale), columns) .= allocation_lp_block_unit(block, flow, storage)
        end
        for block in instances(AllocationLPRowBlock.T)
            rows = row_axes[allocation_lp_block_index(block)]
            view(getdata(row_scale), rows) .= inv(allocation_lp_block_unit(block, flow, storage))
        end
    end

    for (stage_idx, stage) in enumerate(stages)
        (; columns, coefficients) = stage
        largest_cost = 0.0
        for (column, coefficient) in zip(columns, coefficients)
            largest_cost = max(largest_cost, abs(coefficient) * col_scale[column])
        end
        σ = iszero(largest_cost) ? 1.0 : nearest_power_of_two(inv(largest_cost))
        stage_cost_scale[stage_idx] = σ
        iszero(stage.row) || (row_scale[stage.row] = σ)
    end
    return nothing
end
