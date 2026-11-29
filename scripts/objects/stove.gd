extends "res://scripts/interactable.gd"

## Your own stove: the power's still on at home. A hot meal is the most
## ordinary thing in the world, which is why it matters now. Cooking is a
## learn-by-doing skill -- at first you burn things -- and like any effort
## it's something low hope can stop you starting.

const SKILL_NAME := "cooking"
const BASE_SUCCESS_CHANCE := 0.55
const SKILL_SUCCESS_BONUS := 0.4

@export var recipes: Array[Recipe] = []

## Tests set this to 0..1 to fix the burn roll; -1 rolls for real.
static var forced_roll := -1.0

func get_actions(player: Node) -> Array:
	var actions: Array = []
	var inventory: Inventory = player.get_node("Inventory")
	for recipe in recipes:
		if _can_make(recipe, inventory):
			actions.append({"label": recipe.display_name, "callable": cook.bind(recipe, player)})
	if actions.is_empty():
		actions.append({"label": "Nothing to cook", "callable": func(): Notifier.send("You've nothing here you could cook.")})
	return actions

func _can_make(recipe: Recipe, inventory: Inventory) -> bool:
	for item in recipe.inputs:
		if not inventory.has_item(item):
			return false
	return true

func cook(recipe: Recipe, player: Node) -> bool:
	if not _can_make(recipe, player.get_node("Inventory")):
		return false
	return player.get_node("ActionRunner").start("Cooking %s" % recipe.output.display_name.to_lower(),
			recipe.minutes / 60.0 * TimeManager.SECONDS_PER_HOUR, _on_cooked.bind(recipe, player), true)

func _on_cooked(recipe: Recipe, player: Node) -> void:
	var inventory: Inventory = player.get_node("Inventory")
	if not _can_make(recipe, inventory):
		Notifier.send("You're missing something you needed.")
		return
	# Heat doesn't save food that's already gone off: the meal is as far
	# gone as the worst thing that went into it.
	var worst := Freshness.Stage.FRESH
	for item in recipe.inputs:
		worst = maxi(worst, inventory.take_one(item))
	var skills: Skills = player.get_node("Skills")
	var hope: HopeState = player.get_node_or_null("HopeState")
	var chance := BASE_SUCCESS_CHANCE + skills.get_level(SKILL_NAME) * SKILL_SUCCESS_BONUS
	if hope != null:
		chance += hope.get_skill_modifier()
		hope.note_activity("cook")
	var roll := forced_roll if forced_roll >= 0.0 else randf()
	var success := roll <= chance
	skills.gain_experience(SKILL_NAME, success)
	var made: ItemData = recipe.output if success else recipe.burnt_output
	Notifier.send(recipe.success_message if success else recipe.burnt_message)
	if not inventory.add_item(made, 1, _age_for(made, worst)):
		Notifier.send("Your bag is full. You eat it standing at the stove.")
		made.use(player, worst)

func _age_for(item: ItemData, stage: int) -> float:
	match stage:
		Freshness.Stage.STALE:
			return item.stale_after_hours
		Freshness.Stage.ROTTEN:
			return item.rotten_after_hours
	return 0.0
