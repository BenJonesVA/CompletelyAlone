extends Area2D
class_name Interactable

@export var interact_range := 64.0
@export var click_radius := 28.0

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if not is_visible_in_tree():
		return
	var logical_click := IsoProjection.unproject(get_global_mouse_position())
	if logical_click.distance_to(global_position) > click_radius:
		return
	get_viewport().set_input_as_handled()
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	if player.is_busy():
		Notifier.send("Your hands are busy.")
		return
	if not is_in_range(player):
		Notifier.send("Too far away.")
		return
	var actions := get_actions(player)
	if actions.is_empty():
		interact(player)
	elif actions.size() == 1:
		actions[0]["callable"].call()
	else:
		var menu := get_tree().get_first_node_in_group("context_menu")
		if menu != null:
			menu.show_actions(actions, self, player)

func is_in_range(player: Node2D) -> bool:
	return global_position.distance_to(player.global_position) <= interact_range

## Single-action objects leave this empty and override interact(). Objects
## with a choice (a locked door: try it, use a key, force it) return
## [{"label": String, "callable": Callable}, ...]; two or more open the
## context menu.
func get_actions(_player: Node) -> Array:
	return []

func interact(_player: Node) -> void:
	pass
