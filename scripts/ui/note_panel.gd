extends PanelContainer

## Reading panel for a LoreNote: title, an optional photo, the text. Builds
## its own children. Closes on Esc or the Close button.

## Style guide v1 sizes and colours; tweak here.
const PAPER := Color("D8D1BC")
const INK := Color("241E18")
const PHOTO_SCALE := 4.0
const PANEL_WIDTH := 308.0
## Distance from the top of the screen: clear of the stats panel.
const PANEL_TOP := 112.0
const BODY_FONT_SIZE := 16
const TITLE_FONT_SIZE := 24
const BODY_COLUMN := 264.0
const BODY_HEIGHT := 214.0
const BODY_HEIGHT_WITH_PHOTO := 90.0
const CLOSE_SIZE := Vector2(110, 20)
const SCRIM_ALPHA := 0.38

var _title: Label
var _photo: TextureRect
var _body: Label
var _scroll: ScrollContainer
var _scrim: ColorRect

func _ready() -> void:
	visible = false
	add_to_group("note_panel")
	# Top-centre, under the stats panel; grows downward with its content.
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -PANEL_WIDTH * 0.5
	offset_right = PANEL_WIDTH * 0.5
	offset_top = PANEL_TOP
	offset_bottom = PANEL_TOP
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_END
	custom_minimum_size.x = PANEL_WIDTH
	_scrim = ColorRect.new()
	_scrim.color = Color(0, 0, 0, SCRIM_ALPHA)
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.visible = false
	# Sits just under the panel, over the world and the other HUD pieces.
	add_sibling.call_deferred(_scrim)
	_move_scrim_under.call_deferred()
	visibility_changed.connect(func(): _scrim.visible = visible)
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.border_color = PAPER.darkened(0.5)
	style.set_border_width_all(1)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_color", INK)
	_title.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	_title.add_theme_constant_override("shadow_offset_y", 0)
	box.add_child(_title)
	_photo = TextureRect.new()
	_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_photo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	box.add_child(_photo)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(BODY_COLUMN + 14.0, BODY_HEIGHT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = BODY_COLUMN
	_body.add_theme_font_size_override("font_size", BODY_FONT_SIZE)
	_body.add_theme_constant_override("line_spacing", 2)
	_body.add_theme_color_override("font_color", INK)
	_body.add_theme_constant_override("shadow_offset_y", 0)
	_scroll.add_child(_body)
	var close_button := Button.new()
	close_button.text = "Close (Esc)"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = CLOSE_SIZE
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(close)
	box.add_child(close_button)

func _move_scrim_under() -> void:
	if _scrim.get_parent() != null:
		_scrim.get_parent().move_child(_scrim, get_index())

func open(note: LoreNote) -> void:
	_title.text = note.title
	_body.text = note.body
	_photo.visible = note.photo != null
	_scroll.custom_minimum_size.y = BODY_HEIGHT_WITH_PHOTO if note.photo != null else BODY_HEIGHT
	if note.photo != null:
		_photo.texture = note.photo
		_photo.custom_minimum_size = note.photo.get_size() * PHOTO_SCALE
	_scroll.scroll_vertical = 0
	visible = true

func close() -> void:
	visible = false

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
