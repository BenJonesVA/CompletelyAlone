extends "res://scripts/items/item_data.gd"
class_name KeepsakeItem

## Something of someone else's that you couldn't leave behind: a family
## photo, a child's drawing. Using it from the bag lets you set it down
## wherever you like (see Keepsakes); set out inside your own home, it
## slowly makes the place feel like yours.

## Iso sprite when it's set down, and its visual offset.
@export var placed_texture: Texture2D
@export var placed_offset := Vector2.ZERO
@export_multiline var look_text := ""

func use(player: Player, _stage: int = 0) -> bool:
	var placer := player.get_tree().get_first_node_in_group("keepsake_placer")
	if placer != null:
		placer.begin(self, player)
	# Stays in the bag until it's actually put down.
	return false
