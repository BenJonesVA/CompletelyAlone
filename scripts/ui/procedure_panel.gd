extends PanelContainer

@onready var title_label: Label = $VBox/Title
@onready var steps_box: VBoxContainer = $VBox/Steps
@onready var progress_bar: ProgressBar = $VBox/Progress
@onready var stop_button: Button = $VBox/Stop

var _runner: ProcedureRunner
var _buttons: Dictionary = {}
var _done: Dictionary = {}

func _ready() -> void:
	visible = false
	stop_button.pressed.connect(func(): _runner.stop())

func bind(runner: ProcedureRunner) -> void:
	_runner = runner
	runner.procedure_started.connect(_on_procedure_started)
	runner.step_started.connect(_on_step_started)
	runner.step_result.connect(_on_step_result)
	runner.procedure_resolved.connect(_on_procedure_ended)
	runner.procedure_cancelled.connect(_on_procedure_ended.bind(false))

func _process(_delta: float) -> void:
	if visible and _runner != null:
		progress_bar.value = _runner.get_step_progress()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_runner.stop()
		get_viewport().set_input_as_handled()

func _on_procedure_started(item: ItemData, shuffled_steps: Array[String]) -> void:
	for child in steps_box.get_children():
		steps_box.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_done.clear()
	title_label.text = "%s\nDo the steps in the right order." % item.display_name
	for step in shuffled_steps:
		var button := Button.new()
		button.text = step
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_runner.submit_step.bind(step))
		steps_box.add_child(button)
		_buttons[step] = button
	progress_bar.value = 0.0
	visible = true

## While your hands are busy with one step, you can't start another.
func _on_step_started(step: String) -> void:
	for other in _buttons:
		_buttons[other].disabled = true
	_buttons[step].text = "... %s" % step

func _on_step_result(step: String, correct: bool) -> void:
	if not correct or not _buttons.has(step):
		return
	_done[step] = true
	_buttons[step].text = "%d. %s" % [_done.size(), step]
	for other in _buttons:
		_buttons[other].disabled = _done.has(other)

func _on_procedure_ended(_success: bool) -> void:
	visible = false
