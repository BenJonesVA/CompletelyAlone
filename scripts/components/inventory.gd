extends Node
class_name Inventory

signal inventory_changed(slots: Array)

const SLOT_COUNT := 12

var slots: Array = []

func _ready() -> void:
	slots.resize(SLOT_COUNT)
	add_to_group("saveable")

func add_item(item: ItemData, count: int = 1) -> bool:
	var remaining := count
	for i in SLOT_COUNT:
		if remaining <= 0:
			break
		var slot = slots[i]
		if slot != null and slot["item"] == item and slot["count"] < item.max_stack:
			var room: int = item.max_stack - slot["count"]
			var added: int = min(room, remaining)
			slot["count"] += added
			remaining -= added
	for i in SLOT_COUNT:
		if remaining <= 0:
			break
		if slots[i] == null:
			var added: int = min(item.max_stack, remaining)
			slots[i] = {"item": item, "count": added}
			remaining -= added
	inventory_changed.emit(slots)
	return remaining <= 0

func use_item(slot_index: int, player: Node) -> void:
	var slot = slots[slot_index]
	if slot == null:
		return
	var item: ItemData = slot["item"]
	var runner: ProcedureRunner = player.get_node("ProcedureRunner")
	if runner.is_active:
		Notifier.send("Your hands are busy treating yourself.")
		return
	if not item.get_procedure_steps().is_empty():
		runner.start_procedure(item, slot_index, self, player)
		return
	if item.use(player):
		slot["count"] -= 1
		if slot["count"] <= 0:
			slots[slot_index] = null
	inventory_changed.emit(slots)

## Removes one of item from slot_index -- used by ProcedureRunner, which only
## learns whether an item was spent once a procedure finishes.
func consume_slot(slot_index: int, item: ItemData) -> void:
	var slot = slots[slot_index]
	if slot == null or slot["item"] != item:
		return
	slot["count"] -= 1
	if slot["count"] <= 0:
		slots[slot_index] = null
	inventory_changed.emit(slots)

func get_save_data() -> Dictionary:
	var saved_slots: Array = []
	for slot in slots:
		if slot != null:
			saved_slots.append({"path": slot["item"].resource_path, "count": slot["count"]})
		else:
			saved_slots.append(null)
	return {"slots": saved_slots}

func apply_save_data(data: Dictionary) -> void:
	var saved_slots: Array = data.get("slots", [])
	slots.resize(SLOT_COUNT)
	for i in SLOT_COUNT:
		if i < saved_slots.size() and saved_slots[i] != null:
			var entry: Dictionary = saved_slots[i]
			var item: ItemData = load(entry["path"]) if ResourceLoader.exists(entry["path"]) else null
			if item == null:
				# An item removed from the game since this save was written.
				push_warning("Inventory: dropping missing item %s from save." % entry["path"])
				slots[i] = null
			else:
				slots[i] = {"item": item, "count": int(entry["count"])}
		else:
			slots[i] = null
	inventory_changed.emit(slots)
