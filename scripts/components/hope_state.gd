extends Node
class_name HopeState

## How much the player still believes things can get better. It is never
## shown as a number: you read it from the mood line on the character
## screen, the thoughts that surface in the journal, and the world going
## grey. It follows how mood behaves in real life:
## - Mood has inertia. Events don't jump it; each one becomes a mood effect
##   that plays out over hours (a good meal) or days (finding the dead).
## - Doing things helps (behavioural activation); sitting idle drains more,
##   because rumination is worst alone with nothing to do.
## - Daylight and getting outside lift it; long stretches indoors or in the
##   dark wear it down; being outside at night is frightening.
## - Hunger, thirst, pain, illness and exhaustion all drag it down.
## - Routine (your own bed, regular meals) steadies it; doing the same few
##   things day after day erodes it (monotony); new places give purpose.
## - Pleasures wear off with repetition (hedonic adaptation), and when hope
##   is low they reach you less (anhedonia), so climbing out takes effort.
## - Sleep goes wrong both ways: insomnia, then oversleeping at the bottom.
## - Some days are just better or worse than others, for no reason.
## Low hope slows you, blunts your focus (worse odds on skilled actions),
## dulls your appetite and, at the very bottom, sometimes stops you starting
## a task at all. It never kills you directly.

signal hope_changed(stage: int)

enum Stage { STEADY, LOW, DESPONDENT, HOPELESS }

const MAX_HOPE := 100.0
const START_HOPE := 60.0
## Hope at or above each value is that stage or better.
const STAGE_FLOORS := [60.0, 40.0, 20.0]

const SPEED_MULTIPLIERS := [1.0, 0.95, 0.9, 0.85]
const SKILL_MODIFIERS := [0.0, -0.05, -0.1, -0.15]
## How much a pleasure still reaches you.
const ANHEDONIA := [1.0, 1.0, 0.75, 0.5]
const APPETITE := [1.0, 1.0, 0.85, 0.85]
const REFUSE_CHANCE := 0.15

# Hourly drift, per in-game hour.
const ISOLATION_PER_HOUR := -0.5
const IDLE_PER_HOUR := -0.6
const ACTIVE_PER_HOUR := 0.3
const DAYLIGHT_OUTSIDE_PER_HOUR := 0.4
const NIGHT_OUTSIDE_PER_HOUR := -1.0
const NIGHT_INDOORS_PER_HOUR := -0.2
## After this long without daylight outside, being shut in starts to tell.
const SHUT_IN_AFTER_HOURS := 24.0
const SHUT_IN_PER_HOUR := -0.5
const NEED_LOW := 25.0
const NEED_PER_HOUR := -0.4
const EXHAUSTED_FATIGUE := 20.0
const HURT_HEALTH := 50.0
const INJURED_PER_HOUR := -0.5
const ILL_PER_HOUR := -0.75
const KEEPSAKE_PER_HOUR := 0.1
const KEEPSAKE_CAP := 0.6
const ROUTINE_MAX_PER_HOUR := 0.5
const ROUTINE_BASELINE := 0.2
const ROUTINE_MEALS := 2
const MEAL_MIN_HUNGER := 10.0
## Fewer distinct places and activities than this over the last days drains.
const VARIETY_TARGET := 5
const MONOTONY_MAX_PER_HOUR := -0.5
const DAY_SWING := 0.3
const HISTORY_DAYS := 3

## Repeating something halves what it gives; that memory halves each day.
const REPEAT_DECAY := 0.5
const REPEAT_MEMORY_HOURS := 24.0
## How a mood effect is delivered: ONSET_SHARE of it over onset hours, the
## rest tapering off over fade hours.
const ONSET_SHARE := 0.6

## First-time weights for what you find of other people's last days.
const GRIEF := {
	"home_fridge_note": -4.0,
	"house1_meal": -3.0,
	"house1_note": -4.0,
	"house1_photo": 2.0,
	"house2_bags": -4.0,
	"house2_journal": -6.0,
	"house2_remains": -15.0,
	"house3_remains": -15.0,
	"house3_letter": -8.0,
	"house3_drawing": -6.0,
	"street_driver": -12.0,
}
## Finding a previous self (lore id previous_self_<id>): like the other dead.
const PREVIOUS_SELF_PREFIX := "previous_self_"
const PREVIOUS_SELF_GRIEF := -15.0
const GRIEF_ONSET_HOURS := 2.0
const GRIEF_FADE_HOURS := 72.0
## Walking back into a place where you found the dead.
const REMINDER_SHARE := 0.25
const REMINDER_COOLDOWN_HOURS := 24.0
## Anything new found gives a little purpose.
const FIND_PURPOSE := 1.0
const COLLAPSE_HOPE := -10.0

const STAGE_THOUGHTS := [
	"You feel steadier. Maybe you can actually do this.",
	"Everything feels heavy today.",
	"It's hard to care about anything.",
	"What's the point of any of this?",
]
const LOW_THOUGHTS := [
	["You catch yourself talking out loud to no one.",
	 "You keep thinking you hear a car. You never do.",
	 "You count the days since you last heard a voice."],
	["You stand in the doorway for a long time, not going anywhere.",
	 "You can't remember the last time you laughed.",
	 "The quiet presses in on you."],
	["Nobody would even know if you stopped.",
	 "You stare at the wall. An hour goes by.",
	 "Everyone you knew is gone. Why are you still here?"],
]
const GOOD_THOUGHTS := [
	"For a minute, it almost feels normal.",
	"Something in your chest loosens a little.",
	"You remember what it was like to look forward to things.",
]
const THOUGHT_MIN_HOURS := 4.0
const THOUGHT_MAX_HOURS := 8.0
const GOOD_THOUGHT_MIN := 3.0

var hope := START_HOPE
## [{id, total, onset, fade, start}]; start is an absolute in-game hour.
var effects: Array = []
## id -> {count, last}: how often something pleasant has been done lately.
var feel_counts: Dictionary = {}
## The last HISTORY_DAYS + 1 days, newest last:
## {day, slept_in_bed, meals, variety: Array[String]}
var days: Array = []
var visited: Array[String] = []
var day_swing := 0.0
var last_daylight_hour := 0.0

var _stage: int = Stage.STEADY
var _last_total_hours := 0.0
var _next_thought_hour := 0.0
var _reminder_hours: Dictionary = {}
## keepsakes_at_home() cache, valid while PlacedKeepsake.generation matches.
var _keepsake_generation := -1
var _keepsake_count := 0
var _active_time := 0.0
var _total_time := 0.0
var _places: Array = []

@onready var _stats: SurvivalStats = get_parent().get_node("SurvivalStats")
@onready var _injuries: InjuryState = get_parent().get_node("InjuryState")
@onready var _illness: IllnessState = get_parent().get_node("IllnessState")

func _ready() -> void:
	add_to_group("saveable")
	TimeManager.time_changed.connect(_on_time_changed)
	TimeManager.slept.connect(_on_slept)
	TimeManager.morning_arrived.connect(_on_morning)
	var discoveries: Discoveries = get_parent().get_node_or_null("Discoveries")
	if discoveries != null:
		discoveries.discovered.connect(_on_discovered)
	_last_total_hours = TimeManager.get_total_hours()
	last_daylight_hour = _last_total_hours
	_stage = stage()
	_schedule_thought()
	_today()

# ---------------------------------------------------------------- reading

func stage() -> int:
	for i in STAGE_FLOORS.size():
		if hope >= STAGE_FLOORS[i]:
			return i
	return Stage.HOPELESS

func get_speed_multiplier() -> float:
	return SPEED_MULTIPLIERS[stage()]

## Added to the success chance of skilled actions: poor focus.
func get_skill_modifier() -> float:
	return SKILL_MODIFIERS[stage()]

func get_appetite_factor() -> float:
	return APPETITE[stage()]

## At the bottom, you sometimes can't make yourself start. Only ever asked
## of optional effort (searching, forcing, foraging, cooking) -- never of
## eating, drinking, sleeping, treatment or comforts.
func refuses() -> bool:
	if stage() != Stage.HOPELESS or _roll() >= REFUSE_CHANCE:
		return false
	Notifier.send("You stand there. What's the point.")
	return true

func mood_line() -> String:
	match stage():
		Stage.STEADY:
			return "You're holding together."
		Stage.LOW:
			return "Everything feels heavy."
		Stage.DESPONDENT:
			return "It's hard to care about anything."
	return "What's the point of any of this?"

func is_home() -> bool:
	for place in _places:
		if place.is_home:
			return true
	return false

func is_indoors() -> bool:
	for place in _places:
		if place.indoors:
			return true
	return false

## Keepsakes you've set out somewhere inside your home.
func keepsakes_at_home() -> int:
	if _keepsake_generation == PlacedKeepsake.generation:
		return _keepsake_count
	var count := 0
	for home in get_tree().get_nodes_in_group("home_place"):
		for keepsake in get_tree().get_nodes_in_group("placed_keepsake"):
			if home.contains(keepsake.global_position):
				count += 1
	_keepsake_generation = PlacedKeepsake.generation
	_keepsake_count = count
	return count

# ---------------------------------------------------------------- events

## Something lifted or hurt you. amount is the whole of it; it arrives over
## onset hours and lingers over fade hours. Pleasures (amount > 0) wear off
## with repetition and reach you less when you're low. Returns what was
## actually felt.
func feel(id: String, amount: float, onset := 0.5, fade := 4.0) -> float:
	var now := TimeManager.get_total_hours()
	var felt := amount
	if amount > 0.0:
		felt *= ANHEDONIA[stage()] * pow(REPEAT_DECAY, _recent_count(id, now))
		feel_counts[id] = {"count": _recent_count(id, now) + 1.0, "last": now}
		if felt >= GOOD_THOUGHT_MIN:
			_send_thought(GOOD_THOUGHTS)
	if absf(felt) < 0.01:
		return 0.0
	effects.append({"id": id, "total": felt, "onset": maxf(onset, 0.01), "fade": maxf(fade, 0.01), "start": now})
	return felt

func _recent_count(id: String, now: float) -> float:
	if not feel_counts.has(id):
		return 0.0
	var entry: Dictionary = feel_counts[id]
	return float(entry["count"]) * pow(0.5, maxf(now - float(entry["last"]), 0.0) / REPEAT_MEMORY_HOURS)

## Washing the day off takes a little of the edge off grief still landing.
func soften_grief(share: float) -> void:
	var now := TimeManager.get_total_hours()
	for effect in effects:
		if effect["total"] < 0.0:
			var left: float = effect["total"] * (1.0 - _delivered(effect, now))
			effect["total"] -= left * share

## Something worth noting today: a place, a pastime. Feeds variety.
func note_activity(id: String) -> void:
	var today := _today()
	if not today["variety"].has(id):
		today["variety"].append(id)

func note_meal(item: ConsumableItem) -> void:
	if item.hunger_restore >= MEAL_MIN_HUNGER:
		_today()["meals"] += 1

func note_slept_in_bed() -> void:
	_today()["slept_in_bed"] = true

## True if the player is close enough to a table to sit and eat there.
func is_at_table() -> bool:
	var player := get_parent() as Node2D
	for table in get_tree().get_nodes_in_group("table"):
		if table.is_in_range(player):
			return true
	return false

func entered_place(place: Node) -> void:
	if not _places.has(place):
		_places.append(place)
	note_activity(place.place_id)
	if not visited.has(place.place_id):
		visited.append(place.place_id)
		if place.purpose > 0.0:
			feel("visit_" + place.place_id, place.purpose, 0.5, 6.0)
	_reminder(place)

func exited_place(place: Node) -> void:
	_places.erase(place)

## Seeing the body you found here again brings a smaller wave of it back.
func _reminder(place: Node) -> void:
	var discoveries: Discoveries = get_parent().get_node_or_null("Discoveries")
	if discoveries == null:
		return
	var now := TimeManager.get_total_hours()
	for lore_id in place.reminder_lore_ids:
		if not discoveries.has_found(lore_id) or not has_grief(lore_id):
			continue
		if now - float(_reminder_hours.get(lore_id, -INF)) < REMINDER_COOLDOWN_HOURS:
			continue
		_reminder_hours[lore_id] = now
		feel("reminder_" + lore_id, grief_weight(lore_id) * REMINDER_SHARE, 0.5, 12.0)
		Notifier.send_flavor("You can't stop thinking about what's in here.")

func _on_discovered(lore_id: String) -> void:
	if lore_id == "":
		return
	note_activity("find_" + lore_id)
	feel("find", FIND_PURPOSE, 0.5, 6.0)
	if has_grief(lore_id):
		var weight: float = grief_weight(lore_id)
		if weight < 0.0:
			_reminder_hours[lore_id] = TimeManager.get_total_hours()
			feel("grief_" + lore_id, weight, GRIEF_ONSET_HOURS, GRIEF_FADE_HOURS)
		else:
			feel("grief_" + lore_id, weight, 1.0, 24.0)

func has_grief(lore_id: String) -> bool:
	return GRIEF.has(lore_id) or lore_id.begins_with(PREVIOUS_SELF_PREFIX)

func grief_weight(lore_id: String) -> float:
	if lore_id.begins_with(PREVIOUS_SELF_PREFIX):
		return PREVIOUS_SELF_GRIEF
	return GRIEF.get(lore_id, 0.0)

func collapsed() -> void:
	feel("collapse", COLLAPSE_HOPE, 1.0, 48.0)
	Notifier.send("You nearly died out here. The thought won't leave you.")

# ---------------------------------------------------------------- time

func _physics_process(delta: float) -> void:
	if TimeManager.clock_paused:
		return
	var player := get_parent()
	_total_time += delta
	if player.velocity.length() > 1.0 or player.is_busy():
		_active_time += delta

func _on_time_changed(_time_of_day: float, _day: int) -> void:
	var total := TimeManager.get_total_hours()
	var hours := maxf(total - _last_total_hours, 0.0)
	_last_total_hours = total
	if hours > 0.0:
		advance(hours, false)

func _on_slept(hours: float) -> void:
	var remaining := hours
	var start := TimeManager.get_total_hours() - hours
	var t := start
	while remaining > 0.0:
		var step: float = minf(remaining, 1.0)
		t += step
		_advance_at(step, true, t)
		remaining -= step
	_last_total_hours = TimeManager.get_total_hours()

func _on_morning(_day: int) -> void:
	day_swing = (_roll() * 2.0 - 1.0) * DAY_SWING
	_today()

## Moves hope on by hours of drift and mood effects. Public for tests.
func advance(hours: float, asleep: bool) -> void:
	_advance_at(hours, asleep, TimeManager.get_total_hours())

func _advance_at(hours: float, asleep: bool, now: float) -> void:
	var delta := get_drift(asleep) * hours
	delta += _effects_delta(now - hours, now)
	hope = clampf(hope + delta, 0.0, MAX_HOPE)
	_active_time = 0.0
	_total_time = 0.0
	if not asleep and not is_indoors() and not TimeManager.is_night():
		last_daylight_hour = now
	_check_stage()
	if not asleep and now >= _next_thought_hour:
		_schedule_thought()
		var s := stage()
		if s > Stage.STEADY:
			_send_thought(LOW_THOUGHTS[s - 1])

## Hope per hour from your situation right now, before mood effects.
func get_drift(asleep: bool) -> float:
	var drift := ISOLATION_PER_HOUR + day_swing
	if not asleep:
		var active := _active_time / _total_time if _total_time > 0.0 else 0.0
		drift += lerpf(IDLE_PER_HOUR, ACTIVE_PER_HOUR, active)
		var night := TimeManager.is_night()
		if not is_indoors():
			drift += NIGHT_OUTSIDE_PER_HOUR if night else DAYLIGHT_OUTSIDE_PER_HOUR
		elif night:
			drift += NIGHT_INDOORS_PER_HOUR
		if TimeManager.get_total_hours() - last_daylight_hour > SHUT_IN_AFTER_HOURS:
			drift += SHUT_IN_PER_HOUR
		if is_home():
			drift += minf(keepsakes_at_home() * KEEPSAKE_PER_HOUR, KEEPSAKE_CAP)
	drift += _needs_drift()
	drift += get_routine_drift()
	drift += get_monotony_drift()
	return drift

func _needs_drift() -> float:
	var drift := 0.0
	if _stats.hunger < NEED_LOW:
		drift += NEED_PER_HOUR
	if _stats.thirst < NEED_LOW:
		drift += NEED_PER_HOUR
	if _stats.fatigue < EXHAUSTED_FATIGUE:
		drift += NEED_PER_HOUR
	if _stats.health < HURT_HEALTH:
		drift += NEED_PER_HOUR
	if _injuries.has_any_injury():
		drift += INJURED_PER_HOUR
	if _illness.is_ill():
		drift += ILL_PER_HOUR
	return drift

## From the last HISTORY_DAYS full days: sleeping in your own bed and
## eating ROUTINE_MEALS meals each count for half a day.
func get_routine_drift() -> float:
	var past := _past_days()
	if past.is_empty():
		return 0.0
	var score := 0.0
	for d in past:
		if d["slept_in_bed"]:
			score += 0.5
		if d["meals"] >= ROUTINE_MEALS:
			score += 0.5
	score /= past.size()
	return score * ROUTINE_MAX_PER_HOUR - ROUTINE_BASELINE

## How few distinct places and things filled the last days (today included).
func get_monotony_drift() -> float:
	if _past_days().is_empty():
		return 0.0
	var seen: Array = []
	for d in days:
		for id in d["variety"]:
			if not seen.has(id):
				seen.append(id)
	if seen.size() >= VARIETY_TARGET:
		return 0.0
	return MONOTONY_MAX_PER_HOUR * (1.0 - float(seen.size()) / VARIETY_TARGET)

func _past_days() -> Array:
	var past: Array = []
	for d in days:
		if d["day"] < TimeManager.day:
			past.append(d)
	return past

func _today() -> Dictionary:
	if days.is_empty() or days.back()["day"] != TimeManager.day:
		days.append({"day": TimeManager.day, "slept_in_bed": false, "meals": 0, "variety": []})
		while days.size() > HISTORY_DAYS + 1:
			days.pop_front()
	return days.back()

func _effects_delta(from: float, to: float) -> float:
	var delta := 0.0
	var still: Array = []
	for effect in effects:
		delta += effect["total"] * (_delivered(effect, to) - _delivered(effect, from))
		if _delivered(effect, to) < 1.0:
			still.append(effect)
	effects = still
	return delta

## Share of an effect delivered by hour t.
func _delivered(effect: Dictionary, t: float) -> float:
	var e := t - float(effect["start"])
	if e <= 0.0:
		return 0.0
	var onset: float = effect["onset"]
	if e < onset:
		return ONSET_SHARE * e / onset
	var f := minf((e - onset) / float(effect["fade"]), 1.0)
	return ONSET_SHARE + (1.0 - ONSET_SHARE) * (1.0 - pow(1.0 - f, 2.0))

func _check_stage() -> void:
	var s := stage()
	if s == _stage:
		return
	_stage = s
	_send_thought([STAGE_THOUGHTS[s]])
	hope_changed.emit(s)

## A hope thought, skipping any line still in its cooldown so a repeated
## pick does not go quiet when another line is free.
func _send_thought(pool: Array) -> void:
	var open: Array = []
	for line in pool:
		if Notifier.can_send_flavor(line):
			open.append(line)
	if not open.is_empty():
		Notifier.send_flavor(Rng.pick(open))

func _schedule_thought() -> void:
	_next_thought_hour = TimeManager.get_total_hours() + Rng.randf_range(THOUGHT_MIN_HOURS, THOUGHT_MAX_HOURS)

func _roll() -> float:
	return Rng.roll("hope")

## Tests: put hope somewhere without the thoughts and effects firing.
func set_hope(value: float) -> void:
	hope = clampf(value, 0.0, MAX_HOPE)
	_stage = stage()
	hope_changed.emit(_stage)

func clear_all() -> void:
	effects.clear()
	feel_counts.clear()
	days.clear()
	visited.clear()
	_reminder_hours.clear()
	day_swing = 0.0
	last_daylight_hour = TimeManager.get_total_hours()
	_last_total_hours = last_daylight_hour
	set_hope(START_HOPE)
	_today()

# ---------------------------------------------------------------- save

func get_save_data() -> Dictionary:
	return {
		"hope": hope,
		"effects": effects.duplicate(true),
		"feel_counts": feel_counts.duplicate(true),
		"days": days.duplicate(true),
		"visited": visited.duplicate(),
		"day_swing": day_swing,
		"last_daylight_hour": last_daylight_hour,
		"reminders": _reminder_hours.duplicate(),
	}

func apply_save_data(data: Dictionary) -> void:
	hope = clampf(SaveUtil.get_float(data, "hope", START_HOPE), 0.0, MAX_HOPE)
	effects = []
	for value in SaveUtil.get_array(data, "effects"):
		var e := SaveUtil.as_dict(value, "HopeState effects")
		if e.is_empty():
			continue
		effects.append({"id": SaveUtil.get_string(e, "id", ""), "total": SaveUtil.get_float(e, "total", 0.0),
				"onset": maxf(SaveUtil.get_float(e, "onset", 0.01), 0.01),
				"fade": maxf(SaveUtil.get_float(e, "fade", 0.01), 0.01),
				"start": SaveUtil.get_float(e, "start", 0.0)})
	feel_counts = {}
	var saved_counts := SaveUtil.get_dict(data, "feel_counts")
	for id in saved_counts:
		var c := SaveUtil.as_dict(saved_counts[id], "HopeState feel_counts")
		if not c.is_empty():
			feel_counts[String(id)] = {"count": SaveUtil.get_float(c, "count", 0.0),
					"last": SaveUtil.get_float(c, "last", 0.0)}
	days.clear()
	for value in SaveUtil.get_array(data, "days"):
		var d := SaveUtil.as_dict(value, "HopeState days")
		if d.is_empty() or not (d.get("day") is float or d.get("day") is int):
			continue
		var variety: Array = []
		for v in SaveUtil.get_array(d, "variety"):
			if v is String:
				variety.append(v)
		days.append({"day": SaveUtil.get_int(d, "day", 0), "slept_in_bed": SaveUtil.get_bool(d, "slept_in_bed", false),
				"meals": SaveUtil.get_int(d, "meals", 0), "variety": variety})
	visited.clear()
	for id in SaveUtil.get_array(data, "visited"):
		if id is String:
			visited.append(id)
	day_swing = SaveUtil.get_float(data, "day_swing", 0.0)
	_reminder_hours = {}
	var saved_reminders := SaveUtil.get_dict(data, "reminders")
	for lore_id in saved_reminders:
		if saved_reminders[lore_id] is float or saved_reminders[lore_id] is int:
			_reminder_hours[String(lore_id)] = float(saved_reminders[lore_id])
	# The clock has already jumped to the saved time; don't count the jump.
	_last_total_hours = TimeManager.get_total_hours()
	last_daylight_hour = SaveUtil.get_float(data, "last_daylight_hour", _last_total_hours)
	_stage = stage()
	_schedule_thought()
	_today()
	hope_changed.emit(_stage)
