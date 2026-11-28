extends "res://scripts/interactable.gd"

@export var hunger_restore := 40.0
@export var thirst_restore := 25.0
@export var uses_remaining := 5

func interact(player: Node) -> void:
	if uses_remaining <= 0:
		return
	var stats: Node = player.get_node("SurvivalStats")
	stats.restore_hunger(hunger_restore)
	stats.restore_thirst(thirst_restore)
	uses_remaining -= 1
