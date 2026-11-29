extends Resource
class_name ItemData

@export var display_name := ""
@export var max_stack := 1
## 16x16 pixel-art icon shown in the inventory.
@export var icon: Texture2D
## Kilograms, per single item. Everything you carry slows you once the total
## passes Inventory.CARRY_LIMIT.
@export var weight := 0.1

## Applies this item's effect to player. Returns true if a use was consumed
## (false lets a caller leave the item in the slot, e.g. nothing to treat).
func use(_player: Node) -> bool:
	return false

## Non-empty means this item is used through a multi-step ProcedureRunner
## procedure instead of resolving instantly through use().
func get_procedure_steps() -> Array[String]:
	return []
