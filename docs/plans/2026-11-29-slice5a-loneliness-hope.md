# Slice 5a — Loneliness & Hope (part 1) — build plan

Design approved section by section on 2026-11-29. Decisions: `docs/decisions/2026-11-29-slice5-loneliness-hope.md`.
**Status: built 2026-11-29** (all tasks done; 232 headless checks pass; screenshots reviewed).

**5a design choices (user, 2026-11-29):** hope lives in a `HopeState` player component (hidden
0–100, hourly drift + timed mood effects); comforts = reading books, cooking a hot meal (new cooking
skill), washing, a record player; the mood model follows real life (user: "depression and mood
improvements should also follow real life examples"): mood inertia, grief in waves, behavioural
activation (idle drains more), daylight, anhedonia, hedonic adaptation, insomnia and oversleeping,
appetite loss, daily good/bad-day swing, purpose from new places and finds.

## Tasks (in order)

- [x] **Task 1: HopeState core.** Value, stages (60/40/20), timed mood effects (onset/fade),
  `feel(id, amount)` with repeat decay + anhedonia, hourly drift (isolation, idle/active, daylight
  vs dark/indoors, outside at night, needs, home keepsakes, routine, monotony, day swing), sleep
  simulation, rolling 3-day log, thoughts, `hope_changed`, save/load, collapse effect.
  Skills: `godot-prompter:component-system`, `godot-prompter:save-load`
- [x] **Task 2: Effects.** Speed in `player.gd`; skill odds in bush / treatment / door forcing;
  `refusable` actions in ActionRunner; insomnia/oversleep in `bed.gd`; appetite loss in eating.
  Skills: `godot-prompter:component-system`
- [x] **Task 3: Grief and purpose.** `Discoveries.discovered` -> GRIEF weights; reminder waves near
  found remains; first visits to places (house areas) give purpose.
  Skills: `godot-prompter:component-system`
- [x] **Task 4: Comforts.** `BookItem` (1 h read), three books in loot; Stove + recipes + cooking
  skill (burn chance), `comfort` on ConsumableItem, Table doubles a hot meal; Sink Drink/Wash;
  RecordPlayer with three records.
  Skills: `godot-prompter:resource-pattern`, `godot-prompter:inventory-system`
- [x] **Task 5: Keepsakes.** Examinable Take action -> `KeepsakeItem`; placement ghost; `Keepsakes`
  node + `PlacedKeepsake`; HomeArea counting; saved.
  Skills: `godot-prompter:save-load`, `godot-prompter:input-handling`
- [x] **Task 6: Feedback.** Mood line on the character screen, journal thoughts, HopeOverlay
  desaturation + vignette shader.
  Skills: `godot-prompter:hud-system`, `godot-prompter:shader-basics`
- [x] **Task 7: Art.** Stove, table, record player, book/record/keepsake/stew icons.
  Skills: `godot-prompter:assets-pipeline`
- [x] **Task 8: Tests + screenshots.**
  Skills: `godot-prompter:godot-testing`

## Assumed placeholder numbers (tune after playtest)
Hope starts at 60; stages at 60 / 40 / 20. Speed x1 / 0.95 / 0.9 / 0.85; skill odds 0 / -5 / -10 / -15 %;
appetite x0.85 and anhedonia x0.75 / x0.5 from despondent; 15 % refusal when hopeless. Drift per hour:
isolation -0.5, idle -0.6 vs active +0.3, daylight outside +0.4, outside at night -1, dark house at
night -0.2, shut in > 24 h -0.5, each low need / hurt -0.4, injured -0.5, ill -0.75, keepsakes at
home +0.1 each (cap 0.6), routine up to +0.5 (baseline -0.2), monotony down to -0.5 (target 5
distinct things over 3 days), daily swing +/-0.3. Grief: remains -15, the driver -12, letter -8,
journal / drawing -6, meal / bags / note -3..-4, family photo +2; over 2 h onset and 72 h fade; a
quarter-strength reminder on re-entering, once per 24 h. Comforts: book 6, record 5, hot meal 5 (x2
at the table), wash 3 (softens grief still landing by 15 %), good sleep +2, bad sleep -3, first
visit +3, any find +1, collapse -10. Repeats halve; the memory halves every 24 h. Insomnia x0.7
sleep; oversleep +3 h and -15 energy. Cooking 55 % + 40 % x skill to not burn.

## Build notes
- Places (`Place` Area2D): home (is_home), each neighbour house, the street, the yard, and a small
  area round the car; HopeState tracks which you're in (indoors/outdoors, home) by body_entered/exited.
- Mood effects store absolute start hours and are delivered by `_delivered(effect, t)` (60 % over
  onset, the rest tapering over fade), so drift and effects integrate the same way awake or asleep.
- `ActionRunner.start(..., refusable)`: searching and forcing doors pass true; the stove too. Bush
  foraging asks `HopeState.refuses()` itself. Door forcing gets the focus penalty as extra injury chance.
- The family photo (house 1) and Ellie's drawing (house 3) are Examinables with a `keepsake`: Look /
  Take; a taken one hides (sprite included) and is saved. Placed keepsakes live under World/Keepsakes.
- The desaturation overlay is the HUD's first child, so it samples the world but not the panels.
- `IsoSprite2D` sprites live in VisualLayer, so anything freed at runtime (PlacedKeepsake) frees its
  sprite itself; the deferred reparent now skips nodes that already left the tree.
