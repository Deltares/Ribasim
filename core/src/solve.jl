###
##### Jacobian evaluation cache
###

# DifferentiationInterface requires a single input vector for Jacobian computation
const flow_input_components = (
    :storage_uplink,
    :storage_downlink,
    :pid_integral,
    :continuous_control_compound,
)
const FlowInputTuple = NamedTuple{
    flow_input_components,
    Tuple{
        FlowTuple,
        FlowTuple,
        UnitRange{Int},
        UnitRange{Int},
    },
}
const FlowInputCVector{T} = CVector{T, Vector{T}, FlowInputTuple}

const continuous_control_input_components = (:storage, :flow)
const ContinuousControlInputTuple = NamedTuple{continuous_control_input_components, Tuple{UnitRange{Int}, FlowTuple}}
const ContinuousControlInputCVector{T} = CVector{T, Vector{T}, ContinuousControlInputTuple}

"""
Data related to the Jacobian of a some function `f` which is part of `water_balance`.

 - input: The input vector of the function `f`
 - ranges: The ranges of the input
 - jac: The data of the Jacobian itself, either sparse or dense
 - jac_func!: The function which updates `jac` at the time `t[]`
 - t: The time at which `jac_func!` evaluates `f`
"""
@kwdef struct SubJacobian{I, R, M <: AbstractMatrix{Float64}}
    input::I
    ranges::R = CVector(collect(eachindex(input)), getaxes(input))
    jac::M
    # Called dynamically, so that all models share the same types. Without arguments and
    # return value such a call doesn't allocate.
    jac_func!::Function
    t::Base.RefValue{Float64} = Ref(0.0)
end

"Update `sub.jac` at time `t`."
function evaluate!(sub::SubJacobian, t::Float64)::Nothing
    sub.t[] = t
    sub.jac_func!()
    return nothing
end

"""
Prepare the Jacobian of `f!(output, input, t)` with respect to `input`, either sparse or dense.
If `with_value`, evaluating it also computes `output`.
"""
function SubJacobian(
        f!::F,
        output::AbstractVector,
        input::AbstractVector,
        backend_jac,
        p::Parameters,
        sparse::Bool;
        with_value::Bool = false,
    ) where {F}
    t = Ref(0.0)
    prep = @with_flags :ad_active p prepare_jacobian(f!, output, backend_jac, input, Constant(t[]))
    jac = sparse ? prep.sparsity * 1.0 : zeros(length(output), length(input))
    jac_func! = if with_value
        function ()
            @with_flags :ad_active p value_and_jacobian!(f!, output, jac, prep, backend_jac, input, Constant(t[]))
            return nothing
        end
    else
        function ()
            @with_flags :ad_active p jacobian!(f!, output, jac, prep, backend_jac, input, Constant(t[]))
            return nothing
        end
    end
    return SubJacobian(; input, jac, jac_func!, t)
end

"""
Cache for evaluating the lazy Ribasim Jacobian. For more details
see the RibasmimJacobian docstring.
"""
@kwdef struct RibasimJacobianEvaluationCache{M <: AbstractMatrix{Float64}}
    # Cached flows used for continuous control input
    du_cache::RibasimStateCVector{Float64}
    # Jacobian of mapping (storage_uplink, storage_downlink, pid_integral, continuous_control_compound) -> (flow, pid_error)
    jac_flow::SubJacobian{FlowInputCVector{Float64}, FlowInputCVector{Int}, M}
    # Jacobian of mapping (storage, flow) -> continuous_control_compound, where the flows are those before
    # the Junction subgraphs. With routed Junction nodes the rows of the compound variables come after
    # the rows of the flows in the Junction subgraphs they are computed from, which are not used.
    jac_continuous_control::SubJacobian{ContinuousControlInputCVector{Float64}, ContinuousControlInputCVector{Int}, M}
    # Jacobian of mapping flow -> Junction subnetwork flow
    jac_junction::SubJacobian{FlowCVector{Float64}, FlowCVector{Int}, M}
end

function RibasimJacobianEvaluationCache(p::Parameters, solver::Solver)
    (; p_independent) = p
    (; flow_ranges, basin, pid_control, continuous_control, u_prev_saveat) = p_independent
    du = zero(u_prev_saveat)

    backend = get_ad_type(solver)
    # The default NoColoringAlgorithm gives each column its own color
    backend_jac = solver.sparse ?
        AutoSparse(
            backend;
            sparsity_detector = TracerSparsityDetector(),
            coloring_algorithm = GreedyColoringAlgorithm(),
        ) : backend
    sub_jacobian_args = (backend_jac, p, solver.sparse)

    ###
    #### jac_flow
    ###

    flow_input_axes = concatenate_axes(
        (
            storage_uplink = flow_ranges,
            storage_downlink = flow_ranges,
            pid_integral = 1:length(pid_control),
            continuous_control_compound = 1:length(continuous_control),
        )
    )
    flow_input = cvector_from_axes(flow_input_axes)

    # The flow formulation of water_balance!, where the inputs are not computed from the state
    # but are the input of the Jacobian, and without the final Junction flows (see jac_junction)
    function formulate_flows_closure!(du, flow_input, t)
        check_new_t!(p, t)
        set_current_boundary_flow_rate!(p_independent.flow_boundary, p, t)
        du .= 0.0

        (; storage_uplink, storage_downlink, continuous_control_compound, pid_integral) = flow_input
        formulate_uncontrolled_flows!(du, storage_uplink, storage_downlink, p, t)
        formulate_controlled_flows!(
            du, storage_uplink, storage_downlink, continuous_control_compound, pid_integral, p, t
        )
        return nothing
    end

    # Also compute the value to cache the flows for the ContinuousControl input
    jac_flow = SubJacobian(formulate_flows_closure!, du, flow_input, sub_jacobian_args...; with_value = true)

    ###
    #### jac_continuous_control
    ###

    continuous_control_input_axes = concatenate_axes((; storage = 1:length(basin), flow = flow_ranges))
    continuous_control_input = cvector_from_axes(continuous_control_input_axes)
    # The compound variables can depend on the flows in the Junction subgraphs. These are computed
    # from the input flows first, so that the compound variables are differentiated with respect to
    # the flows that enter the subgraphs. They are part of the output, before the compound variables,
    # so that they have the element type of the input. Without routed Junction nodes this part is empty.
    has_flow_output = !isempty(p_independent.junction.routed_ids) && !isempty(continuous_control.node_id)
    continuous_control_output_axes = concatenate_axes(
        (;
            flow = has_flow_output ? flow_ranges : CVectors.empty_axes(typeof(flow_ranges)),
            compound = 1:length(continuous_control),
        )
    )
    # Separate buffer so the compound variables cached by water_balance! are not overwritten
    continuous_control_output = zero(cvector_from_axes(continuous_control_output_axes))

    function continuous_control_closure!(continuous_control_output, continuous_control_input, t)
        flow = if has_flow_output
            formulate_junction_flow!(
                continuous_control_output.flow, p, t; flow_in = continuous_control_input.flow
            )
            continuous_control_output.flow
        else
            continuous_control_input.flow
        end
        compute_continuous_control_compound_variables!(
            continuous_control_output.compound, continuous_control_input.storage, flow, p, t
        )
        return nothing
    end

    jac_continuous_control = SubJacobian(
        continuous_control_closure!, continuous_control_output, continuous_control_input, sub_jacobian_args...
    )

    ###
    #### jac_junction
    ###

    non_junction_flow = cvector_from_axes(p_independent.flow_ranges)
    junction_flow = zero(non_junction_flow)

    function junction_closure!(junction_flow, non_junction_flow, t)
        formulate_junction_flow!(junction_flow, p, t; flow_in = non_junction_flow)
        return nothing
    end

    jac_junction = if isempty(p_independent.junction.routed_ids)
        # Without routed Junction nodes K is the identity and is never evaluated, see `has_routed_junctions`
        SubJacobian(;
            input = non_junction_flow,
            jac = solver.sparse ? spzeros(0, 0) : zeros(0, 0),
            jac_func! = Returns(nothing),
        )
    else
        SubJacobian(junction_closure!, junction_flow, non_junction_flow, sub_jacobian_args...)
    end

    return RibasimJacobianEvaluationCache(;
        du_cache = du,
        jac_flow,
        jac_continuous_control,
        jac_junction
    )
end

###
##### Total derivatives of the compound variables
###

"""
Per row in `rows` the (column, value index) of the stored entries of that row of `A`, where the
value index is into `nonzeros(A)` for a sparse matrix and a linear index for a dense matrix.
The sparsity pattern of the Jacobians is fixed, so these stay valid when the values change.
"""
function row_entries(A::SparseMatrixCSC, rows)::Dict{Int, Vector{Tuple{Int, Int}}}
    entries = Dict(row => Tuple{Int, Int}[] for row in rows)
    row_vals = rowvals(A)
    for col in axes(A, 2), k in nzrange(A, col)
        row_entries = get(entries, row_vals[k], nothing)
        isnothing(row_entries) || push!(row_entries, (col, k))
    end
    return entries
end

function row_entries(A::AbstractMatrix, rows)::Dict{Int, Vector{Tuple{Int, Int}}}
    linear_indices = LinearIndices(A)
    return Dict(row => [(col, linear_indices[row, col]) for col in axes(A, 2)] for row in rows)
end

stored_value(A::SparseMatrixCSC, k::Int) = nonzeros(A)[k]
stored_value(A::AbstractMatrix, k::Int) = A[k]

"A dense vector with the list of the indices that were added to, to collect a sparse result."
struct SparseAccumulator
    values::Vector{Float64}
    touched::Vector{Bool}
    indices::Vector{Int}
end

SparseAccumulator(n::Int) = SparseAccumulator(zeros(n), fill(false, n), Int[])

function add!(acc::SparseAccumulator, idx::Int, value::Float64)::Nothing
    if !acc.touched[idx]
        acc.touched[idx] = true
        push!(acc.indices, idx)
    end
    acc.values[idx] += value
    return nothing
end

"Move the accumulated (index, value) entries into `out` and reset the accumulator."
function collect!(out::Vector{Tuple{Int, Float64}}, acc::SparseAccumulator)::Nothing
    empty!(out)
    for idx in sort!(acc.indices)
        push!(out, (idx, acc.values[idx]))
        acc.values[idx] = 0.0
        acc.touched[idx] = false
    end
    empty!(acc.indices)
    return nothing
end

"""
The total derivatives of the ContinuousControl compound variables with respect to the Basin
storages and the PID integral states. A compound variable can listen to a flow that depends on
other compound variables or on PID integrals (chained control), so these follow from the
compound variables of earlier levels in `control_order`, see `update_compound_derivatives!`.

The entries are those of the sparsity patterns of the Jacobians, also when their value is 0, so
that the sparsity pattern of the inner linear system is the same for every Jacobian.

- ∂storage, ∂pid_integral: per compound variable the (Basin index, derivative) and
  (PidControl index, derivative) entries
- compound_row_entries: per compound variable the stored entries of its row of
  `cache.jac_continuous_control.jac`, see `row_entries`
- flow_row_entries: per flow that a compound variable depends on the stored entries of its row
  of `cache.jac_flow.jac`
"""
struct CompoundDerivatives
    ∂storage::Vector{Vector{Tuple{Int, Float64}}}
    ∂pid_integral::Vector{Vector{Tuple{Int, Float64}}}
    compound_row_entries::Vector{Vector{Tuple{Int, Int}}}
    flow_row_entries::Dict{Int, Vector{Tuple{Int, Int}}}
    storage_acc::SparseAccumulator
    pid_integral_acc::SparseAccumulator
end

function CompoundDerivatives(
        cache::RibasimJacobianEvaluationCache,
        p_independent::ParametersIndependent,
    )::CompoundDerivatives
    (; jac_continuous_control) = cache
    n_continuous_control = length(p_independent.continuous_control.node_id)
    ∂c_∂input = jac_continuous_control.jac
    # The rows of the compound variables come last, see `RibasimJacobianEvaluationCache`
    row_offset = size(∂c_∂input, 1) - n_continuous_control
    compound_entries = row_entries(∂c_∂input, row_offset .+ (1:n_continuous_control))
    compound_row_entries = [compound_entries[row_offset + cc_idx] for cc_idx in 1:n_continuous_control]

    # The flows the compound variables depend on, which come after the storages in the input
    n_storage_input = length(jac_continuous_control.ranges.storage)
    listened_flow_idxs = Set{Int}()
    for entries in compound_row_entries, (col, _) in entries
        col > n_storage_input && push!(listened_flow_idxs, col - n_storage_input)
    end

    derivatives = CompoundDerivatives(
        [Tuple{Int, Float64}[] for _ in 1:n_continuous_control],
        [Tuple{Int, Float64}[] for _ in 1:n_continuous_control],
        compound_row_entries,
        row_entries(cache.jac_flow.jac, listened_flow_idxs),
        SparseAccumulator(length(p_independent.basin.node_id)),
        SparseAccumulator(length(p_independent.pid_control.node_id)),
    )
    # Before the first evaluation the sparse Jacobians hold their sparsity pattern, so this
    # gives all entries
    update_compound_derivatives!(derivatives, cache, p_independent)
    return derivatives
end

"""
Compute the total derivatives of the compound variables, in the order of `control_order`:

dc_m/dS = ∂c_m/∂S + Σ_k ∂c_m/∂q_k * dq_k/dS,
dq_k/dS = ∂q_k/∂storage_uplink * P_up + ∂q_k/∂storage_downlink * P_down + Σ_m' ∂q_k/∂c_m' * dc_m'/dS,

and in the same way with respect to the PID integrals, where dq_k/dI also has ∂q_k/∂pid_integral.
The compound variables c_m' that a listened flow q_k depends on are in earlier levels. The listened
flows are those that enter the Junction subgraphs, see `RibasimJacobianEvaluationCache`.
"""
function update_compound_derivatives!(
        derivatives::CompoundDerivatives,
        cache::RibasimJacobianEvaluationCache,
        p_independent::ParametersIndependent,
    )::Nothing
    (; ∂storage, ∂pid_integral, compound_row_entries, flow_row_entries, storage_acc, pid_integral_acc) =
        derivatives
    (; jac_flow, jac_continuous_control) = cache
    (; inflow_id, downlink_level_id, control_order) = p_independent
    ∂c_∂input = jac_continuous_control.jac
    ∂q_∂v = jac_flow.jac
    ranges = jac_flow.ranges
    n_storage_input = length(jac_continuous_control.ranges.storage)

    # The columns of ∂q_∂v are in the contiguous blocks of `flow_input_components`
    col_range(cols) = isempty(cols) ? (1:0) : (first(cols):last(cols))
    uplink_cols = col_range(ranges.storage_uplink)
    downlink_cols = col_range(ranges.storage_downlink)
    pid_cols = col_range(ranges.pid_integral)
    compound_cols = col_range(ranges.continuous_control_compound)

    for level in control_order, cc_idx in level.compound_idx
        for (col, k) in compound_row_entries[cc_idx]
            ∂c_∂input_val = stored_value(∂c_∂input, k)
            if col <= n_storage_input
                add!(storage_acc, col, ∂c_∂input_val)
                continue
            end
            for (v_col, v_k) in flow_row_entries[col - n_storage_input]
                val = ∂c_∂input_val * stored_value(∂q_∂v, v_k)
                if v_col in uplink_cols
                    basin_id = inflow_id[v_col - first(uplink_cols) + 1]
                    basin_id.is_basin && add!(storage_acc, basin_id.idx, val)
                elseif v_col in downlink_cols
                    basin_id = downlink_level_id[v_col - first(downlink_cols) + 1]
                    basin_id.is_basin && add!(storage_acc, basin_id.idx, val)
                elseif v_col in pid_cols
                    add!(pid_integral_acc, v_col - first(pid_cols) + 1, val)
                else
                    # A compound variable of an earlier level
                    upstream_cc_idx = v_col - first(compound_cols) + 1
                    for (basin_idx, d) in ∂storage[upstream_cc_idx]
                        add!(storage_acc, basin_idx, val * d)
                    end
                    for (pid_idx, d) in ∂pid_integral[upstream_cc_idx]
                        add!(pid_integral_acc, pid_idx, val * d)
                    end
                end
            end
        end
        collect!(∂storage[cc_idx], storage_acc)
        collect!(∂pid_integral[cc_idx], pid_integral_acc)
    end
    return nothing
end

###
##### Jacobian
###

"""
Unraveled representation of the Ribasim Jacobian. More precisely:

The rhs of the ODE problem is composed of:
- Computing storages from cumulative flows: S = M * u (via the incidence matrix M)
- Computing levels and areas from the storages
- Computing flows from the levels and areas
- Computing continuously controlled variables via ContinuousControl and PidControl
- Computing Continuously controlled flows (both ContinuousControl and PidControl)
- Computing the Junction flows as the function of the input flows

The full Jacobian is of the form

J = [∂q_∂Q ∂q_I]
    [∂e_Q     0]

### ∂q_∂Q

Within the solve, The Jacobian is formulated as a function of v = (storage_uplink, storage_downlink, pid_integral, continuous_control_compound), where:
- storage_uplink is the storage uplink per cumulative flow state
- storage_downlink is the storage downlink per cumulative flow state
- pid_integral is the value of the PID error integral per PIDControl node
- continuous_control_compound is the compound_variable value per ContinuousControl node

This means that the computed Jacobian has the following structure:

∂flow_∂flow_input = [ ∂q_∂storage_uplink ∂q_∂storage_downlink ∂q_∂pid_integral ∂q_∂continuous_control_compound ]

This relates to the Jacobian of water_balance! as follows:

 ∂q_∂Q = ∂q_∂v * ∂v_∂Q
       = ∂q_∂storage_uplink * ∂storage_uplink_∂Q +
         ∂q_∂storage_downlink * ∂storage_downlink_∂Q +
         ∂q_∂pid_integral * ∂pid_integral_∂Q +
         ∂q_∂continuous_control_compound * ∂continuous_control_compound_∂Q

Here:
- ∂q_∂storage_uplink and ∂q_∂storage_downlink are diagonal matrices, except for the rows of flows
  controlled by PidControl with a derivative term, which depend on all flows of the listened Basin
- ∂q_∂pid_integral and ∂q_∂continuous_control_compound have a maximum of one nonzero per row for those flows which are PID controlled
  or continuously controlled respectively
- ∂storage_uplink_∂Q and ∂storage_downlink_∂Q are constant sparse matrices with non-zero entries -1, 1.

The reason we do this is because of sparse matrix coloring (https://github.com/JuliaDiff/SparseMatrixColorings.jl);
this formulation requires far fewer right hand side calls in the Jacobian computation than the standard way.

### Junction
If there are routed Junction nodes (with rows in `Junction / static`) there is another step at the end of `water_balance!`, which computes the flows
in the Junction subgraphs (the `junction` flow component and the UserDemand flows in the subgraphs) as a function of
the other flows. Call the flows from the above `q_np` (non-Junction), then all flows are

q = K * q_np,    K = ∂q_∂q_np (`cache.jac_junction.jac`)

where K is the identity for the flows that are not computed in the Junction subgraphs. As such, we obtain

∂q_∂Q = K * ∂q_np_∂Q,    ∂q_∂pid_integral = K * ∂q_np_∂pid_integral

where ∂q_np_∂Q is equivalent to ∂q_∂Q in the above. The incidence matrix M is defined for all flows, including the flows
over the links in the Junction subgraphs, so the reduced linear solve only has the extra factor K, see `dolinsolve`.
Without routed Junction nodes K is the identity, and it is not evaluated.

A mutable struct with only const fields, like [`ParametersIndependent`](@ref).
"""
@kwdef mutable struct RibasimJacobian{
        C <: RibasimJacobianEvaluationCache,
        PI <: ParametersIndependent,
    } <: AbstractSciMLOperator{Float64}
    # Cache for evaluating the Jacobian
    const cache::C
    const p_independent::PI
    const n_basin::Int = length(p_independent.basin.node_id)
    const n_pid::Int = length(p_independent.pid_control.node_id)
    # J_inner_local represents the most expensive part of the inner linear solve,
    # namely the local dependence of flows on storages
    const J_inner_local::SparseMatrixCSC{Float64, Int} = spzeros(n_basin, n_basin)
    # The area of PID controlled Basins
    const area_pid_controlled::Vector{Float64} = zeros(n_pid)
    # Work vector for the flows before applying the Junction Jacobian in the linear solve
    const flow_buffer::FlowCVector{Float64} = cvector_from_axes(p_independent.flow_ranges)
    # The total derivatives of the ContinuousControl compound variables
    const compound_derivatives::CompoundDerivatives = CompoundDerivatives(cache, p_independent)
end

"Whether the model has routed Junction nodes, which are the reason for the flows to depend on each other."
has_routed_junctions(J::RibasimJacobian)::Bool = !isempty(J.p_independent.junction.routed_ids)

# SciMLOperators interface
SciMLOperators.isconstant(::RibasimJacobian) = false
SciMLOperators.issquare(::RibasimJacobian) = true
SciMLOperators.islinear(::RibasimJacobian) = true
SciMLOperators.isconvertible(::RibasimJacobian) = false
SciMLOperators.has_mul!(::RibasimJacobian) = true

Base.size(J::RibasimJacobian, ::Integer) = length(J.p_independent.u_prev_saveat)
Base.size(J::RibasimJacobian) = (size(J, 1), size(J, 2))
Base.deepcopy(J::RibasimJacobian) = J # Copying is never needed and is slow


function SciMLOperators.update_coefficients!(
        J::RibasimJacobian,
        u::RibasimStateCVector,
        p::Parameters,
        t::Number,
    )
    (; cache, area_pid_controlled, n_pid) = J
    (; du_cache, jac_flow, jac_continuous_control, jac_junction) = cache
    flow_input = jac_flow.input
    (; storage_uplink, storage_downlink) = flow_input
    (; p_independent, p_mutable, current_basin_properties) = p
    (; pid_control, basin) = p_independent

    !p_mutable.refresh_jac && return nothing

    # Prepare computing cumulative flow derivatives
    set_current_storage!(p, u.flow, t)
    set_uplink_downlink_storage!(
        storage_uplink,
        storage_downlink,
        current_basin_properties.current_storage,
        p_independent
    )
    check_new_t!(p, t)
    jac_flow.input.pid_integral .= u.pid_integral
    # Cached by the last water_balance! call
    jac_flow.input.continuous_control_compound .=
        p_independent.continuous_control.continuous_control_compound_variables

    # Compute derivatives
    evaluate!(jac_flow, t)

    # Area of PID controlled Basins
    for pid_idx in 1:n_pid
        listen_node_id = pid_control.listen_node_id[pid_idx]
        storage = current_basin_properties.current_storage[listen_node_id.idx]
        level = basin.storage_to_level[listen_node_id.idx](storage)
        area_pid_controlled[pid_idx] = basin.level_to_area[listen_node_id.idx](level)
    end

    # Compute Jacobian of the ContinuousControl output w.r.t. the input
    jac_continuous_control.input.storage .= current_basin_properties.current_storage
    jac_continuous_control.input.flow .= du_cache.flow
    evaluate!(jac_continuous_control, t)
    update_compound_derivatives!(J.compound_derivatives, cache, p_independent)

    # Compute the Junction Jacobian at the flows cached by evaluating jac_flow
    if has_routed_junctions(J)
        jac_junction.input .= du_cache.flow
        evaluate!(jac_junction, t)
    end

    # Compute local part of the reduced linear solve Jacobian
    update_J_inner_local!(J)

    # Evaluate only once per Newton solve, at the predictor, never at a diverging iterate
    p_mutable.refresh_jac = false
    p_mutable.jac_version += 1

    return nothing
end

"""
Call `f(row, val)` for the structural nonzeros of a sparse matrix column,
or the nonzero entries of a dense matrix column.
"""
@inline function foreach_column_entry(f::F, A::SparseMatrixCSC, col::Int) where {F}
    rows = rowvals(A)
    vals = nonzeros(A)
    for k in nzrange(A, col)
        f(rows[k], vals[k])
    end
    return nothing
end

@inline function foreach_column_entry(f::F, A::AbstractMatrix, col::Int) where {F}
    for row in axes(A, 1)
        val = A[row, col]
        iszero(val) || f(row, val)
    end
    return nothing
end

"""
Call `f(flow_idx, basin_idx, ∂q_∂storage)` for each contribution to ∂q_∂storage, the dependence of the
flows on the Basin storages (excluding the dependence via the PID integral states):

∂q_∂storage = ∂q_∂storage_uplink * ∂storage_uplink_∂storage +
              ∂q_∂storage_downlink * ∂storage_downlink_∂storage +
              ∂q_∂continuous_control_compound * ∂continuous_control_compound_∂storage

∂q_∂storage_uplink and ∂q_∂storage_downlink are not necessarily diagonal, e.g. the derivative term of PID control
depends on all flows of the listened Basin. ∂continuous_control_compound_∂storage is the total derivative, which
includes the dependence of the listened flows on other compound variables, see `update_compound_derivatives!`.
"""
function foreach_∂flow_∂storage(f::F, J::RibasimJacobian) where {F}
    (; p_independent, cache, compound_derivatives) = J
    (; jac_flow) = cache
    flow_input_ranges = jac_flow.ranges
    ∂flow_∂flow_input = jac_flow.jac

    (; inflow_id, downlink_level_id) = p_independent
    n_flow = length(inflow_id)

    # Dependence via the up- and downlink storages
    function foreach_storage_dependence(storage_input_range, storage_node_id)
        for (storage_flow_idx, col) in enumerate(storage_input_range)
            basin_id = storage_node_id[storage_flow_idx]
            basin_id.is_basin || continue
            foreach_column_entry(∂flow_∂flow_input, col) do flow_idx, val
                flow_idx <= n_flow && f(flow_idx, basin_id.idx, val)
            end
        end
        return nothing
    end
    foreach_storage_dependence(flow_input_ranges.storage_uplink, inflow_id)
    foreach_storage_dependence(flow_input_ranges.storage_downlink, downlink_level_id)

    # Dependence via the ContinuousControl compound variables
    foreach_∂flow_∂compound(J, compound_derivatives.∂storage) do flow_idx, basin_idx, val
        f(flow_idx, basin_idx, val)
    end
    return nothing
end

"""
Call `f(flow_idx, idx, ∂q_∂c * dc_∂x)` for each flow that depends on a compound variable c, and
each entry (idx, dc_∂x) of the total derivative of c in `compound_∂x` (per compound variable).
"""
@inline function foreach_∂flow_∂compound(
        f::F,
        J::RibasimJacobian,
        compound_∂x::Vector{Vector{Tuple{Int, Float64}}},
    ) where {F}
    (; jac_flow) = J.cache
    ∂flow_∂flow_input = jac_flow.jac
    n_flow = length(J.p_independent.inflow_id)
    for (cc_idx, col) in enumerate(jac_flow.ranges.continuous_control_compound)
        entries = compound_∂x[cc_idx]
        isempty(entries) && continue
        foreach_column_entry(∂flow_∂flow_input, col) do flow_idx, val
            flow_idx <= n_flow || return
            for (idx, ∂c_∂x) in entries
                f(flow_idx, idx, val * ∂c_∂x)
            end
        end
    end
    return nothing
end

"""
Call `f(flow_idx, pid_idx, ∂q_∂pid_integral)` for each dependence of a flow on a PID integral state,
directly or via a compound variable that listens to a flow controlled by PidControl.
"""
function foreach_∂flow_∂pid_integral(f::F, J::RibasimJacobian) where {F}
    (; p_independent, cache, compound_derivatives) = J
    (; jac_flow) = cache
    flow_input_ranges = jac_flow.ranges
    ∂flow_∂flow_input = jac_flow.jac
    n_flow = length(p_independent.inflow_id)

    for (pid_idx, col) in enumerate(flow_input_ranges.pid_integral)
        foreach_column_entry(∂flow_∂flow_input, col) do flow_idx, val
            flow_idx <= n_flow && f(flow_idx, pid_idx, val)
        end
    end
    foreach_∂flow_∂compound(J, compound_derivatives.∂pid_integral) do flow_idx, pid_idx, val
        f(flow_idx, pid_idx, val)
    end
    return nothing
end

"""
Call `f(flow_idx_all, ∂q_all_∂q_np)` for the flows that depend on the flow `flow_idx` computed
before the Junction subgraphs, i.e. the nonzeros of column `flow_idx` of K, see `RibasimJacobian`.
Without routed Junction nodes K is the identity.
"""
@inline function foreach_∂flow_∂flow_np(f::F, J::RibasimJacobian, flow_idx::Int) where {F}
    if has_routed_junctions(J)
        foreach_column_entry(f, J.cache.jac_junction.jac, flow_idx)
    else
        f(flow_idx, 1.0)
    end
    return nothing
end

"""
Compute J_inner_local = M * K * ∂q_np_∂storage, see `foreach_∂flow_∂storage`.
If `structural`, all contributions are set to 1.0 to initialize the sparsity pattern.
"""
function update_J_inner_local!(J::RibasimJacobian; structural::Bool = false)
    (; p_independent, J_inner_local) = J
    zero_entries!(J_inner_local)
    foreach_∂flow_∂storage(J) do flow_idx, basin_idx, ∂q_np_∂storage
        foreach_∂flow_∂flow_np(J, flow_idx) do flow_idx_all, ∂q_all_∂q_np
            add_flow_contribution!(
                J_inner_local,
                p_independent,
                flow_idx_all,
                basin_idx,
                structural ? 1.0 : ∂q_all_∂q_np * ∂q_np_∂storage;
                structural,
            )
        end
    end
    return nothing
end

"Set all stored entries of A to zero, keeping the sparsity pattern of a sparse matrix."
zero_entries!(A::SparseMatrixCSC) = fill!(nonzeros(A), 0.0)
zero_entries!(A::AbstractMatrix) = fill!(A, 0.0)

"""
Add `value` to the entry (row, col) of A. The entry is found by scanning the column: the columns
of the inner Jacobian are short, so this is faster than `A[row, col] += value`, which searches the
column twice. If the entry is not stored, or `structural`, it is added to the sparsity pattern.

With sparse Jacobians (`solver.sparse = true`) the entries are in the sparsity pattern set up at
initialization, which must stay the same for the sparse factorization of J_inner. With dense
Jacobians there is no sparsity pattern to set it up from, but then J_inner is dense, and the
pattern of the sparse J_inner_local can grow.
"""
@inline function add_to_entry!(
        A::SparseMatrixCSC{Float64},
        row::Int,
        col::Int,
        value::Float64,
        structural::Bool,
    )::Nothing
    if !structural
        rows = rowvals(A)
        for k in nzrange(A, col)
            if rows[k] == row
                nonzeros(A)[k] += value
                return nothing
            end
        end
    end
    A[row, col] += value
    return nothing
end

@inline function add_to_entry!(
        A::AbstractMatrix{Float64}, row::Int, col::Int, value::Float64, ::Bool
    )::Nothing
    A[row, col] += value
    return nothing
end

"""
Add the sparse matrix B to A, where the sparsity pattern of B is part of that of A. Both patterns
are sorted per column, so the columns are walked side by side.
"""
function add_sparse!(A::SparseMatrixCSC{Float64}, B::SparseMatrixCSC{Float64}; structural::Bool = false)::Nothing
    A_rows, A_vals = rowvals(A), nonzeros(A)
    B_rows, B_vals = rowvals(B), nonzeros(B)
    if structural
        # Contributions to B can cancel, but the entry is still structurally nonzero
        for col in axes(B, 2), k_B in nzrange(B, col)
            A[B_rows[k_B], col] += 1.0
        end
        return nothing
    end
    for col in axes(B, 2)
        k_A, k_A_last = first(nzrange(A, col)), last(nzrange(A, col))
        for k_B in nzrange(B, col)
            row = B_rows[k_B]
            while k_A <= k_A_last && A_rows[k_A] != row
                k_A += 1
            end
            k_A <= k_A_last ||
                error("Entry ($row, $col) is not in the sparsity pattern of the inner Jacobian.")
            A_vals[k_A] += B_vals[k_B]
        end
    end
    return nothing
end

function add_sparse!(A::AbstractMatrix{Float64}, B::AbstractMatrix{Float64}; structural::Bool = false)::Nothing
    A .+= structural ? (B .!= 0) : B
    return nothing
end

"""
Compute v_out = ∂q_np_∂storage * v_in, see `foreach_∂flow_∂storage`.
"""
function ∂flow_∂storage_mul!(
        v_out::FlowCVector,
        J::RibasimJacobian,
        v_in::AbstractVector,
    )
    @assert length(v_in) == J.n_basin
    v_out .= 0.0
    foreach_∂flow_∂storage(J) do flow_idx, basin_idx, ∂q_∂storage
        v_out[flow_idx] += ∂q_∂storage * v_in[basin_idx]
    end
    return nothing
end

"""
Compute v_out = K * v_in, see `RibasimJacobian`. Only used with routed Junction nodes, v_in and v_out
must be different vectors.
"""
function ∂flow_∂flow_np_mul!(
        v_out::FlowCVector,
        J::RibasimJacobian,
        v_in::FlowCVector,
    )
    v_out .= 0.0
    for flow_idx in eachindex(v_in)
        v = v_in[flow_idx]
        iszero(v) && continue
        foreach_∂flow_∂flow_np(J, flow_idx) do flow_idx_all, ∂q_all_∂q_np
            v_out[flow_idx_all] += ∂q_all_∂q_np * v
        end
    end
    return nothing
end

"""
Compute J_inner = J_inner_local - γ * M * K * ∂q_np_∂pid_integral * ∂pid_integral_∂storage.
If `structural`, all contributions are set to 1.0 to initialize the sparsity pattern.
"""
function build_J_inner!(
        J_inner::AbstractMatrix{Float64},
        J::RibasimJacobian,
        gamma::Number;
        structural::Bool = false,
    )
    (; p_independent, J_inner_local, area_pid_controlled) = J
    (; pid_control) = p_independent

    # Add J_inner_local into J_inner rather than copying it, which would reset the sparsity
    # pattern of J_inner and drop the entries that are only structurally nonzero
    zero_entries!(J_inner)
    add_sparse!(J_inner, J_inner_local; structural)

    foreach_∂flow_∂pid_integral(J) do flow_idx, pid_idx, ∂q_np_∂pid_integral
        listen_node_id = pid_control.listen_node_id[pid_idx]
        foreach_∂flow_∂flow_np(J, flow_idx) do flow_idx_all, ∂q_all_∂q_np
            contribution =
                structural ? 1.0 :
                -gamma * ∂q_all_∂q_np * ∂q_np_∂pid_integral / area_pid_controlled[pid_idx]
            add_flow_contribution!(
                J_inner,
                p_independent,
                flow_idx_all,
                listen_node_id.idx,
                contribution;
                structural,
            )
        end
    end
    return nothing
end

"""
Add `∂q_∂storage` times the column of the incidence matrix M of a flow state to a column of J_inner,
including the Basins the flow reaches via Junction nodes. Unless `structural`, the entries must be
in the sparsity pattern of J_inner, see `add_to_entry!`.
"""
function add_flow_contribution!(
        J_inner::AbstractMatrix{Float64},
        p_independent::ParametersIndependent,
        flow_idx::Int,
        basin_idx::Int,
        ∂q_∂storage::Float64;
        structural::Bool = false,
    )
    id_in = p_independent.inflow_id[flow_idx]
    id_out = p_independent.outflow_id[flow_idx]
    id_in.is_basin && add_to_entry!(J_inner, id_in.idx, basin_idx, -∂q_∂storage, structural)
    id_out.is_basin && add_to_entry!(J_inner, id_out.idx, basin_idx, ∂q_∂storage, structural)
    for (routed_basin_idx, weight) in p_independent.routed_basins[flow_idx]
        add_to_entry!(J_inner, routed_basin_idx, basin_idx, weight * ∂q_∂storage, structural)
    end
    return nothing
end

"Add `value` times the column of the incidence matrix M of a flow state to a vector in storage space."
function add_flow_contribution!(
        v::AbstractVector{Float64},
        p_independent::ParametersIndependent,
        flow_idx::Int,
        value::Float64,
    )
    id_in = p_independent.inflow_id[flow_idx]
    id_out = p_independent.outflow_id[flow_idx]
    id_in.is_basin && (v[id_in.idx] -= value)
    id_out.is_basin && (v[id_out.idx] += value)
    for (routed_basin_idx, weight) in p_independent.routed_basins[flow_idx]
        v[routed_basin_idx] += weight * value
    end
    return nothing
end

###
##### Linear solve
###

"""
Wrapper of the cache for the actual (inner) linear solve
"""
struct RibasimLinearSolveCache{C, WType}
    # Cache for the inner storage space linear solve
    cache_inner::C
    # Full linear solve matrix (lazy)
    W::WType
    # The Jacobian version and gamma of the current factorization
    jac_version::Base.RefValue{Int}
    gamma::Base.RefValue{Float64}
end

RibasimLinearSolveCache(cache_inner, W) =
    RibasimLinearSolveCache(cache_inner, W, Ref(-1), Ref(NaN))

# Initialize linear solve cache for optimized implicit solve
function SciMLBase.init(
        prob::LinearProblem,
        alg::config.RibasimLinearSolve,
        args...;
        kwargs...,
    )
    W = prob.A
    (; J, gamma) = W
    (; n_basin) = J

    # The effective Jacobian for the inner linear solve
    J_inner = alg.algorithm isa AbstractDenseFactorization ? zeros(n_basin, n_basin) : spzeros(n_basin, n_basin)

    # Make sure that the sparsity pattern is properly initialized
    update_J_inner_local!(J; structural = true)
    build_J_inner!(J_inner, J, gamma; structural = true)

    u_inner = zeros(n_basin)
    W_inner = WOperator{true}(I, gamma, J_inner, u_inner)
    b_inner = zeros(n_basin)

    prob_inner = LinearProblem(W_inner, b_inner)
    # The pattern of J_inner is structural and constant (see `build_J_inner!`).
    # Tell LinearSolve not to drop the stored zeros: that reduction changes the pattern
    # handed to the factorization between solves, which the KLU symbolic factorization
    # reuse (`check_pattern = false`) does not detect, giving wrong solutions.
    assumptions = OperatorAssumptions(true; nonstructural_zeros = NonstructuralZeros.None)
    cache_inner = init(prob_inner, alg.algorithm, args...; kwargs..., assumptions)

    return RibasimLinearSolveCache(cache_inner, W)
end

# Fallback for non-specialized solve
function SciMLBase.init(
        prob::LinearProblem{<:Any, <:Any, F},
        alg::config.RibasimLinearSolve,
        args...;
        kwargs...,
    ) where {F <: AbstractMatrix}
    return init(prob, alg.algorithm, args...; kwargs...)
end

"""
Performing the linear solve

[-γ⁻¹A + J] * linu = b

by solving

W_inner * x_inner = b_inner

where

W_inner = [-γ⁻¹I_n + J_inner]
J_inner as shown in the `build_J_inner!` docstring
b_inner = M(b.flow + γ * K * ∂q_np_∂pid_integral * b.pid_integral)

and then computing

linu.pid_integral = -γ * [b.pid_integral + x_inner[listen_node_id] / area]
linu.flow         = γ * [K * (∂q_np_∂storage * x_inner + ∂q_np_∂pid_integral * linu.pid_integral) - b.flow]

where K is the Jacobian of the flows in the Junction subgraphs with respect to the other flows, see
`RibasimJacobian`. Without routed Junction nodes K is the identity.
"""
function OrdinaryDiffEqDifferentiation.dolinsolve(
        integrator::DEIntegrator,
        linsolve::RibasimLinearSolveCache;
        b::Union{RibasimStateCVector, Nothing} = nothing,
        linu::Union{RibasimStateCVector, Nothing} = nothing,
        kwargs...,
    )
    @assert !isnothing(b)
    @assert !isnothing(linu)

    (; cache_inner, W) = linsolve
    (; gamma, J) = W
    (; p_independent, area_pid_controlled, n_pid) = J
    (; pid_control) = p_independent

    W_inner = cache_inner.A
    J_inner = W_inner.J
    b_inner = cache_inner.b
    b_pid_integral = b.pid_integral
    linu_flow = linu.flow
    linu_pid_integral = linu.pid_integral

    # Set up inner (storage space) problem rhs
    W_inner.gamma = gamma
    aggregate_flows!(b_inner, b.flow, p_independent)
    foreach_∂flow_∂pid_integral(J) do flow_idx, pid_idx, ∂q_np_∂pid_integral
        foreach_∂flow_∂flow_np(J, flow_idx) do flow_idx_all, ∂q_all_∂q_np
            add_flow_contribution!(
                b_inner,
                p_independent,
                flow_idx_all,
                gamma * ∂q_all_∂q_np * ∂q_np_∂pid_integral * b_pid_integral[pid_idx],
            )
        end
    end

    # Set up inner (storage space) problem matrix, and refactorize it only if the Jacobian
    # or gamma changed since the last factorization
    (; jac_version) = integrator.p.p_mutable
    if jac_version != linsolve.jac_version[] || gamma != linsolve.gamma[]
        build_J_inner!(J_inner, J, gamma)
        # LHLFactorization only re-reduces J_inner when told its contents changed
        SciMLOperators.mark_jacobian_updated!(W_inner)
        jacobian2W!(W_inner._concrete_form, W_inner.mass_matrix, W_inner.gamma, W_inner.J)
        cache_inner.isfresh = true
        linsolve.jac_version[] = jac_version
        linsolve.gamma[] = gamma
    end

    # Solve inner (storage space) problem
    linres = dolinsolve(
        integrator,
        cache_inner;
        kwargs...,
        A = nothing,
        linu = nothing,
        b = nothing,
    )
    # Without Basins the inner system is empty, which the sparse factorization reports as
    # infeasible, while the flows follow from the right hand side alone
    retcode = iszero(J.n_basin) ? SciMLBase.ReturnCode.Success : linres.retcode

    # Compute PID integral component solution
    for pid_idx in 1:n_pid
        listen_node_id = pid_control.listen_node_id[pid_idx]
        linu_pid_integral[pid_idx] = -gamma * (
            b_pid_integral[pid_idx] +
                cache_inner.u[listen_node_id.idx] / area_pid_controlled[pid_idx]
        )
    end

    # Compute flow component solution, where the flows computed before the Junction subgraphs
    # are accumulated in y and K is applied to those
    y = has_routed_junctions(J) ? J.flow_buffer : linu_flow
    ∂flow_∂storage_mul!(y, J, cache_inner.u)
    foreach_∂flow_∂pid_integral(J) do flow_idx, pid_idx, ∂q_∂pid_integral
        y[flow_idx] += ∂q_∂pid_integral * linu_pid_integral[pid_idx]
    end
    has_routed_junctions(J) && ∂flow_∂flow_np_mul!(linu_flow, J, y)
    linu_flow .-= b.flow
    linu_flow .*= gamma

    # The solution is linu itself: with Vector{Float64} as its type, it would be copied
    return LinearSolution{
        Float64,
        1,
        typeof(linu),
        typeof(linres.resid),
        typeof(linres.alg),
        typeof(linsolve),
        typeof(linres.stats),
    }(
        linu,
        linres.resid,
        linres.alg,
        retcode,
        linres.iters,
        linsolve,
        linres.stats,
    )
end

###
##### Other
###

"""
The maximum number of accepted steps a Jacobian is reused for, following CVODE's `MSBJ`.
OrdinaryDiffEq only asks for a new Jacobian after a Newton failure, so without a bound a
Jacobian from a different flow regime (e.g. before a pump switched) can be kept for a very
long time.
"""
const MAX_JACOBIAN_AGE = 50

# Capture whether the Jacobian should be refreshed since it is not passed directly to
# update_coefficients!. Also refresh it when it is too old, or when the previous attempt at
# this step failed to converge: OrdinaryDiffEq considers a Jacobian requested at the same time
# current and only shrinks the step, so the retries would keep failing on the same Jacobian.
# When W changes, forget the convergence rate of the Newton iteration, see
# `reset_convergence_rate!`.
function OrdinaryDiffEqDifferentiation.do_newJW(
        integrator::OrdinaryDiffEqCore.ODEIntegrator{A, B, C, D, E, <:Parameters},
        alg,
        nlsolver,
        repeat_step
    ) where {A, B, C, D, E}
    new_jac, new_W = invoke(
        do_newJW,
        Tuple{Any, Any, Any, Any},
        integrator, alg, nlsolver, repeat_step,
    )
    (; p_mutable) = integrator.p
    (; naccept) = integrator.stats
    # Rosenbrock methods have no nonlinear solver
    if naccept - p_mutable.jac_naccept >= MAX_JACOBIAN_AGE ||
            (!isnothing(nlsolver) && nlsolver.nfails > 0)
        new_jac = new_W = true
    end
    if new_jac
        p_mutable.jac_naccept = naccept
    end
    new_W && reset_convergence_rate!(nlsolver)
    p_mutable.refresh_jac = new_jac
    return new_jac, new_W
end

"""
Forget the convergence rate θ of the Newton iteration, so that the next nonlinear solve
measures it again for the new iteration matrix W, like CVODE does (`crate = 1` in
`cvNlsLSetup`). See https://ribasim.org/concept/numerics.html#sec-newton-convergence

This can be removed once https://github.com/SciML/OrdinaryDiffEq.jl/issues/4983 is fixed.
"""
function reset_convergence_rate!(nlsolver::T)::Nothing where {T}
    if hasfield(T, :prev_θ)
        nlsolver.prev_θ = one(nlsolver.prev_θ)
    end
    return nothing
end

# The norm applied to the residuals to obtain the final scalar solver error
@kwdef struct InternalNorm{PI <: ParametersIndependent}
    p_independent::PI
end
Base.broadcastable(internalnorm::InternalNorm) = Ref(internalnorm)
(norm::InternalNorm)(u, t) = ODE_DEFAULT_NORM(u, t)

@inline function DiffEqBase.calculate_residuals!(
        out,
        ũ, u₀, u₁, abstol, reltol, internalnorm::InternalNorm, t,
        # Some algorithms such as Tsit5 always pass this explicitly, which would otherwise
        # dispatch to the generic DiffEqBase method. It is ignored, see `@threaded`.
        thread::Union{Serial, Threaded} = Serial()
    )
    (; p_independent) = internalnorm

    # All state components (flow, PID integral) are scaled by the magnitude
    # of their change over the time step rather than by their absolute magnitude.
    # The states are cumulative quantities whose absolute value carries no information
    # about the local error: e.g. the storage of a large Basin with little throughflow
    # would get a very loose tolerance.
    # This is applied for both values of `reduced_implicit_solve`, so that `abstol` and
    # `reltol` have the same meaning regardless of which solve path is taken.
    # The InternalNorm forwards to ODE_DEFAULT_NORM. That is passed instead, since in a closure
    # the InternalNorm, which holds the parameters, makes every iteration allocate.
    @threaded CHEAP_LOOP_MIN_CHUNK_SIZE for idx in eachindex(out)
        abs_diff = abs(u₁[idx] - u₀[idx])
        out[idx] = DiffEqBase.calculate_residuals(
            ũ[idx],
            abs_diff,
            abs_diff,
            abstol,
            reltol,
            ODE_DEFAULT_NORM,
            t
        )
    end

    accumulate_residual!(p_independent.convergence, out)
    p_independent.convergence_ncalls[1] += 1
    return nothing
end

# The out-of-place method is used by the nonlinear solver to weigh its Newton increment.
# Without this the generic DiffEqBase fallback broadcasts the scalar method over our
# CVector, bypassing the scaling above, so the nonlinear solver and the error estimate
# would apply different tolerances to the same states.
@inline function DiffEqBase.calculate_residuals(
        ũ::CVector, u₀::CVector, u₁::CVector, abstol, reltol, internalnorm::InternalNorm, t
    )
    out = similar(ũ)
    DiffEqBase.calculate_residuals!(out, ũ, u₀, u₁, abstol, reltol, internalnorm, t)
    return out
end

"""
Credit each state with its share of the local error estimate of a single step, normalized
so that the worst state of every step contributes 1.0. This ranks the states by how much
they hold back the timestep; it is not a magnitude, and a high value does not mean the state
is wrong.
"""
function accumulate_residual!(convergence, residual)
    # Assigned once, since a variable that is reassigned is boxed in the closure of @threaded
    max_abs_residual = mapreduce(r -> isfinite(r) ? abs(r) : 0.0, max, residual; init = 0.0)
    if iszero(max_abs_residual)
        # If no finite residual exists, set maximum badness (1.0) for
        # non finite residuals
        for i in eachindex(residual)
            !isfinite(residual[i]) && (convergence[i] += 1.0)
        end
    else
        @threaded CHEAP_LOOP_MIN_CHUNK_SIZE for i in eachindex(residual)
            a = abs(residual[i])
            contribution = isfinite(a) ? a / max_abs_residual : 1.0
            convergence[i] += contribution
        end
    end
    return nothing
end

# Bypass default AD preparation when needed
function DiffEqBase.prepare_alg(
        alg::Union{OrdinaryDiffEqAdaptiveImplicitAlgorithm, OrdinaryDiffEqImplicitAlgorithm},
        u0::RibasimStateCVector,
        p::Parameters,
        prob::ODEProblem,
    )
    return if p.p_independent.reduced_implicit_solve
        alg
    else
        invoke(
            prepare_alg,
            Tuple{
                typeof(alg),
                typeof(u0),
                Any,
                typeof(prob),
            }, alg, u0, p, prob
        )
    end
end

# The flow rate above which a (flow) rate is considered non-plausible,
# used for diagnosing numerical instability
const MAX_ABS_FLOW = 5.0e5 # m³/s

"""
Describe the state at the given index for logging. `p_independent.node_id` holds the node a
state belongs to for every state. A node can own more than one state, e.g. a Basin owns both
an evaporation and an infiltration state, so the state component is named as well unless it
is the node itself.
"""
function state_label(u::CVector, node_id::AbstractVector{NodeID}, state_idx::Int)::String
    checkbounds(Bool, node_id, state_idx) || return "state $state_idx"
    id = node_id[state_idx]
    for (name, range) in pairs(getaxes(u))
        state_idx in range || continue
        return name === snake_case(id) ? string(id) : "$id ($name)"
    end
    return string(id)
end

# Modelled after SciMLBase.log_numerical_instability(integrator::ODEIntegrator; jacobian_logging = true)
function SciMLBase.log_numerical_instability(
        integrator::ODEIntegrator{<:Any, <:Any, <:RibasimStateCVector};
        jacobian_logging = true,
        max_print_n::Int = 20
    )::String
    (; u, p, t) = integrator
    (; p_independent, current_basin_properties) = p
    (; state_id, max_depth, basin) = p_independent

    # The physical rates, not `get_du(integrator)`, which is the integrator's own derivative
    # estimate and is meaningless once a step has diverged
    du = get_du(integrator)
    water_balance!(du, u, p, t)

    # Check whether any states are non-finite
    state_analysis = String[]
    non_finite_state_idxs = findall(!isfinite, u)
    for (i, state_idx) in enumerate(non_finite_state_idxs)
        if i > max_print_n
            push!(state_analysis, "More than $max_print_n states ($(length(non_finite_state_idxs))) are non-finite, output truncated.")
            break
        else
            value = u[state_idx]
            push!(state_analysis, "$(state_label(u, state_id, state_idx)): $value")
        end
    end

    # Check whether any rates are too large
    rate_analysis = String[]
    too_large_rate_idxs = findall(q -> abs(q) > MAX_ABS_FLOW, du)
    for (i, state_idx) in enumerate(too_large_rate_idxs)
        if i > max_print_n
            push!(rate_analysis, "More than $max_print_n states ($(length(too_large_rate_idxs))) have non-plausible rate, output truncated.")
            break
        else
            value = du[state_idx]
            push!(rate_analysis, "$(state_label(u, state_id, state_idx)): $value")
        end
    end

    # error estimate analysis, only when the local error is what actually rejected the step.
    EEst = get_EEst(integrator)
    error_analysis = String[]
    error_rejected = integrator.opts.adaptive && !integrator.accept_step &&
        (!isfinite(EEst) || EEst > 1)
    if error_rejected
        push!(error_analysis, "step error estimate EEst = $EEst (a step is accepted when EEst <= 1)")
        atmp = error_estimate_residuals(integrator.cache)
        residual_analysis!(error_analysis, atmp, u, integrator.uprev)
    end

    # Check whether any Basins have a too large water depth
    depths = [current_basin_properties.current_level[id.idx] - basin_bottom(basin, id) for id in basin.node_id]
    too_large_depth_idxs = findall(d -> !(0 ≤ d ≤ max_depth), depths)
    depth_analysis = String[]
    for (i, basin_idx) in enumerate(too_large_depth_idxs)
        if i > max_print_n
            push!(depth_analysis, "More than $max_print_n states ($(length(too_large_depth_idxs))) have non-plausible depth, output truncated.")
            break
        else
            depth = depths[basin_idx]
            push!(depth_analysis, "$(basin.node_id[basin_idx]): $depth")
        end
    end

    # Check Jacobian values
    jacobian_analysis = String[]
    jacobian_logging && jacobian_analysis!(jacobian_analysis, integrator, nothing, nothing)

    sections = (
        ("Non-plausible (flow) rates (outside [-$MAX_ABS_FLOW, $MAX_ABS_FLOW])", rate_analysis),
        ("Non-plausible depths (outside [0,$max_depth])", depth_analysis),
        ("Non-finite states", state_analysis),
        ("Error analysis", error_analysis),
        ("Jacobian values", jacobian_analysis),
    )
    all(isempty(msgs) for (_, msgs) in sections) && return ""

    diagnostic = "\n\nPhysical layer diagnostics:"
    if !integrator.accept_step
        diagnostic = diagnostic[1:(end - 1)] * " (the last timestep failed):"
    end

    for (title, msgs) in sections
        isempty(msgs) && continue
        body = join(("  " * replace(msg, "\n" => "\n  ") for msg in msgs), "\n")
        diagnostic *= "\n\n$title:\n$body"
    end
    return diagnostic
end

function OrdinaryDiffEqCore.instability_jacobian(integrator::ODEIntegrator{<:Any, <:Any, <:RibasimStateCVector})
    return if integrator.p.p_independent.reduced_implicit_solve
        # Inner 'storage space' Jacobian
        integrator.cache.nlsolver.cache.linsolve.cache_inner.A.J
    else
        # Upstream: Rosenbrock W.J, BDF nlsolver.cache.J, nothing for explicit methods
        invoke(OrdinaryDiffEqCore.instability_jacobian, Tuple{Any}, integrator)
    end
end

"""
Restore the Nordsieck history array after a step rejected by `isoutofdomain`.

A step with negative storage is rejected by `isoutofdomain`. For such a rejection
OrdinaryDiffEqCore only shrinks the timestep, and skips `step_reject_controller!`, which is
where NordsieckBDF undoes the Pascal shift of its predictor. The retry then shifts the history
array a second time, the predictor is off by the size of a whole step, and every subsequent step
fails the error test until the timestep collapses. This undoes the shift, so the retry
predicts from the last accepted step again.
"""
function OrdinaryDiffEqCore.post_step_reject!(
        integrator::ODEIntegrator{<:OrdinaryDiffEqBDF.NordsieckBDF, <:Any, <:RibasimStateCVector}
    )::Nothing
    if integrator.isout
        OrdinaryDiffEqBDF.nordsieck_restore!(integrator.cache, Val(true))
    end
    return nothing
end

###
##### Initialization
###

function get_diff_eval(
        p::Parameters,
        t::Number,
        solver::Solver,
        u::RibasimStateCVector,
        du::RibasimStateCVector
    )
    (; p_independent, current_basin_properties) = p
    (; storage_uplink, storage_downlink, continuous_control) = p_independent

    backend = get_ad_type(solver)

    # In-place AD caches, only for:
    # - solver.optimized.implicit_solve = false
    # - algorithms which require tgrad (Rosenbrock methods)
    ad_caches = (
        Cache(storage_uplink),
        Cache(storage_downlink),
        Cache(continuous_control.continuous_control_compound_variables),
        Cache(current_basin_properties.current_storage),
    )

    if use_reduced_implicit_solve(solver)
        cache = RibasimJacobianEvaluationCache(p, solver)
        jac_prototype = RibasimJacobian(; p.p_independent, cache)
        jac = nothing # Jacobian is updated via SciMLOperators.update_coefficients!
    else
        backend_jac = if solver.sparse
            AutoSparse(
                backend;
                sparsity_detector = TracerSparsityDetector(),
                coloring_algorithm = GreedyColoringAlgorithm()
            )
        else
            backend
        end

        # water_balance! wrapper for DifferentiationInterface without kwargs
        function water_balance!_(du, u, p, t, storage_uplink, storage_downlink, compound_variables, storage)
            set_current_storage!(p, u.flow, t; storage, with_incidence_matrix = true)
            water_balance!(du, u, p, t; storage_uplink, storage_downlink, compound_variables, storage)
            return nothing
        end

        jac_prep = @with_flags :ad_active p prepare_jacobian(
            water_balance!_,
            du,
            backend_jac,
            u,
            Constant(p),
            Constant(t),
            ad_caches...
        )

        jac_prototype = solver.sparse ? Float64.(sparsity_pattern(jac_prep)) : zeros(length(du), length(du))
        jac(J, u, p, t) = @with_flags :ad_active p jacobian!(
            water_balance!_,
            du,
            J,
            jac_prep,
            backend_jac,
            u,
            Constant(p),
            Constant(t),
            ad_caches...,
        )
    end

    # water_balance! wrapper for DifferentiationInterface without kwargs and with
    # t as second argument. The components of p are separate arguments so that the time
    # dependent cache can be a (Dual-typed) Cache, and p is packed back together here.
    function water_balance!__(
            du, t, u, p_independent, current_basin_properties, p_mutable,
            storage_uplink, storage_downlink, compound_variables, storage, time_dependent_cache,
        )
        p = Parameters(p_independent, time_dependent_cache, current_basin_properties, p_mutable)
        # Renew the time dependent cache for this t before the storage is computed from it
        time_dependent_cache.t_prev_call[1] = t + 1
        check_new_t!(p, t)
        formulate_cumulative_boundary_flow!(p_independent.flow_boundary, p, t)
        set_current_storage!(p, u.flow, t; storage, with_incidence_matrix = true)
        # Make the check_new_t! in water_balance! renew the rest of the cache too
        time_dependent_cache.t_prev_call[1] = t + 1
        water_balance!(du, u, p, t; storage_uplink, storage_downlink, compound_variables, storage)
        return nothing
    end

    tgrad_prep = @with_flags :ad_active p prepare_derivative(
        water_balance!__,
        du,
        backend,
        t,
        Constant(u),
        Constant(p.p_independent),
        Constant(p.current_basin_properties),
        Constant(p.p_mutable),
        ad_caches...,
        Cache(p.time_dependent_cache),
    )

    tgrad(dT, u, p, t) = @with_flags :ad_active p derivative!(
        water_balance!__,
        du,
        dT,
        tgrad_prep,
        backend,
        t,
        Constant(u),
        Constant(p.p_independent),
        Constant(p.current_basin_properties),
        Constant(p.p_mutable),
        ad_caches...,
        Cache(p.time_dependent_cache),
    )

    return (; jac_prototype, jac, tgrad)
end
