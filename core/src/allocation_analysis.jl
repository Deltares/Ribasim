"""
The names of all columns and all rows of an allocation LP, in their order in the LP, see
`allocation_lp_name`.
"""
function allocation_lp_names(allocation_model::AllocationModel)::Tuple{Vector{String}, Vector{String}}
    n_row, n_column = size(allocation_model.lp.A)
    column_names = Vector{String}(undef, n_column)
    row_names = Vector{String}(undef, n_row)
    for block in instances(AllocationLPColumnBlock.T), key in allocation_lp_keys(allocation_model, block)
        column_names[allocation_lp_column(allocation_model, block, key)] = allocation_lp_name(block, key)
    end
    for block in instances(AllocationLPRowBlock.T), key in allocation_lp_keys(allocation_model, block)
        row_names[allocation_lp_row(allocation_model, block, key)] = allocation_lp_name(block, key)
    end
    return column_names, row_names
end

"The bounds of a column or row as text, like in an LP file"
function allocation_lp_bounds_text(lower::Float64, upper::Float64)::String
    return if lower == upper
        "= $lower"
    elseif isinf(lower) && isinf(upper)
        "free"
    elseif isinf(lower)
        "<= $upper"
    elseif isinf(upper)
        ">= $lower"
    else
        "in [$lower, $upper]"
    end
end

"How far a value lies outside its bounds"
allocation_lp_violation(value::Float64, lower::Float64, upper::Float64)::Float64 =
    max(lower - value, value - upper, 0.0)

"""
An irreducible infeasible subsystem (IIS) of an infeasible allocation LP: a set of rows and column
bounds that contradict each other, which no longer do without any one of them. Each line is a row
with its terms or a column, with its bounds and how much it is violated in the solution of the feasibility relaxation of HiGHS,
which minimizes the sum of the violations in the units of the scaled LP, see `scale_allocation_lp!`.
Without an IIS the list is empty.
"""
function allocation_lp_iis(allocation_model::AllocationModel)::Vector{String}
    (; highs) = allocation_model
    (; A) = allocation_model.lp
    n_row, n_column = size(A)
    # In physical units, so that the violations are too
    pass_allocation_lp!(allocation_model; scaled = false)

    # The default strategy only finds rows that are infeasible by themselves
    set_allocation_lp_option!(
        highs, "iis_strategy", Int(HiGHS.kHighsIisStrategyFromLpRowPriority)
    )
    n_iis_column = Ref{HiGHS.HighsInt}(0)
    n_iis_row = Ref{HiGHS.HighsInt}(0)
    iis_columns = zeros(HiGHS.HighsInt, n_column)
    iis_rows = zeros(HiGHS.HighsInt, n_row)
    status = HiGHS.Highs_getIis(
        highs.ptr,
        n_iis_column,
        n_iis_row,
        iis_columns,
        iis_rows,
        zeros(HiGHS.HighsInt, n_column),
        zeros(HiGHS.HighsInt, n_row),
        zeros(HiGHS.HighsInt, n_column),
        zeros(HiGHS.HighsInt, n_row),
    )
    status == HiGHS.kHighsStatusError && return String[]

    # The solution of the feasibility relaxation, which penalizes every violation in the units of
    # the scaled LP, since in physical units violations of a flow and of a storage don't compare
    column_value = zeros(n_column)
    row_value = zeros(n_row)
    column_penalty = inv.(getdata(allocation_model.lp_scaling.col_scale))
    row_penalty = copy(getdata(allocation_model.lp_scaling.row_scale))
    HiGHS.Highs_feasibilityRelaxation(
        highs.ptr, 1.0, 1.0, 1.0, column_penalty, column_penalty, row_penalty
    )
    HiGHS.Highs_getSolution(highs.ptr, column_value, zeros(n_column), row_value, zeros(n_row))

    column_names, row_names = allocation_lp_names(allocation_model)
    col_lower, col_upper = getdata(allocation_model.lp.col_lower), getdata(allocation_model.lp.col_upper)
    row_lower, row_upper = getdata(allocation_model.lp.row_lower), getdata(allocation_model.lp.row_upper)
    # The transpose has the terms of a row in a column
    A_transposed = sparse(transpose(A))

    lines = String[]
    for row in view(iis_rows, 1:n_iis_row[]) .+ 1
        terms = join(
            (
                string(coefficient < 0 ? "-" : "+", abs(coefficient), " ", column_names[column])
                    for (column, coefficient) in zip(
                        view(rowvals(A_transposed), nzrange(A_transposed, row)),
                        view(nonzeros(A_transposed), nzrange(A_transposed, row)),
                    ) if !iszero(coefficient)
            ),
            " ",
        )
        bounds = allocation_lp_bounds_text(row_lower[row], row_upper[row])
        violation = allocation_lp_violation(row_value[row], row_lower[row], row_upper[row])
        push!(lines, "$(row_names[row]): $terms $bounds => $violation")
    end
    for column in view(iis_columns, 1:n_iis_column[]) .+ 1
        bounds = allocation_lp_bounds_text(col_lower[column], col_upper[column])
        violation =
            allocation_lp_violation(column_value[column], col_lower[column], col_upper[column])
        push!(lines, "$(column_names[column]) $bounds => $violation")
    end
    return lines
end

"""
Check the coefficients of an allocation LP for values that are too small or too large for HiGHS,
by its options small_matrix_value and large_matrix_value. The ranges of the coefficients, costs,
bounds and right hand sides are written to `path`, and every matrix coefficient outside the
thresholds is also logged as an error.
"""
function analyze_allocation_lp_scaling(allocation_model::AllocationModel, path::String)::Nothing
    (; highs) = allocation_model
    (; A) = allocation_model.lp
    threshold = Ref(0.0)
    HiGHS.Highs_getDoubleOptionValue(highs.ptr, "small_matrix_value", threshold)
    threshold_small = threshold[]
    HiGHS.Highs_getDoubleOptionValue(highs.ptr, "large_matrix_value", threshold)
    threshold_large = threshold[]

    column_names, row_names = allocation_lp_names(allocation_model)
    function range_text(values)::String
        magnitudes = [abs(value) for value in values if isfinite(value) && !iszero(value)]
        return isempty(magnitudes) ? "none" : "[$(minimum(magnitudes)), $(maximum(magnitudes))]"
    end

    open(path, "w") do io
        println(io, "Ranges of the absolute values that are finite and nonzero:")
        println(io, "matrix: ", range_text(nonzeros(A)))
        println(io, "cost:   ", range_text(getdata(allocation_model.lp.col_cost)))
        println(io, "bounds: ", range_text(vcat(getdata(allocation_model.lp.col_lower), getdata(allocation_model.lp.col_upper))))
        println(io, "rhs:    ", range_text(vcat(getdata(allocation_model.lp.row_lower), getdata(allocation_model.lp.row_upper))))
        println(io, "Thresholds of HiGHS: small $threshold_small, large $threshold_large")
        for column in axes(A, 2), i in nzrange(A, column)
            coefficient = nonzeros(A)[i]
            # The static pattern has slots that are zero in this LP, which HiGHS ignores
            message = if iszero(coefficient)
                continue
            elseif abs(coefficient) < threshold_small
                "Too small coefficient found"
            elseif abs(coefficient) > threshold_large
                "Too large coefficient found"
            else
                continue
            end
            row = row_names[rowvals(A)[i]]
            println(io, "$message: $coefficient in row $row, column $(column_names[column])")
            @error message row column = column_names[column] coefficient
        end
    end
    return nothing
end
