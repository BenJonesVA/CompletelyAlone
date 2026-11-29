extends "res://scripts/interactable.gd"

## Your record player, and the three records you own. Music fills the
## silence for a while; play the same record too often and it stops
## reaching you (HopeState.feel's repeat decay).

const PLAY_HOURS := 0.75
const COMFORT := 5.0

const RECORDS := [
	{"id": "piano", "title": "Late-night piano", "message": "The needle crackles, then a slow piano fills the room."},
	{"id": "folk", "title": "Your mother's folk record", "message": "A voice you've known since you were small sings about going home."},
	{"id": "soul", "title": "Sunday soul", "message": "A horn section kicks in. Your foot taps before you notice."},
]

var _playing_until := -INF

func get_actions(player: Node) -> Array:
	var actions: Array = []
	for record in RECORDS:
		actions.append({"label": "Play %s" % record["title"], "callable": play.bind(record["id"], player)})
	return actions

func is_playing() -> bool:
	return TimeManager.get_total_hours() < _playing_until

func play(record_id: String, player: Node) -> bool:
	if is_playing():
		Notifier.send("A record's already playing. You let it finish.")
		return false
	for record in RECORDS:
		if record["id"] == record_id:
			_playing_until = TimeManager.get_total_hours() + PLAY_HOURS
			Notifier.send(record["message"])
			var hope: HopeState = player.get_node_or_null("HopeState")
			if hope != null:
				hope.note_activity("music")
				hope.feel("record_" + record_id, COMFORT, 0.5, 4.0)
			return true
	return false
