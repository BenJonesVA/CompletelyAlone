extends "res://scripts/interactable.gd"

@export var hunger_restore := 40.0
@export var thirst_restore := 25.0
const MAX_USES := 5

@export var uses_remaining := MAX_USES

func _ready() -> void:
	TimeManager.morning_arrived.connect(_on_morning_arrived)

func interact(player: Node) -> void:
	if uses_remaining <= 0:
		Notifier.send("The fridge is empty.")
		return
	var stats: Node = player.get_node("SurvivalStats")
	stats.restore_hunger(hunger_restore)
	stats.restore_thirst(thirst_restore)
	uses_remaining -= 1
	Notifier.send("You eat and drink.")

func _on_morning_arrived(_day: int) -> void:
	uses_remaining = MAX_USES
