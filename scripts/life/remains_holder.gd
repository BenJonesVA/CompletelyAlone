extends Node2D

## Every previous self in the world (permadeath spec v1 §5.3): the source of
## truth is the world.bodies records; this spawns one Remains per record at
## load and when a life ends, and hands the records (with loot state) back
## to SaveManager. Group "remains_holder". Bodies are never despawned,
## capped or merged; ids are never reused.

const REMAINS_SCRIPT := preload("res://scripts/life/remains.gd")
## Bodies closer than this to an earlier one are moved out in a small ring.
const OVERLAP_DISTANCE := 8.0
const RING_STEP := 12.0
const RING_SLOTS := 6

func _ready() -> void:
	add_to_group("remains_holder")

func get_remains() -> Array:
	return get_children().filter(func(c): return c.get_script() == REMAINS_SCRIPT and not c.is_queued_for_deletion())

func get_bodies() -> Array:
	return get_remains().map(func(r): return r.current_record())

## Replaces every body with these records (bad records are skipped).
func apply_bodies(records: Array) -> void:
	for child in get_remains():
		remove_child(child)
		child.queue_free()
	var seen := {}
	for value in records:
		var clean := clean_record(value)
		if clean.is_empty() or seen.has(clean["id"]):
			continue
		seen[clean["id"]] = true
		_spawn(clean)
	_update_crowds()

## Adds one new body (a life just ended). Returns the Remains, or null if
## the record is unusable or its id is already in the world.
func add_body(value: Variant) -> Node:
	var clean := clean_record(value)
	if clean.is_empty() or has_body(clean["id"]):
		return null
	var remains := _spawn(clean)
	_update_crowds()
	return remains

func has_body(id: int) -> bool:
	return get_remains().any(func(r): return r.body_id == id)

## Highest body id so far (0 when there are none).
func max_id() -> int:
	var best := 0
	for r in get_remains():
		best = maxi(best, r.body_id)
	return best

## A record with every field present and of the right type, or {} if it
## has no usable id or position. Missing text falls back to plain defaults.
static func clean_record(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {}
	var data: Dictionary = value
	if not (data.get("id") is float or data.get("id") is int) or int(data["id"]) < 1:
		return {}
	var position := SaveUtil.get_vector2(data, "position", Vector2.INF)
	if position == Vector2.INF:
		return {}
	var journal: Array = []
	for e in SaveUtil.get_array(data, "journal") if data.has("journal") else []:
		if e is Dictionary and e.get("text") is String:
			journal.append({"hours": float(e.get("hours", 0.0)) if (e.get("hours") is float or e.get("hours") is int) else 0.0, "text": e["text"]})
	var inventory: Array = []
	for e in SaveUtil.get_array(data, "inventory") if data.has("inventory") else []:
		if e is Dictionary:
			inventory.append(e)
	var cause_id := SaveUtil.get_string(data, "cause_id", "body") if data.has("cause_id") else "body"
	return {
		"id": int(data["id"]),
		"name": SaveUtil.get_string(data, "name", "Someone") if data.has("name") else "Someone",
		"tint": Survivors.color_to_save(Survivors.color_from_save(data.get("tint"), Survivors.FIRST_TINT)),
		"zone_id": SaveUtil.get_string(data, "zone_id", "") if data.has("zone_id") else "",
		"place_id": SaveUtil.get_string(data, "place_id", "") if data.has("place_id") else "",
		"position": position,
		"on_bed": SaveUtil.get_bool(data, "on_bed", false) if data.has("on_bed") else false,
		"started_at_hours": SaveUtil.get_float(data, "started_at_hours", 0.0) if data.has("started_at_hours") else 0.0,
		"died_at_hours": SaveUtil.get_float(data, "died_at_hours", 0.0) if data.has("died_at_hours") else 0.0,
		"cause_id": cause_id,
		"cause_text": SaveUtil.get_string(data, "cause_text", DeathCause.make(cause_id)["text"]) if data.has("cause_text") else DeathCause.make(cause_id)["text"],
		"heard_voice": SaveUtil.get_bool(data, "heard_voice", false) if data.has("heard_voice") else false,
		"journal": journal,
		"inventory": inventory,
		"looted": SaveUtil.get_bool(data, "looted", false) if data.has("looted") else false,
	}

func _spawn(clean: Dictionary) -> Node:
	clean["position"] = _free_spot(clean["position"])
	var remains: Area2D = REMAINS_SCRIPT.new()
	remains.name = "Remains%d" % clean["id"]
	remains.input_pickable = false
	add_child(remains)
	remains.setup(clean)
	var place := place_at(remains.global_position)
	if place != null and not place.reminder_lore_ids.has(remains.get_lore_id()):
		place.reminder_lore_ids.append(remains.get_lore_id())
	return remains

## Moves a body out of an earlier one's way: a tight ring, staying inside the
## same Place when possible; a full ring starts a wider one.
func _free_spot(at: Vector2) -> Vector2:
	var place := place_at(at)
	var candidate := at
	var attempt := 0
	while _crowded(candidate) and attempt < 60:
		var ring := attempt / RING_SLOTS + 1
		var angle := TAU * float(attempt % RING_SLOTS) / RING_SLOTS + 0.4 * ring
		var step := RING_STEP * ring if ring <= 2 else RING_STEP * 2.0 + 6.0 * (ring - 2)
		candidate = at + Vector2.RIGHT.rotated(angle) * step
		if place != null and not place.contains(candidate):
			candidate = at + Vector2.RIGHT.rotated(angle) * (OVERLAP_DISTANCE + ring)
		attempt += 1
	return candidate

func _crowded(at: Vector2) -> bool:
	return get_remains().any(func(r): return r.global_position.distance_to(at) < OVERLAP_DISTANCE)

func place_at(at: Vector2) -> Node:
	for place in get_tree().get_nodes_in_group("place"):
		if place.contains(at):
			return place
	return null

func _update_crowds() -> void:
	var by_place := {}
	var remains := get_remains()
	for r in remains:
		var place := place_at(r.global_position)
		var key: Variant = place.get_instance_id() if place != null else 0
		by_place[key] = by_place.get(key, 0) + 1
		r.set_meta("place_key", key)
	for r in remains:
		r.place_crowd = by_place[r.get_meta("place_key")]
