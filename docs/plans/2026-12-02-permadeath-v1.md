# Completely Alone — Death and Continue (Permadeath) v1

**Status:** approved design, ready to build.
**Date:** 2 December 2026 (America/New_York).
**Applies to:** `origin/wip/slice5b-dog-radio` at `26e540b` (Godot 4.7.2).
**Do not treat this file as part of the repo.** It lives at `/workspace/specs/permadeath-v1.md` and must not be committed.

Sources: Benjamin's scope (2 Dec: no win condition; continue as a new survivor in a different zone of the same world; first survivor is Sam; later names from a short list plus a slight tint; world persists, relationships reset, personal memory resets), Visual Style Guide v1 death/handoff storyboard, and the save/collapse/dog/radio code at `26e540b`.

There is still no win condition. A life ends. The world does not.

---

## 1. Player-facing flow

### 1.1 A life

The first survivor is **Sam**, starting at 07:00 on Day 1 in what is now Zone A (the existing street, yard, and four houses). The clock is the world's clock. It does not reset when a life ends.

Each later survivor gets the next unused name from the hand-written list in §6.3 and a slight coat tint. They wake in a room in a *different* zone from the one where the previous life ended, with a modest starter kit, default body and hope, and no memory of what Sam (or anyone before) learned. The world they walk into is the same one: looted cupboards stay looted, doors stay as they were, placed keepsakes stay where they were put, and the dead stay where they fell.

### 1.2 Collapse is not always death

Today every time health hits 0, `world.gd` `_recover_from_collapse()` teleports the player to `respawn_position`, clears injuries and illness, restores health, sleeps 8 hours, and drains hunger and thirst. That was a placeholder (see `docs/decisions/2026-11-29-realism-pass.md`). Both beats stay, because a first almost-death is how the player learns the stakes, and because the style guide already specifies a short non-fatal sequence.

**P0 rule (recommended):**

- The **first** time in a given life that health reaches 0, it is a **non-fatal collapse**, wherever it happens. Play the short end-screen (style guide: ~1.0 s fade to black, "Everything goes dark...", 1.5 s hold while the clock jumps 8 hours, 2 s fade in at the current life's home). Then run the existing recovery: clear injuries and illness, full health, 8 hours of `TimeManager.sleep`, hunger/thirst penalty, `HopeState.collapsed()` (−10 hope over 48 h). Drop the red `CriticalOverlay` wash in the same pass if the art work has not already.
- Every later time health reaches 0 in that life is **death**. The body stays where it fell. The life ends. The handoff in §1.3 runs.

This is the cheapest fair rule to test and to explain. Location- or cause-based exceptions (dying of severe infection in bed, surviving a bite at home) are P1.

While either sequence is playing, input is off except for the documented skip, and autosave is blocked.

### 1.3 Death and handoff (~10 s)

Follow Visual Style Guide v1, section "Collapse, death and handoff", in `scenes/ui/end_screen.tscn` (new). One CanvasLayer, layer 100. Total about 10 s to the new survivor. Any key skips to the next beat only after 3.2 s, once the epitaph text is on screen.

| Time | Screen | Text | Notes |
|---|---|---|---|
| 0.0–1.6 s | Input off. World greys (HopeOverlay desaturation and vignette to 1.0, iris closing on the player). HUD fades to 45%. | Journal: "Your legs give way." | Do not teleport yet. The body is still here. |
| 1.6–2.6 s | Fade to black, ease-in. | — | ColorRect alpha 0→1. |
| 2.6–6.6 s | Epitaph card on `#080A0C`. Name at 32 px at 2.6 s, rule, then lines at 3.2 s and 4.0 s (0.6 s fade each). All fade out 6.0–6.6 s. | `{Name}` / `Survived {N} days, {H} hours.` / `{cause}.` | Survival is `TimeManager.get_total_hours() - life.started_at_hours`. Cause from §5.4. Example: "Sam / Survived 3 days, 7 hours. / Fever. The wound was never clean." |
| 6.6–9.6 s | Black. Line fades in 0.8 s, holds 2 s. Hint at 8.6 s. | "Somewhere else, someone wakes up." / "Space to continue" | This is the continue. There is no "new world" choice in P0 (no title menu yet). |
| 9.6 s on | Fade in 2.5 s on the new survivor in the other zone. Hope shader starts at desaturation 0.8 and vignette 0.8, eases to baseline over 8 s. Camera snaps. | Name card `{NewName}` at 24 px at 1 s, out at 4 s. Journal: "A room you don't know." then "Somewhere in this town, someone didn't make it." | Swap spawn, reset the life, keep the clock. Commit the v2 save atomically at this swap, before input returns. |

There is no win screen, ever. After the handoff the player is simply someone else, still in the same town.

### 1.4 Finding the previous self (later, same run)

The previous survivor remains where they fell: a body sprite (`remains_floor_iso` or `remains_bed_iso` if they died on a bed), tinted `#C7D0E0`, with a faint cold PointLight2D so it can be found at night (light can wait for P1 if night lights are not in yet; the sprite must ship in P0).

Examine opens the normal `NotePanel` on a runtime `LoreNote`: "{Name}'s coat: a name stitched inside the collar," plus the last journal lines from that life. If that life heard the radio voice, the journal excerpt includes a line about it — the new person did not hear the voice, but they can learn that someone else did.

The body is also a `LootContainer` of that life's belongings (the inventory they were carrying). It can be looted like any other container. Several deaths can leave several bodies; none are despawned.

The first time a new survivor examines a previous self, hope takes a grief hit in the same family as the existing remains (`HopeState.GRIEF` is around −15 over 72 h). Use a unique lore id per body (`previous_self_<life_id>`) so it fires once per body per life, and add that id to the surrounding `Place.reminder_lore_ids` so walking back can remind them.

---

## 2. World vs survivor vs reset

### 2.1 Architecture decision

Keep **one autosave file** (`user://save.json`), still written through `SaveUtil` with atomic temp + `.bak`, version check, and `load_game()` results. Raise `SAVE_VERSION` to **2**.

Split the JSON into two partitions plus a bodies list:

- `world` — persists across lives. Applied first on load.
- `life` — the current survivor only. Replaced on death.
- `world.bodies` — first-class list of previous selves. These are spawned at runtime; they have no stable scene path, so they cannot live in the current `nodes` map.

`SaveManager` classifies each `saveable` as `world` or `life` (a method on the node, e.g. `save_partition() -> String`, with a default of `life` for player-owned components and `world` for world objects). It no longer dumps every saveable into a single `nodes` object.

Do not add a second file or a second slot. Autosave-only, no player save control, still stands. Debug F1 `new_game()` still wipes the whole file (the world, not "a new survivor in the same world").

### 2.2 Field partition (every field saved at `26e540b`)

Keys today are `current_scene.get_path_to(node)` for nodes under the scene, or `node.name` for autoloads (`TimeManager`). Those keys stay, and move into `world.nodes` or `life.nodes`.

| Saveable (typical key) | Field | Partition | On death handoff |
|---|---|---|---|
| **TimeManager** (`TimeManager`) | `day` | **world** | Unchanged. Clock keeps running. |
| | `time_of_day` | **world** | Unchanged. |
| **Player** (`World/Player`) | `position` | **life** | New spawn position in the other zone. Old position goes to the body. |
| **Inventory** (`World/Player/Inventory`) | `slots[]` (`path`, `count`, optional `age`, `since`) | **life** | Reset to the starter kit (§6.4). Old slots copied onto the body. |
| **SurvivalStats** (`World/Player/SurvivalStats`) | `hunger`, `thirst`, `fatigue`, `health` | **life** | Reset to `MAX_VALUE` (100). |
| **InjuryState** (`World/Player/InjuryState`) | `is_bleeding`, `bleed_timer`, `infection_severity`, `infection_treated`, `infection_recovery_hours`, `sprain_severity`, `sprain_treated`, `sprain_recovery_hours`, `hour_accumulator` | **life** | Clear all. |
| **IllnessState** (`World/Player/IllnessState`) | `severity`, `recovery_hours`, `pending_severity`, `incubation_hours`, `hour_accumulator` | **life** | Clear all. |
| **HopeState** (`World/Player/HopeState`) | `hope`, `effects`, `feel_counts`, `days`, `visited`, `day_swing`, `last_daylight_hour`, `reminders` | **life** | `clear_all()` / defaults (`START_HOPE` 60, empty effects). |
| **Skills** (`World/Player/Skills`) | `levels` | **life** (reset) | Clear. A new person does not inherit Sam's first-aid. Not named in the brief; this is the consistent reading of "personal memory." |
| **Discoveries** (`World/Player/Discoveries`) | `found` (lore ids, including `radio_voice`) | **life** (reset) | Clear. The new survivor has not found the notes or heard the voice. World objects remain; they can be discovered again, and grief can fire again for this person. |
| | `notes` (resource paths of found `LoreNote`s) | **life** (reset) | Clear. Finding a previous self adds *that* runtime note to this life's discoveries. |
| **LootContainer** (fridges, cabinets, boxes, …) | `searched`, `contents[]` (`path`, `count`, optional `age`, `since`) | **world** | Unchanged. Looted stays looted. Food keeps ageing with world time. |
| **Door** (front doors, yard gate, …) | `state` | **world** | Unchanged (open / closed / forced). |
| **ScavengeSource** (bushes, finite indoor supplies) | `uses_remaining` | **world** | Unchanged. Morning regrowth still ticks on the world clock. |
| **Examinable** (only those with a `keepsake`, so only they are saveable) | `taken` | **world** | Unchanged. A taken keepsake stays gone. |
| **Keepsakes** (`World/Keepsakes`) | `placed[]` (`path`, `x`, `y`) | **world** | Unchanged. Things set down stay in the world. Items still in the bag go to the body, not onto the floor. |
| **WildDog** (`World/WildDog`, `World/StrayDogA`, `World/StrayDogB`) | see §2.3 | split | see §2.3 |
| **Radio** | *(nothing saved on the node)* | — | Voice discovery lives in `Discoveries` (resets). Repeat decay lives in `HopeState.feel_counts` (resets). |
| **Rng** | *(not saved)* | — | Still not saved. |
| **Notifier / HUD journal** | *(not saved today)* | — | New **life** log, §2.4. |
| **Bodies** (new) | see §5 | **world** | Append the new remains, then spawn it. |

Nodes with no `get_save_data` at `26e540b` (stove, sink, bed, hazards, record player, radio, Place) stay unsaved. Places are scene data, not save data. The current life's home is stored on `life.home_place_id` (§6).

### 2.3 Dog fields (split)

A dog is a world creature with a relationship to the current person. One node, two partitions, saved together under the same scene-path key inside `world.nodes` (the node is in the world tree). On a **same-life load**, apply every field as today. On a **death handoff**, rewrite the relationship fields and keep the body/position fields.

| Field | Partition | On death, if this dog is **dead** | On death, if this dog is **alive** |
|---|---|---|---|
| `dead` | **world** | Stays true. Body stays. Never `queue_free`. | Stays false. |
| `health` | **world** | 0. | Restore to `tuning.health`. Wounds from the old fight are not this new person's problem. |
| `position` | **world** | Where it fell. | If it was `companion` at the moment of death, move it to a point near the previous self (~80 px, out of collision). Otherwise leave it (a dog that had already gone back to its den stays there). |
| `companion` | **reset** | false (already cleared by `_set_dead`) | false. It does not know the new person. |
| `calm_feedings` | **reset** | 0 | 0. Trust is earned again. |
| `hanging_back` | **reset** | false | false. |
| `returned` | **reset** | false | **false.** This is not "it left you"; it is a new person. Taming uses the normal 3 / 2 feedings, not the returned-dog 5. |
| `last_fed_day` | **reset** | 0 | 0. |
| `last_bedded_hours` | **reset** | unused | −1 / −INF. The bedding-down hope lift can happen again, for this person, once they have a companion. |
| `scare_timer`, `state` | **reset** (derived) | `DEAD` | Idle state (`REST`/`ROAM` from time of day). Not `FOLLOW`. |

If the companion and the player die in the same fight, both bodies stay where they fell. There is no living dog waiting at the previous self. A living companion waiting by the body is the beat; a dead companion beside them is a different, also valid, beat.

### 2.4 Life journal (new saveable)

The HUD feed is only the last 5 `Notifier` lines and is not saved. The remains note needs real last lines, including a radio-voice mention when that life heard it.

Add a small **life** saveable (a `Journal` component on the Player, or a list on a new `LifeState`):

```
entries: [{ "hours": float, "text": String }, ...]
```

Cap at 80 lines (drop oldest). Record `Notifier.send` text for this life (skip empty). Saved in `life.nodes`. Cleared on handoff after the snapshot in §5.2 is taken. Not shown in full in the HUD; the HUD stays a short feed.

---

## 3. Save layout v2 and migration from v1

### 3.1 v2 shape

```json
{
  "version": 2,
  "world": {
    "time": { "day": 4, "time_of_day": 14.25 },
    "nodes": {
      "World/House1/Fridge": { "searched": true, "contents": [] },
      "World/Yard/Gate": { "state": 1 },
      "World/Keepsakes": { "placed": [] },
      "World/WildDog": {
        "dead": false,
        "health": 40,
        "position": [120, 400],
        "companion": false,
        "calm_feedings": 0,
        "state": 1,
        "scare_timer": 0,
        "last_fed_day": 0,
        "hanging_back": false,
        "returned": false,
        "last_bedded_hours": -1
      }
    },
    "bodies": [
      {
        "id": 1,
        "name": "Sam",
        "tint": [0.275, 0.337, 0.478],
        "zone_id": "zone_a",
        "place_id": "street",
        "position": [200, 584],
        "on_bed": false,
        "started_at_hours": 31.0,
        "died_at_hours": 110.5,
        "cause_id": "infection",
        "cause_text": "Fever. The wound was never clean.",
        "heard_voice": true,
        "journal": [
          { "hours": 108.1, "text": "Under the static, faint, a woman's voice: \"...if anyone can hear this, you are not the only one...\" Then the same words again." },
          { "hours": 110.4, "text": "Your legs give way." }
        ],
        "inventory": [ { "path": "res://resources/items/....tres", "count": 1, "age": 0, "since": 0 } ],
        "looted": false
      }
    ]
  },
  "life": {
    "id": 2,
    "name": "Ines",
    "tint": [0.45, 0.38, 0.32],
    "zone_id": "zone_b",
    "home_place_id": "zone_b_home",
    "started_at_hours": 110.5,
    "collapses": 0,
    "nodes": {
      "World/Player": { "position": [2400, 112] },
      "World/Player/Inventory": { "slots": [ /* starter kit */ ] },
      "World/Player/SurvivalStats": { "hunger": 100, "thirst": 100, "fatigue": 100, "health": 100 },
      "World/Player/HopeState": { "hope": 60, "effects": [], "feel_counts": {}, "days": [], "visited": [], "day_swing": 0, "last_daylight_hour": 110.5, "reminders": {} },
      "World/Player/InjuryState": {},
      "World/Player/IllnessState": {},
      "World/Player/Skills": { "levels": {} },
      "World/Player/Discoveries": { "found": [], "notes": [] },
      "World/Player/Journal": { "entries": [] }
    }
  }
}
```

`world.time` is written from `TimeManager` even though the autoload is also a saveable; on load, apply `world.time` *first*, then `world.nodes`, then spawn bodies from `world.bodies`, then apply `life` (tint, name, home, nodes). That removes the implicit "TimeManager happens to be first in the group" dependency.

Missing keys still mean "keep defaults." `SaveUtil` tolerant readers stay in every `apply_save_data`. `_migrate()` walks one version at a time, as the comment in `save_manager.gd` already describes.

### 3.2 Migration v1 → v2

A v1 save is `{ "version": 1, "nodes": { "<key>": { ... } } }` with every field from the table in §2.2 in one map.

`_migrate` when `from_version < 2`:

1. Read `nodes` (tolerate a missing or non-dict `nodes` the same way `_parse_save` already does).
2. Build `world.time` from `nodes["TimeManager"]` if present, else `{ "day": 1, "time_of_day": 7.0 }`.
3. Move world keys (every LootContainer, Door, ScavengeSource, Examinable, Keepsakes, WildDog path) into `world.nodes`, fields unchanged. Dogs keep their relationship fields — this is a mid-life load, not a death.
4. Move life keys (Player, Inventory, SurvivalStats, InjuryState, IllnessState, HopeState, Skills, Discoveries) into `life.nodes`.
5. Set `life` to: `id: 1`, `name: "Sam"`, default Sam tint, `zone_id: "zone_a"`, `home_place_id: "home"`, `collapses: 0`, `started_at_hours: 7.0` (Day 1 morning; we do not know the real start). Survived time for a later epitaph is then `get_total_hours() - 7`.
6. `world.bodies = []`.
7. Drop the top-level `nodes` key. Set `version` to 2.

A v1 save is never a mid-death state: v1 collapse already recovered the player at home. Load it as Sam still alive, world as it was, and go on. The first health-to-zero after migration is a non-fatal collapse (`collapses == 0`).

Future-version handling is unchanged: refuse, leave the file alone, block autosave.

Existing tests that write raw `{ "version": 1, "nodes": ... }` must still pass *through migration*. New tests write v2. After this ships, the game only *writes* v2.

---

## 4. Zones

### 4.1 Recommendation: regions of one map, not separate scenes

Slice 4 already locked "one continuous seamless map (no zone transitions)," with each building a packed `.tscn` instanced into `world.tscn`, "ready for chunk streaming once the map grows past the street." Honor that.

**P0: add Zone B as a second neighborhood instanced into the same `world.tscn` (or spawned as a child packed scene from `world.gd`), placed east or west of the current street, joined by a short connecting road.** Open the existing street `Bounds` on that side. Reuse current floor, wall, and house tiles. Zone B can be smaller: one short street, two houses, and a spawn room that is the new life's home (`place_id` e.g. `zone_b_home`, `is_home` only for the *current* life — see below).

Why this is the cheapest option that works:

- Save keys stay stable. Both zones' containers, doors, and dogs stay in the tree, so `SaveManager` does not have to keep state for unloaded scenes.
- The new survivor is a spawn/teleport, not a scene change. They can later *walk* back to Zone A and find Sam. That walk is the game.
- Two small regions will not stress Godot 4.2D. Streaming can wait until a third zone or a larger map.
- A scene-per-zone design would force a rewrite of `_key_for` / `_apply` (unloaded nodes would vanish from the save, or need a third "offline world" blob) and would break the seamless-map pillar. It is the right call only if a zone becomes large enough to unload. That is not Dec 23.

If Zone B art is late, block it out with existing house scenes retinted or rearranged so the handoff has a real "room you don't know." Do not ship permadeath that respawns next door on the same street; "Somewhere else" would be a lie.

### 4.2 Zone ids and homes

| Zone | Contents at P0 | Default spawn |
|---|---|---|
| `zone_a` | Current world: player house, yard, street, House 1–3, yard dog, two strays, radio in the original house. | Sam's first bed, current `respawn_position` `(160, 112)`. |
| `zone_b` | New short street, two houses, new home interior, its own Place ids, its own (unlooted) containers. One optional stray is P1. | A bed in `zone_b_home`. |

`life.home_place_id` is the current survivor's home. Collapse recovery and "the dog sleeps beside your bed" use this, not a hard-coded `respawn_position`. The previous house stays in the world; it is no longer `is_home` for the new person. Implementation: don't bake `is_home` as a static export for post-Sam lives — set it at handoff (the spawn Place becomes home; Sam's `home` Place is cleared).

### 4.3 Zone selection on death

With two zones: spawn in the zone that is *not* the death zone. If somehow both are invalid, spawn in the other zone's home anyway.

With more zones later (P2): pick a zone that is not the death zone, preferring one with fewer bodies and an unused home spawn.

Never spawn the new survivor in the room with the body they just became.

---

## 5. Previous-self body entity

### 5.1 What it is

A runtime node (e.g. `PreviousSelf` / `Remains`), not a baked scene instance with a stable path. Spawned under a world holder, e.g. `World/Remains`. Each record in `world.bodies` is the source of truth; the node is reconstructed on load the same way `Keepsakes.spawn` rebuilds placed items.

It composes:

- Visual: floor or bed remains sprite, cold tint `#C7D0E0`, optional faint PointLight2D (P1).
- `Examinable`-like examine: opens `NotePanel` on a **runtime** `LoreNote` (not a `res://` path — `Discoveries` today only saves resource paths, so either allow a serialized inline note `{ title, body }` in this life's discoveries, or keep the note on the body and reopen from the body / a new "found remains" list). **Do not** require a `.tres` on disk per death.
- `LootContainer` of the saved `inventory`. Starts `searched: false` unless `looted` is already true. Contents age with world time via existing `Freshness`. After the player empties it (or leaves it searched), persist `looted` / remaining `inventory` back onto the body record whenever we save.
- Collision: a small examine/loot area. No movement blocker large enough to seal a doorway. If the death position is inside a collider or would block a door, nudge to the nearest free point in the same Place before committing the record.

### 5.2 What it contains (the record)

See the `world.bodies[]` object in §3.1. On death, before resetting the life:

1. Snapshot position (after the nudge), zone, place, `on_bed` (player is overlapping a Bed), cause (§5.4), `heard_voice` from `Discoveries.has_found("radio_voice")`.
2. Copy inventory slots (skip nulls) onto the record.
3. Copy the last journal entries, up to 8 lines, always including a voice line if `heard_voice` and one exists in the log; if the voice was heard but the line has already fallen out of the cap, append a short canned line: "There was a voice on the radio. The same words, over and over."
4. Build the examine note, for example:

   **Title:** `{Name}'s coat`

   **Body:** A name is stitched inside the collar: {Name}. They lasted {N} days, {H} hours. {cause_text}

   Then the journal excerpt, in italic or as quoted lines.

   If the bag is not yet empty, the examine can mention "their things are still with them." Once looted, that line goes.

5. Append the record, spawn the node, *then* reset the life.

### 5.3 How it is spawned

`RemainsHolder.apply_bodies(world.bodies)` clears existing children and spawns one node per record, at load and at handoff. Ids are monotonic integers (`life.id` of the life that ended). Never reuse an id in the same world file.

### 5.4 Cause of death

Compute once, at the moment health reaches 0, *before* any collapse/death cleanup. Priority (first match):

| Priority | Condition | `cause_id` | `cause_text` (plain, approved tone) |
|---|---|---|---|
| 1 | `IllnessState.severity >= SEVERE` or (`InjuryState.infection_severity` high and not treated) | `infection` | Fever. The wound was never clean. |
| 2 | `InjuryState.is_bleeding` | `bleeding` | The bleeding didn't stop. |
| 3 | `thirst <= 0` and `thirst` is as bad as or worse than hunger | `thirst` | The thirst won. |
| 4 | `hunger <= 0` | `hunger` | There was nothing left to eat. |
| 5 | Just bitten, or a dog is mid-attack on the player | `dog` | The dog was faster. |
| 6 | Else | `body` | The body had nothing left. |

Benjamin can rewrite any line; ship these as the P0 copy. Do not get more graphic than this.

### 5.5 Many bodies in one place

Do not despawn, cap, or merge bodies. If two would overlap, offset later ones in a tight ring (8–16 px) still inside the Place. If a room is packed (say 8+ in one Place), keep spawning with smaller offsets and, on examine of any of them, add one shared line: "Several people have died here." The pile *is* the story.

---

## 6. New-survivor spawn

### 6.1 Sequence (logic, during the black beats of the end screen)

1. Block autosave. Cancel any active procedure or action. Close loot/note/procedure UI.
2. Record the body (§5.2). Leave the old player sprite where it is until fade-to-black has finished.
3. Reset dog relationships (§2.3).
4. Pick the other zone and its home spawn. Set `life` metadata: next `id`, next name, tint, `zone_id`, `home_place_id`, `started_at_hours = TimeManager.get_total_hours()`, `collapses = 0`.
5. Reset life systems: stats, injuries, illness, hope, skills, discoveries, journal, inventory = starter kit. Move the Player node to the spawn. Update home Place flags. Apply tint to `player_iso`.
6. Atomically `save_game()` the new v2 file (world + new life + new body). If this write fails, keep autosave blocked and stay on the end screen with a quiet failure journal line rather than dropping the player into an unsaved mid-handoff.
7. Fade in as §1.3. Input returns after the fade starts. The 60 s autosave timer resumes.

### 6.2 "Option to continue"

P0: Space (or any key after 3.2 s) continues into the new life. There is no abandon-world prompt and no title menu yet. Closing the game during the end screen must not lose the death: write a "handoff pending" flag into the in-memory record and, ideally, a *pre-handoff* save once the body is recorded and before the fade-in (step 6 is the commit). See §7.1.

### 6.3 Names and tints

Reserved first name: **Sam**, default coat (current `player_iso` / style-guide coat `#46567A`).

Later names, in order, skip any already used in `world.bodies` and the current `life.name`:

`Ines, Rowan, Mei, Tomas, Leigh, Omar, Claire, Jules`

These are placeholders Benjamin can rewrite. When the list is exhausted, reuse from the start with a different tint; do not append "2". Never name a later survivor Sam.

Tints are a slight `modulate` on the player sprite (and on that life's remains, already `#C7D0E0` — keep remains cold and shared; the living tint is for the living). Suggested living tints (P0, adjustable):

| Name | RGB modulate |
|---|---|
| Sam | `(1, 1, 1)` (art as drawn) |
| Ines | `(1.05, 0.92, 0.88)` |
| Rowan | `(0.90, 0.98, 0.92)` |
| Mei | `(0.95, 0.93, 1.05)` |
| Tomas | `(1.05, 0.96, 0.82)` |
| Leigh | `(0.92, 0.94, 1.02)` |
| Omar | `(1.02, 0.94, 0.86)` |
| Claire | `(0.96, 0.98, 1.04)` |
| Jules | `(0.98, 0.90, 0.94)` |

### 6.4 Starter kit and a looted world

Zone A may already be stripped. Zone B is unlooted, which is the main reason two zones are required for Dec 23.

Still give every new life a small kit so a spawn in a bare room is not a two-day death sentence. P0 kit (tune after playtest): one canned/dry food, one water (or a filled bottle if that item exists; otherwise a non-perishable thirst item), one bandage. Empty remaining slots. No keys, no keepsakes, no medicine unless the bandage is the treatment item already in the game.

Sam's first life does **not** get this kit on a new world: Sam still starts with an empty bag and a stocked home fridge, as today.

---

## 7. Edge cases

### 7.1 Death during a save

Autosave every 60 s, and a quit-save, must not run during the sequence (`autosave_blocked` or a new `handoff_in_progress` flag).

Commit points:

- **A.** As fade-to-black completes: body recorded, old life still the current `life` *or* a `pending_handoff` object on disk. If we crash here, load should finish the handoff (idempotent: if the body id already exists, do not append a second).
- **B.** After the new life is applied, one successful atomic write. This is the steady state.

Never leave a playable Sam with health 0. On load, if `life.nodes` survival health is 0 and there is no pending handoff, run death (not collapse) if `collapses >= 1`, else collapse. Prefer not to persist health 0 at all.

A crash mid-write still falls back to `.bak` as today. The `.bak` may be the previous life; that is acceptable (one autosave old, same as now). After a successful B, both files are post-handoff.

### 7.2 Death in an interior

The body stays in that interior, at the (nudged) fall position, or on the bed if `on_bed`. The new survivor spawns in the other zone, never in that room. Doors stay as they were: a locked house with a body inside can be opened later the usual way. If they died during a forced-entry action, the door state is whatever it was when health hit 0 (action is cancelled, the force may not have finished).

### 7.3 The dog dies at the same time

If a companion `take_bite` and a player `damage_health` would both hit 0 in the same fight (or the same deferred frame), process both deaths. Both bodies stay. Do not try to move a dead dog to "wait" by the player. Hope's `dog_died` effect is on the dying life only; it dies with that hope state and does not carry to the new survivor. The new survivor can find both bodies; examining the dog still uses the existing "It doesn't move." line (no extra P0 copy required).

If only the player dies and the companion lives, the companion is moved near the body and trust is reset (§2.3).

### 7.4 A zone full of bodies

See §5.5. No despawn, no refusal to die, no "this zone is full" message beyond the shared examine line.

### 7.5 A save from the old non-permadeath collapse

v1 saves migrate as §3.2: the current character becomes Sam, mid-life, no bodies, `collapses = 0`. Stats, hope, dog trust, discoveries, inventory, and world loot stay as saved. The next health-to-zero is a non-fatal collapse (now with the short end-screen), not death. A collapse that *already happened* in that v1 session is already reflected in hope effects, position at home, etc.; do not invent a body for it.

### 7.6 Other

- **Death during `TimeManager.sleep`** (infection in bed): still deferred, as now. If this is a fatal death (not the first collapse), the body is on the bed (`on_bed: true`), and we do *not* run the 8-hour recovery sleep. The world's clock is not advanced by those 8 hours.
- **Death mid-loot or mid-procedure:** cancel, close UI, items already consumed stay consumed, items still in the container stay in the world or, if they were in the bag, go to the body.
- **Companion mid-follow / mid-sleep:** if alive, wake it and move it near the body; do not leave it snapped beside a now-empty bed in the old house.
- **Debug F1:** still a full world wipe, not a new survivor.

---

## 8. Tests to write

Headless, in `tests/run_tests.gd`, next to the existing save and collapse cases. Use a throwaway `save_path`. Prefer driving `SaveManager`, a remains holder, and a test helper that runs "fatal death" / "first collapse" without the real 10 s tweens (a `skip_presentation` or direct call to the handoff function).

**Migration and format**

- A v1 save with a representative `nodes` map (time, player position, inventory, hope, a searched container, a dead dog, a living companion, discoveries including `radio_voice`) migrates to v2, loads `LoadResult.OK`, and keeps those world/life values. `life.name == "Sam"`, `world.bodies` empty, `started_at_hours == 7`.
- A v1 save still written by the old tests in `test_save_robustness` loads through migration (update assertions that the *written* version is now 2 after a save, but v1 *input* still works).
- A v2 save round-trips world vs life: loot stays, hope does not leak across a handoff, time is unchanged across a handoff.
- Future version still refused; corrupt + `.bak` still works on v2.

**Collapse vs death**

- First health-to-zero in a life: recovery at `home_place_id`, 8 hours passed, no new body, `collapses == 1`, player is the same name.
- Second health-to-zero: one body record, player is a new name in the other zone, old inventory is on the body not in the bag, hope/stats/skills/discoveries are defaults, starter kit is present.
- First collapse during sleep still recovers (existing `test_sleep_can_kill` must be updated to expect collapse, not death, on the first time).
- Fatal death during sleep does not add the 8-hour recovery jump and sets `on_bed`.

**Bodies and journal**

- Body has the cause string matching the infection/bleed/thirst fixtures.
- Body inventory matches the pre-death bag; looting it persists `looted` / remaining contents across a save.
- If `radio_voice` was recorded, the remains note body mentions the voice even after discoveries reset.
- Two deaths produce two bodies at different positions (offset if the same point); neither is freed.
- Examining a previous self records a discovery for this life and applies a hope grief effect once, not twice.

**Dog**

- Living companion at death: `companion == false`, feedings 0, `returned == false`, position near the body, still not dead, persists across save.
- Dead companion at death: body stays at its death position, not moved; new life does not get a waiting dog.
- Both die in one fight: two remains (player body + dog already dead), trust N/A.

**Zones and spawn**

- Death in `zone_a` spawns in `zone_b` home, and the reverse.
- New `home_place_id` is the new house; collapse recovery after a first collapse in the new life goes there, not to Sam's bed.
- Starter kit is given to life 2+, not to a fresh Sam.

**Crash / mid-handoff**

- `save_game()` during the end screen is a no-op.
- Loading a file with `pending_handoff` (if implemented) or with health 0 and `collapses >= 1` completes exactly one body and one new life, then saves cleanly.
- Failed handoff write leaves autosave blocked.

**Existing suite**

- Keep the 353 checks green. Collapse tests that assume infinite recoveries need to perform a first collapse or to call recovery directly. Save tests that inspect top-level `nodes` must follow the v2 shape (or go through `load_game` only).

---

## 9. Dev task breakdown

Sizes: **S** ≤ half a day, **M** half to a day and a half, **L** two to three days. Build in this order; later tasks assume the earlier save shape.

### P0 — must ship for 23 December

| # | Size | Task |
|---|---|---|
| 1 | **M** | Save v2: partition world vs life, `save_partition()`, apply time then world then bodies then life, `_migrate` v1→v2, keep atomic write / `.bak` / load results. Update existing save tests so they still pass. |
| 2 | **S** | `life` metadata: id, name, tint, zone, home, started_at, collapses. Name list and sprite modulate. |
| 3 | **S** | Life journal: record Notifier lines, cap 80, save/load with the life, snapshot helper for remains. |
| 4 | **S** | Split first collapse vs death in `world.gd`. First collapse uses current recovery at `life.home_place_id` (not a hard-coded `respawn_position`). Hook cause detection. Existing collapse tests updated. |
| 5 | **M** | `PreviousSelf` / remains holder: spawn from `world.bodies`, examine note, loot container, save-back of loot, overlap offsets, sleep/interior positions, hope grief on first examine. |
| 6 | **M** | Handoff reset: copy bag to body, reset life systems, starter kit, dog wait/reset rules, other-zone spawn, home Place swap, atomic save before input returns. |
| 7 | **M** | `end_screen.tscn` for both the short collapse and the ~10 s death sequence (style guide timings, skip after 3.2 s, name card, journal lines). Block autosave while it plays. Presentation can be skipped in tests. |
| 8 | **L** | Zone B as a region of the same map: connecting road, short street, two houses, spawn home, Places, unlooted containers, open the old street bounds. Block out with existing tiles if new art is late. |
| 9 | **M** | Tests in §8, plus a playable pass on ben: die twice, walk back, loot Sam, confirm the dog wait or the dead dog, confirm a v1 save still loads. |

**P0 total: about 8–11 dev days** (one M is ~1 day, the L is ~2–3). Zone B is the long pole. Start 1–4 before or in parallel with Zone B layout, but do not merge death to `main` until 5–7 and 9 exist; a death system with nowhere else to wake up is not shippable.

### P1 — after P0, still welcome before the 23rd if ahead

| Size | Task |
|---|---|
| M | Cause- and place-aware death (severe infection in bed is fatal even if it is the "first" collapse; a later collapse *at home* from a bite can still be non-fatal). Only if the P0 rule feels too blunt in playtest. |
| S | Cold PointLight2D on remains; bed vs floor art. |
| S | Character screen: reread previous-self notes (inline notes, not just `res://` paths). |
| S | Signpost the connecting road so "walk back to Sam" is discoverable. |
| S | New-survivor first hope thought / slight shader settle polish if the end screen missed it. |

### P2 — after the 23rd

| Size | Task |
|---|---|
| L | A third zone, or streaming if the map has grown enough to justify separate scenes. |
| S | A list of the dead somewhere in the world (quiet, not a scoreboard). |
| S | Dog-waiting flavour (it was waiting for someone else) and a smaller grief wave if you bury or mark a dog (already a 5b backlog idea). |
| S | Seed `Rng` in the world save if runs need to be reproducible. |
| S | Title menu: continue this world vs wipe and start at Sam (F1 remains debug-only). |

---

## 10. Open questions for Benjamin

Only two, both block copy or rules rather than architecture.

1. **Collapse vs death.** The recommended P0 rule is: the first time in a life that health hits 0, you collapse and wake at your current home 8 hours later; every time after that is death, wherever you are. That keeps an almost-death beat and stops early dog bites from ending a first run instantly. If you would rather every health-to-zero be death, or only deaths away from home, say so before task 4 is built.

2. **The House 1 fridge note is already addressed to Sam** (`resources/lore/house1_fridge_note.tres`: Mum writing to Sam, and Sam leaving for St. Mary's). The playable first survivor is also Sam, but that note is in a neighbour's house, not the starting home. Should we move or rewrite that note so the starting house is clearly Sam's (recommended: move a version of it into the player's fridge and give House 1 a different name), or is playable Sam a different person from the Sam in that note?

Everything else above is a locked recommendation: one file with `world` / `life` / `bodies`, zones as regions of one map, skills and discoveries reset, starter kit for life 2+, no despawning bodies, clock keeps running.
