# How the stability table of the paper is generated

The paper's table of stability margins (`tab:stability`) gives, for each reel-out run of
both sites, the worst disk margin of the course loop without the guidance (`α inner`)
and with it (`α guided`), plus the delay margin of the guided loop (`DM`). No script
writes the LaTeX table. Its numbers are copied by hand from the two files
`output/scenarios/cabauw/stability_overview.md` and
`output/scenarios/maasvlakte/stability_overview.md`, rounded to two decimals. Re-running
the analysis does not update the paper. Copy the new values in again after a re-run.

## 1. All runs: `examples/stability_global.jl`

The script goes through every archived run in `output/scenarios/<site>/vNN`, first
Maasvlakte, then Cabauw. For each run it does the following:

1. It selects the site's project (`system_reelout_<site>.yaml`).
2. It runs `stability_opt_reelout.jl` with `log_dir` set to the run's folder.
3. It writes the worst bin of the run as one row of the site's `stability_overview.md`.

Before starting, it calls `check_model_provenance`. The script refuses to run if the
identified model does not belong to the kite the site flies.

```julia
include("examples/stability_global.jl")                  # ~4 s per run
run_example("stability_global.jl"; verbose = true)       # with the per-bin output
```

## 2. One run: `examples/stability_opt_reelout.jl`

1. It reads the operating points from the run's log: tether length, apparent wind speed
   `v_a`, kite speed, depower, elevation, the steering actuator's lag and the kite's dead
   time. It uses only the transition and figure-of-eight phases. The soft stop of the
   winch and the parking climb are left out, because the kite does not follow the path
   there.
2. It groups the operating points into bins of 10 m tether length.
3. It builds the linear course-loop model (`course_loop_model.jl`). The model contains
   the actuator lag, the turn-rate law with `c1` and `c2` from
   [`data/turn_rate_coeffs.yaml`](turn_rate_table.md), the pattern delay, the lag
   compensator (`kite_correction`) and the discrete PD controller.
4. It rates each bin by its worst case over `v_a`, depower and the sign of the gravity
   pole.
5. It skips bins where the steering is on its rate limit, because the linear model is not
   valid there. This affects at most one bin per run.

## 3. From the overview files to the table

| Table column | `stability_overview.md` column |
|---|---|
| `v_w` | `wind [m/s]` |
| `α` inner | `α inner` |
| `α` guided | `α guided` |
| DM | `DM guided` |

A run is rated robust if `α guided ≥ 0.5`. The overview files also show where the worst
case is (tether length, `v_a`, depower) and how many bins were not rated.

## Caveat: live settings

The controller settings come from the current `data/` folder, not from the settings each
run was flown with. The table therefore answers "is today's tuning stable at every
operating point flown", not "was each run stable as it was flown". After a retune,
re-fly the runs before regenerating the table.

## Provenance of the current table

All 22 runs were re-flown with `attractor_lead_time = 1.19 s` on 2026-12-01. The overview
files the table was copied from are from the same day, commit `c61ec11` in the
[SimulationResults](https://github.com/OpenSourceAWE/SimulationResults) repo.
