extends PanelContainer

@onready var title_label: Label = $VBox/Title
@onready var steps_box: VBoxContainer = $VBox/Steps

var _runner: Node
var _buttons: Dictionary = {}
var _done_count := 0

func _ready() -> void:
	visible = false

func bind(runner: Node) -> void:
	_runner = runner
	runner.procedure_started.connect(_on_procedure_started)
	runner.step_result.connect(_on_step_result)
	runner.procedure_resolved.connect(_on_procedure_ended)
	runner.procedure_cancelled.connect(_on_procedure_ended.bind(false))

func _on_procedure_started(item: ItemData, shuffled_steps: Array[String]) -> void:
	for child in steps_box.get_children():
		steps_box.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_done_count = 0
	title_label.text = "Using: %s\nDo the steps in the right order." % item.display_name
	for step in shuffled_steps:
		var button := Button.new()
		button.text = step
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_runner.submit_step.bind(step))
		steps_box.add_child(button)
		_buttons[step] = button
	visible = true

func _on_step_result(step: String, correct: bool) -> void:
	if correct and _buttons.has(step):
		_done_count += 1
		var button: Button = _buttons[step]
		button.text = "%d. %s" % [_done_count, step]
		button.disabled = true

func _on_procedure_ended(_success: bool) -> void:
	visible = false
