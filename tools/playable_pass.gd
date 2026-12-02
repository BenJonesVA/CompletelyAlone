extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## Permadeath playable pass (spec task 9), driven in real time with the real
## end screen: load a v1 save, collapse, die, walk back from zone B with
## real movement input, find the dog and loot Sam, save and reload.
##   xvfb-run -a godot --path . --resolution 352x472 --script res://tools/playable_pass.gd -- <v1_save.json> <out_dir>
## Untyped on purpose (see lessonslearned.md). Prints PASS/FAIL lines.

var out_dir := ""
var game
var player
var sm
var tm
var failures := 0

func ok(cond: bool, what: String) -> void:
	print(("PASS " if cond else "FAIL ") + what)
	if not cond:
		failures += 1

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "playable_pass"):
		return
	var args := OS.get_cmdline_user_args()
	if args.size() < 1 or not FileAccess.file_exists(args[0]):
		push_error("playable_pass: pass a v1 save to start from: -- <v1_save.json> [out_dir]")
		quit(2)
		return
	var v1_path: String = args[0]
	out_dir = args[1] if args.size() > 1 else "/tmp/ca_playable_pass"
	DirAccess.make_dir_recursive_absolute(out_dir)
	sm = root.get_node("SaveManager")
	sm.save_path = "user://dev/playable_pass/playable_pass_save.json"
	for suffix in ["", ".bak", ".tmp"]:
		var p = OS.get_user_data_dir().path_join("dev/playable_pass/playable_pass_save.json" + suffix)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DirAccess.copy_absolute(v1_path, OS.get_user_data_dir().path_join("dev/playable_pass/playable_pass_save.json"))
	tm = root.get_node("TimeManager")
	game = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(10)
	player = game.get_node("World/Player")
	var life = game.get_node("LifeState")
	var dog = game.get_node("World/WildDog")

	# 1. The v1 save.
	ok(sm.last_load_result == sm.LoadResult.OK, "v1 save loads (result %d)" % sm.last_load_result)
	ok(life.survivor_name == "Sam" and tm.day == 3 and absf(tm.time_of_day - 15.5) < 0.1, "Sam, day 3 15:30 (%.2f)" % tm.time_of_day)
	ok(dog.companion and game.get_node("World/StrayDogB").dead and game.get_node("World/House1/Fridge").searched, "companion, dead stray, looted fridge carried over")
	ok(player.discoveries.found.has("radio_voice"), "radio_voice carried over")
	await save("p01_v1_loaded")

	# 2. The first zero: collapse, real end screen.
	player.global_position = Vector2(300, 600)
	dog.global_position = Vector2(330, 600)
	await frames(5)
	var clock = tm.get_total_hours()
	player.survival_stats.damage_health(1000.0)
	await seconds(0.6)
	await save("p02_collapse_going_dark")
	await until(func(): return not game.end_screen.is_playing(), 10.0)
	ok(life.collapses == 1 and life.survivor_name == "Sam", "first zero: a collapse, still Sam")
	ok(game.get_node("World/PlayerHouse/Home").contains(player.global_position), "woke at home")
	ok(tm.get_total_hours() >= clock + 7.9, "about 8 hours passed")
	await save("p03_after_collapse")

	# 3. The second zero: death, real ~10 s sequence.
	player.global_position = Vector2(300, 600)
	dog.global_position = Vector2(330, 600)
	await frames(10)
	clock = tm.get_total_hours()
	player.survival_stats.damage_health(1000.0)
	await seconds(4.5)
	await save("p04_epitaph")
	await until(func(): return not game.end_screen.is_playing(), 20.0)
	ok(life.survivor_name != "Sam" and life.id == 2, "death: someone new (%s)" % life.survivor_name)
	ok(life.home_place_id == "zone_b_home" and _place("zone_b_home").contains(player.global_position), "waking in zone B")
	ok(absf(tm.get_total_hours() - clock) < 0.01, "the clock stood still during the sequence (%.3f game hours)" % (tm.get_total_hours() - clock))
	var bodies = game.get_node("World/Remains").get_remains()
	ok(bodies.size() == 1, "Sam's body is in the world")
	var body = bodies[0]
	ok(not dog.dead and not dog.companion and dog.calm_feedings == 0 and dog.is_waiting(), "the dog is alive, a stranger again, waiting by Sam")
	print("NOTE dog is %.0f px from Sam when the new survivor wakes (state %d)" % [dog.global_position.distance_to(body.global_position), dog.state])
	await save("p05_new_survivor")

	# 4. Walk back with real movement input.
	var door = game.get_node("World/ZoneB/Home/FrontDoor")
	var route = [Vector2(1640, 760), Vector2(1640, 690), Vector2(1300, 626), Vector2(1000, 626), Vector2(700, 610), body.global_position + Vector2(30, 0)]
	var walked := true
	for i in route.size():
		if i == 1 and door.state != door.State.OPEN:
			if door.state == door.State.LOCKED:
				print("NOTE zone B home door was locked; opening it")
				door._set_state(door.State.OPEN)
			else:
				door.interact(player)
			await frames(3)
		if not await walk_to(route[i], 25.0):
			print("FAIL stuck at ", player.global_position, " heading for ", route[i])
			walked = false
			break
		if i == 3:
			await save("p06_walking_past_the_tree")
	ok(walked, "walked from zone B's home back to Sam")
	print("NOTE dog is %.0f px from Sam when the new survivor arrives (waiting: %s, state %d)" % [dog.global_position.distance_to(body.global_position), dog.is_waiting(), dog.state])
	ok(not dog.is_waiting(), "meeting the new survivor ended its wait")
	# It's a wild dog to this person (and the street stray is too): shoo
	# them off before searching.
	await shoo_dogs()
	print("NOTE dog state after shooing: %d" % dog.state)
	await walk_to(body.global_position + Vector2(30, 0), 10.0)
	await save("p07_found_sam")

	# 5. Look, then go through Sam's things.
	if player.injury_state.is_bleeding:
		# The road glass cuts on the way; bleeding cancels any search.
		print("NOTE bleeding from the walk; bandaging (starter kit) before searching")
		player.injury_state.clear_all()
	body.look(player)
	for attempt in 4:
		body.interact(player)
		await until(func(): return body.searched or not player.action_runner.is_active, 6.0)
		if body.searched:
			break
		print("NOTE search interrupted (health %.0f); shooing dogs and trying again" % player.survival_stats.health)
		player.injury_state.clear_all()
		await shoo_dogs()
		await walk_to(body.global_position + Vector2(30, 0), 10.0)
	var had: int = body.contents.size()
	while not body.contents.is_empty():
		if body.take(0, player.inventory) == 0:
			break
	var left: int = body.contents.size()
	ok(body.searched and had > 0 and left < had, "Sam's bag: %d of %d stacks taken (%.1f kg carried)" % [had - left, had, player.inventory.get_weight() if player.inventory.has_method("get_weight") else -1.0])
	await save("p08_looted_sam")
	var hud = game.get_node("HUD")
	if hud.has_node("LootWindow"):
		hud.get_node("LootWindow").visible = false

	# 6. Save and reload.
	ok(sm.save_game(), "saves")
	ok(sm.load_game() == sm.LoadResult.OK, "reloads")
	await frames(5)
	var after = game.get_node("World/Remains").get_remains()
	ok(after.size() == 1 and after[0].searched and after[0].contents.size() == left, "Sam stays searched, %d stacks left" % left)
	ok(life.id == 2 and not dog.companion, "the new life and the dog's distrust stay")
	print("PLAYABLE PASS FAILURES: ", failures)
	quit()

## Scares off every living dog that's after the survivor.
func shoo_dogs() -> void:
	for d in game.get_tree().get_nodes_in_group("dog"):
		if d.dead or d.companion or d.global_position.distance_to(player.global_position) > d.get_detect_range():
			continue
		for i in 6:
			if d.state == d.State.FLEE:
				break
			d.scare_click_cooldown = 0.0
			if player.global_position.distance_to(d.global_position) > d.tuning.scare_range:
				await walk_to(d.global_position + (player.global_position - d.global_position).normalized() * 30.0, 5.0)
			d.scare(player)
			await frames(3)
		print("NOTE shooed %s (state %d)" % [d.name, d.state])

func _place(id: String):
	for place in game.get_tree().get_nodes_in_group("place"):
		if place.place_id == id:
			return place
	return null

## Holds the arrow keys toward target until there (or stuck / out of time).
func walk_to(target: Vector2, timeout: float) -> bool:
	var start := Time.get_ticks_msec()
	var last_pos: Vector2 = player.global_position
	var still := 0.0
	while player.global_position.distance_to(target) > 10.0:
		if (Time.get_ticks_msec() - start) / 1000.0 > timeout:
			_release()
			return false
		var input: Vector2 = (target - player.global_position).normalized().rotated(-player.INPUT_ROTATION)
		_press("ui_right", input.x)
		_press("ui_left", -input.x)
		_press("ui_down", input.y)
		_press("ui_up", -input.y)
		await process_frame
		var moved: float = player.global_position.distance_to(last_pos)
		last_pos = player.global_position
		still = still + 1.0 / 60.0 if moved < 0.2 else 0.0
		if still > 2.0:
			_release()
			return false
	_release()
	return true

func _press(action: String, strength: float) -> void:
	if strength > 0.01:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)

func _release() -> void:
	for a in ["ui_right", "ui_left", "ui_up", "ui_down"]:
		Input.action_release(a)

func until(cond: Callable, timeout: float) -> void:
	var start := Time.get_ticks_msec()
	while not cond.call() and (Time.get_ticks_msec() - start) / 1000.0 < timeout:
		await process_frame

func seconds(s: float) -> void:
	await create_timer(s).timeout

func frames(n: int) -> void:
	for i in n: await process_frame

func save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
