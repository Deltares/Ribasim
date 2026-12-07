"""
The layout and sparsity pattern of the allocation LP of one subnetwork, in the format of the
HiGHS C API: a column-wise sparse matrix with named blocks of columns and rows.

    min cᵀx  subject to  row_lower ≤ A x ≤ row_upper,  col_lower ≤ x ≤ col_upper

The pattern is built once, from the same data as the JuMP formulation in `allocation_init.jl`.
It is the union over everything that can happen: an entry that is zero now but can be nonzero
later is stored, since the pattern can't change after the LP is passed to HiGHS. Entries that
only get their value when the simulation data is transferred are stored as 0.0 here.

Everything that is stored in an `AllocationLP` has a concrete type that doesn't depend on the
model, since a block that a subnetwork doesn't have is an empty block. The dictionaries which find
the position of an identifier are for setting up the LP and for diagnostics, not for simulation.
"""

# The blocks of columns (variables) in the order in which they are stored, with the type of the
# identifier of a column in that block. These are nodes, links, or a tuple of one of these with a
# demand priority.
const ALLOCATION_LP_COLUMNS = (
    basin_storage_change = NodeID,
    low_storage_factor = NodeID,
    flow = Tuple{NodeID, NodeID},
    user_demand_allocated = Tuple{NodeID, Int32},
    user_demand_error_first = Tuple{NodeID, Int32},
    user_demand_error_second = Tuple{NodeID, Int32},
    user_demand_relative_error_slack = Tuple{NodeID, Int32},
    user_demand_fairness_error_slack = Tuple{NodeID, Int32},
    flow_demand_allocated = Tuple{NodeID, Int32},
    flow_demand_extra = NodeID,
    flow_demand_error_first = Tuple{NodeID, Int32},
    flow_demand_error_second = Tuple{NodeID, Int32},
    flow_demand_relative_error_slack = Tuple{NodeID, Int32},
    flow_demand_fairness_error_slack = Tuple{NodeID, Int32},
    level_demand_error_lower_first = Tuple{NodeID, Int32},
    level_demand_error_lower_second = Tuple{NodeID, Int32},
    level_demand_error_upper_first = Tuple{NodeID, Int32},
    level_demand_error_upper_second = Tuple{NodeID, Int32},
    storage_slack_lower = Tuple{NodeID, Int32},
    storage_slack_upper = Tuple{NodeID, Int32},
    level_demand_fairness_error_slack_lower = Tuple{NodeID, Int32},
    level_demand_fairness_error_slack_upper = Tuple{NodeID, Int32},
    tabulated_rating_curve_capacity_slack = NodeID,
    secondary_network_allocated = Tuple{Tuple{NodeID, NodeID}, Int32},
    secondary_network_error_first = Tuple{Tuple{NodeID, NodeID}, Int32},
    secondary_network_error_second = Tuple{Tuple{NodeID, NodeID}, Int32},
    secondary_network_relative_error_slack = Tuple{Tuple{NodeID, NodeID}, Int32},
    secondary_network_fairness_error_slack = Tuple{Tuple{NodeID, NodeID}, Int32},
    average_flow_unit_error = Int32,
    average_storage_unit_error_lower = Int32,
    average_storage_unit_error_upper = Int32,
    flow_change = NodeID,
    flow_change_slack_negative = NodeID,
    flow_change_slack_positive = NodeID,
)

# The blocks of rows (constraints), named after the constraints of the JuMP formulation
const ALLOCATION_LP_ROWS = (
    volume_conservation = NodeID,
    flow_conservation_pump = NodeID,
    flow_conservation_outlet = NodeID,
    flow_conservation_linear_resistance = NodeID,
    flow_conservation_manning_resistance = NodeID,
    flow_conservation_tabulated_rating_curve = NodeID,
    flow_conservation_junction_pump = Tuple{NodeID, NodeID},
    flow_conservation_junction_outlet = Tuple{NodeID, NodeID},
    flow_conservation_junction_linear_resistance = Tuple{NodeID, NodeID},
    flow_conservation_junction_manning_resistance = Tuple{NodeID, NodeID},
    flow_conservation_junction_tabulated_rating_curve = Tuple{NodeID, NodeID},
    linear_resistance_constraint = NodeID,
    manning_resistance_constraint = NodeID,
    tabulated_rating_curve_constraint = NodeID,
    pump_constraint = NodeID,
    outlet_constraint = NodeID,
    tabulated_rating_curve_capacity_constraint = NodeID,
    junction_outflow = Tuple{NodeID, NodeID},
    user_demand_allocated_sum_constraint = NodeID,
    user_demand_relative_error_constraint = Tuple{NodeID, Int32},
    user_demand_return_flow = NodeID,
    user_demand_return_flow_junction = Tuple{NodeID, NodeID},
    flow_demand_allocated_sum_constraint = NodeID,
    flow_demand_relative_error_constraint = Tuple{NodeID, Int32},
    storage_constraint_lower = Tuple{NodeID, Int32},
    storage_constraint_upper = Tuple{NodeID, Int32},
    secondary_network_allocated_sum_constraint = Tuple{NodeID, NodeID},
    secondary_network_relative_error_constraint = Tuple{Tuple{NodeID, NodeID}, Int32},
    average_flow_unit_error_constraint = Int32,
    user_demand_fairness_error_constraint = Tuple{NodeID, Int32},
    flow_demand_fairness_error_constraint = Tuple{NodeID, Int32},
    secondary_network_demand_fairness_error_constraint = Tuple{Tuple{NodeID, NodeID}, Int32},
    average_storage_unit_error_constraint = Tuple{Int32, Symbol},
    level_demand_fairness_error_constraint = Tuple{NodeID, Int32, Symbol},
    flow_change_constraint = Tuple{NodeID, Int},
    # `cᵀx ≤ z*` for a retained stage of the lexicographic optimization, by stage index. These
    # are free rows unless a stage can't be solved with the previous ones handed over by fixing
    # columns, see `constrain_allocation_lp_stages!`.
    objective_constraint = Int,
)

# Types which only depend on the names and identifier types above
const AllocationLPColumnAxes = cvector_axes_type(keys(ALLOCATION_LP_COLUMNS))
const AllocationLPRowAxes = cvector_axes_type(keys(ALLOCATION_LP_ROWS))
const AllocationLPColumnKeys = typeof(map(T -> T[], ALLOCATION_LP_COLUMNS))
const AllocationLPRowKeys = typeof(map(T -> T[], ALLOCATION_LP_ROWS))
const AllocationLPColumnPositions = typeof(map(T -> Dict{T, Int}(), ALLOCATION_LP_COLUMNS))
const AllocationLPRowPositions = typeof(map(T -> Dict{T, Int}(), ALLOCATION_LP_ROWS))
const AllocationLPColumnVector{T} = CVector{T, Vector{T}, AllocationLPColumnAxes}
const AllocationLPRowVector{T} = CVector{T, Vector{T}, AllocationLPRowAxes}

"""
Where the cost of a column in a stage of the lexicographic optimization comes from:

- `static`: the cost is set when the LP is set up
- `minus_entry`: minus an entry of the matrix, like the weight of a demand error, which is the
  normalized demand in the row of the average error
- `nonzero_entry`: 1 if an entry of the matrix is nonzero and 0 otherwise, like the fairness
  error of a demand, which only counts if the demand is nonzero
"""
@enumx AllocationLPCostSource static minus_entry nonzero_entry

"""
A stage of the lexicographic optimization while the LP is set up, see `AllocationLPStage`. Columns
and entries are stored as the indices of their blocks and the positions in them, like the entries
of `AllocationLPBuilder`.
"""
@kwdef struct AllocationLPBuilderStage
    type::AllocationObjectiveType.T
    demand_priority::Int32 = 0
    demand_priority_idx::Int = 0
    retain::Bool = true
    last_of_objective::Bool = true
    cost_source::AllocationLPCostSource.T = AllocationLPCostSource.static
    # (column block, position) of the columns with a cost
    columns::Vector{Tuple{Int, Int}} = Tuple{Int, Int}[]
    coefficients::Vector{Float64} = Float64[]
    # (row block, position, column block, position) of the entry each cost follows, if not static
    sources::Vector{NTuple{4, Int}} = NTuple{4, Int}[]
end

"""
Collects the identifiers of the columns and rows of each block, and the entries of the matrix,
while the LP is being set up. The position of an identifier in its block is stored when it is
added, so an entry is stored as the indices of its row block and column block and the positions
in them. These become row and column indices when the sizes of all blocks are known.
"""
@kwdef struct AllocationLPBuilder
    column_keys::AllocationLPColumnKeys = map(T -> T[], ALLOCATION_LP_COLUMNS)
    row_keys::AllocationLPRowKeys = map(T -> T[], ALLOCATION_LP_ROWS)
    column_position::AllocationLPColumnPositions =
        map(T -> Dict{T, Int}(), ALLOCATION_LP_COLUMNS)
    row_position::AllocationLPRowPositions = map(T -> Dict{T, Int}(), ALLOCATION_LP_ROWS)
    # (row block, position in row block, column block, position in column block, value)
    entries::Vector{Tuple{Int, Int, Int, Int, Float64}} =
        Tuple{Int, Int, Int, Int, Float64}[]
    stages::Vector{AllocationLPBuilderStage} = AllocationLPBuilderStage[]
end

function add_allocation_lp_keys!(
        block_keys::Vector{K},
        positions::Dict{K, Int},
        keys,
    )::Nothing where {K}
    for key in keys
        haskey(positions, key) &&
            error("The allocation LP has the identifier $key twice in a block.")
        push!(block_keys, key)
        positions[key] = length(block_keys)
    end
    return nothing
end

function add_allocation_lp_columns!(
        builder::AllocationLPBuilder,
        block::Symbol,
        keys,
    )::Nothing
    return add_allocation_lp_keys!(
        getfield(builder.column_keys, block), getfield(builder.column_position, block), keys
    )
end

function add_allocation_lp_rows!(builder::AllocationLPBuilder, block::Symbol, keys)::Nothing
    return add_allocation_lp_keys!(
        getfield(builder.row_keys, block), getfield(builder.row_position, block), keys
    )
end

"""
Add an entry of the matrix. The row and the column must have been added. `value` is 0.0 if the
coefficient is set when the simulation data is transferred.
"""
function add_allocation_lp_entry!(
        builder::AllocationLPBuilder,
        row,
        column,
        value::Float64 = 0.0,
    )::Nothing
    push!(
        builder.entries,
        (
            allocation_lp_row_position(builder, row)...,
            allocation_lp_column_position(builder, column)...,
            value,
        ),
    )
    return nothing
end

"The index of the block and the position in it of a column, which must have been added"
function allocation_lp_column_position(
        builder::AllocationLPBuilder,
        (block, key),
    )::Tuple{Int, Int}
    return Base.fieldindex(AllocationLPColumnKeys, block),
        getfield(builder.column_position, block)[key]
end

"The index of the block and the position in it of a row, which must have been added"
function allocation_lp_row_position(builder::AllocationLPBuilder, (block, key))::Tuple{Int, Int}
    return Base.fieldindex(AllocationLPRowKeys, block), getfield(builder.row_position, block)[key]
end

"""
Add a stage of the lexicographic optimization, with the cost of each column in `terms`, a
vector of `column => cost`. If the costs are not static, `sources` holds the `(row, column)` of
the entry of the matrix that each cost follows, see `AllocationLPCostSource`. A retained stage
gets a row `objective_constraint`, with an entry for each column of the stage.
"""
function add_allocation_lp_stage!(
        builder::AllocationLPBuilder;
        type::AllocationObjectiveType.T,
        terms,
        demand_priority::Int32 = Int32(0),
        demand_priority_idx::Int = 0,
        retain::Bool = true,
        last_of_objective::Bool = true,
        cost_source::AllocationLPCostSource.T = AllocationLPCostSource.static,
        sources = (),
    )::Nothing
    stage = AllocationLPBuilderStage(;
        type,
        demand_priority,
        demand_priority_idx,
        retain,
        last_of_objective,
        cost_source,
        columns = [allocation_lp_column_position(builder, column) for (column, _) in terms],
        coefficients = Float64[cost for (_, cost) in terms],
        sources = NTuple{4, Int}[
            (allocation_lp_row_position(builder, row)..., allocation_lp_column_position(builder, column)...)
                for (row, column) in sources
        ],
    )
    push!(builder.stages, stage)

    if retain
        stage_idx = length(builder.stages)
        add_allocation_lp_rows!(builder, :objective_constraint, [stage_idx])
        for (column, _) in terms
            add_allocation_lp_entry!(builder, (:objective_constraint, stage_idx), column)
        end
    end
    return nothing
end

"""
A stage of the lexicographic optimization: the cost vector of one objective expression, as the
columns with a cost and their costs. The costs which are not static are updated per allocation
step from entries of the matrix, see `update_allocation_lp_stage_costs!`.

A retained stage may not be made worse by the next ones, which is done by fixing columns at their
bounds, or as a fallback by switching on its row `objective_constraint`, see `optimize_allocation_lp!`.
"""
@kwdef struct AllocationLPStage
    type::AllocationObjectiveType.T
    demand_priority::Int32 = 0
    demand_priority_idx::Int = 0
    retain::Bool = true
    # Whether this is the last expression of its objective
    last_of_objective::Bool = true
    cost_source::AllocationLPCostSource.T = AllocationLPCostSource.static
    columns::Vector{Int}
    coefficients::Vector{Float64}
    # The index in `nonzeros(A)` of the entry each cost follows, if not static
    source_slots::Vector{Int} = Int[]
    # The row `objective_constraint` of a retained stage, otherwise 0, and the index in
    # `nonzeros(A)` of each column in that row
    row::Int = 0
    row_slots::Vector{Int} = Int[]
end

"""
The LP of one subnetwork: the sparse matrix `A` and where the blocks of columns and rows are.

`A` is the source of truth. Only `A.nzval` changes after assembly. HiGHS wants 0-based start and
index vectors, which are copied once in `a_start0` and `a_index0`. Everything else follows from
`A` and the identifiers of the columns and rows, which are in the builder, see `AllocationLPBuilder`.

All rows are equalities, with slack columns for inequalities, so `row_lower` and `row_upper` are
equal. They are two vectors since that is what HiGHS takes.
"""
@kwdef struct AllocationLP
    A::SparseMatrixCSC{Float64, HiGHS.HighsInt}
    column_keys::AllocationLPColumnKeys
    row_keys::AllocationLPRowKeys
    # The position of an identifier in its block, for the set up and diagnostics, not for the simulation
    column_position::AllocationLPColumnPositions
    row_position::AllocationLPRowPositions
    a_start0::Vector{HiGHS.HighsInt} = A.colptr[1:(end - 1)] .- HiGHS.HighsInt(1)
    a_index0::Vector{HiGHS.HighsInt} = rowvals(A) .- HiGHS.HighsInt(1)
    column_axes::AllocationLPColumnAxes = allocation_lp_axes(column_keys)
    row_axes::AllocationLPRowAxes = allocation_lp_axes(row_keys)
    col_lower::AllocationLPColumnVector{Float64} = allocation_lp_static_col_lower(column_axes)
    col_upper::AllocationLPColumnVector{Float64} = allocation_lp_static_col_upper(column_axes)
    row_lower::AllocationLPRowVector{Float64} = allocation_lp_static_row_bound(row_axes, -Inf)
    row_upper::AllocationLPRowVector{Float64} = allocation_lp_static_row_bound(row_axes, Inf)
    col_cost::AllocationLPColumnVector{Float64} = zero(cvector_from_axes(column_axes))
    # The solution, see `solve_allocation_lp!`
    col_value::AllocationLPColumnVector{Float64} = zero(cvector_from_axes(column_axes))
    col_dual::AllocationLPColumnVector{Float64} = zero(cvector_from_axes(column_axes))
    row_value::AllocationLPRowVector{Float64} = zero(cvector_from_axes(row_axes))
    row_dual::AllocationLPRowVector{Float64} = zero(cvector_from_axes(row_axes))
    highs::AllocationLPHighs = AllocationLPHighs()
    # The feasibility tolerance of the latest solve, which a retry loosens
    feasibility_tolerance::Base.RefValue{Float64} = Ref(ALLOCATION_LP_FEASIBILITY_TOLERANCE)
    stages::Vector{AllocationLPStage} = AllocationLPStage[]
    # The state of the lexicographic optimization, see `optimize_allocation_lp!`: the value of
    # each stage in the latest solution, the retained stages that were solved, those of which the
    # row `objective_constraint` is switched on, the columns to fix before the next stage with the
    # bound to fix them at, and the bounds of the fixed columns before they were fixed
    stage_values::Vector{Float64} = zeros(length(stages))
    retained_stages::Vector{Int} = Int[]
    constrained_stages::Vector{Int} = Int[]
    columns_to_fix::Vector{Tuple{Int, Float64}} = Tuple{Int, Float64}[]
    bounds_before_fixing::Vector{Tuple{Int, Float64, Float64}} = Tuple{Int, Float64, Float64}[]
end

"The index of a column in the whole LP"
function allocation_lp_column(lp::AllocationLP, block::Symbol, key)::Int
    return first(getfield(lp.column_axes, block)) - 1 + getfield(lp.column_position, block)[key]
end

"The index of a row in the whole LP"
function allocation_lp_row(lp::AllocationLP, block::Symbol, key)::Int
    return first(getfield(lp.row_axes, block)) - 1 + getfield(lp.row_position, block)[key]
end

"The ranges of the blocks of columns or rows, which follow each other in the order of the blocks"
function allocation_lp_axes(block_keys::NamedTuple)
    return cvector_axes_from_lengths(keys(block_keys), collect(map(length, block_keys)))
end

"The number of columns or rows before each block"
allocation_lp_offsets(block_keys::NamedTuple)::Vector{Int} =
    [first(block_axis) - 1 for block_axis in values(allocation_lp_axes(block_keys))]

"The sparse matrix of the entries of the builder"
function allocation_lp_matrix(builder::AllocationLPBuilder)::SparseMatrixCSC{Float64, HiGHS.HighsInt}
    (; column_keys, row_keys, entries) = builder
    column_offsets = allocation_lp_offsets(column_keys)
    row_offsets = allocation_lp_offsets(row_keys)

    # The number of entries is known, so the vectors are allocated once
    n_entries = length(entries)
    I = Vector{HiGHS.HighsInt}(undef, n_entries)
    J = Vector{HiGHS.HighsInt}(undef, n_entries)
    V = Vector{Float64}(undef, n_entries)
    for (k, (row_block, row_in_block, column_block, column_in_block, value)) in enumerate(entries)
        I[k] = row_offsets[row_block] + row_in_block
        J[k] = column_offsets[column_block] + column_in_block
        V[k] = value
    end

    # `sparse` keeps explicit zeros, the entries that are only set later. It would sum an entry
    # which is defined twice, which would silently change the LP.
    return sparse(
        I, J, V, sum(length, row_keys), sum(length, column_keys), allocation_lp_duplicate_entry
    )
end

allocation_lp_duplicate_entry(a, b) =
    error("The allocation LP has an entry which is defined more than once.")

function AllocationLP(builder::AllocationLPBuilder)::AllocationLP
    (; column_keys, row_keys, column_position, row_position) = builder
    A = allocation_lp_matrix(builder)
    stages = allocation_lp_stages(builder, A)
    return AllocationLP(; A, column_keys, row_keys, column_position, row_position, stages)
end

"The stages of the builder, with the indices of their columns, rows and entries in the LP"
function allocation_lp_stages(
        builder::AllocationLPBuilder,
        A::SparseMatrixCSC,
    )::Vector{AllocationLPStage}
    column_offsets = allocation_lp_offsets(builder.column_keys)
    row_offsets = allocation_lp_offsets(builder.row_keys)
    column((block, position)) = column_offsets[block] + position
    row((block, position)) = row_offsets[block] + position
    objective_row_block = Base.fieldindex(AllocationLPRowKeys, :objective_constraint)

    return map(enumerate(builder.stages)) do (stage_idx, stage)
        columns = map(column, stage.columns)
        row_ = if stage.retain
            row((objective_row_block, builder.row_position.objective_constraint[stage_idx]))
        else
            0
        end
        AllocationLPStage(;
            stage.type,
            stage.demand_priority,
            stage.demand_priority_idx,
            stage.retain,
            stage.last_of_objective,
            stage.cost_source,
            columns,
            coefficients = copy(stage.coefficients),
            source_slots = [
                allocation_lp_slot(A, row(source[1:2]), column(source[3:4])) for
                    source in stage.sources
            ],
            row = row_,
            row_slots = stage.retain ? [allocation_lp_slot(A, row_, c) for c in columns] : Int[],
        )
    end
end

"""
A bound of the rows by definition: the rows `objective_constraint` are free until a stage needs
them, the other rows get their right hand side per allocation step.
"""
function allocation_lp_static_row_bound(row_axes, bound::Float64)::AllocationLPRowVector{Float64}
    row_bound = zero(cvector_from_axes(row_axes))
    row_bound.objective_constraint .= bound
    return row_bound
end

"""
The lower bounds of the columns by definition. The bounds which depend on the simulation, like the
upper bound of the allocation to a demand, are set per allocation step.
"""
function allocation_lp_static_col_lower(column_axes)::AllocationLPColumnVector{Float64}
    col_lower = zero(cvector_from_axes(column_axes))
    # Flows can be negative, and so can the storage change, which is bounded by the storage
    col_lower.flow .= -Inf
    col_lower.basin_storage_change .= -Inf
    return col_lower
end

"The upper bounds of the columns by definition, see `allocation_lp_static_col_lower`"
function allocation_lp_static_col_upper(column_axes)::AllocationLPColumnVector{Float64}
    col_upper = cvector_from_axes(column_axes)
    col_upper .= Inf
    col_upper.low_storage_factor .= 1.0
    # Errors are fractions of the demand
    for block in (
            :user_demand_error_first,
            :user_demand_error_second,
            :flow_demand_error_first,
            :flow_demand_error_second,
            :secondary_network_error_first,
            :secondary_network_error_second,
            :average_flow_unit_error,
        )
        getproperty(col_upper, block) .= 1.0
    end
    return col_upper
end

"""
Build the LP of a subnetwork from the same data as the JuMP formulation in `allocation_init.jl`.
"""
function AllocationLP(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::AllocationLP
    builder = AllocationLPBuilder()
    args = (builder, allocation_model, p_independent)
    add_allocation_lp_basin!(args...)
    add_allocation_lp_conservation!(args...)
    add_allocation_lp_connectors!(args...)
    add_allocation_lp_junction!(args...)
    add_allocation_lp_user_demand!(args...)
    add_allocation_lp_flow_demand!(args...)
    add_allocation_lp_level_demand!(args...)
    add_allocation_lp_secondary_network_demand!(args...)
    add_allocation_lp_demand_objectives!(args...)
    add_allocation_lp_flow_change!(args...)
    add_allocation_lp_objectives!(args...)
    return AllocationLP(builder)
end

"""
The blocks of columns and rows of one side (`:lower` or `:upper`) of the level demands. The names
of these blocks are the names of the JuMP variables and constraints with the side in them.
"""
allocation_lp_level_blocks(side::Symbol) = (
    error_first = Symbol("level_demand_error_$(side)_first"),
    error_second = Symbol("level_demand_error_$(side)_second"),
    storage_slack = Symbol("storage_slack_$side"),
    storage_constraint = Symbol("storage_constraint_$side"),
    fairness_slack = Symbol("level_demand_fairness_error_slack_$side"),
    average = Symbol("average_storage_unit_error_$side"),
)

function add_allocation_lp_basin!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        ::ParametersIndependent,
    )::Nothing
    (; flow_links_subnetwork, node_ids_in_subnetwork) = allocation_model
    (; basin_ids_subnetwork) = node_ids_in_subnetwork
    add_allocation_lp_columns!(builder, :basin_storage_change, basin_ids_subnetwork)
    add_allocation_lp_columns!(builder, :low_storage_factor, basin_ids_subnetwork)
    add_allocation_lp_columns!(builder, :flow, flow_links_subnetwork)
    return nothing
end

"""
Flow conservation of the conservative nodes, and the water balance of the Basins.
"""
function add_allocation_lp_conservation!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; subnetwork_id, node_ids_in_subnetwork) = allocation_model
    (; basin_ids_subnetwork) = node_ids_in_subnetwork
    (; graph, pump, outlet, linear_resistance, manning_resistance, tabulated_rating_curve, basin) =
        p_independent

    for node in (pump, outlet, linear_resistance, manning_resistance, tabulated_rating_curve)
        (; node_id, inflow_link, outflow_link) = node
        node_name = snake_case(string(typeof(node).name.name))
        node_ids = filter(id -> graph[id].subnetwork_id == subnetwork_id, node_id)

        node_ids_single_outflow = filter(id -> !outflow_link[id.idx].link[2].is_routed, node_ids)
        block = Symbol("flow_conservation_$node_name")
        add_allocation_lp_rows!(builder, block, node_ids_single_outflow)
        for id in node_ids_single_outflow
            add_allocation_lp_entry!(builder, (block, id), (:flow, inflow_link[id.idx].link), 1.0)
            add_allocation_lp_entry!(builder, (block, id), (:flow, outflow_link[id.idx].link), -1.0)
        end

        # Nodes that flow into a Junction pass their flow on to it
        junction_links = Tuple{NodeID, NodeID}[
            outflow_link[id.idx].link for id in node_ids if outflow_link[id.idx].link[2].is_routed
        ]
        block = Symbol("flow_conservation_junction_$node_name")
        add_allocation_lp_rows!(builder, block, junction_links)
        for link in junction_links
            add_allocation_lp_entry!(builder, (block, link), (:flow, link), 1.0)
            add_allocation_lp_entry!(
                builder, (block, link), (:flow, inflow_link[link[1].idx].link), -1.0
            )
        end
    end

    # ΔS - Δt (f_pos - f_neg α + Σ Q_in - Σ Q_out) = 0, with the coefficients set per step
    add_allocation_lp_rows!(builder, :volume_conservation, basin_ids_subnetwork)
    for basin_id in basin_ids_subnetwork
        row = (:volume_conservation, basin_id)
        add_allocation_lp_entry!(builder, row, (:basin_storage_change, basin_id), 1.0)
        add_allocation_lp_entry!(builder, row, (:low_storage_factor, basin_id))
        for other_id in basin.inflow_ids[basin_id.idx]
            add_allocation_lp_entry!(builder, row, (:flow, (other_id, basin_id)))
        end
        for other_id in basin.outflow_ids[basin_id.idx]
            add_allocation_lp_entry!(builder, row, (:flow, (basin_id, other_id)))
        end
    end
    return nothing
end

"""
The linearized flow-level relation of connector nodes, `Q - q0 α - ∂q/∂S_a ΔS_a - ∂q/∂S_b ΔS_b = 0`.
α is the low storage factor of the Basin that governs the flow, which is the upstream or the
downstream one depending on the flow direction. So both are stored.
"""
function add_allocation_lp_linearized_connector_node!(
        builder::AllocationLPBuilder,
        block::Symbol,
        node::AbstractParameterNode,
        node_ids::Vector{NodeID},
    )::Nothing
    (; inflow_link, downstream_level_id) = node
    add_allocation_lp_rows!(builder, block, node_ids)
    for node_id in node_ids
        row = (block, node_id)
        add_allocation_lp_entry!(builder, row, (:flow, inflow_link[node_id.idx].link), 1.0)

        upstream_node = inflow_link[node_id.idx].link[1]
        downstream_node = downstream_level_id[node_id.idx]
        for basin_id in (upstream_node, downstream_node)
            basin_id.is_basin || continue
            add_allocation_lp_entry!(builder, row, (:low_storage_factor, basin_id))
            add_allocation_lp_entry!(builder, row, (:basin_storage_change, basin_id))
        end
    end
    return nothing
end

"""
The flow-level relations of the connector nodes, in the state in which the control constraints
of the JuMP formulation currently are: the nodes which are not controlled by allocation have a
linearized flow-level relation, those which are controlled have a capacity bound (only
TabulatedRatingCurve) and a flow change variable.
"""
function add_allocation_lp_connectors!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; node_ids_in_subnetwork) = allocation_model
    (; pump, outlet, linear_resistance, manning_resistance, tabulated_rating_curve) =
        p_independent
    (;
        pump_ids_subnetwork,
        outlet_ids_subnetwork,
        linear_resistance_ids_subnetwork,
        manning_resistance_ids_subnetwork,
        tabulated_rating_curve_ids_subnetwork,
    ) = node_ids_in_subnetwork

    # The linear and Manning resistance can't be controlled by allocation
    for (block, node, node_ids) in (
            (:linear_resistance_constraint, linear_resistance, linear_resistance_ids_subnetwork),
            (:manning_resistance_constraint, manning_resistance, manning_resistance_ids_subnetwork),
            (:tabulated_rating_curve_constraint, tabulated_rating_curve, tabulated_rating_curve_ids_subnetwork),
            (:pump_constraint, pump, pump_ids_subnetwork),
            (:outlet_constraint, outlet, outlet_ids_subnetwork),
        )
        not_allocation_controlled =
            node isa Union{LinearResistance, ManningResistance} ? node_ids :
            filter(id -> !node.allocation_controlled[id.idx], node_ids)
        add_allocation_lp_linearized_connector_node!(
            builder, block, node, not_allocation_controlled
        )
    end

    # Q + slack = capacity(h_a) + ∂q/∂S_a ΔS_a
    ids = filter(id -> tabulated_rating_curve.allocation_controlled[id.idx], tabulated_rating_curve_ids_subnetwork)
    add_allocation_lp_columns!(builder, :tabulated_rating_curve_capacity_slack, ids)
    add_allocation_lp_rows!(builder, :tabulated_rating_curve_capacity_constraint, ids)
    for node_id in ids
        row = (:tabulated_rating_curve_capacity_constraint, node_id)
        link = tabulated_rating_curve.inflow_link[node_id.idx].link
        add_allocation_lp_entry!(builder, row, (:flow, link), 1.0)
        add_allocation_lp_entry!(builder, row, (:tabulated_rating_curve_capacity_slack, node_id), 1.0)
        link[1].type == NodeType.Basin &&
            add_allocation_lp_entry!(builder, row, (:basin_storage_change, link[1]))
    end
    return nothing
end

"""
The flow out of Junction nodes, divided over the outflow links by their fractions after the
abstraction by the UserDemand node.
"""
function add_allocation_lp_junction!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; junction_ids_subnetwork) = allocation_model.node_ids_in_subnetwork
    (; junction) = p_independent
    (; inflow_links, outflow_links, user_demand_id) = junction

    links = Tuple{NodeID, NodeID}[
        link_metadata.link for id in junction_ids_subnetwork for
            link_metadata in outflow_links[id.idx] if link_metadata.link[2].type != NodeType.UserDemand
    ]
    add_allocation_lp_rows!(builder, :junction_outflow, links)
    for link in links
        row = (:junction_outflow, link)
        fraction = outflow_link_fraction(junction, link)
        add_allocation_lp_entry!(builder, row, (:flow, link), 1.0)
        for link_metadata in inflow_links[link[1].idx]
            add_allocation_lp_entry!(builder, row, (:flow, link_metadata.link), -fraction)
        end
        if user_demand_id[link[1].idx].type == NodeType.UserDemand
            add_allocation_lp_entry!(
                builder, row, (:flow, (link[1], user_demand_id[link[1].idx])), fraction
            )
        end
    end
    return nothing
end

"The identifiers of a demand node, or secondary network inlet link, per demand priority"
function allocation_lp_demand_keys(
        ids::AbstractVector,
        p_independent::ParametersIndependent,
    )
    return [(id, demand_priority) for id in ids for demand_priority in DemandPriorityIterator(id, p_independent)]
end

function add_allocation_lp_user_demand!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; user_demand_ids_subnetwork) = allocation_model.node_ids_in_subnetwork
    (; inflow_links, outflow_link) = p_independent.user_demand

    keys = allocation_lp_demand_keys(user_demand_ids_subnetwork, p_independent)
    for block in (
            :user_demand_allocated,
            :user_demand_error_first,
            :user_demand_error_second,
            :user_demand_relative_error_slack,
            :user_demand_fairness_error_slack,
        )
        add_allocation_lp_columns!(builder, block, keys)
    end

    # Σ Q_in - Σ allocated = 0
    add_allocation_lp_rows!(builder, :user_demand_allocated_sum_constraint, user_demand_ids_subnetwork)
    for node_id in user_demand_ids_subnetwork
        row = (:user_demand_allocated_sum_constraint, node_id)
        for link_metadata in inflow_links[node_id.idx]
            add_allocation_lp_entry!(builder, row, (:flow, link_metadata.link), 1.0)
        end
        for demand_priority in DemandPriorityIterator(node_id, p_independent)
            add_allocation_lp_entry!(builder, row, (:user_demand_allocated, (node_id, demand_priority)), -1.0)
        end
    end

    # d error - slack + allocated = d
    add_allocation_lp_rows!(builder, :user_demand_relative_error_constraint, keys)
    for key in keys
        row = (:user_demand_relative_error_constraint, key)
        add_allocation_lp_entry!(builder, row, (:user_demand_error_first, key))
        add_allocation_lp_entry!(builder, row, (:user_demand_relative_error_slack, key), -1.0)
        add_allocation_lp_entry!(builder, row, (:user_demand_allocated, key), 1.0)
    end

    # The return flow is a fraction of the total inflow
    ids_single_outflow =
        filter(id -> !outflow_link[id.idx].link[2].is_routed, user_demand_ids_subnetwork)
    add_allocation_lp_rows!(builder, :user_demand_return_flow, ids_single_outflow)
    for node_id in ids_single_outflow
        row = (:user_demand_return_flow, node_id)
        add_allocation_lp_entry!(builder, row, (:flow, outflow_link[node_id.idx].link), 1.0)
        for link_metadata in inflow_links[node_id.idx]
            add_allocation_lp_entry!(builder, row, (:flow, link_metadata.link))
        end
    end

    junction_links = Tuple{NodeID, NodeID}[
        outflow_link[id.idx].link for id in user_demand_ids_subnetwork if
            outflow_link[id.idx].link[2].is_routed
    ]
    add_allocation_lp_rows!(builder, :user_demand_return_flow_junction, junction_links)
    for link in junction_links
        row = (:user_demand_return_flow_junction, link)
        add_allocation_lp_entry!(builder, row, (:flow, link), 1.0)
        for link_metadata in inflow_links[link[1].idx]
            add_allocation_lp_entry!(builder, row, (:flow, link_metadata.link))
        end
    end
    return nothing
end

function add_allocation_lp_flow_demand!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; node_ids_subnetwork_with_flow_demand) = allocation_model.node_ids_in_subnetwork
    (; graph) = p_independent

    keys = allocation_lp_demand_keys(node_ids_subnetwork_with_flow_demand, p_independent)
    for block in (
            :flow_demand_allocated,
            :flow_demand_error_first,
            :flow_demand_error_second,
            :flow_demand_relative_error_slack,
            :flow_demand_fairness_error_slack,
        )
        add_allocation_lp_columns!(builder, block, keys)
    end
    add_allocation_lp_columns!(builder, :flow_demand_extra, node_ids_subnetwork_with_flow_demand)

    # Q - extra - Σ allocated = 0
    add_allocation_lp_rows!(
        builder, :flow_demand_allocated_sum_constraint, node_ids_subnetwork_with_flow_demand
    )
    for node_id in node_ids_subnetwork_with_flow_demand
        row = (:flow_demand_allocated_sum_constraint, node_id)
        add_allocation_lp_entry!(builder, row, (:flow, inflow_link(graph, node_id).link), 1.0)
        add_allocation_lp_entry!(builder, row, (:flow_demand_extra, node_id), -1.0)
        for demand_priority in DemandPriorityIterator(node_id, p_independent)
            add_allocation_lp_entry!(builder, row, (:flow_demand_allocated, (node_id, demand_priority)), -1.0)
        end
    end

    add_allocation_lp_rows!(builder, :flow_demand_relative_error_constraint, keys)
    for key in keys
        row = (:flow_demand_relative_error_constraint, key)
        add_allocation_lp_entry!(builder, row, (:flow_demand_error_first, key))
        add_allocation_lp_entry!(builder, row, (:flow_demand_relative_error_slack, key), -1.0)
        add_allocation_lp_entry!(builder, row, (:flow_demand_allocated, key), 1.0)
    end
    return nothing
end

function add_allocation_lp_level_demand!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; basin_ids_subnetwork_with_level_demand) = allocation_model.node_ids_in_subnetwork

    keys = allocation_lp_demand_keys(basin_ids_subnetwork_with_level_demand, p_independent)
    # error - slack ± ΔS = ..., with the sign of ΔS positive for the lower storage
    for (side, sign) in ((:lower, 1.0), (:upper, -1.0))
        (; error_first, error_second, storage_slack, storage_constraint) =
            allocation_lp_level_blocks(side)
        for block in (error_first, error_second, storage_slack)
            add_allocation_lp_columns!(builder, block, keys)
        end

        add_allocation_lp_rows!(builder, storage_constraint, keys)
        for key in keys
            row = (storage_constraint, key)
            add_allocation_lp_entry!(builder, row, (error_first, key), 1.0)
            add_allocation_lp_entry!(builder, row, (storage_slack, key), -1.0)
            add_allocation_lp_entry!(builder, row, (:basin_storage_change, first(key)), sign)
        end
    end
    return nothing
end

function add_allocation_lp_secondary_network_demand!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; allocation) = p_independent
    is_primary_network(allocation_model.subnetwork_id) || return nothing

    connecting_links = vcat(sort!(collect(values(allocation.primary_network_connections)))...)
    isempty(connecting_links) && return nothing

    keys = allocation_lp_demand_keys(connecting_links, p_independent)
    for block in (
            :secondary_network_allocated,
            :secondary_network_error_first,
            :secondary_network_error_second,
            :secondary_network_relative_error_slack,
            :secondary_network_fairness_error_slack,
        )
        add_allocation_lp_columns!(builder, block, keys)
    end

    add_allocation_lp_rows!(builder, :secondary_network_allocated_sum_constraint, connecting_links)
    for link in connecting_links
        row = (:secondary_network_allocated_sum_constraint, link)
        add_allocation_lp_entry!(builder, row, (:flow, link), 1.0)
        for demand_priority in DemandPriorityIterator(link, p_independent)
            add_allocation_lp_entry!(
                builder, row, (:secondary_network_allocated, (link, demand_priority)), -1.0
            )
        end
    end

    add_allocation_lp_rows!(builder, :secondary_network_relative_error_constraint, keys)
    for key in keys
        row = (:secondary_network_relative_error_constraint, key)
        add_allocation_lp_entry!(builder, row, (:secondary_network_error_first, key))
        add_allocation_lp_entry!(builder, row, (:secondary_network_relative_error_slack, key), -1.0)
        add_allocation_lp_entry!(builder, row, (:secondary_network_allocated, key), 1.0)
    end
    return nothing
end

"The first errors of the demands in flow units: UserDemand, FlowDemand and secondary networks"
const ALLOCATION_LP_FLOW_ERROR_BLOCKS =
    (:user_demand_error_first, :flow_demand_error_first, :secondary_network_error_first)

"""
The priorities with flow unit demands (UserDemand, FlowDemand, secondary network) and with
storage unit demands (LevelDemand), which can't be the same.
"""
function allocation_lp_priority_units(
        builder::AllocationLPBuilder,
        demand_priorities_all::Vector{Int32},
    )::Tuple{Vector{Int32}, Vector{Int32}}
    (; column_keys) = builder
    has_priority(block, demand_priority) =
        any(key -> key[2] == demand_priority, getfield(column_keys, block))
    level_error_blocks = (:level_demand_error_lower_first, :level_demand_error_upper_first)

    priorities_flow_unit = Int32[]
    priorities_storage_unit = Int32[]
    for demand_priority in demand_priorities_all
        has_flow_unit =
            any(block -> has_priority(block, demand_priority), ALLOCATION_LP_FLOW_ERROR_BLOCKS)
        has_storage_unit = any(block -> has_priority(block, demand_priority), level_error_blocks)
        has_flow_unit && has_storage_unit && error("Invalid demand priorities detected.")
        has_flow_unit && push!(priorities_flow_unit, demand_priority)
        has_storage_unit && push!(priorities_storage_unit, demand_priority)
    end
    return priorities_flow_unit, priorities_storage_unit
end

"""
The average errors per demand priority, and the constraints that penalize an error larger than
the average. These follow `add_demand_objectives!`.
"""
function add_allocation_lp_demand_objectives!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; demand_priorities_all) = p_independent.allocation
    (; basin_ids_subnetwork_with_level_demand) = allocation_model.node_ids_in_subnetwork
    column_keys = builder.column_keys
    priorities_flow_unit, priorities_storage_unit =
        allocation_lp_priority_units(builder, demand_priorities_all)
    flow_error_blocks = ALLOCATION_LP_FLOW_ERROR_BLOCKS

    add_allocation_lp_columns!(builder, :average_flow_unit_error, priorities_flow_unit)
    add_allocation_lp_rows!(builder, :average_flow_unit_error_constraint, priorities_flow_unit)
    for demand_priority in priorities_flow_unit
        row = (:average_flow_unit_error_constraint, demand_priority)
        add_allocation_lp_entry!(builder, row, (:average_flow_unit_error, demand_priority))
        for block in flow_error_blocks, key in getfield(column_keys, block)
            key[2] == demand_priority && add_allocation_lp_entry!(builder, row, (block, key), -1.0)
        end
    end

    # error_second - slack - error_first + average = 0
    for (error_block, slack_block, row_block) in (
            (
                :user_demand_error,
                :user_demand_fairness_error_slack,
                :user_demand_fairness_error_constraint,
            ),
            (
                :flow_demand_error,
                :flow_demand_fairness_error_slack,
                :flow_demand_fairness_error_constraint,
            ),
            (
                :secondary_network_error,
                :secondary_network_fairness_error_slack,
                :secondary_network_demand_fairness_error_constraint,
            ),
        )
        keys = copy(getfield(column_keys, slack_block))
        add_allocation_lp_rows!(builder, row_block, keys)
        for key in keys
            row = (row_block, key)
            add_allocation_lp_entry!(builder, row, (Symbol("$(error_block)_second"), key), 1.0)
            add_allocation_lp_entry!(builder, row, (slack_block, key), -1.0)
            add_allocation_lp_entry!(builder, row, (Symbol("$(error_block)_first"), key), -1.0)
            add_allocation_lp_entry!(builder, row, (:average_flow_unit_error, key[2]), 1.0)
        end
    end

    # The keys of the level demands, as in the blocks of the errors
    level_keys = allocation_lp_demand_keys(basin_ids_subnetwork_with_level_demand, p_independent)

    for side in (:lower, :upper)
        (; error_first, error_second, fairness_slack, average) = allocation_lp_level_blocks(side)
        add_allocation_lp_columns!(builder, average, priorities_storage_unit)
        add_allocation_lp_columns!(builder, fairness_slack, level_keys)

        # n average - Σ error_first = 0, per priority
        for demand_priority in priorities_storage_unit
            row = (:average_storage_unit_error_constraint, (demand_priority, side))
            add_allocation_lp_rows!(builder, :average_storage_unit_error_constraint, [row[2]])
            add_allocation_lp_entry!(builder, row, (average, demand_priority))
            for key in getfield(column_keys, error_first)
                key[2] == demand_priority &&
                    add_allocation_lp_entry!(builder, row, (error_first, key), -1.0)
            end
        end

        # error_second - slack - ratio error_first + average = 0
        fairness_keys = [(node_id, demand_priority, side) for (node_id, demand_priority) in level_keys]
        add_allocation_lp_rows!(builder, :level_demand_fairness_error_constraint, fairness_keys)
        for (node_id, demand_priority, _) in fairness_keys
            row = (:level_demand_fairness_error_constraint, (node_id, demand_priority, side))
            key = (node_id, demand_priority)
            for (column, value) in (
                    ((error_second, key), 1.0),
                    ((fairness_slack, key), -1.0),
                    ((error_first, key), 0.0),
                    ((average, demand_priority), 1.0),
                )
                add_allocation_lp_entry!(builder, row, column, value)
            end
        end
    end
    return nothing
end

"""
The change of the flow through the allocation controlled nodes since the previous allocation
timestep: `flow_change - slack - sign Q = -sign previous_flow` for sign ±1.
"""
function add_allocation_lp_flow_change!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; node_ids_in_subnetwork) = allocation_model
    (; pump, outlet, tabulated_rating_curve, graph) = p_independent

    node_ids = NodeID[]
    for (node, ids) in (
            (pump, node_ids_in_subnetwork.pump_ids_subnetwork),
            (outlet, node_ids_in_subnetwork.outlet_ids_subnetwork),
            (tabulated_rating_curve, node_ids_in_subnetwork.tabulated_rating_curve_ids_subnetwork),
        )
        append!(node_ids, filter(id -> node.allocation_controlled[id.idx], ids))
    end

    for block in (:flow_change, :flow_change_slack_negative, :flow_change_slack_positive)
        add_allocation_lp_columns!(builder, block, node_ids)
    end
    rows = [(node_id, sign) for node_id in node_ids for sign in (-1, 1)]
    add_allocation_lp_rows!(builder, :flow_change_constraint, rows)
    for (node_id, sign) in rows
        row = (:flow_change_constraint, (node_id, sign))
        slack_block = sign == -1 ? :flow_change_slack_negative : :flow_change_slack_positive
        add_allocation_lp_entry!(builder, row, (:flow_change, node_id), 1.0)
        add_allocation_lp_entry!(builder, row, (slack_block, node_id), -1.0)
        add_allocation_lp_entry!(builder, row, (:flow, inflow_link(graph, node_id).link), -Float64(sign))
    end
    return nothing
end

"""
The stages of the lexicographic optimization, in the order of the objectives of the JuMP problem:
the low storage factors, the demands per priority, the route priorities and the flow change. These
follow `add_low_storage_factor_objective!`, `add_demand_objectives!`, `add_route_priority_objective!`
and `add_flow_change!`.
"""
function add_allocation_lp_objectives!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; subnetwork_id) = allocation_model
    (; graph, allocation) = p_independent
    (; demand_priorities_all, primary_network_connections) = allocation
    (; column_keys) = builder
    connections = get(primary_network_connections, subnetwork_id, Tuple{NodeID, NodeID}[])

    # The low storage factors come first, so that the demand objectives cannot lower them to
    # hold back water: they may only reduce outflows to prevent negative storage
    add_allocation_lp_stage!(
        builder;
        type = AllocationObjectiveType.low_storage_factor,
        terms = [(:low_storage_factor, id) => -1.0 for id in column_keys.low_storage_factor],
    )

    priorities_flow_unit, priorities_storage_unit =
        allocation_lp_priority_units(builder, demand_priorities_all)
    for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
        is_flow_unit = demand_priority in priorities_flow_unit
        is_flow_unit || demand_priority in priorities_storage_unit || continue
        # A secondary network first reports the demand of each priority to the primary network,
        # with an extra stage that is not retained to resolve the remaining degeneracy of its inlets
        has_inlet_stage = !is_primary_network(subnetwork_id)
        stage_kwargs = (; demand_priority, demand_priority_idx)
        if is_flow_unit
            add_allocation_lp_flow_demand_stages!(builder, demand_priority, has_inlet_stage, stage_kwargs)
        else
            add_allocation_lp_level_demand_stages!(builder, demand_priority, has_inlet_stage, stage_kwargs)
        end
        if has_inlet_stage
            add_allocation_lp_stage!(
                builder;
                type = is_flow_unit ? AllocationObjectiveType.demand_flow :
                    AllocationObjectiveType.demand_storage,
                terms = [(:flow, link) => 1.0 for link in connections],
                retain = false,
                stage_kwargs...,
            )
        end
    end

    # The route priorities of the inlets of a secondary network and of the nodes in this subnetwork.
    # A flow can be in both, then the priorities add up like in a JuMP expression.
    route_priority_costs = OrderedDict{Tuple{NodeID, NodeID}, Float64}()
    add_route_priority(link, route_priority) =
        iszero(route_priority) ||
        (route_priority_costs[link] = get(route_priority_costs, link, 0.0) + route_priority)
    for link in connections
        add_route_priority(link, graph[link[1]].route_priority)
    end
    for node_id in sort!(collect(graph[].node_ids[subnetwork_id]))
        for downstream_id in outflow_ids(graph, node_id)
            add_route_priority((node_id, downstream_id), graph[node_id].route_priority)
        end
    end
    add_allocation_lp_stage!(
        builder;
        type = AllocationObjectiveType.route_priorities,
        terms = [(:flow, link) => cost for (link, cost) in route_priority_costs],
    )

    # Stay close to the flows of the previous allocation step. The weights increase slightly over
    # the nodes, so that this stage itself has a unique solution, see `add_flow_change!`.
    flow_change_ids = column_keys.flow_change
    n = length(flow_change_ids)
    add_allocation_lp_stage!(
        builder;
        type = AllocationObjectiveType.flow_change,
        terms = [
            (:flow_change, node_id) => 1.0 + FLOW_CHANGE_WEIGHT_SPREAD * (i - 1) / max(n - 1, 1) for
                (i, node_id) in enumerate(flow_change_ids)
        ],
    )
    return nothing
end

"""
The stages of a priority with demands in flow units. The first maximizes what is allocated, with
the demand of each error normalized by the total demand as weight, which is minus its entry in
the row of the average error. The second distributes it fairly, counting the errors of nonzero
demands only, for which the entry of the demand in the row of the relative error is nonzero.
"""
function add_allocation_lp_flow_demand_stages!(
        builder::AllocationLPBuilder,
        demand_priority::Int32,
        has_inlet_stage::Bool,
        stage_kwargs::NamedTuple,
    )::Nothing
    first_terms, first_sources = Pair{Tuple{Symbol, Any}, Float64}[], Tuple{Any, Any}[]
    second_terms, second_sources = Pair{Tuple{Symbol, Any}, Float64}[], Tuple{Any, Any}[]
    average_row = (:average_flow_unit_error_constraint, demand_priority)
    for name in (:user_demand, :flow_demand, :secondary_network)
        first_block = Symbol(name, :_error_first)
        second_block = Symbol(name, :_error_second)
        relative_error_row_block = Symbol(name, :_relative_error_constraint)
        for key in getfield(builder.column_keys, first_block)
            key[2] == demand_priority || continue
            push!(first_terms, (first_block, key) => 0.0)
            push!(first_sources, (average_row, (first_block, key)))
            push!(second_terms, (second_block, key) => 0.0)
            push!(second_sources, ((relative_error_row_block, key), (first_block, key)))
        end
    end

    type = AllocationObjectiveType.demand_flow
    add_allocation_lp_stage!(
        builder;
        type,
        terms = first_terms,
        cost_source = AllocationLPCostSource.minus_entry,
        sources = first_sources,
        last_of_objective = false,
        stage_kwargs...,
    )
    add_allocation_lp_stage!(
        builder;
        type,
        terms = second_terms,
        cost_source = AllocationLPCostSource.nonzero_entry,
        sources = second_sources,
        last_of_objective = !has_inlet_stage,
        stage_kwargs...,
    )
    return nothing
end

"The stages of a priority with demands in storage units, with a weight of 1 for every error"
function add_allocation_lp_level_demand_stages!(
        builder::AllocationLPBuilder,
        demand_priority::Int32,
        has_inlet_stage::Bool,
        stage_kwargs::NamedTuple,
    )::Nothing
    for objective in (:error_first, :error_second)
        terms = Pair{Tuple{Symbol, Any}, Float64}[]
        for side in (:lower, :upper)
            block = getfield(allocation_lp_level_blocks(side), objective)
            for key in getfield(builder.column_keys, block)
                key[2] == demand_priority && push!(terms, (block, key) => 1.0)
            end
        end
        add_allocation_lp_stage!(
            builder;
            type = AllocationObjectiveType.demand_storage,
            terms,
            last_of_objective = (objective == :error_second) && !has_inlet_stage,
            stage_kwargs...,
        )
    end
    return nothing
end
