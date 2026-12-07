using TOML
using LibGit2
using JuliaC
import Pkg

function (@main)(_)::Cint
    project_dir = "core"
    license_file = "LICENSE"
    output_dir = "build/ribasim"
    git_repo = "."

    rm(output_dir; force = true, recursive = true)

    # JuliaC instantiates a copy of the project directory. `core` is a workspace member
    # without its own Manifest.toml, so without this the copy resolves the latest
    # compatible versions instead of the ones in our workspace Manifest.toml.
    app_project = mktempdir()
    cp(project_dir, app_project; force = true)
    cp("Manifest.toml", joinpath(app_project, "Manifest.toml"))

    ld_flags = String[]
    # Workaround for `lib/julia/libgcc.a: error adding symbols: File format not recognized`
    # Use Julia's bundled lld, to avoid old host ld not being able to read the compressed file
    # See https://github.com/JuliaLang/julia/pull/61652
    if Sys.islinux()
        bundled_lld = normpath(Sys.BINDIR, "..", "libexec", "julia", "lld")
        isfile(bundled_lld) || error("Julia's bundled lld linker was not found at $bundled_lld")
        lld_dir = mktempdir()
        symlink(bundled_lld, normpath(lld_dir, "ld"))
        ld_flags = ["-B$lld_dir"]
    end

    image_recipe = ImageRecipe(;
        output_type = "--output-lib",
        file = "build/libribasim.jl",
        project = app_project,
        add_ccallables = true,
        c_sources = ["build/set_julia_threads.c"],
        verbose = true,
    )
    link_recipe = LinkRecipe(;
        image_recipe,
        outname = "build/ribasim/libribasim",
        rpath = "@bundle",
        ld_flags,
    )
    bundle_recipe = BundleRecipe(; link_recipe, output_dir)

    withenv("RIBASIM_PRECOMPILE_WORKLOAD" => abspath("generated_testmodels")) do
        compile_products(image_recipe)
    end
    check_versions("Manifest.toml", joinpath(image_recipe.instantiated_project, "Manifest.toml"))
    link_products(link_recipe)
    bundle_products(bundle_recipe)

    # On Windows, remove the import library from the bundle root
    if Sys.iswindows()
        import_lib_path = joinpath(output_dir, "libribasim.dll.a")
        rm(import_lib_path)
    end

    add_metadata(project_dir, license_file, output_dir, git_repo, readme_start)

    # On Windows, it is recommended to increase the size of the stack from the default 1 MB to 8MB
    # https://github.com/JuliaLang/PackageCompiler.jl/blob/v2.2.2/docs/src/devdocs/binaries_part_2.md#windows-considerations
    # Ran into this in https://github.com/Deltares/Ribasim/issues/2545
    env = copy(ENV)
    if Sys.iswindows()
        env["RUSTFLAGS"] = "-C link-args=/STACK:8388608"
    end

    run(Cmd(`cargo build --release`; dir = "build/cli", env))
    ribasim = Sys.iswindows() ? "ribasim.exe" : "ribasim"
    mkpath("build/ribasim/bin")
    cp("build/cli/target/release/$ribasim", "build/ribasim/bin/$ribasim"; force = true)

    return 0
end

readme_start = """
# Ribasim

Ribasim is a water resources model to simulate the physical behavior of a managed open water system
based on a set of control rules and a prioritized water allocation strategy.

Usage: `ribasim path/to/model/ribasim.toml`
Documentation: https://ribasim.org/
"""

"Error if a package was built with another version than the one in our Manifest.toml"
function check_versions(expected_manifest::String, built_manifest::String)::Nothing
    expected = TOML.parsefile(expected_manifest)["deps"]
    built = TOML.parsefile(built_manifest)["deps"]
    mismatches = String[]
    for (name, entries) in built
        version = get(only(entries), "version", nothing)
        expected_version = haskey(expected, name) ?
            get(only(expected[name]), "version", nothing) : "none"
        version == expected_version ||
            push!(mismatches, "$name built $version, expected $expected_version")
    end
    isempty(mismatches) || error("Built package versions differ:\n" * join(mismatches, "\n"))
    return nothing
end

"Use the git tag for `ribasim --version`,
so dev builds can be identified by <tag>-g<short-commit>"
function set_version(filename::String, tag::String)::Nothing
    data = TOML.parsefile(filename)
    data["package"]["version"] = tag
    open(filename, "w") do io
        TOML.print(io, data)
    end
    return nothing
end

"""
Add the following metadata files to the newly created build:

- Build.toml
- Project.toml
- Manifest.toml
- README.md
- LICENSE
"""
function add_metadata(project_dir, license_file, output_dir, git_repo, readme)
    # save some environment variables in a Build.toml file for debugging purposes
    vars = ["BUILD_NUMBER", "BUILD_VCS_NUMBER"]
    dict = Dict(var => ENV[var] for var in vars if haskey(ENV, var))
    open(normpath(output_dir, "share/julia/Build.toml"), "w") do io
        TOML.print(io, dict)
    end

    # Copy the Project.toml and Manifest.toml so we can see all dependencies and versions
    cp(
        normpath(project_dir, "Project.toml"),
        normpath(output_dir, "share/julia/Project.toml");
        force = true,
    )
    # the Manifest.toml always gives the exact version of Ribasim that was built
    cp(
        normpath(git_repo, "Manifest.toml"),
        normpath(output_dir, "share/julia/Manifest.toml");
        force = true,
    )

    repo = GitRepo(git_repo)
    branch = LibGit2.head(repo)
    commit = LibGit2.peel(LibGit2.GitCommit, branch)
    short_name = LibGit2.shortname(branch)
    short_commit = string(LibGit2.GitShortHash(LibGit2.GitHash(commit), 10))

    # get the release from the current tag, like `git describe --tags`
    # if it is a commit after a tag, it will be <tag>-g<short-commit>
    options = LibGit2.DescribeOptions(; describe_strategy = LibGit2.Consts.DESCRIBE_TAGS)
    result = LibGit2.GitDescribeResult(repo; options)
    suffix = "-dirty"
    foptions =
        LibGit2.DescribeFormatOptions(; dirty_suffix = Base.unsafe_convert(Cstring, suffix))
    GC.@preserve suffix tag = LibGit2.format(result; options = foptions)[2:end]  # skip v prefix

    # put the LICENSE in the top level directory
    cp(license_file, normpath(output_dir, "LICENSE"); force = true)

    open(normpath(output_dir, "README.md"), "w") do io
        println(io, readme)

        url = "https://github.com/Deltares/Ribasim/tree"
        version_info = """

        ## Version

        This build uses the Ribasim version mentioned below.

        ```toml
        version = "$tag"
        commit = "$url/$short_commit"
        branch = "$url/$short_name"
        ```"""
        println(io, version_info)
    end

    # Override the Cargo.toml file with the git version
    return set_version("build/cli/Cargo.toml", tag)
end
