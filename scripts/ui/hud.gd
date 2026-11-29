extends CanvasLayer

const CRITICAL_THRESHOLD := 15.0
const MAX_OVERLAY_ALPHA := 0.35

@onready var hunger_bar: ProgressBar = $StatsPanel/VBox/Bars/HungerBar
@onready var thirst_bar: ProgressBar = $StatsPanel/VBox/Bars/ThirstBar
@onready var fatigue_bar: ProgressBar = $StatsPanel/VBox/Bars/FatigueBar
@onready var health_bar: ProgressBar = $StatsPanel/VBox/Bars/HealthBar
@onready var time_label: Label = $StatsPanel/VBox/TimeLabel
@onready var critical_overlay: ColorRect = $CriticalOverlay
@onready var journal_box: VBoxContainer = $JournalMargin/JournalBox
@onready var injury_label: Label = $StatsPanel/VBox/InjuryLabel
@onready var inventory_grid: GridContainer = $InventoryPanel/VBox/InventoryGrid
@onready var weight_label: Label = $InventoryPanel/VBox/WeightLabel
@onready var action_bar: PanelContainer = $ActionBar
@onready var loot_window: PanelContainer = $LootWindow
@onready var character_screen: PanelContainer = $CharacterScreen
@onready var procedure_panel: PanelContainer = $ProcedurePanel

const SLOT_SIZE := Vector2(22, 22)

const OVERWEIGHT_COLOR := Color(1.0, 0.7, 0.25)

var _inventory: Inventory
var _action_runner: ActionRunner
var _was_overweight := false

const MAX_JOURNAL_LINES := 5
const JOURNAL_MIN_ALPHA := 0.35

func _ready() -> void:
	TimeManager.time_changed.connect(_on_time_changed)
	Notifier.message.connect(_on_message)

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
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 230
	label.add_theme_font_size_override("font_size", 7)
	journal_box.add_child(label)
	while journal_box.get_child_count() > MAX_JOURNAL_LINES:
		var oldest := journal_box.get_child(0)
		journal_box.remove_child(oldest)
		oldest.queue_free()
	_refresh_journal_fade()

func _refresh_journal_fade() -> void:
	var lines := journal_box.get_children()
	var count := lines.size()
	for i in count:
		var fade: float = float(i + 1) / float(count)
		lines[i].modulate = Color(1.0, 1.0, 1.0, lerp(JOURNAL_MIN_ALPHA, 1.0, fade))

func bind_player(player: Node) -> void:
	var stats: SurvivalStats = player.get_node("SurvivalStats")
	stats.stat_changed.connect(_on_stat_changed)
	hunger_bar.value = stats.hunger
	thirst_bar.value = stats.thirst
	fatigue_bar.value = stats.fatigue
	health_bar.value = stats.health
	var injuries: InjuryState = player.get_node("InjuryState")
	injuries.injuries_changed.connect(_on_injuries_changed.bind(injuries))
	_on_injuries_changed(injuries)
	_update_critical_overlay()
	bind_inventory(player.get_node("Inventory"))
	character_screen.bind(player)
	var runner: ProcedureRunner = player.get_node("ProcedureRunner")
	procedure_panel.bind(runner)
	# Both panels sit centered; a procedure started from the inventory grid
	# would otherwise open underneath an open body screen.
	runner.procedure_started.connect(func(_item, _steps): character_screen.visible = false)
	_action_runner = player.get_node("ActionRunner")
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
	for i in slots.size():
		inventory_grid.add_child(_make_slot(slots[i], i))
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
	var button := Button.new()
	button.custom_minimum_size = SLOT_SIZE
	button.focus_mode = Control.FOCUS_NONE
	if slot == null:
		button.disabled = true
		return button
	var item: ItemData = slot["item"]
	button.tooltip_text = "%s x%d  (%.2f kg each)" % [item.display_name, slot["count"], item.weight]
	button.pressed.connect(_on_slot_pressed.bind(index))
	if item.icon != null:
		button.icon = item.icon
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.expand_icon = false
	else:
		button.text = item.display_name.substr(0, 2)
	if slot["count"] > 1:
		var count := Label.new()
		count.text = str(slot["count"])
		count.add_theme_font_size_override("font_size", 6)
		count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		count.grow_vertical = Control.GROW_DIRECTION_BEGIN
		count.offset_right = -1
		count.offset_bottom = 1
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(count)
	return button

func _on_slot_pressed(slot_index: int) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	if loot_window.visible:
		loot_window.store_from_slot(slot_index)
	else:
		_inventory.use_item(slot_index, player)

func _on_injuries_changed(injuries: Node) -> void:
	injury_label.visible = injuries.has_any_injury()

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

func _update_critical_overlay() -> void:
	var worst: float = min(min(hunger_bar.value, thirst_bar.value), min(fatigue_bar.value, health_bar.value))
	var t := 0.0
	if worst < CRITICAL_THRESHOLD:
		t = clamp(1.0 - (worst / CRITICAL_THRESHOLD), 0.0, 1.0)
	var color := critical_overlay.color
	color.a = t * MAX_OVERLAY_ALPHA
	critical_overlay.color = color
