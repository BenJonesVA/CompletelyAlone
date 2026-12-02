extends Node

## The game's voice: one place every line is spoken, so the HUD feed and the
## life journal stay in step. send() is for things that happened (injuries,
## death, discoveries, actions) and is never held back. send_flavor() is for
## mood and hope thoughts: the same line will not be spoken again until
## FLAVOR_COOLDOWN_HOURS of game time have passed, and a thought that is held
## back is not stored in the life journal either — the journal is the record
## of what was actually said.
##
## Status sentences (STATUS_SENTENCES, e.g. "You're bleeding.") tacked onto an
## event line are dropped if they were already spoken in the last
## STATUS_REPEAT_WINDOW_SEC of real time: "The dog bites you! You're
## bleeding." right after a glass cut reads just "The dog bites you!". The
## event part is always kept, and a line that is only a status sentence is
## never dropped.

signal message(text: String)

## How long a mood or hope flavour line stays quiet after it was spoken.
## 4 game hours is a sixth of a day (about 100 s of real time) and matches
## HopeState's shortest gap between low-hope thoughts.
const FLAVOR_COOLDOWN_HOURS := 4.0

## Short state reports that several events append to their own line.
const STATUS_SENTENCES := ["You're bleeding.", "Your ankle twists.", "You feel worse."]
## Real seconds a spoken status sentence stays "just said". About 5 s: long
## enough to cover a burst of hits, short enough that a fresh wound minutes
## later still says so.
const STATUS_REPEAT_WINDOW_SEC := 5.0

var _last_text := ""
## status sentence -> real msec it was last spoken.
var _status_at: Dictionary = {}
## Tests move the real-time clock forward through this.
var test_clock_offset_msec := 0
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
	_status_at.clear()

func _speak(text: String) -> void:
	text = without_repeated_status(text)
	var now := _now_msec()
	for sentence in split_sentences(text):
		if sentence in STATUS_SENTENCES:
			_status_at[sentence] = now
	_last_text = text
	message.emit(text)

## text with any status sentence spoken within STATUS_REPEAT_WINDOW_SEC
## removed, as long as something else is left.
func without_repeated_status(text: String) -> String:
	var parts := split_sentences(text)
	if parts.size() < 2:
		return text
	var now := _now_msec()
	var kept: PackedStringArray = []
	for sentence in parts:
		var recent: bool = sentence in STATUS_SENTENCES and _status_at.has(sentence) \
			and now - int(_status_at[sentence]) < int(STATUS_REPEAT_WINDOW_SEC * 1000.0)
		if not recent:
			kept.append(sentence)
	if kept.is_empty():
		return text
	return " ".join(kept)

## "A. B! C?" -> ["A.", "B!", "C?"]
static func split_sentences(text: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var start := 0
	for i in text.length():
		var c := text[i]
		if (c == "." or c == "!" or c == "?") and (i + 1 == text.length() or text[i + 1] == " "):
			var s := text.substr(start, i + 1 - start).strip_edges()
			if s != "":
				out.append(s)
			start = i + 1
	var rest := text.substr(start).strip_edges()
	if rest != "":
		out.append(rest)
	return out

func _now_msec() -> int:
	return Time.get_ticks_msec() + test_clock_offset_msec
