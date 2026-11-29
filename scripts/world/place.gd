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

func _ready() -> void:
	monitorable = false
	if is_home:
		add_to_group("home_place")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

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
