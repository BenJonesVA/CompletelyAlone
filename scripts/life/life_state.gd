extends Node

## Who is alive right now (permadeath spec v1 §4.2, §6): the current life's
## id, name, coat tint, zone, home Place, when it started (world hours) and
## how many times it has already collapsed. Saved by SaveManager as the
## version 2 "life" metadata (group "life_state"); not a saveable itself.
##
## Owns two pieces of world state that follow the life: the player's coat
## tint, and which Place is home (Place.is_home and the "home_place" group),
## so a new survivor's house becomes home and the old one stops being it.

signal life_changed

var id := 1
var survivor_name := Survivors.FIRST_NAME
var tint := Survivors.FIRST_TINT
var zone_id := Survivors.FIRST_ZONE
var home_place_id := Survivors.FIRST_HOME
var started_at_hours := Survivors.FIRST_LIFE_START_HOURS
var collapses := 0

func _ready() -> void:
	add_to_group("life_state")
	_apply_to_world.call_deferred()

func get_life_meta() -> Dictionary:
	return {
		"id": id, "name": survivor_name, "tint": Survivors.color_to_save(tint),
		"zone_id": zone_id, "home_place_id": home_place_id,
		"started_at_hours": started_at_hours, "collapses": collapses,
	}

## Takes cleaned metadata (SaveManager._clean_life_meta guarantees types).
func apply_life_meta(meta: Dictionary) -> void:
	id = int(meta.get("id", 1))
	survivor_name = String(meta.get("name", Survivors.FIRST_NAME))
	tint = Survivors.color_from_save(meta.get("tint"), Survivors.FIRST_TINT)
	zone_id = String(meta.get("zone_id", Survivors.FIRST_ZONE))
	home_place_id = String(meta.get("home_place_id", Survivors.FIRST_HOME))
	started_at_hours = float(meta.get("started_at_hours", Survivors.FIRST_LIFE_START_HOURS))
	collapses = int(meta.get("collapses", 0))
	_apply_to_world()

## Back to Sam on a brand-new world.
func reset_to_first_life() -> void:
	apply_life_meta(Survivors.first_life())

## Hours this life has lasted so far.
func get_survived_hours() -> float:
	return maxf(TimeManager.get_total_hours() - started_at_hours, 0.0)

## The Place that is this life's home, or null.
func get_home_place() -> Node:
	for place in get_tree().get_nodes_in_group("place"):
		if place.place_id == home_place_id:
			return place
	return null

func _apply_to_world() -> void:
	if not is_inside_tree():
		return
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.get("sprite") != null:
		player.sprite.modulate = Color(tint.r, tint.g, tint.b, player.sprite.modulate.a)
	for place in get_tree().get_nodes_in_group("place"):
		place.set_home(place.place_id == home_place_id)
	life_changed.emit()
