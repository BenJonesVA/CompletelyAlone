extends "res://scripts/interactable.gd"
class_name Examinable

## A scene someone left behind: an unfinished meal, bags packed by the door,
## a body. Clicking it describes what you see in the journal (one line per
## line of examine_text). If it carries a note -- a letter, a journal, a
## photo -- that opens to read as well. One that carries a keepsake (a
## family photo, a child's drawing) can also be taken; once taken it's gone
## from here for good.

@export var lore_id := ""
@export_multiline var examine_text := ""
@export var note: LoreNote
@export var keepsake: KeepsakeItem

var taken := false
## IsoSprite2D reparents itself into VisualLayer, so keep hold of it.
var _sprite: Node

func _ready() -> void:
	_sprite = get_node_or_null("Sprite2D")
	if keepsake != null:
		add_to_group("saveable")

func get_actions(player: Node) -> Array:
	if keepsake == null or taken:
		return []
	return [
		{"label": "Look", "callable": interact.bind(player)},
		{"label": "Take the %s" % keepsake.display_name.to_lower(), "callable": take.bind(player)},
	]

func interact(player: Node) -> void:
	for line in examine_text.split("\n", false):
		Notifier.send(line)
	var discoveries: Discoveries = player.get_node_or_null("Discoveries")
	if discoveries != null:
		discoveries.record(lore_id, note)
	if note != null:
		var panel := get_tree().get_first_node_in_group("note_panel")
		if panel != null:
			panel.open(note)

func take(player: Node) -> bool:
	if keepsake == null or taken:
		return false
	if not player.get_node("Inventory").add_item(keepsake):
		Notifier.send("There's no room in your bag.")
		return false
	var discoveries: Discoveries = player.get_node_or_null("Discoveries")
	if discoveries != null:
		discoveries.record(lore_id, note)
	Notifier.send("You take the %s. You couldn't leave it here." % keepsake.display_name.to_lower())
	_set_taken(true)
	return true

func _set_taken(value: bool) -> void:
	taken = value
	visible = not value
	if is_instance_valid(_sprite):
		_sprite.visible = not value
	for child in get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", value)

func get_save_data() -> Dictionary:
	return {"taken": taken}

func apply_save_data(data: Dictionary) -> void:
	_set_taken(SaveUtil.get_bool(data, "taken", false))
