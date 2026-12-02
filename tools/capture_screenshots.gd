extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## Renders the world scene in a real window and saves screenshots, so visual
## changes can be checked without a manual playtest. Run from the project root:
##   godot --path . --script res://tools/capture_screenshots.gd
## Output: <user data dir>/screenshots/*.png (path is printed). Uses its own
## save file. Untyped on purpose -- see lessonslearned.md (--script entry
## points compile before autoloads exist).

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "capture_screenshots"):
		return
	var out_dir := OS.get_user_data_dir().path_join("dev/capture_screenshots/screenshots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.get_node("SaveManager").save_path = "user://dev/capture_screenshots/screenshot_save.json"
	root.get_node("TimeManager").reset()
	var game = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.get_node("World/WildDog").process_mode = Node.PROCESS_MODE_DISABLED
	for stray in ["StrayDogA", "StrayDogB"]:
		game.get_node("World/" + stray).process_mode = Node.PROCESS_MODE_DISABLED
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

	# 4b: the story inside the houses, hazards, spoiled food, night strays.
	var house2 = game.get_node("World/House2")
	house2.get_node("FrontDoor")._set_state(house2.get_node("FrontDoor").State.OPEN)
	player.global_position = house2.get_node("RemainsInBed").global_position + Vector2(-40, -30)
	for i in 10: await process_frame
	await _save(out_dir, "remains_bed")
	house2.get_node("Journal").interact(player)
	for i in 5: await process_frame
	await _save(out_dir, "note_panel")
	hud.get_node("NotePanel").close()

	player.global_position = door3.global_position + Vector2(80, 140)
	for i in 10: await process_frame
	await _save(out_dir, "house3_floor_remains")

	var house1 = game.get_node("World/House1")
	player.global_position = house1.get_node("UnfinishedMeal").global_position + Vector2(30, -30)
	for i in 10: await process_frame
	await _save(out_dir, "house1_meal_glass")
	house1.get_node("PhotoFrame").interact(player)
	for i in 5: await process_frame
	await _save(out_dir, "photo_note")
	hud.get_node("NotePanel").close()

	for i in inv.slots.size():
		inv.slots[i] = null
	var milk = load("res://resources/items/milk.tres")
	inv.add_item(milk, 1, 0.0)
	inv.add_item(milk, 1, 30.0)
	inv.add_item(milk, 1, 90.0)
	inv.add_item(load("res://resources/items/bread.tres"), 1, 100.0)
	inv.add_item(load("res://resources/items/apple.tres"), 3, 0.0)
	inv.add_item(load("res://resources/items/sliced_ham.tres"), 1, 120.0)
	var illness = player.get_node("IllnessState")
	illness.severity = 2
	illness.recovery_hours = 20.0
	illness.illness_changed.emit()
	hud.get_node("CharacterScreen").toggle()
	for i in 5: await process_frame
	await _save(out_dir, "spoiled_food_illness")
	hud.get_node("CharacterScreen").toggle()

	tm.time_of_day = 23.0
	tm.time_changed.emit(23.0, tm.day)
	var stray = game.get_node("World/StrayDogA")
	stray.global_position = Vector2(-560, 600)
	player.global_position = Vector2(-600, 520)
	for i in 10: await process_frame
	await _save(out_dir, "night_street_car")

	# 5a: home comforts, a keepsake set out, the stove's menu.
	tm.time_of_day = 12.0
	tm.time_changed.emit(12.0, tm.day)
	var hope = player.get_node("HopeState")
	var keepsakes = game.get_node("World/Keepsakes")
	keepsakes.spawn(load("res://resources/items/keepsake_family_photo.tres"), Vector2(200, 40))
	keepsakes.spawn(load("res://resources/items/keepsake_childs_drawing.tres"), Vector2(216, 40))
	player.global_position = Vector2(70, 90)
	inv.add_item(load("res://resources/items/canned_food.tres"))
	inv.add_item(load("res://resources/items/bread.tres"))
	inv.add_item(load("res://resources/items/sliced_ham.tres"))
	inv.add_item(load("res://resources/items/book_poems.tres"))
	var stove = game.get_node("World/PlayerHouse/Stove")
	for i in 10: await process_frame
	hud.get_node("ContextMenu").show_actions(stove.get_actions(player), stove, player)
	for i in 5: await process_frame
	await _save(out_dir, "home_comforts")
	hud.get_node("ContextMenu").hide()

	# The same room, steady vs hopeless.
	hope.set_hope(70.0)
	hud._update_hope_overlay(1.0)
	for i in 5: await process_frame
	await _save(out_dir, "hope_steady")
	hope.set_hope(5.0)
	hud._update_hope_overlay(1.0)
	for i in 5: await process_frame
	await _save(out_dir, "hope_hopeless")
	hud.get_node("CharacterScreen").toggle()
	for i in 5: await process_frame
	await _save(out_dir, "hope_mood_line")
	hud.get_node("CharacterScreen").toggle()

	# 5b: the companion beside you, asleep by the bed, and the radio.
	# Healthy and steady, so the frames show the dog, not the earlier misery.
	var body = player.get_node("SurvivalStats")
	body.restore_hunger(100.0)
	body.restore_thirst(100.0)
	body.restore_fatigue(100.0)
	body.restore_health(100.0)
	player.get_node("IllnessState").clear_all()
	player.get_node("InjuryState").clear_all()
	hope.set_hope(70.0)
	hud._update_hope_overlay(1.0)
	tm.time_of_day = 12.0
	tm.time_changed.emit(12.0, tm.day)
	var yard_dog = game.get_node("World/WildDog")
	yard_dog.companion = true
	yard_dog.last_fed_day = tm.day
	yard_dog.state = yard_dog.State.FOLLOW
	player.global_position = Vector2(160, 330)
	yard_dog.global_position = player.global_position + Vector2(-34, 6)
	for i in 10: await process_frame
	await _save(out_dir, "dog_beside_you")
	tm.time_of_day = 23.0
	tm.time_changed.emit(23.0, tm.day)
	var bed = game.get_node("World/PlayerHouse/Bed")
	player.global_position = bed.global_position + Vector2(-50, -10)
	hope.entered_place(game.get_node("World/PlayerHouse/Home"))
	yard_dog._bed_down()
	for i in 10: await process_frame
	await _save(out_dir, "dog_asleep_by_bed")
	tm.time_of_day = 12.0
	tm.time_changed.emit(12.0, tm.day)
	var radio = game.get_node("World/PlayerHouse/Radio")
	player.global_position = radio.global_position + Vector2(-10, 30)
	radio.tune(player)
	for i in 10: await process_frame
	await _save(out_dir, "radio")
	player.get_node("ActionRunner").cancel()
	# Park the dogs again.
	yard_dog.companion = false
	yard_dog.global_position = yard_dog.home_position
	yard_dog.state = yard_dog._idle_state()

	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists("user://dev/capture_screenshots/screenshot_save.json" + suffix):
			DirAccess.remove_absolute(OS.get_user_data_dir().path_join("dev/capture_screenshots/screenshot_save.json" + suffix))
	print("Screenshots saved to ", out_dir)
	quit()

func _save(dir: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(dir.path_join(name + ".png"))
