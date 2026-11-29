extends Area2D
class_name Hazard

## Something on the ground you can see and walk around: broken glass, rotten
## floorboards. Stepping onto it is a chance of getting hurt -- glass cuts
## (bleeding), boards give way (a sprained ankle from the fall). Going around
## it is always safe. In the dark it's just harder to see.

enum Kind { GLASS, FLOORBOARDS }

const DEFAULT_CHANCE := {Kind.GLASS: 0.35, Kind.FLOORBOARDS: 0.3}
const DAMAGE := {Kind.GLASS: 4.0, Kind.FLOORBOARDS: 5.0}
## A second roll needs you to step off and back on, and this long between.
const COOLDOWN := 1.0

@export var kind: Kind = Kind.GLASS
## Chance per step onto it; below 0 uses the kind's default.
@export_range(-1.0, 1.0) var chance := -1.0

var _cooldown := 0.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)

func get_chance() -> float:
	return chance if chance >= 0.0 else DEFAULT_CHANCE[kind]

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		step_on(body)

## Rolls once for the player stepping onto it. Returns true if they got hurt.
func step_on(player: Node, roll: float = -1.0) -> bool:
	if _cooldown > 0.0:
		return false
	_cooldown = COOLDOWN
	if (roll if roll >= 0.0 else randf()) >= get_chance():
		return false
	var injuries: InjuryState = player.get_node("InjuryState")
	var stats: SurvivalStats = player.get_node("SurvivalStats")
	# Injury first: if the damage collapses the player, the collapse clears it.
	match kind:
		Kind.GLASS:
			injuries.start_bleeding()
			Notifier.send("Glass crunches underfoot and slices into you. You're bleeding.")
		Kind.FLOORBOARDS:
			injuries.start_sprain()
			Notifier.send("The rotten boards give way and your leg plunges through. Your ankle twists.")
	stats.damage_health(DAMAGE[kind])
	return true
