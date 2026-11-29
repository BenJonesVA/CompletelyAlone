extends "res://scripts/items/item_data.gd"
class_name TreatmentItem

const SKILL_NAME := "first_aid"

@export var treats_injury: InjuryState.Injury = InjuryState.Injury.BLEEDING
## The real-world steps in their correct order. The procedure UI shuffles them.
@export var procedure_steps: Array[String] = []
## Real seconds each step takes to carry out. You're rooted and exposed the
## whole time, so a long procedure is a real risk with a dog nearby.
@export var step_seconds := 3.0
## Highest severity this item can help with; 0 means any. Ointment on the skin
## can't reach an infection that has spread into the blood.
@export var max_severity := 0
@export var too_severe_message := ""
@export var base_success_chance := 0.45
@export var skill_success_bonus := 0.45
@export var health_restore := 0.0
@export var success_message := ""
@export var failure_message := ""

func get_procedure_steps() -> Array[String]:
	return procedure_steps

## Why this item can't be used right now, or "" if it can.
func refusal_reason(injuries: InjuryState) -> String:
	if not injuries.needs_treatment(treats_injury):
		return "There's nothing to use the %s on right now." % display_name.to_lower()
	if max_severity > 0 and injuries.get_severity(treats_injury) > max_severity:
		return too_severe_message
	return ""

## Called once every step has been done in the right order. Doing the steps
## right isn't enough on its own -- skill still decides whether it works.
func resolve_procedure(player: Node) -> bool:
	var skills: Skills = player.get_node("Skills")
	var success_chance: float = base_success_chance + skills.get_level(SKILL_NAME) * skill_success_bonus
	var hope: HopeState = player.get_node_or_null("HopeState")
	if hope != null:
		success_chance += hope.get_skill_modifier()
	var success: bool = randf() <= success_chance
	skills.gain_experience(SKILL_NAME, success)
	if success:
		(player.get_node("InjuryState") as InjuryState).treat(treats_injury)
		if health_restore > 0.0:
			(player.get_node("SurvivalStats") as SurvivalStats).restore_health(health_restore)
		Notifier.send(success_message)
	else:
		Notifier.send(failure_message)
	return success
