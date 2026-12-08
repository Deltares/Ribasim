"""
    module Ribasim

Ribasim is a water resources model.
The computational core is implemented in Julia in the Ribasim package.
It is currently mainly designed to be used as an application.
To run a simulation from Julia, use [`Ribasim.run`](@ref).

For more granular access, see:
- [`Config`](@ref)
- [`Model`](@ref)
- [`solve!`](@ref)
- [`write_results`](@ref)
"""
module Ribasim

const RIBASIM_VERSION = "2026.2.0"

using PrecompileTools: @setup_workload, @compile_workload

# Requirements for automatic differentiation
using DifferentiationInterface:
    AutoSparse,
    Constant,
    Cache,
    prepare_jacobian,
    jacobian!,
    value_and_jacobian!,
    prepare_derivative,
    derivative!

using ForwardDiff: derivative as forward_diff

# Math functions that return NaN outside their domain instead of throwing.
import NaNMath

# Algorithms for solving ODEs.
using OrdinaryDiffEqCore:
    OrdinaryDiffEqCore,
    OrdinaryDiffEqAdaptiveImplicitAlgorithm,
    OrdinaryDiffEqImplicitAlgorithm,
    loopheader!,
    ODEIntegrator,
    get_current_isfsal,
    get_current_has_stiff_interpolation,
    OrdinaryDiffEqCache,
    jacobian_analysis!,
    get_EEst,
    error_estimate_residuals,
    residual_analysis!
using DiffEqBase: DiffEqBase, ODE_DEFAULT_NORM, Serial, Threaded, prepare_alg
using OrdinaryDiffEqDifferentiation:
    OrdinaryDiffEqDifferentiation, dolinsolve, jacobian2W!, do_newJW
using SciMLOperators: WOperator, MatrixOperator
import ADTypes
using ADTypes: AutoForwardDiff
import ForwardDiff
import OrdinaryDiffEqBDF

# Interface for defining and solving the ODE problem of the physical layer.
using SciMLBase:
    SciMLBase,
    init,
    derivative_discontinuity!,
    check_error!,
    successful_retcode,
    CallbackSet,
    DiscreteCallback,
    ODEFunction,
    ODEProblem,
    get_du,
    get_du!,
    get_proposed_dt,
    add_tstop!,
    has_tstop,
    first_tstop,
    DEIntegrator,
    FullSpecialize,
    NoSpecialize,
    SciMLOperators,
    AbstractSciMLOperator,
    LinearProblem,
    LinearSolution

# Linear Solves
using LinearSolve: AbstractDenseFactorization

# Automatically detecting the sparsity pattern of the Jacobian of water_balance!
# through operator overloading
using SparseConnectivityTracer: GradientTracer, TracerSparsityDetector
using SparseMatrixColorings: GreedyColoringAlgorithm, sparsity_pattern

# For efficient sparse computations
using SparseArrays: SparseMatrixCSC, sparse, spzeros, nonzeros, nzrange, rowvals, findnz

# Linear algebra
using LinearAlgebra: LinearAlgebra, I, mul!, UniformScaling, dot
using LinearSolve:
    OperatorAssumptions, NonstructuralZeros, KLUFactorization, LinearAliasSpecifier

# Interpolation functionality, used for e.g.
# basin profiles and TabulatedRatingCurve. See also the node
# references in the docs.
using DataInterpolations:
    ConstantInterpolation,
    LinearInterpolation,
    PCHIPInterpolation,
    CubicHermiteSpline,
    SmoothedConstantInterpolation,
    LinearInterpolationIntInv,
    invert_integral,
    get_transition_ts,
    derivative,
    integral,
    AbstractInterpolation,
    ExtrapolationType
using DataInterpolations.ExtrapolationType:
    Constant as ConstantExtrapolation, Periodic, Linear
using FindFirstFunctions: SearchProperties

# Modeling language for Mathematical Optimization.
# Used for allocation, see the docs: https://ribasim.org/dev/allocation.html
import JuMP
# The optimization backend of JuMP.
import HiGHS
# Analyze infeasibilities and numerical properties
import MathOptAnalyzer

# The BMI is a standard for interacting with a Ribasim model,
# see the docs: https://ribasim.org/dev/bmi.html
import BasicModelInterface as BMI

using DelimitedFiles: writedlm

# Reading GeoPackage files, which are SQLite databases with spatial data
using SQLite: SQLite, DB, Query, esc_id
using DBInterface: execute, prepare

# Logging to both the console and a file
using Logging: with_logger, @logmsg, LogLevel, AbstractLogger, Debug, current_logger
using LoggingExtras:
    LoggingExtras, FileLogger, TeeLogger, MinLevelLogger, EarlyFilteredLogger
using TerminalLoggers: TerminalLogger

# Date and time handling; externally we use the proleptic Gregorian calendar,
# internally we use a Float64; seconds since the start of the simulation.
using Dates: Dates, DateTime, Millisecond, @dateformat_str, canonicalize, now

# Callbacks are used to trigger function calls at specific points in the simulation.
# E.g. after each timestep for discrete control,
# or at each saveat for saving storage and flow results.
using DiffEqCallbacks:
    FunctionCallingCallback, PresetTimeCallback, SavedValues, SavingCallback

# The network defined by the Node and Link table is converted to a graph internally.
using Graphs:
    DiGraph, edges, inneighbors, outneighbors, induced_subgraph, is_connected, rem_vertex!
# Convenience functionality built on top of Graphs. Used to store e.g. node and edge metadata
# alongside the graph. Extra metadata is stored in a NamedTuple retrieved as graph[].
using MetaGraphsNext:
    MetaGraphsNext,
    MetaGraph,
    label_for,
    code_for,
    labels,
    outneighbor_labels,
    inneighbor_labels

# Improved enumeration type compared to Base, used for e.g. node types.
using EnumX: EnumX, @enumx

# Easily change an immutable field of an object.
using Accessors: @set, @reset

# Iteration utilities, used to partition and group tables.
import IterTools

# Tables interface that works with SQLite tables.
using Tables: Tables, AbstractRow, columntable

# Wrapper around a vector of structs to easily retrieve the same field from all elements.
using StructArrays: StructVector, LazyRows, foreachfield

# OrderedSet is used to store the order of the substances in the network.
# OrderedDict is used to store the order of the sources in a subnetwork.
using DataStructures: OrderedSet, OrderedDict, counter, inc!

# NCDatasets and CommonDataModel are used to read and write NetCDF files.
using NCDatasets: NCDatasets, NCDataset, defDim, defVar, dimnames, CFVariable

using Base.Threads: nthreads

include("cvectors.jl")
using .CVectors:
    CVector,
    getaxes,
    getdata,
    cvector_axes_type,
    cvector_axes_from_lengths,
    cvector_from_axes,
    concatenate_axes
include("schema.jl")
include("config.jl")
using .config
include("threading.jl")
include("parameter.jl")
include("validation.jl")
include("formulate_flows.jl")
include("solve.jl")
include("limit_flow.jl")
include("logo.jl")
include("logging.jl")
include("allocation_util.jl")
include("allocation_init.jl")
include("allocation_optim.jl")
include("allocation_lp.jl")
include("allocation_lp_values.jl")
include("allocation_lp_solve.jl")
include("allocation_lp_optimize.jl")
include("allocation_lp_update.jl")
include("allocation_lp_results.jl")
include("allocation_lp_analysis.jl")
include("util.jl")
include("graph.jl")
include("control_order.jl")
include("model.jl")
include("timestepping.jl")
include("read.jl")
include("write.jl")
include("bmi.jl")
include("callback.jl")
include("concentration.jl")
include("main.jl")

"""
The test models that run in the precompile workload. Code compiled while running them is
cached, and reused for other models. The first two combine many test models, to cover all
node types, input tables and allocation demand types.
"""
const PRECOMPILE_WORKLOAD_MODELS = (
    "precompile_workload",
    "precompile_workload_allocation",
    "medium_primary_secondary_network",
)

@setup_workload begin
    # Binary builds set this to the directory with the test models, to require the workload;
    # regular package use keeps it optional.
    testmodels_dir = get(ENV, "RIBASIM_PRECOMPILE_WORKLOAD", nothing)
    required = !isnothing(testmodels_dir)
    if !required
        testmodels_dir = normpath(@__DIR__, "../../generated_testmodels")
    end
    toml_paths = [
        joinpath(testmodels_dir, name, "ribasim.toml") for name in PRECOMPILE_WORKLOAD_MODELS
    ]
    missing_paths = filter(!isfile, toml_paths)
    if required && !isempty(missing_paths)
        error("Ribasim precompile workload not found at $missing_paths")
    end
    @compile_workload begin
        for toml_path in setdiff(toml_paths, missing_paths)
            main(toml_path)
        end
    end
end

end  # module Ribasim
