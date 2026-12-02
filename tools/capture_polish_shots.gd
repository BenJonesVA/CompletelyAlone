extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## Screenshots for the polish batch (art's sprites and the mockup's menus),
## at the native 352x472:
##   xvfb-run -a godot --path . --resolution 352x472 --script res://tools/capture_polish_shots.gd -- <out_dir>
## Runs on its own throwaway save and settings (DevSaveGuard). Untyped on
## purpose (see lessonslearned.md).

var out_dir := ""
var sm
var tm
var st
var game
var player

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "capture_polish_shots"):
		return
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "/tmp/ca_polish_shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	sm = root.get_node("SaveManager")
	st = root.get_node("Settings")
	tm = root.get_node("TimeManager")
	clear_save()
	st.reset_to_defaults()
	st.set_volume("master_volume", 0.8)
	st.set_volume("music_volume", 0.5)
	st.set_volume("sfx_volume", 0.65)
	tm.reset()
	# Main menu without a save, then with one ("Ines, day 4").
	var menu = await show_menu()
	await save("menu_no_save")
	menu.queue_free()
	await frames(2)
	game = await show_world(false)
	game.get_node("LifeState").survivor_name = "Ines"
	tm.day = 4
	tm.time_of_day = 21.0
	sm.save_game()
	game.queue_free()
	await frames(3)
	menu = await show_menu()
	await save("menu_with_save")
	menu.open_settings()
	await frames(4)
	menu.settings_panel.sliders["music_volume"].grab_focus()
	await frames(4)
	await save("settings_music_focused")
	menu.settings_panel.sliders["master_volume"].grab_focus()
	await frames(4)
	await save("settings_master_focused")
	menu.settings_panel.back_button.pressed.emit()
	await frames(2)
	menu.queue_free()
	await frames(2)
	# The world: the HUD pause button, the doorstep, the lamp, Zone B at night.
	tm.reset()
	game = await show_world(true)
	player = game.get_node("World/Player")
	set_time(12.0)
	player.global_position = Vector2(160, 600)
	await frames(12)
	await save("hud_pause_button")
	game.get_node("HUD").pause_button.pressed.emit()
	await frames(4)
	await save("hud_pause_menu")
	game.pause_menu.close()
	await frames(2)
	player.global_position = Vector2(1640, 650)
	await frames(14)
	await save("doorstep_day")
	player.global_position = Vector2(1640, 668)
	await frames(14)
	await save("doorstep_day_close")
	set_time(23.0)
	player.global_position = Vector2(1200, 600)
	await frames(14)
	await save("lamp_night")
	for spot in [["lamp_night_connector", Vector2(1100, 626)], ["lamp_night_far", Vector2(980, 626)], ["lamp_night_zoneb", Vector2(1400, 626)]]:
		player.global_position = spot[1]
		await frames(14)
		await save(spot[0])
	player.global_position = Vector2(1200, 600)
	set_time(19.5)
	await frames(10)
	await save("lamp_dusk")
	set_time(12.0)
	await frames(10)
	await save("lamp_day")
	set_time(23.0)
	set_time(23.0)
	player.global_position = Vector2(1640, 650)
	await frames(14)
	await save("zone_b_night_doorstep")
	player.global_position = Vector2(1960, 600)
	await frames(14)
	await save("zone_b_night_street")
	# The dog beside the body after a death handoff.
	set_time(12.0)
	var DC = load("res://scripts/life/death_cause.gd")
	var dog = game.get_node("World/WildDog")
	game.get_node("World/Remains").apply_bodies([])
	var street := Vector2(300, 590)
	player.global_position = street
	dog.calm_feedings = dog.feedings_needed()
	dog.companion = true
	dog.state = dog.State.FOLLOW
	dog.global_position = street + Vector2(20, 0)
	game.handoff(DC.make("thirst"))
	await frames(6)
	player.global_position = street + Vector2(-70, -50)
	await frames(16)
	print("dog at ", dog.global_position, " waiting ", dog.is_waiting(), " body at ", street)
	await save("dog_by_body_day")
	set_time(23.0)
	await frames(10)
	await save("dog_by_body_night")
	clear_save()
	quit()

func clear_save() -> void:
	for p in [sm.save_path, sm.backup_path(), sm.temp_path()]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

func set_time(h: float) -> void:
	tm.time_of_day = h
	tm.time_changed.emit(h, tm.day)

func show_menu():
	var menu = load("res://scenes/ui/main_menu.tscn").instantiate()
	menu.start_callable = func(): pass
	root.add_child(menu)
	current_scene = menu
	await frames(6)
	return menu

func show_world(keep_dog: bool):
	var g = load("res://scenes/world/world.tscn").instantiate()
	g.skip_presentation = true
	root.add_child(g)
	current_scene = g
	for d in ["StrayDogA", "StrayDogB"] + ([] if keep_dog else ["WildDog"]):
		g.get_node("World/" + d).process_mode = Node.PROCESS_MODE_DISABLED
	tm.set_process(false)
	await frames(20)
	return g

func frames(n: int) -> void:
	for i in n: await process_frame

func save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
