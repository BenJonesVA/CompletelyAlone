extends Node2D

## Tiles home.tscn's wall/fence rectangles (matching the Walls StaticBody2D
## collision layout) with projected wall-art sprites, once, at _ready.
## Purely cosmetic -- collision shapes are untouched and live elsewhere.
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

@export var wall_texture: Texture2D

func _ready() -> void:
	if wall_texture == null:
		return
	for rect in WALL_RECTS:
		_tile_wall(rect)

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
