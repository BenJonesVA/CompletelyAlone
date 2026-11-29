extends PanelContainer

## "Searching the kitchen cupboard..." with a progress bar, shown above the
## player while an ActionRunner action is running.

@onready var label: Label = $VBox/Label
@onready var progress_bar: ProgressBar = $VBox/Progress

var _runner: ActionRunner

func _ready() -> void:
	visible = false

func bind(runner: ActionRunner) -> void:
	_runner = runner
	runner.action_started.connect(_on_started)
	runner.action_finished.connect(_on_ended)
	runner.action_cancelled.connect(_on_ended)

func _process(_delta: float) -> void:
	if visible and _runner != null:
		progress_bar.value = _runner.get_progress()

func _on_started(text: String, _seconds: float) -> void:
	label.text = "%s...  (Esc)" % text
	progress_bar.value = 0.0
	visible = true

func _on_ended(_text: String) -> void:
	# A finished action may have started a follow-up straight away.
	visible = _runner.is_active
