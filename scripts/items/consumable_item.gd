extends "res://scripts/items/item_data.gd"
class_name ConsumableItem

## Something you eat or drink in one go: water, crackers, a can of beans, an
## apple. Food that has gone off gives less and can make you ill (see
## Freshness and IllnessState).

@export var hunger_restore := 0.0
## Plus or minus this much hunger, for food that varies (a handful of berries).
@export var hunger_variance := 0.0
@export var thirst_restore := 0.0
@export var use_message := "You eat it."
## A hot meal is more than calories. Eaten sitting at a table it counts
## double (see HopeState).
@export var comfort := 0.0

const STALE_MESSAGE := "It's stale, but it goes down."
const ROTTEN_MESSAGE := "It tastes foul. You force it down."
const ROTTEN_SEVERE_CHANCE := 0.5
const TABLE_COMFORT_FACTOR := 2.0
const NO_APPETITE_MESSAGE := "You pick at it. You're not hungry, not really."

## Tests set this to 0..1 to fix the food-poisoning roll; -1 rolls for real.
static var forced_roll := -1.0

func use(player: Node, stage: int = 0) -> bool:
	var stats: SurvivalStats = player.get_node("SurvivalStats")
	var illness: IllnessState = player.get_node_or_null("IllnessState")
	if illness != null and illness.vomits_on_eating():
		Notifier.send("You can't keep it down.")
		return true
	var factor: float = Freshness.NUTRITION_FACTOR[stage]
	var hope: HopeState = player.get_node_or_null("HopeState")
	var hunger := hunger_restore + randf_range(-hunger_variance, hunger_variance)
	if hunger > 0.0:
		var appetite := hope.get_appetite_factor() if hope != null else 1.0
		if appetite < 1.0:
			Notifier.send(NO_APPETITE_MESSAGE)
		stats.restore_hunger(hunger * factor * appetite)
	if thirst_restore > 0.0:
		stats.restore_thirst(thirst_restore * factor)
	match stage:
		Freshness.Stage.STALE:
			Notifier.send(STALE_MESSAGE)
		Freshness.Stage.ROTTEN:
			Notifier.send(ROTTEN_MESSAGE)
		_:
			Notifier.send(use_message)
	if hope != null:
		hope.note_meal(self)
		if comfort > 0.0 and stage != Freshness.Stage.ROTTEN:
			var at_table := hope.is_at_table()
			hope.feel("meal_hot", comfort * (TABLE_COMFORT_FACTOR if at_table else 1.0) * factor, 0.5, 4.0)
	var roll := forced_roll if forced_roll >= 0.0 else randf()
	if illness != null and roll < Freshness.POISON_CHANCE[stage]:
		var severity := IllnessState.Severity.MILD
		if stage == Freshness.Stage.ROTTEN:
			severity = IllnessState.Severity.SEVERE if randf() < ROTTEN_SEVERE_CHANCE else IllnessState.Severity.MODERATE
		illness.contract(severity)
	return true
