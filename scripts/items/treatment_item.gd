extends "res://scripts/items/item_data.gd"
class_name TreatmentItem

const SKILL_NAME := "first_aid"

## "bleeding", "sprain" or "infection" -- must match InjuryState.treat().
@export var treats_injury := ""
## The real-world steps in their correct order. The procedure UI shuffles them.
@export var procedure_steps: Array[String] = []
@export var base_success_chance := 0.45
@export var skill_success_bonus := 0.45
@export var health_restore := 0.0
@export var success_message := ""
@export var failure_message := ""

func get_procedure_steps() -> Array[String]:
	return procedure_steps

## Called once every step has been done in the right order. Doing the steps
## right isn't enough on its own -- skill still decides whether it works.
func resolve_procedure(player: Node) -> bool:
	var skills: Node = player.get_node("Skills")
	var success_chance: float = base_success_chance + skills.get_level(SKILL_NAME) * skill_success_bonus
	var success: bool = randf() <= success_chance
	skills.gain_experience(SKILL_NAME, success)
	if success:
		player.get_node("InjuryState").treat(treats_injury)
		if health_restore > 0.0:
			player.get_node("SurvivalStats").restore_health(health_restore)
		Notifier.send(success_message)
	else:
		Notifier.send(failure_message)
	return success
