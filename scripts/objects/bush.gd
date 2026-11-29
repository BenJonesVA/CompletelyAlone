extends "res://scripts/interactable.gd"

const SKILL_NAME := "foraging"
const BASE_SUCCESS_CHANCE := 0.4
const SKILL_SUCCESS_BONUS := 0.5
const HUNGER_RESTORE_MIN := 12.0
const HUNGER_RESTORE_MAX := 18.0
const THORN_DAMAGE := 5.0
const THORN_CHANCE := 0.25
const MAX_USES := 3

@export var uses_remaining := MAX_USES

func _ready() -> void:
	add_to_group("saveable")
	TimeManager.morning_arrived.connect(_on_morning_arrived)

func get_save_data() -> Dictionary:
	return {"uses_remaining": uses_remaining}

func apply_save_data(data: Dictionary) -> void:
	uses_remaining = data.get("uses_remaining", uses_remaining)

func interact(player: Node) -> void:
	if uses_remaining <= 0:
		return
	var skills: Node = player.get_node("Skills")
	var stats: Node = player.get_node("SurvivalStats")
	var skill_level: float = skills.get_level(SKILL_NAME)
	var success_chance: float = BASE_SUCCESS_CHANCE + skill_level * SKILL_SUCCESS_BONUS
	var success: bool = randf() <= success_chance
	uses_remaining -= 1
	skills.gain_experience(SKILL_NAME, success)
	if success:
		stats.restore_hunger(randf_range(HUNGER_RESTORE_MIN, HUNGER_RESTORE_MAX))
		Notifier.send("You found something to eat.")
	elif randf() <= THORN_CHANCE:
		stats.damage_health(THORN_DAMAGE)
		Notifier.send("Thorns! That stung.")
	else:
		Notifier.send("Nothing useful in there.")

func _on_morning_arrived(_day: int) -> void:
	uses_remaining = MAX_USES
