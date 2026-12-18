# Copyright (c) 2026 Uwe Fechner
# SPDX-License-Identifier: MPL-2.0

"""
    turbulence_schedule(fcs::FC_Settings, turbulence) -> Union{NamedTuple, Nothing}

The phase-4 force limiter at the turbulence level `turbulence` in [0, 1]:
`(; depower_f4_max, depower_f4_gain_down)` from the rows of `fcs.reelout`'s
`depower_f4_turbulence`, `depower_f4_max_turbulence` and `depower_f4_gain_down_turbulence`.
The maximum is linear between rows, the release rate log-linear, and the first or last row
is held outside them. `nothing` for an empty schedule: the fixed `depower_f4_max` and
`depower_f4_gain_down` are flown.

The level is the simulation's, known before the run; a real controller would have to
estimate it. Errors for columns of unequal length, levels that do not ascend, or a
release rate that is not positive.
"""
function turbulence_schedule(fcs::FC_Settings, turbulence)
    r = fcs.reelout
    levels = r.depower_f4_turbulence
    columns = (; depower_f4_max = r.depower_f4_max_turbulence,
               depower_f4_gain_down = r.depower_f4_gain_down_turbulence)
    all(c -> length(c) == length(levels), columns) ||
        error("depower_f4_turbulence: every column needs one value per level, $(length(levels)) of them.")
    all(>(0), diff(levels)) || error("depower_f4_turbulence must ascend, got $levels.")
    all(>(0), columns.depower_f4_gain_down) ||
        error("depower_f4_gain_down_turbulence must be positive, got $(columns.depower_f4_gain_down).")
    isempty(levels) && return nothing
    turbulence <= levels[1] && return map(first, columns)
    turbulence >= levels[end] && return map(last, columns)
    i = searchsortedlast(levels, turbulence)
    frac = (turbulence - levels[i]) / (levels[i + 1] - levels[i])
    g = columns.depower_f4_gain_down
    return (; depower_f4_max = columns.depower_f4_max[i] +
                               frac * (columns.depower_f4_max[i + 1] - columns.depower_f4_max[i]),
            depower_f4_gain_down = exp(log(g[i]) + frac * (log(g[i + 1]) - log(g[i]))))
end

"""
    apply_turbulence_schedule!(fcs, turbulence; keep = ()) -> Union{NamedTuple, Nothing}

Overwrite `fcs.reelout.depower_f4_max` and `depower_f4_gain_down` with
[`turbulence_schedule`](@ref) at `turbulence`. A name in `keep` (e.g. the keys of a run's
overrides) is left alone. Call it once, before the run. Returns what the schedule gave,
or `nothing` when it is empty.
"""
function apply_turbulence_schedule!(fcs::FC_Settings, turbulence; keep = ())
    values = turbulence_schedule(fcs, turbulence)
    isnothing(values) && return nothing
    keep = Symbol.(collect(keep))
    :depower_f4_max in keep || (fcs.reelout.depower_f4_max = values.depower_f4_max)
    :depower_f4_gain_down in keep || (fcs.reelout.depower_f4_gain_down = values.depower_f4_gain_down)
    @info @sprintf("Turbulence schedule at %.3f: depower_f4_max = %.3f, depower_f4_gain_down = %.2e%s.",
                   turbulence, fcs.reelout.depower_f4_max, fcs.reelout.depower_f4_gain_down,
                   isempty(keep) ? "" : ", overrides kept: " * join(keep, ", "))
    return values
end
