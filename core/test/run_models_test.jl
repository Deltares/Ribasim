@testitem "trivial model" setup = [Teamcity] begin
    using NCDatasets: NCDataset, dimnames
    using Dates: DateTime
    using Ribasim: tsaves, RibasimStateCVector

    toml_path = normpath(@__DIR__, "../../generated_testmodels/trivial/ribasim.toml")
    @test ispath(toml_path)

    config = Ribasim.Config(toml_path)
    model = Ribasim.run(config)
    @test model isa Ribasim.Model
    @test success(model)
    (; u, du) = model.integrator
    (; p_independent) = model.integrator.p
    (; state_ranges) = p_independent

    @test u isa RibasimStateCVector
    @test filter(!isempty, state_ranges.flow.horizontal) == (; tabulated_rating_curve = 1:1)
    @test filter(!isempty, state_ranges.flow.vertical) == (evaporation = 2:2, infiltration = 3:3)


    # Open NetCDF result files
    flow_path = normpath(dirname(toml_path), "results/flow.nc")
    basin_path = normpath(dirname(toml_path), "results/basin.nc")
    subgrid_path = normpath(dirname(toml_path), "results/subgrid_level.nc")
    solver_stats_path = normpath(dirname(toml_path), "results/solver_stats.nc")
    control_path = normpath(dirname(toml_path), "results/control.nc")
    allocation_path = normpath(dirname(toml_path), "results/allocation.nc")
    allocation_flow_path = normpath(dirname(toml_path), "results/allocation_flow.nc")
    allocation_control_path = normpath(dirname(toml_path), "results/allocation_control.nc")

    @testset Teamcity.TeamcityTestSet "Schema" begin
        NCDataset(flow_path) do ds
            @test haskey(ds, "time")
            @test haskey(ds, "link_id")
            @test haskey(ds, "from_node_id")
            @test haskey(ds, "to_node_id")
            @test haskey(ds, "flow_rate")
            @test haskey(ds, "convergence")
        end

        NCDataset(basin_path) do ds
            @test haskey(ds, "time")
            @test haskey(ds, "node_id")
            @test haskey(ds, "level")
            @test haskey(ds, "storage")
            @test haskey(ds, "inflow_rate")
            @test haskey(ds, "outflow_rate")
            @test haskey(ds, "storage_rate")
            @test haskey(ds, "precipitation")
            @test haskey(ds, "surface_runoff")
            @test haskey(ds, "evaporation")
            @test haskey(ds, "drainage")
            @test haskey(ds, "infiltration")
            @test haskey(ds, "balance_error")
            @test haskey(ds, "relative_error")
            @test haskey(ds, "convergence")
        end

        NCDataset(subgrid_path) do ds
            @test haskey(ds, "time")
            @test haskey(ds, "subgrid_id")
            @test haskey(ds, "subgrid_level")
        end

        NCDataset(solver_stats_path) do ds
            @test haskey(ds, "time")
            @test haskey(ds, "computation_time")
            @test haskey(ds, "allocation_time")
            @test haskey(ds, "rhs_calls")
            @test haskey(ds, "linear_solves")
            @test haskey(ds, "accepted_timesteps")
            @test haskey(ds, "rejected_timesteps")
            @test haskey(ds, "rejected_nonlinear_solve")
            @test haskey(ds, "rejected_local_error")
            @test haskey(ds, "rejected_out_of_domain")
            @test haskey(ds, "mean_order")
            @test haskey(ds, "dt")

            @test ds["rejected_timesteps"][:] ==
                ds["rejected_nonlinear_solve"][:] .+ ds["rejected_local_error"][:] .+
                ds["rejected_out_of_domain"][:]
        end
    end

    @testset Teamcity.TeamcityTestSet "Results size" begin
        nsaved = length(tsaves(model))
        @test nsaved > 10
        # t0 has no flow
        NCDataset(flow_path) do ds
            @test length(ds["time"]) == nsaved - 1
        end
        NCDataset(basin_path) do ds
            @test length(ds["time"]) == nsaved - 1
        end
        NCDataset(subgrid_path) do ds
            @test length(ds["time"]) == nsaved
        end
    end

    @testset Teamcity.TeamcityTestSet "Results values" begin
        NCDataset(flow_path) do flow
            @test flow["time"][1] == DateTime(2020)
            @test coalesce.(flow["link_id"][1:2], -1) == [100, 101]
            @test flow["from_node_id"][1:2] == [6, 0]
            @test flow["to_node_id"][1:2] == [0, 2147483647]

            NCDataset(basin_path) do basin
                @test basin["storage"][1] ≈ 1.0
                @test basin["level"][1] ≈ 0.044711584
                @test basin["storage_rate"][1] ≈
                    (basin["storage"][2] - basin["storage"][1]) / config.solver.saveat
                @test all(==(0), basin["inflow_rate"][:])
                @test all(>(0), basin["outflow_rate"][:])
                @test flow["flow_rate"][1] == basin["outflow_rate"][1]
                @test all(==(0), basin["drainage"][:])
                @test all(==(0), basin["infiltration"][:])
                @test all(q -> abs(q) < 1.0e-7, basin["balance_error"][:])
                @test all(q -> abs(q) < 0.01, basin["relative_error"][:])

                # The exporter interpolates 1:1 for three subgrid elements, but shifted by 1.0 meter.
                basin_level = basin["level"][1]
                @test length(p_independent.subgrid.level) == 3
                @test diff(p_independent.subgrid.level) ≈ [-1.0, 2.0]
                NCDataset(subgrid_path) do subgrid
                    @test subgrid["subgrid_id"][1:3] == [11, 22, 33]
                    @test subgrid["subgrid_level"][1:3] ≈
                        [basin_level, basin_level - 1.0, basin_level + 1.0]
                    subgrid_level_end = subgrid["subgrid_level"][:]
                    @test subgrid_level_end[(end - 2):end] == p_independent.subgrid.level
                end
            end
        end
    end
end

@testitem "bucket model" begin
    using SciMLBase: get_du

    toml_path = normpath(@__DIR__, "../../generated_testmodels/bucket/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test model isa Ribasim.Model
    (; p_independent, current_basin_properties) = model.integrator.p
    (; basin) = p_independent
    @test current_basin_properties.current_storage ≈ [1000]
    @test basin.vertical_flux.precipitation == [0.0]
    @test basin.vertical_flux.drainage == [0.0]
    du = get_du(model.integrator)
    @test du.flow.vertical.evaporation == [0.0]
    @test du.flow.vertical.infiltration == [0.0]
    @test success(model)
end

@testitem "leaky bucket model" begin
    using SciMLBase: get_du
    import BasicModelInterface as BMI
    using Ribasim: results_path

    toml_path = normpath(@__DIR__, "../../generated_testmodels/leaky_bucket/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.Model(toml_path)
    @test model isa Ribasim.Model
    # results dir is created on Model initialization
    @test isdir(results_path(model.config))

    (; integrator) = model
    du = get_du(integrator)
    (; u, p, t) = integrator
    (; p_independent, current_basin_properties) = p
    (; basin) = p_independent

    Ribasim.water_balance!(du, u, p, t)
    stor = current_basin_properties.current_storage
    prec = basin.vertical_flux.precipitation
    evap = du.flow.vertical.evaporation
    drng = basin.vertical_flux.drainage
    infl = du.flow.vertical.infiltration
    # The dynamic data has missings, but these are not set.
    @test prec == [0.0]
    @test evap == [0.0]
    @test drng == [0.003]
    @test infl == [0.0]
    init_stor = 1000.0
    @test stor == [init_stor]
    BMI.update_until(model, 1.5 * 86400)
    @test prec == [0.0]
    @test evap == [0.0]
    @test drng == [0.003]
    @test infl == [0.0]
    stor ≈ Float32[init_stor + 86400 * (0.003 * 1.5 - 0.001 * 0.5)]
    BMI.update_until(model, 2.5 * 86400)
    @test prec == [0.0]
    @test evap == [0.0]
    @test drng == [0.001]
    @test infl == [0.0]
    stor ≈ Float32[init_stor + 86400 * (0.003 * 2.0 + 0.001 * 0.5 - 0.001 - 0.002 * 0.5)]
    @test success(Ribasim.solve!(model))
end

@testitem "basic model" begin
    using Logging: Debug, with_logger
    using NCDatasets: NCDataset, dimnames
    using LoggingExtras
    import Tables
    using Dates
    using SciMLBase: log_numerical_instability, get_du

    toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
    @test ispath(toml_path)

    logger = TestLogger(; min_level = Debug)
    filtered_logger = EarlyFilteredLogger(Ribasim.is_current_module, logger)
    model = with_logger(filtered_logger) do
        Ribasim.run(toml_path)
    end

    @test model isa Ribasim.Model

    (; integrator) = model
    (; p) = integrator
    (; p_independent, current_basin_properties) = p

    @test p isa Ribasim.Parameters
    @test isconcretetype(typeof(p_independent))
    @test all(isconcretetype, fieldtypes(typeof(p_independent)))
    @test p_independent.state_id == [7, 4, 5, 8, 10, 12, 2, 1, 3, 6, 9, 1, 3, 6, 9]

    @test success(model)
    @test length(model.integrator.sol.t) == 2 # start and end
    @test current_basin_properties.current_storage ≈
        Float32[775.23576, 775.23365, 572.60102, 1130.005] atol = 1.5

    @test logger.logs[1].level == Debug
    @test logger.logs[1].message == "Read database into memory."
    # The debug messages of each stage of a run are captured
    debug_messages = [log.message for log in logger.logs if log.level == Debug]
    @test debug_messages ==
        ["Read database into memory.", "Setup ODEProblem.", "Created callbacks.", "Setup integrator.", "Wrote results."]

    table = Ribasim.flow_data(model)

    # flows are recorded at the end of each period, and are undefined at the start
    # Not unique(table.time): with saveat = 0 the first timestep is shorter than the
    # millisecond resolution of DateTime, so the first two periods have the same timestamp
    @test Ribasim.flow_data(model; table = false).time == Ribasim.datetimes(model)[1:(end - 1)]

    concentration_path = joinpath(dirname(toml_path), "results/concentration.nc")
    @test isfile(concentration_path)
    NCDataset(concentration_path) do ds
        @test dimnames(ds["concentration"]) == ("node_id", "substance", "time")
    end

    table = Ribasim.concentration_data(model)
    @test "Continuity" in table.substance
    @test all(isapprox.(table.concentration[table.substance .== "Continuity"], 1.0))
    summed_source_concentrations = reduce(
        +,
        [
            table.concentration[table.substance .== substance] for substance in [
                    "Initial",
                    "LevelBoundary",
                    "FlowBoundary",
                    "Drainage",
                    "Precipitation",
                    "SurfaceRunoff",
                ]
        ],
    )
    @test all(isapprox.(summed_source_concentrations, 1.0))

    @test unique(table.substance) ⊆ [
        "Basic",
        "Tracer",
        "Cl",
        "Continuity",
        "Initial",
        "LevelBoundary",
        "FlowBoundary",
        "Drainage",
        "Precipitation",
        "SurfaceRunoff",
        "ResidenceTime",
        "Bar",
        "Foo",
    ]
    # Like the storages, the concentrations start with the initial state
    data = Ribasim.concentration_data(model; table = false)
    @test data.time == Ribasim.basin_data(model; table = false).time
    residence_time = data.concentration[:, findfirst(==("ResidenceTime"), data.substance), :]
    @test all(iszero, residence_time[:, 1])
    @test all(residence_time[:, 2:end] .> 0)

    integrator.u *= 1.0e6
    # TabulatedRatingCurve #4 drains Basin #3 into Terminal #14
    integrator.u.flow.horizontal.tabulated_rating_curve[1] = Inf
    integrator.cache.nlsolver.cache.linsolve.cache_inner.A.J .= NaN
    diagnostic = log_numerical_instability(integrator)
    for (basin_id, expected_depth) in ((1, -3.1199999723277004e6), (6, -3.3226338960465644e6), (9, 397006.2329949941))
        depth_match = match(Regex("Basin #$basin_id: ([-+0-9.e]+)"), diagnostic)
        @test !isnothing(depth_match)
        @test parse(Float64, depth_match[1]) ≈ expected_depth rtol = 1.0e-6
    end
    normalized = replace(diagnostic, r"(Basin #(?:1|6|9): )[-+0-9.e]+" => s"\1<finite depth>")
    @test normalized == "\n\nPhysical layer diagnostics:\n\nNon-plausible (flow) rates (outside [-500000.0, 500000.0]):\n  LinearResistance #12: Inf\n\nNon-plausible depths (outside [0,2000.0]):\n  Basin #1: <finite depth>\n  Basin #3: -Inf\n  Basin #6: <finite depth>\n  Basin #9: <finite depth>\n\nNon-finite states:\n  TabulatedRatingCurve #4: Inf\n\nJacobian values:\n  row(s) [1, 2, 3, 4] have non-finite entries (e.g. J[1,1] = NaN, J[2,1] = NaN, J[3,1] = NaN, J[4,1] = NaN, J[1,2] = NaN), suggesting a singularity in those equation(s)\n  column(s) [1, 2, 3, 4] have non-finite entries, suggesting those state component(s) are diverging"
end

@testitem "basic transient model" begin
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/basic_transient/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test model isa Ribasim.Model
    @test success(model)
    @test allunique(Ribasim.tsaves(model))
    (; p_independent, current_basin_properties) = model.integrator.p
    precipitation = p_independent.basin.vertical_flux.precipitation
    @test length(precipitation) == 4
    @test current_basin_properties.current_storage ≈
        Float32[692.5008, 692.4986, 461.2787, 1137.1613] atol = 2.0
end

@testitem "Allocation example model" begin
    using DataFrames: DataFrame
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/allocation_example/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(Ribasim.solve!(model))
    @test model isa Ribasim.Model
    @test success(model)

    flow_data = Ribasim.flow_data(model) |> DataFrame
    allocation_flow_data = Ribasim.allocation_flow_data(model) |> DataFrame

    flow_data_links = Set((row.from_node_id, row.to_node_id) for row in eachrow(flow_data))
    allocation_flow_data_links = Set((row.from_node_id, row.to_node_id) for row in eachrow(allocation_flow_data) if !iszero(row.link_id))
    @test flow_data_links == allocation_flow_data_links
end

@testitem "Tracer transport through Basins in series" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/tracer_chain/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    # 10 instantaneously mixed Basins in series with a residence time of 1000 s each, so the
    # FlowBoundary tracer in the last Basin follows the tanks in series solution
    n_basin = 10
    residence_time = 1000.0
    tanks_in_series(t) = 1 - exp(-t / residence_time) *
        sum((t / residence_time)^k / factorial(k) for k in 0:(n_basin - 1))

    (; basin) = model.integrator.p.p_independent
    substance_idx = Ribasim.find_index(:FlowBoundary, basin.concentration_data.substances)
    t = model.saved.concentration.time
    concentration = Ribasim.concentration_data(model; table = false).concentration[end, substance_idx, :]
    @test maximum(abs.(concentration .- tanks_in_series.(t))) < 1.0e-3
    # The tracer passes through all Basins
    @test last(concentration) ≈ 1 atol = 1.0e-3
end

@testitem "Tracer concentration changes in between timesteps" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/tracer_boundary_pulse/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    # The solver stops at the start and end of the pulse, which take 4 h 24 min,
    # and the timesteps ending there use the concentration from before the change
    (; concentration_data) = model.integrator.p.p_independent.basin
    substance_idx = Ribasim.find_index(:Pulse, concentration_data.substances)
    @test only(concentration_data.mass[substance_idx, :]) ≈ 0.1 * 4.4 * 3600 rtol = 1.0e-10
end

@testitem "Tracers with evaporation that leaves the mass behind" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/tracer_evaporation/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    # With storage S, throughflow q and evaporation e the FlowBoundary concentration follows
    # from S dC/dt = q (1 - C) + e C with S decreasing linearly over time
    q = 0.1
    e = 1000 * 1.0e-6
    S0 = 1000.0
    exact(t) = q / (q - e) * (1 - ((S0 - e * t) / S0)^((q - e) / e))

    (; basin) = model.integrator.p.p_independent
    substance_idx = Ribasim.find_index(:FlowBoundary, basin.concentration_data.substances)
    t = model.saved.concentration.time
    concentration = Ribasim.concentration_data(model; table = false).concentration[1, substance_idx, :]
    @test maximum(abs.(concentration .- exact.(t))) < 1.0e-5
    @test last(concentration) > 1
end

@testitem "Tracers through a UserDemand return flow" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/tracer_user_demand/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    table = Ribasim.concentration_data(model)
    concentration(substance) = table.concentration[table.substance .== substance]
    # The return flows carry the concentrations of the abstracted water
    @test all(isapprox.(concentration("Continuity"), 1.0))
    @test all(isapprox.(concentration("FlowBoundary") .+ concentration("Initial"), 1.0))
    # The `UserDemand / concentration` table of UserDemand #3 adds 10 g/m³ of Cl to its
    # return flow of 0.25 m³/s into Basin #2. That 2.5 g/s leaves with the net outflow of 1 m³/s.
    # The last record holds the start of the last day, so check the state at the end.
    (; basin) = model.integrator.p.p_independent
    (; concentration_data) = basin
    cl_idx = Ribasim.find_index(:Cl, concentration_data.substances)
    basin_idx = findfirst(==(2), getfield.(basin.node_id, :value))
    @test concentration_data.concentration_state[cl_idx, basin_idx] ≈ 2.5 rtol = 1.0e-2
end

@testitem "Tracers with masses that round to below zero" begin
    # allocation_control has a Basin that loses nearly all its water in one timestep, and in
    # junction_allocation_shortage a UserDemand abstracts all water that flows into a Junction
    for name in ("allocation_control", "junction_allocation_shortage")
        toml_path = normpath(@__DIR__, "../../generated_testmodels/$name/ribasim.toml")
        @test ispath(toml_path)
        model = Ribasim.run(Ribasim.Config(toml_path; experimental_concentration = true))
        @test success(model)
        table = Ribasim.concentration_data(model)
        @test all(isapprox.(table.concentration[table.substance .== "Continuity"], 1.0))
    end
end

@testitem "Sparse, AD/FDM and reduced implicit solve jac solver options" begin
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/basic_transient/ribasim.toml")

    models = Dict(
        (reduced, sparse, autodiff) => Ribasim.run(
            Ribasim.Config(
                toml_path;
                solver_reduced_implicit_solve = reduced,
                solver_sparse = sparse,
                solver_autodiff = autodiff,
            ),
        ) for reduced in (true, false), sparse in (true, false), autodiff in (true, false)
    )

    for model in values(models)
        @test success(model)
    end

    reference = models[(true, true, true)].integrator.u
    for model in values(models)
        @test model.integrator.u ≈ reference atol = 1.0e-3
    end
end

@testitem "TabulatedRatingCurve model" begin
    using DataInterpolations.ExtrapolationType: Constant, Periodic

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/tabulated_rating_curve/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test model isa Ribasim.Model
    @test success(model)
    (; p_independent, current_basin_properties) = model.integrator.p
    @test current_basin_properties.current_storage ≈ Float32[368.31558, 365.68442]
    (; tabulated_rating_curve) = p_independent
    # The first node is static, the first interpolation object always applies
    index_itp1 = tabulated_rating_curve.current_interpolation_index[1]
    @test only(index_itp1.u) == 1
    @test index_itp1.extrapolation_left == Constant
    @test index_itp1.extrapolation_right == Constant
    # The second node is dynamic, switching from interpolation 2 to 3 to 4
    index_itp2 = tabulated_rating_curve.current_interpolation_index[2]
    @test index_itp2.u == [2, 3, 4, 2]
    @test index_itp2.t ≈ [0.0f0, 2.6784f6, 5.184f6, 7.8624e6]
    @test index_itp2.extrapolation_left == Periodic
    @test index_itp2.extrapolation_right == Periodic
    @test length(tabulated_rating_curve.interpolations) == 5
    # the highest level in the dynamic table is updated to 1.2 from the callback
    @test tabulated_rating_curve.interpolations[4].t[end] == 1.2
end

@testitem "Outlet constraints" begin
    using DataFrames: DataFrame

    toml_path = normpath(@__DIR__, "../../generated_testmodels/outlet/ribasim.toml")
    @test ispath(toml_path)

    model = Ribasim.run(toml_path)
    @test success(model)
    (; level_boundary, outlet) = model.integrator.p.p_independent
    (; level) = level_boundary
    level = level[1]

    t = Ribasim.tsaves(model)[2:end]
    flow = DataFrame(Ribasim.flow_data(model))
    outlet_flow =
        filter([:from_node_id, :to_node_id] => (from, to) -> from == 2 && to == 3, flow)

    t_min_upstream_level =
        level.t[2] * (outlet.min_upstream_level[1](0.0) - level.u[1]) /
        (level.u[2] - level.u[1])

    # No outlet flow when upstream level is below minimum upstream level
    @test all(@. outlet_flow.flow_rate[t <= t_min_upstream_level] == 0)

    t = Ribasim.tsaves(model)
    t_maximum_level = level.t[2]
    storages_and_levels = Ribasim.get_storages_and_levels(model)
    basin_index = findfirst(==(3), storages_and_levels.node_id)
    level_basin = storages_and_levels.level[basin_index, :]

    # Basin level converges to stable level boundary level
    @test all(isapprox.(level_basin[t .>= level.t[3]], level.u[3], atol = 5.0e-2))
end

@testitem "UserDemand" begin
    using Dates
    using DataFrames: DataFrame
    using Ribasim: formulate_storages!
    import BasicModelInterface as BMI

    toml_path = normpath(@__DIR__, "../../generated_testmodels/user_demand/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.Model(toml_path)

    (; integrator) = model
    (; p, t, sol) = integrator
    (; p_independent, current_basin_properties) = p
    (; current_storage) = current_basin_properties

    day = 86400.0

    @test only(current_storage) ≈ 1000.0
    # constant UserDemand withdraws to 0.9m or 900m3 due to min level = 0.9
    BMI.update_until(model, 150day)
    @test only(current_storage) ≈ 900 atol = 5
    # dynamic UserDemand withdraws to 0.5m or 500m3 due to min level = 0.5
    BMI.update_until(model, 200day)
    @test only(current_storage) ≈ 500 atol = 2

    # Transient return factor
    flow = DataFrame(Ribasim.flow_data(model))
    return_factor_itp = p_independent.user_demand.return_factor[3]
    flow_in =
        filter([:from_node_id, :to_node_id] => (from, to) -> (from, to) == (1, 4), flow)
    flow_out =
        filter([:from_node_id, :to_node_id] => (from, to) -> (from, to) == (4, 5), flow)
    time_seconds = Ribasim.seconds_since.(flow_in.time, model.config.starttime)
    @test isapprox(
        flow_out.flow_rate,
        return_factor_itp.(time_seconds) .* flow_in.flow_rate,
        rtol = 1.0e-1,
    )
end

@testitem "ManningResistance" begin
    using SciMLBase: get_du
    using Ribasim: NodeID

    """
    Apply the "standard step method" finite difference method to find a
    backwater curve.

    See: https://en.wikipedia.org/wiki/Standard_step_method

    * The left boundary has a fixed flow rate `Q`.
    * The right boundary has a fixed level `h_right`.
    * Channel profile is rectangular.

    # Arguments
    - `Q`: flow rate entering in the left boundary (m3/s)
    - `w`: width (m)
    - `n`: Manning roughness
    - `h_right`: water level on the right boundary
    - `h_close`: when to stop iteration

    Returns
    -------
    S_f: friction slope
    """
    function standard_step_method(x, Q, w, n, h_right, h_close)
        """Manning's friction slope"""
        function friction_slope(Q, w, d, n)
            A = d * w
            R_h = A / (w + 2 * d)
            S_f = Q^2 * (n^2) / (A^2 * R_h^(4 / 3))
            return S_f
        end

        h = fill(h_right, length(x))
        Δx = diff(x)

        # Iterate backwards, from right to left.
        h1 = h_right
        for i in reverse(eachindex(Δx))
            h2 = h1  # Initial guess
            Δh = h_close + 1.0
            L = Δx[i]
            while Δh > h_close
                sf1 = friction_slope(Q, w, h1, n)
                sf2 = friction_slope(Q, w, h2, n)
                h2new = h1 + 0.5 * (sf1 + sf2) * L
                Δh = abs(h2new - h2)
                h2 = h2new
            end

            h[i] = h2
            h1 = h2
        end

        return h
    end

    toml_path = normpath(@__DIR__, "../../generated_testmodels/backwater/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    (; p, t) = model.integrator
    (; p_independent, current_basin_properties) = p
    du = get_du(model.integrator)
    (; current_level) = current_basin_properties
    h_actual = current_level[1:50]
    x = collect(10.0:20.0:990.0)
    h_expected = standard_step_method(x, 5.0, 1.0, 0.04, h_actual[end], 1.0e-6)

    # We test with a somewhat arbitrary difference of 0.01 m. There are some
    # numerical choices to make in terms of what the representative friction
    # slope is. See e.g.:
    # https://www.hec.usace.army.mil/confluence/rasdocs/ras1dtechref/latest/theoretical-basis-for-one-dimensional-and-two-dimensional-hydrodynamic-calculations/1d-steady-flow-water-surface-profiles/friction-loss-evaluation
    @test all(isapprox.(h_expected, h_actual; atol = 0.02))
    # Test for conservation of mass, flow at the beginning == flow at the end
    @test Ribasim.get_flow(
        du.flow,
        (NodeID(:FlowBoundary, 1, p_independent), NodeID(:Basin, 2, p_independent)),
        p_independent;
        t,
    ) ≈ 5.0 atol = 0.001
    @test Ribasim.get_flow(
        du.flow,
        (
            NodeID(:ManningResistance, 101, p_independent),
            NodeID(:Basin, 102, p_independent),
        ),
        p_independent;
        t,
    ) ≈ 5.0 atol = 0.001
end

@testitem "ManningResistance next to a deep Basin" begin
    using DataFrames: DataFrame
    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/manning_resistance_deep_basin/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    # The ManningResistance couples the two Basins tightly, so their levels stay together
    # while the flow through it changes direction every 6 hours. A flow cap that does not
    # vanish at equal levels instead lets the flow jump between plus and minus the critical
    # flow, and the levels drift apart by more than a metre.
    basin_table = DataFrame(Ribasim.basin_data(model))
    level_2 = basin_table.level[basin_table.node_id .== 2]
    level_4 = basin_table.level[basin_table.node_id .== 4]
    @test all(x -> abs(x) < 1.0e-3, level_2 .- level_4)
    @test all(x -> abs(x - 0.4) < 1.0e-3, level_2)
    @test maximum(abs, basin_table.balance_error) < 1.0e-6
end

@testitem "ManningResistance between LevelBoundary nodes" begin
    using DataFrames: DataFrame
    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/manning_resistance_level_boundary/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)
    @test model.integrator.p.p_independent.manning_resistance.upstream_bottom == [1.0, 0.0]

    flow_table = DataFrame(Ribasim.flow_data(model))
    inflow = flow_table.flow_rate[flow_table.from_node_id .== 1]
    outflow = flow_table.flow_rate[flow_table.from_node_id .== 4]
    level = DataFrame(Ribasim.basin_data(model)).level

    # Steady flow from the upstream to the downstream LevelBoundary
    @test all(>(4.0), inflow[2:10])
    @test inflow[2:10] ≈ outflow[2:10]
    # After the upstream level drops below its bottom of 1 m, the Basin flows back over the
    # sill until it reaches it, and after that no water flows over the sill
    @test inflow[11] < 0
    @test all(iszero, inflow[12:end])
    @test level[end] ≈ 0.5
end

@testitem "Pump pit between two Basins" begin
    toml_path = normpath(@__DIR__, "../../generated_testmodels/pump_pit/ribasim.toml")
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test success(model)

    # When the Newton iteration keeps a convergence rate measured for an earlier iteration
    # matrix, the pit oscillates every time step after the pump stops, and the time step
    # stays at about 0.2 s for 6 hours: 92,000 time steps instead of 185.
    @test model.integrator.stats.naccept < 1000
end

@testitem "mean_flow" begin
    using DataFrames: DataFrame

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/flow_boundary_time/ribasim.toml")
    @test ispath(toml_path)
    function get_flow(solver_dt::Union{Float64, Nothing}, solver_saveat::Float64)
        config = Ribasim.Config(toml_path; solver_dt, solver_saveat)
        model = Ribasim.run(config)
        df = DataFrame(Ribasim.flow_data(model))
        flow =
            filter(
            [:from_node_id, :to_node_id] => (from, to) -> from == 3 && to == 2,
            df,
        ).flow_rate
        flow, Ribasim.tsaves(model)
    end

    Δt = 24 * 24 * 60.0
    t_end = 3.16224e7 # 366 days

    # t_end % saveat = 0
    saveat = 86400.0
    flow, tstops = get_flow(nothing, saveat)
    @test all(flow .≈ 1.0)
    @test length(flow) == t_end / saveat
    @test length(tstops) == t_end / saveat + 1

    flow, tstops = get_flow(Δt, saveat)
    @test all(flow .≈ 1.0)
    @test length(flow) == t_end / saveat
    @test length(tstops) == t_end / saveat + 1

    # t_end % saveat != 0
    saveat = round(10000 * π)
    flow, tstops = get_flow(nothing, saveat)
    @test all(flow .≈ 1.0)
    @test length(flow) == ceil(t_end / saveat)
    @test length(tstops) == ceil(t_end / saveat) + 1

    flow, tstops = get_flow(Δt, saveat)
    @test all(flow .≈ 1.0)
    @test length(flow) == ceil(t_end / saveat)
    @test length(tstops) == ceil(t_end / saveat) + 1

    # Only save average over all flows in tspan
    saveat = Inf
    flow, tstops = get_flow(nothing, saveat)
    @test all(flow .≈ 1.0)
    @test length(flow) == 1
    @test length(tstops) == 2

    flow, tstops = get_flow(Δt, saveat)
    @test all(flow .≈ 1.0)
    @test length(flow) == 1
    @test length(tstops) == 2

    # Save all flows
    saveat = 0.0
    flow, tstops = get_flow(nothing, saveat)
    @test all(flow .≈ 1.0)
    @test length(flow) == length(tstops) - 1

    flow, tstops = get_flow(Δt, saveat)
    @test all(flow .≈ 1.0)
    @test length(flow) == length(tstops) - 1
end

@testitem "stroboscopic_forcing" begin
    using SciMLBase: successful_retcode
    using Ribasim: is_finished
    import BasicModelInterface as BMI

    toml_path = normpath(@__DIR__, "../../generated_testmodels/bucket/ribasim.toml")
    model = BMI.initialize(Ribasim.Model, toml_path)

    drn = BMI.get_value_ptr(model, "basin.drainage")
    drn_sum = BMI.get_value_ptr(model, "basin.cumulative_drainage")
    inf = BMI.get_value_ptr(model, "basin.infiltration")
    inf_sum = BMI.get_value_ptr(model, "basin.cumulative_infiltration")

    nday = 300
    inf_out = fill(NaN, nday)
    drn_out = fill(NaN, nday)

    Δt::Float64 = 86400.0

    for day in 0:(nday - 1)
        if iseven(day)
            drn .= 25.0 / Δt
            inf .= 0.0
        else
            drn .= 0.0
            inf .= 25.0 / Δt
        end
        BMI.update_until(model, day * Δt)

        inf_out[day + 1] = only(inf_sum)
        drn_out[day + 1] = only(drn_sum)
    end

    @test successful_retcode(model.integrator.sol)
    @test !is_finished(model)

    Δdrn = diff(drn_out)
    Δinf = diff(inf_out)

    @test all(Δdrn[1:2:end] .== 0.0)
    @test all(isapprox.(Δdrn[2:2:end], 25.0; atol = 1.0e-10))
    @test all(isapprox.(Δinf[1:2:end], 25.0; atol = 1.0e-10))
    @test all(Δinf[2:2:end] .== 0.0)
end

@testitem "two_basin" begin
    using DataFrames: DataFrame, nrow
    using Dates: DateTime
    import BasicModelInterface as BMI

    toml_path = normpath(@__DIR__, "../../generated_testmodels/two_basin/ribasim.toml")
    model = Ribasim.run(toml_path)
    df = DataFrame(Ribasim.subgrid_level_data(model))

    ntime = 367
    @test nrow(df) == ntime * 2
    @test df.subgrid_id == repeat(1:2; outer = ntime)
    @test extrema(df.time) == (DateTime(2020), DateTime(2021))
    @test allunique(df.time[1:2:(end - 1)])
    @test all(df.subgrid_level[1:2] .== 0.01)

    # After a month the h(h) of subgrid_id 2 increases by a meter
    i_change = searchsortedfirst(df.time, DateTime(2020, 2))
    @test df.subgrid_level[i_change + 1] - df.subgrid_level[i_change - 1] ≈ 1.0f0

    # Besides the 1 meter shift the h(h) relations are 1:1
    basin_level = copy(BMI.get_value_ptr(model, "basin.level"))
    basin_level[2] += 1
    @test basin_level ≈ df.subgrid_level[(end - 1):end]
    @test basin_level ≈ model.integrator.p.p_independent.subgrid.level
end

@testitem "junction" begin
    import SQLite
    import SparseArrays
    import MetaGraphsNext: labels

    # Combined (confluence and bifurcation) model
    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/junction_combined/ribasim.toml")

    config = Ribasim.Config(toml_path)
    db_path = Ribasim.database_path(config)
    db = SQLite.DB(db_path)
    graph = Ribasim.create_graph(db, config)

    (; internal_flow_links, external_flow_links, flow_link_map) = graph.graph_data
    @test length(internal_flow_links) == 8
    @test length(external_flow_links) == 10
    @test all(node.type != Ribasim.NodeType.Junction for node in labels(graph))

    # Chained model
    model = Ribasim.run(toml_path)

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/junction_chained/ribasim.toml")

    config = Ribasim.Config(toml_path)
    db_path = Ribasim.database_path(config)
    db = SQLite.DB(db_path)
    graph = Ribasim.create_graph(db, config)

    (; internal_flow_links, external_flow_links, flow_link_map) = graph.graph_data
    @test length(internal_flow_links) == 4
    @test length(external_flow_links) == 6
    @test all(node.type != Ribasim.NodeType.Junction for node in labels(graph))
    # Regression for aliasing in the bifurcation mapping:
    # without the fix, an extra entry appears (nnz = 9 instead of 8).
    @test SparseArrays.nnz(flow_link_map) == 8

    model = Ribasim.run(toml_path)
end

@testitem "junction bidirectional" begin
    import SQLite
    using DataFrames: DataFrame
    import MetaGraphsNext: labels

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/junction_bidirectional/ribasim.toml",
    )
    config = Ribasim.Config(toml_path)
    db = SQLite.DB(Ribasim.database_path(config))
    graph = Ribasim.create_graph(db, config)
    close(db)

    (; internal_flow_links, external_flow_links, flow_link_map) = graph.graph_data
    @test all(node.type != Ribasim.NodeType.Junction for node in labels(graph))
    @test Set((Int(a.value), Int(b.value)) for (a, b) in getfield.(internal_flow_links, :link)) ==
        Set(
        [
            (4, 1), (7, 1), (10, 1), (9, 1), (1, 5), (1, 8), (1, 9),
            (5, 6), (8, 6), (11, 10),
        ]
    )
    @test size(flow_link_map) == (length(external_flow_links), length(internal_flow_links))

    model = Ribasim.run(toml_path)
    @test success(model)

    # Which is what the control nodes get
    (; integrator) = model
    (; p, t) = integrator
    du = Ribasim.get_du(integrator)
    node_ids = Ribasim.get_node_ids(toml_path)
    flow = DataFrame(Ribasim.flow_data(model))
    # Basin 1 -> Junction 2 points away from the Basin, Junction 3 -> Junction 2 towards it
    for (junction, link) in ((2, (1, 2)), (3, (3, 2)))
        junction_id = only(filter(id -> id.value == junction, node_ids))
        value = Ribasim.get_junction_flow(du.flow, junction_id, p, t)
        q = flow.flow_rate[(flow.from_node_id .== link[1]) .& (flow.to_node_id .== link[2])]
        @test value ≈ q[end] rtol = 1.0e-3
        @test value < 0
    end

    # Allocation records the same signed flows as the physical layer
    for flow in (
            DataFrame(Ribasim.flow_data(model)),
            DataFrame(Ribasim.allocation_flow_data(model)),
        )
        function q(from_node_id, to_node_id)
            return flow.flow_rate[(flow.from_node_id .== from_node_id) .& (flow.to_node_id .== to_node_id)]
        end
        @test all(q(4, 2) .≈ 1.0e-3)
        @test all(q(2, 5) .≈ 3.0e-4)
        @test all(q(7, 3) .≈ 5.0e-4)
        @test all(q(3, 8) .≈ 7.0e-4)
        # The LinearResistance flows against the direction of its link: out of the group
        @test all(q(10, 3) .< 0)
        @test q(10, 3) ≈ q(11, 10)

        # The net flow over the links of the tree
        behind_junction_3 = q(7, 3) .+ q(9, 3) .+ q(10, 3) .- q(3, 8) .- q(3, 9)
        @test q(3, 2) ≈ behind_junction_3
        @test q(1, 2) ≈ q(2, 5) .- q(4, 2) .- behind_junction_3
        # Which conserves the mass at each Junction
        @test q(1, 2) .+ q(4, 2) .+ q(3, 2) ≈ q(2, 5)
    end

    # The demand is met at its upper bound, which is a lower bound on a link against the flow
    allocation_flow = DataFrame(Ribasim.allocation_flow_data(model))
    function row(from_node_id, to_node_id)
        return (allocation_flow.from_node_id .== from_node_id) .&
            (allocation_flow.to_node_id .== to_node_id)
    end
    @test all(allocation_flow.upper_bound_hit[row(3, 9)])
    @test all(allocation_flow.upper_bound_hit[row(1, 2)])
    @test all(allocation_flow.lower_bound_hit[row(3, 2)])
    @test !any(allocation_flow.upper_bound_hit[row(3, 2)])
end

@testitem "Drought" begin
    using DataFrames
    toml_path = normpath(@__DIR__, "../../generated_testmodels/drought/ribasim.toml")
    @test ispath(toml_path)

    model = Ribasim.run(toml_path)
    @test success(model)

    basin_table = DataFrame(Ribasim.basin_data(model))
    filter!(
        [:node_id, :time] =>
            (id, time) ->
        (id == 2189) &&
            (Ribasim.seconds_since(time, model.config.starttime) > 100 * 86400),
        basin_table,
    )

    # Check that Basin #2189 is running dry, but not below the storage an empty Basin keeps,
    # and thus the infiltration and storage rate are close to 0. The ManningResistance flow
    # out of this Basin vanishes like the weir flow over its sill, and the low storage factor
    # on top of that lets the last few millimetres drain asymptotically, so test the depth
    # rather than the exact storage.
    (; basin) = model.integrator.p.p_independent
    idx = findfirst(==(2189), getfield.(basin.node_id, :value))
    reserve = basin.low_storage_reserve[idx]
    bottom = Ribasim.basin_bottom(basin, basin.node_id[idx])
    @test all(>=(reserve), basin_table.storage)
    @test all(x -> x - bottom < 0.01, basin_table.level)
    @test all(x -> abs(x) < 1.0e-5, basin_table.storage_rate)
    @test all(x -> abs(x) < 1.0e-5, basin_table.infiltration)
end

@testitem "FlowBoundary into Terminal" begin
    using DataFrames: DataFrame

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/flow_boundary_terminal/ribasim.toml")
    model = Ribasim.run(toml_path)
    @test success(model)

    # The boundary flow and its tracer leave the model, and don't end up in Basin #3
    flow_data = DataFrame(Ribasim.flow_data(model))
    @test all(≈(1.0), filter(row -> row.from_node_id == 1, flow_data).flow_rate)
    @test all(≈(1000.0), DataFrame(Ribasim.basin_data(model)).storage)
    (; substances) = model.integrator.p.p_independent.basin.concentration_data
    (; concentration) = Ribasim.concentration_data(model; table = false)
    @test all(iszero, concentration[1, findfirst(==(:FlowBoundary), collect(substances)), :])
end

@testitem "FlowBoundary interpolation type" begin
    using DataInterpolations: LinearInterpolation, ConstantInterpolation
    using DataFrames

    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/flow_boundary_interpolation/ribasim.toml",
    )
    @test ispath(toml_path)

    # FlowBoundary #1 uses the interpolation type from the config,
    # FlowBoundary #5 sets linear interpolation in the Time table
    model = Ribasim.Model(toml_path)
    (; flow_rate) = model.integrator.p.p_independent.flow_boundary
    (; interpolation) = model.config

    @test interpolation.flow_boundary == "block"
    @test flow_rate[1] isa ConstantInterpolation
    @test flow_rate[2] isa LinearInterpolation
    Ribasim.solve!(model)

    flow_rates_input = flow_rate[1].u
    flow_table = DataFrame(Ribasim.flow_data(model))
    flow_rates_block = filter(row -> row.from_node_id == 1, flow_table).flow_rate
    flow_rates_linear = filter(row -> row.from_node_id == 5, flow_table).flow_rate
    @test flow_rates_block[1:4] ≈ flow_rates_input
    @test flow_rates_block[4:7] ≈ flow_rates_input
    # The mean flow rate over a day of a linear interpolation between daily values
    flow_rates_daily_mean = (flow_rates_input[1:3] + flow_rates_input[2:4]) / 2
    @test flow_rates_linear[1:3] ≈ flow_rates_daily_mean
    @test flow_rates_linear[4:6] ≈ flow_rates_daily_mean

    config = Ribasim.Config(toml_path; interpolation_flow_boundary = "linear")
    model = Ribasim.Model(config)
    (; flow_rate) = model.integrator.p.p_independent.flow_boundary
    (; interpolation) = model.config

    @test interpolation.flow_boundary == "linear"
    @test all(itp -> itp isa LinearInterpolation, flow_rate)

    @test_throws "Invalid TOML config." Ribasim.Config(
        toml_path;
        interpolation_flow_boundary = "cubic",
    )
end

@testitem "Init basin only storage" begin
    toml_path = normpath(
        @__DIR__,
        "../../generated_testmodels/basic_basin_only_storage/ribasim.toml",
    )
    @test ispath(toml_path)
    model = Ribasim.run(toml_path)
    @test model isa Ribasim.Model
    @test success(model)
end

@testitem "debug interpolated relations" begin
    using Ribasim
    using DelimitedFiles: readdlm

    levels = [[0.0, 1.0, 2.0, 3.0, 4.0, 5.0], [0.0, 1.0, 2.0, 3.0, 4.0, 5.0]]
    areas = [
        [3.142, 6.283, 9.425, 12.566, 15.708, 18.85],
        [3.142, 6.283, 9.425, 12.566, 15.708, 18.85],
    ]
    storages = [
        [0.0, 4.712, 12.567, 23.562, 37.699, 54.978],
        [0.0, 4.712, 12.567, 23.562, 37.699, 54.978],
    ]
    node_ids = Int32[1, 2]
    dir = joinpath(
        @__DIR__,
        "../../generated_testmodels/basic_basin_both_area_and_storage/results/",
    )

    Ribasim.output_basin_profiles(levels, areas, storages, node_ids, dir)
    filename = joinpath(dir, "basin_profiles.csv")
    data = readdlm(filename, ',')

    # Extract columns from data
    level_col = data[:, 2]
    area_col = data[:, 3]
    storage_col = data[:, 4]

    # Compare with expected values
    @test level_col ≈ [levels[1]; levels[2]]
    @test area_col ≈ [areas[1]; areas[2]]
    @test storage_col ≈ [storages[1]; storages[2]]
end
