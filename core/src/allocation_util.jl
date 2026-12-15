is_active(allocation::Allocation) = allocation.config.experimental.allocation

function collect_primary_network_connections!(
        allocation::Allocation,
        graph::MetaGraph,
        pump::Pump,
        outlet::Outlet,
    )::Nothing
    errors = false

    for subnetwork_id in allocation.subnetwork_ids
        is_primary_network(subnetwork_id) && continue
        primary_network_connections_subnetwork = Tuple{NodeID, NodeID}[]

        for node_id in graph[].node_ids[subnetwork_id]
            for upstream_id in inflow_ids(graph, node_id)
                upstream_node_subnetwork_id = graph[upstream_id].subnetwork_id
                if (upstream_id.is_routed || node_id.is_routed) &&
                        upstream_node_subnetwork_id != subnetwork_id
                    @error "Junction nodes at the boundary between subnetworks are not supported." upstream_id node_id
                    errors = true
                elseif is_primary_network(upstream_node_subnetwork_id)
                    if upstream_id.type ∈ (NodeType.Pump, NodeType.Outlet)
                        push!(
                            primary_network_connections_subnetwork,
                            (upstream_id, node_id),
                        )
                        # the node must be allocation controlled
                        allocation_controlled = if upstream_id.type == NodeType.Pump
                            pump.allocation_controlled[upstream_id.idx]
                        else
                            outlet.allocation_controlled[upstream_id.idx]
                        end
                        if !allocation_controlled
                            @error "This node connects the primary network to a secondary network without allocation_controlled set to true, which is not allowed." upstream_id subnetwork_id
                            errors = true
                        end
                    else
                        @error "This node connects the primary network to a secondary network but is not an outlet or pump, which is not allowed." upstream_id subnetwork_id
                        errors = true
                    end
                elseif upstream_node_subnetwork_id != subnetwork_id
                    @error "This node connects two secondary networks, which is not allowed." upstream_id subnetwork_id upstream_node_subnetwork_id
                    errors = true
                end
            end
        end

        allocation.primary_network_connections[subnetwork_id] =
            primary_network_connections_subnetwork
    end

    # Flow from a secondary network into the primary network is not supported, which includes Junction nodes
    # at this boundary
    for node_id in get(graph[].node_ids, Int32(1), ())
        for upstream_id in inflow_ids(graph, node_id)
            if !is_primary_network(graph[upstream_id].subnetwork_id)
                if upstream_id.is_routed || node_id.is_routed
                    @error "Junction nodes at the boundary between subnetworks are not supported." upstream_id node_id
                else
                    @error "This node flows from a secondary network into the primary network, which is not allowed." upstream_id node_id
                end
                errors = true
            end
        end
    end

    errors &&
        error("Errors detected in connections between primary network and secondary networks.")

    return nothing
end

"""
The fraction of the outflow of a node that flows over a link. This is the fraction of the link if it
leaves a Junction node, otherwise the node has a single outflow link.
"""
function outflow_link_fraction(junction::Junction, link::Tuple{NodeID, NodeID})::Float64
    from_id = link[1]
    from_id.is_routed || return 1.0
    link_idx = findfirst(link_metadata -> link_metadata.link == link, junction.outflow_links[from_id.idx])
    return junction.fraction[from_id.idx][link_idx]
end

function ScalingFactors(
        p_independent::ParametersIndependent,
        subnetwork_id::Int32,
    )
    (; basin, graph) = p_independent
    max_storages = [
        basin.storage_to_level[node_id.idx].t[end] for
            node_id in basin.node_id if graph[node_id].subnetwork_id == subnetwork_id
    ]
    # The problem is scaled by the Basin storages of the subnetwork. A subnetwork without
    # a Basin is scaled by its boundary flows and demands instead, see `update_scaling!`.
    isempty(max_storages) && return ScalingFactors()
    return ScalingFactors(; mean_half_storage = sum(max_storages) / (2 * length(max_storages)))
end

"""
The order of magnitude (power of 10) of the geometric mean of the nonzero FlowBoundary flow
rates and UserDemand and FlowDemand demands in the subnetwork, as a typical flow rate for a
subnetwork without a Basin. Unlike the arithmetic mean, the geometric mean is not dominated
by a single large value, like a demand that is much larger than the available flow.
Like in the optimization, the FlowBoundary flow rates are read at the intervention time
`t_known` and the demands at the start of the allocation timestep `t`.
Returns `nothing` if all of these are zero or there are none. `flows` is a buffer for the flows.
"""
function typical_boundary_flow(
        p_independent::ParametersIndependent,
        node_ids_in_subnetwork::NodeIDsInSubnetwork,
        flows::Vector{Float64},
        t::Float64,
        t_known::Float64,
    )::Union{Float64, Nothing}
    (; flow_boundary, user_demand, flow_demand, allocation) = p_independent
    (; flow_boundary_ids_subnetwork, user_demand_ids_subnetwork, flow_demand_ids_subnetwork) =
        node_ids_in_subnetwork
    empty!(flows)
    for node_id in flow_boundary_ids_subnetwork
        push!(flows, boundary_flow_rate(flow_boundary, node_id.idx, t_known))
    end
    for demand_priority_idx in eachindex(allocation.demand_priorities_all)
        for node_id in user_demand_ids_subnetwork
            user_demand.has_demand_priority[node_id.idx, demand_priority_idx] || continue
            push!(flows, get_demand(user_demand, node_id, demand_priority_idx, t))
        end
        for node_id in flow_demand_ids_subnetwork
            flow_demand.has_demand_priority[node_id.idx, demand_priority_idx] || continue
            push!(flows, flow_demand.demand_interpolation[node_id.idx][demand_priority_idx](t))
        end
    end
    filter!(q -> isfinite(q) && !iszero(q), flows)
    return isempty(flows) ? nothing : exp10(round(sum(log10 ∘ abs, flows) / length(flows)))
end

function update_scaling!(p::Parameters, t::Float64, Δt::Float64, t_known::Float64)
    (; p_independent, current_basin_properties) = p
    (; allocation_models) = p_independent.allocation
    (; current_storage) = current_basin_properties
    for allocation_model in allocation_models
        (; node_ids_in_subnetwork, scaling, boundary_flows) = allocation_model
        (; basin_ids_subnetwork) = node_ids_in_subnetwork

        if isempty(basin_ids_subnetwork)
            # Without a Basin the storage scale is not used, so scale by the flows. If these
            # are all zero, keep the previous scaling.
            flow = typical_boundary_flow(p_independent, node_ids_in_subnetwork, boundary_flows, t, t_known)
            isnothing(flow) || (scaling.flow = flow)
            scaling.storage = scaling.flow * Δt
        else
            storage_sum = sum(current_storage[id.idx] for id in basin_ids_subnetwork)
            scaling.storage =
                (scaling.mean_half_storage + storage_sum / length(basin_ids_subnetwork)) / 2
            scaling.flow = scaling.storage / Δt
        end
    end
    return
end

# Custom iterator to iterate over the demand priorities for which a particular node has a demand
struct DemandPriorityIterator{V}
    node_id::NodeID
    demand_priorities_all::Vector{Int32}
    has_demand_priority::V
end

# Demand priorities for demand node
function DemandPriorityIterator(node_id::NodeID, p_independent::ParametersIndependent)
    (; user_demand, flow_demand, level_demand) = p_independent

    external_demand_id = get_external_demand_id(p_independent, node_id)

    has_demand_priority = if node_id.type == NodeType.UserDemand
        view(user_demand.has_demand_priority, node_id.idx, :)
    elseif !isnothing(external_demand_id) && external_demand_id.type == NodeType.FlowDemand
        view(flow_demand.has_demand_priority, external_demand_id.idx, :)
    elseif !isnothing(external_demand_id) && external_demand_id.type == NodeType.LevelDemand
        view(level_demand.has_demand_priority, external_demand_id.idx, :)
    else
        error("Cannot iterate over the demand priorities of $node_id.")
    end

    return DemandPriorityIterator(
        node_id,
        p_independent.allocation.demand_priorities_all,
        has_demand_priority,
    )
end

# Demand priorities for secondary network
function DemandPriorityIterator(
        link::Tuple{NodeID, NodeID},
        p_independent::ParametersIndependent,
    )
    (; allocation_models, primary_network_connections, demand_priorities_all) =
        p_independent.allocation

    for allocation_model in allocation_models
        # The primary network has no connections to a primary network
        if link in get(primary_network_connections, allocation_model.subnetwork_id, ())
            return DemandPriorityIterator(
                link[2],
                demand_priorities_all,
                allocation_model.has_demand_priority,
            )
        end
    end
    return
end

function Base.iterate(
        demand_priority_iterator::DemandPriorityIterator,
        demand_priority_idx = 1,
    )
    (; demand_priorities_all, has_demand_priority) = demand_priority_iterator

    while demand_priority_idx ≤ length(demand_priorities_all)
        if has_demand_priority[demand_priority_idx]
            return demand_priorities_all[demand_priority_idx], demand_priority_idx + 1
        end
        demand_priority_idx += 1
    end

    return nothing
end

# This method should only be used in initialization because it does a graph lookup
function get_external_demand_id(graph::MetaGraph, node_id::NodeID)::Union{NodeID, Nothing}
    node_type =
        (node_id.is_basin) ? NodeType.LevelDemand : NodeType.FlowDemand

    control_inneighbors = inneighbor_labels_type(graph, node_id, LinkType.control)
    for id in control_inneighbors
        if id.type == node_type
            return id
        end
    end
    return nothing
end

function get_external_demand_id(p_independent, node_id::NodeID)::Union{NodeID, Nothing}
    (; basin, tabulated_rating_curve, linear_resistance, manning_resistance, pump, outlet) =
        p_independent

    external_demand_id = if node_id.is_basin
        basin.level_demand_id[node_id.idx]
    elseif node_id.type == NodeType.TabulatedRatingCurve
        tabulated_rating_curve.flow_demand_id[node_id.idx]
    elseif node_id.type == NodeType.LinearResistance
        linear_resistance.flow_demand_id[node_id.idx]
    elseif node_id.type == NodeType.ManningResistance
        manning_resistance.flow_demand_id[node_id.idx]
    elseif node_id.type == NodeType.Pump
        pump.flow_demand_id[node_id.idx]
    elseif node_id.type == NodeType.Outlet
        outlet.flow_demand_id[node_id.idx]
    else
        return nothing
    end

    return iszero(external_demand_id.idx) ? nothing : external_demand_id
end

function has_external_demand(
        node::AbstractParameterNode,
        node_id::NodeID,
    )::Tuple{Bool, NodeID}
    demand_id = if node isa Basin
        level_demand_id = node.level_demand_id[node_id.idx]
        return !iszero(level_demand_id.idx), level_demand_id
    elseif hasfield(typeof(node), :flow_demand_id)
        node.flow_demand_id[node_id.idx]
    else
        NodeID(NodeType.LevelDemand, 0, 0)
    end
    return !iszero(demand_id.idx), demand_id
end

function update_storage_prev!(p::Parameters)::Nothing
    (; p_independent, current_basin_properties) = p
    (; current_storage) = current_basin_properties
    (; storage_prev) = p_independent.level_demand

    for node_id in keys(storage_prev)
        storage_prev[node_id] = current_storage[node_id.idx]
    end

    return nothing
end

"""
Time integrals over an intervention interval of the allocation results that are passed to
the physical layer.
"""
struct AllocationResultSum
    user_demand_allocated::Matrix{Float64}
    user_demand_inflow_link_allocated::Vector{Vector{Float64}}
    pump_flow_rate::Vector{Float64}
    outlet_flow_rate::Vector{Float64}
    tabulated_rating_curve_flow_rate::Vector{Float64}
end

function AllocationResultSum(p_independent::ParametersIndependent)
    (; user_demand, pump, outlet, tabulated_rating_curve) = p_independent
    return AllocationResultSum(
        zero(user_demand.allocated),
        zero.(user_demand.inflow_link_allocated),
        zeros(length(pump.node_id)),
        zeros(length(outlet.node_id)),
        zeros(length(tabulated_rating_curve.node_id)),
    )
end

function add_allocation_results!(
        result_sum::AllocationResultSum,
        p_independent::ParametersIndependent,
        Δt::Float64,
    )::Nothing
    (; user_demand, pump, outlet, tabulated_rating_curve) = p_independent
    @. result_sum.user_demand_allocated += Δt * user_demand.allocated
    for (link_sum, link_allocated) in
        zip(result_sum.user_demand_inflow_link_allocated, user_demand.inflow_link_allocated)
        @. link_sum += Δt * link_allocated
    end
    for (node, flow_rate_sum) in (
            (pump, result_sum.pump_flow_rate),
            (outlet, result_sum.outlet_flow_rate),
            (tabulated_rating_curve, result_sum.tabulated_rating_curve_flow_rate),
        )
        for i in eachindex(flow_rate_sum)
            node.allocation_controlled[i] && (flow_rate_sum[i] += Δt * node.flow_rate[i])
        end
    end
    return nothing
end

"""
Pass the time-averaged allocation results over an intervention interval to the physical layer.
"""
function set_allocation_results!(
        p_independent::ParametersIndependent,
        result_sum::AllocationResultSum,
        Δt::Float64,
    )::Nothing
    (; user_demand, pump, outlet, tabulated_rating_curve) = p_independent
    @. user_demand.allocated = result_sum.user_demand_allocated / Δt
    for (link_allocated, link_sum) in
        zip(user_demand.inflow_link_allocated, result_sum.user_demand_inflow_link_allocated)
        @. link_allocated = link_sum / Δt
    end
    for (node, flow_rate_sum) in (
            (pump, result_sum.pump_flow_rate),
            (outlet, result_sum.outlet_flow_rate),
            (tabulated_rating_curve, result_sum.tabulated_rating_curve_flow_rate),
        )
        for i in eachindex(flow_rate_sum)
            node.allocation_controlled[i] && (node.flow_rate[i] = flow_rate_sum[i] / Δt)
        end
    end
    return nothing
end

function copy_basin_properties!(
        destination::CurrentBasinProperties,
        source::CurrentBasinProperties,
    )::Nothing
    for name in (
            :storage_prev_call,
            :current_storage,
            :current_level,
            :current_area,
            :current_low_storage_factor,
        )
        destination_vector = getfield(destination, name)
        source_vector = getfield(source, name)
        resize!(destination_vector, length(source_vector))
        copyto!(destination_vector, source_vector)
    end
    return nothing
end

"""
Set the Basin levels, areas and low storage factors in the cache from its storages.
"""
function set_basin_properties!(p::Parameters)::Nothing
    (; basin) = p.p_independent
    (;
        storage_prev_call,
        current_storage,
        current_level,
        current_area,
        current_low_storage_factor,
    ) = p.current_basin_properties
    for (i, s) in enumerate(current_storage)
        current_low_storage_factor[i] = low_storage_factor(s, basin, i)
        current_level[i] = get_level_from_storage(basin, i, s)
        current_area[i] = basin.level_to_area[i](current_level[i])
        storage_prev_call[i] = s
    end
    return nothing
end

record_key(datum::DemandRecordDatum) =
    (datum.subnetwork_id, datum.node_id, datum.demand_priority)
record_key(datum::FlowRecordDatum) =
    (datum.link_id, datum.from_node_id, datum.to_node_id, datum.subnetwork_id)
record_key(datum::AllocationControlRecordDatum) = (datum.node_type, datum.node_id)

"""
Replace the records of all allocation timesteps in an intervention interval from `t_start` to
`t_end` by their time-weighted average, at time `t_start`. The records of the interval are
those after the first `n_before` records.
"""
function average_records!(
        records::Vector{T},
        n_before::Int,
        t_start::Float64,
        t_end::Float64,
    )::Nothing where {T}
    interval_records = records[(n_before + 1):end]
    isempty(interval_records) && return nothing
    resize!(records, n_before)

    times = sort!(unique(datum.time for datum in interval_records))
    durations = Dict{Float64, Float64}(zip(times, diff([times; t_end])))
    groups = OrderedDict{typeof(record_key(first(interval_records))), Vector{T}}()
    for datum in interval_records
        push!(get!(groups, record_key(datum), T[]), datum)
    end
    for group in values(groups)
        push!(records, average_record(group, durations, t_start, t_end - t_start))
    end
    return nothing
end

function average_record(
        group::Vector{DemandRecordDatum},
        durations::Dict{Float64, Float64},
        t_start::Float64,
        Δt::Float64,
    )::DemandRecordDatum
    datum = first(group)
    mean(f) = sum(durations[d.time] * f(d) for d in group) / Δt
    return DemandRecordDatum(
        t_start,
        datum.subnetwork_id,
        datum.node_type,
        datum.node_id,
        datum.demand_priority,
        mean(d -> d.demand),
        mean(d -> d.allocated),
        # The supplied flow is only known at the start of the interval
        datum.supplied,
    )
end

function average_record(
        group::Vector{FlowRecordDatum},
        durations::Dict{Float64, Float64},
        t_start::Float64,
        Δt::Float64,
    )::FlowRecordDatum
    datum = first(group)
    return FlowRecordDatum(
        t_start,
        datum.link_id,
        datum.from_node_type,
        datum.from_node_id,
        datum.to_node_type,
        datum.to_node_id,
        datum.subnetwork_id,
        sum(durations[d.time] * d.flow_rate for d in group) / Δt,
        any(d -> d.lower_bound_hit, group),
        any(d -> d.upper_bound_hit, group),
    )
end

function average_record(
        group::Vector{AllocationControlRecordDatum},
        durations::Dict{Float64, Float64},
        t_start::Float64,
        Δt::Float64,
    )::AllocationControlRecordDatum
    datum = first(group)
    return AllocationControlRecordDatum(
        t_start,
        datum.node_id,
        datum.node_type,
        sum(durations[d.time] * d.flow_rate for d in group) / Δt,
    )
end

"""
The level reduction factor that the physical layer applies to the flow of a Pump or Outlet,
see `pump_or_outlet_flow`, for allocation. It is held constant over the allocation timestep,
which keeps the problem linear. Allocation passes the end of the timestep as `t`: like in the
linearized connector rows, LevelBoundary levels are read there, while `get_level` gives the
Basin levels at the start of the timestep.
"""
function level_reduction_factor(
        node::Union{Pump, Outlet},
        node_id::NodeID,
        p::Parameters,
        t::Float64,
    )::Float64
    (; level_difference_threshold) = p.p_independent
    inflow_id = node.inflow_link[node_id.idx].link[1]
    downstream_id = node.downstream_level_id[node_id.idx]
    # Outside of automatic differentiation get_level ignores the storage argument
    src_level = get_level(0.0, p, inflow_id, t)
    dst_level = get_level(0.0, p, downstream_id, t)

    return level_reduction_factor(
        node,
        src_level,
        dst_level,
        node.min_upstream_level[node_id.idx](t),
        node.max_downstream_level[node_id.idx](t),
        level_difference_threshold,
    )
end

"""
The level reduction factor of a TabulatedRatingCurve for allocation, see
`tabulated_rating_curve_flow`. Like for a Pump or Outlet it is held constant over the
allocation timestep, with the Basin levels at its start and the LevelBoundary levels at its
end `t`.
"""
function level_reduction_factor(
        tabulated_rating_curve::TabulatedRatingCurve,
        node_id::NodeID,
        p::Parameters,
        t::Float64,
    )::Float64
    (; level_difference_threshold) = p.p_independent
    inflow_id = tabulated_rating_curve.inflow_link[node_id.idx].link[1]
    downstream_id = tabulated_rating_curve.downstream_level_id[node_id.idx]
    # Outside of automatic differentiation get_level ignores the storage argument
    src_level = get_level(0.0, p, inflow_id, t)
    dst_level = get_level(0.0, p, downstream_id, t)
    return level_reduction_factor(
        tabulated_rating_curve,
        node_id,
        src_level,
        dst_level,
        level_difference_threshold,
    )
end
