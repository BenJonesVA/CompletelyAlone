extends LootContainer

## A previous self: someone who lived in this world before you and died
## where this lies (permadeath spec v1 §1.4, §5). Rebuilt from a world.bodies
## record by RemainsHolder; it has no stable scene path, so it is not a
## saveable -- the holder writes its state back onto the record.
##
## Look: the coat with a name stitched in the collar, how long they lasted,
## why, and the last lines of their journal; the first look in a life hits
## hope like the other remains. Search: their bag, a container like any other.

## The covered body (art director, End-screen review P0): 42x23, no blood.
const FLOOR_TEXTURE := preload("res://assets/sprites/iso/previous_self_floor_iso.png")
const FLOOR_OFFSET := Vector2(0, -6)
const BED_TEXTURE := preload("res://assets/sprites/iso/remains_bed_iso.png")
const ISO_SPRITE := preload("res://scripts/world/iso_sprite_2d.gd")
const NIGHT_LIGHT := preload("res://scripts/world/night_light.gd")
## The covered body keeps the survivor's own coat tint, a little cooler:
## modulate = tint * BODY_SHADE (style guide End-screen review).
const BODY_SHADE := Color(0.85, 0.85, 0.90)
## The bed variant has no coat to tint; it stays cold and shared.
const BED_TINT := Color("C7D0E0")
const LORE_PREFIX := "previous_self_"
## This many previous selves in one Place earns the shared line.
const CROWDED_PLACE := 8
const CROWDED_LINE := "Several people have died here."
## A faint cold light so a body can be found at night.
const LIGHT_COLOR := Color(0.62, 0.70, 0.86)
const LIGHT_ENERGY := 0.3
const LIGHT_RADIUS := 36.0

var record: Dictionary = {}
var survivor_name := ""
var body_id := 0
## Set by RemainsHolder: how many previous selves share this one's Place.
var place_crowd := 1
var _sprite: Sprite2D

func _ready() -> void:
	# Deliberately not LootContainer._ready(): not a saveable (no stable path).
	search_seconds = 3.0
	capacity = 16

## Builds this body from a cleaned record (see RemainsHolder.clean_record).
func setup(clean: Dictionary) -> void:
	record = clean
	body_id = clean["id"]
	survivor_name = clean["name"]
	container_name = "%s's things" % survivor_name
	global_position = clean["position"]
	apply_save_data({"searched": clean["looted"], "contents": clean["inventory"]})
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(32, 20)
	shape.shape = rect
	add_child(shape)
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite2D"
	_sprite.set_script(ISO_SPRITE)
	if clean["on_bed"]:
		_sprite.texture = BED_TEXTURE
		_sprite.set("visual_offset", Vector2(0, -8))
		_sprite.modulate = BED_TINT
	else:
		_sprite.texture = FLOOR_TEXTURE
		_sprite.set("visual_offset", FLOOR_OFFSET)
		_sprite.modulate = body_modulate(Survivors.color_from_save(clean.get("tint"), Survivors.FIRST_TINT))
	var light := PointLight2D.new()
	light.name = "ColdLight"
	light.set_script(NIGHT_LIGHT)
	light.color = LIGHT_COLOR
	light.scale = Vector2(1.0, 0.6)
	light.set("energy_at_night", LIGHT_ENERGY)
	light.set("flicker_amount", 0.0)
	light.set("radius", LIGHT_RADIUS)
	_sprite.add_child(light)
	add_child(_sprite)

## The floor body's colour for a survivor tint.
static func body_modulate(tint: Color) -> Color:
	return Color(tint.r * BODY_SHADE.r, tint.g * BODY_SHADE.g, tint.b * BODY_SHADE.b, 1.0)

func get_lore_id() -> String:
	return LORE_PREFIX + str(body_id)

func get_actions(player: Player) -> Array:
	return [
		{"label": "Look", "callable": look.bind(player)},
		{"label": "Go through their things", "callable": interact.bind(player)},
	]

func _on_search_done(player: Player) -> void:
	# Their bag is what they carried, not a loot roll.
	searched = true
	var hope: HopeState = player.hope_state
	if hope != null:
		hope.note_activity("search")
	if contents.is_empty():
		Notifier.send("Their pockets are empty.")
	contents_changed.emit(contents)
	_open_window(player)

func look(player: Player) -> void:
	Notifier.send("Someone lies here, cold. A coat you don't recognise.")
	var discoveries: Discoveries = player.discoveries
	if discoveries != null:
		# The note is runtime-only: record the id, never a resource path.
		discoveries.record(get_lore_id())
	var panel := get_tree().get_first_node_in_group("note_panel")
	if panel != null:
		panel.open(build_note())

## The examine note (spec §5.2): the name in the collar, how long they lasted,
## why, and the last journal lines.
func build_note() -> LoreNote:
	var note := LoreNote.new()
	note.title = "%s's coat" % survivor_name
	var hours: float = maxf(record["died_at_hours"] - record["started_at_hours"], 0.0)
	var lines: PackedStringArray = []
	lines.append("A name is stitched inside the collar: %s. They lasted %s. %s" \
			% [survivor_name, format_survived(hours), record["cause_text"]])
	if not contents.is_empty():
		lines.append("Their things are still with them.")
	if place_crowd >= CROWDED_PLACE:
		lines.append(CROWDED_LINE)
	var journal: Array = record["journal"]
	if not journal.is_empty():
		lines.append("")
		for entry in journal:
			lines.append("\"%s\"" % entry["text"])
	note.body = "\n".join(lines)
	return note

## "3 days, 7 hours" -- the epitaph's wording. Under a day it's just "5 hours"
## (the guide: no "0 days").
static func format_survived(hours: float) -> String:
	var whole := int(floor(hours))
	var days := whole / 24
	var rest := whole % 24
	var day_word := "day" if days == 1 else "days"
	var hour_word := "hour" if rest == 1 else "hours"
	if days == 0:
		return "%d %s" % [rest, hour_word]
	return "%d %s, %d %s" % [days, day_word, rest, hour_word]

## The record with this body's current loot state written back.
func current_record() -> Dictionary:
	var out := record.duplicate(true)
	var saved := get_save_data()
	out["looted"] = saved["searched"]
	out["inventory"] = saved["contents"]
	out["position"] = SaveUtil.vector2_to_save(global_position)
	return out
