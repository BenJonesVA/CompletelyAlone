extends Node2D

const DAY_COLOR := Color(1, 1, 1, 1)
const NIGHT_COLOR := Color(0.15, 0.15, 0.35, 1)

@onready var hud: CanvasLayer = $HUD
@onready var player: CharacterBody2D = $Player
@onready var canvas_modulate: CanvasModulate = $CanvasModulate

func _ready() -> void:
	hud.bind_player(player)
	TimeManager.time_changed.connect(_on_time_changed)
	_update_lighting()

func _on_time_changed(_time_of_day: float, _day: int) -> void:
	_update_lighting()

func _update_lighting() -> void:
	canvas_modulate.color = DAY_COLOR.lerp(NIGHT_COLOR, TimeManager.get_darkness())
