extends Resource
class_name Recipe

## Something the stove can make from what's in your bag. Cooking is learned
## by doing: early on you burn things.

@export var display_name := ""
## One of each is used up.
@export var inputs: Array[ItemData] = []
@export var output: ItemData
@export var burnt_output: ItemData
@export var minutes := 20.0
@export var success_message := ""
@export var burnt_message := ""
