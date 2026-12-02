extends Resource
class_name LootTable

## What a category of container (kitchen cupboard, bathroom cabinet...)
## might hold. A container rolls its table exactly once, the first time it's
## searched, and keeps the result -- looking again doesn't change what's in
## a cupboard.

## Always present (a key under a doormat, your own fridge's food).
@export var guaranteed: Array[LootEntry] = []
## Weighted picks, rolls_min..rolls_max times. Picking the same row twice
## stacks it.
@export var entries: Array[LootEntry] = []
@export var rolls_min := 1
@export var rolls_max := 2
## Chance the weighted picks turn up nothing at all (someone got here first,
## or it was just a cupboard of plates).
@export_range(0.0, 1.0) var empty_chance := 0.2

## Returns [{"item": ItemData, "count": int}, ...], one entry per item.
func roll() -> Array:
	var counts := {}
	var order: Array[ItemData] = []
	for entry in guaranteed:
		_add(counts, order, entry.item, Rng.randi_range(entry.min_count, entry.max_count))
	if not entries.is_empty() and Rng.randf() >= empty_chance:
		for i in Rng.randi_range(rolls_min, rolls_max):
			var entry := _pick()
			_add(counts, order, entry.item, Rng.randi_range(entry.min_count, entry.max_count))
	var result: Array = []
	for item in order:
		result.append({"item": item, "count": counts[item]})
	return result

func _add(counts: Dictionary, order: Array[ItemData], item: ItemData, count: int) -> void:
	if item == null or count <= 0:
		return
	if not counts.has(item):
		counts[item] = 0
		order.append(item)
	counts[item] += count

func _pick() -> LootEntry:
	var total := 0.0
	for entry in entries:
		total += entry.weight
	var roll_value := Rng.randf() * total
	for entry in entries:
		roll_value -= entry.weight
		if roll_value <= 0.0:
			return entry
	return entries.back()
