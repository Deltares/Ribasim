"""
    module config

Ribasim.config is a submodule of [`Ribasim`](@ref) to handle the configuration of a Ribasim model.
It is implemented using the [Configurations](https://configurations.rogerluo.dev/stable/) package.
A full configuration is represented by [`Config`](@ref), which is the main API.
Ribasim.config is a submodule mainly to avoid name clashes between the configuration sections and the rest of Ribasim.
"""
module config

using ADTypes: AutoForwardDiff, AutoFiniteDiff
using Configurations: Configurations, @option, from_toml, @type_alias
using DataStructures: OrderedDict
using Dates: DateTime
using Logging: LogLevel, Debug, Info, Warn, Error
using ..Ribasim: Ribasim, Table, Schema
using OrdinaryDiffEqCore: OrdinaryDiffEqAlgorithm, OrdinaryDiffEqNewtonAdaptiveAlgorithm
using OrdinaryDiffEqNonlinearSolve: NLNewton
using OrdinaryDiffEqLowOrderRK: Euler, RK4
using OrdinaryDiffEqTsit5: Tsit5
using OrdinaryDiffEqSDIRK: ImplicitEuler, KenCarp4, TRBDF2
using OrdinaryDiffEqBDF: FBDF, QNDF, NordsieckBDF
using OrdinaryDiffEqRosenbrock: Rosenbrock23, Rodas4P, Rodas5P
import OrdinaryDiffEqDifferentiation
using LinearSolve:
    needs_concrete_A,
    KLUFactorization,
    LHLFactorization,
    SciMLLinearSolveAlgorithm,
    LinearSolve,
    SciMLLinearSolveAlgorithm

export Config, Solver, Results, Logging, Toml
export algorithm,
    camel_case,
    get_ad_type,
    snake_case,
    input_path,
    database_path,
    results_path,
    convert_saveat,
    is_adaptive,
    node_types,
    node_type,
    node_id_relation,
    node_kinds,
    table_name,
    sql_table_name,
    table_types,
    showexperimental,
    use_reduced_implicit_solve,
    show_progress,
    reduced_implicit_solve_algorithms

"Schema.Basin.State -> :Basin"
node_type(table_type::Type{<:Table})::Symbol = fullname(parentmodule(table_type))[end]
"Schema.Basin.State -> :state"
table_name(table_type::Type{<:Table})::Symbol = snake_case(nameof(table_type))

"Schema.Basin.State -> 'Basin / state'"
function sql_table_name(table_type::Type{<:Table})::String
    return string(node_type(table_type), " / ", table_name(table_type))
end

"""
    node_id_relation(::Type{<:Table}) -> Symbol

Return the expected relationship between the node_ids in a table and the node_ids
in the Node table for its node type.

- `:equal`     – table node_ids must exactly match the Node table (default)
- `:partition` – tables in the same partition group must be pairwise disjoint
                 and their union must equal the Node table
- `:subset`    – table node_ids must be a subset of the Node table
"""
node_id_relation(::Type{<:Table}) = :equal

# Static/Time pairs form a partition of all node_ids
node_id_relation(::Type{Schema.Pump.Static}) = :partition
node_id_relation(::Type{Schema.Pump.Time}) = :partition
node_id_relation(::Type{Schema.Outlet.Static}) = :partition
node_id_relation(::Type{Schema.Outlet.Time}) = :partition
node_id_relation(::Type{Schema.LevelBoundary.Static}) = :partition
node_id_relation(::Type{Schema.LevelBoundary.Time}) = :partition
node_id_relation(::Type{Schema.FlowBoundary.Static}) = :partition
node_id_relation(::Type{Schema.FlowBoundary.Time}) = :partition
node_id_relation(::Type{Schema.TabulatedRatingCurve.Static}) = :partition
node_id_relation(::Type{Schema.TabulatedRatingCurve.Time}) = :partition
node_id_relation(::Type{Schema.PidControl.Static}) = :partition
node_id_relation(::Type{Schema.PidControl.Time}) = :partition
node_id_relation(::Type{Schema.UserDemand.Static}) = :partition
node_id_relation(::Type{Schema.UserDemand.Time}) = :partition
node_id_relation(::Type{Schema.LevelDemand.Static}) = :partition
node_id_relation(::Type{Schema.LevelDemand.Time}) = :partition
node_id_relation(::Type{Schema.FlowDemand.Static}) = :partition
node_id_relation(::Type{Schema.FlowDemand.Time}) = :partition

# Subset tables: node_ids are allowed to be a subset
node_id_relation(::Type{Schema.Basin.Static}) = :subset
node_id_relation(::Type{Schema.Basin.Time}) = :subset
node_id_relation(::Type{Schema.Basin.Subgrid}) = :subset
node_id_relation(::Type{Schema.Basin.SubgridTime}) = :subset
node_id_relation(::Type{Schema.Observation.Time}) = :subset
node_id_relation(::Type{Schema.Basin.MassLoad}) = :subset
node_id_relation(::Type{Schema.Basin.Concentration}) = :subset
node_id_relation(::Type{Schema.Basin.ConcentrationExternal}) = :subset
node_id_relation(::Type{Schema.Basin.ConcentrationState}) = :subset
node_id_relation(::Type{Schema.FlowBoundary.Concentration}) = :subset
node_id_relation(::Type{Schema.LevelBoundary.Concentration}) = :subset
node_id_relation(::Type{Schema.UserDemand.Concentration}) = :subset
node_id_relation(::Type{Schema.Junction.Static}) = :subset

"[:Basin, Terminal, ...]"
const node_types::Vector{Symbol} = filter(
    name -> getfield(Schema, name) isa Module && name !== :Schema,
    names(Schema; all = true),
)

"{:Basin => [:State, :Static, ...], :Terminal => [], ...}"
const node_kinds = OrderedDict{Symbol, Vector{Symbol}}()

"[Schema.Basin.State, Schema.Basin.Static, ...]"
const table_types = Type{<:Table}[]

for node_type in node_types
    node_module = getfield(Schema, node_type)
    node_tables = Symbol[]
    all_names = names(node_module; all = true)
    for name in all_names
        x = getfield(node_module, name)
        if isconcretetype(x) && supertype(x) === Table
            push!(node_tables, name)
            push!(table_types, x)
        end
    end
    node_kinds[node_type] = node_tables
end

"Convert a string from CamelCase to snake_case."
function snake_case(str::AbstractString)::String
    under_scored = replace(str, r"(?<!^)(?=[A-Z])" => "_")
    return lowercase(under_scored)
end

snake_case(sym::Symbol)::Symbol = Symbol(snake_case(String(sym)))

"Convert a string from snake_case to CamelCase."
function camel_case(snake_case::AbstractString)::String
    camel_case = replace(snake_case, r"_([a-z])" => s -> uppercase(s[2]))
    camel_case = uppercase(first(camel_case)) * camel_case[2:end]
    return camel_case
end

camel_case(sym::Symbol)::Symbol = Symbol(camel_case(String(sym)))

"""
Add fieldnames with Union{String, Nothing} type to struct expression. Requires @option use before it.
"""
macro addfields(typ::Expr, fieldnames)
    for fieldname in fieldnames
        push!(typ.args[3].args, :($(fieldname)::Union{String, Nothing} = nothing))
    end
    return esc(typ)
end

"""
Add all TableOption subtypes as fields to struct expression. Requires @option use before it.
"""
macro addnodetypes(typ::Expr)
    for node_type in node_types
        node_type = snake_case(node_type)
        push!(typ.args[3].args, :($(node_type)::$(node_type) = $(node_type)()))
    end
    return esc(typ)
end

# Generate structs for each nodetype for use in Config
abstract type TableOption end
for (node_type, kinds) in pairs(node_kinds)
    node_type = snake_case(node_type)
    kinds = snake_case.(kinds)
    @eval @option @addfields struct $node_type <: TableOption end $kinds
end

@option struct Solver <: TableOption
    algorithm::String = "NordsieckBDF"
    saveat::Float64 = 86400.0
    dt::Union{Float64, Nothing} = nothing
    dtmin::Float64 = 0.0
    dtmax::Float64 = 86400.0
    force_dtmin::Bool = false
    abstol::Float64 = 1.0e-4
    reltol::Float64 = 1.0e-4
    water_balance_abstol::Float64 = 1.0e-3
    water_balance_reltol::Float64 = 1.0e-2
    maxiters::Int = 1.0e9
    reduced_implicit_solve::Union{Bool, Nothing} = nothing
    sparse::Bool = true
    autodiff::Bool = true
    evaporate_mass::Bool = true
    depth_threshold::Float64 = 0.1
    max_depth::Float64 = 2000.0
    level_difference_threshold::Float64 = 0.02
    min_discrete_control_interval::Float64 = 1.0
    discrete_control_interval::Float64 = 0.0
    specialize::Bool = false
end

@option struct Interpolation <: TableOption
    flow_boundary::String = "block"
    block_transition_period::Float64 = 0.0
end

@option struct Results <: TableOption
    compression::Bool = true
    compression_level::Int = 1
    significant_bits::Int = 20
    subgrid::Bool = false
end

@option struct Logging <: TableOption
    verbosity::LogLevel = Info
    progress::Union{Bool, Nothing} = nothing
end

@option struct RoutePriority <: TableOption
    level_boundary::Int32 = 1000
    basin::Int32 = 0
    manning_resistance::Int32 = 10
    linear_resistance::Int32 = 20
    tabulated_rating_curve::Int32 = -10
    outlet::Int32 = 40
    pump::Int32 = 50
end

@option struct Allocation <: TableOption
    intervention_interval::Float64 = 86400.0
    dt::Union{Float64, Nothing} = nothing
    dtmin::Float64 = 3600.0
    dtmax::Float64 = 86400.0
    # Deprecated and ignored, accepted so TOML files from v2026.1.2 can still be read
    reltol_linearization::Union{Float64, Nothing} = nothing
    route_priority::RoutePriority = RoutePriority()
end

@option struct Experimental <: TableOption
    concentration::Bool = false
    allocation::Bool = false
end

# For logging enabled experimental features
function Base.iterate(exp::Experimental, state = 0)
    state >= nfields(exp) && return
    return Base.getfield(exp, state + 1), state + 1
end

function showexperimental(exp::Experimental)
    fields = filter(x -> getfield(exp, x), fieldnames(typeof(exp)))
    return join(fields, " ")
end

@option @addnodetypes struct Toml <: TableOption
    starttime::DateTime
    endtime::DateTime
    crs::String
    ribasim_version::String
    input_dir::String
    results_dir::String
    interpolation::Interpolation = Interpolation()
    allocation::Allocation = Allocation()
    solver::Solver = Solver()
    logging::Logging = Logging()
    results::Results = Results()
    experimental::Experimental = Experimental()
end

struct Config
    toml::Toml
    dir::String
end

Config(toml::Toml) = Config(toml, ".")

"""
    Config(config_path::AbstractString; kwargs...)

Parse a TOML file to a Config. Keys can be overruled using keyword arguments. To overrule
keys from a subsection, e.g. `dt` from the `solver` section, use underscores: `solver_dt`.
"""
function Config(config_path::AbstractString; kwargs...)::Config
    toml = from_toml(Toml, config_path; kwargs...)
    dir = dirname(normpath(config_path))
    validate_config(toml)
    return Config(toml, dir)
end

showexperimental(config::Config) = showexperimental(config.experimental)

"""
Do extra validation on the validity of the TOML config.

Configurations.jl handles the type checks and required fields.
This is the place to enforce additional rules, such as supported algorithms and formats,
to avoid runtime errors, especially when writing results.
"""
function validate_config(toml::Toml)::Nothing
    is_valid = true

    if !haskey(algorithms, toml.solver.algorithm)
        options = join(keys(algorithms), ", ")
        @error("Given solver algorithm $(toml.solver.algorithm) not supported.\n\
            Available options are: ($(options)).")
        is_valid = false
    end

    if !(toml.solver.dtmax > 0)
        @error "The solver dtmax must be positive." toml.solver.dtmax
        is_valid = false
    end

    if toml.solver.discrete_control_interval < 0
        @error "The discrete_control_interval cannot be negative." toml.solver.discrete_control_interval
        is_valid = false
    end

    if isnothing(Ribasim.parse_interpolation_type(toml.interpolation.flow_boundary))
        options = join(Symbol.(instances(Ribasim.InterpolationType.T)), ", ")
        @error "Invalid interpolation type '$(toml.interpolation.flow_boundary)' for flow_boundary, the options are: $options."
        is_valid = false
    end

    is_valid || error("Invalid TOML config.")

    return nothing
end

function Base.getproperty(config::Config, sym::Symbol)
    if sym === :dir
        return getfield(config, :dir)
    else
        toml = getfield(config, :toml)
        return getproperty(toml, sym)
    end
end

"Construct a path relative to both the TOML directory and the optional `input_dir`"
function input_path(config::Config, path::String = "")
    return normpath(config.dir, config.input_dir, path)
end

"Construct the database path relative to both the TOML directory and the optional `input_dir`"
function database_path(config::Config)
    return normpath(config.dir, config.input_dir, "database.gpkg")
end

"Construct a path relative to both the TOML directory and the optional `results_dir`"
function results_path(config::Config, path::String = "")
    return normpath(config.dir, config.results_dir, path)
end

function Configurations.from_dict(::Type{Logging}, ::Type{LogLevel}, level::AbstractString)
    level == "debug" && return Debug
    level == "info" && return Info
    level == "warn" && return Warn
    level == "error" && return Error
    throw(
        ArgumentError(
            "verbosity $level not supported, choose one of: debug info warn error.",
        ),
    )
end
Configurations.to_dict(::Type, x::LogLevel) = lowercase(string(x))

function Base.show(io::IO, c::Config)
    println(io, "Ribasim Configuration:")
    return println(io, Configurations.to_toml(getfield(c, :toml); include_defaults = true))
end

"""
    const algorithms::OrderedDict{String, Type}

Map from config string to a supported algorithm type from [OrdinaryDiffEq](https://docs.sciml.ai/DiffEqDocs/stable/solvers/ode_solve/).

Supported algorithms:

- `NordsieckBDF`
- `QNDF`
- `FBDF`
- `Rosenbrock23`
- `TRBDF2`
- `Rodas4P`
- `Rodas5P`
- `KenCarp4`
- `Tsit5`
- `RK4`
- `ImplicitEuler`
- `Euler`
"""
const algorithms = OrderedDict{String, Type}(
    "NordsieckBDF" => NordsieckBDF,
    "QNDF" => QNDF,
    "FBDF" => FBDF,
    "Rosenbrock23" => Rosenbrock23,
    "TRBDF2" => TRBDF2,
    "Rodas4P" => Rodas4P,
    "Rodas5P" => Rodas5P,
    "KenCarp4" => KenCarp4,
    "Tsit5" => Tsit5,
    "RK4" => RK4,
    "ImplicitEuler" => ImplicitEuler,
    "Euler" => Euler,
)

"""
Check whether the given function has a method that accepts the given kwarg.
Note that it is possible that methods exist that accept :a and :b individually,
but not both.
"""
function function_accepts_kwarg(f, kwarg)::Bool
    for method in methods(f)
        kwarg in Base.kwarg_decl(method) && return true
    end
    return false
end

function get_ad_type(solver::Solver)
    chunksize = solver.specialize ? nothing : 1
    return if solver.autodiff
        AutoForwardDiff(; chunksize, tag = :Ribasim)
    else
        AutoFiniteDiff()
    end
end

"""
A wrapper of a SciMLLinearSolveAlgorithm to dispatch on for the specialized Jacobian
matrix of Ribasim.
"""
struct RibasimLinearSolve{AType <: SciMLLinearSolveAlgorithm} <: SciMLLinearSolveAlgorithm
    algorithm::AType
    reduced_implicit_solve::Bool
end

LinearSolve.needs_concrete_A(alg::RibasimLinearSolve) = alg.reduced_implicit_solve ? false : needs_concrete_A(alg.algorithm)

"Create an OrdinaryDiffEqAlgorithm from solver config"
function algorithm(solver::Solver)::OrdinaryDiffEqAlgorithm
    kwargs = OrderedDict{Symbol, Any}()
    algotype = algorithms[solver.algorithm]

    if algotype <: OrdinaryDiffEqNewtonAdaptiveAlgorithm
        kwargs[:nlsolve] = NLNewton()
        if solver.sparse
            kwargs[:linsolve] = RibasimLinearSolve(
                KLUFactorization(; check_pattern = false),
                use_reduced_implicit_solve(solver),
            )
        else
            kwargs[:linsolve] = RibasimLinearSolve(
                LHLFactorization(),
                use_reduced_implicit_solve(solver),
            )
        end
    end

    if function_accepts_kwarg(algotype, :autodiff)
        kwargs[:autodiff] = get_ad_type(solver)
    end

    # The `step_limiter` passed to `init` only runs after a step is accepted. NordsieckBDF
    # builds its history from the state before that, so the next step would continue from
    # the unlimited state. Its own (deprecated) `step_limiter!` runs inside the step, before
    # the error estimate and the history update.
    if algotype <: NordsieckBDF
        kwargs[:step_limiter!] = Ribasim.limit_flow!
    end

    return algotype(; kwargs...)
end

"""
Whether to show the progress bar. The `RIBASIM_PROGRESS` environment variable takes precedence,
since whether a progress bar is useful depends on where the output goes. If it is not set,
the `[logging] progress` setting is used, defaulting to true.
"""
function show_progress(logging::Logging)::Bool
    default = something(logging.progress, true)
    return Base.get_bool_env("RIBASIM_PROGRESS", default; throw = true)::Bool
end

"""
Whether the reduced implicit solve is used. The `reduced_implicit_solve` setting is overruled
(without modifying the config) for algorithms that don't support it.
"""
function use_reduced_implicit_solve(solver::Solver)::Bool
    requested = solver.reduced_implicit_solve
    supported = (algorithms[solver.algorithm] <: OrdinaryDiffEqNewtonAdaptiveAlgorithm)
    return if isnothing(requested)
        supported
    elseif requested && !supported
        false
    else
        requested
    end
end

"The names of the algorithms that support the reduced implicit solve"
reduced_implicit_solve_algorithms()::Vector{String} = [
    name for (name, type) in algorithms if type <: OrdinaryDiffEqNewtonAdaptiveAlgorithm
]

"Convert the saveat Float64 from our Config to SciML's saveat"
function convert_saveat(saveat::Float64, t_end::Float64)::Union{Float64, Vector{Float64}}
    errors = false
    if iszero(saveat)
        # every step
        saveat = Float64[]
    elseif saveat == Inf
        # only the start and end
        saveat = [0.0, t_end]
    elseif isfinite(saveat)
        # every saveat seconds
        if saveat !== round(saveat)
            errors = true
            @error "A finite saveat must be an integer number of seconds." saveat
        end
    else
        errors = true
        @error "Invalid saveat" saveat
    end

    errors && error("Invalid saveat")
    return saveat
end

"Check whether the dt from our Config means adaptive timestepping"
function is_adaptive(dt::Union{Float64, Nothing})::Bool
    # In SciML dt represents the initial timestep if adaptive is true.
    # We don't support setting the initial timestep, so we need the adaptive flag.
    # The solver will give a clear error message if the algorithm is not adaptive.
    if isnothing(dt)
        # adaptive step size
        return true
    elseif 0 < dt < Inf
        # fixed step size
        return false
    else
        @error "Invalid dt" dt
        error("Invalid dt")
    end
end

end  # module
