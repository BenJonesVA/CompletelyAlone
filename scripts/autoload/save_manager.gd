extends Node

## Autosave only -- no player-facing save/load controls, so a bad outcome
## can't be undone by reloading an earlier save. Any node in the "saveable"
## group is (de)serialized by calling its own get_save_data()/
## apply_save_data(); this script never needs to know what that data is,
## so new systems opt in later without changing this file.
##
## Robustness (a save is the one thing a player can't get back):
## - Writes are atomic: the new save goes to save.json.tmp, is read back to
##   check it parses, then the old save becomes save.json.bak and the temp
##   file is renamed over save.json. A crash mid-write leaves the old save.
## - Loads check the version (older saves go through _migrate(), newer ones
##   are refused and left alone) and the structure. A file that can't be used
##   is moved aside as save.json.corrupt-<timestamp> and the .bak is tried.
## - After a failed load with nothing to fall back on, or a save from a newer
##   build, autosave is blocked for the session so nothing gets overwritten.
##   The .bak fallback is automatic and only ever one autosave old, so it
##   isn't a save-scumming loophole.

enum LoadResult {
	NO_SAVE,        ## Nothing on disk: a new game.
	OK,             ## save.json loaded in full.
	PARTIAL,        ## save.json loaded, but some entries were malformed and skipped.
	FROM_BACKUP,    ## save.json was unusable; save.json.bak was loaded instead.
	FAILED,         ## Neither file was usable. Autosave is blocked.
	FUTURE_VERSION, ## Written by a newer build. Left untouched; autosave is blocked.
}

const SAVE_VERSION := 1
const AUTOSAVE_INTERVAL_SECONDS := 60.0

## A var so the test suite can point it at a throwaway file.
var save_path := "user://save.json"
## Set after a load that must not be overwritten. save_game() refuses while set.
var autosave_blocked := false
var last_load_result: LoadResult = LoadResult.NO_SAVE

func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	var timer := Timer.new()
	timer.wait_time = AUTOSAVE_INTERVAL_SECONDS
	timer.autostart = true
	timer.timeout.connect(save_game)
	add_child(timer)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# Quit first: quit() only takes effect at the end of the frame, so the
		# game still closes even if saving hits an error.
		get_tree().quit()
		save_game()

func _unhandled_input(event: InputEvent) -> void:
	# Debug-only: wipes the save and restarts fresh for testing. Gated to
	# debug builds -- there is deliberately no player-facing way to do this,
	# per the no-save-scumming design rule (this discards everything rather
	# than letting you undo one risky choice, so it doesn't defeat that rule).
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_F1:
		new_game()

func backup_path() -> String:
	return save_path + ".bak"

func temp_path() -> String:
	return save_path + ".tmp"

func new_game() -> void:
	for path in [save_path, backup_path(), temp_path()]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	autosave_blocked = false
	TimeManager.reset()
	print("[DEBUG] New game: save cleared, reloading scene.")
	get_tree().reload_current_scene()

## Returns true when the save reached disk.
func save_game() -> bool:
	if autosave_blocked:
		push_warning("SaveManager: autosave is blocked after a failed load; not overwriting %s." % save_path)
		return false
	var nodes_data: Dictionary = {}
	for node in get_tree().get_nodes_in_group("saveable"):
		if node.has_method("get_save_data"):
			nodes_data[_key_for(node)] = node.get_save_data()
	var text := JSON.stringify({"version": SAVE_VERSION, "nodes": nodes_data})
	if not _write_text(temp_path(), text):
		return false
	# Never rotate a good save out for a temp file that didn't land intact.
	if typeof(JSON.parse_string(_read_text(temp_path()))) != TYPE_DICTIONARY:
		push_warning("SaveManager: %s did not read back cleanly; keeping the old save." % temp_path())
		DirAccess.remove_absolute(temp_path())
		return false
	if FileAccess.file_exists(save_path):
		if FileAccess.file_exists(backup_path()):
			DirAccess.remove_absolute(backup_path())
		var err := DirAccess.rename_absolute(save_path, backup_path())
		if err != OK:
			push_warning("SaveManager: could not keep %s as a backup (error %d)." % [save_path, err])
	var err := DirAccess.rename_absolute(temp_path(), save_path)
	if err != OK:
		push_warning("SaveManager: could not move %s into place (error %d)." % [temp_path(), err])
		return false
	return true

func load_game() -> LoadResult:
	last_load_result = _load()
	match last_load_result:
		LoadResult.FAILED, LoadResult.FUTURE_VERSION:
			autosave_blocked = true
		_:
			autosave_blocked = false
	return last_load_result

func _load() -> LoadResult:
	var main_exists := FileAccess.file_exists(save_path)
	var backup_exists := FileAccess.file_exists(backup_path())
	if not main_exists and not backup_exists:
		return LoadResult.NO_SAVE
	if main_exists:
		var main := _parse_save(save_path)
		if main["ok"]:
			if _apply(main["nodes"]):
				return LoadResult.OK
			# Mostly good: keep using it, but keep an untouched copy too.
			_preserve(save_path, false)
			return LoadResult.PARTIAL
		if main["future"]:
			push_warning("SaveManager: %s was written by a newer version of the game; leaving it alone." % save_path)
			_preserve(save_path, false)
			return LoadResult.FUTURE_VERSION
		# Unusable: move it aside, so the next autosave can't rotate it into
		# the .bak slot over the good backup.
		_preserve(save_path, true)
	else:
		push_warning("SaveManager: %s is missing but a backup exists (interrupted save?)." % save_path)
	if not backup_exists:
		return LoadResult.FAILED
	var backup := _parse_save(backup_path())
	if backup["ok"]:
		push_warning("SaveManager: loaded the backup save %s." % backup_path())
		_apply(backup["nodes"])
		return LoadResult.FROM_BACKUP
	if backup["future"]:
		return LoadResult.FUTURE_VERSION
	return LoadResult.FAILED

## Reads and checks a save file. Returns {"ok", "future", "nodes"}.
func _parse_save(path: String) -> Dictionary:
	var result := {"ok": false, "future": false, "nodes": {}}
	var text := _read_text(path)
	var json := JSON.new()
	if json.parse(text) != OK:
		push_warning("SaveManager: %s is not valid JSON (line %d: %s)." \
				% [path, json.get_error_line(), json.get_error_message()])
		return result
	var data: Variant = json.data
	if not (data is Dictionary):
		push_warning("SaveManager: %s is not a save (top level is not an object)." % path)
		return result
	# The first saves had no reason to be anything but version 1.
	var version_value: Variant = data.get("version", 1)
	if not (version_value is float or version_value is int):
		push_warning("SaveManager: %s has a bad version %s." % [path, str(version_value)])
		return result
	var version := int(version_value)
	if version > SAVE_VERSION:
		result["future"] = true
		return result
	if version < 1:
		push_warning("SaveManager: %s has a bad version %d." % [path, version])
		return result
	if version < SAVE_VERSION:
		data = _migrate(data, version)
	if not (data.get("nodes") is Dictionary):
		push_warning("SaveManager: %s has no usable 'nodes' object." % path)
		return result
	result["ok"] = true
	result["nodes"] = data["nodes"]
	return result

## Upgrades a save written by an older version, one step at a time. Add a
## branch here whenever SAVE_VERSION goes up, e.g.
##   if from_version < 2: <rename/convert fields>; from_version = 2
func _migrate(data: Dictionary, from_version: int) -> Dictionary:
	var _version := from_version
	data["version"] = SAVE_VERSION
	return data

## Hands each node its entry. Returns false if any entry was malformed and
## skipped. Nodes with no entry (added to the game since) keep their defaults.
func _apply(nodes_data: Dictionary) -> bool:
	var complete := true
	for node in get_tree().get_nodes_in_group("saveable"):
		if not node.has_method("apply_save_data"):
			continue
		var key := _key_for(node)
		if not nodes_data.has(key):
			continue
		var entry: Variant = nodes_data[key]
		if not (entry is Dictionary):
			push_warning("SaveManager: skipping malformed entry for %s." % key)
			complete = false
			continue
		node.apply_save_data(entry)
	return complete

## Copies (or moves) a save file aside as <path>.corrupt-<timestamp>.
func _preserve(path: String, move: bool) -> void:
	var stamp := Time.get_datetime_string_from_system(false).replace(":", "-")
	var target := "%s.corrupt-%s" % [path, stamp]
	var n := 1
	while FileAccess.file_exists(target):
		target = "%s.corrupt-%s-%d" % [path, stamp, n]
		n += 1
	var err := DirAccess.rename_absolute(path, target) if move else DirAccess.copy_absolute(path, target)
	if err != OK:
		push_warning("SaveManager: could not preserve %s (error %d)." % [path, err])
	else:
		push_warning("SaveManager: kept a copy of the problem save as %s." % target)

func _write_text(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager: could not open %s for writing (error %d)." % [path, FileAccess.get_open_error()])
		return false
	file.store_string(text)
	var ok := file.get_error() == OK
	file.close()
	if not ok:
		push_warning("SaveManager: writing %s failed." % path)
	return ok

func _read_text(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("SaveManager: could not open %s for reading." % path)
		return ""
	return file.get_as_text()

func _key_for(node: Node) -> String:
	var current_scene := get_tree().current_scene
	if current_scene != null and current_scene.is_ancestor_of(node):
		return str(current_scene.get_path_to(node))
	return node.name
