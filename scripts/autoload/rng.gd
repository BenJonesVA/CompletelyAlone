extends Node

## The one source of randomness for game rules, so a run can be seeded and a
## test can pin a specific roll. Use Rng.randf() etc. rather than the global
## randf(), and Rng.roll("tag") for a 0..1 chance roll that tests may want to
## fix: Rng.force("tag", 0.0) makes every roll with that tag return 0.0 until
## Rng.clear_forced(). Cosmetic randomness can use it too; it costs nothing.
##
## Tags in use: food_poisoning, illness, hope, bed, stove, treatment, forage,
## hazard, door_injury, dog_scare, dog_sprain.

var _rng := RandomNumberGenerator.new()
var _forced: Dictionary = {}

func _ready() -> void:
	_rng.randomize()

func seed_with(value: int) -> void:
	_rng.seed = value

## A 0..1 chance roll: forced value if a test set one for this tag.
func roll(tag: String) -> float:
	if _forced.has(tag):
		return _forced[tag]
	return _rng.randf()

func force(tag: String, value: float) -> void:
	_forced[tag] = value

## Clears one tag, or every forced roll when called with no tag.
func clear_forced(tag := "") -> void:
	if tag == "":
		_forced.clear()
	else:
		_forced.erase(tag)

func randf() -> float:
	return _rng.randf()

func randf_range(from: float, to: float) -> float:
	return _rng.randf_range(from, to)

func randi_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)

## A random element, or null for an empty array.
func pick(items: Array) -> Variant:
	if items.is_empty():
		return null
	return items[_rng.randi_range(0, items.size() - 1)]

## Fisher-Yates in place, from this RNG rather than the global one.
func shuffle(items: Array) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: Variant = items[i]
		items[i] = items[j]
		items[j] = tmp
