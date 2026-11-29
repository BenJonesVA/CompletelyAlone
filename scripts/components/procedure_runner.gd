extends Node
class_name ProcedureRunner

## Runs one multi-step treatment at a time, in real time. The player is rooted
## while it's active (player.gd reads is_active). Outcomes:
## - a wrong step fails it and the item is used up (no skill roll),
## - all steps right -> the item's skill roll decides success; item used up,
## - getting hit cancels it and the item is kept.

signal procedure_started(item: ItemData, shuffled_steps: Array[String])
signal step_result(step: String, correct: bool)
signal procedure_resolved(success: bool)
signal procedure_cancelled()

var is_active := false

var _item: TreatmentItem
var _slot_index := -1
var _inventory: Node
var _player: Node
var _progress := 0

func _ready() -> void:
	var stats: Node = get_parent().get_node("SurvivalStats")
	stats.damaged.connect(_on_damaged)
	# Collapsing (e.g. bleeding out mid-treatment) ends it too, item kept --
	# otherwise the player would wake at home still rooted in place.
	stats.knocked_out.connect(cancel)

func start_procedure(item: TreatmentItem, slot_index: int, inventory: Node, player: Node) -> void:
	if is_active:
		return
	if not player.get_node("InjuryState").needs_treatment(item.treats_injury):
		Notifier.send("There's nothing to use the %s on right now." % item.display_name.to_lower())
		return
	_item = item
	_slot_index = slot_index
	_inventory = inventory
	_player = player
	_progress = 0
	is_active = true
	var shuffled: Array[String] = []
	shuffled.assign(item.get_procedure_steps())
	shuffled.shuffle()
	procedure_started.emit(item, shuffled)

func submit_step(step: String) -> void:
	if not is_active:
		return
	var steps := _item.get_procedure_steps()
	var expected: String = steps[_progress]
	if step != expected:
		step_result.emit(step, false)
		_player.get_node("Skills").gain_experience(TreatmentItem.SKILL_NAME, false)
		Notifier.send("Wrong order - the next step was: %s." % expected.to_lower())
		Notifier.send("The %s is wasted." % _item.display_name.to_lower())
		_finish(false)
		return
	_progress += 1
	step_result.emit(step, true)
	if _progress >= steps.size():
		_finish(_item.resolve_procedure(_player))

func cancel() -> void:
	if not is_active:
		return
	is_active = false
	procedure_cancelled.emit()

func _finish(success: bool) -> void:
	is_active = false
	_inventory.consume_slot(_slot_index, _item)
	procedure_resolved.emit(success)

func _on_damaged(_amount: float) -> void:
	if is_active:
		cancel()
		Notifier.send("You're interrupted! You'll have to start the treatment over.")
