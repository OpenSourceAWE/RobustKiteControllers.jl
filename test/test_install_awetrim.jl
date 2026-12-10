# SPDX-FileCopyrightText: 2026 Uwe Fechner
# SPDX-License-Identifier: MPL-2.0

"""
Tests of `bin/install_awetrim`'s prerequisite check, run against a stub `python3` that lacks
`ensurepip` and a stub `git` that records its calls instead of cloning.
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

@testset "install_awetrim stops before cloning on a Python without ensurepip" begin
    mktempdir() do root
        stubs = mkpath(joinpath(root, "stubs"))
        git_calls = joinpath(root, "git_calls.txt")
        write_stub(stubs, "python3", """[[ "\$*" == *ensurepip* ]] && exit 1; exit 0""")
        write_stub(stubs, "git", "echo \"\$*\" >> '$git_calls'")
        workdir = mkpath(joinpath(root, "rkc"))
        stderr_file = joinpath(root, "stderr.txt")
        path = stubs * ":" * ENV["PATH"]
        cmd = setenv(`bash $INSTALL_AWETRIM`, "PATH" => path; dir = workdir)
        process = run(pipeline(ignorestatus(cmd); stdout = devnull, stderr = stderr_file))
        @test process.exitcode == 1
        @test occursin("python3-venv", read(stderr_file, String))
        @test !isfile(git_calls)
        @test !ispath(joinpath(root, "AWETrim"))
    end
end
