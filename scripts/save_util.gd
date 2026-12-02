class_name SaveUtil
extends RefCounted

## Tolerant readers for apply_save_data(). A save file is outside data: it can
## be old, hand-edited or half-written, so a key may be missing or hold the
## wrong type. Each getter returns the value when it has a usable type, and
## otherwise the default (warning only when a key is present but wrong), so a
## bad entry costs that one value rather than throwing mid-load.
##
## JSON has a single number type (every number parses back as float), so the
## numeric getters accept int or float.

static func get_float(data: Dictionary, key: String, default: float) -> float:
	var value: Variant = data.get(key)
	if value is float or value is int:
		return float(value)
	_warn_type(data, key, "number")
	return default

static func get_int(data: Dictionary, key: String, default: int) -> int:
	var value: Variant = data.get(key)
	if value is float or value is int:
		return int(value)
	_warn_type(data, key, "number")
	return default

static func get_bool(data: Dictionary, key: String, default: bool) -> bool:
	var value: Variant = data.get(key)
	if value is bool:
		return value
	if value is float or value is int:
		return value != 0
	_warn_type(data, key, "bool")
	return default

static func get_string(data: Dictionary, key: String, default: String) -> String:
	var value: Variant = data.get(key)
	if value is String or value is StringName:
		return String(value)
	_warn_type(data, key, "string")
	return default

static func get_dict(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key)
	if value is Dictionary:
		return value
	_warn_type(data, key, "dictionary")
	return {}

static func get_array(data: Dictionary, key: String) -> Array:
	var value: Variant = data.get(key)
	if value is Array:
		return value
	_warn_type(data, key, "array")
	return []

## Positions are saved as [x, y].
static func get_vector2(data: Dictionary, key: String, default: Vector2) -> Vector2:
	var value: Variant = data.get(key)
	if value is Array and value.size() >= 2 \
			and (value[0] is float or value[0] is int) and (value[1] is float or value[1] is int):
		return Vector2(float(value[0]), float(value[1]))
	_warn_type(data, key, "[x, y]")
	return default

static func vector2_to_save(v: Vector2) -> Array:
	return [v.x, v.y]

## Loads a resource a save refers to by path, or null (with a warning) when
## the path is not a string, points outside the project, no longer exists, or
## isn't the expected kind of resource. Only res:// paths: a save must never
## make the game load a file from user:// or anywhere else.
static func load_resource(path: Variant, type_check: Callable, context: String) -> Resource:
	if not (path is String) or not String(path).begins_with("res://"):
		push_warning("%s: ignoring bad resource path %s in save." % [context, str(path)])
		return null
	if not ResourceLoader.exists(path):
		push_warning("%s: dropping missing %s from save." % [context, path])
		return null
	var res: Resource = load(path)
	if res == null or not type_check.call(res):
		push_warning("%s: %s is not the expected kind of resource, dropping it." % [context, path])
		return null
	return res

## An element of a saved list, as a Dictionary, or {} if it isn't one.
static func as_dict(value: Variant, context: String) -> Dictionary:
	if value is Dictionary:
		return value
	push_warning("%s: skipping malformed save entry %s." % [context, str(value)])
	return {}

static func _warn_type(data: Dictionary, key: String, expected: String) -> void:
	if data.has(key):
		push_warning("Save data: '%s' should be a %s, got %s; using the default." \
				% [key, expected, type_string(typeof(data[key]))])
