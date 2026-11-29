extends "res://scripts/interactable.gd"

## The mains water is still on -- the world ended only days ago. Unlimited
## for now; a future slice can have the pressure fail, or the water turn
## unsafe, as the infrastructure decays. Washing is a small comfort, and it
## takes a little of the edge off grief that hasn't finished landing.

const THIRST_RESTORE := 35.0
const WASH_MINUTES := 10.0
const WASH_COMFORT := 3.0
const WASH_GRIEF_SOFTEN := 0.15

func get_actions(player: Node) -> Array:
	return [
		{"label": "Drink", "callable": drink.bind(player)},
		{"label": "Wash", "callable": wash.bind(player)},
	]

func interact(player: Node) -> void:
	drink(player)

func drink(player: Node) -> void:
	var stats: SurvivalStats = player.get_node("SurvivalStats")
	if stats.thirst >= SurvivalStats.MAX_VALUE - 1.0:
		Notifier.send("You're not thirsty.")
		return
	stats.restore_thirst(THIRST_RESTORE)
	Notifier.send("You drink from the tap. The water's still running, for now.")

func wash(player: Node) -> bool:
	return player.get_node("ActionRunner").start("Washing up", WASH_MINUTES / 60.0 * TimeManager.SECONDS_PER_HOUR,
			_on_washed.bind(player))

func _on_washed(player: Node) -> void:
	Notifier.send("You scrub your face and hands until the water runs clear. It helps, a little.")
	var hope: HopeState = player.get_node_or_null("HopeState")
	if hope != null:
		hope.note_activity("wash")
		hope.soften_grief(WASH_GRIEF_SOFTEN)
		hope.feel("wash", WASH_COMFORT, 0.25, 3.0)
