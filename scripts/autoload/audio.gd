extends Node

## Minimal sound (release MUST 4): short dry one-shots on the SFX bus, the
## radio on Radio and the day/night loops on Ambient. Radio and Ambient are
## children of Music, so the Settings Music slider drives both and there is
## no fourth slider. Every file is CC0, see docs/audio-credits.md.
##
## Nothing here decides anything: game code calls play() at moments that
## already exist (a step, a pickup, a meal, a dog's state, the radio's
## result, a collapse, a death). plays counts each call so the tests can
## check the wiring without an audio device.

const DIR := "res://assets/audio/"
const SOUNDS := {
	"footstep": ["sfx/footstep_01.ogg", "sfx/footstep_02.ogg", "sfx/footstep_03.ogg", "sfx/footstep_04.ogg", "sfx/footstep_05.ogg"],
	"pickup": ["sfx/pickup.ogg"],
	"eat": ["sfx/eat.ogg"],
	"drink": ["sfx/drink.ogg"],
	"dog_bark": ["sfx/dog_bark.ogg"],
	"dog_growl": ["sfx/dog_growl.ogg"],
	"dog_whine": ["sfx/dog_whine.ogg"],
	"collapse": ["stings/collapse.ogg"],
	"death": ["stings/death.ogg"],
	"radio_static": ["radio/radio_static.ogg"],
	"radio_music": ["radio/radio_music.ogg"],
	"radio_voice": ["radio/radio_voice.ogg"],
}
## Quiet by default: the world is meant to feel empty.
const VOLUME_DB := {
	"footstep": -20.0, "pickup": -14.0, "eat": -12.0, "drink": -12.0,
	"dog_bark": -10.0, "dog_growl": -10.0, "dog_whine": -12.0,
	"collapse": -6.0, "death": -8.0,
	"radio_static": -16.0, "radio_music": -12.0, "radio_voice": -12.0,
}
const BUS := {
	"death": "Music",
	"radio_static": "Radio", "radio_music": "Radio", "radio_voice": "Radio",
}
const SFX_BUS := "SFX"
const RADIO_BUS := "Radio"
const AMBIENT_BUS := "Ambient"
const AMBIENT_DAY := "ambient/ambient_day.ogg"
const AMBIENT_NIGHT := "ambient/ambient_night.ogg"
const AMBIENT_DAY_DB := -16.0
const AMBIENT_NIGHT_DB := -14.0
const SILENT_DB := -60.0
## How long the looping station plays before it fades back into nothing.
const RADIO_MUSIC_SECONDS := 14.0
const RADIO_FADE_SECONDS := 2.0
## Sounds from the world (a dog) fade with distance and stop at this range.
const HEAR_RANGE := 700.0
const POOL_SIZE := 8
## "Take all" moves several things in one frame: one sound, not a pile-up.
const MIN_GAP_MSEC := {"pickup": 120, "eat": 200, "drink": 200}

## name -> how many times it was played (tests read this).
var plays := {}
## name -> the AudioStreamPlayer it last went out on.
var last_player := {}
## Times the ambient's louder layer flipped between day and night.
var ambient_switches := 0
var ambient_layer := ""

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _rng := RandomNumberGenerator.new()
var _ambient_on := false
var _ambient_day: AudioStreamPlayer
var _ambient_night: AudioStreamPlayer
var _radio: Array[AudioStreamPlayer] = []
var _radio_tween: Tween
var _last_msec := {}
## What the radio is doing: "", "tuning", "static", "music" or "voice".
var radio_kind := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = SFX_BUS
		add_child(p)
		_pool.append(p)
	_ambient_day = _loop_player(AMBIENT_DAY)
	_ambient_night = _loop_player(AMBIENT_NIGHT)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = RADIO_BUS
		add_child(p)
		_radio.append(p)

## Quitting with a sound still going leaks its playback; stop them first.
func _exit_tree() -> void:
	stop_all()

func stop_all() -> void:
	for p in _pool + _radio + [_ambient_day, _ambient_night]:
		if p != null:
			p.stop()
			p.stream = null

func stream(rel: String) -> AudioStream:
	if not _streams.has(rel):
		_streams[rel] = load(DIR + rel)
	return _streams[rel]

## One-shot. volume_offset_db is added to the sound's own level.
func play(sound: String, volume_offset_db := 0.0) -> AudioStreamPlayer:
	if not SOUNDS.has(sound):
		push_warning("Audio: no sound called %s" % sound)
		return null
	var now := Time.get_ticks_msec()
	if MIN_GAP_MSEC.has(sound) and _last_msec.has(sound) and now - int(_last_msec[sound]) < int(MIN_GAP_MSEC[sound]):
		return null
	_last_msec[sound] = now
	var files: Array = SOUNDS[sound]
	var p := _free_player()
	p.stop()
	p.stream = stream(files[_rng.randi() % files.size()])
	p.bus = BUS.get(sound, SFX_BUS)
	p.volume_db = VOLUME_DB.get(sound, 0.0) + volume_offset_db
	p.play()
	plays[sound] = int(plays.get(sound, 0)) + 1
	last_player[sound] = p
	return p

## A sound from somewhere in the world, quieter the further it is from
## where you stand (logical coordinates). Out of earshot: nothing.
func play_at(sound: String, at: Vector2) -> AudioStreamPlayer:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var distance := at.distance_to(player.global_position) if player != null else 0.0
	if distance > HEAR_RANGE:
		return null
	return play(sound, -18.0 * distance / HEAR_RANGE)

## The radio (MUST 4). "tuning" hisses for as long as the dial is being
## turned; then the result: more static, the thin looping station with the
## hiss under it, or the faint voice. Each fades back to nothing on its own.
func play_radio(kind: String) -> void:
	_kill_radio_tween()
	var hiss := _radio[0]
	var main := _radio[1]
	var static_stream := stream(SOUNDS["radio_static"][0])
	if static_stream is AudioStreamOggVorbis:
		(static_stream as AudioStreamOggVorbis).loop = true
	if hiss.stream != static_stream or not hiss.playing:
		hiss.stream = static_stream
		hiss.play()
	hiss.volume_db = VOLUME_DB["radio_static"]
	main.stop()
	radio_kind = kind
	match kind:
		"tuning", "static":
			_count("radio_static", hiss)
			if kind == "static":
				_fade_radio_after(5.0)
		"music":
			var music := stream(SOUNDS["radio_music"][0])
			if music is AudioStreamOggVorbis:
				(music as AudioStreamOggVorbis).loop = true
			main.stream = music
			main.volume_db = VOLUME_DB["radio_music"]
			hiss.volume_db = VOLUME_DB["radio_static"] - 8.0
			main.play()
			_count("radio_music", main)
			_fade_radio_after(RADIO_MUSIC_SECONDS)
		"voice":
			main.stream = stream(SOUNDS["radio_voice"][0])
			main.volume_db = VOLUME_DB["radio_voice"]
			hiss.volume_db = VOLUME_DB["radio_static"] - 4.0
			main.play()
			_count("radio_voice", main)
			_fade_radio_after(main.stream.get_length() + 1.0)
		_:
			push_warning("Audio: no radio sound %s" % kind)
			stop_radio()

func stop_radio() -> void:
	_kill_radio_tween()
	for p in _radio:
		p.stop()
	radio_kind = ""

func _fade_radio_after(seconds: float) -> void:
	_radio_tween = create_tween()
	_radio_tween.tween_interval(seconds)
	for p in _radio:
		_radio_tween.parallel().tween_property(p, "volume_db", SILENT_DB, RADIO_FADE_SECONDS).set_delay(seconds)
	_radio_tween.tween_callback(stop_radio)

func _kill_radio_tween() -> void:
	if _radio_tween != null and _radio_tween.is_valid():
		_radio_tween.kill()
	_radio_tween = null

func _count(sound: String, p: AudioStreamPlayer) -> void:
	plays[sound] = int(plays.get(sound, 0)) + 1
	last_player[sound] = p

## The day and night loops (MUST 4), on while a world is loaded. They
## cross-fade with the clock's own darkness (dusk 18-21, dawn 3-6), so the
## change is as slow as the light.
func set_ambient(on: bool) -> void:
	_ambient_on = on
	if not on:
		_ambient_day.stop()
		_ambient_night.stop()
		ambient_layer = ""
		return
	for pair in [[_ambient_day, AMBIENT_DAY], [_ambient_night, AMBIENT_NIGHT]]:
		var p: AudioStreamPlayer = pair[0]
		if p.stream == null:
			p.stream = stream(pair[1])
		if not p.playing:
			p.play()
	update_ambient()

func is_ambient_on() -> bool:
	return _ambient_on

func update_ambient() -> void:
	var night := clampf(TimeManager.get_darkness(), 0.0, 1.0)
	_ambient_day.volume_db = AMBIENT_DAY_DB + linear_to_db(maxf(1.0 - night, 0.001))
	_ambient_night.volume_db = AMBIENT_NIGHT_DB + linear_to_db(maxf(night, 0.001))
	var layer := "night" if night >= 0.5 else "day"
	if layer != ambient_layer:
		if ambient_layer != "":
			ambient_switches += 1
		ambient_layer = layer

func _process(_delta: float) -> void:
	if _ambient_on:
		update_ambient()

## Tests: forget the pile-up guard so back-to-back calls each sound.
func clear_gaps() -> void:
	_last_msec.clear()

func count(sound: String) -> int:
	return int(plays.get(sound, 0))

func _free_player() -> AudioStreamPlayer:
	for p in _pool:
		if not p.playing:
			return p
	return _pool[0]

func _loop_player(rel: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = AMBIENT_BUS
	var s := stream(rel)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	p.stream = s
	p.volume_db = SILENT_DB
	add_child(p)
	return p
