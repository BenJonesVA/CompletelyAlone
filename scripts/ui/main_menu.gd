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

## Laid out from art's mockup (09_menus_2x.png, 1x px): the title's text at
## y 49-68, a 40 px rule at y 92, the lamp (2x) with a faint amber glow
## between 119 and 203, then the buttons from y 244.
const BUTTONS_TOP := 244.0
const TITLE_TOP := 40.0
const RULE_Y := 92.0
const LAMP_TOP := 119.0
const LAMP_POST := preload("res://assets/sprites/iso/lamp_post_iso.png")
const NIGHT_LIGHT := preload("res://scripts/world/night_light.gd")
const GLOW_COLOR := Color(0.95, 0.64, 0.29, 0.22)
const GLOW_SIZE := 170.0

var continue_subtitle: Label
var lamp_group: Control

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = MenuUtil.BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	lamp_group = Control.new()
	lamp_group.name = "Lamp"
	lamp_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	lamp_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lamp_group)
	var glow := TextureRect.new()
	glow.name = "Glow"
	glow.texture = NIGHT_LIGHT.shared_texture()
	glow.modulate = GLOW_COLOR
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.set_anchors_preset(Control.PRESET_CENTER_TOP)
	glow.custom_minimum_size = Vector2(GLOW_SIZE, GLOW_SIZE)
	glow.offset_left = -GLOW_SIZE * 0.5
	glow.offset_right = GLOW_SIZE * 0.5
	glow.offset_top = LAMP_TOP + 14.0 - GLOW_SIZE * 0.5
	glow.offset_bottom = glow.offset_top + GLOW_SIZE
	lamp_group.add_child(glow)
	var post := TextureRect.new()
	post.name = "Post"
	post.texture = LAMP_POST
	post.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	post.stretch_mode = TextureRect.STRETCH_SCALE
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post.set_anchors_preset(Control.PRESET_CENTER_TOP)
	var post_size := LAMP_POST.get_size() * 2.0
	post.offset_left = -post_size.x * 0.5
	post.offset_right = post_size.x * 0.5
	post.offset_top = LAMP_TOP
	post.offset_bottom = LAMP_TOP + post_size.y
	lamp_group.add_child(post)
	title = MenuUtil.label("Completely Alone", "MenuTitle")
	title.name = "Title"
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = TITLE_TOP
	title.offset_bottom = TITLE_TOP + 40.0
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)
	var rule := ColorRect.new()
	rule.name = "Rule"
	rule.color = Color("3B4650")
	rule.set_anchors_preset(Control.PRESET_CENTER_TOP)
	rule.offset_left = -20.0
	rule.offset_right = 20.0
	rule.offset_top = RULE_Y
	rule.offset_bottom = RULE_Y + 1.0
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lamp_group.add_child(rule)
	menu_panel = PanelContainer.new()
	menu_panel.name = "MenuPanel"
	menu_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	menu_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	menu_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	menu_panel.offset_top = BUTTONS_TOP
	add_child(menu_panel)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", MenuUtil.BUTTON_GAP)
	menu_panel.add_child(box)
	continue_button = MenuUtil.button("Continue", _on_continue)
	_build_continue_subtitle()
	new_game_button = MenuUtil.button("New Game", _on_new_game)
	settings_button = MenuUtil.button("Settings", open_settings)
	quit_button = MenuUtil.button("Quit", func(): quit_callable.call())
	_buttons = [continue_button, new_game_button, settings_button, quit_button]
	for b in _buttons:
		box.add_child(b)
	var holder := Control.new()
	holder.name = "ConfirmHolder"
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_build_confirm(holder)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	settings_panel = SettingsPanel.new()
	center.add_child(settings_panel)
	settings_panel.closed.connect(_on_settings_closed)
	refresh()

## Continue is two lines (mockup: 44 tall, "Ines, day 4" under it). The text
## stays the button's own, so focus and hover colour it; the subtitle is a
## small grey label on the lower half.
func _build_continue_subtitle() -> void:
	continue_button.custom_minimum_size.y = MenuUtil.CONTINUE_HEIGHT
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := continue_button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		sb.content_margin_top = 0.0
		sb.content_margin_bottom = 22.0
		continue_button.add_theme_stylebox_override(state, sb)
	continue_subtitle = MenuUtil.label("", "")
	continue_subtitle.name = "Subtitle"
	continue_subtitle.add_theme_color_override("font_color", MenuUtil.SUBTITLE_COLOR)
	continue_subtitle.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	continue_subtitle.offset_top = -22.0
	continue_subtitle.offset_bottom = -2.0
	continue_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	continue_button.add_child(continue_subtitle)

## "Ines, day 4": who the saved life is and how far the world has got.
static func subtitle_for(summary: Dictionary) -> String:
	if summary.is_empty():
		return ""
	return "%s, day %d" % [str(summary["name"]), int(summary["day"])]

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
	var summary: Dictionary = SaveManager.save_summary()
	# Hidden outright, not greyed, when there is nothing to continue.
	continue_button.visible = not summary.is_empty()
	continue_subtitle.text = subtitle_for(summary)
	MenuUtil.chain_focus(_buttons)
	if menu_panel.visible:
		(continue_button if continue_button.visible else new_game_button).grab_focus.call_deferred()

func open_settings() -> void:
	menu_panel.visible = false
	# The panel is taller than the menu; the title makes room.
	title.visible = false
	lamp_group.visible = false
	settings_panel.open()

func _on_settings_closed() -> void:
	title.visible = true
	lamp_group.visible = true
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
