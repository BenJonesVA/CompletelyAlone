extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## UI / presentation captures at the native 352x472, for before/after
## comparisons of HUD, theme, grading and lighting. Run from the project root:
##   xvfb-run -a godot --path . --resolution 352x472 --script res://tools/capture_ui_shots.gd -- <out_dir>
## Uses its own throwaway save. Untyped on purpose (see lessonslearned.md).

var out_dir := ""
var game
var player
var tm
var hud

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "capture_ui_shots"):
		return
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "/tmp/ca_ui_shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sm = root.get_node("SaveManager")
	sm.save_path = "user://dev/capture_ui_shots/ui_shots_save.json"
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(sm.save_path + suffix):
			DirAccess.remove_absolute(OS.get_user_data_dir().path_join("dev/capture_ui_shots/ui_shots_save.json" + suffix))
	root.get_node("TimeManager").reset()
	game = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for d in ["WildDog", "StrayDogA", "StrayDogB"]:
		game.get_node("World/" + d).process_mode = Node.PROCESS_MODE_DISABLED
	player = game.get_node("World/Player")
	tm = root.get_node("TimeManager")
	tm.set_process(false)
	hud = game.get_node("HUD")
	for i in 20: await process_frame

	await shot("01_boot_hud", 7.0, Vector2(160, 112))
	for line in ["You wake in your own bed.", "The house is very quiet.", "Something in your chest loosens a little.", "It's hard to care about anything.", "You count the days since you last heard a voice."]:
		root.get_node("Notifier").send(line)
	await shot("02_journal_over_street_noon", 12.0, Vector2(200, 600))
	await shot("03_street_noon", 12.0, Vector2(-100, 600))
	# Interiors by day.
	await shot("04_interior_player_house_day", 12.0, Vector2(160, 112))
	await shot("05_interior_house1_day", 12.0, game.get_node("World/House1/UnfinishedMeal").global_position + Vector2(30, -30))
	var house2 = game.get_node("World/House2")
	house2.get_node("FrontDoor")._set_state(house2.get_node("FrontDoor").State.OPEN)
	await shot("06_interior_house2_day", 12.0, house2.get_node("RemainsInBed").global_position + Vector2(-40, -30))
	# The long journal note.
	house2.get_node("Journal").interact(player)
	await frames(5)
	await save("07_lore_note_long_journal")
	hud.get_node("NotePanel").close()
	var h1 = game.get_node("World/House1")
	h1.get_node("PhotoFrame").interact(player)
	await frames(5)
	await save("08_lore_photo_note")
	hud.get_node("NotePanel").close()
	# Loot window.
	var inv = player.inventory
	for it in ["canned_food", "bottled_water", "canned_beans", "crackers", "bandage", "milk"]:
		inv.add_item(load("res://resources/items/%s.tres" % it), 2)
	var fridge = game.get_node("World/PlayerHouse/Fridge")
	player.global_position = fridge.global_position + Vector2(20, 30)
	fridge.searched = true
	fridge.contents = [{"item": load("res://resources/items/milk.tres"), "count": 1}, {"item": load("res://resources/items/apple.tres"), "count": 3}]
	fridge.contents_changed.emit(fridge.contents)
	fridge._open_window(player)
	await frames(6)
	await save("09_loot_window")
	hud.get_node("LootWindow").close()
	# Context menu.
	var door2 = game.get_node("World/House2/FrontDoor")
	door2._set_state(door2.State.LOCKED)
	player.global_position = door2.global_position + Vector2(0, -36)
	await frames(5)
	hud.get_node("ContextMenu").show_actions(door2.get_actions(player), door2, player)
	await frames(5)
	await save("10_context_menu")
	hud.get_node("ContextMenu").hide()
	# A treatment procedure.
	player.global_position = Vector2(160, 112)
	player.injury_state.start_bleeding()
	await frames(3)
	inv.use_item(inv.slots.find_custom(func(s): return s != null and s["item"].display_name == "Bandage"), player)
	await frames(6)
	await save("11_procedure")
	player.procedure_runner.cancel()
	player.injury_state.clear_all()
	# Body screen, critical stats, collapse-adjacent HUD.
	hud.get_node("CharacterScreen").toggle()
	await frames(5)
	await save("12_body_screen")
	hud.get_node("CharacterScreen").toggle()
	player.survival_stats.hunger = 8.0
	player.survival_stats.thirst = 12.0
	player.survival_stats.stat_changed.emit("hunger", 8.0)
	player.survival_stats.stat_changed.emit("thirst", 12.0)
	await frames(5)
	await save("13_hud_critical")
	player.survival_stats.hunger = 100.0
	player.survival_stats.thirst = 100.0
	player.survival_stats.stat_changed.emit("hunger", 100.0)
	player.survival_stats.stat_changed.emit("thirst", 100.0)
	# Night.
	await shot("14_street_night_23h", 23.0, Vector2(200, 600))
	await shot("15_home_night_23h", 23.0, Vector2(160, 112))
	await shot("16_house1_night_23h", 23.0, h1.get_node("UnfinishedMeal").global_position + Vector2(30, -30))
	var stray = game.get_node("World/StrayDogA")
	stray.global_position = Vector2(-260, 600)
	game.get_node("World/StrayDogB").global_position = Vector2(-150, 640)
	await shot("17_strays_night_23h", 23.0, Vector2(-200, 560))
	await shot("18_street_dusk_20h", 20.0, Vector2(200, 600))
	# Against the front wall of the player's house: walls fade and the
	# figure is outlined where a wall is drawn over them.
	var behind_wall := _behind_front_wall(game.get_node("World/PlayerHouse/WallArt"))
	await shot("19_occluded_outline_day", 12.0, behind_wall)
	await shot("20_occluded_outline_night", 23.0, behind_wall)
	await shot("21_house1_lantern_night_23h", 23.0, h1.get_node("UnfinishedMeal").global_position + Vector2(60, 20))
	print("Saved to ", out_dir)
	quit()

## A logical spot just behind (screen-wise) one of the building's lowest walls,
## so that wall is drawn over the player.
func _behind_front_wall(art: Node) -> Vector2:
	var lowest: Sprite2D = art._sprites[0]
	for sprite in art._sprites:
		if sprite.global_position.y > lowest.global_position.y:
			lowest = sprite
	var best: Sprite2D = lowest
	for sprite in art._sprites:
		# Halfway along a front wall: the corner itself is a poor example.
		if sprite.global_position.y > lowest.global_position.y - 40.0 and absf(sprite.global_position.x - lowest.global_position.x) > 70.0:
			best = sprite
			break
	return IsoProjection.unproject(best.global_position + Vector2(0, -14))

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
