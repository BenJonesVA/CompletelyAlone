extends Node

signal time_changed(time_of_day: float, day: int)
signal morning_arrived(day: int)

const DAY_LENGTH_SECONDS := 600.0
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
	day = data.get("day", day)
	time_of_day = data.get("time_of_day", time_of_day)
	_last_emitted_minute = int(time_of_day * 60.0)
	time_changed.emit(time_of_day, day)

## Back to the very first morning. Autoloads survive a scene reload, so a new
## game has to reset the clock explicitly.
func reset() -> void:
	day = 1
	time_of_day = MORNING_HOUR
	_last_emitted_minute = int(time_of_day * 60.0)

func _process(delta: float) -> void:
	var hours_per_second := 24.0 / DAY_LENGTH_SECONDS
	time_of_day += hours_per_second * delta
	if time_of_day >= 24.0:
		time_of_day -= 24.0
		day += 1
	var minute := int(time_of_day * 60.0)
	if minute != _last_emitted_minute:
		_last_emitted_minute = minute
		time_changed.emit(time_of_day, day)

func is_night() -> bool:
	return time_of_day < DAWN_HOUR or time_of_day >= DUSK_HOUR

func hours_until_morning() -> float:
	if time_of_day >= MORNING_HOUR:
		return 24.0 - time_of_day + MORNING_HOUR
	return MORNING_HOUR - time_of_day

func sleep_to_morning() -> void:
	if time_of_day >= MORNING_HOUR:
		day += 1
	time_of_day = MORNING_HOUR
	_last_emitted_minute = int(time_of_day * 60.0)
	time_changed.emit(time_of_day, day)
	morning_arrived.emit(day)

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
