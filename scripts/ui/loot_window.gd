extends PanelContainer

## Two-way transfer with a LootContainer. Click something in it to take it;
## while this is open, clicking your own inventory slot stores that stack in
## the container instead of using it (hud.gd routes those clicks here).
## Closes on Esc or when you walk out of reach.

const SLOT_SIZE := Vector2(22, 22)

@onready var title_label: Label = $VBox/Title
@onready var grid: GridContainer = $VBox/Grid
@onready var empty_label: Label = $VBox/Empty
@onready var take_all_button: Button = $VBox/Buttons/TakeAll
@onready var close_button: Button = $VBox/Buttons/Close

var _container: LootContainer
var _player: Node2D
var _inventory: Inventory

func _ready() -> void:
	visible = false
	add_to_group("loot_window")
	take_all_button.pressed.connect(take_all)
	close_button.pressed.connect(close)

func bind(player: Node2D) -> void:
	_player = player
	_inventory = player.get_node("Inventory")
	(player.get_node("SurvivalStats") as SurvivalStats).knocked_out.connect(close)

func open(container: LootContainer, player: Node2D) -> void:
	if _player == null:
		bind(player)
	_disconnect()
	_container = container
	_container.contents_changed.connect(_refresh)
	title_label.text = _container.container_name.capitalize()
	_refresh(_container.contents)
	visible = true

func close() -> void:
	_disconnect()
	_container = null
	visible = false

func _disconnect() -> void:
	if is_instance_valid(_container) and _container.contents_changed.is_connected(_refresh):
		_container.contents_changed.disconnect(_refresh)

func _process(_delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(_container) or not _container.is_in_range(_player):
		close()

func _refresh(contents: Array) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	for i in contents.size():
		grid.add_child(_make_slot(contents[i], i))
	empty_label.visible = contents.is_empty()
	take_all_button.disabled = contents.is_empty()

func _make_slot(entry: Dictionary, index: int) -> Button:
	var item: ItemData = entry["item"]
	var button := Button.new()
	button.custom_minimum_size = SLOT_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = "%s x%d  (%.2f kg each)" % [item.display_name, entry["count"], item.weight]
	if item.icon != null:
		button.icon = item.icon
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		button.text = item.display_name.substr(0, 2)
	if entry["count"] > 1:
		var count := Label.new()
		count.text = str(entry["count"])
		count.add_theme_font_size_override("font_size", 6)
		count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		count.grow_vertical = Control.GROW_DIRECTION_BEGIN
		count.offset_right = -1
		count.offset_bottom = 1
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(count)
	button.pressed.connect(take.bind(index))
	return button

func take(index: int) -> void:
	if not is_instance_valid(_container) or index >= _container.contents.size():
		return
	var entry: Dictionary = _container.contents[index]
	var item: ItemData = entry["item"]
	var wanted: int = entry["count"]
	var moved := _container.take(index, _inventory)
	if moved <= 0:
		Notifier.send("You've no room left to carry that.")
	elif moved < wanted:
		Notifier.send("You take %d %s. No room for the rest." % [moved, item.display_name])
	else:
		Notifier.send("You take: %s%s." % [item.display_name, "" if moved == 1 else " x%d" % moved])

func take_all() -> void:
	if not is_instance_valid(_container):
		return
	var index := 0
	var full := false
	while index < _container.contents.size():
		var before: int = _container.contents[index]["count"]
		var moved := _container.take(index, _inventory)
		if moved < before:
			# Partly or not taken: it's still at this index, move past it.
			full = true
			index += 1
	if full:
		Notifier.send("You take what you can carry.")
	else:
		Notifier.send("You take everything.")

## Called by hud.gd when an inventory slot is clicked while this is open.
## The container is asked first, so nothing leaves your bag unless it fits.
func store_from_slot(slot_index: int) -> void:
	if not is_instance_valid(_container):
		return
	var slot = _inventory.slots[slot_index]
	if slot == null:
		return
	var item: ItemData = slot["item"]
	var count: int = slot["count"]
	var leftover := _container.store(item, count)
	if leftover >= count:
		Notifier.send("There's no more room in the %s." % _container.container_name)
		return
	_inventory.remove_from_slot(slot_index, count - leftover)
	Notifier.send("You leave the %s in the %s." % [item.display_name.to_lower(), _container.container_name])
