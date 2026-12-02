extends RefCounted

## Every tools/*.gd and tests/*.gd script calls this first thing:
##   const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")
##   func _initialize() -> void:
##       if not DevSaveGuard.apply(self, "<script name>"):
##           return
## It points SaveManager at user://dev/<name>/save.json and Settings at
## user://dev/<name>/settings.cfg, then checks neither is the real file. If
## anything is off it fails loudly: push_error and quit(1). The suite fails
## if a script in tools/ or tests/ doesn't start this way.

const DEV_ROOT := "user://dev"

static func dir_for(script_name: String) -> String:
	return DEV_ROOT.path_join(script_name)

static func apply(tree: SceneTree, script_name: String) -> bool:
	var sm = tree.root.get_node_or_null("SaveManager")
	if sm == null:
		return _fail(tree, "no SaveManager autoload; can't isolate the save.")
	var dir := dir_for(script_name)
	if not sm.use_save_dir(dir):
		return _fail(tree, "couldn't point the save at %s." % dir)
	var st = tree.root.get_node_or_null("Settings")
	if st != null:
		st.path = dir.path_join("settings.cfg")
	var problem := check_paths(sm.save_path, st.path if st != null else "")
	if problem != "":
		return _fail(tree, problem)
	print("DevSaveGuard: %s uses %s" % [script_name, ProjectSettings.globalize_path(dir)])
	return true

## "" when both paths are safe dev paths, else what's wrong.
static func check_paths(save_path: String, settings_path: String) -> String:
	var sm_script = load("res://scripts/autoload/save_manager.gd")
	if sm_script.is_real_save_path(save_path):
		return "the save path %s is the real save." % save_path
	if not save_path.begins_with(DEV_ROOT + "/"):
		return "the save path %s is not under %s." % [save_path, DEV_ROOT]
	if settings_path != "":
		if ProjectSettings.globalize_path(settings_path).simplify_path() == ProjectSettings.globalize_path("user://settings.cfg").simplify_path():
			return "the settings path %s is the real settings file." % settings_path
		if not settings_path.begins_with(DEV_ROOT + "/"):
			return "the settings path %s is not under %s." % [settings_path, DEV_ROOT]
	return ""

static func _fail(tree: SceneTree, message: String) -> bool:
	push_error("DevSaveGuard: " + message)
	printerr("DevSaveGuard: " + message)
	tree.quit(1)
	return false
