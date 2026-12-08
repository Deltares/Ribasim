"Relative difference between the largest and smallest weight in the flow change objective"
const FLOW_CHANGE_WEIGHT_SPREAD = 1.0e-2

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
    (; graph, allocation) = p_independent
    node_ids_in_subnetwork = NodeIDsInSubnetwork(p_independent, subnetwork_id)
    scaling = ScalingFactors(p_independent, subnetwork_id)
    has_demand_priority =
        has_demand_priority_subnetwork(p_independent, node_ids_in_subnetwork)

    # The demand of a secondary network from the primary network, per inlet and demand priority
    secondary_network_demand = OrderedDict{Tuple{NodeID, NodeID}, Vector{Float64}}()
    if !is_primary_network(subnetwork_id)
        n_priorities = length(allocation.demand_priorities_all)
        for link in allocation.primary_network_connections[subnetwork_id]
            secondary_network_demand[link] = zeros(n_priorities)
        end
    end

    # The flow links with a node in the subnetwork, sorted for a deterministic LP
    node_ids_subnetwork = graph[].node_ids[subnetwork_id]
    flow_links_subnetwork = Vector{Tuple{NodeID, NodeID}}()
    for link_metadata in sort!(collect(values(graph.edge_data)))
        (; type, link) = link_metadata
        if (type == LinkType.flow) &&
                ((link[1] ∈ node_ids_subnetwork) || (link[2] ∈ node_ids_subnetwork))
            push!(flow_links_subnetwork, link)
        end
    end

    # The forcing volumes of the Basins over the coming allocation timestep
    (; basin_ids_subnetwork, user_demand_ids_subnetwork, flow_demand_ids_subnetwork) =
        node_ids_in_subnetwork
    explicit_positive_forcing_volume = OrderedDict(id => 0.0 for id in basin_ids_subnetwork)
    implicit_negative_forcing_volume = OrderedDict(id => 0.0 for id in basin_ids_subnetwork)

    # The links for which the supplied volume is required for the output
    (; user_demand, flow_demand) = p_independent
    cumulative_supplied_volume = OrderedDict{Tuple{NodeID, NodeID}, Float64}()
    for node_id in user_demand_ids_subnetwork, link_metadata in user_demand.inflow_links[node_id.idx]
        cumulative_supplied_volume[link_metadata.link] = 0.0
    end
    for node_id in flow_demand_ids_subnetwork
        cumulative_supplied_volume[flow_demand.inflow_link[node_id.idx].link] = 0.0
    end

    return AllocationModel(;
        subnetwork_id,
        node_ids_in_subnetwork,
        scaling,
        has_demand_priority,
        explicit_positive_forcing_volume,
        implicit_negative_forcing_volume,
        cumulative_supplied_volume,
        secondary_network_demand,
        flow_links_subnetwork,
    )
end
