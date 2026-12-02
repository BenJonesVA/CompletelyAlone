extends Node
class_name SurvivalStats

signal stat_changed(stat_name: String, value: float)
signal knocked_out()
## Only for outside hits (bites, thorns). Ongoing drains from bleeding,
## infection or starvation use drain_health() so they don't count as "being
## hit" and interrupt a treatment procedure every frame.
signal damaged(amount: float)

const MAX_VALUE := 100.0
## Smallest per-frame change worth telling the HUD about (bars are ~50px).
const STAT_EMIT_STEP := 0.1

## Running on empty hurts. Dehydration kills far faster than hunger, as in life.
const STARVATION_HEALTH_PER_HOUR := 2.0
const DEHYDRATION_HEALTH_PER_HOUR := 5.0
## The body heals slowly on its own when fed, watered and rested, and faster
## asleep -- but not while blood loss or an untreated infection is winning.
const REGEN_PER_HOUR_AWAKE := 1.5
const REGEN_PER_HOUR_ASLEEP := 4.0
const REGEN_MIN_HUNGER := 40.0
const REGEN_MIN_THIRST := 40.0
const REGEN_MIN_FATIGUE := 25.0
## A sleeping body burns food and water much more slowly.
const SLEEP_DEPLETION_FACTOR := 0.4
## 8 hours restores a fully exhausted sleeper.
const FATIGUE_PER_SLEEP_HOUR := 12.5

@export var hunger_depletion_per_hour := 10.0
@export var thirst_depletion_per_hour := 15.0
@export var fatigue_depletion_per_hour := 12.0
@export var critical_threshold := 15.0

var hunger := MAX_VALUE
var thirst := MAX_VALUE
var fatigue := MAX_VALUE
var health := MAX_VALUE
var _last_emitted: Dictionary = {}

@onready var _injuries: InjuryState = get_parent().get_node_or_null("InjuryState")
@onready var _illness: IllnessState = get_parent().get_node_or_null("IllnessState")

func _ready() -> void:
	add_to_group("saveable")
	TimeManager.slept.connect(_on_slept)

func get_save_data() -> Dictionary:
	return {
		"hunger": hunger,
		"thirst": thirst,
		"fatigue": fatigue,
		"health": health,
	}

func apply_save_data(data: Dictionary) -> void:
	hunger = clampf(SaveUtil.get_float(data, "hunger", hunger), 0.0, MAX_VALUE)
	thirst = clampf(SaveUtil.get_float(data, "thirst", thirst), 0.0, MAX_VALUE)
	fatigue = clampf(SaveUtil.get_float(data, "fatigue", fatigue), 0.0, MAX_VALUE)
	health = clampf(SaveUtil.get_float(data, "health", health), 0.0, MAX_VALUE)
	_emit_stat("hunger", hunger, true)
	_emit_stat("thirst", thirst, true)
	_emit_stat("fatigue", fatigue, true)
	_emit_stat("health", health, true)

func _process(delta: float) -> void:
	if TimeManager.clock_paused:
		return
	var hours := TimeManager.HOURS_PER_SECOND * delta
	_deplete("hunger", hunger_depletion_per_hour * hours)
	_deplete("thirst", thirst_depletion_per_hour * hours)
	_deplete("fatigue", fatigue_depletion_per_hour * hours)
	_apply_body_effects(hours, false)

## Simulates the hours spent asleep or unconscious, one hour at a time so a
## stat hitting zero partway through starts hurting from that hour on.
func _on_slept(hours: float) -> void:
	var remaining := hours
	while remaining > 0.0 and health > 0.0:
		var step: float = min(remaining, 1.0)
		_deplete("hunger", hunger_depletion_per_hour * SLEEP_DEPLETION_FACTOR * step)
		_deplete("thirst", thirst_depletion_per_hour * SLEEP_DEPLETION_FACTOR * step)
		restore_fatigue(FATIGUE_PER_SLEEP_HOUR * step)
		_apply_body_effects(step, true)
		remaining -= step

func _apply_body_effects(hours: float, asleep: bool) -> void:
	var harm := 0.0
	if hunger <= 0.0:
		harm += STARVATION_HEALTH_PER_HOUR * hours
	if thirst <= 0.0:
		harm += DEHYDRATION_HEALTH_PER_HOUR * hours
	if harm > 0.0:
		drain_health(harm)
	elif _can_heal(asleep):
		restore_health((REGEN_PER_HOUR_ASLEEP if asleep else REGEN_PER_HOUR_AWAKE) * hours)

func _can_heal(asleep: bool) -> bool:
	if health <= 0.0 or health >= MAX_VALUE:
		return false
	if hunger < REGEN_MIN_HUNGER or thirst < REGEN_MIN_THIRST:
		return false
	if not asleep and fatigue < REGEN_MIN_FATIGUE:
		return false
	if _illness != null and not _illness.allows_healing():
		return false
	return _injuries == null or _injuries.allows_healing()

## Hours of sleep needed to be fully rested, from the current fatigue.
func hours_to_rest() -> float:
	return (MAX_VALUE - fatigue) / FATIGUE_PER_SLEEP_HOUR

func _deplete(stat_name: String, amount: float) -> void:
	var value: float = clamp(get(stat_name) - amount, 0.0, MAX_VALUE)
	set(stat_name, value)
	_emit_stat(stat_name, value, false)

## Per-frame drains only notify once the value has moved a visible step (or
## hit an end); one-off changes always notify.
func _emit_stat(stat_name: String, value: float, force: bool) -> void:
	var last: float = _last_emitted.get(stat_name, -INF)
	if force or absf(value - last) >= STAT_EMIT_STEP or value <= 0.0 or value >= MAX_VALUE:
		if not force and value == last:
			return
		_last_emitted[stat_name] = value
		stat_changed.emit(stat_name, value)

func drain_hunger(amount: float) -> void:
	_deplete("hunger", amount)

func drain_thirst(amount: float) -> void:
	_deplete("thirst", amount)

func restore_hunger(amount: float) -> void:
	hunger = clamp(hunger + amount, 0.0, MAX_VALUE)
	_emit_stat("hunger", hunger, true)

func restore_thirst(amount: float) -> void:
	thirst = clamp(thirst + amount, 0.0, MAX_VALUE)
	_emit_stat("thirst", thirst, true)

func restore_fatigue(amount: float) -> void:
	fatigue = clamp(fatigue + amount, 0.0, MAX_VALUE)
	_emit_stat("fatigue", fatigue, true)

func damage_health(amount: float) -> void:
	damaged.emit(amount)
	drain_health(amount)

func drain_health(amount: float) -> void:
	if health <= 0.0:
		return
	health = clamp(health - amount, 0.0, MAX_VALUE)
	_emit_stat("health", health, false)
	if health <= 0.0:
		knocked_out.emit()

func restore_health(amount: float) -> void:
	if amount <= 0.0:
		return
	health = clamp(health + amount, 0.0, MAX_VALUE)
	_emit_stat("health", health, true)

func is_critical() -> bool:
	return hunger <= critical_threshold or thirst <= critical_threshold or fatigue <= critical_threshold or health <= critical_threshold
