"""
Benchmark the scaling strategies of the allocation LP (see `AllocationLPScalingStrategy`) together
with settings of HiGHS: its own scaling (`simplex_scale_strategy`, 0 off, 2 equilibration, 3 forced
equilibration, 4 max value) and presolve. Every model is run with every combination, and per run
this reports the counters of the allocation solves (see `AllocationLPStatistics`), the range in
decades of the entries, bounds and costs of the scaled LP at the end of the run, and how much the
allocations differ from those of the current setting, `BASELINE`, which is always run.

    julia --project utils/benchmark_allocation_scaling.jl [options] [ribasim.toml ...]

Options, each a comma separated list, by default all strategies, HiGHS scaling 4 and 0, presolve on:

    --output=results.csv
    --strategies=subnetwork,natural,equilibration,none
    --highs-scale=4,0
    --presolve=on,off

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

"A setting: the scaling strategy of the LP, the `simplex_scale_strategy` of HiGHS, and presolve"
const Setting = Tuple{Ribasim.AllocationLPScalingStrategy.T, Int, Bool}

"The current setting, which the allocations of the other settings are compared with"
const BASELINE = (Ribasim.AllocationLPScalingStrategy.subnetwork, 4, true)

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
function run_setting(toml_path::String, (strategy, highs_scale, presolve)::Setting)
    model = with_logger(NullLogger()) do
        Ribasim.Model(Ribasim.Config(toml_path; results_dir = mktempdir()))
    end
    allocation_models = model.integrator.p.p_independent.allocation.allocation_models
    for allocation_model in allocation_models
        allocation_model.scaling.strategy[] = strategy
        allocation_model.presolve[] = presolve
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
        matrix_dropped = sum(lp -> count(<=(SMALL_MATRIX_VALUE), magnitudes(nonzeros(lp.A))), scaled; init = 0),
        matrix_decades = maximum(lp -> decades(kept(lp)), scaled; init = 0.0),
        # Without the outliers: the range of the central 99.8%
        matrix_decades_central = maximum(lp -> decades(kept(lp); p = 0.001), scaled; init = 0.0),
        bound_decades = maximum(lp -> decades(bounds(lp)), scaled; init = 0.0),
        bound_decades_central = maximum(lp -> decades(bounds(lp); p = 0.001), scaled; init = 0.0),
        cost_decades = maximum(lp -> decades(magnitudes(lp.col_cost)), scaled; init = 0.0),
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

function parse_strategy(name::AbstractString)::Ribasim.AllocationLPScalingStrategy.T
    for strategy in instances(Ribasim.AllocationLPScalingStrategy.T)
        string(strategy) == name && return strategy
    end
    error("Unknown scaling strategy $name.")
end

function parse_presolve(value::AbstractString)::Bool
    value in ("on", "off") || error("Presolve is on or off, not $value.")
    return value == "on"
end

function (@main)(ARGS)::Cint
    output = only(option(ARGS, "output", ["allocation_scaling_benchmark.csv"]))
    strategies = parse_strategy.(option(ARGS, "strategies", collect(string.(instances(Ribasim.AllocationLPScalingStrategy.T)))))
    highs_scales = parse.(Int, option(ARGS, "highs-scale", ["4", "0"]))
    presolves = parse_presolve.(option(ARGS, "presolve", ["on"]))
    toml_paths = [abspath(arg) for arg in ARGS if !startswith(arg, "--")]
    if isempty(toml_paths)
        toml_paths = filter(get_testmodels()) do toml_path
            name = basename(dirname(toml_path))
            !startswith(name, "invalid_") && !startswith(name, "precompile_workload") &&
                Ribasim.Config(toml_path).experimental.allocation
        end
    end

    settings = Setting[
        (strategy, highs_scale, presolve) for strategy in strategies for highs_scale in highs_scales
            for presolve in presolves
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
            strategy, highs_scale, presolve = setting
            result = results[setting]
            row = (;
                model = name,
                strategy = string(strategy),
                highs_scale,
                presolve,
                Base.structdiff(result, NamedTuple{(:allocated,)})...,
                allocated_difference = relative_difference(result.allocated, baseline),
            )
            push!(rows, row)
            @printf(
                "%-32s %-13s %d %-3s  solves %6d  fallbacks %4d  failed %2d  iterations %8d  HiGHS %7.2f s  matrix %4.1f (%4.1f)  bounds %4.1f (%4.1f)  costs %4.1f  difference %.1e %s\n",
                name, strategy, highs_scale, presolve ? "on" : "off", row.lp_solves, row.fallbacks,
                row.failed_stages, row.simplex_iterations, row.solve_time, row.matrix_decades,
                row.matrix_decades_central, row.bound_decades, row.bound_decades_central,
                row.cost_decades, row.allocated_difference, row.error,
            )
            flush(stdout)
        end
    end
    CSV.write(output, DataFrame(rows))
    println("Written to ", abspath(output))
    return 0
end
