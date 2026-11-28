extends "res://scripts/interactable.gd"

func interact(player: Node) -> void:
	var stats: Node = player.get_node("SurvivalStats")
	stats.restore_fatigue(100.0)
	TimeManager.sleep_to_morning()
