"The primal and dual feasibility tolerance of an optimization, which is the default of HiGHS"
const ALLOCATION_LP_FEASIBILITY_TOLERANCE = 1.0e-7

"""
A HiGHS instance, which is destroyed when it is garbage collected. Every `AllocationLP` has its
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

function set_allocation_lp_option!(highs::AllocationLPHighs, name::String, value::Bool)::Nothing
    status = HiGHS.Highs_setBoolOptionValue(highs.ptr, name, value)
    status == HiGHS.kHighsStatusOk || error("Could not set the HiGHS option $name to $value.")
    return nothing
end

function set_allocation_lp_option!(highs::AllocationLPHighs, name::String, value::Integer)::Nothing
    status = HiGHS.Highs_setIntOptionValue(highs.ptr, name, value)
    status == HiGHS.kHighsStatusOk || error("Could not set the HiGHS option $name to $value.")
    return nothing
end

function set_allocation_lp_option!(highs::AllocationLPHighs, name::String, value::Float64)::Nothing
    status = HiGHS.Highs_setDoubleOptionValue(highs.ptr, name, value)
    status == HiGHS.kHighsStatusOk || error("Could not set the HiGHS option $name to $value.")
    return nothing
end

function set_allocation_lp_option!(highs::AllocationLPHighs, name::String, value::String)::Nothing
    status = HiGHS.Highs_setStringOptionValue(highs.ptr, name, value)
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

"The blocks of rows (constraints)"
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

"""
The allocation LPs of all subnetworks, in the order of the allocation models, and which of the
subnetworks are secondary networks and which is the primary network, which is known when the
model is initialized.
"""
@kwdef struct AllocationLPs
    allocation_models::Vector{AllocationModel}
    lps::Vector{AllocationLP}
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
