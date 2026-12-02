extends Node
class_name IllnessState

## Illness on the player. Only food poisoning so far, from eating food that
## has gone off (see Freshness / ConsumableItem). It follows the real thing:
## nothing for a few hours, then nausea and vomiting that drain food and
## water. There's no pill for it -- rest and fluids. Recovery only progresses
## while you're drinking enough, runs twice as fast asleep, and the illness
## gets worse if you let yourself dehydrate. Ticks once per in-game hour,
## awake or asleep, the same way InjuryState does.

signal illness_changed()

enum Severity { NONE, MILD, MODERATE, SEVERE }

const SEVERITY_NAMES := ["", "mild", "moderate", "severe"]
const INCUBATION_MIN_HOURS := 2.0
const INCUBATION_MAX_HOURS := 6.0
## Hours of recovery each severity needs.
const DURATION_HOURS := [0.0, 12.0, 24.0, 36.0]
const HUNGER_DRAIN_PER_HOUR := 4.0
const THIRST_DRAIN_PER_HOUR := 6.0
const VOMIT_CHANCE_PER_HOUR := [0.0, 0.15, 0.25, 0.35]
const VOMIT_HUNGER := 15.0
const VOMIT_THIRST := 10.0
const VOMIT_ON_EATING_CHANCE := 0.4
## Recovery needs fluids; below WORSEN_THIRST it can get worse instead.
const RECOVERY_MIN_THIRST := 40.0
const WORSEN_THIRST := 20.0
const WORSEN_CHANCE_PER_HOUR := 0.2
const WORSEN_EXTRA_HOURS := 12.0
const ASLEEP_RECOVERY_FACTOR := 2.0
const SPEED_MULTIPLIER := 0.85

var severity: int = Severity.NONE
var recovery_hours := 0.0
## Contracted but not showing yet.
var pending_severity: int = Severity.NONE
var incubation_hours := 0.0

## Tests set this to 0..1 to fix every roll; -1 rolls for real.
var forced_roll := -1.0

var _last_total_hours := 0.0
var _hour_accumulator := 0.0

@onready var _stats: SurvivalStats = get_parent().get_node("SurvivalStats")

func _ready() -> void:
	add_to_group("saveable")
	TimeManager.time_changed.connect(_on_time_changed)
	TimeManager.slept.connect(_on_slept)
	_last_total_hours = TimeManager.get_total_hours()

func get_save_data() -> Dictionary:
	return {
		"severity": severity,
		"recovery_hours": recovery_hours,
		"pending_severity": pending_severity,
		"incubation_hours": incubation_hours,
		"hour_accumulator": _hour_accumulator,
	}

func apply_save_data(data: Dictionary) -> void:
	severity = SaveUtil.get_int(data, "severity", Severity.NONE)
	recovery_hours = SaveUtil.get_float(data, "recovery_hours", 0.0)
	pending_severity = SaveUtil.get_int(data, "pending_severity", Severity.NONE)
	incubation_hours = SaveUtil.get_float(data, "incubation_hours", 0.0)
	_hour_accumulator = SaveUtil.get_float(data, "hour_accumulator", 0.0)
	# The clock has already jumped to the saved time; don't count the jump.
	_last_total_hours = TimeManager.get_total_hours()
	illness_changed.emit()

## Something you ate was bad. Nothing shows for a few hours. Eating more bad
## food while already ill makes it worse rather than starting a second bout.
func contract(new_severity: int) -> void:
	if severity > Severity.NONE:
		if new_severity > severity:
			severity = new_severity
			recovery_hours = maxf(recovery_hours, DURATION_HOURS[severity])
			illness_changed.emit()
		return
	if pending_severity == Severity.NONE:
		incubation_hours = randf_range(INCUBATION_MIN_HOURS, INCUBATION_MAX_HOURS)
	pending_severity = maxi(pending_severity, new_severity)

func is_ill() -> bool:
	return severity > Severity.NONE

func get_speed_multiplier() -> float:
	return SPEED_MULTIPLIER if is_ill() else 1.0

## The body doesn't mend while it's fighting this.
func allows_healing() -> bool:
	return not is_ill()

## Called before food goes down. True means it came straight back up.
func vomits_on_eating() -> bool:
	if not is_ill() or _roll() >= VOMIT_ON_EATING_CHANCE:
		return false
	_vomit()
	return true

func clear_all() -> void:
	severity = Severity.NONE
	recovery_hours = 0.0
	pending_severity = Severity.NONE
	incubation_hours = 0.0
	illness_changed.emit()

func describe() -> String:
	return "Food poisoning (%s)" % SEVERITY_NAMES[severity]

func _roll() -> float:
	return forced_roll if forced_roll >= 0.0 else randf()

func _on_time_changed(_time_of_day: float, _day: int) -> void:
	var total := TimeManager.get_total_hours()
	_hour_accumulator += max(total - _last_total_hours, 0.0)
	_last_total_hours = total
	while _hour_accumulator >= 1.0:
		_hour_accumulator -= 1.0
		hourly_tick(false)

func _on_slept(hours: float) -> void:
	var remaining := hours
	while remaining > 0.0 and _stats.health > 0.0:
		var step: float = min(remaining, 1.0)
		_hour_accumulator += step
		while _hour_accumulator >= 1.0:
			_hour_accumulator -= 1.0
			hourly_tick(true)
		remaining -= step
	_last_total_hours = TimeManager.get_total_hours()

func hourly_tick(asleep: bool) -> void:
	if pending_severity > Severity.NONE:
		incubation_hours -= 1.0
		if incubation_hours <= 0.0:
			severity = pending_severity
			recovery_hours = DURATION_HOURS[severity]
			pending_severity = Severity.NONE
			incubation_hours = 0.0
			Notifier.send("Your stomach cramps. Something you ate was bad.")
			illness_changed.emit()
		return
	if not is_ill():
		return
	_stats.drain_hunger(HUNGER_DRAIN_PER_HOUR)
	_stats.drain_thirst(THIRST_DRAIN_PER_HOUR)
	if _roll() < VOMIT_CHANCE_PER_HOUR[severity]:
		_vomit()
	if _stats.thirst < WORSEN_THIRST:
		if severity < Severity.SEVERE and _roll() < WORSEN_CHANCE_PER_HOUR:
			severity += 1
			recovery_hours += WORSEN_EXTRA_HOURS
			Notifier.send("You're too dried out to fight it off. You feel worse.")
			illness_changed.emit()
	elif _stats.thirst >= RECOVERY_MIN_THIRST:
		recovery_hours -= ASLEEP_RECOVERY_FACTOR if asleep else 1.0
		if recovery_hours <= 0.0:
			severity = Severity.NONE
			recovery_hours = 0.0
			Notifier.send("Your stomach has settled. You're over it.")
			illness_changed.emit()

func _vomit() -> void:
	_stats.drain_hunger(VOMIT_HUNGER)
	_stats.drain_thirst(VOMIT_THIRST)
	Notifier.send("You double over and vomit.")
