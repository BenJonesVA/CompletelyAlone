extends CanvasLayer

## Release MUST 2: the pause menu (Resume, Settings, Quit). Esc (or Start)
## toggles it and pauses the tree; it keeps running itself (PROCESS_MODE_ALWAYS). It's the world's
## first child, so it hears an unhandled Esc last: an open NotePanel, loot
## window, procedure or timed action takes the Esc first, and it never opens
## over the collapse/death screens or mid-handoff. Quit writes the normal
## atomic save first, then goes back to the main menu.

const MenuUtil := preload("res://scripts/ui/menu_util.gd")
const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")
const DIM := Color(0, 0, 0, 0.55)

## Swapped out by the tests; by default it loads the main menu.
var leave_callable: Callable = func(): get_tree().change_scene_to_file(MAIN_MENU)

var root_control: Control
var menu_panel: PanelContainer
var resume_button: Button
var settings_button: Button
var quit_button: Button
var settings_panel: PanelContainer
var who_label: Label
var _buttons: Array = []
## The world's save result from the last Quit (for the tests).
var last_quit_saved := false

func _ready() -> void:
	add_to_group("pause_menu")
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	root_control = Control.new()
	root_control.name = "Root"
	root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root_control)
	var dim := ColorRect.new()
	dim.color = DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_control.add_child(dim)
	var built := MenuUtil.centered_panel(root_control)
	menu_panel = built[0]
	menu_panel.name = "MenuPanel"
	var box: VBoxContainer = built[1]
	var title := MenuUtil.label("Paused")
	title.name = "Title"
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)
	resume_button = MenuUtil.button("Resume", close, MenuUtil.PAUSE_BUTTON_WIDTH)
	settings_button = MenuUtil.button("Settings", open_settings, MenuUtil.PAUSE_BUTTON_WIDTH)
	quit_button = MenuUtil.button("Quit", quit_to_menu, MenuUtil.PAUSE_BUTTON_WIDTH)
	_buttons = [resume_button, settings_button, quit_button]
	for b in _buttons:
		box.add_child(b)
	who_label = MenuUtil.label("", "")
	who_label.name = "Who"
	who_label.add_theme_color_override("font_color", MenuUtil.SUBTITLE_COLOR)
	box.add_child(who_label)
	MenuUtil.chain_focus(_buttons)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.add_child(center)
	settings_panel = SettingsPanel.new()
	center.add_child(settings_panel)
	settings_panel.closed.connect(_on_settings_closed)
	visible = false

func is_open() -> bool:
	return visible

## Whether Esc may open it now.
func can_pause() -> bool:
	if SaveManager.handoff_in_progress:
		return false
	for es in get_tree().get_nodes_in_group("end_screen"):
		if es.is_playing():
			return false
	var note := get_tree().get_first_node_in_group("note_panel")
	if note != null and note.visible:
		return false
	return true

func open() -> void:
	if visible or not can_pause():
		return
	who_label.text = who_text()
	visible = true
	menu_panel.visible = true
	settings_panel.visible = false
	get_tree().paused = true
	resume_button.grab_focus.call_deferred()

## "Ines · Day 4, 21:00": whose life this is, and when.
func who_text() -> String:
	var meta: Dictionary = SaveManager.get_life_meta()
	var hour := int(TimeManager.time_of_day)
	var minute := int((TimeManager.time_of_day - hour) * 60.0)
	return "%s · Day %d, %02d:%02d" % [str(meta.get("name", "")), TimeManager.day, hour, minute]

func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false

## Save (the world's own atomic save), unpause, and leave for the main menu.
func quit_to_menu() -> void:
	last_quit_saved = SaveManager.save_game()
	visible = false
	get_tree().paused = false
	leave_callable.call()

func open_settings() -> void:
	menu_panel.visible = false
	settings_panel.open()

func _on_settings_closed() -> void:
	menu_panel.visible = true
	settings_button.grab_focus.call_deferred()

## Back out one level: an open Settings first, then the menu itself.
func back() -> void:
	if settings_panel.visible:
		settings_panel.close()
	else:
		close()

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause") and not (visible and event.is_action_pressed("ui_cancel")):
		return
	if visible:
		back()
		get_viewport().set_input_as_handled()
	elif can_pause():
		open()
		get_viewport().set_input_as_handled()
