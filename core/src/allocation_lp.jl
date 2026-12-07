"""
The layout and sparsity pattern of the allocation LP of one subnetwork, in the format of the
HiGHS C API: a column-wise sparse matrix with named blocks of columns and rows.

    min cᵀx  subject to  row_lower ≤ A x ≤ row_upper,  col_lower ≤ x ≤ col_upper

The pattern is built once, from the same data as the JuMP formulation in `allocation_init.jl`.
It is the union over everything that can happen: an entry that is zero now but can be nonzero
later is stored, since the pattern can't change after the LP is passed to HiGHS. Entries that
only get their value when the simulation data is transferred are stored as 0.0 here.

Everything that is stored in an `AllocationLP` has a concrete type that doesn't depend on the
model, since a block that a subnetwork doesn't have is an empty block. Blocks are enum values and
identifiers are `AllocationLPKey`s, so that setting up and updating the LP is type stable, as
`--trim` needs. The dictionaries which find the position of an identifier are for setting up the
LP and for diagnostics.
"""

"""
The blocks of columns (variables), in the order in which they are stored. The identifier of a
column (see `AllocationLPKey`) is a node, a link, or one of these with a demand priority.
"""
@enumx AllocationLPColumn begin
    basin_storage_change  # Basin
    low_storage_factor  # Basin
    flow  # link
    user_demand_allocated  # (UserDemand, priority)
    user_demand_error_first  # (UserDemand, priority)
    user_demand_error_second  # (UserDemand, priority)
    user_demand_relative_error_slack  # (UserDemand, priority)
    user_demand_fairness_error_slack  # (UserDemand, priority)
    flow_demand_allocated  # (node with a FlowDemand, priority)
    flow_demand_extra  # node with a FlowDemand
    flow_demand_error_first  # (node with a FlowDemand, priority)
    flow_demand_error_second  # (node with a FlowDemand, priority)
    flow_demand_relative_error_slack  # (node with a FlowDemand, priority)
    flow_demand_fairness_error_slack  # (node with a FlowDemand, priority)
    level_demand_error_lower_first  # (Basin with a LevelDemand, priority)
    level_demand_error_lower_second  # (Basin with a LevelDemand, priority)
    level_demand_error_upper_first  # (Basin with a LevelDemand, priority)
    level_demand_error_upper_second  # (Basin with a LevelDemand, priority)
    storage_slack_lower  # (Basin with a LevelDemand, priority)
    storage_slack_upper  # (Basin with a LevelDemand, priority)
    level_demand_fairness_error_slack_lower  # (Basin with a LevelDemand, priority)
    level_demand_fairness_error_slack_upper  # (Basin with a LevelDemand, priority)
    tabulated_rating_curve_capacity_slack  # TabulatedRatingCurve
    secondary_network_allocated  # (inlet link, priority)
    secondary_network_error_first  # (inlet link, priority)
    secondary_network_error_second  # (inlet link, priority)
    secondary_network_relative_error_slack  # (inlet link, priority)
    secondary_network_fairness_error_slack  # (inlet link, priority)
    average_flow_unit_error  # priority
    average_storage_unit_error_lower  # priority
    average_storage_unit_error_upper  # priority
    flow_change  # allocation controlled node
    flow_change_slack_negative  # allocation controlled node
    flow_change_slack_positive  # allocation controlled node
end

"The blocks of rows (constraints), named after the constraints of the JuMP formulation"
@enumx AllocationLPRow begin
    volume_conservation  # Basin
    flow_conservation_pump  # Pump
    flow_conservation_outlet  # Outlet
    flow_conservation_linear_resistance  # LinearResistance
    flow_conservation_manning_resistance  # ManningResistance
    flow_conservation_tabulated_rating_curve  # TabulatedRatingCurve
    flow_conservation_junction_pump  # link into a Junction
    flow_conservation_junction_outlet  # link into a Junction
    flow_conservation_junction_linear_resistance  # link into a Junction
    flow_conservation_junction_manning_resistance  # link into a Junction
    flow_conservation_junction_tabulated_rating_curve  # link into a Junction
    linear_resistance_constraint  # LinearResistance
    manning_resistance_constraint  # ManningResistance
    tabulated_rating_curve_constraint  # TabulatedRatingCurve
    pump_constraint  # Pump
    outlet_constraint  # Outlet
    tabulated_rating_curve_capacity_constraint  # TabulatedRatingCurve
    junction_outflow  # link out of a Junction
    user_demand_allocated_sum_constraint  # UserDemand
    user_demand_relative_error_constraint  # (UserDemand, priority)
    user_demand_return_flow  # UserDemand
    user_demand_return_flow_junction  # link from a UserDemand into a Junction
    flow_demand_allocated_sum_constraint  # node with a FlowDemand
    flow_demand_relative_error_constraint  # (node with a FlowDemand, priority)
    storage_constraint_lower  # (Basin with a LevelDemand, priority)
    storage_constraint_upper  # (Basin with a LevelDemand, priority)
    secondary_network_allocated_sum_constraint  # inlet link
    secondary_network_relative_error_constraint  # (inlet link, priority)
    average_flow_unit_error_constraint  # priority
    user_demand_fairness_error_constraint  # (UserDemand, priority)
    flow_demand_fairness_error_constraint  # (node with a FlowDemand, priority)
    secondary_network_demand_fairness_error_constraint  # (inlet link, priority)
    average_storage_unit_error_constraint  # (priority, side)
    level_demand_fairness_error_constraint  # (Basin with a LevelDemand, priority, side)
    flow_change_constraint  # (allocation controlled node, sign)
    # `cᵀx ≤ z*` for a retained stage of the lexicographic optimization, by stage index. These
    # are free rows unless a stage can't be solved with the previous ones handed over by fixing
    # columns, see `constrain_allocation_lp_stages!`.
    objective_constraint  # stage index
end

const ALLOCATION_LP_COLUMN_NAMES = Tuple(Symbol.(instances(AllocationLPColumn.T)))
const ALLOCATION_LP_ROW_NAMES = Tuple(Symbol.(instances(AllocationLPRow.T)))

"The index of a block among the blocks of columns or rows"
allocation_lp_block_index(block::Union{AllocationLPColumn.T, AllocationLPRow.T})::Int =
    Int(block) + 1

"What an identifier of a column or row consists of, see `AllocationLPKey`"
@enumx AllocationLPKeyKind node link node_priority link_priority priority priority_side node_priority_side node_sign index

"The node of an identifier that has fewer nodes than `AllocationLPKey` can hold"
const ALLOCATION_LP_NO_NODE = NodeID(NodeType.Basin, 0, 0)

"""
The identifier of a column or row in its block: a node, a link (`node`, `other_node`), and possibly
a demand priority, and an `index` which is the side of a level demand (1 for lower, 2 for upper),
the sign of a flow change constraint or the index of a stage. One concrete type for all blocks
keeps the containers of identifiers type stable. Constructed from the natural identifier, like
`AllocationLPKey((node_id, demand_priority))`.
"""
@kwdef struct AllocationLPKey
    kind::AllocationLPKeyKind.T
    node::NodeID = ALLOCATION_LP_NO_NODE
    other_node::NodeID = ALLOCATION_LP_NO_NODE
    demand_priority::Int32 = 0
    index::Int = 0
end

allocation_lp_side_index(side::Symbol)::Int =
    side == :lower ? 1 : side == :upper ? 2 : error("Unknown side $side of a level demand.")

AllocationLPKey(key::AllocationLPKey) = key
AllocationLPKey(node::NodeID) = AllocationLPKey(; kind = AllocationLPKeyKind.node, node)
AllocationLPKey((node, other_node)::Tuple{NodeID, NodeID}) =
    AllocationLPKey(; kind = AllocationLPKeyKind.link, node, other_node)
AllocationLPKey((node, demand_priority)::Tuple{NodeID, Int32}) =
    AllocationLPKey(; kind = AllocationLPKeyKind.node_priority, node, demand_priority)
AllocationLPKey(((node, other_node), demand_priority)::Tuple{Tuple{NodeID, NodeID}, Int32}) =
    AllocationLPKey(; kind = AllocationLPKeyKind.link_priority, node, other_node, demand_priority)
AllocationLPKey(demand_priority::Int32) =
    AllocationLPKey(; kind = AllocationLPKeyKind.priority, demand_priority)
AllocationLPKey((demand_priority, side)::Tuple{Int32, Symbol}) = AllocationLPKey(;
    kind = AllocationLPKeyKind.priority_side,
    demand_priority,
    index = allocation_lp_side_index(side),
)
AllocationLPKey((node, demand_priority, side)::Tuple{NodeID, Int32, Symbol}) = AllocationLPKey(;
    kind = AllocationLPKeyKind.node_priority_side,
    node,
    demand_priority,
    index = allocation_lp_side_index(side),
)
AllocationLPKey((node, index)::Tuple{NodeID, Int}) =
    AllocationLPKey(; kind = AllocationLPKeyKind.node_sign, node, index)
AllocationLPKey(index::Int) = AllocationLPKey(; kind = AllocationLPKeyKind.index, index)

"The link of an identifier which has one"
allocation_lp_link(key::AllocationLPKey)::Tuple{NodeID, NodeID} = (key.node, key.other_node)

"""
The natural identifier that an `AllocationLPKey` was constructed from, for diagnostics and tests.
This is not type stable.
"""
function allocation_lp_key_value(key::AllocationLPKey)
    (; kind, node, other_node, demand_priority, index) = key
    side = index == 1 ? :lower : :upper
    return if kind == AllocationLPKeyKind.node
        node
    elseif kind == AllocationLPKeyKind.link
        (node, other_node)
    elseif kind == AllocationLPKeyKind.node_priority
        (node, demand_priority)
    elseif kind == AllocationLPKeyKind.link_priority
        ((node, other_node), demand_priority)
    elseif kind == AllocationLPKeyKind.priority
        demand_priority
    elseif kind == AllocationLPKeyKind.priority_side
        (demand_priority, side)
    elseif kind == AllocationLPKeyKind.node_priority_side
        (node, demand_priority, side)
    elseif kind == AllocationLPKeyKind.node_sign
        (node, index)
    else
        index
    end
end

# Printed per kind, so that every `print` has a concrete argument
function Base.show(io::IO, key::AllocationLPKey)
    (; kind, node, other_node, demand_priority, index) = key
    side = index == 1 ? "lower" : "upper"
    if kind == AllocationLPKeyKind.node
        print(io, node)
    elseif kind == AllocationLPKeyKind.link
        print(io, "(", node, ", ", other_node, ")")
    elseif kind == AllocationLPKeyKind.node_priority
        print(io, "(", node, ", priority ", demand_priority, ")")
    elseif kind == AllocationLPKeyKind.link_priority
        print(io, "((", node, ", ", other_node, "), priority ", demand_priority, ")")
    elseif kind == AllocationLPKeyKind.priority
        print(io, "priority ", demand_priority)
    elseif kind == AllocationLPKeyKind.priority_side
        print(io, "(priority ", demand_priority, ", ", side, ")")
    elseif kind == AllocationLPKeyKind.node_priority_side
        print(io, "(", node, ", priority ", demand_priority, ", ", side, ")")
    elseif kind == AllocationLPKeyKind.node_sign
        print(io, "(", node, ", sign ", index, ")")
    else
        print(io, "index ", index)
    end
    return nothing
end

# Types which only depend on the names of the blocks
const AllocationLPColumnAxes = cvector_axes_type(ALLOCATION_LP_COLUMN_NAMES)
const AllocationLPRowAxes = cvector_axes_type(ALLOCATION_LP_ROW_NAMES)
const AllocationLPColumnVector{T} = CVector{T, Vector{T}, AllocationLPColumnAxes}
const AllocationLPRowVector{T} = CVector{T, Vector{T}, AllocationLPRowAxes}

"""
A vector with the layout of the blocks of columns or rows, filled with `value`. This uses the
constructor of `CVector` that doesn't check the axes, since the general check is not type stable
for more than 32 blocks, and the axes of the LP are contiguous by construction.
"""
function allocation_lp_vector(
        axes::NT,
        value::Float64,
    )::CVector{Float64, Vector{Float64}, NT} where {NT <: NamedTuple}
    n = last(axes[fieldcount(NT)])
    return CVector(fill(value, n), axes, 0, n)
end

"The identifiers of each block of columns or rows"
const AllocationLPKeys = Vector{Vector{AllocationLPKey}}
"The position of each identifier in its block, per block of columns or rows"
const AllocationLPPositions = Vector{Dict{AllocationLPKey, Int}}

allocation_lp_keys(n_blocks::Int)::AllocationLPKeys = [AllocationLPKey[] for _ in 1:n_blocks]
allocation_lp_positions(n_blocks::Int)::AllocationLPPositions =
    [Dict{AllocationLPKey, Int}() for _ in 1:n_blocks]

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
    column_keys::AllocationLPKeys = allocation_lp_keys(length(ALLOCATION_LP_COLUMN_NAMES))
    row_keys::AllocationLPKeys = allocation_lp_keys(length(ALLOCATION_LP_ROW_NAMES))
    column_position::AllocationLPPositions =
        allocation_lp_positions(length(ALLOCATION_LP_COLUMN_NAMES))
    row_position::AllocationLPPositions = allocation_lp_positions(length(ALLOCATION_LP_ROW_NAMES))
    # (row block, position in row block, column block, position in column block, value)
    entries::Vector{Tuple{Int, Int, Int, Int, Float64}} =
        Tuple{Int, Int, Int, Int, Float64}[]
    stages::Vector{AllocationLPBuilderStage} = AllocationLPBuilderStage[]
end

function add_allocation_lp_keys!(
        block_keys::Vector{AllocationLPKey},
        positions::Dict{AllocationLPKey, Int},
        keys,
    )::Nothing
    for key in keys
        lp_key = AllocationLPKey(key)
        haskey(positions, lp_key) &&
            error("The allocation LP has the identifier $lp_key twice in a block.")
        push!(block_keys, lp_key)
        positions[lp_key] = length(block_keys)
    end
    return nothing
end

"The identifiers of a block of columns, while the LP is set up"
allocation_lp_keys(builder::AllocationLPBuilder, block::AllocationLPColumn.T)::Vector{AllocationLPKey} =
    builder.column_keys[allocation_lp_block_index(block)]

function add_allocation_lp_columns!(
        builder::AllocationLPBuilder,
        block::AllocationLPColumn.T,
        keys,
    )::Nothing
    i = allocation_lp_block_index(block)
    return add_allocation_lp_keys!(builder.column_keys[i], builder.column_position[i], keys)
end

function add_allocation_lp_rows!(
        builder::AllocationLPBuilder,
        block::AllocationLPRow.T,
        keys,
    )::Nothing
    i = allocation_lp_block_index(block)
    return add_allocation_lp_keys!(builder.row_keys[i], builder.row_position[i], keys)
end

"""
Add an entry of the matrix. The row and the column must have been added. `value` is 0.0 if the
coefficient is set when the simulation data is transferred.
"""
function add_allocation_lp_entry!(
        builder::AllocationLPBuilder,
        row::Tuple{AllocationLPRow.T, Any},
        column::Tuple{AllocationLPColumn.T, Any},
        value::Float64 = 0.0,
    )::Nothing
    push!(
        builder.entries,
        (
            allocation_lp_position(builder, row)...,
            allocation_lp_position(builder, column)...,
            value,
        ),
    )
    return nothing
end

"The index of the block and the position in it of a column, which must have been added"
function allocation_lp_position(
        builder::AllocationLPBuilder,
        (block, key)::Tuple{AllocationLPColumn.T, Any},
    )::Tuple{Int, Int}
    i = allocation_lp_block_index(block)
    return i, builder.column_position[i][AllocationLPKey(key)]
end

"The index of the block and the position in it of a row, which must have been added"
function allocation_lp_position(
        builder::AllocationLPBuilder,
        (block, key)::Tuple{AllocationLPRow.T, Any},
    )::Tuple{Int, Int}
    i = allocation_lp_block_index(block)
    return i, builder.row_position[i][AllocationLPKey(key)]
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
        columns = Tuple{Int, Int}[allocation_lp_position(builder, column) for (column, _) in terms],
        coefficients = Float64[cost for (_, cost) in terms],
        sources = NTuple{4, Int}[
            (allocation_lp_position(builder, row)..., allocation_lp_position(builder, column)...)
                for (row, column) in sources
        ],
    )
    push!(builder.stages, stage)

    if retain
        stage_idx = length(builder.stages)
        row = (AllocationLPRow.objective_constraint, stage_idx)
        add_allocation_lp_rows!(builder, AllocationLPRow.objective_constraint, (stage_idx,))
        for (column, _) in terms
            add_allocation_lp_entry!(builder, row, column)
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
    column_keys::AllocationLPKeys
    row_keys::AllocationLPKeys
    # The position of an identifier in its block, for the set up and diagnostics
    column_position::AllocationLPPositions
    row_position::AllocationLPPositions
    a_start0::Vector{HiGHS.HighsInt} = A.colptr[1:(end - 1)] .- HiGHS.HighsInt(1)
    a_index0::Vector{HiGHS.HighsInt} = rowvals(A) .- HiGHS.HighsInt(1)
    column_axes::AllocationLPColumnAxes = allocation_lp_axes(AllocationLPColumnAxes, column_keys)
    row_axes::AllocationLPRowAxes = allocation_lp_axes(AllocationLPRowAxes, row_keys)
    col_lower::AllocationLPColumnVector{Float64} = allocation_lp_static_col_lower(column_axes)
    col_upper::AllocationLPColumnVector{Float64} = allocation_lp_static_col_upper(column_axes)
    row_lower::AllocationLPRowVector{Float64} = allocation_lp_static_row_bound(row_axes, -Inf)
    row_upper::AllocationLPRowVector{Float64} = allocation_lp_static_row_bound(row_axes, Inf)
    col_cost::AllocationLPColumnVector{Float64} = allocation_lp_vector(column_axes, 0.0)
    # The solution, see `solve_allocation_lp!`
    col_value::AllocationLPColumnVector{Float64} = allocation_lp_vector(column_axes, 0.0)
    col_dual::AllocationLPColumnVector{Float64} = allocation_lp_vector(column_axes, 0.0)
    row_value::AllocationLPRowVector{Float64} = allocation_lp_vector(row_axes, 0.0)
    row_dual::AllocationLPRowVector{Float64} = allocation_lp_vector(row_axes, 0.0)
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

"The identifiers of a block of columns"
allocation_lp_keys(lp::AllocationLP, block::AllocationLPColumn.T)::Vector{AllocationLPKey} =
    lp.column_keys[allocation_lp_block_index(block)]

"The identifiers of a block of rows"
allocation_lp_keys(lp::AllocationLP, block::AllocationLPRow.T)::Vector{AllocationLPKey} =
    lp.row_keys[allocation_lp_block_index(block)]

"The index of a column in the whole LP"
function allocation_lp_column(lp::AllocationLP, block::AllocationLPColumn.T, key)::Int
    i = allocation_lp_block_index(block)
    return first(lp.column_axes[i]) - 1 + lp.column_position[i][AllocationLPKey(key)]
end

"The index of a row in the whole LP"
function allocation_lp_row(lp::AllocationLP, block::AllocationLPRow.T, key)::Int
    i = allocation_lp_block_index(block)
    return first(lp.row_axes[i]) - 1 + lp.row_position[i][AllocationLPKey(key)]
end

"The number of columns or rows before each block"
function allocation_lp_offsets(block_keys::AllocationLPKeys)::Vector{Int}
    offsets = zeros(Int, length(block_keys))
    for i in 2:length(block_keys)
        offsets[i] = offsets[i - 1] + length(block_keys[i - 1])
    end
    return offsets
end

"""
The ranges of the blocks of columns or rows, which follow each other in the order of the blocks.
The number of blocks follows from the type of the axes, so these are type stable.
"""
function allocation_lp_axes(::Type{NT}, block_keys::AllocationLPKeys)::NT where {NT <: NamedTuple}
    offsets = allocation_lp_offsets(block_keys)
    return NT(
        ntuple(i -> (offsets[i] + 1):(offsets[i] + length(block_keys[i])), Val(fieldcount(NT)))
    )
end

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
    objective_row = allocation_lp_block_index(AllocationLPRow.objective_constraint)
    objective_row_position = builder.row_position[objective_row]

    stages = AllocationLPStage[]
    for (stage_idx, stage) in enumerate(builder.stages)
        columns = Int[column_offsets[block] + position for (block, position) in stage.columns]
        row = if stage.retain
            row_offsets[objective_row] + objective_row_position[AllocationLPKey(stage_idx)]
        else
            0
        end
        source_slots = Int[
            allocation_lp_slot(A, row_offsets[r] + i, column_offsets[c] + j) for
                (r, i, c, j) in stage.sources
        ]
        row_slots = stage.retain ? Int[allocation_lp_slot(A, row, c) for c in columns] : Int[]
        push!(
            stages,
            AllocationLPStage(;
                stage.type,
                stage.demand_priority,
                stage.demand_priority_idx,
                stage.retain,
                stage.last_of_objective,
                stage.cost_source,
                columns,
                coefficients = copy(stage.coefficients),
                source_slots,
                row,
                row_slots,
            ),
        )
    end
    return stages
end

"""
A bound of the rows by definition: the rows `objective_constraint` are free until a stage needs
them, the other rows get their right hand side per allocation step.
"""
function allocation_lp_static_row_bound(row_axes, bound::Float64)::AllocationLPRowVector{Float64}
    row_bound = allocation_lp_vector(row_axes, 0.0)
    view(getdata(row_bound), row_axes.objective_constraint) .= bound
    return row_bound
end

"""
The lower bounds of the columns by definition. The bounds which depend on the simulation, like the
upper bound of the allocation to a demand, are set per allocation step.
"""
function allocation_lp_static_col_lower(column_axes)::AllocationLPColumnVector{Float64}
    col_lower = allocation_lp_vector(column_axes, 0.0)
    # Flows can be negative, and so can the storage change, which is bounded by the storage
    view(getdata(col_lower), column_axes.flow) .= -Inf
    view(getdata(col_lower), column_axes.basin_storage_change) .= -Inf
    return col_lower
end

"The upper bounds of the columns by definition, see `allocation_lp_static_col_lower`"
function allocation_lp_static_col_upper(column_axes)::AllocationLPColumnVector{Float64}
    col_upper = allocation_lp_vector(column_axes, Inf)

    view(getdata(col_upper), column_axes.low_storage_factor) .= 1.0
    # Errors are fractions of the demand
    for block in (
            AllocationLPColumn.user_demand_error_first,
            AllocationLPColumn.user_demand_error_second,
            AllocationLPColumn.flow_demand_error_first,
            AllocationLPColumn.flow_demand_error_second,
            AllocationLPColumn.secondary_network_error_first,
            AllocationLPColumn.secondary_network_error_second,
            AllocationLPColumn.average_flow_unit_error,
        )
        view(getdata(col_upper), column_axes[allocation_lp_block_index(block)]) .= 1.0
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
allocation_lp_level_blocks(side::Symbol) =
    side == :lower ? ALLOCATION_LP_LEVEL_BLOCKS.lower : ALLOCATION_LP_LEVEL_BLOCKS.upper

const ALLOCATION_LP_LEVEL_BLOCKS = (
    lower = (
        error_first = AllocationLPColumn.level_demand_error_lower_first,
        error_second = AllocationLPColumn.level_demand_error_lower_second,
        storage_slack = AllocationLPColumn.storage_slack_lower,
        storage_constraint = AllocationLPRow.storage_constraint_lower,
        fairness_slack = AllocationLPColumn.level_demand_fairness_error_slack_lower,
        average = AllocationLPColumn.average_storage_unit_error_lower,
    ),
    upper = (
        error_first = AllocationLPColumn.level_demand_error_upper_first,
        error_second = AllocationLPColumn.level_demand_error_upper_second,
        storage_slack = AllocationLPColumn.storage_slack_upper,
        storage_constraint = AllocationLPRow.storage_constraint_upper,
        fairness_slack = AllocationLPColumn.level_demand_fairness_error_slack_upper,
        average = AllocationLPColumn.average_storage_unit_error_upper,
    ),
)

"""
The blocks of columns and rows of each kind of demand in flow units: UserDemand, FlowDemand and
secondary networks. A tuple of named tuples of one type, so a loop over them is type stable.
"""
const ALLOCATION_LP_FLOW_DEMAND_BLOCKS = (
    (
        allocated = AllocationLPColumn.user_demand_allocated,
        error_first = AllocationLPColumn.user_demand_error_first,
        error_second = AllocationLPColumn.user_demand_error_second,
        fairness_slack = AllocationLPColumn.user_demand_fairness_error_slack,
        relative_error_constraint = AllocationLPRow.user_demand_relative_error_constraint,
        fairness_constraint = AllocationLPRow.user_demand_fairness_error_constraint,
    ),
    (
        allocated = AllocationLPColumn.flow_demand_allocated,
        error_first = AllocationLPColumn.flow_demand_error_first,
        error_second = AllocationLPColumn.flow_demand_error_second,
        fairness_slack = AllocationLPColumn.flow_demand_fairness_error_slack,
        relative_error_constraint = AllocationLPRow.flow_demand_relative_error_constraint,
        fairness_constraint = AllocationLPRow.flow_demand_fairness_error_constraint,
    ),
    (
        allocated = AllocationLPColumn.secondary_network_allocated,
        error_first = AllocationLPColumn.secondary_network_error_first,
        error_second = AllocationLPColumn.secondary_network_error_second,
        fairness_slack = AllocationLPColumn.secondary_network_fairness_error_slack,
        relative_error_constraint = AllocationLPRow.secondary_network_relative_error_constraint,
        fairness_constraint = AllocationLPRow.secondary_network_demand_fairness_error_constraint,
    ),
)

function add_allocation_lp_basin!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        ::ParametersIndependent,
    )::Nothing
    (; flow_links_subnetwork, node_ids_in_subnetwork) = allocation_model
    (; basin_ids_subnetwork) = node_ids_in_subnetwork
    add_allocation_lp_columns!(builder, AllocationLPColumn.basin_storage_change, basin_ids_subnetwork)
    add_allocation_lp_columns!(builder, AllocationLPColumn.low_storage_factor, basin_ids_subnetwork)
    add_allocation_lp_columns!(builder, AllocationLPColumn.flow, flow_links_subnetwork)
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

    # A call per node type instead of a loop over them, since their types differ
    flow_conservation!(node, single_outflow_rows, junction_rows) =
        add_allocation_lp_flow_conservation!(
        builder, node, single_outflow_rows, junction_rows, graph, subnetwork_id
    )
    flow_conservation!(
        pump, AllocationLPRow.flow_conservation_pump, AllocationLPRow.flow_conservation_junction_pump
    )
    flow_conservation!(
        outlet,
        AllocationLPRow.flow_conservation_outlet,
        AllocationLPRow.flow_conservation_junction_outlet,
    )
    flow_conservation!(
        linear_resistance,
        AllocationLPRow.flow_conservation_linear_resistance,
        AllocationLPRow.flow_conservation_junction_linear_resistance,
    )
    flow_conservation!(
        manning_resistance,
        AllocationLPRow.flow_conservation_manning_resistance,
        AllocationLPRow.flow_conservation_junction_manning_resistance,
    )
    flow_conservation!(
        tabulated_rating_curve,
        AllocationLPRow.flow_conservation_tabulated_rating_curve,
        AllocationLPRow.flow_conservation_junction_tabulated_rating_curve,
    )

    # ΔS - Δt (f_pos - f_neg α + Σ Q_in - Σ Q_out) = 0, with the coefficients set per step
    add_allocation_lp_rows!(builder, AllocationLPRow.volume_conservation, basin_ids_subnetwork)
    for basin_id in basin_ids_subnetwork
        row = (AllocationLPRow.volume_conservation, basin_id)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.basin_storage_change, basin_id), 1.0)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.low_storage_factor, basin_id))
        for other_id in basin.inflow_ids[basin_id.idx]
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, (other_id, basin_id)))
        end
        for other_id in basin.outflow_ids[basin_id.idx]
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, (basin_id, other_id)))
        end
    end
    return nothing
end

"""
Inflow equals outflow for the conservative nodes of one type in the subnetwork. A node that flows
into a Junction passes its flow on to it, in a row of its own.
"""
function add_allocation_lp_flow_conservation!(
        builder::AllocationLPBuilder,
        node::AbstractParameterNode,
        single_outflow_rows::AllocationLPRow.T,
        junction_rows::AllocationLPRow.T,
        graph::MetaGraph,
        subnetwork_id::Int32,
    )::Nothing
    (; node_id, inflow_link, outflow_link) = node
    node_ids = filter(id -> graph[id].subnetwork_id == subnetwork_id, node_id)

    node_ids_single_outflow = filter(id -> !outflow_link[id.idx].link[2].is_routed, node_ids)
    add_allocation_lp_rows!(builder, single_outflow_rows, node_ids_single_outflow)
    for id in node_ids_single_outflow
        row = (single_outflow_rows, id)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, inflow_link[id.idx].link), 1.0)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, outflow_link[id.idx].link), -1.0)
    end

    junction_links = Tuple{NodeID, NodeID}[
        outflow_link[id.idx].link for id in node_ids if outflow_link[id.idx].link[2].is_routed
    ]
    add_allocation_lp_rows!(builder, junction_rows, junction_links)
    for link in junction_links
        row = (junction_rows, link)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, link), 1.0)
        add_allocation_lp_entry!(
            builder, row, (AllocationLPColumn.flow, inflow_link[link[1].idx].link), -1.0
        )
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
        block::AllocationLPRow.T,
        node::AbstractParameterNode,
        node_ids::Vector{NodeID},
    )::Nothing
    (; inflow_link, downstream_level_id) = node
    add_allocation_lp_rows!(builder, block, node_ids)
    for node_id in node_ids
        row = (block, node_id)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, inflow_link[node_id.idx].link), 1.0)

        upstream_node = inflow_link[node_id.idx].link[1]
        downstream_node = downstream_level_id[node_id.idx]
        for basin_id in (upstream_node, downstream_node)
            basin_id.is_basin || continue
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.low_storage_factor, basin_id))
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.basin_storage_change, basin_id))
        end
    end
    return nothing
end

"""
Whether the Basins that the flow of a connector node depends on are in the subnetwork. A node on the
edge of a subnetwork, like an inlet of a secondary network, can only be controlled by allocation,
since its linearized flow-level relation needs the storage of a Basin in another subnetwork.
"""
function allocation_lp_has_basins(
        builder::AllocationLPBuilder,
        node::AbstractParameterNode,
        node_id::NodeID,
    )::Bool
    basin_positions =
        builder.column_position[allocation_lp_block_index(AllocationLPColumn.basin_storage_change)]
    for basin_id in (node.inflow_link[node_id.idx].link[1], node.downstream_level_id[node_id.idx])
        basin_id.is_basin && !haskey(basin_positions, AllocationLPKey(basin_id)) && return false
    end
    return true
end

"""
The flow-level relations of the connector nodes. A Pump, Outlet or TabulatedRatingCurve can be
switched between control by allocation and its linearized flow-level relation by a control state,
so it gets the rows of both: the linearized flow-level relation, and for a TabulatedRatingCurve the
capacity bound. The rows of the state that doesn't hold are free, see
`set_allocation_lp_control_states!`, so the pattern of the LP doesn't depend on the control states.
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

    # A call per node type instead of a loop over them, since their types differ. The linear
    # and Manning resistance can't be controlled by allocation.
    connector!(block, node, node_ids) =
        add_allocation_lp_linearized_connector_node!(builder, block, node, node_ids)
    connector!(
        AllocationLPRow.linear_resistance_constraint,
        linear_resistance,
        linear_resistance_ids_subnetwork,
    )
    connector!(
        AllocationLPRow.manning_resistance_constraint,
        manning_resistance,
        manning_resistance_ids_subnetwork,
    )
    with_basins(node, node_ids) = filter(id -> allocation_lp_has_basins(builder, node, id), node_ids)
    connector!(
        AllocationLPRow.tabulated_rating_curve_constraint,
        tabulated_rating_curve,
        with_basins(tabulated_rating_curve, tabulated_rating_curve_ids_subnetwork),
    )
    connector!(AllocationLPRow.pump_constraint, pump, with_basins(pump, pump_ids_subnetwork))
    connector!(AllocationLPRow.outlet_constraint, outlet, with_basins(outlet, outlet_ids_subnetwork))

    # Q + slack = capacity(h_a) + ∂q/∂S_a ΔS_a, for a TabulatedRatingCurve controlled by allocation.
    # This needs the upstream Basin, if any, to be in the subnetwork.
    basin_positions =
        builder.column_position[allocation_lp_block_index(AllocationLPColumn.basin_storage_change)]
    ids = filter(tabulated_rating_curve_ids_subnetwork) do id
        upstream_id = tabulated_rating_curve.inflow_link[id.idx].link[1]
        upstream_id.type != NodeType.Basin || haskey(basin_positions, AllocationLPKey(upstream_id))
    end
    add_allocation_lp_columns!(builder, AllocationLPColumn.tabulated_rating_curve_capacity_slack, ids)
    add_allocation_lp_rows!(builder, AllocationLPRow.tabulated_rating_curve_capacity_constraint, ids)
    for node_id in ids
        row = (AllocationLPRow.tabulated_rating_curve_capacity_constraint, node_id)
        link = tabulated_rating_curve.inflow_link[node_id.idx].link
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, link), 1.0)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.tabulated_rating_curve_capacity_slack, node_id), 1.0)
        link[1].type == NodeType.Basin &&
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.basin_storage_change, link[1]))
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
    add_allocation_lp_rows!(builder, AllocationLPRow.junction_outflow, links)
    for link in links
        row = (AllocationLPRow.junction_outflow, link)
        fraction = outflow_link_fraction(junction, link)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, link), 1.0)
        for link_metadata in inflow_links[link[1].idx]
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, link_metadata.link), -fraction)
        end
        if user_demand_id[link[1].idx].type == NodeType.UserDemand
            add_allocation_lp_entry!(
                builder, row, (AllocationLPColumn.flow, (link[1], user_demand_id[link[1].idx])), fraction
            )
        end
    end
    return nothing
end

"The identifiers of demand nodes per demand priority"
function allocation_lp_demand_keys(
        node_ids::Vector{NodeID},
        p_independent::ParametersIndependent,
    )::Vector{Tuple{NodeID, Int32}}
    return Tuple{NodeID, Int32}[
        (node_id, demand_priority) for node_id in node_ids for
            demand_priority in DemandPriorityIterator(node_id, p_independent)
    ]
end

"""
The identifiers of the inlets of secondary networks per demand priority. Their demand priorities
are those of the secondary network.
"""
function allocation_lp_demand_keys(
        links::Vector{Tuple{NodeID, NodeID}},
        p_independent::ParametersIndependent,
    )::Vector{Tuple{Tuple{NodeID, NodeID}, Int32}}
    return Tuple{Tuple{NodeID, NodeID}, Int32}[
        (link, demand_priority) for link in links for
            demand_priority in allocation_lp_inlet_priorities(link, p_independent)
    ]
end

"""
The demand priorities of the secondary network of an inlet. `DemandPriorityIterator` returns
`nothing` for a link that is no inlet, which is an error here.
"""
function allocation_lp_inlet_priorities(
        link::Tuple{NodeID, NodeID},
        p_independent::ParametersIndependent,
    )::DemandPriorityIterator{Vector{Bool}}
    iterator = DemandPriorityIterator(link, p_independent)
    isnothing(iterator) && error("$link is not an inlet of a secondary network.")
    return iterator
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
            AllocationLPColumn.user_demand_allocated,
            AllocationLPColumn.user_demand_error_first,
            AllocationLPColumn.user_demand_error_second,
            AllocationLPColumn.user_demand_relative_error_slack,
            AllocationLPColumn.user_demand_fairness_error_slack,
        )
        add_allocation_lp_columns!(builder, block, keys)
    end

    # Σ Q_in - Σ allocated = 0
    add_allocation_lp_rows!(builder, AllocationLPRow.user_demand_allocated_sum_constraint, user_demand_ids_subnetwork)
    for node_id in user_demand_ids_subnetwork
        row = (AllocationLPRow.user_demand_allocated_sum_constraint, node_id)
        for link_metadata in inflow_links[node_id.idx]
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, link_metadata.link), 1.0)
        end
        for demand_priority in DemandPriorityIterator(node_id, p_independent)
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.user_demand_allocated, (node_id, demand_priority)), -1.0)
        end
    end

    # d error - slack + allocated = d
    add_allocation_lp_rows!(builder, AllocationLPRow.user_demand_relative_error_constraint, keys)
    for key in keys
        row = (AllocationLPRow.user_demand_relative_error_constraint, key)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.user_demand_error_first, key))
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.user_demand_relative_error_slack, key), -1.0)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.user_demand_allocated, key), 1.0)
    end

    # The return flow is a fraction of the total inflow
    ids_single_outflow =
        filter(id -> !outflow_link[id.idx].link[2].is_routed, user_demand_ids_subnetwork)
    add_allocation_lp_rows!(builder, AllocationLPRow.user_demand_return_flow, ids_single_outflow)
    for node_id in ids_single_outflow
        row = (AllocationLPRow.user_demand_return_flow, node_id)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, outflow_link[node_id.idx].link), 1.0)
        for link_metadata in inflow_links[node_id.idx]
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, link_metadata.link))
        end
    end

    junction_links = Tuple{NodeID, NodeID}[
        outflow_link[id.idx].link for id in user_demand_ids_subnetwork if
            outflow_link[id.idx].link[2].is_routed
    ]
    add_allocation_lp_rows!(builder, AllocationLPRow.user_demand_return_flow_junction, junction_links)
    for link in junction_links
        row = (AllocationLPRow.user_demand_return_flow_junction, link)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, link), 1.0)
        for link_metadata in inflow_links[link[1].idx]
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, link_metadata.link))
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
            AllocationLPColumn.flow_demand_allocated,
            AllocationLPColumn.flow_demand_error_first,
            AllocationLPColumn.flow_demand_error_second,
            AllocationLPColumn.flow_demand_relative_error_slack,
            AllocationLPColumn.flow_demand_fairness_error_slack,
        )
        add_allocation_lp_columns!(builder, block, keys)
    end
    add_allocation_lp_columns!(builder, AllocationLPColumn.flow_demand_extra, node_ids_subnetwork_with_flow_demand)

    # Q - extra - Σ allocated = 0
    add_allocation_lp_rows!(
        builder, AllocationLPRow.flow_demand_allocated_sum_constraint, node_ids_subnetwork_with_flow_demand
    )
    for node_id in node_ids_subnetwork_with_flow_demand
        row = (AllocationLPRow.flow_demand_allocated_sum_constraint, node_id)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, inflow_link(graph, node_id).link), 1.0)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow_demand_extra, node_id), -1.0)
        for demand_priority in DemandPriorityIterator(node_id, p_independent)
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow_demand_allocated, (node_id, demand_priority)), -1.0)
        end
    end

    add_allocation_lp_rows!(builder, AllocationLPRow.flow_demand_relative_error_constraint, keys)
    for key in keys
        row = (AllocationLPRow.flow_demand_relative_error_constraint, key)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow_demand_error_first, key))
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow_demand_relative_error_slack, key), -1.0)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow_demand_allocated, key), 1.0)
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
            add_allocation_lp_entry!(builder, row, (AllocationLPColumn.basin_storage_change, first(key)), sign)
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

    connecting_links = reduce(
        vcat,
        sort!(collect(values(allocation.primary_network_connections)));
        init = Tuple{NodeID, NodeID}[],
    )
    isempty(connecting_links) && return nothing

    keys = allocation_lp_demand_keys(connecting_links, p_independent)
    for block in (
            AllocationLPColumn.secondary_network_allocated,
            AllocationLPColumn.secondary_network_error_first,
            AllocationLPColumn.secondary_network_error_second,
            AllocationLPColumn.secondary_network_relative_error_slack,
            AllocationLPColumn.secondary_network_fairness_error_slack,
        )
        add_allocation_lp_columns!(builder, block, keys)
    end

    add_allocation_lp_rows!(builder, AllocationLPRow.secondary_network_allocated_sum_constraint, connecting_links)
    for link in connecting_links
        row = (AllocationLPRow.secondary_network_allocated_sum_constraint, link)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, link), 1.0)
        for demand_priority in allocation_lp_inlet_priorities(link, p_independent)
            add_allocation_lp_entry!(
                builder, row, (AllocationLPColumn.secondary_network_allocated, (link, demand_priority)), -1.0
            )
        end
    end

    add_allocation_lp_rows!(builder, AllocationLPRow.secondary_network_relative_error_constraint, keys)
    for key in keys
        row = (AllocationLPRow.secondary_network_relative_error_constraint, key)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.secondary_network_error_first, key))
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.secondary_network_relative_error_slack, key), -1.0)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.secondary_network_allocated, key), 1.0)
    end
    return nothing
end

"A column of a stage with its cost, see `add_allocation_lp_stage!`"
const AllocationLPTerm = Pair{Tuple{AllocationLPColumn.T, AllocationLPKey}, Float64}

"The row and column of the entry of the matrix that a cost follows, see `add_allocation_lp_stage!`"
const AllocationLPEntrySource =
    Tuple{Tuple{AllocationLPRow.T, AllocationLPKey}, Tuple{AllocationLPColumn.T, AllocationLPKey}}

"The first errors of the demands in flow units: UserDemand, FlowDemand and secondary networks"
const ALLOCATION_LP_FLOW_ERROR_BLOCKS =
    (AllocationLPColumn.user_demand_error_first, AllocationLPColumn.flow_demand_error_first, AllocationLPColumn.secondary_network_error_first)

"""
The priorities with flow unit demands (UserDemand, FlowDemand, secondary network) and with
storage unit demands (LevelDemand), which can't be the same.
"""
function allocation_lp_priority_units(
        builder::AllocationLPBuilder,
        demand_priorities_all::Vector{Int32},
    )::Tuple{Vector{Int32}, Vector{Int32}}

    has_priority(block, demand_priority) =
        any(key -> key.demand_priority == demand_priority, allocation_lp_keys(builder, block))
    level_error_blocks = (AllocationLPColumn.level_demand_error_lower_first, AllocationLPColumn.level_demand_error_upper_first)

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

    priorities_flow_unit, priorities_storage_unit =
        allocation_lp_priority_units(builder, demand_priorities_all)
    flow_error_blocks = ALLOCATION_LP_FLOW_ERROR_BLOCKS

    add_allocation_lp_columns!(builder, AllocationLPColumn.average_flow_unit_error, priorities_flow_unit)
    add_allocation_lp_rows!(builder, AllocationLPRow.average_flow_unit_error_constraint, priorities_flow_unit)
    for demand_priority in priorities_flow_unit
        row = (AllocationLPRow.average_flow_unit_error_constraint, demand_priority)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.average_flow_unit_error, demand_priority))
        for block in flow_error_blocks, key in allocation_lp_keys(builder, block)
            key.demand_priority == demand_priority &&
                add_allocation_lp_entry!(builder, row, (block, key), -1.0)
        end
    end

    # error_second - slack - error_first + average = 0
    for blocks in ALLOCATION_LP_FLOW_DEMAND_BLOCKS
        keys = copy(allocation_lp_keys(builder, blocks.fairness_slack))
        add_allocation_lp_rows!(builder, blocks.fairness_constraint, keys)
        for key in keys
            row = (blocks.fairness_constraint, key)
            add_allocation_lp_entry!(builder, row, (blocks.error_second, key), 1.0)
            add_allocation_lp_entry!(builder, row, (blocks.fairness_slack, key), -1.0)
            add_allocation_lp_entry!(builder, row, (blocks.error_first, key), -1.0)
            add_allocation_lp_entry!(
                builder, row, (AllocationLPColumn.average_flow_unit_error, key.demand_priority), 1.0
            )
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
            row = (AllocationLPRow.average_storage_unit_error_constraint, (demand_priority, side))
            add_allocation_lp_rows!(builder, AllocationLPRow.average_storage_unit_error_constraint, [row[2]])
            add_allocation_lp_entry!(builder, row, (average, demand_priority))
            for key in allocation_lp_keys(builder, error_first)
                key.demand_priority == demand_priority &&
                    add_allocation_lp_entry!(builder, row, (error_first, key), -1.0)
            end
        end

        # error_second - slack - ratio error_first + average = 0
        fairness_keys = [(node_id, demand_priority, side) for (node_id, demand_priority) in level_keys]
        add_allocation_lp_rows!(builder, AllocationLPRow.level_demand_fairness_error_constraint, fairness_keys)
        for (node_id, demand_priority, _) in fairness_keys
            row = (AllocationLPRow.level_demand_fairness_error_constraint, (node_id, demand_priority, side))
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
The change of the flow through the nodes that can be controlled by allocation since the previous
allocation timestep: `flow_change - slack - sign Q = -sign previous_flow` for sign ±1. These rows are
free for a node that is not controlled by allocation, see `set_allocation_lp_control_states!`.
"""
function add_allocation_lp_flow_change!(
        builder::AllocationLPBuilder,
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; pump_ids_subnetwork, outlet_ids_subnetwork, tabulated_rating_curve_ids_subnetwork) =
        allocation_model.node_ids_in_subnetwork
    (; graph) = p_independent
    node_ids =
        vcat(pump_ids_subnetwork, outlet_ids_subnetwork, tabulated_rating_curve_ids_subnetwork)

    for block in (AllocationLPColumn.flow_change, AllocationLPColumn.flow_change_slack_negative, AllocationLPColumn.flow_change_slack_positive)
        add_allocation_lp_columns!(builder, block, node_ids)
    end
    rows = [(node_id, sign) for node_id in node_ids for sign in (-1, 1)]
    add_allocation_lp_rows!(builder, AllocationLPRow.flow_change_constraint, rows)
    for (node_id, sign) in rows
        row = (AllocationLPRow.flow_change_constraint, (node_id, sign))
        slack_block = sign == -1 ? AllocationLPColumn.flow_change_slack_negative :
            AllocationLPColumn.flow_change_slack_positive
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow_change, node_id), 1.0)
        add_allocation_lp_entry!(builder, row, (slack_block, node_id), -1.0)
        add_allocation_lp_entry!(builder, row, (AllocationLPColumn.flow, inflow_link(graph, node_id).link), -Float64(sign))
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

    connections = get(primary_network_connections, subnetwork_id, Tuple{NodeID, NodeID}[])

    # The low storage factors come first, so that the demand objectives cannot lower them to
    # hold back water: they may only reduce outflows to prevent negative storage
    add_allocation_lp_stage!(
        builder;
        type = AllocationObjectiveType.low_storage_factor,
        terms = [(AllocationLPColumn.low_storage_factor, id) => -1.0 for id in allocation_lp_keys(builder, AllocationLPColumn.low_storage_factor)],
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
                terms = [(AllocationLPColumn.flow, link) => 1.0 for link in connections],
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
        terms = [(AllocationLPColumn.flow, link) => cost for (link, cost) in route_priority_costs],
    )

    # Stay close to the flows of the previous allocation step, through the nodes that are controlled
    # by allocation. The weights depend on which nodes these are, see `set_allocation_lp_control_states!`.
    add_allocation_lp_stage!(
        builder;
        type = AllocationObjectiveType.flow_change,
        terms = [
            (AllocationLPColumn.flow_change, key) => 0.0 for
                key in allocation_lp_keys(builder, AllocationLPColumn.flow_change)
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
    first_terms, first_sources = AllocationLPTerm[], AllocationLPEntrySource[]
    second_terms, second_sources = AllocationLPTerm[], AllocationLPEntrySource[]
    average_row =
        (AllocationLPRow.average_flow_unit_error_constraint, AllocationLPKey(demand_priority))
    for blocks in ALLOCATION_LP_FLOW_DEMAND_BLOCKS
        for key in allocation_lp_keys(builder, blocks.error_first)
            key.demand_priority == demand_priority || continue
            push!(first_terms, (blocks.error_first, key) => 0.0)
            push!(first_sources, (average_row, (blocks.error_first, key)))
            push!(second_terms, (blocks.error_second, key) => 0.0)
            push!(second_sources, ((blocks.relative_error_constraint, key), (blocks.error_first, key)))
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
    for is_first in (true, false)
        terms = AllocationLPTerm[]
        for side in (:lower, :upper)
            blocks = allocation_lp_level_blocks(side)
            block = is_first ? blocks.error_first : blocks.error_second
            for key in allocation_lp_keys(builder, block)
                key.demand_priority == demand_priority && push!(terms, (block, key) => 1.0)
            end
        end
        add_allocation_lp_stage!(
            builder;
            type = AllocationObjectiveType.demand_storage,
            terms,
            last_of_objective = !is_first && !has_inlet_stage,
            stage_kwargs...,
        )
    end
    return nothing
end
