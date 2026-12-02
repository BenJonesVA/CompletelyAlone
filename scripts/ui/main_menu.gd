extends Control

## Release MUST 1: the main menu. Continue only when there is a save the
## world would load; New Game starts a fresh world, asking first when that
## would erase an existing one (usable or not). Keyboard, controller and
## mouse all work: the first button takes focus and up/down wrap.

const MenuUtil := preload("res://scripts/ui/menu_util.gd")
const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")
const WORLD_SCENE := "res://scenes/world/world.tscn"
const CONFIRM_TEXT := "Start a new world?\n\nThis erases the one you have: everyone who lived in it, everything they left behind. It can't be undone."

## Swapped out by the tests; by default it loads the world.
var start_callable: Callable = func(): get_tree().change_scene_to_file(WORLD_SCENE)
## What the Quit button does (exits the game; there's no world to save here).
var quit_callable: Callable = func(): get_tree().quit()

var continue_button: Button
var new_game_button: Button
var settings_button: Button
var quit_button: Button
var settings_panel: PanelContainer
var title: Label
var menu_panel: PanelContainer
var confirm_panel: PanelContainer
var confirm_cancel: Button
var confirm_erase: Button
var _buttons: Array = []

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = MenuUtil.BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 28)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	title = MenuUtil.label("Completely Alone", "MenuTitle")
	title.name = "Title"
	column.add_child(title)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 150)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(holder)
	var built := MenuUtil.centered_panel(holder)
	menu_panel = built[0]
	menu_panel.name = "MenuPanel"
	var box: VBoxContainer = built[1]
	continue_button = MenuUtil.button("Continue", _on_continue)
	new_game_button = MenuUtil.button("New Game", _on_new_game)
	settings_button = MenuUtil.button("Settings", open_settings)
	quit_button = MenuUtil.button("Quit", func(): quit_callable.call())
	_buttons = [continue_button, new_game_button, settings_button, quit_button]
	for b in _buttons:
		box.add_child(b)
	_build_confirm(holder)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	settings_panel = SettingsPanel.new()
	center.add_child(settings_panel)
	settings_panel.closed.connect(_on_settings_closed)
	refresh()

func _build_confirm(holder: Control) -> void:
	var built := MenuUtil.centered_panel(holder, 8)
	confirm_panel = built[0]
	confirm_panel.name = "ConfirmPanel"
	var box: VBoxContainer = built[1]
	var text := MenuUtil.label(CONFIRM_TEXT)
	text.name = "Warning"
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(240, 0)
	box.add_child(text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	confirm_cancel = MenuUtil.button("Cancel", close_confirm)
	confirm_erase = MenuUtil.button("Erase and start", _on_erase_confirmed)
	for b in [confirm_cancel, confirm_erase]:
		b.custom_minimum_size = Vector2(112, MenuUtil.BUTTON_HEIGHT)
		row.add_child(b)
	confirm_cancel.focus_neighbor_right = confirm_cancel.get_path_to(confirm_erase)
	confirm_erase.focus_neighbor_left = confirm_erase.get_path_to(confirm_cancel)
	for b in [confirm_cancel, confirm_erase]:
		b.focus_neighbor_top = NodePath(".")
		b.focus_neighbor_bottom = NodePath(".")
	confirm_panel.visible = false

## Re-reads the disk: shows Continue only for a save the world would load.
func refresh() -> void:
	continue_button.visible = SaveManager.has_valid_save()
	MenuUtil.chain_focus(_buttons)
	if menu_panel.visible:
		(continue_button if continue_button.visible else new_game_button).grab_focus.call_deferred()

func open_settings() -> void:
	menu_panel.visible = false
	# The panel is taller than the menu; the title makes room.
	title.visible = false
	settings_panel.open()

func _on_settings_closed() -> void:
	title.visible = true
	menu_panel.visible = true
	settings_button.grab_focus.call_deferred()

func _on_continue() -> void:
	if SaveManager.has_valid_save():
		start_callable.call()

func _on_new_game() -> void:
	if SaveManager.has_world_save():
		open_confirm()
	else:
		_start_fresh()

func open_confirm() -> void:
	menu_panel.visible = false
	confirm_panel.visible = true
	# Cancel is the safe default.
	confirm_cancel.grab_focus.call_deferred()

func close_confirm() -> void:
	confirm_panel.visible = false
	menu_panel.visible = true
	new_game_button.grab_focus.call_deferred()

func _on_erase_confirmed() -> void:
	confirm_panel.visible = false
	_start_fresh()

func _start_fresh() -> void:
	SaveManager.wipe_save()
	start_callable.call()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and confirm_panel.visible:
		close_confirm()
		get_viewport().set_input_as_handled()
