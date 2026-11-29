class_name IsoProjection
extends RefCounted

const SCALE_X := 1.0
const SCALE_Y := 0.5

static func project(world_position: Vector2) -> Vector2:
	var x := world_position.x
	var y := world_position.y
	return Vector2((x - y) * SCALE_X * 0.5, (x + y) * SCALE_Y * 0.5)

static func unproject(screen_position: Vector2) -> Vector2:
	var a := screen_position.x / (SCALE_X * 0.5)
	var b := screen_position.y / (SCALE_Y * 0.5)
	return Vector2((a + b) * 0.5, (b - a) * 0.5)
