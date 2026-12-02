extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## Edge fog (day and night, both zones), HUD icons at normal and critical
## stats, and the critical overlay, at the native 352x472:
##   xvfb-run -a godot --path . --resolution 352x472 --script res://tools/capture_edgefog_hud.gd -- <out_dir>
## Uses its own throwaway save. Untyped on purpose (see lessonslearned.md).

var out_dir := ""
var game
var player
var tm
var hud

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "capture_edgefog_hud"):
		return
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "/tmp/ca_edgefog_hud"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sm = root.get_node("SaveManager")
	sm.save_path = "user://dev/capture_edgefog_hud/edgefog_shots_save.json"
	for suffix in ["", ".bak", ".tmp"]:
		var p = OS.get_user_data_dir().path_join("dev/capture_edgefog_hud/edgefog_shots_save.json" + suffix)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	tm = root.get_node("TimeManager")
	tm.reset()
	game = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for d in ["WildDog", "StrayDogA", "StrayDogB"]:
		game.get_node("World/" + d).process_mode = Node.PROCESS_MODE_DISABLED
	tm.set_process(false)
	await frames(20)
	player = game.get_node("World/Player")
	hud = game.get_node("HUD")
	var spots = [
		["zone_a_west_end", Vector2(-640, 600)],
		["zone_a_north_of_home", Vector2(160, 40)],
		["zone_a_south_houses", Vector2(-100, 690)],
		["road_to_zone_b", Vector2(1150, 620)],
		["zone_b_east_end", Vector2(2080, 600)],
		["zone_b_behind_houses", Vector2(1950, 940)],
	]
	for when in [["day", 12.0], ["night", 23.0]]:
		for spot in spots:
			await shot("fog_%s_%s" % [when[0], spot[0]], when[1], spot[1])
	# HUD: normal and critical stats, by day on the street.
	await shot("hud_icons_normal", 12.0, Vector2(160, 600))
	var stats = player.survival_stats
	stats.hunger = 9.0
	stats.thirst = 4.0
	stats.fatigue = 30.0
	stats.health = 12.0
	for s in ["hunger", "thirst", "fatigue", "health"]:
		stats._emit_stat(s, stats.get(s), true)
	await frames(10)
	await save("hud_icons_critical")
	# The critical overlay at its peak and at the bottom of its breath.
	await shot("critical_overlay_day", 12.0, Vector2(160, 600))
	await shot("critical_overlay_night", 23.0, Vector2(160, 600))
	quit()

func frames(n: int) -> void:
	for i in n: await process_frame

func shot(name: String, hour: float, at: Vector2) -> void:
	tm.time_of_day = hour
	tm.time_changed.emit(hour, tm.day)
	player.global_position = at
	await frames(12)
	await save(name)

func save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
