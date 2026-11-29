extends CharacterBody2D

const SPEED = 200.0
const CRITICAL_SPEED_MULTIPLIER = 0.5

# WASD/arrows are screen-aligned (pressing "up" should visually move up the
# tilted floor). Movement itself stays in plain logical 2D space -- this
# rotation is the one deliberate coupling to the isometric projection.
const INPUT_ROTATION := -PI / 4.0

@onready var survival_stats: Node = $SurvivalStats

func _ready() -> void:
	add_to_group("player")

func _physics_process(_delta: float) -> void:
	var speed := SPEED
	if survival_stats.is_critical():
		speed *= CRITICAL_SPEED_MULTIPLIER
	var input := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	velocity = input.rotated(INPUT_ROTATION) * speed
	move_and_slide()
