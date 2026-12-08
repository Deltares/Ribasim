"""
    is_current_module(log::LogMessageType)::Bool

Returns true if the log message is from the current module or a submodule.

See https://github.com/JuliaLogging/LoggingExtras.jl/blob/d35e7c8cfc197853ee336ace17182e6ed36dca24/src/CompositionalLoggers/earlyfiltered.jl#L39
for the information available in log.
"""
function is_current_module(log)::Bool
    isnothing(log._module) && return false
    return (log._module == @__MODULE__) ||
        (parentmodule(log._module) == @__MODULE__) ||
        log._module == OrdinaryDiffEqCore || # for the progress bar
        log._module == DiffEqBase # for solver failure diagnostics
end

function setup_logger(;
        verbosity::LogLevel,
        stream::IOStream,
        module_filter_function::Function = is_current_module,
    )::NTuple{3, AbstractLogger}
    file_logger = MinLevelLogger(FileLogger(stream), verbosity)
    terminal_logger = MinLevelLogger(
        TerminalLogger(),
        LogLevel(-1), # To include progress bar
    )
    return EarlyFilteredLogger(
            module_filter_function,
            TeeLogger(file_logger, terminal_logger),
        ),
        file_logger,
        terminal_logger
end

"Log messages before the model is initialized."
function log_startup(config, toml_path::AbstractString)::Nothing
    print_logo()
    ribasim_version = RIBASIM_VERSION
    threads = Threads.nthreads()
    (; starttime, endtime) = config
    model_version = config.ribasim_version
    ribasim_version = ribasim_version
    if model_version != ribasim_version
        message = string(
            "Version mismatch, this will likely fail. ",
            "Ribasim only supports running simulations with the same Ribasim version it was generated with. ",
            "To migrate the model, read it with the Ribasim Python package of the new version ",
            "and write it out again: ",
            "`ribasim.Model.read(\"$(basename(toml_path))\").write(\"migrated/ribasim.toml\")`. ",
            "See https://ribasim.org/guide/updating-ribasim.html",
        )
        @warn message model_version ribasim_version
    end
    ribasim_home = dirname(Sys.BINDIR)
    @info "Starting a Ribasim simulation at $(now())." toml_path ribasim_version ribasim_home starttime endtime threads

    if any(config.experimental)
        @warn "The following *experimental* features are enabled: $(showexperimental(config))"
    end
    return nothing
end

"Log the convergence bottlenecks."
function log_bottlenecks(model; level = LoggingExtras.Warn)
    (; integrator, saved) = model
    (; p_independent) = integrator.p

    flow_error = if p_independent.convergence_ncalls[1] > 0
        p_independent.convergence ./ p_independent.convergence_ncalls[1]
    elseif !isempty(saved.basin.time)
        saved.mean_flows.flow_convergence
    else
        @logmsg level "No data available for logging convergence bottlenecks."
        return nothing
    end

    errors = Pair{Symbol, Float64}[]
    error_count = 0
    max_errors = 5
    # Iterate over the errors in descending order
    for i in sortperm(flow_error; rev = true)
        error = flow_error[i]
        (ismissing(error) || isnan(error)) && continue
        # Stop reporting errors if they are too small or too many
        if error < 1 / length(flow_error) || error_count >= max_errors
            break
        end
        node_id = Symbol(get_state_node_id(p_independent, i))
        push!(errors, node_id => round(error; digits = 2))
        error_count += 1
    end
    if !isempty(errors)
        @logmsg level "Convergence bottlenecks in descending order of severity (1.0 is the worst):" errors...
    end
    return nothing
end

"Log messages after the computation."
function log_finalize(model)::Cint
    if success(model)
        log_bottlenecks(model; level = LoggingExtras.Info)
        @info "The model finished successfully at $(now())."
        return 0
    else
        # OrdinaryDiffEq doesn't error on e.g. convergence failure,
        # but we want a non-zero exit code in that case.
        log_bottlenecks(model)
        t = datetime_since(model.integrator.t, model.config.starttime)
        (; retcode) = model.integrator.sol
        @error """The model exited at model time $t with return code $retcode at $(now()).
        See https://docs.sciml.ai/DiffEqDocs/stable/basics/solution/#retcodes""" is_finished(model)
        return 1
    end
end
