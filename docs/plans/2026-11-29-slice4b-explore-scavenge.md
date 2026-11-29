# Slice 4b — Explore & Scavenge (part 2) — build plan

Design approved section by section on 2026-11-29. Decisions: `docs/decisions/2026-11-29-slice4-explore-scavenge.md`.
**Status: built 2026-11-29** (all tasks done; 135 headless checks pass; screenshots reviewed).

**4b design choices (user, 2026-11-29):** spoilage is an `{age, since}` date on each stack (no
ticking; a powered fridge ages at 0.25x); food poisoning lives in a new `IllnessState` component;
night dogs are placed strays with a day/night enum FSM (REST/ROAM/CHASE/FLEE); lore uses an
`Examinable` action plus a reading `NotePanel`, with found notes saved and rereadable.

## Tasks (in order)

- [x] **Task 1: Freshness.** `ItemData.stale_after_hours/rotten_after_hours`; a static `Freshness`
  helper (stage, current age, freeze on move); stacks and container entries carry `age`/`since`;
  merge only at the same stage, keeping the older age; `LootContainer.spoil_rate`; loot rolls start
  fresh food 48–120 h old (home fridge 24–48 h); saved.
  Skills: `godot-prompter:inventory-system`, `godot-prompter:resource-pattern`, `godot-prompter:save-load`
- [x] **Task 2: Fresh food + eating by stage.** Milk, bread, apples, sliced ham; berries spoil;
  `use(player, stage)` with 1.0 / 0.7 / 0.4 nutrition and 0 / 10% / 60% poisoning; click-again
  warning for rotten food; stage tint + tooltip in inventory and loot window.
  Skills: `godot-prompter:resource-pattern`, `godot-prompter:hud-system`
- [x] **Task 3: IllnessState.** Food poisoning: incubation, mild/moderate/severe, hourly drain and
  vomiting, rest-and-fluids recovery, worsening when dehydrated, blocks healing, 0.85x speed, sleep
  simulation, cleared by collapse, saved; HUD condition line + torso on the body diagram.
  Skills: `godot-prompter:component-system`, `godot-prompter:save-load`
- [x] **Task 4: Hazards.** `Hazard` Area2D (GLASS -> bleeding, FLOORBOARDS -> sprain), forced-roll
  hook for tests, 1 s cooldown; placed on the street and in houses.
  Skills: `godot-prompter:physics-system`, `godot-prompter:component-system`
- [x] **Task 5: Dogs FSM.** `wild_dog.gd` -> enum REST/ROAM/CHASE/FLEE, `nocturnal`, `roam_rect`,
  day/night detect ranges; two street strays; yard dog unchanged in behaviour.
  Skills: `godot-prompter:state-machine`, `godot-prompter:ai-navigation`
- [x] **Task 6: Lore.** `LoreNote` resource, `Examinable`, `Discoveries` component, HUD `NotePanel`,
  notes list on the character screen; written content for the street and all three houses.
  Skills: `godot-prompter:resource-pattern`, `godot-prompter:godot-ui`, `godot-prompter:save-load`
- [x] **Task 7: Art.** Food icons, hazard decals, stray dog, story props, remains (placeholder).
  Skills: `godot-prompter:assets-pipeline`
- [x] **Task 8: Tests + screenshots.**
  Skills: `godot-prompter:godot-testing`

## Assumed placeholder numbers (tune after playtest)
Stale/rotten hours: milk 24/72, ham 36/96, bread 72/168, apples 168/336, berries 48/120. Home
fridge 0.25x; neighbour loot starts 48–120 h old, home fridge 24–48 h. Nutrition 0.7 stale / 0.4
rotten; poisoning 10% / 60%. Illness: incubation 2–6 h, 12/24/36 h, 4 food + 6 water per hour,
vomiting 15/25/35% per hour (-15 food, -10 water), recovery only at thirst >= 40 (x2 asleep),
worsens 20%/h below 20 thirst, 0.85x speed. Glass 35% (bleed + 4), floorboards 30% (sprain + 5).
Dogs detect 50 day / 160 night.

## Build notes
- `CannedFoodItem` and `ForagedFoodItem` folded into `ConsumableItem` (one eating path for every
  food, with stage-scaled nutrition and the poisoning roll). Foraged food is now "Wild Berries".
- `ItemData.use()` gained a `stage` argument; `ItemSlot` builds the slot button for both the
  inventory and the loot window (stage tint + tooltip).
- Flat decals (glass, floorboards, notes, the doormat) use `IsoSprite2D.flat`: they stay under
  World and draw with the floors.
- The yard dog now gives up a chase at 1.5x its detection range instead of the instant you step
  out of it. It also notices you one frame before it can bite.
- Lore content: brick house (meal, fridge note, photo, glass), blue house (packed bags, journal
  that points to the key under the mat, remains in bed), cream house (remains in the bathroom,
  Walter's letter, Ellie's drawing, two rotten floorboard patches), street (driver in the car,
  glass on the road), two strays with dens at either end.

## Known side effect
Food in saves from before this slice loads as fresh.
