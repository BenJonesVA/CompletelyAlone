extends Node2D

## Tiles home.tscn's wall/fence rectangles (matching the Walls StaticBody2D
## collision layout) with projected wall-art sprites. Purely cosmetic --
## collision shapes are untouched and live elsewhere.
##
## The sprites live in the Y-sorted VisualLayer so the player and dog can be
## hidden behind a wall, and any wall standing between the camera and the
## player fades out (Zomboid-style) so you can always see yourself and the
## room you're in.
const WALL_RECTS: Array[Rect2] = [
	Rect2(Vector2(-16, -16), Vector2(352, 16)),   # Top
	Rect2(Vector2(-16, 224), Vector2(152, 16)),   # BottomLeft
	Rect2(Vector2(184, 224), Vector2(152, 16)),   # BottomRight
	Rect2(Vector2(-16, -16), Vector2(16, 256)),   # Left
	Rect2(Vector2(320, -16), Vector2(16, 256)),   # Right
	Rect2(Vector2(-16, 240), Vector2(16, 200)),   # YardLeft (fence)
	Rect2(Vector2(320, 240), Vector2(16, 200)),   # YardRight (fence)
	Rect2(Vector2(-16, 440), Vector2(352, 16)),   # YardBottom (fence)
]
const WALL_SPACING := 32.0

## Screen-space box in front of the player in which walls fade.
const FADE_HALF_WIDTH := 56.0
const FADE_DEPTH := 72.0
const FADED_ALPHA := 0.3
const FADE_SPEED := 8.0

@export var wall_texture: Texture2D

var _sprites: Array[Sprite2D] = []

func _ready() -> void:
	if wall_texture == null:
		return
	for rect in WALL_RECTS:
		_tile_wall(rect)
	call_deferred("_move_to_visual_layer")

func _tile_wall(rect: Rect2) -> void:
	var horizontal := rect.size.x >= rect.size.y
	var length: float = rect.size.x if horizontal else rect.size.y
	var count: int = max(1, int(round(length / WALL_SPACING)))
	for i in count:
		var t := (float(i) + 0.5) / float(count)
		var logical: Vector2
		if horizontal:
			logical = Vector2(rect.position.x + t * rect.size.x, rect.position.y + rect.size.y * 0.5)
		else:
			logical = Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + t * rect.size.y)
		var sprite := Sprite2D.new()
		sprite.texture = wall_texture
		sprite.position = IsoProjection.project(logical)
		add_child(sprite)
		_sprites.append(sprite)

func _move_to_visual_layer() -> void:
	var layer := get_tree().current_scene.get_node_or_null("VisualLayer")
	if layer == null:
		return
	for sprite in _sprites:
		remove_child(sprite)
		layer.add_child(sprite)

func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	var player_screen := IsoProjection.project(player.global_position)
	var blend: float = clamp(FADE_SPEED * delta, 0.0, 1.0)
	for sprite in _sprites:
		var d := sprite.position - player_screen
		var in_front := d.y > 0.0 and d.y < FADE_DEPTH and absf(d.x) < FADE_HALF_WIDTH
		var target := FADED_ALPHA if in_front else 1.0
		sprite.modulate.a = lerpf(sprite.modulate.a, target, blend)
