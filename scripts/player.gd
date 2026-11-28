extends CharacterBody2D

const SPEED = 200.0
const CRITICAL_SPEED_MULTIPLIER = 0.5

@onready var survival_stats: Node = $SurvivalStats

func _ready() -> void:
	add_to_group("player")

func _physics_process(_delta: float) -> void:
	var speed := SPEED
	if survival_stats.is_critical():
		speed *= CRITICAL_SPEED_MULTIPLIER
	velocity = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down") * speed
	move_and_slide()
