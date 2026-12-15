"The primal and dual feasibility tolerance of an optimization, which is the default of HiGHS"
const ALLOCATION_LP_FEASIBILITY_TOLERANCE = 1.0e-7

"""
A HiGHS instance, which is destroyed when it is garbage collected. Every `AllocationModel` has its
own, so that the LPs of subnetworks can be solved side by side, each with a serial HiGHS.
"""
mutable struct AllocationLPHighs
    const ptr::Ptr{Cvoid}

    function AllocationLPHighs()
        highs = new(HiGHS.Highs_create())
        finalizer(highs -> HiGHS.Highs_destroy(highs.ptr), highs)
        set_allocation_lp_option!(highs, "output_flag", false)
        set_allocation_lp_option!(highs, "time_limit", 60.0)
        set_allocation_lp_option!(highs, "random_seed", 0)
        set_allocation_lp_option!(highs, "small_matrix_value", 1.0e-12)
        # A solution can violate the feasibility tolerance after unscaling, which ends in status
        # Unknown, also when the presolved problem was solved to optimality. For large problems
        # this happens much less often with max value scaling than with the default equilibration.
        set_allocation_lp_option!(highs, "simplex_scale_strategy", 4)
        # Each LP is solved serially. With the default of 0 threads, HiGHS counts the cores at
        # every run, which on Linux reads /sys and costs about 0.1 ms per solve. One thread also
        # avoids a hang of HiGHS on Windows (ERGO-Code/HiGHS#1257). HiGHS fixes its scheduler at
        # the first solve in a process, so every instance must ask for the same number.
        set_allocation_lp_option!(highs, "threads", 1)
        return highs
    end
end

"The function of the HiGHS C API that sets an option of the type of `value`"
allocation_lp_option_setter(::Bool) = HiGHS.Highs_setBoolOptionValue
allocation_lp_option_setter(::Integer) = HiGHS.Highs_setIntOptionValue
allocation_lp_option_setter(::Float64) = HiGHS.Highs_setDoubleOptionValue
allocation_lp_option_setter(::String) = HiGHS.Highs_setStringOptionValue

function set_allocation_lp_option!(
        highs::AllocationLPHighs,
        name::String,
        value::Union{Bool, Integer, Float64, String},
    )::Nothing
    status = allocation_lp_option_setter(value)(highs.ptr, name, value)
    status == HiGHS.kHighsStatusOk || error("Could not set the HiGHS option $name to $value.")
    return nothing
end

"""
The layout and sparsity pattern of the allocation LP of one subnetwork, in the format of the
HiGHS C API: a column-wise sparse matrix with named blocks of columns and rows.

    min cᵀx  subject to  row_lower ≤ A x ≤ row_upper,  col_lower ≤ x ≤ col_upper

The pattern is built once, from the subnetwork and its nodes, see `AllocationModel`.
It is the union over everything that can happen: an entry that is zero now but can be nonzero
later is stored, since the pattern can't change after the LP is passed to HiGHS. Entries that
only get their value when the simulation data is transferred are stored as 0.0 here.

Everything that is stored in an `AllocationModel` has a concrete type that doesn't depend on the
model, since a block that a subnetwork doesn't have is an empty block. Blocks are enum values and
identifiers are `AllocationLPKey`s, so that setting up and updating the LP is type stable, as
`--trim` needs. The dictionaries which find the position of an identifier are for setting up the
LP and for diagnostics.
"""

"""
The blocks of columns (variables), in the order in which they are stored. The identifier of a
column (see `AllocationLPKey`) is a node, a link, or one of these with a demand priority. An inlet
is a link from the primary network into a secondary network: the connection between these
subnetworks, through which the secondary network gets water from the primary network.
"""
@enumx AllocationLPColumnBlock begin
    basin_storage_change  # Basin
    low_storage_factor  # Basin
    flow  # link
    user_demand_allocated  # (UserDemand, priority)
    user_demand_error_first  # (UserDemand, priority)
    user_demand_error_second  # (UserDemand, priority)
    flow_demand_allocated  # (node with a FlowDemand, priority)
    flow_demand_extra  # node with a FlowDemand
    flow_demand_error_first  # (node with a FlowDemand, priority)
    flow_demand_error_second  # (node with a FlowDemand, priority)
    level_demand_error_lower_first  # (Basin with a LevelDemand, priority)
    level_demand_error_lower_second  # (Basin with a LevelDemand, priority)
    level_demand_error_upper_first  # (Basin with a LevelDemand, priority)
    level_demand_error_upper_second  # (Basin with a LevelDemand, priority)
    secondary_network_allocated  # (inlet between subnetworks, priority)
    secondary_network_error_first  # (inlet between subnetworks, priority)
    secondary_network_error_second  # (inlet between subnetworks, priority)
    average_flow_unit_error  # priority
    average_storage_unit_error_lower  # priority
    average_storage_unit_error_upper  # priority
    flow_change  # allocation controlled node
end

"""
The blocks of rows (constraints). Most are equalities; the inequalities are listed in
`ALLOCATION_LP_ROWS_GREATER` and `ALLOCATION_LP_ROWS_LESS`. An inlet is a link from the primary
network into a secondary network, see `AllocationLPColumnBlock`.
"""
@enumx AllocationLPRowBlock begin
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
    secondary_network_allocated_sum_constraint  # inlet between subnetworks
    secondary_network_relative_error_constraint  # (inlet between subnetworks, priority)
    average_flow_unit_error_constraint  # priority
    user_demand_fairness_error_constraint  # (UserDemand, priority)
    flow_demand_fairness_error_constraint  # (node with a FlowDemand, priority)
    secondary_network_demand_fairness_error_constraint  # (inlet between subnetworks, priority)
    average_storage_unit_error_constraint  # (priority, side)
    level_demand_fairness_error_constraint  # (Basin with a LevelDemand, priority, side)
    flow_change_constraint  # (allocation controlled node, sign)
    # `cᵀx ≤ z*` for a retained stage of the lexicographic optimization, by stage index. These
    # are free rows unless a stage can't be solved with the previous ones handed over by fixing
    # columns, see `constrain_allocation_lp_stages!`.
    objective_constraint  # stage index
end

const ALLOCATION_LP_COLUMN_NAMES = Tuple(Symbol.(instances(AllocationLPColumnBlock.T)))
const ALLOCATION_LP_ROW_NAMES = Tuple(Symbol.(instances(AllocationLPRowBlock.T)))

"""
The blocks of rows that are inequalities `aᵀx ≥ b`: their right hand side is the lower bound and
their upper bound is infinite. The errors are at least the fraction of the demand which is not
allocated, at least their deviation from the average, and the flow change at least the change of
the flow in either direction.
"""
const ALLOCATION_LP_ROWS_GREATER = (
    AllocationLPRowBlock.user_demand_relative_error_constraint,
    AllocationLPRowBlock.flow_demand_relative_error_constraint,
    AllocationLPRowBlock.secondary_network_relative_error_constraint,
    AllocationLPRowBlock.storage_constraint_lower,
    AllocationLPRowBlock.storage_constraint_upper,
    AllocationLPRowBlock.user_demand_fairness_error_constraint,
    AllocationLPRowBlock.flow_demand_fairness_error_constraint,
    AllocationLPRowBlock.secondary_network_demand_fairness_error_constraint,
    AllocationLPRowBlock.level_demand_fairness_error_constraint,
    AllocationLPRowBlock.flow_change_constraint,
)

"""
The blocks of rows that are inequalities `aᵀx ≤ b`: their right hand side is the upper bound and
their lower bound is minus infinite. The flow through a TabulatedRatingCurve is at most its capacity.
"""
const ALLOCATION_LP_ROWS_LESS = (AllocationLPRowBlock.tabulated_rating_curve_capacity_constraint,)

"The index of a block among the blocks of columns or rows"
allocation_lp_block_index(block::Union{AllocationLPColumnBlock.T, AllocationLPRowBlock.T})::Int =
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
    # Which of the fields below make up the identifier
    kind::AllocationLPKeyKind.T
    # The node, or the start of the link
    node::NodeID = ALLOCATION_LP_NO_NODE
    # The end of the link
    other_node::NodeID = ALLOCATION_LP_NO_NODE
    demand_priority::Int32 = 0
    # The side of a level demand (1 for lower, 2 for upper), the sign of a flow change constraint
    # or the index of a stage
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
- `normalized_demand`: the demand in flow units of an error, divided by the total of these demands
  in its priority, like the weight of the first error of a demand
- `nonzero_demand`: 1 if the demand in flow units of an error is nonzero and 0 otherwise, like
  the fairness error of a demand, which only counts if the demand is nonzero
"""
@enumx AllocationLPCostSource static normalized_demand nonzero_demand

"""
A stage of the lexicographic optimization: the cost vector of one objective expression, as the
columns with a cost and their costs. The costs which are not static are updated per allocation
step from the demands in flow units, see `update_allocation_lp_stage_costs!`.

A retained stage may not be made worse by the next ones, which is done by fixing columns at their
bounds, or as a fallback by switching on its row `objective_constraint`, see `optimize_allocation_lp!`.
"""
@kwdef struct AllocationLPStage
    # The kind of objective, for messages and for the collection of secondary network demands
    type::AllocationObjectiveType.T
    # The demand priority of a demand objective, otherwise 0
    demand_priority::Int32 = 0
    # The index of the demand priority among all demand priorities of the model, otherwise 0
    demand_priority_idx::Int = 0
    # Whether the next stages may not make this stage worse
    retain::Bool = true
    # Whether this is the last expression of its objective
    last_of_objective::Bool = true
    # Where the costs come from: static, or per allocation timestep from the demands
    cost_source::AllocationLPCostSource.T = AllocationLPCostSource.static
    # The columns with a cost
    columns::Vector{Int}
    # The cost of each column in `columns`
    coefficients::Vector{Float64}
    # The column of the first error of the demand that each cost follows, if not static
    source_columns::Vector{Int} = []
    # The row `objective_constraint` of a retained stage, otherwise 0, and the index in
    # `nonzeros(A)` of each column in that row
    row::Int = 0
    row_slots::Vector{Int} = []
end

"""
A stage of the lexicographic optimization while the LP is set up, see `AllocationLPStage`. Columns
are stored as the indices of their blocks and the positions in them, like the entries of
`AllocationLPBuilder`, since the positions of the blocks in the LP are not known yet.
"""
@kwdef struct AllocationLPBuilderStage
    # See `AllocationLPStage`
    type::AllocationObjectiveType.T
    demand_priority::Int32 = 0
    demand_priority_idx::Int = 0
    retain::Bool = true
    last_of_objective::Bool = true
    cost_source::AllocationLPCostSource.T = AllocationLPCostSource.static
    # (column block, position) of the columns with a cost
    columns::Vector{Tuple{Int, Int}} = []
    # The cost of each column in `columns`
    coefficients::Vector{Float64} = []
    # (column block, position) of the first error of the demand that each cost follows, if not static
    sources::Vector{Tuple{Int, Int}} = []
end

"""
The entries of the matrix in one row block and one column block, while the LP is set up: per
entry the position of its row in the row block, the position of its column in the column block,
and its value. The sizes of the blocks are not known until all columns and rows are added, so the
entries become a sparse matrix when the LP is assembled, see `allocation_lp_matrix!`.
"""
const AllocationLPBlockEntries = Vector{Tuple{Int, Int, Float64}}

"""
Collects the identifiers of the columns and rows of each block, and the entries of the matrix,
while the LP is being set up. The position of an identifier in its block is stored when it is
added, so an entry is stored by its row block and column block and the positions in them. These
become row and column indices when the sizes of all blocks are known.
"""
@kwdef struct AllocationLPBuilder
    # The subnetwork that the LP is built for
    subnetwork_id::Int32 = 0
    # Per node type the nodes of that type in the subnetwork
    node_ids_in_subnetwork::NodeIDsInSubnetwork = NodeIDsInSubnetwork()
    # The flow links with at least one node in the subnetwork, which get a flow column
    flow_links_subnetwork::Vector{Tuple{NodeID, NodeID}} = []
    # Per column block the identifiers of its columns, in the order of the columns
    column_keys::AllocationLPKeys = allocation_lp_keys(length(ALLOCATION_LP_COLUMN_NAMES))
    # Per row block the identifiers of its rows, in the order of the rows
    row_keys::AllocationLPKeys = allocation_lp_keys(length(ALLOCATION_LP_ROW_NAMES))
    # Per column block the position of each identifier in the block
    column_position::AllocationLPPositions =
        allocation_lp_positions(length(ALLOCATION_LP_COLUMN_NAMES))
    # Per row block the position of each identifier in the block
    row_position::AllocationLPPositions = allocation_lp_positions(length(ALLOCATION_LP_ROW_NAMES))
    # Per (row block, column block) the entries of the matrix in these blocks
    entries::Dict{Tuple{AllocationLPRowBlock.T, AllocationLPColumnBlock.T}, AllocationLPBlockEntries} =
        Dict()
    # The stages of the lexicographic optimization, in order
    stages::Vector{AllocationLPBuilderStage} = []
end

"""
The values of an allocation LP that can change after it is assembled: the matrix, and the costs and
bounds of the columns and rows. HiGHS takes the lower and upper bounds as two vectors. The equalities
have equal `row_lower` and `row_upper`, the inequalities an infinite bound on one side, see
`ALLOCATION_LP_ROWS_GREATER` and `ALLOCATION_LP_ROWS_LESS`. These are in physical units; HiGHS
scales the LP itself, see `AllocationLPHighs`.
"""
@kwdef struct AllocationLPValues
    # The matrix, whose pattern doesn't change after it is assembled
    A::SparseMatrixCSC{Float64, HiGHS.HighsInt}
    # The cost of each column in the stage that is optimized
    col_cost::AllocationLPColumnVector{Float64}
    col_lower::AllocationLPColumnVector{Float64}
    col_upper::AllocationLPColumnVector{Float64}
    row_lower::AllocationLPRowVector{Float64}
    row_upper::AllocationLPRowVector{Float64}
end

"""
The solution of the latest solve of an allocation LP, in physical units: the values and reduced costs
of the columns, and the values and duals of the rows, see `solve_allocation_lp!`.
"""
@kwdef struct AllocationLPSolution
    col_value::AllocationLPColumnVector{Float64}
    col_dual::AllocationLPColumnVector{Float64} = zero(col_value)
    row_value::AllocationLPRowVector{Float64}
    row_dual::AllocationLPRowVector{Float64} = zero(row_value)
end

"""
The hand-over between the stages of the lexicographic optimization, see `optimize_allocation_lp!`:
which stages are retained, and the columns and rows that are fixed or the stages that are
constrained so that the next stages can't make them worse.
"""
@kwdef struct AllocationLPHandOver
    # The retained stages that were solved
    retained_stages::Vector{Int} = []
    # The retained stages of which the row `objective_constraint` is switched on
    constrained_stages::Vector{Int} = []
    # The columns and rows to fix before the next stage, with the bound to fix them at
    columns_to_fix::Vector{Tuple{Int, Float64}} = []
    rows_to_fix::Vector{Tuple{Int, Float64}} = []
    # The fixed columns and rows, with their bounds before they were fixed
    bounds_before_fixing::Vector{Tuple{Int, Float64, Float64}} = []
    row_bounds_before_fixing::Vector{Tuple{Int, Float64, Float64}} = []
    # Buffers of `select_allocation_lp_bounds_to_fix!`, so that it doesn't allocate
    cost_changes::Vector{Float64} = []
    cost_change_order::Vector{Int} = []
    sort_scratch::Vector{Int} = []
    fix_bound::Vector{Bool} = []
end

"""
An equality row of the allocation LP that defines the flow of a link, which the reduced LP leaves
out together with that flow, see `AllocationLPReduction`: the inflow of a connector node by its
linearized flow-level relation, or the outflow by its flow conservation. `always_free` says whether
the flow never gets a bound, so that it needs no row in the reduced LP.
"""
@kwdef struct AllocationLPPivot
    row_block::AllocationLPRowBlock.T
    row_key::AllocationLPKey
    link::Tuple{NodeID, NodeID}
    always_free::Bool
end

"""
The reduced allocation LP that HiGHS solves, and how it follows from the full LP. The full LP
(`AllocationModel.lp`) stays the source of truth: its values are set per allocation timestep, the
hand-over between the stages fixes its bounds, and the results are read from it.

The flow of a link that an equality row defines is eliminated with that row, see `AllocationLPPivot`.
In terms of the columns z of the reduced LP, an eliminated column is x_e = P_e z + x0_e. Its
`group` is the set of columns that are equal up to sign by flow conservation:

- a group with a kept column merges into that column, whose bounds are the intersection of those
  of the group;
- a group defined by a linearized flow-level relation is substituted, and has a ranged row
  `l ≤ P_e z ≤ u` in the reduced LP only if one of its columns can get a bound.

The pattern of the reduced LP is fixed when it is set up, like that of the full LP. Before every
solve its values are computed from the full LP by the plans below, see `reduce_allocation_lp!`, and
afterwards its solution is expanded to the full LP, see `expand_allocation_lp_solution!`.
"""
@kwdef struct AllocationLPReduction
    # Whether HiGHS solves the reduced LP, otherwise the full LP
    enabled::Base.RefValue{Bool} = Ref(true)
    # The full column of each reduced column, and the reduced column of each full column or 0
    kept_columns::Vector{Int} = []
    reduced_column::Vector{Int} = []
    # The full row of each reduced row that isn't a ranged row, and the reduced row of each full row
    # or 0
    kept_rows::Vector{Int} = []
    reduced_row::Vector{Int} = []
    # The eliminated columns, in an order in which each only depends on those before it, and the
    # slot in `nonzeros(A)` of the coefficient of each in its defining row
    eliminated::Vector{Int} = []
    defining_row::Vector{Int} = []
    pivot_slot::Vector{Int} = []
    # Per eliminated column, the range of its entries of P in `p_column` and `p_value`
    p_start::Vector{Int} = [1]
    p_column::Vector{Int} = []
    p_value::Vector{Float64} = []
    # The plan of P: per entry, the range of its terms. A term is the slot of a coefficient of the
    # defining row and the entry of P of the column of that coefficient, or 0 for a kept column.
    p_term_start::Vector{Int} = [1]
    p_term_slot::Vector{Int} = []
    p_term_source::Vector{Int} = []
    # x0 per eliminated column, with its plan: the slots of the defining row and the indices of the
    # eliminated columns of these coefficients
    x0::Vector{Float64} = []
    x0_term_start::Vector{Int} = [1]
    x0_term_slot::Vector{Int} = []
    x0_term_source::Vector{Int} = []
    # Per reduced column, its group: the full columns with their signs, the kept column first
    column_group_start::Vector{Int} = [1]
    column_group::Vector{Int} = []
    column_group_sign::Vector{Float64} = []
    # Per ranged row, the index in `eliminated` of the column that it gives, and its group
    ranged_source::Vector{Int} = []
    ranged_group_start::Vector{Int} = [1]
    ranged_group::Vector{Int} = []
    ranged_group_sign::Vector{Float64} = []
    # The eliminated columns which are in no ranged row and no merged group, which must stay free
    free_columns::Vector{Int} = []
    # The flow conservation rows that were eliminated, of which the right hand side must stay 0
    conservation_rows::Vector{Int} = []
    # The matrix of the reduced LP, and the 0-based arrays for HiGHS
    A::SparseMatrixCSC{Float64, HiGHS.HighsInt} = spzeros(Float64, HiGHS.HighsInt, 0, 0)
    a_start0::Vector{HiGHS.HighsInt} = []
    a_index0::Vector{HiGHS.HighsInt} = []
    # The plan of the reduced matrix: per slot, the slot in the full matrix with the same entry or
    # 0, and the range of its terms. A term is the slot of a coefficient in the full matrix, or 0
    # for 1, times an entry of P.
    a_direct::Vector{Int} = []
    a_term_start::Vector{Int} = [1]
    a_term_slot::Vector{Int} = []
    a_term_p::Vector{Int} = []
    # The plan of the bounds of the kept rows: per kept row, the slots of its coefficients of the
    # eliminated columns and their indices in `eliminated`
    r_term_start::Vector{Int} = [1]
    r_term_slot::Vector{Int} = []
    r_term_source::Vector{Int} = []
    # The values of the reduced LP, with the costs as HiGHS gets them
    col_cost::Vector{Float64} = []
    col_lower::Vector{Float64} = []
    col_upper::Vector{Float64} = []
    row_lower::Vector{Float64} = []
    row_upper::Vector{Float64} = []
    cost_offset::Base.RefValue{Float64} = Ref(0.0)
    # The solution of the reduced LP
    col_value::Vector{Float64} = zeros(length(col_cost))
    col_dual::Vector{Float64} = zeros(length(col_cost))
    row_value::Vector{Float64} = zeros(length(row_lower))
    row_dual::Vector{Float64} = zeros(length(row_lower))
end

"""
Counters of the solves of an allocation LP over the simulation, to compare solver settings, see
`optimize_allocation_lp!`. A fallback is counted per stage and per step of the
fallback chain that the stage needed. The differences between two records are written to
`solver_stats_allocation.nc`, see `record_allocation_stats!`.
"""
@kwdef mutable struct AllocationLPStatistics
    # The runs of HiGHS, including fallbacks and the demand collection of secondary networks
    lp_solves::Int = 0
    # The stages that were optimized
    optimized_stages::Int = 0
    # The stages that were solved again with the previous objectives as constraints instead of
    # fixed bounds, with these constraints relaxed, without presolve after an infeasible status, or
    # with the looser feasibility tolerance
    fallback_constrained::Int = 0
    fallback_relaxed::Int = 0
    fallback_no_presolve::Int = 0
    fallback_loose_tolerance::Int = 0
    # The stages that could not be solved
    failed_stages::Int = 0
    # The simplex iterations, and the time of all runs of HiGHS (s)
    simplex_iterations::Int = 0
    # The runs of HiGHS that started from the basis of the previous run
    warm_starts::Int = 0
    solve_time::Float64 = 0.0
    # The time of setting up and optimizing the LP of this subnetwork (s)
    computation_time::Float64 = 0.0
    # The allocation timesteps that were kept, and those that were retried with half the timestep
    # because the LP of this subnetwork failed
    accepted_timesteps::Int = 0
    rejected_timesteps::Int = 0
    # A buffer to read an integer from HiGHS without allocating
    int_buffer::Base.RefValue{HiGHS.HighsInt} = Ref{HiGHS.HighsInt}(0)
end

"""
The allocation of one subnetwork: its nodes, its state between allocation timesteps, and its LP.
Every field follows from the `builder` and a few arguments, see `AllocationModel(subnetwork_id,
p_independent)`. All memory is allocated here, so an allocation timestep doesn't allocate.

The LP is the sparse matrix `lp.A` and where the blocks of columns and rows are. They follow from
the `builder`, which keeps the identifiers of the columns and rows. Only the entries of the matrix
change after assembly.
"""
@kwdef struct AllocationModel
    # The builder of the LP, from which the subnetwork and the LP follow
    builder::AllocationLPBuilder
    # The ID of this subnetwork
    subnetwork_id::Int32 = builder.subnetwork_id
    # Per node type the nodes of that type in the subnetwork
    node_ids_in_subnetwork::NodeIDsInSubnetwork = builder.node_ids_in_subnetwork
    # Per demand priority of the whole model, whether this subnetwork has a demand of it
    has_demand_priority::Vector{Bool} = []

    # The state between allocation timesteps
    # Per Basin, the forcing over the allocation timestep that is known beforehand
    # (precipitation, drainage, surface runoff)
    explicit_positive_forcing_volume::Vector{Float64} =
        zeros(length(node_ids_in_subnetwork.basin_ids_subnetwork))
    # Per Basin, the forcing over the allocation timestep that depends on the storage (evaporation
    # and infiltration), without a reduction by the low storage factor
    implicit_negative_forcing_volume::Vector{Float64} = copy(explicit_positive_forcing_volume)
    # Per UserDemand and per inflow link, the net volume supplied since the latest intervention
    user_demand_supplied_volume::Vector{Vector{Float64}} =
        [[] for _ in node_ids_in_subnetwork.user_demand_ids_subnetwork]
    # Per node with a FlowDemand, the link of which the flow counts as supplied
    flow_demand_inflow_links::Vector{Tuple{NodeID, NodeID}} = []
    # Per node with a FlowDemand, the net volume supplied since the latest intervention
    flow_demand_supplied_volume::Vector{Float64} =
        zeros(length(node_ids_in_subnetwork.node_ids_subnetwork_with_flow_demand))
    # The inlets of this secondary network: the links from the primary network into it, which
    # connect the two subnetworks. Empty for the primary network.
    secondary_network_inlets::Vector{Tuple{NodeID, NodeID}} = []
    # Per inlet and demand priority, the demand of this secondary network from the primary network
    secondary_network_demand::Matrix{Float64} =
        zeros(length(secondary_network_inlets), length(has_demand_priority))
    # The flow links with at least one node in this subnetwork
    flow_links_subnetwork::Vector{Tuple{NodeID, NodeID}} = builder.flow_links_subnetwork

    # Buffers which are filled per allocation timestep
    # Per demand priority, the sum of the current areas of the Basins with a LevelDemand
    level_demand_area_sum::Vector{Float64} = zeros(length(has_demand_priority))
    # Per demand priority, the number of Basins with a LevelDemand
    level_demand_count::Vector{Int} = zeros(Int, length(has_demand_priority))
    # Per demand priority, the mean current area of the Basins with a LevelDemand
    level_demand_area_scale::Vector{Float64} = copy(level_demand_area_sum)
    # Per UserDemand, the sum of its demands over the demand priorities
    user_demand_total::Vector{Float64} =
        zeros(length(node_ids_in_subnetwork.user_demand_ids_subnetwork))
    # Per demand priority, the sum of the demands in flow units (UserDemand, FlowDemand and
    # secondary networks), which normalizes them
    flow_unit_demand_total::Vector{Float64} = copy(level_demand_area_sum)

    # The LP
    # Per block the identifiers of its columns and rows
    column_keys::AllocationLPKeys = builder.column_keys
    row_keys::AllocationLPKeys = builder.row_keys
    # Per block the position of each identifier in it, for the set up and diagnostics
    column_position::AllocationLPPositions = builder.column_position
    row_position::AllocationLPPositions = builder.row_position
    # The range of each block of columns and rows
    column_axes::AllocationLPColumnAxes = allocation_lp_axes(AllocationLPColumnAxes, column_keys)
    row_axes::AllocationLPRowAxes = allocation_lp_axes(AllocationLPRowAxes, row_keys)
    # The matrix, costs and bounds in physical units
    lp::AllocationLPValues = AllocationLPValues(;
        A = allocation_lp_matrix!(builder),
        col_cost = allocation_lp_vector(column_axes, 0.0),
        col_lower = allocation_lp_static_col_lower(column_axes),
        col_upper = allocation_lp_static_col_upper(column_axes),
        row_lower = allocation_lp_static_row_lower(row_axes),
        row_upper = allocation_lp_static_row_upper(row_axes),
    )
    # The costs times `cost_scale`, as HiGHS gets them without the reduction, see `pass_allocation_lp!`
    scaled_col_cost::AllocationLPColumnVector{Float64} = zero(lp.col_cost)
    # The 0-based start of each column in `nonzeros(A)` and row index of each entry, for HiGHS
    a_start0::Vector{HiGHS.HighsInt} = lp.A.colptr[1:(end - 1)] .- HiGHS.HighsInt(1)
    a_index0::Vector{HiGHS.HighsInt} = rowvals(lp.A) .- HiGHS.HighsInt(1)
    # The rows that define a flow which the reduced LP leaves out, and the reduced LP that HiGHS
    # solves, see `AllocationLPReduction`
    pivots::Vector{AllocationLPPivot} = AllocationLPPivot[]
    reduction::AllocationLPReduction =
        allocation_lp_reduction(lp.A, column_axes, row_axes, column_position, row_position, pivots)
    # Per column, the demand in flow units of the column of its first error, see
    # `AllocationLPCostSource`
    flow_unit_demand::AllocationLPColumnVector{Float64} = allocation_lp_vector(column_axes, 0.0)
    # The solution of the latest solve
    solution::AllocationLPSolution = AllocationLPSolution(;
        col_value = allocation_lp_vector(column_axes, 0.0),
        row_value = allocation_lp_vector(row_axes, 0.0),
    )
    # The instance of HiGHS that solves this LP
    highs::AllocationLPHighs = AllocationLPHighs()
    # The feasibility tolerance of the latest solve, which a retry loosens
    feasibility_tolerance::Base.RefValue{Float64} = Ref(ALLOCATION_LP_FEASIBILITY_TOLERANCE)
    # Whether HiGHS may presolve, so that solver settings can be compared
    presolve::Base.RefValue{Bool} = Ref(true)
    # Whether the latest optimal basis of HiGHS is reused for the next solve, see
    # `solve_allocation_lp!`, and that basis, of the full or the reduced LP
    warm_start::Base.RefValue{Bool} = Ref(false)
    has_basis::Base.RefValue{Bool} = Ref(false)
    col_basis::Vector{HiGHS.HighsInt} = zeros(HiGHS.HighsInt, length(lp.col_cost))
    row_basis::Vector{HiGHS.HighsInt} = zeros(HiGHS.HighsInt, length(lp.row_lower))
    reduced_col_basis::Vector{HiGHS.HighsInt} = zeros(HiGHS.HighsInt, length(reduction.col_cost))
    reduced_row_basis::Vector{HiGHS.HighsInt} = zeros(HiGHS.HighsInt, length(reduction.row_lower))
    # Counters of the solves over the simulation
    statistics::AllocationLPStatistics = AllocationLPStatistics()
    # The counters at the latest record of `solver_stats_allocation.nc`
    statistics_recorded::Base.RefValue{AllocationLPStatistics} = Ref(AllocationLPStatistics())

    # The lexicographic optimization, see `optimize_allocation_lp!`
    # The stages, in the order in which they are optimized
    stages::Vector{AllocationLPStage} = allocation_lp_stages(builder, lp.A)
    # The value of each stage in the latest solution
    stage_values::Vector{Float64} = zeros(length(stages))
    # Per stage the factor of its costs, a power of two that makes its largest cost about 1,
    # since HiGHS compares the reduced costs with an absolute tolerance, see
    # `set_allocation_lp_stage_cost_scales!`
    stage_cost_scale::Vector{Float64} = ones(length(stages))
    # The factor of the costs of the stage that is optimized
    cost_scale::Base.RefValue{Float64} = Ref(1.0)
    # The hand-over between the stages
    hand_over::AllocationLPHandOver = AllocationLPHandOver()

    # The flows per link of the physical layer while they are saved, see `save_allocation_lp_flows!`
    horizontal_flow_record::OrderedDict{Tuple{NodeID, NodeID}, FlowRecordDatum} = OrderedDict()
end
"""
The allocation models of all subnetworks, and which of them are secondary networks and which is the
primary network, which is known when the model is initialized.
"""
@kwdef struct AllocationNetworks
    # The allocation models of all subnetworks
    allocation_models::Vector{AllocationModel}
    # The indices of the secondary networks in `allocation_models`, in the order of their
    # subnetwork IDs
    secondary_indices::Vector{Int} = sort!(
        findall(model -> !is_primary_network(model.subnetwork_id), allocation_models);
        by = i -> allocation_models[i].subnetwork_id,
    )
    # The secondary networks, in the same order
    secondary_networks::Vector{AllocationModel} = allocation_models[secondary_indices]
    # The index of the primary network in `allocation_models`, or 0 if there is none
    primary_index::Int =
        something(findfirst(model -> is_primary_network(model.subnetwork_id), allocation_models), 0)
end
