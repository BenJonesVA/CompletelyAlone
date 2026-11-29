extends Node
class_name Discoveries

## What the player has found of other people's last days: every examined
## scene (by lore id) and every note, kept so notes can be reread.

signal discovered(lore_id: String)

var found: Array[String] = []
var notes: Array[LoreNote] = []

func _ready() -> void:
	add_to_group("saveable")

## Returns true the first time lore_id is found.
func record(lore_id: String, note: LoreNote = null) -> bool:
	if note != null and not notes.has(note):
		notes.append(note)
	if lore_id == "" or found.has(lore_id):
		return false
	found.append(lore_id)
	discovered.emit(lore_id)
	return true

func has_found(lore_id: String) -> bool:
	return found.has(lore_id)

func get_save_data() -> Dictionary:
	var note_paths: Array = []
	for note in notes:
		note_paths.append(note.resource_path)
	return {"found": found.duplicate(), "notes": note_paths}

func apply_save_data(data: Dictionary) -> void:
	found.clear()
	for id in data.get("found", []):
		found.append(String(id))
	notes.clear()
	for path in data.get("notes", []):
		if ResourceLoader.exists(path):
			notes.append(load(path))
		else:
			push_warning("Discoveries: dropping missing note %s from save." % path)
	discovered.emit("")
