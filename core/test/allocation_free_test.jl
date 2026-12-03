@testitem "Heap allocations in the hot paths" setup = [Teamcity] begin
    using Logging: NullLogger, with_logger
    using Ribasim.CVectors: CVector, getaxes, getdata
    using SciMLBase: SciMLBase, step!

    "Bytes allocated by `f(args...)`, measured on the second call to exclude compilation."
    function allocated(setup::S, f::F, args::Vararg{Any, N}) where {S, F, N}
        setup()
        f(args...)
        setup()
        return @allocated f(args...)
    end

    # Use the CVector, so that its construction is not optimized away
    wrap_state(u) = sum(CVector(getdata(u), getaxes(u)))

    "The bytes allocated per function that runs during a simulation, apart from saving results."
    function hot_path_allocations(model)
        (; integrator) = model
        (; u, p, t) = integrator
        du = zero(u)
        noop = Returns(nothing)
        # Make the right hand side recompute everything that depends on t and the storages
        function new_state()
            p.time_dependent_cache.t_prev_call[1] = -1.0
            p.current_basin_properties.storage_prev_call .= NaN
            return nothing
        end

        results = Pair{Symbol, Int}[]
        add(name, setup, f, args...) = push!(results, name => allocated(setup, f, args...))

        add(:state_vector, noop, wrap_state, u)
        add(:water_balance, new_state, Ribasim.water_balance!, du, u, p, t)
        jacobian = integrator.f.jac_prototype
        if jacobian isa Ribasim.RibasimJacobian
            refresh() = (p.p_mutable.refresh_jac = true)
            add(:jacobian, refresh, SciMLBase.update_coefficients!, jacobian, u, p, t)
        end
        add(:limit_flow, noop, Ribasim.limit_flow!, u, integrator, p, t)
        add(:cumulative_forcing, noop, Ribasim.update_cumulative_forcing!, p, t)
        add(:negative_storage, noop, Ribasim.check_negative_storage, u, t, integrator)
        add(:cumulative_flows, noop, Ribasim.update_cumulative_flows!, u, t, integrator)
        add(:concentrations, noop, Ribasim.update_concentrations!, u, t, integrator)
        # This callback also runs without DiscreteControl nodes. A control state change isn't
        # measured, since recording it allocates.
        add(:discrete_control, noop, Ribasim.apply_discrete_control!, integrator)
        add(:basin_forcing, noop, Ribasim.update_basin!, integrator)
        add(:reset_condition, noop, Ribasim.cumulative_flow_reset_condition, u, t, integrator)
        add(:reset, noop, Ribasim.reset_cumulative_flows!, integrator)
        return results
    end

    # Test model => the functions that still allocate
    models = [
        "basic" => Symbol[],
        "basic_transient" => Symbol[],
        "pid_control" => Symbol[],
        "pump_discrete_control" => Symbol[],
        # DiscreteControl listening to a flow, which needs the derivative
        "connector_node_flow_condition" => Symbol[],
        "junction_control" => Symbol[],
        "junction_chained_continuous_control" => Symbol[],
        "tracer_user_demand" => Symbol[],
        # Uses an explicit solver
        "user_demand" => Symbol[],
    ]

    @testset Teamcity.TeamcityTestSet "$name" for (name, still_allocating) in models
        toml_path = normpath(@__DIR__, "../../generated_testmodels/$name/ribasim.toml")
        @test ispath(toml_path)
        model = with_logger(() -> Ribasim.Model(toml_path), NullLogger())
        # Get past the start of the simulation
        foreach(_ -> step!(model.integrator), 1:10)

        for (function_name, bytes) in hot_path_allocations(model)
            # The function name is part of the comparison to show it on failure
            @test (function_name, bytes) == (function_name, 0) broken =
                function_name in still_allocating
        end
    end

    # A whole solver step, which also covers the solver itself and callbacks that are not
    # listed above
    @testset Teamcity.TeamcityTestSet "solver step" begin
        toml_path = normpath(@__DIR__, "../../generated_testmodels/basic/ribasim.toml")
        # Without specialization the solver calls the right hand side dynamically, which allocates
        config = Ribasim.Config(toml_path; solver_specialize = true)
        model = with_logger(() -> Ribasim.Model(config), NullLogger())
        foreach(_ -> step!(model.integrator), 1:10)
        # The minimum leaves out the steps that save results
        bytes = minimum(_ -> allocated(Returns(nothing), step!, model.integrator), 1:10)
        @test bytes == 0
    end
end
