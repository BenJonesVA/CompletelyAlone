extends CharacterBody2D
class_name Player

## The survivor. Owns no rules of its own beyond movement: everything else
## lives in the component children, exposed here as typed refs so callers
## write player.inventory rather than player.get_node("Inventory").

const SPEED := 200.0
const CRITICAL_SPEED_MULTIPLIER := 0.5

# WASD/arrows are screen-aligned (pressing "up" should visually move up the
# tilted floor). Movement itself stays in plain logical 2D space -- this
# rotation is the one deliberate coupling to the isometric projection.
const INPUT_ROTATION := -PI / 4.0

## One footstep per this much ground actually covered (MUST 4): slower when
## hurt or loaded, none when blocked by a wall.
const STEP_DISTANCE := 56.0
var _step_left := STEP_DISTANCE * 0.5

@onready var survival_stats: SurvivalStats = $SurvivalStats
@onready var injury_state: InjuryState = $InjuryState
@onready var procedure_runner: ProcedureRunner = $ProcedureRunner
@onready var action_runner: ActionRunner = $ActionRunner
@onready var inventory: Inventory = $Inventory
@onready var illness_state: IllnessState = $IllnessState
@onready var hope_state: HopeState = $HopeState
@onready var skills: Skills = $Skills
@onready var discoveries: Discoveries = $Discoveries
@onready var journal: LifeJournal = $Journal
## The art (an IsoSprite2D: it leaves for the VisualLayer, so keep a ref).
@onready var sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	add_to_group("player")
	add_to_group("saveable")

func get_save_data() -> Dictionary:
	return {"position": SaveUtil.vector2_to_save(global_position)}

func apply_save_data(data: Dictionary) -> void:
	global_position = SaveUtil.get_vector2(data, "position", global_position)

## Hands busy: treating an injury or carrying out a timed action. The
## player is rooted and can't start anything else.
func is_busy() -> bool:
	return procedure_runner.is_active or action_runner.is_active

func _physics_process(delta: float) -> void:
	if is_busy():
		velocity = Vector2.ZERO
		return
	var speed := SPEED * injury_state.get_speed_multiplier() * inventory.get_speed_multiplier() \
			* illness_state.get_speed_multiplier() * hope_state.get_speed_multiplier()
	if survival_stats.is_critical():
		speed *= CRITICAL_SPEED_MULTIPLIER
	var input := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	velocity = input.rotated(INPUT_ROTATION) * speed
	move_and_slide()
	if input != Vector2.ZERO:
		note_walked(get_real_velocity().length() * delta)

func note_walked(distance: float) -> void:
	_step_left -= distance
	if _step_left <= 0.0:
		_step_left = STEP_DISTANCE
		Audio.play("footstep")
