extends Node2D

## Tiles a rectangular logical-space area with projected diamond floor
## sprites, once. The area starts at this node's own (logical) position plus
## origin, so a floor inside a building scene moves with the building.
## Purely cosmetic background -- it does not imply a gameplay grid; entities
## keep moving freely in logical space. Put floors earlier in the tree than
## VisualLayer so they draw underneath everything.
@export var tile_texture: Texture2D
@export var origin := Vector2.ZERO
@export var area_size := Vector2(320, 224)
@export var tile_step := 64.0
## Tints every tile (the yard's lawn is pulled toward a muted olive).
@export var tile_modulate := Color(1, 1, 1, 1)

func _ready() -> void:
	if tile_texture == null:
		return
	var start := global_position + origin
	# Tiles are centred half a step in, so the floor starts exactly at origin
	# instead of overhanging the walls by half a tile.
	var cols := int(ceil(area_size.x / tile_step))
	var rows := int(ceil(area_size.y / tile_step))
	for row in rows:
		for col in cols:
			var logical := start + Vector2((col + 0.5) * tile_step, (row + 0.5) * tile_step)
			var tile := Sprite2D.new()
			tile.texture = tile_texture
			tile.modulate = tile_modulate
			add_child(tile)
			tile.global_position = IsoProjection.project(logical)
