extends Node
class_name ActionRunner

## Runs one timed action at a time -- searching a cupboard, forcing a door.
## The player is rooted while it runs (player.is_busy()) and the world keeps
## going, so an action is real exposure. Getting hurt or collapsing cancels
## it; on_complete only runs if the full time passes, so a cancelled action
## changes nothing in the world.

signal action_started(label: String, seconds: float)
signal action_finished(label: String)
signal action_cancelled(label: String)

var is_active := false

var _label := ""
var _duration := 0.0
var _time_left := 0.0
var _on_complete: Callable

func _ready() -> void:
	var stats: SurvivalStats = get_parent().get_node("SurvivalStats")
	stats.damaged.connect(_on_damaged)
	stats.knocked_out.connect(cancel)

## Returns false if another action is already running, or if it's optional
## effort (refusable) and low hope won't let you start (HopeState.refuses).
func start(label: String, seconds: float, on_complete: Callable, refusable := false) -> bool:
	if is_active:
		return false
	if refusable:
		var hope: HopeState = get_parent().get_node_or_null("HopeState")
		if hope != null and hope.refuses():
			return false
	_label = label
	_duration = maxf(seconds, 0.0)
	_time_left = _duration
	_on_complete = on_complete
	is_active = true
	action_started.emit(label, _duration)
	if _duration <= 0.0:
		_complete()
	return true

func get_label() -> String:
	return _label

## 0..1 through the current action.
func get_progress() -> float:
	if not is_active or _duration <= 0.0:
		return 0.0
	return 1.0 - _time_left / _duration

func _process(delta: float) -> void:
	if not is_active:
		return
	_time_left -= delta
	if _time_left <= 0.0:
		_complete()

func _complete() -> void:
	var callback := _on_complete
	var label := _label
	is_active = false
	_on_complete = Callable()
	# Finish first, so the callback can start a follow-up action.
	if callback.is_valid():
		callback.call()
	action_finished.emit(label)

## The player chose to stop.
func stop() -> void:
	if not is_active:
		return
	var label := _label
	cancel()
	Notifier.send("You stop %s." % _gerund(label))

func cancel() -> void:
	if not is_active:
		return
	is_active = false
	_on_complete = Callable()
	action_cancelled.emit(_label)

func _on_damaged(_amount: float) -> void:
	if is_active:
		cancel()
		Notifier.send("You're interrupted!")

## "Searching the kitchen cupboard" -> "searching".
func _gerund(label: String) -> String:
	return label.get_slice(" ", 0).to_lower()
