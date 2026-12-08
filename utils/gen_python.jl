import Ribasim
using Dates: DateTime
using InteractiveUtils: subtypes
using OteraEngine: Template
using DataStructures: OrderedSet

"""
Map a Julia type to the best matching Python type.

If a Bool or Int32 can also be Missing, use the Pandas ExtensionDtype to support that.
Otherwise, use the more widely used default pandas types for maximum compatibility.
"""
python_type(::Type{Union{Missing, T}}) where {T} = python_nullable_type(T)

python_type(::Type{<:String}) = "pd.StringDtype"
python_type(::Type{<:Int32}) = "np.int32"
python_type(::Type{<:Float64}) = "float"
python_type(::Type{<:DateTime}) = "pd.Timestamp"

python_nullable_type(::Type{<:Int32}) = "pd.Int32Dtype"
python_nullable_type(::Type{<:Bool}) = "pd.BooleanDtype"
python_nullable_type(x::Type{<:String}) = python_type(x)
python_nullable_type(x::Type{<:Float64}) = python_type(x)
python_nullable_type(x::Type{<:DateTime}) = python_type(x)

is_nullable(::Any) = "False"
is_nullable(::Type{T}) where {T >: Union{Missing}} = "True"

function strip_prefix(T::DataType)
    n = string(T)
    (p, _) = occursin('V', n) ? rsplit(n, 'V'; limit = 2) : (n, "")
    return string(last(rsplit(p, '.'; limit = 2)))
end

function get_models()
    """
    Set up models including field properties for all subtypes of Ribasim.Table.
    """
    return [
        (
            name = string(Ribasim.node_type(T), nameof(T)),
            fields = zip(
                fieldnames(T),
                map(python_type, fieldtypes(T)),
                map(is_nullable, fieldtypes(T)),
                map(name -> field_options(T, name), fieldnames(T)),
            ),
            node_id_relation = string(Ribasim.node_id_relation(T)),
            checks = dataframe_checks(T),
        ) for T in subtypes(Ribasim.Table)
    ]
end

python_literal(x::Bool) = x ? "True" : "False"
python_literal(x::AbstractFloat) = isinf(x) ? (x > 0 ? "np.inf" : "-np.inf") : string(x)
python_literal(x::AbstractString) = repr(x)

"The extra arguments of `pa.Field` for a column, from the bounds and allowed values of its table."
function field_options(T, name::Symbol)::String
    checks = Ribasim.table_checks(T)
    options = String[]
    for (column, (lo, hi)) in checks.bounds
        column == name || continue
        isfinite(lo) && push!(options, "ge=$(python_literal(lo))")
        isfinite(hi) && push!(options, "le=$(python_literal(hi))")
    end
    for (column, allowed) in checks.allowed
        column == name || continue
        push!(options, "isin=[$(join(python_literal.(allowed), ", "))]")
    end
    for (column, (regex, _)) in checks.pattern
        column == name || continue
        push!(options, "str_matches=r\"$(regex.pattern)\"")
    end
    return join(", " .* options)
end

"A column with its schema default filled in, if it has one."
function filled_column(T, name::Symbol)::String
    default = Ribasim.schema_default(T, Val(name))
    return isnothing(default) ? "df[\"$name\"]" :
        "df[\"$name\"].fillna($(python_literal(default)))"
end

"The pandera `dataframe_check`s of a table, as the source of methods of its schema class."
function dataframe_checks(T)::String
    checks = Ribasim.table_checks(T)
    checks_python = String[]

    function add(name, body)
        push!(
            checks_python,
            join(
                [
                    "",
                    "    @pa.dataframe_check",
                    "    @classmethod",
                    "    def _$name(cls, df) -> pd.Series:",
                    ("        " .* body)...,
                ],
                "\n",
            ),
        )
        return
    end

    for columns in checks.not_all_zero
        zero = join(("(" * filled_column(T, c) * " == 0)" for c in columns), " & ")
        add("not_all_zero_$(join(columns, "_"))", ["return ~($zero)"])
    end

    has_control_state = :control_state in fieldnames(T)
    for (low, high) in checks.ordered
        has_defaults = !isnothing(Ribasim.schema_default(T, Val(low))) &&
            !isnothing(Ribasim.schema_default(T, Val(high)))
        body = [
            "low = $(filled_column(T, low))",
            "high = $(filled_column(T, high))",
            "ok = low <= high",
        ]
        # Without a default, a missing value cannot be compared
        has_defaults || push!(body, "ok = ok | low.isna() | high.isna()")
        # A missing value in a control state keeps the initial value of the node
        has_control_state && push!(
            body,
            "ok = ok | (df[\"control_state\"].notna() & (df[\"$low\"].isna() | df[\"$high\"].isna()))",
        )
        push!(body, "return ok")
        add("ordered_$(low)_$(high)", body)
    end

    for (column, flag) in checks.finite_if
        add(
            "finite_if_$(column)_$(flag)",
            [
                "flag = $(filled_column(T, flag)).astype(bool)",
                "return ~flag | np.isfinite($(filled_column(T, column)).astype(float))",
            ],
        )
    end
    return join(checks_python)
end

function get_row_checks()
    """
    The human readable rules of `Ribasim.table_checks` per table, for the docs.
    """
    tables = Dict{Vector{String}, Vector{String}}()
    for T in sort!(subtypes(Ribasim.Table); by = Ribasim.sql_table_name)
        rules = describe_checks(T)
        isempty(rules) || push!(get!(tables, rules, String[]), Ribasim.sql_table_name(T))
    end
    # Tables with the same rules are listed together
    return sort!(
        [(name = join(names, ", "), rules) for (rules, names) in tables];
        by = t -> t.name,
    )
end

"Format a number for the docs, e.g. `0` instead of `0.0`."
format_number(x) = isinteger(x) && isfinite(x) ? string(Int(x)) : string(x)

function describe_checks(T)::Vector{String}
    checks = Ribasim.table_checks(T)
    rules = String[]
    for (column, (lo, hi)) in checks.bounds
        push!(
            rules,
            if isfinite(lo) && isfinite(hi)
                "`$column` is between $(format_number(lo)) and $(format_number(hi))"
            elseif isfinite(lo)
                "`$column` is at least $(format_number(lo))"
            else
                "`$column` is at most $(format_number(hi))"
            end,
        )
    end
    for (column, allowed) in checks.allowed
        push!(rules, "`$column` is one of $(join(("`$a`" for a in allowed), ", "))")
    end
    for (column, (_, description)) in checks.pattern
        push!(rules, "`$column` is $description")
    end
    for columns in checks.not_all_zero
        push!(rules, "$(join(("`$c`" for c in columns), " and ")) are not all 0")
    end
    for (low, high) in checks.ordered
        rule = "`$low` is at most `$high`"
        if :control_state in fieldnames(T)
            rule *= ", unless a control state leaves one of them empty"
        end
        push!(rules, rule)
    end
    for (column, flag) in checks.finite_if
        push!(rules, "`$column` is finite if `$flag` is true")
    end
    return rules
end

function get_connectivity()
    """
    Set up a vector containing all possible downstream node types per node type.
    """
    node_names = collect(keys(Ribasim.node_kinds))

    nodes = [
        (
            name = T,
            connectivity = OrderedSet(
                Ribasim.camel_case(x) for x in Ribasim.neighbortypes(T)
            ),
        ) for T in node_names
    ]

    bound_fns = [
        ("flow", Ribasim.n_neighbor_bounds_flow),
        ("control", Ribasim.n_neighbor_bounds_control),
        ("listen", Ribasim.n_neighbor_bounds_listen),
        ("observation", Ribasim.n_neighbor_bounds_observation),
    ]

    link_types = [
        (
            name = lt,
            bounds = [(name = T, bound = fn(T)) for T in node_names],
        ) for (lt, fn) in bound_fns
    ]

    return Dict(
        :nodes => nodes,
        :link_types => link_types,
        :row_checks => get_row_checks(),
    )
end

# Don't automatically escape expression blocks
config = Dict("autoescape" => false)

MODEL_TEMPLATE = Template(normpath(@__DIR__, "templates/schemas.py.jinja"); config)
CONNECTION_TEMPLATE = Template(normpath(@__DIR__, "templates/validation.py.jinja"); config)

function (@main)(_)::Cint
    # Write schemas.py
    open(normpath(@__DIR__, "../python/ribasim/ribasim/schemas.py"), "w") do io
        init = Dict(:models => get_models())
        println(io, MODEL_TEMPLATE(; init = init))
    end

    # Write validation.py
    open(normpath(@__DIR__, "../python/ribasim/ribasim/validation.py"), "w") do io
        init = get_connectivity()
        println(io, CONNECTION_TEMPLATE(; init = init))
    end
    return 0
end
