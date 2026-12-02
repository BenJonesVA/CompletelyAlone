extends Node2D

## Root of the one seamless world: the player's house and yard, the street
## and the neighbours' houses (each its own scene under World). Owns lighting
## and what happens when health reaches 0.
##
## Collapse vs death (permadeath spec v1 §1.2, Benjamin 2 Dec 2026): the
## first time in a life that health reaches 0 is a non-fatal collapse -- you
## wake at this life's home 8 hours later. Every later time in the same life
## is death. The count is LifeState.collapses, saved with the life.

## Lighting (Visual Style Guide v1, P0 #1). The CanvasModulate ambient lerps
## from DAY_COLOR to NIGHT_COLOR by TimeManager.get_darkness(). Night is
## moonlit blue: dark, but you can still see yourself, a dog and a room.
## The guide paint-over said (0.36, 0.46, 0.74); nudged up in-engine so the
## grey strays separate from the road at 23:00. Day is the guide's warm-grey
## noon; the grade shader (hud.gd) adds the day/night desaturation on top.
const DAY_COLOR := Color(0.90, 0.89, 0.86, 1) # warm-grey overcast noon
const NIGHT_COLOR := Color(0.42, 0.52, 0.80, 1)
## The clear colour shows past the map edge (the camera has no limits). It
## follows the same lerp as fog -- never pure black, and never lighter than
## the lit ground at night.
const DAY_FOG_COLOR := Color(0.263, 0.294, 0.322, 1) # #434B52
const NIGHT_FOG_COLOR := Color(0.031, 0.043, 0.078, 1) # #080B14
const KNOCKED_OUT_STAT_PENALTY := 20.0
const KNOCKED_OUT_HOURS := 8.0

## Collapses a life survives; the next health-to-zero after these is death.
const SURVIVABLE_COLLAPSES := 1

signal life_ended(cause: Dictionary)

## Fallback wake-up point if the life's home Place can't be found.
@export var respawn_position := Vector2(160, 112)

@onready var hud: CanvasLayer = $HUD
@onready var player: Player = $World/Player
@onready var canvas_modulate: CanvasModulate = $CanvasModulate
@onready var life_state: Node = $LifeState

## Why health reached 0, taken at that moment (before any cleanup).
var _pending_cause: Dictionary = {}

func _ready() -> void:
	hud.bind_player(player)
	TimeManager.time_changed.connect(_on_time_changed)
	player.survival_stats.knocked_out.connect(_on_player_knocked_out)
	_update_lighting()
	SaveManager.load_game()

func _on_time_changed(_time_of_day: float, _day: int) -> void:
	_update_lighting()

func _update_lighting() -> void:
	var darkness := TimeManager.get_darkness()
	canvas_modulate.color = DAY_COLOR.lerp(NIGHT_COLOR, darkness)
	RenderingServer.set_default_clear_color(DAY_FOG_COLOR.lerp(NIGHT_FOG_COLOR, darkness))

## Deferred: a collapse can happen in the middle of a TimeManager.sleep()
## (an infection killing you in your sleep), and recovering itself sleeps.
func _on_player_knocked_out() -> void:
	_pending_cause = DeathCause.compute(player)
	_on_health_zero.call_deferred()

func _on_health_zero() -> void:
	if life_state.collapses < SURVIVABLE_COLLAPSES:
		life_state.collapses += 1
		_recover_from_collapse()
	else:
		_end_life(_pending_cause)

## Where this life wakes up: its home Place's spawn point.
func home_spawn_point() -> Vector2:
	var home: Node = life_state.get_home_place()
	return home.spawn_point() if home != null else respawn_position

## Death. The handoff to a new survivor (spec task 6) hangs off life_ended;
## until it exists the life recovers as from a collapse so the player is
## never left at 0 health.
func _end_life(cause: Dictionary) -> void:
	life_ended.emit(cause)
	if player.survival_stats.health <= 0.0:
		push_warning("World: death handoff not built yet; recovering instead.")
		_recover_from_collapse()

func _recover_from_collapse() -> void:
	var stats: SurvivalStats = player.survival_stats
	Notifier.send("Everything goes dark...")
	player.global_position = home_spawn_point()
	player.injury_state.clear_all()
	player.illness_state.clear_all()
	player.hope_state.collapsed()
	stats.restore_health(stats.MAX_VALUE)
	TimeManager.sleep(KNOCKED_OUT_HOURS)
	stats.drain_hunger(KNOCKED_OUT_STAT_PENALTY)
	stats.drain_thirst(KNOCKED_OUT_STAT_PENALTY)
	Notifier.send("You come to at home hours later, weak and parched.")
