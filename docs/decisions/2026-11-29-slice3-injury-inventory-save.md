# Slice 3 — Injury/Illness, Inventory, and Save/Load — decisions

Originally scoped as "injury/illness depth" per the design pillars doc. During grilling this
grew into four interdependent pieces, which is why it is being **split into ordered sub-slices**
rather than built as one pass.

| Decision | Choice | Why | Revisit when |
|---|---|---|---|
| Illness scope | Injuries only this slice; disease/illness deferred | Keeps the slice to wound types the game already causes (bite, thorns, flee) | a cold/food-poisoning/hygiene illness is wanted |
| Injury types | Bleeding wound, sprain, infection | Covers existing damage sources (dog bite, thorns) plus a worsening consequence | a new damage source needs its own injury type |
| Worsening model | Untreated injuries have a rolling chance to escalate (e.g. bleeding → infection) | Matches the design doc's "risk of worsening if untreated" directly; rewards prompt treatment | escalation chances need tuning after playtest |
| Sprain cause | A chance while fleeing a scared-off wild dog | Reuses an existing encounter instead of a new hazard | a dedicated environmental hazard is wanted later |
| Treatment model | Dedicated treatment per injury type, not one generic kit | User-directed: each injury should have its own real-world-grounded treatment | — |
| Infection cure | A scavengeable medicine item (inventory-based) | User-directed, pairs with the inventory sub-slice | — |
| Sprain cure | A dedicated brace/wrap action requiring a carried splint item | User-directed; distinct from first-aid-kit bandaging | — |
| Medicine source | A new scavenge object (medicine cabinet), chance-based like foraging | Consistent with the existing foraging/first-aid skill-check pattern | — |
| Realism/education | Treatment should mirror real first aid (direct pressure for bleeding, RICE for sprains, real infection signs, antiseptic use) | **User-directed**: "should educate the player as much as entertain" | — |
| Realism depth | Multi-step interactive procedure (click through real steps in order), not single-click | User-directed, to actually teach the procedure rather than just flavor text | the UI proves too slow/fiddly in playtest |
| Inventory | A real slotted inventory system, not a bare item counter | User-directed | — |
| Retrofit scope | Every existing interactable (fridge, foraging, first aid kit) becomes inventory-based too | User-directed: consistency over minimal diff | — |
| Persistence | Add a save/load system now, covering the whole game state (survival stats, skills, time of day, inventory, injuries) | User-directed; a partial save that forgets hunger/skills but remembers items would feel broken | — |
| **Build order** | **Split into three ordered sub-slices**, each playtested before the next starts: **3a Save/Load** (foundation) → **3b Inventory** (new systems need saving too) → **3c Injury/Illness + medical-procedure UI** (the original ask, now sitting on both) | User-directed, after the scope-growth check-in; keeps each piece independently verifiable instead of one large untested pass | — |

## Open / deferred
- Disease/illness (cold, food poisoning, hygiene-driven sickness) — deferred to a later slice.
- Save format (JSON vs Resource serialization vs ConfigFile), save-slot count, and the
  inventory's slot/stacking model are implementation facts, decided during each sub-slice's own
  design pass (`save-load` / `inventory-system` skills), not re-litigated here.
- Exact escalation chances/timers (e.g. how long untreated bleeding takes to risk infection) are
  **assumed** placeholder values to be tuned after playtest.
