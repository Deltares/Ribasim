"""
Pass the allocation LP to its HiGHS instance, which replaces the model there and drops the basis
and the solution of a previous solve. For a solve the costs are multiplied by `cost_scale`, the
factor of the stage that is optimized, see `set_allocation_lp_stage_cost_scales!`. For diagnostics
and files, if `scaled` is false, they are passed as they are.
"""
function pass_allocation_lp!(allocation_model::AllocationModel; scaled::Bool = true)::Nothing
    (; highs, lp, scaled_col_cost) = allocation_model
    (; A, col_lower, col_upper, row_lower, row_upper) = lp
    σ = scaled ? allocation_model.cost_scale[] : 1.0
    @. scaled_col_cost = σ * lp.col_cost
    n_row, n_column = size(A)

    # Only the plain vectors are passed on, which hold the whole of the CVectors
    status = GC.@preserve allocation_model HiGHS.Highs_passLp(
        highs.ptr,
        n_column,
        n_row,
        length(nonzeros(A)),
        HiGHS.kHighsMatrixFormatColwise,
        HiGHS.kHighsObjSenseMinimize,
        0.0,
        getdata(scaled_col_cost),
        getdata(col_lower),
        getdata(col_upper),
        getdata(row_lower),
        getdata(row_upper),
        allocation_model.a_start0,
        allocation_model.a_index0,
        nonzeros(A),
    )
    # A warning is fine: HiGHS gives one when it drops coefficients below `small_matrix_value`,
    # which the linearization of the connectors produces on large models
    status == HiGHS.kHighsStatusError && error("HiGHS did not accept the allocation LP.")
    return nothing
end

"""
Solve the allocation LP from scratch, for the cost vector `allocation_model.lp.col_cost`, and write
the solution to `allocation_model.solution`. The column duals are the reduced costs. Returns the
model status of HiGHS, see `allocation_lp_is_optimal`.

HiGHS solves the reduced LP, see `AllocationLPReduction`, unless the reduction is disabled, and the
solution is expanded to the full LP. HiGHS solves the LP with the costs multiplied by `cost_scale`,
see `pass_allocation_lp!`, and the duals are divided by it again. The model is passed to HiGHS
completely, which also drops the basis and the solution of a previous solve. With `warm_start`,
the basis of the latest optimal solve is passed back, which the pattern of the LP allows since it
never changes. HiGHS doesn't presolve then. A solve that doesn't reach the optimum drops the
basis, so that a retry starts from scratch. The solution is only written if the solve found one.
"""
function solve_allocation_lp!(
        allocation_model::AllocationModel;
        feasibility_tolerance::Float64 = ALLOCATION_LP_FEASIBILITY_TOLERANCE,
        presolve::Bool = true,
    )::Int32
    (; highs, solution, statistics, reduction, has_basis) = allocation_model
    reduced = reduction.enabled[]
    col_basis = reduced ? allocation_model.reduced_col_basis : allocation_model.col_basis
    row_basis = reduced ? allocation_model.reduced_row_basis : allocation_model.row_basis
    if reduced
        reduce_allocation_lp!(allocation_model)
        pass_reduced_allocation_lp!(allocation_model)
    else
        pass_allocation_lp!(allocation_model)
    end
    warm = allocation_model.warm_start[] && has_basis[] &&
        GC.@preserve(col_basis, row_basis, HiGHS.Highs_setBasis(highs.ptr, col_basis, row_basis)) ==
        HiGHS.kHighsStatusOk
    statistics.warm_starts += warm

    # The tolerances and presolve are set for every solve, since a retry can change them
    set_allocation_lp_option!(highs, "primal_feasibility_tolerance", feasibility_tolerance)
    set_allocation_lp_option!(highs, "dual_feasibility_tolerance", feasibility_tolerance)
    set_allocation_lp_option!(highs, "presolve", presolve && allocation_model.presolve[] ? "choose" : "off")
    allocation_model.feasibility_tolerance[] = feasibility_tolerance

    # HiGHS checks the time limit against the run time of all solves of this instance together,
    # unless its clocks are reset
    HiGHS.Highs_zeroAllClocks(highs.ptr)
    start = time_ns()
    HiGHS.Highs_run(highs.ptr)
    statistics.solve_time += (time_ns() - start) / 1.0e9
    statistics.lp_solves += 1
    HiGHS.Highs_getIntInfoValue(highs.ptr, "simplex_iteration_count", statistics.int_buffer)
    statistics.simplex_iterations += statistics.int_buffer[]
    model_status = HiGHS.Highs_getModelStatus(highs.ptr)

    if model_status == HiGHS.kHighsModelStatusOptimal
        σ = allocation_model.cost_scale[]
        if reduced
            status = GC.@preserve reduction HiGHS.Highs_getSolution(
                highs.ptr, reduction.col_value, reduction.col_dual, reduction.row_value, reduction.row_dual,
            )
            status == HiGHS.kHighsStatusOk || error("Could not read the solution of HiGHS.")
            reduction.col_dual ./= σ
            reduction.row_dual ./= σ
            expand_allocation_lp_solution!(allocation_model)
        else
            status = GC.@preserve solution HiGHS.Highs_getSolution(
                highs.ptr,
                getdata(solution.col_value),
                getdata(solution.col_dual),
                getdata(solution.row_value),
                getdata(solution.row_dual),
            )
            status == HiGHS.kHighsStatusOk || error("Could not read the solution of HiGHS.")
            getdata(solution.col_dual) ./= σ
            getdata(solution.row_dual) ./= σ
        end
    end
    has_basis[] = allocation_model.warm_start[] &&
        model_status == HiGHS.kHighsModelStatusOptimal &&
        GC.@preserve(col_basis, row_basis, HiGHS.Highs_getBasis(highs.ptr, col_basis, row_basis)) ==
        HiGHS.kHighsStatusOk
    return model_status
end

allocation_lp_is_optimal(model_status::Integer)::Bool =
    model_status == HiGHS.kHighsModelStatusOptimal

"The objective value of the latest solve, for the cost vector `allocation_model.lp.col_cost`"
allocation_lp_objective_value(allocation_model::AllocationModel)::Float64 =
    HiGHS.Highs_getObjectiveValue(allocation_model.highs.ptr) / allocation_model.cost_scale[]

"""
Optimize the stages of the allocation LP in order, each within the optimal solutions of the
previous retained stages.

The previous stages are handed over by fixing the columns with a nonzero reduced cost and the
inequality rows with a nonzero dual at their bounds, see `select_allocation_lp_bounds_to_fix!`.
If a stage can't be solved like that, they are released and the rows `objective_constraint` of the
retained stages are switched on instead, for this and all next stages. What was fixed and switched
on stays until `release_allocation_lp_stages!`.

During the demand collection of a secondary network, `primary_network_connections` holds its
inlets, the links from the primary network into it, and the flow through them per demand priority
is written to `allocation_model.secondary_network_demand`.

Returns the model status of the last solve, and the stage of which the solve failed or 0.
"""
function optimize_allocation_lp!(
        allocation_model::AllocationModel,
        stage_indices = eachindex(allocation_model.stages);
        primary_network_connections = (),
    )::Tuple{Int32, Int}
    (; stages, stage_values, statistics) = allocation_model
    (; bounds_before_fixing, row_bounds_before_fixing, constrained_stages, retained_stages) =
        allocation_model.hand_over
    status = HiGHS.kHighsModelStatusNotset
    optimized = false
    # Whether the latest solve was of a retained stage, to hand over to the next one
    hand_over = false
    # A demand priority without a stage to optimize has no demand from the primary network
    isempty(primary_network_connections) || fill!(allocation_model.secondary_network_demand, 0.0)

    for stage_idx in stage_indices
        stage = stages[stage_idx]
        if !all(iszero, stage.coefficients)
            if isempty(constrained_stages)
                hand_over && select_allocation_lp_bounds_to_fix!(allocation_model)
                fix_allocation_lp_bounds!(allocation_model)
            else
                constrain_allocation_lp_stages!(allocation_model)
            end
            hand_over = false
            set_allocation_lp_cost!(allocation_model, stage_idx)
            status = solve_allocation_lp!(allocation_model)
            statistics.optimized_stages += 1
            optimized = true
            retried_without_presolve = false

            if !allocation_lp_is_optimal(status) &&
                    !(isempty(bounds_before_fixing) && isempty(row_bounds_before_fixing))
                @info "Allocation failed with the previous objectives handed over by fixing variables, constraining them instead." stage.type subnetwork_id =
                    allocation_model.subnetwork_id status
                statistics.fallback_constrained += 1
                release_allocation_lp_fixed_bounds!(allocation_model)
                constrain_allocation_lp_stages!(allocation_model)
                status = solve_allocation_lp!(allocation_model)
            end
            if !allocation_lp_is_optimal(status) && !isempty(constrained_stages)
                # The rows of the previous stages hold at their optimum only up to the solver
                # tolerance, which can make this stage infeasible, so relax them
                statistics.fallback_relaxed += 1
                relax_allocation_lp_stages!(allocation_model)
                status = solve_allocation_lp!(allocation_model)
            end
            if status == HiGHS.kHighsModelStatusInfeasible ||
                    status == HiGHS.kHighsModelStatusUnboundedOrInfeasible
                # Presolve can report a feasible problem as infeasible, when a row has a
                # coefficient that is small compared to the feasibility tolerance. When presolve
                # can't tell infeasible from unbounded it reports the latter status.
                statistics.fallback_no_presolve += 1
                retried_without_presolve = true
                status = solve_allocation_lp!(allocation_model; presolve = false)
            end
            if !allocation_lp_is_optimal(status)
                # A solution can just violate the tolerance after HiGHS unscales it. This is the
                # last resort, since it gives a less accurate solution. Presolve stays off if the
                # previous retry turned it off, since presolve can report the problem infeasible.
                statistics.fallback_loose_tolerance += 1
                status = solve_allocation_lp!(
                    allocation_model;
                    feasibility_tolerance = RETRY_FEASIBILITY_TOLERANCE,
                    presolve = !retried_without_presolve,
                )
            end
            if !allocation_lp_is_optimal(status)
                statistics.failed_stages += 1
                return status, stage_idx
            end

            if stage.retain
                push!(retained_stages, stage_idx)
                hand_over = true
            end
            # The values to constrain the stages to if a next solve needs the fallback
            for retained_idx in retained_stages
                stage_values[retained_idx] = allocation_lp_stage_value(allocation_model, stages[retained_idx])
            end
        end

        # Before the first solve of this timestep the solution is that of the previous one
        stage.last_of_objective && optimized &&
            collect_allocation_lp_secondary_network_demand!(
            allocation_model, stage, primary_network_connections
        )
    end

    if !optimized
        # All costs are zero, for instance when all demands are zero in a subnetwork without
        # Basins. Solve for a feasible point so there are results to read.
        allocation_model.lp.col_cost .= 0.0
        allocation_model.cost_scale[] = 1.0
        status = solve_allocation_lp!(allocation_model)
        allocation_lp_is_optimal(status) || return status, 0
    end
    return status, 0
end

function set_allocation_lp_cost!(allocation_model::AllocationModel, stage_idx::Int)::Nothing
    (; col_cost) = allocation_model.lp
    (; cost_scale, stage_cost_scale) = allocation_model
    stage = allocation_model.stages[stage_idx]
    col_cost .= 0.0
    col_cost[stage.columns] .= stage.coefficients
    cost_scale[] = stage_cost_scale[stage_idx]
    return nothing
end

"The value of the cost of a stage in the latest solution"
function allocation_lp_stage_value(allocation_model::AllocationModel, stage::AllocationLPStage)::Float64
    return dot(stage.coefficients, view(allocation_model.solution.col_value, stage.columns))
end

"""
Select the columns and rows to fix at a bound, so that the next stages can't make the stage that
was just optimized worse. With the duals y of the rows and the reduced costs d = c - Aᵀy of the
columns of the optimal solution x*, the cost of a feasible x is larger than the optimal value by
d'(x - x*) + y'(Ax - Ax*). None of the terms is negative, so x is optimal if and only if every
column with a nonzero reduced cost is at the same bound as in x*, and every inequality row with a
nonzero dual too. The rows only hold up to the feasibility tolerance, so with large duals the cost
can still become somewhat worse.

A dual within the dual feasibility tolerance counts as zero. A column or row with a small dual
and a small range between its bounds can change the cost by less than the tolerance, so fixing
it would let the next stages make no use of it for a gain below the accuracy of the solver.
Therefore the columns and rows that can change the cost least, by |d_j| (u_j - l_j), are not fixed,
as long as together they can make it worse by at most the tolerance relative to the optimal value.
An inequality row has an infinite range, so it is fixed whenever its dual is nonzero.

The duals and costs are compared with the tolerance as HiGHS solves the LP, with the costs
multiplied by `cost_scale`, since that is where the tolerance holds.
"""
function select_allocation_lp_bounds_to_fix!(allocation_model::AllocationModel)::Nothing
    (; col_lower, col_upper, row_lower, row_upper) = allocation_model.lp
    (; col_value, col_dual, row_value, row_dual) = allocation_model.solution
    (; columns_to_fix, rows_to_fix, cost_changes, cost_change_order, sort_scratch, fix_bound) =
        allocation_model.hand_over
    empty!(columns_to_fix)
    empty!(rows_to_fix)
    empty!(cost_changes)
    tolerance = allocation_model.feasibility_tolerance[]
    σ = allocation_model.cost_scale[]

    # The columns come first in `cost_changes`, then the rows
    add_allocation_lp_bounds_to_fix!(
        columns_to_fix, cost_changes, col_lower, col_upper, col_value, col_dual, σ, tolerance,
    )
    add_allocation_lp_bounds_to_fix!(
        rows_to_fix, cost_changes, row_lower, row_upper, row_value, row_dual, σ, tolerance,
    )

    # Leave the columns and rows which change the cost least free, within the tolerance
    order = resize!(cost_change_order, length(cost_changes))
    sortperm!(order, cost_changes; scratch = sort_scratch)
    budget = tolerance * max(1.0, σ * abs(allocation_lp_objective_value(allocation_model)))
    n_free = 0
    for i in order
        budget -= cost_changes[i]
        budget < 0 && break
        n_free += 1
    end
    fix = fill!(resize!(fix_bound, length(cost_changes)), true)
    for i in view(order, 1:n_free)
        fix[i] = false
    end
    n_columns = length(columns_to_fix)
    keepat!(columns_to_fix, view(fix, 1:n_columns))
    keepat!(rows_to_fix, view(fix, (n_columns + 1):length(fix)))
    return nothing
end

"""
Add the columns or rows with a nonzero dual which are at the bound that the sign of their dual
points to, with how much they can change the cost between their bounds.

The duals are compared with the tolerance with the costs multiplied by `σ`, as HiGHS solves the LP.
"""
function add_allocation_lp_bounds_to_fix!(
        to_fix::Vector{Tuple{Int, Float64}},
        cost_changes::Vector{Float64},
        lower_bounds::CVector,
        upper_bounds::CVector,
        values::CVector,
        duals::CVector,
        σ::Float64,
        tolerance::Float64,
    )::Nothing
    for i in eachindex(duals)
        dual = duals[i]
        σ * abs(dual) > tolerance || continue
        lower, upper = lower_bounds[i], upper_bounds[i]
        # Equal bounds fix it already
        lower < upper || continue
        bound = dual > 0 ? lower : upper
        value = values[i]
        # Only fix it where it is, so that x* stays feasible for the next stage
        if isfinite(bound) && abs(value - bound) ≤ tolerance * max(1.0, abs(bound))
            push!(to_fix, (i, bound))
            push!(cost_changes, σ * abs(dual) * (upper - lower))
        end
    end
    return nothing
end

"Fix the columns and rows selected by `select_allocation_lp_bounds_to_fix!`"
function fix_allocation_lp_bounds!(allocation_model::AllocationModel)::Nothing
    (; col_lower, col_upper, row_lower, row_upper) = allocation_model.lp
    (; columns_to_fix, rows_to_fix, bounds_before_fixing, row_bounds_before_fixing) =
        allocation_model.hand_over
    for (column, bound) in columns_to_fix
        push!(bounds_before_fixing, (column, col_lower[column], col_upper[column]))
        col_lower[column] = bound
        col_upper[column] = bound
    end
    for (row, bound) in rows_to_fix
        push!(row_bounds_before_fixing, (row, row_lower[row], row_upper[row]))
        row_lower[row] = bound
        row_upper[row] = bound
    end
    empty!(columns_to_fix)
    empty!(rows_to_fix)
    return nothing
end

function release_allocation_lp_fixed_bounds!(allocation_model::AllocationModel)::Nothing
    (; col_lower, col_upper, row_lower, row_upper) = allocation_model.lp
    (; bounds_before_fixing, row_bounds_before_fixing, columns_to_fix, rows_to_fix) =
        allocation_model.hand_over
    # In reverse, so that a column or row which was fixed twice gets its original bounds back
    for (column, lower, upper) in Iterators.reverse(bounds_before_fixing)
        col_lower[column] = lower
        col_upper[column] = upper
    end
    for (row, lower, upper) in Iterators.reverse(row_bounds_before_fixing)
        row_lower[row] = lower
        row_upper[row] = upper
    end
    empty!(bounds_before_fixing)
    empty!(row_bounds_before_fixing)
    empty!(columns_to_fix)
    empty!(rows_to_fix)
    return nothing
end

"""
Switch on the rows `objective_constraint` of the retained stages which are not switched on yet,
with their values in the latest solution as bound. This is the fallback for when a stage can't be
solved with the columns and rows fixed. Using the latest solution keeps that one feasible, up to the
feasibility tolerance.
"""
function constrain_allocation_lp_stages!(allocation_model::AllocationModel)::Nothing
    (; stages, stage_values) = allocation_model
    (; retained_stages, constrained_stages) = allocation_model.hand_over
    (; A, row_lower, row_upper) = allocation_model.lp
    entries = nonzeros(A)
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

"""
Relax the rows `objective_constraint` of the constrained stages by `LEXICOGRAPHIC_SLACK`, relative
to their bound, or to the inverse of the cost factor of their stage if that is larger, which is a
cost of about 1 as HiGHS solves the stage, see `set_allocation_lp_stage_cost_scales!`.
"""
function relax_allocation_lp_stages!(allocation_model::AllocationModel)::Nothing
    (; stages, stage_cost_scale) = allocation_model
    (; constrained_stages) = allocation_model.hand_over
    (; row_upper) = allocation_model.lp
    for stage_idx in constrained_stages
        row = stages[stage_idx].row
        row_upper[row] += LEXICOGRAPHIC_SLACK * max(inv(stage_cost_scale[stage_idx]), abs(row_upper[row]))
    end
    return nothing
end

"""
Undo the whole hand-over between the stages of `optimize_allocation_lp!`, to optimize the LP
again: release the fixed columns and rows and switch off the rows `objective_constraint`.
"""
function release_allocation_lp_stages!(allocation_model::AllocationModel)::Nothing
    (; stages) = allocation_model
    (; constrained_stages, retained_stages) = allocation_model.hand_over
    (; row_lower, row_upper) = allocation_model.lp
    release_allocation_lp_fixed_bounds!(allocation_model)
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
Write the flow through the inlets of a secondary network (the links from the primary network into
it) that a demand priority asks, which is the flow after its stages minus that after the stages of
the previous priority.
"""
function collect_allocation_lp_secondary_network_demand!(
        allocation_model::AllocationModel,
        stage::AllocationLPStage,
        primary_network_connections,
    )::Nothing
    (; type, demand_priority_idx) = stage
    type in (AllocationObjectiveType.demand_flow, AllocationObjectiveType.demand_storage) ||
        return nothing
    (; secondary_network_demand) = allocation_model
    for (i, link) in enumerate(primary_network_connections)
        # The flow is that of this and all previous demand priorities together, so subtract the
        # demands of all previous priorities, of which those without a stage are zero
        flow = allocation_model.solution.col_value[allocation_lp_column(allocation_model, AllocationLPColumnBlock.flow, link)]
        demand_of_previous_priorities = 0.0
        for previous_idx in 1:(demand_priority_idx - 1)
            demand_of_previous_priorities += secondary_network_demand[i, previous_idx]
        end
        secondary_network_demand[i, demand_priority_idx] = flow - demand_of_previous_priorities
    end
    return nothing
end

AllocationNetworks(p_independent::ParametersIndependent)::AllocationNetworks =
    AllocationNetworks(; p_independent.allocation.allocation_models)

"""
    @timed_for allocation_model expr

Evaluate `expr`, add its wall time to the computation time of the subnetwork of `allocation_model`,
and return its value. This is a macro rather than a function that takes a closure, like `@threaded`.
"""
macro timed_for(allocation_model, expr)
    return quote
        local start = time_ns()
        local value = $(esc(expr))
        $(esc(allocation_model)).statistics.computation_time += (time_ns() - start) / 1.0e9
        value
    end
end

"""
Optimize the allocation LPs of all subnetworks for one allocation timestep, up to reading the
results, see `update_allocation!`. The linearization of the flows is that of this timestep, see
`linearize_flows!`.

With a primary network, the secondary networks first find the demands they ask from the primary
network, then the primary network allocates, and then the secondary networks allocate what the
primary network allocated to them.

Returns the model status of HiGHS, and the subnetwork and stage of a failed solve or zeros.
"""
function optimize_allocation_lps!(
        networks::AllocationNetworks,
        p::Parameters,
        t::Float64,
        Δt::Float64,
        linearization::FlowLinearization,
        t_known::Float64,
    )::Tuple{Int32, Int32, Int}
    (; allocation_models, secondary_indices, secondary_networks, primary_index) = networks
    (; primary_network_connections) = p.p_independent.allocation

    # The results of the previous optimizations have been read, or the optimization failed,
    # so undo the hand-over of their stages before any bounds are updated
    foreach(release_allocation_lp_stages!, allocation_models)

    for i in secondary_indices
        @timed_for allocation_models[i] begin
            set_allocation_lp_values!(allocation_models[i], p, t, Δt, linearization, t_known)
        end
    end

    if !iszero(primary_index)
        # Collect the demands of the secondary networks on the primary network
        for i in secondary_indices
            allocation_model = allocation_models[i]
            (; subnetwork_id) = allocation_model
            status, failed_stage = @timed_for allocation_model begin
                preprocess_allocation_lp_demand_collection!(allocation_model, p.p_independent)
                optimize_allocation_lp!(
                    allocation_model;
                    primary_network_connections = primary_network_connections[subnetwork_id],
                )
            end
            allocation_lp_is_optimal(status) || return status, subnetwork_id, failed_stage
            # The allocation to this network solves its LP again, with new flow bounds
            release_allocation_lp_stages!(allocation_model)
        end

        @timed_for allocation_models[primary_index] begin
            set_allocation_lp_values!(
                allocation_models[primary_index],
                p,
                t,
                Δt,
                linearization,
                t_known;
                secondary_networks,
            )
        end
    end

    # Allocate in all networks, starting with the primary network if it exists
    for (i, allocation_model) in enumerate(allocation_models)
        status, failed_stage = @timed_for allocation_model optimize_allocation_lp!(allocation_model)
        allocation_lp_is_optimal(status) ||
            return status, allocation_model.subnetwork_id, failed_stage
        i == primary_index &&
            allocate_allocation_lp_flows_to_subnetworks!(networks, primary_network_connections)
    end
    return HiGHS.kHighsModelStatusOptimal, Int32(0), 0
end

"""
Let the inlets of a secondary network (the links from the primary network into it) take water from
the primary network only, so that its demands are collected up to the capacity of the inlets.
"""
function preprocess_allocation_lp_demand_collection!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; subnetwork_id) = allocation_model
    for link in p_independent.allocation.primary_network_connections[subnetwork_id]
        column = (AllocationLPColumnBlock.flow, link)
        lower, upper = get_allocation_lp_bounds(allocation_model, column)
        set_allocation_lp_bounds!(allocation_model, column, max(0.0, lower), upper)
    end
    return nothing
end

"""
Set the demands that a secondary network asks from the primary network in the LP of the primary
network, like the demands of a node, see `set_allocation_lp_demands!`.
"""
function set_allocation_lp_secondary_network_demands!(
        primary_model::AllocationModel,
        secondary_model::AllocationModel,
        demand_priorities_all::Vector{Int32},
    )::Nothing
    (; secondary_network_inlets, secondary_network_demand, has_demand_priority) = secondary_model
    (; flow_unit_demand, flow_unit_demand_total) = primary_model
    blocks = ALLOCATION_LP_FLOW_DEMAND_BLOCKS[3]

    for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
        has_demand_priority[demand_priority_idx] || continue
        for (i, link) in enumerate(secondary_network_inlets)
            key = (link, demand_priority)
            d = secondary_network_demand[i, demand_priority_idx]

            # Demand is upper bound of what is allocated
            set_allocation_lp_bounds!(primary_model, (blocks.allocated, key), 0.0, d)

            # d * error + allocated ≥ d
            row = (blocks.relative_error_constraint, key)
            set_allocation_lp_coefficient!(primary_model, row, (blocks.error_first, key), d)
            set_allocation_lp_rhs!(primary_model, row, d)

            flow_unit_demand[allocation_lp_column(primary_model, blocks.error_first, key)] = d
            flow_unit_demand_total[demand_priority_idx] += d
        end
    end
    return nothing
end

"""
Fix the flow through the inlets of each secondary network (the links from the primary network into
it) at what the primary network allocated to it.
"""
function allocate_allocation_lp_flows_to_subnetworks!(
        networks::AllocationNetworks,
        primary_network_connections,
    )::Nothing
    (; allocation_models, secondary_indices, primary_index) = networks
    primary_model = allocation_models[primary_index]

    for i in secondary_indices
        allocation_model = allocation_models[i]
        for link in primary_network_connections[allocation_model.subnetwork_id]
            column = allocation_lp_column(primary_model, AllocationLPColumnBlock.flow, link)
            allocated = primary_model.solution.col_value[column]
            set_allocation_lp_bounds!(allocation_model, (AllocationLPColumnBlock.flow, link), allocated, allocated)
        end
    end
    return nothing
end

"""
Formulate all flows for the given up- and downlink storages. The flow rates set by PidControl
and ContinuousControl do not follow these storages, but are given in `pid_flow_rates` and
`continuous_flow_rates`, with one value per node of these types.
"""
function formulate_fixed_control_flows!(
        du::RibasimStateCVector,
        storage_uplink::FlowCVector,
        storage_downlink::FlowCVector,
        pid_flow_rates::Vector{Float64},
        continuous_flow_rates::Vector{Float64},
        p::Parameters,
        t::Number,
    )::Nothing
    (; pid_control, continuous_control) = p.p_independent
    args = (storage_uplink, storage_downlink, p, t)

    du .= 0.0
    formulate_uncontrolled_flows!(du, args...)
    for (node_id, flow_rate) in zip(pid_control.controlled_node_id, pid_flow_rates)
        formulate_controlled_flow!(du, node_id, flow_rate, args...)
    end
    for (node_id, flow_rate) in zip(continuous_control.controlled_node_id, continuous_flow_rates)
        formulate_controlled_flow!(du, node_id, flow_rate, args...)
    end
    return nothing
end

"""
Linearize all flows around the Basin `storage`, and write the result to `linearization`:

- `q0`: the flows without the low storage factor, which in allocation is a decision variable
- `∂q_∂s_up`, `∂q_∂s_down`: the derivatives of the flows including the low storage factor with
  respect to the up- and downstream storage

The derivatives only hold for connector nodes, since only their flows depend on their own up-
and downstream storage alone. Flow rates set by PidControl and ContinuousControl are not
differentiated. They follow from the physical state `u` and rates `du`.
"""
function linearize_flows!(
        linearization::FlowLinearization,
        p::Parameters,
        storage::Vector{Float64},
        u::RibasimStateCVector{Float64},
        du::RibasimStateCVector{Float64},
        t::Float64,
    )::Nothing
    (; p_independent) = p
    (; continuous_control) = p_independent
    (;
        storage_uplink,
        storage_downlink,
        storage_uplink_dual,
        storage_downlink_dual,
        du_dual,
        pid_flow_rates,
        q0,
        ∂q_∂s_up,
        ∂q_∂s_down,
    ) = linearization

    # The physical layer continues at the intervention time, where it only renews the time
    # dependent cache at a new time. So the cache is read here but not renewed at `t`, otherwise
    # the physical layer would use the values of the time series at the end of the allocation
    # timestep, like the UserDemand return factor and the PidControl target.
    (; p_mutable) = p
    new_time_dependent_cache = p_mutable.new_time_dependent_cache
    p_mutable.new_time_dependent_cache = false
    try
        # PidControl reads the storages and errors of the physical layer
        for idx in eachindex(pid_flow_rates)
            pid_flow_rates[idx] = get_pid_value(
                du,
                p_independent.storage_uplink,
                p_independent.storage_downlink,
                u.pid_integral,
                p,
                t,
                idx,
            )
        end
        continuous_flow_rates = continuous_control.continuous_control_compound_variables

        set_uplink_downlink_storage!(storage_uplink, storage_downlink, storage, p_independent)

        # A connector flow only depends on its own up- and downlink storage. So a single
        # evaluation, with the first partial for all uplink storages and the second for all
        # downlink storages, gives all derivatives.
        storage_uplink_dual .= ForwardDiff.Dual{LinearizationTag}.(storage_uplink, 1.0, 0.0)
        storage_downlink_dual .= ForwardDiff.Dual{LinearizationTag}.(storage_downlink, 0.0, 1.0)

        @with_flags :ad_active :skip_low_storage_factor p formulate_fixed_control_flows!(
            q0, storage_uplink, storage_downlink, pid_flow_rates, continuous_flow_rates, p, t
        )
        @with_flags :ad_active p formulate_fixed_control_flows!(
            du_dual,
            storage_uplink_dual,
            storage_downlink_dual,
            pid_flow_rates,
            continuous_flow_rates,
            p,
            t,
        )
        ∂q_∂s_up .= ForwardDiff.partials.(du_dual, 1)
        ∂q_∂s_down .= ForwardDiff.partials.(du_dual, 2)
    finally
        p_mutable.new_time_dependent_cache = new_time_dependent_cache
    end
    return nothing
end

"Relative slack to relax the constraints on previous objectives with when a problem fails to solve"
const LEXICOGRAPHIC_SLACK = 1.0e-6

"Feasibility tolerance to solve with when a problem fails to solve"
const RETRY_FEASIBILITY_TOLERANCE = 1.0e-6

"""
Thrown when an allocation optimization fails and can be retried with a smaller timestep.
"""
struct AllocationFailure <: Exception
    subnetwork_id::Int32
    t::Float64
    status::String
end

"""
The supplied flow rate over the previous intervention interval, which is only known for the
first allocation timestep of an intervention interval.
"""
function supplied_flow_rate(volume::Float64, Δt_supplied::Union{Float64, Nothing})::Float64
    isnothing(Δt_supplied) && return NaN
    return iszero(Δt_supplied) ? 0.0 : volume / Δt_supplied
end

function reset_cumulative!(allocation_model::AllocationModel)::Nothing
    (; user_demand_supplied_volume, flow_demand_supplied_volume) = allocation_model
    foreach(volumes -> fill!(volumes, 0.0), user_demand_supplied_volume)
    fill!(flow_demand_supplied_volume, 0.0)
    return nothing
end

"""
The fraction of its capacity that the level limits leave to a Pump, Outlet or allocation controlled
TabulatedRatingCurve, below which it is treated as closed. A level that rests at its limit leaves a
tiny capacity, and next to a demand a capacity below the feasibility tolerance of the solver
(`ALLOCATION_LP_FEASIBILITY_TOLERANCE`) makes the allocation problem infeasible, see
`is_negligible_capacity`.
"""
const MIN_CAPACITY_FRACTION = 1.0e-6

"The capacity (m³/s) that the level limits leave, below which it is treated as closed, see `is_negligible_capacity`"
const MIN_CAPACITY = 1.0e-6

"""
Whether what the level limits leave of a capacity is negligible: the reduction `factor` is below
`MIN_CAPACITY_FRACTION`, or it reduces the capacity to a `reduced_capacity` below `MIN_CAPACITY`.
The LP is not scaled by the capacities, so the feasibility tolerance holds in m³/s. A capacity that
is small without a reduction is kept, since that of a TabulatedRatingCurve grows with the level.
"""
is_negligible_capacity(factor::Float64, reduced_capacity::Float64)::Bool =
    factor < MIN_CAPACITY_FRACTION || (factor < 1 && reduced_capacity < MIN_CAPACITY)

"""
Flow capacity imposed on a link by one of the nodes it connects.
Flows set by a linearized flow-level relation get no bounds, since these would only
follow from the same linearization.
"""
function connector_flow_capacity_bounds(
        node_id::NodeID,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
    )::Tuple{Float64, Float64}
    (; tabulated_rating_curve, pump, outlet) = p.p_independent

    # One call per node type: a variable that holds either a Pump or an Outlet allocates
    if node_id.type == NodeType.Pump
        return connector_flow_capacity_bounds(pump, node_id, p, t, Δt_allocation)
    elseif node_id.type == NodeType.Outlet
        return connector_flow_capacity_bounds(outlet, node_id, p, t, Δt_allocation)
    elseif node_id.type == NodeType.TabulatedRatingCurve &&
            tabulated_rating_curve.allocation_controlled[node_id.idx]
        # The upper bound is the tabulated_rating_curve_capacity_constraint
        return (0.0, Inf)
    elseif node_id.type == NodeType.UserDemand
        # The actual upper bound follows from the demands, see update_user_demand_flow_bounds!
        return (0.0, Inf)
    elseif node_id.is_routed
        # The flows into and out of a Junction that divides the flow are never negative,
        # so a UserDemand abstracting from it cannot get more than its inflow
        return (0.0, Inf)
    end

    return (-Inf, Inf)
end

function connector_flow_capacity_bounds(
        node::Union{Pump, Outlet},
        node_id::NodeID,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
    )::Tuple{Float64, Float64}
    # Without allocation control the flow follows from the linearized flow-level relation,
    # whose reduction factors can bring it below min_flow_rate
    node.allocation_controlled[node_id.idx] || return (-Inf, Inf)
    min_flow_rate = node.min_flow_rate[node_id.idx]
    max_flow_rate = node.max_flow_rate[node_id.idx]
    # Take the tightest bounds over the allocation time step, since allocation
    # assigns a single flow rate for the whole step
    lower = max(0.0, min_flow_rate(t), min_flow_rate(t + Δt_allocation))
    upper = min(max_flow_rate(t), max_flow_rate(t + Δt_allocation))
    # The physical layer applies the level based reduction factors after clamping
    # to these bounds, so allocation cannot realize more than this. Like in the
    # linearized connector rows, LevelBoundary levels are read at the end of the
    # timestep, while Basin levels are those at its start.
    factor = level_reduction_factor(node, node_id, p, t + Δt_allocation)
    # Treat what is left of the capacity as closed when it is negligible
    is_negligible_capacity(factor, factor * upper) && return (0.0, 0.0)
    return (factor * lower, factor * upper)
end

"""
The largest level reduction factor of the allocation controlled Pump and Outlet nodes that flow
into this Basin, which is the fraction of their capacity they can use in this allocation timestep.
"""
function allocated_inflow_reduction_factor(
        basin_id::NodeID,
        p::Parameters,
        t::Float64,
    )::Float64
    (; basin, pump, outlet) = p.p_independent
    f_reduction = 0.0
    for other_id in basin.inflow_ids[basin_id.idx]
        if other_id.type == NodeType.Pump && pump.allocation_controlled[other_id.idx]
            f_reduction = max(f_reduction, level_reduction_factor(pump, other_id, p, t))
        elseif other_id.type == NodeType.Outlet && outlet.allocation_controlled[other_id.idx]
            f_reduction = max(f_reduction, level_reduction_factor(outlet, other_id, p, t))
        end
    end
    return f_reduction
end

"""
Solve the allocation problem of one allocation timestep from `t` to `t + Δt` for all
demands, starting from the state in the cache of `p`. `u` and `du` hold the physical state
and rates at the latest intervention.

`t_known` is the intervention time: the time up to which information is available to the
allocation. Hydrological conditions that are not foreseen (currently the FlowBoundary flow
rates) are read at `t_known` and held constant over the allocation timestep, while schedules
are read at `t` and `t + Δt`.

`Δt_supplied` is the length of the previous intervention interval for the first allocation
timestep of an intervention interval, and `nothing` otherwise.

If `can_retry`, a failed optimization throws an `AllocationFailure` before any
results are written.
"""
function update_allocation!(
        p::Parameters,
        t::Float64,
        Δt::Float64,
        u::CVector,
        du::CVector,
        t_known::Float64;
        Δt_supplied::Union{Float64, Nothing} = nothing,
        can_retry::Bool = false,
    )::Nothing
    (; p_independent) = p
    (; allocation) = p_independent
    (; config) = allocation

    # Don't run the allocation algorithm if allocation is not active
    !is_active(allocation) && return nothing

    networks = allocation.networks[]
    status, subnetwork_id, stage_idx = optimize_allocation!(p, t, Δt, u, du, t_known)
    allocation_lp_is_optimal(status) || allocation_lp_failure(
        networks, subnetwork_id, stage_idx, status, config, t; can_retry
    )
    read_allocation_lp_results!(networks, p, t, Δt, Δt_supplied)
    return nothing
end

"""
The computation of an allocation timestep, up to reading the results, see `update_allocation!`.
This doesn't allocate, which is tested; writing the results does. Returns the model status of
HiGHS, and the subnetwork and stage of a failed solve or zeros.
"""
function optimize_allocation!(
        p::Parameters,
        t::Float64,
        Δt::Float64,
        u::CVector,
        du::CVector,
        t_known::Float64,
    )::Tuple{Int32, Int32, Int}
    (; allocation) = p.p_independent

    # The flows do not depend on the subnetwork, so they are linearized once for all of them.
    # LevelBoundary levels are read with foresight at the end of the allocation timestep.
    linearization = allocation.flow_linearization[]
    storage = p.current_basin_properties.current_storage
    linearize_flows!(linearization, p, storage, u, du, t + Δt)

    return optimize_allocation_lps!(allocation.networks[], p, t, Δt, linearization, t_known)
end
