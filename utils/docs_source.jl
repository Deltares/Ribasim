# Show code of the Ribasim core in the documentation. The code is read from the source files when
# the docs are rendered, so it can't go stale. Every lookup that fails throws an error, which makes
# the docs build fail, for instance when a function is renamed.
# Use it in a cell with `#| output: asis`, like `print_source(Ribasim.set_allocation_lp_rhs!)`.
using Ribasim

"""
The lines of `file` from `first_line` up to where they form one complete expression, which is
the definition that starts on that line, together with its docstring if it has one.
"""
function complete_definition(file::String, first_line::Integer)::String
    lines = readlines(file)
    start = docstring_start(lines, first_line)
    for last_line in first_line:length(lines)
        text = join(lines[start:last_line], '\n')
        expr = Meta.parse(text; raise = false)
        if !(expr isa Expr && expr.head in (:incomplete, :error))
            return text
        end
    end
    error("There is no complete definition in $file from line $first_line.")
end

"""
The first line of the docstring right above the definition on `first_line`, or `first_line` if it
has none. A docstring is a triple-quoted string or a string on one line.
"""
function docstring_start(lines::Vector{String}, first_line::Integer)::Int
    first_line > 1 || return first_line
    above = strip(lines[first_line - 1])
    if endswith(above, "\"\"\"")
        # The opening quotes of a docstring of more lines, or both on one line
        if length(above) > 3 && startswith(above, "\"\"\"")
            return first_line - 1
        end
        for line in (first_line - 2):-1:1
            startswith(strip(lines[line]), "\"\"\"") && return line
        end
        error("The docstring above line $first_line has no opening quotes.")
    elseif length(above) ≥ 2 && startswith(above, '"') && endswith(above, '"')
        return first_line - 1
    end
    return first_line
end

"""
The source of the method of function `f`. A function with methods from more than one definition
needs the types of the arguments of the method, as in `which`. Optional arguments give more methods
from one definition.
"""
function source(f::Function, types = nothing)::String
    locations = if isnothing(types)
        unique(functionloc(method) for method in methods(f))
    else
        [functionloc(which(f, types))]
    end
    length(locations) == 1 || error(
        "$f has methods from $(length(locations)) definitions, pass the types of the arguments of one.",
    )
    file, line = only(locations)
    isnothing(file) && error("The source of $f is not found.")
    return complete_definition(string(file), line)
end

"""
The source of the struct, enum or constant `name` in the source files of Ribasim, which must be
defined exactly once.
"""
function source(name::Symbol)::String
    pattern = Regex(
        "^(Base\\.)?(@kwdef\\s+)?(mutable\\s+)?(struct|@enumx|const|abstract\\s+type)\\s+$(name)\\b",
    )
    src = joinpath(pkgdir(Ribasim), "src")
    matches = Tuple{String, Int}[]
    for file in sort(readdir(src; join = true))
        endswith(file, ".jl") || continue
        for (line, text) in enumerate(eachline(file))
            occursin(pattern, text) && push!(matches, (file, line))
        end
    end
    length(matches) == 1 ||
        error("$name is defined $(length(matches)) times in the source of Ribasim, not once.")
    return complete_definition(only(matches)...)
end

"Print the source of a definition, see `source`, as a Julia code block for Quarto"
function print_source(args...)::Nothing
    println("```julia")
    println(source(args...))
    println("```")
    return nothing
end
