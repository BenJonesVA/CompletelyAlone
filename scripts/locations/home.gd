extends Node2D

const DAY_COLOR := Color(1, 1, 1, 1)
const NIGHT_COLOR := Color(0.15, 0.15, 0.35, 1)
const KNOCKED_OUT_STAT_PENALTY := 20.0

@export var respawn_position := Vector2(160, 112)

@onready var hud: CanvasLayer = $HUD
@onready var player: CharacterBody2D = $Player
@onready var canvas_modulate: CanvasModulate = $CanvasModulate

func _ready() -> void:
	hud.bind_player(player)
	TimeManager.time_changed.connect(_on_time_changed)
	player.get_node("SurvivalStats").knocked_out.connect(_on_player_knocked_out)
	_update_lighting()

func _on_time_changed(_time_of_day: float, _day: int) -> void:
	_update_lighting()

func _update_lighting() -> void:
	canvas_modulate.color = DAY_COLOR.lerp(NIGHT_COLOR, TimeManager.get_darkness())

func _on_player_knocked_out() -> void:
	player.global_position = respawn_position
	var stats: Node = player.get_node("SurvivalStats")
	stats.restore_health(stats.MAX_VALUE)
	stats.stop_bleeding()
	stats.hunger = max(stats.hunger - KNOCKED_OUT_STAT_PENALTY, 0.0)
	stats.thirst = max(stats.thirst - KNOCKED_OUT_STAT_PENALTY, 0.0)
	stats.stat_changed.emit("hunger", stats.hunger)
	stats.stat_changed.emit("thirst", stats.thirst)
	TimeManager.sleep_to_morning()
