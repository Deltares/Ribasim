"""
Optimize the stages of the allocation LP in order, each within the optimal solutions of the
previous retained stages.

The previous stages are handed over by fixing the columns with a nonzero reduced cost at their
bounds, see `select_allocation_lp_columns_to_fix!`. If a stage can't be solved like that, the
columns are released and the rows `objective_constraint` of the retained stages are switched on
instead, for this and all next stages. What was fixed and switched on stays until
`release_allocation_lp_stages!`.

During the demand collection of a secondary network, `primary_network_connections` holds its
inlets, and the flow through them per demand priority is written to
`allocation_model.secondary_network_demand`.

Returns the model status of the last solve, and the stage of which the solve failed or 0.
"""
function optimize_allocation_lp!(
        lp::AllocationLP,
        allocation_model::AllocationModel,
        stage_indices = eachindex(lp.stages);
        primary_network_connections = (),
    )::Tuple{Int32, Int}
    (; stages, bounds_before_fixing, constrained_stages, retained_stages, stage_values) = lp
    status = HiGHS.kHighsModelStatusNotset
    optimized = false
    # Whether the latest solve was of a retained stage, to hand over to the next one
    hand_over = false

    for stage_idx in stage_indices
        stage = stages[stage_idx]
        if !all(iszero, stage.coefficients)
            if isempty(constrained_stages)
                hand_over && select_allocation_lp_columns_to_fix!(lp)
                fix_allocation_lp_columns!(lp)
            else
                constrain_allocation_lp_stages!(lp)
            end
            hand_over = false
            set_allocation_lp_cost!(lp, stage)
            status = solve_allocation_lp!(lp)
            optimized = true

            if !allocation_lp_is_optimal(status) && !isempty(bounds_before_fixing)
                @info "Allocation failed with the previous objectives handed over by fixing variables, constraining them instead." stage.type subnetwork_id =
                    allocation_model.subnetwork_id status
                release_allocation_lp_fixed_columns!(lp)
                constrain_allocation_lp_stages!(lp)
                status = solve_allocation_lp!(lp)
            end
            if !allocation_lp_is_optimal(status) && !isempty(constrained_stages)
                # The rows of the previous stages hold at their optimum only up to the solver
                # tolerance, which can make this stage infeasible, so relax them
                relax_allocation_lp_stages!(lp)
                status = solve_allocation_lp!(lp)
            end
            if status == HiGHS.kHighsModelStatusInfeasible
                # Presolve can report a feasible problem as infeasible, when a row has a
                # coefficient that is small compared to the feasibility tolerance
                status = solve_allocation_lp!(lp; presolve = false)
            end
            if !allocation_lp_is_optimal(status)
                # A solution can just violate the tolerance after unscaling. This is the last
                # resort, since it gives a less accurate solution.
                status = solve_allocation_lp!(lp; feasibility_tolerance = RETRY_FEASIBILITY_TOLERANCE)
            end
            allocation_lp_is_optimal(status) || return status, stage_idx

            if stage.retain
                push!(retained_stages, stage_idx)
                hand_over = true
            end
            # The values to constrain the stages to if a next solve needs the fallback
            for retained_idx in retained_stages
                stage_values[retained_idx] = allocation_lp_stage_value(lp, stages[retained_idx])
            end
        end

        stage.last_of_objective &&
            collect_allocation_lp_secondary_network_demand!(
            lp, allocation_model, stage, primary_network_connections
        )
    end

    if !optimized
        # All costs are zero, for instance when all demands are zero in a subnetwork without
        # Basins. Solve for a feasible point so there are results to read.
        lp.col_cost .= 0.0
        status = solve_allocation_lp!(lp)
        allocation_lp_is_optimal(status) || return status, 0
    end
    return status, 0
end

function set_allocation_lp_cost!(lp::AllocationLP, stage::AllocationLPStage)::Nothing
    lp.col_cost .= 0.0
    for (column, coefficient) in zip(stage.columns, stage.coefficients)
        lp.col_cost[column] = coefficient
    end
    return nothing
end

"The value of the cost of a stage in the latest solution"
function allocation_lp_stage_value(lp::AllocationLP, stage::AllocationLPStage)::Float64
    value = 0.0
    for (column, coefficient) in zip(stage.columns, stage.coefficients)
        value += coefficient * lp.col_value[column]
    end
    return value
end

"""
Select the columns to fix at a bound, so that the next stages can't make the stage that was just
optimized worse. With the reduced costs d of the optimal solution x*, the cost of a feasible x
which satisfies the rows exactly, like x*, is larger than the optimal value by d'(x - x*). None of
the terms is negative, so x is optimal if and only if every column with a nonzero reduced cost is
at the same bound as in x*. The rows only hold up to the feasibility tolerance, so with large duals
the cost can still become somewhat worse.

A reduced cost within the dual feasibility tolerance counts as zero. A column with a small reduced
cost and a small range between its bounds can change the cost by less than the tolerance, so fixing
it would let the next stages make no use of it for a gain below the accuracy of the solver.
Therefore the columns that can change the cost least, by |d_j| (u_j - l_j), are not fixed, as long as
together they can make it worse by at most the tolerance relative to the optimal value.
"""
function select_allocation_lp_columns_to_fix!(lp::AllocationLP)::Nothing
    (; columns_to_fix, col_lower, col_upper, col_value, col_dual) = lp
    empty!(columns_to_fix)
    tolerance = lp.feasibility_tolerance[]

    # How much each selected column can change the cost between its bounds
    cost_changes = Float64[]
    for column in eachindex(col_dual)
        reduced_cost = col_dual[column]
        abs(reduced_cost) > tolerance || continue
        lower, upper = col_lower[column], col_upper[column]
        # Equal bounds fix the column already
        lower < upper || continue
        bound = reduced_cost > 0 ? lower : upper
        value = col_value[column]
        # Only fix a column where it is, so that x* stays feasible for the next stage
        if isfinite(bound) && abs(value - bound) ≤ tolerance * max(1.0, abs(bound))
            push!(columns_to_fix, (column, bound))
            push!(cost_changes, abs(reduced_cost) * (upper - lower))
        end
    end

    # Leave the columns which change the cost least free, within the tolerance
    order = sortperm(cost_changes)
    budget = tolerance * max(1.0, abs(allocation_lp_objective_value(lp)))
    n_free = 0
    for i in order
        budget -= cost_changes[i]
        budget < 0 && break
        n_free += 1
    end
    deleteat!(columns_to_fix, sort!(order[1:n_free]))
    return nothing
end

"Fix the columns selected by `select_allocation_lp_columns_to_fix!`"
function fix_allocation_lp_columns!(lp::AllocationLP)::Nothing
    (; columns_to_fix, bounds_before_fixing, col_lower, col_upper) = lp
    for (column, bound) in columns_to_fix
        push!(bounds_before_fixing, (column, col_lower[column], col_upper[column]))
        col_lower[column] = bound
        col_upper[column] = bound
    end
    empty!(columns_to_fix)
    return nothing
end

function release_allocation_lp_fixed_columns!(lp::AllocationLP)::Nothing
    (; bounds_before_fixing, columns_to_fix, col_lower, col_upper) = lp
    # In reverse, so that a column which was fixed twice gets its original bounds back
    for (column, lower, upper) in Iterators.reverse(bounds_before_fixing)
        col_lower[column] = lower
        col_upper[column] = upper
    end
    empty!(bounds_before_fixing)
    empty!(columns_to_fix)
    return nothing
end

"""
Switch on the rows `objective_constraint` of the retained stages which are not switched on yet,
with their values in the latest solution as bound. This is the fallback for when a stage can't be
solved with the columns fixed. Using the latest solution keeps that one feasible, up to the
feasibility tolerance.
"""
function constrain_allocation_lp_stages!(lp::AllocationLP)::Nothing
    (; stages, retained_stages, constrained_stages, stage_values, row_lower, row_upper) = lp
    entries = nonzeros(lp.A)
    for stage_idx in retained_stages[(length(constrained_stages) + 1):end]
        stage = stages[stage_idx]
        for (slot, coefficient) in zip(stage.row_slots, stage.coefficients)
            entries[slot] = coefficient
        end
        row_lower[stage.row] = -Inf
        row_upper[stage.row] = stage_values[stage_idx]
        push!(constrained_stages, stage_idx)
    end
    return nothing
end

function relax_allocation_lp_stages!(lp::AllocationLP)::Nothing
    (; stages, constrained_stages, row_upper) = lp
    for stage_idx in constrained_stages
        row = stages[stage_idx].row
        row_upper[row] += LEXICOGRAPHIC_SLACK * max(1.0, abs(row_upper[row]))
    end
    return nothing
end

"""
Undo the whole hand-over between the stages of `optimize_allocation_lp!`, to optimize the LP
again: release the fixed columns and switch off the rows `objective_constraint`.
"""
function release_allocation_lp_stages!(lp::AllocationLP)::Nothing
    (; stages, constrained_stages, retained_stages, row_lower, row_upper) = lp
    release_allocation_lp_fixed_columns!(lp)
    for stage_idx in constrained_stages
        row = stages[stage_idx].row
        row_lower[row] = -Inf
        row_upper[row] = Inf
    end
    empty!(constrained_stages)
    empty!(retained_stages)
    return nothing
end

"""
Write the flow through the inlets of a secondary network that a demand priority asks, which is
the flow after its stages minus that after the stages of the previous priority.
"""
function collect_allocation_lp_secondary_network_demand!(
        lp::AllocationLP,
        allocation_model::AllocationModel,
        stage::AllocationLPStage,
        primary_network_connections,
    )::Nothing
    (; type, demand_priority_idx) = stage
    type in (AllocationObjectiveType.demand_flow, AllocationObjectiveType.demand_storage) ||
        return nothing
    (; secondary_network_demand) = allocation_model
    for link in primary_network_connections
        demand_of_previous_priority =
            demand_priority_idx > 1 ? secondary_network_demand[link][demand_priority_idx - 1] : 0.0
        flow = lp.col_value[allocation_lp_column(lp, AllocationLPColumn.flow, link)]
        secondary_network_demand[link][demand_priority_idx] = flow - demand_of_previous_priority
    end
    return nothing
end
