extends "res://scripts/items/item_data.gd"
class_name BandageItem

const SKILL_NAME := "first_aid"

@export var base_success_chance := 0.45
@export var skill_success_bonus := 0.45
@export var health_restore := 10.0

func use(player: Node) -> bool:
	var stats: Node = player.get_node("SurvivalStats")
	if not stats.is_bleeding:
		Notifier.send("No bleeding to treat right now.")
		return false
	var skills: Node = player.get_node("Skills")
	var skill_level: float = skills.get_level(SKILL_NAME)
	var success_chance: float = base_success_chance + skill_level * skill_success_bonus
	var success: bool = randf() <= success_chance
	skills.gain_experience(SKILL_NAME, success)
	if success:
		stats.stop_bleeding()
		stats.restore_health(health_restore)
		Notifier.send("You patch up the wound.")
	else:
		Notifier.send("The bandage didn't take. Still bleeding.")
	return true
