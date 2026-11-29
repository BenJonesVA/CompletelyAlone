# Slice 3c — Injury/Illness depth — decisions

Final sub-slice of Slice 3 (3a Save/Load → 3b Inventory → **3c Injury/Illness**, this record).
Builds on the injury scope already locked in `2026-11-29-slice3-injury-inventory-save.md`
(illness deferred; injury types = bleeding/sprain/infection; dedicated per-type treatment;
scavengeable medicine + splint items; multi-step, real-first-aid-grounded procedure UI). This
record settles what that earlier pass left open: how the procedure actually plays moment-to-
moment, and how far "risk of worsening if untreated" goes.

| Decision | Choice | Why | Revisit when |
|---|---|---|---|
| Procedure pacing | Real-time — the world keeps running while a treatment procedure is open | User-directed: real-time risk over a safe paused menu | the risk proves too punishing in playtest |
| Mis-step handling | Clicking a step out of order fails the whole attempt: the item is consumed and a fresh attempt (new item + skill roll) is required | User-directed: consequential, game-like risk over a forgiving retry-in-place | failure rate feels too punishing after playtest |
| Skill role | Completing every step in the correct real-world order is necessary but not sufficient — the relevant skill (first_aid, etc.) still rolls for final success, same model as today's bandage | User-directed: skill investment keeps mattering even once you know the steps | — |
| Movement during procedure | Player is rooted in place for the duration | Standing still to treat mirrors real first aid and makes real-time risk meaningful | — |
| Interrupt on damage | Taking damage while mid-procedure cancels it immediately — progress is lost, but the item is NOT consumed (separate from a mis-step failure, which does consume it) | User-directed; being attacked is a different failure mode than doing the steps wrong | — |
| Escalation depth — infection | Untreated infection can escalate all the way to character death (sepsis-like) | User-directed: takes "risk of worsening if untreated" to its real conclusion; permadeath already exists as a pillar | — |
| Escalation depth — sprain | An untreated sprain can also worsen, not just bleeding→infection | User-directed, extends the worsening model to all three injury types | — |
| Sprain worsening model | **Assumed**: severity increases within the sprain state itself (worse movement penalty, longer required treatment/rest) rather than converting into a new injury type | Keeps injury types at exactly the three already locked; a real sprain worsening doesn't become a different named injury | playtest shows a distinct "severe sprain" state needs its own name/treatment step |

| Character screen | Project Zomboid-style body diagram (press C), click an injured region to treat it | User-directed, chosen over a plain text list | per-limb injury tracking is wanted |
| Body-region mapping | **Fixed** per injury type (bleeding/infection → right arm, sprain → right leg); head/torso/left limbs reserved | Injuries are still one flag per type, not per limb; per-limb tracking was never decided | a second wound of the same type on another limb matters |
| "Death" from infection | Reuses the existing `knocked_out` collapse (respawn at home with penalties, injuries cleared) | True permadeath + new-survivor continuity is a separate, unbuilt pillar | the permadeath/new-survivor slice is built |
| Treatment item model | One data-driven `TreatmentItem` script; bandage/elastic wrap/antiseptic are `.tres` instances with their own steps, odds and messages | Three subclasses would be identical code with different numbers | a treatment needs genuinely different logic |

## Open / deferred
- Exact step sequences per injury (bleeding = direct pressure steps, sprain = RICE steps,
  infection = antiseptic/medicine steps) — real-first-aid-grounded implementation detail, authored
  during the brainstorming/build pass, not a decision to litigate here.
- Medicine cabinet scavenge odds/uses, movement-speed penalty while sprained, and all
  escalation timers/chances (bleeding→infection, infection→death, sprain worsening) — **assumed**
  placeholder values, tuned after playtest, per the parent record's existing rule.
- Whether bleeding keeps its current boolean on/off model or gains severity levels — **assumed**
  boolean stays; the escalation chain (not a bleed-severity spectrum) is what carries the
  worsening-if-untreated requirement.
