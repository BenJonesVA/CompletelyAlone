extends "res://scripts/interactable.gd"

const MAX_USES := 5

@export var granted_item: ItemData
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
		Notifier.send("The first aid kit is empty.")
		return
	var inventory: Node = player.get_node("Inventory")
	if inventory.add_item(granted_item):
		uses_remaining -= 1
		Notifier.send("You take a bandage.")
	else:
		Notifier.send("Your inventory is full.")

func _on_morning_arrived(_day: int) -> void:
	uses_remaining = MAX_USES
