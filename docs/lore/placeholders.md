# Placeholder prose and names for Benjamin to review

Everything listed here was written or changed by the dev pass, not by Benjamin.
Replace freely; the files named are the only places each lives.

| What | File | Status |
|---|---|---|
| Mom's fridge note, now in Sam's own house (moved from House 1 on 2 Dec 2026). Text kept from the original; Sam's reply underneath ("Mom the phones are dead...") removed, "Stay here." added. | `resources/lore/home_fridge_note.tres` (lore id `home_fridge_note`, grief -4) | **Placeholder edit — review** |
| House 1's new fridge note: Karen to a neighbour "Dee", the family (photo: Lake Wallis) left for her mother's. Names Karen, Dee, Lily, Josh are new. | `resources/lore/house1_fridge_note.tres` (lore id `house1_note`, grief weight unchanged at -4) | **Placeholder prose — review** |
| Later survivor names (Ines, Rowan, Mei, Tomas, Leigh, Omar, Claire, Jules) and tints. Sam is first and fixed. | `scripts/life/survivors.gd` | **Placeholder names — swap when the list arrives** |
| Cause-of-death lines | `scripts/life/death_cause.gd` | Spec P0 copy; Benjamin may rewrite |
| Zone B Home doorstep Look lines: the packed bags ("Whoever packed them meant to come back for them."), the wilted bouquet, the "BACK SOON" cardboard sign. | `scenes/buildings/zone_b_home.tscn` (PackedBags, WiltedBouquet, BackSoonSign `examine_text`; no lore ids, no hope effect) | **Placeholder prose — review** |
| Wilted bouquet and Back-soon sign sprites (16x10 / 12x12), drawn in code. | `tools/make_story_props.gd` → `assets/sprites/iso/wilted_bouquet_iso.png`, `back_soon_sign_iso.png` | **Placeholder art — art director to replace** |
