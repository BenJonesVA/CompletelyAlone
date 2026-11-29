extends PanelContainer

## Body diagram. Injuries aren't tracked per limb yet, so each injury type is
## shown on a fixed region: bleeding/infection on the right arm (infection
## grows out of an untreated bleed), sprain on the right leg. Head, torso and
## the left limbs are drawn but reserved for future injury types.

const HEALTHY_COLOR := Color(0.42, 0.40, 0.37)
const BLEEDING_COLOR := Color(0.85, 0.1, 0.1)
const HEALING_COLOR := Color(0.85, 0.78, 0.55)
const INFECTION_COLORS := [Color(), Color(0.75, 0.7, 0.25), Color(0.6, 0.65, 0.15), Color(0.45, 0.55, 0.1), Color(0.3, 0.45, 0.05)]
const ILLNESS_COLORS := [Color(), Color(0.65, 0.7, 0.35), Color(0.55, 0.62, 0.22), Color(0.42, 0.52, 0.12)]
const SPRAIN_COLORS := [Color(), Color(0.7, 0.5, 0.85), Color(0.6, 0.35, 0.8), Color(0.5, 0.2, 0.7)]

# Illness (food poisoning) shows on the torso.
# Drawn facing the viewer, so the character's right side is on screen-left.
const REGIONS := {
	"head": Rect2(40, 0, 20, 20),
	"torso": Rect2(32, 22, 36, 52),
	"right_arm": Rect2(18, 22, 12, 50),
	"left_arm": Rect2(70, 22, 12, 50),
	"right_leg": Rect2(33, 76, 16, 64),
	"left_leg": Rect2(51, 76, 16, 64),
}

const NEEDED_ITEM_TEXT := {
	InjuryState.Injury.BLEEDING: "a bandage",
	InjuryState.Injury.SPRAIN: "an elastic wrap",
	InjuryState.Injury.INFECTION: "antiseptic or antibiotics",
}

const NO_INJURY := -1

@onready var diagram: Control = $VBox/Center/Diagram
@onready var status_label: Label = $VBox/Status

var _player: Node
var _injuries: InjuryState
var _illness: IllnessState
var _inventory: Inventory
var _region_buttons: Dictionary = {}
var _notes_box: VBoxContainer
var _discoveries: Discoveries
var _hope: HopeState
var _mood_label: Label

func _ready() -> void:
	visible = false
	for region in REGIONS:
		var rect: Rect2 = REGIONS[region]
		var button := Button.new()
		button.position = rect.position
		button.size = rect.size
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.pressed.connect(_on_region_pressed.bind(region))
		diagram.add_child(button)
		_region_buttons[region] = button
	# How you feel, in words: hope is never shown as a number.
	_mood_label = Label.new()
	_mood_label.add_theme_font_size_override("font_size", 7)
	_mood_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	$VBox.add_child(_mood_label)
	$VBox.move_child(_mood_label, 1)
	_notes_box = VBoxContainer.new()
	_notes_box.add_theme_constant_override("separation", 1)
	$VBox.add_child(_notes_box)

func bind(player: Node) -> void:
	_player = player
	_injuries = player.get_node("InjuryState")
	_inventory = player.get_node("Inventory")
	_illness = player.get_node("IllnessState")
	_injuries.injuries_changed.connect(_refresh)
	_discoveries = player.get_node("Discoveries")
	_discoveries.discovered.connect(func(_id): _refresh_notes())
	_refresh_notes()
	_illness.illness_changed.connect(_refresh)
	_hope = player.get_node("HopeState")
	_hope.hope_changed.connect(func(_stage): _refresh())
	_refresh()

func toggle() -> void:
	visible = not visible
	if visible:
		_refresh()

func _refresh() -> void:
	for region in _region_buttons:
		_paint(region, HEALTHY_COLOR, "")
	_mood_label.text = "Mind: " + _hope.mood_line()
	var lines: Array[String] = []
	if _injuries.infection_severity > 0:
		var color: Color = HEALING_COLOR if _injuries.infection_treated else INFECTION_COLORS[_injuries.infection_severity]
		_paint("right_arm", color, _injuries.describe_infection())
		lines.append("Right arm: " + _injuries.describe_infection())
	if _injuries.is_bleeding:
		_paint("right_arm", BLEEDING_COLOR, "Bleeding wound")
		lines.append("Right arm: Bleeding wound")
	if _injuries.sprain_severity > 0:
		var color: Color = HEALING_COLOR if _injuries.sprain_treated else SPRAIN_COLORS[_injuries.sprain_severity]
		_paint("right_leg", color, _injuries.describe_sprain())
		lines.append("Right leg: " + _injuries.describe_sprain())
	if _illness.is_ill():
		_paint("torso", ILLNESS_COLORS[_illness.severity], _illness.describe())
		lines.append("Stomach: " + _illness.describe())
	if lines.is_empty():
		status_label.text = "No injuries."
	else:
		status_label.text = "\n".join(lines) + "\nClick an injury to treat it."

## Notes you've found, to read again.
func _refresh_notes() -> void:
	for child in _notes_box.get_children():
		_notes_box.remove_child(child)
		child.queue_free()
	if _discoveries.notes.is_empty():
		return
	var heading := Label.new()
	heading.text = "Notes found"
	heading.add_theme_font_size_override("font_size", 7)
	_notes_box.add_child(heading)
	for note in _discoveries.notes:
		var button := Button.new()
		button.text = note.title
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 7)
		button.pressed.connect(_read_note.bind(note))
		_notes_box.add_child(button)

func _read_note(note: LoreNote) -> void:
	visible = false
	var panel := get_tree().get_first_node_in_group("note_panel")
	if panel != null:
		panel.open(note)

func _paint(region: String, color: Color, tooltip: String) -> void:
	var button: Button = _region_buttons[region]
	var normal := _region_style(region, color)
	var hover := _region_style(region, color.lightened(0.2))
	hover.border_color = Color(1, 0.95, 0.75)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.tooltip_text = tooltip

## Rounded, outlined body part -- the head is a circle, limbs are capsules.
func _region_style(region: String, color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = color.darkened(0.55)
	box.set_border_width_all(1)
	var rect: Rect2 = REGIONS[region]
	var radius := int(min(rect.size.x, rect.size.y) / 2.0) if region != "torso" else 6
	box.set_corner_radius_all(radius)
	box.anti_aliasing = false
	return box

func _injury_to_treat(region: String) -> int:
	match region:
		"right_arm":
			if _injuries.needs_treatment(InjuryState.Injury.BLEEDING):
				return InjuryState.Injury.BLEEDING
			if _injuries.needs_treatment(InjuryState.Injury.INFECTION):
				return InjuryState.Injury.INFECTION
		"right_leg":
			if _injuries.needs_treatment(InjuryState.Injury.SPRAIN):
				return InjuryState.Injury.SPRAIN
	return NO_INJURY

func _on_region_pressed(region: String) -> void:
	var injury := _injury_to_treat(region)
	if injury == NO_INJURY:
		if region == "torso" and _illness.is_ill():
			Notifier.send("Nothing to treat it with. Rest, and keep drinking water.")
		elif _region_buttons[region].tooltip_text != "":
			Notifier.send("It's healing. Give it time.")
		return
	# Prefer an item that can actually handle it (antibiotics over antiseptic
	# for a deep infection); otherwise explain why what you have won't do.
	var refusal := ""
	for i in _inventory.slots.size():
		var slot = _inventory.slots[i]
		if slot == null or not (slot["item"] is TreatmentItem) or slot["item"].treats_injury != injury:
			continue
		var reason: String = slot["item"].refusal_reason(_injuries)
		if reason == "":
			visible = false
			_inventory.use_item(i, _player)
			return
		refusal = reason
	Notifier.send(refusal if refusal != "" else "You need %s to treat that." % NEEDED_ITEM_TEXT[injury])
