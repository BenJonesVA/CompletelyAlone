extends "res://scripts/interactable.gd"
class_name Examinable

## A scene someone left behind: an unfinished meal, bags packed by the door,
## a body. Clicking it describes what you see in the journal (one line per
## line of examine_text). If it carries a note -- a letter, a journal, a
## photo -- that opens to read as well.

@export var lore_id := ""
@export_multiline var examine_text := ""
@export var note: LoreNote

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
