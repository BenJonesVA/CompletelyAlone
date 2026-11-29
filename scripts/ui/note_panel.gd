extends PanelContainer

## Reading panel for a LoreNote: title, an optional photo, the text. Builds
## its own children. Closes on Esc or the Close button.

const PAPER := Color(0.86, 0.82, 0.7)
const INK := Color(0.16, 0.13, 0.1)
const PHOTO_SCALE := 4.0

var _title: Label
var _photo: TextureRect
var _body: Label
var _scroll: ScrollContainer

func _ready() -> void:
	visible = false
	add_to_group("note_panel")
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.border_color = PAPER.darkened(0.5)
	style.set_border_width_all(1)
	style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_color", INK)
	_title.add_theme_constant_override("outline_size", 0)
	box.add_child(_title)
	_photo = TextureRect.new()
	_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_photo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	box.add_child(_photo)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(200, 110)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = 190
	_body.add_theme_font_size_override("font_size", 7)
	_body.add_theme_color_override("font_color", INK)
	_body.add_theme_constant_override("outline_size", 0)
	_scroll.add_child(_body)
	var close_button := Button.new()
	close_button.text = "Close (Esc)"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.pressed.connect(close)
	box.add_child(close_button)

func open(note: LoreNote) -> void:
	_title.text = note.title
	_body.text = note.body
	_photo.visible = note.photo != null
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
