@testitem "Allocation LP pattern equals the JuMP problem" begin
    import JuMP
    import BasicModelInterface as BMI
    using Logging: with_logger, NullLogger
    using SparseArrays: findnz, nonzeros, rowvals, nzrange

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

    failure_reasons = String[]
    n_subnetworks = Ref(0)
    used_column_blocks = Set{Symbol}()
    used_row_blocks = Set{Symbol}()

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
        p_independent = model.integrator.p.p_independent

        for allocation_model in p_independent.allocation.allocation_models
            n_subnetworks[] += 1
            label = "$model_name subnetwork $(allocation_model.subnetwork_id)"
            # Compare the problem without what the objectives added to it
            Ribasim.release_objectives!(allocation_model)
            (; problem) = allocation_model
            lp = Ribasim.AllocationLP(allocation_model, p_independent)
            data = JuMP.lp_matrix_data(problem)

            # Every row and column of the LP is one of the JuMP problem, and the other way around
            column_of_variable = Dict(v => i for (i, v) in enumerate(data.variables))
            row_of_constraint = Dict(c => i for (i, c) in enumerate(data.affine_constraints))
            column_map = Dict{Int, Int}()
            row_map = Dict{Int, Int}()
            for block in keys(Ribasim.ALLOCATION_LP_COLUMNS), key in lp.column_keys[block]
                variable = jump_variable(problem, block, key)
                column_map[Ribasim.allocation_lp_column(lp, block, key)] = column_of_variable[variable]
                push!(used_column_blocks, block)
            end
            for block in keys(Ribasim.ALLOCATION_LP_ROWS), key in lp.row_keys[block]
                constraint = access(problem[block], block, key)
                row_map[Ribasim.allocation_lp_row(lp, block, key)] = row_of_constraint[constraint]
                push!(used_row_blocks, block)
            end
            if length(unique(values(column_map))) != length(data.variables) ||
                    length(unique(values(row_map))) != length(data.affine_constraints)
                push!(failure_reasons, "$label: the rows or columns differ in number")
                continue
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

    @test isempty(failure_reasons)
    foreach(println, failure_reasons)
    @test n_subnetworks[] > 30
    # The test models exercise all columns
    @test used_column_blocks == Set(keys(Ribasim.ALLOCATION_LP_COLUMNS))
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
