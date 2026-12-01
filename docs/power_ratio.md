# Why the power ratio falls at high wind

The scenarios of 2026-11-29 (all 23 pass all criteria) fly a `power_ratio` (measured /
predicted mean reel-out power) of 1.00–1.06 at low wind, falling to 0.87 at Cabauw
10 m/s. This note shows that the ratio is set by the **depower**, that the
**static aerodynamics do not explain it**, and that the cause is a **mismatch of the turn
law** between AWETrim's ROM and V3Kite: at high depower the optimizer plans with
about 28 % more turn per unit of steering than V3Kite has.

Versions: RobustKiteControllers.jl 71a6b9a, AWETrim `develop` at 2bbfdc9 with
`rom_config_aerostructural.yaml` (turn law re-identified 2026-11-09), V3Kite v2.0.0,
`depower_offset` −0.074 (V3Kite tape = ROM tape − 0.372 m).

## 1. The ratio follows the depower, not the wind or the site

Mean depower and power ratio of every 2026-11-29 scenario (`summary:` block of each
run's YAML in [SimulationResults](https://github.com/OpenSourceAWE/SimulationResults)):

| mean depower | power ratio |
|--|--|
| 0.226 (all low winds) | 1.02–1.06 |
| 0.24–0.26 | 1.00–1.05 |
| 0.27–0.28 | 0.97–1.00 |
| 0.30 (Maasvlakte 10, Cabauw 7) | 0.94 / 0.96 |
| 0.32–0.33 (Maasvlakte 11, Cabauw 8) | 0.91 / 0.94 |
| 0.36 (Cabauw 9) | 0.88 |
| 0.38 (Cabauw 10) | 0.87 |

Maasvlakte 10 and Cabauw 7 fly about the same depower in different winds, profiles and
sites, and get about the same ratio. Cabauw's stronger shear is not the cause.

## 2. The deficit is force, not reel-out speed

Cabauw 10 m/s, each installed path against its own prediction (phase 4, tether reeling
out; the optimizer's numbers are time-weighted over the reply's `table`):

| path | tether | predicted | measured | ratio | force pred → meas | v_ro pred → meas |
|--|--|--|--|--|--|--|
| startup | 184–233 m | 19.2 kW | 17.6 kW | 0.92 | 5.87 → 5.71 kN | 3.25 → 3.07 m/s |
| re-opt 1 | 233–283 m | 22.7 kW | 20.0 kW | 0.88 | 6.63 → 6.12 kN | 3.41 → 3.26 m/s |
| re-opt 2 | 283–335 m | 23.2 kW | 20.1 kW | 0.86 | 6.74 → 6.11 kN | 3.44 → 3.28 m/s |
| re-opt 3 | 335–380 m | 23.6 kW | 18.1 kW | 0.77 | 6.82 → 6.13 kN | 3.46 → 2.98 m/s |

The kite pulls ~9 % less than predicted. The winch reel-out law then reels out slower, as
it should (v_ro grows roughly with √F), so power falls ~1.5× as much as the force. The
last path's 0.77 also contains the deceleration at the end of the reel-out.

## 3. The static aerodynamics do not explain it

`examples/validate_lift_drag.jl` parks V3Kite
at 150 m, trims the ground wind to v_a = 15 m/s at seven power-tape lengths and averages
lift and drag (wing + all bridle lines) over 10 s; `examples/show_validation.jl` prints
the saved result. AWETrim's
`examples/server/identify_depower_offset.py` finds the ROM tape that pulls the same
lift + drag resultant:

| V3Kite tape | depower | matched ROM tape | offset | L/D V3Kite | L/D ROM |
|--|--|--|--|--|--|
| 1.35 m | 0.23 | — (2200 N above the ROM's band) | — | — | — |
| 1.50 m | 0.26 | 1.836 m | −0.336 m | 6.02 | 5.80 |
| 1.60 m | 0.28 | 1.943 m | −0.343 m | 5.62 | 5.35 |
| 1.76 m | 0.31 | 2.110 m | −0.350 m | 4.95 | 4.64 |
| 1.90 m | 0.34 | 2.246 m | −0.346 m | 4.41 | 4.10 |
| 2.05 m | 0.37 | 2.378 m | −0.328 m | 3.91 | 3.64 |
| 2.20 m | 0.40 | 2.496 m | −0.296 m | 3.51 | 3.28 |

Reproduce with

    run_example("validate_lift_drag.jl"; points = [(t, 15.0) for t in (1.35, 1.50, 1.60, 1.76, 1.90, 2.05, 2.20)])
    # in ../AWETrim:
    venv/bin/python examples/server/identify_depower_offset.py ../RobustKiteControllers.jl/output/lift_drag_validation.json

Offset −0.333 m (std 0.018 m, 6 points); the linear fit is V3Kite tape = 1.051 × ROM tape
− 0.443 m. The offset **shrinks** at the depowered end: at Cabauw 10 m/s's ROM tape of
2.48 m the matched V3Kite tape is ~2.18 m, the run flies 2.11 m, i.e. *less* depowered than
matched, which should pull *more*. V3Kite's L/D is 6 % *higher* than the ROM's at every
point (L/D here includes the KCU drag on both sides). In steady flight V3Kite should
deliver at least what is predicted, at every depower.

## 4. In flight the deficit comes with extra steering and lower speed

Second installed path of each run (mid reel-out), optimizer plan against flight. Kite
speed from the table's radial, azimuth and elevation rates; steering is `rel_steering`
against the reply's `input_steering`, both |·| time means and both in tape half-difference
/ 1.4 m:

| scenario | depower | steering planned → flown | kite speed planned → flown | force planned → flown |
|--|--|--|--|--|
| Cabauw 5 | 0.226 | 0.085 → 0.072 (−15 %) | 25.3 → 24.8 m/s (−2 %) | 6.37 → 6.64 kN (**+4 %**) |
| Cabauw 7 | 0.303 | 0.102 → 0.104 (+2 %) | 31.0 → 30.2 m/s (−3 %) | 6.70 → 6.62 kN (−1 %) |
| Cabauw 9 | 0.358 | 0.107 → 0.131 (**+22 %**) | 34.0 → 32.6 m/s (−4 %) | 6.68 → 6.20 kN (**−7 %**) |
| Cabauw 10 | 0.380 | 0.115 → 0.139 (**+21 %**) | 34.9 → 33.4 m/s (−4.5 %) | 6.63 → 6.12 kN (**−8 %**) |

The flown elevation matches the plan to within ~1°. Force scales with the square of the
speed: 0.955² ≈ 0.91, the force deficit. At Cabauw 10 m/s the steering also sits on the
0.32 limit 3 % of the time.

## 5. The turn laws diverge with depower

Steady state, without its gravity terms, the ROM's turn law
(`Kite.turn_rate_residual_for` in AWETrim) gives a turn rate per apparent wind speed and
steering of

    w / (v_a u_s) = a(u_p, u_s) / (1 + b(u_p) m v_tau / v_a)

with `a`, `b` from `rom_config_aerostructural.yaml`, m = 22.0 kg (wing, bridle and KCU)
and v_tau / v_a ≈ 0.97 assumed. V3Kite's counterpart is `c1` of
`data/turn_rate_coeffs.yaml`, read at the depower the run converts the ROM tape to:

| ROM tape | V3Kite depower | ROM turn gain [rad/m] | V3Kite c1 [rad/m] | V3Kite / ROM |
|--|--|--|--|--|
| 1.85 m | 0.256 | 0.28 | 0.30 | **1.08** |
| 2.05 m | 0.296 | 0.26 | 0.24 | 0.93 |
| 2.20 m | 0.326 | 0.23 | 0.19 | 0.83 |
| 2.40 m | 0.366 | 0.20 | 0.15 | 0.78 |
| 2.48 m | 0.382 | 0.18 | 0.14 | **0.78** |

A gain of 0.78 of the ROM's needs 1/0.78 ≈ 1.28× the steering for the same path, in line
with the +21–22 % flown at Cabauw 9 and 10 m/s. At low depower V3Kite turns *better* than
the ROM assumes, steers less than planned and pulls more: the ratios above 1 at low wind.

## 4b. The 2026-12-01 runs: same steering excess, no speed loss

Re-measured on the reference runs of 2026-12-01 (`attractor_lead_time` 1.19 s), same method:
second installed path, phase 4 from 6 s after its install (the blend) to the next install,
time-weighted means of the reply's `table` against the log (`steering`, `vel_kite`,
`winch_force`):

| scenario | depower | steering planned → flown | kite speed planned → flown | force planned → flown |
|--|--|--|--|--|
| Cabauw 5 | 0.226 | 0.085 → 0.083 (−2 %) | 25.2 → 26.0 m/s (+3 %) | 6.37 → 6.76 kN (**+6 %**) |
| Cabauw 7 | 0.299 | 0.102 → 0.113 (+11 %) | 30.9 → 31.2 m/s (+1 %) | 6.70 → 6.67 kN (0 %) |
| Cabauw 9 | 0.357 | 0.117 → 0.154 (**+32 %**) | 34.0 → 33.8 m/s (−0.4 %) | 6.60 → 6.27 kN (**−5 %**) |
| Cabauw 10 | 0.379 | 0.122 → 0.165 (**+36 %**) | 34.8 → 34.8 m/s (+0.2 %) | 6.55 → 6.21 kN (**−5 %**) |

Cabauw 10 m/s, third path (271 m): steering +44 %, speed −0.3 %, force −8 %. The steering excess
grows with depower as in section 4, in line with the 0.78 gain ratio of section 5, but the kite
now flies at the planned speed: the force deficit comes at unchanged speed, so the "speed costs
force" step of section 4 does not carry over. Which mechanism costs the force at the planned
speed (the steering's own loss of lift, a different angle of attack) is not separated here.

## Conclusion

The optimizer plans paths whose turns V3Kite can only fly with more steering than
planned; the extra steering costs speed, the speed costs force, and the reel-out law
turns a force deficit into a ~1.5× larger power deficit. It grows with depower because the
two turn laws diverge with depower. Neither the depower offset nor the static
aerodynamics are the cause.

## What would fix it

- **Plan with V3Kite's turn authority.** AWETrim scales the turn law's gain with
  `gain_roll_scale` (`Kite.gain_turn_steering_for`), but only internally, for its
  steering-authority assist; a request cannot set it. Accepting it in `/init` and `/step`
  would let the client send c1(V3Kite) / gain(ROM) at the depower it flies, so the
  optimizer plans the turns V3Kite can fly. Predictions would become honest, and the
  measured power may rise with less steering drag.
- **Or re-identify the ROM's turn law against V3Kite.** More work, and it ties the ROM to
  one model of the kite.
- **Then revisit the depower offset.** The static match is now −0.333 m against the
  −0.372 m flown, mainly in the 1.5–1.9 m range that the low-wind ratios above 1 come
  from. Redo it after the turn law is aligned, since today's power ratios mix both.

## Open points

- The ROM turn gains above omit the gravity terms and assume v_tau / v_a = 0.97; a
  comparison with AWETrim's own `turn_rate_for` on the flown states would be exact.
- Which part of V3Kite's speed loss is steering drag and which is the slower turn itself
  (a wider, slower turn through the lobes) is not separated here.
