# Turbulence: force peaks in the figure-eight and the phase-4 force limiter

Findings of 2026-12-18 from Cabauw 4, 5, 6, 7 and 8 m/s with a 150 m reel-out
(`examples/simple_opt_reelout.jl`, project `system_reelout_cabauw.yaml`), flown at
`rel_turbulence` 0, 0.272, 0.5, 0.75 and 1.0. The dated record is in
[fig8_tuning_log.md](fig8_tuning_log.md) under "2026-12-18".

## Summary

- Without a limiter the 7 m/s run passes at turbulence 0.272 (peak 8025 N). It
  **fails the 8400 N force criterion** at 0.5 (9083 N) and at 1.0 (12021 N). All other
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
- **A schedule on the turbulence level** picks the limiter's maximum, release rate
  and target per run. With it, and the limiter running from phase 3 on, every level
  passes at 3-9 m/s. From 5 to 8 m/s the runs keep 98-101 % of the turbulence-free
  power at 0.272, 72-79 % at 0.5 and 51-53 % at 1.0, 9 m/s 87 % and 58 %; at 4 m/s the force stays far
  below the limit and turbulence costs at most 3 %; at 3 m/s it adds up to 5 %.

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
`depower_f4_max`. `depower_command!` adds it to the optimizer's depower in phases 3
and 4, so a margin is already built when the first lap starts (see 5 m/s below). The
settings are in the `reelout:` section of `data/fc_settings_reelout.yaml`;
`depower_f4_max: 0` turns the limiter off.

| setting | value |
|--|--|
| `depower_f4_target` | 7000 N (6500 N at turbulence 1.0) |
| `depower_f4_gain_up` | 1e-4 1/(N s) |
| `depower_f4_gain_down` | 2e-7 1/(N s) |
| `depower_f4_max` | 0.06 |

**The release rate is what makes it work.** At 1e-5 the extra depower drained
within 1-2 s after each gust: inside every 2 s window the depower swung between
0.299 and 0.325, and the next gust met no margin. At 2e-7 the margin holds through
the run. In effect the limiter becomes a fixed depower offset that switches on the
first time the force passes the target.

## Results

Cabauw, 150 → 380 m (from 195 m at 3 m/s, by the low-wind schedule), every run with the [turbulence schedule](#turbulence-schedule).
"Power" is the mean reel-out power, "power [%]" that
relative to the run without turbulence at the same wind, "peak power" the maximum
reel-out power in phase 4, "depower" the mean depower in phase 4 and
"cross-track" the RMS cross-track error from the optimizer path. All runs pass
all 10 criteria.

| wind | turbulence | limiter | peak force | power | power [%] | peak power | depower | cross-track |
|--|--|--|--|--|--|--|--|--|
| 3 m/s | 0 | off | 3224 N | 4528 W | 100.0 | 7197 W | 0.227 | 0.47° |
| 3 m/s | 0.272 | off | 3430 N | 4595 W | 101.5 | 7482 W | 0.227 | 0.46° |
| 3 m/s | 0.5 | 7000 N, release 2e-7 | 3583 N | 4640 W | 102.5 | 7782 W | 0.227 | 0.46° |
| 3 m/s | 0.75 | 7000 N, release 2e-7 | 3706 N | 4737 W | 104.6 | 8438 W | 0.227 | 0.47° |
| 3 m/s | 1.0 | 6500 N, release 2e-7 | 4042 N | 4754 W | 105.0 | 8758 W | 0.227 | 0.52° |
| 4 m/s | 0 | off | 5363 N | 11498 W | 100.0 | 15705 W | 0.226 | 0.54° |
| 4 m/s | 0.272 | off | 5632 N | 11440 W | 99.5 | 16556 W | 0.226 | 0.53° |
| 4 m/s | 0.5 | 7000 N, release 2e-7 | 6026 N | 11386 W | 99.0 | 18072 W | 0.226 | 0.53° |
| 4 m/s | 0.75 | 7000 N, release 2e-7 | 6434 N | 11303 W | 98.3 | 19848 W | 0.226 | 0.53° |
| 4 m/s | 1.0 | 6500 N, release 2e-7 | 6821 N | 11124 W | 96.7 | 21262 W | 0.226 | 0.53° |
| 5 m/s | 0 | off | 7640 N | 22622 W | 100.0 | 26736 W | 0.226 | 0.68° |
| 5 m/s | 0.272 | off | 8196 N | 22840 W | 101.0 | 28684 W | 0.226 | 0.69° |
| 5 m/s | 0.5 | 7000 N, release 2e-7 | 7647 N | 17723 W | 78.3 | 26364 W | 0.248 | 0.73° |
| 5 m/s | 0.75 | 7000 N, release 2e-7 | 8284 N | 14000 W | 61.9 | 28648 W | 0.265 | 0.80° |
| 5 m/s | 1.0 | 6500 N, release 2e-7 | 8273 N | 11686 W | 51.7 | 28302 W | 0.278 | 0.77° |
| 6 m/s | 0 | off | 7576 N | 23838 W | 100.0 | 26512 W | 0.267 | 0.92° |
| 6 m/s | 0.272 | off | 8203 N | 23805 W | 99.9 | 28668 W | 0.267 | 0.92° |
| 6 m/s | 0.5 | 7000 N, release 2e-7 | 7862 N | 17051 W | 71.5 | 27500 W | 0.290 | 0.92° |
| 6 m/s | 0.75 | 7000 N, release 2e-7 | 8205 N | 14910 W | 62.5 | 28740 W | 0.298 | 0.92° |
| 6 m/s | 1.0 | 6500 N, release 2e-7 | 7718 N | 12232 W | 51.3 | 26166 W | 0.311 | 0.90° |
| 7 m/s | 0 | off | 7086 N | 21931 W | 100.0 | 24717 W | 0.302 | 1.02° |
| 7 m/s | 0.272 | off | 8025 N | 21573 W | 98.4 | 28054 W | 0.302 | 1.04° |
| 7 m/s | 0.5 | 7000 N, release 2e-7 | 7699 N | 17112 W | 78.0 | 26420 W | 0.317 | 1.01° |
| 7 m/s | 0.75 | 7000 N, release 2e-7 | 8021 N | 15373 W | 70.1 | 26027 W | 0.322 | 1.01° |
| 7 m/s | 1.0 | 6500 N, release 2e-7 | 7511 N | 11667 W | 53.2 | 23946 W | 0.339 | 1.01° |
| 8 m/s | 0 | off | 6739 N | 20747 W | 100.0 | 23144 W | 0.331 | 1.11° |
| 8 m/s | 0.272 | off | 7651 N | 20583 W | 99.2 | 25409 W | 0.331 | 1.11° |
| 8 m/s | 0.5 | 7000 N, release 2e-7 | 7606 N | 16294 W | 78.5 | 25460 W | 0.346 | 1.06° |
| 8 m/s | 0.75 | 7000 N, release 2e-7 | 8002 N | 14513 W | 70.0 | 26067 W | 0.354 | 1.08° |
| 8 m/s | 1.0 | 6500 N, release 2e-7 | 7985 N | 11011 W | 53.1 | 23731 W | 0.374 | 1.54° |
| 9 m/s | 0 | off | 6522 N | 19811 W | 100.0 | 21566 W | 0.359 | 1.01° |
| 9 m/s | 0.272 | off | 6975 N | 19590 W | 98.9 | 23687 W | 0.359 | 1.01° |
| 9 m/s | 0.5 | 7000 N, release 2e-7 | 7711 N | 17263 W | 87.1 | 26583 W | 0.367 | 0.99° |
| 9 m/s | 0.75 | 7000 N, release 2e-7 | 8059 N | 15309 W | 77.3 | 27395 W | 0.375 | 0.99° |
| 9 m/s | 1.0 | 6500 N, release 2e-7 | 8237 N | 11557 W | 58.3 | 25803 W | 0.394 | 1.33° |

- **Power.** Without the limiter the 7 m/s runs at 0.272, 0.5 and 1.0 harvested
  21.2-21.6 kW, the two higher ones while failing the force criterion. An extra
  0.03-0.06 of depower costs a lot here, because the winch then leaves `v_sat` and
  the force falls with it.
- **Steering.** At turbulence 1.0 the steering reaches the 0.32 command limit and
  the steering tape is rate-limited up to 15 % of the time. RMS cross-track error is
  0.46-1.11° in every run except 8 m/s at 1.0 (1.54°) and 9 m/s at 1.0 (1.33°).
  It grows with the wind speed up to 8 m/s, not with the turbulence.
- **Margins.** The closest to the 8400 N limit are 5 m/s at 0.75 (116 N) and at 1.0
  (127 N), then 9 m/s at 1.0 (163 N) and 6 m/s at 0.272 (197 N, limiter off). At 5 and 8 m/s and 1.0 the extra
  depower reaches its 0.06 maximum, so there is no reserve left. Peak power stays
  below 30 kW everywhere (at most 28.7 kW).
- **The relative cost is highest at 6 m/s**: 71.5 % at 0.5, against 78-79 % at 5, 7
  and 8 m/s. At 1.0 the wind speeds from 5 to 8 m/s keep 51-53 %.
- **9 m/s loses the least from 5 m/s up**: 87 % at 0.5 and 58 % at 1.0. It flies
  with 0.359 depower already without turbulence and harvests less than 8 m/s
  (19811 W against 20747 W). At 1.0 the limiter adds 0.055, close to its maximum.
- **4 m/s is below the force limit at every level.** Mean power is about half that of
  5-8 m/s, the peak force at 1.0 is 6821 N, and the limiter adds only 0.004 depower
  there, so turbulence costs at most 3.3 %.
- **At 3 m/s turbulence adds power.** The peak force at 1.0 is 4042 N, under half
  the limit, and the limiter never engages. Mean power rises from 4528 W without
  turbulence to 4754 W (105 %) at 1.0, as the gusts are harvested in full.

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

`turbulence_schedule` (`src/turbulence_schedule.jl`) sets `depower_f4_max`,
`depower_f4_gain_down` and `depower_f4_target` from the run's turbulence level,
before the run. The rows are in `data/fc_settings_reelout.yaml`
(`depower_f4_turbulence` and the `depower_f4_*_turbulence` columns); an empty list
turns the schedule off and the fixed values apply, and an empty target column keeps
the fixed target. Between rows the maximum and the target are linear and the release
rate log-linear; outside them the first or last row holds. With
`default_turbulence: "default"` the project's own `use_turbulence` is used, and an
`fcs_overrides` entry of any of the three settings wins over the schedule.

| turbulence | `depower_f4_max` | release rate | target |
|--|--|--|--|
| 0.272 | 0 (off) | – | 7000 N |
| 0.5 | 0.06 | 2e-7 | 7000 N |
| 0.75 | 0.06 | 2e-7 | 7000 N |
| 1.0 | 0.06 | 2e-7 | 6500 N |

How the rows were found (all failures are on the 8400 N force criterion):

| wind | turbulence | setting | peak force | power | criteria |
|--|--|--|--|--|--|
| 7 m/s | 0.5 | release 1e-5 | 8349 N | 19507 W | pass |
| 8 m/s | 0.5 | release 1e-5 | 8590 N | 19570 W | fail |
| 8 m/s | 0.5 | release 2e-7 | 7632 N | 16288 W | pass |
| 7 m/s | 0.75 | release 1.4e-6 (interpolated) | 8638 N | 16273 W | fail |
| 7 m/s | 0.75 | release 2e-7 | 8021 N | 15428 W | pass |
| 7 m/s | 1.0 | target 7000 N | 8029 N | 13327 W | pass |
| 8 m/s | 1.0 | target 7000 N | 8663 N | 12088 W | fail |
| 8 m/s | 1.0 | target 6500 N | 8193 N | 11450 W | pass |
| 5 m/s | 1.0 | target 6500 N | 8559 N | 11778 W | fail |
| 5 m/s | 1.0 | max 0.08 | 8559 N | 10844 W | fail |
| 5 m/s | 1.0 | limiter from phase 3 | 8273 N | 11686 W | pass |

- **The fast release at 0.5 holds at 7 m/s only.** At 8 m/s it fails, so 0.5 flies
  2e-7, which costs 7 m/s 2.4 kW (19507 → 17112 W).
- **At 1.0 the 8 m/s peaks come early** (t = 19.5 and 29 s), while the extra depower
  is still building. A lower target builds it sooner; at 7 m/s that costs 1.7 kW
  (13327 → 11633 W).
- **At 5 m/s and 1.0 the only peak above 7.2 kN comes 2 s into the first lap**
  (t = 20.4 s), at an extra depower of 0.016. A higher maximum cannot reach it; running
  the limiter from phase 3 on, where the force already passes 7 kN, can. The re-flown
  runs at 5-8 m/s with the limiter from phase 3 all pass; their power moved by −4 to
  +3 %.
- **0.75 needs its own row**: log-linear interpolation between 0.5 and 1.0 was too
  optimistic before 0.5 moved to 2e-7.
- **Between 0.272 and 0.5** the release rate and the maximum are interpolated and have
  not been flown.
- **The level must be known.** In the simulation it is an input; a real controller
  would have to estimate it. The run summary does not record the values applied,
  only the run log does ("Turbulence schedule at …").

## Open

- **Only Cabauw 3-9 m/s were flown.** The other wind speeds and Maasvlakte have
  not been re-flown with the limiter. The schedule is keyed on turbulence only; one
  that also used the wind speed could give 7 m/s back the faster release at 0.5.
- **A faster winch response.** A higher `v_sat` alone does not help (see above),
  because the drum cannot accelerate within a gust. A force feed-forward that reels
  out faster as soon as the force rises was not tried.
- **Estimating the turbulence level** in flight, so the schedule does not need it as
  an input, for example from the spread of the tether force.

## Reproducing

Set `default_turbulence` and `wind_speed` in `data/gui.yaml` (or use
`select_turbulence()` and `select_windspeed()`), then run

```julia
run_example("simple_opt_reelout.jl"; show_plots = false)
```

The `v_sat` runs take `wc_overrides = Dict(:v_sat => 3.8)` (and
`fcs_overrides = Dict(:depower_f4_target => 7500.0)`) as further keywords. The
archived copies of the settings files do not show these overrides; the run log does.

The runs with the current settings are in `output/archives/`, named `2026-12-18_`
plus the time below (turbulence 0, 0.272, 0.5, 0.75, 1.0); 7 m/s at 0.272 is in
`output/scenarios_0.272_turb/cabauw/v07_2`.

| wind | 0 | 0.272 | 0.5 | 0.75 | 1.0 |
|--|--|--|--|--|--|
| 3 m/s | 182946 | 183200 | 183346 | 183548 | 184123 |
| 4 m/s | 172241 | 172442 | 172605 | 172713 | 172844 |
| 5 m/s | 163811 | 163842 | 170547 | 170328 | 170245 |
| 6 m/s | 161910 | 162021 | 170625 | 170705 | 170931 |
| 7 m/s | 114136 | – | 171014 | 171101 | 171300 |
| 8 m/s | 154330 | 154502 | 171459 | 171544 | 171801 |
| 9 m/s | 184933 | 185005 | 185205 | 185440 | 185758 |

The `v_sat` runs at 3.8 and 4.0 m/s are `150543` and `150336`; the 3.65 m/s run was not
archived. Older runs are in
`output/scenarios_{0.272,0.5,1.0}_turb/cabauw/`, where `v07` is the newest and `v07_2`,
`v07_3`, … are older, newest first. `output/` is not tracked by git. Each run folder
carries copies of the settings files it flew with.
