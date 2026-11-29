# Copyright (c) 2026 Uwe Fechner
# SPDX-License-Identifier: MPL-2.0

# What a request of `awetrim_client.jl` asks the optimizer for, beside the pattern box of
# `pattern_limits.jl`: the depower it starts from and how its reply converts to V3Kite's, and the
# minimum turn radius. Pure: settings in, numbers out; only the client talks to the server.

"The tape length -> `rel_depower` map in force; `nothing` until [`set_depower_conversion!`](@ref)"
const DEPOWER_CONVERSION = Ref{Union{Nothing, Function}}(nothing)

"""
    set_depower_conversion!(f)

Install `f(l_dp) -> rel_depower`, the kite model's map from a depower-tape length [m] to its
relative depower, used by [`awetrim_depower_to_v3kite`](@ref). The package does not depend on
the model, so the caller installs it: `examples/model_setup.jl` installs V3Kite's
`depower_length_to_percentage` (`calibration.jl`), divided by 100.
"""
set_depower_conversion!(f) = (DEPOWER_CONVERSION[] = f; nothing)

"""
    awetrim_depower_to_v3kite(l_dp, tos) -> Float64

Convert an AWETrim power-tape length `l_dp` [m] (`input_depower`) into V3Kite's `rel_depower`
with the conversion installed by [`set_depower_conversion!`](@ref), plus
`tos.seed.depower_offset`; an error if no conversion is installed. The offset trims the
two models to the same power: a power ratio below 1 asks for a negative offset.
"""
function awetrim_depower_to_v3kite(l_dp, tos)
    f = DEPOWER_CONVERSION[]
    isnothing(f) && error("No depower conversion installed, call set_depower_conversion! first.")
    return Float64(f(l_dp)) + tos.seed.depower_offset
end

"The ROM's depower band, `validity.input_depower` of AWETrim's
`rom_config_aerostructural.yaml`, to which the server clips its `input_depower` box [m].
Its powered end is 1.7 m since 2026-11-10: the 2025 flights stall already there."
const DEPOWER_SEED_BOUNDS = (1.7, 2.6)

"""
    depower_seed(tos, wind_speed) -> Float64

The power-tape length `l_dp` [m] a request STARTS from, `tos.seed.input_depower` plus
`tos.seed.input_depower_per_wind` per m/s of wind above `tos.seed.input_depower_wind_ref`,
clamped to [`DEPOWER_SEED_BOUNDS`](@ref) and, below that, to
`tos.seed.input_depower_seed_max` when it is set. Rounded to 1 µm, so the same seed is the
same `Float64` however the ramp's reference is written, and the optimizer caches, which key on
the exact request, keep hitting.

A seed landing exactly on `DEPOWER_SEED_BOUNDS`' hard ceiling is itself a
failure mode, not just a value: measured 2026-08-20 at 150 m / 10 m/s, the ramp
wants 2.35 m, clamps to 2.3 m, and `/step` then runs to IPOPT's iteration cap
with no room left to move — `input_depower_seed_max` caps the ramp short of
that ceiling instead.

Only a seed — `depower_mode` stays `"optimize"` and the server moves it — but the
seed is what decides whether the solve gets anywhere, because the AoA cap of 14°
is already binding at 6 m/s and the solve has to start on the feasible side of it.
Measured 2026-08-20 at 150 m: from 1.6 m, 6 m/s solved stage 1 of `/step` in
0.85 s and 21 iterations; 8 m/s hit the iteration cap with AoA at -25…88° and
took the constrained stage 2 down with it (422). Stage 1 carries no turn-radius
constraint, so this is not the `min_turn_radius` request going too far — the same
12.20 m ask solved at 6 m/s eighteen minutes earlier.

ONE-SIDED on purpose. Less wind would want less tape, but every run of the
5.0-7.0 m/s scan in `docs/wind_scan_results.yaml` converged from 1.6 m, and
seeding those lower would move answers that are already measured. The ramp only
adds where nothing has been flown.

The slope is anchored on two points, so treat it as provisional: 1.6 m is the
largest seed known to converge (7.0 m/s, that scan) and 1.85 m is what 8 m/s was
first solved with. A third measured wind should replace it rather than extend it.
"""
function depower_seed(tos, wind_speed)
    seed = round(tos.seed.input_depower +
                 tos.seed.input_depower_per_wind * max(0.0, wind_speed - tos.seed.input_depower_wind_ref);
                 digits = 6)
    lo, hi = DEPOWER_SEED_BOUNDS
    soft_hi = tos.seed.input_depower_seed_max > 0 ? min(hi, tos.seed.input_depower_seed_max) : hi
    clamped = clamp(seed, lo, soft_hi)
    # Only warn when the EFFECTIVE seed still lands on AWETrim's own hard bound:
    # a clamp by input_depower_seed_max short of it is the deliberate, calibrated
    # cap that setting exists for, not the failure mode this warns about.
    if clamped != seed && (clamped == lo || clamped == hi)
        @warn @sprintf("Depower seed of %.3f m for %.1f m/s is outside AWETrim's \
                        bounds [%.3f, %.3f] m and was clamped to %.3f m. The ramp \
                        (input_depower %.2f + %.3f per m/s above %.1f m/s of \
                        data/traj_opt.yaml) has run out of tape.",
                       seed, wind_speed, lo, hi, clamped, tos.seed.input_depower,
                       tos.seed.input_depower_per_wind, tos.seed.input_depower_wind_ref)
    end
    return clamped
end

"""
    depower_spec(tos) -> Union{DepowerSpec, Nothing}

What every `/init` sends as its `depower`: `DepowerSpec("fixed", tos.seed.depower_fixed)` when
that is set, which pins the tape length the server solves at, else `nothing`, which leaves it
optimized from [`depower_seed`](@ref). A `/step` keeps what its session was given.
"""
depower_spec(tos) = tos.seed.depower_fixed > 0 ? DepowerSpec("fixed", tos.seed.depower_fixed) : nothing

"""
    request_depower_estimate(tos, wind_speed, cap_wind) -> Float64

The tape length `l_dp` [m] the startup reply is expected to be flown at, which sizes the
turn-radius request ([`request_constraints`](@ref)). With `tos.seed.request_depower` at 0 it is
the seed, [`depower_seed`](@ref)`(tos, wind_speed)`, as before 2026-10-05; with
`tos.seed.depower_fixed` set it is that pinned length. Otherwise it is
`request_depower` plus `request_depower_per_wind` per m/s of the wind ALOFT (`cap_wind`, at
`pattern_elevation_amplitude_max_wind_height`) above `request_depower_wind_ref`, clamped to
[`DEPOWER_SEED_BOUNDS`](@ref).

The seed is a poor estimate: it is ramped on the 6 m wind for the solve to CONVERGE, and the
sites differ in shear, so Maasvlakte 8 m/s was seeded at 1.85 m and flew 1.42-1.46 m. With
the drag of the wing in the plant (`wing_drag_coeff`) the depower conversion maps a tape
length onto more depower, where the kite turns worse, and the request sized at the seed
asked for a turn radius no pattern in the box could meet (2026-10-05). Only the estimate is
moved; the seed the solve starts from is not.
"""
function request_depower_estimate(tos, wind_speed, cap_wind)
    tos.seed.depower_fixed > 0 && return tos.seed.depower_fixed
    seed = tos.seed
    seed.request_depower > 0 || return depower_seed(tos, wind_speed)
    l_dp = seed.request_depower +
           seed.request_depower_per_wind * max(0.0, cap_wind - seed.request_depower_wind_ref)
    return clamp(l_dp, DEPOWER_SEED_BOUNDS...)
end

"""
    min_turn_radius_request(fcs, tos; scale = 1.0, c1 = nothing,
                            margin = tos.gates.min_feasibility_margin) -> Union{Float64, Nothing}

`margin` in METRES — `margin/(c1*max_steering)`, the kite's own physical turning
limit scaled by the margin — sent WITH the request so the optimizer cannot answer
with a pattern that is about to be rejected. Defaults to `tos.gates.min_feasibility_margin`;
pass a smaller value to ask for less than the full gate, e.g. a graduated startup
retry. `nothing` — send no constraint — when `margin` is 0, which is also where the
gate is off.

`scale` asks for MORE than that, and a reel-out run has to: the two numbers do not
measure the same curve at the same radius, and the difference is NOT in the run's
favour. Pass `reelout_anchor_ratio(table) * tos.gates.turn_radius_headroom`.

The optimizer enforces `R = r/|kappa|` at each node's OWN radius, and `r` grows
through the lap — it starts at the anchor and reels out. The run installs the reply
as a fixed (azimuth, elevation) curve and flies it at the ANCHOR, where the same
angular curvature is physically tighter by `L/r`. Measured 2026-08-19 on a reply
anchored at 380 m: `distance_radial` spanned 380.0 -> 415.0 m, the tightest node sat
at r = 411 m with R = 12.32 m, and that curve at the 380 m anchor is 11.38 m — 0.92x.
The factor is `L/(L+dL)` with `dL` the lap's reel-out, so it BITES HARDEST AT THE
SHORT END: ~0.87 at 220 m against ~0.92 at 380 m. `reelout_anchor_ratio` measures
`1 + dL/L` off a reply and is the geometric half of `scale`.

On top of that the gate re-estimates the curvature from the reply's ~99 points
(`path_radius_profile`, a finite difference on the resampled polyline) and reads
~5 % tighter than the exact anchor value — 10.81 m against 11.38 m on the same
reply — and the run then adds `el_offset_wing` before checking, which
compresses the azimuth axis by `cos(elevation)` a little more.
`tos.gates.turn_radius_headroom` covers that half.

Both together are why an unscaled request came back at margin 0.63 against a
`min_feasibility_margin` of 0.74, converged and with its constraint satisfied
(2026-08-19, L = 220 m). The scaled request costs a slightly wider pattern, i.e. a
little power; it does not make the gate any weaker, which still scores the curve
that will actually be flown.

The conversion itself is exact: the gate's margin is a RATIO of two angular radii
at one tether length, and scaling both by that length turns it into a ratio of
physical ones, with the kite's physical minimum `1/(c1*u_s)` = 11.35 m at
`c1 = 0.2752`, `u_s = 0.32`. That much IS length-free — what is not is where the
optimizer measures the path's own radius.

`c1` defaults to the identified turn-rate table at `fcs.course.depower_setpoint`, which is
the turn authority the pattern is flown with. PASS THE ONE THE GATE WILL USE: from
phase 5 the run flies `depower_final`, where c1 is ~23 % lower (0.2133 against
0.2752), and a request made at the pattern's c1 is then ~23 % short of what the
reply will be judged against — measured 2026-08-20, a reply of 12.15 m answering a
10.37 m request and rejected at margin 0.61, which is exactly `0.74 * c1_final/c1`
of the 0.79 it would have scored in phase 4. [`c1_at`](@ref)`(feas, phase, c1)`
is that number.

The table refuses to extrapolate off its grid. A `body_damping`/`depower_setpoint`
it cannot serve therefore sends no constraint and warns, exactly as the feasibility
GATE degrades — an off-grid run loses the advice, not the run.
"""
function min_turn_radius_request(fcs, tos; scale = 1.0, c1 = nothing,
                                 margin = tos.gates.min_feasibility_margin)
    margin > 0 || return nothing
    scale >= 0 || error("min_turn_radius_request: scale must be >= 0, got $scale.")
    if !isnothing(c1) && isfinite(c1) && c1 > 0
        return scale * margin / (c1 * fcs.course.max_steering)
    end
    coeffs = try_turn_rate_coeffs(fcs; info = false,
        consequence = "asking the optimizer for NO minimum turn radius, though \
                       min_feasibility_margin = $(tos.gates.min_feasibility_margin) will \
                       still gate the reply")
    isnothing(coeffs) && return nothing
    return scale * margin / (coeffs.c1 * fcs.course.max_steering)
end

"""
    steering_limits_from(fcs, set) -> SteeringLimits

The KCU as the optimizer must respect it: the course controller's command limit
`fcs.course.max_steering` and the steering tape's rate limit `set.v_steering` [1/s] of
the run's settings. Sent with every `/init`, so the server plans no turn the KCU cannot
fly; its own box is the ROM's (0.357, 0.29 1/s on the LEI-V3).
"""
steering_limits_from(fcs, set) =
    SteeringLimits(; max = Float64(fcs.course.max_steering), rate = Float64(set.v_steering))

"""
    request_constraints(tos, fcs, inflow, cap_wind, l_opt)
        -> (; turn_radius_reel, opt_r_scale, depower_request, c1_request, opt_r_min, opt_r_on,
             opt_r_sent, opt_box)

The constraints the startup solve must respect, sized at the tether length `l_opt` that is
sent to the optimizer and at the wind `inflow.wind_speed` (the only field of `inflow` read):
the minimum turn radius `opt_r_min` (with the anchor ratio `L/r` and
the gate's headroom in `opt_r_scale`; `nothing` when off, for margin 0 or an off-grid
turn-rate cell) and the pattern box `opt_box`. `opt_r_sent` starts as `opt_r_min`, the radius
the startup solve actually CONVERGED at, which the retry ladder bisects toward.

`depower_request` is the depower the reply will be FLOWN at, which is the c1 the request must
be sized at, see [`min_turn_radius_request`](@ref). That is the optimizer's
own and so unknown before the solve; [`request_depower_estimate`](@ref) estimates it from the
wind aloft (or takes the seed). The setpoint is NOT an estimate: it is the depower the loop is
tuned at, typically far more powered, and a request sized there comes back a third too tight
and is then gated out for a curvature the kite never had.
"""
function request_constraints(tos, fcs, inflow, cap_wind, l_opt)
    turn_radius_reel = turn_radius_lap_reelout(tos, inflow.wind_speed)
    opt_r_scale = (1 + turn_radius_reel / l_opt) * tos.gates.turn_radius_headroom
    depower_request = awetrim_depower_to_v3kite(request_depower_estimate(tos, inflow.wind_speed,
                                                                         cap_wind), tos)
    c1_request = try
        turn_rate_coeffs(fcs.run.body_damping, depower_request).c1
    catch exc
        exc isa ArgumentError || rethrow()
        nothing       # off the grid: the request falls back to the setpoint and warns
    end
    opt_r_min = min_turn_radius_request(fcs, tos; scale = opt_r_scale, c1 = c1_request)
    opt_r_on = !isnothing(opt_r_min)   # off for margin 0, or an off-grid turn-rate cell
    opt_r_sent = opt_r_min
    opt_box = pattern_limits_from(tos;
                                  elevation_min = elevation_min_request(fcs, tos, l_opt),
                                  wind_speed = cap_wind)
    isnothing(opt_r_min) && isnothing(opt_box) ||
        @info @sprintf("Constraints sent with the request: min_turn_radius %s, \
                        pattern box %s.",
                       isnothing(opt_r_min) ? "unset" :
                           @sprintf("%.2f m (min_feasibility_margin %.2f x the kite's \
                                    own at depower %.3f%s, x %.3f for %.0f m of assumed \
                                    reel-out per lap and %.2f of headroom)",
                                    opt_r_min, tos.gates.min_feasibility_margin,
                                    depower_request,
                                    tos.seed.request_depower > 0 ?
                                        @sprintf(" — estimated at %.1f m/s aloft, not the \
                                                 setpoint's, because the reply is flown \
                                                 at its own", cap_wind) :
                                        " — the seed's, not the setpoint's, because the \
                                         reply is flown at its own",
                                    opt_r_scale, turn_radius_reel,
                                    tos.gates.turn_radius_headroom),
                       isnothing(opt_box) ? "unset" : string(opt_box))
    return (; turn_radius_reel, opt_r_scale, depower_request, c1_request, opt_r_min, opt_r_on,
            opt_r_sent, opt_box)
end
