# SPDX-FileCopyrightText: 2026 Uwe Fechner
# SPDX-License-Identifier: MPL-2.0

"""
Tests of how `bin/install_awetrim` creates AWETrim's venv, run with a `PATH` of stubs only:
`git` and `python3` (and `uv`, where present) record their calls to `calls.txt` instead of
acting, and `python3 -m venv` and `uv venv` fail, so a run ends where the venv is created.
"""

using Test

const INSTALL_AWETRIM = joinpath(dirname(@__DIR__), "bin", "install_awetrim")

"""
    write_stub(dir, name, body)

Write an executable bash script `name` with the given body into `dir`.
"""
function write_stub(dir, name, body)
    path = joinpath(dir, name)
    write(path, "#!/bin/bash\n" * body * "\n")
    chmod(path, 0o755)
end

"""
    run_install(root; ensurepip, uv) -> (exitcode, calls, stderr)

Run `bin/install_awetrim` from `root/rkc` against stubs, with or without `ensurepip` in the
stub `python3` and with or without a stub `uv`. Returns the lines the stubs recorded.
"""
function run_install(root; ensurepip, uv)
    stubs = mkpath(joinpath(root, "stubs"))
    calls = joinpath(root, "calls.txt")
    record = "echo \"\$(basename \$0) \$*\" >> '$calls'"
    no_ensurepip = ensurepip ? "" : "[[ \"\$*\" == *ensurepip* ]] && exit 1"
    write_stub(stubs, "python3", "$no_ensurepip\n[[ \$1 == -c ]] && exit 0\n$record\nexit 1")
    write_stub(stubs, "git", "$record\n[[ \$1 == clone ]] && mkdir -p \"\${@: -1}\"\nexit 0")
    uv && write_stub(stubs, "uv", "$record\nexit 1")
    for tool in ("basename", "rm", "mkdir")
        symlink(Sys.which(tool), joinpath(stubs, tool))
    end
    workdir = mkpath(joinpath(root, "rkc"))
    stderr_file = joinpath(root, "stderr.txt")
    cmd = setenv(`$(Sys.which("bash")) $INSTALL_AWETRIM`, "PATH" => stubs; dir = workdir)
    process = run(pipeline(ignorestatus(cmd); stdout = devnull, stderr = stderr_file))
    recorded = isfile(calls) ? readlines(calls) : String[]
    return process.exitcode, recorded, read(stderr_file, String)
end

@testset "install_awetrim creates the venv" begin
    @testset "stops before cloning without ensurepip and uv" begin
        mktempdir() do root
            exitcode, calls, stderr = run_install(root; ensurepip = false, uv = false)
            @test exitcode == 1
            @test occursin("python3-venv", stderr)
            @test isempty(calls)
            @test !ispath(joinpath(root, "AWETrim"))
        end
    end
    @testset "uses uv venv --seed on python3 without ensurepip" begin
        mktempdir() do root
            _, calls, _ = run_install(root; ensurepip = false, uv = true)
            python3 = joinpath(root, "stubs", "python3")
            @test any(startswith("git clone"), calls)
            @test last(calls) == "uv venv --seed --python $python3 venv"
        end
    end
    @testset "rebuilds a venv without pip" begin
        mktempdir() do root
            venv_bin = mkpath(joinpath(root, "AWETrim", "venv", "bin"))
            mkpath(joinpath(root, "AWETrim", ".git"))
            write_stub(venv_bin, "python", "exit 0")
            _, calls, _ = run_install(root; ensurepip = true, uv = true)
            @test last(calls) == "python3 -m venv venv"
            @test !ispath(joinpath(venv_bin, "python"))
        end
    end
end
