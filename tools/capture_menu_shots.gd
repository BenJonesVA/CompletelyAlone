extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## Screenshots for the menus batch: the main menu with and without a save,
## the New Game warning, Settings (both ways in), the pause menu, the Zone B
## doorstep (bouquet and sign) and a body on a bed, at the native 352x472:
##   xvfb-run -a godot --path . --resolution 352x472 --script res://tools/capture_menu_shots.gd -- <out_dir>
## Uses its own throwaway save and settings file. Untyped on purpose.

var out_dir := ""
var sm
var tm

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "capture_menu_shots"):
		return
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "/tmp/ca_menu_shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	sm = root.get_node("SaveManager")
	sm.save_path = "user://dev/capture_menu_shots/menu_shots_save.json"
	var st = root.get_node("Settings")
	st.path = "user://dev/capture_menu_shots/menu_shots_settings.cfg"
	for p in [sm.save_path, sm.backup_path(), sm.temp_path(), st.path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	st.reset_to_defaults()
	tm = root.get_node("TimeManager")
	tm.reset()
	# Main menu, no save.
	var menu = await show_menu()
	await save("menu_01_no_save")
	menu.queue_free()
	await frames(2)
	# Make a real save from a world, then the menu again.
	var game = await show_world()
	sm.save_game()
	game.queue_free()
	await frames(3)
	menu = await show_menu()
	await save("menu_02_with_save")
	menu.new_game_button.pressed.emit()
	await frames(4)
	await save("menu_03_overwrite_warning")
	menu.close_confirm()
	menu.open_settings()
	await frames(4)
	await save("menu_04_settings_from_main_menu")
	menu.queue_free()
	await frames(2)
	# In the world: the pause menu and its Settings.
	game = await show_world()
	var player = game.get_node("World/Player")
	tm.time_of_day = 12.0
	tm.time_changed.emit(12.0, tm.day)
	player.global_position = Vector2(160, 600)
	await frames(10)
	game.pause_menu.open()
	await frames(4)
	await save("menu_05_pause")
	game.pause_menu.open_settings()
	await frames(4)
	await save("menu_06_pause_settings")
	game.pause_menu.back()
	game.pause_menu.close()
	await frames(4)
	# The Zone B doorstep: bouquet and sign; then the sign's note.
	player.global_position = Vector2(1640, 650)
	await frames(12)
	await save("doorstep_01_bouquet_and_sign")
	var hb = game.get_node("World/ZoneB/Home")
	hb.get_node("WiltedBouquet").interact(player)
	await frames(4)
	await save("doorstep_02_bouquet_look")
	hb.get_node("BackSoonSign").interact(player)
	await frames(4)
	await save("doorstep_03_sign_note")
	get_first_node_in_group_close(game)
	await frames(2)
	# A body on the bed in Sam's house, by day and night.
	var bed = game.get_node("World/PlayerHouse/Bed")
	var rec := {"id": 7, "name": "Ines", "zone_id": "zone_a", "place_id": "", "position": [bed.global_position.x, bed.global_position.y],
		"on_bed": true, "started_at_hours": 31.0, "died_at_hours": 60.0, "cause_id": "infection",
		"cause_text": "Fever. The wound was never clean.", "heard_voice": false, "journal": [], "inventory": [], "looted": false}
	game.get_node("World/Remains").add_body(rec)
	player.global_position = bed.global_position + Vector2(-50, 40)
	await frames(12)
	await save("bed_body_day")
	tm.time_of_day = 23.0
	tm.time_changed.emit(23.0, tm.day)
	await frames(8)
	await save("bed_body_night")
	for p in [sm.save_path, sm.backup_path(), sm.temp_path(), st.path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	quit()

func get_first_node_in_group_close(game) -> void:
	var panel = game.get_tree().get_first_node_in_group("note_panel")
	if panel != null:
		panel.close()

func show_menu():
	var menu = load("res://scenes/ui/main_menu.tscn").instantiate()
	menu.start_callable = func(): pass
	root.add_child(menu)
	current_scene = menu
	await frames(6)
	return menu

func show_world():
	var game = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for d in ["WildDog", "StrayDogA", "StrayDogB"]:
		game.get_node("World/" + d).process_mode = Node.PROCESS_MODE_DISABLED
	tm.set_process(false)
	await frames(20)
	return game

func frames(n: int) -> void:
	for i in n: await process_frame

func save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
