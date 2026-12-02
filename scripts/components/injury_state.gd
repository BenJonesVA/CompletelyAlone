extends Node
class_name InjuryState

## Owns every injury on the player. Escalation is rolled once per in-game hour
## (driven by TimeManager, so sleeping counts too); ongoing health loss is
## drained per real second awake, and per simulated hour while asleep.

signal injuries_changed()

enum Injury { BLEEDING, SPRAIN, INFECTION }

const BLEED_DRAIN_PER_SECOND := 0.3
const BLEED_DURATION := 90.0
const INFECTION_FROM_BLEED_CHANCE := 0.5

const INFECTION_MAX_SEVERITY := 4
const INFECTION_ESCALATE_CHANCE_PER_HOUR := 0.35
const INFECTION_DRAIN_PER_SECOND := [0.0, 0.02, 0.06, 0.15, 0.4]
const INFECTION_RECOVERY_HOURS := 4.0
const INFECTION_NAMES := ["", "mild", "spreading", "severe", "critical"]

const SPRAIN_MAX_SEVERITY := 3
const SPRAIN_ESCALATE_CHANCE_PER_HOUR := 0.25
## Real seconds of walking within an in-game hour before an untreated sprain
## risks getting worse. Resting it (standing still, sleeping) never worsens it.
const SPRAIN_WALK_SECONDS_TO_RISK := 5.0
const SPRAIN_SPEED_MULTIPLIER := [1.0, 0.75, 0.6, 0.45]
const BRACED_SPRAIN_SPEED_MULTIPLIER := 0.85
const SPRAIN_RECOVERY_HOURS := 6.0
const SPRAIN_NAMES := ["", "mild", "moderate", "severe"]

var is_bleeding := false
var bleed_timer := 0.0
var infection_severity := 0
var infection_treated := false
var infection_recovery_hours := 0.0
var sprain_severity := 0
var sprain_treated := false
var sprain_recovery_hours := 0.0

var _last_total_hours := 0.0
var _hour_accumulator := 0.0
var _walked_seconds := 0.0

@onready var _stats: SurvivalStats = get_parent().get_node("SurvivalStats")
@onready var _body: CharacterBody2D = get_parent() as CharacterBody2D

func _ready() -> void:
	add_to_group("saveable")
	TimeManager.time_changed.connect(_on_time_changed)
	TimeManager.slept.connect(_on_slept)
	_last_total_hours = TimeManager.get_total_hours()

func get_save_data() -> Dictionary:
	return {
		"is_bleeding": is_bleeding,
		"bleed_timer": bleed_timer,
		"infection_severity": infection_severity,
		"infection_treated": infection_treated,
		"infection_recovery_hours": infection_recovery_hours,
		"sprain_severity": sprain_severity,
		"sprain_treated": sprain_treated,
		"sprain_recovery_hours": sprain_recovery_hours,
		"hour_accumulator": _hour_accumulator,
	}

func apply_save_data(data: Dictionary) -> void:
	is_bleeding = SaveUtil.get_bool(data, "is_bleeding", is_bleeding)
	bleed_timer = SaveUtil.get_float(data, "bleed_timer", bleed_timer)
	infection_severity = SaveUtil.get_int(data, "infection_severity", infection_severity)
	infection_treated = SaveUtil.get_bool(data, "infection_treated", infection_treated)
	infection_recovery_hours = SaveUtil.get_float(data, "infection_recovery_hours", infection_recovery_hours)
	sprain_severity = SaveUtil.get_int(data, "sprain_severity", sprain_severity)
	sprain_treated = SaveUtil.get_bool(data, "sprain_treated", sprain_treated)
	sprain_recovery_hours = SaveUtil.get_float(data, "sprain_recovery_hours", sprain_recovery_hours)
	_hour_accumulator = SaveUtil.get_float(data, "hour_accumulator", 0.0)
	# TimeManager has already jumped to the saved clock; don't count that jump
	# as hours the injuries spent untreated.
	_last_total_hours = TimeManager.get_total_hours()
	injuries_changed.emit()

func _process(delta: float) -> void:
	if TimeManager.clock_paused:
		return
	if _body != null and _body.velocity != Vector2.ZERO:
		_walked_seconds += delta
	if is_bleeding:
		_stats.drain_health(BLEED_DRAIN_PER_SECOND * delta)
		bleed_timer -= delta
		# The drain can collapse the player, which clears every injury -- don't
		# then treat that as the bleed stopping on its own and roll infection.
		if is_bleeding and _stats.health > 0.0 and bleed_timer <= 0.0:
			_bleeding_stopped_untreated()
	if _infection_draining():
		_stats.drain_health(INFECTION_DRAIN_PER_SECOND[infection_severity] * delta)

func _infection_draining() -> bool:
	return infection_severity > 0 and not infection_treated

func _on_time_changed(_time_of_day: float, _day: int) -> void:
	var total := TimeManager.get_total_hours()
	_hour_accumulator += max(total - _last_total_hours, 0.0)
	_last_total_hours = total
	while _hour_accumulator >= 1.0:
		_hour_accumulator -= 1.0
		_hourly_tick()

## Hours asleep or unconscious: no walking, but an untreated infection keeps
## draining and keeps rolling to escalate -- it can kill you in your sleep.
func _on_slept(hours: float) -> void:
	_walked_seconds = 0.0
	var remaining := hours
	while remaining > 0.0 and _stats.health > 0.0:
		var step: float = min(remaining, 1.0)
		if _infection_draining():
			_stats.drain_health(INFECTION_DRAIN_PER_SECOND[infection_severity] * TimeManager.SECONDS_PER_HOUR * step)
		_hour_accumulator += step
		while _hour_accumulator >= 1.0:
			_hour_accumulator -= 1.0
			_hourly_tick()
		remaining -= step
	# The clock has already moved; time_changed must not count it a second time.
	_last_total_hours = TimeManager.get_total_hours()

func _hourly_tick() -> void:
	var walked := _walked_seconds >= SPRAIN_WALK_SECONDS_TO_RISK
	_walked_seconds = 0.0
	var changed := false
	if infection_severity > 0:
		if infection_treated:
			infection_recovery_hours -= 1.0
			if infection_recovery_hours <= 0.0:
				infection_severity = 0
				infection_treated = false
				Notifier.send("The infection has cleared up.")
				changed = true
		elif infection_severity < INFECTION_MAX_SEVERITY and Rng.randf() <= INFECTION_ESCALATE_CHANCE_PER_HOUR:
			infection_severity += 1
			Notifier.send(_infection_worsened_text())
			changed = true
	if sprain_severity > 0:
		if sprain_treated:
			sprain_recovery_hours -= 1.0
			if sprain_recovery_hours <= 0.0:
				sprain_severity = 0
				sprain_treated = false
				Notifier.send("Your ankle feels strong again.")
				changed = true
		elif walked and sprain_severity < SPRAIN_MAX_SEVERITY and Rng.randf() <= SPRAIN_ESCALATE_CHANCE_PER_HOUR:
			sprain_severity += 1
			Notifier.send("Walking on that ankle is making it worse.")
			changed = true
	if changed:
		injuries_changed.emit()

func _infection_worsened_text() -> String:
	match infection_severity:
		2:
			return "The redness around the wound is spreading."
		3:
			return "You're running a fever. The wound is hot and swollen."
		_:
			return "You feel delirious. The infection is in your blood."

func _bleeding_stopped_untreated() -> void:
	is_bleeding = false
	bleed_timer = 0.0
	if infection_severity == 0 and Rng.randf() <= INFECTION_FROM_BLEED_CHANCE:
		infection_severity = 1
		infection_treated = false
		Notifier.send("The bleeding stopped, but the wound looks red and swollen.")
	else:
		Notifier.send("The bleeding has stopped on its own.")
	injuries_changed.emit()

func start_bleeding() -> void:
	is_bleeding = true
	bleed_timer = BLEED_DURATION
	injuries_changed.emit()

func start_sprain() -> void:
	sprain_severity = clampi(sprain_severity + 1, 1, SPRAIN_MAX_SEVERITY)
	sprain_treated = false
	injuries_changed.emit()

func needs_treatment(injury: Injury) -> bool:
	match injury:
		Injury.BLEEDING:
			return is_bleeding
		Injury.SPRAIN:
			return sprain_severity > 0 and not sprain_treated
		Injury.INFECTION:
			return infection_severity > 0 and not infection_treated
	return false

## 1 for an active bleed; the 1-based severity level for sprain/infection.
func get_severity(injury: Injury) -> int:
	match injury:
		Injury.BLEEDING:
			return 1 if is_bleeding else 0
		Injury.SPRAIN:
			return sprain_severity
		Injury.INFECTION:
			return infection_severity
	return 0

func treat(injury: Injury) -> void:
	match injury:
		Injury.BLEEDING:
			is_bleeding = false
			bleed_timer = 0.0
		Injury.SPRAIN:
			sprain_treated = true
			sprain_recovery_hours = SPRAIN_RECOVERY_HOURS
		Injury.INFECTION:
			infection_treated = true
			infection_recovery_hours = INFECTION_RECOVERY_HOURS
	injuries_changed.emit()

func clear_all() -> void:
	is_bleeding = false
	bleed_timer = 0.0
	infection_severity = 0
	infection_treated = false
	sprain_severity = 0
	sprain_treated = false
	injuries_changed.emit()

func has_any_injury() -> bool:
	return is_bleeding or infection_severity > 0 or sprain_severity > 0

## False while something is actively losing the fight (open bleed, untreated
## infection) -- natural healing waits until it's dealt with.
func allows_healing() -> bool:
	return not is_bleeding and not _infection_draining()

func get_speed_multiplier() -> float:
	if sprain_severity == 0:
		return 1.0
	if sprain_treated:
		return BRACED_SPRAIN_SPEED_MULTIPLIER
	return SPRAIN_SPEED_MULTIPLIER[sprain_severity]

func describe_infection() -> String:
	var text: String = "Infected wound (%s)" % INFECTION_NAMES[infection_severity]
	return text + (" - treated, healing" if infection_treated else "")

func describe_sprain() -> String:
	var text: String = "Sprained ankle (%s)" % SPRAIN_NAMES[sprain_severity]
	return text + (" - braced, healing" if sprain_treated else "")
