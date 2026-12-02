extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## End-screen P0 and Zone B P0 captures at the native 352x472:
##   xvfb-run -a godot --path . --resolution 352x472 --script res://tools/capture_zoneb_endscreen.gd -- <out_dir>
## Uses its own throwaway save. Untyped on purpose (see lessonslearned.md).

var out_dir := ""
var game
var player
var tm
var es

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "capture_zoneb_endscreen"):
		return
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "/tmp/ca_zoneb_shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sm = root.get_node("SaveManager")
	sm.save_path = "user://dev/capture_zoneb_endscreen/zoneb_shots_save.json"
	for suffix in ["", ".bak", ".tmp"]:
		var p = OS.get_user_data_dir().path_join("dev/capture_zoneb_endscreen/zoneb_shots_save.json" + suffix)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	tm = root.get_node("TimeManager")
	tm.reset()
	game = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for d in ["WildDog", "StrayDogA", "StrayDogB"]:
		game.get_node("World/" + d).process_mode = Node.PROCESS_MODE_DISABLED
	player = game.get_node("World/Player")
	tm.set_process(false)
	await set_hour(12.0)
	await frames(20)
	es = game.end_screen
	# Zone B by day and by night.
	var spots = [
		["zb_day_connector", Vector2(1200, 600)],
		["zb_day_street_home", Vector2(1640, 610)],
		["zb_day_home_doorstep", Vector2(1700, 600)],
		["zb_day_street_car", Vector2(2200, 600)],
		["zb_day_home_inside", Vector2(1560, 860)],
		["zb_day_house_inside", Vector2(2040, 860)],
	]
	for spot in spots:
		await shot(spot[0], spot[1])
	await set_hour(23.0)
	for spot in [["zb_night_connector", Vector2(1200, 600)], ["zb_night_street_home", Vector2(1640, 610)], ["zb_night_street_car", Vector2(2200, 600)], ["zb_night_home_inside", Vector2(1560, 860)]]:
		await shot(spot[0], spot[1])
	await set_hour(12.0)
	# The collapse, with a critical stat (the overlay would be on).
	var stats = player.survival_stats
	player.global_position = Vector2(300, 590)
	stats.thirst = 5.0
	stats._emit_stat("thirst", 5.0, true)
	await frames(10)
	await save("es_00_critical_warning_before")
	game.get_node("LifeState").collapses = 0
	stats.damage_health(1000.0)
	await frames(3)
	es.set_process(false)
	for beat in [["es_01_collapse_falling", 0.6], ["es_02_collapse_line_1", 1.6], ["es_03_collapse_line_2", 2.4]]:
		es.advance(beat[1] - es.t)
		await frames(4)
		await save(beat[0])
	es.finish_now()
	es.set_process(true)
	await frames(5)
	# Death, with the companion beside Sam.
	var dog = game.get_node("World/WildDog")
	dog.calm_feedings = dog.feedings_needed()
	dog.companion = true
	dog.state = dog.State.FOLLOW
	player.global_position = Vector2(300, 590)
	dog.global_position = Vector2(330, 590)
	stats.thirst = 0.0
	stats._emit_stat("thirst", 0.0, true)
	await frames(5)
	game.get_node("LifeState").collapses = 1
	stats.damage_health(1000.0)
	await frames(3)
	es.set_process(false)
	for beat in [["es_04_death_greying_no_overlay", 1.2], ["es_05_death_epitaph_no_overlay", 5.0]]:
		es.advance(beat[1] - es.t)
		await frames(4)
		await save(beat[0])
	es.finish_now()
	es.set_process(true)
	await frames(5)
	# The covered body and the waiting dog, by day and night.
	var body = game.get_node("World/Remains").get_remains()[0]
	player.global_position = body.global_position + Vector2(-70, -40)
	await frames(10)
	print("dog den ", dog.waiting_den, " body ", body.global_position, " dist ", dog.global_position.distance_to(body.global_position))
	await save("body_den_day")
	await set_hour(23.0)
	await frames(6)
	await save("body_den_night")
	quit()

func set_hour(h: float) -> void:
	tm.time_of_day = h
	tm.time_changed.emit(h, tm.day)
	await frames(2)

func shot(name: String, at: Vector2) -> void:
	player.global_position = at
	await frames(12)
	await save(name)

func frames(n: int) -> void:
	for i in n: await process_frame

func save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
