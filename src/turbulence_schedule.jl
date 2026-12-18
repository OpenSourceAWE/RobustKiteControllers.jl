# Copyright (c) 2026 Uwe Fechner
# SPDX-License-Identifier: MPL-2.0

"""
    turbulence_schedule(fcs::FC_Settings, turbulence; v_wind = nothing) -> Union{NamedTuple, Nothing}

The phase-4 force limiter at the turbulence level `turbulence` in [0, 1]:
`(; depower_f4_max, depower_f4_gain_down, depower_f4_target, depower_f4_preload)` from the
rows of `fcs.reelout`'s `depower_f4_turbulence` and its `depower_f4_*_turbulence` columns.
The maximum, the target and the preload are linear between rows, the release rate
log-linear, and the first or last row is held outside them. An empty target or preload
column keeps the fixed `depower_f4_target` or `depower_f4_preload`. The preload is then
scaled by [`preload_wind_scale`](@ref) at `v_wind` [m/s]; `nothing` skips the factor.
`nothing` for an empty schedule: the fixed values are flown.

The level is the simulation's, known before the run; a real controller would have to
estimate it. Errors for columns of unequal length, levels that do not ascend, or a
release rate that is not positive.
"""
function turbulence_schedule(fcs::FC_Settings, turbulence; v_wind = nothing)
    r = fcs.reelout
    levels = r.depower_f4_turbulence
    targets = isempty(r.depower_f4_target_turbulence) ? fill(r.depower_f4_target, length(levels)) :
              r.depower_f4_target_turbulence
    preloads = isempty(r.depower_f4_preload_turbulence) ? fill(r.depower_f4_preload, length(levels)) :
               r.depower_f4_preload_turbulence
    columns = (; depower_f4_max = r.depower_f4_max_turbulence,
               depower_f4_gain_down = r.depower_f4_gain_down_turbulence,
               depower_f4_target = targets, depower_f4_preload = preloads)
    all(c -> length(c) == length(levels), columns) ||
        error("depower_f4_turbulence: every column needs one value per level, $(length(levels)) of them.")
    all(>(0), diff(levels)) || error("depower_f4_turbulence must ascend, got $levels.")
    all(>(0), columns.depower_f4_gain_down) ||
        error("depower_f4_gain_down_turbulence must be positive, got $(columns.depower_f4_gain_down).")
    isempty(levels) && return nothing
    scale = isnothing(v_wind) ? 1.0 : preload_wind_scale(fcs, v_wind)
    scaled(row) = merge(row, (; depower_f4_preload = scale * row.depower_f4_preload))
    turbulence <= levels[1] && return scaled(map(first, columns))
    turbulence >= levels[end] && return scaled(map(last, columns))
    i = searchsortedlast(levels, turbulence)
    frac = (turbulence - levels[i]) / (levels[i + 1] - levels[i])
    lin(c) = c[i] + frac * (c[i + 1] - c[i])
    g = columns.depower_f4_gain_down
    return (; depower_f4_max = lin(columns.depower_f4_max),
            depower_f4_gain_down = exp(log(g[i]) + frac * (log(g[i + 1]) - log(g[i]))),
            depower_f4_target = lin(columns.depower_f4_target),
            depower_f4_preload = scale * lin(columns.depower_f4_preload))
end

"""
    preload_wind_scale(fcs::FC_Settings, v_wind) -> Float64

The factor on the limiter's preload at the wind speed `v_wind` [m/s], from the rows of
`fcs.reelout`'s `depower_f4_preload_wind` and `depower_f4_preload_wind_scale`: linear between
them, the first or last row held outside, 1 for an empty table. Errors for columns of
unequal length, wind speeds that do not ascend, or a negative factor.
"""
function preload_wind_scale(fcs::FC_Settings, v_wind)
    r = fcs.reelout
    winds, scales = r.depower_f4_preload_wind, r.depower_f4_preload_wind_scale
    length(winds) == length(scales) ||
        error("depower_f4_preload_wind_scale needs one value per wind speed, $(length(winds)) of them.")
    all(>(0), diff(winds)) || error("depower_f4_preload_wind must ascend, got $winds.")
    all(>=(0), scales) || error("depower_f4_preload_wind_scale must not be negative, got $scales.")
    isempty(winds) && return 1.0
    v_wind <= winds[1] && return scales[1]
    v_wind >= winds[end] && return scales[end]
    i = searchsortedlast(winds, v_wind)
    return scales[i] + (v_wind - winds[i]) / (winds[i + 1] - winds[i]) * (scales[i + 1] - scales[i])
end

"""
    apply_turbulence_schedule!(fcs, turbulence; v_wind = nothing, keep = ()) -> Union{NamedTuple, Nothing}

Overwrite `fcs.reelout.depower_f4_max`, `depower_f4_gain_down`, `depower_f4_target` and
`depower_f4_preload` with
[`turbulence_schedule`](@ref) at `turbulence` and `v_wind`. A name in `keep` (e.g. the keys of a run's
overrides) is left alone. Call it once, before the run. Returns what the schedule gave,
or `nothing` when it is empty.
"""
function apply_turbulence_schedule!(fcs::FC_Settings, turbulence; v_wind = nothing, keep = ())
    values = turbulence_schedule(fcs, turbulence; v_wind)
    isnothing(values) && return nothing
    keep = Symbol.(collect(keep))
    :depower_f4_max in keep || (fcs.reelout.depower_f4_max = values.depower_f4_max)
    :depower_f4_gain_down in keep || (fcs.reelout.depower_f4_gain_down = values.depower_f4_gain_down)
    :depower_f4_target in keep || (fcs.reelout.depower_f4_target = values.depower_f4_target)
    :depower_f4_preload in keep || (fcs.reelout.depower_f4_preload = values.depower_f4_preload)
    @info @sprintf("Turbulence schedule at %.3f: depower_f4_max = %.3f, depower_f4_gain_down = %.2e, depower_f4_target = %.0f N, depower_f4_preload = %.3f%s.",
                   turbulence, fcs.reelout.depower_f4_max, fcs.reelout.depower_f4_gain_down,
                   fcs.reelout.depower_f4_target, fcs.reelout.depower_f4_preload,
                   isempty(keep) ? "" : ", overrides kept: " * join(keep, ", "))
    return values
end
