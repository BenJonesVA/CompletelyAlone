extends Sprite2D

## 1 px outline for the player while a wall is drawn over them (Visual Style
## Guide v1, P1). A child of the player's IsoSprite2D: it copies the art onto
## a texture padded by 1 px, draws only the silhouette edge (and, if the wall
## in the way is still fairly solid, a faint fill) and rides z_index 1 so it
## shows over the wall. Fades in and out at the same speeds as the walls.

const OUTLINE_COLOR_DAY := Color("D7D2C6")
const OUTLINE_COLOR_NIGHT := Color("E8D4A8")
## Walls above this alpha are still dense enough to hide the figure: the
## silhouette gets a faint fill as well.
const DENSE_WALL_ALPHA := 0.2
const FILL_STRENGTH := 0.25
const FADE_SPEED_IN := 12.0
const FADE_SPEED_OUT := 7.0

var _strength := 0.0
var _material: ShaderMaterial
var _owner_sprite: Sprite2D

func _ready() -> void:
	_owner_sprite = get_parent() as Sprite2D
	z_index = 1
	centered = true
	# The parent's own _ready (which applies visual_offset) runs after ours.
	offset = _owner_sprite.get("visual_offset") if _owner_sprite != null else Vector2.ZERO
	_material = ShaderMaterial.new()
	_material.shader = load("res://assets/shaders/occlusion_outline.gdshader")
	material = _material
	if _owner_sprite != null and _owner_sprite.texture != null:
		texture = padded_texture(_owner_sprite.texture)
	visible = false

## The same art on a canvas one pixel bigger on every side.
static func padded_texture(source: Texture2D) -> ImageTexture:
	var image := source.get_image()
	var padded := Image.create(image.get_width() + 2, image.get_height() + 2, false, Image.FORMAT_RGBA8)
	padded.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(1, 1))
	return ImageTexture.create_from_image(padded)

## Highest alpha among walls over the figure, or -1.0 when none.
func _occlusion() -> float:
	if _owner_sprite == null or _owner_sprite.texture == null:
		return -1.0
	var size := _owner_sprite.texture.get_size()
	var rect := Rect2(_owner_sprite.global_position + _owner_sprite.offset - size * 0.5, size)
	var best := -1.0
	for walls in get_tree().get_nodes_in_group("iso_walls"):
		best = maxf(best, walls.occlusion_of(rect, _owner_sprite.global_position))
	return best

func _process(delta: float) -> void:
	var occlusion := _occlusion()
	var target := 1.0 if occlusion >= 0.0 else 0.0
	var speed := FADE_SPEED_IN if target > _strength else FADE_SPEED_OUT
	_strength = lerpf(_strength, target, clampf(speed * delta, 0.0, 1.0))
	visible = _strength > 0.01
	if not visible:
		return
	var darkness := TimeManager.get_darkness()
	_material.set_shader_parameter("outline_color", OUTLINE_COLOR_DAY.lerp(OUTLINE_COLOR_NIGHT, darkness))
	_material.set_shader_parameter("strength", _strength)
	_material.set_shader_parameter("fill", FILL_STRENGTH if occlusion > DENSE_WALL_ALPHA else 0.0)
