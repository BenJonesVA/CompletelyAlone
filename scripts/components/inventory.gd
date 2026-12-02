extends Node
class_name Inventory

signal inventory_changed(slots: Array)

const SLOT_COUNT := 12
## Kilograms you can carry at full speed. Past it you slow down linearly,
## bottoming out at MIN_SPEED_MULTIPLIER at twice the limit.
const CARRY_LIMIT := 8.0
const MIN_SPEED_MULTIPLIER := 0.35
## Rotten food needs a second click within this many msec to eat.
const ROTTEN_CONFIRM_MSEC := 3000

## Each slot is null or {"item", "count"}; perishable food also carries
## "age"/"since" (see Freshness). The bag ages food at rate 1.0.
var slots: Array = []
var _rotten_warned_slot := -1
var _rotten_warned_at := 0

func _ready() -> void:
	slots.resize(SLOT_COUNT)
	add_to_group("saveable")

## True if all of them fit. Whatever fits is added either way.
func add_item(item: ItemData, count: int = 1, age: float = 0.0) -> bool:
	return add_count(item, count, age) == 0

## Adds as many as fit and returns how many didn't. age is how old
## perishable food already is. It only stacks with food at the same stage
## (fresh with fresh), and a mixed stack takes the older age.
func add_count(item: ItemData, count: int, age: float = 0.0) -> int:
	var remaining := count
	var incoming_stage := Freshness.stage_for_age(item, age)
	for i in SLOT_COUNT:
		if remaining <= 0:
			break
		var slot = slots[i]
		if slot != null and slot["item"] == item and slot["count"] < item.max_stack \
				and Freshness.stage(slot) == incoming_stage:
			var room: int = item.max_stack - slot["count"]
			var added: int = min(room, remaining)
			Freshness.set_age(slot, maxf(Freshness.current_age(slot), age))
			slot["count"] += added
			remaining -= added
	for i in SLOT_COUNT:
		if remaining <= 0:
			break
		if slots[i] == null:
			var added: int = min(item.max_stack, remaining)
			slots[i] = {"item": item, "count": added}
			Freshness.set_age(slots[i], age)
			remaining -= added
	if remaining != count:
		inventory_changed.emit(slots)
		Audio.play("pickup")
	return remaining

## Removes up to count from a slot (storing it somewhere else).
func remove_from_slot(slot_index: int, count: int) -> void:
	var slot = slots[slot_index]
	if slot == null or count <= 0:
		return
	slot["count"] -= count
	if slot["count"] <= 0:
		slots[slot_index] = null
	inventory_changed.emit(slots)

func has_item(item: ItemData) -> bool:
	for slot in slots:
		if slot != null and slot["item"] == item:
			return true
	return false

## Takes one of item out of the bag. Returns the Freshness stage of the one
## taken, or -1 if there was none.
func take_one(item: ItemData) -> int:
	for i in SLOT_COUNT:
		var slot = slots[i]
		if slot != null and slot["item"] == item:
			var stage := Freshness.stage(slot)
			remove_from_slot(i, 1)
			return stage
	return -1

func get_total_weight() -> float:
	var total := 0.0
	for slot in slots:
		if slot != null:
			total += slot["item"].weight * slot["count"]
	return total

func is_overweight() -> bool:
	return get_total_weight() > CARRY_LIMIT

func get_speed_multiplier() -> float:
	var over := get_total_weight() - CARRY_LIMIT
	if over <= 0.0:
		return 1.0
	return maxf(MIN_SPEED_MULTIPLIER, 1.0 - (over / CARRY_LIMIT) * (1.0 - MIN_SPEED_MULTIPLIER))

func use_item(slot_index: int, player: Player) -> void:
	var slot = slots[slot_index]
	if slot == null:
		return
	var item: ItemData = slot["item"]
	var runner: ProcedureRunner = player.procedure_runner
	if player.is_busy():
		Notifier.send("Your hands are busy.")
		return
	if not item.get_procedure_steps().is_empty():
		runner.start_procedure(item, slot_index, self, player)
		return
	var stage := Freshness.stage(slot)
	if stage == Freshness.Stage.ROTTEN and not _rotten_confirmed(slot_index):
		Notifier.send("The %s smells foul. Click again to eat it anyway." % item.display_name.to_lower())
		return
	if item.use(player, stage):
		slot["count"] -= 1
		if slot["count"] <= 0:
			slots[slot_index] = null
	inventory_changed.emit(slots)

func get_stage(slot_index: int) -> int:
	var slot = slots[slot_index]
	return Freshness.stage(slot) if slot != null else Freshness.Stage.FRESH

func get_age(slot_index: int) -> float:
	var slot = slots[slot_index]
	return Freshness.current_age(slot) if slot != null else 0.0

func _rotten_confirmed(slot_index: int) -> bool:
	var now := Time.get_ticks_msec()
	if _rotten_warned_slot == slot_index and now - _rotten_warned_at <= ROTTEN_CONFIRM_MSEC:
		_rotten_warned_slot = -1
		return true
	_rotten_warned_slot = slot_index
	_rotten_warned_at = now
	return false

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
			saved_slots.append(Freshness.save_fields(slot, {"path": slot["item"].resource_path, "count": slot["count"]}))
		else:
			saved_slots.append(null)
	return {"slots": saved_slots}

func apply_save_data(data: Dictionary) -> void:
	var saved_slots := SaveUtil.get_array(data, "slots")
	slots.resize(SLOT_COUNT)
	for i in SLOT_COUNT:
		slots[i] = null
		if i >= saved_slots.size() or saved_slots[i] == null:
			continue
		var entry := SaveUtil.as_dict(saved_slots[i], "Inventory")
		if entry.is_empty():
			continue
		# Null for an item removed from the game since this save was written.
		var item := SaveUtil.load_resource(entry.get("path"), func(r): return r is ItemData, "Inventory") as ItemData
		var count := SaveUtil.get_int(entry, "count", 0)
		if item == null or count <= 0:
			continue
		slots[i] = Freshness.load_fields(entry, {"item": item, "count": count})
	inventory_changed.emit(slots)
