@testitem "NodeID" begin
    using Ribasim: NodeID

    id = NodeID(:Basin, 2, 1)
    @test sprint(show, id) === "Basin #2"
    @test id < NodeID(:Basin, 3, 1)
    @test id < NodeID(:Pump, 3, 1)
    @test 2 < NodeID(:Pump, 3, 1)
    @test id == 2
    @test !(id === 2)
    @test id < 3
    @test Int32(id) === Int32(2)
    @test convert(Int32, id) === Int32(2)
    @test hash(id) === hash(id.value)
    @test id in Set(Int32[2, 3])
    # A NodeID indexes by its ID, not by its index within the node type
    @test [10, 20, 30][id] == 20

    node_ids = [NodeID(:Basin, 2, 1), NodeID(:Pump, 5, 1)]
    @test NodeID(5, node_ids) === node_ids[2]
    # An unknown ID is not found, also if it is not larger than all known IDs
    for value in (1, 3, 6)
        @test_logs (:error, "Node ID #$value is not in the Node table.") @test_throws "Node ID not found" NodeID(
            value, node_ids,
        )
        @test_logs (:error, "Node ID Pump #$value is not in the Node table.") @test_throws "Node ID not found" NodeID(
            :Pump, value, node_ids,
        )
    end
    @test NodeID(:Pump, 5, node_ids) === node_ids[2]
end

@testitem "NodeType conversion" begin
    using Ribasim: NodeType

    @test convert(NodeType.T, "Basin") === NodeType.Basin
    @test convert(NodeType.T, :Pump) === NodeType.Pump
    @test NodeType.T(NodeType.Outlet) === NodeType.Outlet
end

@testitem "findsorted" begin
    using Ribasim: findsorted

    @test findsorted([1, 3, 5], 3) == 2
    @test findsorted([1, 3, 5], 4) === nothing
    @test_throws "Multiple occurrences of 3 found." findsorted([1, 3, 3], 3)
end

@testitem "bottom" begin
    using StructArrays: StructVector
    using Ribasim: NodeID
    using DataInterpolations: LinearInterpolation, integral, invert_integral
    using DataStructures: OrderedSet

    # create two basins with different bottoms/levels
    area = [[0.01, 1.0], [0.01, 1.0]]
    level = [[0.0, 1.0], [4.0, 5.0]]
    level_to_area = LinearInterpolation.(area, level)
    storage_to_level = invert_integral.(level_to_area)

    basin = Ribasim.Basin(;
        node_id = NodeID.(:Basin, [5, 7], [1, 2]),
        storage_to_level,
        level_to_area,
    )

    @test Ribasim.basin_levels(basin, 2)[1] === 4.0
    @test Ribasim.basin_bottom(basin, NodeID(:Basin, 5, 1)) === 0.0
    @test Ribasim.basin_bottom(basin, NodeID(:Basin, 7, 2)) === 4.0
    @test_throws AssertionError Ribasim.basin_bottom(basin, NodeID(:Terminal, 6, 1))
end

@testitem "Profile" begin
    import Tables
    using DataInterpolations: LinearInterpolation, integral, invert_integral
    using DataInterpolations.ExtrapolationType: Constant, Extension

    function lookup(profile, S)
        level_to_area = LinearInterpolation(
            profile.A,
            profile.h;
            extrapolation_left = Constant,
            extrapolation_right = Extension,
        )
        storage_to_level = invert_integral(level_to_area)

        level = storage_to_level(max(S, 0.0))
        area = level_to_area(level)
        return area, level
    end

    n_interpolations = 100
    storage = range(0.0, 1000.0, n_interpolations)

    # Covers interpolation for constant and non-constant area, extrapolation for constant area
    A = [1.0e-9, 100.0, 100.0]
    h = [0.0, 10.0, 15.0]
    S =
        integral.(
        Ref(
            LinearInterpolation(
                A,
                h;
                extrapolation_left = Constant,
                extrapolation_right = Extension,
            ),
        ),
        h,
    )
    profile = (; S, A, h)

    # On profile points we reproduce the profile
    for (; S, A, h) in Tables.rows(profile)
        @test lookup(profile, S) == (A, h)
    end

    # Robust to negative storage
    @test lookup(profile, -1.0) == (profile.A[1], profile.h[1])

    # On the first segment
    S = 100.0
    A, h = lookup(profile, S)
    @test h ≈ sqrt(S / 5)
    @test A ≈ 10 * h

    # On the second segment and extrapolation
    for S in [500.0 + 100.0, 1000.0 + 100.0]
        local A, h
        S = 500.0 + 100.0
        A, h = lookup(profile, S)
        @test h ≈ 10.0 + (S - 500.0) / 100.0
        @test A == 100.0
    end

    # Covers extrapolation for non-constant area
    A = [1.0e-9, 100.0]
    h = [0.0, 10.0]
    S =
        integral.(
        Ref(
            LinearInterpolation(
                A,
                h;
                extrapolation_left = Constant,
                extrapolation_right = Extension,
            ),
        ),
        h,
    )

    profile = (; A, h, S)

    S = 500.0 + 100.0
    A, h = lookup(profile, S)
    @test h ≈ sqrt(S / 5)
    @test A ≈ 10 * h
end

@testitem "Convert levels to storages" begin
    using StructArrays: StructVector
    using Logging
    using Ribasim: NodeID
    using DataInterpolations: LinearInterpolation, invert_integral
    using DataInterpolations.ExtrapolationType: Constant, Extension
    using DataStructures: OrderedSet

    level = [
        0.0,
        0.42601923740838954,
        1.1726055542568279,
        1.9918063978301288,
        2.945965660308591,
        3.7918607426596513,
        4.378609443214641,
        4.500422081139986,
        4.638188322915925,
        5.462975756944211,
    ]
    area = [
        0.5284895347829252,
        0.7036603783547138,
        0.6831597656207129,
        0.7582032614294112,
        0.5718206017422349,
        0.5390282084391234,
        0.9650081130058792,
        0.07071025361013983,
        0.10659325339342585,
        1.1,
    ]
    level_to_area = LinearInterpolation(
        area,
        level;
        extrapolation_left = Constant,
        extrapolation_right = Extension,
    )
    storage_to_level = invert_integral(level_to_area)

    basin = Ribasim.Basin(;
        node_id = NodeID.(:Basin, [1], 1),
        storage_to_level = [storage_to_level],
        level_to_area = [level_to_area],
    )

    logger = TestLogger()
    with_logger(logger) do
        @test_throws ErrorException Ribasim.get_storages_from_levels(basin, [-1.0])
    end

    @test length(logger.logs) == 1
    @test logger.logs[1].level == Error
    @test logger.logs[1].message ==
        "The initial level (-1.0) of Basin #1 is below the bottom (0.0)."

    # There must be one level per Basin
    @test_logs (:error, "Unexpected 'Basin / state' length.") @test_throws "Encountered errors while parsing the initial levels of basins." Ribasim.get_storages_from_levels(
        basin, Float64[],
    )

    # Converting from storages to levels and back should return the same storages
    storages = range(0.0, 2 * storage_to_level.t[end], 50)
    levels = [Ribasim.get_level_from_storage(basin, 1, s) for s in storages]
    storages_ = [Ribasim.get_storage_from_level(basin, 1, l) for l in levels]
    @test storages ≈ storages_

    # At or below bottom the storage is 0
    @test Ribasim.get_storage_from_level(basin, 1, 0.0) == 0.0
    @test Ribasim.get_storage_from_level(basin, 1, -1.0) == 0.0
end

@testitem "Expand logic_mapping" begin
    using Ribasim: NodeID
    using DataStructures: OrderedDict

    logic_mapping = [OrderedDict{String, String}() for _ in 1:2]
    logic_mapping[1]["*T*"] = "foo"
    logic_mapping[2]["FF"] = "bar"
    node_id = NodeID.(:DiscreteControl, [1, 2], [1, 2])

    logic_mapping_expanded = Ribasim.expand_logic_mapping(logic_mapping, node_id)

    @test logic_mapping_expanded[1][Bool[1, 1, 1]] == "foo"
    @test logic_mapping_expanded[1][Bool[0, 1, 1]] == "foo"
    @test logic_mapping_expanded[1][Bool[1, 1, 0]] == "foo"
    @test logic_mapping_expanded[1][Bool[0, 1, 0]] == "foo"
    @test logic_mapping_expanded[2][Bool[0, 0]] == "bar"
    @test length.(logic_mapping_expanded) == [4, 1]

    new_truth_state = "duck"
    new_control_state = "quack"
    logic_mapping[2][new_truth_state] = new_control_state

    @test_throws "Truth state '$new_truth_state' contains illegal characters or is empty." Ribasim.expand_logic_mapping(
        logic_mapping,
        node_id,
    )

    delete!(logic_mapping[2], new_truth_state)

    new_truth_state = ""
    new_control_state = "bar"
    logic_mapping[1][new_truth_state] = new_control_state

    @test_throws "Truth state '' contains illegal characters or is empty." Ribasim.expand_logic_mapping(
        logic_mapping,
        node_id,
    )

    delete!(logic_mapping[1], new_truth_state)

    new_truth_state = "FTT"
    new_control_state = "foo"
    logic_mapping[1][new_truth_state] = new_control_state

    # This should not throw an error, as although "FTT" for node_id = 1 is already covered above, this is consistent
    Ribasim.expand_logic_mapping(logic_mapping, node_id)

    new_truth_state = "TTF"
    new_control_state = "bar"
    logic_mapping[1][new_truth_state] = new_control_state

    @test_throws "AssertionError: Multiple control states found for DiscreteControl #1 for truth state `TTF`: [\"bar\", \"foo\"]." Ribasim.expand_logic_mapping(
        logic_mapping,
        node_id,
    )
end

@testitem "Jacobian sparsity" begin
    using SparseArrays: sparse, findnz

    # Basic model; inner Jacobian
    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    model = Ribasim.Model(toml_path)
    J_inner = model.integrator.cache.nlsolver.cache.linsolve.cache_inner.A.J
    J_inner.nzval .= 1
    rows_expected = [1, 2, 1, 2, 3, 4, 2, 3, 4, 2, 3, 4]
    cols_expected = [1, 1, 2, 2, 2, 2, 3, 3, 3, 4, 4, 4]
    J_inner_expected =
        sparse(rows_expected, cols_expected, true, size(J_inner)...)
    @test J_inner == J_inner_expected

    # PID control; standard Jacobian
    toml_path = normpath(@__DIR__, "../../generated_testmodels/pid_control/ribasim.toml")
    config = Ribasim.Config(toml_path; solver_reduced_implicit_solve = false)
    model = Ribasim.Model(config)
    (; jac_prototype) = model.integrator.f
    jac_prototype.nzval .= 1
    # rows, cols, _ = findnz(jac_prototype)
    rows_expected = [1, 2, 3, 4, 1, 2, 3, 4, 1, 2, 3, 4, 1]
    cols_expected = [1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4]
    jac_prototype_expected =
        sparse(rows_expected, cols_expected, true, size(jac_prototype)...)
    @test jac_prototype == jac_prototype_expected

    # Continuous Control; standard_Jacobian
    toml_path = normpath(@__DIR__, "../../generated_testmodels/outlet_continuous_control/ribasim.toml")
    config = Ribasim.Config(toml_path; solver_reduced_implicit_solve = false)
    model = Ribasim.Model(config)
    (; jac_prototype) = model.integrator.f
    jac_prototype.nzval .= 1
    rows_expected = repeat(1:5, 5)
    cols_expected = repeat(1:5; inner = 5)
    jac_prototype_expected =
        sparse(rows_expected, cols_expected, true, size(jac_prototype)...)
    @test jac_prototype == jac_prototype_expected
end

@testitem "UserDemand inflow depends on the storage of its own source Basin" begin
    using SparseArrays: nzrange, rowvals

    # The UserDemands take water from different Basins
    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/small_primary_secondary_network/ribasim.toml",
    )
    model = Ribasim.Model(toml_path)
    (; flow_ranges) = model.integrator.p.p_independent
    (; jac_flow) = model.integrator.cache.nlsolver.cache.W.J.cache
    flow_input_ranges = jac_flow.ranges
    ∂flow_∂flow_input = jac_flow.jac
    rows = rowvals(∂flow_∂flow_input)

    inflow_flow_idxs = flow_ranges.horizontal.user_demand_inflow
    @test length(inflow_flow_idxs) == 2
    for flow_idx in inflow_flow_idxs
        # The uplink storage inputs this inflow depends on
        storage_cols = filter(flow_input_ranges.storage_uplink) do col
            flow_idx in view(rows, nzrange(∂flow_∂flow_input, col))
        end
        @test storage_cols == [flow_input_ranges.storage_uplink[flow_idx]]
    end
end

@testitem "Solver algorithm" begin
    using LinearSolve: KLUFactorization, LHLFactorization
    using OrdinaryDiffEqNonlinearSolve: NLNewton
    using OrdinaryDiffEqBDF: NordsieckBDF

    model =
        Ribasim.Model(normpath(@__DIR__, "../../generated_testmodels/bucket/ribasim.toml"))
    (; alg) = model.integrator

    @test alg isa NordsieckBDF
    @test alg.step_limiter! == Ribasim.limit_flow!
    @test alg.nlsolve == NLNewton()
    @test alg.linsolve ==
        Ribasim.config.RibasimLinearSolve(KLUFactorization(; check_pattern = false), true)

    dense_solver = Ribasim.config.Solver(; sparse = false)
    dense_alg = Ribasim.config.algorithm(dense_solver)
    @test dense_alg.linsolve == Ribasim.config.RibasimLinearSolve(LHLFactorization(), true)
end

@testitem "Step limiter does not enforce Pump min_flow_rate" begin
    using SciMLBase: step!

    model = Ribasim.Model(
        normpath(@__DIR__, "../../generated_testmodels/pump_discrete_control/ribasim.toml"),
    )
    (; integrator) = model
    (; p, uprev) = integrator
    step!(integrator)

    # The level reduction factors are applied after clamping to min_flow_rate, so they can
    # bring the flow below it, down to 0. The step limiter must allow that, otherwise it
    # forces a flow that the physics has switched off.
    p.p_independent.pump.min_flow_rate[1].u .= 1.0
    u = copy(integrator.u)
    u.flow.horizontal.pump[1] = uprev.flow.horizontal.pump[1]
    Ribasim.limit_flow!(u, integrator, p, integrator.t)
    @test u.flow.horizontal.pump[1] == uprev.flow.horizontal.pump[1]

    # Negative flow is still clamped
    u.flow.horizontal.pump[1] = uprev.flow.horizontal.pump[1] - 1.0
    Ribasim.limit_flow!(u, integrator, p, integrator.t)
    @test u.flow.horizontal.pump[1] == uprev.flow.horizontal.pump[1]
end

@testitem "Residual scaling" begin
    using Ribasim.DiffEqBase: calculate_residuals, calculate_residuals!

    model =
        Ribasim.Model(normpath(@__DIR__, "../../generated_testmodels/bucket/ribasim.toml"))
    internalnorm = model.integrator.opts.internalnorm
    @test internalnorm isa Ribasim.InternalNorm

    # The states are cumulative, so give them a large magnitude with a small change
    # over the step; this is where the two possible scalings differ most.
    u₀ = fill!(similar(model.integrator.u), 1.0e6)
    u₁ = u₀ .+ 2.0
    ũ = fill!(similar(u₀), 1.0)
    abstol, reltol, t = 1.0, 1.0e-4, 0.0

    in_place = similar(ũ)
    calculate_residuals!(in_place, ũ, u₀, u₁, abstol, reltol, internalnorm, t)
    out_of_place = calculate_residuals(ũ, u₀, u₁, abstol, reltol, internalnorm, t)

    # The nonlinear solver uses the out-of-place method to weigh its Newton increment,
    # so it must scale identically to the error estimate, which uses the in-place one.
    @test out_of_place ≈ in_place
    # Scaling is by the change over the step, not by the magnitude of the state.
    @test all(≈(1.0 / (abstol + 2.0 * reltol)), out_of_place)

    # Some algorithms such as Tsit5 pass the threading mode explicitly, which must not
    # fall back to the generic DiffEqBase method that scales by the state magnitude.
    for thread in (Ribasim.Serial(), Ribasim.Threaded())
        with_thread = similar(ũ)
        calculate_residuals!(with_thread, ũ, u₀, u₁, abstol, reltol, internalnorm, t, thread)
        @test with_thread ≈ in_place
    end

    # Since only the change over the step matters, a large offset of the cumulative states
    # must not change the residuals, whichever entry point is used.
    offset = 1.0e9
    shifted_in_place = similar(ũ)
    shifted_threaded = similar(ũ)
    calculate_residuals!(
        shifted_in_place, ũ, u₀ .+ offset, u₁ .+ offset, abstol, reltol, internalnorm, t
    )
    calculate_residuals!(
        shifted_threaded, ũ, u₀ .+ offset, u₁ .+ offset, abstol, reltol, internalnorm, t,
        Ribasim.Serial(),
    )
    shifted_out_of_place = calculate_residuals(
        ũ, u₀ .+ offset, u₁ .+ offset, abstol, reltol, internalnorm, t
    )
    @test shifted_in_place ≈ in_place
    @test shifted_threaded ≈ in_place
    @test shifted_out_of_place ≈ in_place
end

@testitem "Residual scaling Tsit5" begin
    using Ribasim: OrdinaryDiffEqCore, SciMLBase
    using Ribasim.DiffEqBase: calculate_residuals!

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    config = Ribasim.Config(toml_path; solver_algorithm = "Tsit5")
    model = Ribasim.Model(config)
    (; integrator) = model
    (; cache) = integrator
    (; abstol, reltol, internalnorm) = integrator.opts

    # Let the cumulative states grow well beyond their change over a single step, so that
    # scaling by the change and scaling by the magnitude give different residuals.
    for _ in 1:10
        SciMLBase.step!(integrator)
    end
    OrdinaryDiffEqCore.perform_step!(integrator, cache)
    (; uprev, u, t) = integrator
    (; utilde, atmp) = cache

    expected = similar(atmp)
    calculate_residuals!(expected, utilde, uprev, u, abstol, reltol, internalnorm, t)
    by_magnitude = @. utilde / (abstol + max(abs(uprev), abs(u)) * reltol)
    @test !(expected ≈ by_magnitude)
    # The error estimate that Tsit5 computed itself must use our scaling
    @test atmp ≈ expected
end

@testitem "reduction_factor" begin
    using Ribasim: reduction_factor
    @test reduction_factor(-2.0, 2.0) === 0.0
    @test reduction_factor(0.0f0, 2.0) === 0.0f0
    @test reduction_factor(0.0, 2.0) === 0.0
    @test reduction_factor(1.0f0, 2.0) === 0.5f0
    @test reduction_factor(1.0, 2.0) === 0.5
    @test reduction_factor(3.0f0, 2.0) === 1.0f0
    @test reduction_factor(3.0, 2.0) === 1.0
    @test reduction_factor(Inf, 2.0) === 1.0
    @test reduction_factor(-Inf, 2.0) === 0.0
end

@testitem "Previous storage is tracked without concentration" begin
    using SciMLBase: step!

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    config = Ribasim.Config(toml_path; experimental_concentration = false)
    model = Ribasim.Model(config)
    (; integrator) = model
    (; basin) = integrator.p.p_independent
    (; current_storage) = integrator.p.current_basin_properties

    # The step limiter estimates the lowest storage over a time step from this.
    # The storage is recomputed at the same time after the update, up to round-off.
    for _ in 1:3
        step!(integrator)
        @test basin.storage_prev_dt ≈ current_storage
    end
end

@testitem "Low storage reserve" begin
    model = Ribasim.Model(normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml"))
    (; basin) = model.integrator.p.p_independent
    (; depth_threshold) = model.config.solver

    # An empty Basin keeps a depth of 1% of depth_threshold
    reserve_depth = Ribasim.low_storage_reserve_depth(depth_threshold)
    @test reserve_depth ≈ 0.001
    for i in eachindex(basin.node_id)
        bottom = Ribasim.basin_bottom(basin, basin.node_id[i])
        reserve = basin.low_storage_reserve[i]
        @test Ribasim.get_level_from_storage(basin, i, reserve) ≈ bottom + reserve_depth
        # Outflows are switched off at the reserve, not at zero storage
        @test Ribasim.low_storage_factor(0.0, basin, i) == 0
        @test Ribasim.low_storage_factor(reserve, basin, i) == 0
        @test 0 < Ribasim.low_storage_factor(2reserve, basin, i) < 1
        @test Ribasim.low_storage_factor(basin.low_storage_threshold[i], basin, i) == 1
    end
end

@testitem "Step limiter keeps evaporation and infiltration above the low storage reserve" begin
    using SciMLBase: step!

    model = Ribasim.Model(normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml"))
    (; integrator) = model
    (; p) = integrator
    step!(integrator)
    (; uprev, t) = integrator
    # The limiter bounds flows over the step that was just taken
    integrator.dt = t - integrator.tprev
    (; current_storage) = p.current_basin_properties
    reserve = p.p_independent.basin.low_storage_reserve[1]

    # Evaporate 1 m³ more than the storage of Basin 1 over the last timestep
    u = copy(integrator.u)
    (; vertical) = u.flow
    Ribasim.isoutofdomain(u, p, t)
    vertical.evaporation[1] += current_storage[1] + 1.0
    @test Ribasim.isoutofdomain(u, p, t)

    # The limiter reduces infiltration and evaporation over the step to keep the reserve
    infiltration_before = vertical.infiltration[1]
    evaporation_before = vertical.evaporation[1]
    Ribasim.limit_flow!(u, integrator, p, t)
    @test !Ribasim.isoutofdomain(u, p, t)
    @test current_storage[1] ≈ reserve
    removed = (infiltration_before - vertical.infiltration[1]) + (evaporation_before - vertical.evaporation[1])
    @test removed ≈ 1.0 + reserve
    @test vertical.infiltration[1] >= uprev.flow.vertical.infiltration[1]
    @test vertical.evaporation[1] >= uprev.flow.vertical.evaporation[1]
end

@testitem "Node types" begin
    using Ribasim:
        node_types,
        node_type,
        table_types,
        node_kinds,
        NodeType,
        ParametersIndependent,
        AbstractParameterNode,
        snake_case

    @test node_types == [
        :Basin,
        :ContinuousControl,
        :DiscreteControl,
        :FlowBoundary,
        :FlowDemand,
        :Junction,
        :LevelBoundary,
        :LevelDemand,
        :LinearResistance,
        :ManningResistance,
        :Observation,
        :Outlet,
        :PidControl,
        :Pump,
        :TabulatedRatingCurve,
        :Terminal,
        :UserDemand,
    ]
    # Terminal has no tables
    no_tables = (:Terminal,)
    @test unique(node_type.(table_types)) == filter(!in(no_tables), node_types)
    @test collect(keys(node_kinds)) == node_types
    for node_type in node_types
        # Observation is not in Parameters
        node_type == :Observation && continue
        NodeType.T(node_type)
        # It has a struct which is added to Parameters
        T = getproperty(Ribasim, node_type)
        @test T <: AbstractParameterNode
        @test hasfield(ParametersIndependent, snake_case(node_type))
    end
end

@testitem "unsafe_array" begin
    a = [1.0, 2.0, 3.0]
    b = [4.0, 5.0, 6.0]
    x = vcat(a, b)

    y = Ribasim.unsafe_array(view(x, 4:6))
    @test y isa Vector{Float64}
    @test y == b
    # changing the input changes the output; no data copy is made
    x[5] = 10.0
    @test y[2] === 10.0
end

@testitem "find_index" begin
    using Ribasim: find_index
    using DataStructures: OrderedSet
    s = OrderedSet([:a, :b, :c])
    @test find_index(:a, s) === 1
    @test find_index(:c, s) === 3
    @test_throws "not found" find_index(:d, s)
end

@testitem "log_negative_mass" begin
    using Ribasim: NodeID, log_negative_mass
    using DataStructures: OrderedSet
    substances = OrderedSet([:a, :b])
    message = "Basin #1 has negative mass -2.0 for substance b"
    @test_logs (:error, message) log_negative_mass(NodeID(:Basin, 1, 1), [1.0, -2.0], substances)
end

@testitem "@threaded" begin
    using Ribasim: @threaded, parallel_foreach, parallel_chunks, chunk_range

    # Each index is visited exactly once, also with more chunks than threads
    for indices in (1:1, 1:7, 5:104, 1:1000), n_chunks in (1, 3, 16)
        visits = zeros(Int, 1000)
        parallel_foreach(i -> visits[i] += 1, indices, n_chunks)
        @test visits == [i in indices ? 1 : 0 for i in 1:1000]
    end

    # The chunks of several loops cover each of them once, also an empty one, and each chunk
    # is taken once
    chunk_visits = zeros(Int, 16)
    a_visits = zeros(Int, 100)
    b_visits = zeros(Int, 5)
    empty_chunks = zeros(Bool, 16)
    parallel_chunks(16) do k
        chunk_visits[k] += 1
        foreach(i -> a_visits[i] += 1, chunk_range(1:100, k, 16))
        foreach(i -> b_visits[i] += 1, chunk_range(1:5, k, 16))
        empty_chunks[k] = isempty(chunk_range(1:0, k, 16))
    end
    @test all(==(1), chunk_visits)
    @test all(==(1), a_visits)
    @test all(==(1), b_visits)
    @test all(empty_chunks)

    # `continue` skips to the next index, both in a plain loop and in parallel tasks
    for min_chunk_size in (1, 1000)
        visits = zeros(Int, 100)
        @threaded min_chunk_size for i in 1:100
            iseven(i) && continue
            for j in 1:2
                # A nested loop keeps its own `continue`
                j == 1 && continue
                visits[i] += 1
            end
        end
        @test visits == [isodd(i) ? 1 : 0 for i in 1:100]
    end

    # An error in a chunk is only thrown once no task writes anymore, since the other chunks
    # may still be writing
    finished = zeros(Bool, 100)
    @test_throws "error in first chunk" parallel_foreach(1:100, 4) do i
        i == 1 && error("error in first chunk")
        sleep(0.001)
        finished[i] = true
    end
    finished_at_throw = copy(finished)
    sleep(0.1)
    @test finished == finished_at_throw

    # An error in another chunk is thrown as well
    @test_throws "error in last chunk" parallel_foreach(1:100, 4) do i
        i == 100 && error("error in last chunk")
    end
end

@testitem "relaxed_root basic behavior" begin
    using Ribasim: relaxed_root

    # Test for x = 0
    @test relaxed_root(0.0, 1.0e-3) == 0.0

    # Test for x > threshold
    @test relaxed_root(2.0, 1.0) ≈ sqrt(2.0)
    @test relaxed_root(-2.0, 1.0) ≈ -sqrt(2.0)

    # Test at threshold boundary
    eps = 1.0e-3
    x = eps
    y1 = relaxed_root(x, eps)
    y2 = sqrt(x)
    @test y1 ≈ y2 atol = 1.0e-12

    x = -eps
    y1 = relaxed_root(x, eps)
    y2 = -sqrt(abs(x))
    @test y1 ≈ y2 atol = 1.0e-12

    # Test half way threshold, relative diff is not more than 20 %
    x = eps / 2
    y1 = relaxed_root(x, eps)
    y2 = sqrt(eps / 2)
    @test y1 ≈ y2 atol = 0.2

    # Test for very small epsilon
    @test relaxed_root(1.0e-8, 1.0e-8) ≈ sqrt(1.0e-8)
    @test relaxed_root(-1.0e-8, 1.0e-8) ≈ -sqrt(1.0e-8)
end

@testitem "with_flag macro" begin
    using Ribasim: @with_flag, ParametersMutable

    p = (; p_mutable = ParametersMutable())

    # Sets the flag during the expression and returns the value of the expression
    @test @with_flag(:ad_active, p, p.p_mutable.ad_active)
    @test !p.p_mutable.ad_active
    @test @with_flag(:ad_active, p, 1 + 1) == 2

    # Restores the previous value, also when nested or when the expression throws
    @with_flag :ad_active p begin
        @with_flag :ad_active p nothing
        @test p.p_mutable.ad_active
    end
    @test !p.p_mutable.ad_active
    @test_throws "boom" @with_flag(:ad_active, p, error("boom"))
    @test !p.p_mutable.ad_active

    # Only a literal Symbol is accepted as flag
    @test_throws Exception macroexpand(@__MODULE__, :(@with_flag some_variable p nothing))
end

@testitem "skip_low_storage_factor flag" begin
    using Ribasim: Ribasim, @with_flag

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    model = Ribasim.Model(toml_path)
    (; p, t) = model.integrator
    (; basin, linear_resistance, manning_resistance, tabulated_rating_curve, pump) =
        p.p_independent

    # Halfway between the reserve and the threshold the factor is strictly between 0 and 1
    half_storage(i) = (basin.low_storage_reserve[i] + basin.low_storage_threshold[i]) / 2
    storage(id) = id.is_basin ? half_storage(id.idx) : 0.0
    factor(id) = id.is_basin ? Ribasim.low_storage_factor(storage(id), basin, id.idx) : 1.0

    # While the flag is set the factor is 1, both when it is computed and when it is cached
    id = basin.node_id[1]
    p.current_basin_properties.current_low_storage_factor[1] = 0.5
    get_factor() = Ribasim.get_low_storage_factor(storage(id), p, id)
    for ad_active in (false, true)
        p.p_mutable.ad_active = ad_active
        @test get_factor() ≈ 0.5
        @test @with_flag(:skip_low_storage_factor, p, get_factor()) == 1
        @test get_factor() ≈ 0.5
    end

    # The flows are reduced by the factor of the Basin the water comes from, unless skipped
    pump_flow(node, node_id, s_a, s_b, p, t) = Ribasim.pump_or_outlet_flow(
        node, node_id, s_a, s_b, p, t, 1.0e-4, p.time_dependent_cache.pump
    )
    raw_flows = Float64[]
    for (node, flow) in (
            (linear_resistance, Ribasim.linear_resistance_flow),
            (manning_resistance, Ribasim.manning_resistance_flow),
            (tabulated_rating_curve, Ribasim.tabulated_rating_curve_flow),
            (pump, pump_flow),
        )
        @test !isempty(node.node_id)
        for node_id in node.node_id
            a = node.inflow_link[node_id.idx].link[1]
            b = node.downstream_level_id[node_id.idx]
            args = (node, node_id, storage(a), storage(b), p, t)
            @with_flag :ad_active p begin
                q = flow(args...)
                q_raw = @with_flag :skip_low_storage_factor p flow(args...)
                @test q ≈ factor(q_raw > 0 ? a : b) * q_raw
                push!(raw_flows, q_raw)
            end
        end
    end
    @test any(!iszero, raw_flows)

    # The flag replaces the keyword arguments
    for flow in (
            Ribasim.linear_resistance_flow,
            Ribasim.manning_resistance_flow,
            Ribasim.tabulated_rating_curve_flow,
            Ribasim.pump_or_outlet_flow,
        )
        @test all(m -> !(:apply_low_storage_factor in Base.kwarg_decl(m)), methods(flow))
    end
end

@testitem "ParametersMutable is concretely typed" begin
    using Ribasim: ParametersMutable

    @test all(isconcretetype, fieldtypes(ParametersMutable))
end

@testitem "set_storage_derivative!" begin
    import JuMP

    toml_path = normpath(
        @__DIR__, "../../generated_testmodels/linear_resistance_demand/ribasim.toml"
    )
    model = Ribasim.Model(toml_path)
    allocation_model = only(model.integrator.p.p_independent.allocation.allocation_models)
    (; problem, scaling) = allocation_model
    constraint = first(problem[:linear_resistance_constraint])

    for (derivative, basin_id) in
        zip((2.0, -3.0), allocation_model.node_ids_in_subnetwork.basin_ids_subnetwork)
        Ribasim.set_storage_derivative!(allocation_model, constraint, basin_id, derivative)
        storage_change = problem[:basin_storage_change][basin_id]
        # The constraint is flow - ∂q/∂S * ΔS = ..., in scaled units
        @test JuMP.normalized_coefficient(constraint, storage_change) ≈
            -derivative * scaling.storage / scaling.flow
    end

    # It replaces the level based version
    # A session with Revise keeps the name of a removed function, without methods
    old_name = :set_partial_derivative_wrt_level!
    @test !isdefined(Ribasim, old_name) || isempty(methods(getfield(Ribasim, old_name)))
end

@testitem "Allocation problems agree numerically" begin
    import JuMP
    import BasicModelInterface as BMI

    # For the duration of the refactor: unlike "Allocation problem consistency" this
    # allows rounding differences with the reference files
    include("../../utils/utils.jl")
    number = r"(?<![\w#.])\d+(\.\d+)?([eE][-+]?\d+)?(?![\w#.])"
    structure(problem) = replace(problem, number => "N")
    numbers(problem) = [parse(Float64, m.match) for m in eachmatch(number, problem)]

    compared = String[]
    for toml_path in get_testmodels()
        model_name = basename(dirname(toml_path))
        reference_dir = normpath(@__DIR__, "data/allocation_problems", model_name)
        isdir(reference_dir) || continue
        model = Ribasim.Model(toml_path)
        BMI.update_until(model, 86400.0)

        for allocation_model in model.integrator.p.p_independent.allocation.allocation_models
            (; problem, subnetwork_id) = allocation_model
            file_name = "allocation_problem_$subnetwork_id.lp"
            path = joinpath(mktempdir(), file_name)
            JuMP.write_to_file(problem, path)
            current = read(path, String)
            reference = read(joinpath(reference_dir, file_name), String)

            same_structure = structure(current) == structure(reference)
            same_numbers = same_structure && all(
                isapprox.(numbers(current), numbers(reference); rtol = 1.0e-10, atol = 1.0e-13),
            )
            same_numbers || @error "Allocation problem differs" model_name subnetwork_id
            @test same_numbers
            push!(compared, model_name)
        end
    end
    @test !isempty(compared)
end

@testitem "Rating curve capacity uses the area of its inflow Basin" begin
    import JuMP

    toml_path = normpath(@__DIR__, "../../generated_testmodels/allocation_example/ribasim.toml")
    model = Ribasim.Model(toml_path)
    (; p, t) = model.integrator
    (; tabulated_rating_curve, allocation) = p.p_independent
    (; current_area) = p.current_basin_properties

    # The index of this rating curve differs from that of its inflow Basin
    node_id = only(tabulated_rating_curve.node_id)
    inflow_id = tabulated_rating_curve.inflow_link[node_id.idx].link[1]
    @test inflow_id.idx != node_id.idx
    allocation_model = only(
        am for am in allocation.allocation_models if
            node_id in am.node_ids_in_subnetwork.tabulated_rating_curve_ids_subnetwork
    )

    tabulated_rating_curve.allocation_controlled[node_id.idx] = true
    Ribasim.update_control_states!(allocation_model, p.p_independent)
    current_area .= 1000.0 .* eachindex(current_area)
    Ribasim.set_simulation_data!(allocation_model, tabulated_rating_curve, p, t)

    qh = tabulated_rating_curve.interpolations[
        tabulated_rating_curve.current_interpolation_index[node_id.idx](t),
    ]
    h = Ribasim.get_level(0.0, p, inflow_id, t)
    factor = Ribasim.level_reduction_factor(tabulated_rating_curve, node_id, p, t)
    ∂q_∂s = factor * Ribasim.forward_diff(qh, h) / current_area[inflow_id.idx]
    @test ∂q_∂s != 0

    (; problem, scaling) = allocation_model
    constraint = problem[:tabulated_rating_curve_capacity_constraint][node_id]
    storage_change = problem[:basin_storage_change][inflow_id]
    @test JuMP.normalized_coefficient(constraint, storage_change) ≈
        -∂q_∂s * scaling.storage / scaling.flow
end
