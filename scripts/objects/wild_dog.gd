extends CharacterBody2D
class_name WildDog

## A dog gone feral since its people died. Enum state machine:
## REST  - lies low near its den, only notices you close up.
## ROAM  - wanders roam_rect (or around the den), notices you from further off.
## CHASE - runs at you and bites.
## FLEE  - scared off by a click; runs away for a while.
## FOLLOW - a companion stays with you and does not bite. Fed once a day: one
##          missed morning it hangs back, the next it leaves for its den and
##          is harder to win back. It growls near other dogs; a feral dog
##          bites whichever of you is nearer.
## DEAD  - killed by a feral dog. The body stays (collision off); never freed.
## SLEEP - a companion at night while you're home: snapped beside your bed
##         (no pathfinder, doors block it, so it can't walk in itself). Wakes
##         when day comes or you leave, snapping back to your side.
## A nocturnal stray rests by day and roams the street at night, when it also
## spots you from much further away. The yard dog isn't nocturnal: it roams
## its patch around the clock.
##
## Tuning numbers live in a DogTuning resource (default
## res://resources/tuning/dog_tuning.tres). Saved under its scene path, like
## every other saveable, so the node name is its stable id.

## Append only: states are saved as ints.
enum State { REST, ROAM, CHASE, FLEE, FOLLOW, DEAD, SLEEP }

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
## Set when its person died: the spot by their body is its den until the
## next survivor meets it (comes within detect range, offers food or shoos
## it). Then it's home_position again. null when not waiting.
var waiting_den: Variant = null
## While waiting it shifts about within this share of rest_radius (8 px), so
## it stays beside the body rather than wandering off it.
const WAIT_RADIUS_SCALE := 0.4
## Calm feedings taken from your hand. A stray trusts you at 3, the yard dog at 2.
var calm_feedings := 0
var companion := false
## TimeManager.day it last ate from your hand (taming counts).
var last_fed_day := 0
## Missed one morning's food: stays put and won't follow until fed.
var hanging_back := false
## Left you once; winning it back takes returned_feedings_needed.
var returned := false
var health := 0.0
var dead := false
var _growl_timer := 0.0
## When it last bedded down (in-game hours), so the lift comes once a night.
var last_bedded_hours := -INF
## The art, kept before IsoSprite2D reparents it, for the dead look.
var _sprite: Sprite2D
var bite_timer := 0.0
var wander_target := Vector2.ZERO
var scare_timer := 0.0
var scare_click_cooldown := 0.0
var _stuck_time := 0.0
## True while this dog is taking food from your hand. It must not chase:
## a bite cancels the offer.
var _offering := false
## Looked up once, not every physics frame; re-fetched if the player is
## ever replaced.
var _player: Player

func _ready() -> void:
	add_to_group("dog")
	add_to_group("saveable")
	if tuning == null:
		tuning = DEFAULT_TUNING
	health = tuning.health
	_sprite = get_node_or_null("Sprite2D") as Sprite2D
	home_position = global_position
	TimeManager.morning_arrived.connect(_on_morning)
	state = _idle_state()
	_pick_new_wander_target()

func feedings_needed() -> int:
	if returned:
		return tuning.returned_feedings_needed
	return tuning.stray_feedings_needed if nocturnal else tuning.yard_feedings_needed

func is_in_range(body: Node2D) -> bool:
	return global_position.distance_to(body.global_position) <= tuning.interact_range

func get_save_data() -> Dictionary:
	return {
		"companion": companion,
		"calm_feedings": calm_feedings,
		"state": state,
		"scare_timer": scare_timer,
		"last_fed_day": last_fed_day,
		"hanging_back": hanging_back,
		"returned": returned,
		"health": health,
		"dead": dead,
		"last_bedded_hours": last_bedded_hours if is_finite(last_bedded_hours) else -1.0,
		"position": SaveUtil.vector2_to_save(global_position),
		"waiting_den": SaveUtil.vector2_to_save(waiting_den) if waiting_den is Vector2 else null,
	}

func apply_save_data(data: Dictionary) -> void:
	companion = SaveUtil.get_bool(data, "companion", false)
	calm_feedings = maxi(SaveUtil.get_int(data, "calm_feedings", 0), 0)
	global_position = SaveUtil.get_vector2(data, "position", global_position)
	scare_timer = maxf(SaveUtil.get_float(data, "scare_timer", 0.0), 0.0)
	last_fed_day = SaveUtil.get_int(data, "last_fed_day", 0)
	hanging_back = companion and SaveUtil.get_bool(data, "hanging_back", false)
	returned = SaveUtil.get_bool(data, "returned", false)
	health = clampf(SaveUtil.get_float(data, "health", tuning.health), 0.0, tuning.health)
	last_bedded_hours = SaveUtil.get_float(data, "last_bedded_hours", -1.0)
	if last_bedded_hours < 0.0:
		last_bedded_hours = -INF
	waiting_den = null
	if data.get("waiting_den") != null and not companion:
		var den := SaveUtil.get_vector2(data, "waiting_den", Vector2.INF)
		if den.is_finite():
			waiting_den = den
	if SaveUtil.get_bool(data, "dead", false):
		_set_dead()
		return
	_offering = false
	velocity = Vector2.ZERO
	var saved_state := SaveUtil.get_int(data, "state", _idle_state())
	if companion:
		state = State.FOLLOW
	elif saved_state >= 0 and saved_state < State.size() and saved_state != State.FOLLOW and saved_state != State.DEAD:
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
	# A resting dog growls as it gets up (see _process_idle); any other
	# dog barks as it starts after you.
	if new_state == State.CHASE and state != State.REST:
		Audio.play_at("dog_bark", global_position)
	state = new_state
	if state == State.REST or state == State.ROAM:
		_pick_new_wander_target()

func _get_player() -> Player:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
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
func get_actions(player: Player) -> Array:
	if dead:
		return []
	if companion:
		if not fed_today() and _find_offer_slot(player.inventory) >= 0:
			return [{"label": "Feed it", "callable": feed.bind(player)}]
		return []
	var actions: Array = []
	if not _another_companion() and _find_offer_slot(player.inventory) >= 0:
		actions.append({"label": "Offer food", "callable": offer_food.bind(player)})
	actions.append({"label": "Scare it off", "callable": scare.bind(player)})
	return actions

## Only reached with no actions, i.e. once it's your companion.
func interact(_player_node: Player) -> void:
	if dead:
		Notifier.send("It doesn't move.")
	elif companion:
		Notifier.send("It keeps its distance, watching your hands." if hanging_back else "It stays by you.")

func fed_today() -> bool:
	return last_fed_day >= TimeManager.day

## A companion's daily meal: immediate, no standing still. Rotten food is
## refused (it isn't offered at all).
func feed(player: Player) -> bool:
	if not companion:
		return false
	if fed_today():
		Notifier.send("It's eaten today.")
		return false
	var slot_index := _find_offer_slot(player.inventory)
	if slot_index < 0:
		Notifier.send("You've nothing it will eat.")
		return false
	player.inventory.consume_slot(slot_index, player.inventory.slots[slot_index]["item"])
	last_fed_day = TimeManager.day
	hanging_back = false
	Notifier.send("It wolfs it down and leans against your leg.")
	return true

## Mornings count the days it went unfed. Several mornings slept through at
## once count together (morning_arrived fires once per jump).
func _on_morning(day: int) -> void:
	if not companion:
		return
	var missed := day - 1 - last_fed_day
	if missed >= 2:
		_leave()
	elif missed == 1 and not hanging_back:
		hanging_back = true
		velocity = Vector2.ZERO
		Notifier.send("The dog hangs back this morning. It's hungry.")
		Audio.play_at("dog_whine", global_position)

func _leave() -> void:
	companion = false
	hanging_back = false
	returned = true
	calm_feedings = 0
	velocity = Vector2.ZERO
	global_position = home_position
	_set_state(_idle_state())
	Notifier.send("The dog is gone. Back to the street, maybe.")
	var player := _get_player()
	if player != null:
		player.hope_state.feel("dog_left", tuning.left_hope, 2.0, 72.0)

func offer_food(player: Player) -> bool:
	_met()
	if companion or _another_companion():
		Notifier.send("One dog is already with you.")
		return false
	if _find_offer_slot(player.inventory) < 0:
		Notifier.send("You've nothing a dog would eat.")
		return false
	if not is_in_range(player):
		Notifier.send("Too far away.")
		return false
	if player.is_busy():
		Notifier.send("Your hands are busy.")
		return false
	var runner: ActionRunner = player.action_runner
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
	var runner := player.action_runner
	if runner == null:
		return
	if runner.action_finished.is_connected(_end_offer):
		runner.action_finished.disconnect(_end_offer)
	if runner.action_cancelled.is_connected(_end_offer):
		runner.action_cancelled.disconnect(_end_offer)

func _finish_offer(player: Player) -> void:
	if companion or _another_companion():
		return
	if not is_in_range(player):
		Notifier.send("It won't come that close.")
		return
	var inventory: Inventory = player.inventory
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

func _become_companion(player: Player) -> void:
	companion = true
	hanging_back = false
	last_fed_day = TimeManager.day
	_set_state(State.FOLLOW)
	velocity = Vector2.ZERO
	Notifier.send("It falls in behind you.")
	var hope := player.hope_state
	if hope != null:
		hope.feel("dog_tamed", tuning.tame_hope, 1.0, 36.0)

func scare(player: Player) -> void:
	if companion:
		return
	_met()
	if scare_click_cooldown > 0.0:
		Notifier.send("It's still rattled.")
		return
	if global_position.distance_to(player.global_position) > tuning.scare_range:
		return
	scare_click_cooldown = tuning.scare_click_cooldown
	if Rng.roll("dog_scare") <= tuning.scare_chance:
		_scare_off(player.global_position)
		Notifier.send("The dog yelps and backs off!")
		Audio.play_at("dog_whine", global_position)
		if Rng.roll("dog_sprain") <= tuning.sprain_chance:
			player.injury_state.start_sprain()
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

## A feral dog's bite. Only a companion is ever bitten.
func take_bite(amount: float) -> void:
	if dead:
		return
	health = maxf(health - amount, 0.0)
	if health <= 0.0:
		_die()
	else:
		Notifier.send("The feral dog gets its teeth into your dog!")
		Audio.play_at("dog_whine", global_position)

func _die() -> void:
	_set_dead()
	Notifier.send("Your dog lies still in the road. It doesn't get up.")
	var player := _get_player()
	if player != null:
		player.hope_state.feel("dog_died", tuning.died_hope, 2.0, 96.0)

## A life ended (permadeath spec v1 §2.3): the dog is still the world's,
## but it never knew the new person. A dead dog stays as it is. A living one
## heals, forgets (trust, feedings, returned, bedding) and goes idle; if it
## was the companion it is left waiting at `wait_at` (near the body), facing
## `face_at` (the body).
func reset_for_new_survivor(wait_at: Variant = null, face_at: Variant = null) -> void:
	if dead:
		return
	var was_companion := companion
	health = tuning.health
	companion = false
	calm_feedings = 0
	hanging_back = false
	returned = false
	last_fed_day = 0
	last_bedded_hours = -INF
	scare_timer = 0.0
	bite_timer = 0.0
	_offering = false
	velocity = Vector2.ZERO
	waiting_den = null
	if was_companion and wait_at is Vector2:
		global_position = wait_at
		waiting_den = wait_at
		if face_at is Vector2:
			face_toward(face_at)
	state = State.FOLLOW # force _set_state to re-pick a wander target
	_set_state(_idle_state())

## Dead for good: no collision, no thinking, the body stays where it fell.
func _set_dead() -> void:
	dead = true
	waiting_den = null
	companion = false
	hanging_back = false
	_offering = false
	health = 0.0
	state = State.DEAD
	velocity = Vector2.ZERO
	var shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape != null:
		shape.set_deferred("disabled", true)
	if is_instance_valid(_sprite):
		_sprite.flip_v = true
		_sprite.modulate = Color(0.6, 0.6, 0.65)

## The living companion, if another dog is yours.
func _living_companion() -> WildDog:
	for other in get_tree().get_nodes_in_group("dog"):
		if other != self and other is WildDog and (other as WildDog).companion and not (other as WildDog).dead:
			return other
	return null

func _growl_check(delta: float) -> void:
	_growl_timer = maxf(_growl_timer - delta, 0.0)
	if _growl_timer > 0.0:
		return
	for other in get_tree().get_nodes_in_group("dog"):
		if other != self and other is WildDog and not (other as WildDog).dead \
				and global_position.distance_to((other as WildDog).global_position) <= tuning.growl_range:
			Notifier.send("Your dog growls low at something out there.")
			Audio.play_at("dog_growl", global_position)
			_growl_timer = tuning.growl_cooldown
			return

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
	if dead:
		return
	if _offering:
		velocity = Vector2.ZERO
		return
	if companion:
		_growl_check(delta)
	var player := _get_player()
	match state:
		State.FLEE:
			_process_flee(delta)
		State.CHASE:
			_process_chase(player)
		State.FOLLOW:
			_process_follow(player)
		State.SLEEP:
			_process_sleep(player)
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

func _process_follow(player: Player) -> void:
	if not companion:
		_set_state(_idle_state())
		return
	if player == null or hanging_back:
		velocity = Vector2.ZERO
		return
	if TimeManager.is_night() and player.hope_state.is_home() and _bed_down():
		return
	var to_player := player.global_position - global_position
	if to_player.length() <= tuning.follow_stop:
		velocity = Vector2.ZERO
		return
	velocity = to_player.normalized() * tuning.follow_speed

## The bed inside your home, if there is one.
func _home_bed() -> Node2D:
	for bed in get_tree().get_nodes_in_group("bed"):
		for home in get_tree().get_nodes_in_group("home_place"):
			if home.contains((bed as Node2D).global_position):
				return bed
	return null

func _bed_down() -> bool:
	var bed := _home_bed()
	if bed == null:
		return false
	global_position = bed.global_position + tuning.bed_offset
	velocity = Vector2.ZERO
	state = State.SLEEP
	var now := TimeManager.get_total_hours()
	if now - last_bedded_hours >= 12.0:
		last_bedded_hours = now
		Notifier.send("Your dog turns three times and curls up beside the bed.")
		var player := _get_player()
		if player != null:
			player.hope_state.feel("dog_bedded", tuning.bed_hope, 0.5, 8.0)
	return true

func _process_sleep(player: Player) -> void:
	velocity = Vector2.ZERO
	if not companion:
		_set_state(_idle_state())
		return
	if player == null or (TimeManager.is_night() and player.hope_state.is_home()):
		return
	state = State.FOLLOW
	if not player.hope_state.is_home():
		# You went out; it can't find its own way through the door.
		var bed := _home_bed()
		var away := Vector2.DOWN
		if bed != null and player.global_position != bed.global_position:
			away = (player.global_position - bed.global_position).normalized()
		global_position = player.global_position + away * tuning.follow_stop

func _process_chase(player: Player) -> void:
	if companion:
		_set_state(State.FOLLOW)
		velocity = Vector2.ZERO
		return
	if player == null:
		_set_state(_idle_state())
		return
	var to_player := player.global_position - global_position
	if to_player.length() > get_detect_range() * tuning.lose_interest_factor:
		_set_state(_idle_state())
		velocity = Vector2.ZERO
		return
	# It goes for whichever of you is nearer: you, or your dog.
	var pal := _living_companion()
	if pal != null and global_position.distance_to(pal.global_position) < to_player.length():
		var to_pal := pal.global_position - global_position
		if to_pal.length() > tuning.bite_range:
			velocity = to_pal.normalized() * tuning.speed
			return
		velocity = Vector2.ZERO
		if bite_timer <= 0.0:
			bite_timer = tuning.bite_cooldown
			pal.take_bite(tuning.bite_damage)
		return
	if to_player.length() > tuning.bite_range:
		velocity = to_player.normalized() * tuning.speed
		return
	velocity = Vector2.ZERO
	if bite_timer <= 0.0:
		# Bleed first: if the bite collapses the player, the collapse clears
		# injuries and they shouldn't wake up still bleeding.
		player.injury_state.start_bleeding()
		player.set_meta(DeathCause.BITTEN_AT_META, Time.get_ticks_msec())
		player.survival_stats.damage_health(tuning.bite_damage)
		bite_timer = tuning.bite_cooldown
		Notifier.send("The dog bites you! You're bleeding.")
		Audio.play_at("dog_growl", global_position)

func _process_idle(player: Player) -> void:
	if companion:
		_set_state(State.FOLLOW)
		return
	# Dusk wakes a resting stray; dawn sends a roaming one back to its den.
	var idle := _idle_state()
	if idle != state:
		_set_state(idle)
	if player != null and global_position.distance_to(player.global_position) <= get_detect_range():
		_met()
		if state == State.REST:
			Notifier.send("A dog lifts its head and growls.")
			Audio.play_at("dog_growl", global_position)
		_set_state(State.CHASE)
		return
	var to_target := wander_target - global_position
	if to_target.length() < tuning.arrive_distance:
		_pick_new_wander_target()
		to_target = wander_target - global_position
	var speed := tuning.speed * tuning.roam_speed_factor * (0.5 if state == State.REST else 1.0)
	velocity = Vector2.ZERO if to_target.length() < tuning.arrive_distance else to_target.normalized() * speed

## The sprite faces right; flip it when `at` is to its left on screen
## (screen x follows logical x - y).
func face_toward(at: Vector2) -> void:
	if not is_instance_valid(_sprite):
		return
	var dx := (at.x - at.y) - (global_position.x - global_position.y)
	if absf(dx) > 0.5:
		_sprite.flip_h = dx < 0.0

func is_waiting() -> bool:
	return waiting_den is Vector2

## The new survivor has met it: back to its own den and normal behaviour.
func _met() -> void:
	if waiting_den != null:
		waiting_den = null
		_pick_new_wander_target()

func _pick_new_wander_target() -> void:
	if waiting_den is Vector2:
		# Waiting by the body: it stays right there, day and night.
		var r := tuning.rest_radius * WAIT_RADIUS_SCALE
		wander_target = waiting_den + Vector2(Rng.randf_range(-r, r), Rng.randf_range(-r, r))
	elif state == State.REST:
		wander_target = home_position + Vector2(Rng.randf_range(-tuning.rest_radius, tuning.rest_radius),
				Rng.randf_range(-tuning.rest_radius, tuning.rest_radius))
	elif roam_rect.has_area():
		wander_target = Vector2(Rng.randf_range(roam_rect.position.x, roam_rect.end.x),
				Rng.randf_range(roam_rect.position.y, roam_rect.end.y))
	else:
		wander_target = home_position + Vector2(Rng.randf_range(-tuning.wander_radius, tuning.wander_radius),
				Rng.randf_range(-tuning.wander_radius, tuning.wander_radius))
