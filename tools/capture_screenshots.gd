extends SceneTree

## Renders the world scene in a real window and saves screenshots, so visual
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
	var game = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.get_node("World/WildDog").process_mode = Node.PROCESS_MODE_DISABLED
	var player = game.get_node("World/Player")
	var tm = root.get_node("TimeManager")
	var hud = game.get_node("HUD")
	for i in 20: await process_frame
	await _save(out_dir, "day")

	player.global_position = Vector2(160, 250)
	for i in 10: await process_frame
	await _save(out_dir, "doorway")

	tm.time_of_day = 22.0
	tm.time_changed.emit(22.0, tm.day)
	for i in 10: await process_frame
	await _save(out_dir, "night")
	tm.time_of_day = 12.0
	tm.time_changed.emit(12.0, tm.day)

	# The gate and the street beyond it.
	player.global_position = Vector2(160, 420)
	game.get_node("World/Yard/Gate").interact(player)
	for i in 10: await process_frame
	await _save(out_dir, "gate")

	player.global_position = Vector2(200, 600)
	for i in 10: await process_frame
	await _save(out_dir, "street")

	# The blue house: locked, the context menu up.
	var door2 = game.get_node("World/House2/FrontDoor")
	player.global_position = door2.global_position + Vector2(0, -36)
	for i in 5: await process_frame
	hud.get_node("ContextMenu").show_actions(door2.get_actions(player), door2, player)
	for i in 5: await process_frame
	await _save(out_dir, "locked_door")
	hud.get_node("ContextMenu").hide()

	# Inside house 1, mid-search, then the loot window.
	var cupboard = game.get_node("World/House1/KitchenCupboard")
	player.global_position = cupboard.global_position + Vector2(20, 30)
	cupboard.interact(player)
	for i in 30: await process_frame
	await _save(out_dir, "searching")
	player.get_node("ActionRunner")._process(10.0)
	var inv = player.get_node("Inventory")
	for item in ["canned_food", "bottled_water", "canned_beans", "crackers"]:
		inv.add_item(load("res://resources/items/%s.tres" % item), 5)
	for i in 5: await process_frame
	await _save(out_dir, "loot_window")

	# The forced door of the cream house.
	var door3 = game.get_node("World/House3/FrontDoor")
	door3._set_state(door3.State.FORCED)
	player.global_position = door3.global_position + Vector2(0, -40)
	hud.get_node("LootWindow").close()
	for i in 10: await process_frame
	await _save(out_dir, "forced_door")

	if FileAccess.file_exists("user://screenshot_save.json"):
		DirAccess.remove_absolute(OS.get_user_data_dir().path_join("screenshot_save.json"))
	print("Screenshots saved to ", out_dir)
	quit()

func _save(dir: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(dir.path_join(name + ".png"))
