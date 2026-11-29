extends SceneTree

## Renders the home scene in a real window and saves screenshots, so visual
## changes can be checked without a manual playtest. Run from the project root:
##   godot --path . --script res://tools/capture_screenshots.gd
## Output: <user data dir>/screenshots/*.png (path is printed). Uses its own
## save file. Untyped on purpose -- see lessonslearned.md (--script entry
## points compile before autoloads exist).

func _initialize() -> void:
	var out_dir := OS.get_user_data_dir().path_join("screenshots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.get_node("SaveManager").save_path = "user://screenshot_save.json"
	root.get_node("TimeManager").reset()
	var home = load("res://scenes/locations/home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	home.get_node("World/WildDog").process_mode = Node.PROCESS_MODE_DISABLED
	var player = home.get_node("World/Player")
	var tm = root.get_node("TimeManager")
	for i in 20: await process_frame
	await _save(out_dir, "day")

	player.global_position = Vector2(160, 250)
	for i in 10: await process_frame
	await _save(out_dir, "doorway")

	player.global_position = Vector2(160, 112)
	tm.time_of_day = 22.0
	tm.time_changed.emit(22.0, tm.day)
	for i in 10: await process_frame
	await _save(out_dir, "night")

	tm.time_of_day = 12.0
	tm.time_changed.emit(12.0, tm.day)
	player.get_node("InjuryState").start_bleeding()
	player.get_node("InjuryState").start_sprain()
	home.get_node("HUD/CharacterScreen").toggle()
	for i in 5: await process_frame
	await _save(out_dir, "body_screen")

	home.get_node("HUD/CharacterScreen").toggle()
	var inv = player.get_node("Inventory")
	for item in ["bandage", "canned_food", "foraged_food", "elastic_wrap", "antiseptic", "antibiotics"]:
		inv.add_item(load("res://resources/items/%s.tres" % item), 2)
	root.get_node("Notifier").send("The dog bites you! You're bleeding.")
	inv.use_item(0, player)
	for i in 5: await process_frame
	await _save(out_dir, "procedure")

	if FileAccess.file_exists("user://screenshot_save.json"):
		DirAccess.remove_absolute(OS.get_user_data_dir().path_join("screenshot_save.json"))
	print("Screenshots saved to ", out_dir)
	quit()

func _save(dir: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(dir.path_join(name + ".png"))
