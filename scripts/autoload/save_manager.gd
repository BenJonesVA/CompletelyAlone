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
##
## Layout (version 2, permadeath spec v1 §3): one file, two partitions.
##   world: {time, nodes, bodies} -- outlives any one survivor: the clock,
##          containers, doors, dogs, keepsakes, the previous selves.
##   life:  {id, name, tint, zone_id, home_place_id, started_at_hours,
##          collapses, nodes} -- the current survivor only.
## A node picks its partition with save_partition() -> "world" / "life";
## without one, the Player and everything under it is life, the rest world.
## TimeManager is saved as world.time, applied first. Load order: time, world
## nodes, bodies, life metadata, life nodes. The life metadata lives on the
## node in group "life_state" and the bodies on the one in "remains_holder";
## until those exist the loaded values are kept here and written back.

enum LoadResult {
	NO_SAVE,        ## Nothing on disk: a new game.
	OK,             ## save.json loaded in full.
	PARTIAL,        ## save.json loaded, but some entries were malformed and skipped.
	FROM_BACKUP,    ## save.json was unusable; save.json.bak was loaded instead.
	FAILED,         ## Neither file was usable. Autosave is blocked.
	FUTURE_VERSION, ## Written by a newer build. Left untouched; autosave is blocked.
}

const SAVE_VERSION := 2
const WORLD := "world"
const LIFE := "life"
const AUTOSAVE_INTERVAL_SECONDS := 60.0

## The player's real save. Tools and tests never touch it: they go through
## DevSaveGuard (scripts/dev_save_guard.gd), which points everything at
## user://dev/<script>/ before anything else runs.
const REAL_SAVE_PATH := "user://save.json"
## Override for manual runs: --save-dir=<dir> (after --) or CA_SAVE_DIR.
const SAVE_DIR_ARG := "--save-dir="
const SAVE_DIR_ENV := "CA_SAVE_DIR"

## A var so the test suite can point it at a throwaway file.
var save_path := REAL_SAVE_PATH
## The directory from --save-dir / CA_SAVE_DIR / use_save_dir(), or "".
var save_dir_override := ""
## Set after a load that must not be overwritten. save_game() refuses while set.
var autosave_blocked := false
## Set while a life is ending (end screen, handoff): autosave and the quit
## save are no-ops so a half-finished death is never written.
var handoff_in_progress := false
var last_load_result: LoadResult = LoadResult.NO_SAVE
## Life metadata and bodies as last loaded, for when no node owns them.
var _life_meta: Dictionary = Survivors.first_life()
var _bodies: Array = []

## Runs before _ready (and so before the autosave timer exists).
func _init() -> void:
	var dir := resolve_save_dir_override(OS.get_cmdline_user_args(), OS.get_environment(SAVE_DIR_ENV))
	if dir != "" and not use_save_dir(dir):
		push_error("SaveManager: the save-dir override %s could not be used; refusing to save this session." % dir)
		autosave_blocked = true

## The override from user args (--save-dir=<dir>) or else the environment.
static func resolve_save_dir_override(args: PackedStringArray, env_value: String) -> String:
	for arg in args:
		if arg.begins_with(SAVE_DIR_ARG):
			return arg.substr(SAVE_DIR_ARG.length())
	return env_value

## Points every save at <dir>/save.json (+ .bak, .tmp). Refuses, and changes
## nothing, if that is the real save or the directory can't be made.
func use_save_dir(dir: String) -> bool:
	if dir.strip_edges() == "":
		return false
	var path := dir.path_join("save.json")
	if is_real_save_path(path):
		push_error("SaveManager: %s is the real save; not using it as an override." % path)
		return false
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	if not DirAccess.dir_exists_absolute(dir):
		push_error("SaveManager: couldn't create the save dir %s." % dir)
		return false
	save_path = path
	save_dir_override = dir
	return true

## Whether `path` (user://, res:// or absolute) is the player's real save.
static func is_real_save_path(path: String) -> bool:
	var real := ProjectSettings.globalize_path(REAL_SAVE_PATH).simplify_path()
	return ProjectSettings.globalize_path(path).simplify_path() == real

## Running a --script (a tool or the tests) against the real save: refused.
func script_run_on_real_save() -> bool:
	return "--script" in OS.get_cmdline_args() and is_real_save_path(save_path)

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
		# Mid-death: finish it (its handoff commits the new life) so quitting
		# can't undo a death; mid-collapse: finish the recovery too.
		get_tree().call_group("end_screen", "finish_now")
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
	wipe_save()
	print("[DEBUG] New game: save cleared, reloading scene.")
	get_tree().reload_current_scene()

## Deletes the world save (and its backup and temp) and resets everything
## that outlives a scene, for a fresh world. The main menu's New Game asks
## first; corrupt-* copies are left alone.
func wipe_save() -> void:
	for path in [save_path, backup_path(), temp_path()]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	autosave_blocked = false
	handoff_in_progress = false
	last_load_result = LoadResult.NO_SAVE
	_life_meta = Survivors.first_life()
	_bodies = []
	var life := get_tree().get_first_node_in_group("life_state")
	if life != null:
		life.reset_to_first_life()
	TimeManager.reset()
	Notifier.reset()

## A save the world would load: save.json, or failing that the .bak (the
## same fallback load_game uses). Reads only; nothing is moved or changed.
func has_valid_save() -> bool:
	for path in [save_path, backup_path()]:
		if FileAccess.file_exists(path) and _parse_save(path)["ok"]:
			return true
	return false

## Who the Continue button would bring back, read without loading anything:
## {"name": the saved survivor, "day": the saved world day}. Empty when
## there is no save the world would load.
func save_summary() -> Dictionary:
	for path in [save_path, backup_path()]:
		if not FileAccess.file_exists(path):
			continue
		var parsed := _parse_save(path)
		if not parsed["ok"]:
			continue
		var data: Dictionary = parsed["save"]
		var life := _clean_life_meta(data[LIFE])
		var time: Variant = data[WORLD].get("time")
		var day := 1
		if time is Dictionary:
			day = maxi(SaveUtil.get_int(time, "day", 1), 1)
		return {"name": life["name"], "day": day}
	return {}

## Any world save on disk, usable or not (a corrupt or newer-version file
## still counts: New Game must not erase it without asking).
func has_world_save() -> bool:
	return FileAccess.file_exists(save_path) or FileAccess.file_exists(backup_path())

## True while a world is loaded. Saves are refused without one, so the main
## menu (or its autosave timer, or closing the window there) can never
## write an empty world over the real one.
func world_loaded() -> bool:
	return is_inside_tree() and get_tree().get_first_node_in_group("life_state") != null

## Returns true when the save reached disk.
## force: the handoff's own commit, written while handoff_in_progress.
func save_game(force := false) -> bool:
	if not world_loaded():
		return false
	if script_run_on_real_save():
		push_error("SaveManager: a --script run tried to write the real save %s; refused." % save_path)
		return false
	if autosave_blocked:
		push_warning("SaveManager: autosave is blocked after a failed load; not overwriting %s." % save_path)
		return false
	if handoff_in_progress and not force:
		return false
	var text := JSON.stringify(build_save())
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

## The whole save as a dictionary (version 2 layout).
func build_save() -> Dictionary:
	var world_nodes: Dictionary = {}
	var life_nodes: Dictionary = {}
	for node in get_tree().get_nodes_in_group("saveable"):
		if node == TimeManager or not node.has_method("get_save_data"):
			continue
		var target := life_nodes if partition_of(node) == LIFE else world_nodes
		target[_key_for(node)] = node.get_save_data()
	var life: Dictionary = get_life_meta().duplicate(true)
	life["nodes"] = life_nodes
	return {
		"version": SAVE_VERSION,
		WORLD: {"time": TimeManager.get_save_data(), "nodes": world_nodes, "bodies": get_bodies().duplicate(true)},
		LIFE: life,
	}

## "world" or "life" for a saveable node.
func partition_of(node: Node) -> String:
	if node.has_method("save_partition"):
		return LIFE if node.save_partition() == LIFE else WORLD
	var player := get_tree().get_first_node_in_group("player")
	if player != null and (node == player or player.is_ancestor_of(node)):
		return LIFE
	return WORLD

func get_life_meta() -> Dictionary:
	var owner := get_tree().get_first_node_in_group("life_state")
	return owner.get_life_meta() if owner != null else _life_meta

func get_bodies() -> Array:
	var owner := get_tree().get_first_node_in_group("remains_holder")
	return owner.get_bodies() if owner != null else _bodies

func load_game() -> LoadResult:
	if script_run_on_real_save():
		push_error("SaveManager: a --script run tried to load the real save %s; refused (autosave blocked)." % save_path)
		autosave_blocked = true
		last_load_result = LoadResult.NO_SAVE
		return last_load_result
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
			if _apply_save(main["save"]):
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
		_apply_save(backup["save"])
		return LoadResult.FROM_BACKUP
	if backup["future"]:
		return LoadResult.FUTURE_VERSION
	return LoadResult.FAILED

## Reads and checks a save file. Returns {"ok", "future", "save"}, where
## "save" is the (migrated) version 2 dictionary.
func _parse_save(path: String) -> Dictionary:
	var result := {"ok": false, "future": false, "save": {}}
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
	var problem := _structure_problem(data)
	if problem != "":
		push_warning("SaveManager: %s %s." % [path, problem])
		return result
	result["ok"] = true
	result["save"] = data
	return result

## Why a version 2 save can't be used at all, or "" when its shape is fine.
## (Bad values inside entries are the entries' problem: they fall back.)
func _structure_problem(data: Dictionary) -> String:
	if not (data.get(WORLD) is Dictionary):
		return "has no usable 'world' object"
	if not (data.get(LIFE) is Dictionary):
		return "has no usable 'life' object"
	if not (data[WORLD].get("nodes") is Dictionary):
		return "has no usable 'world.nodes' object"
	if not (data[LIFE].get("nodes") is Dictionary):
		return "has no usable 'life.nodes' object"
	return ""

## Upgrades a save written by an older version, one step at a time. Add a
## branch here whenever SAVE_VERSION goes up, e.g.
##   if from_version < 2: <rename/convert fields>; from_version = 2
func _migrate(data: Dictionary, from_version: int) -> Dictionary:
	var version := from_version
	if version < 2:
		data = _migrate_v1_to_v2(data)
		version = 2
	data["version"] = version
	return data

## v1 kept every saveable in one "nodes" map. Split it by key: TimeManager
## becomes world.time, the Player and its components become the life (Sam,
## mid-life, never dead -- v1 collapses always recovered), the rest is world.
## Dogs keep their relationship fields: this is a load, not a death. A v1
## file without a usable "nodes" map stays unusable.
func _migrate_v1_to_v2(data: Dictionary) -> Dictionary:
	var nodes: Variant = data.get("nodes")
	if not (nodes is Dictionary):
		return data
	var world_nodes: Dictionary = {}
	var life_nodes: Dictionary = {}
	var time: Dictionary = {"day": 1, "time_of_day": TimeManager.MORNING_HOUR}
	for key in nodes:
		if key == "TimeManager":
			if nodes[key] is Dictionary:
				time = nodes[key]
		elif key == "World/Player" or String(key).begins_with("World/Player/"):
			life_nodes[key] = nodes[key]
		else:
			world_nodes[key] = nodes[key]
	var life: Dictionary = Survivors.first_life()
	life["nodes"] = life_nodes
	return {
		"version": 2,
		WORLD: {"time": time, "nodes": world_nodes, "bodies": []},
		LIFE: life,
	}

## Applies a version 2 save in order: time, world nodes, bodies, life
## metadata, life nodes. Returns false if anything was malformed and skipped.
func _apply_save(data: Dictionary) -> bool:
	var world: Dictionary = data[WORLD]
	var life: Dictionary = data[LIFE]
	var complete := true
	var time: Variant = world.get("time", {})
	if time is Dictionary:
		TimeManager.apply_save_data(time)
	else:
		push_warning("SaveManager: skipping malformed world.time.")
		complete = false
	var bodies: Array = []
	var bodies_value: Variant = world.get("bodies", [])
	if bodies_value is Array:
		for body in bodies_value:
			if body is Dictionary:
				bodies.append(body)
			else:
				push_warning("SaveManager: skipping a malformed body record.")
				complete = false
	else:
		push_warning("SaveManager: world.bodies is not a list; no bodies loaded.")
		complete = false
	var meta: Dictionary = _clean_life_meta(life)
	if not _apply(world["nodes"], WORLD):
		complete = false
	_bodies = bodies
	var holder := get_tree().get_first_node_in_group("remains_holder")
	if holder != null:
		holder.apply_bodies(bodies)
	_life_meta = meta
	var owner := get_tree().get_first_node_in_group("life_state")
	if owner != null:
		owner.apply_life_meta(meta)
	if not _apply(life["nodes"], LIFE):
		complete = false
	return complete

## Life metadata with every field present and the right type.
func _clean_life_meta(life: Dictionary) -> Dictionary:
	var defaults: Dictionary = Survivors.first_life()
	return {
		"id": maxi(SaveUtil.get_int(life, "id", defaults["id"]), 1) if life.has("id") else defaults["id"],
		"name": SaveUtil.get_string(life, "name", defaults["name"]) if life.has("name") else defaults["name"],
		"tint": Survivors.color_to_save(Survivors.color_from_save(life.get("tint"), Survivors.FIRST_TINT)),
		"zone_id": SaveUtil.get_string(life, "zone_id", defaults["zone_id"]) if life.has("zone_id") else defaults["zone_id"],
		"home_place_id": SaveUtil.get_string(life, "home_place_id", defaults["home_place_id"]) if life.has("home_place_id") else defaults["home_place_id"],
		"started_at_hours": SaveUtil.get_float(life, "started_at_hours", defaults["started_at_hours"]) if life.has("started_at_hours") else defaults["started_at_hours"],
		"collapses": maxi(SaveUtil.get_int(life, "collapses", 0), 0) if life.has("collapses") else 0,
	}

## Hands each node its entry. Returns false if any entry was malformed and
## skipped. Nodes with no entry (added to the game since) keep their defaults.
func _apply(nodes_data: Dictionary, partition: String) -> bool:
	var complete := true
	for node in get_tree().get_nodes_in_group("saveable"):
		if node == TimeManager or not node.has_method("apply_save_data"):
			continue
		if partition_of(node) != partition:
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
