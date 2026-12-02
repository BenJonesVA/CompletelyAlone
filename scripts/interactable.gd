extends Area2D
class_name Interactable

@export var interact_range := 64.0
@export var click_radius := 28.0

## Walls fade for whatever you are working at (iso_walls.gd): every
## Interactable is in this group, and the last one clicked is remembered on
## the player while its hands are busy.
const GROUP := "interactable"
const LAST_CLICKED_META := "last_interactable"

func _enter_tree() -> void:
	add_to_group(GROUP)

func _unhandled_input(event: InputEvent) -> void:
	if not is_left_click(event):
		return
	if not is_visible_in_tree():
		return
	var logical_click := IsoProjection.unproject(get_global_mouse_position())
	if logical_click.distance_to(global_position) > click_radius:
		return
	get_viewport().set_input_as_handled()
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	dispatch_click(self, player)

static func is_left_click(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT

## What a click on a world object does once it has hit: busy and range
## checks, then interact() / the one action / the context menu. Shared with
## clickables that can't extend Interactable (a dog is a CharacterBody2D);
## target needs is_in_range(), get_actions() and interact().
static func dispatch_click(target: Node, player: Player) -> void:
	player.set_meta(LAST_CLICKED_META, target)
	if player.is_busy():
		Notifier.send("Your hands are busy.")
		return
	if not target.is_in_range(player):
		Notifier.send("Too far away.")
		return
	var actions: Array = target.get_actions(player)
	if actions.is_empty():
		target.interact(player)
	elif actions.size() == 1:
		actions[0]["callable"].call()
	else:
		var menu := target.get_tree().get_first_node_in_group("context_menu")
		if menu != null:
			menu.show_actions(actions, target, player)

func is_in_range(player: Node2D) -> bool:
	return global_position.distance_to(player.global_position) <= interact_range

## Single-action objects leave this empty and override interact(). Objects
## with a choice (a locked door: try it, use a key, force it) return
## [{"label": String, "callable": Callable}, ...]; two or more open the
## context menu.
func get_actions(_player: Player) -> Array:
	return []

func interact(_player: Player) -> void:
	pass
