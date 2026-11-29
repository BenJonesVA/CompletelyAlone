# Slice 4 — Explore & Scavenge — decisions

Chosen as the next slice because the realism pass made indoor supplies finite (~2 days of food in
the house) with nowhere else to go. Builds within the locked pillars: one continuous seamless map
(no zone transitions), a very recently abandoned world, the realism/risk tone, finite supplies, no
player save control, mouse-driven targeted interaction, and free (non-grid) iso positioning.

| Decision | Choice | Why | Revisit when |
|---|---|---|---|
| Slice size | A gate out of the yard onto one street with **3 neighbour houses** | Proves the explore → scavenge → return loop without a content glut | the loop is proven; next: the road toward countryside |
| Carry limit | **Weight + the existing 12 slots**; over the weight limit you're slowed (Zomboid-style) | Hauling home becomes a real trade-off | — |
| Search risk | Searching a container **takes real seconds** with a progress bar, rooted and interruptible, the same pattern as treatment steps | Reuses a proven mechanic; searching is exposure | noise/hearing system exists (then searching can make noise) |
| Loot model | Each container **rolls once** from a category table (kitchen, bathroom, bedroom, garage…) when first opened, then its contents are **fixed** and saved | What's in a cupboard doesn't change if you look again | — |
| Spoilage | **Fresh food spoils** over in-game days (fresh → stale → rotten); canned/dry food keeps | The end was days ago; fridges still hold fresh food, so eat it first | — |
| Illness | **Reopens** Slice 3's illness deferral **for food poisoning only**: eating spoiled food risks it; nausea/vomiting drain food and water for hours, dangerous through dehydration; treated with rest and fluids | Spoilage needs a real consequence; matches real food poisoning | another illness is wanted (cold, fever) — then generalise |
| Locked doors | Some houses are **locked**. Forcing entry takes time, is noisy and can injure you (glass cut → bleeding, shoulder); a **spare key** may be hidden nearby (under a mat, plant pot) | Realistic, and gives a choice between risky force and careful search | tools (crowbar) exist |
| Danger | **Roaming wild dogs** on the street, more active at night, **plus environmental hazards** | User chose more risk than the recommendation | — |
| Hazards | **Visible** on the map (broken glass, rotten floorboards); walking over one is a chance of injury (glass → bleeding, floorboards → sprain), going around is safe | Fair but punishing; plugs into existing injuries | — |
| Lore | **Rich environmental storytelling**: notes/journals/photos plus deliberately arranged scenes (an unfinished meal, packed bags by the door) | User chose the richer option; supports the discoverable-lore pillar | — |
| Remains | Human remains are **shown, and graphic** | User-directed (custom answer, over "implied, never shown"); everyone died of the disease days ago | before release: content rating / content warning |
| Split | **4a**: gate + street + 3 houses, timed search, loot tables, weight, locked doors/forced entry/keys. **4b**: spoilage + food poisoning, hazards, roaming night dogs, environmental story + remains | Each half playable and tested on its own; same approach as Slice 3 | — |

## Implementation facts decided here (not user decisions)
- **Map structure:** each neighbour house is its own `.tscn` (interior, containers, door), instanced
  into the world at a fixed logical position. The world stays one seamless scene for now; per-house
  scenes keep it ready for chunk streaming once the map grows past the street.
- **Saves:** container contents, door lock/forced state and found keys join the existing
  "saveable" group; SaveManager needs no changes.
- **The home's medicine cabinet** moves to the same roll-once loot model, for consistency.

## 4a design choices (user, 2026-11-29, during godot-brainstorming)
| Decision | Choice | Why |
|---|---|---|
| Timed actions | New `ActionRunner` component (search, unlock, force); `ProcedureRunner` stays treatment-only; `player.is_busy()` covers both | Each runner keeps one job; 4b hazards reuse it |
| Loot pickup | Two-way loot window: click to take, click your own items to store; containers double as storage | Weight makes choosing what to carry matter; gives storage at home |
| Door choices | Context menu at the mouse when an object has 2+ actions (`Interactable.get_actions`) | Mouse-driven pillar; no accidental forcing; reusable |
| Home supplies | Fridge, first-aid kit and medicine cabinet all become roll-once `LootContainer`s (fixed contents, 1.5 s search) | One consistent model |

Build plan: `docs/plans/2026-11-29-slice4a-explore-scavenge.md`. Built 2026-11-29: the main scene is
now `scenes/world/world.tscn`; buildings live in `scenes/buildings/`.

## 4b design choices (user, 2026-11-29, during godot-brainstorming)
| Decision | Choice | Why |
|---|---|---|
| Spoilage model | An `{age, since}` date on each stack; stage derived on demand; moving freezes the age; a powered fridge ages at 0.25x | No ticking, one number to save, works for containers and the bag alike |
| Illness home | New `IllnessState` component beside `InjuryState` | Future illnesses (cold, fever) join it; injuries stay injuries |
| Night dogs | Placed strays with a day/night enum FSM (REST/ROAM/CHASE/FLEE) | Nothing spawned to save; the street is never entirely safe |
| Lore delivery | `Examinable` action into the journal + a reading `NotePanel`; found notes saved and rereadable from the body screen | Long notes fit and can be reread |

Build plan: `docs/plans/2026-11-29-slice4b-explore-scavenge.md`.

## Open / deferred
- Exact weights, carry limit, search durations, loot tables, spoilage timings, forced-entry
  injury odds — **assumed** placeholders authored in the design/build pass, tuned after playtest.
- Noise/hearing system (searching or forcing entry drawing dogs) — deferred; forced entry is
  "noisy" in flavour text only until it exists.
- Remains art: placeholder pixel art in 4b; the final art direction is open.
