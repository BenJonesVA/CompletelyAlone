extends Node2D

## Root of the one seamless world: the player's house and yard, the street
## and the neighbours' houses (each its own scene under World). Owns lighting
## and what happens when the player collapses.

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

@export var respawn_position := Vector2(160, 112)

@onready var hud: CanvasLayer = $HUD
@onready var player: Player = $World/Player
@onready var canvas_modulate: CanvasModulate = $CanvasModulate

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
	_recover_from_collapse.call_deferred()

func _recover_from_collapse() -> void:
	var stats: SurvivalStats = player.survival_stats
	Notifier.send("Everything goes dark...")
	player.global_position = respawn_position
	player.injury_state.clear_all()
	player.illness_state.clear_all()
	player.hope_state.collapsed()
	stats.restore_health(stats.MAX_VALUE)
	TimeManager.sleep(KNOCKED_OUT_HOURS)
	stats.drain_hunger(KNOCKED_OUT_STAT_PENALTY)
	stats.drain_thirst(KNOCKED_OUT_STAT_PENALTY)
	Notifier.send("You come to at home hours later, weak and parched.")
