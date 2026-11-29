extends Node2D

## Root of the one seamless world: the player's house and yard, the street
## and the neighbours' houses (each its own scene under World). Owns lighting
## and what happens when the player collapses.

const DAY_COLOR := Color(1, 1, 1, 1)
const NIGHT_COLOR := Color(0.15, 0.15, 0.35, 1)
const KNOCKED_OUT_STAT_PENALTY := 20.0
const KNOCKED_OUT_HOURS := 8.0

@export var respawn_position := Vector2(160, 112)

@onready var hud: CanvasLayer = $HUD
@onready var player: CharacterBody2D = $World/Player
@onready var canvas_modulate: CanvasModulate = $CanvasModulate

func _ready() -> void:
	hud.bind_player(player)
	TimeManager.time_changed.connect(_on_time_changed)
	(player.get_node("SurvivalStats") as SurvivalStats).knocked_out.connect(_on_player_knocked_out)
	_update_lighting()
	SaveManager.load_game()

func _on_time_changed(_time_of_day: float, _day: int) -> void:
	_update_lighting()

func _update_lighting() -> void:
	canvas_modulate.color = DAY_COLOR.lerp(NIGHT_COLOR, TimeManager.get_darkness())

## Deferred: a collapse can happen in the middle of a TimeManager.sleep()
## (an infection killing you in your sleep), and recovering itself sleeps.
func _on_player_knocked_out() -> void:
	_recover_from_collapse.call_deferred()

func _recover_from_collapse() -> void:
	var stats: SurvivalStats = player.get_node("SurvivalStats")
	Notifier.send("Everything goes dark...")
	player.global_position = respawn_position
	player.get_node("InjuryState").clear_all()
	player.get_node("IllnessState").clear_all()
	player.get_node("HopeState").collapsed()
	stats.restore_health(stats.MAX_VALUE)
	TimeManager.sleep(KNOCKED_OUT_HOURS)
	stats.drain_hunger(KNOCKED_OUT_STAT_PENALTY)
	stats.drain_thirst(KNOCKED_OUT_STAT_PENALTY)
	Notifier.send("You come to at home hours later, weak and parched.")
