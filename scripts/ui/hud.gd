extends CanvasLayer

const CRITICAL_THRESHOLD := 15.0
## The red warning before a collapse, kept but quiet: red at the screen's
## edges only (was a 0.35 full-screen wash; the guide allows 0.25 at most),
## with a slow, shallow breath. By day the dark red barely shows on the grey
## world, so day is punched up and night kept low (EdgeFog / HUD review,
## 3c8c573): peak alpha, colour and pulse depth all lerp by darkness.
const CRITICAL_PEAK_DAY := 0.24
const CRITICAL_PEAK_NIGHT := 0.16
const CRITICAL_COLOR_DAY := Color(0.78, 0.10, 0.08)   # #C71A14
const CRITICAL_COLOR_NIGHT := Color(0.40, 0.00, 0.00)
const CRITICAL_PULSE_HZ := 0.4
## How far the pulse dips: 0.35 means it breathes between 65% and 100%.
const CRITICAL_PULSE_DEPTH_DAY := 0.35
const CRITICAL_PULSE_DEPTH_NIGHT := 0.25

@onready var hunger_bar: ProgressBar = $StatsPanel/VBox/Bars/HungerBar
@onready var thirst_bar: ProgressBar = $StatsPanel/VBox/Bars/ThirstBar
@onready var fatigue_bar: ProgressBar = $StatsPanel/VBox/Bars/FatigueBar
@onready var health_bar: ProgressBar = $StatsPanel/VBox/Bars/HealthBar
@onready var time_label: Label = $StatsPanel/VBox/TimeLabel
@onready var critical_overlay: ColorRect = $CriticalOverlay
@onready var journal_box: VBoxContainer = $JournalMargin/JournalPanel/JournalBox
@onready var injury_label: Label = $StatsPanel/VBox/InjuryLabel
@onready var inventory_grid: GridContainer = $InventoryPanel/VBox/InventoryGrid
@onready var weight_label: Label = $InventoryPanel/VBox/WeightLabel
@onready var action_bar: PanelContainer = $ActionBar
@onready var loot_window: PanelContainer = $LootWindow
@onready var character_screen: PanelContainer = $CharacterScreen
@onready var procedure_panel: PanelContainer = $ProcedurePanel

const OVERWEIGHT_COLOR := Color(1.0, 0.7, 0.25)

var _inventory: Inventory
var _action_runner: ActionRunner
var _was_overweight := false
var _last_stages: Array = []
var _injuries: InjuryState
var _illness: IllnessState

## The world greys as hope falls below HopeState's first stage floor, up to
## this much; the vignette closes in through the bottom stage.
const MAX_DESATURATION := 0.7
const OVERLAY_EASE := 0.5

## Base grade by time of day (Visual Style Guide v1, P0 #3), blended by
## TimeManager.get_darkness(). Day: warm-grey overcast with some colour left
## for hope to drain; night: less desaturated, blue lift, no white cap.
const DAY_GRADE := {
	"base_desat": 0.35, "lift": Vector3(0.028, 0.026, 0.022), "cap": 0.88, "vignette_base": 0.18,
}
const NIGHT_GRADE := {
	"base_desat": 0.20, "lift": Vector3(0.020, 0.032, 0.060), "cap": 1.0, "vignette_base": 0.30,
}

var _hope: HopeState
var _hope_overlay: ColorRect

## Journal feed (style guide): at most three rendered lines on a backdrop
## -- a message that wraps onto two lines counts as two, so the feed never
## reads as more than three entries. The oldest fades to JOURNAL_MIN_ALPHA.
## Size is the theme's JournalFeed font (14 px today) so an art pass can
## change it in one place.
const MAX_JOURNAL_LINES := 3
const JOURNAL_MIN_ALPHA := 0.65
## Wrap width, in px: wide enough that the longest common line (280.5 px,
## "You remember what it was like to look forward to things.") stays on one.
const JOURNAL_LINE_WIDTH := 286.0
## The panel: 300 wide (286 + padding + border), 56 tall (3 x 16 px lines +
## padding + border), a hard maximum -- hud.tscn clips JournalMargin to it.
const JOURNAL_PANEL_SIZE := Vector2(300, 56)

## The pause button (mockup: 26 px, top right, dark with two grey bars). The
## stats panel is top left and the journal bottom left, so it overlaps
## neither; the loot window drops 30 px to leave it clear.
const PAUSE_BUTTON_SIZE := 26.0
const PAUSE_BUTTON_MARGIN := 4.0
const PAUSE_BAR_COLOR := Color("6E6A60")
var pause_button: Button

func _build_pause_button() -> void:
	pause_button = Button.new()
	pause_button.name = "PauseButton"
	# Clicks only: Space and Enter keep their game meanings, Esc is the key.
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.tooltip_text = "Pause (Esc)"
	pause_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_button.offset_right = -PAUSE_BUTTON_MARGIN
	pause_button.offset_left = -PAUSE_BUTTON_MARGIN - PAUSE_BUTTON_SIZE
	pause_button.offset_top = PAUSE_BUTTON_MARGIN
	pause_button.offset_bottom = PAUSE_BUTTON_MARGIN + PAUSE_BUTTON_SIZE
	pause_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.043, 0.055, 0.067, 0.92 if state == "normal" else 1.0)
		sb.set_corner_radius_all(2)
		if state != "normal":
			sb.set_border_width_all(1)
			sb.border_color = Color("D9B56C")
		pause_button.add_theme_stylebox_override(state, sb)
	for x in [8.0, 15.0]:
		var bar := ColorRect.new()
		bar.color = PAUSE_BAR_COLOR
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.position = Vector2(x, 7.0)
		bar.size = Vector2(3.0, 12.0)
		pause_button.add_child(bar)
	pause_button.pressed.connect(_on_pause_pressed)
	add_child(pause_button)

func _on_pause_pressed() -> void:
	var menu := get_tree().get_first_node_in_group("pause_menu")
	if menu != null:
		menu.open()

func _ready() -> void:
	add_to_group("hud")
	_build_pause_button()
	var edges := ShaderMaterial.new()
	edges.shader = load("res://assets/shaders/critical_edges.gdshader")
	critical_overlay.material = edges
	_hope_overlay = ColorRect.new()
	_hope_overlay.name = "HopeOverlay"
	_hope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = load("res://assets/shaders/hope_overlay.gdshader")
	_hope_overlay.material = material
	add_child(_hope_overlay)
	move_child(_hope_overlay, 0)
	_update_grade()
	TimeManager.time_changed.connect(_on_time_changed)
	Notifier.message.connect(_on_message)
	var stage_timer := Timer.new()
	stage_timer.wait_time = 1.0
	stage_timer.autostart = true
	stage_timer.timeout.connect(_check_stages)
	add_child(stage_timer)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_character_screen") and not procedure_panel.visible:
		character_screen.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and not procedure_panel.visible:
		if _action_runner != null and _action_runner.is_active:
			_action_runner.stop()
			get_viewport().set_input_as_handled()
		elif loot_window.visible:
			loot_window.close()
			get_viewport().set_input_as_handled()

func _on_message(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = "JournalFeed"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = JOURNAL_LINE_WIDTH
	journal_box.add_child(label)
	journal_box.get_parent().visible = true
	# Drop the oldest messages until what's rendered fits; the newest always
	# stays, even if it wraps.
	while journal_box.get_child_count() > 1 and journal_rendered_lines() > MAX_JOURNAL_LINES:
		var oldest := journal_box.get_child(0)
		journal_box.remove_child(oldest)
		oldest.queue_free()
	_refresh_journal_fade()

## How many lines a feed label renders at JOURNAL_LINE_WIDTH.
func journal_rows_of(label: Label) -> int:
	var font := label.get_theme_font("font")
	var size := label.get_theme_font_size("font_size")
	var height := font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, JOURNAL_LINE_WIDTH, size).y
	return maxi(roundi(height / font.get_height(size)), 1)

## Rendered lines in the feed right now (wrapped messages count per line).
func journal_rendered_lines() -> int:
	var rows := 0
	for label in journal_box.get_children():
		rows += journal_rows_of(label)
	return rows

func _refresh_journal_fade() -> void:
	var lines := journal_box.get_children()
	var count := lines.size()
	for i in count:
		var fade: float = float(i + 1) / float(count)
		lines[i].modulate = Color(1.0, 1.0, 1.0, lerp(JOURNAL_MIN_ALPHA, 1.0, fade))

func bind_player(player: Player) -> void:
	var stats: SurvivalStats = player.survival_stats
	stats.stat_changed.connect(_on_stat_changed)
	hunger_bar.value = stats.hunger
	thirst_bar.value = stats.thirst
	fatigue_bar.value = stats.fatigue
	health_bar.value = stats.health
	_injuries = player.injury_state
	_illness = player.illness_state
	_hope = player.hope_state
	_update_hope_overlay(1.0)
	_injuries.injuries_changed.connect(_update_condition_label)
	_illness.illness_changed.connect(_update_condition_label)
	_update_condition_label()
	_update_critical_overlay()
	bind_inventory(player.inventory)
	character_screen.bind(player)
	var runner: ProcedureRunner = player.procedure_runner
	procedure_panel.bind(runner)
	# Both panels sit centered; a procedure started from the inventory grid
	# would otherwise open underneath an open body screen.
	runner.procedure_started.connect(func(_item, _steps): character_screen.visible = false)
	_action_runner = player.action_runner
	action_bar.bind(_action_runner)
	loot_window.bind(player)

func bind_inventory(inventory: Inventory) -> void:
	_inventory = inventory
	inventory.inventory_changed.connect(_on_inventory_changed)
	_on_inventory_changed(inventory.slots)

func _on_inventory_changed(slots: Array) -> void:
	for child in inventory_grid.get_children():
		inventory_grid.remove_child(child)
		child.queue_free()
	_last_stages.clear()
	for i in slots.size():
		inventory_grid.add_child(_make_slot(slots[i], i))
		_last_stages.append(_inventory.get_stage(i))
	_update_weight()

func _update_weight() -> void:
	var overweight := _inventory.is_overweight()
	weight_label.text = "%.1f / %.0f kg" % [_inventory.get_total_weight(), Inventory.CARRY_LIMIT]
	if overweight:
		weight_label.add_theme_color_override("font_color", OVERWEIGHT_COLOR)
	else:
		weight_label.remove_theme_color_override("font_color")
	if overweight and not _was_overweight:
		Notifier.send("Your load is heavy. You're slowing down.")
	_was_overweight = overweight

func _make_slot(slot, index: int) -> Button:
	var button := ItemSlot.make(slot, _inventory.get_stage(index))
	if slot != null:
		button.pressed.connect(_on_slot_pressed.bind(index))
	return button

## Food goes off while it sits in your bag; redraw when a stage changes.
func _check_stages() -> void:
	if _inventory == null:
		return
	var stages: Array = []
	for i in _inventory.slots.size():
		stages.append(_inventory.get_stage(i))
	if stages != _last_stages:
		_on_inventory_changed(_inventory.slots)

func _on_slot_pressed(slot_index: int) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	if loot_window.visible:
		loot_window.store_from_slot(slot_index)
	else:
		_inventory.use_item(slot_index, player)

func _update_condition_label() -> void:
	var injured := _injuries.has_any_injury()
	var ill := _illness.is_ill()
	injury_label.visible = injured or ill
	if injured and ill:
		injury_label.text = "Injured and ill — press C"
	elif ill:
		injury_label.text = "Ill — press C"
	else:
		injury_label.text = "Injured — press C"

func _on_stat_changed(stat_name: String, value: float) -> void:
	match stat_name:
		"hunger":
			hunger_bar.value = value
		"thirst":
			thirst_bar.value = value
		"fatigue":
			fatigue_bar.value = value
		"health":
			health_bar.value = value
	_update_critical_overlay()

func _on_time_changed(time_of_day: float, day: int) -> void:
	var hour := int(time_of_day)
	var minute := int((time_of_day - hour) * 60.0)
	time_label.text = "Day %d — %02d:%02d" % [day, hour, minute]
	_update_grade()

func _update_critical_overlay() -> void:
	var worst: float = min(min(hunger_bar.value, thirst_bar.value), min(fatigue_bar.value, health_bar.value))
	_update_stat_icons()
	_critical_level = 0.0
	if worst < CRITICAL_THRESHOLD:
		_critical_level = clamp(1.0 - (worst / CRITICAL_THRESHOLD), 0.0, 1.0)
	_apply_critical_alpha()

## Stat glyphs (style guide P1): 9x9, the bar's colour; a stat below
## CRITICAL_THRESHOLD swaps to the danger-red variant.
const STAT_ICONS := {
	"Hunger": "food", "Thirst": "water", "Fatigue": "energy", "Health": "health",
}

func _update_stat_icons() -> void:
	var bars := {"Hunger": hunger_bar, "Thirst": thirst_bar, "Fatigue": fatigue_bar, "Health": health_bar}
	for stat in STAT_ICONS:
		var icon := get_node("StatsPanel/VBox/Bars/%sIcon" % stat) as TextureRect
		var critical: bool = bars[stat].value < CRITICAL_THRESHOLD
		var path := "res://assets/sprites/ui/hud_%s%s.png" % [STAT_ICONS[stat], "_critical" if critical else ""]
		if icon.texture == null or icon.texture.resource_path != path:
			icon.texture = load(path)

## 0..1: how far below CRITICAL_THRESHOLD the worst stat is.
var _critical_level := 0.0
## Hidden while the collapse / death screen plays (it's not a warning then).
var _end_screen_active := false

## The warning's colour (alpha included) at this level, this many seconds
## into the pulse, at this darkness (0 day .. 1 night).
static func critical_color_at(level: float, seconds: float, darkness: float) -> Color:
	var peak := lerpf(CRITICAL_PEAK_DAY, CRITICAL_PEAK_NIGHT, darkness)
	var depth := lerpf(CRITICAL_PULSE_DEPTH_DAY, CRITICAL_PULSE_DEPTH_NIGHT, darkness)
	var breath := 0.5 * (1.0 + sin(TAU * CRITICAL_PULSE_HZ * seconds))
	var color := CRITICAL_COLOR_DAY.lerp(CRITICAL_COLOR_NIGHT, darkness)
	color.a = clampf(level, 0.0, 1.0) * peak * (1.0 - depth * breath)
	return color

static func critical_alpha_at(level: float, seconds: float, darkness: float) -> float:
	return critical_color_at(level, seconds, darkness).a

func _apply_critical_alpha() -> void:
	critical_overlay.visible = _critical_level > 0.0 and not _end_screen_active
	critical_overlay.color = critical_color_at(_critical_level, Time.get_ticks_msec() / 1000.0, TimeManager.get_darkness())

func set_end_screen_active(on: bool) -> void:
	_end_screen_active = on
	_apply_critical_alpha()

func _process(delta: float) -> void:
	_update_hope_overlay(minf(delta * OVERLAY_EASE, 1.0))
	if _critical_level > 0.0:
		_apply_critical_alpha()

## Blends the base grade between day and night values.
func _update_grade() -> void:
	var darkness := TimeManager.get_darkness()
	var material := _hope_overlay.material as ShaderMaterial
	for key in DAY_GRADE:
		var day_value = DAY_GRADE[key]
		var night_value = NIGHT_GRADE[key]
		if day_value is Vector3:
			material.set_shader_parameter(key, (day_value as Vector3).lerp(night_value, darkness))
		else:
			material.set_shader_parameter(key, lerpf(day_value, night_value, darkness))

func get_base_desaturation() -> float:
	return _shader_float("base_desat")

## Eases the greying toward where hope is now.
func _update_hope_overlay(weight: float) -> void:
	if _hope == null or _overlay_override:
		return
	var top: float = HopeState.STAGE_FLOORS[0]
	var bottom: float = HopeState.STAGE_FLOORS[2]
	var desat := clampf((top - _hope.hope) / top, 0.0, 1.0) * MAX_DESATURATION
	var vig := clampf((bottom - _hope.hope) / bottom, 0.0, 1.0)
	var material := _hope_overlay.material as ShaderMaterial
	material.set_shader_parameter("desaturation", lerpf(_shader_float("desaturation"), desat, weight))
	material.set_shader_parameter("vignette", lerpf(_shader_float("vignette"), vig, weight))

## Unset shader parameters read back as null.
func _shader_float(param: String) -> float:
	var value: Variant = (_hope_overlay.material as ShaderMaterial).get_shader_parameter(param)
	return 0.0 if value == null else float(value)

## The end screen drives the greying itself while a death plays.
var _overlay_override := false

func set_overlay_override(on: bool) -> void:
	_overlay_override = on

func set_overlay(desaturation: float, vignette: float) -> void:
	var material := _hope_overlay.material as ShaderMaterial
	material.set_shader_parameter("desaturation", desaturation)
	material.set_shader_parameter("vignette", vignette)

## Dims every HUD panel (not the grade overlay) during a death.
func set_presentation_alpha(alpha: float) -> void:
	for child in get_children():
		if child is CanvasItem and child != _hope_overlay:
			(child as CanvasItem).modulate.a = alpha

func get_hope_desaturation() -> float:
	return _shader_float("desaturation")
