extends RefCounted
class_name Freshness

## How old a stack of perishable food is. Items are shared resources, so the
## age lives on the stack itself (an inventory slot or a container entry):
## "age" is the hours it had aged when it last moved, "since" is the in-game
## hour it arrived. Its age now is age + (now - since) * rate, where rate is
## where it sits (1.0 out in the open, less in a powered fridge). Nothing
## ticks; moving a stack freezes its age and starts the clock again.

enum Stage { FRESH, STALE, ROTTEN }

const STAGE_NAMES := ["fresh", "stale", "rotten"]
## How much of the food's value you still get from it.
const NUTRITION_FACTOR := [1.0, 0.7, 0.4]
## Chance that eating it gives you food poisoning.
const POISON_CHANCE := [0.0, 0.1, 0.6]
## Icon tint per stage: stale yellows, rotten goes brown-green.
const TINTS := [Color(1, 1, 1), Color(0.9, 0.92, 0.55), Color(0.55, 0.6, 0.3)]

static func is_perishable(item: ItemData) -> bool:
	return item != null and item.rotten_after_hours > 0.0

static func now() -> float:
	return TimeManager.get_total_hours()

static func current_age(entry: Dictionary, rate: float = 1.0) -> float:
	var since: float = entry.get("since", now())
	return float(entry.get("age", 0.0)) + maxf(now() - since, 0.0) * rate

static func stage_for_age(item: ItemData, age: float) -> int:
	if not is_perishable(item):
		return Stage.FRESH
	if age >= item.rotten_after_hours:
		return Stage.ROTTEN
	if item.stale_after_hours > 0.0 and age >= item.stale_after_hours:
		return Stage.STALE
	return Stage.FRESH

static func stage(entry: Dictionary, rate: float = 1.0) -> int:
	return stage_for_age(entry["item"], current_age(entry, rate))

## Sets an entry's age to age, counting from now.
static func set_age(entry: Dictionary, age: float) -> void:
	if is_perishable(entry["item"]):
		entry["age"] = age
		entry["since"] = now()

## Fixes the age reached at rate, so the entry can move somewhere with a
## different rate. Returns that age.
static func freeze(entry: Dictionary, rate: float = 1.0) -> float:
	var age := current_age(entry, rate)
	set_age(entry, age)
	return age

static func label(stage_value: int) -> String:
	return STAGE_NAMES[stage_value]

static func tint(stage_value: int) -> Color:
	return TINTS[stage_value]

## Adds the age fields to a saved entry.
static func save_fields(entry: Dictionary, saved: Dictionary) -> Dictionary:
	if entry.has("age"):
		saved["age"] = entry["age"]
		saved["since"] = entry["since"]
	return saved

## Saves from before spoilage (or non-perishables) load as fresh.
static func load_fields(saved: Dictionary, entry: Dictionary) -> Dictionary:
	if is_perishable(entry["item"]):
		entry["age"] = maxf(SaveUtil.get_float(saved, "age", 0.0), 0.0)
		entry["since"] = SaveUtil.get_float(saved, "since", now())
	return entry
