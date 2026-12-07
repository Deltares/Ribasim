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
    each column and row of the LP. Throws if the columns or rows of the two differ.
    """
    function column_and_row_maps(lp, problem, data)
        column_of_variable = Dict(v => i for (i, v) in enumerate(data.variables))
        row_of_constraint = Dict(c => i for (i, c) in enumerate(data.affine_constraints))
        column_map = Dict{Int, Int}()
        row_map = Dict{Int, Int}()
        for block in keys(Ribasim.ALLOCATION_LP_COLUMNS), key in lp.column_keys[block]
            variable = jump_variable(problem, block, key)
            column_map[Ribasim.allocation_lp_column(lp, block, key)] = column_of_variable[variable]
        end
        for block in keys(Ribasim.ALLOCATION_LP_ROWS), key in lp.row_keys[block]
            constraint = access(problem[block], block, key)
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
            Ribasim.Config(toml_path).experimental.allocation || continue

            model = with_logger(NullLogger()) do
                model = Ribasim.Model(toml_path)
                BMI.update_until(model, 86400.0)
                model
            end
            (; p, u, t) = model.integrator
            f(model_name, p, u, t, p.p_independent.allocation.allocation_models)
        end
        return nothing
    end

    export column_and_row_maps, block_of, foreach_allocation_model
end

@testitem "Allocation LP pattern equals the JuMP problem" setup = [AllocationLPOracle] begin
    import JuMP
    using SparseArrays: findnz, rowvals

    failure_reasons = String[]
    n_subnetworks = Ref(0)
    used_column_blocks = Set{Symbol}()

    AllocationLPOracle.foreach_allocation_model() do model_name, p, u, t, allocation_models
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
            for block in keys(Ribasim.ALLOCATION_LP_COLUMNS)
                isempty(lp.column_keys[block]) || push!(used_column_blocks, block)
            end

            # The LP stores every entry of the JuMP problem. It can store more, since an entry
            # that is zero now can be nonzero later.
            rows, columns, _ = findnz(lp.A)
            pattern = Set((row_map[i], column_map[j]) for (i, j) in zip(rows, columns))
            old_rows, old_columns, _ = findnz(data.A)
            missing_entries = setdiff(Set(zip(old_rows, old_columns)), pattern)
            isempty(missing_entries) ||
                push!(failure_reasons, "$label: $(length(missing_entries)) entries are not stored")

            # The 0-based vectors for HiGHS
            @test length(lp.a_start0) == size(lp.A, 2)
            @test lp.a_start0 == lp.A.colptr[1:(end - 1)] .- 1
            @test lp.a_index0 == rowvals(lp.A) .- 1
            @test length(lp.column_keys[:flow]) == length(allocation_model.flow_links_subnetwork)
        end
    end

    foreach(println, failure_reasons)
    @test isempty(failure_reasons)
    @test n_subnetworks[] > 30
    # The test models exercise all columns
    @test used_column_blocks == Set(keys(Ribasim.ALLOCATION_LP_COLUMNS))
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
        (; allocation) = p_independent
        foreach(Ribasim.release_objectives!, allocation_models)
        Ribasim.update_scaling!(p, t, Δt, t)
        linearization = allocation.flow_linearization[]
        storage = p.current_basin_properties.current_storage
        Ribasim.linearize_flows!(linearization, p, storage, u, zero(u), t + Δt)

        # The data transfer of the JuMP problem, up to the solves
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
                key = lp.column_keys[block][column - first(column_axes[block]) + 1]
                check("lower bound of $block $key", lp.col_lower[column], data.x_lower[old_column])
                check("upper bound of $block $key", lp.col_upper[column], data.x_upper[old_column])
            end
            for (row, old_row) in row_map
                block = AllocationLPOracle.block_of(row_axes, row)
                is_secondary_network_block(block) && continue
                key = lp.row_keys[block][row - first(row_axes[block]) + 1]
                check("lower bound of row $block $key", lp.row_lower[row], data.b_lower[old_row])
                check("upper bound of row $block $key", lp.row_upper[row], data.b_upper[old_row])
            end

            # The coefficients, where the JuMP problem has no entry if the coefficient is zero
            rows, columns, values = Ribasim.findnz(lp.A)
            for (row, column, value) in zip(rows, columns, values)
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
    using Ribasim: AllocationLP, AllocationLPBuilder, ALLOCATION_LP_COLUMNS, ALLOCATION_LP_ROWS

    # An LP without entries has all blocks, which are empty, so its type doesn't depend on the model
    lp = AllocationLP(AllocationLPBuilder())
    @test size(lp.A) == (0, 0)
    @test propertynames(lp.column_axes) == keys(ALLOCATION_LP_COLUMNS)
    @test propertynames(lp.row_axes) == keys(ALLOCATION_LP_ROWS)
    @test all(isempty, values(lp.column_axes))

    # A duplicate entry would be summed by `sparse`, which would silently change the pattern
    link = (Ribasim.NodeID(:Basin, 1, 1), Ribasim.NodeID(:Pump, 2, 1))
    builder = AllocationLPBuilder()
    Ribasim.add_allocation_lp_columns!(builder, :flow, [link])
    Ribasim.add_allocation_lp_rows!(builder, :junction_outflow, [link])
    Ribasim.add_allocation_lp_entry!(builder, (:junction_outflow, link), (:flow, link), 1.0)
    @test AllocationLP(builder).A.nzval == [1.0]
    Ribasim.add_allocation_lp_entry!(builder, (:junction_outflow, link), (:flow, link), 1.0)
    @test_throws ErrorException AllocationLP(builder)

    # An identifier can only be added once to a block, and an entry needs its row and column
    @test_throws ErrorException Ribasim.add_allocation_lp_columns!(builder, :flow, [link])
    @test_throws KeyError Ribasim.add_allocation_lp_entry!(
        AllocationLPBuilder(), (:junction_outflow, link), (:flow, link), 1.0
    )
end
