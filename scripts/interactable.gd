extends Area2D
class_name Interactable

@export var interact_range := 64.0
@export var click_radius := 28.0

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var logical_click := IsoProjection.unproject(get_global_mouse_position())
	if logical_click.distance_to(global_position) > click_radius:
		return
	get_viewport().set_input_as_handled()
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	if player.get_node("ProcedureRunner").is_active:
		Notifier.send("Your hands are busy treating yourself.")
		return
	if global_position.distance_to(player.global_position) > interact_range:
		Notifier.send("Too far away.")
		return
	interact(player)

func interact(_player: Node) -> void:
	pass
