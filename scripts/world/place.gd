extends Area2D
class_name Place

## A named part of the world: your home, a neighbour's house. HopeState uses
## them to know where you are -- indoors or out, at home or not -- and how
## varied your days have been. The first visit to a new place gives a
## little purpose; walking back into one where you found the dead brings
## some of that back (reminder_lore_ids).

@export var place_id := ""
@export var indoors := true
@export var is_home := false
@export var purpose := 3.0
@export var reminder_lore_ids: PackedStringArray = []
## Where a survivor whose home this is wakes up, from the Place's centre.
## Keep it clear of furniture.
@export var spawn_offset := Vector2.ZERO
## Which region of the map this is in (permadeath spec v1 §4.2).
@export var zone_id := "zone_a"
## A room a new survivor can wake up in (a home for a later life).
@export var survivor_home := false

func _ready() -> void:
	monitorable = false
	add_to_group("place")
	if is_home:
		add_to_group("home_place")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

## Home belongs to the current life (LifeState), not to the house: a later
## survivor's house becomes home and the first one stops being it.
func set_home(value: bool) -> void:
	is_home = value
	if value:
		add_to_group("home_place")
	elif is_in_group("home_place"):
		remove_from_group("home_place")

func spawn_point() -> Vector2:
	return global_position + spawn_offset

## True if a logical (global) point lies inside this place's shape.
func contains(point: Vector2) -> bool:
	for child in get_children():
		if child is CollisionShape2D and child.shape is RectangleShape2D:
			var size: Vector2 = child.shape.size
			if Rect2(child.global_position - size * 0.5, size).has_point(point):
				return true
	return false

func _hope(body: Node) -> HopeState:
	if not body.is_in_group("player"):
		return null
	return body.get_node_or_null("HopeState")

func _on_body_entered(body: Node) -> void:
	var hope := _hope(body)
	if hope != null:
		hope.entered_place(self)

func _on_body_exited(body: Node) -> void:
	var hope := _hope(body)
	if hope != null:
		hope.exited_place(self)
