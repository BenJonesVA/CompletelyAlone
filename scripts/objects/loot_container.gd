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

var searched := false
## [{"item": ItemData, "count": int}, ...]
var contents: Array = []

func _ready() -> void:
	add_to_group("saveable")

func interact(player: Node) -> void:
	if searched:
		_open_window(player)
		return
	player.get_node("ActionRunner").start("Searching the %s" % container_name, search_seconds,
			_on_search_done.bind(player))

func _on_search_done(player: Node) -> void:
	searched = true
	contents = loot_table.roll() if loot_table != null else []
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
	var leftover := inventory.add_count(entry["item"], entry["count"])
	var moved: int = entry["count"] - leftover
	if leftover <= 0:
		contents.remove_at(index)
	else:
		entry["count"] = leftover
	if moved > 0:
		contents_changed.emit(contents)
	return moved

## Puts count of item in. Returns how many didn't fit.
func store(item: ItemData, count: int) -> int:
	for entry in contents:
		if entry["item"] == item:
			entry["count"] += count
			contents_changed.emit(contents)
			return 0
	if contents.size() >= capacity:
		return count
	contents.append({"item": item, "count": count})
	contents_changed.emit(contents)
	return 0

func get_save_data() -> Dictionary:
	var saved: Array = []
	for entry in contents:
		saved.append({"path": entry["item"].resource_path, "count": entry["count"]})
	return {"searched": searched, "contents": saved}

func apply_save_data(data: Dictionary) -> void:
	searched = bool(data.get("searched", false))
	contents = []
	for entry in data.get("contents", []):
		var path: String = entry["path"]
		if not ResourceLoader.exists(path):
			push_warning("LootContainer: dropping missing item %s from save." % path)
			continue
		contents.append({"item": load(path), "count": int(entry["count"])})
	contents_changed.emit(contents)
