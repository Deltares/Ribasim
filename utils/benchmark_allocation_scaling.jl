"""
Benchmark the scaling strategies of the allocation LP (see `AllocationLPScalingStrategy`) together
with the scaling of HiGHS itself (`simplex_scale_strategy` 4, max value, and 0, off). Every model is
run with every combination, and per run this reports the counters of the allocation solves (see
`AllocationLPStatistics`), the range in decades of the entries, bounds and costs of the scaled LP
at the end of the run, and how much the allocations differ from those of the current setting.

    julia --project utils/benchmark_allocation_scaling.jl [--output=results.csv] [ribasim.toml ...]

Without models all test models with allocation are run, see `get_testmodels`.
"""

import Ribasim
using DataFrames: DataFrame
using CSV: CSV
using Logging: with_logger, NullLogger
using Printf: @printf
using SparseArrays: nonzeros

include("utils.jl")

"The current setting, which the allocations of the other settings are compared with"
const BASELINE = (Ribasim.AllocationLPScalingStrategy.subnetwork, 4)

"The range in decades of the finite nonzero magnitudes in `values`"
function decades(values)::Float64
    magnitudes = [abs(value) for value in values if isfinite(value) && !iszero(value)]
    return isempty(magnitudes) ? 0.0 : log10(maximum(magnitudes) / minimum(magnitudes))
end

"Run a model with a scaling strategy and HiGHS scaling, and collect the statistics of allocation"
function run_setting(toml_path::String, strategy, highs_scale::Int)
    model = with_logger(NullLogger()) do
        Ribasim.Model(Ribasim.Config(toml_path; results_dir = mktempdir()))
    end
    allocation_models = model.integrator.p.p_independent.allocation.allocation_models
    for allocation_model in allocation_models
        allocation_model.scaling.strategy[] = strategy
        Ribasim.set_allocation_lp_option!(allocation_model.highs, "simplex_scale_strategy", highs_scale)
    end

    message = ""
    wall_time = @elapsed try
        with_logger(NullLogger()) do
            Ribasim.solve!(model)
        end
    catch error
        message = first(sprint(showerror, error), 200)
    end

    statistics = [allocation_model.statistics for allocation_model in allocation_models]
    total(field) = sum(getfield(s, field) for s in statistics; init = 0)
    scaled = [allocation_model.scaled_lp for allocation_model in allocation_models]
    return (;
        wall_time,
        lp_solves = total(:lp_solves),
        optimized_stages = total(:optimized_stages),
        fallbacks = total(:fallback_constrained) + total(:fallback_relaxed) +
            total(:fallback_no_presolve) + total(:fallback_loose_tolerance),
        fallback_constrained = total(:fallback_constrained),
        fallback_relaxed = total(:fallback_relaxed),
        fallback_no_presolve = total(:fallback_no_presolve),
        fallback_loose_tolerance = total(:fallback_loose_tolerance),
        failed_stages = total(:failed_stages),
        simplex_iterations = total(:simplex_iterations),
        solve_time = total(:solve_time),
        matrix_decades = maximum(lp -> decades(nonzeros(lp.A)), scaled; init = 0.0),
        bound_decades = maximum(
            lp -> decades(Iterators.flatten((lp.col_lower, lp.col_upper, lp.row_lower, lp.row_upper))),
            scaled;
            init = 0.0,
        ),
        cost_decades = maximum(lp -> decades(lp.col_cost), scaled; init = 0.0),
        allocated = isempty(message) ? DataFrame(Ribasim.allocation_data(model)).allocated : Float64[],
        error = message,
    )
end

"The largest difference of `allocated` from `baseline`, relative to the largest baseline value"
function relative_difference(allocated::Vector{Float64}, baseline::Vector{Float64})::Float64
    (isempty(allocated) || length(allocated) != length(baseline)) && return NaN
    scale = maximum(value -> isfinite(value) ? abs(value) : 0.0, baseline; init = 0.0)
    scale = iszero(scale) ? 1.0 : scale
    differences = (
        isnan(a) && isnan(b) ? 0.0 : abs(a - b) / scale for (a, b) in zip(allocated, baseline)
    )
    return maximum(differences; init = 0.0)
end

function (@main)(ARGS)::Cint
    output = "allocation_scaling_benchmark.csv"
    toml_paths = String[]
    for arg in ARGS
        if startswith(arg, "--output=")
            output = arg[(length("--output=") + 1):end]
        else
            push!(toml_paths, abspath(arg))
        end
    end
    if isempty(toml_paths)
        toml_paths = filter(get_testmodels()) do toml_path
            name = basename(dirname(toml_path))
            !startswith(name, "invalid_") && !startswith(name, "precompile_workload") &&
                Ribasim.Config(toml_path).experimental.allocation
        end
    end

    settings = [
        (strategy, highs_scale) for strategy in instances(Ribasim.AllocationLPScalingStrategy.T)
            for highs_scale in (4, 0)
    ]
    # Compile first, so that the time of the first run is comparable
    run_setting(first(toml_paths), BASELINE...)
    rows = NamedTuple[]
    for toml_path in toml_paths
        name = basename(dirname(toml_path))
        results = Dict(setting => run_setting(toml_path, setting...) for setting in settings)
        baseline = results[BASELINE].allocated
        for (strategy, highs_scale) in settings
            result = results[(strategy, highs_scale)]
            (; allocated) = result
            row = (;
                model = name,
                strategy = string(strategy),
                highs_scale,
                Base.structdiff(result, NamedTuple{(:allocated,)})...,
                allocated_difference = relative_difference(allocated, baseline),
            )
            push!(rows, row)
            @printf(
                "%-40s %-13s %d  solves %6d  fallbacks %4d  failed %2d  iterations %8d  time %7.2f s  matrix %4.1f  bounds %4.1f  costs %4.1f  difference %.1e %s\n",
                name, strategy, highs_scale, row.lp_solves, row.fallbacks, row.failed_stages,
                row.simplex_iterations, row.solve_time, row.matrix_decades, row.bound_decades,
                row.cost_decades, row.allocated_difference, row.error,
            )
            flush(stdout)
        end
    end
    CSV.write(output, DataFrame(rows))
    println("Written to ", abspath(output))
    return 0
end
