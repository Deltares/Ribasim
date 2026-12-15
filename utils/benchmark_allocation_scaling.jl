"""
Benchmark settings of HiGHS for the allocation LP: its scaling (`simplex_scale_strategy`, 0 off,
2 equilibration, 3 forced equilibration, 4 max value), presolve, the static reduction of the LP
(see `AllocationLPReduction`) and warm starts from the previous basis. Every model is run with every
combination, and per run
this reports the counters of the allocation solves (see `AllocationLPStatistics`), the range in
decades of the entries, bounds and costs of the LP at the end of the run, and how much the
allocations differ from those of the current setting, `BASELINE`, which is always run.

    julia --project utils/benchmark_allocation_scaling.jl [options] [ribasim.toml ...]

Options, each a comma separated list, by default HiGHS scaling 4, presolve on, and the reduction
and warm starts both off and on:

    --output=results.csv
    --highs-scale=4,0
    --presolve=on,off
    --reduction=off,on
    --warm-start=off,on

Without models all test models with allocation are run, see `get_testmodels`.
"""

import Ribasim
using DataFrames: DataFrame
using CSV: CSV
using Logging: with_logger, NullLogger
using Printf: @printf
using SparseArrays: nonzeros
using Statistics: quantile

include("utils.jl")

"A setting: the `simplex_scale_strategy` of HiGHS, presolve, the reduction and warm starts"
const Setting = Tuple{Int, Bool, Bool, Bool}

"The current setting, which the allocations of the other settings are compared with"
const BASELINE = (4, true, false, false)

"HiGHS treats matrix entries up to this magnitude as zero, see `AllocationLPHighs`"
const SMALL_MATRIX_VALUE = 1.0e-12

"The finite nonzero magnitudes in `values`"
magnitudes(values) = [abs(value) for value in values if isfinite(value) && !iszero(value)]

"The range in decades of `magnitudes`, between the quantiles `p` and `1 - p`"
function decades(magnitudes::Vector{Float64}; p::Float64 = 0.0)::Float64
    isempty(magnitudes) && return 0.0
    low, high = iszero(p) ? extrema(magnitudes) : quantile(magnitudes, (p, 1 - p))
    return log10(high / low)
end

"Run a model with a setting, and collect the statistics of allocation"
function run_setting(toml_path::String, (highs_scale, presolve, reduction, warm_start)::Setting)
    model = with_logger(NullLogger()) do
        Ribasim.Model(Ribasim.Config(toml_path; results_dir = mktempdir()))
    end
    allocation_models = model.integrator.p.p_independent.allocation.allocation_models
    for allocation_model in allocation_models
        allocation_model.presolve[] = presolve
        allocation_model.reduction.enabled[] = reduction
        allocation_model.warm_start[] = warm_start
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
    lps = [allocation_model.lp for allocation_model in allocation_models]
    # The entries that HiGHS keeps, of the subnetwork with the widest range
    kept(lp) = filter(>(SMALL_MATRIX_VALUE), magnitudes(nonzeros(lp.A)))
    bounds(lp) = magnitudes(Iterators.flatten((lp.col_lower, lp.col_upper, lp.row_lower, lp.row_upper)))
    return (;
        wall_time,
        allocation_time = total(:computation_time),
        solve_time = total(:solve_time),
        lp_solves = total(:lp_solves),
        optimized_stages = total(:optimized_stages),
        fallbacks = total(:fallback_constrained) + total(:fallback_relaxed) +
            total(:fallback_no_presolve) + total(:fallback_loose_tolerance),
        fallback_constrained = total(:fallback_constrained),
        fallback_relaxed = total(:fallback_relaxed),
        fallback_no_presolve = total(:fallback_no_presolve),
        fallback_loose_tolerance = total(:fallback_loose_tolerance),
        failed_stages = total(:failed_stages),
        rejected_timesteps = total(:rejected_timesteps),
        simplex_iterations = total(:simplex_iterations),
        warm_starts = total(:warm_starts),
        lp_rows = sum(m -> size(reduction ? m.reduction.A : m.lp.A, 1), allocation_models; init = 0),
        lp_columns = sum(m -> size(reduction ? m.reduction.A : m.lp.A, 2), allocation_models; init = 0),
        matrix_dropped = sum(lp -> count(<=(SMALL_MATRIX_VALUE), magnitudes(nonzeros(lp.A))), lps; init = 0),
        matrix_decades = maximum(lp -> decades(kept(lp)), lps; init = 0.0),
        # Without the outliers: the range of the central 99.8%
        matrix_decades_central = maximum(lp -> decades(kept(lp); p = 0.001), lps; init = 0.0),
        bound_decades = maximum(lp -> decades(bounds(lp)), lps; init = 0.0),
        bound_decades_central = maximum(lp -> decades(bounds(lp); p = 0.001), lps; init = 0.0),
        cost_decades = maximum(lp -> decades(magnitudes(lp.col_cost)), lps; init = 0.0),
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

"The comma separated values of an option like `--name=a,b`, or `default` if it isn't given"
function option(args::Vector{String}, name::String, default::Vector{String})::Vector{String}
    prefix = "--$name="
    i = findlast(arg -> startswith(arg, prefix), args)
    return isnothing(i) ? default : split(args[i][(length(prefix) + 1):end], ',')
end

function parse_on_off(value::AbstractString)::Bool
    value in ("on", "off") || error("A setting is on or off, not $value.")
    return value == "on"
end

function (@main)(ARGS)::Cint
    output = only(option(ARGS, "output", ["allocation_scaling_benchmark.csv"]))
    highs_scales = parse.(Int, option(ARGS, "highs-scale", ["4"]))
    presolves = parse_on_off.(option(ARGS, "presolve", ["on"]))
    reductions = parse_on_off.(option(ARGS, "reduction", ["off", "on"]))
    warm_starts = parse_on_off.(option(ARGS, "warm-start", ["off", "on"]))
    toml_paths = [abspath(arg) for arg in ARGS if !startswith(arg, "--")]
    if isempty(toml_paths)
        toml_paths = filter(get_testmodels()) do toml_path
            name = basename(dirname(toml_path))
            !startswith(name, "invalid_") && !startswith(name, "precompile_workload") &&
                Ribasim.Config(toml_path).experimental.allocation
        end
    end

    settings = Setting[
        (highs_scale, presolve, reduction, warm_start) for highs_scale in highs_scales
            for presolve in presolves for reduction in reductions for warm_start in warm_starts
    ]
    BASELINE in settings || pushfirst!(settings, BASELINE)
    # Compile first, so that the time of the first run is comparable
    run_setting(first(toml_paths), BASELINE)
    rows = NamedTuple[]
    for toml_path in toml_paths
        name = basename(dirname(toml_path))
        results = Dict(setting => run_setting(toml_path, setting) for setting in settings)
        baseline = results[BASELINE].allocated
        for setting in settings
            highs_scale, presolve, reduction, warm_start = setting
            result = results[setting]
            row = (;
                model = name,
                highs_scale,
                presolve,
                reduction,
                warm_start,
                Base.structdiff(result, NamedTuple{(:allocated,)})...,
                allocated_difference = relative_difference(result.allocated, baseline),
            )
            push!(rows, row)
            @printf(
                "%-32s %d %-3s reduction %-3s warm %-3s  solves %6d (warm %6d)  fallbacks %4d  failed %2d  iterations %8d  HiGHS %7.2f s  allocation %7.2f s  LP %d x %d  difference %.1e %s\n",
                name, highs_scale, presolve ? "on" : "off", reduction ? "on" : "off",
                warm_start ? "on" : "off", row.lp_solves, row.warm_starts, row.fallbacks,
                row.failed_stages, row.simplex_iterations, row.solve_time, row.allocation_time,
                row.lp_rows, row.lp_columns, row.allocated_difference, row.error,
            )
            flush(stdout)
        end
    end
    CSV.write(output, DataFrame(rows))
    println("Written to ", abspath(output))
    return 0
end
