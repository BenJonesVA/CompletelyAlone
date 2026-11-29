extends Node

## Autosave only -- no player-facing save/load controls, so a bad outcome
## can't be undone by reloading an earlier save. Any node in the "saveable"
## group is (de)serialized by calling its own get_save_data()/
## apply_save_data(); this script never needs to know what that data is,
## so new systems opt in later without changing this file.

## A var so the test suite can point it at a throwaway file.
var save_path := "user://save.json"
const AUTOSAVE_INTERVAL_SECONDS := 60.0

func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	var timer := Timer.new()
	timer.wait_time = AUTOSAVE_INTERVAL_SECONDS
	timer.autostart = true
	timer.timeout.connect(save_game)
	add_child(timer)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
		get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	# Debug-only: wipes the save and restarts fresh for testing. Gated to
	# debug builds -- there is deliberately no player-facing way to do this,
	# per the no-save-scumming design rule (this discards everything rather
	# than letting you undo one risky choice, so it doesn't defeat that rule).
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_F1:
		new_game()

func new_game() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	TimeManager.reset()
	print("[DEBUG] New game: save cleared, reloading scene.")
	get_tree().reload_current_scene()

func save_game() -> void:
	var nodes_data: Dictionary = {}
	for node in get_tree().get_nodes_in_group("saveable"):
		if node.has_method("get_save_data"):
			nodes_data[_key_for(node)] = node.get_save_data()
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager: could not open %s for writing." % save_path)
		return
	file.store_string(JSON.stringify({"version": 1, "nodes": nodes_data}))

func load_game() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		push_warning("SaveManager: could not open %s for reading." % save_path)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("nodes"):
		push_warning("SaveManager: save file is corrupt or unreadable, ignoring it.")
		return
	var nodes_data: Dictionary = parsed["nodes"]
	for node in get_tree().get_nodes_in_group("saveable"):
		if not node.has_method("apply_save_data"):
			continue
		var key := _key_for(node)
		if nodes_data.has(key):
			node.apply_save_data(nodes_data[key])

func _key_for(node: Node) -> String:
	var current_scene := get_tree().current_scene
	if current_scene != null and current_scene.is_ancestor_of(node):
		return str(current_scene.get_path_to(node))
	return node.name
