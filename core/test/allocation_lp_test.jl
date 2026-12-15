@testmodule AllocationLPOracle begin
    # Compares the allocation LP with the JuMP problem of an allocation model

    import JuMP
    import BasicModelInterface as BMI
    import Ribasim
    using Logging: with_logger, NullLogger

    include("../../utils/utils.jl")

    # The blocks that are indexed by a link, which is a Tuple, but is a single index
    link_blocks = Set(
        [
            :flow,
            :user_demand_return_flow_junction,
            :junction_outflow,
            :secondary_network_allocated_sum_constraint,
            (
                Symbol("flow_conservation_junction_$name") for name in (
                        "pump", "outlet", "linear_resistance", "manning_resistance",
                        "tabulated_rating_curve",
                    )
            )...,
        ]
    )
    access(container, block, key) =
        (key isa Tuple && !(block in link_blocks)) ? container[key...] : container[key]

    "The JuMP variable that is the column of the LP of `block` with identifier `key`"
    function jump_variable(problem, block::Symbol, key)
        name = string(block)
        variable_by_name(variable_name) = JuMP.variable_by_name(problem, variable_name)
        if block in (
                :basin_storage_change, :low_storage_factor, :flow, :user_demand_allocated,
                :flow_demand_allocated, :flow_demand_extra, :storage_slack_lower,
                :storage_slack_upper, :tabulated_rating_curve_capacity_slack,
                :secondary_network_allocated, :average_flow_unit_error, :flow_change,
            )
            return access(problem[block], block, key)
        elseif endswith(name, "_error_first") || endswith(name, "_error_second")
            base, objective = rsplit(name, "_error_"; limit = 2)
            return problem[Symbol(base, "_error")][key..., Symbol(objective)]
        elseif startswith(name, "level_demand_error_")
            _, _, _, side, objective = split(name, "_")
            return problem[:level_demand_error][key..., Symbol(side), Symbol(objective)]
        elseif startswith(name, "average_storage_unit_error_")
            return problem[:average_storage_unit_error][key, Symbol(last(split(name, "_")))]
        elseif block in (:flow_change_slack_negative, :flow_change_slack_positive)
            sign = block == :flow_change_slack_negative ? -1 : 1
            return problem[:flow_change_slack][key, sign]
        elseif endswith(name, "_relative_error_slack")
            return variable_by_name("$(name)[$(key[1]),$(key[2])]")
        elseif block == :secondary_network_fairness_error_slack
            return variable_by_name(
                "secondary_network_demand_fairness_error_slack[$(key[1]),$(key[2])]"
            )
        elseif endswith(name, "_fairness_error_slack")
            return variable_by_name("$(name)[$(key[1]),$(key[2])]")
        elseif startswith(name, "level_demand_fairness_error_slack_")
            side = last(split(name, "_"))
            return variable_by_name(
                "level_demand_fairness_error_slack[$(key[1]),$(key[2]),$side]"
            )
        end
        error("No JuMP variable known for the block $block")
    end

    """
    The index of the column and row in the data of the JuMP problem (`JuMP.lp_matrix_data`) for
    each column and row of the LP. Throws if the columns or rows of the two differ. The rows
    `objective_constraint` are left out, since the JuMP problem only has them during a fallback.
    """
    function column_and_row_maps(lp, problem, data)
        column_of_variable = Dict(v => i for (i, v) in enumerate(data.variables))
        row_of_constraint = Dict(c => i for (i, c) in enumerate(data.affine_constraints))
        column_map = Dict{Int, Int}()
        row_map = Dict{Int, Int}()
        # The LP has the rows and columns of both control states of a node, the JuMP problem
        # only those of the current state
        control_columns = (
            :tabulated_rating_curve_capacity_slack, :flow_change,
            :flow_change_slack_negative, :flow_change_slack_positive,
        )
        control_rows = (
            :tabulated_rating_curve_constraint, :pump_constraint, :outlet_constraint,
            :tabulated_rating_curve_capacity_constraint, :flow_change_constraint,
        )
        for block in instances(Ribasim.AllocationLPColumn.T), key in Ribasim.allocation_lp_keys(lp, block)
            name = Symbol(block)
            variable = try
                jump_variable(problem, name, Ribasim.allocation_lp_key_value(key))
            catch
                name in control_columns ? nothing : rethrow()
            end
            isnothing(variable) && continue
            column_map[Ribasim.allocation_lp_column(lp, block, key)] = column_of_variable[variable]
        end
        for block in instances(Ribasim.AllocationLPRow.T), key in Ribasim.allocation_lp_keys(lp, block)
            block == Ribasim.AllocationLPRow.objective_constraint && continue
            name = Symbol(block)
            constraint = try
                access(problem[name], name, Ribasim.allocation_lp_key_value(key))
            catch
                name in control_rows ? nothing : rethrow()
            end
            isnothing(constraint) && continue
            row_map[Ribasim.allocation_lp_row(lp, block, key)] = row_of_constraint[constraint]
        end
        if length(unique(values(column_map))) != length(data.variables) ||
                length(unique(values(row_map))) != length(data.affine_constraints)
            error("The rows or columns of the LP and the JuMP problem differ in number")
        end
        return column_map, row_map
    end

    "The name of the block of a column or row of the LP"
    function block_of(axes, index)
        for (name, range) in pairs(axes)
            index in range && return name
        end
        return error("$index is in no block")
    end

    "Run `f(model_name, p, u, t, allocation_models)` for each test model with allocation"
    function foreach_allocation_model(f)
        for toml_path in get_testmodels()
            model_name = basename(dirname(toml_path))
            if startswith(model_name, "invalid_") || startswith(model_name, "precompile_workload")
                continue
            end
            # Results of its own, since other test items run the same models in parallel
            config = Ribasim.Config(toml_path; results_dir = mktempdir())
            config.experimental.allocation || continue

            model = with_logger(NullLogger()) do
                model = Ribasim.Model(config)
                BMI.update_until(model, 86400.0)
                model
            end
            (; p, u, t) = model.integrator
            f(model_name, p, u, t, p.p_independent.allocation.allocation_models)
        end
        return nothing
    end

    """
    Do the data transfer of the JuMP problems of `allocation_models` up to the solves, for
    an allocation timestep `Δt` from `t`. Returns the linearization of the flows.
    """
    function replay_jump_values!(p, u, t, Δt, allocation_models)
        (; p_independent) = p
        foreach(Ribasim.release_objectives!, allocation_models)
        Ribasim.update_scaling!(p, t, Δt, t)
        linearization = p_independent.allocation.flow_linearization[]
        storage = p.current_basin_properties.current_storage
        Ribasim.linearize_flows!(linearization, p, storage, u, zero(u), t + Δt)

        for allocation_model in allocation_models
            Ribasim.update_control_states!(allocation_model, p_independent)
            Ribasim.set_simulation_data!(allocation_model, p, t, Δt, linearization, t)
            Ribasim.reset_demand_coefficients(allocation_model)
            Ribasim.set_demands!(allocation_model, p, t, Δt)
            Ribasim.update_flow_variable_bounds!(allocation_model, p, t, Δt)
            Ribasim.update_user_demand_flow_bounds!(allocation_model, p, t)
            Ribasim.update_flow_demand_variable_bounds!(allocation_model, p_independent)
            Ribasim.normalize_flow_demand_objectives!(allocation_model)
        end
        return linearization
    end

    """
    A source of 10 supplies a senior user which wants 6, a junior user which wants 8, and what is
    left goes unused, up to `unused_upper`. `stages` holds `(user, cost, retain)`, where the user is
    `:senior`, `:junior` or `:unused`. Returns the LP, its columns of the users, and an allocation
    model to pass on.
    """
    function senior_junior_lp(stages; unused_upper = Inf)
        users = (:senior, :junior, :unused)
        links = [(Ribasim.NodeID(:Basin, i, i), Ribasim.NodeID(:Pump, 10 + i, i)) for i in 1:3]
        builder = Ribasim.AllocationLPBuilder()
        Ribasim.add_allocation_lp_columns!(builder, Ribasim.AllocationLPColumn.flow, links)
        Ribasim.add_allocation_lp_rows!(builder, Ribasim.AllocationLPRow.junction_outflow, links[1:1])
        for link in links
            Ribasim.add_allocation_lp_entry!(builder, (Ribasim.AllocationLPRow.junction_outflow, links[1]), (Ribasim.AllocationLPColumn.flow, link), 1.0)
        end
        for (user, cost, retain) in stages
            Ribasim.add_allocation_lp_stage!(
                builder;
                type = Ribasim.AllocationObjectiveType.none,
                terms = [(Ribasim.AllocationLPColumn.flow, links[findfirst(==(user), users)]) => cost],
                retain,
            )
        end
        lp = Ribasim.AllocationLP(builder)
        row = Ribasim.allocation_lp_row(lp, Ribasim.AllocationLPRow.junction_outflow, links[1])
        lp.row_lower[row] = 10.0
        lp.row_upper[row] = 10.0
        columns = [Ribasim.allocation_lp_column(lp, Ribasim.AllocationLPColumn.flow, link) for link in links]
        lp.col_lower[columns] .= 0.0
        lp.col_upper[columns] .= (6.0, 8.0, unused_upper)

        allocation_model = Ribasim.AllocationModel(;
            subnetwork_id = Int32(1),
            node_ids_in_subnetwork = Ribasim.NodeIDsInSubnetwork(
                (Ribasim.NodeID[] for _ in 1:14)...
            ),
            problem = JuMP.Model(),
            has_demand_priority = Bool[],
        )
        return lp, columns, allocation_model
    end

    export column_and_row_maps, block_of, foreach_allocation_model, replay_jump_values!,
        senior_junior_lp
end

@testitem "Allocation LP pattern equals the JuMP problem" setup = [AllocationLPOracle] begin
    import JuMP
    using SparseArrays: findnz, rowvals

    failure_reasons = String[]
    n_subnetworks = Ref(0)
    used_column_blocks = Set{Ribasim.AllocationLPColumn.T}()

    AllocationLPOracle.foreach_allocation_model() do model_name, p, _, _, allocation_models
        for allocation_model in allocation_models
            n_subnetworks[] += 1
            label = "$model_name subnetwork $(allocation_model.subnetwork_id)"
            # Compare the problem without what the objectives added to it
            Ribasim.release_objectives!(allocation_model)
            (; problem) = allocation_model
            lp = Ribasim.AllocationLP(allocation_model, p.p_independent)
            data = JuMP.lp_matrix_data(problem)

            # Every row and column of the LP is one of the JuMP problem, and the other way around
            column_map, row_map = try
                AllocationLPOracle.column_and_row_maps(lp, problem, data)
            catch e
                push!(failure_reasons, "$label: $(sprint(showerror, e))")
                continue
            end
            for block in instances(Ribasim.AllocationLPColumn.T)
                isempty(Ribasim.allocation_lp_keys(lp, block)) || push!(used_column_blocks, block)
            end

            # The LP stores every entry of the JuMP problem. It can store more, since an entry
            # that is zero now can be nonzero later.
            rows, columns, _ = findnz(lp.A)
            pattern = Set(
                (row_map[i], column_map[j]) for (i, j) in zip(rows, columns) if haskey(row_map, i)
            )
            old_rows, old_columns, _ = findnz(data.A)
            missing_entries = setdiff(Set(zip(old_rows, old_columns)), pattern)
            isempty(missing_entries) ||
                push!(failure_reasons, "$label: $(length(missing_entries)) entries are not stored")

            # The 0-based vectors for HiGHS
            @test length(lp.a_start0) == size(lp.A, 2)
            @test lp.a_start0 == lp.A.colptr[1:(end - 1)] .- 1
            @test lp.a_index0 == rowvals(lp.A) .- 1
            @test length(Ribasim.allocation_lp_keys(lp, Ribasim.AllocationLPColumn.flow)) ==
                length(allocation_model.flow_links_subnetwork)
        end
    end

    foreach(println, failure_reasons)
    @test isempty(failure_reasons)
    @test n_subnetworks[] > 30
    # The test models exercise all columns
    @test used_column_blocks == Set(instances(Ribasim.AllocationLPColumn.T))
end

@testitem "Allocation LP values equal the JuMP problem" setup = [AllocationLPOracle] begin
    import JuMP

    # The values which follow from the solutions of other subnetworks are not set yet
    is_secondary_network_block(name) = startswith(string(name), "secondary_network")

    "Whether two values are equal, where infinite bounds are equal if they have the same sign"
    same(a, b) = a == b || isapprox(a, b; rtol = 1.0e-12, atol = 1.0e-12)

    Δt = 86400.0
    failure_reasons = String[]
    n_values = Ref(0)

    AllocationLPOracle.foreach_allocation_model() do model_name, p, u, t, allocation_models
        (; p_independent) = p
        linearization = AllocationLPOracle.replay_jump_values!(p, u, t, Δt, allocation_models)

        for allocation_model in allocation_models
            label = "$model_name subnetwork $(allocation_model.subnetwork_id)"
            (; problem) = allocation_model
            lp = Ribasim.AllocationLP(allocation_model, p_independent)
            Ribasim.set_allocation_lp_values!(lp, allocation_model, p, t, Δt, linearization, t)
            data = JuMP.lp_matrix_data(problem)
            column_map, row_map = AllocationLPOracle.column_and_row_maps(lp, problem, data)
            (; column_axes, row_axes) = lp

            function check(what, new, old)
                n_values[] += 1
                same(new, old) || push!(failure_reasons, "$label: $what is $new, not $old")
            end

            for (column, old_column) in column_map
                block = AllocationLPOracle.block_of(column_axes, column)
                is_secondary_network_block(block) && continue
                key = column - first(column_axes[block]) + 1
                check("lower bound of $block $key", lp.col_lower[column], data.x_lower[old_column])
                check("upper bound of $block $key", lp.col_upper[column], data.x_upper[old_column])
            end
            for (row, old_row) in row_map
                block = AllocationLPOracle.block_of(row_axes, row)
                is_secondary_network_block(block) && continue
                key = row - first(row_axes[block]) + 1
                check("lower bound of row $block $key", lp.row_lower[row], data.b_lower[old_row])
                check("upper bound of row $block $key", lp.row_upper[row], data.b_upper[old_row])
            end

            # The coefficients, where the JuMP problem has no entry if the coefficient is zero
            rows, columns, values = Ribasim.findnz(lp.A)
            for (row, column, value) in zip(rows, columns, values)
                haskey(row_map, row) || continue
                row_block = AllocationLPOracle.block_of(row_axes, row)
                column_block = AllocationLPOracle.block_of(column_axes, column)
                (is_secondary_network_block(row_block) || is_secondary_network_block(column_block)) &&
                    continue
                check(
                    "coefficient of $column_block in row $row_block",
                    value,
                    data.A[row_map[row], column_map[column]],
                )
            end
        end
    end

    foreach(println, first(failure_reasons, 30))
    @test isempty(failure_reasons)
    @test n_values[] > 1000
end

@testitem "Allocation LP has an empty block for what a subnetwork doesn't have" begin
    using Ribasim: AllocationLP, AllocationLPBuilder, ALLOCATION_LP_COLUMN_NAMES, ALLOCATION_LP_ROW_NAMES

    # An LP without entries has all blocks, which are empty, so its type doesn't depend on the model
    lp = AllocationLP(AllocationLPBuilder())
    @test size(lp.A) == (0, 0)
    @test propertynames(lp.column_axes) == ALLOCATION_LP_COLUMN_NAMES
    @test propertynames(lp.row_axes) == ALLOCATION_LP_ROW_NAMES
    @test all(isempty, values(lp.column_axes))

    # A duplicate entry would be summed by `sparse`, which would silently change the pattern
    link = (Ribasim.NodeID(:Basin, 1, 1), Ribasim.NodeID(:Pump, 2, 1))
    builder = AllocationLPBuilder()
    Ribasim.add_allocation_lp_columns!(builder, Ribasim.AllocationLPColumn.flow, [link])
    Ribasim.add_allocation_lp_rows!(builder, Ribasim.AllocationLPRow.junction_outflow, [link])
    Ribasim.add_allocation_lp_entry!(builder, (Ribasim.AllocationLPRow.junction_outflow, link), (Ribasim.AllocationLPColumn.flow, link), 1.0)
    @test AllocationLP(builder).A.nzval == [1.0]
    Ribasim.add_allocation_lp_entry!(builder, (Ribasim.AllocationLPRow.junction_outflow, link), (Ribasim.AllocationLPColumn.flow, link), 1.0)
    @test_throws ErrorException AllocationLP(builder)

    # An identifier can only be added once to a block, and an entry needs its row and column
    @test_throws ErrorException Ribasim.add_allocation_lp_columns!(builder, Ribasim.AllocationLPColumn.flow, [link])
    @test_throws KeyError Ribasim.add_allocation_lp_entry!(
        AllocationLPBuilder(), (Ribasim.AllocationLPRow.junction_outflow, link), (Ribasim.AllocationLPColumn.flow, link), 1.0
    )
end

@testitem "Allocation LP solves a small problem with HiGHS" begin
    using Ribasim: AllocationLP, AllocationLPBuilder, solve_allocation_lp!, allocation_lp_is_optimal
    using SparseArrays: nonzeros

    # min x subject to x = 3
    link = (Ribasim.NodeID(:Basin, 1, 1), Ribasim.NodeID(:Pump, 2, 1))
    builder = AllocationLPBuilder()
    Ribasim.add_allocation_lp_columns!(builder, Ribasim.AllocationLPColumn.flow, [link])
    Ribasim.add_allocation_lp_rows!(builder, Ribasim.AllocationLPRow.junction_outflow, [link])
    Ribasim.add_allocation_lp_entry!(builder, (Ribasim.AllocationLPRow.junction_outflow, link), (Ribasim.AllocationLPColumn.flow, link), 1.0)
    lp = AllocationLP(builder)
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

@testitem "Allocation LP solves like the JuMP problem" setup = [AllocationLPOracle] begin
    import JuMP

    Δt = 86400.0
    failure_reasons = String[]
    n_objectives = Ref(0)

    AllocationLPOracle.foreach_allocation_model() do model_name, p, u, t, allocation_models
        linearization = AllocationLPOracle.replay_jump_values!(p, u, t, Δt, allocation_models)

        for allocation_model in allocation_models
            label = "$model_name subnetwork $(allocation_model.subnetwork_id)"
            (; problem) = allocation_model
            lp = Ribasim.AllocationLP(allocation_model, p.p_independent)
            # The values which follow from the solutions of other subnetworks are not set yet
            isempty(Ribasim.allocation_lp_keys(lp, Ribasim.AllocationLPColumn.secondary_network_allocated)) ||
                continue
            Ribasim.set_allocation_lp_values!(lp, allocation_model, p, t, Δt, linearization, t)

            data = JuMP.lp_matrix_data(problem)
            column_map, _ = AllocationLPOracle.column_and_row_maps(lp, problem, data)
            new_of_old = Dict(old => new for (new, old) in column_map)
            new_of_variable =
                Dict(variable => new_of_old[i] for (i, variable) in enumerate(data.variables))

            for objective in allocation_model.objectives, expression in objective.expressions
                iszero(expression) && continue
                n_objectives[] += 1

                JuMP.@objective(problem, Min, expression)
                Ribasim.optimize_cold!(problem)
                jump_optimal = JuMP.termination_status(problem) == JuMP.OPTIMAL

                lp.col_cost .= 0.0
                for (variable, coefficient) in expression.terms
                    lp.col_cost[new_of_variable[variable]] = coefficient
                end
                status = Ribasim.solve_allocation_lp!(lp)
                lp_optimal = Ribasim.allocation_lp_is_optimal(status)

                if jump_optimal != lp_optimal
                    push!(
                        failure_reasons,
                        "$label $(objective.type): JuMP optimal is $jump_optimal, the LP $lp_optimal",
                    )
                    continue
                end
                lp_optimal || continue

                jump_value = JuMP.objective_value(problem)
                lp_value = Ribasim.allocation_lp_objective_value(lp) + expression.constant
                isapprox(jump_value, lp_value; rtol = 1.0e-6, atol = 1.0e-8) ||
                    push!(failure_reasons, "$label $(objective.type): objective $lp_value, not $jump_value")

                # The solution satisfies the constraints and bounds of the LP, by its own matrix
                x = lp.col_value
                activity = lp.A * x
                tolerance = 1.0e-6
                violation = max(
                    maximum(abs.(activity - lp.row_value); init = 0.0),
                    maximum(lp.row_lower - lp.row_value; init = 0.0),
                    maximum(lp.row_value - lp.row_upper; init = 0.0),
                    maximum(lp.col_lower - x; init = 0.0),
                    maximum(x - lp.col_upper; init = 0.0),
                )
                violation ≤ tolerance * max(1.0, maximum(abs, x; init = 0.0)) ||
                    push!(failure_reasons, "$label $(objective.type): the solution violates the LP by $violation")
            end
        end
    end

    foreach(println, first(failure_reasons, 30))
    @test isempty(failure_reasons)
    @test n_objectives[] > 50
end

@testitem "Allocation LP stages are handed over by fixing columns" setup = [AllocationLPOracle] begin
    using Ribasim: optimize_allocation_lp!, allocation_lp_is_optimal, release_allocation_lp_fixed_columns!

    lp, (senior, junior, unused), allocation_model = AllocationLPOracle.senior_junior_lp(
        [
            # Not retained, so the next stage can take the water back from the junior user
            (:junior, -1.0, false),
            (:senior, -1.0, true),
            (:junior, -1.0, true),
        ]
    )
    status, failed_stage = optimize_allocation_lp!(lp, allocation_model)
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

    release_allocation_lp_fixed_columns!(lp)
    @test isempty(lp.bounds_before_fixing)
    @test (lp.col_lower[senior], lp.col_upper[senior]) == (0, 6)
    @test (lp.col_lower[unused], lp.col_upper[unused]) == (0, Inf)
end

@testitem "Allocation LP stages are constrained if fixing columns leaves no solution" setup = [AllocationLPOracle] begin
    using Ribasim: optimize_allocation_lp!, allocation_lp_is_optimal, release_allocation_lp_stages!

    lp, (senior, junior, unused), allocation_model = AllocationLPOracle.senior_junior_lp(
        [(:senior, -1.0, true), (:junior, -1.0, true), (:unused, -1.0, true)];
        unused_upper = 100.0,
    )

    # As if the senior user was optimized for before, and handed over with a fixed column
    # which leaves no solution, as numerical errors can cause on large problems
    push!(lp.retained_stages, 1)
    lp.stage_values[1] = -6.0
    push!(lp.columns_to_fix, (unused, 20.0))

    status = @test_logs (:info, r"constraining them instead") match_mode = :any begin
        first(optimize_allocation_lp!(lp, allocation_model, 2:3))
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

@testitem "Allocation LP optimizes the stages like JuMP" setup = [AllocationLPOracle] begin
    import JuMP

    Δt = 86400.0
    failure_reasons = String[]
    n_compared = Ref(0)

    AllocationLPOracle.foreach_allocation_model() do model_name, p, u, t, allocation_models
        linearization = AllocationLPOracle.replay_jump_values!(p, u, t, Δt, allocation_models)
        (; config) = p.p_independent.allocation

        for allocation_model in allocation_models
            label = "$model_name subnetwork $(allocation_model.subnetwork_id)"
            (; problem, objectives) = allocation_model
            lp = Ribasim.AllocationLP(allocation_model, p.p_independent)
            # The values which follow from the solutions of other subnetworks are not set yet
            isempty(Ribasim.allocation_lp_keys(lp, Ribasim.AllocationLPColumn.secondary_network_allocated)) ||
                continue
            Ribasim.set_allocation_lp_values!(lp, allocation_model, p, t, Δt, linearization, t)

            data = JuMP.lp_matrix_data(problem)
            column_map, _ = AllocationLPOracle.column_and_row_maps(lp, problem, data)
            new_of_old = Dict(old => new for (new, old) in column_map)
            new_of_variable =
                Dict(variable => new_of_old[i] for (i, variable) in enumerate(data.variables))

            # The stages are the expressions of the objectives of the JuMP problem, with the same costs
            expressions = [
                (objective, expression, retain) for objective in objectives for
                    (expression, retain) in zip(objective.expressions, objective.retain_expressions)
            ]
            if length(expressions) != length(lp.stages)
                push!(failure_reasons, "$label: $(length(lp.stages)) stages, not $(length(expressions))")
                continue
            end
            for (stage_idx, (stage, (objective, expression, retain))) in
                enumerate(zip(lp.stages, expressions))
                what = "$label stage $stage_idx ($(objective.type))"
                (stage.type, stage.demand_priority, stage.retain) ==
                    (objective.type, objective.demand_priority, retain) ||
                    push!(failure_reasons, "$what: type, priority or retain differ")
                jump_costs = Dict(
                    new_of_variable[variable] => cost for (variable, cost) in expression.terms if
                        !iszero(cost)
                )
                lp_costs = Dict(
                    column => cost for (column, cost) in zip(stage.columns, stage.coefficients) if
                        !iszero(cost)
                )
                (
                    keys(jump_costs) == keys(lp_costs) &&
                        all(isapprox(lp_costs[c], jump_costs[c]; rtol = 1.0e-12) for c in keys(lp_costs))
                ) || push!(failure_reasons, "$what: the costs differ")
            end

            # The optimal value of every retained stage. These are unique, also if the
            # solutions differ by ties.
            Ribasim.optimize_multi_objective!(allocation_model, config, t)
            jump_values = [value for (_, value) in allocation_model.retained_objectives]
            status, failed_stage = Ribasim.optimize_allocation_lp!(lp, allocation_model)
            if !Ribasim.allocation_lp_is_optimal(status)
                push!(failure_reasons, "$label: stage $failed_stage ends with status $status")
                continue
            end
            lp_values = [lp.stage_values[stage_idx] for stage_idx in lp.retained_stages]
            if length(lp_values) != length(jump_values)
                push!(failure_reasons, "$label: $(length(lp_values)) retained stages, not $(length(jump_values))")
                continue
            end
            for (k, (lp_value, jump_value)) in enumerate(zip(lp_values, jump_values))
                n_compared[] += 1
                isapprox(lp_value, jump_value; atol = 1.0e-6 * max(1.0, abs(jump_value))) ||
                    push!(failure_reasons, "$label retained stage $k: value $lp_value, not $jump_value")
            end
        end
    end

    foreach(println, first(failure_reasons, 30))
    @test isempty(failure_reasons)
    @test n_compared[] > 100
end

@testitem "Allocation LPs of all subnetworks optimize like JuMP" setup = [AllocationLPOracle] begin
    using Ribasim:
        release_objectives!, update_scaling!, linearize_flows!, get_secondary_networks,
        get_primary_network, has_primary_network, is_primary_network, update_control_states!,
        set_simulation_data!, reset_demand_coefficients, set_demands!,
        update_flow_variable_bounds!, update_user_demand_flow_bounds!,
        update_flow_demand_variable_bounds!, normalize_flow_demand_objectives!,
        preprocess_demand_collection!, optimize_multi_objective!, set_secondary_network_demands!,
        allocate_flows_to_subnetwork

    "`update_allocation!` with the JuMP problems, up to reading the results"
    function jump_allocation_step!(p, u, t, Δt)
        (; p_independent) = p
        (; allocation) = p_independent
        (; allocation_models, primary_network_connections, demand_priorities_all, config) =
            allocation
        foreach(release_objectives!, allocation_models)
        update_scaling!(p, t, Δt, t)
        linearization = allocation.flow_linearization[]
        storage = p.current_basin_properties.current_storage
        linearize_flows!(linearization, p, storage, u, zero(u), t + Δt)

        function set_values!(allocation_model)
            set_demands!(allocation_model, p, t, Δt)
            update_flow_variable_bounds!(allocation_model, p, t, Δt)
            update_user_demand_flow_bounds!(allocation_model, p, t)
            update_flow_demand_variable_bounds!(allocation_model, p_independent)
            normalize_flow_demand_objectives!(allocation_model)
        end
        for secondary_network in get_secondary_networks(allocation_models)
            update_control_states!(secondary_network, p_independent)
            set_simulation_data!(secondary_network, p, t, Δt, linearization, t)
            reset_demand_coefficients(secondary_network)
            set_values!(secondary_network)
        end
        if has_primary_network(allocation)
            primary_network = get_primary_network(allocation_models)
            update_control_states!(primary_network, p_independent)
            set_simulation_data!(primary_network, p, t, Δt, linearization, t)
            reset_demand_coefficients(primary_network)
            for secondary_network in
                sort(get_secondary_networks(allocation_models); by = x -> x.subnetwork_id)
                preprocess_demand_collection!(secondary_network, p_independent)
                optimize_multi_objective!(
                    secondary_network,
                    config,
                    t,
                    primary_network_connections[secondary_network.subnetwork_id],
                )
                set_secondary_network_demands!(primary_network, secondary_network, demand_priorities_all)
                release_objectives!(secondary_network)
            end
            set_values!(primary_network)
        end
        for allocation_model in allocation_models
            optimize_multi_objective!(allocation_model, config, t)
            if is_primary_network(allocation_model.subnetwork_id)
                allocate_flows_to_subnetwork(allocation_models, primary_network_connections)
            end
        end
        return linearization
    end

    Δt = 86400.0
    failure_reasons = String[]
    n_compared = Ref(0)
    n_secondary_networks = Ref(0)

    AllocationLPOracle.foreach_allocation_model() do model_name, p, u, t, allocation_models
        linearization = jump_allocation_step!(p, u, t, Δt)
        jump_values = [
            [value for (_, value) in allocation_model.retained_objectives] for
                allocation_model in allocation_models
        ]
        jump_demands = [deepcopy(model.secondary_network_demand) for model in allocation_models]

        allocation_lps = Ribasim.AllocationLPs(p.p_independent)
        status, failed_subnetwork, failed_stage =
            Ribasim.optimize_allocation_lps!(allocation_lps, p, t, Δt, linearization, t)
        if !Ribasim.allocation_lp_is_optimal(status)
            push!(failure_reasons, "$model_name: subnetwork $failed_subnetwork stage $failed_stage ends with status $status")
            return
        end

        for (i, (lp, allocation_model)) in enumerate(zip(allocation_lps.lps, allocation_models))
            label = "$model_name subnetwork $(allocation_model.subnetwork_id)"
            # The optimal value of every retained stage of the final solve
            lp_values = [lp.stage_values[stage_idx] for stage_idx in lp.retained_stages]
            if length(lp_values) != length(jump_values[i])
                push!(failure_reasons, "$label: $(length(lp_values)) retained stages, not $(length(jump_values[i]))")
                continue
            end
            for (k, (lp_value, jump_value)) in enumerate(zip(lp_values, jump_values[i]))
                n_compared[] += 1
                isapprox(lp_value, jump_value; atol = 1.0e-6 * max(1.0, abs(jump_value))) ||
                    push!(failure_reasons, "$label retained stage $k: value $lp_value, not $jump_value")
            end
            # The demands that a secondary network asks from the primary network
            is_primary_network(allocation_model.subnetwork_id) && continue
            for (link, demands) in allocation_model.secondary_network_demand
                n_secondary_networks[] += 1
                isapprox(demands, jump_demands[i][link]; atol = 1.0e-6 * max(1.0, maximum(abs, demands))) ||
                    push!(failure_reasons, "$label: demands $demands of $link, not $(jump_demands[i][link])")
            end
        end
    end

    foreach(println, first(failure_reasons, 30))
    @test isempty(failure_reasons)
    @test n_compared[] > 100
    # The models with secondary networks are compared too
    @test n_secondary_networks[] > 0
end

@testitem "Allocation LP follows a switch of allocation control without a new pattern" setup = [AllocationLPOracle] begin
    import BasicModelInterface as BMI
    using Ribasim: NodeID, AllocationLPRow, AllocationLPColumn, allocation_lp_row, allocation_lp_column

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
    lp = Ribasim.AllocationLP(allocation_model, p_independent)
    pattern = (copy(lp.a_start0), copy(lp.a_index0))

    for controlled in (true, false)
        p_independent.pump.allocation_controlled[pump_id.idx] = controlled
        # The JuMP problem rebuilds its control constraints here
        linearization = AllocationLPOracle.replay_jump_values!(p, u, t, Δt, allocation_models)
        @test (pump_id in only(axes(allocation_model.problem[:pump_constraint]))) == !controlled
        Ribasim.release_allocation_lp_stages!(lp)
        Ribasim.set_allocation_lp_values!(lp, allocation_model, p, t, Δt, linearization, t)

        # The law row of the Pump is free with control by allocation, its flow change rows without
        law_row = allocation_lp_row(lp, AllocationLPRow.pump_constraint, pump_id)
        @test (lp.row_lower[law_row] == -Inf) == controlled
        flow_change = allocation_lp_column(lp, AllocationLPColumn.flow_change, pump_id)
        @test (lp.col_upper[flow_change] == 0.0) == !controlled

        # The optimal value of every retained stage equals the one of the rebuilt JuMP problem
        Ribasim.optimize_multi_objective!(allocation_model, config, t)
        jump_values = [value for (_, value) in allocation_model.retained_objectives]
        status, _ = Ribasim.optimize_allocation_lp!(lp, allocation_model)
        @test Ribasim.allocation_lp_is_optimal(status)
        lp_values = [lp.stage_values[stage_idx] for stage_idx in lp.retained_stages]
        @test length(lp_values) == length(jump_values)
        @test all(
            isapprox(a, b; atol = 1.0e-6 * max(1.0, abs(b))) for (a, b) in zip(lp_values, jump_values)
        )

        # The pattern of the LP didn't change
        @test (lp.a_start0, lp.a_index0) == pattern
    end
end

@testitem "Allocation LP failure reports the rows and bounds that contradict each other" begin
    import BasicModelInterface as BMI
    using Logging
    using Ribasim: AllocationFailure, AllocationLPColumn, NodeID, HiGHS

    toml_path =
        normpath(@__DIR__, "../../generated_testmodels/minimal_subnetwork/ribasim.toml")
    config = Ribasim.Config(toml_path; results_dir = mktempdir())
    model = Ribasim.Model(config)
    BMI.update(model)
    (; p_independent) = model.integrator.p
    allocation_lps = p_independent.allocation.lps[]
    lp = only(allocation_lps.lps)
    (; subnetwork_id) = only(allocation_lps.allocation_models)

    # The FlowBoundary takes more out of Basin #2 than it holds, and the Pump can't reverse
    Ribasim.release_allocation_lp_stages!(lp)
    link = (NodeID(:FlowBoundary, 1, p_independent), NodeID(:Basin, 2, p_independent))
    column = Ribasim.allocation_lp_column(lp, AllocationLPColumn.flow, link)
    lp.col_lower[column] = lp.col_upper[column] = -1.0e3
    status = Ribasim.solve_allocation_lp!(lp)
    @test status == HiGHS.kHighsModelStatusInfeasible

    fail(; can_retry) = Ribasim.allocation_lp_failure(
        allocation_lps, subnetwork_id, 1, status, config, 0.0; can_retry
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
