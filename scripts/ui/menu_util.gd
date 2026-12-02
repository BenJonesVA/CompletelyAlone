extends RefCounted

## Small builders shared by the main menu, the pause menu and Settings, so
## they look the same: the theme's panel (Visual Style Guide: #12161B at 92%,
## 1 px #3B4650 border, radius 2, 8/5 padding), Jersey 10, and MenuItem
## buttons with a visible amber focus ring for keyboard and controller.

## From art's menu mockup (09_menus_2x.png, measured at 1x): main-menu
## buttons 208 x 36 with 7 px between, the two-line Continue 44 tall, the
## pause menu's 188 wide.
const BUTTON_WIDTH := 208.0
const BUTTON_HEIGHT := 36.0
const CONTINUE_HEIGHT := 44.0
const PAUSE_BUTTON_WIDTH := 188.0
const BUTTON_GAP := 7
const SUBTITLE_COLOR := Color("9AA4AD")
const BACKDROP := Color("080A0C")

static func button(text: String, on_pressed: Callable, width := BUTTON_WIDTH) -> Button:
	var b := Button.new()
	b.text = text
	b.name = text.replace(" ", "")
	b.theme_type_variation = "MenuItem"
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(width, BUTTON_HEIGHT)
	b.pressed.connect(on_pressed)
	return b

static func label(text: String, variation := "") -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if variation != "":
		l.theme_type_variation = variation
	return l

## A centred panel holding a VBox; returns [panel, box].
static func centered_panel(parent: Control, separation := BUTTON_GAP) -> Array:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", separation)
	panel.add_child(box)
	return [panel, box]

## Up/down focus between the visible buttons of a column, wrapping around.
static func chain_focus(controls: Array) -> void:
	var shown: Array = controls.filter(func(c): return c.visible)
	for i in shown.size():
		var c: Control = shown[i]
		c.focus_neighbor_top = c.get_path_to(shown[(i - 1 + shown.size()) % shown.size()])
		c.focus_neighbor_bottom = c.get_path_to(shown[(i + 1) % shown.size()])
		c.focus_neighbor_left = NodePath(".")
		c.focus_neighbor_right = NodePath(".")
