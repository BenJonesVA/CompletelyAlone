extends "res://scripts/items/item_data.gd"
class_name BookItem

## Something to read. An hour lost in a book is an hour not alone with your
## thoughts. Rereading the same one gives less (see HopeState.feel), and
## reading is a comfort, so low hope never stops you starting it -- it just
## reaches you less.

@export var book_id := ""
@export var read_hours := 1.0
@export var comfort := 6.0
@export_multiline var read_message := ""

func use(player: Node, _stage: int = 0) -> bool:
	var runner: ActionRunner = player.get_node("ActionRunner")
	runner.start("Reading %s" % display_name, read_hours * TimeManager.SECONDS_PER_HOUR,
			_on_read.bind(player))
	# Books aren't used up.
	return false

func _on_read(player: Node) -> void:
	if read_message != "":
		Notifier.send(read_message)
	var hope: HopeState = player.get_node_or_null("HopeState")
	if hope != null:
		hope.note_activity("read")
		hope.feel("book_" + book_id, comfort, 0.5, 6.0)
