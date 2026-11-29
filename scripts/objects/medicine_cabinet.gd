extends "res://scripts/objects/scavenge_source.gd"

const FIND_CHANCE := 0.5

@export var possible_items: Array[ItemData] = []
## Relative odds for each entry in possible_items (same order). Missing
## entries count as 1.
@export var item_weights: Array[float] = []

func interact(player: Node) -> void:
	if not take_use():
		Notifier.send("You've already picked the cabinet clean.")
		return
	if possible_items.is_empty() or randf() > FIND_CHANCE:
		Notifier.send("You rummage through expired pills. Nothing useful.")
		return
	var item := _pick_item()
	if player.get_node("Inventory").add_item(item):
		Notifier.send("You find: %s." % item.display_name)
	else:
		Notifier.send("Your inventory is full.")

func _pick_item() -> ItemData:
	var weights: Array[float] = []
	var total := 0.0
	for i in possible_items.size():
		var w: float = item_weights[i] if i < item_weights.size() else 1.0
		weights.append(w)
		total += w
	var roll := randf() * total
	for i in possible_items.size():
		roll -= weights[i]
		if roll <= 0.0:
			return possible_items[i]
	return possible_items.back()
