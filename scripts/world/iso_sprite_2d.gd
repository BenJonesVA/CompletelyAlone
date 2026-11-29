class_name IsoSprite2D
extends Sprite2D

## Visual-only: reparents into the scene's VisualLayer so Y-sort can order it
## against every other entity's sprite, then every frame projects its logical
## owner's position into isometric screen space. Logical/physics position
## (on the owner CharacterBody2D/Area2D) is never touched.
@export var visual_offset := Vector2.ZERO

var _logical_owner: Node2D

func _ready() -> void:
	_logical_owner = get_parent() as Node2D
	# The scene tree is still being built while every node's _ready() runs;
	# reparenting here directly would hit a busy parent. Defer it a frame.
	call_deferred("_reparent_to_visual_layer")

func _reparent_to_visual_layer() -> void:
	var layer := get_tree().current_scene.get_node_or_null("VisualLayer")
	if layer == null:
		push_warning("IsoSprite2D: no VisualLayer node in current scene; staying nested, no projection applied.")
		return
	get_parent().remove_child(self)
	layer.add_child(self)

func _process(_delta: float) -> void:
	if is_instance_valid(_logical_owner):
		global_position = IsoProjection.project(_logical_owner.global_position) + visual_offset
