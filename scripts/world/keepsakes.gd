extends Node2D
class_name Keepsakes

## Every keepsake the player has set down, anywhere in the world, and the
## placing itself: using a keepsake from the bag shows a ghost of it under
## the mouse; a left click within reach puts it down there, a right click
## or Esc cancels. Saved as item + position.

const REACH := 64.0
const GHOST_ALPHA := 0.55

var _placing: KeepsakeItem
var _player: Node2D
var _ghost: Sprite2D

func _ready() -> void:
	add_to_group("keepsake_placer")
	add_to_group("saveable")

func is_placing() -> bool:
	return _placing != null

func begin(item: KeepsakeItem, player: Node2D) -> void:
	cancel()
	_placing = item
	_player = player
	_ghost = Sprite2D.new()
	_ghost.texture = item.placed_texture
	_ghost.offset = item.placed_offset
	_ghost.modulate = Color(1, 1, 1, GHOST_ALPHA)
	_ghost.z_index = 100
	add_child(_ghost)
	Notifier.send("Click where to put the %s. Right-click to cancel." % item.display_name.to_lower())

func cancel() -> void:
	_placing = null
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null

func _process(_delta: float) -> void:
	if _ghost != null:
		_ghost.global_position = get_global_mouse_position()

func _input(event: InputEvent) -> void:
	if _placing == null:
		return
	if event.is_action_pressed("ui_cancel"):
		cancel()
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouseButton and event.pressed):
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		cancel()
		get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_LEFT and get_viewport().gui_get_hovered_control() == null:
		get_viewport().set_input_as_handled()
		place_at(IsoProjection.unproject(get_global_mouse_position()))

## Puts the keepsake being placed down at a logical position. Public for tests.
func place_at(logical: Vector2) -> PlacedKeepsake:
	if _placing == null:
		return null
	if logical.distance_to(_player.global_position) > REACH:
		Notifier.send("That's too far to reach.")
		return null
	if _player.get_node("Inventory").take_one(_placing) < 0:
		cancel()
		return null
	var placed := spawn(_placing, logical)
	Notifier.send("You set the %s down." % _placing.display_name.to_lower())
	cancel()
	return placed

func spawn(item: KeepsakeItem, logical: Vector2) -> PlacedKeepsake:
	var placed := PlacedKeepsake.new()
	placed.setup(item)
	placed.position = logical
	add_child(placed)
	return placed

func get_placed() -> Array:
	var placed: Array = []
	for child in get_children():
		if child is PlacedKeepsake and not child.is_queued_for_deletion():
			placed.append(child)
	return placed

func get_save_data() -> Dictionary:
	var saved: Array = []
	for placed in get_placed():
		saved.append({"path": placed.item.resource_path, "x": placed.position.x, "y": placed.position.y})
	return {"placed": saved}

func apply_save_data(data: Dictionary) -> void:
	for placed in get_placed():
		# Queue first: PlacedKeepsake frees its reparented sprite on exit only
		# when it's going away for good.
		placed.queue_free()
		remove_child(placed)
	for value in SaveUtil.get_array(data, "placed"):
		var entry := SaveUtil.as_dict(value, "Keepsakes")
		if entry.is_empty():
			continue
		var item := SaveUtil.load_resource(entry.get("path"), func(r): return r is KeepsakeItem, "Keepsakes") as KeepsakeItem
		if item == null:
			continue
		var at := Vector2(SaveUtil.get_float(entry, "x", 0.0), SaveUtil.get_float(entry, "y", 0.0))
		if not (entry.has("x") and entry.has("y")):
			push_warning("Keepsakes: keepsake %s has no saved position, dropping it." % item.resource_path)
			continue
		spawn(item, at)
