extends CharacterBody2D

## A dog gone feral since its people died. Enum state machine:
## REST  - lies low near its den, only notices you close up.
## ROAM  - wanders roam_rect (or around the den), notices you from further off.
## CHASE - runs at you and bites.
## FLEE  - scared off by a click; runs away for a while.
## A nocturnal stray rests by day and roams the street at night, when it also
## spots you from much further away. The yard dog isn't nocturnal: it roams
## its patch around the clock.

enum State { REST, ROAM, CHASE, FLEE }

const SPEED := 110.0
const ROAM_SPEED_FACTOR := 0.4
const BITE_RANGE := 20.0
const BITE_DAMAGE := 10.0
const BITE_COOLDOWN := 1.5
const WANDER_RADIUS := 60.0
## How far it strays from the den while resting.
const REST_RADIUS := 20.0
const ARRIVE_DISTANCE := 4.0
## Gives up the chase when you get this much further than it can detect.
const LOSE_INTEREST_FACTOR := 1.5
const SCARE_CHANCE := 0.5
const SCARE_DURATION := 6.0
const SCARE_RANGE := 80.0
const SCARE_CLICK_COOLDOWN := 1.0
const CLICK_RADIUS := 20.0
const SPRAIN_CHANCE := 0.2
## Pushing against a wall this long picks somewhere else to go.
const STUCK_SECONDS := 2.0

## Rests by day, roams at night.
@export var nocturnal := false
## Where it roams (logical, global). Empty: within WANDER_RADIUS of its den.
@export var roam_rect := Rect2()
@export var day_detect_range := 120.0
@export var night_detect_range := 120.0

var state: State = State.ROAM
var home_position := Vector2.ZERO
var bite_timer := 0.0
var wander_target := Vector2.ZERO
var scare_timer := 0.0
var scare_click_cooldown := 0.0
var _stuck_time := 0.0

func _ready() -> void:
	home_position = global_position
	state = _idle_state()
	_pick_new_wander_target()

func get_detect_range() -> float:
	if state == State.REST:
		return day_detect_range
	return night_detect_range if TimeManager.is_night() else day_detect_range

func _idle_state() -> State:
	if nocturnal and not TimeManager.is_night():
		return State.REST
	return State.ROAM

func _set_state(new_state: State) -> void:
	if state == new_state:
		return
	state = new_state
	if state == State.REST or state == State.ROAM:
		_pick_new_wander_target()

func _unhandled_input(event: InputEvent) -> void:
	if scare_click_cooldown > 0.0:
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var logical_click := IsoProjection.unproject(get_global_mouse_position())
	if logical_click.distance_to(global_position) > CLICK_RADIUS:
		return
	get_viewport().set_input_as_handled()
	var player := get_tree().get_first_node_in_group("player")
	if player == null or global_position.distance_to(player.global_position) > SCARE_RANGE:
		return
	if player.is_busy():
		Notifier.send("Your hands are busy.")
		return
	scare_click_cooldown = SCARE_CLICK_COOLDOWN
	if randf() <= SCARE_CHANCE:
		_scare_off(player.global_position)
		Notifier.send("The dog yelps and backs off!")
		if randf() <= SPRAIN_CHANCE:
			player.get_node("InjuryState").start_sprain()
			Notifier.send("You twist your ankle lunging at it!")
	else:
		Notifier.send("It's not scared off.")

func _scare_off(player_position: Vector2) -> void:
	scare_timer = SCARE_DURATION
	var flee_direction := (global_position - player_position).normalized()
	if flee_direction == Vector2.ZERO:
		flee_direction = Vector2.UP
	wander_target = global_position + flee_direction * WANDER_RADIUS * 2.0
	state = State.FLEE

func _physics_process(delta: float) -> void:
	bite_timer = max(bite_timer - delta, 0.0)
	scare_click_cooldown = max(scare_click_cooldown - delta, 0.0)
	var player := get_tree().get_first_node_in_group("player")
	match state:
		State.FLEE:
			_process_flee(delta)
		State.CHASE:
			_process_chase(player)
		_:
			_process_idle(player)
	var wanted := velocity
	move_and_slide()
	if state != State.CHASE and wanted.length() > 1.0 and get_real_velocity().length() < wanted.length() * 0.2:
		_stuck_time += delta
		if _stuck_time >= STUCK_SECONDS:
			_stuck_time = 0.0
			_pick_new_wander_target()
	else:
		_stuck_time = 0.0

func _process_flee(delta: float) -> void:
	scare_timer -= delta
	if scare_timer <= 0.0:
		_set_state(_idle_state())
		return
	var to_target: Vector2 = wander_target - global_position
	velocity = Vector2.ZERO if to_target.length() < ARRIVE_DISTANCE else to_target.normalized() * SPEED

func _process_chase(player: Node2D) -> void:
	if player == null:
		_set_state(_idle_state())
		return
	var to_player: Vector2 = player.global_position - global_position
	var distance := to_player.length()
	if distance > get_detect_range() * LOSE_INTEREST_FACTOR:
		_set_state(_idle_state())
		velocity = Vector2.ZERO
		return
	if distance > BITE_RANGE:
		velocity = to_player.normalized() * SPEED
		return
	velocity = Vector2.ZERO
	if bite_timer <= 0.0:
		# Bleed first: if the bite collapses the player, the collapse clears
		# injuries and they shouldn't wake up still bleeding.
		player.get_node("InjuryState").start_bleeding()
		player.get_node("SurvivalStats").damage_health(BITE_DAMAGE)
		bite_timer = BITE_COOLDOWN
		Notifier.send("The dog bites you! You're bleeding.")

func _process_idle(player: Node2D) -> void:
	# Dusk wakes a resting stray; dawn sends a roaming one back to its den.
	var idle := _idle_state()
	if idle != state:
		_set_state(idle)
	if player != null and global_position.distance_to(player.global_position) <= get_detect_range():
		if state == State.REST:
			Notifier.send("A dog lifts its head and growls.")
		_set_state(State.CHASE)
		return
	var to_target: Vector2 = wander_target - global_position
	if to_target.length() < ARRIVE_DISTANCE:
		_pick_new_wander_target()
		to_target = wander_target - global_position
	var speed := SPEED * ROAM_SPEED_FACTOR * (0.5 if state == State.REST else 1.0)
	velocity = Vector2.ZERO if to_target.length() < ARRIVE_DISTANCE else to_target.normalized() * speed

func _pick_new_wander_target() -> void:
	if state == State.REST:
		wander_target = home_position + Vector2(randf_range(-REST_RADIUS, REST_RADIUS), randf_range(-REST_RADIUS, REST_RADIUS))
	elif roam_rect.has_area():
		wander_target = Vector2(randf_range(roam_rect.position.x, roam_rect.end.x),
				randf_range(roam_rect.position.y, roam_rect.end.y))
	else:
		wander_target = home_position + Vector2(randf_range(-WANDER_RADIUS, WANDER_RADIUS),
				randf_range(-WANDER_RADIUS, WANDER_RADIUS))
