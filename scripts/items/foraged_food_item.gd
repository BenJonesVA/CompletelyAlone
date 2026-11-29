extends "res://scripts/items/item_data.gd"
class_name ForagedFoodItem

@export var hunger_restore_min := 12.0
@export var hunger_restore_max := 18.0

func use(player: Node) -> bool:
	var stats: Node = player.get_node("SurvivalStats")
	stats.restore_hunger(randf_range(hunger_restore_min, hunger_restore_max))
	Notifier.send("You eat the foraged food.")
	return true
