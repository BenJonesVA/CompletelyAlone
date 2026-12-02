extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## Headless regression suite. Run from the project root:
##   godot --headless --script res://tests/run_tests.gd
## Exits with the number of failed checks (0 = all passed). Uses its own save
## file, so it never touches a real playthrough.
##
## Deliberately untyped against game classes: a --script entry point is
## compiled before autoloads exist, so naming SurvivalStats etc. here would
## fail on their TimeManager/Notifier references.

const TEST_SAVE := "user://dev/run_tests/test_save.json"

var failures := 0
var home: Node
var player: Node
var stats
var injuries
var illness
var discoveries
var hope
var keepsakes
var runner
var actions
var inv
var hud: Node
var dog: Node
var rng

func check(cond: bool, label: String) -> void:
	if cond:
		print("  PASS ", label)
	else:
		failures += 1
		print("  FAIL ", label)

func section(name: String) -> void:
	print(name)

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "run_tests"):
		return
	seed(1234)
	rng = root.get_node("Rng")
	rng.seed_with(1234)
	var save_manager = root.get_node("SaveManager")
	save_manager.save_path = TEST_SAVE
	# Including any .bak: a lone .bak is loaded as an interrupted save.
	clear_test_saves()
	root.get_node("TimeManager").reset()
	home = load("res://scenes/world/world.tscn").instantiate()
	# Collapses and deaths happen instantly; test_end_screen plays them.
	home.skip_presentation = true
	root.add_child(home)
	current_scene = home
	await process_frame
	player = home.get_node("World/Player")
	stats = player.get_node("SurvivalStats")
	injuries = player.get_node("InjuryState")
	illness = player.get_node("IllnessState")
	discoveries = player.get_node("Discoveries")
	hope = player.get_node("HopeState")
	keepsakes = home.get_node("World/Keepsakes")
	runner = player.get_node("ProcedureRunner")
	actions = player.get_node("ActionRunner")
	inv = player.get_node("Inventory")
	hud = home.get_node("HUD")
	dog = home.get_node("World/WildDog")
	# Keep the dog from wandering over and biting mid-test.
	dog.process_mode = Node.PROCESS_MODE_DISABLED
	for stray in ["StrayDogA", "StrayDogB"]:
		home.get_node("World/" + stray).process_mode = Node.PROCESS_MODE_DISABLED

	test_dev_save_guard()
	test_audio_credits()
	test_audio_buses()
	await test_audio_footsteps()
	test_audio_pickup_and_meals()
	test_audio_dogs()
	await test_audio_radio()
	test_audio_ambient()
	await test_collapse_edge_cases()
	await test_collapse_vs_death()
	await test_handoff()
	await test_end_screen()
	await test_zone_b()
	await test_zone_grade()
	test_zone_b_walls()
	await test_belongings()
	test_zone_b_floors()
	test_zone_b_fridge()
	await test_zone_b_layout()
	await test_handoff_round_trip()
	await test_dog_waits()
	await test_clock_paused_on_end_screen()
	await test_critical_overlay()
	await test_edge_fog()
	await test_hud_icons()
	test_food_still_instant()
	await test_timed_steps_and_stop()
	test_infection_severity_gate()
	test_sleep()
	await test_sleep_can_kill()
	test_sprain_rest()
	test_starvation_and_healing()
	test_finite_supplies()
	test_sink()
	test_action_runner()
	test_loot_tables()
	test_containers()
	test_weight()
	await test_doors()
	test_freshness()
	test_eating()
	await test_illness()
	test_hazards()
	test_dogs()
	test_lore()
	test_hope_core()
	test_hope_drift()
	test_hope_effects()
	test_comforts()
	test_keepsakes()
	test_hope_feedback()
	test_companion()
	test_dog_daily_food()
	await test_dog_risk()
	test_dog_home()
	test_radio()
	test_save_round_trip()
	test_save_robustness()
	test_dog_save()
	test_save_v2()
	test_life_meta()
	test_life_journal()
	test_flavor_cooldown()
	test_status_repeat()
	test_sams_note()
	test_previous_selves()
	test_rng()
	test_cheap_frames()
	test_lighting()
	await test_legibility()
	test_night_lights()
	test_short_walls()
	test_wall_fade_rules()
	test_occlusion_outline_and_focus()
	await test_pause_menu()
	await test_settings()
	await test_polish_ui()
	await test_main_menu()

	clear_test_saves()
	# Let the audio thread drop any sound still playing, or it leaks at exit.
	root.get_node("Audio").stop_all()
	await create_timer(0.2).timeout
	print("FAILURES: ", failures)
	quit(failures)

## Tools and tests never touch the real save (PM, after the stray tool run
## that overwrote it): every script starts with DevSaveGuard.
func test_dev_save_guard() -> void:
	section("Dev save isolation")
	var sm = root.get_node("SaveManager")
	var st = root.get_node("Settings")
	var guard = load("res://scripts/dev_save_guard.gd")
	check(sm.save_dir_override == "user://dev/run_tests" and sm.save_path.begins_with("user://dev/run_tests/") and TEST_SAVE.begins_with("user://dev/run_tests/"), "the suite saves under user://dev/run_tests/ (%s)" % sm.save_path)
	check(st.path.begins_with("user://dev/run_tests/"), "and keeps its settings there (%s)" % st.path)
	check(not sm.is_real_save_path(sm.save_path) and not sm.script_run_on_real_save(), "not the real save")
	for real in ["user://save.json", "user://./save.json", "user://dev/../save.json", ProjectSettings.globalize_path("user://save.json")]:
		check(sm.is_real_save_path(real), "%s counts as the real save" % real)
	check(not sm.is_real_save_path("user://dev/x/save.json") and not sm.is_real_save_path("user://save.json.bak.x"), "dev paths don't")
	var before: String = sm.save_path
	check(not sm.use_save_dir("user://") and not sm.use_save_dir("user://dev/..") and not sm.use_save_dir("") and sm.save_path == before, "use_save_dir refuses the real save's folder (and changes nothing)")
	check(sm.resolve_save_dir_override(PackedStringArray(["--foo", "--save-dir=/tmp/ca_x"]), "/tmp/env") == "/tmp/ca_x", "--save-dir=<dir> wins")
	check(sm.resolve_save_dir_override(PackedStringArray(["--foo"]), "/tmp/env") == "/tmp/env" and sm.resolve_save_dir_override(PackedStringArray(), "") == "", "else CA_SAVE_DIR, else nothing")
	check(sm.SAVE_DIR_ENV == "CA_SAVE_DIR", "the env var is CA_SAVE_DIR")
	check(guard.check_paths("user://save.json", "") != "" and guard.check_paths("user://other.json", "") != "" and guard.check_paths("user://dev/a/save.json", "user://settings.cfg") != "", "the guard rejects the real save, non-dev paths and the real settings")
	check(guard.check_paths("user://dev/a/save.json", "user://dev/a/settings.cfg") == "", "and accepts dev paths")
	# A --script run pointed at the real save refuses to save or load (checked
	# by the predicate only: the suite never aims a write at the real file).
	var saved_path: String = sm.save_path
	sm.save_path = sm.REAL_SAVE_PATH
	var refused: bool = sm.script_run_on_real_save()
	sm.save_path = saved_path
	check(refused, "a --script run on the real save is refused by save_game/load_game")
	# Every script in tools/ and tests/ must start with the guard.
	var missing := []
	for dir in ["res://tools", "res://tests"]:
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".gd"):
				continue
			var text := FileAccess.get_file_as_string(dir.path_join(file))
			var name := file.get_basename()
			var lines := text.split("\n")
			var ok := text.contains('const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")')
			var init_at := -1
			for i in lines.size():
				if lines[i].begins_with("func _initialize()") or lines[i].begins_with("func _init()"):
					init_at = i
					break
			ok = ok and init_at >= 0 and init_at + 2 < lines.size() and lines[init_at + 1].strip_edges() == 'if not DevSaveGuard.apply(self, "%s"):' % name and lines[init_at + 2].strip_edges() == "return"
			ok = ok and not lines[init_at].begins_with("func _init()")
			if not ok:
				missing.append(dir.path_join(file))
	check(missing.is_empty(), "every tools/*.gd and tests/*.gd starts _initialize with DevSaveGuard.apply %s" % str(missing))
	check(FileAccess.file_exists("res://tools/backup_saves.sh"), "tools/backup_saves.sh backs the user data up before manual runs")

## MUST 4: every sound is CC0 and credited in docs/audio-credits.md.
func test_audio_credits() -> void:
	section("Audio credits")
	var credits := FileAccess.get_file_as_string("res://docs/audio-credits.md")
	check(not credits.is_empty(), "docs/audio-credits.md exists")
	var files: Array = []
	var dirs: Array = ["res://assets/audio"]
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(d):
			dirs.append(d.path_join(sub))
		for f in DirAccess.get_files_at(d):
			if f.get_extension() in ["ogg", "wav", "mp3"]:
				files.append(d.path_join(f).trim_prefix("res://"))
	check(files.size() >= 18, "the sounds are in assets/audio (%d files)" % files.size())
	var bad: Array = []
	for f in files:
		var row := ""
		for line in credits.split("\n"):
			if line.begins_with("| " + f + " |"):
				row = line
		if row.is_empty() or not (" CC0 " in row) or not ("https://" in row):
			bad.append(f)
	check(bad.is_empty(), "every file has a credits row with its CC0 licence and source URL %s" % str(bad))
	var by_rows := 0
	for line in credits.split("\n"):
		if line.begins_with("| assets/") and ("CC-BY" in line or "OGA-BY" in line):
			by_rows += 1
	check(by_rows == 0, "no CC-BY, CC-BY-SA or OGA-BY sound is listed")

## MUST 4: buses, streams, and the Settings sliders still drive them.
func test_audio_buses() -> void:
	section("Audio buses")
	var audio = root.get_node("Audio")
	var st = root.get_node("Settings")
	for bus in ["Radio", "Ambient"]:
		var i := AudioServer.get_bus_index(bus)
		check(i >= 0 and AudioServer.get_bus_send(i) == &"Music", "the %s bus exists and feeds Music (no fourth slider)" % bus)
	check(AudioServer.get_bus_index("SFX") >= 0, "the SFX bus is still there")
	var missing: Array = []
	for sound in audio.SOUNDS:
		for rel in audio.SOUNDS[sound]:
			if not (audio.stream(rel) is AudioStream):
				missing.append(rel)
	for rel in [audio.AMBIENT_DAY, audio.AMBIENT_NIGHT]:
		if not (audio.stream(rel) is AudioStream):
			missing.append(rel)
	check(missing.is_empty(), "every sound loads as a stream %s" % str(missing))
	var before: int = audio.count("pickup")
	var p: AudioStreamPlayer = audio.play("pickup")
	check(audio.count("pickup") == before + 1 and p != null and p.stream != null and p.bus == &"SFX", "play() puts a stream on the SFX bus and counts it")
	check(audio.play("radio_static").bus == &"Radio" and audio.play("death").bus == &"Music", "the radio goes out on Radio, the death sting on Music")
	var music := AudioServer.get_bus_index("Music")
	var sfx := AudioServer.get_bus_index("SFX")
	var old_music: float = st.music_volume
	var old_sfx: float = st.sfx_volume
	st.set_volume("music_volume", 0.0)
	check(AudioServer.is_bus_mute(music), "Music at 0 mutes Music, and with it Radio and Ambient")
	st.set_volume("music_volume", 0.5)
	check(not AudioServer.is_bus_mute(music) and absf(AudioServer.get_bus_volume_db(music) - linear_to_db(0.5)) < 0.01, "the Music slider sets the Music bus")
	st.set_volume("sfx_volume", 0.25)
	check(absf(AudioServer.get_bus_volume_db(sfx) - linear_to_db(0.25)) < 0.01, "the SFX slider sets the SFX bus")
	st.set_volume("music_volume", old_music)
	st.set_volume("sfx_volume", old_sfx)

func test_audio_footsteps() -> void:
	section("Audio: footsteps")
	var audio = root.get_node("Audio")
	var n: int = audio.count("footstep")
	player.note_walked(player.STEP_DISTANCE * 2.0)
	check(audio.count("footstep") == n + 1, "walking a step's distance plays one footstep")
	n = audio.count("footstep")
	player.note_walked(player.STEP_DISTANCE * 0.4)
	check(audio.count("footstep") == n, "half a step is silent")
	var was: Vector2 = player.global_position
	n = audio.count("footstep")
	Input.action_press("ui_down")
	for i in 40:
		await physics_frame
	Input.action_release("ui_down")
	var walked: float = player.global_position.distance_to(was)
	check(walked > player.STEP_DISTANCE * 2.0 and audio.count("footstep") >= n + 2, "really walking plays footsteps as you go (%.0f px, %d steps)" % [walked, audio.count("footstep") - n])
	n = audio.count("footstep")
	for i in 20:
		await physics_frame
	check(audio.count("footstep") == n, "standing still is silent")
	player.global_position = was
	await physics_frame

func test_audio_pickup_and_meals() -> void:
	section("Audio: pickup, eat, drink")
	var audio = root.get_node("Audio")
	reset_player()
	audio.clear_gaps()
	var n: int = audio.count("pickup")
	inv.add_item(item("bread"), 1, 0.0)
	check(audio.count("pickup") == n + 1, "taking something plays the pickup")
	audio.clear_gaps()
	n = audio.count("pickup")
	inv.add_count(item("crackers"), 1)
	inv.add_count(item("apple"), 1)
	check(audio.count("pickup") == n + 1, "taking two things in one go (Take all) plays it once, not a pile-up")
	audio.clear_gaps()
	n = audio.count("pickup")
	for i in inv.slots.size():
		inv.slots[i] = null
	for i in inv.slots.size():
		inv.slots[i] = {"item": item("bottled_water"), "count": item("bottled_water").max_stack}
	audio.clear_gaps()
	inv.add_item(item("bread"), 1, 0.0)
	check(audio.count("pickup") == n, "no room, no pickup sound")
	reset_player()
	stats.hunger = 20.0
	stats.thirst = 20.0
	inv.add_item(item("bread"), 1, 0.0)
	inv.add_item(item("bottled_water"), 1, 0.0)
	audio.clear_gaps()
	var eats: int = audio.count("eat")
	var drinks: int = audio.count("drink")
	inv.use_item(slot_of("Bread"), player)
	check(audio.count("eat") == eats + 1 and audio.count("drink") == drinks, "eating plays the eat sound")
	audio.clear_gaps()
	inv.use_item(slot_of(item("bottled_water").display_name), player)
	check(audio.count("drink") == drinks + 1 and audio.count("eat") == eats + 1, "drinking water plays the drink sound")
	reset_player()

func test_audio_dogs() -> void:
	section("Audio: dogs")
	var audio = root.get_node("Audio")
	var tm = root.get_node("TimeManager")
	reset_player()
	var saved_time = tm.time_of_day
	var stray = home.get_node("World/StrayDogA")
	var stray_at: Vector2 = stray.global_position
	tm.time_of_day = 12.0
	stray.global_position = stray.home_position
	stray._set_state(stray.State.REST)
	player.global_position = stray.global_position + Vector2(40, 0)
	var barks: int = audio.count("dog_bark")
	var growls: int = audio.count("dog_growl")
	stray._process_idle(player)
	check(stray.state == stray.State.CHASE and audio.count("dog_growl") == growls + 1 and audio.count("dog_bark") == barks, "a resting stray growls as it gets up (no bark on top)")
	stray._set_state(stray.State.ROAM)
	stray._set_state(stray.State.CHASE)
	check(audio.count("dog_bark") == barks + 1, "a roaming stray barks as it starts after you")
	stray._set_state(stray.State.ROAM)
	player.global_position = stray.global_position + Vector2(audio.HEAR_RANGE + 50.0, 0)
	stray._set_state(stray.State.CHASE)
	check(audio.count("dog_bark") == barks + 1, "out of earshot, nothing")
	stray._set_state(stray.State.ROAM)
	player.global_position = stray.global_position + Vector2(30, 0)
	rng.force("dog_scare", 0.0)
	rng.force("dog_sprain", 1.0)
	var whines: int = audio.count("dog_whine")
	stray.scare_click_cooldown = 0.0
	stray.scare(player)
	check(audio.count("dog_whine") == whines + 1, "scared off, it yelps")
	rng.clear_forced("dog_scare")
	rng.clear_forced("dog_sprain")
	stray.scare_timer = 0.0
	stray.scare_click_cooldown = 0.0
	var hp: float = stray.health
	stray.take_bite(1.0)
	check(audio.count("dog_whine") == whines + 2, "bitten, it whines")
	stray.health = hp
	stray._set_state(stray.State.REST)
	stray.global_position = stray_at
	tm.time_of_day = saved_time
	reset_player()

func test_audio_radio() -> void:
	section("Audio: radio")
	var audio = root.get_node("Audio")
	reset_player()
	var radio = home.get_node("World/PlayerHouse/Radio")
	player.global_position = radio.global_position + Vector2(0, 30)
	var statics: int = audio.count("radio_static")
	radio.tune(player)
	check(audio.radio_kind == "tuning" and audio.count("radio_static") == statics + 1 and audio.last_player["radio_static"].bus == &"Radio", "turning the dial hisses, on the Radio bus")
	actions.cancel()
	check(audio.radio_kind == "", "walking off the dial stops it")
	for case in [[0.5, "static", "radio_static"], [0.95, "music", "radio_music"], [0.0, "voice", "radio_voice"]]:
		rng.force("radio", case[0])
		var before: int = audio.count(case[2])
		radio.tune(player)
		actions._process(radio.TUNE_HOURS * 25.0 + 0.1)
		var p: AudioStreamPlayer = audio.last_player.get(case[2])
		check(audio.radio_kind == case[1] and audio.count(case[2]) > before and p != null and p.stream != null, "a %s result plays %s" % [case[1], case[2]])
	rng.clear_forced("radio")
	discoveries.found.erase(radio.VOICE_LORE_ID)
	audio.play_radio("static")
	audio._radio_tween.custom_step(10.0)
	check(audio.radio_kind == "", "and it fades back to nothing on its own")
	reset_player()

func test_audio_ambient() -> void:
	section("Audio: ambient")
	var audio = root.get_node("Audio")
	var tm = root.get_node("TimeManager")
	var saved_time = tm.time_of_day
	check(audio.is_ambient_on() and audio._ambient_day.stream != null and audio._ambient_night.stream != null and audio._ambient_day.bus == &"Ambient" and audio._ambient_night.bus == &"Ambient", "a loaded world runs a day and a night loop on the Ambient bus")
	check(audio._ambient_day.stream != audio._ambient_night.stream, "and they're different loops")
	tm.time_of_day = 12.0
	audio.update_ambient()
	check(audio.ambient_layer == "day" and audio._ambient_day.volume_db > audio._ambient_night.volume_db + 30.0, "at noon it's the day loop")
	var switches: int = audio.ambient_switches
	tm.time_of_day = 19.5
	audio.update_ambient()
	check(absf(audio._ambient_day.volume_db - audio._ambient_night.volume_db) < 8.0, "at dusk they cross-fade")
	tm.time_of_day = 23.0
	audio.update_ambient()
	check(audio.ambient_layer == "night" and audio._ambient_night.volume_db > audio._ambient_day.volume_db + 30.0 and audio.ambient_switches == switches + 1, "by night it's the night loop (one switch)")
	tm.time_of_day = 7.0
	audio.update_ambient()
	check(audio.ambient_layer == "day" and audio.ambient_switches == switches + 2, "and back to day in the morning")
	tm.time_of_day = saved_time
	audio.update_ambient()

func esc_key() -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ESCAPE
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	return ev

## Release MUST 2: the pause menu.
func test_pause_menu() -> void:
	section("Pause menu")
	reset_player()
	var sm = root.get_node("SaveManager")
	var pm = home.get_node_or_null("PauseMenu")
	check(pm != null and pm.get_index() == 0 and pm.process_mode == Node.PROCESS_MODE_ALWAYS and not pm.visible, "the world has a pause menu (first child, always processing, closed)")
	if pm == null:
		return
	var labels: Array = pm._buttons.map(func(b): return b.text)
	check(labels == ["Resume", "Settings", "Quit"], "Resume, Settings, Quit %s" % str(labels))
	root.push_input(esc_key())
	await process_frame
	check(pm.visible and paused, "Esc opens it and pauses the game")
	check(pm.resume_button.has_focus(), "Resume has focus (keyboard/controller)")
	check(player.can_process() == false and pm.can_process(), "the world stops; the menu keeps running")
	root.push_input(esc_key())
	await process_frame
	check(not pm.visible and not paused, "Esc again resumes")
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	root.push_input(start)
	await process_frame
	check(pm.visible and paused, "Start on a controller opens it too")
	pm.resume_button.pressed.emit()
	check(not pm.visible and not paused, "Resume closes it")
	# It never fights the NotePanel: Esc closes the note first.
	var note_panel = home.get_tree().get_first_node_in_group("note_panel")
	var some_note = load("res://resources/lore/zone_b_back_soon_sign.tres")
	note_panel.open(some_note)
	check(not pm.can_pause(), "no pausing while a note is open")
	root.push_input(esc_key())
	await process_frame
	check(not note_panel.visible and not pm.visible and not paused, "Esc closes the note, and only the note")
	# Nor the end screens or a handoff.
	var es = home.end_screen
	var saved_mode = es.mode
	es.mode = es.Mode.DEATH
	check(not pm.can_pause(), "not over the death screen")
	pm.open()
	check(not pm.visible and not paused, "open() refuses there too")
	es.mode = es.Mode.COLLAPSE
	check(not pm.can_pause(), "nor over the collapse")
	es.mode = saved_mode
	sm.handoff_in_progress = true
	check(not pm.can_pause(), "nor mid-handoff")
	sm.handoff_in_progress = false
	check(pm.can_pause(), "(and otherwise it can)")
	# Quit saves first (the normal atomic save), then leaves.
	clear_test_saves()
	var tm = root.get_node("TimeManager")
	var saved_hour: float = tm.time_of_day
	tm.time_of_day = 15.5
	var left := [0]
	var saved_on_leave := [false]
	pm.leave_callable = func():
		left[0] += 1
		saved_on_leave[0] = FileAccess.file_exists(TEST_SAVE)
	pm.open()
	pm.quit_button.pressed.emit()
	check(left[0] == 1 and saved_on_leave[0] and pm.last_quit_saved, "Quit saves, then leaves")
	check(not pm.visible and not paused, "unpaused on the way out")
	var data = JSON.parse_string(FileAccess.get_file_as_string(TEST_SAVE))
	check(data is Dictionary and is_equal_approx(float(data["world"]["time"]["time_of_day"]), 15.5) and not FileAccess.file_exists(TEST_SAVE + ".tmp"), "the save has the current state, written atomically (no .tmp left)")
	tm.time_of_day = saved_hour
	pm.leave_callable = func(): pass

## Release MUST 3: settings (volume buses, window), saved to a ConfigFile.
func test_settings() -> void:
	section("Settings")
	var st = root.get_node("Settings")
	for bus in ["Master", "Music", "SFX"]:
		check(AudioServer.get_bus_index(bus) >= 0, "the %s bus exists" % bus)
	check(AudioServer.get_bus_send(AudioServer.get_bus_index("Music")) == &"Master" and AudioServer.get_bus_send(AudioServer.get_bus_index("SFX")) == &"Master", "Music and SFX feed Master")
	check(st.REAL_PATH == "user://settings.cfg" and st.path == "user://dev/run_tests/settings.cfg", "kept in user://settings.cfg (the suite uses its dev copy)")
	var real_path: String = st.path
	st.path = "user://dev/run_tests/test_settings.cfg"
	if FileAccess.file_exists(st.path):
		DirAccess.remove_absolute(st.path)
	# Missing: defaults, no file written by reading.
	check(not st.load_settings() and st.last_load_problem == "missing" and st.master_volume == 1.0 and st.window_scale == 2 and not st.fullscreen and not FileAccess.file_exists(st.path), "missing file: the defaults, nothing written")
	# Round trip.
	st.set_volume("master_volume", 0.8)
	st.set_volume("music_volume", 0.5)
	st.set_volume("sfx_volume", 0.25)
	st.set_window_scale(3)
	st.set_fullscreen(true)
	check(FileAccess.file_exists(st.path), "a change is saved at once")
	check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), linear_to_db(0.5)) and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")), linear_to_db(0.25)), "the sliders drive the Music and SFX buses")
	st.reset_to_defaults()
	check(st.load_settings() and st.last_load_problem == "", "it reads back")
	check(is_equal_approx(st.master_volume, 0.8) and is_equal_approx(st.music_volume, 0.5) and is_equal_approx(st.sfx_volume, 0.25) and st.window_scale == 3 and st.fullscreen, "round trip: 0.8 / 0.5 / 0.25, 3x, fullscreen")
	st.set_volume("master_volume", 0.0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "zero mutes the bus")
	# Corrupt: garbage in the file.
	var f = FileAccess.open(st.path, FileAccess.WRITE)
	f.store_string("this is [not a config\n= = =")
	f.close()
	check(not st.load_settings() and st.last_load_problem != "" and st.master_volume == 1.0 and st.music_volume == 1.0 and st.window_scale == 2 and not st.fullscreen, "a corrupt file: the defaults, no crash (%s)" % st.last_load_problem)
	# Hand-edited: wrong types and out-of-range values.
	f = FileAccess.open(st.path, FileAccess.WRITE)
	f.store_string("[audio]\nmaster_volume=\"loud\"\nmusic_volume=7.5\nsfx_volume=-3\n[video]\nwindow_scale=99\nfullscreen=\"yes\"\n")
	f.close()
	check(st.load_settings(), "(a hand-edited file still parses)")
	check(st.master_volume == 1.0 and st.music_volume == 1.0 and st.sfx_volume == 0.0 and st.window_scale == st.MAX_SCALE and not st.fullscreen, "wrong types fall back, out-of-range values clamp")
	# Reachable from the pause menu, with focus, and the panel drives Settings.
	st.reset_to_defaults()
	var pm = home.get_node("PauseMenu")
	pm.open()
	pm.settings_button.pressed.emit()
	await process_frame
	var panel = pm.settings_panel
	check(panel.visible and not pm.menu_panel.visible and panel.sliders["master_volume"].has_focus(), "pause > Settings opens it, the first slider focused")
	check(panel.sliders["master_volume"].get_node(panel.sliders["master_volume"].focus_neighbor_top) == panel.back_button, "rows wrap for up/down")
	panel.sliders["music_volume"].value = 40
	check(is_equal_approx(st.music_volume, 0.4) and panel.value_labels["music_volume"].text == "40%", "moving a slider changes the setting (40%)")
	var cfg := ConfigFile.new()
	cfg.load(st.path)
	check(is_equal_approx(float(cfg.get_value("audio", "music_volume", -1.0)), 0.4), "and saves it")
	panel.fullscreen_toggle.button_pressed = true
	check(st.fullscreen and not panel.scale_slider.editable, "fullscreen toggles (and the scale waits for windowed)")
	panel.fullscreen_toggle.button_pressed = false
	root.push_input(esc_key())
	await process_frame
	check(not panel.visible and pm.menu_panel.visible and pm.visible and paused, "Esc backs out of Settings to the pause menu")
	await process_frame
	check(pm.settings_button.has_focus(), "focus returns to Settings")
	root.push_input(esc_key())
	await process_frame
	check(not pm.visible and not paused, "and Esc again resumes")
	# And from the main menu.
	var menu = load("res://scenes/ui/main_menu.tscn").instantiate()
	menu.start_callable = func(): pass
	root.add_child(menu)
	await process_frame
	menu.settings_button.pressed.emit()
	await process_frame
	check(menu.settings_panel.visible and not menu.menu_panel.visible and menu.settings_panel.sliders["master_volume"].has_focus(), "main menu > Settings opens it")
	menu.settings_panel.back_button.pressed.emit()
	await process_frame
	check(not menu.settings_panel.visible and menu.menu_panel.visible and menu.settings_button.has_focus(), "Back returns to the menu")
	menu.queue_free()
	await process_frame
	DirAccess.remove_absolute(st.path)
	st.path = real_path
	st.reset_to_defaults()
	st.apply_audio()

## PM's polish batch: the menu changes from art's mockup, the HUD pause
## button and the slider grabbers.
func test_polish_ui() -> void:
	section("Menu polish")
	var sm = root.get_node("SaveManager")
	var tm = root.get_node("TimeManager")
	var life = home.get_node("LifeState")
	clear_test_saves()
	var menu = load("res://scenes/ui/main_menu.tscn").instantiate()
	menu.start_callable = func(): pass
	menu.quit_callable = func(): pass
	root.add_child(menu)
	await process_frame
	await process_frame
	# No save: Continue is gone, not greyed.
	check(not menu.continue_button.visible and not menu.continue_button.disabled and menu.continue_subtitle.text == "" and sm.save_summary().is_empty(), "no save: Continue is hidden outright (not disabled), no subtitle")
	check(menu.new_game_button.visible and menu.settings_button.visible and menu.quit_button.visible, "New Game, Settings and Quit stay")
	# With a save: 'Name, day N' under it.
	var saved_name: String = life.survivor_name
	var saved_day: int = tm.day
	life.survivor_name = "Ines"
	tm.day = 4
	sm.save_game()
	life.survivor_name = saved_name
	tm.day = saved_day
	menu.refresh()
	await process_frame
	await process_frame
	check(sm.save_summary() == {"name": "Ines", "day": 4}, "the save's summary is the saved survivor and day %s" % str(sm.save_summary()))
	check(menu.continue_button.visible and menu.continue_subtitle.text == "Ines, day 4" and menu.continue_subtitle.visible, "Continue carries 'Ines, day 4' under it")
	check(menu.continue_button.text == "Continue" and menu.continue_button.size.y == menu.MenuUtil.CONTINUE_HEIGHT and menu.new_game_button.size.y == menu.MenuUtil.BUTTON_HEIGHT, "a taller two-line Continue (44) over 36 px buttons, from the mockup")
	var gap: float = menu.new_game_button.global_position.y - (menu.continue_button.global_position.y + menu.continue_button.size.y)
	check(is_equal_approx(gap, 7.0) and is_equal_approx(menu.continue_button.global_position.y, 244.0) and is_equal_approx(menu.continue_button.size.x, 208.0), "7 px apart, the first at y 244, 208 wide (mockup)")
	check(menu.continue_subtitle.get_global_rect().position.y >= menu.continue_button.global_position.y + 20.0 and menu.continue_subtitle.get_global_rect().end.y <= menu.continue_button.get_global_rect().end.y, "the subtitle sits in the lower half of the button")
	# A corrupt save with no backup: nothing to continue.
	var f = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	DirAccess.remove_absolute(sm.backup_path())
	menu.refresh()
	check(not menu.continue_button.visible and menu.continue_subtitle.text == "", "a save that wouldn't load: hidden, no subtitle")
	clear_test_saves()
	# Settings: Effects, the grabbers.
	menu.refresh()
	menu.settings_button.pressed.emit()
	await process_frame
	var sp = menu.settings_panel
	var eff = sp.get_node_or_null("Box/EffectsRow/Line/Name")
	check(eff != null and eff.text == "Effects" and sp.get_node_or_null("Box/SFXRow") == null and sp.sliders.has("sfx_volume"), "the third slider is labelled Effects")
	check(root.get_node("Settings").BUSES["sfx_volume"] == "SFX" and AudioServer.get_bus_index("SFX") >= 0, "and it still drives the SFX bus")
	var names: Array = []
	for key in ["master_volume", "music_volume", "sfx_volume"]:
		names.append(sp.sliders[key].get_parent().get_node("Name").text)
	check(names == ["Master", "Music", "Effects"], "Master, Music, Effects %s" % str(names))
	var slider: HSlider = sp.sliders["music_volume"]
	check(slider.get_theme_icon("grabber").resource_path.ends_with("ui_slider_grabber.png") and slider.get_theme_icon("grabber_highlight").resource_path.ends_with("ui_slider_grabber_focus.png"), "sliders use art's grabber, and the focus variant when focused")
	check(slider.get_theme_icon("grabber").get_size() == Vector2(8, 16) and slider.get_theme_icon("grabber_highlight").get_size() == Vector2(8, 16), "8 x 16 each")
	slider.grab_focus()
	await process_frame
	var row = slider.get_parent().get_parent()
	check(slider.has_focus() and (row.get_theme_stylebox("panel") as StyleBoxFlat).border_color.is_equal_approx(sp.AMBER), "the focused row gets the amber border")
	sp.sliders["master_volume"].grab_focus()
	await process_frame
	check((row.get_theme_stylebox("panel") as StyleBoxFlat).border_color.a == 0.0, "and loses it again")
	check(is_equal_approx(sp.size.x, 316.0) and is_equal_approx(sp.sliders["music_volume"].size.x, 150.0) and is_equal_approx(row.size.y, 36.0), "316 px panel, 150 px tracks, 36 px rows (mockup)")
	menu.queue_free()
	await process_frame
	# The HUD pause button.
	var hud = home.get_node("HUD")
	var pm = home.get_node("PauseMenu")
	await process_frame
	var pb: Button = hud.pause_button
	check(pb != null and pb.size == Vector2(26, 26) and pb.focus_mode == Control.FOCUS_NONE, "a 26 px HUD pause button that never takes keyboard focus")
	var vp := Rect2(Vector2.ZERO, home.get_viewport().get_visible_rect().size)
	check(vp.encloses(pb.get_global_rect()) and is_equal_approx(vp.end.x - pb.get_global_rect().end.x, 4.0) and is_equal_approx(pb.get_global_rect().position.y, 4.0), "top right, 4 px in")
	var clash: Array = []
	for pair in [["stats", hud.get_node("StatsPanel")], ["journal", hud.get_node("JournalMargin")], ["inventory", hud.get_node("InventoryPanel")], ["loot window", hud.loot_window]]:
		if pair[1].get_global_rect().intersects(pb.get_global_rect()):
			clash.append(pair[0])
	check(clash.is_empty(), "it overlaps no stats, journal, inventory or loot panel %s" % str(clash))
	reset_player()
	pb.pressed.emit()
	await process_frame
	check(pm.visible and paused, "pressing it opens the pause menu")
	check(pm.who_label.text.contains(life.survivor_name) and pm.who_label.text.contains("Day %d" % tm.day), "which names whose life it is: %s" % pm.who_label.text)
	pm.close()
	await process_frame
	check(not pm.visible and not paused, "(closed again)")
	clear_test_saves()

## Release MUST 1: the main menu. Last in the suite: New Game really wipes.
func test_main_menu() -> void:
	section("Main menu")
	var sm = root.get_node("SaveManager")
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/ui/main_menu.tscn", "the game boots to the main menu")
	clear_test_saves()
	var menu = load("res://scenes/ui/main_menu.tscn").instantiate()
	var started := [0]
	menu.start_callable = func(): started[0] += 1
	menu.quit_callable = func(): pass
	root.add_child(menu)
	await process_frame
	check(not menu.continue_button.visible and menu.new_game_button.visible and menu.quit_button.visible, "no save: New Game and Quit, no Continue")
	await process_frame
	check(menu.new_game_button.has_focus(), "New Game takes keyboard/controller focus")
	check(sm.save_game(), "(a world save is written)")
	menu.refresh()
	await process_frame
	check(menu.continue_button.visible and menu.continue_button.has_focus(), "with a save: Continue shows, focused first")
	check(menu.continue_button.focus_neighbor_top != NodePath() and menu.quit_button.get_node(menu.quit_button.focus_neighbor_bottom) == menu.continue_button, "up/down wrap through the buttons")
	check(menu.continue_button.theme_type_variation == "MenuItem" and menu.continue_button.get_theme_stylebox("focus") is StyleBoxFlat, "MenuItem buttons with a visible focus ring")
	var theme: Theme = load("res://resources/ui/game_theme.tres")
	var panel_style: StyleBoxFlat = theme.get_stylebox("panel", "PanelContainer")
	check(panel_style.bg_color.is_equal_approx(Color(0.0706, 0.0863, 0.1059, 0.92)) and panel_style.border_color.is_equal_approx(Color(0.2314, 0.2745, 0.3137, 1.0)) and panel_style.border_width_top == 1 and panel_style.content_margin_left == 8.0, "the style guide panel: #12161B 92%, 1 px #3B4650, 8 px padding")
	check(menu.continue_button.get_theme_font("font").resource_path.ends_with("Jersey10-Regular.ttf"), "in Jersey 10")
	menu.continue_button.pressed.emit()
	check(started[0] == 1, "Continue starts the world")
	# A corrupt save, no backup: no Continue (it would not load), but New Game still asks.
	var f = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	menu.refresh()
	check(not menu.continue_button.visible, "a corrupt save: no Continue")
	check(sm.has_world_save() and not sm.has_valid_save(), "(it is a world save, just not a valid one)")
	# A corrupt main save with a good backup: the world would load the backup.
	clear_test_saves()
	sm.save_game()
	DirAccess.copy_absolute(TEST_SAVE, sm.backup_path())
	f = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string("[]")
	f.close()
	menu.refresh()
	check(menu.continue_button.visible, "a corrupt save with a good backup: Continue (the backup loads)")
	check(FileAccess.file_exists(TEST_SAVE) and FileAccess.get_file_as_string(TEST_SAVE) == "[]", "checking moves nothing aside")
	# The overwrite warning.
	clear_test_saves()
	sm.save_game()
	started[0] = 0
	menu.new_game_button.pressed.emit()
	await process_frame
	check(menu.confirm_panel.visible and not menu.menu_panel.visible and started[0] == 0, "New Game over a save asks first")
	check(menu.confirm_panel.get_node("Box/Warning").text.contains("erases") and menu.confirm_cancel.has_focus(), "a warning, with Cancel focused (the safe default)")
	check(FileAccess.file_exists(TEST_SAVE), "nothing erased while it asks")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	check(not menu.confirm_panel.visible and menu.menu_panel.visible and FileAccess.file_exists(TEST_SAVE) and started[0] == 0, "Esc cancels: the save is kept")
	menu.new_game_button.pressed.emit()
	menu.confirm_cancel.pressed.emit()
	check(FileAccess.file_exists(TEST_SAVE) and started[0] == 0, "so does Cancel")
	menu.new_game_button.pressed.emit()
	menu.confirm_erase.pressed.emit()
	check(started[0] == 1 and not sm.has_world_save(), "Erase and start: the old world is gone and a new one starts")
	check(root.get_node("TimeManager").day == 1 and home.get_node("LifeState").survivor_name == "Sam", "from the first morning, as Sam")
	started[0] = 0
	menu.refresh()
	menu.new_game_button.pressed.emit()
	check(started[0] == 1 and not menu.confirm_panel.visible, "with no save, New Game just starts")
	# No world loaded: nothing may be written (the menu's autosave timer, closing the window).
	menu.queue_free()
	await process_frame
	var lifenode = home.get_node("LifeState")
	lifenode.remove_from_group("life_state")
	check(not sm.save_game() and not FileAccess.file_exists(TEST_SAVE), "with no world loaded, saving writes nothing")
	lifenode.add_to_group("life_state")

func reset_player() -> void:
	if runner.is_active:
		runner.cancel()
	if actions.is_active:
		actions.cancel()
	hud.get_node("LootWindow").close()
	injuries.clear_all()
	illness.clear_all()
	rng.clear_forced()
	hope.clear_all()
	hope._places.clear()
	keepsakes.cancel()
	for placed in keepsakes.get_placed():
		placed.queue_free()
		keepsakes.remove_child(placed)
	stats.health = 100.0
	stats.hunger = 100.0
	stats.thirst = 100.0
	stats.fatigue = 100.0
	root.get_node("Notifier").reset()
	# Every test's collapse is the life's first (permadeath: the second kills).
	home.get_node("LifeState").collapses = 0
	player.global_position = Vector2(160, 112)
	for i in inv.slots.size():
		inv.slots[i] = null
	for dog_name in ["WildDog", "StrayDogA", "StrayDogB"]:
		var stray_dog = home.get_node("World/" + dog_name)
		stray_dog.companion = false
		stray_dog.calm_feedings = 0
		stray_dog.last_fed_day = 0
		stray_dog.hanging_back = false
		stray_dog.returned = false
		stray_dog.waiting_den = null
		if stray_dog.dead:
			stray_dog.dead = false
			stray_dog.get_node("CollisionShape2D").disabled = false
			stray_dog._sprite.flip_v = false
			stray_dog._sprite.modulate = Color.WHITE
		stray_dog.health = stray_dog.tuning.health
		stray_dog.last_bedded_hours = -INF
		stray_dog._offering = false
		stray_dog.velocity = Vector2.ZERO
		stray_dog.global_position = stray_dog.home_position
		stray_dog._set_state(stray_dog._idle_state())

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
	dog._set_state(dog.State.CHASE)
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

func test_collapse_vs_death() -> void:
	section("First collapse vs death")
	reset_player()
	var life = home.get_node("LifeState")
	var tm = root.get_node("TimeManager")
	var ended := []
	var on_end := func(cause): ended.append(cause)
	home.life_ended.connect(on_end)
	var audio = root.get_node("Audio")
	var collapse_stings: int = audio.count("collapse")
	var death_stings: int = audio.count("death")
	# First time at zero: collapse, wake at this life's home, counted.
	player.global_position = Vector2(200, 600)
	var before_hours = tm.get_total_hours()
	stats.drain_health(500.0)
	await process_frame
	check(life.collapses == 1 and ended.is_empty(), "the first zero-health in a life is a collapse, and counted")
	check(audio.count("collapse") == collapse_stings + 1 and audio.count("death") == death_stings, "the collapse sting plays (MUST 4), not the death one")
	check(stats.health == 100.0 and player.global_position == life.get_home_place().spawn_point(), "you wake at home")
	check(tm.get_total_hours() - before_hours >= home.KNOCKED_OUT_HOURS - 0.01, "8 hours later")
	# Second time: death, with the cause taken before cleanup.
	injuries.start_bleeding()
	stats.drain_health(500.0)
	await process_frame
	check(ended.size() == 1 and ended[0]["id"] == "bleeding" and ended[0]["text"] == "The bleeding didn't stop.", "the second is death, cause recorded (%s)" % str(ended))
	check(stats.health == 100.0 and life.id == 2 and life.survivor_name != "Sam", "and someone else carries on")
	check(audio.count("death") == death_stings + 1 and audio.count("collapse") == collapse_stings + 1, "the death sting plays once")
	home.get_node("World/Remains").apply_bodies([])
	life.reset_to_first_life()
	clear_test_saves()
	# The count is per life and saved with it.
	var sm = root.get_node("SaveManager")
	clear_test_saves()
	life.collapses = 1
	sm.save_game()
	life.collapses = 0
	sm.load_game()
	check(life.collapses == 1, "collapses are saved with the life")
	clear_test_saves()
	# Recovery goes to the current life's home, not a fixed point.
	reset_player()
	life.apply_life_meta({"id": 2, "name": "Ines", "home_place_id": "house_1", "zone_id": "zone_a", "started_at_hours": 0.0, "collapses": 0, "tint": [1, 1, 1]})
	stats.drain_health(500.0)
	await process_frame
	var h1 = home.get_node("World/House1/Place")
	check(player.global_position == h1.spawn_point() and h1.contains(player.global_position), "a later life wakes at its own home")
	life.reset_to_first_life()
	home.life_ended.disconnect(on_end)
	# Cause priority.
	reset_player()
	var DC = load("res://scripts/life/death_cause.gd")
	illness.severity = illness.Severity.SEVERE
	injuries.start_bleeding()
	check(DC.compute(player)["id"] == "infection", "a severe illness is a fever, before bleeding")
	illness.clear_all()
	injuries.infection_severity = 3
	check(DC.compute(player)["id"] == "infection", "so is an untreated severe wound infection")
	injuries.infection_treated = true
	check(DC.compute(player)["id"] == "bleeding", "a treated one isn't; bleeding is next")
	injuries.clear_all()
	stats.thirst = 0.0
	stats.hunger = 0.0
	check(DC.compute(player)["id"] == "thirst", "thirst beats hunger when both are empty")
	stats.thirst = 20.0
	check(DC.compute(player)["id"] == "hunger", "hunger")
	stats.hunger = 50.0
	player.set_meta(DC.BITTEN_AT_META, Time.get_ticks_msec())
	check(DC.compute(player)["id"] == "dog" and DC.compute(player)["text"] == "The dog was faster.", "just bitten (not bleeding): the dog")
	player.remove_meta(DC.BITTEN_AT_META)
	check(DC.compute(player)["id"] == "body", "otherwise the body had nothing left")
	reset_player()

func place_by_id(id: String) -> Node:
	for place in home.get_tree().get_nodes_in_group("place"):
		if place.place_id == id:
			return place
	return null

## Zone B P0: the grade and fog follow the player's x across the connector.
func test_zone_grade() -> void:
	section("Zone B grade")
	var W = home
	var tm = root.get_node("TimeManager")
	check(W.zone_mix_at(1000.0) == 0.0 and W.zone_mix_at(1040.0) == 0.0 and W.zone_mix_at(1360.0) == 1.0 and W.zone_mix_at(2000.0) == 1.0, "zone A 0, zone B 1, by x alone")
	var mid: float = W.zone_mix_at(1200.0)
	check(mid > 0.45 and mid < 0.55, "half way across the connector (%.2f)" % mid)
	check(same_colour(W.ambient_at(0.0, 1.0), Color("CFDCE8")), "zone B noon ambient #CFDCE8 (%s)" % W.ambient_at(0.0, 1.0).to_html(false))
	check(same_colour(W.ambient_at(1.0, 1.0), Color("638ACC")) or W.ambient_at(1.0, 1.0).is_equal_approx(W.NIGHT_COLOR * W.ZONE_B_NIGHT_MUL), "zone B night: the night ambient x (0.92, 1.04, 1.00)")
	check(W.ambient_at(0.0, 0.0).is_equal_approx(W.DAY_COLOR) and W.ambient_at(1.0, 0.0).is_equal_approx(W.NIGHT_COLOR), "zone A unchanged")
	check(same_colour(W.fog_at(0.0, 1.0), Color("3F4C59")) and same_colour(W.fog_at(1.0, 1.0), Color("070D18")), "zone B fog #3F4C59 by day, #070D18 at night")
	var was: Vector2 = player.global_position
	tm.time_of_day = 12.0
	player.global_position = Vector2(1760, 584)
	await physics_frame
	await physics_frame
	check(home.get_node("CanvasModulate").color.is_equal_approx(W.ambient_at(tm.get_darkness(), 1.0)), "walking into zone B regrades the world")
	check(RenderingServer.get_default_clear_color().is_equal_approx(W.fog_at(tm.get_darkness(), 1.0)), "and its fog")
	player.global_position = Vector2(1200, 584)
	await physics_frame
	await physics_frame
	var half: Color = home.get_node("CanvasModulate").color
	check(half.b > W.ambient_at(tm.get_darkness(), 0.0).b and half.b < W.ambient_at(tm.get_darkness(), 1.0).b, "a cross-fade on the connector")
	player.global_position = was
	await physics_frame
	await physics_frame
	check(home.get_node("CanvasModulate").color.is_equal_approx(W.ambient_at(tm.get_darkness(), 0.0)), "and back in zone A")

## Zone B P0: material recolours through wall_tint (style guide table).
func test_zone_b_walls() -> void:
	section("Zone B walls")
	var cases := {
		"World/ZoneB/Home/WallArt": Color(0.78, 0.94, 0.84),
		"World/ZoneB/House/WallArt": Color(1.45, 1.10, 0.60),
		"World/ZoneB/Street/FenceArt": Color(0.80, 1.10, 1.75),
		"World/ZoneB/Connector/FenceArt": Color(0.90, 1.05, 1.375),
	}
	for path in cases:
		var art = home.get_node(path)
		var want: Color = cases[path]
		var sprites: Array = art.get_sprites()
		var ok: bool = not sprites.is_empty() and art.wall_tint.is_equal_approx(want)
		for sprite in sprites:
			ok = ok and is_equal_approx(sprite.modulate.r, want.r) and is_equal_approx(sprite.modulate.g, want.g) and is_equal_approx(sprite.modulate.b, want.b)
		check(ok, "%s tinted %s on all %d sprites" % [path.get_file() if path.ends_with("Art") else path, want, sprites.size()])
	check(home.get_node("World/ZoneB/House/WallArt").wall_texture.resource_path.ends_with("wall_iso.png"), "the second house is the grey wall, tinted ochre")
	var zone_a = home.get_node("World/PlayerHouse/WallArt")
	check(zone_a.wall_tint == Color(1, 1, 1, 1) and zone_a.get_sprites()[0].modulate == Color(1, 1, 1, 1), "zone A walls are untouched")
	# The fade keeps the colour: only alpha moves.
	var s0: Sprite2D = home.get_node("World/ZoneB/Home/WallArt").get_sprites()[0]
	s0.modulate.a = 0.2
	check(is_equal_approx(s0.modulate.g, 0.94), "a faded wall keeps its tint")
	s0.modulate.a = 1.0

## End-screen P1: the previous self's bag and journal page lie beside them.
func test_belongings() -> void:
	section("Belongings at the body")
	var holder = home.get_node("World/Remains")
	var visual = home.get_node("VisualLayer")
	var in_zone_a := Vector2(300, 590)
	var rec := {"id": 1, "name": "Sam", "zone_id": "zone_a", "place_id": "", "position": [in_zone_a.x, in_zone_a.y], "on_bed": false,
		"started_at_hours": 31.0, "died_at_hours": 40.0, "cause_id": "thirst", "cause_text": "The thirst won.", "heard_voice": false,
		"journal": [], "inventory": [], "looted": false}
	var count_of_tex := func(path: String) -> int:
		var n := 0
		for child in visual.get_children():
			if child is Sprite2D and child.texture != null and child.texture.resource_path.ends_with(path):
				n += 1
		return n
	var before_bags: int = count_of_tex.call("packed_bags_iso.png")
	var before_body: int = count_of_tex.call("previous_self_floor_iso.png")
	holder.apply_bodies([rec])
	await process_frame
	await process_frame
	var body = holder.get_remains()[0]
	var bags = body.get_node_or_null("Belongings")
	var page = body.get_node_or_null("JournalPage")
	check(bags != null and bags.position == Vector2(14, 10) and page != null and page.position == Vector2(-8, 14), "a bag at (14, 10) and a journal page at (-8, 14) from the body")
	var bag_sprite = null
	for child in visual.get_children():
		if child is Sprite2D and child.get("_logical_owner") == bags:
			bag_sprite = child
	check(bag_sprite != null and bag_sprite.texture.get_size() == Vector2(40, 32) and bag_sprite.global_position.is_equal_approx(IsoProjection.project(in_zone_a + Vector2(14, 10))), "the 40x32 bag stands there, in the world's draw order")
	var page_sprite = page.get_node("Sprite2D")
	check(page_sprite.texture.get_size() == Vector2(16, 10) and page_sprite.flat and page_sprite.global_position.is_equal_approx(IsoProjection.project(in_zone_a + Vector2(-8, 14))), "the 16x10 page lies flat there")
	check(body.find_children("*", "CollisionShape2D", true, false).size() == 1 and not (bags is CollisionObject2D) and not (page is CollisionObject2D), "neither adds a collider: they don't block the way")
	# A body on a bed has no floor spread.
	var on_bed := rec.duplicate(true)
	on_bed["id"] = 2
	on_bed["on_bed"] = true
	holder.apply_bodies([on_bed])
	await process_frame
	await process_frame
	check(holder.get_remains()[0].get_node_or_null("Belongings") == null, "a body in a bed keeps just the bed")
	# Nothing is left in VisualLayer when the bodies go.
	holder.apply_bodies([rec])
	await process_frame
	await process_frame
	holder.apply_bodies([])
	await process_frame
	await process_frame
	check(count_of_tex.call("packed_bags_iso.png") == before_bags and count_of_tex.call("previous_self_floor_iso.png") == before_body, "removing the body removes its sprites from the world (no leftovers)")

## Zone B P0: floor recolours and the five-step connector road.
func test_zone_b_floors() -> void:
	section("Zone B floors")
	var zb = home.get_node("World/ZoneB")
	var cases := {
		"Street/Road": Color(1.22, 1.28, 1.42),
		"Street/NorthSidewalk": Color(1.06, 1.00, 0.88),
		"Street/SouthSidewalk": Color(1.06, 1.00, 0.88),
		"Home/Floor": Color(0.86, 0.92, 1.04),
		"House/Floor": Color(0.98, 1.00, 1.04),
	}
	for path in cases:
		var floor = zb.get_node(path)
		var ok: bool = floor.tile_modulate.is_equal_approx(cases[path]) and floor.get_child_count() > 0
		for tile in floor.get_children():
			ok = ok and tile.modulate.is_equal_approx(cases[path])
		check(ok, "%s tile_modulate %s" % [path, cases[path]])
	var last := -1.0
	var ok_steps := true
	for i in 5:
		var road = zb.get_node_or_null("Connector/Road%d" % i)
		ok_steps = ok_steps and road != null and road.origin == Vector2(1040 + 64 * i, 520) and road.area_size == Vector2(64, 128)
		if road != null:
			ok_steps = ok_steps and road.tile_modulate.b > last
			last = road.tile_modulate.b
	check(ok_steps and zb.get_node("Connector/Road0").tile_modulate == Color(1, 1, 1, 1)
			and zb.get_node("Connector/Road4").tile_modulate.is_equal_approx(Color(1.22, 1.28, 1.42)), "the connector road steps from zone A's colour to zone B's in five 64 px strips")
	check(zb.get_node("House/Floor").tile_texture.resource_path.ends_with("sidewalk_tile_iso.png") and zb.get_node("Home/Floor").tile_texture.resource_path.ends_with("floor_tile_iso.png"), "the second house's floor is sidewalk_tile_iso; the home keeps its wood")
	check(zb.get_node_or_null("Connector/Road") == null, "no single connector road left")
	check(home.get_node("World/Street/Road").tile_modulate == Color(1, 1, 1, 1), "zone A road untouched")

## Zone B P1: an evacuation fridge on the south sidewalk.
## The projected sprite that draws a logical owner (null if none).
func sprite_of(owner_node: Node):
	for node in home.get_node("VisualLayer").get_children():
		if node is IsoSprite2D and node._logical_owner == owner_node:
			return node
	return null

## Where a sprite is on screen, in canvas px.
func sprite_rect(spr) -> Rect2:
	var size: Vector2 = spr.texture.get_size()
	return Rect2(spr.global_position + spr.offset - size * 0.5, size)

func sprite_origin(spr) -> Vector2:
	return spr.global_position + spr.offset - spr.texture.get_size() * 0.5

## Opaque texels of `tex` placed at screen origin `origin`, snapped to pixels.
func opaque_at(tex, origin: Vector2) -> Dictionary:
	var img: Image = tex.get_image()
	var d := {}
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				d[Vector2i(int(floor(origin.x + x)), int(floor(origin.y + y)))] = true
	return d

func opaque_screen(spr) -> Dictionary:
	return opaque_at(spr.texture, sprite_origin(spr))

func opaque_overlap(a: Dictionary, b: Dictionary) -> int:
	var n := 0
	for k in a:
		if b.has(k):
			n += 1
	return n

func test_zone_b_fridge() -> void:
	section("Zone B sidewalk fridge")
	var fridge = home.get_node_or_null("World/ZoneB/Street/SidewalkFridge")
	check(fridge != null and fridge.get_script() == load("res://scripts/objects/loot_container.gd"), "a LootContainer on the street")
	if fridge == null:
		return
	check(fridge.container_name == "fridge" and fridge.loot_table != null and fridge.loot_table.resource_path.ends_with("loot/fridge.tres"), "it's a fridge with the fridge loot table")
	var sidewalk = Rect2(1360, 648, 960, 64)
	check(sidewalk.has_point(fridge.position), "it stands on the south sidewalk %s" % str(fridge.position))
	check(fridge.position.distance_to(Vector2(1640, 720)) > 64.0 and fridge.position.distance_to(Vector2(1360, 680)) > 64.0, "clear of the home's door and the road in")
	var sign_at: Vector2 = home.get_node("World/ZoneB/Home/BackSoonSign").global_position
	var fridge_screen: Vector2 = IsoProjection.project(fridge.global_position)
	check(fridge.global_position.distance_to(sign_at) > 96.0 and absf(fridge_screen.x - IsoProjection.project(sign_at).x) > 40.0 and absf(fridge_screen.x - IsoProjection.project(Vector2(1640, 720)).x) > 40.0, "and it hides neither the sign nor the door on screen (fridge %s, sign %s)" % [str(fridge.global_position), str(sign_at)])
	var sprite = sprite_of(fridge)
	# The sign (138,-44) and bouquet (236,-54) from the home: nothing of
	# the fridge may cover them or the door, on screen or on the ground.
	var hb = home.get_node("World/ZoneB/Home")
	var fridge_rect: Rect2 = sprite_rect(sprite)
	var clash: Array = []
	for other in [hb.get_node("BackSoonSign"), hb.get_node("WiltedBouquet"), hb.get_node("FrontDoor")]:
		var spr = sprite_of(other)
		if spr == null or sprite_rect(spr).grow(2.0).intersects(fridge_rect):
			clash.append(other.name)
		if other.global_position.distance_to(fridge.global_position) < 64.0:
			clash.append(other.name + " (ground)")
	check(clash.is_empty(), "the fridge's sprite and footprint clear the sign, bouquet and door %s" % str(clash))
	check(sprite != null and sprite.texture.resource_path.ends_with("fridge_iso.png") and sprite.visual_offset == Vector2(0, -17), "drawn with fridge_iso, offset like the house fridges")
	check(fridge.is_in_group("saveable") and not fridge.searched, "saved with the rest, unsearched")
	var keys := {}
	for node in home.get_tree().get_nodes_in_group("saveable"):
		keys[root.get_node("SaveManager")._key_for(node)] = true
	check(keys.has("World/ZoneB/Street/SidewalkFridge") and keys.has("World/PlayerHouse/Fridge"), "its save key is its own")
	check(box_passes(Vector2(1640, 690), Vector2(1700, 690)), "the sidewalk is still passable past the door")
	fridge._on_search_done(player)
	check(fridge.searched, "searching rolls it once")
	fridge.searched = false
	fridge.contents = []

## Can a survivor-sized box get from `from` to `to` in a straight line?
func box_passes(from: Vector2, to: Vector2, size := Vector2(24, 24)) -> bool:
	var space = player.get_world_2d().direct_space_state
	var box = PhysicsShapeQueryParameters2D.new()
	var shape = RectangleShape2D.new()
	shape.size = size
	box.shape = shape
	var ex: Array[RID] = [player.get_rid()]
	for d in home.get_tree().get_nodes_in_group("dog"):
		ex.append(d.get_rid())
	for blocker in home.find_children("Blocker", "StaticBody2D", true, false):
		ex.append(blocker.get_rid())
	box.exclude = ex
	box.transform = Transform2D(0.0, from)
	box.motion = to - from
	var motion = space.cast_motion(box)
	return motion.size() == 2 and motion[0] == 1.0

## Zone B P0 layout (style guide "Zone B: somewhere else", step 2).
func test_zone_b_layout() -> void:
	section("Zone B layout")
	await physics_frame
	var zb = home.get_node("World/ZoneB")
	var street = zb.get_node("Street")
	for n in ["NorthSidewalk", "Road", "SouthSidewalk"]:
		check(street.get_node(n).origin.x == 1360.0 and street.get_node(n).area_size.x == 960.0, "%s runs x 1360-2320" % n)
	check(street.get_node("Walls/North").position == Vector2(1840, 448) and street.get_node("Walls/North").shape.size == Vector2(992, 16)
			and street.get_node("Walls/East").position.x == 2328.0, "fenced to the new dead end at x 2328")
	check(street.get_node("Place").position == Vector2(1840, 584) and street.get_node("Place/CollisionShape2D").shape.size == Vector2(960, 256), "the street Place covers it")
	check(zb.get_node("House").position == Vector2(1880, 728), "the second house moves east: a 160 px gap")
	check(street.get_node("Walls/South1").position == Vector2(1796, 720) and street.get_node("Walls/South1").shape.size == Vector2(152, 16)
			and street.get_node("Walls/South2").position == Vector2(2264, 720) and street.get_node("Walls/South2").shape.size == Vector2(128, 16), "the gap is fenced off from the street")
	check(box_passes(Vector2(1800, 600), Vector2(1800, 690)), "the sidewalk in front of the gap is open")
	check(not box_passes(Vector2(1800, 680), Vector2(1800, 800)), "you can't walk into the gap")
	# Open studio home with the door moved.
	var hb = zb.get_node("Home")
	check(hb.get_node_or_null("Walls/PartitionFront") == null and hb.get_node_or_null("Walls/PartitionBack") == null, "the home is one open room")
	check(hb.get_node("Walls/FrontLeft").position == Vector2(100, -8) and hb.get_node("Walls/FrontLeft").shape.size == Vector2(232, 16)
			and hb.get_node("Walls/FrontRight").position == Vector2(300, -8) and hb.get_node("Walls/FrontRight").shape.size == Vector2(72, 16), "front walls leave a door gap at x 216-264")
	check(hb.get_node("FrontDoor").position == Vector2(240, -8), "the door is at x 240")
	check(hb.get_node("Bed").position == Vector2(60, 226) and hb.get_node("Stove").position == Vector2(292, 120) and hb.get_node("PlantPot").position == Vector2(190, -28), "bed, stove and plant pot moved")
	check(box_passes(Vector2(1640, 690), Vector2(1640, 790)), "through the new door")
	check(box_passes(Vector2(1440, 900), Vector2(1700, 900)), "and across the whole room, no partition")
	check(not box_passes(Vector2(1560, 690), Vector2(1560, 790)), "the old door spot is wall now")
	# The mirrored house.
	var hs = zb.get_node("House")
	var mirrored := {"Walls/PartitionFront": Vector2(136, 52), "Walls/PartitionBack": Vector2(136, 204), "KitchenCupboard": Vector2(280, 30),
		"Fridge": Vector2(210, 26), "BathroomCabinet": Vector2(24, 26), "Wardrobe": Vector2(30, 226), "BrokenGlass": Vector2(296, 200)}
	var all_mirrored := true
	for n in mirrored:
		all_mirrored = all_mirrored and hs.get_node(n).position == mirrored[n]
	check(all_mirrored and hs.get_node("FrontDoor").position == Vector2(160, -8), "the house plan is mirrored; its door stays")
	check(box_passes(Vector2(2040, 690), Vector2(2040, 790)), "and you can get in")
	# Dead end.
	var car = street.get_node_or_null("TealCar")
	check(car is StaticBody2D and car.position == Vector2(2250, 572) and car.get_node("CollisionShape2D").shape.size == Vector2(56, 26), "a teal car at the dead end")
	var car_sprite = car.get_node_or_null("Sprite2D") if car != null else null
	if car_sprite == null:
		for s in home.get_node("VisualLayer").get_children():
			if s.get("_logical_owner") == car:
				car_sprite = s
	check(car_sprite != null and car_sprite.texture.resource_path.ends_with("car_iso.png") and car_sprite.modulate.is_equal_approx(Color(0.40, 1.55, 1.85))
			and car_sprite.visual_offset == Vector2(0, -7) and car_sprite.flip_h, "car_iso tinted Color(0.40, 1.55, 1.85), offset as the zone A car, along the street")
	check(box_passes(Vector2(2150, 536), Vector2(2300, 536)) and box_passes(Vector2(2150, 616), Vector2(2300, 616)), "both lanes past it stay open")
	check(not box_passes(Vector2(2150, 572), Vector2(2300, 572)), "but not through it")
	# The doorstep.
	var props := {"Doormat": Vector2(240, -26), "WiltedBouquet": Vector2(236, -54), "BackSoonSign": Vector2(138, -44)}
	for n in props:
		check(hb.get_node_or_null(n) != null and hb.get_node(n).position == props[n], "%s at the home's door" % n)
	check(hb.get_node_or_null("PackedBags") == null, "no packed bags on the doorstep any more")
	var bouquet = hb.get_node("WiltedBouquet")
	check(bouquet.examine_text == "The stems have gone brown. Nobody came back for them." and bouquet.keepsake == null and bouquet.note == null
			and bouquet.get_script() != load("res://scripts/objects/loot_container.gd") and bouquet.get_actions(player).is_empty(), "the bouquet: one Look line, not loot")
	var sign = hb.get_node("BackSoonSign")
	check(sign.note != null and sign.note.title == "A sign" and sign.note.body == "Back soon." and sign.lore_id != "" and sign.keepsake == null, "the sign is a note: \"A sign\" / \"Back soon.\"")
	var disc = player.discoveries
	var had_found: bool = disc.has_found(sign.lore_id)
	var notes_before: int = disc.notes.size()
	sign.interact(player)
	var panel = home.get_tree().get_first_node_in_group("note_panel")
	check(panel != null and panel.visible and panel._title.text == "A sign", "reading it opens the NotePanel titled \"A sign\"")
	check(disc.has_found(sign.lore_id) and disc.notes.has(sign.note), "and counts as a lore discovery")
	panel.close()
	if not had_found:
		disc.found.erase(sign.lore_id)
	if disc.notes.size() > notes_before:
		disc.notes.erase(sign.note)
	for n in ["BackSoonSign", "WiltedBouquet"]:
		check(hb.get_node(n).find_children("*", "StaticBody2D", true, false).is_empty() and hb.get_node(n) is Area2D, "%s blocks nothing" % n)
	check(box_passes(Vector2(1640, 690), Vector2(1640, 790)), "the player can still walk through the doorway")
	check(box_passes(Vector2(1640, 650), Vector2(1640, 700)), "and they leave the door clear")
	var door_spr = sprite_of(hb.get_node("FrontDoor"))
	var fridge_spr = sprite_of(home.get_node("World/ZoneB/Street/SidewalkFridge"))
	var door_node = hb.get_node("FrontDoor")
	var bouquet_px: Dictionary = opaque_screen(sprite_of(bouquet))
	var sign_px: Dictionary = opaque_screen(sprite_of(sign))
	var fridge_px: Dictionary = opaque_screen(fridge_spr)
	var closed_px: Dictionary = opaque_at(door_node.closed_texture, sprite_origin(door_spr))
	var open_px: Dictionary = opaque_at(door_node.open_texture, sprite_origin(door_spr))
	check(opaque_overlap(bouquet_px, closed_px) == 0 and opaque_overlap(sign_px, closed_px) == 0, "neither prop sits under the closed door")
	check(opaque_overlap(bouquet_px, open_px) == 0 and opaque_overlap(sign_px, open_px) == 0, "nor under the open door leaf")
	check(opaque_overlap(bouquet_px, fridge_px) == 0 and opaque_overlap(sign_px, fridge_px) == 0, "neither prop overlaps the sidewalk fridge")
	check(opaque_overlap(bouquet_px, sign_px) == 0, "the sign and bouquet do not overlap each other")
	for pair in [["WiltedBouquet", "wilted_bouquet_iso.png", Vector2(0, -7)], ["BackSoonSign", "back_soon_sign_iso.png", Vector2(0, -9)]]:
		var spr = sprite_of(hb.get_node(pair[0]))
		check(spr != null and spr.texture.resource_path.ends_with(pair[1]) and spr.texture.get_size() == (Vector2(16, 14) if pair[0] == "WiltedBouquet" else Vector2(16, 18)) and spr.visual_offset == pair[2], "%s uses art's sprite, standing on its ground point" % pair[0])

func test_zone_b() -> void:
	section("Zone B")
	var street_b = place_by_id("zone_b_street")
	check(street_b != null and street_b.zone_id == "zone_b" and not street_b.indoors, "Zone B has its own street")
	check(place_by_id("zone_b_road") != null, "joined to zone A by a road")
	await physics_frame
	var space = player.get_world_2d().direct_space_state
	# A survivor-sized box can pass the fallen tree and go all the way.
	var box = PhysicsShapeQueryParameters2D.new()
	var shape = RectangleShape2D.new()
	shape.size = Vector2(32, 32)
	box.shape = shape
	box.exclude = [player.get_rid()]
	box.transform = Transform2D(0.0, Vector2(900, 626))
	box.motion = Vector2(1200, 0)
	var motion = space.cast_motion(box)
	check(motion.size() == 2 and motion[0] == 1.0, "a survivor can walk from zone A's street into zone B, past the fallen tree")
	for y in [470.0, 700.0]:
		var side = PhysicsRayQueryParameters2D.create(Vector2(1000, y), Vector2(1400, y))
		side.exclude = [player.get_rid()]
		check(not space.intersect_ray(side).is_empty(), "but only the road (sidewalk at y %d is fenced)" % int(y))
	var east = PhysicsRayQueryParameters2D.create(Vector2(2100, 584), Vector2(2400, 584))
	east.exclude = [player.get_rid()]
	check(not space.intersect_ray(east).is_empty(), "and zone B's street ends in a fence")
	# The houses.
	var home_b = place_by_id("zone_b_home")
	var house_b = place_by_id("zone_b_house")
	check(home_b != null and home_b.survivor_home and home_b.zone_id == "zone_b" and home_b.indoors, "zone B has a survivor home")
	check(house_b != null and house_b.zone_id == "zone_b" and not house_b.survivor_home, "and a second house")
	var bed_b = home_b.get_parent().get_node("Bed")
	check(home_b.contains(bed_b.global_position), "with a bed in it")
	var containers := 0
	var unsearched := 0
	for building in [home_b.get_parent(), house_b.get_parent()]:
		for child in building.get_children():
			if child.get("loot_table") != null and child.get("searched") != null:
				containers += 1
				if not child.searched:
					unsearched += 1
	check(containers >= 6 and unsearched == containers, "its containers start unlooted (%d)" % containers)
	var lore := 0
	for building in [home_b.get_parent(), house_b.get_parent()]:
		for child in building.get_children():
			if child.get("lore_id") != null and child.lore_id != "" and not child.lore_id.begins_with("zone_b_"):
				lore += 1
	check(lore == 0, "no zone A lore copied into zone B (its own zone_b_ lore only)")
	var spawn: Vector2 = home_b.spawn_point()
	var point = PhysicsPointQueryParameters2D.new()
	point.position = spawn
	point.collide_with_areas = true
	point.exclude = [player.get_rid()]
	var in_the_way := []
	for hit in space.intersect_point(point):
		if not hit.collider.is_in_group("place"):
			in_the_way.append(hit.collider.name)
	check(home_b.contains(spawn) and in_the_way.is_empty(), "the spawn point is inside, clear of furniture %s" % str(in_the_way))
	# Death in zone A wakes in zone B, and the reverse.
	var life = home.get_node("LifeState")
	var holder = home.get_node("World/Remains")
	var DC = load("res://scripts/life/death_cause.gd")
	clear_test_saves()
	holder.apply_bodies([])
	life.reset_to_first_life()
	reset_player()
	player.global_position = Vector2(300, 590)
	home.handoff(DC.make("thirst"))
	check(life.home_place_id == "zone_b_home" and life.zone_id == "zone_b", "death in zone A: the next survivor's home is in zone B")
	check(home_b.contains(player.global_position) and home_b.is_home and not place_by_id("home").is_home, "they wake there; Sam's house is no longer home")
	player.global_position = Vector2(1700, 600)
	home.handoff(DC.make("hunger"))
	check(life.home_place_id == "home" and life.zone_id == "zone_a", "death in zone B: the next one wakes in zone A")
	check(place_by_id("home").contains(player.global_position) and not home_b.is_home, "in the house in zone A")
	var zones := []
	for body in holder.get_bodies():
		zones.append(body["zone_id"])
	check(zones == ["zone_a", "zone_b"], "each body remembers its zone")
	holder.apply_bodies([])
	life.reset_to_first_life()
	reset_player()
	clear_test_saves()

## Spec §8: a v2 save round-trips world vs life across a handoff; the
## starter kit is for later lives only.
func test_handoff_round_trip() -> void:
	section("Handoff save round trip")
	var sm = root.get_node("SaveManager")
	var tm = root.get_node("TimeManager")
	var life = home.get_node("LifeState")
	var holder = home.get_node("World/Remains")
	var DC = load("res://scripts/life/death_cause.gd")
	var fresh = load("res://scenes/player/player.tscn").instantiate()
	root.add_child(fresh)
	await process_frame
	var fresh_items := 0
	for slot in fresh.inventory.slots:
		if slot != null:
			fresh_items += 1
	fresh.free()
	check(fresh_items == 0, "a fresh Sam starts with an empty bag (no starter kit)")
	clear_test_saves()
	holder.apply_bodies([])
	life.reset_to_first_life()
	reset_player()
	var pantry = home.get_node("World/ZoneB/House/KitchenCupboard")
	pantry.searched = true
	pantry.contents = []
	hope.set_hope(20.0)
	player.global_position = Vector2(300, 590)
	var clock: float = tm.get_total_hours()
	check(home.handoff(DC.make("hunger")), "handoff commits")
	var hope_after: float = hope.hope
	var id_after: int = life.id
	# Scramble, then load what the handoff wrote.
	pantry.searched = false
	hope.set_hope(90.0)
	life.id = 99
	player.global_position = Vector2(300, 590)
	check(sm.load_game() == sm.LoadResult.OK, "the handoff's save loads")
	check(pantry.searched, "zone B loot stays looted (world)")
	check(is_equal_approx(hope.hope, hope_after) and hope_after > 20.0, "hope is the new survivor's, not the dead one's (%.0f)" % hope.hope)
	check(is_equal_approx(tm.get_total_hours(), clock), "the clock is unchanged across the handoff")
	check(life.id == id_after and life.home_place_id == "zone_b_home" and place_by_id("zone_b_home").is_home, "the new life and its home come back")
	check(place_by_id("zone_b_home").contains(player.global_position), "standing in the new home")
	check(holder.get_remains().size() == 1, "with one body in the world")
	pantry.searched = false
	holder.apply_bodies([])
	life.reset_to_first_life()
	reset_player()
	clear_test_saves()

## Real physics frames, sped up: about `seconds` of dog time. Returns the
## furthest it got from its waiting den, and how far it walked in all.
func run_dog(d, seconds: float) -> Vector2:
	var furthest := 0.0
	var walked := 0.0
	var last: Vector2 = d.global_position
	var mode = d.process_mode
	d.process_mode = Node.PROCESS_MODE_INHERIT
	Engine.time_scale = 10.0
	for i in int(seconds * 6.0):
		await physics_frame
		walked += d.global_position.distance_to(last)
		last = d.global_position
		if d.waiting_den is Vector2:
			furthest = maxf(furthest, d.global_position.distance_to(d.waiting_den))
	Engine.time_scale = 1.0
	d.process_mode = mode
	return Vector2(furthest, walked)

## Fix (a)1: the body becomes the companion's den until the new survivor
## meets it.
func test_dog_waits() -> void:
	section("The dog waits by the body")
	var sm = root.get_node("SaveManager")
	var life = home.get_node("LifeState")
	var holder = home.get_node("World/Remains")
	var DC = load("res://scripts/life/death_cause.gd")
	clear_test_saves()
	holder.apply_bodies([])
	life.reset_to_first_life()
	reset_player()
	var street := Vector2(300, 590)
	player.global_position = street
	dog.calm_feedings = dog.feedings_needed()
	dog.companion = true
	dog.state = dog.State.FOLLOW
	dog.global_position = street + Vector2(20, 0)
	home.handoff(DC.make("thirst"))
	check(dog.is_waiting() and dog.waiting_den.distance_to(street) < home.COMPANION_WAIT_DISTANCE + 1.0, "its den is now beside the body")
	check(is_equal_approx(dog.waiting_den.distance_to(street), 44.0), "44 px from it (%.1f)" % dog.waiting_den.distance_to(street))
	check((dog.waiting_den - street).normalized().is_equal_approx(Vector2(1, 1).normalized()), "on the side facing the camera, on an open street")
	# Against a back wall the camera side is blocked: another side, in sight.
	var by_wall: Vector2 = home.get_node("World/ZoneB/Home").global_position + Vector2(160, 236)
	var spot: Vector2 = home._free_point_near(by_wall, home.COMPANION_WAIT_DISTANCE)
	var space = home.get_world_2d().direct_space_state
	var sight := PhysicsRayQueryParameters2D.create(by_wall, spot)
	sight.exclude = [player.get_rid(), dog.get_rid()]
	check(spot != by_wall and is_equal_approx(spot.distance_to(by_wall), 44.0)
			and not (spot - by_wall).normalized().is_equal_approx(Vector2(1, 1).normalized()), "camera side blocked by a wall: falls back to another side")
	check(space.intersect_ray(sight).is_empty(), "with no wall between it and the body")
	# Facing: the body to its left on screen flips it; to its right doesn't.
	var at_dog: Vector2 = dog.global_position
	dog.face_toward(at_dog + Vector2(-30, 0))
	var left: bool = dog._sprite.flip_h
	dog.face_toward(at_dog + Vector2(30, 0))
	check(left and not dog._sprite.flip_h, "it turns to face the body")
	# The new survivor is far away (zone B); day and night it stays close.
	dog._set_state(dog.State.REST)
	var by_day: Vector2 = await run_dog(dog, 20.0)
	dog._set_state(dog.State.ROAM)
	dog._pick_new_wander_target()
	var by_night: Vector2 = await run_dog(dog, 20.0)
	var limit: float = dog.tuning.rest_radius * dog.WAIT_RADIUS_SCALE * 1.5 + 4.0
	check(dog.is_waiting() and by_day.x <= limit and by_night.x <= limit,
			"it doesn't drift: at most %.0f px (rest) / %.0f px (roam) from its den" % [by_day.x, by_night.x])
	check(by_day.y > 5.0 and by_night.y > 5.0, "but it does move about (%.0f / %.0f px walked)" % [by_day.y, by_night.y])
	check(dog.home_position != dog.waiting_den, "its old den is kept for later")
	# Saved through SaveUtil, and back.
	var den: Vector2 = dog.waiting_den
	var data: Dictionary = dog.get_save_data()
	check(data["waiting_den"] is Array and data["waiting_den"].size() == 2, "the waiting den is saved")
	var on_disk = read_test_save()["world"]["nodes"][sm._key_for(dog)]
	check(on_disk.has("waiting_den") and on_disk["waiting_den"] != null, "and is in the handoff's save")
	dog.waiting_den = null
	dog.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	check(dog.is_waiting() and dog.waiting_den.distance_to(den) < 0.01, "and comes back on load")
	var bad := data.duplicate()
	bad["waiting_den"] = "by the body"
	dog.apply_save_data(bad)
	check(not dog.is_waiting(), "a bad den value is ignored")
	var old := data.duplicate()
	old.erase("waiting_den")
	dog.apply_save_data(old)
	check(not dog.is_waiting(), "saves from before this have no waiting dog")
	var with_null := data.duplicate()
	with_null["waiting_den"] = null
	dog.apply_save_data(with_null)
	check(not dog.is_waiting(), "null means not waiting")
	dog.apply_save_data(data)
	# Meeting it ends the wait; it's a wild dog again.
	player.global_position = dog.global_position + Vector2(dog.get_detect_range() - 10.0, 0)
	dog._set_state(dog.State.ROAM)
	dog._physics_process(1.0 / 60.0)
	check(not dog.is_waiting() and dog.state == dog.State.CHASE, "the new survivor meets it: normal behaviour (it gives chase)")
	dog._set_state(dog.State.REST)
	dog._pick_new_wander_target()
	check(dog.wander_target.distance_to(dog.home_position) <= dog.tuning.rest_radius * 1.5, "and rests at its own den again")
	check(dog.get_save_data()["waiting_den"] == null, "saved as not waiting")
	# Offering food or shooing it also counts as meeting.
	dog.waiting_den = den
	dog.scare(player)
	check(not dog.is_waiting(), "shooing it counts as meeting")
	dog.waiting_den = den
	dog.offer_food(player)
	check(not dog.is_waiting(), "so does offering food")
	# A dog that wasn't with you doesn't wait.
	reset_player()
	life.collapses = 1
	player.global_position = street
	home.handoff(DC.make("thirst"))
	check(not dog.is_waiting(), "a dog that wasn't your companion doesn't wait")
	holder.apply_bodies([])
	life.reset_to_first_life()
	reset_player()
	clear_test_saves()

## Fix (a)2: no game time passes while the collapse or death screen plays.
## The screens run on their own at 10x speed, so a running clock would show.
func test_clock_paused_on_end_screen() -> void:
	section("The clock stops for the end screen")
	var tm = root.get_node("TimeManager")
	var life = home.get_node("LifeState")
	var holder = home.get_node("World/Remains")
	var es = home.end_screen
	home.skip_presentation = false
	clear_test_saves()
	holder.apply_bodies([])
	life.reset_to_first_life()
	reset_player()
	Engine.time_scale = 10.0
	# The collapse: exactly the 8 hours of recovery, nothing more.
	var before: float = tm.get_total_hours()
	stats.damage_health(stats.MAX_VALUE)
	await process_frame
	await process_frame
	check(es.is_playing() and tm.clock_paused, "the clock is paused while the collapse plays")
	var waited := 0
	while es.is_playing() and waited < 600:
		await process_frame
		waited += 1
	var passed: float = tm.get_total_hours() - before
	check(not es.is_playing() and is_equal_approx(passed, home.KNOCKED_OUT_HOURS), "a collapse costs exactly the 8 recovery hours (%.4f)" % passed)
	check(not tm.clock_paused, "and the clock runs again after")
	# The death: no time at all, and no drains.
	reset_player()
	life.collapses = 1
	before = tm.get_total_hours()
	stats.damage_health(stats.MAX_VALUE)
	await process_frame
	await process_frame
	var mid_waits := 0
	while es.is_playing() and es.t < es.D_FADE_IN + 1.0 and mid_waits < 600:
		await process_frame
		mid_waits += 1
	check(es.is_playing() and tm.clock_paused and stats.hunger == stats.MAX_VALUE and stats.thirst == stats.MAX_VALUE,
			"mid-sequence (%.1f s in): paused, the new survivor's stats untouched" % es.t)
	waited = 0
	while es.is_playing() and waited < 600:
		await process_frame
		waited += 1
	passed = tm.get_total_hours() - before
	check(not es.is_playing() and absf(passed) < 0.0001, "a whole death sequence passes no game time (%.5f h)" % passed)
	check(stats.hunger == stats.MAX_VALUE and stats.fatigue == stats.MAX_VALUE, "and drains nothing")
	check(not tm.clock_paused, "the clock runs again once it's over")
	Engine.time_scale = 1.0
	home.skip_presentation = true
	holder.apply_bodies([])
	life.reset_to_first_life()
	reset_player()
	clear_test_saves()

## Fix (a)3: the red warning stays, quieter, and never on the end screen.
func test_critical_overlay() -> void:
	section("Critical overlay")
	var life = home.get_node("LifeState")
	var holder = home.get_node("World/Remains")
	var es = home.end_screen
	var overlay = hud.get_node("CriticalOverlay")
	var H = load("res://scripts/ui/hud.gd")
	reset_player()
	await process_frame
	check(not overlay.visible, "hidden with healthy stats")
	stats.thirst = 5.0
	stats._emit_stat("thirst", 5.0, true)
	await process_frame
	check(overlay.visible and overlay.color.a > 0.0, "shown as a warning when a stat is critical (alpha %.3f)" % overlay.color.a)
	check(overlay.color.r > overlay.color.g and overlay.color.r > overlay.color.b, "still red")
	var tm_o = root.get_node("TimeManager")
	var saved_hour: float = tm_o.time_of_day
	tm_o.time_of_day = 12.0
	await process_frame
	await process_frame
	check(same_colour(Color(overlay.color, 1.0), Color(0.78, 0.10, 0.08)) and overlay.color.a <= 0.24 and overlay.color.a >= 0.24 * 0.65 * 0.73 - 0.01, "by day: Color(0.78, 0.10, 0.08), alpha %.3f (peak 0.24)" % overlay.color.a)
	tm_o.time_of_day = 23.0
	await process_frame
	await process_frame
	check(same_colour(Color(overlay.color, 1.0), Color(0.40, 0.0, 0.0)) and overlay.color.a <= 0.16, "at night: the old Color(0.4, 0, 0), alpha %.3f (peak 0.16)" % overlay.color.a)
	tm_o.time_of_day = saved_hour
	check(overlay.material != null and overlay.material.shader.resource_path.ends_with("critical_edges.gdshader"), "at the edges, not a full-screen wash")
	var ranges := {}
	for darkness in [0.0, 0.5, 1.0]:
		var lo := 1.0
		var hi := 0.0
		for i in 200:
			var a: float = H.critical_alpha_at(1.0, i / 200.0 / H.CRITICAL_PULSE_HZ, darkness)
			lo = minf(lo, a)
			hi = maxf(hi, a)
		ranges[darkness] = Vector2(lo, hi)
	check(is_equal_approx(ranges[0.0].y, 0.24) and is_equal_approx(ranges[1.0].y, 0.16) and ranges[0.0].y <= 0.25, "peak alpha 0.24 by day, 0.16 at night (the guide's limit is 0.25)")
	check(is_equal_approx(ranges[0.0].x, 0.24 * (1.0 - 0.35)) and is_equal_approx(ranges[1.0].x, 0.16 * (1.0 - 0.25)), "pulse depth 0.35 by day (%.3f-%.3f), 0.25 at night (%.3f-%.3f)" % [ranges[0.0].x, ranges[0.0].y, ranges[1.0].x, ranges[1.0].y])
	check(ranges[0.5].y > ranges[1.0].y and ranges[0.5].y < ranges[0.0].y, "dusk is in between")
	check(H.critical_color_at(1.0, 0.0, 0.0).is_equal_approx(Color(0.78, 0.10, 0.08, H.critical_alpha_at(1.0, 0.0, 0.0))) and is_equal_approx(H.critical_color_at(1.0, 0.0, 1.0).r, 0.4) and is_equal_approx(H.critical_color_at(1.0, 0.0, 1.0).g, 0.0), "colour lerps from #C71A14 to the old dark red")
	check(H.critical_alpha_at(0.0, 0.3, 0.0) == 0.0 and H.critical_alpha_at(0.0, 0.3, 1.0) == 0.0, "nothing at zero level")
	# Never on the end screen, collapse or death.
	home.skip_presentation = false
	holder.apply_bodies([])
	life.reset_to_first_life()
	stats.damage_health(stats.MAX_VALUE)
	await process_frame
	await process_frame
	check(es.is_playing() and not overlay.visible, "hidden during the collapse screen")
	es.advance(es.C_FADE_IN - es.t + 0.01)
	await process_frame
	check(not overlay.visible, "still hidden in the fade-in")
	es.finish_now()
	stats.thirst = 5.0
	stats._emit_stat("thirst", 5.0, true)
	await process_frame
	check(overlay.visible, "back as a warning after it")
	life.collapses = 1
	stats.damage_health(stats.MAX_VALUE)
	await process_frame
	await process_frame
	check(es.is_playing() and es.mode == es.Mode.DEATH and not overlay.visible, "hidden during the death screen")
	es.advance(5.0)
	check(not overlay.visible, "hidden over the epitaph")
	es.finish_now()
	home.skip_presentation = true
	holder.apply_bodies([])
	life.reset_to_first_life()
	reset_player()
	clear_test_saves()

## Style guide P1: mist at the map's edges, both zones, warm by day.
func test_edge_fog() -> void:
	section("Edge fog")
	var fog = home.get_node_or_null("EdgeFog")
	check(fog != null, "Game/EdgeFog exists")
	if fog == null:
		return
	var visual = home.get_node("VisualLayer")
	check(fog.get_index() > visual.get_index() and fog.z_index > 0, "drawn above VisualLayer (under the HUD's layer)")
	check(fog.light_mask == 0, "lights don't brighten it")
	var in_b := 0
	for r in fog.rects:
		if r.position.x >= 1040.0:
			in_b += 1
	check(fog.rects.size() >= 12 and in_b >= 6, "built from every floor, zone B and the road included (%d floors, %d east)" % [fog.rects.size(), in_b])
	var clear_spots := {
		"zone A street": Vector2(160, 584),
		"Sam's bed": home.get_node("World/PlayerHouse/Bed").global_position,
		"the yard": Vector2(160, 340),
		"House 3's back room": Vector2(640 + 250, 728 + 230),
		"the road to zone B": Vector2(1200, 584),
		"zone B street": Vector2(1760, 584),
		"zone B home's bed": home.get_node("World/ZoneB/Home/Bed").global_position,
		"zone B house": Vector2(1880 + 160, 728 + 128),
		"House 2's front door": Vector2(200, 720),
		"the yard gate": Vector2(160, 448),
		"Sam's front wall": Vector2(160, 232),
		"zone B home's door": Vector2(1640, 720),
	}
	for spot in clear_spots:
		check(fog.alpha_at(clear_spots[spot]) == 0.0, "no mist at %s" % spot)
	# The gaps between the houses are floored, so the mist doesn't pool in them.
	check(fog.CLOSE_GAP == 80.0, "CLOSE_GAP is 80")
	var gap_spots := {
		"the alley west of House 2": Vector2(-100, 790), "the alley's middle": Vector2(-100, 856), "the alley's far end": Vector2(-100, 960),
		"the alley east of House 2": Vector2(500, 790), "the east alley's middle": Vector2(500, 856), "the east alley's far end": Vector2(500, 960),
		"zone B's side yard (north)": Vector2(1800, 740), "zone B's side yard (middle)": Vector2(1800, 856), "zone B's side yard (south)": Vector2(1800, 940),
	}
	for spot in gap_spots:
		check(fog.alpha_at(gap_spots[spot]) == 0.0, "no mist in %s" % spot)
	for gap in ["World/Alleys/West", "World/Alleys/East", "World/ZoneB/SideYard/Straw"]:
		var floor_node = home.get_node_or_null(gap)
		check(floor_node != null and floor_node.get_child_count() >= 8, "%s is tiled floor (%d tiles)" % [gap, floor_node.get_child_count() if floor_node != null else 0])
	var straw = home.get_node("World/ZoneB/SideYard/Straw")
	check(same_colour(straw.tile_modulate, Color(1.55, 0.80, 0.70)) and straw.area_size == Vector2(160, 256) and straw.origin == Vector2(1720, 728), "the side yard is dry straw, Color(1.55, 0.80, 0.70), exactly the 160 x 256 gap")
	var alley = home.get_node("World/Alleys/West")
	check(same_colour(alley.tile_modulate, home.get_node("World/Yard/Grass").tile_modulate), "the alleys are the yard's lawn")
	for bush_name in ["DryBushA", "DryBushB"]:
		var dry = home.get_node_or_null("World/ZoneB/SideYard/%s" % bush_name)
		var spr = null
		for node in home.get_node("VisualLayer").get_children():
			if node is IsoSprite2D and node._logical_owner == dry:
				spr = node
		check(spr != null and same_colour(spr.modulate, Color(1.45, 0.80, 0.55)) and not (dry is Area2D) and dry.get_script() == null, "%s: a dry, decorative bush (modulate 1.45, 0.80, 0.55; no forage script)" % bush_name)
	var misty := {
		"north of Sam's house": Vector2(160, -120),
		"west of zone A": Vector2(-1000, 584),
		"east of zone B": Vector2(2400, 584),
		"north of zone B's street": Vector2(1760, 400),
		"beside the road to zone B": Vector2(1200, 470),
		"south of zone B's houses": Vector2(1900, 1050),
		"far off the map": Vector2(5000, 5000),
	}
	for spot in misty:
		check(fog.alpha_at(misty[spot]) >= 0.99, "solid mist %s" % spot)
	var edge: float = fog.alpha_at(Vector2(-712, 584))
	check(edge > 0.0 and edge < 1.0, "it fades in over the last of the ground (%.2f at the west edge)" % edge)
	# Colours: the guide's mist after the world's ambient multiplies them.
	var mat = fog.material
	fog.set_colors(0.0, home.DAY_COLOR)
	var near_day: Color = mat.get_shader_parameter("near_color") * home.DAY_COLOR
	var far_day: Color = mat.get_shader_parameter("far_color") * home.DAY_COLOR
	check(near_day.is_equal_approx(fog.DAY_NEAR) and far_day.is_equal_approx(fog.DAY_FAR), "warm day mist: near #847E78, far #4A4642")
	fog.set_colors(1.0, home.NIGHT_COLOR)
	var near_night: Color = mat.get_shader_parameter("near_color") * home.NIGHT_COLOR
	var far_night: Color = mat.get_shader_parameter("far_color") * home.NIGHT_COLOR
	check(near_night.is_equal_approx(fog.NIGHT_NEAR) and far_night.is_equal_approx(fog.NIGHT_FAR), "night mist: near #10192B, far #080B14")
	check(home.DAY_FOG_COLOR.is_equal_approx(fog.DAY_FAR) and home.NIGHT_FOG_COLOR.is_equal_approx(fog.NIGHT_FAR), "the clear colour is the far mist")
	# Zone B mist: the guide's #3F4C59 by day, #070D18 at night, cross-faded by
	# the player's x with the same mix as the ambient and the clear colour.
	var tm = root.get_node("TimeManager")
	var saved_t: float = tm.time_of_day
	var saved_x: float = home.player.global_position.x
	check(fog.ZONE_B_DAY_FAR.is_equal_approx(home.ZONE_B_DAY_FOG) and fog.ZONE_B_NIGHT_FAR.is_equal_approx(home.ZONE_B_NIGHT_FOG), "zone B's far mist is the world's zone B fog colour")
	check(fog.ZONE_B_NIGHT_NEAR.is_equal_approx(Color("0D202C")), "zone B night near mist is #0D202C")
	check(fog.ZONE_B_DAY_FAR.is_equal_approx(Color("3F4C59")) and fog.ZONE_B_NIGHT_FAR.is_equal_approx(Color("070D18")), "zone B far mist #3F4C59 day, #070D18 night")
	check(fog.far_color(0.0, 0.0).is_equal_approx(fog.DAY_FAR) and fog.far_color(1.0, 0.0).is_equal_approx(fog.NIGHT_FAR), "zone A mist unchanged at mix 0")
	for phase in [["day", 12.0, 0.0], ["night", 23.0, 1.0]]:
		tm.time_of_day = phase[1]
		var seen_far := []
		for px in [160.0, 1000.0, 1200.0, 1360.0, 1840.0]:
			home.player.global_position.x = px
			home._update_lighting()
			var mix: float = home._zone_mix
			var amb: Color = home.canvas_modulate.color
			var far_shown: Color = mat.get_shader_parameter("far_color") * amb
			var near_shown: Color = mat.get_shader_parameter("near_color") * amb
			var expect_far: Color = fog.far_color(tm.get_darkness(), mix)
			check(far_shown.is_equal_approx(expect_far) and expect_far.is_equal_approx(home.fog_at(tm.get_darkness(), mix)), "%s, x=%d (mix %.2f): the mist's far colour %s is the clear colour (no seam)" % [phase[0], px, mix, far_shown.to_html(false)])
			check(near_shown.is_equal_approx(fog.near_color(tm.get_darkness(), mix)), "%s, x=%d: near colour follows the zone mix" % [phase[0], px])
			seen_far.append(far_shown)
		check(seen_far[0].is_equal_approx(Color("4A4642" if phase[2] == 0.0 else "080B14")), "%s, zone A: the warm mist" % phase[0])
		check(seen_far[4].is_equal_approx(Color("3F4C59" if phase[2] == 0.0 else "070D18")), "%s, zone B: far mist %s" % [phase[0], "#3F4C59" if phase[2] == 0.0 else "#070D18"])
		check(not seen_far[2].is_equal_approx(seen_far[0]) and not seen_far[2].is_equal_approx(seen_far[4]), "%s: mid-connector is a blend" % phase[0])
	tm.time_of_day = saved_t
	home.player.global_position.x = saved_x
	home._update_lighting()

## Colours within one 8-bit step (scene files round to 4 decimals).
func same_colour(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.004 and absf(a.g - b.g) < 0.004 and absf(a.b - b.b) < 0.004

## Style guide P1: 9x9 stat icons replace the Food/Water/Energy/Health
## text; 6 px bars with a 1 px border.
func test_hud_icons() -> void:
	section("HUD icons")
	reset_player()
	await process_frame
	var bars_box = hud.get_node("StatsPanel/VBox/Bars")
	var texts := []
	for child in bars_box.get_children():
		if child is Label:
			texts.append(child.text)
	check(texts.is_empty(), "no stat text labels left %s" % str(texts))
	var colours := {"Hunger": Color("C9984C"), "Thirst": Color("6D9CC3"), "Fatigue": Color("8E86B8"), "Health": Color("BC5B55")}
	for stat in colours:
		var icon = bars_box.get_node_or_null("%sIcon" % stat)
		var bar = bars_box.get_node("%sBar" % stat)
		check(icon is TextureRect and icon.texture != null and icon.texture.get_size() == Vector2(9, 9), "%s: a 9x9 icon" % stat)
		if not (icon is TextureRect) or icon.texture == null:
			continue
		var img: Image = icon.texture.get_image()
		var fills := {}
		var outline := 0
		for y in 9:
			for x in 9:
				var c: Color = img.get_pixel(x, y)
				if c.a < 0.5:
					continue
				if same_colour(c, Color("0B0E12")):
					outline += 1
				else:
					fills[c.to_html(false)] = true
		var fill_colour: Color = bar.get_theme_stylebox("fill").bg_color
		check(fills.size() == 1 and same_colour(Color(fills.keys()[0]), colours[stat]) and same_colour(fill_colour, colours[stat]) and outline > 8,
				"%s: one flat fill, the bar's colour, with a dark outline" % stat)
		var bg = bar.get_theme_stylebox("background")
		check(bar.custom_minimum_size.y == 6.0 and same_colour(bg.bg_color, Color("0B0E12")) and same_colour(bg.border_color, Color("2E3740")) and bg.border_width_top == 1,
				"%s: 6 px bar, 1 px #2E3740 border on #0B0E12" % stat)
	var panel = hud.get_node("StatsPanel")
	check(panel.size.x >= 104.0 and panel.size.x <= 124.0 and panel.size.y <= 84.0, "the panel stays about 114 x 78 (%.0f x %.0f)" % [panel.size.x, panel.size.y])
	# Critical: that stat's icon goes danger red; the others don't.
	stats.thirst = 5.0
	stats._emit_stat("thirst", 5.0, true)
	await process_frame
	var thirst_icon = bars_box.get_node("ThirstIcon")
	check(thirst_icon.texture.resource_path.ends_with("hud_water_critical.png"), "a critical stat's icon turns danger red")
	check(bars_box.get_node("HungerIcon").texture.resource_path.ends_with("hud_food.png"), "the others stay as they are")
	stats.thirst = 100.0
	stats._emit_stat("thirst", 100.0, true)
	await process_frame
	check(thirst_icon.texture.resource_path.ends_with("hud_water.png"), "and back when it recovers")
	reset_player()

func test_end_screen() -> void:
	section("End screen")
	var sm = root.get_node("SaveManager")
	var life = home.get_node("LifeState")
	var holder = home.get_node("World/Remains")
	var es = home.end_screen
	var hud = home.get_node("HUD")
	home.skip_presentation = false
	clear_test_saves()
	holder.apply_bodies([])
	life.reset_to_first_life()
	reset_player()
	# The collapse: black, recovery in the dark, back.
	stats.damage_health(stats.MAX_VALUE)
	await process_frame
	await process_frame
	check(es.is_playing() and es.mode == es.Mode.COLLAPSE, "the first zero plays the collapse")
	check(player.process_mode == Node.PROCESS_MODE_DISABLED, "input is off during it")
	check(not sm.save_game(), "and autosave is blocked")
	check(stats.health == 0.0, "nothing has happened before the black")
	check(same_colour(Color(es._black.color, 1.0), Color("0C0A09")), "the collapse goes to warm black #0C0A09, not the death's")
	es.advance(0.5 - es.t)
	check(hud.get_node("StatsPanel").modulate.a == 1.0, "the HUD isn't dimmed")
	check(es._black.color.a > 0.2 and es._black.color.a < 0.5, "it eases in (alpha %.2f at 0.5 s)" % es._black.color.a)
	check(es._dark_line.modulate.a == 0.0 and es._hours_line.modulate.a == 0.0, "no words before the black")
	es.advance(es.C_RECOVER - es.t + 0.01)
	check(stats.health == stats.MAX_VALUE and life.collapses == 1, "recovery happens in the dark")
	es.advance(1.5 - es.t)
	check(es._dark_line.text == "Everything goes dark." and es._dark_line.modulate.a > 0.99 and es._hours_line.modulate.a == 0.0, "at 1.0 s: Everything goes dark.")
	check(same_colour(es._dark_line.get_theme_color("font_color"), Color("A3ADB4")) and es._dark_line.get_theme_font_size("font_size") == 16, "16 px, #A3ADB4")
	es.advance(2.4 - es.t)
	check(es._hours_line.text == "Eight hours pass." and is_equal_approx(es._hours_line.modulate.a, 0.7), "at 2.0 s: Eight hours pass., at alpha 0.7")
	check(es._name.modulate.a == 0.0 and es._cause.modulate.a == 0.0, "no name, no cause")
	es.skip()
	check(es.t < 2.5, "not skippable")
	es.advance(es.C_FADE_IN - es.t + 0.01)
	check(player.process_mode == Node.PROCESS_MODE_INHERIT and not sm.handoff_in_progress, "input and autosave come back with the fade-in")
	es.finish_now()
	check(not es.is_playing(), "the collapse ends")
	# The death, beat by beat.
	var id_before: int = life.id
	stats.damage_health(stats.MAX_VALUE)
	await process_frame
	await process_frame
	check(es.is_playing() and es.mode == es.Mode.DEATH, "the second zero plays the death")
	check(es._name.text == "Sam" and es._survived.text.begins_with("Survived ") and es._cause.text != "", "epitaph: name, time survived, cause")
	check(not es._survived.text.contains("0 day"), "no '0 days' in it ('%s')" % es._survived.text)
	check(es._card.get_theme_color("font_shadow_color") == Color(0, 0, 0, 0.67) and es._card.get_theme_constant("shadow_offset_y") == 1
			and es._card.get_theme_constant("shadow_offset_x") == 0 and es._card.get_theme_font_size("font_size") == 24, "the name card: size 24, a 1 px black shadow at (0, 1), alpha 0.67")
	check(player.journal.entries.back()["text"] == "Your legs give way.", "\"Your legs give way.\" goes in the journal of the life that ended")
	es.advance(1.0)
	check(hud.get_hope_desaturation() > 0.5, "the world greys")
	check(hud.get_node("StatsPanel").modulate.a < 1.0, "the HUD dims")
	check(life.id == id_before and holder.get_remains().is_empty(), "no handoff before the screen is black")
	es.skip()
	check(es.t < es.D_HANDOFF, "no skipping before 3.2 s")
	es.advance(es.D_HANDOFF - es.t + 0.01)
	check(life.id == id_before + 1 and holder.get_remains().size() == 1, "the handoff runs at black")
	check(FileAccess.file_exists(TEST_SAVE), "and commits the new life")
	check(not sm.save_game(), "autosave stays off while the screen plays")
	check(player.process_mode == Node.PROCESS_MODE_DISABLED, "input stays off")
	# Alphas are a pure function of t: look at the holds without moving on.
	var real_t: float = es.t
	var alphas_at := func(at: float) -> Array:
		es.t = at
		es._apply()
		return [es._name.modulate.a, es._survived.modulate.a, es._cause.modulate.a, es._continue.modulate.a, es._hint.modulate.a]
	var a46: Array = alphas_at.call(4.7)
	var a69: Array = alphas_at.call(6.9)
	check(a46[0] > 0.99 and a46[1] > 0.99 and a46[2] > 0.99 and a69[0] > 0.99 and a69[1] > 0.99 and a69[2] > 0.99, "name, time and cause all show together from 4.6 s to 7.0 s")
	var a73: Array = alphas_at.call(7.3)
	check(a73[0] < 0.8 and a73[0] > 0.2, "and fade out between 7.0 s and 7.6 s")
	var a85: Array = alphas_at.call(8.5)
	var a110: Array = alphas_at.call(11.0)
	var a81: Array = alphas_at.call(8.1)
	check(a81[4] == 0.0 and a85[4] > 0.99 and a110[4] > 0.99 and a85[3] > 0.99, "the prompt is up from 8.2 s and stays until the fade-in at 11.2 s")
	es.t = real_t
	es._apply()
	es.advance(es.SKIP_AFTER - es.t + 0.01)
	es.skip()
	check(is_equal_approx(es.t, es.D_CONTINUE), "a key skips the epitaph")
	es.skip()
	check(is_equal_approx(es.t, es.D_FADE_IN), "and the wake-up line")
	check(player.process_mode == Node.PROCESS_MODE_INHERIT and not sm.handoff_in_progress, "input and autosave come back with the fade-in")
	check(es._card.text == life.survivor_name and life.survivor_name != "Sam", "the name card is the new survivor")
	check(is_equal_approx(hud.get_hope_desaturation(), es.AFTER_DEATH_DESATURATION), "the colour starts drained and comes back")
	check(hud.get_node("StatsPanel").modulate.a == 1.0, "the HUD is back")
	check(player.journal.entries.back()["text"] == "A room you don't know.", "the new journal opens")
	check(es.D_EPITAPH_OUT == 7.0 and es.D_CONTINUE == 7.6 and es.D_HINT == 8.2 and es.D_FADE_IN == 11.2 and es.D_CARD_IN == 12.2
			and es.D_SECOND_LINE == 12.6 and es.D_CARD_OUT == 15.2 and es.D_END == 15.6, "the guide's epitaph-hold timings")
	check(es.D_FADE_IN - es.D_HINT == 3.0, "'Space to continue' shows for 3.0 s before the screen moves on")
	es.advance(es.D_SECOND_LINE - es.t + 0.01)
	check(player.journal.entries.back()["text"] == "Somewhere in this town, someone didn't make it.", "and notes the death")
	es.advance(es.D_END)
	check(not es.is_playing(), "the sequence ends")
	# Quitting mid-death finishes it.
	reset_player()
	life.collapses = 1
	var id_quit: int = life.id
	stats.damage_health(stats.MAX_VALUE)
	await process_frame
	await process_frame
	es.advance(1.0)
	home.get_tree().call_group("end_screen", "finish_now")
	check(life.id == id_quit + 1 and holder.get_remains().size() == 2 and not es.is_playing(), "quitting mid-death completes the handoff")
	check(not sm.handoff_in_progress and player.process_mode == Node.PROCESS_MODE_INHERIT, "and leaves nothing blocked")
	# Cleanup.
	home.skip_presentation = true
	holder.apply_bodies([])
	life.reset_to_first_life()
	reset_player()
	clear_test_saves()

func test_handoff() -> void:
	section("Death and handoff")
	reset_player()
	var sm = root.get_node("SaveManager")
	var life = home.get_node("LifeState")
	var holder = home.get_node("World/Remains")
	var tm = root.get_node("TimeManager")
	var voice: String = load("res://scripts/objects/radio.gd").VOICE_MESSAGE
	clear_test_saves()
	holder.apply_bodies([])
	life.reset_to_first_life()
	# Sam, mid-life, out on the street with things in the bag.
	var street := Vector2(300, 590)
	player.global_position = street
	inv.add_item(item("bandage"), 2)
	inv.add_item(item("apple"), 1)
	discoveries.record("radio_voice")
	discoveries.record("house1_note")
	player.journal.clear_all()
	root.get_node("Notifier").send(voice)
	player.skills.levels["first_aid"] = 3.0
	hope.set_hope(30.0)
	dog.calm_feedings = dog.feedings_needed()
	dog.companion = true
	dog.returned = true
	dog.last_fed_day = 4
	dog.state = dog.State.FOLLOW
	dog.health = 5.0
	dog.global_position = street + Vector2(20, 0)
	var stray_b = home.get_node("World/StrayDogB")
	stray_b._set_dead()
	var stray_b_at = stray_b.global_position
	var clock = tm.get_total_hours()
	life.collapses = 1
	var bag_before = inv.get_save_data()["slots"].filter(func(x): return x is Dictionary)
	check(home.handoff(load("res://scripts/life/death_cause.gd").make("thirst")), "the handoff commits")
	# The body.
	var bodies = holder.get_remains()
	check(bodies.size() == 1 and bodies[0].survivor_name == "Sam" and bodies[0].global_position.distance_to(street) < 0.01, "Sam's body stays where they fell")
	var rec = bodies[0].current_record()
	check(rec["cause_id"] == "thirst" and rec["cause_text"] == "The thirst won." and rec["heard_voice"] and not rec["on_bed"], "with the cause, and that they heard the voice")
	check(rec["inventory"].size() == bag_before.size() and rec["inventory"][0]["path"] == bag_before[0]["path"], "the bag is on the body")
	check(bodies[0].build_note().body.contains(voice), "the remains note mentions the voice")
	check(rec["zone_id"] == "zone_a" and rec["id"] == 1, "zone and id recorded")
	# The new life.
	check(life.id == 2 and life.survivor_name == Survivors.LATER_NAMES[0] and life.collapses == 0, "a new survivor, life 2, no collapses")
	check(is_equal_approx(life.started_at_hours, clock) and is_equal_approx(tm.get_total_hours(), clock), "the clock didn't move")
	check(player.global_position == life.get_home_place().spawn_point(), "waking at the new home")
	check(player.sprite.modulate.is_equal_approx(Survivors.LATER_TINTS[0]), "tinted")
	check(stats.health == 100.0 and stats.hunger == 100.0 and stats.thirst == 100.0 and stats.fatigue == 100.0, "a fresh body")
	check(is_equal_approx(hope.hope, hope.START_HOPE) and hope.effects.is_empty(), "default hope")
	check(player.skills.levels.is_empty() and discoveries.found.is_empty() and player.journal.entries.is_empty(), "no skills, discoveries or journal carried over")
	var kit = inv.slots.filter(func(x): return x != null).map(func(x): return x["item"].resource_path)
	check(kit.size() == 3 and kit.has("res://resources/items/canned_food.tres") and kit.has("res://resources/items/bottled_water.tres")
			and kit.has("res://resources/items/bandage.tres"), "the starter kit, nothing else")
	# Dogs.
	check(not dog.companion and dog.calm_feedings == 0 and not dog.returned and dog.last_fed_day == 0 and not dog.dead, "the companion forgets you, still alive")
	check(dog.health == dog.tuning.health and dog.state != dog.State.FOLLOW, "healed and idle")
	check(absf(dog.global_position.distance_to(street) - home.COMPANION_WAIT_DISTANCE) < 1.0, "and waits near the body")
	check(stray_b.dead and stray_b.global_position == stray_b_at, "a dead dog stays where it fell")
	# Saved.
	check(not sm.handoff_in_progress and FileAccess.file_exists(TEST_SAVE), "the save is written and autosave is back")
	var data = read_test_save()
	check(data["world"]["bodies"].size() == 1 and data["life"]["id"] == 2 and data["life"]["collapses"] == 0, "body and new life are on disk")
	check(not data["world"]["nodes"][sm._key_for(dog)]["companion"], "the dog's reset is on disk")
	# A second death: second body; names continue.
	life.collapses = 1
	player.global_position = street + Vector2(4, 0)
	home.handoff(load("res://scripts/life/death_cause.gd").make("hunger"))
	check(holder.get_remains().size() == 2 and life.survivor_name == Survivors.LATER_NAMES[1] and life.id == 3, "a second death: two bodies, the next name")
	check(holder.get_remains()[1].global_position.distance_to(holder.get_remains()[0].global_position) >= holder.OVERLAP_DISTANCE, "bodies don't overlap")
	# Collapse recovery for the new life goes to the new home.
	reset_player()
	var expected = life.get_home_place().spawn_point()
	player.global_position = street
	stats.drain_health(500.0)
	await process_frame
	check(life.collapses == 1 and player.global_position == expected, "the new life's first collapse wakes at its own home")
	# Saving during the handoff is a no-op; a failed handoff write keeps autosave blocked.
	sm.handoff_in_progress = true
	check(not sm.save_game(), "autosave does nothing during a handoff")
	sm.handoff_in_progress = false
	var real_path = sm.save_path
	sm.save_path = "user://dev/run_tests/no_such_dir/save.json"
	life.collapses = 1
	check(not home.handoff(load("res://scripts/life/death_cause.gd").make("body")) and sm.autosave_blocked, "a failed handoff write blocks autosave")
	sm.save_path = real_path
	sm.autosave_blocked = false
	# Death in bed during sleep: on the bed, no 8-hour recovery jump.
	reset_player()
	var bed = home.get_node("World/PlayerHouse/Bed")
	player.global_position = bed.global_position + Vector2(20, 0)
	var before_sleep = tm.get_total_hours()
	life.collapses = 1
	home.handoff(load("res://scripts/life/death_cause.gd").make("infection"), true)
	var last = holder.get_remains()[-1]
	check(last.current_record()["on_bed"] and last.global_position.distance_to(bed.global_position) < holder.OVERLAP_DISTANCE * 4, "dying asleep leaves the body on the bed")
	check(is_equal_approx(tm.get_total_hours(), before_sleep), "and no recovery hours pass")
	# A save loaded at 0 health finishes the death exactly once.
	reset_player()
	var count_before = holder.get_remains().size()
	var id_before = life.id
	life.collapses = 1
	stats.health = 0.0
	home.resolve_zero_health_after_load()
	await process_frame
	check(holder.get_remains().size() == count_before + 1 and life.id == id_before + 1 and stats.health == 100.0, "loading at 0 health after a collapse completes one death")
	reset_player()
	stats.health = 0.0
	home.resolve_zero_health_after_load()
	await process_frame
	check(holder.get_remains().size() == count_before + 1 and life.collapses == 1 and stats.health == 100.0, "and before any collapse, it's the collapse")
	# Cleanup.
	holder.apply_bodies([])
	life.reset_to_first_life()
	stray_b.dead = false
	stray_b.health = stray_b.tuning.health
	var shape = stray_b.get_node_or_null("CollisionShape2D")
	if shape != null:
		shape.set_deferred("disabled", false)
	if is_instance_valid(stray_b._sprite):
		stray_b._sprite.flip_v = false
		stray_b._sprite.modulate = Color(1, 1, 1)
	clear_test_saves()
	reset_player()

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
	var bed = home.get_node("World/PlayerHouse/Bed")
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
	home.get_node("World/PlayerHouse/Bed").interact(player)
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
	var bush = home.get_node("World/Yard/BushA")
	bush.uses_remaining = 0
	root.get_node("TimeManager").morning_arrived.emit(99)
	check(bush.uses_remaining == 1, "a bush regrows one use a morning")
	var seen := {}
	var table = load("res://resources/loot/home_medicine_cabinet.tres")
	for i in 100:
		for entry in table.roll():
			seen[entry["item"].display_name] = true
	check(seen.has("Antibiotics") and seen.size() == 3, "cabinet can turn up all three medicines")

func test_sink() -> void:
	section("Sink")
	reset_player()
	stats.thirst = 20.0
	home.get_node("World/PlayerHouse/Sink").interact(player)
	check(stats.thirst > 50.0, "drinking from the tap restores thirst")

func test_companion() -> void:
	section("Companion")
	reset_player()
	var stray = home.get_node("World/StrayDogA")
	player.global_position = dog.global_position + Vector2(20, 0)
	check(dog.feedings_needed() == 2 and stray.feedings_needed() == 3, "a yard dog trusts sooner than a stray")
	var labels: Array = []
	for action in dog.get_actions(player):
		labels.append(action["label"])
	check(not labels.has("Offer food") and labels.has("Scare it off"), "with nothing to eat you can only scare it")
	inv.add_item(item("milk"), 1, 80.0)
	labels.clear()
	for action in dog.get_actions(player):
		labels.append(action["label"])
	check(not labels.has("Offer food"), "rotten food is not offered")
	inv.slots[slot_of("Milk")] = null
	inv.add_item(item("crackers"), 1)
	check(dog.offer_food(player), "offering food starts")
	check(count_of("Crackers") == 1 and dog.calm_feedings == 0, "the food stays in your hand until it takes it")
	actions.cancel()
	check(count_of("Crackers") == 1 and dog.calm_feedings == 0, "stopping keeps the food")
	check(dog.offer_food(player), "you can offer again")
	actions._process(dog.tuning.offer_seconds + 0.1)
	check(count_of("Crackers") == 0 and dog.calm_feedings == 1 and not dog.companion, "one feeding is not trust yet")
	inv.add_item(item("crackers"), 1)
	check(dog.offer_food(player), "the second offer starts")
	actions._process(dog.tuning.offer_seconds + 0.1)
	check(dog.companion and dog.state == dog.State.FOLLOW, "the yard dog follows after two calm feedings")
	check(hope.effects.filter(func(e): return e["id"] == "dog_tamed").size() == 1, "taming lifts hope once")
	var health_before = stats.health
	dog._process_chase(player)
	check(stats.health == health_before and dog.state == dog.State.FOLLOW, "a companion does not bite you")
	player.global_position = dog.global_position + Vector2(80, 0)
	dog._process_follow(player)
	check(dog.velocity.length() > 0.0, "it follows when you walk off")
	player.global_position = dog.global_position + Vector2(10, 0)
	dog._process_follow(player)
	check(dog.velocity == Vector2.ZERO, "and it stops at your heel")
	player.global_position = stray.global_position + Vector2(20, 0)
	labels.clear()
	for action in stray.get_actions(player):
		labels.append(action["label"])
	check(not labels.has("Offer food") and not stray.offer_food(player), "a second dog is not offered to")
	var save_manager = root.get_node("SaveManager")
	var fed = dog.calm_feedings
	save_manager.save_game()
	dog.companion = false
	dog.calm_feedings = 0
	dog.state = dog.State.ROAM
	dog.global_position = dog.home_position + Vector2(40, 0)
	save_manager.load_game()
	check(dog.companion and dog.calm_feedings == fed and dog.state == dog.State.FOLLOW, "trust survives a save")
	reset_player()

	player.global_position = dog.global_position + Vector2(70, 0)
	dog.bite_timer = 0.0
	dog._set_state(dog.State.CHASE)
	dog.process_mode = Node.PROCESS_MODE_INHERIT
	# move_and_slide() steps by the engine's physics delta, not the 0.05
	# passed here, and that isn't always 1/60 headless (seen at 1/120), so
	# give it enough frames to close 70px either way.
	for _i in 80:
		dog._physics_process(0.05)
	check(stats.health < 100.0 and injuries.is_bleeding, "a dog that catches you does bite")
	dog.process_mode = Node.PROCESS_MODE_DISABLED
	reset_player()

	inv.add_item(item("crackers"), 1)
	player.global_position = dog.global_position + Vector2(40, 0)
	dog.bite_timer = 0.0
	dog._set_state(dog.State.CHASE)
	var health_while_offering = stats.health
	check(dog.offer_food(player), "an offer can start while it is chasing")
	dog.process_mode = Node.PROCESS_MODE_INHERIT
	for _i in 20:
		dog._physics_process(0.05)
	check(stats.health == health_while_offering and actions.is_active, "it holds still instead of biting during the offer")
	actions._process(dog.tuning.offer_seconds + 0.1)
	check(dog.calm_feedings == 1 and stats.health == health_while_offering, "the offer finishes and you are unhurt")
	dog.process_mode = Node.PROCESS_MODE_DISABLED
	reset_player()

## Tames the yard dog on the spot (two calm feedings' worth).
func tame_yard_dog() -> void:
	dog.calm_feedings = dog.feedings_needed() - 1
	player.global_position = dog.global_position + Vector2(20, 0)
	inv.add_item(item("crackers"), 1)
	dog._finish_offer(player)

func test_dog_daily_food() -> void:
	section("Companion: daily food")
	reset_player()
	var tm = root.get_node("TimeManager")
	tame_yard_dog()
	check(dog.companion and dog.last_fed_day == tm.day, "taming counts as today's meal")
	check(dog.get_actions(player).is_empty(), "nothing to feed it twice in a day")
	var today = tm.day
	dog._on_morning(today + 1)
	check(dog.companion and not dog.hanging_back, "fed yesterday: fine this morning")
	tm.day = today + 1
	inv.add_item(item("milk"), 1, 80.0)
	check(dog.get_actions(player).is_empty() and not dog.feed(player), "rotten food is refused")
	inv.slots[slot_of("Milk")] = null
	dog._on_morning(today + 2)
	check(dog.companion and dog.hanging_back, "one missed morning: it hangs back")
	player.global_position = dog.global_position + Vector2(80, 0)
	dog._process_follow(player)
	check(dog.velocity == Vector2.ZERO, "and won't follow")
	tm.day = today + 2
	inv.add_item(item("crackers"), 1)
	var labels = dog.get_actions(player).map(func(a): return a["label"])
	check(labels == ["Feed it"], "a companion can be fed")
	check(dog.feed(player) and count_of("Crackers") == 0 and not dog.hanging_back and dog.last_fed_day == today + 2,
			"feeding is immediate and it follows again")
	check(not actions.is_active, "no standing still for a companion")
	dog._on_morning(today + 4)
	check(dog.companion and dog.hanging_back, "missed again: hanging back")
	dog._on_morning(today + 5)
	check(not dog.companion and dog.returned and dog.calm_feedings == 0, "two missed mornings: it leaves")
	check(dog.global_position == dog.home_position and dog.state != dog.State.FOLLOW, "back at its den")
	check(hope.effects.filter(func(e): return e["id"] == "dog_left").size() == 1, "losing it weighs on you")
	check(dog.feedings_needed() == dog.tuning.returned_feedings_needed, "and it's harder to win back")
	var sm = root.get_node("SaveManager")
	clear_test_saves()
	dog.last_fed_day = 7
	sm.save_game()
	dog.last_fed_day = 0
	dog.returned = false
	sm.load_game()
	check(dog.last_fed_day == 7 and dog.returned, "last fed day and a dog that left survive a save")
	clear_test_saves()
	tm.day = today
	reset_player()

func test_dog_risk() -> void:
	section("Companion: risk")
	reset_player()
	var stray = home.get_node("World/StrayDogA")
	tame_yard_dog()
	var lines := []
	var listen := func(t): lines.append(t)
	root.get_node("Notifier").message.connect(listen)
	stray.global_position = dog.global_position + Vector2(60, 0)
	dog._growl_timer = 0.0
	dog._growl_check(0.1)
	check(lines.has("Your dog growls low at something out there."), "near another dog it growls")
	lines.clear()
	dog._growl_check(0.1)
	check(lines.is_empty(), "but not every frame")
	# A feral dog goes for the nearer of you.
	player.global_position = stray.global_position + Vector2(60, 0)
	dog.global_position = stray.global_position + Vector2(20, 0)
	stray.state = stray.State.CHASE
	var health_before = stats.health
	stray.bite_timer = 0.0
	stray._process_chase(player)
	check(dog.health == dog.tuning.health - dog.tuning.bite_damage and stats.health == health_before,
			"a nearer companion is bitten instead of you")
	for _i in 3:
		stray.bite_timer = 0.0
		stray._process_chase(player)
	check(dog.dead and dog.state == dog.State.DEAD and not dog.companion, "four bites kill it")
	await physics_frame
	check(dog.get_node("CollisionShape2D").disabled and dog.is_inside_tree() and not dog.is_queued_for_deletion(),
			"the body stays, no collision")
	check(hope.effects.filter(func(e): return e["id"] == "dog_died").size() == 1, "its death is a heavy mood")
	check(lines.filter(func(t): return t.begins_with("Your dog lies still")).size() == 1, "and one journal line")
	var at = dog.global_position
	dog._physics_process(0.1)
	check(dog.global_position == at and dog.get_actions(player).is_empty(), "a dead dog doesn't move or act")
	stray.bite_timer = 0.0
	player.global_position = stray.global_position + Vector2(20, 0)
	stray._process_chase(player)
	check(stats.health < health_before, "with it gone, the feral dog comes for you")
	root.get_node("Notifier").message.disconnect(listen)
	var sm = root.get_node("SaveManager")
	clear_test_saves()
	sm.save_game()
	reset_player()
	check(not dog.dead, "(reset)")
	sm.load_game()
	check(dog.dead and dog.state == dog.State.DEAD and not dog.companion, "a dead dog stays dead after a save")
	await physics_frame
	check(dog.get_node("CollisionShape2D").disabled, "and has no collision")
	clear_test_saves()
	reset_player()

func test_dog_home() -> void:
	section("Companion: home at night")
	reset_player()
	var tm = root.get_node("TimeManager")
	var saved_time = tm.time_of_day
	tame_yard_dog()
	var bed = home.get_node("World/PlayerHouse/Bed")
	tm.time_of_day = 23.0
	player.global_position = Vector2(160, 330)
	hope._places.clear()
	dog.global_position = player.global_position + Vector2(60, 0)
	dog._process_follow(player)
	check(dog.state == dog.State.FOLLOW and dog.global_position.distance_to(bed.global_position) > 100.0,
			"in the yard at night it doesn't go to bed")
	player.global_position = bed.global_position + Vector2(-60, 0)
	hope.entered_place(home_place())
	dog._process_follow(player)
	check(dog.state == dog.State.SLEEP and dog.global_position.distance_to(bed.global_position + dog.tuning.bed_offset) < 0.01,
			"at night at home it's beside the bed")
	check(hope.effects.filter(func(e): return e["id"] == "dog_bedded").size() == 1, "bedding down is a small lift")
	dog.state = dog.State.FOLLOW
	dog._process_follow(player)
	check(hope.effects.filter(func(e): return e["id"] == "dog_bedded").size() == 1, "once a night")
	dog._process_sleep(player)
	check(dog.state == dog.State.SLEEP, "it sleeps while you're home")
	hope.exited_place(home_place())
	player.global_position = Vector2(160, 330)
	dog._process_sleep(player)
	check(dog.state == dog.State.FOLLOW and dog.global_position.distance_to(player.global_position) < 40.0,
			"go out and it's back at your side")
	hope.entered_place(home_place())
	dog._process_follow(player)
	tm.time_of_day = 9.0
	dog._process_sleep(player)
	check(dog.state == dog.State.FOLLOW, "morning: it's up")
	reset_player()
	tm.time_of_day = saved_time

func radio_felt(id: String) -> Array:
	return hope.effects.filter(func(e): return e["id"] == id).map(func(e): return e["total"])

func test_radio() -> void:
	section("Radio")
	reset_player()
	hope.set_hope(70.0)
	var radio = home.get_node("World/PlayerHouse/Radio")
	player.global_position = radio.global_position + Vector2(0, 30)
	check(radio.get_actions(player).is_empty(), "no reply, no other actions: you only listen")
	rng.force("radio", 0.5)
	check(radio.tune(player) and actions.is_active, "tuning takes time")
	actions._process(radio.TUNE_HOURS * 25.0 * 0.5)
	check(actions.is_active and radio_felt("radio_noise").is_empty(), "about an hour of it")
	actions._process(radio.TUNE_HOURS * 25.0)
	var noise = radio_felt("radio_noise")
	check(noise.size() == 1 and absf(noise[0] - radio.NOISE_COMFORT) < 0.5, "static is a little comfort (%.1f)" % (noise[0] if noise.size() else 0.0))
	rng.force("radio", 0.95)
	radio.tune(player)
	actions._process(radio.TUNE_HOURS * 25.0 + 0.1)
	noise = radio_felt("radio_noise")
	check(noise.size() == 2 and noise[1] < noise[0], "the thin loop, and it wears off")
	check(not discoveries.has_found(radio.VOICE_LORE_ID), "no voice yet")
	rng.force("radio", 0.0)
	radio.tune(player)
	actions._process(radio.TUNE_HOURS * 25.0 + 0.1)
	var voice = radio_felt("radio_voice")
	check(voice.size() == 1 and voice[0] >= 10.0, "the voice lifts hope hard (%.1f)" % (voice[0] if voice.size() else 0.0))
	check(discoveries.has_found(radio.VOICE_LORE_ID), "and is recorded")
	radio.tune(player)
	actions._process(radio.TUNE_HOURS * 25.0 + 0.1)
	voice = radio_felt("radio_voice")
	check(voice.size() == 2 and voice[1] < voice[0], "then less")
	discoveries.found.erase(radio.VOICE_LORE_ID)
	rng.clear_forced()
	reset_player()

func test_save_round_trip() -> void:
	section("Save round trip")
	reset_player()
	injuries.infection_severity = 2
	injuries.start_sprain()
	inv.add_item(item("antibiotics"))
	var fridge = home.get_node("World/PlayerHouse/Fridge")
	fridge.searched = true
	fridge.contents = [{"item": item("canned_food"), "count": 2}]
	var front = home.get_node("World/House3/FrontDoor")
	front._set_state(front.State.FORCED)
	var milk = item("milk")
	inv.add_item(milk, 1, 30.0)
	fridge.contents.append({"item": milk, "count": 1})
	illness.severity = 2
	illness.recovery_hours = 7.0
	discoveries.record("save_test_lore")
	hope.set_hope(42.0)
	hope.feel("save_test", -5.0, 1.0, 10.0)
	var photo = home.get_node("World/House1/PhotoFrame")
	photo._set_taken(true)
	keepsakes.spawn(item("keepsake_family_photo"), Vector2(220, 90))
	var save_manager = root.get_node("SaveManager")
	save_manager.save_game()
	hope.clear_all()
	photo._set_taken(false)
	for placed in keepsakes.get_placed():
		placed.queue_free()
		keepsakes.remove_child(placed)
	illness.clear_all()
	discoveries.found.clear()
	inv.slots[slot_of("Milk")] = null
	injuries.clear_all()
	inv.slots[slot_of("Antibiotics")] = null
	fridge.searched = false
	fridge.contents = []
	front._set_state(front.State.LOCKED)
	save_manager.load_game()
	check(injuries.infection_severity == 2 and injuries.sprain_severity == 1, "injuries survive a save")
	check(count_of("Antibiotics") == 1, "inventory survives a save")
	check(fridge.searched and fridge.contents.size() == 2 and fridge.contents[0]["count"] == 2, "container contents survive a save")
	check(slot_of("Milk") >= 0 and absf(inv.get_age(slot_of("Milk")) - 30.0) < 0.5, "food keeps its age through a save")
	check(illness.severity == 2 and is_equal_approx(illness.recovery_hours, 7.0), "illness survives a save")
	check(discoveries.has_found("save_test_lore"), "discoveries survive a save")
	check(front.state == front.State.FORCED, "a forced door stays broken after a save")
	check(is_equal_approx(hope.hope, 42.0) and hope.effects.filter(func(e): return e["id"] == "save_test").size() == 1, "hope and its mood effects survive a save")
	check(photo.taken and not photo.visible, "a taken keepsake stays taken")
	check(keepsakes.get_placed().size() == 1 and hope.keepsakes_at_home() == 1, "placed keepsakes survive a save")

## Removes the test save, its .bak/.tmp and any preserved copies. Returns
## how many preserved (.corrupt-*) copies there were.
func clear_test_saves() -> int:
	var preserved := 0
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(TEST_SAVE + suffix):
			DirAccess.remove_absolute(TEST_SAVE + suffix)
	for file in DirAccess.get_files_at(TEST_SAVE.get_base_dir()):
		if file.begins_with(TEST_SAVE.get_file() + ".corrupt-"):
			preserved += 1
			DirAccess.remove_absolute(TEST_SAVE.get_base_dir().path_join(file))
	return preserved

func write_test_save(text: String, path := TEST_SAVE) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func read_test_save(path := TEST_SAVE):
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func test_save_robustness() -> void:
	section("Save robustness")
	reset_player()
	var sm = root.get_node("SaveManager")
	var R = sm.LoadResult
	clear_test_saves()
	check(sm.load_game() == R.NO_SAVE and not sm.autosave_blocked, "no save on disk is a new game")

	# Atomic write: the previous save is kept as .bak, no temp file left over.
	stats.hunger = 55.0
	check(sm.save_game(), "a save reaches disk")
	stats.hunger = 66.0
	sm.save_game()
	var main = read_test_save()
	var bak = read_test_save(TEST_SAVE + ".bak")
	var stats_key = sm._key_for(stats)
	check(main["life"]["nodes"][stats_key]["hunger"] == 66.0 and bak["life"]["nodes"][stats_key]["hunger"] == 55.0,
			"the previous save is kept as .bak")
	check(not FileAccess.file_exists(TEST_SAVE + ".tmp"), "no temp file is left behind")
	check(main["version"] == sm.SAVE_VERSION, "saves carry the version")

	# Corrupt main save: fall back to the .bak, keep the bad file aside.
	write_test_save("{\"version\": 1, \"nodes\": {")
	stats.hunger = 10.0
	check(sm.load_game() == R.FROM_BACKUP and stats.hunger == 55.0, "a corrupt save falls back to the .bak")
	check(not sm.autosave_blocked and not FileAccess.file_exists(TEST_SAVE), "the corrupt file is moved out of the way")
	sm.save_game()
	check(read_test_save(TEST_SAVE + ".bak")["life"]["nodes"][stats_key]["hunger"] == 55.0,
			"the next autosave doesn't rotate the corrupt file over the good .bak")
	check(clear_test_saves() == 1, "the corrupt file is preserved as .corrupt-<time>")

	# Interrupted save: main gone, .bak still there.
	stats.hunger = 44.0
	sm.save_game()
	DirAccess.rename_absolute(TEST_SAVE, TEST_SAVE + ".bak")
	stats.hunger = 10.0
	check(sm.load_game() == R.FROM_BACKUP and stats.hunger == 44.0, "a missing save with a .bak loads the .bak")
	clear_test_saves()

	# Corrupt with nothing to fall back on: nothing gets overwritten.
	write_test_save("not json at all")
	check(sm.load_game() == R.FAILED and sm.autosave_blocked, "an unreadable save with no .bak blocks autosave")
	check(not sm.save_game() and not FileAccess.file_exists(TEST_SAVE), "and saving is refused")
	check(clear_test_saves() == 1, "the unreadable file is preserved")

	# Wrong top-level structure.
	for bad in ["[1, 2, 3]", "{\"version\": 1, \"nodes\": [1, 2]}", "{\"version\": \"one\", \"nodes\": {}}", "{\"version\": 1}"]:
		write_test_save(bad)
		check(sm.load_game() == R.FAILED, "rejected without throwing: %s" % bad)
		clear_test_saves()

	# A save from a newer build is refused and left exactly as it was.
	var future_text := JSON.stringify({"version": sm.SAVE_VERSION + 1, "nodes": {stats_key: {"hunger": 1.0}}})
	write_test_save(future_text)
	stats.hunger = 77.0
	check(sm.load_game() == R.FUTURE_VERSION and sm.autosave_blocked and stats.hunger == 77.0, "a future-version save is refused")
	check(not sm.save_game() and FileAccess.get_file_as_string(TEST_SAVE) == future_text, "and not overwritten")
	check(clear_test_saves() == 1, "with a backup copy kept")
	sm.autosave_blocked = false

	# A malformed entry is skipped; everything else still loads.
	reset_player()
	stats.thirst = 33.0
	sm.save_game()
	var data = read_test_save()
	data["life"]["nodes"][sm._key_for(player)] = "not a dict"
	write_test_save(JSON.stringify(data))
	stats.thirst = 100.0
	player.global_position = Vector2(150, 100)
	check(sm.load_game() == R.PARTIAL and stats.thirst == 33.0 and player.global_position == Vector2(150, 100),
			"a bad entry is skipped, the rest loads")
	check(not sm.autosave_blocked and FileAccess.file_exists(TEST_SAVE) and clear_test_saves() == 1,
			"a partial load keeps a copy of the original")

	# Missing keys: every saveable gets an empty entry and keeps its state.
	reset_player()
	stats.hunger = 61.0
	inv.add_item(item("bandage"), 2)
	var empties := {}
	for node in get_nodes_in_group("saveable"):
		empties[sm._key_for(node)] = {}
	write_test_save(JSON.stringify({"version": 1, "nodes": empties}))
	check(sm.load_game() == R.OK and stats.hunger == 61.0 and player.global_position == Vector2(160, 112),
			"missing keys keep the current values")
	clear_test_saves()

	# Wrong types: each bad value falls back, the good ones beside it still apply.
	reset_player()
	var fridge = home.get_node("World/PlayerHouse/Fridge")
	var bandage_path = item("bandage").resource_path
	var nodes := {
		sm._key_for(player): {"position": "here"},
		stats_key: {"hunger": "lots", "health": [1], "thirst": 33.0},
		sm._key_for(hope): {"hope": "x", "effects": "y", "feel_counts": [1],
				"days": [5, {"day": "a"}, {"day": 2.0, "meals": "many", "variety": "z"}],
				"visited": [1, "home"], "reminders": 4, "day_swing": 1.5},
		sm._key_for(inv): {"slots": [5, {"path": 7}, {"path": "user://evil.tres", "count": 1},
				{"path": bandage_path, "count": "two"}, {"path": bandage_path, "count": 3.0},
				{"path": "res://resources/items/no_such_item.tres", "count": 1}]},
		sm._key_for(fridge): {"searched": "yes", "contents": [null, "x", {"path": bandage_path, "count": 1}]},
		sm._key_for(keepsakes): {"placed": [{"path": bandage_path, "x": 1, "y": 2}, {"x": 1}, "q"]},
		sm._key_for(injuries): {"is_bleeding": "no", "sprain_severity": 1},
	}
	write_test_save(JSON.stringify({"version": 1, "nodes": nodes}))
	check(sm.load_game() == R.OK, "a save full of wrong types still loads")
	check(player.global_position == Vector2(160, 112), "a bad position is ignored")
	check(stats.hunger == 100.0 and stats.health == 100.0 and stats.thirst == 33.0, "bad stats fall back, good ones apply")
	check(is_equal_approx(hope.hope, hope.START_HOPE) and hope.effects.is_empty() and is_equal_approx(hope.day_swing, 1.5),
			"bad hope values fall back")
	check(hope.days[0]["day"] == 2 and hope.days[0]["meals"] == 0 and hope.days[0]["variety"].is_empty() and hope.visited == ["home"],
			"bad day entries are cleaned up")
	var filled = inv.slots.filter(func(s): return s != null)
	check(filled.size() == 1 and inv.slots[4]["count"] == 3, "bad inventory slots are dropped, user:// paths refused")
	check(not fridge.searched and fridge.contents.size() == 1, "bad container entries are dropped")
	check(keepsakes.get_placed().is_empty(), "a non-keepsake or broken keepsake entry is dropped")
	check(not injuries.is_bleeding and injuries.sprain_severity == 1, "bad injury values fall back")
	clear_test_saves()
	reset_player()

func test_save_v2() -> void:
	section("Save v2: world / life / bodies")
	reset_player()
	var sm = root.get_node("SaveManager")
	var R = sm.LoadResult
	var tm = root.get_node("TimeManager")
	var saved_time = [tm.day, tm.time_of_day]
	var saved_emitted = stats._last_emitted.duplicate()
	clear_test_saves()
	var fridge = home.get_node("World/PlayerHouse/Fridge")
	var stray_b = home.get_node("World/StrayDogB")
	var bandage_path = item("bandage").resource_path

	# A representative v1 save: everything in one "nodes" map.
	var dead_dog = stray_b.get_save_data()
	dead_dog["dead"] = true
	dead_dog["health"] = 0.0
	var companion = dog.get_save_data()
	companion["companion"] = true
	companion["calm_feedings"] = dog.feedings_needed()
	companion["state"] = float(dog.State.FOLLOW)
	companion["position"] = [170.0, 130.0]
	var v1 := {"version": 1, "nodes": {
		"TimeManager": {"day": 3, "time_of_day": 15.5},
		sm._key_for(player): {"position": [150.0, 100.0]},
		sm._key_for(inv): {"slots": [{"path": bandage_path, "count": 2}]},
		sm._key_for(stats): {"hunger": 41.0, "thirst": 52.0, "fatigue": 63.0, "health": 74.0},
		sm._key_for(hope): {"hope": 35.0},
		sm._key_for(discoveries): {"found": ["radio_voice", "house2_remains"], "notes": []},
		sm._key_for(fridge): {"searched": true, "contents": []},
		sm._key_for(stray_b): dead_dog,
		sm._key_for(dog): companion,
	}}
	write_test_save(JSON.stringify(v1))
	check(sm.load_game() == R.OK, "a v1 save loads through migration")
	check(tm.day == 3 and is_equal_approx(tm.time_of_day, 15.5), "the clock comes back (world.time)")
	check(player.global_position == Vector2(150, 100) and stats.hunger == 41.0 and stats.health == 74.0, "the survivor's body and place come back")
	check(inv.slots[0] != null and inv.slots[0]["count"] == 2 and is_equal_approx(hope.hope, 35.0), "the bag and hope come back")
	check(discoveries.has_found("radio_voice") and discoveries.has_found("house2_remains"), "discoveries (radio voice too) come back")
	check(fridge.searched and fridge.contents.is_empty(), "a looted fridge stays looted")
	check(stray_b.dead, "a dead dog stays dead")
	check(dog.companion and dog.calm_feedings == dog.feedings_needed(), "the companion still trusts you (a load, not a death)")
	var meta = sm.get_life_meta()
	check(meta["name"] == "Sam" and meta["id"] == 1 and meta["collapses"] == 0 and meta["zone_id"] == "zone_a" and meta["home_place_id"] == "home",
			"the v1 survivor becomes Sam, life 1, no collapses yet")
	check(is_equal_approx(meta["started_at_hours"], 31.0), "started on Day 1 at 07:00")
	check(sm.get_bodies().is_empty(), "and nobody has died")
	# The next save is v2 with the fields in their partitions.
	check(sm.save_game(), "saves after migration")
	var data = read_test_save()
	check(data["version"] == 2 and not data.has("nodes"), "the file is now v2, no top-level nodes")
	check(data["world"]["time"]["day"] == 3 and not data["world"]["nodes"].has("TimeManager"), "time is world.time, not a node")
	check(data["world"]["nodes"].has(sm._key_for(fridge)) and data["world"]["nodes"].has(sm._key_for(dog)), "containers and dogs are world")
	for component in [player, inv, stats, hope, discoveries, injuries, illness]:
		if not data["life"]["nodes"].has(sm._key_for(component)) or data["world"]["nodes"].has(sm._key_for(component)):
			check(false, "%s is life" % sm._key_for(component))
	check(data["life"]["nodes"].has(sm._key_for(stats)), "the survivor's components are life")
	check(data["life"]["name"] == "Sam" and data["world"]["bodies"] == [], "life metadata and bodies are written")

	# v2 round trip: world and life come back; metadata and bodies are kept.
	data["life"]["collapses"] = 1
	data["life"]["name"] = "Ines"
	data["life"]["id"] = 2
	data["world"]["bodies"] = [{"id": 1, "name": "Sam", "position": [200.0, 584.0]}]
	write_test_save(JSON.stringify(data))
	reset_player()
	fridge.searched = false
	check(sm.load_game() == R.OK, "a v2 save loads")
	check(fridge.searched and stats.hunger == 41.0 and player.global_position == Vector2(150, 100), "world and life both come back")
	meta = sm.get_life_meta()
	check(meta["name"] == "Ines" and meta["id"] == 2 and meta["collapses"] == 1, "life metadata round-trips")
	check(sm.get_bodies().size() == 1 and sm.get_bodies()[0]["name"] == "Sam", "bodies round-trip")
	sm.save_game()
	check(read_test_save()["world"]["bodies"].size() == 1 and read_test_save()["life"]["collapses"] == 1, "and are written back")

	# Bad v2 data.
	for bad in ["{\"version\": 2}", "{\"version\": 2, \"world\": [], \"life\": {\"nodes\": {}}}",
			"{\"version\": 2, \"world\": {\"nodes\": {}}, \"life\": {}}",
			"{\"version\": 2, \"world\": {\"nodes\": 5}, \"life\": {\"nodes\": {}}}"]:
		clear_test_saves()
		write_test_save(bad)
		check(sm.load_game() == R.FAILED and sm.autosave_blocked, "unusable v2 shape is refused: %s" % bad)
	clear_test_saves()
	sm.autosave_blocked = false
	var odd := {"version": 2, "world": {"time": "noon", "nodes": {sm._key_for(fridge): "x"}, "bodies": [5, {"id": 3, "position": [100.0, 600.0]}]},
			"life": {"id": "two", "name": 7, "tint": "blue", "collapses": -4, "started_at_hours": "x",
				"nodes": {sm._key_for(stats): {"hunger": 12.0}}}}
	write_test_save(JSON.stringify(odd))
	tm.day = 2
	check(sm.load_game() == R.PARTIAL, "bad values inside a v2 save load partially")
	meta = sm.get_life_meta()
	check(tm.day == 2 and stats.hunger == 12.0, "a bad clock is skipped; good life values still apply")
	check(sm.get_bodies().size() == 1 and sm.get_bodies()[0]["id"] == 3, "a malformed body record is dropped, the good one kept")
	check(meta["id"] == 1 and meta["name"] == "Sam" and meta["collapses"] == 0 and meta["tint"] == [1.0, 1.0, 1.0] and is_equal_approx(meta["started_at_hours"], 31.0),
			"bad life metadata falls back field by field")
	# Main save corrupt, v2 .bak good.
	clear_test_saves()
	reset_player()
	stats.hunger = 58.0
	sm.save_game()
	sm.save_game()
	write_test_save("{\"version\": 2, \"world\": {")
	stats.hunger = 10.0
	check(sm.load_game() == R.FROM_BACKUP and stats.hunger == 58.0, "a corrupt v2 save falls back to its .bak")
	clear_test_saves()
	sm.autosave_blocked = false
	sm._life_meta = Survivors.first_life()
	sm._bodies = []
	home.get_node("LifeState").reset_to_first_life()
	home.get_node("World/Remains").apply_bodies([])
	tm.day = saved_time[0]
	tm.time_of_day = saved_time[1]
	reset_player()
	stray_b.dead = false
	stray_b.health = stray_b.tuning.health
	stats._last_emitted = saved_emitted

func test_life_meta() -> void:
	section("Life metadata")
	reset_player()
	var life = home.get_node("LifeState")
	var tm = root.get_node("TimeManager")
	check(life.is_in_group("life_state") and life.survivor_name == "Sam" and life.id == 1 and life.collapses == 0, "a new world starts with Sam, life 1")
	check(player.sprite.modulate == Color(1, 1, 1), "Sam's coat is as drawn")
	var home_place = life.get_home_place()
	check(home_place != null and home_place.place_id == "home" and home_place.is_home and home_place.is_in_group("home_place"), "Sam's home is the first house")
	# Names: first unused placeholder, never Sam, cycling with a new tint.
	var first = Survivors.next_survivor(["Sam"])
	check(first["name"] == Survivors.LATER_NAMES[0] and first["tint"] == Survivors.LATER_TINTS[0], "the next survivor takes the first later name")
	check(Survivors.next_survivor(["Sam", Survivors.LATER_NAMES[0]])["name"] == Survivors.LATER_NAMES[1], "used names are skipped")
	var all_used: Array = ["Sam"] + Survivors.LATER_NAMES
	var again = Survivors.next_survivor(all_used)
	check(again["name"] == Survivors.LATER_NAMES[0] and again["tint"] != Survivors.LATER_TINTS[0], "after the list, names repeat with a different tint")
	var never_sam := true
	for n in 20:
		var used: Array = ["Sam"]
		for k in n:
			used.append(Survivors.LATER_NAMES[k % Survivors.LATER_NAMES.size()])
		if Survivors.next_survivor(used)["name"] == "Sam":
			never_sam = false
	check(never_sam, "no later survivor is ever called Sam")
	for t in Survivors.LATER_TINTS:
		if minf(t.r, minf(t.g, t.b)) < 0.8399 or maxf(t.r, maxf(t.g, t.b)) > 1.1201:
			check(false, "tint %s within the guide's 0.84-1.12" % str(t))
	# Applying another life: tint and home move with it.
	life.apply_life_meta({"id": 2, "name": "Ines", "tint": [1.05, 0.92, 0.88], "zone_id": "zone_a", "home_place_id": "house_1",
			"started_at_hours": tm.get_total_hours() - 5.0, "collapses": 1})
	check(player.sprite.modulate.is_equal_approx(Color(1.05, 0.92, 0.88)), "the new survivor's coat is tinted")
	check(not home_place.is_home and not home_place.is_in_group("home_place"), "the first house is no longer home")
	var h1 = life.get_home_place()
	check(h1 != null and h1.place_id == "house_1" and h1.is_home and h1.is_in_group("home_place"), "the new survivor's house is")
	check(absf(life.get_survived_hours() - 5.0) < 0.01, "survived hours count from the life's start")
	var sm = root.get_node("SaveManager")
	check(sm.get_life_meta()["name"] == "Ines" and sm.get_life_meta()["collapses"] == 1, "SaveManager saves the LifeState's metadata")
	life.reset_to_first_life()
	check(home_place.is_home and not h1.is_home and player.sprite.modulate == Color(1, 1, 1), "back to Sam")

func test_life_journal() -> void:
	section("Life journal")
	reset_player()
	var journal = player.get_node("Journal")
	var sm = root.get_node("SaveManager")
	var voice: String = load("res://scripts/objects/radio.gd").VOICE_MESSAGE
	journal.clear_all()
	root.get_node("Notifier").send("You find a tin of beans.")
	root.get_node("Notifier").send("   ")
	check(journal.entries.size() == 1 and journal.entries[0]["text"] == "You find a tin of beans."
			and is_equal_approx(journal.entries[0]["hours"], root.get_node("TimeManager").get_total_hours()), "Notifier lines are recorded with the hour; blanks are not")
	for i in 100:
		journal.record("Line %d" % i)
	check(journal.entries.size() == journal.MAX_ENTRIES and journal.entries[-1]["text"] == "Line 99" and journal.entries[0]["text"] == "Line 20",
			"capped at 80, oldest dropped")
	var snap = journal.snapshot(false)
	check(snap.size() == 8 and snap[-1]["text"] == "Line 99" and snap[0]["text"] == "Line 92", "a snapshot is the last 8 lines")
	snap = journal.snapshot(true)
	check(snap.size() == 8 and snap[0]["text"] == journal.VOICE_FALLBACK and snap[-1]["text"] == "Line 99", "heard the voice long ago: the canned line stands in")
	journal.clear_all()
	journal.record(voice)
	for i in 10:
		journal.record("After %d" % i)
	snap = journal.snapshot(true)
	check(snap[0]["text"] == voice and snap.size() == 8 and snap[-1]["text"] == "After 9", "the real voice line is kept when it is still in the log")
	journal.record("Just now")
	snap = journal.snapshot(true)
	check(snap.filter(func(e): return e["text"] == voice).size() == 1, "and only once")
	check(sm.partition_of(journal) == "life", "the journal is life")
	clear_test_saves()
	sm.save_game()
	var saved_entries = journal.entries.duplicate(true)
	journal.clear_all()
	check(sm.load_game() == sm.LoadResult.OK and journal.entries == saved_entries, "it round-trips with the save")
	journal.apply_save_data({"entries": [5, {"text": 3, "hours": 1}, {"text": "ok", "hours": "x"}, {"text": "fine", "hours": 40}]})
	check(journal.entries.size() == 1 and journal.entries[0]["text"] == "fine", "bad entries are dropped")
	journal.clear_all()
	clear_test_saves()

## Mood and hope flavour lines don't repeat until the cooldown has passed;
## injuries, death and discoveries are never held back. A suppressed
## thought is not stored in the life journal.
func test_status_repeat() -> void:
	print("-- repeated status sentences --")
	var notifier: Node = root.get_node("Notifier")
	notifier.reset()
	notifier.test_clock_offset_msec = 0
	var heard: Array = []
	var listen := func(text: String) -> void: heard.append(text)
	notifier.message.connect(listen)
	check(notifier.STATUS_REPEAT_WINDOW_SEC >= 3.0 and notifier.STATUS_REPEAT_WINDOW_SEC <= 8.0, "the window is about 5 s (%.1f)" % notifier.STATUS_REPEAT_WINDOW_SEC)
	check(notifier.split_sentences("The dog bites you! You're bleeding.") == PackedStringArray(["The dog bites you!", "You're bleeding."]), "sentences split on . ! ?")
	notifier.send("You're bleeding.")
	notifier.send("The dog bites you! You're bleeding.")
	check(heard[-1] == "The dog bites you!", "a status said just before is dropped from the event line ('%s')" % heard[-1])
	notifier.send("Glass crunches underfoot and slices into you. You're bleeding.")
	check(heard[-1] == "Glass crunches underfoot and slices into you.", "also when the status came inside another event line")
	notifier.send("You're bleeding.")
	check(heard[-1] == "You're bleeding.", "a line that is only the status is never dropped")
	notifier.test_clock_offset_msec += int(notifier.STATUS_REPEAT_WINDOW_SEC * 1000.0) + 100
	notifier.send("The dog bites you! You're bleeding.")
	check(heard[-1] == "The dog bites you! You're bleeding.", "after the window the full line is spoken again")
	notifier.send("You take the family photo. You couldn't leave it here.")
	check(heard[-1] == "You take the family photo. You couldn't leave it here.", "ordinary sentences are never stripped")
	notifier.send("The rotten boards give way and your leg plunges through. Your ankle twists.")
	check(heard[-1].ends_with("Your ankle twists."), "a different status is still said")
	# The life journal records what was actually shown.
	var journal = load("res://scripts/components/life_journal.gd").new()
	root.add_child(journal)
	notifier.send("The dog bites you! You're bleeding.")
	check(heard[-1] == "The dog bites you!", "inside the window again: just the event")
	check(not journal.entries.is_empty() and journal.entries[-1].text == "The dog bites you!", "the life journal stores the line as shown")
	journal.queue_free()
	notifier.message.disconnect(listen)
	notifier.test_clock_offset_msec = 0
	notifier.reset()

func test_flavor_cooldown() -> void:
	section("Flavour-line cooldown")
	var n = root.get_node("Notifier")
	var tm = root.get_node("TimeManager")
	var journal = player.get_node("Journal")
	reset_player()
	var saved_day: int = tm.day
	var saved_tod: float = tm.time_of_day
	journal.clear_all()
	var heard: Array = []
	var listen := func(t): heard.append(t)
	n.message.connect(listen)
	var line: String = hope.GOOD_THOUGHTS[0]
	var other: String = hope.GOOD_THOUGHTS[1]
	check(n.send_flavor(line) and heard == [line] and journal.entries.size() == 1, "a flavour line is spoken and stored")
	check(not n.send_flavor(line) and heard == [line] and journal.entries.size() == 1, "the same line back to back is held back, and not stored")
	check(n.send_flavor(other) and heard == [line, other] and journal.entries.size() == 2, "a different thought still gets through")
	check(not n.send_flavor(line), "and the first stays quiet for the cooldown, even if it isn't the last line")
	# Advance almost the cooldown: still quiet.
	tm._advance(n.FLAVOR_COOLDOWN_HOURS - 0.01)
	check(not n.send_flavor(line), "still quiet just before the cooldown ends")
	tm._advance(0.02)
	check(n.send_flavor(line) and heard[-1] == line and journal.entries.size() == 3, "and spoken again once the cooldown has passed")
	# HopeState picks another line rather than going quiet.
	heard.clear()
	journal.clear_all()
	n.reset()
	check(n.send_flavor(line), "first thought spoken")
	hope._send_thought(hope.GOOD_THOUGHTS)
	check(heard.size() == 2 and heard[1] != line and hope.GOOD_THOUGHTS.has(heard[1]), "HopeState picks a different thought rather than repeating or going quiet")
	# Every line in the pool on cooldown: nothing is said.
	n.reset()
	heard.clear()
	journal.clear_all()
	for thought in hope.GOOD_THOUGHTS:
		n.send_flavor(thought)
	heard.clear()
	hope._send_thought(hope.GOOD_THOUGHTS)
	check(heard.is_empty() and journal.entries.size() == 3, "if every thought is cooling down, none is spoken or stored")
	# Important lines are never suppressed, even when they repeat.
	heard.clear()
	journal.clear_all()
	n.reset()
	var injury := "The dog bites you! You're bleeding."
	var death := "Your legs give way."
	var discovery := "There was a voice on the radio. The same words, over and over."
	n.send(injury)
	n.send(injury)
	n.send(death)
	n.send(death)
	n.send(discovery)
	n.send(discovery)
	# (The second bite drops its repeated "You're bleeding." -- the event itself
	# still gets through; see test_status_repeat.)
	check(heard == [injury, "The dog bites you!", death, death, discovery, discovery], "injuries, death and discoveries always get through, even twice in a row")
	check(journal.entries.size() == 6, "and all of them are stored")
	# A flavour line whose text collides with an important one is still the flavour path.
	# (Coverage: send() does not put the line on the flavour cooldown.)
	n.send_flavor(injury)
	check(heard.size() == 7, "send_flavor is a separate path; an important line didn't start its cooldown")
	n.message.disconnect(listen)
	journal.clear_all()
	n.reset()
	tm.day = saved_day
	tm.time_of_day = saved_tod

func test_sams_note() -> void:
	section("Sam's note")
	var note_node = home.get_node("World/PlayerHouse/FridgeNote")
	check(note_node.note.body.begins_with("Sam —") and note_node.lore_id == "home_fridge_note", "Mom's note to Sam is in Sam's own house")
	check(not note_node.note.body.contains("I'm going to the hospital to find you"), "without the other Sam's reply")
	var h1_note = home.get_node("World/House1/FridgeNote")
	check(not h1_note.note.body.contains("Sam"), "House 1's note is someone else's")
	check(hope.GRIEF.has("home_fridge_note"), "reading it weighs on you")

func test_previous_selves() -> void:
	section("Previous selves")
	reset_player()
	var sm = root.get_node("SaveManager")
	var holder = home.get_node("World/Remains")
	var voice: String = load("res://scripts/objects/radio.gd").VOICE_MESSAGE
	var bandage_path = item("bandage").resource_path
	var in_house1: Vector2 = home.get_node("World/House1/Place").global_position + Vector2(-40, 20)
	var sam := {"id": 1, "name": "Sam", "zone_id": "zone_a", "place_id": "house_1", "position": [in_house1.x, in_house1.y],
		"on_bed": false, "started_at_hours": 31.0, "died_at_hours": 31.0 + 3 * 24 + 7.5, "cause_id": "infection",
		"cause_text": "Fever. The wound was never clean.", "heard_voice": true,
		"journal": [{"hours": 100.0, "text": voice}, {"hours": 110.0, "text": "Your legs give way."}],
		"inventory": [{"path": bandage_path, "count": 2}], "looted": false}
	holder.apply_bodies([sam, 5, {"id": 2}, {"id": 1, "position": [0, 0]}])
	var remains = holder.get_remains()
	check(remains.size() == 1 and remains[0].survivor_name == "Sam", "one body per good record; bad and duplicate ids skipped")
	var sam_body = remains[0]
	check(sam_body.global_position.distance_to(in_house1) < 0.01 and sam_body._sprite.texture == sam_body.FLOOR_TEXTURE
			and sam_body._sprite.modulate.is_equal_approx(Color(0.85, 0.85, 0.90)), "where they fell, on the floor, covered, in Sam's tint x (0.85, 0.85, 0.90)")
	check(sam_body._sprite.texture.get_size() == Vector2(42, 23) and sam_body._sprite.texture.resource_path.ends_with("previous_self_floor_iso.png")
			and sam_body._sprite.get("visual_offset") == Vector2(0, -6), "the covered 42x23 sprite at visual_offset (0, -6)")
	var ines_tint := Color(1.05, 0.92, 0.88)
	check(sam_body.body_modulate(ines_tint).is_equal_approx(Color(1.05 * 0.85, 0.92 * 0.85, 0.88 * 0.90)), "each survivor's body takes their own tint")
	var ines_rec := sam.duplicate(true)
	ines_rec["id"] = 7
	ines_rec["name"] = "Ines"
	ines_rec["tint"] = [1.05, 0.92, 0.88]
	var ines_body = load("res://scripts/life/remains.gd").new()
	root.add_child(ines_body)
	ines_body.setup(holder.clean_record(ines_rec))
	check(ines_body._sprite.modulate.is_equal_approx(sam_body.body_modulate(ines_tint)), "a body built from a saved record uses that record's tint")
	ines_body.free()
	check(sam_body.contents.size() == 1 and sam_body.contents[0]["count"] == 2 and not sam_body.searched, "carrying what they had")
	var note = sam_body.build_note()
	check(note.title == "Sam's coat" and note.body.contains("stitched inside the collar: Sam") and note.body.contains("3 days, 7 hours")
			and note.body.contains("Fever. The wound was never clean."), "the coat says who, how long and why")
	check(note.body.contains(voice) and note.body.contains("Your legs give way."), "with their last journal lines, the voice among them")
	var R = load("res://scripts/life/remains.gd")
	check(R.format_survived(5.0) == "5 hours" and R.format_survived(5.9) == "5 hours" and R.format_survived(1.0) == "1 hour" and R.format_survived(0.4) == "0 hours", "under a day: just the hours, no '0 days'")
	check(R.format_survived(24.0) == "1 day, 0 hours" and R.format_survived(31.0) == "1 day, 7 hours" and R.format_survived(3 * 24 + 7.0) == "3 days, 7 hours", "from a day up: days and hours as before")
	var young := sam.duplicate(true)
	young["id"] = 9
	young["died_at_hours"] = 31.0 + 5.2
	var young_body = R.new()
	root.add_child(young_body)
	young_body.setup(holder.clean_record(young))
	check(young_body.build_note().body.contains("They lasted 5 hours.") and not young_body.build_note().body.contains("0 day"), "the note says 'They lasted 5 hours.'")
	young_body.free()
	check(note.body.contains("Their things are still with them."), "and that their things are still there")
	check(home.get_node("World/House1/Place").reminder_lore_ids.has("previous_self_1"), "the house remembers them")
	# Look: a discovery for this life, grief once.
	hope.clear_all()
	discoveries.found.erase("previous_self_1")
	sam_body.look(player)
	sam_body.look(player)
	check(discoveries.has_found("previous_self_1"), "looking records them for this life")
	check(hope.effects.filter(func(e): return e["id"] == "grief_previous_self_1").size() == 1, "grief lands once, not twice")
	hud.get_node("NotePanel").close()
	# Loot: taking persists on the record, across a save.
	sam_body.searched = true
	check(sam_body.take(0, inv) == 2, "their bag can be emptied")
	check(not sam_body.build_note().body.contains("Their things are still with them."), "then the coat stops saying so")
	clear_test_saves()
	sm.save_game()
	var saved = read_test_save()["world"]["bodies"]
	check(saved.size() == 1 and saved[0]["looted"] and saved[0]["inventory"].is_empty(), "looting is written back onto the body record")
	holder.apply_bodies([])
	check(holder.get_remains().is_empty(), "(cleared)")
	sm.load_game()
	check(holder.get_remains().size() == 1 and holder.get_remains()[0].searched and holder.get_remains()[0].contents.is_empty(), "and comes back looted")
	# Two deaths at one spot: both stay, apart.
	var second := sam.duplicate(true)
	second["id"] = 2
	second["name"] = "Ines"
	second["on_bed"] = true
	var added = holder.add_body(second)
	check(added != null and holder.get_remains().size() == 2, "a second body is added, the first kept")
	check(added.global_position.distance_to(holder.get_remains()[0].global_position) >= holder.OVERLAP_DISTANCE, "offset so they don't overlap")
	check(home.get_node("World/House1/Place").contains(added.global_position), "still in the same house")
	check(added._sprite.texture == added.FLOOR_TEXTURE and added._sprite.visual_offset == added.BED_OFFSET and added._sprite.modulate.is_equal_approx(added.body_modulate(Survivors.color_from_save(second.get("tint"), Survivors.FIRST_TINT))), "a death in bed: the same covered body, coat-tinted, lifted onto the bed")
	check(holder.add_body(second) == null and holder.get_remains().size() == 2, "an id already in the world is never added twice")
	check(holder.max_id() == 2, "ids are tracked")
	# A crowded room gets the shared line.
	var many: Array = []
	for i in 8:
		var r := sam.duplicate(true)
		r["id"] = 10 + i
		many.append(r)
	holder.apply_bodies(many)
	check(holder.get_remains().size() == 8 and holder.get_remains()[0].build_note().body.contains("Several people have died here."), "eight in one place: several people have died here")
	holder.apply_bodies([])
	clear_test_saves()
	hope.clear_all()
	reset_player()

func test_dog_save() -> void:
	section("Dogs: save")
	reset_player()
	var sm = root.get_node("SaveManager")
	clear_test_saves()
	var stray = home.get_node("World/StrayDogA")
	stray.calm_feedings = 2
	stray.state = stray.State.FLEE
	stray.scare_timer = 3.0
	stray.global_position = stray.home_position + Vector2(25, -10)
	var stray_at = stray.global_position
	dog.calm_feedings = dog.feedings_needed()
	dog.companion = true
	dog.state = dog.State.FOLLOW
	dog.global_position = Vector2(170, 130)
	check(sm.save_game(), "saved with a wary stray and a companion")
	var saved = read_test_save()["world"]["nodes"][sm._key_for(stray)]
	check(saved.has_all(["companion", "calm_feedings", "state", "scare_timer", "position"]), "a dog saves trust, state and place")
	reset_player()
	check(stray.calm_feedings == 0 and not dog.companion, "(reset)")
	check(sm.load_game() == sm.LoadResult.OK, "loads")
	check(stray.calm_feedings == 2 and not stray.companion, "a stray's calm feedings survive a save")
	check(stray.state == stray.State.FLEE and is_equal_approx(stray.scare_timer, 3.0), "a fleeing dog is still fleeing")
	check(stray.global_position.distance_to(stray_at) < 0.01, "a dog stays where it was")
	check(dog.companion and dog.state == dog.State.FOLLOW and dog.global_position.distance_to(Vector2(170, 130)) < 0.01,
			"the companion is still with you")
	check(not stray._offering and stray.velocity == Vector2.ZERO, "nothing half-done comes back")
	reset_player()
	var before = stray.global_position
	stray.apply_save_data({"state": 99, "position": "here", "calm_feedings": "two", "companion": "yes", "scare_timer": []})
	check(stray.state == stray._idle_state() and stray.global_position == before and stray.calm_feedings == 0
			and not stray.companion and stray.scare_timer == 0.0, "a dog's bad save values fall back")
	stray.apply_save_data({"state": float(stray.State.FOLLOW)})
	check(stray.state == stray._idle_state(), "following without trust loads as idle")
	stray.apply_save_data({})
	check(stray.state == stray._idle_state() and stray.global_position == before, "an empty dog entry keeps it where it is")
	clear_test_saves()
	reset_player()

func test_rng() -> void:
	section("Randomness seam")
	reset_player()
	rng.seed_with(99)
	var first := [rng.randf(), rng.randi_range(0, 1000), rng.randf_range(-5.0, 5.0)]
	rng.seed_with(99)
	var again := [rng.randf(), rng.randi_range(0, 1000), rng.randf_range(-5.0, 5.0)]
	check(first == again, "the same seed gives the same rolls")
	rng.force("dog_scare", 0.0)
	rng.force("dog_sprain", 0.99)
	var stray = home.get_node("World/StrayDogA")
	player.global_position = stray.global_position + Vector2(30, 0)
	stray.scare_click_cooldown = 0.0
	stray.scare(player)
	check(stray.state == stray.State.FLEE and injuries.sprain_severity == 0, "a forced roll scares the dog off, no sprain")
	stray._set_state(stray._idle_state())
	stray.scare_click_cooldown = 0.0
	rng.force("dog_scare", 0.99)
	stray.scare(player)
	check(stray.state != stray.State.FLEE, "and a forced miss doesn't")
	rng.clear_forced()
	check(rng.roll("dog_scare") != 0.99, "clearing goes back to real rolls")
	rng.seed_with(1234)
	reset_player()

func test_cheap_frames() -> void:
	section("Per-frame costs")
	reset_player()
	var moving := 0
	var still_ok := 0
	var still := 0
	for sprite in home.get_node("VisualLayer").get_children():
		if not (sprite is Sprite2D) or not ("_logical_owner" in sprite) or not is_instance_valid(sprite._logical_owner):
			continue
		if sprite._logical_owner is CharacterBody2D:
			moving += 1 if sprite.is_processing() else 0
		else:
			still += 1
			if not sprite.is_processing() and sprite.global_position.distance_to(IsoProjection_project(sprite._logical_owner.global_position)) < 0.5:
				still_ok += 1
	check(moving == 4, "player and dog sprites follow every frame (%d)" % moving)
	check(still > 0 and still_ok == still, "static sprites are projected once and stop processing (%d/%d)" % [still_ok, still])
	var emitted := [0]
	var counter := func(_n, _v): emitted[0] += 1
	stats.stat_changed.connect(counter)
	stats._process(0.001)
	check(emitted[0] == 0, "a tiny per-frame drain doesn't ping the HUD")
	stats._process(10.0)
	check(emitted[0] == 3, "a visible drain does (%d)" % emitted[0])
	stats.stat_changed.disconnect(counter)
	inv.add_item(item("keepsake_family_photo"), 1)
	player.global_position = Vector2(200, 100)
	inv.use_item(slot_of("Family Photo"), player)
	var placed = keepsakes.place_at(Vector2(220, 90))
	check(hope.keepsakes_at_home() == 1 and hope.keepsakes_at_home() == 1, "the home keepsake count is cached")
	placed.pick_up(player)
	check(hope.keepsakes_at_home() == 0, "and refreshed when one is picked up")
	reset_player()

func test_lighting() -> void:
	section("Lighting")
	var tm = root.get_node("TimeManager")
	var saved_time = tm.time_of_day
	tm.time_of_day = 23.0
	home._update_lighting()
	var ambient: Color = home.get_node("CanvasModulate").color
	check(ambient.is_equal_approx(home.NIGHT_COLOR) and ambient.b > ambient.r, "full night is the moonlit ambient")
	check(RenderingServer.get_default_clear_color().is_equal_approx(home.NIGHT_FOG_COLOR), "and the void is night fog")
	check(home.NIGHT_FOG_COLOR.get_luminance() < (home.NIGHT_COLOR * Color(0.24, 0.24, 0.27)).get_luminance(),
			"night fog stays darker than the lit road")
	tm.time_of_day = 12.0
	home._update_lighting()
	check(home.get_node("CanvasModulate").color.is_equal_approx(home.DAY_COLOR)
			and RenderingServer.get_default_clear_color().is_equal_approx(home.DAY_FOG_COLOR), "noon: warm-grey ambient, day fog")
	check(home.DAY_COLOR.r > home.DAY_COLOR.b and home.DAY_COLOR.r < 1.0, "the noon ambient is a warm grey, not white")
	# Day grade (style guide P0 #3).
	hud._update_grade()
	check(absf(hud.get_base_desaturation() - 0.35) < 0.001, "noon: base desaturation 0.35 (%.2f)" % hud.get_base_desaturation())
	var mat := hud.get_node("HopeOverlay").material as ShaderMaterial
	check(absf(mat.get_shader_parameter("cap") - 0.88) < 0.001 and absf(mat.get_shader_parameter("vignette_base") - 0.18) < 0.001, "noon: capped white, soft base vignette")
	tm.time_of_day = 23.0
	hud._update_grade()
	check(absf(hud.get_base_desaturation() - 0.20) < 0.001 and absf(mat.get_shader_parameter("cap") - 1.0) < 0.001, "night: less grey, no cap")
	check((mat.get_shader_parameter("lift") as Vector3).z > (mat.get_shader_parameter("lift") as Vector3).x, "night lift is blue")
	var grass = home.get_node("World/Yard/Grass")
	check(grass.tile_modulate.is_equal_approx(Color(0.9, 0.86, 0.64)) and grass.get_child(0).modulate.is_equal_approx(grass.tile_modulate), "the lawn is tinted olive")
	tm.time_of_day = saved_time
	home._update_lighting()
	hud._update_grade()

func test_short_walls() -> void:
	section("Short walls")
	for name in ["wall_iso", "wall_blue_iso", "wall_brick_iso", "wall_cream_iso"]:
		var tex: Texture2D = load("res://assets/sprites/iso/%s.png" % name)
		check(tex.get_size() == Vector2(40, 44), "%s is 40x44" % name)
	var fence: Texture2D = load("res://assets/sprites/iso/fence_iso.png")
	check(fence.get_size() == Vector2(30, 32), "the fence is untouched")
	var art = home.find_children("*", "Node2D", true, false).filter(func(n): return n.get_script() == load("res://scripts/world/iso_walls.gd"))
	var wall_sprites := 0
	var misplaced := 0
	for walls in art:
		if walls.wall_texture == null or walls.wall_texture.get_size() != Vector2(40, 44):
			continue
		for sprite in walls._sprites:
			wall_sprites += 1
			if sprite.offset != Vector2(0, 8):
				misplaced += 1
	check(wall_sprites > 0 and misplaced == 0, "every short wall sprite sits at offset (0,8): %d sprites" % wall_sprites)

func test_wall_fade_rules() -> void:
	section("Wall fade rules")
	var walls = load("res://scripts/world/iso_walls.gd")
	var feet := Vector2(100, 200)
	# Outdoors: an ellipse in front of the player.
	check(walls.fade_target(feet + Vector2(0, 40), feet, false) == walls.FADED_ALPHA_OUTDOORS, "outdoors: a wall just in front fades to 0.18")
	check(walls.fade_target(feet + Vector2(90, 5), feet, false) == walls.FADED_ALPHA_OUTDOORS, "outdoors: wide to the side, level with you, still fades")
	check(walls.fade_target(feet + Vector2(90, 60), feet, false) == 1.0, "outdoors: the ellipse corner stays solid")
	check(walls.fade_target(feet + Vector2(0, 150), feet, false) == 1.0, "outdoors: well in front, clear of the ellipse")
	check(walls.fade_target(feet + Vector2(0, -20), feet, false) == 1.0, "outdoors: walls behind you stay solid")
	# Indoors: everything in front of the feet, however far.
	check(walls.fade_target(feet + Vector2(0, 100), feet, true) == walls.FADED_ALPHA_INDOORS, "indoors: a far front wall fades to 0.15")
	check(walls.fade_target(feet + Vector2(-120, 30), feet, true) == walls.FADED_ALPHA_INDOORS, "indoors: and a partition across the room")
	check(walls.fade_target(feet + Vector2(0, -7), feet, true) == walls.FADED_ALPHA_INDOORS, "indoors: level with you counts as in front")
	check(walls.fade_target(feet + Vector2(0, -40), feet, true) == 1.0, "indoors: back walls stay solid")
	check(walls.FADE_SPEED_OUT > walls.FADE_SPEED_IN, "fades out faster than back in")
	# The real thing: standing in the player's house fades its front wall.
	var player = home.get_node("World/Player")
	var saved_pos = player.global_position
	var art = home.get_node("World/PlayerHouse/WallArt")
	player.global_position = home.get_node("World/PlayerHouse").global_position + Vector2(160, 100)
	art._player = player
	check(art.player_is_inside(), "the player's house knows the player is home")
	for i in 40:
		art._process(0.05)
	var low := 0
	for sprite in art._sprites:
		if sprite.modulate.a < 0.2:
			low += 1
	check(low > 0 and art._min_alpha <= 0.16, "indoors the front walls are faded (%d sprites, min %.2f)" % [low, art._min_alpha])
	player.global_position = saved_pos
	for i in 60:
		art._process(0.05)

func test_occlusion_outline_and_focus() -> void:
	section("Occluded outline and focus fade")
	var outline = home.find_child("Outline", true, false)
	check(outline != null and outline.z_index == 1 and outline.texture.get_size() == Vector2(28, 40), "the outline rides above walls on a 1 px padded copy of the art (%s)" % str(outline.texture.get_size() if outline.texture else null))
	check(outline.offset == Vector2(0, -16), "and sits exactly over the figure")
	var player = home.get_node("World/Player")
	var house = home.get_node("World/PlayerHouse")
	var saved_pos = player.global_position
	var art = house.get_node("WallArt")
	art._player = player
	# Stand against the front wall inside: it is drawn over the figure.
	var lowest = art._sprites[0]
	for sprite in art._sprites:
		if sprite.global_position.y > lowest.global_position.y:
			lowest = sprite
	player.global_position = IsoProjection.unproject(lowest.global_position + Vector2(0, -14))
	outline.get_parent().refresh()
	for i in 40:
		art._process(0.05)
		outline._process(0.05)
	check(art.occlusion_of(Rect2(IsoProjection.project(player.global_position) + Vector2(-13, -35), Vector2(26, 38)), IsoProjection.project(player.global_position)) >= 0.0,
			"a wall in front of the figure is found")
	check(outline.visible and outline._strength > 0.9, "the outline is on when a wall covers the player (%.2f)" % outline._strength)
	# Out in the open: nothing in front, outline off.
	player.global_position = Vector2(100, 560)
	outline.get_parent().refresh()
	for i in 40:
		art._process(0.05)
		outline._process(0.05)
	check(not outline.visible, "and off in the open")
	# Focus: the thing you are working at, kept while your hands are busy.
	var fridge = house.get_node("Fridge")
	check(fridge.is_in_group("interactable"), "interactables register for the focus fade")
	player.global_position = house.global_position + Vector2(100, 90)
	player.set_meta("last_interactable", fridge)
	player.action_runner.start("Testing", 5.0, func(): pass, true)
	art._focus_frame = -1
	var focus: Vector2 = art._focus_screen_position()
	check(focus.is_equal_approx(IsoProjection.project(fridge.global_position)), "busy at the fridge: it is the focus")
	player.action_runner.cancel() if player.action_runner.has_method("cancel") else null
	player.global_position = saved_pos
	for i in 40:
		art._process(0.05)
		outline._process(0.05)

func test_night_lights() -> void:
	section("Night lights")
	var tm = root.get_node("TimeManager")
	var saved_time = tm.time_of_day
	var lantern = home.find_child("Lantern", true, false)
	var glow = home.find_child("Glow", true, false)
	check(lantern != null and glow != null, "the player carries a lantern and the stove glows")
	check(lantern.get_parent().get_script() == load("res://scripts/world/iso_sprite_2d.gd"), "the lantern rides the projected sprite, not the logical body")
	check(not lantern.shadow_enabled and not glow.shadow_enabled, "no shadows (software-rendering cost)")
	check(lantern.color.r > lantern.color.b and glow.color.r > glow.color.b, "both are warm")
	check(absf(lantern.texture_scale * lantern.TEXTURE_SIZE * 0.5 - 72.0) < 0.5, "lantern radius 72 canvas px")
	check(lantern.scale.is_equal_approx(Vector2(1.0, 0.6)), "squashed into an iso ellipse")
	tm.time_of_day = 12.0
	lantern._update(0.0)
	check(not lantern.enabled, "off at noon")
	tm.time_of_day = 23.0
	lantern._update(0.0)
	glow._update(0.0)
	check(lantern.enabled and absf(lantern.energy - lantern.energy_at_night) <= lantern.flicker_amount + 0.001, "full night: lantern at its energy, give or take flicker (%.2f)" % lantern.energy)
	check(absf(glow.energy - glow.energy_at_night) <= glow.flicker_amount + 0.001, "and the stove at its own")
	tm.time_of_day = 19.5
	lantern._update(0.0)
	check(lantern.energy < lantern.energy_at_night, "dusk is dimmer than midnight")
	check(lantern.texture == glow.texture, "one gradient texture is shared")
	check(lantern.color.is_equal_approx(Color(0.95, 0.64, 0.29)) and lantern.energy_at_night == 0.85 and lantern.radius == 72.0, "the lantern is amber #F2A24A (0.95, 0.64, 0.29), energy 0.85, radius 72")
	check(lantern.color.b < Color("E8B56A").b and lantern.color.g < Color("E8B56A").g, "more amber than the paler old #E8B56A")
	var NL = load("res://scripts/world/night_light.gd")
	var peak_night := 0.0
	var peak_dusk := 0.0
	var peak_noon := 0.0
	for i in 400:
		var ph := i * 0.05
		peak_night = maxf(peak_night, absf(NL.wobble_at(ph, 1.0, 0.04)))
		peak_dusk = maxf(peak_dusk, absf(NL.wobble_at(ph, 0.1, 0.04)))
		peak_noon = maxf(peak_noon, absf(NL.wobble_at(ph, 0.0, 0.04)))
	check(peak_night > 0.03 and peak_night <= 0.04 + 0.0001, "it flickers by +/-0.04 at full night (%.3f)" % peak_night)
	check(peak_dusk <= 0.04 * 0.3 + 0.0001 and peak_dusk > 0.0, "scaled by clamp(darkness x 3, 0, 1): +/-%.4f at darkness 0.1" % peak_dusk)
	check(peak_noon == 0.0 and NL.wobble_at(1.0, 0.34, 0.04) == NL.wobble_at(1.0, 1.0, 0.04), "none by day, full from darkness 1/3")
	# The connector beacon: a small warm marker across the dark gap to Zone B.
	var beacon_owner = home.get_node_or_null("World/ZoneB/Connector/Beacon")
	check(beacon_owner != null and beacon_owner.position == Vector2(1200, 536), "Connector/Beacon stands 24 px inside the north fence (1200, 536)")
	var beacon = null
	for node in home.get_node("VisualLayer").get_children():
		if node is IsoSprite2D and node._logical_owner == beacon_owner:
			beacon = node.get_node_or_null("Glow")
	check(beacon != null and beacon.get_script() == load("res://scripts/world/night_light.gd"), "the beacon is a NightLight riding a projected sprite")
	if beacon != null:
		var head = beacon.get_parent().get_node_or_null("Head")
		var beacon_sprite = beacon.get_parent()
		check(beacon_sprite.texture != null and beacon_sprite.texture.resource_path.ends_with("lamp_post_iso.png") and beacon_sprite.visual_offset == Vector2(0, -18), "the beacon is art's lamp post, visual_offset (0, -18)")
		check(beacon.position == Vector2(0, 2) and beacon.scale.is_equal_approx(Vector2(1.0, 0.6)), "the pool sits at (0, 2), squashed to (1, 0.6)")
		check(beacon.color.is_equal_approx(Color("F2A24A")) and beacon.energy_at_night == 0.8 and beacon.radius == 64.0 and beacon.flicker_amount == 0.04, "pool: #F2A24A, energy 0.80 x darkness, radius 64, flicker 0.04")
		check(head != null and head.get_script() == load("res://scripts/world/night_light.gd") and head.position == Vector2(0, -32), "a head light at (0, -32)")
		check(head != null and head.color.is_equal_approx(Color("F2A24A")) and head.energy_at_night == 0.6 and head.radius == 14.0 and head.flicker_amount == 0.03, "head: energy 0.60, radius 14, flicker 0.03")
		check(not beacon.shadow_enabled and beacon.texture == lantern.texture, "no shadows, the shared gradient")
		var edge_fog = home.get_node("EdgeFog") if home.has_node("EdgeFog") else home.find_child("EdgeFog", true, false)
		check(edge_fog != null and beacon_sprite.z_index > edge_fog.z_index, "the lamp draws above the map-edge mist, which would otherwise hide it (z %d over %d)" % [beacon_sprite.z_index, edge_fog.z_index if edge_fog != null else 0])
		tm.time_of_day = 12.0
		beacon._update(0.0)
		head._update(0.0)
		check(not beacon.enabled and not head.enabled, "the lamp is off by day")
		tm.time_of_day = 23.0
		beacon._update(0.0)
		head._update(0.0)
		check(beacon.enabled and absf(beacon.energy - 0.8) <= 0.041 and head.enabled and absf(head.energy - 0.6) <= 0.031, "and at night the pool is 0.80 +/- 0.04, the head 0.60 +/- 0.03 (%.2f, %.2f)" % [beacon.energy, head.energy])
		tm.time_of_day = 19.5
		beacon._update(0.0)
		head._update(0.0)
		check(beacon.energy < 0.8 and head.energy < 0.6, "dimmer at dusk (%.2f, %.2f)" % [beacon.energy, head.energy])
		var peak_head := 0.0
		for i in 400:
			peak_head = maxf(peak_head, absf(NL.wobble_at(i * 0.05, 1.0, head.flicker_amount)))
		check(peak_head > 0.02 and peak_head <= 0.03 + 0.0001 and NL.wobble_at(1.0, 0.1, 0.03) <= 0.03 * 0.3 + 0.0001, "the head flickers +/-0.03 x clamp(darkness x 3, 0, 1)")
	tm.time_of_day = saved_time
	lantern._update(0.0)
	glow._update(0.0)

func test_legibility() -> void:
	section("Legibility")
	var theme: Theme = load("res://resources/ui/game_theme.tres")
	check(theme.default_font != null and theme.default_font.resource_path.ends_with("Jersey10-Regular.ttf"), "the theme uses Jersey 10")
	check(theme.default_font_size >= 14, "nothing smaller than 14 px by default")
	check(theme.get_constant("outline_size", "Label") == 0 and theme.get_constant("shadow_offset_y", "Label") == 1, "a 1 px shadow, not an outline")
	var small := []
	for node in hud.find_children("*", "Control", true, false):
		# 12 px is allowed for stack counts (with an outline); nothing smaller.
		if node.has_theme_font_size_override("font_size") and node.get_theme_font_size("font_size") < 12:
			small.append(node.name)
	check(small.is_empty(), "no HUD text under 12 px (stack counts) %s" % str(small))
	var font: FontFile = theme.default_font
	check(font.antialiasing == TextServer.FONT_ANTIALIASING_NONE and font.hinting == TextServer.HINTING_NONE
			and font.subpixel_positioning == TextServer.SUBPIXEL_POSITIONING_DISABLED, "the font renders crisp (no antialiasing or subpixel)")
	check(FileAccess.file_exists("res://assets/fonts/OFL.txt"), "the font licence ships with it")
	var journal = hud.get_node("JournalMargin/JournalPanel")
	# No hope thought may land in the feed while the test waits on layout.
	player.hope_state.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	await process_frame
	for child in hud.journal_box.get_children():
		hud.journal_box.remove_child(child)
		child.queue_free()
	for i in 6:
		root.get_node("Notifier").send("Line %d" % i)
	check(hud.MAX_JOURNAL_LINES == 3 and journal.visible and hud.journal_box.get_child_count() == 3, "the journal sits on a backdrop, three lines")
	check(hud.JOURNAL_MIN_ALPHA == 0.65 and hud.JOURNAL_LINE_WIDTH == 286.0, "its oldest line stays readable (0.65), wrap 286 px")
	await process_frame
	var jm: Control = hud.get_node("JournalMargin")
	var vp_h: float = hud.get_viewport().get_visible_rect().size.y
	check(jm.clip_contents and jm.size == Vector2(300, 56) and jm.position.x == 4.0 and is_equal_approx(jm.position.y + jm.size.y + 60.0, vp_h), "the panel area is 300x56 at x 4, 60 px above the bottom (y %.0f-%.0f of %.0f)" % [jm.position.y, jm.position.y + jm.size.y, vp_h])
	check(journal.size.x == 300.0 and journal.size.y <= 56.0 and journal.size.y >= 40.0, "three lines fill it: %s" % str(journal.size))
	var feed_lines = hud.journal_box.get_children()
	check(feed_lines[0].text == "Line 3" and feed_lines[-1].text == "Line 5", "the newest three, oldest first")
	# Wrapped messages count by what's rendered: never more than three lines.
	var long_lines := ["Glass crunches underfoot and slices into you. You're bleeding.",
		"The dog bites you!", "You take the family photo. You couldn't leave it here.",
		"The rotten boards give way and your leg plunges through. Your ankle twists.",
		"Short one.", "Another fairly long line that will have to wrap onto a second row."]
	for line in long_lines:
		root.get_node("Notifier").send(line)
		await process_frame
		check(journal.size.y <= 56.0 and jm.size == Vector2(300, 56), "the panel never grows past 56 px (%.0f)" % journal.size.y)
		check(hud.journal_rendered_lines() <= hud.MAX_JOURNAL_LINES, "at most three rendered lines after '%s' (%d)" % [line.left(20), hud.journal_rendered_lines()])
	check(hud.journal_box.get_child(hud.journal_box.get_child_count() - 1).text == long_lines[-1], "the newest message always stays")
	var wrapped := Label.new()
	wrapped.theme_type_variation = "JournalFeed"
	wrapped.text = long_lines[0]
	hud.journal_box.add_child(wrapped)
	check(hud.journal_rows_of(wrapped) == 2, "a long message counts as two rendered lines")
	hud.journal_box.remove_child(wrapped)
	wrapped.free()
	for i in 6:
		root.get_node("Notifier").send("Line %d" % i)
	feed_lines = hud.journal_box.get_children()
	check(feed_lines[0].modulate.a < feed_lines[1].modulate.a and is_equal_approx(feed_lines[-1].modulate.a, 1.0) and feed_lines[0].modulate.a >= hud.JOURNAL_MIN_ALPHA, "older lines fade (%.2f, %.2f, 1.00); the newest is full" % [feed_lines[0].modulate.a, feed_lines[1].modulate.a])
	var theme_size: int = theme.get_font_size("font_size", "JournalFeed")
	check(theme_size == 14 and feed_lines[0].theme_type_variation == "JournalFeed" and feed_lines[0].get_theme_font_size("font_size") == theme_size, "14 px from the JournalFeed theme constant, not hardcoded")
	check(not feed_lines[0].has_theme_font_size_override("font_size"), "so an art pass can change it in the theme")
	check(feed_lines[0].get_theme_constant("line_spacing") == 0 and feed_lines[0].get_theme_font("font").get_height(14) == 16.0, "a 16 px line pitch, so three rows are 48 px")
	player.hope_state.process_mode = Node.PROCESS_MODE_INHERIT
	var note = load("res://resources/lore/house_2_journal.tres") if ResourceLoader.exists("res://resources/lore/house_2_journal.tres") else home.get_node("World/House2/Journal").note
	var panel = hud.get_node("NotePanel")
	panel.open(note)
	check(panel._body.get_theme_font_size("font_size") == 16 and panel._title.get_theme_font_size("font_size") == 24, "notes read at 16 px with a 24 px title")
	check(panel._scrim.visible, "with a scrim behind")
	panel.close()
	check(not panel._scrim.visible, "gone when it closes")

func IsoProjection_project(v: Vector2) -> Vector2:
	return load("res://scripts/world/iso_projection.gd").project(v)

func test_action_runner() -> void:
	section("Timed actions")
	reset_player()
	var done := [false]
	actions.start("Searching the test box", 2.0, func(): done[0] = true)
	check(player.is_busy(), "a timed action roots you")
	check(not actions.start("Second action", 1.0, func(): pass), "only one action at a time")
	actions._process(1.0)
	check(absf(actions.get_progress() - 0.5) < 0.05 and not done[0], "action reports halfway")
	actions._process(1.1)
	check(done[0] and not player.is_busy(), "action completes and frees you")

	done[0] = false
	actions.start("Searching the test box", 2.0, func(): done[0] = true)
	stats.damage_health(1.0)
	actions._process(3.0)
	check(not actions.is_active and not done[0], "getting hit cancels the action, nothing happens")

	actions.start("Searching the test box", 2.0, func(): done[0] = true)
	actions.stop()
	check(not actions.is_active and not done[0], "stopping cancels the action")

func test_loot_tables() -> void:
	section("Loot tables")
	var mat = load("res://resources/loot/house_2_doormat.tres").roll()
	check(mat.size() == 1 and mat[0]["item"].key_id == "house_2", "the doormat always hides the key")
	check(load("res://resources/loot/empty_hiding_spot.tres").roll().is_empty(), "an empty hiding spot is empty")
	var kitchen = load("res://resources/loot/kitchen.tres")
	var empties := 0
	var foods := {}
	for i in 300:
		var result = kitchen.roll()
		if result.is_empty():
			empties += 1
		for entry in result:
			foods[entry["item"].display_name] = true
	check(empties > 15 and empties < 90, "kitchen cupboards are sometimes bare (%d/300)" % empties)
	check(foods.size() == 6, "kitchen tables turn up all six foods (%d)" % foods.size())

func test_containers() -> void:
	section("Containers")
	reset_player()
	var cupboard = home.get_node("World/House1/KitchenCupboard")
	player.global_position = cupboard.global_position + Vector2(0, 20)
	cupboard.searched = false
	cupboard.contents = []
	cupboard.interact(player)
	check(actions.is_active and not cupboard.searched, "searching takes time")
	stats.damage_health(1.0)
	check(not actions.is_active and not cupboard.searched, "an interrupted search finds nothing yet")

	var five_cans = load("res://scripts/loot/loot_table.gd").new()
	var cans = load("res://scripts/loot/loot_entry.gd").new()
	cans.item = item("canned_food")
	cans.min_count = 5
	cans.max_count = 5
	five_cans.guaranteed.append(cans)
	cupboard.loot_table = five_cans
	cupboard.interact(player)
	actions._process(cupboard.search_seconds + 0.1)
	check(cupboard.searched and cupboard.contents.size() == 1, "a finished search rolls the contents")
	var window = hud.get_node("LootWindow")
	check(window.visible, "the loot window opens")
	var rolled = cupboard.contents.duplicate(true)
	cupboard.interact(player)
	check(not actions.is_active and cupboard.contents == rolled, "searching again is instant and changes nothing")

	window.take(0)
	check(count_of("Canned Food") == 5 and cupboard.contents.is_empty(), "taking moves the stack to you")
	hud._on_slot_pressed(slot_of("Canned Food"))
	check(count_of("Canned Food") == 0 and cupboard.contents.size() == 1, "clicking your item while the window is open stores it")
	window.take_all()
	check(count_of("Canned Food") == 5, "take all")

	for i in inv.slots.size():
		inv.slots[i] = {"item": item("bandage"), "count": 4}
	cupboard.contents = [{"item": item("crackers"), "count": 2}]
	window.take(0)
	check(cupboard.contents.size() == 1 and cupboard.contents[0]["count"] == 2, "a full bag leaves the item in the container")
	cupboard.capacity = 1
	cupboard.contents = [{"item": item("crackers"), "count": 2}]
	hud._on_slot_pressed(0)
	check(inv.slots[0] != null and inv.slots[0]["count"] == 4 and cupboard.contents.size() == 1, "a full container leaves the item in your bag")
	cupboard.capacity = 8

	player.global_position = Vector2(160, 112)
	window._process(0.0)
	check(not window.visible, "walking away closes the loot window")
	cupboard.loot_table = load("res://resources/loot/kitchen.tres")

func test_weight() -> void:
	section("Weight")
	reset_player()
	inv.add_item(item("canned_food"), 20)
	check(is_equal_approx(inv.get_total_weight(), 8.0), "20 cans weigh 8 kg")
	check(is_equal_approx(inv.get_speed_multiplier(), 1.0), "at the limit you're still at full speed")
	inv.add_item(item("canned_beans"), 5)
	check(inv.get_speed_multiplier() < 1.0 and inv.get_speed_multiplier() > 0.35, "over the limit slows you")
	for i in inv.slots.size():
		inv.slots[i] = {"item": item("bottled_water"), "count": 4}
	check(is_equal_approx(inv.get_speed_multiplier(), 0.35), "the slowdown bottoms out")
	check(inv.add_count(item("crackers"), 3) == 3, "no free slot: nothing added")

func test_doors() -> void:
	section("Doors")
	reset_player()
	var gate = home.get_node("World/Yard/Gate")
	player.global_position = gate.global_position + Vector2(0, -40)
	check(gate.state == gate.State.CLOSED and gate.get_actions(player).is_empty(), "the gate starts closed, one click")
	gate.interact(player)
	await physics_frame
	check(gate.state == gate.State.OPEN and gate._blocker_shape.disabled, "opening the gate lets you through")
	player.global_position = gate.global_position
	gate.interact(player)
	check(gate.state == gate.State.OPEN, "can't close a gate you're standing in")
	player.global_position = gate.global_position + Vector2(0, -40)
	gate.interact(player)
	await physics_frame
	check(gate.state == gate.State.CLOSED and not gate._blocker_shape.disabled, "closing the gate blocks it again")

	var door2 = home.get_node("World/House2/FrontDoor")
	player.global_position = door2.global_position + Vector2(0, -30)
	check(door2.state == door2.State.LOCKED, "the blue house is locked")
	check(door2.get_actions(player).size() == 2, "locked, no key: try it or force it")
	inv.add_item(load("res://resources/items/house_2_key.tres"))
	var options = door2.get_actions(player)
	check(options.size() == 3 and options[1]["label"] == "Use the key", "with the key: a third option")
	options[1]["callable"].call()
	check(actions.is_active and door2.state == door2.State.LOCKED, "unlocking takes a moment")
	actions._process(door2.unlock_seconds + 0.1)
	check(door2.state == door2.State.OPEN, "the key opens the door")

	var door3 = home.get_node("World/House3/FrontDoor")
	check(door3.has_key(player) == false, "no key opens the cream house")
	var injured := 0
	for i in 400:
		injuries.clear_all()
		stats.health = 100.0
		door3._on_forced(player)
		if injuries.is_bleeding or injuries.sprain_severity > 0:
			injured += 1
	check(door3.state == door3.State.FORCED, "forcing breaks the door open")
	check(injured > 60 and injured < 140, "forcing injures you about a quarter of the time (%d/400)" % injured)
	reset_player()
	player.global_position = door3.global_position + Vector2(0, -30)
	door3._set_state(door3.State.LOCKED)
	var force = door3.get_actions(player).back()
	force["callable"].call()
	actions._process(door3.force_seconds * 0.5)
	stats.damage_health(1.0)
	check(door3.state == door3.State.LOCKED, "interrupted forcing leaves the door locked")
	door3._set_state(door3.State.FORCED)
	door3.interact(player)
	check(door3.state == door3.State.FORCED, "a forced door won't close")

func test_freshness() -> void:
	section("Freshness")
	reset_player()
	var tm = root.get_node("TimeManager")
	var freshness = load("res://scripts/items/freshness.gd")
	var milk = item("milk")
	var entry := {"item": milk, "count": 1}
	freshness.set_age(entry, 10.0)
	check(freshness.stage(entry) == freshness.Stage.FRESH, "milk is fresh at 10 h")
	freshness.set_age(entry, 30.0)
	check(freshness.stage(entry) == freshness.Stage.STALE, "milk is stale at 30 h")
	freshness.set_age(entry, 80.0)
	check(freshness.stage(entry) == freshness.Stage.ROTTEN, "milk is rotten at 80 h")
	var can := {"item": item("canned_food"), "count": 1}
	freshness.set_age(can, 5000.0)
	check(freshness.stage(can) == freshness.Stage.FRESH and not can.has("age"), "canned food never goes off")

	var fridge = home.get_node("World/PlayerHouse/Fridge")
	fridge.searched = true
	fridge.contents = []
	fridge.store(milk, 1, 0.0)
	inv.add_item(milk, 1, 0.0)
	tm._advance(40.0)
	check(fridge.get_stage(fridge.contents[0]) == freshness.Stage.FRESH, "a powered fridge keeps milk fresh for 40 h")
	check(inv.get_stage(slot_of("Milk")) == freshness.Stage.STALE, "milk in your bag is stale after 40 h")
	for i in inv.slots.size():
		inv.slots[i] = null
	fridge.take(0, inv)
	check(absf(inv.get_age(slot_of("Milk")) - 10.0) < 0.1, "taking it out keeps the age it reached in the fridge")
	tm._advance(10.0)
	check(absf(inv.get_age(slot_of("Milk")) - 20.0) < 0.1, "out of the fridge it ages at full speed")

	for i in inv.slots.size():
		inv.slots[i] = null
	inv.add_item(milk, 1, 0.0)
	inv.add_item(milk, 1, 30.0)
	check(inv.slots[0]["count"] == 1 and inv.slots[1] != null, "fresh and stale milk don't stack")
	inv.add_item(milk, 1, 12.0)
	check(inv.slots[0]["count"] == 2 and absf(inv.get_age(0) - 12.0) < 0.1, "a mixed stack takes the older age")

	var cupboard = home.get_node("World/House1/Fridge")
	cupboard.searched = false
	cupboard.contents = []
	var aged := true
	var found_fresh_food := false
	for i in 20:
		cupboard.searched = false
		cupboard._on_search_done(player)
		for e in cupboard.contents:
			if freshness.is_perishable(e["item"]):
				found_fresh_food = true
				var age = freshness.current_age(e)
				aged = aged and age >= 48.0 and age <= 120.0
	hud.get_node("LootWindow").close()
	check(found_fresh_food and aged, "food in a dead fridge has been sitting 2-5 days")
	cupboard.searched = false
	cupboard.contents = []

func test_eating() -> void:
	section("Eating food that's gone off")
	reset_player()
	var consumable = load("res://scripts/items/consumable_item.gd")
	rng.force("food_poisoning", 0.99)
	var bread = item("bread")
	stats.hunger = 20.0
	inv.add_item(bread, 1, 0.0)
	inv.use_item(slot_of("Bread"), player)
	check(is_equal_approx(stats.hunger, 45.0), "fresh bread gives full value (%.1f)" % stats.hunger)
	stats.hunger = 20.0
	inv.add_item(bread, 1, 100.0)
	inv.use_item(slot_of("Bread"), player)
	check(is_equal_approx(stats.hunger, 37.5), "stale bread gives less (%.1f)" % stats.hunger)
	stats.hunger = 20.0
	inv.add_item(bread, 1, 200.0)
	inv.use_item(slot_of("Bread"), player)
	check(count_of("Bread") == 1 and is_equal_approx(stats.hunger, 20.0), "rotten food warns before you eat it")
	inv.use_item(slot_of("Bread"), player)
	check(count_of("Bread") == 0 and is_equal_approx(stats.hunger, 30.0), "clicking again eats it, for little (%.1f)" % stats.hunger)
	check(illness.pending_severity == 0, "a lucky roll: no food poisoning")

	rng.force("food_poisoning", 0.0)
	inv.add_item(bread, 1, 100.0)
	inv.use_item(slot_of("Bread"), player)
	check(illness.pending_severity == illness.Severity.MILD and not illness.is_ill(), "stale food can poison you, but not right away")
	inv.add_item(bread, 1, 0.0)
	illness.clear_all()
	inv.use_item(slot_of("Bread"), player)
	check(illness.pending_severity == 0, "fresh food never poisons you")
	rng.clear_forced("food_poisoning")

func test_illness() -> void:
	section("Food poisoning")
	reset_player()
	illness.contract(illness.Severity.MODERATE)
	check(not illness.is_ill() and illness.incubation_hours >= 2.0 and illness.incubation_hours <= 6.0, "incubates 2-6 hours")
	for i in 6:
		illness.hourly_tick(false)
	check(illness.is_ill() and illness.severity == illness.Severity.MODERATE, "then it hits")
	check(is_equal_approx(player.illness_state.get_speed_multiplier(), 0.85), "being ill slows you")
	rng.force("illness", 0.99)
	var recovery = illness.recovery_hours
	stats.hunger = 100.0
	stats.thirst = 100.0
	illness.hourly_tick(false)
	check(is_equal_approx(stats.hunger, 96.0) and is_equal_approx(stats.thirst, 94.0), "nausea drains food and water")
	check(is_equal_approx(illness.recovery_hours, recovery - 1.0), "recovers an hour at a time with fluids")
	illness.hourly_tick(true)
	check(is_equal_approx(illness.recovery_hours, recovery - 3.0), "recovers twice as fast asleep")
	stats.thirst = 30.0
	recovery = illness.recovery_hours
	illness.hourly_tick(false)
	check(is_equal_approx(illness.recovery_hours, recovery), "no recovery without enough water")
	stats.thirst = 10.0
	rng.force("illness", 0.0)
	stats.hunger = 100.0
	illness.hourly_tick(false)
	check(illness.severity == illness.Severity.SEVERE, "dehydrated, it gets worse")
	check(stats.hunger < 90.0, "and you vomit")
	stats.hunger = 50.0
	stats.thirst = 100.0
	check(illness.vomits_on_eating(), "eating while sick can come straight back up")
	stats.health = 50.0
	stats.hunger = 100.0
	stats._apply_body_effects(4.0, false)
	check(is_equal_approx(stats.health, 50.0), "no natural healing while ill")
	rng.force("illness", 0.99)
	illness.recovery_hours = 1.0
	illness.hourly_tick(false)
	check(not illness.is_ill(), "it passes")

	illness.contract(illness.Severity.MILD)
	for i in 6:
		illness.hourly_tick(false)
	stats.health = 0.05
	stats.drain_health(1.0)
	await process_frame
	check(not illness.is_ill(), "a collapse clears it")
	reset_player()

func test_hazards() -> void:
	section("Hazards")
	reset_player()
	var glass = home.get_node("World/House1/BrokenGlass")
	check(glass.step_on(player, 0.0) and injuries.is_bleeding and stats.health < 100.0, "glass can cut you")
	injuries.clear_all()
	check(not glass.step_on(player, 0.0), "one roll per step, not per frame")
	glass._process(1.1)
	check(not glass.step_on(player, 0.99) and not injuries.is_bleeding, "or you pick your way through")
	var boards = home.get_node("World/House3/RottenBoardsHall")
	check(boards.step_on(player, 0.0) and injuries.sprain_severity == 1, "rotten boards can give way")
	check(is_equal_approx(glass.get_chance(), 0.35) and is_equal_approx(boards.get_chance(), 0.3), "default odds per kind")
	reset_player()

func test_dogs() -> void:
	section("Strays")
	reset_player()
	var tm = root.get_node("TimeManager")
	var stray = home.get_node("World/StrayDogA")
	var saved_time = tm.time_of_day
	tm.time_of_day = 12.0
	stray.global_position = stray.home_position
	stray._set_state(stray._idle_state())
	check(stray.state == stray.State.REST, "by day a stray rests by its den")
	player.global_position = stray.global_position + Vector2(100, 0)
	stray._process_idle(player)
	check(stray.state == stray.State.REST, "it doesn't notice you at 100")
	player.global_position = stray.global_position + Vector2(40, 0)
	stray._process_idle(player)
	check(stray.state == stray.State.CHASE, "but it does close up")
	stray._set_state(stray.State.REST)

	tm.time_of_day = 22.0
	player.global_position = Vector2(5000, 5000)
	stray._process_idle(player)
	check(stray.state == stray.State.ROAM and stray.roam_rect.has_point(stray.wander_target), "at night it roams the street")
	check(is_equal_approx(stray.get_detect_range(), 160.0), "and spots you from much further away")
	player.global_position = stray.global_position + Vector2(130, 0)
	stray._process_idle(player)
	check(stray.state == stray.State.CHASE, "130 away is close enough at night")
	stray._set_state(stray.State.ROAM)

	tm.time_of_day = 12.0
	player.global_position = Vector2(5000, 5000)
	stray._process_idle(player)
	check(stray.state == stray.State.REST and stray.wander_target.distance_to(stray.home_position) < 30.0, "at dawn it heads back to its den")
	tm.time_of_day = 12.0
	check(dog._idle_state() == dog.State.ROAM, "the yard dog is about by day")
	tm.time_of_day = saved_time
	reset_player()

func test_lore() -> void:
	section("Lore")
	reset_player()
	var hits := [0]
	var counter := func(_id): hits[0] += 1
	discoveries.discovered.connect(counter)
	var remains = home.get_node("World/House2/RemainsInBed")
	remains.interact(player)
	remains.interact(player)
	check(discoveries.has_found("house2_remains") and hits[0] == 1, "examining records it, once")
	var journal = home.get_node("World/House2/Journal")
	journal.interact(player)
	var panel = hud.get_node("NotePanel")
	check(panel.visible and panel._title.text == journal.note.title, "a note opens to read")
	check(discoveries.notes.has(journal.note), "and is kept to reread")
	panel.close()
	var screen = hud.get_node("CharacterScreen")
	var buttons := 0
	for child in screen._notes_box.get_children():
		if child is Button:
			buttons += 1
	check(buttons == discoveries.notes.size(), "the body screen lists notes found")
	discoveries.discovered.disconnect(counter)
	var photo = home.get_node("World/House1/PhotoFrame")
	photo.interact(player)
	check(panel._photo.visible, "a photo shows its picture")
	panel.close()

func home_place():
	return home.get_node("World/PlayerHouse/Home")

## Drift with the player held idle, at home, by day, everything else neutral.
func drift_now() -> float:
	return hope.get_drift(false)

func test_hope_core() -> void:
	section("Hope: stages and effects")
	reset_player()
	var expect := [[70.0, 0, 1.0, 0.0], [50.0, 1, 0.95, -0.05], [30.0, 2, 0.9, -0.1], [10.0, 3, 0.85, -0.15]]
	for row in expect:
		hope.set_hope(row[0])
		check(hope.stage() == row[1] and is_equal_approx(hope.get_speed_multiplier(), row[2])
				and is_equal_approx(hope.get_skill_modifier(), row[3]), "hope %d: stage %d, speed and focus" % [row[0], row[1]])
	hope.set_hope(30.0)
	check(is_equal_approx(hope.get_appetite_factor(), 0.85), "despondent: appetite drops")
	check(hope.mood_line() == "It's hard to care about anything.", "mood line follows the stage")

	rng.force("hope", 0.0)
	hope.set_hope(70.0)
	check(not hope.refuses(), "steady: never refuses")
	hope.set_hope(10.0)
	check(hope.refuses(), "hopeless: can refuse a task")
	var done := [false]
	check(not actions.start("Searching", 1.0, func(): done[0] = true, true), "a refusable action can be refused")
	check(actions.start("Eating", 0.0, func(): done[0] = true), "a non-refusable action never is")
	check(done[0], "and it runs")
	rng.force("hope", 0.99)
	check(actions.start("Searching", 0.0, func(): pass, true), "hopeless but the roll passes: you go ahead")
	rng.force("hope", 0.0)
	var bush = home.get_node("World/Yard/BushA")
	var uses_before: int = bush.uses_remaining
	bush.interact(player)
	check(bush.uses_remaining == uses_before, "low hope can stop you foraging")

func test_hope_drift() -> void:
	section("Hope: hourly drift")
	var tm = root.get_node("TimeManager")
	reset_player()
	tm.time_of_day = 12.0
	hope._places = [home_place()]
	hope._active_time = 0.0
	hope._total_time = 1.0
	var idle := drift_now()
	hope._active_time = 1.0
	var active := drift_now()
	check(is_equal_approx(active - idle, 0.9), "doing things beats sitting idle (%.2f vs %.2f)" % [active, idle])
	hope._active_time = 0.0
	check(is_equal_approx(idle, -1.1), "idle at home by day drains (%.2f)" % idle)

	hope._places = []
	var outside_day := drift_now()
	check(is_equal_approx(outside_day - idle, 0.4), "daylight outside lifts")
	tm.time_of_day = 23.0
	var outside_night := drift_now()
	check(is_equal_approx(outside_night - idle, -1.0), "outside at night frightens")
	hope._places = [home_place()]
	check(is_equal_approx(drift_now() - idle, -0.2), "a dark house at night weighs a little")
	tm.time_of_day = 12.0
	hope.last_daylight_hour = tm.get_total_hours() - 30.0
	check(is_equal_approx(drift_now() - idle, -0.5), "shut in for over a day tells")
	hope.last_daylight_hour = tm.get_total_hours()

	stats.hunger = 10.0
	check(is_equal_approx(drift_now() - idle, -0.4), "hunger drags it down")
	stats.hunger = 100.0
	illness.severity = 1
	check(is_equal_approx(drift_now() - idle, -0.75), "illness drags it down")
	illness.clear_all()
	injuries.start_sprain()
	check(is_equal_approx(drift_now() - idle, -0.5), "pain drags it down")
	injuries.clear_all()

	keepsakes.spawn(item("keepsake_family_photo"), Vector2(200, 60))
	keepsakes.spawn(item("keepsake_childs_drawing"), Vector2(210, 60))
	keepsakes.spawn(item("keepsake_childs_drawing"), Vector2(-500, 900))
	check(hope.keepsakes_at_home() == 2, "only keepsakes inside the home count")
	check(is_equal_approx(drift_now() - idle, 0.2), "keepsakes at home comfort you")
	hope._places = []
	check(is_equal_approx(drift_now() - outside_day, 0.0), "only while you're home")
	hope._places = [home_place()]
	for placed in keepsakes.get_placed():
		placed.queue_free()
		keepsakes.remove_child(placed)

	var today: int = tm.day
	hope.days = [{"day": today - 1, "slept_in_bed": true, "meals": 2, "variety": ["a", "b", "c", "d", "e"]},
			{"day": today, "slept_in_bed": false, "meals": 0, "variety": []}]
	check(is_equal_approx(hope.get_routine_drift(), 0.3), "a day of routine steadies you")
	check(is_equal_approx(hope.get_monotony_drift(), 0.0), "a varied stretch: no monotony")
	hope.days = [{"day": today - 1, "slept_in_bed": false, "meals": 1, "variety": ["home"]},
			{"day": today, "slept_in_bed": false, "meals": 0, "variety": []}]
	check(is_equal_approx(hope.get_routine_drift(), -0.2), "no routine erodes it")
	check(is_equal_approx(hope.get_monotony_drift(), -0.4), "the same four walls every day drains")
	hope.days = [{"day": today, "slept_in_bed": false, "meals": 0, "variety": []}]
	check(hope.get_routine_drift() == 0.0 and hope.get_monotony_drift() == 0.0, "no history yet: neither applies")

	hope.set_hope(50.0)
	hope.days = [{"day": today, "slept_in_bed": false, "meals": 0, "variety": []}]
	hope._active_time = 0.0
	hope._total_time = 1.0
	hope.advance(2.0, false)
	check(is_equal_approx(hope.hope, 50.0 + idle * 2.0), "advance applies drift per hour (%.2f)" % hope.hope)

func test_hope_effects() -> void:
	section("Hope: mood effects")
	var tm = root.get_node("TimeManager")
	reset_player()
	var now: float = tm.get_total_hours()
	hope.set_hope(50.0)
	hope.feel("test", 10.0, 1.0, 4.0)
	check(is_equal_approx(hope.hope, 50.0), "a mood effect doesn't jump hope")
	var effect: Dictionary = hope.effects.back()
	check(is_equal_approx(hope._delivered(effect, now + 0.5), 0.3), "it arrives over its onset")
	check(is_equal_approx(hope._delivered(effect, now + 1.0), 0.6), "most of it by the end of onset")
	check(hope._delivered(effect, now + 3.0) < 1.0 and hope._delivered(effect, now + 5.0) == 1.0, "then lingers and fades")
	check(is_equal_approx(hope._effects_delta(now, now + 10.0), 10.0) and hope.effects.is_empty(), "all of it, then it's gone")

	check(is_equal_approx(hope.feel("music_test", 4.0), 4.0), "a pleasure lands in full the first time")
	check(is_equal_approx(hope.feel("music_test", 4.0), 2.0), "half on a repeat (hedonic adaptation)")
	hope.feel_counts["music_test"]["last"] = now - 72.0
	check(hope.feel("music_test", 4.0) > 3.0, "the novelty comes back after a while")
	hope.set_hope(10.0)
	check(is_equal_approx(hope.feel("fresh_test", 4.0), 2.0), "hopeless: pleasures reach you half as much (anhedonia)")
	hope.set_hope(30.0)
	check(is_equal_approx(hope.feel("fresh_test2", 4.0), 3.0), "despondent: three quarters")
	check(is_equal_approx(hope.feel("pain_test", -4.0), -4.0) and is_equal_approx(hope.feel("pain_test", -4.0), -4.0), "hurts don't wear off with repetition")

	reset_player()
	discoveries.found.erase("house3_remains")
	discoveries.record("house3_remains")
	var grief: Array = hope.effects.filter(func(e): return e["id"] == "grief_house3_remains")
	check(grief.size() == 1 and is_equal_approx(grief[0]["total"], -15.0) and is_equal_approx(grief[0]["fade"], 72.0), "finding the dead: deep grief over days")
	discoveries.record("house3_remains")
	check(hope.effects.filter(func(e): return e["id"] == "grief_house3_remains").size() == 1, "only the first time")
	var place = home.get_node("World/House3/Place")
	hope.entered_place(place)
	check(hope.effects.filter(func(e): return e["id"].begins_with("reminder_")).is_empty(), "no reminder straight after")
	hope._reminder_hours["house3_remains"] = now - 25.0
	hope.exited_place(place)
	hope.entered_place(place)
	var wave: Array = hope.effects.filter(func(e): return e["id"] == "reminder_house3_remains")
	check(wave.size() == 1 and is_equal_approx(wave[0]["total"], -3.75), "coming back brings a smaller wave")
	check(hope.visited.has("house_3") and hope.effects.filter(func(e): return e["id"] == "visit_house_3").size() == 1, "a first visit gives purpose")
	hope.exited_place(place)
	hope.entered_place(place)
	check(hope.effects.filter(func(e): return e["id"] == "visit_house_3").size() == 1, "once")
	check(hope.effects.filter(func(e): return e["id"] == "find").size() >= 1, "any find gives a little purpose")

	reset_player()
	hope.feel("grief_x", -10.0, 2.0, 72.0)
	var sink = home.get_node("World/PlayerHouse/Sink")
	check(sink.get_actions(player).size() == 2, "the sink offers drink and wash")
	sink.wash(player)
	actions._process(100.0)
	var g: Array = hope.effects.filter(func(e): return e["id"] == "grief_x")
	check(g[0]["total"] > -10.0, "washing softens grief still landing (%.2f)" % g[0]["total"])
	check(hope.effects.filter(func(e): return e["id"] == "wash").size() == 1, "and is a small comfort")

	reset_player()
	hope.collapsed()
	check(hope.effects.filter(func(e): return e["id"] == "collapse").size() == 1, "nearly dying leaves a mark")

	section("Hope: sleep and appetite")
	reset_player()
	var bed = home.get_node("World/PlayerHouse/Bed")
	hope.set_hope(30.0)
	stats.fatigue = 0.0
	var before: float = tm.get_total_hours()
	bed.interact(player)
	var slept: float = tm.get_total_hours() - before
	check(slept < 6.0 and slept > 5.0, "despondent: insomnia cuts sleep short (%.1f h)" % slept)
	check(hope.effects.filter(func(e): return e["id"] == "bad_sleep").size() == 1, "and a bad night costs you")
	var slept_days: Array = hope.days.filter(func(d): return d["slept_in_bed"])
	check(slept_days.size() == 1, "sleeping in your own bed counts toward routine")
	reset_player()
	hope.set_hope(10.0)
	rng.force("bed", 0.0)
	stats.fatigue = 0.0
	before = tm.get_total_hours()
	bed.interact(player)
	slept = tm.get_total_hours() - before
	check(slept > 10.5 and stats.fatigue < 90.0, "hopeless: can oversleep and still wake groggy (%.1f h, %.0f)" % [slept, stats.fatigue])
	reset_player()
	stats.fatigue = 0.0
	bed.interact(player)
	check(hope.effects.filter(func(e): return e["id"] == "good_sleep").size() == 1, "a good night's sleep lifts")

	reset_player()
	hope.set_hope(30.0)
	stats.hunger = 20.0
	item("canned_food").use(player, 0)
	check(is_equal_approx(stats.hunger, 54.0), "despondent: you pick at food (%.1f)" % stats.hunger)

func test_comforts() -> void:
	section("Comforts")
	reset_player()
	var stew = item("hot_stew")
	player.global_position = Vector2(280, 200)
	check(not hope.is_at_table(), "away from the table")
	stew.use(player, 0)
	var meal: Array = hope.effects.filter(func(e): return e["id"] == "meal_hot")
	check(meal.size() == 1 and is_equal_approx(meal[0]["total"], 5.0), "a hot meal comforts")
	check(hope.days.back()["meals"] == 1, "and counts as a meal")
	reset_player()
	player.global_position = Vector2(110, 150)
	check(hope.is_at_table(), "at the table")
	stew.use(player, 0)
	meal = hope.effects.filter(func(e): return e["id"] == "meal_hot")
	check(is_equal_approx(meal[0]["total"], 10.0), "eaten at the table it counts double")
	reset_player()
	item("canned_food").use(player, 0)
	check(hope.effects.filter(func(e): return e["id"] == "meal_hot").is_empty(), "cold food from a can doesn't")

	reset_player()
	var stove = home.get_node("World/PlayerHouse/Stove")
	check(stove.get_actions(player)[0]["label"] == "Nothing to cook", "nothing to cook with an empty bag")
	inv.add_item(item("canned_food"))
	inv.add_item(item("bread"))
	inv.add_item(item("sliced_ham"))
	check(stove.get_actions(player).size() == 2, "a recipe for what you carry")
	rng.force("stove", 0.0)
	check(stove.cook(stove.recipes[0], player), "cooking starts")
	actions._process(100.0)
	check(count_of("Hot Stew") == 1 and count_of("Canned Food") == 0, "the can becomes hot stew")
	check(player.get_node("Skills").get_level("cooking") > 0.0, "cooking is learned by doing")
	rng.force("stove", 0.99)
	stove.cook(stove.recipes[2], player)
	actions._process(100.0)
	check(count_of("Burnt Sandwich") == 1 and count_of("Bread") == 0 and count_of("Sliced Ham") == 0, "early on, you burn things")
	inv.add_item(item("sliced_ham"), 1, 200.0)
	inv.add_item(item("bread"))
	rng.force("stove", 0.0)
	stove.cook(stove.recipes[2], player)
	actions._process(100.0)
	check(inv.get_stage(slot_of("Toasted Sandwich")) == 2, "cooking doesn't save rotten ham")
	hope.set_hope(10.0)
	rng.force("hope", 0.0)
	inv.add_item(item("canned_food"))
	check(not stove.cook(stove.recipes[0], player), "hopeless: you may not bother cooking")

	reset_player()
	var book = item("book_mystery")
	inv.add_item(book)
	inv.use_item(slot_of("Paperback Mystery"), player)
	check(actions.is_active, "reading takes time")
	actions._process(100.0)
	check(hope.effects.filter(func(e): return e["id"] == "book_mystery").size() == 1, "a book takes you somewhere else")
	check(count_of("Paperback Mystery") == 1, "and you keep it")
	hope.set_hope(10.0)
	rng.force("hope", 0.0)
	inv.use_item(slot_of("Paperback Mystery"), player)
	check(actions.is_active, "comforts are never refused")
	actions.cancel()

	reset_player()
	var records = home.get_node("World/PlayerHouse/RecordPlayer")
	check(records.get_actions(player).size() == 3, "three records to choose from")
	check(records.play("piano", player), "a record plays")
	check(not records.play("folk", player), "one at a time")
	check(hope.effects.filter(func(e): return e["id"] == "record_piano").size() == 1, "music lifts")
	records._playing_until = -INF

func test_keepsakes() -> void:
	section("Keepsakes")
	reset_player()
	var photo = home.get_node("World/House1/PhotoFrame")
	photo.taken = false
	check(photo.get_actions(player).size() == 2, "a keepsake can be looked at or taken")
	player.global_position = photo.global_position
	check(photo.take(player), "you can take it")
	check(count_of("Family Photo") == 1 and photo.taken and not photo.visible, "it's in the bag and gone from the house")
	check(photo.get_actions(player).is_empty(), "nothing left to take")
	player.global_position = Vector2(200, 100)
	inv.use_item(slot_of("Family Photo"), player)
	check(keepsakes.is_placing() and count_of("Family Photo") == 1, "using it starts placing it")
	check(keepsakes.place_at(Vector2(400, 300)) == null and keepsakes.is_placing(), "not out of reach")
	var placed = keepsakes.place_at(Vector2(220, 90))
	check(placed != null and count_of("Family Photo") == 0 and not keepsakes.is_placing(), "set down where you click")
	check(hope.keepsakes_at_home() == 1, "and it's at home")
	check(placed.pick_up(player) and count_of("Family Photo") == 1, "it can be picked back up")
	inv.use_item(slot_of("Family Photo"), player)
	keepsakes.place_at(Vector2(220, 90))
	photo.taken = true

func test_hope_feedback() -> void:
	section("Hope: feedback")
	reset_player()
	hope.set_hope(70.0)
	hud._update_hope_overlay(1.0)
	check(hud.get_hope_desaturation() == 0.0, "steady: full colour")
	hope.set_hope(10.0)
	hud._update_hope_overlay(1.0)
	check(absf(hud.get_hope_desaturation() - 0.583) < 0.01, "hopeless: the world greys (%.2f)" % hud.get_hope_desaturation())
	var screen = hud.get_node("CharacterScreen")
	screen._refresh()
	check(screen._mood_label.text == "Mind: What's the point of any of this?", "the body screen says how you feel")
	var lines := [0]
	var counter := func(_t): lines[0] += 1
	root.get_node("Notifier").message.connect(counter)
	hope._stage = 0
	hope._check_stage()
	check(lines[0] == 1, "a change of stage surfaces as a thought")
	root.get_node("Notifier").message.disconnect(counter)
	hope.set_hope(70.0)
	hud._update_hope_overlay(1.0)
