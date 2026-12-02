class_name Survivors
extends RefCounted

## Who the survivors are: the one place to change names and coat tints.
## The first survivor is always Sam (Benjamin, 2 Dec 2026). The later names
## below are PLACEHOLDERS until Benjamin's hand-written list arrives; swap
## them here and nowhere else. Never reuse "Sam" for a later survivor.
##
## No autoload references, so the save code and tests can use it freely.

const FIRST_NAME := "Sam"
const FIRST_TINT := Color(1, 1, 1)

## PLACEHOLDER names (permadeath spec v1 §6.3), in order.
const LATER_NAMES := ["Ines", "Rowan", "Mei", "Tomas", "Leigh", "Omar", "Claire", "Jules"]
## Slight living coat modulates, one per later name (same order). Every
## channel stays in TINT_MIN..TINT_MAX (style guide: outside it the figure
## stops reading as the same person); the spec's Tomas blue 0.82 is 0.84.
const TINT_MIN := 0.84
const TINT_MAX := 1.12
const LATER_TINTS := [
	Color(1.05, 0.92, 0.88), Color(0.90, 0.98, 0.92), Color(0.95, 0.93, 1.05), Color(1.05, 0.96, 0.84),
	Color(0.92, 0.94, 1.02), Color(1.02, 0.94, 0.86), Color(0.96, 0.98, 1.04), Color(0.98, 0.90, 0.94),
]

## Day 1, 07:00 in TimeManager.get_total_hours() terms (day * 24 + hour).
const FIRST_LIFE_START_HOURS := 31.0
const FIRST_ZONE := "zone_a"
const FIRST_HOME := "home"

## Life metadata for a brand-new world (and for a migrated v1 save).
static func first_life() -> Dictionary:
	return {
		"id": 1, "name": FIRST_NAME, "tint": color_to_save(FIRST_TINT),
		"zone_id": FIRST_ZONE, "home_place_id": FIRST_HOME,
		"started_at_hours": FIRST_LIFE_START_HOURS, "collapses": 0,
	}

## The next name and tint after the given used names: the first unused later
## name; once all are used, start the list again with a cooler tint (never
## "Name 2", never Sam).
static func next_survivor(used_names: Array) -> Dictionary:
	for i in LATER_NAMES.size():
		if not used_names.has(LATER_NAMES[i]):
			return {"name": LATER_NAMES[i], "tint": LATER_TINTS[i]}
	var count := 0
	for name in used_names:
		if LATER_NAMES.has(name):
			count += 1
	var i := count % LATER_NAMES.size()
	var cycle := count / LATER_NAMES.size()
	var tint: Color = LATER_TINTS[i]
	tint = Color(clampf(tint.r * (1.0 - 0.03 * cycle), TINT_MIN, TINT_MAX), tint.g,
			clampf(tint.b * (1.0 + 0.03 * cycle), TINT_MIN, TINT_MAX))
	return {"name": LATER_NAMES[i], "tint": tint}

static func color_to_save(c: Color) -> Array:
	return [c.r, c.g, c.b]

static func color_from_save(value: Variant, default: Color) -> Color:
	if value is Array and value.size() >= 3 and value.all(func(v): return v is float or v is int):
		return Color(float(value[0]), float(value[1]), float(value[2]))
	return default
