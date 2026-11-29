extends SceneTree

## Headless regression suite. Run from the project root:
##   godot --headless --script res://tests/run_tests.gd
## Exits with the number of failed checks (0 = all passed). Uses its own save
## file, so it never touches a real playthrough.
##
## Deliberately untyped against game classes: a --script entry point is
## compiled before autoloads exist, so naming SurvivalStats etc. here would
## fail on their TimeManager/Notifier references.

const TEST_SAVE := "user://test_save.json"

var failures := 0
var home: Node
var player: Node
var stats
var injuries
var runner
var inv
var hud: Node
var dog: Node

func check(cond: bool, label: String) -> void:
	if cond:
		print("  PASS ", label)
	else:
		failures += 1
		print("  FAIL ", label)

func section(name: String) -> void:
	print(name)

func _initialize() -> void:
	seed(1234)
	var save_manager = root.get_node("SaveManager")
	save_manager.save_path = TEST_SAVE
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	root.get_node("TimeManager").reset()
	home = load("res://scenes/locations/home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	await process_frame
	player = home.get_node("World/Player")
	stats = player.get_node("SurvivalStats")
	injuries = player.get_node("InjuryState")
	runner = player.get_node("ProcedureRunner")
	inv = player.get_node("Inventory")
	hud = home.get_node("HUD")
	dog = home.get_node("World/WildDog")
	# Keep the dog from wandering over and biting mid-test.
	dog.process_mode = Node.PROCESS_MODE_DISABLED

	await test_collapse_edge_cases()
	test_food_still_instant()
	await test_timed_steps_and_stop()
	test_infection_severity_gate()
	test_sleep()
	await test_sleep_can_kill()
	test_sprain_rest()
	test_starvation_and_healing()
	test_finite_supplies()
	test_sink()
	test_save_round_trip()

	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	print("FAILURES: ", failures)
	quit(failures)

func reset_player() -> void:
	if runner.is_active:
		runner.cancel()
	injuries.clear_all()
	stats.health = 100.0
	stats.hunger = 100.0
	stats.thirst = 100.0
	stats.fatigue = 100.0
	player.global_position = Vector2(160, 112)
	for i in inv.slots.size():
		inv.slots[i] = null

func item(path: String):
	return load("res://resources/items/%s.tres" % path)

func slot_of(display_name: String) -> int:
	for i in inv.slots.size():
		if inv.slots[i] != null and inv.slots[i]["item"].display_name == display_name:
			return i
	return -1

func count_of(display_name: String) -> int:
	var i := slot_of(display_name)
	return 0 if i < 0 else inv.slots[i]["count"]

func do_all_steps(treatment) -> void:
	for step in treatment.get_procedure_steps():
		runner.submit_step(step)
		runner._process(treatment.step_seconds + 0.01)

func test_collapse_edge_cases() -> void:
	section("Collapse edge cases")
	var infected := 0
	for i in 20:
		reset_player()
		stats.health = 0.05
		injuries.start_bleeding()
		injuries._process(1.0)
		if injuries.infection_severity > 0:
			infected += 1
		await process_frame
	check(infected == 0, "bleeding out doesn't roll a fresh infection")

	reset_player()
	stats.health = 5.0
	dog.process_mode = Node.PROCESS_MODE_INHERIT
	dog.scare_timer = 0.0
	dog.bite_timer = 0.0
	dog.global_position = player.global_position + Vector2(5, 0)
	dog._physics_process(0.016)
	await process_frame
	check(stats.health > 50.0, "a fatal bite collapses and recovers you")
	check(not injuries.is_bleeding, "you don't wake up still bleeding")
	dog.global_position = Vector2(2000, 2000)
	dog.process_mode = Node.PROCESS_MODE_DISABLED

	reset_player()
	inv.add_item(item("bandage"))
	injuries.start_bleeding()
	hud.get_node("CharacterScreen").visible = true
	inv.use_item(slot_of("Bandage"), player)
	check(runner.is_active, "bandage starts a procedure")
	check(not hud.get_node("CharacterScreen").visible, "body screen closes when a procedure opens")
	stats.health = 0.05
	injuries._process(1.0)
	await process_frame
	check(not runner.is_active, "collapsing ends the procedure")
	check(not hud.get_node("ProcedurePanel").visible, "procedure panel hides after a collapse")
	check(count_of("Bandage") == 1, "collapse keeps the bandage")

func test_food_still_instant() -> void:
	section("Instant items")
	reset_player()
	stats.hunger = 20.0
	inv.add_item(item("canned_food"))
	inv.use_item(slot_of("Canned Food") if slot_of("Canned Food") >= 0 else 0, player)
	check(stats.hunger > 20.0 and not runner.is_active, "food is eaten instantly")

func test_timed_steps_and_stop() -> void:
	section("Timed steps, stop, interrupt")
	reset_player()
	var bandage = item("bandage")
	inv.add_item(bandage, 3)
	injuries.start_bleeding()
	inv.use_item(slot_of("Bandage"), player)
	var steps = bandage.get_procedure_steps()
	runner.submit_step(steps[0])
	check(runner.is_step_in_progress(), "a correct step takes time")
	runner.submit_step(steps[1])
	check(runner._progress == 0, "can't start another step mid-step")
	runner._process(bandage.step_seconds * 0.5)
	check(absf(runner.get_step_progress() - 0.5) < 0.05, "step progress reports halfway")
	runner._process(bandage.step_seconds)
	check(runner._progress == 1 and not runner.is_step_in_progress(), "step completes after its duration")
	runner.stop()
	check(not runner.is_active and count_of("Bandage") == 3, "stopping keeps the bandage")

	inv.use_item(slot_of("Bandage"), player)
	runner.submit_step(steps[0])
	stats.damage_health(1.0)
	check(not runner.is_active and count_of("Bandage") == 3, "a hit mid-step cancels and keeps the bandage")

	inv.use_item(slot_of("Bandage"), player)
	runner.submit_step(steps[1])
	check(not runner.is_active and count_of("Bandage") == 2, "a wrong step wastes the bandage")

	var original_chance = bandage.base_success_chance
	bandage.base_success_chance = 1.0
	inv.use_item(slot_of("Bandage"), player)
	do_all_steps(bandage)
	bandage.base_success_chance = original_chance
	check(not injuries.is_bleeding and count_of("Bandage") == 1, "all steps + skill roll stops the bleeding")

	inv.use_item(slot_of("Bandage"), player)
	check(not runner.is_active, "bandage refused when not bleeding")

func test_infection_severity_gate() -> void:
	section("Antiseptic vs antibiotics")
	reset_player()
	inv.add_item(item("antiseptic"))
	inv.add_item(item("antibiotics"))
	injuries.infection_severity = 3
	inv.use_item(slot_of("Antiseptic"), player)
	check(not runner.is_active, "antiseptic refused on a severe infection")
	inv.use_item(slot_of("Antibiotics"), player)
	check(runner.is_active, "antibiotics accepted on a severe infection")
	runner.cancel()
	injuries.infection_severity = 2
	inv.use_item(slot_of("Antiseptic"), player)
	check(runner.is_active, "antiseptic accepted on a spreading infection")
	runner.cancel()

func test_sleep() -> void:
	section("Sleep")
	var tm = root.get_node("TimeManager")
	var bed = home.get_node("World/Bed")
	reset_player()
	stats.fatigue = 0.0
	injuries.start_bleeding()
	var before: float = tm.get_total_hours()
	bed.interact(player)
	check(tm.get_total_hours() - before < 0.1, "can't sleep while bleeding")
	injuries.clear_all()

	stats.fatigue = 90.0
	before = tm.get_total_hours()
	bed.interact(player)
	check(tm.get_total_hours() - before < 0.1, "can't sleep when not tired")

	stats.fatigue = 0.0
	stats.hunger = 100.0
	before = tm.get_total_hours()
	bed.interact(player)
	var slept: float = tm.get_total_hours() - before
	check(absf(slept - 8.0) < 0.1, "an exhausted sleeper sleeps 8 hours (got %.2f)" % slept)
	check(stats.fatigue > 99.0, "sleep fully restores fatigue")
	check(stats.hunger > 60.0 and stats.hunger < 75.0, "hunger drains slower asleep (%.1f)" % stats.hunger)

	stats.fatigue = 50.0
	before = tm.get_total_hours()
	bed.interact(player)
	check(absf(tm.get_total_hours() - before - 4.0) < 0.1, "a half-tired sleeper sleeps 4 hours")

	var mornings := [0]
	var counter := func(_d): mornings[0] += 1
	tm.morning_arrived.connect(counter)
	tm.time_of_day = 6.99
	tm._process(2.0)
	tm.morning_arrived.disconnect(counter)
	check(mornings[0] == 1, "morning arrives while awake too")

func test_sleep_can_kill() -> void:
	section("Untreated infection during sleep")
	reset_player()
	injuries.infection_severity = 4
	stats.fatigue = 0.0
	stats.health = 50.0
	home.get_node("World/Bed").interact(player)
	await process_frame
	check(injuries.infection_severity == 0 and stats.health > 90.0, "critical infection kills you in your sleep (collapse + recover)")

	reset_player()
	injuries.infection_severity = 1
	stats.health = 100.0
	stats.fatigue = 0.0
	var tm = root.get_node("TimeManager")
	tm.sleep(2.0)
	check(stats.health < 100.0, "a mild infection still drains while asleep (%.1f)" % stats.health)

func test_sprain_rest() -> void:
	section("Sprain rest vs walking")
	reset_player()
	injuries.start_sprain()
	for i in 40:
		injuries._hourly_tick()
	check(injuries.sprain_severity == 1, "resting never worsens a sprain")
	for i in 40:
		injuries._walked_seconds = 10.0
		injuries._hourly_tick()
	check(injuries.sprain_severity > 1, "walking on it can worsen it")

func test_starvation_and_healing() -> void:
	section("Starvation, dehydration, healing")
	reset_player()
	stats.health = 50.0
	stats._apply_body_effects(4.0, false)
	check(stats.health > 50.0, "healthy, fed body heals slowly (%.1f)" % stats.health)

	stats.health = 50.0
	injuries.start_bleeding()
	stats._apply_body_effects(4.0, false)
	check(is_equal_approx(stats.health, 50.0), "no natural healing while bleeding")
	injuries.clear_all()

	stats.hunger = 0.0
	stats._apply_body_effects(1.0, false)
	var starved = 50.0 - stats.health
	stats.health = 50.0
	stats.hunger = 100.0
	stats.thirst = 0.0
	stats._apply_body_effects(1.0, false)
	var parched = 50.0 - stats.health
	check(starved > 0.0, "starvation drains health")
	check(parched > starved, "dehydration drains faster than starvation")

func test_finite_supplies() -> void:
	section("Finite supplies")
	reset_player()
	var fridge = home.get_node("World/Fridge")
	var bush = home.get_node("World/BushA")
	fridge.uses_remaining = 0
	bush.uses_remaining = 0
	root.get_node("TimeManager").morning_arrived.emit(99)
	check(fridge.uses_remaining == 0, "the fridge doesn't restock")
	check(bush.uses_remaining == 1, "a bush regrows one use a morning")
	var cabinet = home.get_node("World/MedicineCabinet")
	var seen := {}
	for i in 200:
		seen[cabinet._pick_item().display_name] = true
	check(seen.has("Antibiotics") and seen.size() == 3, "cabinet can turn up all three medicines")

func test_sink() -> void:
	section("Sink")
	reset_player()
	stats.thirst = 20.0
	home.get_node("World/Sink").interact(player)
	check(stats.thirst > 50.0, "drinking from the tap restores thirst")

func test_save_round_trip() -> void:
	section("Save round trip")
	reset_player()
	injuries.infection_severity = 2
	injuries.start_sprain()
	inv.add_item(item("antibiotics"))
	home.get_node("World/Fridge").uses_remaining = 2
	var save_manager = root.get_node("SaveManager")
	save_manager.save_game()
	injuries.clear_all()
	inv.slots[slot_of("Antibiotics")] = null
	home.get_node("World/Fridge").uses_remaining = 5
	save_manager.load_game()
	check(injuries.infection_severity == 2 and injuries.sprain_severity == 1, "injuries survive a save")
	check(count_of("Antibiotics") == 1, "inventory survives a save")
	check(home.get_node("World/Fridge").uses_remaining == 2, "supply levels survive a save")
