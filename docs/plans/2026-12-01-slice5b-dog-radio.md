# Slice 5b — Dog companion and radio — build plan

Decisions: `docs/decisions/2026-11-29-slice5-loneliness-hope.md`.
Owner cut on 2026-12-01, after the creative pass and the project-manager pass. 5a is already built (232 headless checks).

**Status: tasks 1-7 built (2026-12-02); awaiting the human play pass.** Headless suite: 353 checks, 0 failures (includes the pre-5b refactor checks).

## In

- Any of the three dogs (two street strays, the yard dog) can be tamed. One companion at a time. Taming a second is not offered.
- You offer real food from your own supply and stand still inside its notice range. The click that scares it, and the bite, still work until it trusts you. The yard dog only needs fewer calm feedings, not a different minigame and not a dice roll.
- It follows you. It does not fight. Near another dog it growls. A feral dog bites whichever of you is nearer. If it catches the companion, the companion can die.
- At night, if you are home, it sleeps beside the bed. Doors block sliding and there is no pathfinder, so it does not walk itself indoors. Left outside, it does not get that rest. Company is a small mood lift when it beds down, not a change to the hourly hope drift.
- Once a day you offer food. The first missed morning it hangs back. The next missed morning it is gone, back at its den, and harder to approach. No special kibble, no tricks.
- Losing it lands like the remains you already found: a heavy mood over days, the screen greying, one journal line.
- A house radio, tuned the way you play a record: you sit with it for about an hour. Most results are static or a thin music loop that comforts less than your own records. One result is a faint voice repeating the same few words. The first hearing is a big hope lift, then it wears off like every other comfort. You cannot answer.

## Out

Trust bars, names, a pet bed, a schedule, a buff that makes the dark street safe, a stomach meter, an attack order, carrying the dog, a shown health bar, a new injury system, a frequency scanner, batteries, a portable radio, a signal meter, a second message, visitors, dialogue, a second companion, new map regions, edits to `HopeState.get_drift`.

Refused: any command that sends the dog into a fight. The growl exists so the risk stays yours.

## Backlog (after 5b, not instead of it)

- Leave a lamp in the window overnight. Nobody comes. It only seeds the survivors story.
- If the dog dies, dig a marker in the yard. Coming back can bring a smaller grief wave. Taming another dog does not clear it.
- Days later the broadcast frays (a word drops out). You still only listen.

## Tasks

Dogs join the existing `saveable` group. 5b itself needs no `save_manager.gd` change; the pre-5b robustness work (H1, 2026-12-02) already reworked it, so new save data (last fed day, dead dog, radio) reads back through `SaveUtil` like everything else.

- [x] **Task 1: Trust and follow.** Extend `scripts/objects/wild_dog.gd`. `context_menu.gd` types its target as `Interactable`, and the dog is a `CharacterBody2D`, so untype that parameter. "Offer food" uses a non-rotten `ConsumableItem` with hunger, through `ActionRunner`, and the food leaves only when the action finishes. Scare and chase still work until it trusts you. Three calm feedings for a stray, two for the yard dog, then it follows and never bites you. A second dog cannot be offered to while one follows. Save trust and which dog.
- [x] **Task 2: Daily food.** On `TimeManager.morning_arrived`. One missed morning: it hangs back and will not follow until fed. The next missed morning: it clears companion, returns to `home_position`, and later feedings take more. A feed of a companion is immediate, and rotten food is refused. Save the last fed day.
- [x] **Task 3: Risk.** Near another living dog it growls (a line, not a new attack). A feral dog in `CHASE` bites whichever is nearer, you or the companion. Companion health 40, bites of 10. At 0 it is dead: collision off, body kept in the tree (do not `queue_free`), `HopeState.feel("dog_died", -20, 2.0, 96.0)` and one journal line. Save dead.
- [x] **Task 4: Home.** At night, if you are home, snap it beside the bed. It does not sleep in the yard. Bedding down calls a small `HopeState.feel`. Do not change `get_drift`.
- [x] **Task 5: Radio.** `scripts/objects/radio.gd` in the player house, same timed-action style as `scripts/objects/record_player.gd`. About an hour. Most results are static or a thin loop (`feel` about 2, repeat decay). One result is the voice: first time about 12, then the same decay, and `Discoveries` records it. No reply action.
- [x] **Task 6: Tests.** `test_companion` and `test_radio` in `tests/run_tests.gd`, before the save round trip. Old stray checks stay green.
- [x] **Task 7: Art and screenshots.** One radio sprite. No new dog art. Three frames in `tools/capture_screenshots.gd`: beside you, asleep by the bed, the radio. Then park the dogs again.

## Placeholder numbers (tune after playtest)

Calm feedings: 3 stray, 2 yard. Offer range: current detect range. Follow speed matches the player. Hang-back on the first missed morning. Leaves on the second. A returned dog needs 5 calm feedings. Leaving on its own: `feel("dog_left", -12, 2.0, 72.0)`. Killed: `feel("dog_died", -20, 2.0, 96.0)`. Health 40. Radio tune: 1 h. Static or loop: 2. Voice, first time: 12. One repeating sentence.

## Checks

- Offering food you do not have does nothing. Rotten food is refused.
- Scaring and biting still work before trust.
- After the calm feedings, that dog follows and the other two cannot be offered to.
- One missed morning hangs back. The next missed morning it is a street dog again and is harder.
- A nearer feral dog bites the companion, not you. Four bites kill it. Hope takes the heavy mood. The body stays.
- At night at home it is beside the bed. In the yard it is not.
- The voice lifts hope hard once, then less. There is no answer action.
- Trust, last-fed day, which dog, and a dead dog survive a save.

## When the human plays

After tasks 1–6 pass headless, and screenshots show the dog following, asleep by the bed, and the radio. The human judges whether taming feels like trust, whether the growl makes the street still yours, and whether the voice is faint rather than a quest. Feel and audio only.
