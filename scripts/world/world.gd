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
## The far mist (EdgeFog's far colours): warm day mist #4A4642, night #080B14.
const DAY_FOG_COLOR := Color("4A4642")
const NIGHT_FOG_COLOR := Color("080B14")
## Zone B grade (style guide "Zone B: somewhere else"): by position, no zone
## flag. The ambient and the clear colour cross-fade over the connector as
## the player's x goes from CROSSING_X.x to CROSSING_X.y, so a spawn in Zone B
## is graded too (the black end screen hides the jump).
const ZONE_B_DAY_MUL := Color(0.90, 0.97, 1.06)    # cooler; drops the warm bias
const ZONE_B_NIGHT_MUL := Color(0.92, 1.04, 1.00)  # greener-teal night
const ZONE_B_DAY_FOG := Color("3F4C59")
const ZONE_B_NIGHT_FOG := Color("070D18")
const CROSSING_X := Vector2(1040.0, 1360.0)        # the connector, logical px
## Re-grade only when the mix moves by more than this.
const ZONE_MIX_STEP := 0.004
var _zone_mix := -1.0
const KNOCKED_OUT_STAT_PENALTY := 20.0
const KNOCKED_OUT_HOURS := 8.0

## Collapses a life survives; the next health-to-zero after these is death.
const SURVIVABLE_COLLAPSES := 1

signal life_ended(cause: Dictionary)

## Tests run collapses and deaths without the end screen.
@export var skip_presentation := false
const END_SCREEN := preload("res://scenes/ui/end_screen.tscn")
const PAUSE_MENU := preload("res://scripts/ui/pause_menu.gd")
const REMAINS_SCRIPT := preload("res://scripts/life/remains.gd")
var end_screen: CanvasLayer
var pause_menu: CanvasLayer

## Fallback wake-up point if the life's home Place can't be found.
@export var respawn_position := Vector2(160, 112)

@onready var hud: CanvasLayer = $HUD
@onready var player: Player = $World/Player
@onready var canvas_modulate: CanvasModulate = $CanvasModulate
@onready var life_state: Node = $LifeState
@onready var edge_fog: ColorRect = get_node_or_null("EdgeFog")

## Why health reached 0, taken at that moment (before any cleanup).
var _pending_cause: Dictionary = {}
## Whether health reached 0 in the middle of TimeManager.sleep (in bed).
var _pending_asleep := false

## Handoff (permadeath spec v1 §6.4): every later life starts with this.
const STARTER_KIT := [
	"res://resources/items/canned_food.tres",
	"res://resources/items/bottled_water.tres",
	"res://resources/items/bandage.tres",
]
## The waiting dog lies this close to the body (End-screen review P0: 44 px,
## on the side facing the camera first, so it reads as part of the scene).
const COMPANION_WAIT_DISTANCE := 44.0
## Logical +x+y projects straight down the screen: toward the camera.
const CAMERA_SIDE := Vector2(1, 1)
## The dog has to fit there, not just its centre point.
const WAIT_SPOT_RADIUS := 8.0
## Within this of a bed counts as dying in it.
const ON_BED_DISTANCE := 40.0
const RADIO_VOICE_ID := "radio_voice"

func _ready() -> void:
	end_screen = END_SCREEN.instantiate()
	add_child(end_screen)
	# First child: it hears an unhandled Esc after every open panel.
	pause_menu = PAUSE_MENU.new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	move_child(pause_menu, 0)
	hud.bind_player(player)
	TimeManager.time_changed.connect(_on_time_changed)
	player.survival_stats.knocked_out.connect(_on_player_knocked_out)
	_update_lighting()
	Audio.set_ambient(true)
	SaveManager.load_game()
	resolve_zero_health_after_load()

func _exit_tree() -> void:
	Audio.set_ambient(false)

## Never leave a playable survivor at 0 health (spec §7.1): a save from the
## middle of a death finishes it -- collapse if this life hasn't collapsed
## yet, otherwise death and the handoff, exactly once.
func resolve_zero_health_after_load() -> void:
	if player.survival_stats.health <= 0.0:
		_on_player_knocked_out()

func _on_time_changed(_time_of_day: float, _day: int) -> void:
	_update_lighting()

func _physics_process(_delta: float) -> void:
	var m := zone_mix_at(player.global_position.x)
	if absf(m - _zone_mix) > ZONE_MIX_STEP or (m != _zone_mix and (m == 0.0 or m == 1.0)):
		_update_lighting()

## 0 in Zone A, 1 in Zone B, smooth across the connector.
static func zone_mix_at(x: float) -> float:
	return smoothstep(CROSSING_X.x, CROSSING_X.y, x)

## The ambient for a darkness and zone mix.
static func ambient_at(darkness: float, zone_mix: float) -> Color:
	var base := DAY_COLOR.lerp(NIGHT_COLOR, darkness)
	var zone := ZONE_B_DAY_MUL.lerp(ZONE_B_NIGHT_MUL, darkness)
	var mul := Color(1, 1, 1).lerp(zone, zone_mix)
	return Color(base.r * mul.r, base.g * mul.g, base.b * mul.b, 1.0)

static func fog_at(darkness: float, zone_mix: float) -> Color:
	var fog_a := DAY_FOG_COLOR.lerp(NIGHT_FOG_COLOR, darkness)
	var fog_b := ZONE_B_DAY_FOG.lerp(ZONE_B_NIGHT_FOG, darkness)
	return fog_a.lerp(fog_b, zone_mix)

func _update_lighting() -> void:
	var darkness := TimeManager.get_darkness()
	_zone_mix = zone_mix_at(player.global_position.x) if player != null else 0.0
	canvas_modulate.color = ambient_at(darkness, _zone_mix)
	RenderingServer.set_default_clear_color(fog_at(darkness, _zone_mix))
	if edge_fog != null:
		edge_fog.set_colors(darkness, canvas_modulate.color, _zone_mix)

## Deferred: a collapse can happen in the middle of a TimeManager.sleep()
## (an infection killing you in your sleep), and recovering itself sleeps.
func _on_player_knocked_out() -> void:
	if end_screen.is_playing():
		return
	_pending_cause = DeathCause.compute(player)
	_pending_asleep = TimeManager.is_asleep
	_on_health_zero.call_deferred()

func _on_health_zero() -> void:
	if life_state.collapses < SURVIVABLE_COLLAPSES:
		life_state.collapses += 1
		Audio.play("collapse")
		if skip_presentation:
			_recover_from_collapse()
		else:
			end_screen.play_collapse(_recover_from_collapse)
	else:
		_end_life(_pending_cause)

## Where this life wakes up: its home Place's spawn point.
func home_spawn_point() -> Vector2:
	var home: Node = life_state.get_home_place()
	return home.spawn_point() if home != null else respawn_position

## Death: the body stays, the life ends and someone else wakes up elsewhere.
func _end_life(cause: Dictionary) -> void:
	life_ended.emit(cause)
	Audio.play("death")
	if skip_presentation:
		handoff(cause, _pending_asleep)
		return
	end_screen.play_death(life_state.survivor_name,
		REMAINS_SCRIPT.format_survived(life_state.get_survived_hours()),
		str(cause.get("text", "")), handoff.bind(cause, _pending_asleep))

## The whole handoff, without presentation (spec §6.1 steps 1-6). Returns
## true once the new life is committed to disk. If that write fails, autosave
## stays blocked so a half-finished death is never saved over.
func handoff(cause: Dictionary, asleep := false) -> bool:
	SaveManager.handoff_in_progress = true
	_stop_everything()
	var remains := record_body(cause, asleep)
	var body_at: Vector2 = remains.global_position if remains != null else player.global_position
	var death_place: Node = _place_at(body_at)
	var death_zone: String = death_place.zone_id if death_place != null else life_state.zone_id
	_reset_dogs(body_at)
	var home := pick_new_home(death_zone, death_place)
	var used: Array = [life_state.survivor_name]
	for body in SaveManager.get_bodies():
		used.append(body.get("name", ""))
	var next := Survivors.next_survivor(used)
	var holder := get_node_or_null("World/Remains")
	var next_id: int = maxi(life_state.id, holder.max_id() if holder != null else 0) + 1
	_reset_life_systems()
	player.global_position = home.spawn_point() if home != null else respawn_position
	life_state.apply_life_meta({
		"id": next_id, "name": next["name"], "tint": Survivors.color_to_save(next["tint"]),
		"zone_id": home.zone_id if home != null else life_state.zone_id,
		"home_place_id": home.place_id if home != null else life_state.home_place_id,
		"started_at_hours": TimeManager.get_total_hours(), "collapses": 0,
	})
	if not SaveManager.save_game(true):
		# Keep the death: no autosave may write over it with a half state.
		SaveManager.autosave_blocked = true
		Notifier.send("(The world could not be saved.)")
		SaveManager.handoff_in_progress = false
		return false
	SaveManager.handoff_in_progress = false
	return true

## Cancels whatever the hands were doing and closes the world's windows.
func _stop_everything() -> void:
	if player.procedure_runner.is_active:
		player.procedure_runner.cancel()
	if player.action_runner.is_active:
		player.action_runner.cancel()
	for group in ["loot_window", "note_panel"]:
		var window := get_tree().get_first_node_in_group(group)
		if window != null and window.has_method("close"):
			window.close()
	var keepsakes := get_node_or_null("World/Keepsakes")
	if keepsakes != null:
		keepsakes.cancel()

## Writes this life's body into the world (spec §5.2) and returns it.
func record_body(cause: Dictionary, asleep := false) -> Node:
	var holder := get_node_or_null("World/Remains")
	if holder == null:
		return null
	var at := player.global_position
	var bed := _nearest_bed(at)
	var on_bed := bed != null and (asleep or bed.global_position.distance_to(at) <= ON_BED_DISTANCE)
	if on_bed:
		at = bed.global_position
	var place := _place_at(at)
	var heard_voice: bool = player.discoveries.has_found(RADIO_VOICE_ID)
	var slots: Array = player.inventory.get_save_data().get("slots", []).filter(func(s): return s is Dictionary)
	var record := {
		"id": life_state.id,
		"name": life_state.survivor_name,
		"tint": Survivors.color_to_save(life_state.tint),
		"zone_id": place.zone_id if place != null else life_state.zone_id,
		"place_id": place.place_id if place != null else "",
		"position": SaveUtil.vector2_to_save(at),
		"on_bed": on_bed,
		"started_at_hours": life_state.started_at_hours,
		"died_at_hours": TimeManager.get_total_hours(),
		"cause_id": cause.get("id", "body"),
		"cause_text": cause.get("text", DeathCause.make("body")["text"]),
		"heard_voice": heard_voice,
		"journal": player.journal.snapshot(heard_voice),
		"inventory": slots,
		"looted": false,
	}
	# Idempotent: a body for this life id is only ever added once.
	if holder.has_body(record["id"]):
		for r in holder.get_remains():
			if r.body_id == record["id"]:
				return r
	return holder.add_body(record)

func _nearest_bed(at: Vector2) -> Node2D:
	var best: Node2D = null
	for bed in get_tree().get_nodes_in_group("bed"):
		if best == null or bed.global_position.distance_to(at) < best.global_position.distance_to(at):
			best = bed
	if best != null and best.global_position.distance_to(at) > ON_BED_DISTANCE * 2.0:
		return null
	return best

func _place_at(at: Vector2) -> Node:
	for place in get_tree().get_nodes_in_group("place"):
		if place.contains(at):
			return place
	return null

## Dogs (spec §2.3): dead ones stay; living ones forget; the companion waits
## beside the body, on a free spot, facing it.
func _reset_dogs(body_at: Vector2) -> void:
	for dog in get_tree().get_nodes_in_group("dog"):
		if dog.companion:
			dog.reset_for_new_survivor(_free_point_near(body_at, COMPANION_WAIT_DISTANCE), body_at)
		else:
			dog.reset_for_new_survivor(null)

## A spot `distance` from `at` where a dog fits and that it can see the body
## from (no wall or fence between). Tries the camera side first, then turns
## away from it 45 degrees at a time, alternating sides; if every side is
## blocked, the body's own spot.
func _free_point_near(at: Vector2, distance: float) -> Vector2:
	var space := get_world_2d().direct_space_state
	var exclude: Array[RID] = []
	for node in get_tree().get_nodes_in_group("dog") + get_tree().get_nodes_in_group("player"):
		if node is CollisionObject2D:
			exclude.append(node.get_rid())
	var circle := CircleShape2D.new()
	circle.radius = WAIT_SPOT_RADIUS
	for step in [0, 1, -1, 2, -2, 3, -3, 4]:
		var candidate: Vector2 = at + CAMERA_SIDE.normalized().rotated(TAU * step / 8.0) * distance
		var fit := PhysicsShapeQueryParameters2D.new()
		fit.shape = circle
		fit.transform = Transform2D(0.0, candidate)
		fit.collide_with_areas = false
		fit.exclude = exclude
		if not space.intersect_shape(fit, 1).is_empty():
			continue
		var sight := PhysicsRayQueryParameters2D.create(at, candidate)
		sight.exclude = exclude
		if not space.intersect_ray(sight).is_empty():
			continue
		return candidate
	return at

## Where the next survivor wakes (spec §4.3): a survivor home in another
## zone; failing that, any survivor home other than where the body lies;
## failing that, any other indoor Place.
func pick_new_home(death_zone: String, death_place: Node) -> Node:
	var places := get_tree().get_nodes_in_group("place")
	places.sort_custom(func(a, b): return a.place_id < b.place_id)
	for place in places:
		if place.survivor_home and place.zone_id != death_zone:
			return place
	push_warning("World: no survivor home outside %s; waking nearer than the spec wants." % death_zone)
	for place in places:
		if place.survivor_home and place != death_place:
			return place
	for place in places:
		if place.indoors and place != death_place:
			return place
	return null

## A new person: default body, hope, no skills, no memories, the starter kit.
func _reset_life_systems() -> void:
	var stats: SurvivalStats = player.survival_stats
	stats.hunger = stats.MAX_VALUE
	stats.thirst = stats.MAX_VALUE
	stats.fatigue = stats.MAX_VALUE
	stats.health = stats.MAX_VALUE
	for stat in ["hunger", "thirst", "fatigue", "health"]:
		stats._emit_stat(stat, stats.MAX_VALUE, true)
	player.injury_state.clear_all()
	player.illness_state.clear_all()
	player.hope_state.clear_all()
	player.skills.levels.clear()
	player.discoveries.found.clear()
	player.discoveries.notes.clear()
	player.journal.clear_all()
	Notifier.reset()
	var kit: Array = []
	for path in STARTER_KIT:
		kit.append({"path": path, "count": 1})
	player.inventory.apply_save_data({"slots": kit})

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
