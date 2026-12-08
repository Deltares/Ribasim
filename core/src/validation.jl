# Allowed types for downstream (to_node_id) nodes given the type of the upstream (from_node_id) node
neighbortypes(nodetype::Symbol) = neighbortypes(Val(config.snake_case(nodetype)))
neighbortypes(::Val{:pump}) = OrderedSet((:basin, :terminal, :level_boundary, :junction))
neighbortypes(::Val{:outlet}) = OrderedSet((:basin, :terminal, :level_boundary, :junction))
neighbortypes(::Val{:user_demand}) =
    OrderedSet((:basin, :terminal, :level_boundary, :junction))
neighbortypes(::Val{:level_demand}) = OrderedSet((:basin,))
neighbortypes(::Val{:basin}) = OrderedSet(
    (
        :linear_resistance,
        :tabulated_rating_curve,
        :manning_resistance,
        :pump,
        :outlet,
        :user_demand,
        :junction,
    )
)
neighbortypes(::Val{:terminal}) = OrderedSet{Symbol}()
neighbortypes(::Val{:junction}) = OrderedSet(
    (
        :basin,
        :junction,
        :linear_resistance,
        :tabulated_rating_curve,
        :manning_resistance,
        :pump,
        :outlet,
        :user_demand,
        :terminal,
        :level_boundary,
    )
)
neighbortypes(::Val{:flow_boundary}) =
    OrderedSet((:basin, :terminal, :level_boundary, :junction))
neighbortypes(::Val{:level_boundary}) =
    OrderedSet((:linear_resistance, :pump, :outlet, :tabulated_rating_curve))
neighbortypes(::Val{:linear_resistance}) = OrderedSet((:basin, :level_boundary, :junction))
neighbortypes(::Val{:manning_resistance}) = OrderedSet((:basin, :junction))
neighbortypes(::Val{:continuous_control}) = OrderedSet((:pump, :outlet))
neighbortypes(::Val{:discrete_control}) = OrderedSet(
    (
        :pump,
        :outlet,
        :tabulated_rating_curve,
        :linear_resistance,
        :manning_resistance,
        :pid_control,
    )
)
neighbortypes(::Val{:pid_control}) = OrderedSet((:pump, :outlet))
neighbortypes(::Val{:tabulated_rating_curve}) =
    OrderedSet((:basin, :terminal, :level_boundary, :junction))
neighbortypes(::Val{:flow_demand}) = OrderedSet(
    (
        :linear_resistance,
        :manning_resistance,
        :tabulated_rating_curve,
        :pump,
        :outlet,
    )
)
neighbortypes(::Val{:observation}) = OrderedSet{Symbol}()
neighbortypes(::Any) = OrderedSet{Symbol}()

# Allowed number of inneighbors and outneighbors per node type
struct n_neighbor_bounds
    in_min::Int
    in_max::Int
    out_min::Int
    out_max::Int
end

# Mucho
const M = typemax(Int)

n_neighbor_bounds_flow(nodetype::Symbol) = n_neighbor_bounds_flow(Val(nodetype))
n_neighbor_bounds_flow(::Val{:Basin}) = n_neighbor_bounds(0, M, 0, M)
n_neighbor_bounds_flow(::Val{:LinearResistance}) = n_neighbor_bounds(1, 1, 1, 1)
n_neighbor_bounds_flow(::Val{:ManningResistance}) = n_neighbor_bounds(1, 1, 1, 1)
n_neighbor_bounds_flow(::Val{:TabulatedRatingCurve}) = n_neighbor_bounds(1, 1, 1, 1)
n_neighbor_bounds_flow(::Val{:LevelBoundary}) = n_neighbor_bounds(0, M, 0, M)
n_neighbor_bounds_flow(::Val{:FlowBoundary}) = n_neighbor_bounds(0, 0, 1, 1)
n_neighbor_bounds_flow(::Val{:Pump}) = n_neighbor_bounds(1, 1, 1, 1)
n_neighbor_bounds_flow(::Val{:Outlet}) = n_neighbor_bounds(1, 1, 1, 1)
n_neighbor_bounds_flow(::Val{:Terminal}) = n_neighbor_bounds(1, M, 0, 0)
# The required links of a Junction depend on its group, see `valid_junction_group`: in a group
# with exactly one Basin a Junction may have only inflows or only outflows. These bounds also
# generate the Python validation, which runs before the Junction groups are simplified.
n_neighbor_bounds_flow(::Val{:Junction}) = n_neighbor_bounds(0, M, 0, M)
n_neighbor_bounds_flow(::Val{:PidControl}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_flow(::Val{:ContinuousControl}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_flow(::Val{:DiscreteControl}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_flow(::Val{:UserDemand}) = n_neighbor_bounds(1, M, 1, 1)
n_neighbor_bounds_flow(::Val{:LevelDemand}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_flow(::Val{:FlowDemand}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_flow(::Val{:Observation}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_flow(nodetype) =
    error("'n_neighbor_bounds_flow' not defined for $nodetype.")

n_neighbor_bounds_control(nodetype::Symbol) = n_neighbor_bounds_control(Val(nodetype))
n_neighbor_bounds_control(::Val{:Basin}) = n_neighbor_bounds(0, 1, 0, 0)
n_neighbor_bounds_control(::Val{:LinearResistance}) = n_neighbor_bounds(0, 1, 0, 0)
n_neighbor_bounds_control(::Val{:ManningResistance}) = n_neighbor_bounds(0, 1, 0, 0)
n_neighbor_bounds_control(::Val{:TabulatedRatingCurve}) = n_neighbor_bounds(0, 1, 0, 0)
n_neighbor_bounds_control(::Val{:LevelBoundary}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_control(::Val{:FlowBoundary}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_control(::Val{:Pump}) = n_neighbor_bounds(0, 2, 0, 0)
n_neighbor_bounds_control(::Val{:Outlet}) = n_neighbor_bounds(0, 2, 0, 0)
n_neighbor_bounds_control(::Val{:Terminal}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_control(::Val{:Junction}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_control(::Val{:PidControl}) = n_neighbor_bounds(0, 1, 1, 1)
n_neighbor_bounds_control(::Val{:ContinuousControl}) = n_neighbor_bounds(0, 0, 1, M)
n_neighbor_bounds_control(::Val{:DiscreteControl}) = n_neighbor_bounds(0, 0, 1, M)
n_neighbor_bounds_control(::Val{:UserDemand}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_control(::Val{:LevelDemand}) = n_neighbor_bounds(0, 0, 1, M)
n_neighbor_bounds_control(::Val{:FlowDemand}) = n_neighbor_bounds(0, 0, 1, 1)
n_neighbor_bounds_control(::Val{:Observation}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_control(nodetype) =
    error("'n_neighbor_bounds_control' not defined for $nodetype.")

n_neighbor_bounds_listen(nodetype::Symbol) = n_neighbor_bounds_listen(Val(nodetype))
n_neighbor_bounds_listen(::Val{:Basin}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:LinearResistance}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:ManningResistance}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:TabulatedRatingCurve}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:LevelBoundary}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:FlowBoundary}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:Pump}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:Outlet}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:Terminal}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:Junction}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:PidControl}) = n_neighbor_bounds(1, M, 0, 0)
n_neighbor_bounds_listen(::Val{:ContinuousControl}) = n_neighbor_bounds(1, M, 0, 0)
n_neighbor_bounds_listen(::Val{:DiscreteControl}) = n_neighbor_bounds(1, M, 0, 0)
n_neighbor_bounds_listen(::Val{:UserDemand}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:LevelDemand}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:FlowDemand}) = n_neighbor_bounds(0, 0, 0, M)
n_neighbor_bounds_listen(::Val{:Observation}) = n_neighbor_bounds(0, 0, 0, 0)
n_neighbor_bounds_listen(nodetype) =
    error("'n_neighbor_bounds_listen' not defined for $nodetype.")

n_neighbor_bounds_observation(nodetype::Symbol) = n_neighbor_bounds_observation(Val(nodetype))
n_neighbor_bounds_observation(::Val{:Basin}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:LinearResistance}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:ManningResistance}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:TabulatedRatingCurve}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:LevelBoundary}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:FlowBoundary}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:Pump}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:Outlet}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:Terminal}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:Junction}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:PidControl}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:ContinuousControl}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:DiscreteControl}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:UserDemand}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:LevelDemand}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:FlowDemand}) = n_neighbor_bounds(0, M, 0, 0)
n_neighbor_bounds_observation(::Val{:Observation}) = n_neighbor_bounds(0, 0, 0, 1)
n_neighbor_bounds_observation(nodetype) =
    error("'n_neighbor_bounds_observation' not defined for $nodetype.")

n_neighbor_bounds(nodetype::Symbol, link_type::LinkType.T) =
    n_neighbor_bounds(nodetype, Val(link_type))
n_neighbor_bounds(nodetype::Symbol, ::Val{LinkType.flow}) = n_neighbor_bounds_flow(nodetype)
n_neighbor_bounds(nodetype::Symbol, ::Val{LinkType.control}) =
    n_neighbor_bounds_control(nodetype)
n_neighbor_bounds(nodetype::Symbol, ::Val{LinkType.listen}) =
    n_neighbor_bounds_listen(nodetype)
n_neighbor_bounds(nodetype::Symbol, ::Val{LinkType.observation}) =
    n_neighbor_bounds_observation(nodetype)
n_neighbor_bounds(nodetype::Symbol, ::Val{LinkType.none}) =
    error("'n_neighbor_bounds' not defined for link type $(LinkType.none).")

controllablefields(nodetype::Symbol) = controllablefields(Val(nodetype))
controllablefields(::Val{:LinearResistance}) = OrderedSet((:resistance,))
controllablefields(::Val{:ManningResistance}) = OrderedSet((:manning_n,))
controllablefields(::Val{:TabulatedRatingCurve}) = OrderedSet((:table,))
controllablefields(::Val{:Pump}) = OrderedSet((:flow_rate,))
controllablefields(::Val{:Outlet}) = OrderedSet((:flow_rate,))
controllablefields(::Val{:PidControl}) =
    OrderedSet((:target, :proportional, :integral, :derivative))
controllablefields(nodetype) = OrderedSet{Symbol}()

"""
The columns by which a table is sorted, see `sorted_table!`.

Unless `unique_rows` opts out, these columns also uniquely identify a row of the table.
"""
function sort_key end
# Not using any fallbacks to avoid forgetting to add the correct sorting.

sort_key(::Type{Schema.Basin.Concentration}) = (:node_id, :substance, :time)
sort_key(::Type{Schema.Basin.ConcentrationExternal}) = (:node_id, :substance, :time)
sort_key(::Type{Schema.Basin.ConcentrationState}) = (:node_id, :substance)
sort_key(::Type{Schema.Basin.MassLoad}) = (:node_id, :substance, :time)
sort_key(::Type{Schema.Basin.Profile}) = (:node_id, :level)
sort_key(::Type{Schema.Basin.State}) = (:node_id,)
sort_key(::Type{Schema.Basin.Static}) = (:node_id,)
sort_key(::Type{Schema.Basin.Subgrid}) = (:subgrid_id, :basin_level)
sort_key(::Type{Schema.Basin.SubgridTime}) = (:subgrid_id, :time, :basin_level)
sort_key(::Type{Schema.Basin.Time}) = (:node_id, :time)

sort_key(::Type{Schema.Junction.Static}) = (:node_id, :to_node_id)

sort_key(::Type{Schema.ContinuousControl.Function}) = (:node_id, :input)
sort_key(::Type{Schema.ContinuousControl.Variable}) =
    (:node_id, :compound_variable_id, :listen_node_id, :variable)

sort_key(::Type{Schema.DiscreteControl.Condition}) =
    (:node_id, :compound_variable_id, :condition_id, :time)
sort_key(::Type{Schema.DiscreteControl.Logic}) = (:node_id, :truth_state)
sort_key(::Type{Schema.DiscreteControl.Variable}) =
    (:node_id, :compound_variable_id, :listen_node_id, :variable)

sort_key(::Type{Schema.FlowBoundary.Concentration}) = (:node_id, :substance, :time)
sort_key(::Type{Schema.FlowBoundary.Static}) = (:node_id,)
sort_key(::Type{Schema.FlowBoundary.Time}) = (:node_id, :time)

sort_key(::Type{Schema.FlowDemand.Static}) = (:node_id, :demand_priority)
sort_key(::Type{Schema.FlowDemand.Time}) = (:node_id, :demand_priority, :time)

sort_key(::Type{Schema.LevelBoundary.Concentration}) = (:node_id, :substance, :time)
sort_key(::Type{Schema.LevelBoundary.Static}) = (:node_id,)
sort_key(::Type{Schema.LevelBoundary.Time}) = (:node_id, :time)

sort_key(::Type{Schema.LevelDemand.Static}) = (:node_id, :demand_priority)
sort_key(::Type{Schema.LevelDemand.Time}) = (:node_id, :demand_priority, :time)

sort_key(::Type{Schema.LinearResistance.Static}) = (:node_id, :control_state)

sort_key(::Type{Schema.ManningResistance.Static}) = (:node_id, :control_state)

sort_key(::Type{Schema.Outlet.Static}) = (:node_id, :control_state)
sort_key(::Type{Schema.Outlet.Time}) = (:node_id, :time)

sort_key(::Type{Schema.PidControl.Static}) = (:node_id, :control_state)
sort_key(::Type{Schema.PidControl.Time}) = (:node_id, :time)

sort_key(::Type{Schema.Pump.Static}) = (:node_id, :control_state)
sort_key(::Type{Schema.Pump.Time}) = (:node_id, :time)

sort_key(::Type{Schema.TabulatedRatingCurve.Static}) = (:node_id, :control_state, :level)
sort_key(::Type{Schema.TabulatedRatingCurve.Time}) = (:node_id, :time, :level)

sort_key(::Type{Schema.UserDemand.Concentration}) = (:node_id, :substance, :time)
sort_key(::Type{Schema.UserDemand.Static}) = (:node_id, :demand_priority)
sort_key(::Type{Schema.UserDemand.Time}) = (:node_id, :demand_priority, :time)

sort_key(::Type{Schema.Observation.Time}) = (:node_id, :variable, :time)

"Get the right sort by function (by in `sort(x; by)`) given the Schema"
sort_by(::StructVector{T}) where {T <: Table} =
    row -> map(k -> getproperty(row, k), sort_key(T))

"""
Whether the rows of a table must be unique by their `sort_key`.

The control variable tables are exempt, since the same variable can be listened to
multiple times, for instance with a different `time_shift`.
"""
unique_rows(::Type{<:Table}) = true
unique_rows(::Type{Schema.ContinuousControl.Variable}) = false
unique_rows(::Type{Schema.DiscreteControl.Variable}) = false

"""
Sort a table in place in the required order.

The parameter initialization code after this assumes the function is sorted, using e.g.
`IterTools.groupby`.

Note that Ribasim-Python also sorts tables in the required order on write.
"""
function sorted_table!(table::StructVector{T})::StructVector{T} where {T <: Table}
    by = sort_by(table)
    # Sort a permutation of the keys and apply it to each column, rather than sorting the
    # rows, so the sorting code is compiled per key type instead of per table type.
    # The key type comes from the schema, since `map` would narrow it to the values: an
    # optional column without missing values would then compile `sortperm` again.
    K = Tuple{map(k -> fieldtype(T, k), sort_key(T))...}
    perm = sortperm(K[by(row) for row in LazyRows(table)])
    foreachfield(column -> permute!(column, perm), table)
    return table
end

"""
Check that the rows of a sorted table are unique by their `sort_key`, logging each duplicated key once.
"""
function valid_unique_rows(table::StructVector{T})::Bool where {T <: Table}
    unique_rows(T) || return true
    key = sort_key(T)
    row_key(i) = NamedTuple{key}(map(k -> getproperty(table, k)[i], key))
    errors = false
    for i in 2:length(table)
        if isequal(row_key(i), row_key(i - 1)) &&
                (i == 2 || !isequal(row_key(i - 1), row_key(i - 2)))
            @error "Duplicate rows found in $(sql_table_name(T)) for $(row_key(i))."
            errors = true
        end
    end
    return !errors
end

"""
Declarative checks on the rows of a table, shared with the Python schemas through `pixi run codegen`.
Every check applies to a single row, so the same result is obtained in Julia and Python.

Missing values pass `bounds` and `allowed`. `ordered`, `finite_if` and `not_all_zero` first
fill in the schema defaults, see `defaults`.
"""
@kwdef struct TableChecks
    "Inclusive (min, max) per column. Use ±Inf for a one-sided bound."
    bounds::Vector{Pair{Symbol, Tuple{Float64, Float64}}} = []
    "Allowed values per column."
    allowed::Vector{Pair{Symbol, Vector{String}}} = []
    "Per column a regular expression that the value must match, which is shared with Python as is, and a description of it for the docs."
    pattern::Vector{Pair{Symbol, Tuple{Regex, String}}} = []
    "Groups of columns that cannot all be zero in a row."
    not_all_zero::Vector{Vector{Symbol}} = []
    """
    Column pairs `low => high` with `low ≤ high`.
    If the table has a `control_state` column, rows with a control state and a missing `low`
    or `high` pass: a missing value there keeps the initial value of the node, not the default.
    """
    ordered::Vector{Pair{Symbol, Symbol}} = []
    "Column pairs `column => flag`: `column` is finite in the rows where `flag` is true."
    finite_if::Vector{Pair{Symbol, Symbol}} = []
end

table_checks(::Type{<:Table}) = TableChecks()

const NON_NEGATIVE = (0.0, Inf)

# The shape of a listen variable, see `listen_variable_type`. The substance or the compound
# variable after the dot is checked against the model when parsing the variables.
const LISTEN_VARIABLE_PATTERN = (
    r"^(level|storage|flow_rate|one|(concentration|concentration_external|compound_variable)\..*)$",
    "one of `level`, `storage`, `flow_rate`, `one`, `concentration.<substance>`, `concentration_external.<substance>` or `compound_variable.<id>`",
)

# Precipitation, surface runoff and drainage are integrated exactly, regardless of the storage,
# so a negative value can remove more water than the Basin holds. A negative potential
# evaporation or infiltration would add water instead, which the other forcings are for.
table_checks(::Type{<:Union{Schema.Basin.Static, Schema.Basin.Time}}) = TableChecks(;
    bounds = [
        name => NON_NEGATIVE for name in
            (:precipitation, :surface_runoff, :potential_evaporation, :drainage, :infiltration)
    ],
)
table_checks(::Type{Schema.Basin.Concentration}) = TableChecks(;
    bounds = [name => NON_NEGATIVE for name in (:drainage, :precipitation, :surface_runoff)],
)
table_checks(
    ::Type{
        <:Union{
            Schema.Basin.ConcentrationState,
            Schema.Basin.ConcentrationExternal,
            Schema.FlowBoundary.Concentration,
            Schema.LevelBoundary.Concentration,
        },
    },
) = TableChecks(; bounds = [:concentration => NON_NEGATIVE])
table_checks(::Type{<:Union{Schema.Pump.Time, Schema.Outlet.Time}}) = TableChecks(;
    bounds = [:flow_rate => NON_NEGATIVE],
    ordered = [:min_flow_rate => :max_flow_rate],
)
# The time tables don't have the allocation_controlled flag, which is in the static table
table_checks(::Type{<:Union{Schema.Pump.Static, Schema.Outlet.Static}}) = TableChecks(;
    bounds = [:flow_rate => NON_NEGATIVE],
    ordered = [:min_flow_rate => :max_flow_rate],
    finite_if = [:max_flow_rate => :allocation_controlled],
)
table_checks(::Type{Schema.FlowBoundary.Static}) =
    TableChecks(; bounds = [:flow_rate => NON_NEGATIVE])
table_checks(::Type{Schema.FlowBoundary.Time}) = TableChecks(;
    bounds = [:flow_rate => NON_NEGATIVE],
    allowed = [:interpolation => [string(Symbol(x)) for x in instances(InterpolationType.T)]],
)
table_checks(::Type{<:Union{Schema.UserDemand.Static, Schema.UserDemand.Time}}) =
    TableChecks(; bounds = [:return_factor => (0.0, 1.0), :demand => NON_NEGATIVE])
table_checks(::Type{Schema.Junction.Static}) =
    TableChecks(; bounds = [:fraction => (0.0, 1.0)])
table_checks(::Type{Schema.DiscreteControl.Variable}) = TableChecks(;
    pattern = [:variable => LISTEN_VARIABLE_PATTERN],
)
table_checks(::Type{Schema.ContinuousControl.Variable}) =
    TableChecks(; pattern = [:variable => LISTEN_VARIABLE_PATTERN])
table_checks(::Type{Schema.ManningResistance.Static}) =
    TableChecks(; not_all_zero = [[:profile_width, :profile_slope]])
# A missing threshold_low equals threshold_high, so it passes
table_checks(::Type{Schema.DiscreteControl.Condition}) =
    TableChecks(; ordered = [:threshold_low => :threshold_high])
table_checks(::Type{<:Union{Schema.LevelDemand.Static, Schema.LevelDemand.Time}}) =
    TableChecks(; ordered = [:min_level => :max_level])

"The value of a column in a row, or its schema default if it is missing."
filled(::Type{T}, column::Symbol, value) where {T <: Table} =
    ismissing(value) ? schema_default(T, Val(column)) : value

"""
Check each row of a table against its `table_checks`, logging an error for every failing row.
"""
function valid_rows(table::StructVector{T})::Bool where {T <: Table}
    checks = table_checks(T)
    errors = false
    name = sql_table_name(T)
    has_control_state = hasproperty(table, :control_state)

    function fail(i, rule, column)
        @error "Invalid row in `$name`: $rule." node_id = hasproperty(table, :node_id) ?
            table.node_id[i] : nothing row = i column
        return errors = true
    end

    for (column, (lo, hi)) in checks.bounds
        values = getproperty(table, column)
        for i in eachindex(values)
            v = values[i]
            ismissing(v) || lo <= v <= hi || fail(i, "`$column` must be in [$lo, $hi]", column)
        end
    end

    for (column, allowed) in checks.allowed
        values = getproperty(table, column)
        for i in eachindex(values)
            v = values[i]
            ismissing(v) || v in allowed || fail(i, "`$column` must be one of $allowed", column)
        end
    end

    for (column, (regex, _)) in checks.pattern
        values = getproperty(table, column)
        for i in eachindex(values)
            v = values[i]
            ismissing(v) || occursin(regex, v) ||
                fail(i, "`$column` must match `$(regex.pattern)`", column)
        end
    end

    for columns in checks.not_all_zero
        data = map(c -> getproperty(table, c), columns)
        for i in eachindex(first(data))
            if all(zip(columns, data)) do (c, d)
                    isequal(filled(T, c, d[i]), 0)
                end
                fail(i, "`$(join(columns, "`, `"))` cannot all be zero", first(columns))
            end
        end
    end

    for (low, high) in checks.ordered
        lows, highs = getproperty(table, low), getproperty(table, high)
        for i in eachindex(lows)
            if has_control_state &&
                    !ismissing(table.control_state[i]) &&
                    (ismissing(lows[i]) || ismissing(highs[i]))
                continue
            end
            l, h = filled(T, low, lows[i]), filled(T, high, highs[i])
            # Without a default there is nothing to compare
            (isnothing(l) || isnothing(h)) && continue
            l <= h || fail(i, "`$low` ($l) is larger than `$high` ($h)", low)
        end
    end

    for (column, flag) in checks.finite_if
        values, flags = getproperty(table, column), getproperty(table, flag)
        for i in eachindex(values)
            v, f = filled(T, column, values[i]), filled(T, flag, flags[i])
            (isnothing(v) || isnothing(f)) && continue
            (f === true && !isfinite(v)) && fail(i, "`$column` must be finite if `$flag`", column)
        end
    end

    return !errors
end

"""
Check that the return_factor and min_level of each UserDemand node are the same for all its
demand priorities (at the same time), since they cannot differ per demand priority.
"""
function valid_user_demand_parameters(
        table::StructVector{T},
    )::Bool where {T <: Union{Schema.UserDemand.Static, Schema.UserDemand.Time}}
    errors = false
    for node_group in IterTools.groupby(row -> row.node_id, table)
        parameters = Dict{Union{Nothing, DateTime}, Tuple{Float64, Union{Float64, Missing}}}()
        for row in node_group
            time = T <: Schema.UserDemand.Time ? row.time : nothing
            row_parameters = (row.return_factor, row.min_level)
            if !isequal(get!(parameters, time, row_parameters), row_parameters)
                @error "The return_factor and min_level of UserDemand #$(row.node_id) must be the same for all demand priorities."
                errors = true
                break
            end
        end
    end
    return !errors
end

"""
Check that the min_level of a UserDemand is not below the bottom of the Basin(s) it abstracts
from. The reduction of the abstraction for low storage works from the bottom, so a lower
min_level would never be reached, which is more likely a mistake than intended. An empty
min_level, which means no minimum level, is read as -Inf and passes.
"""
function valid_user_demand_min_level_above_bottom(
        user_demand::UserDemand,
        basin::Basin,
    )::Bool
    errors = false
    for (id, inflow_links, min_level) in
        zip(user_demand.node_id, user_demand.inflow_links, user_demand.min_level)
        for link_metadata in inflow_links
            id_in = link_metadata.link[1]
            id_in.is_basin || continue
            basin_bottom_level = basin_bottom(basin, id_in)
            if -Inf < min_level < basin_bottom_level
                @error "The min_level of $id is below the bottom of source $id_in. Set it at or above the bottom, or leave it empty for no minimum level." min_level basin_bottom_level
                errors = true
            end
        end
    end
    return !errors
end

function valid_config(config::Config)::Bool
    errors = false

    if config.starttime >= config.endtime
        errors = true
        @error "The model starttime must be before the endtime."
    end

    (; reduced_implicit_solve) = config.solver
    if !isnothing(reduced_implicit_solve) &&
            reduced_implicit_solve &&
            !use_reduced_implicit_solve(config.solver)
        errors = true
        @error "The reduced implicit solve is not supported by solver algorithm \
            $(config.solver.algorithm), only by $(join(reduced_implicit_solve_algorithms(), ", "))."
    end

    (; intervention_interval, dt, dtmin, dtmax, reltol_linearization) = config.allocation
    if !isnothing(reltol_linearization)
        @warn "The allocation.reltol_linearization setting is deprecated and ignored, it can be removed from the TOML." reltol_linearization
    end
    if !(0 < intervention_interval < Inf)
        errors = true
        @error "The allocation intervention_interval must be positive and finite." intervention_interval
    else
        for (name, value) in (("dtmin", dtmin), ("dtmax", dtmax), ("dt", dt))
            if !isnothing(value) && value > intervention_interval
                @warn "allocation.$name is larger than allocation.intervention_interval and is reduced to it. Increase intervention_interval to use a larger timestep." value intervention_interval
            end
        end
        dtmin, dtmax = allocation_timestep_bounds(config)
        if !(0 < dtmin ≤ dtmax)
            errors = true
            @error "The allocation timesteps must satisfy 0 < dtmin ≤ dtmax, after limiting both to intervention_interval." dtmin dtmax intervention_interval
        end
    end
    if !isnothing(dt) && !(dt > 0)
        errors = true
        @error "The fixed allocation timestep dt must be positive." dt
    end

    valid_results_config(config.results) || (errors = true)

    return !errors
end

function valid_results_config(results::Results)::Bool
    errors = false
    (; compression_level, significant_bits) = results

    if !(0 <= compression_level <= 9)
        errors = true
        @error "The results compression_level must be between 0 and 9." compression_level
    end
    if !(0 <= significant_bits <= 52)
        errors = true
        @error "The results significant_bits must be between 1 and 52, or 0 to disable quantization." significant_bits
    end

    return !errors
end

function valid_nodes(db::DB)::Bool
    errors = false

    sql = "SELECT node_id FROM Node GROUP BY node_id HAVING COUNT(*) > 1"
    node_ids = only(execute(columntable, db, sql))
    for node_id in node_ids
        errors = true
        @error "Multiple occurrences of node_id $node_id found in Node table."
    end

    return !errors
end

function database_warning(db::DB)::Nothing
    cols = SQLite.columns(db, "Link")
    if "subnetwork_id" in cols.name
        @warn "The 'subnetwork_id' column in the 'Link' table is deprecated since ribasim v2025.1."
    end
    return nothing
end

"""
Test for each node given its node type whether the nodes that
# are downstream ('down-link') of this node are of an allowed type
"""
function valid_links(graph::MetaGraph)::Bool
    errors = false
    for e in edges(graph)
        id_src = label_for(graph, e.src)
        id_dst = label_for(graph, e.dst)
        type_src = graph[id_src].type
        type_dst = graph[id_dst].type

        if !(type_dst in neighbortypes(type_src))
            errors = true
            @error "Cannot connect a $type_src to a $type_dst." id_src id_dst
        end
    end
    return !errors
end

"""
Test whether a connected group of Junctions has the links it needs. The Junctions must form a
tree, together with the Basin if the group has exactly one Basin as a neighbor. Such a group
connects each other neighbor to that Basin, so each of its Junctions needs at least two links.
Otherwise a Junction connects its upstream with its downstream nodes, so it needs both.
"""
function valid_junction_group(
        graph::MetaGraph,
        group::Vector{NodeID},
        basin_ids::Vector{NodeID},
    )::Bool
    errors = false
    has_one_basin = length(basin_ids) == 1
    n_tree_links = 0
    for junction_id in group
        n_in = 0
        n_out = 0
        for neighbor in inflow_ids(graph, junction_id)
            n_in += 1
            n_tree_links +=
                is_plain_junction(neighbor) ||
                (has_one_basin && neighbor.type == NodeType.Basin)
        end
        for neighbor in outflow_ids(graph, junction_id)
            n_out += 1
            n_tree_links += has_one_basin && neighbor.type == NodeType.Basin
        end
        if has_one_basin
            if n_in + n_out < 2
                errors = true
                @error "$junction_id must have at least 2 flow links (got $(n_in + n_out))."
            end
        elseif n_in < 1 || n_out < 1
            errors = true
            @error "$junction_id must have at least 1 flow inneighbor and 1 flow outneighbor (got $n_in and $n_out), since its Junction group does not have exactly one Basin as a neighbor."
        end
    end
    # A tree has one link less than nodes, and each link is counted once
    if n_tree_links != length(group) + has_one_basin - 1
        errors = true
        @error "The links of a Junction group must form a tree, without cycles." basin_ids group
    end
    return !errors
end

function valid_pid_connectivity(
        pid_control_node_id::Vector{NodeID},
        pid_control_listen_node_id::Vector{NodeID},
        graph::MetaGraph,
    )::Bool
    errors = false

    for (pid_control_id, listen_id) in zip(pid_control_node_id, pid_control_listen_node_id)
        if listen_id.type !== NodeType.Basin
            @error "Listen node $listen_id of $pid_control_id is not a Basin"
            errors = true
        end

        controlled_id =
            only(outneighbor_labels_type(graph, pid_control_id, LinkType.control))
        @assert controlled_id.type in [NodeType.Pump, NodeType.Outlet]

        id_inflow = inflow_id(graph, controlled_id)
        id_outflow = outflow_id(graph, controlled_id)

        if listen_id ∉ [id_inflow, id_outflow]
            errors = true
            @error "PID listened $listen_id is not on either side of controlled $controlled_id."
        end
    end

    return !errors
end

"""
Validate the entries for a single subgrid element.

The subgrid levels can repeat, since the h(h) relation can have flat segments, for instance
for an element with a bed level above the lowest Basin level. The Basin levels, at which
the relation is interpolated, must be unique, which is checked as part of the table row
uniqueness validation.
"""
function valid_subgrid(
        subgrid_id::Int32,
        node_id::Int32,
        node_to_basin::Dict{Int32, NodeID},
    )::Bool
    valid = node_id in keys(node_to_basin)
    valid || @error "The node_id of the Basin / subgrid does not exist." node_id subgrid_id
    return valid
end

"""
Validate Outlet or Pump `min_upstream_level` and fill in default values
"""
function valid_min_upstream_level!(
        graph::MetaGraph,
        node::Union{Outlet, Pump},
        basin::Basin,
    )::Bool
    errors = false
    for (id, min_upstream_level) in zip(node.node_id, node.min_upstream_level)
        id_in = inflow_id(graph, id)
        if id_in.is_basin
            basin_bottom_level = basin_bottom(basin, id_in)
            if all(==(-Inf), min_upstream_level.u)
                min_upstream_level.u .= basin_bottom_level
            elseif minimum(min_upstream_level.u) < basin_bottom_level
                @error "Minimum upstream level of $id is lower than bottom of upstream $id_in" min_upstream_level basin_bottom_level
                errors = true
            end
        end
    end
    return !errors
end

"""
Allocation-controlled pumps and outlets require a finite capacity, otherwise the
allocation problem can be unbounded.

Both the currently active `max_flow_rate` and the ones from all control states are
checked, so a control state update cannot make the allocation problem unbounded
later in the simulation.
"""
function valid_allocation_flow_capacity(node::Union{Outlet, Pump})::Bool
    errors = false

    function check_max_flow_rate(node_id, allocation_controlled, max_flow_rate)
        allocation_controlled || return
        if any(!isfinite, max_flow_rate.u)
            @error "Allocation-controlled $node_id requires a finite max_flow_rate."
            errors = true
        end
        return
    end

    for (node_id, allocation_controlled, max_flow_rate) in
        zip(node.node_id, node.allocation_controlled, node.max_flow_rate)
        check_max_flow_rate(node_id, allocation_controlled, max_flow_rate)
    end

    for ((node_id, _), control_state_update) in node.control_mapping
        allocation_controlled =
            control_state_update.allocation_controlled ||
            node.allocation_controlled[node_id.idx]
        for parameter_update in control_state_update.itp_update_constant
            parameter_update.name == :max_flow_rate || continue
            check_max_flow_rate(node_id, allocation_controlled, parameter_update.value)
        end
    end

    return !errors
end

"""
Check that `min_flow_rate` of the Pump or Outlet nodes is never larger than `max_flow_rate`.

This is checked for the initial parameters, and for those of each control state applied on
top of them.
"""
function valid_flow_rate_bounds(node::Union{Outlet, Pump})::Bool
    errors = false

    function check_bounds(node_id, min_flow_rate, max_flow_rate, control_state)
        # Both only jump at their data points
        for t in union(min_flow_rate.t, max_flow_rate.t)
            lower, upper = min_flow_rate(t), max_flow_rate(t)
            if lower > upper
                @error "The min_flow_rate of $node_id is larger than its max_flow_rate." min_flow_rate =
                    lower max_flow_rate = upper control_state
                errors = true
                return
            end
        end
        return
    end

    for (node_id, min_flow_rate, max_flow_rate) in
        zip(node.node_id, node.min_flow_rate, node.max_flow_rate)
        check_bounds(node_id, min_flow_rate, max_flow_rate, nothing)
    end

    for ((node_id, control_state), control_state_update) in node.control_mapping
        min_flow_rate = node.min_flow_rate[node_id.idx]
        max_flow_rate = node.max_flow_rate[node_id.idx]
        updates_bounds = false
        for parameter_update in control_state_update.itp_update_constant
            if parameter_update.name == :min_flow_rate
                min_flow_rate = parameter_update.value
                updates_bounds = true
            elseif parameter_update.name == :max_flow_rate
                max_flow_rate = parameter_update.value
                updates_bounds = true
            end
        end
        updates_bounds &&
            check_bounds(node_id, min_flow_rate, max_flow_rate, control_state)
    end

    return !errors
end

function valid_tabulated_curve_level(
        graph::MetaGraph,
        tabulated_rating_curve::TabulatedRatingCurve,
        basin::Basin,
    )::Bool
    errors = false
    for (id, index_lookup) in zip(
            tabulated_rating_curve.node_id,
            tabulated_rating_curve.current_interpolation_index,
        )
        id_in = inflow_id(graph, id)
        if id_in.is_basin
            basin_bottom_level = basin_bottom(basin, id_in)
            # for the complete timeseries this needs to hold
            for interpolation_index in index_lookup.u
                qh = tabulated_rating_curve.interpolations[interpolation_index]
                h_min = qh.t[2]
                if h_min < basin_bottom_level
                    @error "Lowest level of $id is lower than bottom of upstream $id_in" h_min basin_bottom_level
                    errors = true
                end
            end
        end
    end
    return !errors
end

function incomplete_subnetwork(
        graph::MetaGraph,
        node_ids::OrderedDict{Int32, OrderedSet{NodeID}},
        allocation_active::Bool,
    )::Bool
    errors = false

    # analyze the subnetwork without the Junction nodes that were removed from the graph
    node_ids_without_junctions = OrderedDict{Int32, OrderedSet{NodeID}}()
    for (subnetwork_id, node_ids_in_subnetwork) in node_ids
        node_ids_without_junctions[subnetwork_id] =
            OrderedSet(filter(!is_plain_junction, node_ids_in_subnetwork))
    end


    if allocation_active
        for (subnetwork_id, node_ids_in_subnetwork) in node_ids_without_junctions
            subnetwork, _ =
                induced_subgraph(graph, code_for.(Ref(graph), node_ids_in_subnetwork))
            if !is_connected(subnetwork)
                @error "All nodes in subnetwork $subnetwork_id should be connected"
                errors = true
            end
        end
    end
    return errors
end

function non_positive_subnetwork_id(graph::MetaGraph)::Bool
    errors = false
    for subnetwork_id in keys(graph[].node_ids)
        if (subnetwork_id <= 0)
            @error "Allocation network id $subnetwork_id needs to be a positive integer."
            errors = true
        end
    end
    return errors
end

"""
Test for each node given its node type whether it has an allowed
number of flow/control inneighbors and outneighbors
"""
function valid_n_neighbors(graph::MetaGraph)::Bool
    errors = false

    for node_type in node_types
        errors |= !valid_n_neighbors(node_type, graph)
    end

    errors |= !valid_junction_connectivity(graph)

    return !errors
end

"""
Validate the connectivity of the Junction nodes that divide the flow or supply a UserDemand
(the routed Junction nodes, which have rows in `Junction / static`), and of the UserDemand nodes
that abstract from them. The other Junction nodes were removed from the graph already.
"""
function valid_junction_connectivity(graph)
    errors = false
    source_types = (
        NodeType.Pump,
        NodeType.Outlet,
        NodeType.TabulatedRatingCurve,
        NodeType.FlowBoundary,
        NodeType.UserDemand,
    )
    target_types =
        (NodeType.Basin, NodeType.LevelBoundary, NodeType.Terminal, NodeType.UserDemand)

    for id in labels(graph)
        if id.type == NodeType.UserDemand
            n_routed_in = 0
            n_other_in = 0
            for inflow_id in inflow_ids(graph, id)
                if inflow_id.is_routed
                    n_routed_in += 1
                else
                    n_other_in += 1
                end
            end
            if !iszero(n_routed_in) && (n_routed_in + n_other_in > 1)
                @error "$id must have either one or more Basin inflow links, or exactly one inflow link from a Junction that divides the flow or supplies a UserDemand."
                errors = true
            end
        elseif id.is_routed
            n_user_demand_out = 0
            n_other_out = 0
            for outflow_id in outflow_ids(graph, id)
                if outflow_id.type == NodeType.UserDemand
                    n_user_demand_out += 1
                elseif outflow_id.is_routed || outflow_id.type in target_types
                    n_other_out += 1
                else
                    @error "$id divides the flow or supplies a UserDemand, so it cannot flow into $outflow_id: it has no level, and it can only flow into Basin, LevelBoundary, Terminal, UserDemand or Junction nodes."
                    errors = true
                end
            end
            for inflow_id in inflow_ids(graph, id)
                if !(inflow_id.is_routed || inflow_id.type in source_types)
                    @error "$id divides the flow or supplies a UserDemand, so its inflow must come from a Pump, Outlet, TabulatedRatingCurve, FlowBoundary, UserDemand or such a Junction, not from $inflow_id."
                    errors = true
                end
            end
            if isempty(inflow_ids(graph, id))
                @error "$id has rows in Junction / static but no inflow link."
                errors = true
            end
            if n_user_demand_out > 1
                @error "$id cannot have more than one UserDemand outflow."
                errors = true
            elseif iszero(n_other_out)
                @error "$id cannot only flow out into a UserDemand node, the remainder flow needs somewhere to go."
                errors = true
            end
        end
    end

    return !errors
end

function valid_n_neighbors(node_name::Symbol, graph::MetaGraph)::Bool
    node_type = NodeType.T(node_name)

    errors = false
    for node_id in labels(graph)
        node_id.type == node_type || continue
        # listen links are not part of the graph, only validated in python
        for link_type in (LinkType.flow, LinkType.control)
            bounds = n_neighbor_bounds(node_name, link_type)
            n_inneighbors =
                count(x -> true, inneighbor_labels_type(graph, node_id, link_type))
            n_outneighbors =
                count(x -> true, outneighbor_labels_type(graph, node_id, link_type))

            if n_inneighbors < bounds.in_min
                @error "$node_id must have at least $(bounds.in_min) $link_type inneighbor(s) (got $n_inneighbors)."
                errors = true
            end

            if n_inneighbors > bounds.in_max
                @error "$node_id can have at most $(bounds.in_max) $link_type inneighbor(s) (got $n_inneighbors)."
                errors = true
            end

            if n_outneighbors < bounds.out_min
                @error "$node_id must have at least $(bounds.out_min) $link_type outneighbor(s) (got $n_outneighbors)."
                errors = true
            end

            if n_outneighbors > bounds.out_max
                @error "$node_id can have at most $(bounds.out_max) $link_type outneighbor(s) (got $n_outneighbors)."
                errors = true
            end
        end
    end
    return !errors
end

"Check that only supported link types are declared."
function valid_link_types(db::DB)::Bool
    link_rows = execute(
        db,
        "SELECT link_id, from_node_id, to_node_id, link_type FROM Link ORDER BY link_id",
    )
    errors = false

    for (; link_id, from_node_id, to_node_id, link_type) in link_rows
        if link_type ∉ ["flow", "control", "listen", "observation"]
            errors = true
            @error "Invalid link type '$link_type' for link #$link_id from node #$from_node_id to node #$to_node_id."
        end
    end
    return !errors
end


"""
The pairs `(i, j)` of conditions of a DiscreteControl node where condition `j` can only be
true if condition `i` is: both compare the same compound variable, and the thresholds of `i`
are never higher than those of `j`.
"""
function implied_conditions(
        compound_variables::Vector{CompoundVariable},
    )::Vector{Tuple{Int, Int}}
    implications = Tuple{Int, Int}[]
    # The index in the truth state of the condition before the first one of a compound variable
    offset = 0
    for compound_variable in compound_variables
        (; threshold_high, threshold_low) = compound_variable
        for i in eachindex(threshold_high), j in eachindex(threshold_high)
            i == j && continue
            never_higher = all((threshold_high, threshold_low)) do threshold
                all(
                    t -> threshold[i](t) <= threshold[j](t),
                    union(threshold[i].t, threshold[j].t),
                )
            end
            never_higher && push!(implications, (offset + i, offset + j))
        end
        offset += length(threshold_high)
    end
    return implications
end

"""
The first `limit` truth states without a control state that can occur given the
`implications`, see `implied_conditions`.
"""
function undefined_truth_states(
        logic_mapping::OrderedDict{Vector{Bool}, String},
        n_conditions::Int,
        implications::Vector{Tuple{Int, Int}},
        limit::Int,
    )::Vector{Vector{Bool}}
    undefined = Vector{Bool}[]
    truth_state = Bool[]

    # Extend the truth state one condition at a time, skipping those that cannot occur,
    # so that not all 2ⁿ truth states have to be visited
    function search()
        length(undefined) == limit && return
        if length(truth_state) == n_conditions
            haskey(logic_mapping, truth_state) || push!(undefined, copy(truth_state))
            return
        end
        for value in (false, true)
            push!(truth_state, value)
            possible = all(implications) do (i, j)
                max(i, j) > length(truth_state) || truth_state[i] || !truth_state[j]
            end
            possible && search()
            pop!(truth_state)
        end
        return
    end

    search()
    return undefined
end

"""
Warn about truth states of a DiscreteControl node without a control state, since the
simulation stops when one occurs. This is not an error, since the listened values may never
lead to such a truth state.
"""
function warn_undefined_truth_states(
        node_id::NodeID,
        logic_mapping::OrderedDict{Vector{Bool}, String},
        compound_variables::Vector{CompoundVariable};
        max_listed::Int = 10,
    )::Nothing
    n_conditions = sum(
        compound_variable -> length(compound_variable.threshold_high),
        compound_variables,
    )
    undefined = undefined_truth_states(
        logic_mapping,
        n_conditions,
        implied_conditions(compound_variables),
        max_listed + 1,
    )
    isempty(undefined) && return nothing

    listed = join(convert_truth_state.(first(undefined, max_listed)), ", ")
    length(undefined) > max_listed && (listed *= ", ...")
    @warn "$node_id has no control state for the truth state(s): $listed. The simulation stops with an error if one of these occurs."
    return nothing
end

"""
Check:
- whether control states are defined for discrete controlled nodes;
- Whether the supplied truth states have the proper length;
- Whether time_shift is only supplied for condition variables given by a time-series.

Warns about truth states without a control state.
"""
function valid_discrete_control(p::ParametersIndependent, config::Config)::Bool
    (; discrete_control, graph) = p
    (; node_id, logic_mapping) = discrete_control

    t_end = seconds_since(config.endtime, config.starttime)
    errors = false

    for (id, compound_variables) in zip(node_id, discrete_control.compound_variables)

        # The number of conditions of this DiscreteControl node
        n_conditions = sum(
            length(compound_variable.threshold_high) for
                compound_variable in compound_variables
        )

        # The control states of this DiscreteControl node
        control_states_discrete_control = OrderedSet{String}()

        # The truth states of this DiscreteControl node with the wrong length
        truth_states_wrong_length = Vector{Bool}[]

        for (truth_state, control_state) in logic_mapping[id.idx]
            push!(control_states_discrete_control, control_state)

            if length(truth_state) != n_conditions
                push!(truth_states_wrong_length, truth_state)
            end
        end

        if isempty(truth_states_wrong_length)
            warn_undefined_truth_states(id, logic_mapping[id.idx], compound_variables)
        else
            errors = true
            @error "$id has $n_conditions condition(s), which is inconsistent with these truth state(s): $(convert_truth_state.(truth_states_wrong_length))."
        end

        # Check whether these control states are defined for the
        # control outneighbors
        for id_outneighbor in outneighbor_labels_type(graph, id, LinkType.control)

            # Node object for the outneighbor node type
            node = getfield(p, graph[id_outneighbor].type)

            # Get control states of the controlled node
            control_states_controlled = OrderedSet{String}()

            # It is known that this node type has a control mapping, otherwise
            # connectivity validation would have failed.
            for (controlled_id, control_state) in keys(node.control_mapping::OrderedDict{Tuple{NodeID, String}, ControlStateUpdate})
                if controlled_id == id_outneighbor
                    push!(control_states_controlled, control_state)
                end
            end

            undefined_control_states =
                setdiff(control_states_discrete_control, control_states_controlled)

            if !isempty(undefined_control_states)
                undefined_list = collect(undefined_control_states)
                @error "These control states from $id are not defined for controlled $id_outneighbor: $undefined_list."
                errors = true
            end
        end

        # Validate time_shift
        for compound_variable in flatten_compound_variables(compound_variables)
            for subvariable in compound_variable.subvariables
                if !iszero(subvariable.time_shift)
                    node_type = subvariable.listen_node_id.type
                    if node_type ∉ [NodeType.FlowBoundary, NodeType.LevelBoundary]
                        errors = true
                        @error "Time shift supplied for non-timeseries listen variable '$(subvariable.variable)' from listen node $(subvariable.listen_node_id)."
                    else
                        node = getfield(p, graph[subvariable.listen_node_id].type)
                        interpolation =
                            getfield(node, Symbol(subvariable.variable))[subvariable.listen_node_id.idx]
                        if t_end + subvariable.time_shift > interpolation.t[end]
                            errors = true
                            @error "Time shift for listen variable '$(subvariable.variable)' from listen node $(subvariable.listen_node_id) goes past timeseries end during simulation."
                        end
                    end
                end
            end
        end
    end

    return !errors
end

"The compound variables including all compound variables nested in them."
function flatten_compound_variables(compound_variables::Vector{CompoundVariable})
    flat = CompoundVariable[]
    for compound_variable in compound_variables
        push!(flat, compound_variable)
        append!(flat, flatten_compound_variables(compound_variable.nested))
    end
    return flat
end

function valid_demand_priorities(
        demand_priorities::Vector{Int32},
        use_allocation::Bool,
    )::Bool
    return !(use_allocation && any(iszero, demand_priorities))
end

function valid_time_interpolation(
        times::Vector{Float64},
        parameter::AbstractVector,
        node_id::NodeID,
        cyclic_time::Bool,
    )::Bool
    errors = false

    if !allunique(times)
        errors = true
        @error "(One of) the time series for $node_id has repeated times, this can not be interpolated."
    end

    if cyclic_time
        if !(all(isnan, parameter) || (first(parameter) == last(parameter)))
            errors = true
            @error "$node_id is denoted as cyclic but in (one of) its time series the first and last value are not the same."
        end

        if length(times) < 2
            errors = true
            @error "$node_id is denoted as cyclic but (one of) its time series has fewer than 2 data points."
        end
    end

    return !errors
end

"""
Validates the initialisation of basins. Each basin at least need a level-area or level-storage relationship.
We recommend to initialise all basins in the same way, which can be level-area, level-storage or both.
If basins diverge from this recommendation we log info about it for the modeler.
Returns whether the profiles are valid.
"""
function validate_consistent_basin_initialization(
        profiles::StructVector{Schema.Basin.Profile},
    )::Bool
    errors::Bool = false

    init_with_area = Int32[]
    init_with_storage = Int32[]
    init_with_both = Int32[]

    for group in IterTools.groupby(row -> row.node_id, profiles)
        group_level = getproperty.(group, :level)
        group_area = getproperty.(group, :area)
        group_storage = getproperty.(group, :storage)
        node_id = group[1].node_id

        n = length(group_level)
        if n < 2
            errors = true
            @error "Basin #$node_id profile must have at least two data points, got $n."
        end
        if !allunique(group_level)
            errors = true
            @error "$node_id profile has repeated levels, this cannot be interpolated."
        end

        if all(ismissing, group_area) && all(ismissing, group_storage)
            @error "Basin at node $node_id is missing both area-level and storage-level input. At least specify area or storage data"
            errors = true
        end

        if all(ismissing, group_area)
            push!(init_with_storage, node_id)
        elseif all(ismissing, group_storage)
            push!(init_with_area, node_id)
        else
            push!(init_with_both, node_id)
        end

        if !ismissing(group_area[1]) && (group_area[1] <= 0.0)
            @error "Basin at node $node_id has non-positive area input at level $(group_level[1])"
            errors = true
        end

        if !issorted(group_storage)
            @error "Basin at node $node_id has non-monotonic storage input. Storage must always be increasing."
            errors = true
        end

        if any(ismissing, group_area) && !all(ismissing, group_area)
            @error "Basin has missing area input at node: $node_id"
            errors = true
        end
        if any(ismissing, group_storage) && !all(ismissing, group_storage)
            @error "Basin has missing storage input data at node: $node_id"
            errors = true
        end
    end

    if count(x -> !isempty(x), (init_with_area, init_with_storage, init_with_both)) > 1
        @info "Not all basins are initialised with the same input type"
        if !isempty(init_with_area)
            @info "Basins initialized with area-level input:" node_ids = init_with_area
        end
        if !isempty(init_with_storage)
            @info "Basins initialized with storage-level input:" node_ids =
                init_with_storage
        end
        if !isempty(init_with_both)
            @info "Basins initialized with area-level and storage-level input:" node_ids =
                init_with_both
        end
    end

    return !errors
end

function invalid_nested_interpolation_times(
        interpolations_min::Vector{ScalarConstantInterpolation};
        interpolations_max::Vector{ScalarConstantInterpolation} = fill(
            trivial_constant_itp(; val = Inf),
            length(interpolations_min),
        ),
    )::Vector{Float64}
    n_itp = length(interpolations_min)
    n_itp_ = length(interpolations_max)
    @assert n_itp == n_itp_

    tstops = reduce(vcat, getfield.(interpolations_min, :t))
    append!(tstops, reduce(vcat, getfield.(interpolations_max, :t)))
    sort!(unique!(tstops))

    out = zeros(2 * n_itp)

    out_min = view(out, 1:n_itp)
    out_max = view(out, (2 * n_itp):-1:(n_itp + 1))

    t_error = Float64[]

    for t in tstops
        map!(itp -> itp(t), out_min, interpolations_min)
        map!(itp -> itp(t), out_max, interpolations_max)

        if !issorted(filter(!isnan, out))
            push!(t_error, t)
        end
    end
    return t_error
end
