class_name NightLight
extends PointLight2D

## A small warm pool of light that only exists at night (Visual Style Guide v1,
## P1): the dim lantern the player carries and the glow of the stove. Energy
## is energy_at_night * TimeManager.get_darkness(), with a little irregular
## flicker so it reads as flame, not as a fluorescent tube.
##
## Parent it to an IsoSprite2D (already in projected screen space), never to
## the logical body -- Godot lights use canvas positions. Shadows stay off:
## at 352x472 under software rendering the cost is a few hundred pixels per
## light, an occluder pass is not worth it before release.

## One soft radial gradient shared by every light: white centre, clear edge.
const TEXTURE_SIZE := 256
const ENERGY_FLOOR := 0.01
const DUSK_SCALE := 3.0

@export var energy_at_night := 0.5
## +/- this much energy, as a flicker.
@export var flicker_amount := 0.04
## Roughly this many flickers a second; two sines at unrelated rates make it
## irregular.
@export var flicker_hz := 3.0
## Canvas px radius of the pool (before the node's own scale).
@export var radius := 72.0

static var _shared_texture: GradientTexture2D

var _phase := 0.0

static func shared_texture() -> GradientTexture2D:
	if _shared_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		texture.width = TEXTURE_SIZE
		texture.height = TEXTURE_SIZE
		_shared_texture = texture
	return _shared_texture

func _ready() -> void:
	texture = shared_texture()
	texture_scale = radius / (TEXTURE_SIZE * 0.5)
	shadow_enabled = false
	_phase = randf() * TAU
	_update(0.0)

func _process(delta: float) -> void:
	_phase += delta * TAU * flicker_hz
	_update(_phase)

func _update(phase: float) -> void:
	var darkness := TimeManager.get_darkness()
	enabled = darkness > ENERGY_FLOOR
	if not enabled:
		return
	energy = maxf(energy_at_night * darkness + wobble_at(phase, darkness, flicker_amount), 0.0)

## The flicker as energy: two sines at unrelated rates, scaled by
## clampf(darkness * DUSK_SCALE, 0, 1) so dusk and dawn don't pump (at
## darkness 0.1 the light is 0.085 and a flat +/-0.04 would be 47% of it).
static func wobble_at(phase: float, darkness: float, amount: float) -> float:
	return (sin(phase) * 0.6 + sin(phase * 1.7 + 1.3) * 0.4) * amount * clampf(darkness * DUSK_SCALE, 0.0, 1.0)
