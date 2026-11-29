extends Node2D

## Tiles a rectangular logical-space area with projected diamond floor
## sprites, once, at _ready. Purely cosmetic background -- it does not imply
## a gameplay grid; entities keep moving freely in logical space.
@export var tile_texture: Texture2D
@export var origin := Vector2.ZERO
@export var area_size := Vector2(320, 224)
@export var tile_step := 64.0

func _ready() -> void:
	if tile_texture == null:
		return
	# Tiles are centred half a step in, so the floor starts exactly at origin
	# instead of overhanging the walls by half a tile.
	var cols := int(ceil(area_size.x / tile_step))
	var rows := int(ceil(area_size.y / tile_step))
	for row in rows:
		for col in cols:
			var logical := origin + Vector2((col + 0.5) * tile_step, (row + 0.5) * tile_step)
			var tile := Sprite2D.new()
			tile.texture = tile_texture
			tile.position = IsoProjection.project(logical)
			add_child(tile)
