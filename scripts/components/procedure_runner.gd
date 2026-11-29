extends Node
class_name ProcedureRunner

## Runs one multi-step treatment at a time, in real time. Each correct step
## takes the item's step_seconds to carry out, and the player is rooted while
## it's active (player.gd reads is_active). Outcomes:
## - a wrong step fails it and the item is used up (no skill roll),
## - all steps right -> the item's skill roll decides success; item used up,
## - getting hit, collapsing or choosing to stop cancels it; the item is kept.

signal procedure_started(item: ItemData, shuffled_steps: Array[String])
signal step_started(step: String)
signal step_result(step: String, correct: bool)
signal procedure_resolved(success: bool)
signal procedure_cancelled()

var is_active := false

var _item: TreatmentItem
var _slot_index := -1
var _inventory: Inventory
var _player: Node
var _progress := 0
var _current_step := ""
var _step_time_left := 0.0

func _ready() -> void:
	var stats: SurvivalStats = get_parent().get_node("SurvivalStats")
	stats.damaged.connect(_on_damaged)
	# Collapsing (e.g. bleeding out mid-treatment) ends it too, item kept --
	# otherwise the player would wake at home still rooted in place.
	stats.knocked_out.connect(cancel)

func start_procedure(item: TreatmentItem, slot_index: int, inventory: Inventory, player: Node) -> void:
	if is_active:
		return
	var reason := item.refusal_reason(player.get_node("InjuryState"))
	if reason != "":
		Notifier.send(reason)
		return
	_item = item
	_slot_index = slot_index
	_inventory = inventory
	_player = player
	_progress = 0
	_current_step = ""
	is_active = true
	var shuffled: Array[String] = []
	shuffled.assign(item.get_procedure_steps())
	shuffled.shuffle()
	procedure_started.emit(item, shuffled)

func is_step_in_progress() -> bool:
	return _current_step != ""

## 0..1 through the step currently being carried out.
func get_step_progress() -> float:
	if not is_step_in_progress() or _item.step_seconds <= 0.0:
		return 0.0
	return 1.0 - _step_time_left / _item.step_seconds

func submit_step(step: String) -> void:
	if not is_active or is_step_in_progress():
		return
	var expected: String = _item.get_procedure_steps()[_progress]
	if step != expected:
		step_result.emit(step, false)
		_player.get_node("Skills").gain_experience(TreatmentItem.SKILL_NAME, false)
		Notifier.send("Wrong order - the next step was: %s." % expected.to_lower())
		Notifier.send("The %s is wasted." % _item.display_name.to_lower())
		_finish(false)
		return
	_current_step = step
	_step_time_left = _item.step_seconds
	step_started.emit(step)
	if _step_time_left <= 0.0:
		_complete_current_step()

func _process(delta: float) -> void:
	if not is_active or not is_step_in_progress():
		return
	_step_time_left -= delta
	if _step_time_left <= 0.0:
		_complete_current_step()

func _complete_current_step() -> void:
	var step := _current_step
	_current_step = ""
	_progress += 1
	step_result.emit(step, true)
	if _progress >= _item.get_procedure_steps().size():
		_finish(_item.resolve_procedure(_player))

## The player chose to stop. Nothing used up yet, so the item is kept.
func stop() -> void:
	if not is_active:
		return
	cancel()
	Notifier.send("You stop. The %s is still usable." % _item.display_name.to_lower())

func cancel() -> void:
	if not is_active:
		return
	is_active = false
	_current_step = ""
	procedure_cancelled.emit()

func _finish(success: bool) -> void:
	is_active = false
	_current_step = ""
	_inventory.consume_slot(_slot_index, _item)
	procedure_resolved.emit(success)

func _on_damaged(_amount: float) -> void:
	if is_active:
		cancel()
		Notifier.send("You're interrupted! You'll have to start the treatment over.")
