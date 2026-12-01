@testitem "Pump discrete control" begin
    using Ribasim: NodeID, OrderedDict
    using SciMLBase: get_du
    using Dates: DateTime
    using NCDatasets: NCDataset

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/pump_discrete_control/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    (; p_independent) = model.integrator.p
    (; discrete_control, pump, graph) = p_independent

    # Control input(flow rates)
    pump_control_mapping = pump.control_mapping
    @test only(
        pump_control_mapping[(NodeID(:Pump, 4, p_independent), "off")].scalar_update,
    ).value == 0
    @test only(
        pump_control_mapping[(NodeID(:Pump, 4, p_independent), "on")].scalar_update,
    ).value == 1.0e-5

    logic_mapping::Vector{OrderedDict{Vector{Bool}, String}} = [
        OrderedDict(
            [true, true] => "on",
            [true, false] => "off",
            [false, false] => "on",
            [false, true] => "off",
        ),
        OrderedDict([true] => "inactive", [false] => "active"),
    ]

    @test discrete_control.logic_mapping == logic_mapping

    # Control result
    control_path = normpath(dirname(toml_path), "results/control.nc")
    NCDataset(control_path) do control
        @test discrete_control.record.control_node_id == [5, 6, 5, 5, 6]
        @test discrete_control.record.control_node_id == control["control_node_id"][:]
        @test discrete_control.record.truth_state == ["TF", "F", "FF", "FT", "T"]
        @test discrete_control.record.truth_state == control["truth_state"][:]
        @test discrete_control.record.control_state ==
            ["off", "active", "on", "off", "inactive"]
        @test discrete_control.record.control_state == control["control_state"][:]
    end

    level = Ribasim.get_storages_and_levels(model).level
    t = Ribasim.tsaves(model)

    # Control times
    t_1 = discrete_control.record.time[3]
    t_1_index = findfirst(>=(t_1), t)
    @test level[1, t_1_index] <=
        discrete_control.compound_variables[1][1].threshold_high[1](0)

    t_2 = discrete_control.record.time[4]
    t_2_index = findfirst(>=(t_2), t)
    @test level[2, t_2_index] >=
        discrete_control.compound_variables[1][2].threshold_high[1](0)

    du = get_du(model.integrator)
    @test all(x -> isapprox(x, 0; atol = 1.0e-10), du.flow.horizontal.linear_resistance)
    @test all(x -> isapprox(x, 0; atol = 1.0e-10), du.flow.horizontal.pump)
end

@testitem "Flow condition control" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/flow_condition/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    (; discrete_control, flow_boundary) = model.integrator.p.p_independent

    Δt = discrete_control.compound_variables[1][1].subvariables[1].look_ahead

    t = Ribasim.tsaves(model)
    t_control = discrete_control.record.time[2]
    t_control_index = searchsortedfirst(t, t_control)

    threshold_high = discrete_control.compound_variables[1][1].threshold_high[1](0)
    flow_t_control = flow_boundary.flow_rate[1](t_control)
    flow_t_control_ahead = flow_boundary.flow_rate[1](t_control + Δt)

    @test !isapprox(flow_t_control, threshold_high; rtol = 0.005)
    @test isapprox(flow_t_control_ahead, threshold_high, rtol = 0.005)
end

@testitem "Transient level boundary condition control" begin
    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/level_boundary_condition/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    (; discrete_control, level_boundary) = model.integrator.p.p_independent

    Δt = discrete_control.compound_variables[1][1].subvariables[1].look_ahead

    t = Ribasim.tsaves(model)
    t_control = discrete_control.record.time[2]
    t_control_index = searchsortedfirst(t, t_control)

    threshold_high = discrete_control.compound_variables[1][1].threshold_high[1](0)
    level_t_control = level_boundary.level[1](t_control)
    level_t_control_ahead = level_boundary.level[1](t_control + Δt)

    @test level_t_control < threshold_high
    @test level_t_control_ahead >= threshold_high
end

@testitem "PID control" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/pid_control/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    (; basin, pid_control, flow_boundary) = model.integrator.p.p_independent

    level = Ribasim.get_storages_and_levels(model).level[1, :]
    t = Ribasim.tsaves(model)

    target_itp = pid_control.target[1]

    idx_level_reached = 700

    level_demand = pid_control.target[1](0)

    eps = 5.0e-3
    # Initial convergence to target level
    @test all(@. abs(level[180:330] - level_demand) < eps)
    # Later closeness to target level
    @test all(
        @. abs(level[idx_level_reached:end] - target_itp(t[idx_level_reached:end])) < 5.0e-2
    )
end

@testitem "TabulatedRatingCurve control" begin
    using Dates: Date
    import BasicModelInterface as BMI

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/tabulated_rating_curve_control/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.Model(toml_path)
    (; discrete_control, tabulated_rating_curve) = model.integrator.p.p_independent
    (; current_interpolation_index, interpolations) = tabulated_rating_curve

    index_high, index_low = 1, 2
    @test interpolations[index_high].t[end] == 1.0
    @test interpolations[index_low].t[end] == 1.2

    # Take a timestep to make discrete control set the rating curve to "high"
    BMI.update(model)
    @test only(current_interpolation_index)(0.0) == index_high
    # Then run to completion
    Ribasim.solve!(model)

    # it takes some months to fill the Basin above 0.5 m
    # with the initial "high" control_state
    @test discrete_control.record.control_state == ["high", "low"]
    @test discrete_control.record.time[1] == 0.0
    t = Ribasim.datetime_since(discrete_control.record.time[2], model.config.starttime)
    @test Date(t) == Date("2020-03-9")
    # then the rating curve is updated to the "low" control_state
    @test only(current_interpolation_index)(0.0) == index_low
end

@testitem "ManningResistance control" begin
    import BasicModelInterface as BMI

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/manning_resistance_control/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)
    (; discrete_control, manning_resistance) = model.integrator.p.p_independent

    # Initially open, closed once the level of Basin 1 drops below the threshold
    @test discrete_control.record.control_state == ["open", "closed"]
    @test discrete_control.record.time[1] == 0.0
    t_closed = discrete_control.record.time[2]
    @test 0 < t_closed < model.integrator.t

    # Closed ManningResistance stops draining: the level stays at the threshold
    level_1 = BMI.get_value_ptr(model, "basin.level")[1]
    @test 7.8 < level_1 < 8.0
end

@testitem "Set PID target with DiscreteControl" begin
    using Ribasim: NodeID

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/discrete_control_of_pid_control/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    # The PID integral states are not in `state_id`, logging them used to throw a BoundsError
    @test isnothing(Ribasim.log_bottlenecks(model))
    (; p_independent) = model.integrator.p
    (; discrete_control, pid_control) = p_independent

    t = Ribasim.tsaves(model)
    level = Ribasim.get_storages_and_levels(model).level[1, :]

    target_high = pid_control.control_mapping[
        (
            NodeID(:PidControl, 6, p_independent),
            "target_high",
        ),
    ].itp_update_constant[1].value.u[1]
    target_low = pid_control.control_mapping[
        (
            NodeID(:PidControl, 6, p_independent),
            "target_low",
        ),
    ].itp_update_constant[1].value.u[1]

    t_target_jump = discrete_control.record.time[2]
    t_idx_target_jump = searchsortedlast(t, t_target_jump)

    @test isapprox(level[t_idx_target_jump], target_high, atol = 1.0e-1)
    @test isapprox(level[end], target_low, atol = 1.0e-1)
end

@testitem "Compound condition" begin
    using Ribasim: NodeID, SubVariable

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/compound_variable_condition/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    (; p_independent) = model.integrator.p
    (; discrete_control) = p_independent
    (; compound_variables, record) = discrete_control

    compound_variable = only(only(compound_variables))

    @test compound_variable.subvariables[1] == SubVariable(;
        listen_node_id = NodeID(:FlowBoundary, 2, p_independent),
        variable = "flow_rate",
        weight = 0.5,
        look_ahead = 0.0,
    )
    @test compound_variable.subvariables[2] == SubVariable(;
        listen_node_id = NodeID(:FlowBoundary, 3, p_independent),
        variable = "flow_rate",
        weight = 0.5,
        look_ahead = 0.0,
    )
    @test record.time ≈ [0.0, model.integrator.t / 2] rtol = 1.0e-2
    @test record.truth_state == ["F", "T"]
    @test record.control_state == ["Off", "On"]
end

@testitem "Compound variable functions and nesting" begin
    using Logging: NullLogger, with_logger
    using StructArrays: StructVector
    using Ribasim: CompoundVariable, NodeID, NodeType, Schema, VariableFunction,
        compound_variable_value, continuous_control_compound_variable,
        parse_subvariable_function

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/compound_variable_condition/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.Model(toml_path)
    (; p) = model.integrator
    node_ids_all = Ribasim.get_node_ids(toml_path)
    # The errors are logged before they are thrown
    throws(f, message) = @test_throws message with_logger(f, NullLogger())

    # The flow rate q of FlowBoundary #3 goes from 0 to 2 over the simulation, so it is 1 halfway
    t = 0.5 * Ribasim.seconds_since(model.config.endtime, model.config.starttime)
    V = Schema.DiscreteControl.Variable
    rows = StructVector(
        [
            # 1: 3 * (2q + 1)^2
            V(6, 1, 3, "flow_rate", 2.0, 0.0, "power(2)", 3.0, 1.0),
            # 2: 0.5 * exp(0.1 * compound variable 1)
            V(6, 2, missing, "compound_variable.1", 0.1, 0.0, "exponential", 0.5, 0.0),
            # 3: sqrt(q + 3) + 1 / (compound variable 2)
            V(6, 3, 3, "flow_rate", 1.0, 0.0, "power(0.5)", 1.0, 3.0),
            V(6, 3, missing, "compound_variable.2", 1.0, 0.0, "inverse", 1.0, 0.0),
            # 4: sqrt(q - 3), outside the domain
            V(6, 4, 3, "flow_rate", 1.0, 0.0, "power(0.5)", 1.0, -3.0),
            # 5 and 6 refer to each other, 7 to itself
            V(6, 5, missing, "compound_variable.6", 1.0, 0.0, "identity", 1.0, 0.0),
            V(6, 6, missing, "compound_variable.5", 1.0, 0.0, "identity", 1.0, 0.0),
            V(6, 7, missing, "compound_variable.7", 1.0, 0.0, "identity", 1.0, 0.0),
            # Invalid references
            V(6, 8, missing, "compound_variable.99", 1.0, 0.0, "identity", 1.0, 0.0),
            V(6, 9, missing, "compound_variable.1", 1.0, 3600.0, "identity", 1.0, 0.0),
            V(6, 10, 3, "compound_variable.1", 1.0, 0.0, "identity", 1.0, 0.0),
            V(6, 11, missing, "flow_rate", 1.0, 0.0, "identity", 1.0, 0.0),
            # 12: 50 + q, 13 and 14: a constant is not obtained from a node or a time series
            V(6, 12, missing, "one", 1.0, 0.0, "identity", 50.0, 0.0),
            V(6, 12, 3, "flow_rate", 1.0, 0.0, "identity", 1.0, 0.0),
            V(6, 13, 3, "one", 1.0, 0.0, "identity", 50.0, 0.0),
            V(6, 14, missing, "one", 1.0, 3600.0, "identity", 50.0, 0.0),
        ],
    )
    definitions = Dict{Int32, StructVector}(
        id => filter(row -> row.compound_variable_id == id, rows) for
            id in unique(rows.compound_variable_id)
    )
    parse_compound(id) = CompoundVariable(
        definitions[id],
        NodeType.DiscreteControl,
        node_ids_all;
        definitions,
    )
    value(id) = compound_variable_value(parse_compound(id), zeros(1), zeros(1), p, t)

    @test only(parse_compound(1).subvariables).plain == false
    @test only(parse_compound(2).subvariables).nested == 1
    @test value(1) ≈ 27
    @test value(2) ≈ 0.5 * exp(2.7)
    @test value(3) ≈ 2 + 1 / (0.5 * exp(2.7))
    @test isnan(value(4))
    @test value(12) ≈ 51

    throws(() -> parse_compound(5), "Invalid `variable`.")
    throws(() -> parse_compound(7), "Invalid `variable`.")
    throws(() -> parse_compound(8), "Invalid `variable`.")
    throws(() -> parse_compound(9), "Invalid `look_ahead`.")
    throws(() -> parse_compound(10), "Invalid `listen_node_id`.")
    throws(() -> parse_compound(11), "Invalid `listen_node_id`.")
    throws(() -> parse_compound(13), "Invalid `listen_node_id`.")
    throws(() -> parse_compound(14), "Invalid `look_ahead`.")

    node_id = NodeID(:FlowBoundary, 2, p.p_independent)
    @test parse_subvariable_function("identity", node_id) == (VariableFunction.Identity, 1.0)
    @test parse_subvariable_function("inverse", node_id) == (VariableFunction.Inverse, 1.0)
    @test parse_subvariable_function("power(-2)", node_id) == (VariableFunction.Power, -2.0)
    @test parse_subvariable_function(" power( 1.5 ) ", node_id) == (VariableFunction.Power, 1.5)
    throws(() -> parse_subvariable_function("power(x)", node_id), "Invalid `function`.")
    throws(() -> parse_subvariable_function("power(Inf)", node_id), "Invalid `function`.")
    throws(() -> parse_subvariable_function("cos", node_id), "Invalid `function`.")

    # A compound variable outside the domain of its function stops DiscreteControl,
    # as NaN compares false to every threshold
    compound_variable = only(only(p.p_independent.discrete_control.compound_variables))
    compound_variable.subvariables[1] = only(parse_compound(4).subvariables)
    throws(
        () -> Ribasim.apply_discrete_control!(model.integrator),
        "Errors encountered when applying DiscreteControl",
    )

    # ContinuousControl #8 of this model listens to the flow rate of LinearResistance #2
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/outlet_continuous_control/ribasim.toml")
    node_ids_all = Ribasim.get_node_ids(toml_path)
    node_id = NodeID(NodeType.ContinuousControl, 8, node_ids_all)
    C = Schema.ContinuousControl.Variable
    parse_continuous(rows...) =
        continuous_control_compound_variable(StructVector(collect(rows)), node_id, node_ids_all)
    root = C(8, missing, missing, "compound_variable.1", 1.0, 0.0, "power(2)", 1.0, 0.0)
    definition = C(8, 1, 2, "flow_rate", 1.0, 0.0, "identity", 1.0, 0.0)

    compound_variable = parse_continuous(root, definition)
    @test only(compound_variable.subvariables).nested == 1
    @test only(only(compound_variable.nested).subvariables).plain
    # Without a compound variable for the node to listen to
    throws(() -> parse_continuous(definition), "Invalid `compound_variable_id`.")
    # A compound variable that nothing refers to is validated too
    unused = C(8, 2, 2, "flow_rate", 1.0, 0.0, "cos", 1.0, 0.0)
    throws(() -> parse_continuous(root, definition, unused), "Invalid `function`.")
end

@testitem "Flow through node control" begin
    using DataFrames: DataFrame

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/connector_node_flow_condition/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)

    (; p_independent) = model.integrator.p
    (; starttime, discrete_control) = p_independent
    (; record) = discrete_control
    @test record.truth_state == ["T", "F"]
    @test record.control_state == ["On", "Off"]

    t_switch = Ribasim.datetime_since(record.time[2], starttime)
    flow_table = DataFrame(Ribasim.flow_data(model))
    @test all(filter(:time => time -> time <= t_switch, flow_table).flow_rate .> -1.0e-12)
    @test all(
        isapprox.(
            filter(:time => time -> time > t_switch, flow_table).flow_rate,
            0;
            atol = 5.0e-6,
        ),
    )
end

@testitem "Outlet continuous control" begin
    using DataFrames: DataFrame

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/outlet_continuous_control/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    flow_data = DataFrame(Ribasim.flow_data(model))

    function get_link_flow(from_node_id, to_node_id)
        data = filter(
            [:from_node_id, :to_node_id] =>
                (a, b) -> (a == from_node_id) && (b == to_node_id),
            flow_data,
        )
        return data.flow_rate
    end

    inflow = get_link_flow(2, 3)
    @test get_link_flow(3, 4) ≈ max.(0.6 .* inflow, 0) rtol = 1.0e-3
    @test get_link_flow(4, 6) ≈ max.(0.6 .* inflow, 0) rtol = 1.0e-3
    @test get_link_flow(3, 5) ≈ max.(0.4 .* inflow, 0) rtol = 1.0e-3
    @test get_link_flow(5, 7) ≈ max.(0.4 .* inflow, 0) rtol = 1.0e-3
end

@testitem "ContinuousControl listens to a flow set by ContinuousControl" begin
    using DataFrames: DataFrame

    toml_path = normpath(@__DIR__, "../../generated_testmodels/chained_continuous_control/ribasim.toml")
    model = Ribasim.run(toml_path)
    @test success(model)

    # The compound variable of ContinuousControl #9 is computed after the flow of Outlet #4,
    # which is set by ContinuousControl #8
    (; control_order) = model.integrator.p.p_independent
    @test [level.compound_idx for level in control_order] == [[1], [], [2], []]
    @test [level.continuous_idx for level in control_order] == [[], [1], [], [2]]

    flow_data = DataFrame(Ribasim.flow_data(model))
    get_link_flow(from_node_id, to_node_id) =
        filter(row -> row.from_node_id == from_node_id && row.to_node_id == to_node_id, flow_data).flow_rate
    inflow = get_link_flow(2, 3)
    # Where the inflow changes sign within a saveat interval, the mean flows of the Outlets
    # are not proportional to the mean inflow
    positive = inflow .> 0
    @test get_link_flow(3, 4)[positive] ≈ 0.6 .* inflow[positive] rtol = 1.0e-3
    # Outlet #5 follows 2/3 of Outlet #4, before it saw a flow of 0
    @test get_link_flow(3, 5) ≈ (2 / 3) .* get_link_flow(3, 4) rtol = 1.0e-3
    @test get_link_flow(3, 5)[positive] ≈ 0.4 .* inflow[positive] rtol = 1.0e-3
    @test maximum(get_link_flow(3, 5)) > 1.0e-3
end

@testitem "PidControl derivative term sees a flow set by ContinuousControl" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/pid_continuous_control/ribasim.toml")
    model = Ribasim.Model(toml_path)
    (; u, p, t) = model.integrator
    (; control_order, pid_control, basin) = p.p_independent

    # The flow of Outlet #2 into the listened Basin is computed before the flow of Pump #4
    @test [level.compound_idx for level in control_order] == [[1], [], []]
    @test [level.continuous_idx for level in control_order] == [[], [1], []]
    @test [level.pid_idx for level in control_order] == [[], [], [1]]

    # The PID controlled flow solves its implicit equation with the storage rate of Basin #3
    # including all flows, so also the flow of Outlet #2
    du = zero(u)
    Ribasim.water_balance!(du, u, p, t)
    q_pid = du.flow.horizontal.pump[1]
    @test du.flow.horizontal.outlet[1] > 1.0e-3
    dstorage = Ribasim.formulate_dstorage_single_basin(du.flow, p.p_independent, basin.node_id[1]; t)
    pid_error = pid_control.target[1](t) - p.current_basin_properties.current_level[1]
    area = p.current_basin_properties.current_area[1]
    K_p = pid_control.proportional[1](t)
    K_d = pid_control.derivative[1](t)
    @test q_pid > 0
    @test q_pid ≈ K_p * pid_error + K_d * (0.0 - dstorage / area)

    Ribasim.solve!(model)
    @test success(model)
    level = Ribasim.get_storages_and_levels(model).level[1, :]
    @test level[end] ≈ pid_control.target[1](t) atol = 1.0e-2
end

@testitem "PidControl derivative term is in the Jacobian when it is zero at initialization" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/pid_derivative_switch/ribasim.toml")
    model = Ribasim.Model(toml_path)
    @test model.integrator.p.p_independent.pid_control.has_derivative_term == [true]
    Ribasim.solve!(model)
    @test success(model)

    # The derivative is 0 at initialization and nonzero after day 20. Without its entries in the
    # sparsity pattern the reduced Jacobian is wrong after the switch: 6418 steps instead of ~240.
    @test model.integrator.stats.naccept < 1000
end

@testitem "Circular dependency in the control of flows" begin
    using Logging

    toml_path = normpath(@__DIR__, "../../generated_testmodels/invalid_circular_control/ribasim.toml")
    logger = TestLogger()
    with_logger(logger) do
        @test_throws "Circular dependency in the control of flows." Ribasim.Model(toml_path)
    end
    messages = [string(log.message) for log in logger.logs if log.level == Logging.Error]
    @test messages == [
        """
        Circular dependency in the control of flows, so they cannot be computed one after the other:
          the flow of Outlet #4 set by ContinuousControl #8
          which depends on the variables ContinuousControl #8 listens to
          which depends on the flow of Outlet #5 set by ContinuousControl #9
          which depends on the variables ContinuousControl #9 listens to
          which depends on the flow of Outlet #4 set by ContinuousControl #8""",
    ]
end

@testitem "Continuous control variable functions" begin
    using DataFrames: DataFrame

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/continuous_control_functions/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)

    flow_data = DataFrame(Ribasim.flow_data(model))
    link_flow(from, to) = filter(
        [:from_node_id, :to_node_id] => (a, b) -> a == from && b == to,
        flow_data,
    ).flow_rate

    # Compound variable 1 is the flow rate 2 of FlowBoundary #1 plus the flow rate q of
    # TabulatedRatingCurve #7, and the outlet flow rate is the sum of the terms with all
    # functions applied. The saved flows are means over a day, in which q changes by 2%.
    q = link_flow(3, 7)
    @test 2.5 < q[1] < q[end] < 3.5
    expected = @. 2 * (0.01 * (2.0 + q) + 0.5)^2 + # nested, power(2)
        0.4 * exp(-0.5 * 2.0) + # exponential
        0.3 / (2.0 * q) + # inverse
        0.1 * sqrt(0.5 * q) + # power(0.5)
        0.1 # one
    @test link_flow(3, 4) ≈ expected rtol = 1.0e-4
end

@testitem "Condition on a compound variable that refers to another" begin
    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/nested_compound_variable_condition/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    (; compound_variables, record) = model.integrator.p.p_independent.discrete_control

    # Only the compound variable with a condition belongs to the node, the other is nested in it
    compound_variable = only(only(compound_variables))
    @test length(only(compound_variable.nested).subvariables) == 2
    # As in the "Compound condition" test, where the condition is on the nested compound variable
    @test record.time ≈ [0.0, model.integrator.t / 2] rtol = 1.0e-2
    @test record.truth_state == ["F", "T"]
    @test record.control_state == ["Off", "On"]
end

@testitem "Concentration discrete control" begin
    using DataFrames: DataFrame

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/concentration_condition/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    flow_data = DataFrame(Ribasim.flow_data(model))
    flow_link_0 = filter(:link_id => id -> id == 0, flow_data)
    t = Ribasim.seconds_since.(flow_link_0.time, model.config.starttime)
    itp =
        model.integrator.p.p_independent.basin.concentration_data.concentration_external[1]["concentration_external.kryptonite"]
    concentration = itp.(t)
    threshold = 0.5
    above_threshold = concentration .> threshold
    @test all(isapprox.(flow_link_0.flow_rate[above_threshold], 1.0e-3, rtol = 1.0e-2))
    @test all(isapprox.(flow_link_0.flow_rate[.!above_threshold], 0.0, atol = 1.0e-5))
end

@testitem "Transient discrete control condition" begin
    using DataInterpolations.ExtrapolationType: Periodic
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/transient_condition/ribasim.toml")
    @test ispath(toml_path)

    model = Ribasim.run(toml_path)
    (; record, compound_variables) = model.integrator.p.p_independent.discrete_control

    itp = compound_variables[1][1].threshold_high[1]
    @test itp.extrapolation_left == Periodic
    @test itp.extrapolation_right == Periodic

    t_condition_change = itp.t[2]

    @test record.control_node_id == [4, 4, 4]
    @test record.truth_state == ["T", "F", "T"]
    @test record.control_state == ["B", "A", "B"]

    # Control state changes precisely when the condition changes
    @test record.time[1:2] ≈ [0, t_condition_change]
end

@testitem "Circular flow with hysteresis control" begin
    using NCDatasets: NCDataset

    toml_path = normpath(@__DIR__, "../../generated_testmodels/circular_flow/ribasim.toml")
    @test ispath(toml_path)
    # lossless results, to compare levels to the control thresholds
    model = Ribasim.run(Ribasim.Config(toml_path; results_significant_bits = 0))

    control_times = NCDataset(normpath(dirname(toml_path), "results/control.nc")) do ds
        ds["time"][:]
    end
    control_truth_states = NCDataset(normpath(dirname(toml_path), "results/control.nc")) do ds
        ds["truth_state"][:]
    end

    NCDataset(normpath(dirname(toml_path), "results/basin.nc")) do ds
        basin_times = ds["time"][:]
        basin_node_ids = ds["node_id"][:]
        basin_levels = ds["level"]  # 2D array [time, node]

        # Find node 6 index
        node6_idx = findfirst(==(6), basin_node_ids)
        level6 = basin_levels[node6_idx, :]

        # Pump is initially off because level is below 0.9
        t0 = control_times[1]
        @test control_truth_states[1] == "F"
        @test level6[findfirst(>=(t0), basin_times)] <= 0.9 + 1.0e-10

        # Switches on when level exceeds 0.95
        t1 = control_times[2]
        @test control_truth_states[2] == "T"
        @test level6[findfirst(>=(t1), basin_times)] > 0.95

        # And only switches off when level goes below 0.9 again
        t2 = control_times[3]
        @test control_truth_states[3] == "F"
        @test level6[findfirst(>=(t2), basin_times)] <= 0.9 + 1.0e-2
    end
end

@testitem "DiscreteControl interval" begin
    using Logging: Warn, with_logger

    toml_path = normpath(@__DIR__, "../../generated_testmodels/circular_flow/ribasim.toml")
    @test ispath(toml_path)

    function control_times(interval)
        config = Ribasim.Config(toml_path; solver_discrete_control_interval = interval)
        model = Ribasim.run(config)
        @test success(model)
        return model.integrator.p.p_independent.discrete_control.record.time
    end

    times = control_times(0.0)
    @test !all(t -> isinteger(t / 86400.0), times)

    # Control state changes only happen at multiples of the interval
    times_daily = control_times(86400.0)
    @test length(times_daily) > 2
    @test all(t -> isinteger(t / 86400.0), times_daily)
    @test length(times_daily) < length(times)

    @test_throws "Invalid TOML config." Ribasim.Config(
        toml_path;
        solver_discrete_control_interval = -1.0,
    )

    # Rapid control state changes give a single warning per node, and don't stop the run
    function oscillation_warnings(min_interval)
        config = Ribasim.Config(toml_path; solver_min_discrete_control_interval = min_interval)
        logger = TestLogger()
        model = with_logger(logger) do
            Ribasim.run(config)
        end
        @test success(model)
        return filter(log -> contains(log.message, "min_discrete_control_interval"), logger.logs)
    end

    @test isempty(oscillation_warnings(0.0))
    logs = oscillation_warnings(1.0e9)
    @test length(logs) == 1
    @test only(logs).level == Warn
end

@testitem "Storage condition" begin
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/storage_condition/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    storage = Ribasim.get_storages_and_levels(model).storage[1, :]
    @test all(storage .< 7500 + 6)
end

@testitem "Control state change renews the time dependent cache" begin
    using Ribasim: NodeID, ParameterUpdate, trivial_constant_itp

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/pump_discrete_control/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.Model(toml_path)
    (; p, u, t) = model.integrator
    (; pump) = p.p_independent
    pump_id = NodeID(:Pump, 4, p.p_independent)
    du = similar(u)

    # Let the control state "on" also set the maximum flow rate to zero
    push!(
        pump.control_mapping[(pump_id, "on")].itp_update_constant,
        ParameterUpdate(
            :max_flow_rate,
            trivial_constant_itp(; val = 0.0),
            Ref(pump.max_flow_rate, pump_id.idx),
        ),
    )

    Ribasim.set_control_params!(p, pump_id, "off")
    Ribasim.water_balance!(du, u, p, t)
    Ribasim.set_control_params!(p, pump_id, "on")
    # The right hand side at the same time uses the new maximum flow rate
    Ribasim.water_balance!(du, u, p, t)
    @test du.flow.horizontal.pump[pump_id.idx] == 0
end

@testitem "Listen to Junction flow rate" begin
    using DataFrames: DataFrame

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/junction_control/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    flow = DataFrame(Ribasim.flow_data(model))
    function q(from_node_id, to_node_id)
        return flow.flow_rate[(flow.from_node_id .== from_node_id) .& (flow.to_node_id .== to_node_id)]
    end

    # The flow rates that the control nodes listen to
    @test q(3, 2) ≈ q(4, 3) .- q(3, 5)
    @test q(2, 1) ≈ q(3, 2) .+ q(7, 2)

    # ContinuousControl sets the Outlet to half of the flow rate of Junction 2
    @test q(1, 10) ≈ 0.5 .* q(2, 1) rtol = 1.0e-3

    # DiscreteControl switches on the Pump when the flow rate of Junction 3 exceeds
    # 5e-4, so when the increasing FlowBoundary reaches 1e-3, halfway the simulation
    control = DataFrame(Ribasim.discrete_control_data(model))
    @test control.control_state == ["off", "on"]
    t_switch = Ribasim.seconds_since(control.time[2], model.config.starttime)
    @test t_switch ≈ 15.5 * 86400 atol = 86400
    @test q(8, 6)[1] == 0
    @test q(8, 6)[end] ≈ 1.0e-4
end

@testitem "Compound variable value" begin
    using Ribasim: NodeID, CompoundVariable, SubVariable, compound_variable_value

    # The value of a compound variable that listens to a single variable, with distinct flows
    function listen(model_name)
        toml_path = normpath(@__DIR__, "../../generated_testmodels/$model_name/ribasim.toml")
        model = Ribasim.Model(toml_path)
        (; p) = model.integrator
        (; current_storage) = p.current_basin_properties
        flow = Ribasim.get_du(model.integrator).flow
        flow .= 1:length(flow)
        function value(listen_node_id, variable; weight = 1.0)
            compound_variable = CompoundVariable(;
                node_id = NodeID(:DiscreteControl, 1, 1),
                subvariables = [SubVariable(; listen_node_id, variable, weight, look_ahead = 0.0)],
            )
            return compound_variable_value(compound_variable, current_storage, flow, p, 0.0)
        end
        return value, flow, p.p_independent
    end

    value, flow, p_independent = listen("basic")
    for name in (:pump, :tabulated_rating_curve, :linear_resistance, :manning_resistance)
        node_ids = getfield(p_independent, name).node_id
        @test !isempty(node_ids)
        for id in node_ids
            @test value(id, "flow_rate") == getproperty(flow.horizontal, name)[id.idx]
        end
    end
    pump_id = first(p_independent.pump.node_id)
    @test value(pump_id, "flow_rate"; weight = 2.0) == 2 * flow.horizontal.pump[pump_id.idx]

    (; concentration_data) = p_independent.basin
    basin_id = last(p_independent.basin.node_id)
    substance_idx = length(concentration_data.substances)
    substance = collect(concentration_data.substances)[substance_idx]
    concentration_data.concentration_state[substance_idx, basin_id.idx] = 3.0
    @test value(basin_id, "concentration.$substance") == 3.0

    @test_throws "Cannot obtain variable `level` from $pump_id." value(pump_id, "level")
    @test_throws "Cannot obtain variable `flow_rate` from $basin_id." value(basin_id, "flow_rate")

    value, flow, p_independent = listen("outlet")
    for id in p_independent.outlet.node_id
        @test value(id, "flow_rate") == flow.horizontal.outlet[id.idx]
    end
end

@testitem "Truth state without control state" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/pump_discrete_control/ribasim.toml")
    model = Ribasim.Model(toml_path)
    id = first(model.integrator.p.p_independent.discrete_control.node_id)

    # Returns whether there was an error, and whether the control state changed
    result = @test_logs (:error, r"^No control state specified for DiscreteControl #\d+ for truth state") Ribasim.set_new_control_state!(
        model.integrator, id, Bool[],
    )
    @test result == (true, false)
end
