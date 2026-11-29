extends CanvasLayer

const CRITICAL_THRESHOLD := 15.0
const MAX_OVERLAY_ALPHA := 0.35

@onready var hunger_bar: ProgressBar = $Margin/VBox/HungerBar
@onready var thirst_bar: ProgressBar = $Margin/VBox/ThirstBar
@onready var fatigue_bar: ProgressBar = $Margin/VBox/FatigueBar
@onready var health_bar: ProgressBar = $Margin/VBox/HealthBar
@onready var time_label: Label = $Margin/VBox/TimeLabel
@onready var critical_overlay: ColorRect = $CriticalOverlay
@onready var journal_box: VBoxContainer = $JournalMargin/JournalBox
@onready var injury_label: Label = $Margin/VBox/InjuryLabel
@onready var inventory_grid: GridContainer = $InventoryPanel/InventoryGrid
@onready var character_screen: PanelContainer = $CharacterScreen
@onready var procedure_panel: PanelContainer = $ProcedurePanel

const SLOT_SIZE := Vector2(48, 36)

var _inventory: Inventory

const MAX_JOURNAL_LINES := 5
const JOURNAL_MIN_ALPHA := 0.35

func _ready() -> void:
	TimeManager.time_changed.connect(_on_time_changed)
	Notifier.message.connect(_on_message)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_character_screen") and not procedure_panel.visible:
		character_screen.toggle()
		get_viewport().set_input_as_handled()

func _on_message(text: String) -> void:
	var label := Label.new()
	label.text = text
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

func bind_inventory(inventory: Inventory) -> void:
	_inventory = inventory
	inventory.inventory_changed.connect(_on_inventory_changed)
	_on_inventory_changed(inventory.slots)

func _on_inventory_changed(slots: Array) -> void:
	for child in inventory_grid.get_children():
		child.queue_free()
	for i in slots.size():
		var slot = slots[i]
		var button := Button.new()
		button.custom_minimum_size = SLOT_SIZE
		button.clip_text = true
		if slot == null:
			button.text = "-"
			button.disabled = true
		else:
			var item_name: String = slot["item"].display_name
			button.text = "%s\n%d" % [item_name.substr(0, 3), slot["count"]]
			button.tooltip_text = "%s x%d" % [item_name, slot["count"]]
			button.pressed.connect(_on_slot_pressed.bind(i))
		inventory_grid.add_child(button)

func _on_slot_pressed(slot_index: int) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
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
