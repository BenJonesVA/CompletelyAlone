extends PopupMenu

## Opens at the mouse with an Interactable's choices (Interactable.get_actions).
## World objects find it through the "context_menu" group, so none of them
## needs a reference to the HUD.

var _actions: Array = []
## Untyped: doors and cupboards are Interactables, a dog is a CharacterBody2D.
## Both implement is_in_range().
var _target
var _player: Player

func _ready() -> void:
	add_to_group("context_menu")
	id_pressed.connect(_on_id_pressed)

func show_actions(actions: Array, target, player: Player) -> void:
	_actions = actions
	_target = target
	_player = player
	clear()
	for i in actions.size():
		add_item(actions[i]["label"], i)
	var mouse := Vector2i(get_viewport().get_mouse_position())
	popup(Rect2i(mouse, Vector2i.ZERO))

func _on_id_pressed(id: int) -> void:
	if id < 0 or id >= _actions.size() or not is_instance_valid(_target):
		return
	# Time passed while the menu was open -- the world kept moving.
	if _player.is_busy():
		Notifier.send("Your hands are busy.")
		return
	if not _target.is_in_range(_player):
		Notifier.send("Too far away.")
		return
	_actions[id]["callable"].call()
