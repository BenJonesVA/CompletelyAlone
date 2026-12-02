extends Node

## The game's voice: one place every line is spoken, so the HUD feed and the
## life journal stay in step. send() is for things that happened (injuries,
## death, discoveries, actions) and is never held back. send_flavor() is for
## mood and hope thoughts: the same line will not be spoken again until
## FLAVOR_COOLDOWN_HOURS of game time have passed, and a thought that is held
## back is not stored in the life journal either — the journal is the record
## of what was actually said.

signal message(text: String)

## How long a mood or hope flavour line stays quiet after it was spoken.
## 4 game hours is a sixth of a day (about 100 s of real time) and matches
## HopeState's shortest gap between low-hope thoughts.
const FLAVOR_COOLDOWN_HOURS := 4.0

var _last_text := ""
## text -> the game hour it was last spoken as flavor.
var _flavor_at: Dictionary = {}

func send(text: String) -> void:
	_speak(text)

## A mood or hope thought. Returns false if the same line was spoken too
## recently, in which case nothing is emitted and the life journal is left
## alone. Important lines must use send(), which is never suppressed.
func send_flavor(text: String) -> bool:
	if not can_send_flavor(text):
		return false
	_flavor_at[text] = TimeManager.get_total_hours()
	_speak(text)
	return true

func can_send_flavor(text: String) -> bool:
	if text.strip_edges() == "":
		return false
	if not _flavor_at.has(text):
		return true
	return TimeManager.get_total_hours() - float(_flavor_at[text]) >= FLAVOR_COOLDOWN_HOURS

func reset() -> void:
	_last_text = ""
	_flavor_at.clear()

func _speak(text: String) -> void:
	_last_text = text
	message.emit(text)
