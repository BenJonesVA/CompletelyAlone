extends CanvasLayer

const CRITICAL_THRESHOLD := 15.0
const MAX_OVERLAY_ALPHA := 0.35

@onready var hunger_bar: ProgressBar = $Margin/VBox/HungerBar
@onready var thirst_bar: ProgressBar = $Margin/VBox/ThirstBar
@onready var fatigue_bar: ProgressBar = $Margin/VBox/FatigueBar
@onready var health_bar: ProgressBar = $Margin/VBox/HealthBar
@onready var time_label: Label = $Margin/VBox/TimeLabel
@onready var critical_overlay: ColorRect = $CriticalOverlay
@onready var message_label: Label = $MessageLabel
@onready var message_timer: Timer = $MessageTimer
@onready var bleeding_label: Label = $Margin/VBox/BleedingLabel

const MESSAGE_DURATION := 2.5

func _ready() -> void:
	TimeManager.time_changed.connect(_on_time_changed)
	Notifier.message.connect(_on_message)
	message_timer.wait_time = MESSAGE_DURATION
	message_timer.one_shot = true
	message_timer.timeout.connect(_on_message_timer_timeout)
	message_label.text = ""

func _on_message(text: String) -> void:
	message_label.text = text
	message_timer.start()

func _on_message_timer_timeout() -> void:
	message_label.text = ""

func bind_player(player: Node) -> void:
	var stats: Node = player.get_node("SurvivalStats")
	stats.stat_changed.connect(_on_stat_changed)
	hunger_bar.value = stats.hunger
	thirst_bar.value = stats.thirst
	fatigue_bar.value = stats.fatigue
	health_bar.value = stats.health
	stats.bleeding_changed.connect(_on_bleeding_changed)
	_on_bleeding_changed(stats.is_bleeding)
	_update_critical_overlay()

func _on_bleeding_changed(active: bool) -> void:
	bleeding_label.visible = active

func _on_stat_changed(stat_name: String, value: float) -> void:
	match stat_name:
		"hunger":
			hunger_bar.value = value
		"thirst":
			thirst_bar.value = value
		"fatigue":
			fatigue_bar.value = value
		"health":
			health_bar.value = value
	_update_critical_overlay()

func _on_time_changed(time_of_day: float, day: int) -> void:
	var hour := int(time_of_day)
	var minute := int((time_of_day - hour) * 60.0)
	time_label.text = "Day %d — %02d:%02d" % [day, hour, minute]

func _update_critical_overlay() -> void:
	var worst: float = min(min(hunger_bar.value, thirst_bar.value), min(fatigue_bar.value, health_bar.value))
	var t := 0.0
	if worst < CRITICAL_THRESHOLD:
		t = clamp(1.0 - (worst / CRITICAL_THRESHOLD), 0.0, 1.0)
	var color := critical_overlay.color
	color.a = t * MAX_OVERLAY_ALPHA
	critical_overlay.color = color
