extends "res://scripts/interactable.gd"

## You sleep until rested (fatigue-driven), not to a fixed clock time, so a
## nap can't refill you for free and a midday sleep doesn't skip a whole day.
## Low hope disturbs sleep the way depression does: lying awake and waking
## too early, and at the very bottom sometimes sleeping far too long and
## waking groggy anyway.
const MIN_SLEEP_HOURS := 1.0
const MAX_SLEEP_HOURS := 10.0
## Fatigue is "energy left": above this you just lie there awake.
const TOO_RESTED_TO_SLEEP := 75.0

const INSOMNIA_HOURS_FACTOR := 0.7
const OVERSLEEP_EXTRA_HOURS := 3.0
const OVERSLEEP_GROGGY_FATIGUE := 15.0
## Hopeless: half the time you can't sleep, half the time you can't get up.
const HOPELESS_OVERSLEEP_CHANCE := 0.5
const GOOD_SLEEP_HOURS := 6.0
const GOOD_SLEEP_HOPE := 2.0
const BAD_SLEEP_HOPE := -3.0

## Tests set this to 0..1 to fix the oversleep roll; -1 rolls for real.
static var forced_roll := -1.0

func interact(player: Node) -> void:
	var injuries: InjuryState = player.get_node("InjuryState")
	if injuries.is_bleeding:
		Notifier.send("You can't sleep while you're bleeding. Stop the bleeding first.")
		return
	var stats: SurvivalStats = player.get_node("SurvivalStats")
	if stats.fatigue > TOO_RESTED_TO_SLEEP:
		Notifier.send("You lie down, but you're not tired enough to sleep.")
		return
	var hours: float = clamp(stats.hours_to_rest(), MIN_SLEEP_HOURS, MAX_SLEEP_HOURS)
	var hope: HopeState = player.get_node_or_null("HopeState")
	var stage: int = hope.stage() if hope != null else HopeState.Stage.STEADY
	var oversleep := false
	var insomnia := false
	if stage == HopeState.Stage.HOPELESS:
		var roll := forced_roll if forced_roll >= 0.0 else randf()
		oversleep = roll < HOPELESS_OVERSLEEP_CHANCE
		insomnia = not oversleep
	elif stage == HopeState.Stage.DESPONDENT:
		insomnia = true
	if insomnia:
		hours = maxf(hours * INSOMNIA_HOURS_FACTOR, MIN_SLEEP_HOURS)
		Notifier.send("You lie awake for a long time before sleep comes, and wake too early. About %d hours." % roundi(hours))
	elif oversleep:
		hours += OVERSLEEP_EXTRA_HOURS
		Notifier.send("You sleep for about %d hours and still can't make yourself get up." % roundi(hours))
	else:
		Notifier.send("You sleep for about %d hours." % roundi(hours))
	if hope != null:
		hope.note_slept_in_bed()
	TimeManager.sleep(hours)
	if oversleep:
		stats.restore_fatigue(-OVERSLEEP_GROGGY_FATIGUE)
		Notifier.send("You wake heavy and groggy.")
	if hope != null:
		if insomnia or oversleep:
			hope.feel("bad_sleep", BAD_SLEEP_HOPE, 0.5, 8.0)
		elif hours >= GOOD_SLEEP_HOURS:
			hope.feel("good_sleep", GOOD_SLEEP_HOPE, 0.5, 6.0)
