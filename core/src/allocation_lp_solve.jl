"""
Pass the allocation LP to its HiGHS instance, which replaces the model there and drops the basis
and the solution of a previous solve.
"""
function pass_allocation_lp!(lp::AllocationLP)::Nothing
    (; A, highs) = lp
    n_row, n_column = size(A)

    # Only the plain vectors are passed on, which hold the whole of the CVectors
    status = GC.@preserve lp HiGHS.Highs_passLp(
        highs.ptr,
        n_column,
        n_row,
        length(nonzeros(A)),
        HiGHS.kHighsMatrixFormatColwise,
        HiGHS.kHighsObjSenseMinimize,
        0.0,
        getdata(lp.col_cost),
        getdata(lp.col_lower),
        getdata(lp.col_upper),
        getdata(lp.row_lower),
        getdata(lp.row_upper),
        lp.a_start0,
        lp.a_index0,
        nonzeros(A),
    )
    # A warning is fine: HiGHS gives one when it drops coefficients below `small_matrix_value`,
    # which the linearization of the connectors produces on large models
    status == HiGHS.kHighsStatusError && error("HiGHS did not accept the allocation LP.")
    return nothing
end

"""
Solve the allocation LP from scratch, for the cost vector `lp.col_cost`, and write the solution
to `lp.col_value`, `lp.col_dual`, `lp.row_value` and `lp.row_dual`. The column duals are the reduced
costs. Returns the model status of HiGHS, see `allocation_lp_is_optimal`.

The model is passed to HiGHS completely, which also drops the basis and the solution of a previous
solve, so this is a cold start. The solution is only written if the solve found one.
"""
function solve_allocation_lp!(
        lp::AllocationLP;
        feasibility_tolerance::Float64 = ALLOCATION_LP_FEASIBILITY_TOLERANCE,
        presolve::Bool = true,
    )::Int32
    (; highs) = lp
    pass_allocation_lp!(lp)

    # The tolerances and presolve are set for every solve, since a retry can change them
    set_allocation_lp_option!(highs, "primal_feasibility_tolerance", feasibility_tolerance)
    set_allocation_lp_option!(highs, "dual_feasibility_tolerance", feasibility_tolerance)
    set_allocation_lp_option!(highs, "presolve", presolve ? "choose" : "off")
    lp.feasibility_tolerance[] = feasibility_tolerance

    # HiGHS checks the time limit against the run time of all solves of this instance together,
    # unless its clocks are reset
    HiGHS.Highs_zeroAllClocks(highs.ptr)
    HiGHS.Highs_run(highs.ptr)
    model_status = HiGHS.Highs_getModelStatus(highs.ptr)

    if model_status == HiGHS.kHighsModelStatusOptimal
        status = GC.@preserve lp HiGHS.Highs_getSolution(
            highs.ptr,
            getdata(lp.col_value),
            getdata(lp.col_dual),
            getdata(lp.row_value),
            getdata(lp.row_dual),
        )
        status == HiGHS.kHighsStatusOk || error("Could not read the solution of HiGHS.")
    end
    return model_status
end

allocation_lp_is_optimal(model_status::Integer)::Bool =
    model_status == HiGHS.kHighsModelStatusOptimal

"The objective value of the latest solve, for the cost vector `lp.col_cost`"
allocation_lp_objective_value(lp::AllocationLP)::Float64 =
    HiGHS.Highs_getObjectiveValue(lp.highs.ptr)
