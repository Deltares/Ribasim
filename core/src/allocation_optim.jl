"""
Transfer data about physical processes from the simulation to the optimization.
`linearization` holds the linearized flows at the end of the allocation timestep, see
`linearize_flows!`.
"""
function set_simulation_data!(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt_allocation,
        linearization::FlowLinearization,
        t_known::Float64,
    )::Nothing
    (;
        basin,
        flow_boundary,
        user_demand,
        junction,
        tabulated_rating_curve,
    ) = p.p_independent

    # FlowBoundary flows are known at the intervention time, but LevelBoundary levels are
    # read with foresight at the end of the allocation timestep.
    t_level = t + Δt_allocation
    errors = false

    errors |= set_simulation_data!(allocation_model, basin, p, Δt_allocation)
    set_simulation_data!(allocation_model, flow_boundary, p, t_known)
    set_linearized_connector_constraints!(allocation_model, p.p_independent, linearization)
    set_simulation_data!(allocation_model, tabulated_rating_curve, p, t_level)
    set_simulation_data!(allocation_model, user_demand, junction, t)
    set_flow_change_rhs!(allocation_model, p.p_independent)

    if errors
        error(
            "Errors encountered when transferring data from physical layer to allocation layer at t = $t.",
        )
    end
    return nothing
end

function set_simulation_data!(
        allocation_model::AllocationModel,
        basin::Basin,
        p::Parameters,
        Δt_allocation::Float64,
    )::Bool
    (;
        problem,
        node_ids_in_subnetwork,
        explicit_positive_forcing_volume,
        implicit_negative_forcing_volume,
        scaling,
    ) = allocation_model
    (; basin_ids_subnetwork) = node_ids_in_subnetwork
    (; storage_to_level, vertical_flux) = basin

    storage_change = problem[:basin_storage_change]
    volume_conservation = problem[:volume_conservation]
    low_storage_factor = problem[:low_storage_factor]
    (; current_storage) = p.current_basin_properties

    errors = false
    flow = problem[:flow]
    flow_storage_ratio = scaling.flow / scaling.storage

    # Set Basin starting storages and levels
    for basin_id in basin_ids_subnetwork
        idx = basin_id.idx
        storage_now = current_storage[idx]
        storage_max = storage_to_level[idx].t[end]

        # No upper bound: Basin profiles extrapolate above their top
        JuMP.set_lower_bound(storage_change[basin_id], -storage_now / scaling.storage)

        A = get_area_from_storage(basin, idx, storage_now)

        explicit_positive_forcing_volume[basin_id] =
            (
            vertical_flux.precipitation[idx] +
                vertical_flux.drainage[idx] +
                vertical_flux.surface_runoff[idx]
        ) * Δt_allocation

        implicit_negative_forcing_volume[basin_id] =
            (
            A * vertical_flux.potential_evaporation[idx] +
                vertical_flux.infiltration[idx]
        ) * Δt_allocation

        volume_conservation_constraint = volume_conservation[basin_id]

        # Update flow variable coefficients with current Δt_allocation.
        # The constraint was initialized without Δt; here we set the full coefficient
        # Δt * scaling.flow / scaling.storage for each flow term.
        Δt_flow_storage_ratio = Δt_allocation * flow_storage_ratio
        for other_id in basin.inflow_ids[basin_id.idx]
            JuMP.set_normalized_coefficient(
                volume_conservation_constraint,
                flow[(other_id, basin_id)],
                -Δt_flow_storage_ratio,
            )
        end
        for other_id in basin.outflow_ids[basin_id.idx]
            JuMP.set_normalized_coefficient(
                volume_conservation_constraint,
                flow[(basin_id, other_id)],
                Δt_flow_storage_ratio,
            )
        end

        ### This is a semi-implicit (linearized) discretization, not a fully implicit Euler step:
        # the positive forcing is independent of the state so it is calculated explicitly and ends up in the rhs of Ax = b
        JuMP.set_normalized_rhs(
            volume_conservation_constraint,
            explicit_positive_forcing_volume[basin_id] / scaling.storage,
        )
        # The negative forcing depends on the state through the low_storage_factor variable, which makes it
        # a decision variable ending up in the coefficient matrix A rather than an exactly-resolved implicit term
        JuMP.set_normalized_coefficient(
            volume_conservation_constraint,
            low_storage_factor[basin_id],
            implicit_negative_forcing_volume[basin_id] / scaling.storage,
        )
    end
    return errors
end

function set_simulation_data!(
        allocation_model::AllocationModel,
        ::FlowBoundary,
        p::Parameters,
        t::Float64
    )::Nothing
    (; problem, scaling) = allocation_model
    (; p_independent) = p
    (; flow_boundary) = p_independent
    (; node_ids_in_subnetwork) = allocation_model
    (; flow_boundary_ids_subnetwork) = node_ids_in_subnetwork
    flow = problem[:flow]

    for node_id in flow_boundary_ids_subnetwork
        flow_rate = boundary_flow_rate(flow_boundary, node_id.idx, t) / scaling.flow
        link = flow_boundary.outflow_link[node_id.idx].link
        JuMP.fix(
            flow[link],
            flow_rate;
            force = true,
        )
    end

    return nothing
end

function set_storage_derivative!(
        allocation_model::AllocationModel,
        constraint::JuMP.ConstraintRef,
        node_id::NodeID,
        ∂q_∂s::Float64
    )::Nothing
    (; problem, scaling) = allocation_model

    storage_change = problem[:basin_storage_change][node_id]
    JuMP.set_normalized_coefficient(
        constraint,
        storage_change,
        -∂q_∂s * scaling.storage / scaling.flow
    )
    return nothing
end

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

"""
Set the linearized flow constraints of the connector nodes which are not controlled by
allocation.
"""
function set_linearized_connector_constraints!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
        linearization::FlowLinearization,
    )::Nothing
    (; problem) = allocation_model
    constraints = (
        problem[:linear_resistance_constraint],
        problem[:manning_resistance_constraint],
        problem[:tabulated_rating_curve_constraint],
        problem[:pump_constraint],
        problem[:outlet_constraint],
    )
    (; inflow_id, downlink_level_id, flow_ranges) = p_independent
    (; q0, ∂q_∂s_up, ∂q_∂s_down) = linearization

    for constraint in constraints, node_id in only(constraint.axes)
        flow_idx = flow_ranges.horizontal[node_type_map[node_id.type]][node_id.idx]
        set_linearized_connector_constraint!(
            allocation_model,
            constraint[node_id],
            inflow_id[flow_idx],
            downlink_level_id[flow_idx],
            q0.flow[flow_idx],
            ∂q_∂s_up.flow[flow_idx],
            ∂q_∂s_down.flow[flow_idx],
        )
    end
    return nothing
end

"""
Set the linearized flow constraint of one connector node:

    Q = q0 * low_storage_factor + ∂q_∂s_a * ΔS_a + ∂q_∂s_b * ΔS_b

This is a semi-implicit (linearized) scheme, not a fully implicit Euler step: the derivatives
are frozen at the start of the allocation time step, while the storage changes being solved
for are those predicted at its end.
"""
function set_linearized_connector_constraint!(
        allocation_model::AllocationModel,
        constraint::JuMP.ConstraintRef,
        inflow_id::NodeID,
        downstream_id::NodeID,
        q0::Float64,
        ∂q_∂s_a::Float64,
        ∂q_∂s_b::Float64,
    )::Nothing
    (; problem, scaling) = allocation_model

    # The basin whose low_storage_factor governs this flow, matching the
    # upstream/downstream selection in low_storage_factor_resistance_node.
    relevant_id = q0 > 0 ? inflow_id : downstream_id
    lsf = get_low_storage_factor(problem, relevant_id)

    # Reset both candidate coefficients every call: flow direction (and hence
    # which basin's low_storage_factor applies) can flip between allocation steps.
    for basin_id in (inflow_id, downstream_id)
        basin_id.is_basin || continue
        JuMP.set_normalized_coefficient(
            constraint,
            get_low_storage_factor(problem, basin_id),
            0.0,
        )
    end

    if lsf isa JuMP.VariableRef
        JuMP.set_normalized_coefficient(constraint, lsf, -q0 / scaling.flow)
        JuMP.set_normalized_rhs(constraint, 0.0)
    else
        JuMP.set_normalized_rhs(constraint, q0 / scaling.flow)
    end

    # Only linearize if the level comes from a Basin
    inflow_id.is_basin &&
        set_storage_derivative!(allocation_model, constraint, inflow_id, ∂q_∂s_a)
    downstream_id.is_basin &&
        set_storage_derivative!(allocation_model, constraint, downstream_id, ∂q_∂s_b)
    return nothing
end

"""
Bound the flow of allocation controlled TabulatedRatingCurves by their linearized capacity.
"""
function set_simulation_data!(
        allocation_model::AllocationModel,
        tabulated_rating_curve::TabulatedRatingCurve,
        p::Parameters,
        t_level::Float64,
    )::Nothing
    (; problem) = allocation_model
    (; current_area) = p.current_basin_properties

    # Allocation controlled: Q(h_a) linearized around the current upstream level, scaled by
    # the level reduction factors, which are held constant over the allocation timestep.
    # The factor is not linearized: its derivative is zero outside the level difference
    # threshold band, and inside it a linearized capacity could become negative, which makes
    # the problem infeasible since the flow must be at least 0.
    # The low storage factor is left out, since it is in [0, 1] and the physical layer applies it.
    (; scaling) = allocation_model
    (; interpolations, current_interpolation_index) = tabulated_rating_curve
    capacity_constraint = problem[:tabulated_rating_curve_capacity_constraint]
    for node_id in only(capacity_constraint.axes)
        inflow_id = tabulated_rating_curve.inflow_link[node_id.idx].link[1]
        h_a = get_level(NaN, p, inflow_id, t_level)
        qh = interpolations[current_interpolation_index[node_id.idx](t_level)]
        constraint = capacity_constraint[node_id]
        factor = level_reduction_factor(tabulated_rating_curve, node_id, p, t_level)
        capacity = factor * qh(h_a)
        # Treat what is left of the capacity as closed when it is negligible, see MIN_SCALED_CAPACITY
        closed = (factor < 1) && (capacity < MIN_SCALED_CAPACITY * scaling.flow)
        JuMP.set_normalized_rhs(constraint, closed ? 0.0 : capacity / scaling.flow)
        if inflow_id.type == NodeType.Basin
            set_storage_derivative!(
                allocation_model,
                constraint,
                inflow_id,
                closed ? 0.0 : factor * forward_diff(qh, h_a) / current_area[inflow_id.idx]
            )
        end
    end

    return nothing
end

function set_simulation_data!(
        allocation_model::AllocationModel,
        user_demand::UserDemand,
        junction::Junction,
        t::Float64,
    )::Nothing
    (; problem) = allocation_model
    constraints = problem[:user_demand_return_flow]
    constraints_junction = problem[:user_demand_return_flow_junction]
    flow = problem[:flow]

    # Set the return factor, a rate, at the start of the time step.
    # The return-flow constraint is: return_flow  = return_factor * Σ inflow
    for node_id in only(constraints.axes)
        constraint = constraints[node_id]
        return_factor = user_demand.return_factor[node_id.idx](t)
        for inflow_link_metadata in user_demand.inflow_links[node_id.idx]
            inflow = flow[inflow_link_metadata.link]
            JuMP.set_normalized_coefficient(constraint, inflow, -return_factor)
        end
    end

    # The return flow into a Junction node is the total return flow
    for link in only(constraints_junction.axes)
        constraint = constraints_junction[link]
        node_id = link[1]
        return_factor = user_demand.return_factor[node_id.idx](t)
        for inflow_link_metadata in user_demand.inflow_links[node_id.idx]
            inflow = flow[inflow_link_metadata.link]
            JuMP.set_normalized_coefficient(constraint, inflow, -return_factor)
        end
    end
    return nothing
end

"""
Set the flows of the previous allocation timestep in the flow change constraints
`flow_change ≥ ±(flow - previous_flow)`. The previous flow is the flow rate last set by
allocation, or at the start of the simulation the one from the input.
"""
function set_flow_change_rhs!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; problem, scaling, allocation_controlled_flows) = allocation_model
    (; pump, outlet, tabulated_rating_curve) = p_independent
    isempty(allocation_controlled_flows) && return nothing
    constraints = problem[:flow_change_constraint]

    for node_id in keys(allocation_controlled_flows)
        node = if node_id.type == NodeType.Pump
            pump
        elseif node_id.type == NodeType.Outlet
            outlet
        else
            tabulated_rating_curve
        end
        previous_flow = node.flow_rate[node_id.idx] / scaling.flow
        for sign in (-1, 1)
            # flow_change - sign * flow - slack == -sign * previous_flow
            JuMP.set_normalized_rhs(constraints[node_id, sign], -sign * previous_flow)
        end
    end
    return nothing
end

function preprocess_demand_collection!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; problem, subnetwork_id) = allocation_model
    @assert !is_primary_network(subnetwork_id)
    flow = problem[:flow]

    # The capacity bounds of the primary network connections were set from the current
    # allocation data, so demands are collected up to the physical capacity. The primary
    # network allocation will subsequently restrict these links to its result.
    for link in p_independent.allocation.primary_network_connections[subnetwork_id]
        flow_variable = flow[link]
        lower_bound =
            JuMP.has_lower_bound(flow_variable) ? JuMP.lower_bound(flow_variable) : 0.0
        JuMP.set_lower_bound(flow_variable, max(0.0, lower_bound))
    end

    return nothing
end

function allocate_flows_to_subnetwork(
        allocation_models::Vector{AllocationModel},
        primary_network_connections,
    )::Nothing
    primary_network = get_primary_network(allocation_models)
    primary_problem = primary_network.problem

    for secondary_network in get_secondary_networks(allocation_models)
        for link in primary_network_connections[secondary_network.subnetwork_id]
            allocated_flow_value =
                JuMP.value(primary_problem[:flow][link]) * primary_network.scaling.flow /
                secondary_network.scaling.flow

            JuMP.set_upper_bound(
                secondary_network.problem[:flow][link],
                allocated_flow_value
            )
            JuMP.set_lower_bound(
                secondary_network.problem[:flow][link],
                allocated_flow_value,
            )
        end
    end
    return
end

function reset_demand_coefficients(allocation_model::AllocationModel)::Nothing
    (; problem, objectives) = allocation_model

    average_flow_unit_error = problem[:average_flow_unit_error]
    average_flow_unit_error_constraint = problem[:average_flow_unit_error_constraint]

    average_storage_unit_error = problem[:average_storage_unit_error]
    average_storage_unit_error_constraint = problem[:average_storage_unit_error_constraint]
    for objective in objectives
        (; type, demand_priority) = objective

        if type == AllocationObjectiveType.demand_flow
            # Reset cumulative demand coefficients
            JuMP.set_normalized_coefficient(
                average_flow_unit_error_constraint[demand_priority],
                average_flow_unit_error[demand_priority],
                0,
            )
        elseif type == AllocationObjectiveType.demand_storage
            # Reset the number of participating LevelDemand basins.
            for side in (:lower, :upper)
                JuMP.set_normalized_coefficient(
                    average_storage_unit_error_constraint[demand_priority, side],
                    average_storage_unit_error[demand_priority, side],
                    0,
                )
            end
        end
    end
    return
end

"""
Normalize each flow-demand priority's first objective and average-error constraint.

Dividing by the total scaled demand preserves the lexicographic optimum while
keeping coefficients near one when the subnetwork flow scale is much larger
than its demands.
"""
function normalize_flow_demand_objectives!(allocation_model::AllocationModel)::Nothing
    (; problem, objectives) = allocation_model
    average_flow_unit_error = problem[:average_flow_unit_error]
    average_flow_unit_error_constraint = problem[:average_flow_unit_error_constraint]

    for objective in objectives
        (; type, demand_priority, expressions) = objective
        type == AllocationObjectiveType.demand_flow || continue

        expression_first = expressions[1]
        constraint = average_flow_unit_error_constraint[demand_priority]
        total_demand = JuMP.normalized_coefficient(
            constraint,
            average_flow_unit_error[demand_priority],
        )
        if iszero(total_demand)
            # Keep the constraint valid when this priority has no current demand.
            # Its first and fairness objectives have no terms and are skipped.
            JuMP.set_normalized_coefficient(
                constraint,
                average_flow_unit_error[demand_priority],
                1.0,
            )
            continue
        end

        for (error_term, demand) in expression_first.terms
            weight = demand / total_demand
            expression_first.terms[error_term] = weight
            JuMP.set_normalized_coefficient(constraint, error_term, -weight)
        end
        JuMP.set_normalized_coefficient(
            constraint,
            average_flow_unit_error[demand_priority],
            1.0,
        )
    end
    return nothing
end

function set_demands!(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt_allocation,
    )::Nothing
    (; problem, node_ids_in_subnetwork) = allocation_model
    (; user_demand, flow_demand, level_demand) = p.p_independent

    # Set demands for all priorities
    set_demands!(
        allocation_model,
        user_demand,
        node_ids_in_subnetwork.user_demand_ids_subnetwork,
        problem[:user_demand_allocated],
        problem[:user_demand_error],
        problem[:user_demand_relative_error_constraint],
        p,
        t,
    )
    set_demands!(
        allocation_model,
        flow_demand,
        node_ids_in_subnetwork.flow_demand_ids_subnetwork,
        problem[:flow_demand_allocated],
        problem[:flow_demand_error],
        problem[:flow_demand_relative_error_constraint],
        p,
        t,
    )
    set_demands!(allocation_model, level_demand, p, t, Δt_allocation)

    return nothing
end

function set_secondary_network_demands!(
        primary_model::AllocationModel,
        secondary_model::AllocationModel,
        demand_priorities_all::Vector{Int32},
    )::Nothing
    (; problem, objectives) = primary_model
    node_allocated = problem[:secondary_network_allocated]
    node_error = problem[:secondary_network_error]
    node_relative_error_constraint = problem[:secondary_network_relative_error_constraint]

    # Retrieve variable and constraint collections from the JuMP problem
    average_flow_unit_error = problem[:average_flow_unit_error]
    average_flow_unit_error_constraint = problem[:average_flow_unit_error_constraint]
    for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
        if !secondary_model.has_demand_priority[demand_priority_idx]
            continue
        end
        # Objective metadata corresponding to this demand priority
        objective = get_objective_data_of_demand_priority(objectives, demand_priority)
        expression_first = objective.expressions[1]
        expression_second = objective.expressions[2]

        for link in keys(secondary_model.secondary_network_demand)
            d =
                secondary_model.secondary_network_demand[link][demand_priority_idx] *
                secondary_model.scaling.flow / primary_model.scaling.flow

            # Demand is upper bound of what can be allocated
            JuMP.set_upper_bound(node_allocated[link, demand_priority], d)

            # Set demand in constraint for error term in first objective
            c = node_relative_error_constraint[link, demand_priority]
            error_term_first = node_error[link, demand_priority, :first]
            JuMP.set_normalized_coefficient(c, error_term_first, d)
            JuMP.set_normalized_rhs(c, d)

            # Set demand in first objective expression
            expression_first.terms[error_term_first] = d

            # A zero demand must not introduce a fairness-only objective.
            error_term_second = node_error[link, demand_priority, :second]
            expression_second.terms[error_term_second] = iszero(d) ? 0.0 : 1.0

            # Set demand in definition of average relative flow unit error
            JuMP.set_normalized_coefficient(
                average_flow_unit_error_constraint[demand_priority],
                error_term_first,
                -d,
            )
            add_to_coefficient!(
                average_flow_unit_error_constraint[demand_priority],
                average_flow_unit_error[demand_priority],
                d,
            )
        end
    end
    return
end

function set_demands!(
        allocation_model::AllocationModel,
        node::Union{UserDemand, FlowDemand},
        demand_node_ids_subnetwork::Vector{NodeID},
        node_allocated::JuMP.Containers.SparseAxisArray,
        node_error::JuMP.Containers.SparseAxisArray,
        node_relative_error_constraint::JuMP.Containers.SparseAxisArray,
        p::Parameters,
        t::Float64,
    )::Nothing
    (; demand_priorities_all) = p.p_independent.allocation
    (; has_demand_priority, demand, demand_interpolation) = node
    (; problem, objectives, scaling) = allocation_model
    is_flow_demand = (node isa FlowDemand)

    # Update optimization problem with current demands from physical layer
    # Mathematical formulation of error constraint:
    #   d * E ≥ d - F_allocated
    # where:
    #   d = demand at current priority
    #   E = error variable (relative error, forced to be ≥ (d - F)/d)
    #   F_allocated = allocated flow for this priority
    #
    # Multiplication by d makes this effectively minimize absolute error

    # Retrieve variable and constraint collections from the JuMP problem
    average_flow_unit_error = problem[:average_flow_unit_error]
    average_flow_unit_error_constraint = problem[:average_flow_unit_error_constraint]

    for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
        any(
            has_demand_priority[node_id.idx, demand_priority_idx] for
                node_id in demand_node_ids_subnetwork
        ) || continue

        # Objective metadata corresponding to this demand priority
        objective =
            get_objective_data_of_demand_priority(objectives, demand_priority)
        (objective.type != AllocationObjectiveType.demand_flow) && continue
        expression_first = objective.expressions[1]
        expression_second = objective.expressions[2]

        for node_id in demand_node_ids_subnetwork
            !has_demand_priority[node_id.idx, demand_priority_idx] && continue

            # Update transient demands
            if is_flow_demand || node.demand_from_timeseries[node_id.idx]
                # Use the demand value at the beginning of the allocation time step
                demand[node_id.idx, demand_priority_idx] =
                    demand_interpolation[node_id.idx][demand_priority_idx](t)
            end

            # Get the node_id of the node that has the demand
            node_id_with_demand =
                is_flow_demand ? node.inflow_link[node_id.idx].link[2] : node_id

            d = demand[node_id.idx, demand_priority_idx] / scaling.flow

            # Demand is upper bound of what is allocated
            JuMP.set_upper_bound(node_allocated[node_id_with_demand, demand_priority], d)

            # Set demand in constraint for error term in first objective
            c = node_relative_error_constraint[node_id_with_demand, demand_priority]
            error_term_first = node_error[node_id_with_demand, demand_priority, :first]
            JuMP.set_normalized_coefficient(c, error_term_first, d)
            JuMP.set_normalized_rhs(c, d)

            # Set demand in first objective expression
            expression_first.terms[error_term_first] = d

            # A zero demand must not introduce a fairness-only objective.
            error_term_second = node_error[node_id_with_demand, demand_priority, :second]
            expression_second.terms[error_term_second] = iszero(d) ? 0.0 : 1.0

            # Set demand in definition of average relative flow unit error
            JuMP.set_normalized_coefficient(
                average_flow_unit_error_constraint[demand_priority],
                error_term_first,
                -d,
            )
            add_to_coefficient!(
                average_flow_unit_error_constraint[demand_priority],
                average_flow_unit_error[demand_priority],
                d,
            )
        end
    end

    return nothing
end

"""
Set the right hand side of a storage error constraint. Without a level on this side it is
-Inf, so the error is not restricted from below. An equality needs a finite right hand side,
so then the slack variable is freed instead.
"""
function set_storage_error_rhs!(
        constraint::JuMP.ConstraintRef,
        slack::JuMP.VariableRef,
        rhs::Float64,
    )::Nothing
    if rhs == -Inf
        JuMP.has_lower_bound(slack) && JuMP.delete_lower_bound(slack)
        JuMP.set_normalized_rhs(constraint, 0.0)
    else
        JuMP.set_lower_bound(slack, 0.0)
        JuMP.set_normalized_rhs(constraint, rhs)
    end
    return nothing
end

function set_demands!(
        allocation_model::AllocationModel,
        level_demand::LevelDemand,
        p::Parameters,
        t::Float64,
        Δt_allocation,
    )::Nothing
    (; p_independent, current_basin_properties) = p
    (; current_level, current_area, current_storage) = current_basin_properties
    (; basin, allocation) = p_independent
    (; demand_priorities_all) = allocation
    (; has_demand_priority, min_level, max_level, storage_demand) = level_demand
    (
        ;
        problem,
        node_ids_in_subnetwork,
        scaling,
        level_demand_area_sum,
        level_demand_count,
        level_demand_area_scale,
    ) = allocation_model
    (; basin_ids_subnetwork_with_level_demand) = node_ids_in_subnetwork

    level_demand_error = problem[:level_demand_error]
    storage_constraint_lower = problem[:storage_constraint_lower]
    storage_constraint_upper = problem[:storage_constraint_upper]
    storage_slack_lower = problem[:storage_slack_lower]
    storage_slack_upper = problem[:storage_slack_upper]

    # Update optimization problem with current level demands
    # Mathematical formulation:
    #   Lower bound: E_lower ≥ s(h_min) - (s(h_init) + ΔS)
    #   Upper bound: E_upper ≥ (s(h_init) + ΔS) - s(h_max)
    # where:
    #   s(h) = basin storage at level h
    #   h_init = current basin level
    #   ΔS = storage change variable
    #   E_lower, E_upper = absolute storage error variables
    average_storage_unit_error = problem[:average_storage_unit_error]
    average_storage_unit_error_constraint = problem[:average_storage_unit_error_constraint]
    level_demand_fairness_error_constraint =
        problem[:level_demand_fairness_error_constraint]

    # Normalize level errors with the mean current area of the basins participating
    # in each priority. This preserves the fairness objective while keeping its
    # coefficients near one for large basins.
    empty!(level_demand_area_sum)
    empty!(level_demand_count)
    empty!(level_demand_area_scale)
    for basin_id in basin_ids_subnetwork_with_level_demand
        level_demand_id = basin.level_demand_id[basin_id.idx]
        A = current_area[basin_id.idx]
        for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
            !has_demand_priority[level_demand_id.idx, demand_priority_idx] && continue
            isfinite(A) && A > 0 || error(
                "LevelDemand Basin $basin_id has invalid area $A for demand priority $demand_priority.",
            )
            level_demand_area_sum[demand_priority] =
                get(level_demand_area_sum, demand_priority, 0.0) + A
            level_demand_count[demand_priority] =
                get(level_demand_count, demand_priority, 0) + 1
        end
    end
    for (demand_priority, count) in level_demand_count
        level_demand_area_scale[demand_priority] =
            level_demand_area_sum[demand_priority] / count
        for side in (:lower, :upper)
            JuMP.set_normalized_coefficient(
                average_storage_unit_error_constraint[demand_priority, side],
                average_storage_unit_error[demand_priority, side],
                count,
            )
        end
    end

    for basin_id in basin_ids_subnetwork_with_level_demand
        level_demand_id = basin.level_demand_id[basin_id.idx]

        level_now = current_level[basin_id.idx]
        level_min_prev_priority = basin_bottom(basin, basin_id)
        level_max_prev_priority = Inf
        A = current_area[basin_id.idx]
        storage_now = current_storage[basin_id.idx]

        for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
            !has_demand_priority[level_demand_id.idx, demand_priority_idx] && continue

            # Use the min and max level at the end of the allocation time step
            level_min =
                min_level[level_demand_id.idx][demand_priority_idx](t + Δt_allocation)
            level_max =
                max_level[level_demand_id.idx][demand_priority_idx](t + Δt_allocation)

            target_storage_min = get_storage_from_level(basin, basin_id.idx, level_min)
            target_storage_max = get_storage_from_level(basin, basin_id.idx, level_max)

            d_in =
                get_storage_from_level(basin, basin_id.idx, level_min) -
                get_storage_from_level(
                basin,
                basin_id.idx,
                clamp(level_now, level_min_prev_priority, level_min),
            )
            d_in = isnan(d_in) ? 0.0 : d_in

            d_out =
                get_storage_from_level(
                basin,
                basin_id.idx,
                clamp(level_now, level_max, level_max_prev_priority),
            ) - get_storage_from_level(basin, basin_id.idx, level_max)
            d_out = isnan(d_out) ? 0.0 : d_out

            # Set current and starting storage in error constraints
            set_storage_error_rhs!(
                storage_constraint_lower[basin_id, demand_priority],
                storage_slack_lower[basin_id, demand_priority],
                (target_storage_min - storage_now) / scaling.storage,
            )
            set_storage_error_rhs!(
                storage_constraint_upper[basin_id, demand_priority],
                storage_slack_upper[basin_id, demand_priority],
                (storage_now - target_storage_max) / scaling.storage,
            )

            # Convert storage error to normalized level error for fairness.
            # The common priority-specific area scale preserves the objective order.
            A_scale = level_demand_area_scale[demand_priority]
            for side in (:lower, :upper)
                JuMP.set_normalized_coefficient(
                    level_demand_fairness_error_constraint[basin_id, demand_priority, side],
                    level_demand_error[basin_id, demand_priority, side, :first],
                    -A_scale / A,
                )
            end

            storage_demand[basin_id][demand_priority_idx] = d_in - d_out

            level_min_prev_priority = level_min
            level_max_prev_priority = level_max
        end
    end
    return nothing
end

"Relative slack to relax the constraints on previous objectives with when a problem fails to solve"
const LEXICOGRAPHIC_SLACK = 1.0e-6

"Feasibility tolerance to solve with when a problem fails to solve"
const RETRY_FEASIBILITY_TOLERANCE = 1.0e-6

"""
Select the variables to fix at a bound, so that the next objectives can't make the objective
that was just optimized worse. With the reduced costs d of the optimal solution x*, the
objective of a feasible x which satisfies the equality constraints exactly, like x*, is larger
than the optimal value by d'(x - x*). None of the terms is negative, so x is optimal if and
only if every variable with a nonzero reduced cost is at the same bound as in x*.
Inequalities are equalities with a slack variable, so this includes keeping the inequalities
with a nonzero dual active. The constraints only hold up to the feasibility tolerance, so with
large duals the objective can still become somewhat worse.

A reduced cost within the dual feasibility tolerance counts as zero. A variable with a small
reduced cost and a small range between its bounds can change the objective by less than the
tolerance, so fixing it would let the next objectives make no use of it for a gain below the
accuracy of the solver. Therefore the variables that can change the objective least, by
|d_j| (u_j - l_j), are not fixed, as long as together they can make it worse by at most the
tolerance relative to the objective value.

The reduced costs and values are read from HiGHS at once, since reading them per variable
through JuMP takes about half as long as solving the problem of a small subnetwork. The
selected variables are fixed by `fix_variables!`.
"""
function select_variables_to_fix!(model::AllocationModel)::Nothing
    (; problem, variables_to_fix) = model
    empty!(variables_to_fix)

    # The tolerance of the solve that found the reduced costs, which a retry loosens
    tolerance = JuMP.get_attribute(problem, "dual_feasibility_tolerance")::Float64

    # The objective is minimized, so the column duals are the reduced costs
    highs = JuMP.unsafe_backend(problem)
    n_column = HiGHS.Highs_getNumCol(highs)
    n_row = HiGHS.Highs_getNumRow(highs)
    column_values = Vector{Float64}(undef, n_column)
    reduced_costs = Vector{Float64}(undef, n_column)
    status = HiGHS.Highs_getSolution(
        highs, column_values, reduced_costs, Vector{Float64}(undef, n_row), Vector{Float64}(undef, n_row)
    )
    @assert status == HiGHS.kHighsStatusOk

    # How much each selected variable can change the objective between its bounds
    objective_changes = Float64[]

    for variable in JuMP.all_variables(problem)
        column = HiGHS.column(highs, JuMP.optimizer_index(variable)) + 1
        reduced_cost = reduced_costs[column]
        abs(reduced_cost) > tolerance || continue
        JuMP.is_fixed(variable) && continue
        lower, upper = variable_bounds(variable)
        # Equal bounds fix the variable already
        lower < upper || continue
        bound = reduced_cost > 0 ? lower : upper
        value = column_values[column]
        # Only fix a variable where it is, so that x* stays feasible for the next objective
        if isfinite(bound) && abs(value - bound) ≤ tolerance * max(1.0, abs(bound))
            push!(variables_to_fix, (variable, bound))
            push!(objective_changes, abs(reduced_cost) * (upper - lower))
        else
            @debug "Not fixing a variable away from the bound of its reduced cost" variable reduced_cost value bound
        end
    end

    # Leave the variables which change the objective least free, within the tolerance
    order = sortperm(objective_changes)
    budget = tolerance * max(1.0, abs(JuMP.objective_value(problem)))
    n_free = 0
    for i in order
        budget -= objective_changes[i]
        budget < 0 && break
        n_free += 1
    end
    deleteat!(variables_to_fix, sort!(order[1:n_free]))
    return nothing
end

"""
Fix the variables selected by `select_variables_to_fix!`, which is called right before, when
the latest solve was of a retained objective. So nothing is selected for the last objective,
and the results of the latest solve can still be read when selecting, since JuMP doesn't give
the results of a problem that was changed after it was solved.
"""
function fix_variables!(model::AllocationModel)::Nothing
    (; variables_to_fix, bounds_before_fixing) = model
    for (variable, bound) in variables_to_fix
        bounds_before_fixing[variable] = variable_bounds(variable)
        JuMP.set_lower_bound(variable, bound)
        JuMP.set_upper_bound(variable, bound)
    end
    empty!(variables_to_fix)
    return nothing
end

"""
Constrain each retained objective which isn't constrained yet to the value it has in the
latest solution. This is the fallback for when the problem can't be solved with the variables
fixed. Using the latest solution keeps that one feasible, up to the feasibility tolerance.
"""
function constrain_objectives!(model::AllocationModel)::Nothing
    (; problem, retained_objectives, objective_constraints) = model
    for i in (length(objective_constraints) + 1):length(retained_objectives)
        expression, value = retained_objectives[i]
        push!(objective_constraints, JuMP.@constraint(problem, expression ≤ value))
    end
    return nothing
end

function relax_objective_constraints!(model::AllocationModel)::Nothing
    for constraint in model.objective_constraints
        bound = JuMP.normalized_rhs(constraint)
        JuMP.set_normalized_rhs(constraint, bound + LEXICOGRAPHIC_SLACK * max(1.0, abs(bound)))
    end
    return nothing
end

"""
Optimize the objectives in order, each within the optimal solutions of the previous ones, which
is done by fixing variables, see `select_variables_to_fix!`. If a problem can't be solved like
that, the variables are released and the previous objectives are constrained to their values
instead, for this and all next objectives. The fixed variables and constraints stay until
`release_objectives!`.
"""
function optimize_multi_objective!(
        model::AllocationModel,
        config::Config,
        t::Number,
        primary_network_connections = [];
        can_retry::Bool = false,
    )::Nothing
    (; problem, objectives, bounds_before_fixing, retained_objectives, objective_constraints) =
        model

    optimized = false
    # Whether the latest solve was of a retained objective, to hand over to the next one
    hand_over = false

    for objective in objectives
        (; expressions, type, demand_priority_idx) = objective

        for (expression_idx, expression) in enumerate(expressions)
            iszero(expression) && continue
            # Changes to the problem are only made here, since JuMP doesn't give the results of
            # a problem that was changed after it was solved
            if isempty(objective_constraints)
                hand_over && select_variables_to_fix!(model)
                fix_variables!(model)
            else
                constrain_objectives!(model)
            end
            hand_over = false
            JuMP.@objective(problem, Min, expression)
            optimize_cold!(problem)
            optimized = true
            if JuMP.termination_status(problem) != JuMP.OPTIMAL && !isempty(bounds_before_fixing)
                termination_status = JuMP.termination_status(problem)
                @info "Allocation failed with the previous objectives handed over by fixing variables, constraining them instead." objective subnetwork_id = model.subnetwork_id t termination_status
                release_fixed_variables!(model)
                constrain_objectives!(model)
                optimize_cold!(problem)
            end
            if JuMP.termination_status(problem) != JuMP.OPTIMAL && !isempty(objective_constraints)
                # The constraints on the previous objectives hold at their optimum only up to
                # the solver tolerance, which can make this problem infeasible, so relax them
                relax_objective_constraints!(model)
                optimize_cold!(problem)
            end
            if JuMP.termination_status(problem) == JuMP.INFEASIBLE
                # Presolve can report a feasible problem as infeasible, when a row has a
                # coefficient that is small compared to the feasibility tolerance, like the
                # linearized flow of a rating curve that is just dry
                optimize_cold!(problem; presolve = false)
            end
            if JuMP.termination_status(problem) != JuMP.OPTIMAL
                # A solution can just violate the tolerance after unscaling, which ends in status
                # Unknown or a solver error, also for the first objective. This is the last resort,
                # since it gives a less accurate solution.
                optimize_cold!(problem; feasibility_tolerance = RETRY_FEASIBILITY_TOLERANCE)
            end
            @debug objective expression JuMP.solution_summary(problem)
            parse_termination_status(model, objective, expression, config, t; can_retry)
            if objective.retain_expressions[expression_idx]
                push!(retained_objectives, (expression, 0.0))
                hand_over = true
            end
            # The values to constrain the objectives to if a next solve needs the fallback
            for (i, (retained, _)) in enumerate(retained_objectives)
                retained_objectives[i] = (retained, JuMP.value(retained))
            end
        end

        # collect secondary network demands if primary network connections are given
        if type in (AllocationObjectiveType.demand_flow, AllocationObjectiveType.demand_storage)
            for link in primary_network_connections
                demand_of_previous_priority = 0
                if demand_priority_idx > 1
                    demand_of_previous_priority =
                        model.secondary_network_demand[link][demand_priority_idx - 1]
                end
                demand = JuMP.value(problem[:flow][link]) - demand_of_previous_priority
                model.secondary_network_demand[link][demand_priority_idx] = demand
            end
        end
    end

    if !optimized
        # All objective expressions are zero, for instance when all demands are zero in a
        # subnetwork without Basins. Solve for a feasible point so there are results to read.
        JuMP.@objective(problem, Min, 0)
        optimize_cold!(problem)
        parse_termination_status(
            model, last(objectives), JuMP.AffExpr(), config, t; can_retry
        )
    end

    return nothing
end

"""
Thrown when an allocation optimization fails and can be retried with a smaller timestep.
"""
struct AllocationFailure <: Exception
    subnetwork_id::Int32
    t::Float64
    termination_status::JuMP.TerminationStatusCode
end

"""
Check the termination status of the optimizer. If no usable results was generated,
throw an `AllocationFailure` if `can_retry`, otherwise give an error message that is as clear as possible.
"""
function parse_termination_status(
        model::AllocationModel,
        objective::AllocationObjective,
        expression::JuMP.AffExpr,
        config::Config,
        t::Number;
        can_retry::Bool = false,
    )::Nothing
    (; problem, subnetwork_id) = model

    termination_status = JuMP.termination_status(problem)
    n_fixed = length(model.bounds_before_fixing)
    n_constrained = length(model.objective_constraints)

    if termination_status == JuMP.OPTIMAL
        return nothing
    elseif can_retry
        throw(AllocationFailure(subnetwork_id, t, termination_status))
    elseif termination_status == JuMP.INFEASIBLE
        write_problem_to_file(problem, config)
        set_feasibility_objective!(problem)
        status = analyze_infeasibility(model, t, config)
        analyze_scaling(model, t, config)
        # The feasibility objective ignores all demands, so its solution can't be used
        feasibility_note = if status == JuMP.OPTIMAL
            "The problem is feasible without the objective, which points to numerical issues.\n"
        else
            ""
        end
        error(
            """
            Allocation optimization for subnetwork $subnetwork_id at t = $t s is infeasible, with:
            objective:         $objective
            fixed variables:   $n_fixed
            constrained objectives: $n_constrained
            expression:        $expression
            $feasibility_note""",
        )
    else
        write_problem_to_file(problem, config)
        analyze_scaling(model, t, config)
        raw_status = JuMP.raw_status(problem)
        error(
            """
            Allocation optimization for subnetwork $subnetwork_id at t = $t s failed with termination status $termination_status ($raw_status).
            Ribasim doesn't have a way to resolve this termination status automatically. Consider tightening flow bounds (min_flow_rate, max_flow_rate)
            for applicable nodes. Otherwise, search for one of the above error codes or make an issue.

            With:
            objective:         $objective
            fixed variables:   $n_fixed
            constrained objectives: $n_constrained
            expression:        $expression
            """
        )
    end
    return nothing
end

function parse_allocations!(
        p::Parameters,
        t::Float64,
        allocation_model::AllocationModel,
        Δt_allocation,
        Δt_supplied::Union{Float64, Nothing},
    )::Nothing
    (; user_demand, flow_demand, level_demand) = p.p_independent
    (; problem, node_ids_in_subnetwork) = allocation_model
    parse_allocations!(
        p,
        t,
        user_demand,
        node_ids_in_subnetwork.user_demand_ids_subnetwork,
        problem[:user_demand_allocated],
        allocation_model,
        Δt_supplied,
    )
    parse_allocations!(
        p,
        t,
        flow_demand,
        node_ids_in_subnetwork.node_ids_subnetwork_with_flow_demand,
        problem[:flow_demand_allocated],
        allocation_model,
        Δt_supplied,
    )
    parse_allocations!(p, t, level_demand, allocation_model, Δt_allocation, Δt_supplied)
    return nothing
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

function parse_allocations!(
        p::Parameters,
        t::Float64,
        node::Union{UserDemand, FlowDemand},
        node_ids_subnetwork::Vector{NodeID},
        node_allocated,
        allocation_model::AllocationModel,
        Δt_supplied::Union{Float64, Nothing},
    )::Nothing
    (; p_independent) = p
    (;
        subnetwork_id,
        cumulative_supplied_volume,
        scaling,
    ) = allocation_model
    (; allocation) = p_independent
    (; record_demand, demand_priorities_all) = allocation
    (; demand, has_demand_priority) = node
    is_user_demand = (node isa UserDemand)

    flow = allocation_model.problem[:flow]

    # Store the flow rate (m³/s) per inflow link of the UserDemand so the physics can split
    # the inflow across source basins exactly as the allocation decided
    if is_user_demand
        for node_id in node_ids_subnetwork
            inflow_links = node.inflow_links[node_id.idx]
            isempty(inflow_links) && continue
            link_alloc = node.inflow_link_allocated[node_id.idx]
            for (i, link_metadata) in enumerate(inflow_links)
                link_alloc[i] = max(0.0, JuMP.value(flow[link_metadata.link]) * scaling.flow)
            end
        end
    end

    for node_id in node_ids_subnetwork
        demand_id =
            is_user_demand ? node_id : get_external_demand_id(p_independent, node_id)

        for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
            !has_demand_priority[demand_id.idx, demand_priority_idx] && continue
            allocated_flow =
                max(0, JuMP.value(node_allocated[node_id, demand_priority]) * scaling.flow)
            push!(
                record_demand,
                DemandRecordDatum(
                    t,
                    subnetwork_id,
                    string(node_id.type),
                    Int32(node_id),
                    demand_priority,
                    demand[demand_id.idx, demand_priority_idx],
                    allocated_flow,
                    # NOTE: The supplied amount lags one intervention interval behind
                    supplied_flow_rate(
                        get_supplied_volume(node, demand_id, cumulative_supplied_volume),
                        Δt_supplied,
                    ),
                ),
            )
            if is_user_demand
                node.allocated[node_id.idx, demand_priority_idx] = allocated_flow
            end
        end
    end

    return nothing
end

function parse_allocations!(
        p::Parameters,
        t::Float64,
        level_demand::LevelDemand,
        allocation_model::AllocationModel,
        Δt_allocation::Float64,
        Δt_supplied::Union{Float64, Nothing},
    )::Nothing
    (; p_independent, current_basin_properties) = p
    (; current_storage) = current_basin_properties
    (; allocation, basin) = p_independent
    (; record_demand, demand_priorities_all) = allocation
    (; has_demand_priority, storage_prev, storage_demand) = level_demand
    (; problem, subnetwork_id, node_ids_in_subnetwork, scaling) =
        allocation_model
    (; basin_ids_subnetwork_with_level_demand) = node_ids_in_subnetwork
    storage_change = problem[:basin_storage_change]

    for node_id in basin_ids_subnetwork_with_level_demand
        supplied_basin_volume = current_storage[node_id.idx] - storage_prev[node_id]
        storage_change_basin = JuMP.value(storage_change[node_id]) * scaling.storage

        for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
            level_demand_id = basin.level_demand_id[node_id.idx]
            !has_demand_priority[level_demand_id.idx, demand_priority_idx] && continue
            demand_volume = storage_demand[node_id][demand_priority_idx]
            demand = demand_volume / Δt_allocation
            allocated_basin_volume = if demand_volume > 0
                min(storage_change_basin, demand_volume)
            else
                max(storage_change_basin, demand_volume)
            end
            storage_change_basin -= allocated_basin_volume
            push!(
                record_demand,
                DemandRecordDatum(
                    t,
                    subnetwork_id,
                    string(node_id.type),
                    Int32(node_id),
                    demand_priority,
                    demand,
                    allocated_basin_volume / Δt_allocation,
                    # NOTE: The supplied amount lags one intervention interval behind
                    supplied_flow_rate(supplied_basin_volume, Δt_supplied),
                ),
            )
        end
    end
    return nothing
end

# After all goals have been optimized for, save
# the resulting flows for output
function save_flows!(
        p::Parameters,
        t::Float64,
        allocation_model::AllocationModel,
        Δt_allocation::Float64,
    )::Nothing
    (;
        problem,
        subnetwork_id,
        scaling,
        node_ids_in_subnetwork,
        explicit_positive_forcing_volume,
        implicit_negative_forcing_volume,
    ) = allocation_model
    (; basin_ids_subnetwork) = node_ids_in_subnetwork
    (; graph, allocation) = p.p_independent
    (; internal_flow_links, external_flow_links, flow_link_map) = graph[]
    (; record_flow) = allocation
    flow = problem[:flow]

    low_storage_factor = problem[:low_storage_factor]

    # primary network connections are links shared between the primary network and a secondary network.
    # The value should be recorded only once
    if is_primary_network(subnetwork_id)
        valid_links = only(flow.axes)
    else
        valid_links = filter(
            link -> !(link in allocation.primary_network_connections[subnetwork_id]),
            only(flow.axes),
        )
    end

    # Horizontal flows
    horizontal_flow_record = OrderedDict{Tuple{NodeID, NodeID}, FlowRecordDatum}()
    for internal_flow_link in valid_links
        internal_flow_link_idx = findfirst(x -> x.link == internal_flow_link, internal_flow_links)

        flow_variable = flow[internal_flow_link]
        flow_value = JuMP.value(flow_variable) * scaling.flow
        hit_lower_bound, hit_upper_bound = get_bounds_hit(allocation_model, flow_variable)

        for nz_idx in nzrange(flow_link_map, internal_flow_link_idx)
            external_flow_link = external_flow_links[rowvals(flow_link_map)[nz_idx]]
            # A flow against the direction of the external link swaps its bounds
            sign = nonzeros(flow_link_map)[nz_idx]
            external_flow_value = sign * flow_value
            external_hit_lower_bound = sign > 0 ? hit_lower_bound : hit_upper_bound
            external_hit_upper_bound = sign > 0 ? hit_upper_bound : hit_lower_bound
            if haskey(horizontal_flow_record, external_flow_link.link)
                datum = horizontal_flow_record[external_flow_link.link]
                datum.flow_rate += external_flow_value
                datum.lower_bound_hit |= external_hit_lower_bound
                datum.upper_bound_hit |= external_hit_upper_bound
            else
                horizontal_flow_record[external_flow_link.link] = FlowRecordDatum(
                    t,
                    external_flow_link.id,
                    string(external_flow_link.link[1].type),
                    Int32(external_flow_link.link[1]),
                    string(external_flow_link.link[2].type),
                    Int32(external_flow_link.link[2]),
                    subnetwork_id,
                    external_flow_value,
                    external_hit_lower_bound,
                    external_hit_upper_bound,
                )
            end
        end
    end

    append!(record_flow, values(horizontal_flow_record))

    # Vertical flows
    for node_id in basin_ids_subnetwork
        low_storage_factor_variable = low_storage_factor[node_id]
        hit_lower_bound, hit_upper_bound =
            get_bounds_hit(allocation_model, low_storage_factor_variable)
        push!(
            record_flow,
            FlowRecordDatum(
                t,
                0,
                string(NodeType.Basin),
                Int32(node_id),
                string(NodeType.Basin),
                Int32(node_id),
                subnetwork_id,
                (
                    explicit_positive_forcing_volume[node_id] -
                        implicit_negative_forcing_volume[node_id] *
                        JuMP.value(low_storage_factor_variable)
                ) / Δt_allocation,
                hit_lower_bound,
                hit_upper_bound,
            ),
        )
    end

    return nothing
end

# Set the flow rate of allocation controlled pumps, outlets and rating curves to
# their flow determined by allocation
function apply_control_from_allocation!(
        node::Union{Pump, Outlet, TabulatedRatingCurve},
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
    )::Nothing
    (; graph, allocation) = p.p_independent
    (; record_control) = allocation
    (; problem, subnetwork_id, scaling) = allocation_model
    flow = problem[:flow]

    for (node_id, inflow_link) in zip(node.node_id, node.inflow_link)
        in_subnetwork = (graph[node_id].subnetwork_id == subnetwork_id)
        if in_subnetwork && node.allocation_controlled[node_id.idx]
            flow_rate = JuMP.value(flow[inflow_link.link]) * scaling.flow
            node.flow_rate[node_id.idx] = flow_rate
            push!(
                record_control,
                AllocationControlRecordDatum(
                    t,
                    Int32(node_id),
                    string(node_id.type),
                    flow_rate,
                ),
            )
        end
    end
    return nothing
end

function reset_cumulative!(allocation_model::AllocationModel)::Nothing
    (; cumulative_supplied_volume) = allocation_model

    for link in keys(cumulative_supplied_volume)
        cumulative_supplied_volume[link] = 0
    end

    return nothing
end

function delete_control_constraints!(
        allocation_model::AllocationModel,
        constraint_key::Symbol,
    )::Nothing
    (; problem) = allocation_model
    if haskey(problem, constraint_key)
        constraints = problem[constraint_key]
        for constraint in constraints
            JuMP.delete(problem, constraint)
        end
    end

    return nothing
end

"""
Store the current allocation_controlled flags of the Pumps, Outlets and TabulatedRatingCurves
in the subnetwork in the allocation model, and return whether any of them changed.
"""
function update_allocation_controlled!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Bool
    (; pump, outlet, tabulated_rating_curve) = p_independent
    (; allocation_controlled, node_ids_in_subnetwork) = allocation_model
    (; pump_ids_subnetwork, outlet_ids_subnetwork, tabulated_rating_curve_ids_subnetwork) =
        node_ids_in_subnetwork

    n_flag =
        length(pump_ids_subnetwork) + length(outlet_ids_subnetwork) +
        length(tabulated_rating_curve_ids_subnetwork)
    # The flags are still empty when the allocation model is initialized
    changed = length(allocation_controlled) != n_flag
    resize!(allocation_controlled, n_flag)

    i = 0
    for (flags, node_ids) in (
            (pump.allocation_controlled, pump_ids_subnetwork),
            (outlet.allocation_controlled, outlet_ids_subnetwork),
            (tabulated_rating_curve.allocation_controlled, tabulated_rating_curve_ids_subnetwork),
        )
        for node_id in node_ids
            i += 1
            flag = flags[node_id.idx]
            changed |= allocation_controlled[i] != flag
            allocation_controlled[i] = flag
        end
    end
    return changed
end

"""
The capacity of a Pump or Outlet that its level limits leave, in units of `scaling.flow`,
below which it is treated as closed. A level that rests at its limit leaves a capacity of
~1e-6 m³/s. Scaled, that is below the feasibility tolerance of the solver
(`FEASIBILITY_TOLERANCE`), and next to a demand this makes the allocation problem infeasible.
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

function update_flow_variable_bounds!(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
        Δt_allocation::Float64,
    )::Nothing
    (; problem, scaling, flow_links_subnetwork) = allocation_model
    flow = problem[:flow]
    for flow_link in flow_links_subnetwork
        flow_var = flow[flow_link]
        JuMP.is_fixed(flow_var) && continue

        lower, upper = -Inf, Inf
        for node_id in flow_link
            node_lower, node_upper =
                connector_flow_capacity_bounds(node_id, p, t, Δt_allocation, scaling.flow)
            lower = max(lower, node_lower)
            upper = min(upper, node_upper)
        end
        lower ≤ upper || error("Empty flow capacity interval [$lower, $upper] for $flow_link.")

        set_variable_bounds!(flow_var, lower / scaling.flow, upper / scaling.flow)
    end
    return nothing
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

function update_user_demand_flow_bounds!(
        allocation_model::AllocationModel,
        p::Parameters,
        t::Float64,
    )::Nothing
    (; problem, node_ids_in_subnetwork) = allocation_model
    (; user_demand_ids_subnetwork) = node_ids_in_subnetwork
    (; p_independent) = p
    (; user_demand, level_difference_threshold) = p_independent
    flow = problem[:flow]
    user_demand_allocated = problem[:user_demand_allocated]

    for node_id in user_demand_ids_subnetwork
        total_demand = sum(
            JuMP.upper_bound(user_demand_allocated[node_id, demand_priority]) for
                demand_priority in DemandPriorityIterator(node_id, p_independent)
        )
        min_level = user_demand.min_level[node_id.idx]
        for link_metadata in user_demand.inflow_links[node_id.idx]
            # The physical layer reduces the abstraction from a Basin in the
            # level_difference_threshold above the min_level, by multiplying the allocated flow
            # rate. Allocation reduces it one threshold higher, so that what it allocates can be
            # abstracted. This uses the level at the start of the timestep.
            # A Junction has no level, and its min_level is not used.
            source_id = link_metadata.link[1]
            f_reduction = 1.0
            if source_id.is_basin
                # Outside of automatic differentiation get_level ignores the storage argument
                source_level = get_level(0.0, p, source_id, t)
                # An allocated inflow can raise the level. Without this a UserDemand at its
                # min_level would never get a supply, since nothing would ask for the water.
                f_reduction = max(
                    reduction_factor(
                        source_level - min_level - level_difference_threshold,
                        level_difference_threshold,
                    ),
                    allocated_inflow_reduction_factor(source_id, p, t),
                )
            end
            JuMP.set_lower_bound(flow[link_metadata.link], 0.0)
            JuMP.set_upper_bound(flow[link_metadata.link], total_demand * f_reduction)
        end
        outflow_link = user_demand.outflow_link[node_id.idx].link
        JuMP.set_lower_bound(flow[outflow_link], 0.0)
        JuMP.set_upper_bound(flow[outflow_link], total_demand)
    end
    return nothing
end

function update_flow_demand_variable_bounds!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; problem, node_ids_in_subnetwork) = allocation_model
    (; node_ids_subnetwork_with_flow_demand) = node_ids_in_subnetwork
    (; graph) = p_independent
    flow = problem[:flow]
    flow_demand_allocated = problem[:flow_demand_allocated]
    flow_demand_extra = problem[:flow_demand_extra]

    for node_id in node_ids_subnetwork_with_flow_demand
        flow_variable = flow[inflow_link(graph, node_id).link]
        flow_lower_bound = if JuMP.is_fixed(flow_variable)
            JuMP.fix_value(flow_variable)
        elseif JuMP.has_lower_bound(flow_variable)
            JuMP.lower_bound(flow_variable)
        else
            -Inf
        end
        flow_upper_bound = if JuMP.is_fixed(flow_variable)
            JuMP.fix_value(flow_variable)
        elseif JuMP.has_upper_bound(flow_variable)
            JuMP.upper_bound(flow_variable)
        else
            Inf
        end
        earliest_priority = first(DemandPriorityIterator(node_id, p_independent))
        allocated_variable = flow_demand_allocated[node_id, earliest_priority]
        if isfinite(flow_lower_bound)
            JuMP.set_lower_bound(allocated_variable, min(0.0, flow_lower_bound))
        elseif JuMP.has_lower_bound(allocated_variable)
            JuMP.delete_lower_bound(allocated_variable)
        end
        if isfinite(flow_upper_bound)
            JuMP.set_upper_bound(flow_demand_extra[node_id], max(0.0, flow_upper_bound))
        elseif JuMP.has_upper_bound(flow_demand_extra[node_id])
            JuMP.delete_upper_bound(flow_demand_extra[node_id])
        end
    end
    return nothing
end

function update_control_states!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    # Control states can switch nodes between allocation control and their linearized
    # flow-level relation. Rebuilding the constraints is expensive for large subnetworks,
    # so only do so if that changed. The coefficients are updated in set_simulation_data!.
    update_allocation_controlled!(allocation_model, p_independent) || return nothing
    rebuild_control_constraints!(allocation_model, p_independent)
    return nothing
end

"""
Delete the control constraints and add them again for the current allocation_controlled flags.
"""
function rebuild_control_constraints!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    delete_control_constraints!(allocation_model, :pump_constraint)
    delete_control_constraints!(allocation_model, :outlet_constraint)
    delete_control_constraints!(allocation_model, :tabulated_rating_curve_constraint)
    delete_control_constraints!(allocation_model, :tabulated_rating_curve_capacity_constraint)
    delete_control_constraints!(allocation_model, :tabulated_rating_curve_capacity_slack)
    delete_control_constraints!(allocation_model, :flow_change_constraint)
    delete_control_constraints!(allocation_model, :flow_change_slack)
    delete_control_constraints!(allocation_model, :flow_change)
    add_pump!(allocation_model, p_independent)
    add_outlet!(allocation_model, p_independent)
    add_tabulated_rating_curve!(allocation_model, p_independent)
    add_flow_change!(allocation_model, p_independent)
    return nothing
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
    (; allocation, pump, outlet, tabulated_rating_curve) = p_independent
    (; allocation_models, primary_network_connections, demand_priorities_all, config) = allocation

    # Don't run the allocation algorithm if allocation is not active
    !is_active(allocation) && return nothing

    # The results of the previous optimizations have been read, or the optimization failed,
    # so undo the handover of their objectives before any bounds are updated
    foreach(release_objectives!, allocation_models)

    update_scaling!(p, t, Δt, t_known)

    # The flows do not depend on the subnetwork, so they are linearized once for all of them.
    # LevelBoundary levels are read with foresight at the end of the allocation timestep.
    linearization = allocation.flow_linearization[]
    storage = p.current_basin_properties.current_storage
    linearize_flows!(linearization, p, storage, u, du, t + Δt)

    for secondary_network in get_secondary_networks(allocation_models)
        update_control_states!(secondary_network, p_independent)
        # Transfer data about physical processes from the simulation to the optimization
        set_simulation_data!(secondary_network, p, t, Δt, linearization, t_known)

        # Set demands for all priorities
        reset_demand_coefficients(secondary_network)
        set_demands!(secondary_network, p, t, Δt)
        update_flow_variable_bounds!(secondary_network, p, t, Δt)
        update_user_demand_flow_bounds!(secondary_network, p, t)
        update_flow_demand_variable_bounds!(secondary_network, p_independent)
        normalize_flow_demand_objectives!(secondary_network)
    end

    if has_primary_network(allocation)
        # If a primary network is present, collect demands of the secondary network(s)
        primary_network = get_primary_network(allocation_models)

        update_control_states!(primary_network, p_independent)
        # Transfer data about physical processes from the simulation to the optimization
        set_simulation_data!(primary_network, p, t, Δt, linearization, t_known)

        reset_demand_coefficients(primary_network)
        for secondary_network in
            sort(get_secondary_networks(allocation_models); by = x -> x.subnetwork_id)
            preprocess_demand_collection!(secondary_network, p_independent)
            optimize_multi_objective!(
                secondary_network,
                config,
                t,
                primary_network_connections[secondary_network.subnetwork_id];
                can_retry,
            )
            set_secondary_network_demands!(
                primary_network,
                secondary_network,
                demand_priorities_all,
            )
            # The allocation to this network solves its problem again, with new flow bounds
            release_objectives!(secondary_network)
        end

        set_demands!(primary_network, p, t, Δt)
        update_flow_variable_bounds!(primary_network, p, t, Δt)
        update_user_demand_flow_bounds!(primary_network, p, t)
        update_flow_demand_variable_bounds!(primary_network, p_independent)
        normalize_flow_demand_objectives!(primary_network)
    end

    # Allocate in all networks, starting with the primary network if it exists
    for allocation_model in allocation_models
        optimize_multi_objective!(allocation_model, config, t; can_retry)
        # allocate flows optimized from the primary network to the secondary networks
        if is_primary_network(allocation_model.subnetwork_id)
            allocate_flows_to_subnetwork(allocation_models, primary_network_connections)
        end
    end

    for allocation_model in allocation_models
        parse_allocations!(p, t, allocation_model, Δt, Δt_supplied)
        save_flows!(p, t, allocation_model, Δt)
        apply_control_from_allocation!(pump, allocation_model, p, t)
        apply_control_from_allocation!(outlet, allocation_model, p, t)
        apply_control_from_allocation!(tabulated_rating_curve, allocation_model, p, t)
    end
    return nothing
end
