class_name IsoSprite2D
extends Sprite2D

## Visual-only: reparents into the scene's VisualLayer so Y-sort can order it
## against every other entity's sprite (and the walls), then every frame
## projects its logical owner's position into isometric screen space.
## Logical/physics position (on the owner CharacterBody2D/Area2D) is never
## touched. Only owners that move (CharacterBody2D) are re-projected every
## frame; anything else is projected once and stops processing -- call
## refresh() after moving one by hand.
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
	if not (_logical_owner is CharacterBody2D):
		set_process(false)
		refresh.call_deferred()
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
	refresh()

## Re-projects from the owner's logical position.
func refresh() -> void:
	if is_instance_valid(_logical_owner) and is_inside_tree():
		global_position = IsoProjection.project(_logical_owner.global_position)

func _process(_delta: float) -> void:
	refresh()
