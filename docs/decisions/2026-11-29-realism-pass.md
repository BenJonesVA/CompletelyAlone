# Realism pass after Slice 3 — decisions

A review of Slices 1–3c against the realism/risk tone the user set during 3c ("real life
simulation", consequential failure, real-time risk — for every system, not just injury). The user
approved all eight design recommendations and four cleanups from the review ("Do all of them").
Specific numbers below are **assumed** placeholders, tuned after playtest.

| Decision | Choice | Why | Revisit when |
|---|---|---|---|
| Sleep while bleeding | Refused: "Stop the bleeding first." | Bleed timer was frozen across sleep, so you woke up still bleeding | — |
| Infection during sleep | Untreated infection drains health per slept hour and keeps escalating; it can kill you in your sleep | Sleep was a free pause for an infection's damage while its escalation still rolled | proves too punishing |
| Sprain worsening | Only rolls in an hour where you walked ≥5 real s on it; resting/sleeping never worsens it | "Walking on that ankle is making it worse" fired while asleep; contradicts RICE | — |
| Sleep length | Sleep until rested: (100 − fatigue) / 12.5 h, clamped 1–10 h; refused above 75 fatigue | 6:59am bed = full fatigue for 1 minute; noon bed skipped 19 h | — |
| Metabolism asleep | Hunger/thirst drain at 40% while asleep | 8 h at the awake rate emptied thirst every night | — |
| `morning_arrived` | Fires whenever the clock passes 07:00, awake or asleep | Previously only on sleep-to-morning, so staying up skipped it | — |
| Supplies | Fridge, first-aid kit, medicine cabinet are finite (no restock). Bushes regrow 1 use per morning, up to 3 | Nobody is restocking an abandoned world | exploring/scavenging beyond the house exists |
| Water | New kitchen sink, unlimited tap water ("still running, for now") | Without restocking, canned food was the only water source — death by day 2 | a slice models infrastructure decay (pressure loss, unsafe water) |
| Starvation / dehydration | At 0, drain health 2/h (hunger) and 5/h (thirst) | Slice 1's soft "slowdown only" predates the realism tone | — |
| Severe infection | Antiseptic works only up to "spreading" (severity 2); new **Antibiotics** item (cabinet, 15% weight) treats any severity | Ointment can't treat a blood infection | — |
| Treatment pacing | Each correct step takes `step_seconds` (3 s) to carry out, with a progress bar; no other step can start meanwhile | Instant clicks made "real-time risk" last only as long as your click speed | feels sluggish in playtest |
| Stopping treatment | Stop button / Esc cancels and keeps the item (same as an interruption) | No way out of an accidentally started procedure | — |
| Natural healing | +1.5 health/h awake, +4/h asleep, when hunger ≥40, thirst ≥40, (awake) fatigue ≥25, and no open bleed or untreated infection | Health never recovered except via items or collapse | — |
| Collapse | Now 8 h unconscious (via the same sleep simulation) instead of "until 07:00"; handled deferred so a collapse during sleep can't re-enter the sleep | Generalised sleep; the old flow was tied to sleep-to-morning | permadeath/new-survivor slice |
| Code: scavenge objects | Shared `ScavengeSource` base (`max_uses`, `regrow_per_morning`, save/load) | Four copies of the same uses/restock/save code | — |
| Code: injury types | `InjuryState.Injury` enum, exported on `TreatmentItem` | String typos failed silently | — |
| Code: typing | `class_name` on SurvivalStats/Skills; typed component refs | Catch wrong-component calls at parse time | — |
| Code: tests | Committed headless suite `tests/run_tests.gd`, own save file | Throwaway tests were lost after each slice | — |

## Open / deferred
- With finite food, the house alone can't sustain you for long (~2 days of fridge + slow bushes).
  **Intended** pressure toward exploring/scavenging — which doesn't exist yet. Until it does, the
  debug F1 new-game is the escape hatch for testing.
- Starving at 0 hunger with a collapse that restores health can loop indefinitely — fine until
  permadeath exists.
- Hunger/thirst rates themselves (0 in ~7–10 waking hours) are far faster than real life; left as
  pacing from Slice 1, not changed here.
