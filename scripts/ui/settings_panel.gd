extends PanelContainer

## Release MUST 3: the Settings panel, shared by the main menu and the
## pause menu. Every change applies at once and is saved (see Settings).
## Up/down move between rows, left/right change a slider; Back or Esc
## closes it (the owner listens for `closed`).

signal closed

const MenuUtil := preload("res://scripts/ui/menu_util.gd")
## Measured from art's mockup at 1x: a 316 px panel, 36 px rows 4 apart, the
## name column 84 wide, a 150 px track, the value ending 9 px in from the
## row's edge. The row you're on gets an amber border and name.
const PANEL_WIDTH := 316.0
const ROW_HEIGHT := 36.0
const ROW_GAP := 4
const NAME_WIDTH := 84.0
const SLIDER_WIDTH := 150.0
const VALUE_WIDTH := 49.0
const ROW_PAD := 8
const AMBER := Color("D9B56C")
## What each volume is called. The bus behind "Effects" is still SFX.
const LABELS := {"master_volume": "Master", "music_volume": "Music", "sfx_volume": "Effects"}

var sliders := {}
var value_labels := {}
var scale_slider: HSlider
var scale_label: Label
var fullscreen_toggle: CheckButton
var back_button: Button
var _rows: Array = []
var _syncing := false

func _ready() -> void:
	name = "SettingsPanel"
	custom_minimum_size.x = PANEL_WIDTH
	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", ROW_GAP)
	add_child(box)
	var title := MenuUtil.label("Settings")
	title.name = "Title"
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)
	for key in ["master_volume", "music_volume", "sfx_volume"]:
		var slider := _slider_row(box, LABELS[key], 0.0, 100.0, 5.0)
		slider.name = key
		slider.value_changed.connect(func(v): _on_volume(key, v))
		sliders[key] = slider
		value_labels[key] = slider.get_parent().get_node("Value")
	scale_slider = _slider_row(box, "Window", Settings.MIN_SCALE, Settings.MAX_SCALE, 1.0)
	scale_slider.name = "window_scale"
	scale_slider.value_changed.connect(_on_scale)
	scale_label = scale_slider.get_parent().get_node("Value")
	fullscreen_toggle = CheckButton.new()
	fullscreen_toggle.name = "Fullscreen"
	fullscreen_toggle.text = "Fullscreen"
	fullscreen_toggle.focus_mode = Control.FOCUS_ALL
	fullscreen_toggle.toggled.connect(_on_fullscreen)
	box.add_child(fullscreen_toggle)
	back_button = MenuUtil.button("Back", close, 120.0)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(back_button)
	_rows = [sliders["master_volume"], sliders["music_volume"], sliders["sfx_volume"], scale_slider, fullscreen_toggle, back_button]
	for i in _rows.size():
		var c: Control = _rows[i]
		c.focus_neighbor_top = c.get_path_to(_rows[(i - 1 + _rows.size()) % _rows.size()])
		c.focus_neighbor_bottom = c.get_path_to(_rows[(i + 1) % _rows.size()])
	visible = false

func _slider_row(box: VBoxContainer, text: String, lo: float, hi: float, step: float) -> HSlider:
	var row := PanelContainer.new()
	row.name = text + "Row"
	row.custom_minimum_size.y = ROW_HEIGHT
	row.add_theme_stylebox_override("panel", _row_style(false))
	box.add_child(row)
	var line := HBoxContainer.new()
	line.name = "Line"
	line.add_theme_constant_override("separation", 0)
	row.add_child(line)
	var name_label := Label.new()
	name_label.name = "Name"
	name_label.text = text
	name_label.custom_minimum_size = Vector2(NAME_WIDTH, 0)
	name_label.add_theme_font_size_override("font_size", 16)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.custom_minimum_size = Vector2(SLIDER_WIDTH, 16)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_ALL
	line.add_child(slider)
	var value := Label.new()
	value.name = "Value"
	value.custom_minimum_size = Vector2(VALUE_WIDTH, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(value)
	slider.focus_entered.connect(_mark_row.bind(row, name_label, true))
	slider.focus_exited.connect(_mark_row.bind(row, name_label, false))
	return slider

static func _row_style(focused: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.content_margin_left = ROW_PAD
	sb.content_margin_right = ROW_PAD
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	sb.draw_center = focused
	sb.bg_color = Color("141B23")
	sb.set_corner_radius_all(2)
	sb.set_border_width_all(1)
	sb.border_color = AMBER if focused else Color(0, 0, 0, 0)
	return sb

func _mark_row(row: PanelContainer, name_label: Label, focused: bool) -> void:
	row.add_theme_stylebox_override("panel", _row_style(focused))
	if focused:
		name_label.add_theme_color_override("font_color", AMBER)
	else:
		name_label.remove_theme_color_override("font_color")

## Shows it with the current values and focuses the first row.
func open() -> void:
	sync_from_settings()
	visible = true
	sliders["master_volume"].grab_focus.call_deferred()

func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func sync_from_settings() -> void:
	_syncing = true
	for key in sliders:
		sliders[key].value = roundf(float(Settings.get(key)) * 100.0)
		value_labels[key].text = "%d%%" % int(sliders[key].value)
	scale_slider.max_value = Settings.max_scale()
	scale_slider.value = Settings.window_scale
	scale_label.text = "%dx" % Settings.window_scale
	fullscreen_toggle.button_pressed = Settings.fullscreen
	scale_slider.editable = not Settings.fullscreen
	_syncing = false

func _on_volume(key: String, value: float) -> void:
	value_labels[key].text = "%d%%" % int(value)
	if not _syncing:
		Settings.set_volume(key, value / 100.0)

func _on_scale(value: float) -> void:
	scale_label.text = "%dx" % int(value)
	if not _syncing:
		Settings.set_window_scale(int(value))

func _on_fullscreen(on: bool) -> void:
	scale_slider.editable = not on
	if not _syncing:
		Settings.set_fullscreen(on)

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
