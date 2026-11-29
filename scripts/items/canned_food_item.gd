extends "res://scripts/items/item_data.gd"
class_name CannedFoodItem

@export var hunger_restore := 40.0
@export var thirst_restore := 25.0

func use(player: Node) -> bool:
	var stats: Node = player.get_node("SurvivalStats")
	stats.restore_hunger(hunger_restore)
	stats.restore_thirst(thirst_restore)
	Notifier.send("You eat and drink.")
	return true
