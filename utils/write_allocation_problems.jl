import Ribasim
import BasicModelInterface as BMI

include("utils.jl")

"""
For all test models that use allocation, write for each subnetwork the problem to file.

A selection can be made by passing the name(s) of the individual testmodel(s) as (an) argument(s).
"""
function (@main)(ARGS)::Cint
    toml_paths = get_testmodels()
    if length(ARGS) > 0
        toml_paths = filter(x -> basename(dirname(x)) in ARGS, toml_paths)
    end

    results_path = normpath(@__DIR__, "../core/test/data/allocation_problems")
    if ispath(results_path)
        rm(results_path; recursive = true)
    end

    mkdir(results_path)

    for toml_path in toml_paths
        model_name = basename(dirname(toml_path))

        # The precompile workload models combine other test models
        if !startswith(model_name, "invalid_") && !startswith(model_name, "precompile_workload")
            config = Ribasim.Config(toml_path)

            if config.experimental.allocation
                try
                    model = Ribasim.Model(config)
                    (; allocation_models) = model.integrator.p.p_independent.allocation

                    if !isempty(allocation_models)
                        model_dir = normpath(results_path, model_name)
                        mkdir(model_dir)
                        BMI.update_until(model, 86400.0)
                    end

                    isempty(allocation_models) && continue
                    (; lps) = model.integrator.p.p_independent.allocation.lps[]
                    for (lp, allocation_model) in zip(lps, allocation_models)
                        # Like in the test that compares with these files: the LP without the
                        # hand-over between stages, whose fixed columns depend on the duals
                        Ribasim.release_allocation_lp_stages!(lp)
                        Ribasim.write_allocation_lp(
                            lp,
                            normpath(
                                model_dir,
                                "allocation_problem_$(allocation_model.subnetwork_id).lp",
                            ),
                        )
                    end
                    println("Wrote allocation problem(s) for $model_name")
                catch e
                    @error "Failed to process model $model_name" exception = e
                end
            end
        end
    end
    return 0
end
