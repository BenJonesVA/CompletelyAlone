extends CharacterBody2D

## A dog gone feral since its people died. Enum state machine:
## REST  - lies low near its den, only notices you close up.
## ROAM  - wanders roam_rect (or around the den), notices you from further off.
## CHASE - runs at you and bites.
## FLEE  - scared off by a click; runs away for a while.
## FOLLOW - a companion stays with you and does not bite.
## A nocturnal stray rests by day and roams the street at night, when it also
## spots you from much further away. The yard dog isn't nocturnal: it roams
## its patch around the clock.

enum State { REST, ROAM, CHASE, FLEE, FOLLOW }

const SPEED := 110.0
const ROAM_SPEED_FACTOR := 0.4
## Shells meet near 24px (player half-extent 16 + dog half-extent 8). A range
## of 20 stops short of contact, so a dog that has caught you never bites.
const BITE_RANGE := 28.0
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
const INTERACT_RANGE := 64.0
## Standing still while it decides to take food from your hand.
const OFFER_SECONDS := 6.0
const FOLLOW_STOP := 36.0
const FOLLOW_SPEED := 200.0
## A tame dog lifts hope once. Placeholder, tune after playtest.
const TAME_HOPE := 8.0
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

func _ready() -> void:
	add_to_group("dog")
	add_to_group("saveable")
	home_position = global_position
	state = _idle_state()
	_pick_new_wander_target()

func feedings_needed() -> int:
	return 2 if not nocturnal else 3

func is_in_range(body: Node2D) -> bool:
	return global_position.distance_to(body.global_position) <= INTERACT_RANGE

func get_save_data() -> Dictionary:
	return {
		"companion": companion,
		"calm_feedings": calm_feedings,
		"state": state,
		"position": [global_position.x, global_position.y],
	}

func apply_save_data(data: Dictionary) -> void:
	companion = bool(data.get("companion", false))
	calm_feedings = int(data.get("calm_feedings", 0))
	if data.has("position"):
		var saved: Array = data["position"]
		global_position = Vector2(saved[0], saved[1])
	if companion:
		state = State.FOLLOW
	elif data.has("state"):
		state = int(data["state"])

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
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var logical_click := IsoProjection.unproject(get_global_mouse_position())
	if logical_click.distance_to(global_position) > CLICK_RADIUS:
		return
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var actions := get_actions(player)
	if actions.size() == 1 and scare_click_cooldown > 0.0:
		return
	get_viewport().set_input_as_handled()
	if player.is_busy():
		Notifier.send("Your hands are busy.")
		return
	if not is_in_range(player):
		Notifier.send("Too far away.")
		return
	if companion:
		Notifier.send("It stays by you.")
		return
	if actions.is_empty():
		return
	if actions.size() == 1:
		actions[0]["callable"].call()
		return
	var menu := get_tree().get_first_node_in_group("context_menu")
	if menu != null:
		menu.show_actions(actions, self, player)

func get_actions(player: Node) -> Array:
	if companion:
		return []
	var actions: Array = []
	if not _another_companion() and _find_offer_slot(player.get_node("Inventory")) >= 0:
		actions.append({"label": "Offer food", "callable": offer_food.bind(player)})
	actions.append({"label": "Scare it off", "callable": scare.bind(player)})
	return actions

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
	if not runner.start("Offering food", OFFER_SECONDS, _finish_offer.bind(player)):
		return false
	_offering = true
	velocity = Vector2.ZERO
	runner.action_finished.connect(_end_offer, CONNECT_ONE_SHOT)
	runner.action_cancelled.connect(_end_offer, CONNECT_ONE_SHOT)
	return true

func _end_offer(_label: String = "") -> void:
	_offering = false
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var runner := player.get_node_or_null("ActionRunner")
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
	var eaten = inventory.slots[slot_index]["item"]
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
	var hope: HopeState = player.get_node_or_null("HopeState")
	if hope != null:
		hope.feel("dog_tamed", TAME_HOPE, 1.0, 36.0)

func scare(player: Node) -> void:
	if companion:
		return
	if scare_click_cooldown > 0.0:
		Notifier.send("It's still rattled.")
		return
	if global_position.distance_to(player.global_position) > SCARE_RANGE:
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

func _another_companion() -> bool:
	for other in get_tree().get_nodes_in_group("dog"):
		if other != self and other.companion:
			return true
	return false

func _find_offer_slot(inventory: Inventory) -> int:
	for i in inventory.slots.size():
		var slot = inventory.slots[i]
		if slot == null:
			continue
		var eaten = slot["item"]
		if eaten is ConsumableItem and eaten.hunger_restore > 0.0 \
				and Freshness.stage(slot) != Freshness.Stage.ROTTEN:
			return i
	return -1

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
	if _offering:
		velocity = Vector2.ZERO
		return
	var player := get_tree().get_first_node_in_group("player")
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
	if state != State.CHASE and state != State.FOLLOW and wanted.length() > 1.0 and get_real_velocity().length() < wanted.length() * 0.2:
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

func _process_follow(player: Node2D) -> void:
	if not companion:
		_set_state(_idle_state())
		return
	if player == null:
		velocity = Vector2.ZERO
		return
	var to_player := player.global_position - global_position
	if to_player.length() <= FOLLOW_STOP:
		velocity = Vector2.ZERO
		return
	velocity = to_player.normalized() * FOLLOW_SPEED

func _process_chase(player: Node2D) -> void:
	if companion:
		_set_state(State.FOLLOW)
		velocity = Vector2.ZERO
		return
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
