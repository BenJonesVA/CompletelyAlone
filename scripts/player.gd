extends CharacterBody2D

const SPEED = 200.0
const CRITICAL_SPEED_MULTIPLIER = 0.5

# WASD/arrows are screen-aligned (pressing "up" should visually move up the
# tilted floor). Movement itself stays in plain logical 2D space -- this
# rotation is the one deliberate coupling to the isometric projection.
const INPUT_ROTATION := -PI / 4.0

@onready var survival_stats: Node = $SurvivalStats
@onready var injury_state: Node = $InjuryState
@onready var procedure_runner: Node = $ProcedureRunner

func _ready() -> void:
	add_to_group("player")
	add_to_group("saveable")

func get_save_data() -> Dictionary:
	return {"position": [global_position.x, global_position.y]}

func apply_save_data(data: Dictionary) -> void:
	global_position = Vector2(data["position"][0], data["position"][1])

func _physics_process(_delta: float) -> void:
	if procedure_runner.is_active:
		velocity = Vector2.ZERO
		return
	var speed: float = SPEED * injury_state.get_speed_multiplier()
	if survival_stats.is_critical():
		speed *= CRITICAL_SPEED_MULTIPLIER
	var input := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	velocity = input.rotated(INPUT_ROTATION) * speed
	move_and_slide()
