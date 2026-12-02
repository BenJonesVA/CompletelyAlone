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
	for id in SaveUtil.get_array(data, "found"):
		if id is String:
			found.append(id)
	notes.clear()
	for path in SaveUtil.get_array(data, "notes"):
		var note := SaveUtil.load_resource(path, func(r): return r is LoreNote, "Discoveries")
		if note != null:
			notes.append(note)
	discovered.emit("")
