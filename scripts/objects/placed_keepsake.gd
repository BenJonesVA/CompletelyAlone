extends Interactable
class_name PlacedKeepsake

## A keepsake set down in the world (see Keepsakes). Look at it, or pick it
## back up.

## Bumped whenever a keepsake is set down or taken away, so counts of them
## (HopeState.keepsakes_at_home) can be cached until something changes.
static var generation := 0

var item: KeepsakeItem
## Lives in VisualLayer once IsoSprite2D reparents it, so it's freed here.
var _sprite: Sprite2D

func setup(keepsake: KeepsakeItem) -> void:
	item = keepsake
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(16, 16)
	shape.shape = rect
	add_child(shape)
	if keepsake.placed_texture != null:
		_sprite = Sprite2D.new()
		_sprite.set_script(load("res://scripts/world/iso_sprite_2d.gd"))
		_sprite.texture = keepsake.placed_texture
		_sprite.set("visual_offset", keepsake.placed_offset)
		add_child(_sprite)

func _enter_tree() -> void:
	super()
	generation += 1

func _ready() -> void:
	add_to_group("placed_keepsake")
	input_pickable = false
	monitoring = false

func get_actions(player: Player) -> Array:
	return [
		{"label": "Look at the %s" % item.display_name.to_lower(), "callable": look},
		{"label": "Pick it up", "callable": pick_up.bind(player)},
	]

func look() -> void:
	Notifier.send(item.look_text if item.look_text != "" else "You look at it for a while.")

func pick_up(player: Player) -> bool:
	if not player.inventory.add_item(item):
		Notifier.send("There's no room in your bag.")
		return false
	remove_from_group("placed_keepsake")
	generation += 1
	queue_free()
	return true

func _exit_tree() -> void:
	generation += 1
	if is_queued_for_deletion() and is_instance_valid(_sprite):
		_sprite.queue_free()
