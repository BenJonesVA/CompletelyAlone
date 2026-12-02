extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## Screenshots for the P1 batch (journal sizing, end-screen P1, critical
## overlay, Zone B fog, the gap fills) at the native 352x472:
##   xvfb-run -a godot --path . --resolution 352x472 --script res://tools/capture_p1_shots.gd -- <out_dir>
## Uses its own throwaway save. Untyped on purpose (see lessonslearned.md).

var out_dir := ""
var game
var player
var tm
var es

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "capture_p1_shots"):
		return
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "/tmp/ca_p1_shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sm = root.get_node("SaveManager")
	sm.save_path = "user://dev/capture_p1_shots/p1_shots_save.json"
	for suffix in ["", ".bak", ".tmp"]:
		var p = OS.get_user_data_dir().path_join("dev/capture_p1_shots/p1_shots_save.json" + suffix)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	tm = root.get_node("TimeManager")
	tm.reset()
	root.get_node("Notifier").reset()
	game = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for d in ["WildDog", "StrayDogA", "StrayDogB"]:
		game.get_node("World/" + d).process_mode = Node.PROCESS_MODE_DISABLED
	player = game.get_node("World/Player")
	tm.set_process(false)
	await frames(20)
	es = game.end_screen
	await journal_shots()
	await fog_and_gap_shots()
	await critical_shots()
	await end_screen_shots()
	quit()

func journal_shots() -> void:
	player.hope_state.process_mode = Node.PROCESS_MODE_DISABLED
	await hour(12.0, Vector2(160, 700))
	clear_feed()
	root.get_node("Notifier").send("The house is very quiet.")
	await frames(8)
	await save("journal_quiet")
	clear_feed()
	for line in ["Glass crunches underfoot and slices into you. You're bleeding.", "The dog bites you! You're bleeding.", "You take the family photo. You couldn't leave it here."]:
		root.get_node("Notifier").send(line)
	await frames(8)
	await save("journal_busy")
	clear_feed()
	player.hope_state.process_mode = Node.PROCESS_MODE_INHERIT

func fog_and_gap_shots() -> void:
	var spots = [
		["zone_a_alley_west", Vector2(-100, 800)],
		["zone_a_alley_east", Vector2(500, 800)],
		["zone_b_side_yard", Vector2(1800, 800)],
		["zone_b_street_fridge", Vector2(1560, 640)],
		["connector_beacon", Vector2(1200, 600)],
		["zone_b_street", Vector2(1840, 600)],
		["zone_b_east_end", Vector2(2200, 620)],
		["zone_b_behind_houses", Vector2(1950, 940)],
		["zone_a_street", Vector2(160, 600)],
	]
	for when in [["day", 12.0], ["night", 23.0]]:
		for spot in spots:
			await hour(when[1], spot[1])
			await save("fog_%s_%s" % [when[0], spot[0]])
	# The beacon, seen from across the gap (outside the lantern's pool), with
	# the mist on and off (it sits on the map edge, under the mist's fade).
	await hour(23.0, Vector2(1060, 600))
	await save("beacon_night_from_afar")
	game.get_node("EdgeFog").visible = false
	await frames(4)
	await save("beacon_night_from_afar_mist_off")
	game.get_node("EdgeFog").visible = true
	# Zone B fog at the world edge, with the connector half-way.
	for when in [["day", 12.0], ["night", 23.0]]:
		await hour(when[1], Vector2(1200, 560))
		await save("fog_%s_connector_mid" % when[0])

func critical_shots() -> void:
	var stats = player.survival_stats
	await hour(12.0, Vector2(160, 600))
	stats.hunger = 9.0
	stats.thirst = 4.0
	stats.fatigue = 30.0
	stats.health = 12.0
	for s in ["hunger", "thirst", "fatigue", "health"]:
		stats._emit_stat(s, stats.get(s), true)
	await hour(12.0, Vector2(160, 600))
	await save("critical_day")
	await hour(23.0, Vector2(160, 600))
	await save("critical_night")
	await hour(12.0, Vector2(1840, 600))
	await save("critical_day_zone_b")
	stats.hunger = 80.0
	stats.thirst = 80.0
	stats.fatigue = 80.0
	stats.health = 100.0
	for s in ["hunger", "thirst", "fatigue", "health"]:
		stats._emit_stat(s, stats.get(s), true)
	await frames(6)

func end_screen_shots() -> void:
	var stats = player.survival_stats
	await hour(12.0, Vector2(300, 590))
	game.get_node("LifeState").collapses = 1
	stats.thirst = 0.0
	stats.damage_health(1000.0)
	await frames(3)
	es.set_process(false)
	for beat in [["es_d01_greying", 0.9], ["es_d02_black", 2.2], ["es_d03_epitaph", 5.0], ["es_d04_epitaph_held", 6.6], ["es_d05_continue_line", 8.0], ["es_d06_prompt", 9.4], ["es_d07_fade_in", 11.8], ["es_d08_name_card", 13.4], ["es_d09_after", 15.0]]:
		es.advance(beat[1] - es.t)
		await frames(6)
		await save(beat[0])
	es.set_process(true)
	es.finish_now()
	await frames(10)
	# The body where Sam fell, with the bag and the note.
	player.global_position = Vector2(300, 560)
	await frames(10)
	await save("body_belongings")
	await hour(23.0, Vector2(300, 560))
	await save("body_night")
	await hour(12.0, Vector2(300, 560))
	var body = game.get_node("World/Remains").get_remains()[0]
	body.look(player)
	await frames(5)
	await save("body_note")
	game.get_node("HUD").get_tree().call_group("note_panel", "close")
	await frames(3)
	# Collapse, for the sequence too.
	await hour(12.0, Vector2(300, 700))
	game.get_node("LifeState").collapses = 0
	stats.thirst = 0.0
	stats.damage_health(1000.0)
	await frames(3)
	es.set_process(false)
	for beat in [["es_c1_falling", 0.6], ["es_c2_line_1", 1.5], ["es_c3_line_2", 2.6]]:
		es.advance(beat[1] - es.t)
		await frames(4)
		await save(beat[0])
	es.finish_now()
	es.set_process(true)

func clear_feed() -> void:
	var box = game.get_node("HUD/JournalMargin/JournalPanel/JournalBox")
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	game.get_node("HUD/JournalMargin/JournalPanel").visible = false

func hour(h: float, at: Vector2) -> void:
	tm.time_of_day = h
	tm.time_changed.emit(h, tm.day)
	player.global_position = at
	await frames(12)

func frames(n: int) -> void:
	for i in n: await process_frame

func save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
