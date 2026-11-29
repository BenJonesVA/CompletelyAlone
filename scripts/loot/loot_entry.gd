extends Resource
class_name LootEntry

## One row of a LootTable: an item, how likely it is relative to the other
## rows, and how many turn up when it's picked.
@export var item: ItemData
@export var weight := 1.0
@export var min_count := 1
@export var max_count := 1
