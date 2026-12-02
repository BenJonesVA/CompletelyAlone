extends CharacterBody2D
class_name WildDog

## A dog gone feral since its people died. Enum state machine:
## REST  - lies low near its den, only notices you close up.
## ROAM  - wanders roam_rect (or around the den), notices you from further off.
## CHASE - runs at you and bites.
## FLEE  - scared off by a click; runs away for a while.
## FOLLOW - a companion stays with you and does not bite.
## A nocturnal stray rests by day and roams the street at night, when it also
## spots you from much further away. The yard dog isn't nocturnal: it roams
## its patch around the clock.
##
## Tuning numbers live in a DogTuning resource (default
## res://resources/tuning/dog_tuning.tres). Saved under its scene path, like
## every other saveable, so the node name is its stable id.

enum State { REST, ROAM, CHASE, FLEE, FOLLOW }

const DEFAULT_TUNING: DogTuning = preload("res://resources/tuning/dog_tuning.tres")

## Rests by day, roams at night.
@export var nocturnal := false
## Where it roams (logical, global). Empty: within wander_radius of its den.
@export var roam_rect := Rect2()
@export var day_detect_range := 120.0
@export var night_detect_range := 120.0
@export var tuning: DogTuning = DEFAULT_TUNING

var state: State = State.ROAM
var home_position := Vector2.ZERO
## Calm feedings taken from your hand. A stray trusts you at 3, the yard dog at 2.
var calm_feedings := 0
var companion := false
var bite_timer := 0.0
var wander_target := Vector2.ZERO
var scare_timer := 0.0
var scare_click_cooldown := 0.0
var _stuck_time := 0.0
## True while this dog is taking food from your hand. It must not chase:
## a bite cancels the offer.
var _offering := false
## Looked up once, not every physics frame. Untyped Player until it has a
## class_name; re-fetched if the player is ever replaced.
var _player: CharacterBody2D

func _ready() -> void:
	add_to_group("dog")
	add_to_group("saveable")
	if tuning == null:
		tuning = DEFAULT_TUNING
	home_position = global_position
	state = _idle_state()
	_pick_new_wander_target()

func feedings_needed() -> int:
	return tuning.stray_feedings_needed if nocturnal else tuning.yard_feedings_needed

func is_in_range(body: Node2D) -> bool:
	return global_position.distance_to(body.global_position) <= tuning.interact_range

func get_save_data() -> Dictionary:
	return {
		"companion": companion,
		"calm_feedings": calm_feedings,
		"state": state,
		"scare_timer": scare_timer,
		"position": SaveUtil.vector2_to_save(global_position),
	}

func apply_save_data(data: Dictionary) -> void:
	companion = SaveUtil.get_bool(data, "companion", false)
	calm_feedings = maxi(SaveUtil.get_int(data, "calm_feedings", 0), 0)
	global_position = SaveUtil.get_vector2(data, "position", global_position)
	scare_timer = maxf(SaveUtil.get_float(data, "scare_timer", 0.0), 0.0)
	_offering = false
	velocity = Vector2.ZERO
	var saved_state := SaveUtil.get_int(data, "state", _idle_state())
	if companion:
		state = State.FOLLOW
	elif saved_state >= 0 and saved_state < State.size() and saved_state != State.FOLLOW:
		state = saved_state as State
	else:
		state = _idle_state()
	if state == State.REST or state == State.ROAM:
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

func _get_player() -> CharacterBody2D:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody2D
	return _player

func _unhandled_input(event: InputEvent) -> void:
	if not Interactable.is_left_click(event):
		return
	var logical_click := IsoProjection.unproject(get_global_mouse_position())
	if logical_click.distance_to(global_position) > tuning.click_radius:
		return
	var player := _get_player()
	if player == null:
		return
	# Just scared and Scare is all there is: let the click fall through.
	if scare_click_cooldown > 0.0 and get_actions(player).size() == 1:
		return
	get_viewport().set_input_as_handled()
	Interactable.dispatch_click(self, player)

## Interactable-style choices; see Interactable.get_actions().
func get_actions(player: Node) -> Array:
	if companion:
		return []
	var actions: Array = []
	if not _another_companion() and _find_offer_slot(player.get_node("Inventory")) >= 0:
		actions.append({"label": "Offer food", "callable": offer_food.bind(player)})
	actions.append({"label": "Scare it off", "callable": scare.bind(player)})
	return actions

## Only reached with no actions, i.e. once it's your companion.
func interact(_player_node: Node) -> void:
	if companion:
		Notifier.send("It stays by you.")

func offer_food(player: Node) -> bool:
	if companion or _another_companion():
		Notifier.send("One dog is already with you.")
		return false
	if _find_offer_slot(player.get_node("Inventory")) < 0:
		Notifier.send("You've nothing a dog would eat.")
		return false
	if not is_in_range(player):
		Notifier.send("Too far away.")
		return false
	if player.is_busy():
		Notifier.send("Your hands are busy.")
		return false
	var runner: ActionRunner = player.get_node("ActionRunner")
	if not runner.start("Offering food", tuning.offer_seconds, _finish_offer.bind(player)):
		return false
	_offering = true
	velocity = Vector2.ZERO
	runner.action_finished.connect(_end_offer, CONNECT_ONE_SHOT)
	runner.action_cancelled.connect(_end_offer, CONNECT_ONE_SHOT)
	return true

func _end_offer(_label: String = "") -> void:
	_offering = false
	var player := _get_player()
	if player == null:
		return
	var runner := player.get_node_or_null("ActionRunner") as ActionRunner
	if runner == null:
		return
	if runner.action_finished.is_connected(_end_offer):
		runner.action_finished.disconnect(_end_offer)
	if runner.action_cancelled.is_connected(_end_offer):
		runner.action_cancelled.disconnect(_end_offer)

func _finish_offer(player: Node) -> void:
	if companion or _another_companion():
		return
	if not is_in_range(player):
		Notifier.send("It won't come that close.")
		return
	var inventory: Inventory = player.get_node("Inventory")
	var slot_index := _find_offer_slot(inventory)
	if slot_index < 0:
		Notifier.send("You've nothing a dog would eat.")
		return
	var eaten: ItemData = inventory.slots[slot_index]["item"]
	inventory.consume_slot(slot_index, eaten)
	calm_feedings += 1
	if calm_feedings >= feedings_needed():
		_become_companion(player)
	else:
		Notifier.send("It takes the food and watches you.")

func _become_companion(player: Node) -> void:
	companion = true
	_set_state(State.FOLLOW)
	velocity = Vector2.ZERO
	Notifier.send("It falls in behind you.")
	var hope := player.get_node_or_null("HopeState") as HopeState
	if hope != null:
		hope.feel("dog_tamed", tuning.tame_hope, 1.0, 36.0)

func scare(player: Node2D) -> void:
	if companion:
		return
	if scare_click_cooldown > 0.0:
		Notifier.send("It's still rattled.")
		return
	if global_position.distance_to(player.global_position) > tuning.scare_range:
		return
	scare_click_cooldown = tuning.scare_click_cooldown
	if randf() <= tuning.scare_chance:
		_scare_off(player.global_position)
		Notifier.send("The dog yelps and backs off!")
		if randf() <= tuning.sprain_chance:
			(player.get_node("InjuryState") as InjuryState).start_sprain()
			Notifier.send("You twist your ankle lunging at it!")
	else:
		Notifier.send("It's not scared off.")

func _another_companion() -> bool:
	for other in get_tree().get_nodes_in_group("dog"):
		if other != self and other is WildDog and (other as WildDog).companion:
			return true
	return false

func _find_offer_slot(inventory: Inventory) -> int:
	for i in inventory.slots.size():
		var slot: Variant = inventory.slots[i]
		if slot == null:
			continue
		var eaten: Variant = slot["item"]
		if eaten is ConsumableItem and (eaten as ConsumableItem).hunger_restore > 0.0 \
				and Freshness.stage(slot) != Freshness.Stage.ROTTEN:
			return i
	return -1

func _scare_off(player_position: Vector2) -> void:
	scare_timer = tuning.scare_duration
	var flee_direction := (global_position - player_position).normalized()
	if flee_direction == Vector2.ZERO:
		flee_direction = Vector2.UP
	wander_target = global_position + flee_direction * tuning.wander_radius * 2.0
	state = State.FLEE

func _physics_process(delta: float) -> void:
	bite_timer = maxf(bite_timer - delta, 0.0)
	scare_click_cooldown = maxf(scare_click_cooldown - delta, 0.0)
	if _offering:
		velocity = Vector2.ZERO
		return
	var player := _get_player()
	match state:
		State.FLEE:
			_process_flee(delta)
		State.CHASE:
			_process_chase(player)
		State.FOLLOW:
			_process_follow(player)
		_:
			_process_idle(player)
	var wanted := velocity
	move_and_slide()
	if state != State.CHASE and state != State.FOLLOW and wanted.length() > 1.0 \
			and get_real_velocity().length() < wanted.length() * 0.2:
		_stuck_time += delta
		if _stuck_time >= tuning.stuck_seconds:
			_stuck_time = 0.0
			_pick_new_wander_target()
	else:
		_stuck_time = 0.0

func _process_flee(delta: float) -> void:
	scare_timer -= delta
	if scare_timer <= 0.0:
		_set_state(_idle_state())
		return
	var to_target := wander_target - global_position
	velocity = Vector2.ZERO if to_target.length() < tuning.arrive_distance else to_target.normalized() * tuning.speed

func _process_follow(player: Node2D) -> void:
	if not companion:
		_set_state(_idle_state())
		return
	if player == null:
		velocity = Vector2.ZERO
		return
	var to_player := player.global_position - global_position
	if to_player.length() <= tuning.follow_stop:
		velocity = Vector2.ZERO
		return
	velocity = to_player.normalized() * tuning.follow_speed

func _process_chase(player: Node2D) -> void:
	if companion:
		_set_state(State.FOLLOW)
		velocity = Vector2.ZERO
		return
	if player == null:
		_set_state(_idle_state())
		return
	var to_player := player.global_position - global_position
	var distance := to_player.length()
	if distance > get_detect_range() * tuning.lose_interest_factor:
		_set_state(_idle_state())
		velocity = Vector2.ZERO
		return
	if distance > tuning.bite_range:
		velocity = to_player.normalized() * tuning.speed
		return
	velocity = Vector2.ZERO
	if bite_timer <= 0.0:
		# Bleed first: if the bite collapses the player, the collapse clears
		# injuries and they shouldn't wake up still bleeding.
		(player.get_node("InjuryState") as InjuryState).start_bleeding()
		(player.get_node("SurvivalStats") as SurvivalStats).damage_health(tuning.bite_damage)
		bite_timer = tuning.bite_cooldown
		Notifier.send("The dog bites you! You're bleeding.")

func _process_idle(player: Node2D) -> void:
	if companion:
		_set_state(State.FOLLOW)
		return
	# Dusk wakes a resting stray; dawn sends a roaming one back to its den.
	var idle := _idle_state()
	if idle != state:
		_set_state(idle)
	if player != null and global_position.distance_to(player.global_position) <= get_detect_range():
		if state == State.REST:
			Notifier.send("A dog lifts its head and growls.")
		_set_state(State.CHASE)
		return
	var to_target := wander_target - global_position
	if to_target.length() < tuning.arrive_distance:
		_pick_new_wander_target()
		to_target = wander_target - global_position
	var speed := tuning.speed * tuning.roam_speed_factor * (0.5 if state == State.REST else 1.0)
	velocity = Vector2.ZERO if to_target.length() < tuning.arrive_distance else to_target.normalized() * speed

func _pick_new_wander_target() -> void:
	if state == State.REST:
		wander_target = home_position + Vector2(randf_range(-tuning.rest_radius, tuning.rest_radius),
				randf_range(-tuning.rest_radius, tuning.rest_radius))
	elif roam_rect.has_area():
		wander_target = Vector2(randf_range(roam_rect.position.x, roam_rect.end.x),
				randf_range(roam_rect.position.y, roam_rect.end.y))
	else:
		wander_target = home_position + Vector2(randf_range(-tuning.wander_radius, tuning.wander_radius),
				randf_range(-tuning.wander_radius, tuning.wander_radius))
