extends Node

signal time_changed(time_of_day: float, day: int)
## Fired whenever the clock passes MORNING_HOUR, awake or asleep.
signal morning_arrived(day: int)
## Fired by sleep() after the clock has jumped forward, before time_changed.
## Anything that ticks per real second (stat drain, infection) listens to this
## to simulate the skipped hours, so sleeping isn't a free pause.
signal slept(hours: float)

const DAY_LENGTH_SECONDS := 600.0
const SECONDS_PER_HOUR := DAY_LENGTH_SECONDS / 24.0
const HOURS_PER_SECOND := 24.0 / DAY_LENGTH_SECONDS
const MORNING_HOUR := 7.0
const DUSK_HOUR := 18.0
const DAWN_HOUR := 6.0
const TWILIGHT_HOURS := 3.0

var time_of_day: float = MORNING_HOUR
var day: int = 1
var _last_emitted_minute: int = -1

func _ready() -> void:
	add_to_group("saveable")

func get_save_data() -> Dictionary:
	return {"day": day, "time_of_day": time_of_day}

func apply_save_data(data: Dictionary) -> void:
	day = maxi(SaveUtil.get_int(data, "day", day), 1)
	time_of_day = fposmod(SaveUtil.get_float(data, "time_of_day", time_of_day), 24.0)
	_last_emitted_minute = int(time_of_day * 60.0)
	time_changed.emit(time_of_day, day)

## Back to the very first morning. Autoloads survive a scene reload, so a new
## game has to reset the clock explicitly.
func reset() -> void:
	clock_paused = false
	day = 1
	time_of_day = MORNING_HOUR
	_last_emitted_minute = int(time_of_day * 60.0)

func get_total_hours() -> float:
	return day * 24.0 + time_of_day

## While a collapse or death screen plays the clock stands still, and so do
## the drains that run off it (SurvivalStats, InjuryState, HopeState check
## this). sleep() still advances time: the collapse's 8 hours are explicit.
var clock_paused := false

func _process(delta: float) -> void:
	if clock_paused:
		return
	var before := get_total_hours()
	_advance(HOURS_PER_SECOND * delta)
	var minute := int(time_of_day * 60.0)
	if minute != _last_emitted_minute:
		_last_emitted_minute = minute
		time_changed.emit(time_of_day, day)
	_emit_mornings_between(before, get_total_hours())

## True while slept is being handled (a death then happened in your sleep).
var is_asleep := false

## Unconscious time: sleeping in bed or a collapse.
func sleep(hours: float) -> void:
	if hours <= 0.0:
		return
	var before := get_total_hours()
	_advance(hours)
	_last_emitted_minute = int(time_of_day * 60.0)
	is_asleep = true
	slept.emit(hours)
	is_asleep = false
	time_changed.emit(time_of_day, day)
	_emit_mornings_between(before, get_total_hours())

func _advance(hours: float) -> void:
	time_of_day += hours
	while time_of_day >= 24.0:
		time_of_day -= 24.0
		day += 1

func _emit_mornings_between(before: float, after: float) -> void:
	var first := floori((before - MORNING_HOUR) / 24.0)
	var last := floori((after - MORNING_HOUR) / 24.0)
	if last > first:
		morning_arrived.emit(day)

func is_night() -> bool:
	return time_of_day < DAWN_HOUR or time_of_day >= DUSK_HOUR

func get_darkness() -> float:
	if time_of_day >= DAWN_HOUR and time_of_day <= DUSK_HOUR:
		return 0.0
	elif time_of_day > DUSK_HOUR:
		return clamp((time_of_day - DUSK_HOUR) / TWILIGHT_HOURS, 0.0, 1.0)
	else:
		return clamp((DAWN_HOUR - time_of_day) / TWILIGHT_HOURS, 0.0, 1.0)

func get_time_string() -> String:
	var hour := int(time_of_day)
	var minute := int((time_of_day - hour) * 60.0)
	return "Day %d — %02d:%02d" % [day, hour, minute]
