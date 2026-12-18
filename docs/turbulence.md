# Turbulence: force peaks in the figure-eight and the phase-4 force limiter

Findings of 2026-12-18 from Cabauw 7 m/s with a 150 m reel-out
(`examples/simple_opt_reelout.jl`, project `system_reelout_cabauw.yaml`), flown at
`rel_turbulence` 0.272, 0.5, 0.75 and 1.0. The dated record is in
[fig8_tuning_log.md](fig8_tuning_log.md) under "2026-12-18".

## Summary

- Without a limiter the run passes at turbulence 0.272 (peak 8025 N). It **fails
  the 8400 N force criterion** at 0.5 (9083 N) and at 1.0 (12021 N). All other
  criteria pass.
- **Every peak is in phase 4**, the figure-eight. Phases 0-3 stay below 7.7 kN and
  phase 5 below 6.2 kN.
- **The cause is the winch, not the controller.** The winch runs in speed control
  for the whole reel-out, and `v_set = kv·√F` reaches `v_sat` = 3.5 m/s at about
  7360 N. Above that the drum cannot give way, so a gust goes straight into the
  tether force. The upper force controller never engages (0 % of the time).
- **Depower alone can hold the limit, but at a high power cost.** With the phase-4
  force limiter (`pattern_force_extra`) all three levels pass all 10 criteria, at
  −10 %, −20 % and −37 % reel-out power.
- **A schedule on the turbulence level** picks the limiter's maximum and release
  rate per run. It keeps the limiter off at 0.272 and the faster release at 0.5,
  so the cost there drops to 0 % and −9 %.

## The gusts

At turbulence 1.0 the wind at the kite jumps from about 15 to 19 m/s within
0.2 s. The tether force follows: it rises from 7.9 to 11.8 kN in about 0.3 s, with
the apparent wind at 42-44 m/s. The largest peaks fall within ±13° of azimuth of the
crossing.

The depower tape is rate-limited to `v_depower` = 0.075/s, so it moves only about
0.02 in 0.3 s. A limiter that reacts to each gust separately is too slow. It has to
keep a margin from the gusts before.

## The phase-4 force limiter

`pattern_force_extra` (`src/loop_decisions.jl`) integrates the tether force
against `depower_f4_target`. It winds up with `depower_f4_gain_up` above the target
and releases it with `depower_f4_gain_down` below it. The result stays between 0 and
`depower_f4_max`. `depower_command!` adds it to the optimizer's depower in phase 4
only. The settings are in the `reelout:` section of `data/fc_settings_reelout.yaml`;
`depower_f4_max: 0` turns the limiter off.

| setting | value |
|--|--|
| `depower_f4_target` | 7000 N |
| `depower_f4_gain_up` | 1e-4 1/(N s) |
| `depower_f4_gain_down` | 2e-7 1/(N s) |
| `depower_f4_max` | 0.06 |

**The release rate is what makes it work.** At 1e-5 the extra depower drained
within 1-2 s after each gust: inside every 2 s window the depower swung between
0.299 and 0.325, and the next gust met no margin. At 2e-7 the margin holds through
the run. In effect the limiter becomes a fixed depower offset that switches on the
first time the force passes the target.

## Results

Cabauw 7 m/s, 150 → 380 m. "Power" is the mean reel-out power, "power [%]" that
relative to the run without turbulence, "peak power" the
maximum reel-out power in phase 4 and "depower" the mean depower in phase 4.

| limiter | turbulence | peak force | power | power [%] | peak power | depower | criteria |
|--|--|--|--|--|--|--|--|
| off | 0 | 7086 N | 21931 W | 100.0 | 24717 W | 0.302 | pass |
| off | 0.272 | 8025 N | 21573 W | 98.4 | 28054 W | 0.302 | pass |
| 7000 N, release 1e-5 | 0.5 | 8349 N | 19507 W | 88.9 | 28495 W | 0.308 | pass |
| 7000 N, release 2e-7 | 0.75 | 8021 N | 15428 W | 70.3 | 26027 W | 0.322 | pass |
| 7000 N, release 2e-7 | 1.0 | 8029 N | 13327 W | 60.8 | 26345 W | 0.331 | pass |

Each row is what the [turbulence schedule](#turbulence-schedule) flies at that level;
below its first row (0.272) the limiter stays off.

- **Power.** Without turbulence the run harvests 21.9 kW. Without the limiter 0.272,
  0.5 and 1.0 harvested 21.2-21.6 kW, the two higher ones while failing the force
  criterion. An extra 0.03 of depower costs a
  lot here. Measured power at
  turbulence 1.0 is 0.58 of the optimizer's prediction. The mean tether force falls
  to 4.7 kN and the winch leaves `v_sat` (mean 2.81 m/s).
- **Steering.** At turbulence 1.0 the steering reaches the 0.32 command limit and
  the steering tape is rate-limited 15 % of the time. The path is still tracked:
  RMS cross-track error 1.00-1.04° in all five runs.
- **Low turbulence pays with a fixed release rate.** A fixed 2e-7 at every level cost
  10 % at 0.272 (19336 W) and 20 % at 0.5 (17078 W). The schedule avoids that: 0 % at
  0.272 and 9 % at 0.5.

## Raising `v_sat` as well

Turbulence 1.0 with the limiter as above (release rate 2e-7, max 0.06) and a higher
reel-out speed limit, set by `wc_overrides = Dict(:v_sat => ...)`. The override
changes the plant and the winch controller only; the optimizer still plans with
3.5 m/s. The goal was more power with the peak power at most 30 kW.

| `v_sat` | target | peak force | power | peak power | max speed | criteria |
|--|--|--|--|--|--|--|
| 3.5 m/s | 7000 N | 8029 N | 13327 W | 26345 W | 3.50 m/s | pass |
| 3.65 m/s | 7000 N | 8340 N | 13461 W | 25559 W | 3.66 m/s | pass |
| 3.8 m/s | 7000 N | 8433 N | 13505 W | 25901 W | 3.82 m/s | fail (force) |
| 4.0 m/s | 7500 N | 8710 N | 15238 W | 31187 W | 3.94 m/s | fail (force, peak power) |

- **A higher `v_sat` does not lower the peaks.** At the same 7000 N target the peak
  force rose from 8029 to 8433 N, and power gained only 1 %. The spikes last about
  0.3 s, too short for the drum to speed up, and the extra depower keeps the mean
  reel-out speed near 2.8 m/s, so the limit is rarely reached.
- **Power came only with a higher target.** At 4.0 m/s and 7500 N the run harvested
  15.2 kW, but broke both the force limit and the 30 kW peak power.
- **A static bound on the peak power.** On the reel-out law `v = kv·√F` the power is
  `kv·F^1.5`, which is 30 kW at about 8150 N and 3.68 m/s. The measured peak power
  stays below that bound, because the speed lags the force.
- `v_sat` stays at 3.5 m/s.

## Turbulence schedule

`turbulence_schedule` (`src/turbulence_schedule.jl`) sets `depower_f4_max` and
`depower_f4_gain_down` from the run's turbulence level, before the run. The rows are
in `data/fc_settings_reelout.yaml` (`depower_f4_turbulence`,
`depower_f4_max_turbulence`, `depower_f4_gain_down_turbulence`); an empty list turns
the schedule off and the fixed values apply. Between rows the maximum is linear and
the release rate log-linear; outside them the first or last row holds. With
`default_turbulence: "default"` the project's own `use_turbulence` is used, and an
`fcs_overrides` entry of either setting wins over the schedule.

| turbulence | `depower_f4_max` | release rate | peak force | power | peak power | criteria |
|--|--|--|--|--|--|--|
| 0.272 | 0 (off) | – | 8025 N | 21573 W | 28054 W | pass |
| 0.5 | 0.06 | 1e-5 | 8349 N | 19507 W | 28495 W | pass |
| 0.75 | 0.06 | 2e-7 | 8021 N | 15428 W | 26027 W | pass |
| 1.0 | 0.06 | 2e-7 | 8029 N | 13327 W | 26345 W | pass |

- **0.75 needs its own row.** At the release rate interpolated between 0.5 and 1.0
  (1.4e-6) the run failed at 8638 N (16273 W). Log-linear interpolation is too
  optimistic there.
- **The 0.5 row has little margin**: 51 N below the limit.
- **Flown with the schedule:** 0.5 and 0.75. The 0.272 and 1.0 rows are the earlier
  runs with the same settings.
- **Between 0.5 and 0.75** the release rate is interpolated and has not been flown.
- **The level must be known.** In the simulation it is an input; a real controller
  would have to estimate it. The run summary does not record the values applied,
  only the run log does ("Turbulence schedule at …").

## Open

- **Only Cabauw 7 m/s was flown.** The other wind speeds and Maasvlakte have not
  been re-flown with the limiter.
- **A faster winch response.** A higher `v_sat` alone does not help (see above),
  because the drum cannot accelerate within a gust. A force feed-forward that reels
  out faster as soon as the force rises was not tried.
- **Estimating the turbulence level** in flight, so the schedule does not need it as
  an input, for example from the spread of the tether force.

## Reproducing

Set `default_turbulence` in `data/gui.yaml` (or use `select_turbulence()`) and the
wind speed to 7.0, then run

```julia
run_example("simple_opt_reelout.jl"; show_plots = false)
```

The `v_sat` runs take `wc_overrides = Dict(:v_sat => 3.8)` (and
`fcs_overrides = Dict(:depower_f4_target => 7500.0)`) as further keywords. The
archived copies of the settings files do not show these overrides; the run log does.

The runs above are in `output/scenarios_{0.272,0.5,1.0}_turb/cabauw/`. `v07` is
the newest run, and `v07_2`, `v07_3`, … are older runs, newest first. The `v_sat` runs at 3.8 and 4.0 m/s are
in `output/archives/2026-12-18_150543` and `2026-12-18_150336`; the 3.65 m/s run
was not archived. The turbulence-0 run is `2026-12-18_114136`. The schedule runs are
`2026-12-18_151513` (0.5), `_151943` (0.75,
interpolated) and `_152149` (0.75, release 2e-7). `output/` is
not tracked by git. Each run folder carries copies of the settings files it flew with.
