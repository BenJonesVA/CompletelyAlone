extends "res://scripts/interactable.gd"
class_name Door

## A door (or gate) in a gap in a wall. A child Blocker StaticBody2D stops
## you walking through while it's shut. Locked doors open with the matching
## KeyItem, or can be forced: slow, loud, and it can hurt you -- and a forced
## door is broken for good.

signal state_changed(state: State)

enum State { LOCKED, CLOSED, OPEN, FORCED }

const FORCE_INJURY_CHANCE := 0.25
## Of the injuries: the rest are a wrenched shoulder (a sprain).
const GLASS_CUT_SHARE := 0.6
const GLASS_CUT_DAMAGE := 5.0
const SHOULDER_DAMAGE := 3.0
const PLAYER_HALF_SIZE := Vector2(16, 16)

## Lower case, used in messages: "the front door".
@export var door_name := "door"
@export var starts_locked := false
## Matches KeyItem.key_id. Empty: no key exists, forcing is the only way in.
@export var key_id := ""
@export var force_seconds := 10.0
@export var unlock_seconds := 1.5
@export var closed_texture: Texture2D
@export var open_texture: Texture2D
@export var broken_texture: Texture2D

var state := State.CLOSED

@onready var _blocker_shape: CollisionShape2D = $Blocker/CollisionShape2D
@onready var _sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	add_to_group("saveable")
	state = State.LOCKED if starts_locked else State.CLOSED
	_apply_state()

func get_actions(player: Node) -> Array:
	if state != State.LOCKED:
		return []
	var actions: Array = [{"label": "Try the handle", "callable": _try_handle}]
	if has_key(player):
		actions.append({"label": "Use the key", "callable": _use_key.bind(player)})
	actions.append({"label": "Force it open", "callable": _force.bind(player)})
	return actions

func interact(player: Node) -> void:
	match state:
		State.CLOSED:
			_set_state(State.OPEN)
		State.OPEN:
			if _player_in_doorway(player):
				Notifier.send("You're standing in the doorway.")
				return
			_set_state(State.CLOSED)
		State.FORCED:
			Notifier.send("The %s hangs off its broken hinges. It won't close." % door_name)
		State.LOCKED:
			_try_handle()

func has_key(player: Node) -> bool:
	if key_id == "":
		return false
	for slot in player.get_node("Inventory").slots:
		if slot != null and slot["item"] is KeyItem and slot["item"].key_id == key_id:
			return true
	return false

func _try_handle() -> void:
	Notifier.send("The %s is locked." % door_name)

func _use_key(player: Node) -> void:
	player.get_node("ActionRunner").start("Unlocking the %s" % door_name, unlock_seconds, _on_unlocked)

func _on_unlocked() -> void:
	_set_state(State.OPEN)
	Notifier.send("The key turns. The %s opens." % door_name)

func _force(player: Node) -> void:
	Notifier.send("You throw your shoulder into the %s. It's loud." % door_name)
	player.get_node("ActionRunner").start("Forcing the %s" % door_name, force_seconds, _on_forced.bind(player), true)

func _on_forced(player: Node) -> void:
	_set_state(State.FORCED)
	# Poor focus when you're low makes it easier to get hurt.
	var hope: HopeState = player.get_node_or_null("HopeState")
	var injury_chance := FORCE_INJURY_CHANCE - (hope.get_skill_modifier() if hope != null else 0.0)
	if randf() >= injury_chance:
		Notifier.send("The frame splinters and the %s gives way." % door_name)
		return
	var injuries: InjuryState = player.get_node("InjuryState")
	var stats: SurvivalStats = player.get_node("SurvivalStats")
	if randf() < GLASS_CUT_SHARE:
		# Bleeding first: damage_health can collapse you, and a collapse
		# clears injuries -- see wild_dog.gd.
		injuries.start_bleeding()
		stats.damage_health(GLASS_CUT_DAMAGE)
		Notifier.send("The door gives way and glass slices your arm. You're bleeding.")
	else:
		injuries.start_sprain()
		stats.damage_health(SHOULDER_DAMAGE)
		Notifier.send("The door gives way and you wrench your shoulder badly.")

func _player_in_doorway(player: Node2D) -> bool:
	var shape := _blocker_shape.shape as RectangleShape2D
	if shape == null:
		return false
	var door_rect := Rect2(_blocker_shape.global_position - shape.size * 0.5, shape.size)
	var player_rect := Rect2(player.global_position - PLAYER_HALF_SIZE, PLAYER_HALF_SIZE * 2.0)
	return door_rect.intersects(player_rect)

func _set_state(new_state: State) -> void:
	state = new_state
	_apply_state()
	state_changed.emit(state)

func _apply_state() -> void:
	var passable := state == State.OPEN or state == State.FORCED
	_blocker_shape.set_deferred("disabled", passable)
	var texture: Texture2D = closed_texture
	if state == State.OPEN:
		texture = open_texture
	elif state == State.FORCED:
		texture = broken_texture
	if texture != null:
		_sprite.texture = texture

func get_save_data() -> Dictionary:
	return {"state": state}

func apply_save_data(data: Dictionary) -> void:
	var saved := SaveUtil.get_int(data, "state", state)
	if saved >= 0 and saved < State.size():
		state = saved as State
	_apply_state()
