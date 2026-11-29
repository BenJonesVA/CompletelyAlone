extends Node

signal stat_changed(stat_name: String, value: float)
signal knocked_out()
## Only for outside hits (bites, thorns). Ongoing drains from bleeding or
## infection use drain_health() so they don't count as "being hit" and
## interrupt a treatment procedure every frame.
signal damaged(amount: float)

const MAX_VALUE := 100.0

@export var hunger_depletion_per_hour := 10.0
@export var thirst_depletion_per_hour := 15.0
@export var fatigue_depletion_per_hour := 12.0
@export var critical_threshold := 15.0

var hunger := MAX_VALUE
var thirst := MAX_VALUE
var fatigue := MAX_VALUE
var health := MAX_VALUE

func _ready() -> void:
	add_to_group("saveable")

func get_save_data() -> Dictionary:
	return {
		"hunger": hunger,
		"thirst": thirst,
		"fatigue": fatigue,
		"health": health,
	}

func apply_save_data(data: Dictionary) -> void:
	hunger = data.get("hunger", hunger)
	thirst = data.get("thirst", thirst)
	fatigue = data.get("fatigue", fatigue)
	health = data.get("health", health)
	stat_changed.emit("hunger", hunger)
	stat_changed.emit("thirst", thirst)
	stat_changed.emit("fatigue", fatigue)
	stat_changed.emit("health", health)

func _process(delta: float) -> void:
	var hours_passed := (24.0 / TimeManager.DAY_LENGTH_SECONDS) * delta
	_deplete("hunger", hunger_depletion_per_hour * hours_passed)
	_deplete("thirst", thirst_depletion_per_hour * hours_passed)
	_deplete("fatigue", fatigue_depletion_per_hour * hours_passed)

func _deplete(stat_name: String, amount: float) -> void:
	var value: float = clamp(get(stat_name) - amount, 0.0, MAX_VALUE)
	set(stat_name, value)
	stat_changed.emit(stat_name, value)

func advance_hours(hours: float) -> void:
	_deplete("hunger", hunger_depletion_per_hour * hours)
	_deplete("thirst", thirst_depletion_per_hour * hours)
	_deplete("fatigue", fatigue_depletion_per_hour * hours)

func drain_hunger(amount: float) -> void:
	_deplete("hunger", amount)

func drain_thirst(amount: float) -> void:
	_deplete("thirst", amount)

func restore_hunger(amount: float) -> void:
	hunger = clamp(hunger + amount, 0.0, MAX_VALUE)
	stat_changed.emit("hunger", hunger)

func restore_thirst(amount: float) -> void:
	thirst = clamp(thirst + amount, 0.0, MAX_VALUE)
	stat_changed.emit("thirst", thirst)

func restore_fatigue(amount: float) -> void:
	fatigue = clamp(fatigue + amount, 0.0, MAX_VALUE)
	stat_changed.emit("fatigue", fatigue)

func damage_health(amount: float) -> void:
	damaged.emit(amount)
	drain_health(amount)

func drain_health(amount: float) -> void:
	if health <= 0.0:
		return
	health = clamp(health - amount, 0.0, MAX_VALUE)
	stat_changed.emit("health", health)
	if health <= 0.0:
		knocked_out.emit()

func restore_health(amount: float) -> void:
	health = clamp(health + amount, 0.0, MAX_VALUE)
	stat_changed.emit("health", health)

func is_critical() -> bool:
	return hunger <= critical_threshold or thirst <= critical_threshold or fatigue <= critical_threshold or health <= critical_threshold
