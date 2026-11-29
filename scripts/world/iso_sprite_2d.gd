class_name IsoSprite2D
extends Sprite2D

## Visual-only: reparents into the scene's VisualLayer so Y-sort can order it
## against every other entity's sprite (and the walls), then every frame
## projects its logical owner's position into isometric screen space.
## Logical/physics position (on the owner CharacterBody2D/Area2D) is never
## touched.
##
## The node's position is the owner's projected *ground point* and the art is
## shifted by visual_offset via Sprite2D.offset -- so Y-sort compares where
## things stand, not where their (taller or shorter) images happen to centre.
@export var visual_offset := Vector2.ZERO
## Lies on the ground (glass, a doormat): stays where it is in the tree so it
## draws with the floors, under everything that stands up.
@export var flat := false

var _logical_owner: Node2D

func _ready() -> void:
	_logical_owner = get_parent() as Node2D
	offset = visual_offset
	if flat:
		return
	# The scene tree is still being built while every node's _ready() runs;
	# reparenting here directly would hit a busy parent. Defer it a frame.
	call_deferred("_reparent_to_visual_layer")

func _reparent_to_visual_layer() -> void:
	if not is_inside_tree():
		return
	var layer := get_tree().current_scene.get_node_or_null("VisualLayer")
	if layer == null:
		push_warning("IsoSprite2D: no VisualLayer node in current scene; staying nested, no projection applied.")
		return
	get_parent().remove_child(self)
	layer.add_child(self)

func _process(_delta: float) -> void:
	if is_instance_valid(_logical_owner):
		global_position = IsoProjection.project(_logical_owner.global_position)
