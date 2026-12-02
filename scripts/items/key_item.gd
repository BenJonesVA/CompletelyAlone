extends "res://scripts/items/item_data.gd"
class_name KeyItem

## Opens the Door whose key_id matches. Using it from the inventory just
## reminds you what it's for -- you use it by clicking the door.
@export var key_id := ""
@export var hint := "A spare key. It must open a door nearby."

func use(_player: Player, _stage: int = 0) -> bool:
	Notifier.send(hint)
	return false
