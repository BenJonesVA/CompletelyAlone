extends "res://scripts/items/item_data.gd"
class_name ConsumableItem

## Something you eat or drink in one go: water, crackers, a can of beans.
@export var hunger_restore := 0.0
@export var thirst_restore := 0.0
@export var use_message := "You eat it."

func use(player: Node) -> bool:
	var stats: SurvivalStats = player.get_node("SurvivalStats")
	if hunger_restore > 0.0:
		stats.restore_hunger(hunger_restore)
	if thirst_restore > 0.0:
		stats.restore_thirst(thirst_restore)
	Notifier.send(use_message)
	return true
