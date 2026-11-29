# Slice 4a — Explore & Scavenge (part 1) — build plan

Design approved section by section on 2026-11-29. Decisions: `docs/decisions/2026-11-29-slice4-explore-scavenge.md`.
**Status: built 2026-11-29** (all tasks done; 83 headless checks pass; screenshots reviewed).

**4a design choices (user, 2026-11-29):** a new `ActionRunner` component for timed actions;
a two-way loot window (containers double as storage); a context menu for multi-action objects
(doors); the home fridge, first-aid kit and medicine cabinet all become roll-once `LootContainer`s
with fixed starting contents.

## Tasks (in order)

- [x] **Task 1: ActionRunner + `player.is_busy()`.** A timed, rooted, interruptible single action
  (`start(label, seconds, on_complete)`, `stop()`, `cancel()` on `damaged`/`knocked_out`). Every
  `ProcedureRunner.is_active` busy check moves to `is_busy()`.
  Skills: `godot-prompter:component-system`
- [x] **Task 2: Item weight + carry limit.** `ItemData.weight`; `Inventory.add_count`,
  `get_total_weight`, `get_speed_multiplier` (1.0 to 8 kg, linear to 0.35x at 16 kg); weights on
  every `.tres`; `player.gd` applies the slowdown.
  Skills: `godot-prompter:inventory-system`, `godot-prompter:resource-pattern`
- [x] **Task 3: Loot resources + new items.** `LootEntry`, `LootTable` (`guaranteed`, weighted
  `entries`, `rolls_min/max`, `empty_chance`, `roll()`); `ConsumableItem`, `KeyItem`; bottled
  water, crackers, canned beans; kitchen/bathroom/bedroom tables; item icons.
  Skills: `godot-prompter:resource-pattern`
- [x] **Task 4: LootContainer.** Timed first search, rolls once, saved contents, `take`/`store`,
  capacity. Replaces fridge/first-aid kit/medicine cabinet at home.
  Skills: `godot-prompter:component-system`, `godot-prompter:save-load`
- [x] **Task 5: Interactable actions + ContextMenu.** Optional `get_actions(player)`; 2+ actions
  open a PopupMenu at the mouse (group `"context_menu"`), range re-checked on choice.
  Skills: `godot-prompter:input-handling`, `godot-prompter:godot-ui`
- [x] **Task 6: Door.** LOCKED/CLOSED/OPEN/FORCED, Blocker collision, sprite swap, key use,
  forced entry with a 25% injury roll (glass cut -> bleeding, shoulder -> sprain), saved. The yard
  gate is an unlocked Door.
  Skills: `godot-prompter:component-system`, `godot-prompter:save-load`
- [x] **Task 7: HUD — ActionBar, LootWindow, weight readout.** Two-way transfer (inventory clicks
  store while the window is open); window closes on Esc or out of range.
  Skills: `godot-prompter:hud-system`, `godot-prompter:godot-ui`
- [x] **Task 8: Building-ready iso art scripts.** `IsoWalls` builds art from a `Walls` body's
  rectangle shapes; `IsoFloor`/`IsoWalls` project global logical positions (floors stay under
  World, which draws before VisualLayer, so no separate FloorLayer was needed).
  Skills: `godot-prompter:2d-essentials`, `godot-prompter:scene-organization`
- [x] **Task 9: World restructure.** `home.tscn` -> `scenes/world/world.tscn` + `world.gd`;
  `scenes/buildings/player_house.tscn`; yard with a gate; street (sidewalks, road, boundary,
  blocking car + fallen tree); `house_1/2/3.tscn` (unlocked / key under the mat / force only).
  Skills: `godot-prompter:scene-organization`
- [x] **Task 10: Art.** Generated iso sprites: door closed/open/broken, gate, fence, cupboard,
  wardrobe, doormat, plant pot, road, sidewalk, car, fallen tree.
  Skills: `godot-prompter:assets-pipeline`
- [x] **Task 11: Tests + screenshots.** Extend `tests/run_tests.gd` (search, interrupt, roll-once,
  take/store, weight slowdown, door key/force/save); update `tools/capture_screenshots.gd`;
  visual check in a real window.
  Skills: `godot-prompter:godot-testing`

## Assumed placeholder numbers (tune after playtest)
Carry limit 8 kg, floor 0.35x at 16 kg; search 4 s cupboard / 6 s wardrobe / 2 s doormat / 1.5 s at
home; force 10 s, unlock 1.5 s; force injury 25% (60% glass cut + 5 dmg, 40% shoulder sprain +
3 dmg); container capacity 8 slots.

## Known side effect
Save keys follow node paths, so saves from before this slice lose container/supply state (F1 for
a fresh game).
