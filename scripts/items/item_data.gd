extends Resource
class_name ItemData

@export var display_name := ""
@export var max_stack := 1
## 16x16 pixel-art icon shown in the inventory.
@export var icon: Texture2D
## Kilograms, per single item. Everything you carry slows you once the total
## passes Inventory.CARRY_LIMIT.
@export var weight := 0.1
## Fresh food goes off (see Freshness): stale after this many hours, rotten
## after rotten_after_hours. Leave rotten_after_hours at 0 for food that
## keeps (canned, dry) and for everything that isn't food.
@export var stale_after_hours := 0.0
@export var rotten_after_hours := 0.0

## Applies this item's effect to player. Returns true if a use was consumed
## (false lets a caller leave the item in the slot, e.g. nothing to treat).
## stage is the stack's Freshness.Stage, for food.
func use(_player: Player, _stage: int = 0) -> bool:
	return false

## Non-empty means this item is used through a multi-step ProcedureRunner
## procedure instead of resolving instantly through use().
func get_procedure_steps() -> Array[String]:
	return []
