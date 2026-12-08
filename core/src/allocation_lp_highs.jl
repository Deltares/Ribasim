"The primal and dual feasibility tolerance of an optimization, which is the default of HiGHS"
const ALLOCATION_LP_FEASIBILITY_TOLERANCE = 1.0e-7

"""
A HiGHS instance, which is destroyed when it is garbage collected. Every `AllocationLP` has its
own, so that the LPs of subnetworks can be solved side by side, each with a serial HiGHS.
"""
mutable struct AllocationLPHighs
    const ptr::Ptr{Cvoid}

    function AllocationLPHighs()
        highs = new(HiGHS.Highs_create())
        finalizer(highs -> HiGHS.Highs_destroy(highs.ptr), highs)
        set_allocation_lp_option!(highs, "output_flag", false)
        set_allocation_lp_option!(highs, "time_limit", 60.0)
        set_allocation_lp_option!(highs, "random_seed", 0)
        set_allocation_lp_option!(highs, "small_matrix_value", 1.0e-12)
        # A solution can violate the feasibility tolerance after unscaling, which ends in status
        # Unknown, also when the presolved problem was solved to optimality. For large problems
        # this happens much less often with max value scaling than with the default equilibration.
        set_allocation_lp_option!(highs, "simplex_scale_strategy", 4)
        # On Windows HiGHS.jl sets the threads to half the logical processors, against a hang of
        # HiGHS (ERGO-Code/HiGHS#1257). HiGHS fixes its thread scheduler at the first solve, and
        # a later solve that asks for another number of threads fails, so the same value keeps
        # another HiGHS in the same process working, like one used through JuMP.
        if Sys.iswindows()
            set_allocation_lp_option!(highs, "threads", max(1, div(length(Sys.cpu_info()), 2)))
        end
        return highs
    end
end

function set_allocation_lp_option!(highs::AllocationLPHighs, name::String, value::Bool)::Nothing
    status = HiGHS.Highs_setBoolOptionValue(highs.ptr, name, value)
    status == HiGHS.kHighsStatusOk || error("Could not set the HiGHS option $name to $value.")
    return nothing
end

function set_allocation_lp_option!(highs::AllocationLPHighs, name::String, value::Integer)::Nothing
    status = HiGHS.Highs_setIntOptionValue(highs.ptr, name, value)
    status == HiGHS.kHighsStatusOk || error("Could not set the HiGHS option $name to $value.")
    return nothing
end

function set_allocation_lp_option!(highs::AllocationLPHighs, name::String, value::Float64)::Nothing
    status = HiGHS.Highs_setDoubleOptionValue(highs.ptr, name, value)
    status == HiGHS.kHighsStatusOk || error("Could not set the HiGHS option $name to $value.")
    return nothing
end

function set_allocation_lp_option!(highs::AllocationLPHighs, name::String, value::String)::Nothing
    status = HiGHS.Highs_setStringOptionValue(highs.ptr, name, value)
    status == HiGHS.kHighsStatusOk || error("Could not set the HiGHS option $name to $value.")
    return nothing
end
