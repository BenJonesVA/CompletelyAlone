extends Node2D

## Draws projected wall (or fence) sprites along every rectangle collision
## shape of a sibling StaticBody2D, so each building defines its walls once
## -- as collision -- and the art can't drift from it. Purely cosmetic.
##
## The sprites live in the Y-sorted VisualLayer so the player and dog can be
## hidden behind a wall, and any wall standing between the camera and the
## player fades out (Zomboid-style) so you can always see yourself and the
## room you're in.
##
## Two fade rules (Visual Style Guide v1):
##  - Indoors (the player is inside this building's Place): every wall of the
##    building that is in front of the player's feet fades -- shell and
##    partitions -- so the whole room shows, not a patch of it.
##  - Outdoors: walls inside an ellipse in front of the player fade, so you
##    can see yourself against a house you're walking past.
## The same rules also run around the interactable you are working at (under
## the cursor, or the one you just clicked while your hands are busy), so a
## cupboard on the near wall isn't hidden behind it.

@export var wall_texture: Texture2D
## Recolours this building's (or fence's) wall sprites; components above 1.0
## brighten (style guide "Zone B: somewhere else"). Alpha is ignored: the fade
## only ever writes modulate.a, so the colour survives it.
@export var wall_tint := Color(1, 1, 1, 1)
## The StaticBody2D whose RectangleShape2D children are the walls.
@export var walls_path: NodePath = ^"../Walls"
@export var spacing := 32.0
@export var fades := true
## The building's Place, which says whether the player is inside it.
@export var place_path: NodePath = ^"../Place"

## Outdoors: walls fade inside the screen-space ellipse
## |dx| / FADE_HALF_WIDTH + max(dy, 0) / FADE_DEPTH < 1 with dy > -FADE_BEHIND,
## where d is the wall's offset from the player's feet.
const FADE_HALF_WIDTH := 96.0
const FADE_DEPTH := 140.0
const FADE_BEHIND := 8.0
const FADED_ALPHA_OUTDOORS := 0.18
## Indoors: every wall of the building whose y is below the player's feet
## minus this much (so a wall just level with you stays solid).
const INDOOR_FADE_MARGIN := 8.0
const FADED_ALPHA_INDOORS := 0.15
## Exponential-lerp rates: ~0.18 s to faded, ~0.28 s back to solid.
const FADE_SPEED_OUT := 12.0
const FADE_SPEED_IN := 7.0
## The wall cubes are 40x44 (cropped from 40x60: Visual Style Guide v1). The
## sprite is centred on the projected ground point, so the shorter art is
## pushed down by half the 16 px that was cut to keep the bottom diamond on
## the ground. Textures of any other size (the fence) are left as drawn.
const WALL_ART_SIZE := Vector2(40, 44)
const WALL_ART_OFFSET := Vector2(0, 8)
## An interactable counts as the focus while the cursor is on it and the
## player is within this many times its interact range.
const FOCUS_RANGE_FACTOR := 1.5
## A wall's art counts as overlapping the player only where it is solid: the
## cube's top and bottom corners are transparent, so shrink its rect by this.
const OCCLUSION_SHRINK := Vector2(8, 4)
## Beyond the fade box plus this much, a building's walls are left alone.
const FADE_SKIP_MARGIN := 48.0

var _sprites: Array[Sprite2D] = []
var _place: Node
## Lowest sprite alpha as of the last update, for the player outline.
var _min_alpha := 1.0
var _player: Node2D
## Screen-space bounds of the sprites, grown by the fade box: a player
## outside it can't fade any of them.
var _fade_bounds := Rect2()
var _all_opaque := true

func _ready() -> void:
	# Deferred: global transforms are settled and VisualLayer can take
	# children once the scene tree has finished building.
	add_to_group("iso_walls")
	call_deferred("_build")

## Logical-space rectangles of every wall shape.
func get_sprites() -> Array[Sprite2D]:
	return _sprites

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
	_place = get_node_or_null(place_path)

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
		sprite.modulate = Color(wall_tint.r, wall_tint.g, wall_tint.b, 1.0)
		if wall_texture.get_size() == WALL_ART_SIZE:
			sprite.offset = WALL_ART_OFFSET
		parent.add_child(sprite)
		sprite.global_position = IsoProjection.project(logical)
		_sprites.append(sprite)

## True while the player stands inside this building.
func player_is_inside() -> bool:
	return _place != null and _place.indoors and is_instance_valid(_player) \
			and _place.contains(_player.global_position)

## The alpha a wall at a screen position should settle at. `reference` is the
## projected position of whatever must stay visible (the player's feet).
static func fade_target(wall_pos: Vector2, reference: Vector2, indoors: bool) -> float:
	var d := wall_pos - reference
	if indoors:
		return FADED_ALPHA_INDOORS if d.y > -INDOOR_FADE_MARGIN else 1.0
	if d.y > -FADE_BEHIND and absf(d.x) / FADE_HALF_WIDTH + maxf(d.y, 0.0) / FADE_DEPTH < 1.0:
		return FADED_ALPHA_OUTDOORS
	return 1.0

## The screen rectangle a wall sprite's art covers.
static func art_rect(sprite: Sprite2D) -> Rect2:
	var size := sprite.texture.get_size()
	return Rect2(sprite.global_position + sprite.offset - size * 0.5, size)

## Highest alpha among this building's walls that are drawn in front of
## something standing at `ground` (a larger y sorts on top) and overlap `rect`
## (screen space); -1.0 when nothing is in the way. The player's outline uses it.
func occlusion_of(rect: Rect2, ground: Vector2) -> float:
	if _sprites.is_empty() or not _fade_bounds.has_point(ground):
		return -1.0
	var best := -1.0
	for sprite in _sprites:
		if sprite.global_position.y <= ground.y:
			continue
		if art_rect(sprite).grow_individual(-OCCLUSION_SHRINK.x, -OCCLUSION_SHRINK.y, -OCCLUSION_SHRINK.x, -OCCLUSION_SHRINK.y).intersects(rect):
			best = maxf(best, sprite.modulate.a)
	return best

## Projected ground position of the interactable being worked at, or
## Vector2.INF. Looked up once per frame for every building.
static var _focus_frame := -1
static var _focus_cache := Vector2.INF

func _focus_screen_position() -> Vector2:
	var frame := Engine.get_process_frames()
	if frame == _focus_frame:
		return _focus_cache
	_focus_frame = frame
	_focus_cache = Vector2.INF
	var player_logical := _player.global_position
	var mouse_logical := IsoProjection.unproject(get_global_mouse_position())
	var best: Node2D = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("interactable"):
		var item := node as Node2D
		if item == null or not item.is_visible_in_tree():
			continue
		var distance := mouse_logical.distance_to(item.global_position)
		if distance <= item.click_radius and distance < best_distance \
				and item.global_position.distance_to(player_logical) <= item.interact_range * FOCUS_RANGE_FACTOR:
			best = item
			best_distance = distance
	if best == null and _player.has_method("is_busy") and _player.is_busy():
		# (get_meta with a null default logs an error; check first.)
		var remembered: Variant = _player.get_meta("last_interactable") if _player.has_meta("last_interactable") else null
		if is_instance_valid(remembered):
			best = remembered as Node2D
	if best != null:
		_focus_cache = IsoProjection.project(best.global_position)
	return _focus_cache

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
			_min_alpha = 1.0
		return
	_all_opaque = false
	var indoors := player_is_inside()
	var focus := _focus_screen_position()
	_min_alpha = 1.0
	for sprite in _sprites:
		var target := fade_target(sprite.global_position, player_screen, indoors)
		if focus != Vector2.INF:
			target = minf(target, fade_target(sprite.global_position, focus, indoors))
		var speed := FADE_SPEED_OUT if target < sprite.modulate.a else FADE_SPEED_IN
		sprite.modulate.a = lerpf(sprite.modulate.a, target, clampf(speed * delta, 0.0, 1.0))
		_min_alpha = minf(_min_alpha, sprite.modulate.a)
