# How the turn-rate table of the paper is generated

The paper's table of the turn-rate law (`tab:turn_rate_coeffs`: `c1`, `c2`, dead time
`τ_d` and lag `T_k` per relative depower `u_d`) comes from simulated relay flights. No
script writes the LaTeX table. Its numbers are copied by hand from
[`data/turn_rate_coeffs.yaml`](../data/turn_rate_coeffs.yaml), so re-identifying the
table does not update the paper. Copy the new values in again after a re-run.

## 1. Identification: `examples/build_turn_rate_table.jl`

The script flies the V3Kite model under the conditions in the YAML's `conditions:` block:

- plant `system_reelout_maasvlakte.yaml`
- tether length 150 m
- ground wind speed 9.51 m/s
- start elevation 30°
- time step 1/90 s

For each depower it does the following:

1. It flies three relay flights of 200 s, each at a fixed steering amplitude `u_s`:
   - 0.075, 0.10 and 0.125 up to `u_d` = 0.30;
   - 0.10, 0.125 and 0.15 from 0.325 on.
2. The relay switches the steering when the heading leaves a ±10° band around a
   crosswind heading of ±90°. It reverses the direction of flight on azimuth. It tilts the
   band to hold 30° elevation.
3. The flights that stay airborne for the full 200 s are fitted together with V3Kite's
   `joint_delay_lag_fit`. The fit gives one `c1`, `c2`, `dead_time` and `kite_lag`.
4. The standard errors (`*_se`) come from the scatter of the fits on 20 s blocks.
5. The row is written into `data/turn_rate_coeffs.yaml` right away, so a diverged run
   costs only one cell.

At `u_d` = 0.40 the relay is centred on a climbing heading of 60° or 75° instead, with
amplitudes 0.20 and 0.25. That row is the one marked `*` in the paper.

```julia
include("examples/build_turn_rate_table.jl")                     # every cell, ~12 min
run_example("build_turn_rate_table.jl"; depowers = [0.30])       # one cell
run_example("build_turn_rate_table.jl"; remake = false)          # only missing or failed cells
```

## 2. From the YAML to the table

| Table column | YAML field |
|---|---|
| `u_d` | `depower` |
| `c1` ± | `c1` ± 2 × `c1_se` |
| `c2` ± | `c2` ± 2 × `c2_se` |
| `τ_d` ± | `dead_time` ± 2 × `dead_time_se` |
| `T_k` ± | `kite_lag` ± 2 × `kite_lag_se` |
| runs | `n_runs` |

Example: at `u_d` = 0.20 the YAML has `c2` = 1.7229 and `c2_se` = 0.1309. The table
shows 1.72 ± 0.26.

## 3. The companion figure: `examples/plot_c1_c2.jl`

This script reads the same YAML. It plots `c1`, `c2`, the dead time and the lag against
`u_d`, with ±2 SE error bars, and writes the paper's figure `turn_rate_low_pattern.pdf`.

```julia
include("examples/plot_c1_c2.jl")
```

## Provenance of the current rows

| `u_d` | identified on |
|---|---|
| 0.25 – 0.375 | 2026-10-02 |
| 0.20, 0.225 | 2026-10-25 |
| 0.40 | 2026-11-29 (climbing-heading relay, commit `4d6e7fc`) |

Every row also records the `kite_id` of the kite it was flown on, which
`check_model_provenance` checks before a stability margin is rated.
