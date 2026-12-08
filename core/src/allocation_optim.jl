"""
Formulate all flows for the given up- and downlink storages. The flow rates set by PidControl
and ContinuousControl do not follow these storages, but are given in `pid_flow_rates` and
`continuous_flow_rates`, with one value per node of these types.
"""
function formulate_fixed_control_flows!(
        du::RibasimStateCVector,
        storage_uplink::FlowCVector,
        storage_downlink::FlowCVector,
        pid_flow_rates::Vector{Float64},
        continuous_flow_rates::Vector{Float64},
        p::Parameters,
        t::Number,
    )::Nothing
    (; pid_control, continuous_control) = p.p_independent
    args = (storage_uplink, storage_downlink, p, t)

    du .= 0.0
    formulate_uncontrolled_flows!(du, args...)
    for (node_id, flow_rate) in zip(pid_control.controlled_node_id, pid_flow_rates)
        formulate_controlled_flow!(du, node_id, flow_rate, args...)
    end
    for (node_id, flow_rate) in zip(continuous_control.controlled_node_id, continuous_flow_rates)
        formulate_controlled_flow!(du, node_id, flow_rate, args...)
    end
    return nothing
end

"""
Linearize all flows around the Basin `storage`, and write the result to `linearization`:

- `q0`: the flows without the low storage factor, which in allocation is a decision variable
- `∂q_∂s_up`, `∂q_∂s_down`: the derivatives of the flows including the low storage factor with
  respect to the up- and downstream storage

The derivatives only hold for connector nodes, since only their flows depend on their own up-
and downstream storage alone. Flow rates set by PidControl and ContinuousControl are not
differentiated. They follow from the physical state `u` and rates `du`.
"""
function linearize_flows!(
        linearization::FlowLinearization,
        p::Parameters,
        storage::Vector{Float64},
        u::RibasimStateCVector{Float64},
        du::RibasimStateCVector{Float64},
        t::Float64,
    )::Nothing
    (; p_independent) = p
    (; continuous_control) = p_independent
    (;
        storage_uplink,
        storage_downlink,
        storage_uplink_dual,
        storage_downlink_dual,
        du_dual,
        pid_flow_rates,
        q0,
        ∂q_∂s_up,
        ∂q_∂s_down,
    ) = linearization

    # The physical layer continues at the intervention time, where it only renews the time
    # dependent cache at a new time. So the cache is read here but not renewed at `t`, otherwise
    # the physical layer would use the values of the time series at the end of the allocation
    # timestep, like the UserDemand return factor and the PidControl target.
    (; p_mutable) = p
    new_time_dependent_cache = p_mutable.new_time_dependent_cache
    p_mutable.new_time_dependent_cache = false
    try
        # PidControl reads the storages and errors of the physical layer
        for idx in eachindex(pid_flow_rates)
            pid_flow_rates[idx] = get_pid_value(
                du,
                p_independent.storage_uplink,
                p_independent.storage_downlink,
                u.pid_integral,
                p,
                t,
                idx,
            )
        end
        continuous_flow_rates = continuous_control.continuous_control_compound_variables

        set_uplink_downlink_storage!(storage_uplink, storage_downlink, storage, p_independent)

        # A connector flow only depends on its own up- and downlink storage. So a single
        # evaluation, with the first partial for all uplink storages and the second for all
        # downlink storages, gives all derivatives.
        storage_uplink_dual .= ForwardDiff.Dual{LinearizationTag}.(storage_uplink, 1.0, 0.0)
        storage_downlink_dual .= ForwardDiff.Dual{LinearizationTag}.(storage_downlink, 0.0, 1.0)

        @with_flags :ad_active :skip_low_storage_factor p formulate_fixed_control_flows!(
            q0, storage_uplink, storage_downlink, pid_flow_rates, continuous_flow_rates, p, t
        )
        @with_flags :ad_active p formulate_fixed_control_flows!(
            du_dual,
            storage_uplink_dual,
            storage_downlink_dual,
            pid_flow_rates,
            continuous_flow_rates,
            p,
            t,
        )
        ∂q_∂s_up .= ForwardDiff.partials.(du_dual, 1)
        ∂q_∂s_down .= ForwardDiff.partials.(du_dual, 2)
    finally
        p_mutable.new_time_dependent_cache = new_time_dependent_cache
    end
    return nothing
end

"Relative slack to relax the constraints on previous objectives with when a problem fails to solve"
const LEXICOGRAPHIC_SLACK = 1.0e-6

"Feasibility tolerance to solve with when a problem fails to solve"
const RETRY_FEASIBILITY_TOLERANCE = 1.0e-6

"""
Thrown when an allocation optimization fails and can be retried with a smaller timestep.
"""
struct AllocationFailure <: Exception
    subnetwork_id::Int32
    t::Float64
    status::String
end

"""
The supplied flow rate over the previous intervention interval, which is only known for the
first allocation timestep of an intervention interval.
"""
function supplied_flow_rate(volume::Float64, Δt_supplied::Union{Float64, Nothing})::Float64
    isnothing(Δt_supplied) && return NaN
    return iszero(Δt_supplied) ? 0.0 : volume / Δt_supplied
end

function get_supplied_volume(
        node::UserDemand,
        node_id::NodeID,
        cumulative_supplied_volume::AbstractDict,
    )::Float64
    return sum(
        cumulative_supplied_volume[link_meta.link] for link_meta in node.inflow_links[node_id.idx]
    )
end

function get_supplied_volume(
        node,
        node_id::NodeID,
        cumulative_supplied_volume::AbstractDict,
    )::Float64
    return cumulative_supplied_volume[node.inflow_link[node_id.idx].link]
end

function reset_cumulative!(allocation_model::AllocationModel)::Nothing
    (; cumulative_supplied_volume) = allocation_model

    for link in keys(cumulative_supplied_volume)
        cumulative_supplied_volume[link] = 0
    end

    return nothing
end

"""
The capacity of a Pump or Outlet that its level limits leave, in units of `scaling.flow`,
below which it is treated as closed. A level that rests at its limit leaves a capacity of
~1e-6 m³/s. Scaled, that is below the feasibility tolerance of the solver
(`ALLOCATION_LP_FEASIBILITY_TOLERANCE`), and next to a demand this makes the allocation problem infeasible.
"""
const MIN_SCALED_CAPACITY = 1.0e-6

"""
Flow capacity imposed on a link by one of the nodes it connects.
Flows set by a linearized flow-level relation get no bounds, since these would only
follow from the same linearization.
"""
function connector_flow_capacity_bounds(
        node_id::NodeID,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
        scaling_flow::Float64,
    )::Tuple{Float64, Float64}
    (; tabulated_rating_curve, pump, outlet) = p.p_independent

    if node_id.type ∈ (NodeType.Pump, NodeType.Outlet)
        node = (node_id.type == NodeType.Pump) ? pump : outlet
        # Without allocation control the flow follows from the linearized flow-level relation,
        # whose reduction factors can bring it below min_flow_rate
        if node.allocation_controlled[node_id.idx]
            min_flow_rate = node.min_flow_rate[node_id.idx]
            max_flow_rate = node.max_flow_rate[node_id.idx]
            # Take the tightest bounds over the allocation time step, since allocation
            # assigns a single flow rate for the whole step
            lower = max(0.0, min_flow_rate(t), min_flow_rate(t + Δt_allocation))
            upper = min(max_flow_rate(t), max_flow_rate(t + Δt_allocation))
            # The physical layer applies the level based reduction factors after clamping
            # to these bounds, so allocation cannot realize more than this. Like in the
            # linearized connector rows, LevelBoundary levels are read at the end of the
            # timestep, while Basin levels are those at its start.
            factor = level_reduction_factor(node, node_id, p, t + Δt_allocation)
            # Treat what is left of the capacity as closed when it is negligible
            if factor < 1 && factor * upper < MIN_SCALED_CAPACITY * scaling_flow
                return (0.0, 0.0)
            end
            return (factor * lower, factor * upper)
        end
    elseif node_id.type == NodeType.TabulatedRatingCurve &&
            tabulated_rating_curve.allocation_controlled[node_id.idx]
        # The upper bound is the tabulated_rating_curve_capacity_constraint
        return (0.0, Inf)
    elseif node_id.type == NodeType.UserDemand
        # The actual upper bound follows from the demands, see update_user_demand_flow_bounds!
        return (0.0, Inf)
    elseif node_id.is_routed
        # The flows into and out of a Junction that divides the flow are never negative,
        # so a UserDemand abstracting from it cannot get more than its inflow
        return (0.0, Inf)
    end

    return (-Inf, Inf)
end

"""
The largest level reduction factor of the allocation controlled Pump and Outlet nodes that flow
into this Basin, which is the fraction of their capacity they can use in this allocation timestep.
"""
function allocated_inflow_reduction_factor(
        basin_id::NodeID,
        p::Parameters,
        t::Float64,
    )::Float64
    (; basin, pump, outlet) = p.p_independent
    f_reduction = 0.0
    for other_id in basin.inflow_ids[basin_id.idx]
        if other_id.type == NodeType.Pump && pump.allocation_controlled[other_id.idx]
            f_reduction = max(f_reduction, level_reduction_factor(pump, other_id, p, t))
        elseif other_id.type == NodeType.Outlet && outlet.allocation_controlled[other_id.idx]
            f_reduction = max(f_reduction, level_reduction_factor(outlet, other_id, p, t))
        end
    end
    return f_reduction
end

"""
Solve the allocation problem of one allocation timestep from `t` to `t + Δt` for all
demands, starting from the state in the cache of `p`. `u` and `du` hold the physical state
and rates at the latest intervention.

`t_known` is the intervention time: the time up to which information is available to the
allocation. Hydrological conditions that are not foreseen (currently the FlowBoundary flow
rates) are read at `t_known` and held constant over the allocation timestep, while schedules
are read at `t` and `t + Δt`.

`Δt_supplied` is the length of the previous intervention interval for the first allocation
timestep of an intervention interval, and `nothing` otherwise.

If `can_retry`, a failed optimization throws an `AllocationFailure` before any
results are written.
"""
function update_allocation!(
        p::Parameters,
        t::Float64,
        Δt::Float64,
        u::CVector,
        du::CVector,
        t_known::Float64;
        Δt_supplied::Union{Float64, Nothing} = nothing,
        can_retry::Bool = false,
    )::Nothing
    (; p_independent) = p
    (; allocation) = p_independent
    (; config) = allocation

    # Don't run the allocation algorithm if allocation is not active
    !is_active(allocation) && return nothing

    update_scaling!(p, t, Δt, t_known)

    # The flows do not depend on the subnetwork, so they are linearized once for all of them.
    # LevelBoundary levels are read with foresight at the end of the allocation timestep.
    linearization = allocation.flow_linearization[]
    storage = p.current_basin_properties.current_storage
    linearize_flows!(linearization, p, storage, u, du, t + Δt)

    allocation_lps = allocation.lps[]
    status, subnetwork_id, stage_idx =
        optimize_allocation_lps!(allocation_lps, p, t, Δt, linearization, t_known)
    allocation_lp_is_optimal(status) || allocation_lp_failure(
        allocation_lps, subnetwork_id, stage_idx, status, config, t; can_retry
    )
    read_allocation_lp_results!(allocation_lps, p, t, Δt, Δt_supplied)
    return nothing
end
