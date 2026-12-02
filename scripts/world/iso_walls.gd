extends Node2D

## Draws projected wall (or fence) sprites along every rectangle collision
## shape of a sibling StaticBody2D, so each building defines its walls once
## -- as collision -- and the art can't drift from it. Purely cosmetic.
##
## The sprites live in the Y-sorted VisualLayer so the player and dog can be
## hidden behind a wall, and any wall standing between the camera and the
## player fades out (Zomboid-style) so you can always see yourself and the
## room you're in.

@export var wall_texture: Texture2D
## The StaticBody2D whose RectangleShape2D children are the walls.
@export var walls_path: NodePath = ^"../Walls"
@export var spacing := 32.0
@export var fades := true

## Screen-space box in front of the player in which walls fade.
const FADE_HALF_WIDTH := 56.0
const FADE_DEPTH := 72.0
const FADED_ALPHA := 0.3
const FADE_SPEED := 8.0
## The wall cubes are 40x44 (cropped from 40x60: Visual Style Guide v1). The
## sprite is centred on the projected ground point, so the shorter art is
## pushed down by half the 16 px that was cut to keep the bottom diamond on
## the ground. Textures of any other size (the fence) are left as drawn.
const WALL_ART_SIZE := Vector2(40, 44)
const WALL_ART_OFFSET := Vector2(0, 8)
## Beyond the fade box plus this much, a building's walls are left alone.
const FADE_SKIP_MARGIN := 48.0

var _sprites: Array[Sprite2D] = []
var _player: Node2D
## Screen-space bounds of the sprites, grown by the fade box: a player
## outside it can't fade any of them.
var _fade_bounds := Rect2()
var _all_opaque := true

func _ready() -> void:
	# Deferred: global transforms are settled and VisualLayer can take
	# children once the scene tree has finished building.
	call_deferred("_build")

## Logical-space rectangles of every wall shape.
func get_wall_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var body := get_node_or_null(walls_path)
	if body == null:
		return rects
	for child in body.get_children():
		var shape_node := child as CollisionShape2D
		if shape_node == null or not (shape_node.shape is RectangleShape2D):
			continue
		var size: Vector2 = (shape_node.shape as RectangleShape2D).size
		rects.append(Rect2(shape_node.global_position - size * 0.5, size))
	return rects

func _build() -> void:
	if wall_texture == null:
		return
	var layer := get_tree().current_scene.get_node_or_null("VisualLayer")
	for rect in get_wall_rects():
		_tile_wall(rect, layer if layer != null else self)
	if not _sprites.is_empty():
		_fade_bounds = Rect2(_sprites[0].global_position, Vector2.ZERO)
		for sprite in _sprites:
			_fade_bounds = _fade_bounds.expand(sprite.global_position)
		_fade_bounds = _fade_bounds.grow_individual(FADE_HALF_WIDTH + FADE_SKIP_MARGIN, FADE_SKIP_MARGIN,
				FADE_HALF_WIDTH + FADE_SKIP_MARGIN, FADE_DEPTH + FADE_SKIP_MARGIN)

func _tile_wall(rect: Rect2, parent: Node) -> void:
	var horizontal := rect.size.x >= rect.size.y
	var length: float = rect.size.x if horizontal else rect.size.y
	var count: int = max(1, int(round(length / spacing)))
	for i in count:
		var t := (float(i) + 0.5) / float(count)
		var logical: Vector2
		if horizontal:
			logical = Vector2(rect.position.x + t * rect.size.x, rect.position.y + rect.size.y * 0.5)
		else:
			logical = Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + t * rect.size.y)
		var sprite := Sprite2D.new()
		sprite.texture = wall_texture
		if wall_texture.get_size() == WALL_ART_SIZE:
			sprite.offset = WALL_ART_OFFSET
		parent.add_child(sprite)
		sprite.global_position = IsoProjection.project(logical)
		_sprites.append(sprite)

func _process(delta: float) -> void:
	if not fades:
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
		if _player == null:
			return
	var player_screen := IsoProjection.project(_player.global_position)
	if not _fade_bounds.has_point(player_screen):
		# Far away: settle back to opaque once, then skip this building.
		if not _all_opaque:
			for sprite in _sprites:
				sprite.modulate.a = 1.0
			_all_opaque = true
		return
	_all_opaque = false
	var blend: float = clamp(FADE_SPEED * delta, 0.0, 1.0)
	for sprite in _sprites:
		var d := sprite.global_position - player_screen
		var in_front := d.y > 0.0 and d.y < FADE_DEPTH and absf(d.x) < FADE_HALF_WIDTH
		var target := FADED_ALPHA if in_front else 1.0
		sprite.modulate.a = lerpf(sprite.modulate.a, target, blend)
