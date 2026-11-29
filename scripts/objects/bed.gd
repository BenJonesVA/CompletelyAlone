extends "res://scripts/interactable.gd"

## You sleep until rested (fatigue-driven), not to a fixed clock time, so a
## nap can't refill you for free and a midday sleep doesn't skip a whole day.
const MIN_SLEEP_HOURS := 1.0
const MAX_SLEEP_HOURS := 10.0
## Fatigue is "energy left": above this you just lie there awake.
const TOO_RESTED_TO_SLEEP := 75.0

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
	Notifier.send("You sleep for about %d hours." % roundi(hours))
	TimeManager.sleep(hours)
