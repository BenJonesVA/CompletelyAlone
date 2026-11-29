extends "res://scripts/objects/scavenge_source.gd"

@export var granted_item: ItemData

func interact(player: Node) -> void:
	if is_depleted():
		Notifier.send("The first aid kit is empty.")
		return
	if player.get_node("Inventory").add_item(granted_item):
		take_use()
		Notifier.send("You take a bandage.")
	else:
		Notifier.send("Your inventory is full.")
