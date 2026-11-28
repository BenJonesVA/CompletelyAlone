extends Area2D
class_name Interactable

@export var interact_range := 64.0

func _ready() -> void:
	input_event.connect(_on_input_event)

func _on_input_event(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var player := get_tree().get_first_node_in_group("player")
		if player and global_position.distance_to(player.global_position) <= interact_range:
			interact(player)

func interact(_player: Node) -> void:
	pass
