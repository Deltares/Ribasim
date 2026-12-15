"""
The flow conservation rows, in which the flow of a link equals that of another link up to sign. An
eliminated column of such a row is merged with the other column, see `AllocationLPReduction`.
"""
const ALLOCATION_LP_CONSERVATION_ROWS = (
    AllocationLPRowBlock.flow_conservation_pump,
    AllocationLPRowBlock.flow_conservation_outlet,
    AllocationLPRowBlock.flow_conservation_linear_resistance,
    AllocationLPRowBlock.flow_conservation_manning_resistance,
    AllocationLPRowBlock.flow_conservation_tabulated_rating_curve,
    AllocationLPRowBlock.flow_conservation_junction_pump,
    AllocationLPRowBlock.flow_conservation_junction_outlet,
    AllocationLPRowBlock.flow_conservation_junction_linear_resistance,
    AllocationLPRowBlock.flow_conservation_junction_manning_resistance,
    AllocationLPRowBlock.flow_conservation_junction_tabulated_rating_curve,
)

"""
Whether a connector node is never controlled by allocation. When the model is read,
`allocation_controlled` is set if any control state of the node sets it, so at initialization this
holds for the whole simulation.
"""
function allocation_lp_never_controlled(p_independent::ParametersIndependent, node_id::NodeID)::Bool
    node_id.type in (NodeType.LinearResistance, NodeType.ManningResistance) && return true
    return !is_allocation_controlled(p_independent, node_id)
end

"""
Whether the flow of a link never gets a bound, see `connector_flow_capacity_bounds`: both its nodes
leave it free, whatever their control state. Flows that the demands or boundaries bound are not.
"""
function allocation_lp_flow_always_free(
        p_independent::ParametersIndependent,
        link::Tuple{NodeID, NodeID},
    )::Bool
    for node_id in link
        node_id.is_routed && return false
        if node_id.type in (NodeType.Pump, NodeType.Outlet, NodeType.TabulatedRatingCurve)
            allocation_lp_never_controlled(p_independent, node_id) || return false
        elseif !(
                node_id.type in (
                    NodeType.Basin,
                    NodeType.LevelBoundary,
                    NodeType.Terminal,
                    NodeType.LinearResistance,
                    NodeType.ManningResistance,
                )
            )
            return false
        end
    end
    return true
end

function add_allocation_lp_pivot!(
        pivots::Vector{AllocationLPPivot},
        p_independent::ParametersIndependent,
        row_block::AllocationLPRowBlock.T,
        row_key::AllocationLPKey,
        link::Tuple{NodeID, NodeID},
    )::Nothing
    always_free = allocation_lp_flow_always_free(p_independent, link)
    push!(pivots, AllocationLPPivot(; row_block, row_key, link, always_free))
    return nothing
end

"""
The linearized flow-level relations of the connectors that are never controlled by allocation
define their inflow, see `allocation_lp_never_controlled`. A connector that can be controlled by
allocation keeps its inflow, since its relation is a free row while it is controlled.
"""
function add_allocation_lp_linearized_pivots!(
        pivots::Vector{AllocationLPPivot},
        builder::AllocationLPBuilder,
        p_independent::ParametersIndependent,
        block::AllocationLPRowBlock.T,
        node::AbstractParameterNode,
    )::Nothing
    for key in builder.row_keys[allocation_lp_block_index(block)]
        allocation_lp_never_controlled(p_independent, key.node) || continue
        link = node.inflow_link[key.node.idx].link
        add_allocation_lp_pivot!(pivots, p_independent, block, key, link)
    end
    return nothing
end

"The flow conservation of a connector defines its outflow, see `add_allocation_lp_flow_conservation!`"
function add_allocation_lp_conservation_pivots!(
        pivots::Vector{AllocationLPPivot},
        builder::AllocationLPBuilder,
        p_independent::ParametersIndependent,
        single_outflow_rows::AllocationLPRowBlock.T,
        junction_rows::AllocationLPRowBlock.T,
        node::AbstractParameterNode,
    )::Nothing
    for key in builder.row_keys[allocation_lp_block_index(single_outflow_rows)]
        link = node.outflow_link[key.node.idx].link
        add_allocation_lp_pivot!(pivots, p_independent, single_outflow_rows, key, link)
    end
    for key in builder.row_keys[allocation_lp_block_index(junction_rows)]
        add_allocation_lp_pivot!(pivots, p_independent, junction_rows, key, allocation_lp_link(key))
    end
    return nothing
end

"""
The rows of the LP of the builder that define a flow which the reduced LP leaves out, see
`AllocationLPReduction`. The linearized flow-level relations come first, so that the inflow of a
connector is substituted and its outflow follows it.
"""
function allocation_lp_pivots(
        builder::AllocationLPBuilder,
        p_independent::ParametersIndependent,
    )::Vector{AllocationLPPivot}
    (; pump, outlet, linear_resistance, manning_resistance, tabulated_rating_curve) = p_independent
    pivots = AllocationLPPivot[]
    args = (pivots, builder, p_independent)
    add_allocation_lp_linearized_pivots!(args..., AllocationLPRowBlock.linear_resistance_constraint, linear_resistance)
    add_allocation_lp_linearized_pivots!(args..., AllocationLPRowBlock.manning_resistance_constraint, manning_resistance)
    add_allocation_lp_linearized_pivots!(args..., AllocationLPRowBlock.tabulated_rating_curve_constraint, tabulated_rating_curve)
    add_allocation_lp_linearized_pivots!(args..., AllocationLPRowBlock.pump_constraint, pump)
    add_allocation_lp_linearized_pivots!(args..., AllocationLPRowBlock.outlet_constraint, outlet)

    add_allocation_lp_conservation_pivots!(
        args...,
        AllocationLPRowBlock.flow_conservation_pump,
        AllocationLPRowBlock.flow_conservation_junction_pump,
        pump,
    )
    add_allocation_lp_conservation_pivots!(
        args...,
        AllocationLPRowBlock.flow_conservation_outlet,
        AllocationLPRowBlock.flow_conservation_junction_outlet,
        outlet,
    )
    add_allocation_lp_conservation_pivots!(
        args...,
        AllocationLPRowBlock.flow_conservation_linear_resistance,
        AllocationLPRowBlock.flow_conservation_junction_linear_resistance,
        linear_resistance,
    )
    add_allocation_lp_conservation_pivots!(
        args...,
        AllocationLPRowBlock.flow_conservation_manning_resistance,
        AllocationLPRowBlock.flow_conservation_junction_manning_resistance,
        manning_resistance,
    )
    add_allocation_lp_conservation_pivots!(
        args...,
        AllocationLPRowBlock.flow_conservation_tabulated_rating_curve,
        AllocationLPRowBlock.flow_conservation_junction_tabulated_rating_curve,
        tabulated_rating_curve,
    )
    return pivots
end

"Append the eliminated columns that `column` depends on and then `column` to `order`"
function add_allocation_lp_elimination_order!(
        order::Vector{Int},
        state::Vector{Int8},
        column::Int,
        pivot_row::Vector{Int},
        row_entries::Vector{Vector{Tuple{Int, Int}}},
    )::Nothing
    state[column] == 2 && return nothing
    state[column] == 1 && error("The rows that define the eliminated columns of the allocation LP depend on each other.")
    state[column] = 1
    for (other, _) in row_entries[pivot_row[column]]
        (other == column || iszero(pivot_row[other])) && continue
        add_allocation_lp_elimination_order!(order, state, other, pivot_row, row_entries)
    end
    state[column] = 2
    push!(order, column)
    return nothing
end

"""
Set up the reduced LP of the LP with matrix `A`, which leaves out the columns that the `pivots`
define, see `AllocationLPReduction`. Without pivots the reduced LP is the full LP.
"""
function allocation_lp_reduction(
        A::SparseMatrixCSC{Float64, HiGHS.HighsInt},
        column_axes::AllocationLPColumnAxes,
        row_axes::AllocationLPRowAxes,
        column_position::AllocationLPPositions,
        row_position::AllocationLPPositions,
        pivots::Vector{AllocationLPPivot},
    )::AllocationLPReduction
    n_row, n_column = size(A)
    entries = nonzeros(A)
    flow_block = allocation_lp_block_index(AllocationLPColumnBlock.flow)

    # Per row its columns and their slots in `nonzeros(A)`, in the order of the columns
    row_entries = [Tuple{Int, Int}[] for _ in 1:n_row]
    for column in 1:n_column, slot in nzrange(A, column)
        push!(row_entries[rowvals(A)[slot]], (column, slot))
    end

    # The pivots, of which a later one is skipped if its row or column is used already
    pivot_row = zeros(Int, n_column)
    pivot_slot = zeros(Int, n_column)
    is_conservation = falses(n_column)
    always_free = falses(n_column)
    eliminated_row = falses(n_row)
    for pivot in pivots
        row_block = allocation_lp_block_index(pivot.row_block)
        row = first(row_axes[row_block]) - 1 + row_position[row_block][pivot.row_key]
        column_key = AllocationLPKey(pivot.link)
        haskey(column_position[flow_block], column_key) || continue
        column = first(column_axes[flow_block]) - 1 + column_position[flow_block][column_key]
        slot = allocation_lp_slot(A, row, column)
        (iszero(slot) || !iszero(pivot_row[column]) || eliminated_row[row]) && continue
        pivot_row[column] = row
        pivot_slot[column] = slot
        eliminated_row[row] = true
        is_conservation[column] = pivot.row_block in ALLOCATION_LP_CONSERVATION_ROWS
        always_free[column] = pivot.always_free
    end

    kept_columns = findall(iszero, pivot_row)
    reduced_column = zeros(Int, n_column)
    reduced_column[kept_columns] .= eachindex(kept_columns)
    kept_rows = findall(!, eliminated_row)
    reduced_row = zeros(Int, n_row)
    reduced_row[kept_rows] .= eachindex(kept_rows)

    eliminated = Int[]
    state = zeros(Int8, n_column)
    for column in 1:n_column
        iszero(pivot_row[column]) && continue
        add_allocation_lp_elimination_order!(eliminated, state, column, pivot_row, row_entries)
    end
    elimination_index = zeros(Int, n_column)
    elimination_index[eliminated] .= eachindex(eliminated)

    # P and x0, with their plans, in the order of elimination, so that the entries of P of the
    # eliminated columns in a defining row are known
    p_start, p_column, p_term_start, p_term_slot, p_term_source = [1], Int[], [1], Int[], Int[]
    x0_term_start, x0_term_slot, x0_term_source = [1], Int[], Int[]
    p_terms = Dict{Int, Vector{Tuple{Int, Int}}}()
    for e in eliminated
        empty!(p_terms)
        for (k, slot) in row_entries[pivot_row[e]]
            k == e && continue
            if iszero(pivot_row[k])
                push!(get!(Vector{Tuple{Int, Int}}, p_terms, reduced_column[k]), (slot, 0))
            else
                ek = elimination_index[k]
                for q in p_start[ek]:(p_start[ek + 1] - 1)
                    push!(get!(Vector{Tuple{Int, Int}}, p_terms, p_column[q]), (slot, q))
                end
                push!(x0_term_slot, slot)
                push!(x0_term_source, ek)
            end
        end
        for j in sort!(collect(keys(p_terms)))
            push!(p_column, j)
            for (slot, source) in p_terms[j]
                push!(p_term_slot, slot)
                push!(p_term_source, source)
            end
            push!(p_term_start, length(p_term_slot) + 1)
        end
        push!(p_start, length(p_column) + 1)
        push!(x0_term_start, length(x0_term_slot) + 1)
    end

    # The groups: a flow conservation row makes its eliminated column equal to the other column up
    # to sign, which is either kept or eliminated before it. The root of a group is a kept column
    # (> 0) or the eliminated column of a linearized flow-level relation (< 0).
    root = zeros(Int, n_column)
    root_sign = ones(n_column)
    conservation_rows = Int[]
    for e in eliminated
        if is_conservation[e]
            row = pivot_row[e]
            push!(conservation_rows, row)
            k, slot = only(filter(entry -> first(entry) != e, row_entries[row]))
            sign = -entries[slot] / entries[pivot_slot[e]]
            if iszero(pivot_row[k])
                root[e] = reduced_column[k]
                root_sign[e] = sign
            else
                root[e] = root[k]
                root_sign[e] = sign * root_sign[k]
            end
        else
            root[e] = -elimination_index[e]
        end
    end

    column_group_start, column_group, column_group_sign = [1], Int[], Float64[]
    for (j, column) in enumerate(kept_columns)
        push!(column_group, column)
        push!(column_group_sign, 1.0)
        for e in eliminated
            if root[e] == j
                push!(column_group, e)
                push!(column_group_sign, root_sign[e])
            end
        end
        push!(column_group_start, length(column_group) + 1)
    end

    ranged_source, ranged_group_start, ranged_group, ranged_group_sign = Int[], [1], Int[], Float64[]
    free_columns = Int[]
    for (ei, e) in enumerate(eliminated)
        root[e] == -ei || continue
        members = [m for m in eliminated if root[m] == -ei]
        if all(m -> always_free[m], members)
            append!(free_columns, members)
        else
            push!(ranged_source, ei)
            for m in members
                push!(ranged_group, m)
                push!(ranged_group_sign, root_sign[m])
            end
            push!(ranged_group_start, length(ranged_group) + 1)
        end
    end

    # The reduced matrix: per (reduced row, reduced column) the full slot with the same entry, and
    # the terms of the eliminated columns
    n_kept_row = length(kept_rows)
    direct = Dict{Tuple{Int, Int}, Int}()
    terms = Dict{Tuple{Int, Int}, Vector{Tuple{Int, Int}}}()
    r_term_start, r_term_slot, r_term_source = [1], Int[], Int[]
    for (rr, row) in enumerate(kept_rows)
        for (k, slot) in row_entries[row]
            if iszero(pivot_row[k])
                direct[(rr, reduced_column[k])] = slot
            else
                ek = elimination_index[k]
                for q in p_start[ek]:(p_start[ek + 1] - 1)
                    push!(get!(Vector{Tuple{Int, Int}}, terms, (rr, p_column[q])), (slot, q))
                end
                push!(r_term_slot, slot)
                push!(r_term_source, ek)
            end
        end
        push!(r_term_start, length(r_term_slot) + 1)
    end
    for (r, ei) in enumerate(ranged_source)
        for q in p_start[ei]:(p_start[ei + 1] - 1)
            push!(get!(Vector{Tuple{Int, Int}}, terms, (n_kept_row + r, p_column[q])), (0, q))
        end
    end

    reduced_entries = sort!(collect(union(keys(direct), keys(terms))); by = reverse)
    n_reduced_row = n_kept_row + length(ranged_source)
    n_reduced_column = length(kept_columns)
    colptr = zeros(HiGHS.HighsInt, n_reduced_column + 1)
    colptr[1] = 1
    for (_, j) in reduced_entries
        colptr[j + 1] += 1
    end
    cumsum!(colptr, colptr)
    rowval = HiGHS.HighsInt[rr for (rr, _) in reduced_entries]
    a_direct = Int[get(direct, entry, 0) for entry in reduced_entries]
    a_term_start, a_term_slot, a_term_p = [1], Int[], Int[]
    for entry in reduced_entries
        for (slot, q) in get(terms, entry, Tuple{Int, Int}[])
            push!(a_term_slot, slot)
            push!(a_term_p, q)
        end
        push!(a_term_start, length(a_term_slot) + 1)
    end
    A_reduced = SparseMatrixCSC{Float64, HiGHS.HighsInt}(
        n_reduced_row, n_reduced_column, colptr, rowval, zeros(length(reduced_entries))
    )

    return AllocationLPReduction(;
        kept_columns,
        reduced_column,
        kept_rows,
        reduced_row,
        eliminated,
        defining_row = pivot_row[eliminated],
        pivot_slot = pivot_slot[eliminated],
        p_start,
        p_column,
        p_value = zeros(length(p_column)),
        p_term_start,
        p_term_slot,
        p_term_source,
        x0 = zeros(length(eliminated)),
        x0_term_start,
        x0_term_slot,
        x0_term_source,
        column_group_start,
        column_group,
        column_group_sign,
        ranged_source,
        ranged_group_start,
        ranged_group,
        ranged_group_sign,
        free_columns,
        conservation_rows,
        A = A_reduced,
        a_start0 = colptr[1:(end - 1)] .- HiGHS.HighsInt(1),
        a_index0 = rowval .- HiGHS.HighsInt(1),
        a_direct,
        a_term_start,
        a_term_slot,
        a_term_p,
        r_term_start,
        r_term_slot,
        r_term_source,
        col_cost = zeros(n_reduced_column),
        col_lower = zeros(n_reduced_column),
        col_upper = zeros(n_reduced_column),
        row_lower = zeros(n_reduced_row),
        row_upper = zeros(n_reduced_row),
    )
end

"The bounds of a group of columns with signs, as bounds of the root of the group"
function allocation_lp_group_bounds(
        group::Vector{Int},
        group_sign::Vector{Float64},
        range::UnitRange{Int},
        col_lower::AllocationLPColumnVector{Float64},
        col_upper::AllocationLPColumnVector{Float64},
    )::Tuple{Float64, Float64}
    lower, upper = -Inf, Inf
    for t in range
        column = group[t]
        if group_sign[t] > 0
            lower = max(lower, col_lower[column])
            upper = min(upper, col_upper[column])
        else
            lower = max(lower, -col_upper[column])
            upper = min(upper, -col_lower[column])
        end
    end
    return lower, upper
end

"""
Compute the values of the reduced LP from the full LP, see `AllocationLPReduction`: P and x0 from
the defining rows, the matrix, the costs and their offset, and the bounds of the columns and rows.
"""
function reduce_allocation_lp!(allocation_model::AllocationModel)::Nothing
    (; lp, reduction) = allocation_model
    (; col_cost, col_lower, col_upper, row_lower, row_upper) = lp
    (; eliminated, defining_row, pivot_slot, p_start, p_column, p_value, x0) = reduction
    (; p_term_start, p_term_slot, p_term_source, x0_term_start, x0_term_slot, x0_term_source) = reduction
    entries = nonzeros(lp.A)

    for (ei, row) in enumerate(defining_row)
        rhs = row_lower[row]
        rhs == row_upper[row] || error(
            "The row $(last(allocation_lp_names(allocation_model))[row]) defines a column which the reduced allocation LP leaves out, but it is not an equality.",
        )
        pivot = entries[pivot_slot[ei]]
        for t in x0_term_start[ei]:(x0_term_start[ei + 1] - 1)
            rhs -= entries[x0_term_slot[t]] * x0[x0_term_source[t]]
        end
        x0[ei] = rhs / pivot
        for q in p_start[ei]:(p_start[ei + 1] - 1)
            value = 0.0
            for t in p_term_start[q]:(p_term_start[q + 1] - 1)
                source = p_term_source[t]
                value += entries[p_term_slot[t]] * (iszero(source) ? 1.0 : p_value[source])
            end
            p_value[q] = -value / pivot
        end
    end

    reduced_entries = nonzeros(reduction.A)
    (; a_direct, a_term_start, a_term_slot, a_term_p) = reduction
    for s in eachindex(reduced_entries)
        value = iszero(a_direct[s]) ? 0.0 : entries[a_direct[s]]
        for t in a_term_start[s]:(a_term_start[s + 1] - 1)
            slot = a_term_slot[t]
            value += (iszero(slot) ? 1.0 : entries[slot]) * p_value[a_term_p[t]]
        end
        reduced_entries[s] = value
    end

    (; kept_columns, column_group_start, column_group, column_group_sign) = reduction
    for (j, column) in enumerate(kept_columns)
        reduction.col_cost[j] = col_cost[column]
        range = column_group_start[j]:(column_group_start[j + 1] - 1)
        reduction.col_lower[j], reduction.col_upper[j] =
            allocation_lp_group_bounds(column_group, column_group_sign, range, col_lower, col_upper)
    end
    offset = 0.0
    for (ei, e) in enumerate(eliminated)
        cost = col_cost[e]
        iszero(cost) && continue
        offset += cost * x0[ei]
        for q in p_start[ei]:(p_start[ei + 1] - 1)
            reduction.col_cost[p_column[q]] += cost * p_value[q]
        end
    end
    reduction.cost_offset[] = offset

    (; kept_rows, r_term_start, r_term_slot, r_term_source) = reduction
    for (rr, row) in enumerate(kept_rows)
        shift = 0.0
        for t in r_term_start[rr]:(r_term_start[rr + 1] - 1)
            shift += entries[r_term_slot[t]] * x0[r_term_source[t]]
        end
        reduction.row_lower[rr] = row_lower[row] - shift
        reduction.row_upper[rr] = row_upper[row] - shift
    end
    (; ranged_source, ranged_group_start, ranged_group, ranged_group_sign) = reduction
    n_kept_row = length(kept_rows)
    for (r, ei) in enumerate(ranged_source)
        range = ranged_group_start[r]:(ranged_group_start[r + 1] - 1)
        lower, upper =
            allocation_lp_group_bounds(ranged_group, ranged_group_sign, range, col_lower, col_upper)
        reduction.row_lower[n_kept_row + r] = lower - x0[ei]
        reduction.row_upper[n_kept_row + r] = upper - x0[ei]
    end

    # The merges assume that flow conservation has no right hand side, and the columns without a
    # row in the reduced LP that they have no bounds
    for row in reduction.conservation_rows
        iszero(row_lower[row]) && iszero(row_upper[row]) ||
            error("A flow conservation row of the allocation LP has a nonzero right hand side.")
    end
    for column in reduction.free_columns
        col_lower[column] == -Inf && col_upper[column] == Inf || error(
            "The column $(first(allocation_lp_names(allocation_model))[column]) has a bound, but the reduced allocation LP has no row for it.",
        )
    end
    return nothing
end

"""
Give the reduced cost `dual` of a group of columns, as a dual of its root, to the first column of
the group that is at the bound that the dual points to. That is the column that the hand-over
between the stages fixes, see `select_allocation_lp_bounds_to_fix!`.
"""
function set_allocation_lp_group_dual!(
        col_dual::AllocationLPColumnVector{Float64},
        group::Vector{Int},
        group_sign::Vector{Float64},
        range::UnitRange{Int},
        dual::Float64,
        col_value::AllocationLPColumnVector{Float64},
        col_lower::AllocationLPColumnVector{Float64},
        col_upper::AllocationLPColumnVector{Float64},
        tolerance::Float64,
    )::Nothing
    for t in range
        column = group[t]
        column_dual = group_sign[t] * dual
        bound = column_dual > 0 ? col_lower[column] : col_upper[column]
        if isfinite(bound) && abs(col_value[column] - bound) ≤ tolerance * max(1.0, abs(bound))
            col_dual[column] = column_dual
            return nothing
        end
    end
    t = first(range)
    col_dual[group[t]] = group_sign[t] * dual
    return nothing
end

"""
Write the solution of the reduced LP to `allocation_model.solution`, as a solution of the full LP:
the values of the eliminated columns follow from P and x0, and the values of the rows from the
matrix. The duals of the kept rows carry over. The reduced cost of a kept column, or the dual of a
ranged row, is the reduced cost of one column of its group, and the other columns get 0, see
`set_allocation_lp_group_dual!`.
"""
function expand_allocation_lp_solution!(allocation_model::AllocationModel)::Nothing
    (; lp, reduction, solution) = allocation_model
    (; col_value, col_dual, row_value, row_dual) = solution
    (; kept_columns, kept_rows, eliminated, p_start, p_column, p_value, x0) = reduction
    z = reduction.col_value

    for (j, column) in enumerate(kept_columns)
        col_value[column] = z[j]
    end
    for (ei, e) in enumerate(eliminated)
        value = x0[ei]
        for q in p_start[ei]:(p_start[ei + 1] - 1)
            value += p_value[q] * z[p_column[q]]
        end
        col_value[e] = value
    end
    mul!(getdata(row_value), lp.A, getdata(col_value))

    fill!(getdata(row_dual), 0.0)
    for (rr, row) in enumerate(kept_rows)
        row_dual[row] = reduction.row_dual[rr]
    end
    fill!(getdata(col_dual), 0.0)
    tolerance = allocation_model.feasibility_tolerance[]
    (; column_group_start, column_group, column_group_sign) = reduction
    for j in eachindex(kept_columns)
        range = column_group_start[j]:(column_group_start[j + 1] - 1)
        set_allocation_lp_group_dual!(
            col_dual, column_group, column_group_sign, range, reduction.col_dual[j],
            col_value, lp.col_lower, lp.col_upper, tolerance,
        )
    end
    (; ranged_source, ranged_group_start, ranged_group, ranged_group_sign) = reduction
    n_kept_row = length(kept_rows)
    for r in eachindex(ranged_source)
        range = ranged_group_start[r]:(ranged_group_start[r + 1] - 1)
        set_allocation_lp_group_dual!(
            col_dual, ranged_group, ranged_group_sign, range, reduction.row_dual[n_kept_row + r],
            col_value, lp.col_lower, lp.col_upper, tolerance,
        )
    end
    return nothing
end

"""
Pass the reduced allocation LP to its HiGHS instance, with the costs and their offset multiplied by
`cost_scale`, like `pass_allocation_lp!` does for the full LP.
"""
function pass_reduced_allocation_lp!(allocation_model::AllocationModel)::Nothing
    (; highs, reduction) = allocation_model
    (; A, col_cost, col_lower, col_upper, row_lower, row_upper) = reduction
    σ = allocation_model.cost_scale[]
    col_cost .*= σ
    n_row, n_column = size(A)
    status = GC.@preserve reduction HiGHS.Highs_passLp(
        highs.ptr,
        n_column,
        n_row,
        length(nonzeros(A)),
        HiGHS.kHighsMatrixFormatColwise,
        HiGHS.kHighsObjSenseMinimize,
        σ * reduction.cost_offset[],
        col_cost,
        col_lower,
        col_upper,
        row_lower,
        row_upper,
        reduction.a_start0,
        reduction.a_index0,
        nonzeros(A),
    )
    status == HiGHS.kHighsStatusError && error("HiGHS did not accept the reduced allocation LP.")
    return nothing
end
