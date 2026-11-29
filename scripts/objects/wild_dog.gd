extends CharacterBody2D

const SPEED := 110.0
const WANDER_SPEED_FACTOR := 0.4
const DETECT_RANGE := 120.0
const BITE_RANGE := 20.0
const BITE_DAMAGE := 10.0
const BITE_COOLDOWN := 1.5
const WANDER_RADIUS := 60.0
const WANDER_ARRIVE_DISTANCE := 4.0
const SCARE_CHANCE := 0.5
const SCARE_DURATION := 6.0
const SCARE_RANGE := 80.0
const SCARE_CLICK_COOLDOWN := 1.0
const CLICK_RADIUS := 20.0
const SPRAIN_CHANCE := 0.2

var home_position := Vector2.ZERO
var bite_timer := 0.0
var wander_target := Vector2.ZERO
var scare_timer := 0.0
var scare_click_cooldown := 0.0

func _ready() -> void:
	home_position = global_position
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
	if player.get_node("ProcedureRunner").is_active:
		Notifier.send("Your hands are busy treating yourself.")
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

func _physics_process(delta: float) -> void:
	bite_timer = max(bite_timer - delta, 0.0)
	scare_click_cooldown = max(scare_click_cooldown - delta, 0.0)
	if scare_timer > 0.0:
		scare_timer -= delta
		var to_flee_target: Vector2 = wander_target - global_position
		velocity = Vector2.ZERO if to_flee_target.length() < WANDER_ARRIVE_DISTANCE else to_flee_target.normalized() * SPEED
		move_and_slide()
		return
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var to_player: Vector2 = player.global_position - global_position
	var distance: float = to_player.length()
	if distance <= DETECT_RANGE:
		if distance <= BITE_RANGE:
			velocity = Vector2.ZERO
			if bite_timer <= 0.0:
				# Bleed first: if the bite collapses the player, the collapse
				# clears injuries and they shouldn't wake up still bleeding.
				player.get_node("InjuryState").start_bleeding()
				player.get_node("SurvivalStats").damage_health(BITE_DAMAGE)
				bite_timer = BITE_COOLDOWN
				Notifier.send("The dog bites you! You're bleeding.")
		else:
			velocity = to_player.normalized() * SPEED
	else:
		var to_target: Vector2 = wander_target - global_position
		if to_target.length() < WANDER_ARRIVE_DISTANCE:
			_pick_new_wander_target()
		velocity = to_target.normalized() * (SPEED * WANDER_SPEED_FACTOR)
	move_and_slide()

func _pick_new_wander_target() -> void:
	wander_target = home_position + Vector2(
		randf_range(-WANDER_RADIUS, WANDER_RADIUS),
		randf_range(-WANDER_RADIUS, WANDER_RADIUS)
	)
