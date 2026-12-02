extends ColorRect

## World/EdgeFog (Visual Style Guide v1, P1 "Map edge"): mist instead of a
## void past the playable area, drawn above VisualLayer and under the HUD.
## The playable area is every IsoFloor in the world (both zones, the road
## between them, the yard and every house), so new floors are covered
## without touching this script. Gaps narrower than CLOSE_GAP between floors
## (the walls between a house and the street) count as playable, so the
## mist only gathers at the real outer edges.
## Day mist is the guide's warm grey, night the deep blue; world.gd blends
## them by darkness and sets the clear colour to the far value.

const DAY_NEAR := Color("847E78")
const DAY_FAR := Color("4A4642")
const NIGHT_NEAR := Color("10192B")
const NIGHT_FAR := Color("080B14")
## Zone B's mist (style guide "Zone B: somewhere else"): cooler. The far
## colours are the guide's fog (#3F4C59 by day, #070D18 at night); the guide
## gives no near colours, so these keep Zone A's near-minus-far step
## ((58, 56, 54) by day, (8, 14, 23) at night) on top of the Zone B far.
const ZONE_B_DAY_NEAR := Color("79848F")
const ZONE_B_DAY_FAR := Color("3F4C59")
const ZONE_B_NIGHT_NEAR := Color("0F1B2F")
const ZONE_B_NIGHT_FAR := Color("070D18")

## Logical px per mask texel.
const CELL := 8.0
## Over the last FADE_INSET px of ground the mist starts; it is solid
## FADE_WIDTH px later (32 px past the edge: past the 16 px walls).
const FADE_INSET := 16.0
const FADE_WIDTH := 48.0
## Near colour at the edge, far colour this far out.
const FAR_WIDTH := 160.0
## Floors closer than this count as one area (the wall between them).
## 80 so a narrow gap between neighbouring houses closes on its own; wider
## ones (the side yards) get a floor of their own.
const CLOSE_GAP := 80.0
## Mask extends this far past the floors; beyond it the shader is all far.
const MASK_PAD := 256.0
## The rect covers the map plus this much (canvas px).
const MARGIN := 1200.0

const ISO_FLOOR := preload("res://scripts/world/iso_floor.gd")

var mask_origin := Vector2.ZERO
var mask_cells := Vector2i.ZERO
var rects: Array[Rect2] = []
var _inside: PackedFloat32Array
var _outside: PackedFloat32Array
var _material: ShaderMaterial

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Lantern and stove light must not brighten the mist.
	light_mask = 0
	z_index = 50
	_material = ShaderMaterial.new()
	_material.shader = load("res://assets/shaders/edge_fog.gdshader")
	material = _material
	color = Color.WHITE
	rebuild.call_deferred()

## Collects the floors and rebuilds the mask (called once the world exists).
func rebuild() -> void:
	rects = _collect_floor_rects()
	if rects.is_empty():
		return
	var bounds: Rect2 = rects[0]
	for r in rects:
		bounds = bounds.merge(r)
	bounds = bounds.grow(MASK_PAD)
	mask_origin = bounds.position
	mask_cells = Vector2i(ceili(bounds.size.x / CELL), ceili(bounds.size.y / CELL))
	_build_mask()
	var image := Image.create_empty(mask_cells.x, mask_cells.y, false, Image.FORMAT_RGF)
	for y in mask_cells.y:
		for x in mask_cells.x:
			var i := y * mask_cells.x + x
			image.set_pixel(x, y, Color(_inside[i], _outside[i], 0.0))
	_material.set_shader_parameter("mask", ImageTexture.create_from_image(image))
	_material.set_shader_parameter("mask_origin", mask_origin)
	_material.set_shader_parameter("mask_size", Vector2(mask_cells) * CELL)
	_material.set_shader_parameter("fade_inset", FADE_INSET)
	_material.set_shader_parameter("fade_width", FADE_WIDTH)
	_material.set_shader_parameter("far_width", FAR_WIDTH)
	# Cover the mask's projection plus MARGIN.
	var corners := [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]
	var canvas := Rect2(IsoProjection.project(corners[0]), Vector2.ZERO)
	for c in corners:
		canvas = canvas.expand(IsoProjection.project(c))
	canvas = canvas.grow(MARGIN)
	position = canvas.position
	size = canvas.size

## Day/night colours; `ambient` is the CanvasModulate colour, divided out so
## the mist lands on the guide's values after the world is tinted.
## `zone_mix` (0 Zone A .. 1 Zone B, by the player's x -- see world.gd) blends
## the two zones' mist, the same way it blends the clear colour behind it.
func set_colors(darkness: float, ambient: Color, zone_mix := 0.0) -> void:
	_material.set_shader_parameter("near_color", _compensate(near_color(darkness, zone_mix), ambient))
	_material.set_shader_parameter("far_color", _compensate(far_color(darkness, zone_mix), ambient))

static func near_color(darkness: float, zone_mix := 0.0) -> Color:
	return DAY_NEAR.lerp(NIGHT_NEAR, darkness).lerp(ZONE_B_DAY_NEAR.lerp(ZONE_B_NIGHT_NEAR, darkness), zone_mix)

static func far_color(darkness: float, zone_mix := 0.0) -> Color:
	return DAY_FAR.lerp(NIGHT_FAR, darkness).lerp(ZONE_B_DAY_FAR.lerp(ZONE_B_NIGHT_FAR, darkness), zone_mix)

static func _compensate(target: Color, ambient: Color) -> Color:
	return Color(minf(target.r / maxf(ambient.r, 0.01), 1.0), minf(target.g / maxf(ambient.g, 0.01), 1.0),
			minf(target.b / maxf(ambient.b, 0.01), 1.0), 1.0)

## The mist's alpha at a logical point -- the shader's formula on the CPU
## copy of the mask (nearest texel), for tests and gameplay queries.
func alpha_at(logical: Vector2) -> float:
	var d := _distances_at(logical)
	var signed_out := d.y - d.x
	return smoothstep(-FADE_INSET, FADE_WIDTH - FADE_INSET, signed_out)

func _distances_at(logical: Vector2) -> Vector2:
	var cell := Vector2i(floori((logical.x - mask_origin.x) / CELL), floori((logical.y - mask_origin.y) / CELL))
	if cell.x < 0 or cell.y < 0 or cell.x >= mask_cells.x or cell.y >= mask_cells.y:
		return Vector2(0.0, 1.0e4)
	var i := cell.y * mask_cells.x + cell.x
	return Vector2(_inside[i], _outside[i])

func _collect_floor_rects() -> Array[Rect2]:
	var found: Array[Rect2] = []
	var world := get_parent().get_node_or_null("World")
	if world == null:
		return found
	var stack: Array = [world]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node.get_script() == ISO_FLOOR:
			found.append(Rect2(node.global_position + node.origin, node.area_size))
		stack.append_array(node.get_children())
	return found

func _build_mask() -> void:
	var n := mask_cells.x * mask_cells.y
	var solid := PackedByteArray()
	solid.resize(n)
	for r in rects:
		var x0 := clampi(floori((r.position.x - mask_origin.x) / CELL), 0, mask_cells.x)
		var x1 := clampi(ceili((r.end.x - mask_origin.x) / CELL), 0, mask_cells.x)
		var y0 := clampi(floori((r.position.y - mask_origin.y) / CELL), 0, mask_cells.y)
		var y1 := clampi(ceili((r.end.y - mask_origin.y) / CELL), 0, mask_cells.y)
		for y in range(y0, y1):
			for x in range(x0, x1):
				solid[y * mask_cells.x + x] = 1
	# Closing: grow by half the gap, then shrink back.
	var radius := CLOSE_GAP * 0.5
	var grown := _distance_field(solid, 0)
	var dilated := PackedByteArray()
	dilated.resize(n)
	for i in n:
		dilated[i] = 1 if solid[i] == 1 or grown[i] <= radius else 0
	var shrink := _distance_field(dilated, 1)
	var closed := PackedByteArray()
	closed.resize(n)
	for i in n:
		closed[i] = 1 if dilated[i] == 1 and shrink[i] > radius else 0
	_outside = _distance_field(closed, 0)
	_inside = _distance_field(closed, 1)

## Chamfer (3-4) distance, in logical px, from each cell whose value is
## `of` to the nearest cell whose value isn't; 0 for the others.
func _distance_field(cells: PackedByteArray, of: int) -> PackedFloat32Array:
	var w := mask_cells.x
	var h := mask_cells.y
	var big := 1.0e6
	var d := PackedFloat32Array()
	d.resize(w * h)
	for i in w * h:
		d[i] = big if cells[i] == of else 0.0
	var a := CELL
	var b := CELL * 1.41421
	for y in h:
		for x in w:
			var i := y * w + x
			if d[i] == 0.0:
				continue
			var v := d[i]
			if x > 0: v = minf(v, d[i - 1] + a)
			if y > 0:
				v = minf(v, d[i - w] + a)
				if x > 0: v = minf(v, d[i - w - 1] + b)
				if x < w - 1: v = minf(v, d[i - w + 1] + b)
			d[i] = v
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			if d[i] == 0.0:
				continue
			var v := d[i]
			if x < w - 1: v = minf(v, d[i + 1] + a)
			if y < h - 1:
				v = minf(v, d[i + w] + a)
				if x < w - 1: v = minf(v, d[i + w + 1] + b)
				if x > 0: v = minf(v, d[i + w - 1] + b)
			d[i] = v
	# Cells with the value: distance to the boundary is half a cell less
	# than to the nearest other cell's centre.
	for i in w * h:
		if d[i] > 0.0:
			d[i] = maxf(d[i] - CELL * 0.5, 0.0)
	return d
