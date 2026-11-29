extends "res://scripts/interactable.gd"

## The mains water is still on -- the world ended only days ago. Unlimited
## for now; a future slice can have the pressure fail, or the water turn
## unsafe, as the infrastructure decays.

const THIRST_RESTORE := 35.0

func interact(player: Node) -> void:
	var stats: SurvivalStats = player.get_node("SurvivalStats")
	if stats.thirst >= SurvivalStats.MAX_VALUE - 1.0:
		Notifier.send("You're not thirsty.")
		return
	stats.restore_thirst(THIRST_RESTORE)
	Notifier.send("You drink from the tap. The water's still running, for now.")
