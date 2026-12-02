extends "res://scripts/interactable.gd"
class_name LootContainer

## A cupboard, wardrobe, fridge or doormat. The first search takes real time
## (rooted, interruptible -- see ActionRunner) and rolls loot_table once;
## from then on its contents are fixed and saved. It also works as storage:
## anything you put in stays there.

signal contents_changed(contents: Array)

## Lower case, used in messages: "the kitchen cupboard".
@export var container_name := "cupboard"
@export var loot_table: LootTable
@export var search_seconds := 4.0
## How many different stacks it can hold.
@export var capacity := 8
## How fast perishable food ages in here: 1.0 normally, less in a fridge
## that still has power. The neighbours' fridges died with the grid.
@export var spoil_rate := 1.0
## Fresh food found here has already been sitting this long (in-game
## hours) -- the end came days ago.
@export var start_age_min_hours := 48.0
@export var start_age_max_hours := 120.0

var searched := false
## [{"item": ItemData, "count": int}, ...]; perishable entries also carry
## "age"/"since" (see Freshness).
var contents: Array = []

func _ready() -> void:
	add_to_group("saveable")

func interact(player: Node) -> void:
	if searched:
		_open_window(player)
		return
	player.get_node("ActionRunner").start("Searching the %s" % container_name, search_seconds,
			_on_search_done.bind(player), true)

func _on_search_done(player: Node) -> void:
	searched = true
	var hope: HopeState = player.get_node_or_null("HopeState")
	if hope != null:
		hope.note_activity("search")
	contents = loot_table.roll() if loot_table != null else []
	for entry in contents:
		Freshness.set_age(entry, randf_range(start_age_min_hours, start_age_max_hours))
	if contents.is_empty():
		Notifier.send("You search the %s. Nothing useful." % container_name)
	contents_changed.emit(contents)
	_open_window(player)

func _open_window(player: Node) -> void:
	var window := get_tree().get_first_node_in_group("loot_window")
	if window != null:
		window.open(self, player)

## Moves the stack at index into inventory, as much as fits. Returns how
## many were moved.
func take(index: int, inventory: Inventory) -> int:
	if index < 0 or index >= contents.size():
		return 0
	var entry: Dictionary = contents[index]
	var age := Freshness.freeze(entry, spoil_rate)
	var leftover := inventory.add_count(entry["item"], entry["count"], age)
	var moved: int = entry["count"] - leftover
	if leftover <= 0:
		contents.remove_at(index)
	else:
		entry["count"] = leftover
	if moved > 0:
		contents_changed.emit(contents)
	return moved

## Puts count of item in, already age hours old. Returns how many didn't
## fit. Like the inventory, food only stacks with food at the same stage.
func store(item: ItemData, count: int, age: float = 0.0) -> int:
	var incoming_stage := Freshness.stage_for_age(item, age)
	for entry in contents:
		if entry["item"] == item and get_stage(entry) == incoming_stage:
			Freshness.set_age(entry, maxf(Freshness.current_age(entry, spoil_rate), age))
			entry["count"] += count
			contents_changed.emit(contents)
			return 0
	if contents.size() >= capacity:
		return count
	var entry := {"item": item, "count": count}
	Freshness.set_age(entry, age)
	contents.append(entry)
	contents_changed.emit(contents)
	return 0

func get_stage(entry: Dictionary) -> int:
	return Freshness.stage(entry, spoil_rate)

func get_save_data() -> Dictionary:
	var saved: Array = []
	for entry in contents:
		saved.append(Freshness.save_fields(entry, {"path": entry["item"].resource_path, "count": entry["count"]}))
	return {"searched": searched, "contents": saved}

func apply_save_data(data: Dictionary) -> void:
	searched = SaveUtil.get_bool(data, "searched", false)
	contents = []
	for value in SaveUtil.get_array(data, "contents"):
		var entry := SaveUtil.as_dict(value, "LootContainer")
		if entry.is_empty():
			continue
		var item := SaveUtil.load_resource(entry.get("path"), func(r): return r is ItemData, "LootContainer")
		var count := SaveUtil.get_int(entry, "count", 0)
		if item == null or count <= 0:
			continue
		contents.append(Freshness.load_fields(entry, {"item": item, "count": count}))
	contents_changed.emit(contents)
