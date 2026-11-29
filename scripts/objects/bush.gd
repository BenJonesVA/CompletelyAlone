extends "res://scripts/objects/scavenge_source.gd"

const SKILL_NAME := "foraging"
const BASE_SUCCESS_CHANCE := 0.4
const SKILL_SUCCESS_BONUS := 0.5
const THORN_DAMAGE := 5.0
const THORN_CHANCE := 0.25

@export var granted_item: ItemData

func interact(player: Node) -> void:
	if not take_use():
		Notifier.send("You've picked this bush bare. It'll take time to regrow.")
		return
	var skills: Skills = player.get_node("Skills")
	var success_chance: float = BASE_SUCCESS_CHANCE + skills.get_level(SKILL_NAME) * SKILL_SUCCESS_BONUS
	var success: bool = randf() <= success_chance
	skills.gain_experience(SKILL_NAME, success)
	if success:
		if player.get_node("Inventory").add_item(granted_item):
			Notifier.send("You found something to eat.")
		else:
			Notifier.send("Your inventory is full.")
	elif randf() <= THORN_CHANCE:
		player.get_node("SurvivalStats").damage_health(THORN_DAMAGE)
		Notifier.send("Thorns! That stung.")
	else:
		Notifier.send("Nothing useful in there.")
