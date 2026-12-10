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
        # On Windows HiGHS.jl sets the threads to half the logical processors, against a hang of
        # HiGHS (ERGO-Code/HiGHS#1257). HiGHS fixes its thread scheduler at the first solve, and
        # a later solve that asks for another number of threads fails, so the same value keeps
        # another HiGHS in the same process working, like one used through JuMP.
        if Sys.iswindows()
            set_allocation_lp_option!(highs, "threads", max(1, div(length(Sys.cpu_info()), 2)))
        end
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
column (see `AllocationLPKey`) is a node, a link, or one of these with a demand priority.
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
    secondary_network_allocated  # (inlet link, priority)
    secondary_network_error_first  # (inlet link, priority)
    secondary_network_error_second  # (inlet link, priority)
    average_flow_unit_error  # priority
    average_storage_unit_error_lower  # priority
    average_storage_unit_error_upper  # priority
    flow_change  # allocation controlled node
end

"""
The blocks of rows (constraints). Most are equalities; the inequalities are listed in
`ALLOCATION_LP_ROWS_GREATER` and `ALLOCATION_LP_ROWS_LESS`.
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
    type::AllocationObjectiveType.T
    demand_priority::Int32 = 0
    demand_priority_idx::Int = 0
    retain::Bool = true
    # Whether this is the last expression of its objective
    last_of_objective::Bool = true
    cost_source::AllocationLPCostSource.T = AllocationLPCostSource.static
    columns::Vector{Int}
    coefficients::Vector{Float64}
    # The column of the first error of the demand that each cost follows, if not static
    source_columns::Vector{Int} = Int[]
    # The row `objective_constraint` of a retained stage, otherwise 0, and the index in
    # `nonzeros(A)` of each column in that row
    row::Int = 0
    row_slots::Vector{Int} = Int[]
end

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
    # (column block, position) of the first error of the demand that each cost follows, if not static
    sources::Vector{Tuple{Int, Int}} = Tuple{Int, Int}[]
end

"""
Collects the identifiers of the columns and rows of each block, and the entries of the matrix,
while the LP is being set up. The position of an identifier in its block is stored when it is
added, so an entry is stored as the indices of its row block and column block and the positions
in them. These become row and column indices when the sizes of all blocks are known.
"""
@kwdef struct AllocationLPBuilder
    # The subnetwork that the LP is built for
    subnetwork_id::Int32 = Int32(0)
    node_ids_in_subnetwork::NodeIDsInSubnetwork =
        NodeIDsInSubnetwork((NodeID[] for _ in 1:fieldcount(NodeIDsInSubnetwork))...)
    flow_links_subnetwork::Vector{Tuple{NodeID, NodeID}} = Tuple{NodeID, NodeID}[]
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

"""
The allocation of one subnetwork: its nodes, its state between allocation timesteps, and its LP.

subnetwork_id: The ID of this subnetwork
node_ids_in_subnetwork: Per node type a vector of the nodes of that type in the subnetwork
has_demand_priority: Per demand priority in the whole model whether a demand of this priority is present in this
    subnetwork
explicit_positive_forcing_volume: Per Basin, the computable cumulative forcing over the coming allocation timestep
implicit_negative_forcing_volume: Per Basin, the predicted cumulative forcing over the coming allocation timestep (assuming no reduction)
user_demand_supplied_volume: Per UserDemand and per inflow link, the net volume supplied since the latest intervention
flow_demand_inflow_links: Per node with a FlowDemand, the link of which the flow counts as supplied
flow_demand_supplied_volume: Per node with a FlowDemand, the net volume supplied since the latest intervention
secondary_network_inlets: The links from the primary network into this secondary network (empty for the primary network)
secondary_network_demand: Per inlet and demand priority, the demand of this secondary network from the primary network
flow_links_subnetwork: The physical layer flow links from which at least one node has this allocation model's subnetwork ID
scaling: The flow and storage scaling factors to make the optimization problem more numerically stable
level_demand_area_sum: Per demand priority, the sum of the current areas of the Basins with a LevelDemand
level_demand_count: Per demand priority, the number of Basins with a LevelDemand
level_demand_area_scale: Per demand priority, the mean current area of the Basins with a LevelDemand
user_demand_total: Per UserDemand, the sum of its demands over the demand priorities
flow_unit_demand_total: Per demand priority, the sum of the demands in flow units (UserDemand, FlowDemand
    and secondary networks), which normalizes them
flow_unit_demand: Per column, the demand in flow units of the column of its first error, see
    `AllocationLPCostSource`

The LP is the sparse matrix `A` and where the blocks of columns and rows are. They follow from the
`builder`, which keeps the identifiers of the columns and rows. `A` is the source of truth. Only `A.nzval` changes after assembly. HiGHS
wants 0-based start and index vectors, which are copied once in `a_start0` and `a_index0`.
Everything else follows from `A` and the identifiers of the columns and rows.

The equalities have equal `row_lower` and `row_upper`, the inequalities an infinite bound on one
side, see `ALLOCATION_LP_ROWS_GREATER` and `ALLOCATION_LP_ROWS_LESS`. They are two vectors since
that is what HiGHS takes.
"""
@kwdef struct AllocationModel
    # The builder of the LP, from which the subnetwork and the LP follow
    builder::AllocationLPBuilder
    subnetwork_id::Int32 = builder.subnetwork_id
    node_ids_in_subnetwork::NodeIDsInSubnetwork = builder.node_ids_in_subnetwork
    has_demand_priority::Vector{Bool} = Bool[]
    explicit_positive_forcing_volume::Vector{Float64} =
        zeros(length(node_ids_in_subnetwork.basin_ids_subnetwork))
    implicit_negative_forcing_volume::Vector{Float64} =
        zeros(length(node_ids_in_subnetwork.basin_ids_subnetwork))
    user_demand_supplied_volume::Vector{Vector{Float64}} =
        [Float64[] for _ in node_ids_in_subnetwork.user_demand_ids_subnetwork]
    flow_demand_inflow_links::Vector{Tuple{NodeID, NodeID}} = Tuple{NodeID, NodeID}[]
    flow_demand_supplied_volume::Vector{Float64} =
        zeros(length(node_ids_in_subnetwork.node_ids_subnetwork_with_flow_demand))
    secondary_network_inlets::Vector{Tuple{NodeID, NodeID}} = Tuple{NodeID, NodeID}[]
    secondary_network_demand::Matrix{Float64} =
        zeros(length(secondary_network_inlets), length(has_demand_priority))
    flow_links_subnetwork::Vector{Tuple{NodeID, NodeID}} = builder.flow_links_subnetwork
    scaling::ScalingFactors = ScalingFactors()
    # A buffer for the flows that scale a subnetwork without a Basin, see `typical_boundary_flow`
    boundary_flows::Vector{Float64} = Float64[]
    level_demand_area_sum::Vector{Float64} = zeros(length(has_demand_priority))
    level_demand_count::Vector{Int} = zeros(Int, length(has_demand_priority))
    level_demand_area_scale::Vector{Float64} = zeros(length(has_demand_priority))
    user_demand_total::Vector{Float64} =
        zeros(length(node_ids_in_subnetwork.user_demand_ids_subnetwork))
    flow_unit_demand_total::Vector{Float64} = zeros(length(has_demand_priority))
    # The LP
    column_keys::AllocationLPKeys = builder.column_keys
    row_keys::AllocationLPKeys = builder.row_keys
    # The position of an identifier in its block, for the set up and diagnostics
    column_position::AllocationLPPositions = builder.column_position
    row_position::AllocationLPPositions = builder.row_position
    A::SparseMatrixCSC{Float64, HiGHS.HighsInt} = allocation_lp_matrix!(builder)
    a_start0::Vector{HiGHS.HighsInt} = A.colptr[1:(end - 1)] .- HiGHS.HighsInt(1)
    a_index0::Vector{HiGHS.HighsInt} = rowvals(A) .- HiGHS.HighsInt(1)
    column_axes::AllocationLPColumnAxes = allocation_lp_axes(AllocationLPColumnAxes, column_keys)
    row_axes::AllocationLPRowAxes = allocation_lp_axes(AllocationLPRowAxes, row_keys)
    col_lower::AllocationLPColumnVector{Float64} = allocation_lp_static_col_lower(column_axes)
    col_upper::AllocationLPColumnVector{Float64} = allocation_lp_static_col_upper(column_axes)
    row_lower::AllocationLPRowVector{Float64} = allocation_lp_static_row_lower(row_axes)
    row_upper::AllocationLPRowVector{Float64} = allocation_lp_static_row_upper(row_axes)
    col_cost::AllocationLPColumnVector{Float64} = allocation_lp_vector(column_axes, 0.0)
    flow_unit_demand::AllocationLPColumnVector{Float64} = allocation_lp_vector(column_axes, 0.0)
    # The solution, see `solve_allocation_lp!`
    col_value::AllocationLPColumnVector{Float64} = allocation_lp_vector(column_axes, 0.0)
    col_dual::AllocationLPColumnVector{Float64} = allocation_lp_vector(column_axes, 0.0)
    row_value::AllocationLPRowVector{Float64} = allocation_lp_vector(row_axes, 0.0)
    row_dual::AllocationLPRowVector{Float64} = allocation_lp_vector(row_axes, 0.0)
    highs::AllocationLPHighs = AllocationLPHighs()
    # The feasibility tolerance of the latest solve, which a retry loosens
    feasibility_tolerance::Base.RefValue{Float64} = Ref(ALLOCATION_LP_FEASIBILITY_TOLERANCE)
    stages::Vector{AllocationLPStage} = allocation_lp_stages(builder, A)
    # The state of the lexicographic optimization, see `optimize_allocation_lp!`: the value of
    # each stage in the latest solution, the retained stages that were solved, those of which the
    # row `objective_constraint` is switched on, the columns and rows to fix before the next stage
    # with the bound to fix them at, and their bounds before they were fixed
    stage_values::Vector{Float64} = zeros(length(stages))
    retained_stages::Vector{Int} = Int[]
    constrained_stages::Vector{Int} = Int[]
    columns_to_fix::Vector{Tuple{Int, Float64}} = Tuple{Int, Float64}[]
    rows_to_fix::Vector{Tuple{Int, Float64}} = Tuple{Int, Float64}[]
    bounds_before_fixing::Vector{Tuple{Int, Float64, Float64}} = Tuple{Int, Float64, Float64}[]
    row_bounds_before_fixing::Vector{Tuple{Int, Float64, Float64}} =
        Tuple{Int, Float64, Float64}[]
    # Buffers of `select_allocation_lp_bounds_to_fix!`, so that it doesn't allocate
    cost_changes::Vector{Float64} = Float64[]
    cost_change_order::Vector{Int} = Int[]
    sort_scratch::Vector{Int} = Int[]
    fix_bound::Vector{Bool} = Bool[]
    # The flows per link of the physical layer while they are saved, see `save_allocation_lp_flows!`
    horizontal_flow_record::OrderedDict{Tuple{NodeID, NodeID}, FlowRecordDatum} =
        OrderedDict{Tuple{NodeID, NodeID}, FlowRecordDatum}()
end

"""
The allocation models of all subnetworks, and which of them are secondary networks and which is the
primary network, which is known when the model is initialized.
"""
@kwdef struct AllocationNetworks
    allocation_models::Vector{AllocationModel}
    # The indices of the secondary networks, in the order of their subnetwork IDs
    secondary_indices::Vector{Int} = sort!(
        findall(model -> !is_primary_network(model.subnetwork_id), allocation_models);
        by = i -> allocation_models[i].subnetwork_id,
    )
    secondary_networks::Vector{AllocationModel} = allocation_models[secondary_indices]
    # The index of the primary network, or 0 if there is none
    primary_index::Int =
        something(findfirst(model -> is_primary_network(model.subnetwork_id), allocation_models), 0)
end
