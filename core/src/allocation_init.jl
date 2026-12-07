"""
Add variables defining the Basin profiles
"""
function add_basin!(allocation_model::AllocationModel)::Nothing
    (;
        problem,
        scaling,
        node_ids_in_subnetwork,
        explicit_positive_forcing_volume,
        implicit_negative_forcing_volume,
    ) = allocation_model
    (; basin_ids_subnetwork) = node_ids_in_subnetwork

    # Define decision variables: storage change ΔS = S^{n+1} - S^n (scaled by scaling.storage)
    # Represents the change in basin storage over the allocation timestep Δt
    # Mathematical formulation: ΔS ≥ -S^n, which prevents storage from going negative.
    # There is no upper bound since Basin profiles extrapolate above their top.
    # Note: a placeholder value is used during initialization, the actual bound is set in set_simulation_data!
    current_storage = 1000.0 # Example current_storage (m^3, to be filled in before optimizing)
    problem[:basin_storage_change] = JuMP.@variable(
        problem,
        basin_storage_change[node_id = basin_ids_subnetwork] ≥
            -current_storage / scaling.storage
    )

    # Add decision variables: Low storage factor (unitless)
    # The low storage factor reduces flows out of Basins to prevent either negative storages or infeasible problems.

    problem[:low_storage_factor] =
        JuMP.@variable(problem, 0 ≤ low_storage_factor[basin_ids_subnetwork] ≤ 1)

    # Initialize forcing volumes (positive, negative) for each basin
    for node_id in basin_ids_subnetwork
        explicit_positive_forcing_volume[node_id] = 0.0
        implicit_negative_forcing_volume[node_id] = 0.0
    end
    return nothing
end

"""
Add flow variables. Flow capacities depend on the allocation timestep and are set in
`update_flow_variable_bounds!` immediately before optimization.
"""
function add_flow!(allocation_model::AllocationModel)::Nothing
    (; problem, flow_links_subnetwork) = allocation_model

    # Define decision variables: flow over flow links (scaling.flow * m^3/s)
    problem[:flow] = JuMP.@variable(problem, flow[link = flow_links_subnetwork])

    return nothing
end


"""
Add flow conservation constraints for conservative nodes.
Ensures that inflow equals outflow for nodes that conserve mass (pumps, outlets,
resistances, rating curves). Creates unique constraint names based on node type
to avoid naming collisions.
"""
function add_flow_conservation!(
        allocation_model::AllocationModel,
        node::AbstractParameterNode,
        graph::MetaGraph,
        junction::Junction,
    )::Nothing
    (; problem, subnetwork_id) = allocation_model
    (; node_id, inflow_link, outflow_link) = node
    node_ids = filter(id -> graph[id].subnetwork_id == subnetwork_id, node_id)
    flow = problem[:flow]

    # Extract node type name from the struct type
    node_name = snake_case(string(typeof(node).name.name))

    # Define constraints: inflow is equal to outflow for conservative nodes
    constraint_name = "flow_conservation_$node_name"
    node_ids_single_outflow = filter(id -> !outflow_link[id.idx].link[2].is_routed, node_ids)
    problem[Symbol(constraint_name)] = JuMP.@constraint(
        problem,
        [node_id = node_ids_single_outflow],
        flow[inflow_link[node_id.idx].link] == flow[outflow_link[node_id.idx].link],
        base_name = "flow_conservation_$node_name"
    )

    # Define constraints: nodes that flow into a Junction node pass their flow on to that node
    junction_links = Tuple{NodeID, NodeID}[
        outflow_link[id.idx].link for id in node_ids if outflow_link[id.idx].link[2].is_routed
    ]
    problem[Symbol("flow_conservation_junction_$node_name")] = JuMP.@constraint(
        problem,
        [link = junction_links],
        flow[link] == flow[inflow_link[link[1].idx].link],
        base_name = "flow_conservation_junction_$node_name"
    )
    return nothing
end

"""
Add all conservation constraints to the allocation model.
Sets up flow conservation for conservative nodes and volume conservation for basins.
This ensures mass balance throughout the water network by:
1. Enforcing inflow = outflow for conservative nodes (pumps, outlets, resistances)
2. Implementing water balance equations for basin storage changes
"""
function add_conservation!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; problem, subnetwork_id, scaling, node_ids_in_subnetwork) =
        allocation_model
    (; basin_ids_subnetwork) = node_ids_in_subnetwork

    # Flow through conservative nodes
    (;
        graph,
        pump,
        outlet,
        linear_resistance,
        manning_resistance,
        tabulated_rating_curve,
        basin,
        junction,
    ) = p_independent
    add_flow_conservation!(allocation_model, pump, graph, junction)
    add_flow_conservation!(allocation_model, outlet, graph, junction)
    add_flow_conservation!(allocation_model, linear_resistance, graph, junction)
    add_flow_conservation!(allocation_model, manning_resistance, graph, junction)
    add_flow_conservation!(allocation_model, tabulated_rating_curve, graph, junction)

    # Define constraints: Basin water balance (volume conservation)
    # Mathematical formulation: dS/dt = Σ Q_in - Σ Q_out + f_pos - f_neg
    # Discretized with a semi-implicit (linearized) scheme, not a fully implicit Euler step:
    # ΔS = Δt * (Σ Q_in - Σ Q_out + f_pos - α * f_neg)
    # f_pos is explicit (state-independent); α (low_storage_factor) is the decision variable
    # that linearizes the state-dependent reduction of f_neg and of Q_in/Q_out, preventing
    # negative storage without needing a nonlinear (fully implicit) solve
    storage_change = problem[:basin_storage_change]
    low_storage_factor = problem[:low_storage_factor]
    flow = problem[:flow]
    inflow_sum = OrderedDict{NodeID, JuMP.AffExpr}(
        basin_id => sum(
            flow[(other_id, basin_id)] for other_id in basin.inflow_ids[basin_id.idx];
            init = zero(JuMP.AffExpr),
        ) for basin_id in basin_ids_subnetwork
    )
    outflow_sum = OrderedDict{NodeID, JuMP.AffExpr}(
        basin_id => sum(
            flow[(basin_id, other_id)] for other_id in basin.outflow_ids[basin_id.idx];
            init = zero(JuMP.AffExpr),
        ) for basin_id in basin_ids_subnetwork
    )
    f_pos = 1.0 # Placeholder positive forcing (set in set_simulation_data!)
    f_neg = 1.0 # Placeholder negative forcing (set in set_simulation_data!)

    problem[:volume_conservation] = JuMP.@constraint(
        problem,
        [node_id = basin_ids_subnetwork],
        storage_change[node_id] ==
            scaling.flow / scaling.storage *
            (
            f_pos - f_neg * low_storage_factor[node_id] + inflow_sum[node_id] -
                outflow_sum[node_id]
        ),
        base_name = "volume_conservation"
    )

    return nothing
end

"""
Add variables and constraints defining the UserDemand nodes
"""
function add_user_demand!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; problem, cumulative_supplied_volume, node_ids_in_subnetwork) = allocation_model
    (; user_demand_ids_subnetwork) = node_ids_in_subnetwork
    (; user_demand, junction) = p_independent
    (; inflow_links, outflow_link) = user_demand
    flow = problem[:flow]

    # Define decision variables: Per UserDemand node the flow allocated to that node
    # per demand priority for which that node has a demand (scaling.flow * m^3/s)
    d = 2.0 # Example demand (scaling.flow * m^3/s, values to be filled in before optimizing)
    user_demand_allocated =
        problem[:user_demand_allocated] = typed_variables(
        JuMP.@variable(
            problem,
            0 ≤
                user_demand_allocated[
                    node_id = user_demand_ids_subnetwork,
                    DemandPriorityIterator(node_id, p_independent),
                ] ≤
                d
        ),
        Tuple{NodeID, Int32},
    )

    # Define constraints: the total flow over all inflow links equals the sum of
    # allocated demand across priorities for the UserDemand node.
    problem[:user_demand_allocated_sum_constraint] = JuMP.@constraint(
        problem,
        [node_id = user_demand_ids_subnetwork],
        sum(flow[link_metadata.link] for link_metadata in inflow_links[node_id.idx]) == sum(
            user_demand_allocated[node_id, demand_priority] for
                demand_priority in DemandPriorityIterator(node_id, p_independent)
        );
        base_name = "user_demand_allocated_sum_constraint"
    )

    # Define decision variables: Per UserDemand node the allocation error per priority for
    # which the UserDemand node has a demand, for both the first and second objective (unitless)
    user_demand_error =
        problem[:user_demand_error] = typed_variables(
        JuMP.@variable(
            problem,
            0 ≤
                user_demand_error[
                    node_id = user_demand_ids_subnetwork,
                    DemandPriorityIterator(node_id, p_independent),
                    [:first, :second],
                ] ≤
                1
        ),
        Tuple{NodeID, Int32, Symbol},
    )

    # Define constraints: error terms
    problem[:user_demand_relative_error_constraint] = JuMP.@constraint(
        problem,
        [
            node_id = user_demand_ids_subnetwork,
            demand_priority = DemandPriorityIterator(node_id, p_independent),
        ],
        d * user_demand_error[node_id, demand_priority, :first] -
            add_slack!(problem, "user_demand_relative_error_slack[$node_id,$demand_priority]") ==
            d - user_demand_allocated[node_id, demand_priority],
        base_name = "user_demand_relative_error_constraint"
    )

    # Define constraints: user demand return flow. The outflow equals the return
    # factor times the total inflow summed across all inflow links.
    return_factor = 0.5 # example return factor
    user_demand_ids_single_outflow =
        filter(id -> !outflow_link[id.idx].link[2].is_routed, user_demand_ids_subnetwork)
    problem[:user_demand_return_flow] = JuMP.@constraint(
        problem,
        [node_id = user_demand_ids_single_outflow],
        flow[outflow_link[node_id.idx].link] ==
            return_factor * sum(flow[lm.link] for lm in inflow_links[node_id.idx]),
        base_name = "user_demand_return_flow"
    )

    # Define constraints: if the return flow goes into a Junction node it equals the return flow
    junction_links = Tuple{NodeID, NodeID}[
        outflow_link[id.idx].link for id in user_demand_ids_subnetwork if
            outflow_link[id.idx].link[2].is_routed
    ]
    problem[:user_demand_return_flow_junction] = JuMP.@constraint(
        problem,
        [link = junction_links],
        flow[link] ==
            return_factor * sum(flow[lm.link] for lm in inflow_links[link[1].idx]),
        base_name = "user_demand_return_flow_junction"
    )

    # Add the links for which the supplied volume is required for output
    for node_id in user_demand_ids_subnetwork
        for link_metadata in inflow_links[node_id.idx]
            cumulative_supplied_volume[link_metadata.link] = 0.0
        end
    end

    return nothing
end

"""
Add variables and constraints defining the FlowDemand nodes
"""
function add_flow_demand!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; problem, cumulative_supplied_volume, node_ids_in_subnetwork) =
        allocation_model
    (; node_ids_subnetwork_with_flow_demand, flow_demand_ids_subnetwork) =
        node_ids_in_subnetwork
    (; graph, flow_demand) = p_independent
    flow = problem[:flow]

    # Define decision variables: flow allocated to FlowDemand node per demand priority
    # for which the node has a flow demand
    d = 2.0 # Example demand (scaling.flow * m^3/s, values to be filled in before optimizing)
    flow_demand_allocated =
        problem[:flow_demand_allocated] = typed_variables(
        JuMP.@variable(
            problem,
            0 ≤
                flow_demand_allocated[
                    node_id = node_ids_subnetwork_with_flow_demand,
                    DemandPriorityIterator(node_id, p_independent),
                ] ≤
                d
        ),
        Tuple{NodeID, Int32},
    )

    # Flow through a node with a flow demand can still be negative, so allow
    # the allocated amount for the earliest priority to account for this.
    # The actual bounds are set in `update_flow_demand_variable_bounds!`.

    # Define decision variables: extra flow over the total demand
    flow_demand_extra =
        problem[:flow_demand_extra] = JuMP.@variable(
        problem,
        flow_demand_extra[node_id = node_ids_subnetwork_with_flow_demand] ≥ 0
    )

    # Define constraints: The sum of the flows per demand priority through the node with flow demand
    # is equal to the total flow through this node
    problem[:flow_demand_allocated_sum_constraint] = JuMP.@constraint(
        problem,
        [node_id = node_ids_subnetwork_with_flow_demand],
        flow[inflow_link(graph, node_id).link] ==
            flow_demand_extra[node_id] + sum(
            flow_demand_allocated[node_id, demand_priority] for
                demand_priority in DemandPriorityIterator(node_id, p_independent)
        );
        base_name = "flow_demand_allocated_sum_constraint"
    )

    # Define decision variables: Per FlowDemand node the allocation error per priority for
    # which the UserDemand node has a demand, for both the first and second objective (unitless)
    flow_demand_error =
        problem[:flow_demand_error] = typed_variables(
        JuMP.@variable(
            problem,
            0 ≤
                flow_demand_error[
                    node_id = node_ids_subnetwork_with_flow_demand,
                    DemandPriorityIterator(node_id, p_independent),
                    [:first, :second],
                ] ≤
                1,
        ),
        Tuple{NodeID, Int32, Symbol},
    )

    # Define constraints: error terms
    problem[:flow_demand_relative_error_constraint] = JuMP.@constraint(
        problem,
        [
            node_id = node_ids_subnetwork_with_flow_demand,
            demand_priority = DemandPriorityIterator(node_id, p_independent),
        ],
        d * flow_demand_error[node_id, demand_priority, :first] -
            add_slack!(problem, "flow_demand_relative_error_slack[$node_id,$demand_priority]") ==
            d - flow_demand_allocated[node_id, demand_priority],
        base_name = "flow_demand_relative_error_constraint"
    )

    # Add the links for which the supplied volume is required for output
    for node_id in flow_demand_ids_subnetwork
        cumulative_supplied_volume[flow_demand.inflow_link[node_id.idx].link] = 0.0
    end
    return nothing
end

"""
Add variables and constraints defining the LevelDemand nodes
"""
function add_level_demand!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; problem, node_ids_in_subnetwork) = allocation_model
    (; basin_ids_subnetwork_with_level_demand) = node_ids_in_subnetwork
    storage_change = problem[:basin_storage_change]

    # Define decision variables: Per Basin with a LevelDemand the allocation error per priority for
    # which the LevelDemand node has a demand. The first objective is a scaled storage
    # error; the second objective is a dimensionless, area-normalized level error.
    level_demand_error =
        problem[:level_demand_error] = typed_variables(
        JuMP.@variable(
            problem,
            level_demand_error[
                node_id = basin_ids_subnetwork_with_level_demand,
                DemandPriorityIterator(node_id, p_independent),
                [:lower, :upper],
                [:first, :second],
            ] ≥ 0
        ),
        Tuple{NodeID, Int32, Symbol, Symbol},
    )

    # Define variables: the slacks of the storage error constraints, kept to free them for a
    # side without a level, see `set_storage_error_rhs!`
    for side in (:lower, :upper)
        name = Symbol("storage_slack_$side")
        problem[name] = typed_variables(
            JuMP.@variable(
                problem,
                [
                    node_id = basin_ids_subnetwork_with_level_demand,
                    demand_priority = DemandPriorityIterator(node_id, p_independent),
                ],
                lower_bound = 0.0,
                base_name = "storage_slack_$side"
            ),
            Tuple{NodeID, Int32},
        )
    end
    storage_slack_lower = problem[:storage_slack_lower]
    storage_slack_upper = problem[:storage_slack_upper]

    # Define constraints: error terms below minimum storage
    starting_storage = 1250.0 # Example starting storage (m^3 * scaling.storage, to be filled in before optimizing)
    minimum_storage = 1000.0 # Example minimum storage (m^3 * scaling.storage, to be filled in before optimizing)
    problem[:storage_constraint_lower] = JuMP.@constraint(
        problem,
        [
            node_id = basin_ids_subnetwork_with_level_demand,
            demand_priority = DemandPriorityIterator(node_id, p_independent),
        ],
        level_demand_error[node_id, demand_priority, :lower, :first] -
            storage_slack_lower[node_id, demand_priority] ==
            minimum_storage - (starting_storage + storage_change[node_id]),
        base_name = "storage_constraint_lower"
    )

    # Define constraints: error terms above maximum storage
    maximum_storage = 2000.0 # Example maximum storage (m^3 * scaling.storage, to be filled in before optimizing)
    problem[:storage_constraint_upper] = JuMP.@constraint(
        problem,
        [
            node_id = basin_ids_subnetwork_with_level_demand,
            demand_priority = DemandPriorityIterator(node_id, p_independent),
        ],
        level_demand_error[node_id, demand_priority, :upper, :first] -
            storage_slack_upper[node_id, demand_priority] ==
            (starting_storage + storage_change[node_id]) - maximum_storage,
        base_name = "storage_constraint_upper"
    )

    return nothing
end


function add_linearized_connector_node!(
        allocation_model::AllocationModel,
        node::AbstractParameterNode,
        node_ids_subnetwork,
    )::Nothing
    (; problem) = allocation_model
    (; inflow_link, downstream_level_id) = node

    flow = problem[:flow]
    storage_change = problem[:basin_storage_change]

    # Extract node type name from the struct type
    node_name = snake_case(string(typeof(node).name.name))
    constraint_name = "$(node_name)_constraint"

    A = 100.0 # Example area (m^2, to be filled in before optimizing)
    q0 = 1.0 # Example flow value (scaling.flow * m^3/s, to be filled in before optimizing)
    ∂q∂h_upstream = 1.0 # Example value (scaling.flow * m^2/s, to be filled in before optimizing)
    ∂q∂h_downstream = -1.0 # Example value, to be filled in before optimizing)

    # Add constraints: Taylor series linearization of flow-level relationship
    # Mathematical formulation: Q^{n+1} ≈ Q^n + (∂Q/∂h_a)(h_a^{n+1} - h_a^n) + (∂Q/∂h_b)(h_b^{n+1} - h_b^n)
    # For basins, substitute h^{n+1} - h^n ≈ (1/A)(S^{n+1} - S^n) = (1/A)ΔS
    # This constraint is updated with real values in set_linearized_connector_constraints!
    problem[Symbol(constraint_name)] = JuMP.@constraint(
        problem,
        [node_id = node_ids_subnetwork],
        flow[inflow_link[node_id.idx].link] == begin
            linearization = JuMP.AffExpr(q0)

            # Only linearize if the level comes from a Basin
            upstream_node = inflow_link[node_id.idx].link[1]
            if upstream_node.is_basin
                JuMP.add_to_expression!(
                    linearization,
                    ∂q∂h_upstream * storage_change[upstream_node] / A,
                )
            end

            downstream_node = downstream_level_id[node_id.idx]
            if downstream_node.is_basin
                JuMP.add_to_expression!(
                    linearization,
                    ∂q∂h_downstream * storage_change[downstream_node] / A,
                )
            end

            linearization
        end,
        base_name = constraint_name
    )
    return nothing
end

function add_tabulated_rating_curve!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; node_ids_in_subnetwork) = allocation_model
    (; tabulated_rating_curve) = p_independent
    (; tabulated_rating_curve_ids_subnetwork) = node_ids_in_subnetwork

    # Get the IDs of nodes in the subnetwork which are not controlled by allocation
    node_ids_not_allocation_controlled =
        filter(id -> !tabulated_rating_curve.allocation_controlled[id.idx], tabulated_rating_curve_ids_subnetwork)
    add_linearized_connector_node!(
        allocation_model,
        tabulated_rating_curve,
        node_ids_not_allocation_controlled,
    )

    # The flow of allocation controlled nodes is bounded by the linearized Q(h) relation:
    # Q ≤ Q(h_a^n) + (∂Q/∂h_a)(ΔS_a / A_a), coefficients are set in set_simulation_data!
    (; problem) = allocation_model
    flow = problem[:flow]
    node_ids_allocation_controlled =
        filter(id -> tabulated_rating_curve.allocation_controlled[id.idx], tabulated_rating_curve_ids_subnetwork)
    capacity_slack =
        problem[:tabulated_rating_curve_capacity_slack] = JuMP.@variable(
        problem,
        [node_id = node_ids_allocation_controlled],
        lower_bound = 0.0,
        base_name = "tabulated_rating_curve_capacity_slack"
    )
    problem[:tabulated_rating_curve_capacity_constraint] = JuMP.@constraint(
        problem,
        [node_id = node_ids_allocation_controlled],
        flow[tabulated_rating_curve.inflow_link[node_id.idx].link] +
            capacity_slack[node_id] == 0.0,
        base_name = "tabulated_rating_curve_capacity_constraint"
    )
    return nothing
end

function add_linear_resistance!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; node_ids_in_subnetwork) = allocation_model
    (; linear_resistance) = p_independent
    add_linearized_connector_node!(
        allocation_model,
        linear_resistance,
        node_ids_in_subnetwork.linear_resistance_ids_subnetwork,
    )
    return nothing
end

function add_manning_resistance!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; node_ids_in_subnetwork) = allocation_model
    (; manning_resistance) = p_independent
    add_linearized_connector_node!(
        allocation_model,
        manning_resistance,
        node_ids_in_subnetwork.manning_resistance_ids_subnetwork,
    )
    return nothing
end

function add_pump_or_outlet!(
        allocation_model::AllocationModel,
        node_data::Union{Pump, Outlet},
        node_id::Vector{NodeID},
    )::Nothing
    # Get the IDs of nodes in the subnetwork which are not controlled by allocation
    node_ids_not_allocation_controlled =
        filter(id -> !node_data.allocation_controlled[id.idx], node_id)

    add_linearized_connector_node!(
        allocation_model,
        node_data,
        node_ids_not_allocation_controlled,
    )
    return nothing
end

function add_pump!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    add_pump_or_outlet!(
        allocation_model,
        p_independent.pump,
        allocation_model.node_ids_in_subnetwork.pump_ids_subnetwork,
    )
    return nothing
end

function add_outlet!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    add_pump_or_outlet!(
        allocation_model,
        p_independent.outlet,
        allocation_model.node_ids_in_subnetwork.outlet_ids_subnetwork,
    )
    return nothing
end

"""
Add the constraints defining the flow out of Junction nodes. The flows into Junction nodes are
constrained at the nodes they come from: see `add_flow_conservation!`, `add_user_demand!` and the
FlowBoundary in `set_simulation_data!`.

The flow in a Junction node is passed on, except for the flow that is abstracted by the UserDemand node
that abstracts from it, if present. That is a decision variable, bounded by the allocated demand, so the
remaining flow is divided over the outflow links by their fractions from `Junction / static`.
"""
function add_junction!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; problem, node_ids_in_subnetwork) = allocation_model
    (; junction_ids_subnetwork) = node_ids_in_subnetwork
    (; junction) = p_independent
    (; inflow_links, outflow_links, user_demand_id) = junction
    flow = problem[:flow]

    # The links out of Junction nodes, except for the UserDemand abstraction
    outflow_links_junction = Tuple{NodeID, NodeID}[
        link_metadata.link for id in junction_ids_subnetwork for
            link_metadata in outflow_links[id.idx] if
            link_metadata.link[2].type != NodeType.UserDemand
    ]

    problem[:junction_outflow] = JuMP.@constraint(
        problem,
        [link = outflow_links_junction],
        flow[link] ==
            outflow_link_fraction(junction, link) * (
            sum(flow[lm.link] for lm in inflow_links[link[1].idx]) -
                (
                user_demand_id[link[1].idx].type == NodeType.UserDemand ?
                    flow[(link[1], user_demand_id[link[1].idx])] : 0.0
            )
        ),
        base_name = "junction_outflow"
    )
    return nothing
end

function add_secondary_network_demand!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; allocation) = p_independent
    (; problem) = allocation_model
    flow = problem[:flow]

    # Sort connections for deterministic problem generation
    connecting_links =
        vcat(sort!(collect(values(allocation.primary_network_connections)))...)

    if isempty(connecting_links)
        # No secondary network connections, nothing to do
        return nothing
    end

    # Define decision variables: flow allocated to secondary networks
    # (scaling.flow * m^3/s, values to be filled in before optimizing)
    d = 2.0 # Example demand (scaling.flow * m^3/s, values to be filled in before optimizing)
    secondary_network_allocated =
        problem[:secondary_network_allocated] = typed_variables(
        JuMP.@variable(
            problem,
            0 ≤
                secondary_network_allocated[
                    link = connecting_links,
                    DemandPriorityIterator(link, p_independent),
                ] ≤
                d
        ),
        Tuple{Tuple{NodeID, NodeID}, Int32},
    )

    # Define constraints: The sum of the flows allocated to the secondary network is equal to the total flow into the secondary network
    problem[:secondary_network_allocated_sum_constraint] = JuMP.@constraint(
        problem,
        [link = connecting_links],
        flow[link] == sum(
            secondary_network_allocated[link, demand_priority] for
                demand_priority in DemandPriorityIterator(link, p_independent)
        );
        base_name = "secondary_network_allocated_sum_constraint",
    )

    # Define decision variables: Per secondary network connection, the allocation error per priority for
    # which the secondary network has a demand, for both the first and second objective (unitless)
    secondary_network_error =
        problem[:secondary_network_error] = typed_variables(
        JuMP.@variable(
            problem,
            0 ≤
                secondary_network_error[
                    link = connecting_links,
                    DemandPriorityIterator(link, p_independent),
                    objective_ord = [:first, :second],
                ] ≤
                1,
            base_name = "secondary_network_error",
        ),
        Tuple{Tuple{NodeID, NodeID}, Int32, Symbol},
    )

    # Define constraints: error terms
    problem[:secondary_network_relative_error_constraint] = JuMP.@constraint(
        problem,
        [
            link = connecting_links,
            demand_priority = DemandPriorityIterator(link, p_independent),
        ],
        d * secondary_network_error[link, demand_priority, :first] -
            add_slack!(problem, "secondary_network_relative_error_slack[$link,$demand_priority]") ==
            d - secondary_network_allocated[link, demand_priority];
        base_name = "secondary_network_relative_error_constraint"
    )

    return nothing
end

"""
Add the objectives for optimizing the allocations to the demands to the vector of all objectives
for this allocation model.
"""
function add_demand_objectives!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; objectives, problem, node_ids_in_subnetwork, subnetwork_id) = allocation_model
    (;
        user_demand_ids_subnetwork,
        node_ids_subnetwork_with_flow_demand,
        basin_ids_subnetwork_with_level_demand,
    ) = node_ids_in_subnetwork
    (; allocation) = p_independent
    (; demand_priorities_all) = allocation

    user_demand_error = problem[:user_demand_error]
    flow_demand_error = problem[:flow_demand_error]
    level_demand_error = problem[:level_demand_error]

    # Collect data to define average errors for second objectives per demand priority
    first_objective_expressions = OrderedDict{Int, JuMP.AffExpr}()
    demand_priorities_flow_unit = Int32[]
    demand_priorities_storage_unit = Int[]

    errors = false

    for (demand_priority_idx, demand_priority) in enumerate(demand_priorities_all)
        has_flow_unit_demands = false
        has_storage_unit_demands = false

        # Objective for allocating as much flow or storage as possible
        first_objective_expression = JuMP.AffExpr()

        # Objective for a fair distribution of what was allocated with the previous objective
        second_objective_expression = JuMP.AffExpr()

        # Add UserDemand, FlowDemand and secondary network errors
        # A Tuple, since the secondary network errors are indexed by link instead of node
        error_collections =
        if is_primary_network(subnetwork_id) && haskey(problem, :secondary_network_error)
            (user_demand_error, flow_demand_error, problem[:secondary_network_error])
        else
            (user_demand_error, flow_demand_error)
        end

        for error_collection in error_collections
            for (identifier, demand_priority_, objective_ord) in keys(error_collection.data)
                if demand_priority == demand_priority_
                    JuMP.add_to_expression!(
                        (objective_ord == :first) ? first_objective_expression :
                            second_objective_expression,
                        error_collection[identifier, demand_priority, objective_ord],
                    )
                    has_flow_unit_demands = true
                end
            end
        end

        # Add LevelDemand errors
        for (node_id, demand_priority_, side, objective_ord) in
            keys(level_demand_error.data)
            if demand_priority == demand_priority_
                JuMP.add_to_expression!(
                    (objective_ord == :first) ? first_objective_expression :
                        second_objective_expression,
                    level_demand_error[node_id, demand_priority, side, objective_ord],
                )
                has_storage_unit_demands = true
            end
        end

        first_objective_expressions[demand_priority] = first_objective_expression

        if has_flow_unit_demands && has_storage_unit_demands
            @error "For demand priority $demand_priority there are demands of both flow (UserDemand/FlowDemand) and storage (LevelDemand) type, this is not allowed because these demand types have different units."
            errors = true
        else
            objective_type = if has_storage_unit_demands
                push!(demand_priorities_storage_unit, demand_priority)
                AllocationObjectiveType.demand_storage
            elseif has_flow_unit_demands
                push!(demand_priorities_flow_unit, demand_priority)
                AllocationObjectiveType.demand_flow
            else
                # No demand in this subnetwork uses this priority.
                AllocationObjectiveType.none
            end
            expressions = [first_objective_expression, second_objective_expression]
            retain_expressions = Bool[true, true]
            if !is_primary_network(subnetwork_id) &&
                    objective_type != AllocationObjectiveType.none
                # A secondary solve is first used to report each priority's
                # primary-network demand. Resolve the remaining inlet-flow
                # degeneracy deterministically, without retaining this tie-break
                # for the next priority.
                primary_network_connections =
                    allocation.primary_network_connections[subnetwork_id]
                push!(
                    expressions,
                    variable_sum(problem[:flow][link] for link in primary_network_connections),
                )
                push!(retain_expressions, false)
            end
            if objective_type != AllocationObjectiveType.none
                push!(
                    objectives,
                    AllocationObjective(
                        objective_type,
                        demand_priority,
                        demand_priority_idx,
                        expressions,
                        retain_expressions,
                    ),
                )
            end
        end
    end

    errors && error("Invalid demand priorities detected.")

    # Define variables: average relative flow unit (UserDemand, FlowDemand) error per demand priority (unitless)
    average_flow_unit_error =
        problem[:average_flow_unit_error] = JuMP.@variable(
        problem,
        0 ≤ average_flow_unit_error[demand_priorities_flow_unit] ≤ 1
    )

    # Define constraints: definition of the average relative flow unit error per demand priority
    ∑d = 1 # Example demand sum (scaling.flow * m^3/s, to be filled in before optimization)
    problem[:average_flow_unit_error_constraint] = JuMP.@constraint(
        problem,
        [demand_priority = demand_priorities_flow_unit],
        ∑d * average_flow_unit_error[demand_priority] ==
            first_objective_expressions[demand_priority],
        base_name = "average_flow_unit_error_constraint"
    )

    # Define constraints: penalize relative flow unit error being larger than the average error
    problem[:user_demand_fairness_error_constraint] = JuMP.@constraint(
        problem,
        [
            node_id = user_demand_ids_subnetwork,
            demand_priority = DemandPriorityIterator(node_id, p_independent),
        ],
        user_demand_error[node_id, demand_priority, :second] -
            add_slack!(problem, "user_demand_fairness_error_slack[$node_id,$demand_priority]") ==
            user_demand_error[node_id, demand_priority, :first] -
            average_flow_unit_error[demand_priority],
        base_name = "user_demand_fairness_error_constraint"
    )

    problem[:flow_demand_fairness_error_constraint] = JuMP.@constraint(
        problem,
        [
            node_id = node_ids_subnetwork_with_flow_demand,
            demand_priority = DemandPriorityIterator(node_id, p_independent),
        ],
        flow_demand_error[node_id, demand_priority, :second] -
            add_slack!(problem, "flow_demand_fairness_error_slack[$node_id,$demand_priority]") ==
            flow_demand_error[node_id, demand_priority, :first] -
            average_flow_unit_error[demand_priority],
        base_name = "flow_demand_fairness_error_constraint"
    )

    # If this is the primary network, also add fairness constraints for secondary network demands
    if is_primary_network(subnetwork_id) && haskey(problem, :secondary_network_error)
        secondary_demand_error = problem[:secondary_network_error]
        # Sort connections for deterministic problem generation
        connecting_links =
            vcat(sort!(collect(values(allocation.primary_network_connections)))...)

        problem[:secondary_network_demand_fairness_error_constraint] = JuMP.@constraint(
            problem,
            [
                link = connecting_links,
                demand_priority = DemandPriorityIterator(link, p_independent),
            ],
            secondary_demand_error[link, demand_priority, :second] -
                add_slack!(problem, "secondary_network_demand_fairness_error_slack[$link,$demand_priority]") ==
                secondary_demand_error[link, demand_priority, :first] -
                average_flow_unit_error[demand_priority],
            base_name = "secondary_network_demand_fairness_error_constraint"
        )
    end

    # Define variables: average normalized level error for LevelDemand per priority.
    average_storage_unit_error =
        problem[:average_storage_unit_error] = JuMP.@variable(
        problem,
        average_storage_unit_error[demand_priorities_storage_unit, [:lower, :upper]] ≥ 0
    )

    # Define constraints: definition of the average normalized level error per priority.
    n = 1 # Example number of LevelDemand basins, to be filled in before optimization
    problem[:average_storage_unit_error_constraint] = JuMP.@constraint(
        problem,
        [demand_priority = demand_priorities_storage_unit, side = [:upper, :lower]],
        n * average_storage_unit_error[demand_priority, side] == variable_sum(
            [
                level_demand_error[node_id, demand_priority, side, :first] for
                    node_id in basin_ids_subnetwork_with_level_demand if
                    (node_id, demand_priority, side, :first) in keys(level_demand_error.data)
            ]
        ),
        base_name = "average_storage_unit_error_constraint"
    )

    # Define constraints: penalize normalized level error being larger than its average.
    level_error_ratio = 1.0 # Area-scale / Basin-area, to be filled in before optimization
    problem[:level_demand_fairness_error_constraint] = JuMP.@constraint(
        problem,
        [
            node_id = basin_ids_subnetwork_with_level_demand,
            demand_priority = DemandPriorityIterator(node_id, p_independent),
            side = [:lower, :upper],
        ],
        level_demand_error[node_id, demand_priority, side, :second] -
            add_slack!(problem, "level_demand_fairness_error_slack[$node_id,$demand_priority,$side]") ==
            level_error_ratio * level_demand_error[node_id, demand_priority, side, :first] -
            average_storage_unit_error[demand_priority, side],
        base_name = "level_demand_fairness_error_constraint"
    )

    return nothing
end

"""
Add the objectives for maximizing the low storage factors to the vector of all objectives
for this allocation model.
"""
function add_low_storage_factor_objective!(allocation_model::AllocationModel)::Nothing
    (; problem, objectives) = allocation_model

    expression = -variable_sum(problem[:low_storage_factor])
    push!(
        objectives,
        AllocationObjective(;
            type = AllocationObjectiveType.low_storage_factor,
            expressions = [expression],
            retain_expressions = [true],
        ),
    )
    return nothing
end

"""
Add the objective optimizing for route priorities to the vector all objectives for this allocation model.
"""
function add_route_priority_objective!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; graph, allocation) = p_independent
    (; problem, objectives, subnetwork_id) = allocation_model
    flow = problem[:flow]
    expression = JuMP.AffExpr()

    # Add route priorities from primary network connections
    primary_network_connections =
        get(allocation.primary_network_connections, subnetwork_id, ())

    for link in primary_network_connections
        upstream_node = link[1]
        route_priority = graph[upstream_node].route_priority
        if !iszero(route_priority)
            JuMP.add_to_expression!(expression, route_priority * flow[link])
        end
    end

    # Sort node IDs for deterministic problem generation
    for node_id in sort!(collect(graph[].node_ids[subnetwork_id]))
        (; route_priority) = graph[node_id]
        if !iszero(route_priority)
            for downstream_id in outflow_ids(graph, node_id)
                JuMP.add_to_expression!(
                    expression,
                    route_priority * flow[(node_id, downstream_id)],
                )
            end
        end
    end

    push!(
        objectives,
        AllocationObjective(;
            type = AllocationObjectiveType.route_priorities,
            expressions = [expression],
            retain_expressions = [true],
        )
    )
    return nothing
end

"""
Add the objective to stay close to the flows of the previous allocation timestep. It is the
last objective, so it only chooses between solutions that are equally good for all other
objectives. Without it the solver can return a different one of those every timestep, which
makes flow switch between equally good routes. Its expression is set in `add_flow_change!`.
"""
function add_flow_change_objective!(allocation_model::AllocationModel)::Nothing
    push!(
        allocation_model.objectives,
        AllocationObjective(;
            type = AllocationObjectiveType.flow_change,
            expressions = [JuMP.AffExpr()],
        ),
    )
    return nothing
end

"Relative difference between the largest and smallest weight in the flow change objective"
const FLOW_CHANGE_WEIGHT_SPREAD = 1.0e-2

"""
Add a variable for the absolute change of the flow through each allocation controlled node
since the previous allocation timestep, and minimize their weighted sum in the last objective.
The weights increase slightly over the nodes, ordered by node type and node ID. Without them
this objective would itself often have many optimal solutions, for instance when two tied
Pumps both need to supply more, since then any division of the increase is equally good. With
them the flow of the first node changes. The previous flows are the right hand sides of the
constraints, which are set every allocation timestep in `set_flow_change_rhs!`.
"""
function add_flow_change!(
        allocation_model::AllocationModel,
        p_independent::ParametersIndependent,
    )::Nothing
    (; problem, objectives, node_ids_in_subnetwork, allocation_controlled_flows) =
        allocation_model
    (; pump, outlet, tabulated_rating_curve, graph) = p_independent
    (; pump_ids_subnetwork, outlet_ids_subnetwork, tabulated_rating_curve_ids_subnetwork) =
        node_ids_in_subnetwork
    flow = problem[:flow]

    empty!(allocation_controlled_flows)
    for (node, node_ids) in (
            (pump, pump_ids_subnetwork),
            (outlet, outlet_ids_subnetwork),
            (tabulated_rating_curve, tabulated_rating_curve_ids_subnetwork),
        )
        for node_id in node_ids
            if node.allocation_controlled[node_id.idx]
                allocation_controlled_flows[node_id] = flow[inflow_link(graph, node_id).link]
            end
        end
    end

    node_ids = collect(keys(allocation_controlled_flows))
    flow_change =
        problem[:flow_change] = JuMP.@variable(
        problem,
        [node_ids],
        lower_bound = 0.0,
        base_name = "flow_change"
    )
    flow_change_slack =
        problem[:flow_change_slack] = JuMP.@variable(
        problem,
        [node_ids, (-1, 1)],
        lower_bound = 0.0,
        base_name = "flow_change_slack"
    )
    problem[:flow_change_constraint] = JuMP.@constraint(
        problem,
        [node_id = node_ids, sign = (-1, 1)],
        flow_change[node_id] - flow_change_slack[node_id, sign] ==
            sign * allocation_controlled_flows[node_id],
        base_name = "flow_change_constraint"
    )

    expression = JuMP.AffExpr()
    n = length(node_ids)
    for (i, node_id) in enumerate(node_ids)
        weight = 1.0 + FLOW_CHANGE_WEIGHT_SPREAD * (i - 1) / max(n - 1, 1)
        JuMP.add_to_expression!(expression, weight, flow_change[node_id])
    end
    last(objectives).expressions[1] = expression
    return nothing
end

function NodeIDsInSubnetwork(
        p_independent::ParametersIndependent,
        subnetwork_id::Int32,
    )::NodeIDsInSubnetwork
    (; graph) = p_independent
    node_ids_subnetwork = graph[].node_ids[subnetwork_id]

    get_nodes(filter_function) =
        sort!(collect(filter(filter_function, node_ids_subnetwork)))

    node_ids_in_subnetwork = NodeIDsInSubnetwork(
        (
            get_nodes(node_id -> node_id.type == node_type) for node_type in (
                    NodeType.Basin,
                    NodeType.UserDemand,
                    NodeType.FlowDemand,
                    NodeType.LevelDemand,
                    NodeType.FlowBoundary,
                    NodeType.LevelBoundary,
                    NodeType.TabulatedRatingCurve,
                    NodeType.LinearResistance,
                    NodeType.ManningResistance,
                    NodeType.Pump,
                    NodeType.Outlet,
                    NodeType.Junction,
                )
        )...,
        # basin_ids_subnetwork_with_level_demand
        get_nodes(
            node_id ->
            node_id.is_basin &&
                !isnothing(get_external_demand_id(p_independent, node_id)),
        ),
        # node_ids_subnetwork_with_flow_demand
        get_nodes(
            node_id ->
            !node_id.is_basin &&
                !isnothing(get_external_demand_id(p_independent, node_id)),
        ),
    )

    return node_ids_in_subnetwork
end

function has_demand_priority_subnetwork(
        p_independent::ParametersIndependent,
        node_ids_in_subnetwork::NodeIDsInSubnetwork,
    )::Vector{Bool}
    (; allocation, user_demand, flow_demand, level_demand) = p_independent
    (; demand_priorities_all) = allocation
    (;
        user_demand_ids_subnetwork,
        flow_demand_ids_subnetwork,
        level_demand_ids_subnetwork,
    ) = node_ids_in_subnetwork

    has_demand_priority = zeros(Bool, length(demand_priorities_all))

    for node_id in user_demand_ids_subnetwork
        has_demand_priority .|= view(user_demand.has_demand_priority, node_id.idx, :)
    end

    for node_id in flow_demand_ids_subnetwork
        has_demand_priority .|= view(flow_demand.has_demand_priority, node_id.idx, :)
    end

    for node_id in level_demand_ids_subnetwork
        has_demand_priority .|= view(level_demand.has_demand_priority, node_id.idx, :)
    end

    return has_demand_priority
end

function AllocationModel(subnetwork_id::Int32, p_independent::ParametersIndependent)
    problem = JuMP.Model()
    JuMP.set_optimizer(problem, get_optimizer())
    node_ids_in_subnetwork = NodeIDsInSubnetwork(p_independent, subnetwork_id)
    scaling = ScalingFactors(p_independent, subnetwork_id)
    has_demand_priority =
        has_demand_priority_subnetwork(p_independent, node_ids_in_subnetwork)

    # Initialize secondary_network_demand before constructing AllocationModel
    secondary_network_demand = OrderedDict{Tuple{NodeID, NodeID}, Vector{Float64}}()
    if !is_primary_network(subnetwork_id)
        n_priorities = length(p_independent.allocation.demand_priorities_all)
        for link in p_independent.allocation.primary_network_connections[subnetwork_id]
            secondary_network_demand[link] = zeros(n_priorities)
        end
    end

    (; graph) = p_independent

    node_ids_subnetwork = graph[].node_ids[subnetwork_id]
    flow_links_subnetwork = Vector{Tuple{NodeID, NodeID}}()

    # Sort link metadata for deterministic problem generation
    for link_metadata in sort!(collect(values(graph.edge_data)))
        (; type, link) = link_metadata
        if (type == LinkType.flow) &&
                ((link[1] ∈ node_ids_subnetwork) || (link[2] ∈ node_ids_subnetwork))
            push!(flow_links_subnetwork, link)
        end
    end

    allocation_model = AllocationModel(;
        subnetwork_id,
        node_ids_in_subnetwork,
        problem,
        scaling,
        has_demand_priority,
        secondary_network_demand,
        flow_links_subnetwork,
    )

    # Volume and flow
    add_basin!(allocation_model)
    add_flow!(allocation_model)
    add_conservation!(allocation_model, p_independent)

    # Connector nodes
    add_tabulated_rating_curve!(allocation_model, p_independent)
    add_linear_resistance!(allocation_model, p_independent)
    add_manning_resistance!(allocation_model, p_independent)
    add_pump!(allocation_model, p_independent)
    add_outlet!(allocation_model, p_independent)
    add_junction!(allocation_model, p_independent)
    update_allocation_controlled!(allocation_model, p_independent)

    # Demand nodes
    add_user_demand!(allocation_model, p_independent)
    add_flow_demand!(allocation_model, p_independent)
    add_level_demand!(allocation_model, p_independent)

    # Primary to secondary subnetwork connections
    if is_primary_network(subnetwork_id)
        add_secondary_network_demand!(allocation_model, p_independent)
    else # Initialize subnetwork demands
        n_priorities = length(p_independent.allocation.demand_priorities_all)

        for link in p_independent.allocation.primary_network_connections[subnetwork_id]
            allocation_model.secondary_network_demand[link] = zeros(n_priorities)
        end
    end

    # Objectives (goals)
    # The low storage factors come first, so that the demand objectives cannot lower them
    # to hold back water: they may only reduce outflows to prevent negative storage
    add_low_storage_factor_objective!(allocation_model)
    add_demand_objectives!(allocation_model, p_independent)
    add_route_priority_objective!(allocation_model, p_independent)
    add_flow_change_objective!(allocation_model)
    # update_control_states! only rebuilds this if the allocation controlled nodes change
    add_flow_change!(allocation_model, p_independent)

    return allocation_model
end
