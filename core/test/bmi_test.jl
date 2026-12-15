@testitem "adaptive timestepping" begin
    import BasicModelInterface as BMI
    using Ribasim: is_finished

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    model = BMI.initialize(Ribasim.Model, toml_path)
    @test BMI.get_time_units(model) == "s"
    dt0 = 2.8280652f-5
    @test BMI.get_time_step(model) ≈ dt0 atol = 5.0e-3
    @test BMI.get_start_time(model) === 0.0
    @test BMI.get_current_time(model) === 0.0
    endtime = BMI.get_end_time(model)
    @test endtime ≈ 3.16224e7
    BMI.update(model)
    @test BMI.get_current_time(model) ≈ dt0 atol = 5.0e-3
    BMI.update_until(model, 86400.0)
    @test BMI.get_current_time(model) == 86400.0
    # cannot go back in time
    @test_throws ErrorException BMI.update_until(model, 3600.0)
    @test BMI.get_current_time(model) == 86400.0
    @test !is_finished(model)
    @test !success(model)
    BMI.update_until(model, endtime)
    @test BMI.get_current_time(model) == endtime
    @test is_finished(model)
    @test success(model)
end

@testitem "BMI steps like a normal run" begin
    import BasicModelInterface as BMI

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    # Save after every accepted step, to compare the statistics of each step
    config = Ribasim.Config(toml_path; solver_saveat = 0.0)

    solved = Ribasim.Model(config)
    Ribasim.solve!(solved)
    stepped = Ribasim.Model(config)
    BMI.update_until(stepped, BMI.get_end_time(stepped))

    # SciMLBase.step! bypasses loopfooter!, but must still record the step statistics
    fields(x) = getfield.(Ref(x), fieldnames(typeof(x)))
    step_stats = stepped.integrator.p.p_independent.step_stats
    @test step_stats.order_sum > 0
    @test fields(step_stats) == fields(solved.integrator.p.p_independent.step_stats)
    without_computation_time(model) =
        Base.structdiff(Ribasim.solver_stats_data(model), (; computation_time = 0, allocation_time = 0))
    @test isequal(without_computation_time(stepped), without_computation_time(solved))
    @test stepped.integrator.u == solved.integrator.u
end

@testitem "fixed timestepping" begin
    import BasicModelInterface as BMI
    using SciMLBase: successful_retcode

    toml_path = normpath(@__DIR__, "../../generated_testmodels/trivial/ribasim.toml")
    dt = 1.0
    config = Ribasim.Config(toml_path; solver_algorithm = "ImplicitEuler", solver_dt = dt)
    @test config.solver.algorithm == "ImplicitEuler"
    @test config.solver.dt === dt
    model = Ribasim.Model(config)

    @test BMI.get_time_step(model) == dt
    BMI.update(model)
    @test successful_retcode(model.integrator.sol)
    @test BMI.get_current_time(model) == dt
    @test_throws ErrorException BMI.update_until(model, dt - 60)
    BMI.update_until(model, dt + 60)
    @test BMI.get_current_time(model) == dt + 60
    BMI.update(model)
    @test BMI.get_current_time(model) == 2dt + 60
end

@testitem "get_value_ptr" begin
    import BasicModelInterface as BMI

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    model = BMI.initialize(Ribasim.Model, toml_path)
    storage0 = BMI.get_value_ptr(model, "basin.storage")
    @test storage0 ≈ ones(4)
    @test_throws "Unknown variable foo" BMI.get_value_ptr(model, "foo")
    BMI.update_until(model, 86400.0)
    storage = BMI.get_value_ptr(model, "basin.storage")
    # get_value_ptr does not copy
    @test storage0 == storage != ones(4)
end

@testitem "update_subgrid_level" begin
    import BasicModelInterface as BMI

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    model = BMI.initialize(Ribasim.Model, toml_path)
    subgrid_level = BMI.get_value_ptr(model, "basin.subgrid_level")
    @test !isempty(subgrid_level)
    # The subgrid levels are only computed when they are saved or asked for
    @test all(isnan, subgrid_level)
    @test Ribasim.update_subgrid_level(model) === model
    @test all(isfinite, subgrid_level)
end

@testitem "get_value_ptr_all_values" begin
    import BasicModelInterface as BMI

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    model = BMI.initialize(Ribasim.Model, toml_path)

    for name in [
            "basin.storage",
            "basin.level",
            "basin.infiltration",
            "basin.surface_runoff",
            "basin.drainage",
            "basin.cumulative_infiltration",
            "basin.cumulative_surface_runoff",
            "basin.cumulative_drainage",
            "basin.subgrid_level",
            "flow_boundary.flow_rate",
            "flow_boundary.cumulative_flow",
            "user_demand.demand",
            "user_demand.cumulative_inflow",
        ]
        value_first = BMI.get_value_ptr(model, name)
        BMI.update_until(model, 86400.0)
        value_second = BMI.get_value_ptr(model, name)
        # get_value_ptr does not copy
        @test value_first === value_second || pointer(value_first) == pointer(value_second)
    end
end

@testitem "FlowBoundary flow rate" begin
    import BasicModelInterface as BMI

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    @test ispath(toml_path)
    model = BMI.initialize(Ribasim.Model, toml_path)
    (; flow_boundary) = model.integrator.p.p_independent

    flow_rate = BMI.get_value_ptr(model, "flow_boundary.flow_rate")
    cumulative_flow = BMI.get_value_ptr(model, "flow_boundary.cumulative_flow")
    # NaN means that the flow rate from the model input is used
    @test all(isnan, flow_rate)
    @test length(flow_rate) == 2

    day = 86400.0

    # Set only the first boundary, the second keeps using the flow rate from the model input
    flow_rate[1] = 2.0e-4
    BMI.update_until(model, day)

    cumulative_flow_input = Ribasim.integral(flow_boundary.flow_rate[2], 0.0, day)
    @test flow_rate[1] == 2.0e-4
    @test isnan(flow_rate[2])
    @test cumulative_flow[1] ≈ day * 2.0e-4
    @test cumulative_flow[2] ≈ cumulative_flow_input

    # Now also set the second boundary
    flow_rate[2] = 3.0e-4
    BMI.update_until(model, 2day)

    @test flow_rate == [2.0e-4, 3.0e-4]
    @test cumulative_flow[1] ≈ 2day * 2.0e-4
    @test cumulative_flow[2] ≈ cumulative_flow_input + day * 3.0e-4
end

@testitem "UserDemand inflow" begin
    import BasicModelInterface as BMI

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/minimal_subnetwork/ribasim.toml")
    @test ispath(toml_path)
    config = Ribasim.Config(toml_path; experimental_allocation = false)
    model = Ribasim.Model(config)
    demand = BMI.get_value_ptr(model, "user_demand.demand")
    inflow = BMI.get_value_ptr(model, "user_demand.cumulative_inflow")
    day = 86400.0
    BMI.update_until(model, 2day)
    @test inflow ≈ [2.0e-3 * day, 3.0e-3 * day] atol = 1.0e-2
    demand[1] = 3.0e-3
    BMI.update_until(model, 3day)
    @test inflow[1] ≈ 5.0e-3 * day atol = 2.0e-3
end

@testitem "vertical basin flux" begin
    import BasicModelInterface as BMI

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    @test ispath(toml_path)
    model = BMI.initialize(Ribasim.Model, toml_path)
    drainage = BMI.get_value_ptr(model, "basin.drainage")
    drainage_flux = [1.0, 2.0, 3.0, 4.0]
    drainage .= drainage_flux

    Δt = 5 * 86400.0
    BMI.update_until(model, Δt)

    cumulative_drainage = BMI.get_value_ptr(model, "basin.cumulative_drainage")
    @test cumulative_drainage ≈ Δt * drainage_flux
end

@testitem "BMI logging" begin
    using Ribasim: results_path
    import BasicModelInterface as BMI
    using LoggingExtras: EarlyFilteredLogger

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/invalid_unstable/ribasim.toml")
    @test ispath(toml_path)
    model = BMI.initialize(Ribasim.Model, toml_path)
    @test model.logger isa EarlyFilteredLogger
    @test model.log_io isa IOStream

    BMI.update_until(model, 1.0)
    BMI.finalize(model)

    log_path = results_path(model.config, "ribasim.log")
    @test isfile(log_path)
    log_str = read(log_path, String)
    @test occursin("Info: Starting a Ribasim simulation", log_str)
    @test occursin(
        "Error: The model exited at model time 2020-01-01T00:00:00 with return code DtLessThanMin",
        log_str,
    )
end

@testitem "BMI logging of multiple models" begin
    using Ribasim: results_path
    import BasicModelInterface as BMI

    toml_paths = [
        normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml"),
        normpath(@__DIR__, "../../generated_testmodels/trivial/ribasim.toml"),
    ]
    models = [BMI.initialize(Ribasim.Model, toml_path) for toml_path in toml_paths]
    @test models[1].log_io !== models[2].log_io

    for (model, toml_path) in zip(models, toml_paths)
        BMI.update_until(model, 86400.0)
        BMI.finalize(model)
        log_str = read(results_path(model.config, "ribasim.log"), String)
        @test occursin(toml_path, log_str)
    end
end
