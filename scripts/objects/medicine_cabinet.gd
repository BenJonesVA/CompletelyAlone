extends "res://scripts/interactable.gd"

const MAX_USES := 3
const FIND_CHANCE := 0.5

@export var possible_items: Array[ItemData] = []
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
		Notifier.send("You've already picked the cabinet clean.")
		return
	uses_remaining -= 1
	if possible_items.is_empty() or randf() > FIND_CHANCE:
		Notifier.send("You rummage through expired pills. Nothing useful.")
		return
	var item: ItemData = possible_items.pick_random()
	if player.get_node("Inventory").add_item(item):
		Notifier.send("You find: %s." % item.display_name)
	else:
		Notifier.send("Your inventory is full.")

func _on_morning_arrived(_day: int) -> void:
	uses_remaining = MAX_USES
