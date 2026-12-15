@testitem "Allocation objectives" begin
    using Ribasim: NodeID, AllocationObjectiveType, AllocationLPColumnBlock, allocation_lp_column

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/minimal_subnetwork/ribasim.toml")
    @test ispath(toml_path)

    model = Ribasim.run(toml_path)
    @test success(model)
    (; p_independent) = model.integrator.p
    lp = only(p_independent.allocation.allocation_models)
    (; stages) = lp
    block_columns(block) = collect(lp.column_axes[Ribasim.allocation_lp_block_index(block)])
    user_demand_ids = [NodeID(:UserDemand, i, p_independent) for i in (5, 6)]

    # The low storage factors come first, all with the same weight
    @test stages[1].type == AllocationObjectiveType.low_storage_factor
    @test sort(stages[1].columns) == block_columns(AllocationLPColumnBlock.low_storage_factor)
    @test allequal(stages[1].coefficients)

    # The demands of priority 1 take two stages: the errors and then their spread
    @test stages[2].type == stages[3].type == AllocationObjectiveType.demand_flow
    @test Set(stages[2].columns) == Set(
        allocation_lp_column(lp, AllocationLPColumnBlock.user_demand_error_first, (id, Int32(1))) for
            id in user_demand_ids
    )
    @test Set(stages[3].columns) == Set(
        allocation_lp_column(lp, AllocationLPColumnBlock.user_demand_error_second, (id, Int32(1))) for
            id in user_demand_ids
    )
end

@testitem "Allocation level control" begin
    using Ribasim: NodeID, seconds_since
    using DataFrames: DataFrame
    using DataInterpolations: LinearInterpolation, integral

    toml_path = normpath(@__DIR__, "../../generated_testmodels/level_demand/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.Model(toml_path)
    (; p_independent) = model.integrator.p
    (; user_demand, graph, allocation, basin, level_demand, flow_boundary) = p_independent
    allocation_model = allocation.allocation_models[1]

    Ribasim.solve!(model)

    storage = Ribasim.get_storages_and_levels(model).storage[1, :]
    t = Ribasim.tsaves(model)

    d = user_demand.demand_interpolation[1][2](0)
    ϕ = 1.0e-3 # precipitation
    q = flow_boundary.flow_rate[1](0)
    A = Ribasim.basin_areas(basin, 1)[1]
    l_max = level_demand.max_level[1][1](0)
    min_storage = 1.0e3
    (; saveat) = model.config.solver

    # In this section the Basin leaves no supply for the UserDemand
    stage_1 = t .≤ 2saveat
    u_stage_1(τ) = storage[1] + (q + ϕ) * τ
    @test storage[stage_1] ≈ u_stage_1.(t[stage_1]) rtol = 1.0e-10

    # In this section the Basin gets exactly what it needs to get to the target min
    # level of 1 m (equivalent to 1000 m^3)
    stage_2 = 2saveat .≤ t .≤ 3saveat
    u_stage_2(τ) =
        (3saveat - τ) / saveat * u_stage_1(2saveat) +
        min_storage * (τ - 2saveat) / saveat
    @test storage[stage_2] ≈ u_stage_2.(t[stage_2]) rtol = 1.0e-10

    # In this section (and following sections) the basin has no longer a (positive) demand,
    # since precipitation provides enough water to get the basin to its target level
    # The FlowBoundary flow gets fully allocated to the UserDemand
    stage_3 = 3saveat .≤ t .≤ 15saveat
    stage_3_start_idx = findfirst(stage_3)
    u_stage_3(τ) = min_storage + (ϕ + q - d) * (τ - t[stage_3_start_idx])
    @test storage[stage_3] ≈ u_stage_3.(t[stage_3]) rtol = 1.0e-10

    # At the start of this section precipitation stops, and so the UserDemand
    # partly uses surplus water from the basin to fulfill its demand
    stage_4 = 15saveat .≤ t .≤ 27saveat
    stage_4_start_idx = findfirst(stage_4)
    u_stage_4(τ) = storage[stage_4_start_idx] + (q - d) * (τ - t[stage_4_start_idx])
    @test storage[stage_4] ≈ u_stage_4.(t[stage_4]) rtol = 1.0e-10

    # From this point the basin is in a dynamical equilibrium,
    # since the basin has no supply so the UserDemand abstracts precisely
    # the flow from the level boundary
    stage_5 = 27saveat .<= t
    stage_5_start_idx = findfirst(stage_5)
    u_stage_5(τ) = min_storage
    @test storage[stage_5] ≈ u_stage_5.(t[stage_5]) rtol = 1.0e-10

    # Isolated LevelDemand + Basin pair to test optional min_level
    lp = allocation.allocation_models[2]
    basin_id = NodeID(:Basin, 7, p_independent)
    @test iszero(Ribasim.allocation_lp_value(lp, Ribasim.AllocationLPColumnBlock.basin_storage_change, basin_id))

    # Supplied level demand
    allocation_table = Ribasim.allocation_data(model) |> DataFrame
    filter!(:demand_priority => ==(1), allocation_table)
    df_basin_2 = allocation_table[allocation_table.node_id .== 2, :]
    itp_basin_2 = LinearInterpolation(storage, t)
    supplied_numeric =
        diff(itp_basin_2.(seconds_since.(df_basin_2.time, model.config.starttime))) /
        saveat
    @test all(isapprox.(supplied_numeric, df_basin_2.supplied[1:(end - 1)], atol = 1.0e-10))

    # Supplied user demand
    flow_table = DataFrame(Ribasim.flow_data(model))
    flow_table_user_3 = flow_table[flow_table.link_id .== 2, :]
    itp_user_3 = LinearInterpolation(
        flow_table_user_3.flow_rate,
        Ribasim.seconds_since.(flow_table_user_3.time, model.config.starttime),
    )
    df_user_3 = allocation_table[
        (allocation_table.node_id .== 3) .&& (allocation_table.demand_priority .== 2),
        :,
    ]
    supplied_numeric =
        diff(
        integral.(
            Ref(itp_user_3),
            seconds_since.(df_user_3.time, model.config.starttime),
        ),
    ) ./ saveat
    @test all(isapprox.(supplied_numeric[3:end], df_user_3.supplied[4:end], atol = 1.0e-3))
end

@testitem "Flow demand" setup = [Teamcity] begin
    using DataFrames: DataFrame
    using Tables.DataAPI: nrow
    using NCDatasets: NCDataset
    import Tables
    using Dates: DateTime

    toml_path = normpath(@__DIR__, "../../generated_testmodels/flow_demand/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    allocation_table = DataFrame(Ribasim.allocation_data(model))
    df_rating_curve_2 = filter(
        [:node_id, :demand_priority] => (id, prio) -> (id == 2) && (prio == 2),
        allocation_table,
    )
    @test all(≈(0.002), df_rating_curve_2.demand)
    @test all(≈(0.002), df_rating_curve_2.supplied[2:end])

    @testset "Results" begin
        allocation_path = normpath(dirname(toml_path), "results/allocation.nc")
        allocation_flow_path = normpath(dirname(toml_path), "results/allocation_flow.nc")
        allocation_control_path =
            normpath(dirname(toml_path), "results/allocation_control.nc")

        # Test that main result files exist
        @test isfile(allocation_path)
        @test isfile(allocation_flow_path)
        # allocation_control may not be created if there's no data

        # Read NetCDF files and convert to table format for schema validation
        NCDataset(allocation_path) do ds
            @test "time" in keys(ds)
            @test "subnetwork_id" in keys(ds)
            @test "node_type" in keys(ds)
            @test "node_id" in keys(ds)
            @test "demand_priority" in keys(ds)
            @test "demand" in keys(ds)
            @test "allocated" in keys(ds)
            @test "supplied" in keys(ds)
            @test length(ds["time"]) > 0
        end

        NCDataset(allocation_flow_path) do ds
            @test "time" in keys(ds)
            @test "link_id" in keys(ds)
            @test "from_node_type" in keys(ds)
            @test "from_node_id" in keys(ds)
            @test "to_node_type" in keys(ds)
            @test "to_node_id" in keys(ds)
            @test "subnetwork_id" in keys(ds)
            @test "flow_rate" in keys(ds)
            @test "lower_bound_hit" in keys(ds)
            @test "upper_bound_hit" in keys(ds)
            @test length(ds["time"]) > 0
        end

        # Test allocation_control if it exists (may be empty for models without control)
        if isfile(allocation_control_path)
            NCDataset(allocation_control_path) do ds
                @test "time" in keys(ds)
                @test "node_id" in keys(ds)
                @test "node_type" in keys(ds)
                @test "flow_rate" in keys(ds)
            end
        end
    end
end

@testitem "Equal fraction allocation" begin
    using Ribasim: NodeID, NodeType
    using StructArrays: StructVector
    using DataFrames: DataFrame

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/fair_distribution/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    (; user_demand) = model.integrator.p.p_independent
    @test all(≈(0.5), user_demand.allocated ./ user_demand.demand)
end

@testitem "cyclic_demand" begin
    using DataInterpolations.ExtrapolationType: Periodic

    toml_path = normpath(@__DIR__, "../../generated_testmodels/cyclic_demand/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    (; level_demand, user_demand, flow_demand) = model.integrator.p.p_independent

    function test_extrapolation(itp)
        @test itp.extrapolation_left == Periodic
        @test itp.extrapolation_right == Periodic
    end

    test_extrapolation(level_demand.min_level[1][3])
    test_extrapolation(level_demand.max_level[1][3])
    test_extrapolation(flow_demand.demand_interpolation[1][2])
    test_extrapolation.(user_demand.demand_interpolation[1][1:2])
end

@testitem "UserDemand min_level in allocation" begin
    using DataFrames: DataFrame
    using Dates: DateTime

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/small_primary_secondary_network/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    # After the first two days the Basins are at the min_level of the UserDemand nodes,
    # so allocation should not allocate water that cannot be abstracted
    df = DataFrame(Ribasim.allocation_data(model))
    df = df[
        (df.node_type .== "UserDemand") .&& (df.time .>= DateTime(2020, 1, 3)) .&&
            .!isnan.(df.demand),
        :,
    ]
    @test !isempty(df)
    @test all(df.allocated .< 0.01)
    @test all(isapprox.(df.allocated, df.supplied; atol = 0.01))

    # A UserDemand at its min_level is still supplied through an allocation controlled inflow
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/user_demand_min_level/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)
    df = DataFrame(Ribasim.allocation_data(model))
    df = df[(df.node_type .== "UserDemand") .&& .!isnan.(df.demand), :]
    @test sort(unique(df.node_id)) == [4, 8]
    @test all(df.allocated .> 0.09)
    @test all(df.supplied .> 0.01)
end

@testitem "UserDemand max_flow_rate" setup = [ModelEdit] begin
    using DataFrames: DataFrame
    using Dates: DateTime
    using .ModelEdit: edited_model

    toml_path = normpath(
        @__DIR__, "../../generated_testmodels/user_demand_max_flow_rate/ribasim.toml"
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    # Both UserDemands have a demand of 1 m³/s at priorities 1 and 2 and a max_flow_rate of
    # 1.5 m³/s, so priority 1 is met and priority 2 gets the remaining 0.5 m³/s. The
    # max_flow_rate of UserDemand #3 drops to 0.5 m³/s on 2020-01-06, which allocation
    # already applies to the allocation timestep that ends there, as for a Pump.
    df = DataFrame(Ribasim.allocation_data(model))
    filter!(:node_type => ==("UserDemand"), df)
    capacity = @. ifelse(df.node_id == 3 && df.time >= DateTime(2020, 1, 5), 0.5, 1.5)
    @test all(==(1.0), df.demand)
    @test df.allocated ≈
        @. ifelse(df.demand_priority == 1, min(capacity, 1.0), max(capacity - 1.0, 0.0))
    @test df.supplied ≈ capacity

    flow = DataFrame(Ribasim.flow_data(model))
    filter!(:from_node_id => ==(1), flow)
    @test flow.flow_rate ≈
        @. ifelse(flow.to_node_id == 3 && flow.time >= DateTime(2020, 1, 5), 0.5, 1.5)

    # Without allocation the physical layer caps the abstraction at the max_flow_rate
    model = Ribasim.run(Ribasim.Config(toml_path; experimental_allocation = false))
    @test success(model)
    flow = DataFrame(Ribasim.flow_data(model))
    filter!(:from_node_id => ==(1), flow)
    @test flow.flow_rate ≈
        @. ifelse(flow.to_node_id == 3 && flow.time >= DateTime(2020, 1, 6), 0.5, 1.5)

    # A model without the max_flow_rate column has no limit, which gives the same results as
    # a max_flow_rate that is never reached
    function results(statements...)
        model = Ribasim.run(edited_model("user_demand_max_flow_rate", statements...))
        @test success(model)
        return DataFrame(Ribasim.allocation_data(model)), DataFrame(Ribasim.flow_data(model))
    end
    tables = ("static", "time")
    allocation_without, flow_without =
        results(("ALTER TABLE \"UserDemand / $table\" DROP COLUMN max_flow_rate" for table in tables)...)
    allocation_large, flow_large =
        results(("UPDATE \"UserDemand / $table\" SET max_flow_rate = 3.0" for table in tables)...)
    @test isequal(allocation_without, allocation_large)
    @test isequal(flow_without, flow_large)
    filter!(:node_type => ==("UserDemand"), allocation_without)
    @test allocation_without.allocated ≈ allocation_without.demand
end

@testitem "Secondary network demand per demand priority" setup = [ModelEdit] begin
    import BasicModelInterface as BMI
    using .ModelEdit: edited_model

    # The secondary network has a LevelDemand at priority 1 and a UserDemand at priority 3, the
    # primary network a UserDemand at priority 2. The LevelDemand alone takes the full capacity
    # of the inlet, so nothing is left to demand at priority 3.
    toml_path = edited_model(
        "small_primary_secondary_network",
        """UPDATE "UserDemand / static" SET demand_priority = 3, demand = 0.002 WHERE node_id = 6""",
        """UPDATE "UserDemand / static" SET demand = 0.001 WHERE node_id = 3""",
        """UPDATE "Basin / state" SET level = 0.45 WHERE node_id = 5""",
    )
    model = Ribasim.Model(toml_path)
    BMI.update_until(model, 100.0)
    secondary_model = only(
        filter(m -> m.subnetwork_id == 2, model.integrator.p.p_independent.allocation.allocation_models),
    )
    demand = secondary_model.secondary_network_demand
    # The demands of the priorities add up to the flow through the inlet, at most its capacity
    @test demand[1, 1] ≈ 1.0
    @test demand[1, 2] == 0.0
    @test abs(demand[1, 3]) < 1.0e-9
end

@testitem "Low storage factor only prevents negative storage" begin
    import BasicModelInterface as BMI

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/allocation_training/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.Model(toml_path)
    # Around day 103 the reservoir is below its LevelDemand min_level, which the demand
    # objectives could otherwise try to meet by lowering the low storage factors.
    # Step per day, since each update_until call is an intervention time.
    for day in 1:103
        BMI.update_until(model, day * 86400.0)
    end
    (; allocation, basin) = model.integrator.p.p_independent
    (; current_storage) = allocation.current_basin_properties

    # A low storage factor below 1 is only needed when the Basin runs empty
    block = Ribasim.AllocationLPColumnBlock.low_storage_factor
    for lp in allocation.allocation_models, key in Ribasim.allocation_lp_keys(lp, block)
        basin_id = key.node
        @test Ribasim.allocation_lp_value(lp, block, key) ≈ 1 ||
            current_storage[basin_id.idx] ≤ basin.low_storage_threshold[basin_id.idx]
    end
end

@testitem "drain surplus" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/drain_surplus/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)

    basin_table = Ribasim.basin_data(model)
    @test basin_table.level[1] == 10.0
    @test all(h -> isapprox(h, 5.0; rtol = 1.0e-5), basin_table.level[7:end])

    allocation_control_table = Ribasim.allocation_control_data(model)
    @test all(q -> isapprox(q, 1.0e-3; rtol = 1.0e-5), allocation_control_table.flow_rate[1:5])
end

@testitem "multi priority flow demand" begin
    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/multi_priority_flow_demand/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
end

@testitem "FlowDemand without allocation" begin
    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/allocation_off_flow_demand/ribasim.toml",
    )
    @test ispath(toml_path)

    model = Ribasim.run(toml_path)
    @test success(model)

    flow = Ribasim.flow_data(model).flow_rate
    @test !isempty(flow)
    @test all(q -> isapprox(q, 1.0e-3; rtol = 1.0e-4), flow[1:100])
end

@testitem "Flow capacity bounds" begin
    import BasicModelInterface as BMI
    using Ribasim: NodeID, AllocationLPColumnBlock

    # UserDemand flows are bounded by the total demand of the UserDemand node,
    # for each of its inflow links as well as for its return flow link
    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/two_basin_user_demand/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.Model(toml_path)
    BMI.update(model)

    (; p_independent) = model.integrator.p
    (; allocation, user_demand, outlet) = p_independent
    allocation_model = only(allocation.allocation_models)
    lp = only(allocation.allocation_models)
    # The bounds from the allocation data, not those fixed by the hand-over between stages
    Ribasim.release_allocation_lp_fixed_bounds!(lp)
    flow_bounds(link) = Ribasim.get_allocation_lp_bounds(lp, (AllocationLPColumnBlock.flow, link))

    user_demand_id = NodeID(:UserDemand, 5, p_independent)
    total_demand = sum(
        last(Ribasim.get_allocation_lp_bounds(lp, (AllocationLPColumnBlock.user_demand_allocated, (user_demand_id, demand_priority)))) for demand_priority in Ribasim.DemandPriorityIterator(user_demand_id, p_independent)
    )
    for link_metadata in user_demand.inflow_links[user_demand_id.idx]
        lower, upper = flow_bounds(link_metadata.link)
        @test lower == 0
        @test upper ≈ total_demand
    end
    return_link = user_demand.outflow_link[user_demand_id.idx].link
    @test first(flow_bounds(return_link)) == 0
    @test last(flow_bounds(return_link)) ≈ total_demand

    # Outlet flows are bounded by the Outlet max_flow_rate
    outlet_id = NodeID(:Outlet, 7, p_independent)
    outlet_link = outlet.inflow_link[outlet_id.idx].link
    @test first(flow_bounds(outlet_link)) == 0
    @test last(flow_bounds(outlet_link)) ≈ outlet.max_flow_rate[outlet_id.idx](0.0)

    # Without allocation control the Outlet flow follows from its linearized flow-level
    # relation, whose reduction factors can bring it below min_flow_rate
    outlet.allocation_controlled[outlet_id.idx] = false
    outlet.min_flow_rate[outlet_id.idx].u .= 1.0e-3
    @test Ribasim.connector_flow_capacity_bounds(outlet_id, model.integrator.p, 0.0, 86400.0) ==
        (-Inf, Inf)

    # ManningResistance flows are only constrained by their linearized flow-level relation,
    # and Basin storage changes only by the storage that is available
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/polder_management/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.Model(toml_path)
    BMI.update(model)

    (; p_independent) = model.integrator.p
    (; allocation, manning_resistance) = p_independent
    lp = only(allocation.allocation_models)
    Ribasim.release_allocation_lp_fixed_bounds!(lp)

    manning_id = NodeID(:ManningResistance, 2, p_independent)
    manning_link = manning_resistance.inflow_link[manning_id.idx].link
    @test Ribasim.get_allocation_lp_bounds(lp, (AllocationLPColumnBlock.flow, manning_link)) ==
        (-Inf, Inf)

    for key in Ribasim.allocation_lp_keys(lp, AllocationLPColumnBlock.basin_storage_change)
        lower, upper =
            Ribasim.get_allocation_lp_bounds(lp, (AllocationLPColumnBlock.basin_storage_change, key))
        @test isfinite(lower)
        @test upper == Inf
    end

    # The level based reduction factors of the physical layer also limit the capacity of
    # allocation controlled Pumps and Outlets
    (; p) = model.integrator
    (; outlet, pump) = p_independent
    outlet_id = NodeID(:Outlet, 5, p_independent)
    max_flow_rate = outlet.max_flow_rate[outlet_id.idx](0.0)
    capacity() =
        Ribasim.connector_flow_capacity_bounds(outlet_id, p, 0.0, 86400.0)
    @test capacity() == (0.0, max_flow_rate)
    outlet.min_upstream_level[outlet_id.idx].u .= 10.0
    @test capacity() == (0.0, 0.0)
    outlet.min_upstream_level[outlet_id.idx].u .= -Inf
    outlet.max_downstream_level[outlet_id.idx].u .= -10.0
    @test capacity() == (0.0, 0.0)
    outlet.max_downstream_level[outlet_id.idx].u .= Inf
    @test capacity() == (0.0, max_flow_rate)

    # What is left of the capacity by the level limits is kept, unless it is negligible
    # compared to the capacity, which would make the problem infeasible
    upstream_id = outlet.inflow_link[outlet_id.idx].link[1]
    upstream_level = Ribasim.get_level(0.0, p, upstream_id, 0.0)
    (; level_difference_threshold) = p_independent
    factor() = Ribasim.level_reduction_factor(outlet, outlet_id, p, 0.0)
    outlet.min_upstream_level[outlet_id.idx].u .=
        upstream_level - 0.05 * level_difference_threshold
    @test 0 < factor() < 1
    @test capacity() == (0.0, factor() * max_flow_rate)
    # Also when what is left is below the absolute threshold, as the LP is in m³/s
    outlet.max_flow_rate[outlet_id.idx].u .= 1.0e-4
    @test factor() > Ribasim.MIN_CAPACITY_FRACTION
    @test factor() * 1.0e-4 < Ribasim.MIN_CAPACITY
    @test capacity() == (0.0, 0.0)
    outlet.max_flow_rate[outlet_id.idx].u .= max_flow_rate
    outlet.min_upstream_level[outlet_id.idx].u .=
        upstream_level - 1.0e-4 * level_difference_threshold
    @test 0 < factor() < Ribasim.MIN_CAPACITY_FRACTION
    @test capacity() == (0.0, 0.0)
    outlet.min_upstream_level[outlet_id.idx].u .= -Inf

    pump_id = NodeID(:Pump, 7, p_independent)
    pump.min_upstream_level[pump_id.idx].u .= 10.0
    @test Ribasim.connector_flow_capacity_bounds(pump_id, p, 0.0, 86400.0) ==
        (0.0, 0.0)

    # Like in the linearized connector rows, LevelBoundary levels are read at the end of the
    # allocation timestep, where the LevelBoundary downstream of Outlet #10 is above the Basin
    outlet_id = NodeID(:Outlet, 10, p_independent)
    basin_level = Ribasim.get_level(0.0, p, outlet.inflow_link[outlet_id.idx].link[1], 0.0)
    level_boundary_id = outlet.downstream_level_id[outlet_id.idx]
    p_independent.level_boundary.level[level_boundary_id.idx] = Ribasim.ConstantInterpolation(
        [basin_level - 1.0, basin_level + 1.0],
        [0.0, 43200.0];
        extrapolation = Ribasim.ConstantExtrapolation,
    )
    @test Ribasim.connector_flow_capacity_bounds(outlet_id, p, 0.0, 86400.0) ==
        (0.0, 0.0)
end

@testitem "Level reduction factors limit the capacity of allocation controlled nodes" begin
    import BasicModelInterface as BMI
    using Ribasim: NodeID

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/polder_management/ribasim.toml")
    model = Ribasim.Model(toml_path)
    BMI.update(model)

    (; p, t) = model.integrator
    (; outlet, level_difference_threshold) = p.p_independent
    outlet_id = NodeID(:Outlet, 5, p.p_independent)
    max_flow_rate = outlet.max_flow_rate[outlet_id.idx](t)

    # Halfway the range over which min_upstream_level reduces the flow the factor is 0.5
    upstream_id = outlet.inflow_link[outlet_id.idx].link[1]
    upstream_level = Ribasim.get_level(0.0, p, upstream_id, t)
    outlet.min_upstream_level[outlet_id.idx].u .=
        upstream_level - level_difference_threshold / 2
    @test Ribasim.level_reduction_factor(outlet, outlet_id, p, t) ≈ 0.5

    function flow(flow_rate)
        # Evaluate min_upstream_level again
        p.p_mutable.new_time_dependent_cache = true
        p.p_mutable.refresh_time_dependent_cache = true
        Ribasim.update_time_dependent_cache!(p, t)
        return Ribasim.pump_or_outlet_flow(
            outlet, outlet_id, 0.0, 0.0, p, t, flow_rate, p.time_dependent_cache.outlet
        )
    end

    # The capacity that allocation uses is realized in the physical layer,
    # and a flow rate below that capacity is not reduced
    @test flow(max_flow_rate) ≈ 0.5 * max_flow_rate
    @test flow(0.1 * max_flow_rate) ≈ 0.1 * max_flow_rate

    # Without allocation control the factor reduces the flow rate itself
    outlet.allocation_controlled[outlet_id.idx] = false
    @test flow(max_flow_rate) ≈ 0.5 * max_flow_rate
    @test flow(0.1 * max_flow_rate) ≈ 0.05 * max_flow_rate
end

@testitem "Allocation controlled node without capacity" begin
    using Ribasim: valid_allocation_flow_capacity

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/polder_management/ribasim.toml")
    model = Ribasim.Model(toml_path)
    (; pump, outlet) = model.integrator.p.p_independent

    @test valid_allocation_flow_capacity(pump)
    @test valid_allocation_flow_capacity(outlet)

    # Removing the capacity of an allocation controlled Pump invalidates the model
    pump_idx = findfirst(pump.allocation_controlled)
    pump.max_flow_rate[pump_idx].u .= Inf
    @test !valid_allocation_flow_capacity(pump)
end

@testitem "Allocation problem consistency" begin
    import BasicModelInterface as BMI

    # To update the reference files run `pixi run write-allocation-problems`
    include("../../utils/utils.jl")
    toml_paths = get_testmodels()
    failure_reasons = Dict{String, String}()
    # HiGHS writes the line endings of the platform, git checks out the reference files with LF
    read_lp(path) = replace(read(path, String), "\r\n" => "\n")

    for toml_path in toml_paths
        model_name = basename(dirname(toml_path))

        # The precompile workload models combine other test models
        if startswith(model_name, "invalid_") || startswith(model_name, "precompile_workload")
            continue
        end

        try
            config = Ribasim.Config(toml_path)
            !config.experimental.allocation && continue

            # Initialize the same model 5 times
            models = [Ribasim.Model(toml_path) for _ in 1:5]
            BMI.update_until.(models, 86400.0)

            subnetwork_ids = [
                allocation_model.subnetwork_id for allocation_model in
                    first(models).integrator.p.p_independent.allocation.allocation_models
            ]

            for (i, subnetwork_id) in enumerate(subnetwork_ids)
                written_problem_path = normpath(
                    @__DIR__,
                    "data/allocation_problems/$model_name/allocation_problem_$subnetwork_id.lp",
                )
                if !ispath(written_problem_path)
                    failure_reasons[model_name] =
                        "Missing reference allocation problem: $written_problem_path"
                    break
                end
                written_problem = read_lp(written_problem_path)

                current_problem_path = normpath(
                    dirname(toml_path),
                    "results/allocation_problem_from_tests_$subnetwork_id.lp",
                )

                for model in models
                    lp = model.integrator.p.p_independent.allocation.allocation_models[i]
                    # Which columns the hand-over between stages fixed depends on the duals,
                    # which are not unique, so compare the LPs without the hand-over
                    Ribasim.release_allocation_lp_stages!(lp)
                    Ribasim.write_allocation_lp(lp, current_problem_path)
                    current_problem = read_lp(current_problem_path)
                    if current_problem != written_problem
                        failure_reasons[model_name] =
                            "Allocation problem differs for subnetwork $subnetwork_id"
                        break
                    end
                end
                haskey(failure_reasons, model_name) && break
            end
        catch exception
            failure_reasons[model_name] = sprint(showerror, exception, catch_backtrace())
        end

    end

    @test isempty(failure_reasons)
end

@testitem "Missing demand priority defaults to 1" begin
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/demand_priority_default/ribasim.toml")
    model = Ribasim.run(toml_path)
    @test success(model)
    (; user_demand, level_demand, flow_demand) = model.integrator.p.p_independent
    # UserDemand (time table) and FlowDemand omit the demand priority, LevelDemand has 2
    @test user_demand.demand_priorities == [1, 2]
    @test user_demand.has_demand_priority == [true false]
    @test flow_demand.has_demand_priority == [true false]
    @test level_demand.has_demand_priority == [false true]
end

@testitem "Route priorities" begin
    using DataFrames: DataFrame

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/multiple_route_priorities/ribasim.toml",
    )
    @test ispath(toml_path)

    model = Ribasim.run(toml_path)
    @test success(model)

    flow_table = DataFrame(Ribasim.flow_data(model))

    simulation_time = Ribasim.seconds_since(model.config.endtime, model.config.starttime)
    t = Ribasim.tsaves(model)
    demand = 3 * t / simulation_time

    flow_1 = clamp.(demand, 0, 1)
    flow_2 = clamp.(demand - flow_1, 0, 1)
    flow_3 = clamp.(demand - flow_1 - flow_2, 0, 1)

    for (link_id, flow) in zip([2, 4, 6], [flow_1, flow_2, flow_3])
        data = filter(:link_id => ==(link_id), flow_table)
        @test all(isapprox.(data.flow_rate, flow[1:(end - 1)], atol = 1.0e-5))
    end
end

@testitem "Switch between control state" begin
    using DataFrames: DataFrame

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/switch_allocation_control/ribasim.toml",
    )
    @test ispath(toml_path)

    model = Ribasim.run(toml_path)
    @test success(model)

    allocation_flow = DataFrame(Ribasim.flow_data(model))
    flow = filter(:link_id => ==(3), allocation_flow)
    basin_data = DataFrame(Ribasim.basin_data(model))

    # Test control state switching based on basin level
    # When level >= 1m, flow should be 0.05 m³/s
    # When level < 1m, flow should be either 0.08 or 0 m³/s
    # A small margin around the 1m threshold excludes transient samples recorded
    # at the exact timestep the level crosses the threshold, where the flow is
    # still mid-switch between control states.
    high_level_flows = flow.flow_rate[basin_data.level .>= 1.01]
    low_level_flows = flow.flow_rate[basin_data.level .< 1.0]

    # All flows when level >= 1m should be 0.05
    @test all(≈(0.05; atol = 1.0e-3), high_level_flows)

    # All flows when level < 1m should be either 0.08 or 0 ()
    @test all(
        f -> isapprox(f, 0.08; atol = 1.0e-3) || isapprox(f, 0.0; atol = 1.0e-3),
        low_level_flows[20:end],
    )

    # Verify we actually have data in both regimes
    @test !isempty(high_level_flows)
    @test !isempty(low_level_flows)
end

@testitem "FlowDemand on a node with DiscreteControl" begin
    using DataFrames: DataFrame

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/flow_demand_discrete_control/ribasim.toml",
    )
    @test ispath(toml_path)

    # The Pump has two control inneighbors: a FlowDemand and a DiscreteControl
    model = Ribasim.run(toml_path)
    @test success(model)
    @test isfile(normpath(dirname(toml_path), "results/allocation.nc"))
    @test isfile(normpath(dirname(toml_path), "results/allocation_flow.nc"))

    control_states = Ribasim.discrete_control_data(model).control_state
    @test "allocation" in control_states
    @test "prescribed" in control_states

    allocation_table = DataFrame(Ribasim.allocation_data(model))
    pump_table = filter(:node_id => ==(2), allocation_table)
    @test !isempty(pump_table)
    @test all(≈(2.0e-3), pump_table.demand)
    # The supplied flow of the last intervention interval is computed separately
    @test isfinite(last(pump_table.supplied))
end

@testitem "Tied routes" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/tied_routes/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    # Two Pumps with the same route priority supply one demand. Their flows (node x time)
    # change little more than their sum, instead of switching between the Pumps
    (; flow_rate) = Ribasim.allocation_control_data(model; table = false)
    change = sum(abs, diff(flow_rate; dims = 2))
    change_of_sum = sum(abs, diff(sum(flow_rate; dims = 1); dims = 2))
    @test change < 3 * change_of_sum
end

@testitem "Allocation solves from scratch" begin
    import BasicModelInterface as BMI

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/two_basin_user_demand/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.Model(toml_path)
    BMI.update(model)

    # Every solve passes the whole LP to HiGHS, which drops the basis of the previous solve, so
    # solving again takes the same path to the same optimum
    lp = only(model.integrator.p.p_independent.allocation.allocation_models)
    function lp_iterations()
        count = Ref{Ribasim.HiGHS.HighsInt}(0)
        Ribasim.HiGHS.Highs_getIntInfoValue(lp.highs.ptr, "simplex_iteration_count", count)
        return count[]
    end
    @test Ribasim.allocation_lp_is_optimal(Ribasim.solve_allocation_lp!(lp))
    objective_value = Ribasim.allocation_lp_objective_value(lp)
    lp_iterations_first = lp_iterations()
    @test Ribasim.allocation_lp_is_optimal(Ribasim.solve_allocation_lp!(lp))
    @test Ribasim.allocation_lp_objective_value(lp) ≈ objective_value
    @test lp_iterations() == lp_iterations_first

    # The tolerance and presolve of a retry don't stay for the next solve
    Ribasim.solve_allocation_lp!(
        lp; feasibility_tolerance = Ribasim.RETRY_FEASIBILITY_TOLERANCE, presolve = false
    )
    @test Ribasim.allocation_lp_is_optimal(Ribasim.solve_allocation_lp!(lp))
    function lp_option(name)
        value = Ref(0.0)
        Ribasim.HiGHS.Highs_getDoubleOptionValue(lp.highs.ptr, name, value)
        return value[]
    end
    for name in ("primal_feasibility_tolerance", "dual_feasibility_tolerance")
        @test lp_option(name) == Ribasim.ALLOCATION_LP_FEASIBILITY_TOLERANCE
    end
    presolve = zeros(UInt8, 1024)
    Ribasim.HiGHS.Highs_getStringOptionValue(lp.highs.ptr, "presolve", presolve)
    # HiGHS writes the value with a terminating zero
    @test String(presolve[1:(findfirst(iszero, presolve) - 1)]) == "choose"
end

@testitem "FlowDemand on a node with negative physical flow" begin
    using DataFrames: DataFrame

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/linear_resistance_demand_negative_flow/ribasim.toml",
    )
    @test ispath(toml_path)

    model = Ribasim.run(toml_path)
    @test success(model)

    # The physical flow is from basin 3 to basin 1, against the direction of the LinearResistance
    flow_table = DataFrame(Ribasim.flow_data(model))
    @test all(<(0), filter(:link_id => ==(1), flow_table).flow_rate)
    allocation_table = DataFrame(Ribasim.allocation_data(model))
    @test !isempty(filter(:node_id => ==(2), allocation_table))
end

@testitem "allocation record averaging" begin
    using Ribasim: DemandRecordDatum, FlowRecordDatum, AllocationControlRecordDatum,
        average_records!, record_key

    demand(t, id, value) =
        DemandRecordDatum(t, 1, "UserDemand", id, 1, value, 2value, value)
    flow(t, id, value) =
        FlowRecordDatum(t, id, "Basin", 1, "UserDemand", 2, 1, value, t == 0, t == 2)
    control(t, id, value) = AllocationControlRecordDatum(t, id, "Pump", value)

    for make_record in (demand, flow, control)
        previous = make_record(-1.0, 1, 10.0)
        records = [
            previous,
            make_record(0.0, 2, 2.0),
            make_record(0.0, 1, 4.0),
            make_record(2.0, 2, 8.0),
            make_record(2.0, 1, 16.0),
        ]
        @test (@inferred average_records!(records, 1, 0.0, 5.0)) === nothing
        @test length(records) == 3
        @test records[1] === previous
        @test record_key(records[2]) == record_key(make_record(0.0, 2, 0.0))
        @test record_key(records[3]) == record_key(make_record(0.0, 1, 0.0))

        for (datum, expected) in zip(records[2:end], (5.6, 11.2))
            @test datum.time == 0.0
            if datum isa DemandRecordDatum
                @test datum.demand ≈ expected
                @test datum.allocated ≈ 2expected
                @test datum.supplied == (datum.node_id == 2 ? 2.0 : 4.0)
            else
                @test datum.flow_rate ≈ expected
                if datum isa FlowRecordDatum
                    @test datum.lower_bound_hit
                    @test datum.upper_bound_hit
                end
            end
        end

        unchanged = copy(records)
        @test (@inferred average_records!(records, 3, 5.0, 10.0)) === nothing
        @test records == unchanged
        empty!(records)
        @test (@inferred average_records!(records, 0, 0.0, 5.0)) === nothing
        @test isempty(records)
    end
end

@testitem "allocation timestep controller" begin
    import Ribasim
    using Ribasim: update_allocation_until!

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/basin_overflow/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.Model(toml_path)
    (; integrator) = model
    (; allocation) = integrator.p.p_independent
    (; time, allocation_models) = allocation
    (; dtmin, dtmax) = time

    @test time.adaptive
    @test time.dt == dtmin

    # Timesteps of 1, 2, 4 and 8 hours, and the 9 hours left
    update_allocation_until!(integrator, 86400.0)
    @test time.dt == dtmax
    @test time.t_intervention == 0.0
    @test time.t_intervention_end == 86400.0
    # Records are averaged over the intervention interval
    @test all(datum -> datum.time == 0.0, allocation.record_flow)
    # The statistics are recorded once per subnetwork for the intervention interval
    datum = only(allocation.record_stats)
    @test datum.time == 0.0
    @test datum.accepted_timesteps == 5
    @test datum.rejected_timesteps == 0
    @test datum.dt == 86400.0 / 5
    @test datum.lp_solves > 0
    @test datum.computation_time > 0
    @test allocation.computation_time_ns[] > 0

    # A failing optimization is retried with halved timesteps, and errors at dtmin
    time.dt = dtmax
    # A low storage factor of at least 2 makes every allocation LP infeasible. Its bounds are
    # those by definition, which are not set again per allocation timestep.
    allocation_model = first(allocation.allocation_models)
    allocation_model.lp.col_lower.low_storage_factor[1] = 2.0
    (; statistics) = allocation_model
    rejected_before = statistics.rejected_timesteps
    fallbacks_before = statistics.fallback_loose_tolerance
    @test_throws ErrorException update_allocation_until!(integrator, 86400.0)
    @test time.dt == dtmin
    # Rejected at each timestep from dtmax down to dtmin, each after going through the fallbacks
    @test statistics.rejected_timesteps - rejected_before == ceil(Int, log2(dtmax / dtmin))
    @test statistics.fallback_loose_tolerance > fallbacks_before
end

@testitem "allocation output per timestep for saveat = 0" begin
    import Ribasim
    using Ribasim: update_allocation_until!

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/basin_overflow/ribasim.toml",
    )
    @test ispath(toml_path)
    config = Ribasim.Config(toml_path; solver_saveat = 0.0)
    model = Ribasim.Model(config)
    (; allocation) = model.integrator.p.p_independent

    update_allocation_until!(model.integrator, 86400.0)
    times = unique(datum.time for datum in allocation.record_flow)
    @test times == [0.0, 3600.0, 10800.0, 25200.0, 54000.0]
    # The statistics are recorded per allocation timestep as well
    @test [datum.time for datum in allocation.record_stats] == times
    @test all(datum -> datum.accepted_timesteps == 1, allocation.record_stats)
    @test [datum.dt for datum in allocation.record_stats] == diff([times; 86400.0])
end

@testitem "Rating curve capacity uses the area of its inflow Basin" begin
    using Ribasim: AllocationLPRowBlock, AllocationLPColumnBlock

    toml_path = normpath(@__DIR__, "../../generated_testmodels/allocation_example/ribasim.toml")
    model = Ribasim.Model(toml_path)
    (; p, t) = model.integrator
    (; tabulated_rating_curve, allocation) = p.p_independent
    (; current_area) = p.current_basin_properties

    # The index of this rating curve differs from that of its inflow Basin
    node_id = only(tabulated_rating_curve.node_id)
    inflow_id = tabulated_rating_curve.inflow_link[node_id.idx].link[1]
    @test inflow_id.idx != node_id.idx
    networks = allocation.networks[]
    i = findfirst(
        am -> node_id in am.node_ids_in_subnetwork.tabulated_rating_curve_ids_subnetwork,
        networks.allocation_models,
    )
    lp = networks.allocation_models[i]
    allocation_model = networks.allocation_models[i]

    tabulated_rating_curve.allocation_controlled[node_id.idx] = true
    current_area .= 1000.0 .* eachindex(current_area)
    Ribasim.set_allocation_lp_simulation_data!(lp, tabulated_rating_curve, p, t)

    qh = tabulated_rating_curve.interpolations[
        tabulated_rating_curve.current_interpolation_index[node_id.idx](t),
    ]
    h = Ribasim.get_level(0.0, p, inflow_id, t)
    factor = Ribasim.level_reduction_factor(tabulated_rating_curve, node_id, p, t)
    ∂q_∂s = factor * Ribasim.forward_diff(qh, h) / current_area[inflow_id.idx]
    @test ∂q_∂s != 0

    row = (AllocationLPRowBlock.tabulated_rating_curve_capacity_constraint, node_id)
    column = (AllocationLPColumnBlock.basin_storage_change, inflow_id)
    @test Ribasim.get_allocation_lp_coefficient(lp, row, column) ≈ -∂q_∂s
end

@testitem "formulate_fixed_control_flows!" begin
    using Ribasim: Ribasim, @with_flags

    pid_flows, continuous_flows = Float64[], Float64[]

    # The second model has both PidControl and ContinuousControl
    for model_name in ("basic", "pid_continuous_control")
        toml_path = normpath(@__DIR__, "../../generated_testmodels", model_name, "ribasim.toml")
        model = Ribasim.Model(toml_path)
        (; u, p, t) = model.integrator
        (; p_independent, current_basin_properties) = p
        (; flow_ranges, pid_control, continuous_control) = p_independent
        du_physical = zero(u)
        Ribasim.water_balance!(du_physical, u, p, t)

        flow_idx(id) = flow_ranges.horizontal[Symbol(lowercase(string(id.type)))][id.idx]
        pid_idxs = Int[flow_idx(id) for id in pid_control.controlled_node_id]
        continuous_idxs = Int[flow_idx(id) for id in continuous_control.controlled_node_id]
        controlled_idxs = [pid_idxs; continuous_idxs]
        append!(pid_flows, du_physical.flow[pid_idxs])
        append!(continuous_flows, du_physical.flow[continuous_idxs])

        # With the Basins far from empty and no limit active, a PID controlled flow equals
        # its flow rate
        pid_flow_rates = Float64[du_physical.flow[idx] for idx in pid_idxs]
        continuous_flow_rates = copy(continuous_control.continuous_control_compound_variables)

        function formulate(pid_rates, continuous_rates; storage_factor = 1.0)
            storage_uplink = zero(p_independent.storage_uplink)
            storage_downlink = zero(p_independent.storage_downlink)
            Ribasim.set_uplink_downlink_storage!(
                storage_uplink,
                storage_downlink,
                storage_factor .* current_basin_properties.current_storage,
                p_independent,
            )
            du = zero(u)
            du .= 1.0
            @with_flags :ad_active p Ribasim.formulate_fixed_control_flows!(
                du, storage_uplink, storage_downlink, pid_rates, continuous_rates, p, t
            )
            return du
        end

        rates = (pid_flow_rates, continuous_flow_rates)

        # All flows are those of the physical layer
        du = formulate(rates...)
        @test du.flow ≈ du_physical.flow

        # The given storages are used
        @test !(formulate(rates...; storage_factor = 0.5).flow ≈ du_physical.flow)

        # Controlled flow rates do not follow the storages
        du = formulate(rates...; storage_factor = 1.01)
        @test du.flow[controlled_idxs] ≈ du_physical.flow[controlled_idxs]

        # The flow rates of controlled nodes are the given ones
        du = formulate(zero(pid_flow_rates), continuous_flow_rates)
        @test all(iszero, du.flow[pid_idxs])
        du = formulate(pid_flow_rates, zero(continuous_flow_rates))
        @test all(iszero, du.flow[continuous_idxs])
    end

    # Both kinds of control occur with a nonzero flow
    @test any(!iszero, pid_flows)
    @test any(!iszero, continuous_flows)
end

@testitem "linearize_flows!" begin
    using Ribasim: Ribasim, NodeType, @with_flags

    # Together these have all connector node types, PidControl, ContinuousControl and allocation
    for model_name in ("basic", "pump_pit", "pid_continuous_control", "allocation_example")
        toml_path = normpath(@__DIR__, "../../generated_testmodels", model_name, "ribasim.toml")
        model = Ribasim.Model(toml_path)
        (; u, p, t) = model.integrator
        (; p_independent, time_dependent_cache, current_basin_properties) = p
        (; flow_ranges, continuous_control, storage_uplink, storage_downlink) = p_independent
        du = zero(u)
        Ribasim.water_balance!(du, u, p, t)
        storage = copy(current_basin_properties.current_storage)

        # With allocation the memory is allocated when the model is initialized
        (; allocation) = p_independent
        @test isassigned(allocation.flow_linearization) == Ribasim.is_active(allocation)
        linearization = Ribasim.FlowLinearization(; p_independent.state_ranges)

        Ribasim.linearize_flows!(linearization, p, storage, u, du, t)
        (; q0, ∂q_∂s_up, ∂q_∂s_down) = linearization

        # The same as the derivative per node of the flow functions, at a fixed flow rate
        for node in (
                    p_independent.pump,
                    p_independent.outlet,
                    p_independent.linear_resistance,
                    p_independent.manning_resistance,
                    p_independent.tabulated_rating_curve,
                ),
                node_id in node.node_id

            a = node.inflow_link[node_id.idx].link[1]
            b = node.downstream_level_id[node_id.idx]
            s_a = a.is_basin ? storage[a.idx] : 0.0
            s_b = b.is_basin ? storage[b.idx] : 0.0
            idx = flow_ranges.horizontal[Symbol(Ribasim.snake_case(string(node_id.type)))][node_id.idx]

            q = if node_id.type in (NodeType.Pump, NodeType.Outlet)
                cache = node_id.type == NodeType.Pump ? time_dependent_cache.pump :
                    time_dependent_cache.outlet
                flow_rate = Ribasim.pump_or_outlet_flow_rate(
                    node,
                    node_id.idx,
                    du,
                    continuous_control.continuous_control_compound_variables,
                    u.pid_integral,
                    storage_uplink,
                    storage_downlink,
                    p,
                    t,
                    cache,
                )
                (x, y) -> Ribasim.pump_or_outlet_flow(node, node_id, x, y, p, t, flow_rate, cache)
            else
                flow = if node_id.type == NodeType.LinearResistance
                    Ribasim.linear_resistance_flow
                elseif node_id.type == NodeType.ManningResistance
                    Ribasim.manning_resistance_flow
                else
                    Ribasim.tabulated_rating_curve_flow
                end
                (x, y) -> flow(node, node_id, x, y, p, t)
            end

            @with_flags :ad_active p begin
                @test q0.flow[idx] ≈ @with_flags :skip_low_storage_factor p q(s_a, s_b)
                @test ∂q_∂s_up.flow[idx] ≈ Ribasim.forward_diff(x -> q(x, s_b), s_a)
                @test ∂q_∂s_down.flow[idx] ≈ Ribasim.forward_diff(y -> q(s_a, y), s_b)
            end
        end
        @test !p.p_mutable.ad_active
        @test !p.p_mutable.skip_low_storage_factor
    end
end

@testitem "linearize_flows! does not renew the time dependent cache" begin
    # The physical layer continues at the intervention time after allocation, and reads the
    # time series values from the cache as long as the time is the same
    for (model_name, node_type, series_name, cache_name) in (
            ("cyclic_demand", :user_demand, :return_factor, :current_return_factor),
            ("pid_control", :pid_control, :target, :current_target),
        )
        toml_path = normpath(@__DIR__, "../../generated_testmodels", model_name, "ribasim.toml")
        model = Ribasim.Model(toml_path)
        (; u, p, t) = model.integrator
        (; p_independent, p_mutable, time_dependent_cache, current_basin_properties) = p
        du = zero(u)
        Ribasim.water_balance!(du, u, p, t)

        series = getfield(getfield(p_independent, node_type), series_name)
        cache = getfield(getfield(time_dependent_cache, node_type), cache_name)
        cached = copy(cache)

        # The end of an allocation timestep where the series differs from the cache
        idx = findfirst(!Ribasim.is_constant_in_time, series)
        t_end = series[idx].t[2] + 86400.0
        @test series[idx](t_end) != cached[idx]

        linearization = Ribasim.FlowLinearization(; p_independent.state_ranges)
        storage = copy(current_basin_properties.current_storage)
        p_mutable.new_time_dependent_cache = true
        Ribasim.linearize_flows!(linearization, p, storage, u, du, t_end)
        @test cache == cached
        @test p_mutable.new_time_dependent_cache
    end
end
