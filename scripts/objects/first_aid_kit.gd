extends "res://scripts/interactable.gd"

const SKILL_NAME := "first_aid"
const BASE_SUCCESS_CHANCE := 0.45
const SKILL_SUCCESS_BONUS := 0.45
const HEALTH_RESTORE := 10.0
const MAX_USES := 5

@export var uses_remaining := MAX_USES

func _ready() -> void:
	add_to_group("saveable")
	TimeManager.morning_arrived.connect(_on_morning_arrived)

func get_save_data() -> Dictionary:
	return {"uses_remaining": uses_remaining}

func apply_save_data(data: Dictionary) -> void:
	uses_remaining = data.get("uses_remaining", uses_remaining)

func interact(player: Node) -> void:
	var stats: Node = player.get_node("SurvivalStats")
	if not stats.is_bleeding:
		Notifier.send("No bleeding to treat right now.")
		return
	if uses_remaining <= 0:
		Notifier.send("The first aid kit is empty.")
		return
	var skills: Node = player.get_node("Skills")
	var skill_level: float = skills.get_level(SKILL_NAME)
	var success_chance: float = BASE_SUCCESS_CHANCE + skill_level * SKILL_SUCCESS_BONUS
	var success: bool = randf() <= success_chance
	uses_remaining -= 1
	skills.gain_experience(SKILL_NAME, success)
	if success:
		stats.stop_bleeding()
		stats.restore_health(HEALTH_RESTORE)
		Notifier.send("You patch up the wound.")
	else:
		Notifier.send("The bandage didn't take. Still bleeding.")

func _on_morning_arrived(_day: int) -> void:
	uses_remaining = MAX_USES
