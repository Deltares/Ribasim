@testitem "Q(h) validation" begin
    import SQLite
    using Logging
    using Ribasim: NodeID, qh_interpolation, ScalarPCHIPInterpolation, OrderedDict

    node_id = NodeID(:TabulatedRatingCurve, 1, 1)
    level = [1.0, 2.0]
    flow_rate = [0.0, 0.1]
    itp = qh_interpolation(node_id, level, flow_rate)
    # constant extrapolation at the bottom end, linear extrapolation at the top end
    @test itp(0.0) ≈ 0.0
    @test itp(1.0) ≈ 0.0
    @test itp(1.5) ≈ 0.03125
    @test itp(2.0) ≈ 0.1
    @test itp(3.0) ≈ 0.25
    @test itp isa ScalarPCHIPInterpolation

    @test_logs (:error, "At least two datapoints are needed.") @test_throws "Errors occurred when parsing TabulatedRatingCurve #1." qh_interpolation(
        node_id, [1.0], [0.0],
    )

    toml_path = normpath(@__DIR__, "../../generated_testmodels/invalid_qh/ribasim.toml")
    @test ispath(toml_path)

    config = Ribasim.Config(toml_path)
    db_path = Ribasim.database_path(config)
    db = SQLite.DB(db_path)
    graph = Ribasim.create_graph(db, config)

    logger = TestLogger()
    with_logger(logger) do
        @test_throws "Errors occurred when parsing TabulatedRatingCurve #2." Ribasim.TabulatedRatingCurve(
            db,
            config,
            graph,
        )
    end
    close(db)

    @test length(logger.logs) == 2
    @test logger.logs[1].level == Error
    @test logger.logs[1].message == "The `flow_rate` must start at 0."
    @test logger.logs[2].level == Error
    @test logger.logs[2].message ==
        "The `flow_rate` cannot decrease with increasing `level`."
end

@testitem "Neighbor count validation" begin
    using Graphs: DiGraph
    using Logging
    using MetaGraphsNext: MetaGraph
    using Ribasim: NodeID, NodeMetadata, LinkMetadata, LinkType

    graph = MetaGraph(
        DiGraph();
        label_type = NodeID,
        vertex_data_type = NodeMetadata,
        edge_data_type = LinkMetadata,
        graph_data = nothing,
    )

    graph[NodeID(:Pump, 1, 1)] = NodeMetadata(:pump, 9, 0)
    graph[NodeID(:Basin, 2, 1)] = NodeMetadata(:pump, 9, 0)
    graph[NodeID(:Basin, 3, 1)] = NodeMetadata(:pump, 9, 0)
    graph[NodeID(:Basin, 4, 1)] = NodeMetadata(:pump, 9, 0)
    graph[NodeID(:Pump, 6, 1)] = NodeMetadata(:pump, 9, 0)

    function set_link_metadata!(id_1, id_2, link_type)
        graph[id_1, id_2] = LinkMetadata(; id = 0, type = link_type, link = (id_1, id_2))
        return nothing
    end

    set_link_metadata!(NodeID(:Basin, 2, 1), NodeID(:Pump, 1, 1), LinkType.flow)
    set_link_metadata!(NodeID(:Basin, 3, 1), NodeID(:Pump, 1, 1), LinkType.flow)
    set_link_metadata!(NodeID(:Pump, 6, 1), NodeID(:Basin, 2, 1), LinkType.flow)

    logger = TestLogger()
    with_logger(logger) do
        @test !Ribasim.valid_n_neighbors(:Pump, graph)
    end

    @test length(logger.logs) == 3
    @test logger.logs[1].level == Error
    @test logger.logs[1].message == "Pump #1 can have at most 1 flow inneighbor(s) (got 2)."
    @test logger.logs[2].level == Error
    @test logger.logs[2].message ==
        "Pump #1 must have at least 1 flow outneighbor(s) (got 0)."
    @test logger.logs[3].level == Error
    @test logger.logs[3].message ==
        "Pump #6 must have at least 1 flow inneighbor(s) (got 0)."

    @test_throws "'n_neighbor_bounds_flow' not defined for Val{:foo}()." Ribasim.n_neighbor_bounds_flow(
        :foo,
    )
    @test_throws "'n_neighbor_bounds_control' not defined for Val{:bar}()." Ribasim.n_neighbor_bounds_control(
        :bar,
    )
    @test_throws "'n_neighbor_bounds_listen' not defined for Val{:baz}()." Ribasim.n_neighbor_bounds_listen(
        :baz,
    )
end

@testitem "Junction group validation" begin
    import SQLite
    using Logging
    using MetaGraphsNext: edge_labels

    config = Ribasim.Config(
        normpath(@__DIR__, "../../generated_testmodels/junction_bidirectional/ribasim.toml"),
    )
    node_types = Dict(
        1 => :Basin, 2 => :Junction, 3 => :Junction, 4 => :Pump, 5 => :Outlet,
        6 => :UserDemand, 7 => :Basin, 8 => :Terminal, 9 => :UserDemand,
    )

    # Create the graph of the given links, with the error messages
    function create_graph(links)
        db = SQLite.DB()
        SQLite.execute(db, "CREATE TABLE Node (node_id, node_type, subnetwork_id, route_priority)")
        SQLite.execute(db, "CREATE TABLE Link (link_id, from_node_id, to_node_id, link_type)")
        for id in unique(Iterators.flatten(links))
            SQLite.execute(db, "INSERT INTO Node VALUES (?, ?, NULL, NULL)", (id, String(node_types[id])))
        end
        for (id, (from_id, to_id)) in enumerate(links)
            SQLite.execute(db, "INSERT INTO Link VALUES (?, ?, ?, 'flow')", (id, from_id, to_id))
        end
        logger = TestLogger()
        graph = with_logger(
            () -> try
                Ribasim.create_graph(db, config)
            catch end, logger
        )
        return graph, [log.message for log in logger.logs if log.level == Error]
    end
    as_ints(link) = (Int(link[1].value), Int(link[2].value))

    # Invalid groups
    for (links, message) in (
            ([(1, 2), (2, 3), (3, 1), (4, 2)], "The links of a Junction group must form a tree, without cycles."),
            ([(1, 2), (2, 3), (4, 2)], "Junction #3 must have at least 2 flow links (got 1)."),
            ([(1, 2), (7, 2)], "Junction #2 must have at least 1 flow inneighbor and 1 flow outneighbor (got 2 and 0), since its Junction group does not have exactly one Basin as a neighbor."),
            ([(1, 2), (2, 3), (2, 6), (3, 6)], "Duplicate link: a Junction group connects these nodes through multiple links."),
            ([(1, 2), (2, 4), (4, 3), (3, 2)], "Invalid link: the opposite link already exists (this is only allowed for UserDemand)."),
        )
        graph, errors = create_graph(links)
        @test isnothing(graph)
        @test errors == [message]
    end

    # With one Basin each neighbor connects to it, also a UserDemand in both directions,
    # whatever the direction of the links in the group
    graph, errors = create_graph([(2, 1), (3, 2), (2, 4), (3, 5), (6, 3), (3, 6)])
    @test isempty(errors)
    @test Set(as_ints.(edge_labels(graph))) == Set([(1, 4), (1, 5), (1, 6), (6, 1)])

    # Otherwise upstream neighbors connect to downstream ones along the direction of the links,
    # and the flow rate of a Junction is the sum of its incoming links
    graph, errors = create_graph([(1, 2), (2, 6), (2, 3), (7, 3), (3, 9)])
    @test isempty(errors)
    @test Set(as_ints.(edge_labels(graph))) == Set([(1, 6), (1, 9), (7, 9)])
    @test [Set((as_ints(link), sign) for (link, sign) in flows) for flows in graph.graph_data.junction_flows] ==
        [Set([((1, 6), 1), ((1, 9), 1)]), Set([((1, 9), 1), ((7, 9), 1)])]

    # A Terminal does not take the place of the Basin, nor connects to it
    graph, _ = create_graph([(1, 2), (2, 8)])
    logger = TestLogger()
    @test !with_logger(() -> Ribasim.valid_links(graph), logger)
    @test only(logger.logs).message == "Cannot connect a basin to a terminal."
end

@testitem "PidControl connectivity validation" begin
    using Graphs: DiGraph
    using Logging
    using MetaGraphsNext: MetaGraph
    using Ribasim: NodeID, NodeMetadata, LinkMetadata, NodeID, LinkType

    pid_control_node_id = NodeID.(:PidControl, [1, 6], 1)
    pid_control_listen_node_id = [NodeID(:Terminal, 3, 1), NodeID(:Basin, 5, 1)]

    graph = MetaGraph(
        DiGraph();
        label_type = NodeID,
        vertex_data_type = NodeMetadata,
        edge_data_type = LinkMetadata,
        graph_data = nothing,
    )

    graph[NodeID(:PidControl, 1, 1)] = NodeMetadata(:pid_control, 0, 0)
    graph[NodeID(:PidControl, 6, 1)] = NodeMetadata(:pid_control, 0, 0)
    graph[NodeID(:Pump, 2, 1)] = NodeMetadata(:pump, 0, 0)
    graph[NodeID(:Pump, 4, 1)] = NodeMetadata(:pump, 0, 0)
    graph[NodeID(:Terminal, 3, 1)] = NodeMetadata(:something_else, 0, 0)
    graph[NodeID(:Basin, 5, 1)] = NodeMetadata(:basin, 0, 0)
    graph[NodeID(:Basin, 7, 1)] = NodeMetadata(:basin, 0, 0)

    function set_link_metadata!(id_1, id_2, link_type)
        graph[id_1, id_2] = LinkMetadata(; id = 0, type = link_type, link = (id_1, id_2))
        return nothing
    end

    set_link_metadata!(NodeID(:Terminal, 3, 1), NodeID(:Pump, 4, 1), LinkType.flow)
    set_link_metadata!(NodeID(:Basin, 7, 1), NodeID(:Pump, 2, 1), LinkType.flow)
    set_link_metadata!(NodeID(:Pump, 2, 1), NodeID(:Basin, 7, 1), LinkType.flow)
    set_link_metadata!(NodeID(:Pump, 4, 1), NodeID(:Basin, 7, 1), LinkType.flow)

    set_link_metadata!(NodeID(:PidControl, 1, 1), NodeID(:Pump, 4, 1), LinkType.control)
    set_link_metadata!(NodeID(:PidControl, 6, 1), NodeID(:Pump, 2, 1), LinkType.control)

    logger = TestLogger()
    with_logger(logger) do
        @test !Ribasim.valid_pid_connectivity(
            pid_control_node_id,
            pid_control_listen_node_id,
            graph,
        )
    end

    @test length(logger.logs) == 2
    @test logger.logs[1].level == Error
    @test logger.logs[1].message ==
        "Listen node Terminal #3 of PidControl #1 is not a Basin"
    @test logger.logs[2].level == Error
    @test logger.logs[2].message ==
        "PID listened Basin #5 is not on either side of controlled Pump #2."
end

@testitem "DiscreteControl logic validation" setup = [ModelEdit] begin
    import SQLite
    using Logging
    using .ModelEdit: edited_model

    # A negative look ahead is already rejected when reading the table, so it is not
    # part of this validation
    toml_path = edited_model(
        "invalid_discrete_control",
        """UPDATE "DiscreteControl / variable" SET look_ahead = 0.0 WHERE look_ahead < 0""",
    )
    @test ispath(toml_path)

    cfg = Ribasim.Config(toml_path)
    db_path = Ribasim.database_path(cfg)
    db = SQLite.DB(db_path)
    (; p_independent) = Ribasim.Parameters(db, cfg)
    close(db)

    logger = TestLogger()
    with_logger(logger) do
        @test !Ribasim.valid_discrete_control(p_independent, cfg)
    end

    @test length(logger.logs) == 4
    @test logger.logs[1].level == Error
    @test logger.logs[1].message ==
        "DiscreteControl #5 has 3 condition(s), which is inconsistent with these truth state(s): [\"FFFF\"]."
    @test logger.logs[2].level == Error
    @test logger.logs[2].message ==
        "These control states from DiscreteControl #5 are not defined for controlled Pump #2: [\"foo\"]."
    @test logger.logs[3].level == Error
    @test logger.logs[3].message ==
        "Look ahead supplied for non-timeseries listen variable 'level' from listen node Basin #1."
    @test logger.logs[4].level == Error
    @test logger.logs[4].message ==
        "Look ahead for listen variable 'flow_rate' from listen node FlowBoundary #4 goes past timeseries end during simulation."
end

@testitem "Link type validation" begin
    import SQLite
    using Logging

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/invalid_link_types/ribasim.toml")
    @test ispath(toml_path)

    cfg = Ribasim.Config(toml_path)
    db_path = Ribasim.database_path(cfg)
    db = SQLite.DB(db_path)
    logger = TestLogger()
    with_logger(logger) do
        @test !Ribasim.valid_link_types(db)
    end
    close(db)

    @test length(logger.logs) == 2
    @test logger.logs[1].level == Error
    @test logger.logs[1].message ==
        "Invalid link type 'foo' for link #1 from node #1 to node #2."
    @test logger.logs[2].level == Error
    @test logger.logs[2].message ==
        "Invalid link type 'bar' for link #2 from node #2 to node #3."
end

@testitem "Subgrid validation" begin
    using Ribasim: valid_subgrid, NodeID
    using Logging

    node_to_basin = Dict(Int32(9) => NodeID(:Basin, 1, 1))

    logger = TestLogger()
    with_logger(logger) do
        @test !valid_subgrid(Int32(1), Int32(10), node_to_basin)
    end

    @test length(logger.logs) == 1
    @test logger.logs[1].level == Error
    @test logger.logs[1].message == "The node_id of the Basin / subgrid does not exist."
    @test logger.logs[1].kwargs[:node_id] == Int32(10)
    @test logger.logs[1].kwargs[:subgrid_id] == 1

    @test @test_logs valid_subgrid(Int32(1), Int32(9), node_to_basin)
end

@testitem "negative storage" begin
    import BasicModelInterface as BMI
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/linear_resistance/ribasim.toml")
    @test ispath(toml_path)
    dt = 1.0e10

    config = Ribasim.Config(
        toml_path;
        solver_algorithm = "Euler",
        solver_dt = dt,
        solver_saveat = Inf,
    )
    model = Ribasim.Model(config)
    @test_throws "Negative storages found at 2021-01-01T00:00:00." BMI.update_until(
        model,
        dt,
    )
end

@testitem "TabulatedRatingCurve upstream level validation" begin
    using Ribasim: valid_tabulated_curve_level
    using Logging

    toml_path = normpath(@__DIR__, "../../generated_testmodels/level_range/ribasim.toml")
    @test ispath(toml_path)
    invalid_level = -2.0

    config = Ribasim.Config(toml_path)
    model = Ribasim.Model(config)

    (; p_independent) = model.integrator.p

    (; graph, tabulated_rating_curve, basin) = p_independent
    tabulated_rating_curve.interpolations[1].t[2] = invalid_level

    logger = TestLogger()
    with_logger(logger) do
        @test !Ribasim.valid_tabulated_curve_level(graph, tabulated_rating_curve, basin)
    end

    @test length(logger.logs) == 1
    @test logger.logs[1].level == Error
    @test logger.logs[1].message ==
        "Lowest level of TabulatedRatingCurve #5 is lower than bottom of upstream Basin #1"
end

@testitem "Outlet upstream level validation" begin
    using Ribasim: valid_min_upstream_level!
    using DataInterpolations: ConstantInterpolation
    using Logging

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/level_boundary_condition/ribasim.toml",
    )
    @test ispath(toml_path)
    invalid_level = -2.0

    config = Ribasim.Config(toml_path)
    model = Ribasim.Model(config)

    (; p_independent) = model.integrator.p

    (; graph, outlet, basin) = p_independent
    outlet.min_upstream_level[1] = ConstantInterpolation(fill(invalid_level, 2), zeros(2))

    logger = TestLogger()
    with_logger(logger) do
        @test !Ribasim.valid_min_upstream_level!(graph, outlet, basin)
    end

    @test length(logger.logs) == 1
    @test logger.logs[1].level == Error
    @test logger.logs[1].message ==
        "Minimum upstream level of Outlet #4 is lower than bottom of upstream Basin #3"
end

@testitem "Convergence bottleneck" begin
    using Logging
    using IOCapture: capture
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/invalid_unstable/ribasim.toml")
    @test ispath(toml_path)

    (; output) = capture() do
        Ribasim.main(toml_path)
    end

    @test occursin(
        "Warning: Convergence bottlenecks in descending order of severity",
        output,
    )
    @test occursin("Pump #12 = ", output)
    @test occursin("Pump #32 = ", output)
    @test occursin("Pump #52 = ", output)
end

@testitem "Multiple control states without DiscreteControl" begin
    using Ribasim
    using Logging

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/invalid_control_states/ribasim.toml")
    @test ispath(toml_path)

    logger = TestLogger()
    with_logger(logger) do
        @test_throws "Errors encountered when parsing Pump data." Ribasim.Model(toml_path)
    end
    @test length(logger.logs) == 1
    @test logger.logs[1].level == Error
    @test logger.logs[1].message ==
        "Pump #2 has multiple control states but is not controlled by DiscreteControl, add a row without control_state to define its parameters."
end

@testitem "Node ID not in Node table" begin
    using Ribasim
    import SQLite
    using Logging

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")

    v = Ribasim.get_node_ids(toml_path)

    logger = TestLogger()
    with_logger(logger) do
        @test_throws "Node ID is of the wrong type" Ribasim.NodeID(:PidControl, 1, v)
    end

    with_logger(logger) do
        @test_throws "Node ID not found" Ribasim.NodeID(:Pump, 20, v)
    end
end

@testitem "Validate consistent basin initialization with invalid profiles" begin
    using Ribasim: Schema, validate_consistent_basin_initialization
    using StructArrays: StructVector

    # Profile with repeated levels
    levels_repeated = [0, 1, 1, 2, 3, 4]
    areas_valid = [1, 2, 3, 4, 5, 6]
    n = length(levels_repeated)
    node = fill(1, n)
    skipped = fill(missing, n)

    # Profile with repeated levels should give an error
    profiles_repeated_levels = StructVector{Schema.Basin.Profile}(;
        node_id = node,
        level = levels_repeated,
        area = areas_valid,
        storage = skipped,
    )
    @test !validate_consistent_basin_initialization(profiles_repeated_levels)

    # Profile with non-increasing storage should give an error
    levels_valid = [0, 1, 2, 3, 4, 5]
    storage_non_increasing = [10, 10, 9, 8, 8, 7]

    profiles_non_increasing_storage = StructVector{Schema.Basin.Profile}(;
        node_id = node,
        level = levels_valid,
        area = skipped,
        storage = storage_non_increasing,
    )
    @test !validate_consistent_basin_initialization(profiles_non_increasing_storage)

    # Profile with zero area at the bottom should give an error
    areas_with_zero = [0, 1, 2, 3, 4, 5]

    profiles_zero_area = StructVector{Schema.Basin.Profile}(;
        node_id = node,
        level = levels_valid,
        area = areas_with_zero,
        storage = skipped,
    )
    @test !validate_consistent_basin_initialization(profiles_zero_area)

    # Profile with no storage and area should error
    profiles_missing_data = StructVector{Schema.Basin.Profile}(;
        node_id = node,
        level = levels_valid,
        area = skipped,
        storage = skipped,
    )
    @test !validate_consistent_basin_initialization(profiles_missing_data)
end

@testitem "nested interpolations" begin
    using Ribasim: invalid_nested_interpolation_times
    using DataInterpolations: ConstantInterpolation, ExtrapolationType

    t = [1.0, 2.0, 3.0, 4.0]
    u1 = [1.0, 2.0, 3.0, 4.0]
    u2 = [6.0, 5.0, 4.0, 3.0]

    interpolations_min = [ConstantInterpolation(u1, t)]
    interpolations_max = [ConstantInterpolation(u2, t)]

    @test invalid_nested_interpolation_times(interpolations_min; interpolations_max) ==
        [4.0]

    extrapolation = ExtrapolationType.Linear
    interpolations_min = [
        ConstantInterpolation([0.88, 1.18], [0.3, 0.8]; extrapolation),
        ConstantInterpolation([1.1, 1.2], [0.1, 0.15]; extrapolation),
    ]
    @test isempty(invalid_nested_interpolation_times(interpolations_min))

    interpolations_max = [
        ConstantInterpolation([9.92, 9.901], [0.8, 0.99]; extrapolation),
        ConstantInterpolation([5.6488, 5.3976], [0.314, 0.628]; extrapolation),
    ]
    @test isempty(
        invalid_nested_interpolation_times(interpolations_min; interpolations_max),
    )
end

@testitem "Row checks match the Python schemas" begin
    using Dates: DateTime, @dateformat_str
    using InteractiveUtils: subtypes
    using Logging: NullLogger, with_logger
    using DataStructures: OrderedDict
    using StructArrays: StructVector
    using Ribasim: Table, sql_table_name, typed_columntable, valid_rows
    import TOML

    # The same cases are tested in python/ribasim/tests/test_validation.py
    cases = TOML.parsefile(normpath(@__DIR__, "data/table_checks.toml"))["case"]
    @test !isempty(cases)

    for case in cases
        T = only(filter(T -> sql_table_name(T) == case["table"], subtypes(Table)))
        columns = OrderedDict{Symbol, AbstractVector}()
        for name in unique(reduce(vcat, collect.(keys.(case["rows"]))))
            columns[Symbol(name)] = map(case["rows"]) do row
                value = get(row, name, missing)
                name == "time" ? DateTime(value, dateformat"yyyy-mm-dd HH:MM:SS") : value
            end
        end
        table = StructVector{T}(typed_columntable(columns, T))
        valid = with_logger(NullLogger()) do
            valid_rows(table)
        end
        @test valid == get(case, "valid", false)
    end
end

@testitem "Row checks" begin
    using Logging
    using StructArrays: StructVector
    using Ribasim: Schema, valid_rows

    function check(table)
        logger = TestLogger()
        valid = with_logger(() -> valid_rows(table), logger)
        return valid, [string(log.message) for log in logger.logs]
    end

    # bounds: missing values pass
    @test first(check(StructVector([Schema.UserDemand.Static(1, 1.0, 0.5, 0.0, Int32(1))])))
    valid, messages = check(
        StructVector(
            [
                Schema.UserDemand.Static(1, 1.0, 1.2, 0.0, Int32(1)),
                Schema.UserDemand.Static(2, -1.0, 0.5, 0.0, Int32(1)),
            ]
        ),
    )
    @test !valid
    @test messages == [
        "Invalid row in `UserDemand / static`: `return_factor` must be in [0.0, 1.0].",
        "Invalid row in `UserDemand / static`: `demand` must be in [0.0, Inf].",
    ]

    # not_all_zero
    table = StructVector(
        [
            Schema.ManningResistance.Static(1, 1.0, 0.03, 10.0, 0.0, missing),
            Schema.ManningResistance.Static(2, 1.0, 0.03, 0.0, 0.0, "flat"),
        ],
    )
    valid, messages = check(table)
    @test !valid
    @test length(messages) == 1
    @test occursin("`profile_width`, `profile_slope` cannot all be zero", only(messages))
end

@testitem "Table row uniqueness" begin
    using Logging
    using Dates: DateTime
    using StructArrays: StructVector
    using Ribasim: Schema, valid_unique_rows, sorted_table!

    pump_row(node_id, control_state, flow_rate = 1.0) = Schema.Pump.Static(
        node_id, flow_rate, missing, missing, missing, missing, control_state, missing,
    )

    # Identical values across control states are allowed
    pump = sorted_table!(
        StructVector([pump_row(1, "A"), pump_row(1, "B"), pump_row(1, missing), pump_row(2, "A")]),
    )
    @test valid_unique_rows(pump)

    pump = sorted_table!(
        StructVector(
            [
                pump_row(1, missing, 1.0),
                pump_row(1, "A", 1.0),
                pump_row(1, missing, 2.0),
                pump_row(1, "A", 2.0),
                pump_row(1, "A", 3.0),
                pump_row(2, "A"),
            ]
        ),
    )
    logger = TestLogger()
    with_logger(logger) do
        @test !valid_unique_rows(pump)
    end
    @test length(logger.logs) == 2
    @test logger.logs[1].level == Error
    @test logger.logs[1].message ==
        "Duplicate rows found in Pump / static for (node_id = 1, control_state = \"A\")."
    @test logger.logs[2].message ==
        "Duplicate rows found in Pump / static for (node_id = 1, control_state = missing)."

    user_demand = sorted_table!(
        StructVector(
            [
                Schema.UserDemand.Static(1, 1.0, 0.5, 0.0, Int32(1)),
                Schema.UserDemand.Static(1, 2.0, 0.5, 0.0, Int32(1)),
                Schema.UserDemand.Static(1, 2.0, 0.5, 0.0, Int32(2)),
            ]
        ),
    )
    logger = TestLogger()
    with_logger(logger) do
        @test !valid_unique_rows(user_demand)
    end
    @test only(logger.logs).message ==
        "Duplicate rows found in UserDemand / static for (node_id = 1, demand_priority = 1)."

    basin = StructVector(
        [
            Schema.Basin.Static(1, missing, missing, missing, 1.0, missing),
            Schema.Basin.Static(1, missing, missing, missing, 2.0, missing),
        ]
    )
    logger = TestLogger()
    with_logger(logger) do
        @test !valid_unique_rows(basin)
    end
    @test only(logger.logs).message ==
        "Duplicate rows found in Basin / static for (node_id = 1,)."

    # Tables other than static tables are validated too
    rating_curve = sorted_table!(
        StructVector(
            [
                Schema.TabulatedRatingCurve.Static(1, 0.0, 0.0, missing, missing, missing),
                Schema.TabulatedRatingCurve.Static(1, 0.0, 1.0, missing, missing, missing),
                Schema.TabulatedRatingCurve.Static(1, 1.0, 2.0, missing, missing, missing),
            ]
        ),
    )
    logger = TestLogger()
    with_logger(logger) do
        @test !valid_unique_rows(rating_curve)
    end
    @test only(logger.logs).message ==
        "Duplicate rows found in TabulatedRatingCurve / static for (node_id = 1, control_state = missing, level = 0.0)."

    time = DateTime(2020)
    condition = sorted_table!(
        StructVector(
            [
                Schema.DiscreteControl.Condition(1, 1, 1, 0.0, missing, time),
                Schema.DiscreteControl.Condition(1, 1, 1, 1.0, missing, time),
                Schema.DiscreteControl.Condition(1, 1, 2, 1.0, missing, missing),
            ]
        ),
    )
    logger = TestLogger()
    with_logger(logger) do
        @test !valid_unique_rows(condition)
    end
    @test only(logger.logs).message ==
        "Duplicate rows found in DiscreteControl / condition for (node_id = 1, compound_variable_id = 1, condition_id = 1, time = $(repr(time)))."

    # The same variable can be listened to multiple times
    variable = sorted_table!(
        StructVector(
            [
                Schema.DiscreteControl.Variable(1, 1, 2, "level", missing, 0.0, missing, missing, missing),
                Schema.DiscreteControl.Variable(1, 1, 2, "level", missing, 1.0, missing, missing, missing),
            ]
        ),
    )
    @test valid_unique_rows(variable)
end

@testitem "Number parameters constant over time" begin
    using Logging
    using Ribasim: NodeID, get_parameter_value

    node_id = NodeID(:UserDemand, 1, 1)

    val, valid = get_parameter_value(1:2, [1.0, 1.0], Float64, 0.0, node_id; from_static = false)
    @test valid
    @test val == 1.0

    # Constant values over time are fine, also if some are missing and replaced by the default
    val, valid = get_parameter_value(
        1:2,
        [0.0, missing],
        Float64,
        0.0,
        node_id;
        from_static = false,
    )
    @test valid

    logger = TestLogger()
    with_logger(logger) do
        _, valid = get_parameter_value(
            1:2,
            [1.0, 2.0],
            Float64,
            0.0,
            node_id;
            from_static = false,
            parameter_name = :min_level,
        )
        @test !valid
    end
    @test only(logger.logs).message ==
        "UserDemand #1 has multiple different values over time for 'min_level', which does not support time-varying values."
end

@testitem "UserDemand parameter validation" begin
    using Logging
    using Dates: DateTime
    using StructArrays: StructVector
    using Ribasim: Schema, valid_user_demand_parameters

    static = StructVector(
        [
            Schema.UserDemand.Static(1, 1.0, 0.5, 0.0, Int32(1)),
            Schema.UserDemand.Static(1, 2.0, 0.5, 0.0, Int32(2)),
            Schema.UserDemand.Static(2, 1.0, 0.5, 0.0, Int32(1)),
            Schema.UserDemand.Static(2, 2.0, 0.6, 0.0, Int32(2)),
            Schema.UserDemand.Static(3, 1.0, 0.5, 0.0, Int32(1)),
            Schema.UserDemand.Static(3, 2.0, 0.5, 1.0, Int32(2)),
        ]
    )
    logger = TestLogger()
    with_logger(logger) do
        @test !valid_user_demand_parameters(static)
    end
    @test length(logger.logs) == 2
    @test logger.logs[1].message ==
        "The return_factor and min_level of UserDemand #2 must be the same for all demand priorities."
    @test logger.logs[2].message ==
        "The return_factor and min_level of UserDemand #3 must be the same for all demand priorities."

    # Values can change over time, as long as they are the same per time
    t1, t2 = DateTime(2020), DateTime(2021)
    time = StructVector(
        [
            Schema.UserDemand.Time(1, t1, 1.0, 0.5, 0.0, Int32(1)),
            Schema.UserDemand.Time(1, t2, 1.0, 0.6, 0.0, Int32(1)),
            Schema.UserDemand.Time(1, t1, 2.0, 0.5, 0.0, Int32(2)),
            Schema.UserDemand.Time(1, t2, 2.0, 0.6, 0.0, Int32(2)),
        ]
    )
    @test valid_user_demand_parameters(time)

    time = StructVector(
        [
            Schema.UserDemand.Time(1, t1, 1.0, 0.5, 0.0, Int32(1)),
            Schema.UserDemand.Time(1, t1, 2.0, 0.6, 0.0, Int32(2)),
        ]
    )
    logger = TestLogger()
    with_logger(logger) do
        @test !valid_user_demand_parameters(time)
    end
    @test only(logger.logs).message ==
        "The return_factor and min_level of UserDemand #1 must be the same for all demand priorities."
end

@testitem "UserDemand without min_level" begin
    using DataFrames: DataFrame

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/user_demand_without_min_level/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    # Without a minimum level only the low storage reduction stops the abstraction,
    # so the Basin is drained to near its bottom of 0.0
    level = DataFrame(Ribasim.basin_data(model)).level
    @test last(level) < model.config.solver.depth_threshold
end

@testitem "UserDemand min_level above Basin bottom" begin
    using Logging

    toml_path = normpath(@__DIR__, "../../generated_testmodels/user_demand/ribasim.toml")
    @test ispath(toml_path)

    model = Ribasim.Model(toml_path)
    (; user_demand, basin) = model.integrator.p.p_independent

    # The model has min_levels at or above the Basin bottom of 0.0
    @test Ribasim.valid_user_demand_min_level_above_bottom(user_demand, basin)

    user_demand.min_level[1] = -1.0
    logger = TestLogger()
    with_logger(logger) do
        @test !Ribasim.valid_user_demand_min_level_above_bottom(user_demand, basin)
    end
    @test length(logger.logs) == 1
    @test logger.logs[1].level == Error
    @test logger.logs[1].message ==
        "The min_level of UserDemand #2 is below the bottom of source Basin #1. Set it at or above the bottom, or leave it empty for no minimum level."
end

@testitem "Node table validation" begin
    import SQLite
    using Logging

    db = SQLite.DB()
    SQLite.execute(db, "CREATE TABLE Node (node_id, node_type)")
    SQLite.execute(db, "CREATE TABLE Link (link_id, from_node_id, to_node_id, link_type)")
    for (node_id, node_type) in ((1, "Basin"), (2, "Pump"))
        SQLite.execute(db, "INSERT INTO Node VALUES (?, ?)", (node_id, node_type))
    end
    @test @test_logs Ribasim.valid_nodes(db)
    @test_logs Ribasim.database_warning(db)

    # Node IDs are unique over all node types
    SQLite.execute(db, "INSERT INTO Node VALUES (2, 'Outlet')")
    @test !(
        @test_logs (:error, "Multiple occurrences of node_id 2 found in Node table.") Ribasim.valid_nodes(db)
    )

    SQLite.execute(db, "ALTER TABLE Link ADD COLUMN subnetwork_id")
    @test_logs (:warn, r"'subnetwork_id' column in the 'Link' table is deprecated") Ribasim.database_warning(db)
    close(db)
end

@testitem "Time interpolation validation" begin
    using Ribasim: NodeID, valid_time_interpolation

    node_id = NodeID(:Pump, 1, 1)
    @test @test_logs valid_time_interpolation([0.0, 1.0, 2.0], [1.0, 2.0, 3.0], node_id, false)
    @test @test_logs valid_time_interpolation([0.0, 1.0, 2.0], [1.0, 2.0, 1.0], node_id, true)
    # A parameter that is not provided is NaN at all times
    @test @test_logs valid_time_interpolation([0.0, 1.0], [NaN, NaN], node_id, true)

    @test !(
        @test_logs (:error, r"Pump #1 has repeated times") valid_time_interpolation(
            [0.0, 1.0, 1.0], [1.0, 2.0, 3.0], node_id, false,
        )
    )
    @test !(
        @test_logs (:error, r"cyclic but in \(one of\) its time series the first and last value are not the same") valid_time_interpolation(
            [0.0, 1.0, 2.0], [1.0, 2.0, 3.0], node_id, true,
        )
    )
    @test !(
        @test_logs (:error, r"cyclic but \(one of\) its time series has fewer than 2 data points") valid_time_interpolation(
            [0.0], [1.0], node_id, true,
        )
    )
end

@testitem "Basin profile validation messages" begin
    using Logging
    using Ribasim: Schema, validate_consistent_basin_initialization
    using StructArrays: StructVector

    # Returns whether the profiles are valid, and the logs
    function validate(node_id, level, area, storage)
        profiles = StructVector{Schema.Basin.Profile}(; node_id, level, area, storage)
        logger = TestLogger()
        valid = with_logger(() -> validate_consistent_basin_initialization(profiles), logger)
        return valid, logger.logs
    end
    messages(logs, level) = [log.message for log in logs if log.level == level]

    valid, logs = validate([1], [0.0], [1.0], [missing])
    @test !valid
    @test messages(logs, Error) == ["Basin #1 profile must have at least two data points, got 1."]

    valid, logs = validate([1, 1, 1], [0.0, 1.0, 2.0], [1.0, missing, 3.0], [missing, missing, missing])
    @test !valid
    @test messages(logs, Error) == ["Basin has missing area input at node: 1"]

    valid, logs = validate([1, 1, 1], [0.0, 1.0, 2.0], [1.0, 2.0, 3.0], [0.0, missing, 4.0])
    @test !valid
    @test "Basin has missing storage input data at node: 1" in messages(logs, Error)

    # Basins with different kinds of profile input are valid, but reported
    valid, logs = validate(
        [1, 1, 2, 2, 3, 3],
        [0.0, 1.0, 0.0, 1.0, 0.0, 1.0],
        [1.0, 2.0, missing, missing, 1.0, 2.0],
        [missing, missing, 0.0, 1.0, 0.0, 1.5],
    )
    @test valid
    @test isempty(messages(logs, Error))
    @test messages(logs, Info) == [
        "Not all basins are initialised with the same input type",
        "Basins initialized with area-level input:",
        "Basins initialized with storage-level input:",
        "Basins initialized with area-level and storage-level input:",
    ]
    @test [log.kwargs[:node_ids] for log in logs[2:end]] == [[1], [2], [3]]
end

@testitem "Model validation errors" setup = [ModelEdit] begin
    using .ModelEdit: edited_model, error_messages

    # (model, SQL statement, thrown error, logged error)
    for (model_name, statement, error_message, message) in (
            (
                "pid_control",
                """UPDATE "PidControl / time" SET listen_node_id = 4""",
                "Invalid PidControl connectivity.",
                "Listen node LevelBoundary #4 of PidControl #5 is not a Basin",
            ),
            (
                "outlet_continuous_control",
                """UPDATE "Outlet / static" SET min_upstream_level = -100.0 WHERE node_id = 4""",
                "Invalid minimum upstream level of Outlet.",
                "Minimum upstream level of Outlet #4 is lower than bottom of upstream Basin #3",
            ),
            (
                "pid_control",
                """UPDATE "Pump / static" SET min_upstream_level = -100.0""",
                "Invalid minimum upstream level of Pump.",
                "Minimum upstream level of Pump #3 is lower than bottom of upstream Basin #2",
            ),
            (
                "level_demand_with_rating_curve",
                """UPDATE "TabulatedRatingCurve / static" SET level = -100.0 WHERE fid = 0""",
                "Invalid level of TabulatedRatingCurve.",
                "Lowest level of TabulatedRatingCurve #2 is lower than bottom of upstream Basin #1",
            ),
            (
                "trivial",
                "INSERT INTO Link (link_id, from_node_id, to_node_id, link_type) VALUES (102, 6, 0, 'flow')",
                "Invalid links found",
                "Duplicate link",
            ),
            (
                "trivial",
                "INSERT INTO Link (link_id, from_node_id, to_node_id, link_type) VALUES (102, 0, 6, 'flow')",
                "Invalid links found",
                "Invalid link: the opposite link already exists (this is only allowed for UserDemand).",
            ),
        )
        messages = error_messages(edited_model(model_name, statement), error_message)
        @test messages == [message]
    end
end

@testitem "Junction connectivity validation" setup = [ModelEdit] begin
    using .ModelEdit: edited_model, error_messages

    # Junction #22 and #23 divide the flow, and Junction #6 supplies UserDemand #8
    for (statement, message) in (
            (
                "DELETE FROM Link WHERE to_node_id = 22",
                "Junction #22 has rows in Junction / static but no inflow link.",
            ),
            (
                "UPDATE Node SET node_type = 'Pump' WHERE node_id = 3",
                "Junction #22 divides the flow or supplies a UserDemand, so it cannot flow into Pump #3: it has no level, and it can only flow into Basin, LevelBoundary, Terminal, UserDemand or Junction nodes.",
            ),
            (
                "UPDATE Node SET node_type = 'LinearResistance' WHERE node_id = 5",
                "Junction #23 divides the flow or supplies a UserDemand, so its inflow must come from a Pump, Outlet, TabulatedRatingCurve, FlowBoundary, UserDemand or such a Junction, not from LinearResistance #5.",
            ),
            (
                "INSERT INTO Link (link_id, from_node_id, to_node_id, link_type) VALUES (99, 4, 8, 'flow')",
                "UserDemand #8 must have either one or more Basin inflow links, or exactly one inflow link from a Junction that divides the flow or supplies a UserDemand.",
            ),
        )
        toml_path = edited_model("junction_fraction", statement)
        messages = error_messages(toml_path, "Invalid number of connections for certain node types.")
        @test message in messages
    end
end

@testitem "Subnetwork validation" setup = [ModelEdit] begin
    using .ModelEdit: edited_model, error_messages

    # Outlet #4 connects Basin #2 in the primary network to Basin #5 in subnetwork 2
    connection_error = "Errors detected in connections between primary network and secondary networks."
    for (statement, error_message, message) in (
            (
                """UPDATE "Outlet / static" SET allocation_controlled = 0""",
                connection_error,
                "This node connects the primary network to a secondary network without allocation_controlled set to true, which is not allowed.",
            ),
            (
                "UPDATE Node SET subnetwork_id = 2 WHERE node_id = 4",
                connection_error,
                "This node connects the primary network to a secondary network but is not an outlet or pump, which is not allowed.",
            ),
            (
                "UPDATE Node SET subnetwork_id = 3 WHERE node_id IN (2, 3, 4)",
                connection_error,
                "This node connects two secondary networks, which is not allowed.",
            ),
            (
                "UPDATE Node SET subnetwork_id = 1 WHERE node_id = 6",
                "Incomplete connectivity in subnetwork",
                "All nodes in subnetwork 1 should be connected",
            ),
            (
                """UPDATE "LevelDemand / static" SET demand_priority = (SELECT demand_priority FROM "UserDemand / static" LIMIT 1)""",
                "Invalid demand priorities detected.",
                "For demand priority 2 there are demands of both flow (UserDemand/FlowDemand) and storage (LevelDemand) type, this is not allowed because these demand types have different units.",
            ),
        )
        toml_path = edited_model("small_primary_secondary_network", statement)
        @test message in error_messages(toml_path, error_message)
    end
end
