class_name LifeJournal
extends Node

## What this life went through, in its own words: every Notifier line that
## was actually spoken, with the world hour it happened (permadeath spec v1
## §2.4). A hope thought held back by the flavour cooldown is not stored —
## the remains note should only quote what appeared. Saved with the life,
## cleared when the life ends. The HUD feed is a short view of the same
## spoken lines.

const MAX_ENTRIES := 80
const SNAPSHOT_LINES := 8
const RADIO_SCRIPT := preload("res://scripts/objects/radio.gd")
## Used when this life heard the voice but the line has dropped out of the log.
const VOICE_FALLBACK := "There was a voice on the radio. The same words, over and over."

## [{"hours": float, "text": String}, ...], oldest first.
var entries: Array = []

func _ready() -> void:
	add_to_group("saveable")
	Notifier.message.connect(record)

func record(text: String) -> void:
	if text.strip_edges() == "":
		return
	entries.append({"hours": TimeManager.get_total_hours(), "text": text})
	while entries.size() > MAX_ENTRIES:
		entries.pop_front()

func clear_all() -> void:
	entries.clear()

## The last lines for a remains note: up to SNAPSHOT_LINES, oldest first. If
## this life heard the radio voice, the voice is always among them -- the
## logged line if it is still here, else VOICE_FALLBACK.
func snapshot(heard_voice: bool) -> Array:
	var lines: Array = entries.slice(maxi(entries.size() - SNAPSHOT_LINES, 0))
	lines = lines.map(func(e): return e.duplicate())
	if not heard_voice:
		return lines
	for e in lines:
		if e["text"] == RADIO_SCRIPT.VOICE_MESSAGE:
			return lines
	var voice: Dictionary = {}
	for e in entries:
		if e["text"] == RADIO_SCRIPT.VOICE_MESSAGE:
			voice = e.duplicate()
	if voice.is_empty():
		voice = {"hours": lines[0]["hours"] if not lines.is_empty() else TimeManager.get_total_hours(), "text": VOICE_FALLBACK}
	if lines.size() >= SNAPSHOT_LINES:
		lines.pop_front()
	lines.push_front(voice)
	return lines

func get_save_data() -> Dictionary:
	return {"entries": entries.duplicate(true)}

func apply_save_data(data: Dictionary) -> void:
	entries.clear()
	for e in SaveUtil.get_array(data, "entries"):
		if e is Dictionary and e.get("text") is String and (e.get("hours") is float or e.get("hours") is int):
			entries.append({"hours": float(e["hours"]), "text": e["text"]})
	while entries.size() > MAX_ENTRIES:
		entries.pop_front()
