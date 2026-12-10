@testmodule AllocationLPTestUtils begin
    import Ribasim

    """
    The linearization of the flows for an allocation timestep `Δt` from `t`, with the scaling of
    that timestep, like `update_allocation!` does before it sets the values of the LPs.
    """
    function linearize_allocation!(p, u, t, Δt)
        Ribasim.update_scaling!(p, t, Δt, t)
        linearization = p.p_independent.allocation.flow_linearization[]
        storage = p.current_basin_properties.current_storage
        Ribasim.linearize_flows!(linearization, p, storage, u, zero(u), t + Δt)
        return linearization
    end

    """
    A source of 10 supplies a senior user which wants 6, a junior user which wants 8, and what is
    left goes unused, up to `unused_upper`. `stages` holds `(user, cost, retain)`, or `(user => cost pairs, retain)` for a stage with
    more than one user, where a user is `:senior`, `:junior` or `:unused`. Returns the allocation model with this LP, and its columns of the
    users.
    """
    function senior_junior_lp(stages; unused_upper = Inf)
        users = (:senior, :junior, :unused)
        links = [(Ribasim.NodeID(:Basin, i, i), Ribasim.NodeID(:Pump, 10 + i, i)) for i in 1:3]
        builder = Ribasim.AllocationLPBuilder(; subnetwork_id = Int32(1))
        Ribasim.add_allocation_lp_columns!(builder, Ribasim.AllocationLPColumnBlock.flow, links)
        Ribasim.add_allocation_lp_rows!(builder, Ribasim.AllocationLPRowBlock.junction_outflow, links[1:1])
        for link in links
            Ribasim.add_allocation_lp_entry!(builder, (Ribasim.AllocationLPRowBlock.junction_outflow, links[1]), (Ribasim.AllocationLPColumnBlock.flow, link), 1.0)
        end
        for stage in stages
            user_costs, retain = length(stage) == 3 ? ([stage[1] => stage[2]], stage[3]) : stage
            Ribasim.add_allocation_lp_stage!(
                builder;
                type = Ribasim.AllocationObjectiveType.none,
                terms = [
                    (Ribasim.AllocationLPColumnBlock.flow, links[findfirst(==(user), users)]) => cost
                        for (user, cost) in user_costs
                ],
                retain,
            )
        end
        lp = Ribasim.AllocationModel(; builder)
        row = Ribasim.allocation_lp_row(lp, Ribasim.AllocationLPRowBlock.junction_outflow, links[1])
        lp.row_lower[row] = 10.0
        lp.row_upper[row] = 10.0
        columns = [Ribasim.allocation_lp_column(lp, Ribasim.AllocationLPColumnBlock.flow, link) for link in links]
        lp.col_lower[columns] .= 0.0
        lp.col_upper[columns] .= (6.0, 8.0, unused_upper)
        return lp, columns
    end

    export linearize_allocation!, senior_junior_lp
end

@testitem "Allocation LP has an empty block for what a subnetwork doesn't have" begin
    using Ribasim: AllocationModel, AllocationLPBuilder, ALLOCATION_LP_COLUMN_NAMES, ALLOCATION_LP_ROW_NAMES

    # An LP without entries has all blocks, which are empty, so its type doesn't depend on the model
    lp = AllocationModel(; builder = AllocationLPBuilder())
    @test size(lp.A) == (0, 0)
    @test propertynames(lp.column_axes) == ALLOCATION_LP_COLUMN_NAMES
    @test propertynames(lp.row_axes) == ALLOCATION_LP_ROW_NAMES
    @test all(isempty, values(lp.column_axes))

    # A duplicate entry would be summed by `sparse`, which would silently change the pattern
    link = (Ribasim.NodeID(:Basin, 1, 1), Ribasim.NodeID(:Pump, 2, 1))
    function builder_with_entries(n_entries)
        builder = AllocationLPBuilder()
        Ribasim.add_allocation_lp_columns!(builder, Ribasim.AllocationLPColumnBlock.flow, [link])
        Ribasim.add_allocation_lp_rows!(builder, Ribasim.AllocationLPRowBlock.junction_outflow, [link])
        for _ in 1:n_entries
            Ribasim.add_allocation_lp_entry!(builder, (Ribasim.AllocationLPRowBlock.junction_outflow, link), (Ribasim.AllocationLPColumnBlock.flow, link), 1.0)
        end
        return builder
    end
    builder = builder_with_entries(1)
    @test AllocationModel(; builder).A.nzval == [1.0]
    # The assembly empties the entries, which are in the matrix now
    @test isempty(builder.entries)
    @test_throws ErrorException AllocationModel(; builder = builder_with_entries(2))

    # An identifier can only be added once to a block, and an entry needs its row and column
    @test_throws ErrorException Ribasim.add_allocation_lp_columns!(builder, Ribasim.AllocationLPColumnBlock.flow, [link])
    @test_throws KeyError Ribasim.add_allocation_lp_entry!(
        AllocationLPBuilder(), (Ribasim.AllocationLPRowBlock.junction_outflow, link), (Ribasim.AllocationLPColumnBlock.flow, link), 1.0
    )
end

@testitem "Allocation LP solves a small problem with HiGHS" begin
    using Ribasim: AllocationModel, AllocationLPBuilder, solve_allocation_lp!, allocation_lp_is_optimal
    using SparseArrays: nonzeros

    # min x subject to x = 3
    link = (Ribasim.NodeID(:Basin, 1, 1), Ribasim.NodeID(:Pump, 2, 1))
    builder = AllocationLPBuilder()
    Ribasim.add_allocation_lp_columns!(builder, Ribasim.AllocationLPColumnBlock.flow, [link])
    Ribasim.add_allocation_lp_rows!(builder, Ribasim.AllocationLPRowBlock.junction_outflow, [link])
    Ribasim.add_allocation_lp_entry!(builder, (Ribasim.AllocationLPRowBlock.junction_outflow, link), (Ribasim.AllocationLPColumnBlock.flow, link), 1.0)
    lp = AllocationModel(; builder)
    lp.row_lower .= 3.0
    lp.row_upper .= 3.0
    lp.col_cost .= 1.0

    status = solve_allocation_lp!(lp)
    @test allocation_lp_is_optimal(status)
    @test only(lp.col_value) ≈ 3.0
    @test only(lp.row_value) ≈ 3.0
    @test Ribasim.allocation_lp_objective_value(lp) ≈ 3.0
    # The cost of a column which is the only way to satisfy the row is its reduced cost
    @test only(lp.col_dual) ≈ 0.0 atol = 1.0e-9

    # The same instance solves again, with other values, and no solution is written if there is none
    lp.col_upper .= 2.0
    status = solve_allocation_lp!(lp; presolve = false)
    @test !allocation_lp_is_optimal(status)
    @test only(lp.col_value) ≈ 3.0
    lp.col_upper .= Inf
    lp.row_lower .= 5.0
    lp.row_upper .= 5.0
    @test allocation_lp_is_optimal(solve_allocation_lp!(lp))
    @test only(lp.col_value) ≈ 5.0

    # HiGHS accepts an LP with a warning when it drops a coefficient below small_matrix_value
    nonzeros(lp.A) .= 1.0e-20
    lp.row_lower .= 0.0
    lp.row_upper .= 0.0
    lp.col_lower .= 1.0
    @test allocation_lp_is_optimal(solve_allocation_lp!(lp))
    @test only(lp.col_value) ≈ 1.0
end

@testitem "Allocation LP stages are handed over by fixing columns" setup = [AllocationLPTestUtils] begin
    using Ribasim: optimize_allocation_lp!, allocation_lp_is_optimal, release_allocation_lp_fixed_bounds!

    lp, (senior, junior, unused) = AllocationLPTestUtils.senior_junior_lp(
        [
            # Not retained, so the next stage can take the water back from the junior user
            (:junior, -1.0, false),
            (:senior, -1.0, true),
            (:junior, -1.0, true),
        ]
    )
    status, failed_stage = optimize_allocation_lp!(lp)
    @test allocation_lp_is_optimal(status)
    @test failed_stage == 0
    @test lp.col_value[senior] ≈ 6
    @test lp.col_value[junior] ≈ 4
    @test lp.retained_stages == [2, 3]

    # The senior user is fixed at its demand. The junior user is not, since it costs the senior
    # user nothing. The last stage has no next one, so nothing is fixed for it.
    @test [column for (column, _, _) in lp.bounds_before_fixing] == [senior]
    @test (lp.col_lower[senior], lp.col_upper[senior]) == (6, 6)
    @test (lp.col_lower[junior], lp.col_upper[junior]) == (0, 8)

    release_allocation_lp_fixed_bounds!(lp)
    @test isempty(lp.bounds_before_fixing)
    @test (lp.col_lower[senior], lp.col_upper[senior]) == (0, 6)
    @test (lp.col_lower[unused], lp.col_upper[unused]) == (0, Inf)
end

@testitem "Allocation LP stages are constrained if fixing columns leaves no solution" setup = [AllocationLPTestUtils] begin
    using Ribasim: optimize_allocation_lp!, allocation_lp_is_optimal, release_allocation_lp_stages!

    lp, (senior, junior, unused) = AllocationLPTestUtils.senior_junior_lp(
        [(:senior, -1.0, true), (:junior, -1.0, true), (:unused, -1.0, true)];
        unused_upper = 100.0,
    )

    # As if the senior user was optimized for before, and handed over with a fixed column
    # which leaves no solution, as numerical errors can cause on large problems
    push!(lp.retained_stages, 1)
    lp.stage_values[1] = -6.0
    push!(lp.columns_to_fix, (unused, 20.0))

    status = @test_logs (:info, r"constraining them instead") match_mode = :any begin
        first(optimize_allocation_lp!(lp, 2:3))
    end
    @test allocation_lp_is_optimal(status)

    # The senior user keeps its 6 and the junior user gets the remaining 4. The next stage is
    # handed over with a row as well, instead of by fixing columns
    @test lp.col_value[senior] ≈ 6
    @test lp.col_value[junior] ≈ 4
    @test lp.constrained_stages == [1, 2]
    @test isempty(lp.bounds_before_fixing)
    @test (lp.col_lower[unused], lp.col_upper[unused]) == (0, 100)

    release_allocation_lp_stages!(lp)
    @test isempty(lp.constrained_stages)
    @test isempty(lp.retained_stages)
    rows = [stage.row for stage in lp.stages]
    @test all(==(-Inf), lp.row_lower[rows]) && all(==(Inf), lp.row_upper[rows])
end

@testitem "Allocation LP follows a switch of allocation control without a new pattern" setup = [AllocationLPTestUtils] begin
    import BasicModelInterface as BMI
    using Ribasim: NodeID, AllocationLPRowBlock, AllocationLPColumnBlock, allocation_lp_row, allocation_lp_column

    toml_path = normpath(@__DIR__, "../../generated_testmodels/minimal_subnetwork/ribasim.toml")
    config = Ribasim.Config(toml_path; results_dir = mktempdir())
    model = Ribasim.Model(config)
    BMI.update_until(model, 86400.0)
    (; p, u, t) = model.integrator
    (; p_independent) = p
    (; allocation_models, config) = p_independent.allocation
    allocation_model = only(allocation_models)
    pump_id = NodeID(:Pump, 3, p_independent)
    Δt = 86400.0

    # The LP is set up once, with the Pump not controlled by allocation
    @test !p_independent.pump.allocation_controlled[pump_id.idx]
    lp = Ribasim.AllocationModel(allocation_model.subnetwork_id, p_independent)
    pattern = (copy(lp.a_start0), copy(lp.a_index0))

    for controlled in (true, false)
        p_independent.pump.allocation_controlled[pump_id.idx] = controlled
        linearization = AllocationLPTestUtils.linearize_allocation!(p, u, t, Δt)
        Ribasim.release_allocation_lp_stages!(lp)
        Ribasim.set_allocation_lp_values!(lp, p, t, Δt, linearization, t)

        # The law row of the Pump is free with control by allocation, its flow change rows without
        law_row = allocation_lp_row(lp, AllocationLPRowBlock.pump_constraint, pump_id)
        @test (lp.row_lower[law_row] == -Inf) == controlled
        flow_change = allocation_lp_column(lp, AllocationLPColumnBlock.flow_change, pump_id)
        @test (lp.col_upper[flow_change] == 0.0) == !controlled

        # The optimal value of every retained stage equals the one of an LP set up with this
        # control state from the start
        fresh_lp = Ribasim.AllocationModel(allocation_model.subnetwork_id, p_independent)
        Ribasim.set_allocation_lp_values!(fresh_lp, p, t, Δt, linearization, t)
        stage_values = map((lp, fresh_lp)) do lp
            status, _ = Ribasim.optimize_allocation_lp!(lp)
            @test Ribasim.allocation_lp_is_optimal(status)
            [lp.stage_values[stage_idx] for stage_idx in lp.retained_stages]
        end
        @test length(first(stage_values)) == length(last(stage_values))
        @test all(
            isapprox(a, b; atol = 1.0e-6 * max(1.0, abs(b))) for (a, b) in zip(stage_values...)
        )

        # The pattern of the LP didn't change
        @test (lp.a_start0, lp.a_index0) == pattern
    end
end

@testitem "Allocation LP failure reports the rows and bounds that contradict each other" begin
    import BasicModelInterface as BMI
    using Logging
    using Ribasim: AllocationFailure, AllocationLPColumnBlock, NodeID, HiGHS

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/minimal_subnetwork/ribasim.toml")
    config = Ribasim.Config(toml_path; results_dir = mktempdir())
    model = Ribasim.Model(config)
    BMI.update(model)
    (; p_independent) = model.integrator.p
    networks = p_independent.allocation.networks[]
    lp = only(networks.allocation_models)
    (; subnetwork_id) = only(networks.allocation_models)

    # The FlowBoundary takes more out of Basin #2 than it holds, and the Pump can't reverse
    Ribasim.release_allocation_lp_stages!(lp)
    link = (NodeID(:FlowBoundary, 1, p_independent), NodeID(:Basin, 2, p_independent))
    column = Ribasim.allocation_lp_column(lp, AllocationLPColumnBlock.flow, link)
    lp.col_lower[column] = lp.col_upper[column] = -1.0e3
    status = Ribasim.solve_allocation_lp!(lp)
    @test status == HiGHS.kHighsModelStatusInfeasible

    fail(; can_retry) = Ribasim.allocation_lp_failure(
        networks, subnetwork_id, 1, status, config, 0.0; can_retry
    )
    @test_throws AllocationFailure fail(; can_retry = true)

    logger = TestLogger()
    with_logger(logger) do
        @test_throws "Allocation optimization for subnetwork 2 at t = 0.0 s is infeasible" fail(;
            can_retry = false
        )
    end
    message = only(log.message for log in logger.logs if log.level == Logging.Error)
    @test startswith(message, "Set of incompatible constraints found:\n")
    lines = split(message, '\n')[2:end]
    @test any(startswith("volume_conservation_Basin_#2_: "), lines)
    @test any(startswith("pump_constraint_Pump_#3_: "), lines)
    @test "flow_(FlowBoundary_#1,_Basin_#2)_ = -1000.0 => 0.0" in lines
    # The feasibility relaxation takes what is missing from the storage of Basin #2
    storage_line = only(filter(startswith("basin_storage_change_Basin_#2_ >= "), lines))
    @test parse(Float64, last(split(storage_line, " => "))) ≈ 1.0e3 rtol = 1.0e-3

    for name in (
            :allocation_infeasible_problem,
            :allocation_analysis_infeasibility,
            :allocation_analysis_scaling,
        )
        @test isfile(Ribasim.results_path(config, getfield(Ribasim.RESULTS_FILENAME, name)))
    end
end

@testitem "Allocation LP columns that change a stage less than the tolerance are not fixed" setup = [AllocationLPTestUtils] begin
    # Water for the junior user makes the stage of the senior user worse by 1e-6 per unit. With a
    # demand of 0.1 that is within the tolerance of 1e-7 times the optimal value of 6, so the
    # junior user is not fixed and gets its demand. With a demand of 8 it is fixed.
    for (junior_demand, junior_allocated) in ((0.1, 0.1), (8.0, 0.0))
        lp, (senior, junior, unused) = AllocationLPTestUtils.senior_junior_lp(
            [
                ([:senior => -1.0, :junior => 1.0e-6], true),
                ([:junior => -1.0], true),
            ]
        )
        lp.col_upper[junior] = junior_demand

        status, _ = Ribasim.optimize_allocation_lp!(lp)
        @test Ribasim.allocation_lp_is_optimal(status)
        @test lp.col_value[senior] ≈ 6
        @test lp.col_value[junior] ≈ junior_allocated atol = 1.0e-9
        @test any(fixed -> first(fixed) == junior, lp.bounds_before_fixing) ==
            iszero(junior_allocated)
    end
end
