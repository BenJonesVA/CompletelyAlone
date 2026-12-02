extends Node
class_name Skills

signal skill_changed(skill_name: String, level: float)

const MAX_LEVEL := 1.0
const XP_PER_SUCCESS := 0.08
const XP_PER_FAILURE := 0.03

var levels: Dictionary = {}

func _ready() -> void:
	add_to_group("saveable")

func get_save_data() -> Dictionary:
	return {"levels": levels.duplicate()}

func apply_save_data(data: Dictionary) -> void:
	levels = {}
	var saved := SaveUtil.get_dict(data, "levels")
	for skill_name in saved:
		if saved[skill_name] is float or saved[skill_name] is int:
			levels[skill_name] = saved[skill_name]
	for skill_name in levels.keys():
		skill_changed.emit(skill_name, levels[skill_name])

func get_level(skill_name: String) -> float:
	return levels.get(skill_name, 0.0)

func gain_experience(skill_name: String, success: bool) -> void:
	var amount := XP_PER_SUCCESS if success else XP_PER_FAILURE
	var level: float = clamp(get_level(skill_name) + amount, 0.0, MAX_LEVEL)
	levels[skill_name] = level
	skill_changed.emit(skill_name, level)
