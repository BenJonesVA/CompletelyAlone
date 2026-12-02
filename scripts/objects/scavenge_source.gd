extends "res://scripts/interactable.gd"
class_name ScavengeSource

## Anything you can take from a limited number of times. Indoor supplies are
## finite -- nobody is restocking the world anymore. Living things (bushes)
## set regrow_per_morning to recover slowly.

@export var max_uses := 5
@export var regrow_per_morning := 0

var uses_remaining := -1

func _ready() -> void:
	if uses_remaining < 0:
		uses_remaining = max_uses
	add_to_group("saveable")
	TimeManager.morning_arrived.connect(_on_morning_arrived)

func get_save_data() -> Dictionary:
	return {"uses_remaining": uses_remaining}

func apply_save_data(data: Dictionary) -> void:
	uses_remaining = maxi(SaveUtil.get_int(data, "uses_remaining", uses_remaining), 0)

func is_depleted() -> bool:
	return uses_remaining <= 0

## Spend one use. Returns false if there was nothing left.
func take_use() -> bool:
	if is_depleted():
		return false
	uses_remaining -= 1
	return true

func _on_morning_arrived(_day: int) -> void:
	if regrow_per_morning > 0:
		uses_remaining = mini(uses_remaining + regrow_per_morning, max_uses)
