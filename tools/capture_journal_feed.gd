extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## Journal-feed shots at the native 352x472:
##   xvfb-run -a godot --path . --resolution 352x472 --script res://tools/capture_journal_feed.gd -- <out_dir>
## Uses its own throwaway save. Untyped on purpose (see lessonslearned.md).

var out_dir := ""
var game
var player
var tm

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "capture_journal_feed"):
		return
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "/tmp/ca_journal"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sm = root.get_node("SaveManager")
	sm.save_path = "user://dev/capture_journal_feed/journal_shots_save.json"
	for suffix in ["", ".bak", ".tmp"]:
		var p = OS.get_user_data_dir().path_join("dev/capture_journal_feed/journal_shots_save.json" + suffix)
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
	tm.set_process(false)
	await frames(20)
	player = game.get_node("World/Player")
	# Clear any boot thoughts so the feed is only what we send.
	_clear_feed()
	root.get_node("Notifier").reset()
	tm.time_of_day = 12.0
	tm.time_changed.emit(12.0, tm.day)
	player.global_position = Vector2(200, 600)
	await frames(8)
	# Three distinct lines over the street by day (the cap).
	for line in ["The house is very quiet.", "You found something to eat.", "For a minute, it almost feels normal."]:
		root.get_node("Notifier").send(line)
	await frames(8)
	await save("journal_street_day")
	# A busier moment: three event lines; the repeated "You're bleeding." is
	# dropped from the bite and the feed keeps at most three rendered lines.
	_clear_feed()
	# Off the road glass, in front of House 2, so a real hazard doesn't add a fourth line.
	player.global_position = Vector2(160, 700)
	for line in ["Glass crunches underfoot and slices into you. You're bleeding.", "The dog bites you! You're bleeding.", "You take the family photo. You couldn't leave it here."]:
		root.get_node("Notifier").send(line)
	await frames(8)
	await save("journal_busy")
	quit()

func _clear_feed() -> void:
	var box = game.get_node("HUD/JournalMargin/JournalPanel/JournalBox")
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	game.get_node("HUD/JournalMargin/JournalPanel").visible = false

func frames(n: int) -> void:
	for i in n: await process_frame

func save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
