# Copyright (c) 2026 Uwe Fechner
# SPDX-License-Identifier: MPL-2.0

"""
Unit tests for the step-wise decisions of the reel-out loop (`src/loop_decisions.jl`).
"""

using Test
using RobustKiteControllers
import RobustKiteControllers: loop_gain_scale, feedforward_step, blended_depower, stop_depower,
    final_force_extra, pattern_force_extra, lift_should_start, lap_index_step, reelout_release, reelout_command,
    soft_stop_speed, park_should_start, soft_stop_time

@testset verbose = true "loop_decisions" begin
    fcs = FC_Settings(; depower_final = 0.35, depower_final_max = 0.42, depower_final_f_gain = 1e-5,
           depower_final_f_gain_stop = 4e-5, depower_final_f_target = 6000.0,
           el_offset_lead = 4.0, reelout_l_max = 380.0, reelout_delay = 2.0,
           reelout_f_trigger = 3000.0, reelout_softstart = 4.0)

    @testset "loop_gain_scale" begin
        c1(dp) = 0.3 - 0.5 * dp                          # falls with the depower
        @test loop_gain_scale(NaN, 0.3, Inf, c1) == 1.0  # setpoint's c1 unknown
        @test loop_gain_scale(0.2, 0.2, Inf, c1) ≈ 0.2 / c1(0.2)
        # Rounded to three digits for the memo, and capped where the table ends.
        @test loop_gain_scale(0.2, 0.2004, Inf, c1) == loop_gain_scale(0.2, 0.2, Inf, c1)
        @test loop_gain_scale(0.2, 0.9, 0.3, c1) ≈ 0.2 / c1(0.3)
        @test loop_gain_scale(0.2, 0.7, Inf, c1) == 1.0  # c1 <= 0 there
        @test loop_gain_scale(0.2, 0.2, Inf, dp -> NaN) == 1.0
    end

    @testset "feedforward_off_before_phase_4_or_without_gain" begin
        f = FC_Settings(; ff_gain = 0.7, v_app_min = 10.0, ff_lead_time = 0.35, ff_smooth = 6.0,
             ff_d_fade = 6.0, ff_err_fade = 60.0, ff_tau = 0.2)
        r = feedforward_step(f, 0.011, nothing, 3, 0.0, 25.0, 200.0, 30.0, 0.0, 0.25, 1.0, 0.1, 0.2)
        @test r == (0.0, 0.0, 0.1, 0.2)                  # phase 3: nothing, filters untouched
        f0 = FC_Settings(f; ff_gain = 0.0)
        @test feedforward_step(f0, 0.011, nothing, 5, 0.0, 25.0, 200.0, 30.0, 0.0, 0.25, 1.0, 0.1, 0.2) ==
              (0.0, 0.0, 0.1, 0.2)
        # Unknown turn-rate coefficient, or a kite that does not move: also nothing.
        @test feedforward_step(f, 0.011, nothing, 5, 0.0, 25.0, 200.0, 30.0, 0.0, NaN, 1.0, 0.1, 0.2)[1:2] == (0.0, 0.0)
        @test feedforward_step(f, 0.011, nothing, 5, 0.0, 25.0, 200.0, 0.0, 0.0, 0.25, 1.0, 0.1, 0.2)[1:2] == (0.0, 0.0)
    end

    @testset "feedforward_gravity_term" begin
        # A horizontal circle segment flown towards +azimuth: the gravity term turns the kite
        # down, so the feed-forward steers against it by c3·sin(χ)·cos(β)/(c1·v_a).
        r = 5.0
        th = range(0, 2π; length = 181)[1:end-1]
        fec = FigureEightController(FigureEightSettings(; dt = 0.02, attractor_distance = 4.0))
        set_path!(fec, 20.0 .+ r .* cos.(th), 25.0 .+ r .* sin.(th))
        fec.last_idx = argmax(fec.el_path)
        f = FC_Settings(; ff_gain = 0.7, v_app_min = 10.0, ff_lead_time = 0.35, ff_smooth = 6.0,
             ff_d_fade = 6.0, ff_err_fade = 60.0, ff_tau = 0.0)
        args = (0.011, fec, 4, 0.0, 25.0, 200.0, 30.0, 0.0, 0.25, 1.0, 0.0, 0.0)
        u0 = feedforward_step(f, args...)[1]
        fg = FC_Settings(f; ff_gravity_rate = 0.3)
        shape = path_gravity_shape(fec, 0.35 * rad2deg(30.0 / 200.0))
        @test abs(shape) > 0.5                            # near the top, read 3° of arc ahead
        @test feedforward_step(fg, args...)[1] ≈ u0 - 0.3 * shape / (0.25 * 25.0)
    end

    @testset "depower_ramps" begin
        @test blended_depower(0.3, nothing, 0.0, 5.0, 2.0, 0.27) == (1.0, 0.27)
        @test blended_depower(0.3, 0.2, 10.0, 11.0, 2.0, 0.27) == (0.5, 0.25)
        @test blended_depower(0.3, 0.2, 10.0, 99.0, 2.0, 0.27) == (1.0, 0.2)
        @test stop_depower(fcs, 0.3, 10.0, 4.0, 10.0) == 0.3
        @test stop_depower(fcs, 0.3, 10.0, 4.0, 12.0) ≈ 0.325
        @test stop_depower(fcs, 0.3, 10.0, 4.0, 20.0) ≈ 0.35
        # Never below the depower the stop latched at, even if depower_final is lower.
        @test stop_depower(fcs, 0.4, 10.0, 4.0, 20.0) == 0.4
    end

    @testset "final_force_limiter" begin
        # Below the target force it winds down to zero, above it winds up, both within the limits.
        @test final_force_extra(fcs, 0.0, 1000.0, 20.0, 0.0, false, 0.011) == 0.0
        up = final_force_extra(fcs, 0.0, 8000.0, 20.0, 0.0, false, 0.011)
        @test 0 < up < fcs.reelout.depower_final_max - fcs.reelout.depower_final
        # The force the stopped drum will see is higher than the one now, by the wind ratio squared.
        @test final_force_extra(fcs, 0.0, 6000.0, 20.0, 5.0, false, 0.011) > 0.0
        @test final_force_extra(fcs, 0.0, 6000.0, 20.0, -5.0, false, 0.011) == 0.0   # reel-in ignored
        # Faster while the stop ramps, and capped.
        @test final_force_extra(fcs, 0.0, 8000.0, 20.0, 0.0, true, 0.011) > up
        @test final_force_extra(fcs, 0.07, 1e6, 20.0, 0.0, true, 1.0) ≈ 0.07
        @test final_force_extra(fcs, 0.0, 8000.0, 0.0, 0.0, false, 0.011) ≈ up   # no wind: no scaling
    end

    @testset "pattern_force_limiter" begin
        f4 = FC_Settings(; depower_f4_target = 7000.0, depower_f4_gain_up = 1e-4,
                         depower_f4_gain_down = 1e-5, depower_f4_max = 0.06)
        # Winds up fast above the target and down slowly below it, within 0..depower_f4_max.
        @test pattern_force_extra(f4, 0.0, 8000.0, 0.01) ≈ 1e-4 * 1000.0 * 0.01
        @test pattern_force_extra(f4, 0.03, 6000.0, 0.01) ≈ 0.03 - 1e-5 * 1000.0 * 0.01
        @test pattern_force_extra(f4, 0.0, 6000.0, 0.01) == 0.0
        @test pattern_force_extra(f4, 0.059, 1e6, 1.0) == 0.06
        @test pattern_force_extra(FC_Settings(f4; depower_f4_max = 0.0), 0.0, 1e6, 1.0) == 0.0
    end

    @testset "turbulence_schedule" begin
        f4 = FC_Settings(; depower_f4_max = 0.06, depower_f4_gain_down = 2e-7)
        # Empty: off, the fixed values stay.
        @test isnothing(turbulence_schedule(f4, 0.5))
        @test isnothing(apply_turbulence_schedule!(f4, 0.5)) && f4.reelout.depower_f4_max == 0.06
        sched = FC_Settings(f4; depower_f4_turbulence = [0.272, 0.5, 1.0],
                            depower_f4_max_turbulence = [0.0, 0.06, 0.06],
                            depower_f4_gain_down_turbulence = [1e-5, 1e-5, 2e-7])
        # Held outside the rows, linear in the maximum and log-linear in the release rate between them.
        @test turbulence_schedule(sched, 0.0) == (depower_f4_max = 0.0, depower_f4_gain_down = 1e-5,
                                                  depower_f4_target = 7000.0, depower_f4_preload = 0.0)
        @test turbulence_schedule(sched, 1.2) == (depower_f4_max = 0.06, depower_f4_gain_down = 2e-7,
                                                  depower_f4_target = 7000.0, depower_f4_preload = 0.0)
        mid = turbulence_schedule(sched, 0.386)
        @test mid.depower_f4_max ≈ 0.03 && mid.depower_f4_gain_down ≈ 1e-5
        @test turbulence_schedule(sched, 0.75).depower_f4_gain_down ≈ sqrt(1e-5 * 2e-7)
        # Applied to the settings, an override kept.
        @test (@test_logs (:info, r"Turbulence schedule") apply_turbulence_schedule!(sched, 1.0)) ==
              (depower_f4_max = 0.06, depower_f4_gain_down = 2e-7, depower_f4_target = 7000.0,
               depower_f4_preload = 0.0)
        @test sched.reelout.depower_f4_gain_down == 2e-7
        sched.reelout.depower_f4_max = 0.02
        @test_logs (:info, r"overrides kept") apply_turbulence_schedule!(sched, 0.5; keep = (:depower_f4_max,))
        @test sched.reelout.depower_f4_max == 0.02 && sched.reelout.depower_f4_gain_down ≈ 1e-5
        # A target column, linear between rows.
        tgt = FC_Settings(sched; depower_f4_target_turbulence = [7000.0, 7000.0, 6500.0])
        @test turbulence_schedule(tgt, 0.75).depower_f4_target ≈ 6750.0
        apply_turbulence_schedule!(tgt, 1.0)
        @test tgt.reelout.depower_f4_target == 6500.0
        pre = FC_Settings(sched; depower_f4_preload_turbulence = [0.0, 0.0, 0.03])
        @test turbulence_schedule(pre, 0.75).depower_f4_preload ≈ 0.015
        apply_turbulence_schedule!(pre, 1.0)
        @test pre.reelout.depower_f4_preload == 0.03
        @test_throws ErrorException turbulence_schedule(FC_Settings(sched; depower_f4_preload_turbulence = [0.0]), 0.5)
        pw = FC_Settings(pre; depower_f4_preload_wind = [4.0, 5.0], depower_f4_preload_wind_scale = [0.0, 1.0])
        @test preload_wind_scale(pre, 3.0) == 1.0
        @test preload_wind_scale(pw, 3.0) == 0.0 && preload_wind_scale(pw, 9.0) == 1.0
        @test preload_wind_scale(pw, 4.5) ≈ 0.5
        @test turbulence_schedule(pw, 1.0).depower_f4_preload == 0.03
        @test turbulence_schedule(pw, 1.0; v_wind = 4.5).depower_f4_preload ≈ 0.015
        @test turbulence_schedule(pw, 0.75; v_wind = 4.0).depower_f4_preload == 0.0
        apply_turbulence_schedule!(pw, 1.0; v_wind = 3.0)
        @test pw.reelout.depower_f4_preload == 0.0
        @test_throws ErrorException preload_wind_scale(FC_Settings(pw; depower_f4_preload_wind_scale = [0.0]), 5.0)
        @test_throws ErrorException preload_wind_scale(FC_Settings(pw; depower_f4_preload_wind = [5.0, 4.0]), 5.0)
        @test_throws ErrorException preload_wind_scale(FC_Settings(pw; depower_f4_preload_wind_scale = [-1.0, 1.0]), 5.0)
        # Malformed schedules error.
        @test_throws ErrorException turbulence_schedule(FC_Settings(sched; depower_f4_target_turbulence = [7000.0]), 0.5)
        @test_throws ErrorException turbulence_schedule(FC_Settings(sched; depower_f4_max_turbulence = [0.0]), 0.5)
        @test_throws ErrorException turbulence_schedule(FC_Settings(sched; depower_f4_turbulence = [0.5, 0.3, 1.0]), 0.5)
        @test_throws ErrorException turbulence_schedule(FC_Settings(sched; depower_f4_gain_down_turbulence = [0.0, 1e-5, 2e-7]), 0.5)
    end

    @testset "lift_and_laps" begin
        @test lift_should_start(fcs, 3.0, 4, 0.0, 100.0)             # the stop latched
        @test lift_should_start(fcs, NaN, 5, 0.0, 100.0)             # phase 5
        @test !lift_should_start(fcs, NaN, 4, 3.0, 300.0)            # 80 m left, 12 m of lead
        @test lift_should_start(fcs, NaN, 4, 3.0, 370.0)             # 10 m left <= 12 m
        @test !lift_should_start(fcs, NaN, 4, 0.0, 379.0)            # not reeling out
        # Q moving forward, across the wrap, backward, and jumping to the other branch.
        @test lap_index_step(11, 10, 100) == 1
        @test lap_index_step(1, 99, 100) == 2                        # 99 -> 1 across the wrap
        @test lap_index_step(99, 1, 100) == -2
        @test lap_index_step(11, 10, 100) + lap_index_step(60, 11, 100) == 1 + 0   # jump: no progress
    end

    @testset "reelout_gate_and_command" begin
        @test reelout_release(fcs, 12.0, 10.0, 100.0) == (true, false)   # the delay has passed
        @test reelout_release(fcs, 10.5, 10.0, 3500.0) == (false, true)  # early, by force
        @test reelout_release(fcs, 10.5, 10.0, 100.0) == (false, false)
        # Soft start ramps the command; a loaded tether releases it in proportion to the force.
        @test reelout_command(fcs, 2.0, 10.0, 10.0, 500.0, 500.0, 7000.0) == 0.0
        @test reelout_command(fcs, 2.0, 12.0, 10.0, 500.0, 500.0, 7000.0) ≈ 1.0
        @test reelout_command(fcs, 2.0, 10.0, 10.0, 3750.0, 500.0, 7000.0) ≈ 0.5 * 2.0
        @test reelout_command(FC_Settings(fcs; reelout_softstart = 0.0), 2.0, 10.0, 10.0, 0.0, 500.0, 7000.0) == 2.0
        @test soft_stop_speed(2.0, 10.0, 10.0, 4.0) == 2.0
        @test soft_stop_speed(2.0, 12.0, 10.0, 4.0) ≈ 1.0
        @test soft_stop_speed(2.0, 15.0, 10.0, 4.0) == 0.0
    end

    @testset "park_should_start" begin
        f = FC_Settings(fcs; park_final = true, park_lead = 6.0, park_lead_wind_min = 4.0)
        @test park_should_start(f, 4, 1.5, 372.0; v_wind = 5.0)    # 8 m left, 9 m of lead
        @test !park_should_start(f, 4, 1.5, 372.0; v_wind = 3.5)   # lead off below 4 m/s
        @test park_should_start(f, 5, 0.0, 380.0; v_wind = 3.5)    # phase 5 parks at any wind
        @test !park_should_start(f, 4, 1.5, 360.0; v_wind = 5.0)
        @test !park_should_start(FC_Settings(f; park_final = false), 5, 0.0, 380.0; v_wind = 5.0)
    end

    @testset "soft_stop_time" begin
        f = FC_Settings(fcs; reelout_softstop = 1.5)
        # Length setpoint and speed setpoint per sample; at 2 m/s the stop latches with 3 m left.
        sl = (; time = [1.0, 2.0, 3.0, 4.0, 5.0], sys_state = [3, 4, 4, 4, 5],
              var_10 = [300.0, 370.0, 376.0, 377.5, 380.0], var_11 = [2.0, 2.0, 2.0, 2.0, 0.0])
        @test soft_stop_time(f, sl) == 4.0
        @test soft_stop_time(FC_Settings(f; reelout_softstop = 0.0), sl) === nothing
        @test soft_stop_time(f, merge(sl, (; var_10 = fill(300.0, 5)))) === nothing
    end
end
nothing
