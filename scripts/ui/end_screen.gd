extends CanvasLayer

## The end of a life, and the short almost-end (permadeath spec v1 §1.2-1.3,
## Visual Style Guide v1 "Collapse, death and handoff"). One CanvasLayer over
## everything. Times are in seconds from the start; every alpha is a pure
## function of the elapsed time, so skipping just moves the clock and the
## beats (events) fire in order exactly once.
##
## Death (~11 s to the new survivor; style guide End-screen review P1 holds
## the epitaph 2.4 s and the prompt 3.0 s):
##   0.0  input off, "Your legs give way.", the world greys, HUD to 45%
##   1.6  fade to black            2.6  handoff (body, new life, save)
##   2.6  name / 3.2 survived / 4.0 cause (all three on 4.6-7.0), out 7.0-7.6
##   7.6  "Somewhere else, someone wakes up."   8.2 "Space to continue"
##   11.2 fade in (2.5 s), input back, name card 12.2-15.5, second line 12.6
## Any key skips to the next beat once the epitaph is up (3.2 s).
## Collapse (style guide "Collapse, death and handoff"): no grey, no HUD dim;
## the world eases into warm black #0C0A09 over 1.0 s, "Everything goes
## dark." at 1.0 s and "Eight hours pass." (alpha 0.7) at 2.0 s, recovery
## (8 h) in the dark, fade in 2.5-4.5 s. Not skippable.
##
## Autosave is off until the fade-in. The game clock (and every drain that
## runs off it) is paused for the whole sequence; the collapse's 8 hours
## still pass, as an explicit sleep. If the game is closed mid-sequence,
## finish_now() runs whatever was still to happen, so a death can't be undone
## by quitting.

signal finished

const BLACK := Color("080A0C")
## The collapse's black is warm so it never reads as the death's.
const COLLAPSE_BLACK := Color("0C0A09")
const COLLAPSE_TEXT := Color("A3ADB4")
const CARD_SHADOW := Color(0, 0, 0, 0.67)
const COLLAPSE_LINE_1 := "Everything goes dark."
const COLLAPSE_LINE_2 := "Eight hours pass."
const COLLAPSE_LINE_2_ALPHA := 0.7
const HUD_DIM := 0.45
const SKIP_AFTER := 3.2

const D_GREY_END := 1.6
const D_BLACK_END := 2.6
const D_HANDOFF := 2.6
const D_NAME := 2.6
const D_SURVIVED := 3.2
const D_CAUSE := 4.0
const D_EPITAPH_OUT := 7.0
const D_CONTINUE := 7.6
const D_HINT := 8.2
const D_FADE_IN := 11.2
const D_FADE_IN_SECONDS := 2.5
const D_CARD_IN := 12.2
const D_CARD_OUT := 15.2
const D_SECOND_LINE := 12.6
const D_END := 15.6
const TEXT_FADE := 0.6

const C_BLACK_END := 1.0
const C_LINE_1 := 1.0
const C_LINE_2 := 2.0
const C_RECOVER := 1.0
const C_FADE_IN := 2.5
const C_END := 4.5

## The world's colour comes back from this after a death (eyes adjusting).
const AFTER_DEATH_DESATURATION := 0.8
const AFTER_DEATH_VIGNETTE := 0.8

enum Mode { NONE, COLLAPSE, DEATH }

var mode := Mode.NONE
var t := 0.0
var _events: Array = []
var _work: Callable
var _hud: Node
var _player: Node
var _black: ColorRect
var _blocker: Control
var _name: Label
var _survived: Label
var _cause: Label
var _continue: Label
var _hint: Label
var _card: Label
var _dark_line: Label
var _hours_line: Label

func _ready() -> void:
	layer = 100
	add_to_group("end_screen")
	_blocker = Control.new()
	_blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_blocker)
	_black = ColorRect.new()
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.color = Color(BLACK, 0.0)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blocker.add_child(_black)
	_name = _label(32, 150)
	_survived = _label(16, 196)
	_cause = _label(16, 218)
	_continue = _label(16, 210)
	_hint = _label(14, 300)
	_card = _label(24, 120)
	_dark_line = _label(16, 210)
	_dark_line.text = COLLAPSE_LINE_1
	_dark_line.add_theme_color_override("font_color", COLLAPSE_TEXT)
	_hours_line = _label(16, 234)
	_hours_line.text = COLLAPSE_LINE_2
	_hours_line.add_theme_color_override("font_color", COLLAPSE_TEXT)
	# The name card lands over the lit world (min contrast 4:1 on a mid-grey
	# fence): the guide's 1 px black shadow at (0, 1), alpha 0.67. The theme's
	# Label default says the same; it is stated here so it can't be lost.
	for label in [_name, _survived, _cause, _continue, _hint, _card, _dark_line, _hours_line]:
		label.add_theme_color_override("font_shadow_color", CARD_SHADOW)
		label.add_theme_constant_override("shadow_offset_x", 0)
		label.add_theme_constant_override("shadow_offset_y", 1)
	visible = false

func _label(size: int, y: float) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	label.offset_left = 24
	label.offset_right = -24
	label.offset_top = y
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.modulate.a = 0.0
	_blocker.add_child(label)
	return label

func is_playing() -> bool:
	return mode != Mode.NONE

## The short collapse. `recover` runs in the dark.
func play_collapse(recover: Callable) -> void:
	_begin(Mode.COLLAPSE, recover)
	_events = [
		[C_RECOVER, func(): _work.call()],
		[C_FADE_IN, _release],
		[C_END, _end],
	]

## A death. `handoff` (record the body, start the new life, save) runs once
## the screen is black. `survivor_name` / `survived` / `cause_text` are the
## life that ended.
func play_death(survivor_name: String, survived: String, cause_text: String, handoff: Callable) -> void:
	_begin(Mode.DEATH, handoff)
	_name.text = survivor_name
	_survived.text = "Survived %s." % survived
	_cause.text = cause_text
	_continue.text = "Somewhere else, someone wakes up."
	_hint.text = "Space to continue"
	Notifier.send("Your legs give way.")
	_events = [
		[D_HANDOFF, func():
			_work.call()
			# The new life is on disk; keep autosave off until the fade-in.
			SaveManager.handoff_in_progress = true],
		[D_FADE_IN, func():
			_card.text = _current_name()
			if _hud != null and _hud.has_method("set_overlay"):
				_hud.set_overlay(AFTER_DEATH_DESATURATION, AFTER_DEATH_VIGNETTE)
			_release()
			Notifier.send("A room you don't know.")],
		[D_SECOND_LINE, func(): Notifier.send("Somewhere in this town, someone didn't make it.")],
		[D_END, _end],
	]

func _begin(new_mode: Mode, work: Callable) -> void:
	mode = new_mode
	t = 0.0
	_work = work
	_black.color = Color(COLLAPSE_BLACK if new_mode == Mode.COLLAPSE else BLACK, 0.0)
	visible = true
	_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	SaveManager.handoff_in_progress = true
	TimeManager.clock_paused = true
	_hud = get_tree().get_first_node_in_group("hud")
	_player = get_tree().get_first_node_in_group("player")
	if _player != null:
		_player.process_mode = Node.PROCESS_MODE_DISABLED
	if _hud != null and _hud.has_method("set_overlay_override"):
		_hud.set_overlay_override(mode == Mode.DEATH)
	if _hud != null and _hud.has_method("set_end_screen_active"):
		_hud.set_end_screen_active(true)
	_apply()

## Input and autosave come back as the fade-in starts.
func _release() -> void:
	if _player != null:
		_player.process_mode = Node.PROCESS_MODE_INHERIT
	if _hud != null and _hud.has_method("set_overlay_override"):
		_hud.set_overlay_override(false)
	if _hud != null and _hud.has_method("set_presentation_alpha"):
		_hud.set_presentation_alpha(1.0)
	_blocker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	SaveManager.handoff_in_progress = false

func _end() -> void:
	TimeManager.clock_paused = false
	if _hud != null and _hud.has_method("set_end_screen_active"):
		_hud.set_end_screen_active(false)
	mode = Mode.NONE
	_dark_line.modulate.a = 0.0
	_hours_line.modulate.a = 0.0
	visible = false
	_events = []
	finished.emit()

func _process(delta: float) -> void:
	if mode == Mode.NONE:
		return
	advance(delta)

## Moves the clock on, firing the beats crossed, in order.
func advance(seconds: float) -> void:
	t += seconds
	while not _events.is_empty() and t >= _events[0][0]:
		var event: Array = _events.pop_front()
		event[1].call()
		if mode == Mode.NONE:
			return
	_apply()

## Any key once the epitaph is up: on to the next beat.
func skip() -> void:
	if mode != Mode.DEATH or t < SKIP_AFTER:
		return
	if t < D_CONTINUE:
		advance(D_CONTINUE - t)
	elif t < D_FADE_IN:
		advance(D_FADE_IN - t)

## Everything still to happen, now (quitting mid-sequence).
func finish_now() -> void:
	if mode == Mode.NONE:
		return
	var target: float = C_END if mode == Mode.COLLAPSE else D_END
	advance(target - t + 0.001)

func _input(event: InputEvent) -> void:
	if mode == Mode.NONE:
		return
	if event is InputEventKey or event is InputEventMouseButton:
		# Input is off while it plays; a key press (after 3.2 s) skips.
		if t < (C_FADE_IN if mode == Mode.COLLAPSE else D_FADE_IN):
			get_viewport().set_input_as_handled()
			if event.is_pressed() and not event.is_echo():
				skip()

func _current_name() -> String:
	var life := get_tree().get_first_node_in_group("life_state")
	return life.survivor_name if life != null else ""

## Alphas as a pure function of t.
func _apply() -> void:
	if mode == Mode.COLLAPSE:
		var fall := _ramp(t, 0.0, C_BLACK_END)
		var back := 1.0 - _ramp(t, C_FADE_IN, C_END)
		_black.color.a = fall * fall * back  # ease-in
		var text_out := 1.0 - _ramp(t, C_FADE_IN, C_FADE_IN + TEXT_FADE)
		_dark_line.modulate.a = _ramp(t, C_LINE_1, C_LINE_1 + 0.3) * text_out
		_hours_line.modulate.a = COLLAPSE_LINE_2_ALPHA * _ramp(t, C_LINE_2, C_LINE_2 + 0.3) * text_out
		return
	var grey := _ramp(t, 0.0, D_GREY_END)
	if _hud != null and t < D_FADE_IN:
		if _hud.has_method("set_overlay"):
			_hud.set_overlay(grey, grey)
		if _hud.has_method("set_presentation_alpha"):
			_hud.set_presentation_alpha(lerpf(1.0, HUD_DIM, grey))
	var to_black := _ramp(t, D_GREY_END, D_BLACK_END)
	_black.color.a = to_black * to_black * (1.0 - _ramp(t, D_FADE_IN, D_FADE_IN + D_FADE_IN_SECONDS))
	var out := 1.0 - _ramp(t, D_EPITAPH_OUT, D_CONTINUE)
	_name.modulate.a = _ramp(t, D_NAME, D_NAME + 0.3) * out
	_survived.modulate.a = _ramp(t, D_SURVIVED, D_SURVIVED + TEXT_FADE) * out
	_cause.modulate.a = _ramp(t, D_CAUSE, D_CAUSE + TEXT_FADE) * out
	var gone := 1.0 - _ramp(t, D_FADE_IN - 0.2, D_FADE_IN)
	_continue.modulate.a = _ramp(t, D_CONTINUE, D_CONTINUE + 0.8) * gone
	_hint.modulate.a = _ramp(t, D_HINT, D_HINT + 0.3) * gone
	_card.modulate.a = _ramp(t, D_CARD_IN, D_CARD_IN + 0.3) * (1.0 - _ramp(t, D_CARD_OUT, D_CARD_OUT + 0.3))

static func _ramp(x: float, from: float, to: float) -> float:
	return clampf((x - from) / (to - from), 0.0, 1.0)
