extends Camera2D

## The projected scene isn't aligned with a top-left-origin viewport the way
## the old flat top-down layout happened to be -- without this, half the
## diamond-shaped projected world falls outside the view. Follows the
## player's logical position through the same isometric projection used for
## every sprite, so the camera always frames what's actually drawn on screen.
var _target: Node2D

func _process(_delta: float) -> void:
	if not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group("player")
	if is_instance_valid(_target):
		global_position = IsoProjection.project(_target.global_position)
