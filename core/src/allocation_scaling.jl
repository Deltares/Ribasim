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
The reference storage (m³) of a Basin, by which its storage change and level errors are scaled:
the mean of half its maximum storage and its current storage.
"""
function basin_reference_storage(p::Parameters, basin_id::NodeID)::Float64
    max_storage = p.p_independent.basin.storage_to_level[basin_id.idx].t[end]
    return (max_storage / 2 + p.current_basin_properties.current_storage[basin_id.idx]) / 2
end

"""
The flow scale (m³/s) and storage scale (m³) of the subnetwork. The storage scale is the mean
reference storage of its Basins, see `basin_reference_storage`, and the flow scale that storage over
the allocation timestep `Δt`. A subnetwork without Basins is scaled by its flows instead, see
`typical_boundary_flow`, and keeps its previous flow scale if these are all zero.
"""
function allocation_lp_subnetwork_scales(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt::Float64,
        t_known::Float64,
    )::Tuple{Float64, Float64}
    (; node_ids_in_subnetwork, boundary_flows, scaling) = allocation_model
    (; basin_ids_subnetwork) = node_ids_in_subnetwork

    if isempty(basin_ids_subnetwork)
        flow = typical_boundary_flow(p.p_independent, node_ids_in_subnetwork, boundary_flows, t, t_known)
        isnothing(flow) || (scaling.subnetwork_flow[] = flow)
        return scaling.subnetwork_flow[], scaling.subnetwork_flow[] * Δt
    else
        storage = sum(id -> basin_reference_storage(p, id), basin_ids_subnetwork) /
            length(basin_ids_subnetwork)
        return storage / Δt, storage
    end
end

"""
The magnitude of the variable of a column for the `natural` scaling strategy, in physical units:

- a storage change or level error of a Basin: its reference storage, see `basin_reference_storage`
- the average level error of a priority: the mean reference storage of its Basins
- a flow, allocated flow or flow change: the largest finite bound, like a capacity, a boundary
  flow or a demand. Without one a flow is scaled by the reference storage over `Δt` of the Basins it
  connects, and otherwise by the flow scale of the subnetwork `subnetwork_flow`.
- otherwise the column is dimensionless, like a low storage factor or the error of a demand in
  flow units, which is a fraction of the demand
"""
function allocation_lp_natural_scale(
        allocation_model::AllocationModel,
        block::AllocationLPColumnBlock.T,
        key::AllocationLPKey,
        column::Int,
        p::Parameters,
        Δt::Float64,
        subnetwork_flow::Float64,
    )::Float64
    if block in (
            AllocationLPColumnBlock.average_storage_unit_error_lower,
            AllocationLPColumnBlock.average_storage_unit_error_upper,
        )
        storage_sum = 0.0
        n_basin = 0
        for error_key in allocation_lp_keys(allocation_model, AllocationLPColumnBlock.level_demand_error_lower_first)
            error_key.demand_priority == key.demand_priority || continue
            storage_sum += basin_reference_storage(p, error_key.node)
            n_basin += 1
        end
        return iszero(n_basin) ? 1.0 : storage_sum / n_basin
    elseif block in ALLOCATION_LP_STORAGE_COLUMNS
        return basin_reference_storage(p, key.node)
    elseif block in ALLOCATION_LP_FLOW_COLUMNS
        lower = allocation_model.lp.col_lower[column]
        upper = allocation_model.lp.col_upper[column]
        bound = max(isfinite(lower) ? abs(lower) : 0.0, isfinite(upper) ? abs(upper) : 0.0)
        bound > 0 && return bound
        if block == AllocationLPColumnBlock.flow
            from_id, to_id = allocation_lp_link(key)
            if from_id.is_basin && to_id.is_basin
                return sqrt(basin_reference_storage(p, from_id) * basin_reference_storage(p, to_id)) / Δt
            elseif from_id.is_basin
                return basin_reference_storage(p, from_id) / Δt
            elseif to_id.is_basin
                return basin_reference_storage(p, to_id) / Δt
            end
        end
        return subnetwork_flow
    else
        return 1.0
    end
end

"""
Set the factors of the `natural` scaling strategy: per column the magnitude of its variable, see
`allocation_lp_natural_scale`, and per row the inverse of its largest entry times these magnitudes,
so that the largest entry of every row of the scaled LP is about 1.
"""
function set_allocation_lp_natural_scaling!(
        allocation_model::AllocationModel,
        p::Parameters,
        Δt::Float64,
        subnetwork_flow::Float64,
    )::Nothing
    (; scaling, column_axes, lp) = allocation_model
    (; col_scale, row_scale) = scaling
    for block in instances(AllocationLPColumnBlock.T)
        columns = column_axes[allocation_lp_block_index(block)]
        for (column, key) in zip(columns, allocation_lp_keys(allocation_model, block))
            col_scale[column] = nearest_power_of_two(
                allocation_lp_natural_scale(allocation_model, block, key, column, p, Δt, subnetwork_flow)
            )
        end
    end

    # The largest entry of each row times the magnitudes of the columns, then its inverse
    (; A) = lp
    rows = rowvals(A)
    entries = nonzeros(A)
    fill!(getdata(row_scale), 0.0)
    for column in axes(A, 2), i in nzrange(A, column)
        row = rows[i]
        row_scale[row] = max(row_scale[row], abs(entries[i]) * col_scale[column])
    end
    for row in eachindex(row_scale)
        largest = row_scale[row]
        row_scale[row] = (iszero(largest) || !isfinite(largest)) ? 1.0 : inv(nearest_power_of_two(largest))
    end
    return nothing
end

"The number of passes of the equilibration of the matrix, see `set_allocation_lp_equilibration_scaling!`"
const ALLOCATION_LP_EQUILIBRATION_PASSES = 10

"""
Set the factors of the `equilibration` scaling strategy, from the matrix alone (Ruiz
equilibration): starting from factors 1, each pass divides every row by the square root of its
largest entry in the scaled matrix, and then every column likewise. The largest entry of every row
and column then tends to 1. The bounds and costs are not taken into account. The rows
`objective_constraint` are left out, since they are scaled like the costs of their stage.
"""
function set_allocation_lp_equilibration_scaling!(allocation_model::AllocationModel)::Nothing
    (; scaling, row_axes, lp) = allocation_model
    (; col_scale, row_scale, row_largest) = scaling
    (; A) = lp
    rows = rowvals(A)
    entries = nonzeros(A)
    objective_rows = row_axes.objective_constraint
    fill!(getdata(col_scale), 1.0)
    fill!(getdata(row_scale), 1.0)

    for _ in 1:ALLOCATION_LP_EQUILIBRATION_PASSES
        fill!(getdata(row_largest), 0.0)
        for column in axes(A, 2), i in nzrange(A, column)
            row = rows[i]
            row_largest[row] = max(row_largest[row], abs(row_scale[row] * entries[i] * col_scale[column]))
        end
        for row in eachindex(row_scale)
            largest = row_largest[row]
            (row in objective_rows || iszero(largest)) || (row_scale[row] /= sqrt(largest))
        end
        for column in axes(A, 2)
            largest = 0.0
            for i in nzrange(A, column)
                row = rows[i]
                row in objective_rows && continue
                largest = max(largest, abs(row_scale[row] * entries[i] * col_scale[column]))
            end
            iszero(largest) || (col_scale[column] /= sqrt(largest))
        end
    end

    getdata(col_scale) .= nearest_power_of_two.(getdata(col_scale))
    getdata(row_scale) .= nearest_power_of_two.(getdata(row_scale))
    return nothing
end

"""
Set the factors of the scaled LP for the allocation timestep from `t` to `t + Δt`, from the values
of the LP in physical units, see `AllocationLPScaling` and `AllocationLPScalingStrategy`. They hold
for all stages, and are set after `set_allocation_lp_values!` has set the values of the LP.
`t_known` is the intervention time, see `update_allocation!`.

A unit of a column of the scaled LP is `col_scale` physical units, so `col_scale` is the magnitude of
a column, and a row is divided by its magnitude. Whatever the strategy, the costs of a stage are
scaled such that the largest is 1 in the scaled LP, and the row `objective_constraint` of a stage is
scaled like its costs.
"""
function set_allocation_lp_scaling!(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt::Float64,
        t_known::Float64,
    )::Nothing
    (; scaling, column_axes, row_axes, stages) = allocation_model
    (; col_scale, row_scale, stage_cost_scale) = scaling
    strategy = scaling.strategy[]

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
    elseif strategy == AllocationLPScalingStrategy.natural
        subnetwork_flow, _ = allocation_lp_subnetwork_scales(allocation_model, p, t, Δt, t_known)
        set_allocation_lp_natural_scaling!(allocation_model, p, Δt, subnetwork_flow)
    elseif strategy == AllocationLPScalingStrategy.equilibration
        set_allocation_lp_equilibration_scaling!(allocation_model)
    else
        fill!(getdata(col_scale), 1.0)
        fill!(getdata(row_scale), 1.0)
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
