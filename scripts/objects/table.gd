extends "res://scripts/interactable.gd"

## The kitchen table. Eating sitting down at it, instead of out of the can
## standing up, makes a meal feel like a meal (see ConsumableItem.comfort).

const SIT_MESSAGE := "You sit at the table for a moment. Eating here, it feels more like a meal."

func _ready() -> void:
	add_to_group("table")

func interact(_player: Player) -> void:
	Notifier.send(SIT_MESSAGE)
