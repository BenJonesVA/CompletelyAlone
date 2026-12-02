extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## Permadeath captures at the native 352x472: the death sequence beats, the
## wake-up, and the previous self's remains. Run from the project root:
##   xvfb-run -a godot --path . --resolution 352x472 --script res://tools/capture_permadeath_shots.gd -- <out_dir>
## Uses its own throwaway save. Untyped on purpose (see lessonslearned.md).

var out_dir := ""
var game
var player
var tm
var es

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "capture_permadeath_shots"):
		return
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "/tmp/ca_permadeath_shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sm = root.get_node("SaveManager")
	sm.save_path = "user://dev/capture_permadeath_shots/permadeath_shots_save.json"
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(sm.save_path + suffix):
			DirAccess.remove_absolute(OS.get_user_data_dir().path_join("dev/capture_permadeath_shots/permadeath_shots_save.json" + suffix))
	tm = root.get_node("TimeManager")
	tm.reset()
	game = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for d in ["WildDog", "StrayDogA", "StrayDogB"]:
		game.get_node("World/" + d).process_mode = Node.PROCESS_MODE_DISABLED
	player = game.get_node("World/Player")
	tm.set_process(false)
	tm.time_of_day = 12.0
	tm.time_changed.emit(12.0, tm.day)
	await frames(20)
	es = game.end_screen
	# Zone B and the road there.
	for spot in [["00a_connector", Vector2(1100, 626)], ["00b_zone_b_street_west", Vector2(1560, 600)], ["00c_zone_b_street_east", Vector2(1960, 600)], ["00d_zone_b_home", Vector2(1500, 880)], ["00e_zone_b_house", Vector2(1950, 860)], ["00f_zone_b_home_night", Vector2(1500, 880)]]:
		player.global_position = spot[1]
		if spot[0].ends_with("night"):
			tm.time_of_day = 23.0
			tm.time_changed.emit(23.0, tm.day)
		await frames(12)
		await save(spot[0])
	tm.time_of_day = 12.0
	tm.time_changed.emit(12.0, tm.day)
	player.global_position = Vector2(300, 590)
	game.get_node("LifeState").collapses = 1
	player.survival_stats.thirst = 0.0
	player.survival_stats.damage_health(1000.0)
	await frames(3)
	es.set_process(false)
	for beat in [["01_greying", 1.0], ["02_black", 2.4], ["03_epitaph", 5.0], ["04_someone_wakes", 9.0], ["05_fade_in", 10.4], ["06_name_card", 12.0], ["07_after", 14.5]]:
		es.advance(beat[1] - es.t)
		await frames(6)
		await save(beat[0])
	es.set_process(true)
	# The body, where Sam fell.
	player.global_position = Vector2(300, 560)
	await frames(10)
	await save("08_previous_self_body")
	var body = game.get_node("World/Remains").get_remains()[0]
	body.look(player)
	await frames(5)
	await save("09_previous_self_note")
	quit()

func frames(n: int) -> void:
	for i in n: await process_frame

func save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
