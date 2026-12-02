extends Node

## Release MUST 3: player settings. Master, Music and SFX volume (0..1,
## driving the audio buses of those names, see default_bus_layout.tres),
## window scale (whole multiples of the 352x472 canvas) and fullscreen.
## Kept in user://settings.cfg with ConfigFile, applied on boot. A missing,
## corrupt or hand-edited file never stops the game: anything unreadable,
## the wrong type or out of range falls back to (or is clamped into) the
## defaults. Nothing is written at boot, only when a setting changes.

signal changed

const BASE_SIZE := Vector2i(352, 472)
const MIN_SCALE := 1
const MAX_SCALE := 4
const DEFAULTS := {
	"master_volume": 1.0,
	"music_volume": 1.0,
	"sfx_volume": 1.0,
	"window_scale": 2,
	"fullscreen": false,
}
const BUSES := {"master_volume": "Master", "music_volume": "Music", "sfx_volume": "SFX"}
const AUDIO := "audio"
const VIDEO := "video"

const REAL_PATH := "user://settings.cfg"
## A var so the tests can point it at a throwaway file. With a save-dir
## override (see SaveManager) it lives beside that save instead.
var path := REAL_PATH
var master_volume: float = DEFAULTS["master_volume"]
var music_volume: float = DEFAULTS["music_volume"]
var sfx_volume: float = DEFAULTS["sfx_volume"]
var window_scale: int = DEFAULTS["window_scale"]
var fullscreen: bool = DEFAULTS["fullscreen"]
## Why the last load fell back to defaults ("" when it read cleanly).
var last_load_problem := ""

func _ready() -> void:
	if SaveManager.save_dir_override != "":
		path = SaveManager.save_dir_override.path_join("settings.cfg")
	load_settings()
	apply_audio()
	apply_window.call_deferred()

func reset_to_defaults() -> void:
	master_volume = DEFAULTS["master_volume"]
	music_volume = DEFAULTS["music_volume"]
	sfx_volume = DEFAULTS["sfx_volume"]
	window_scale = DEFAULTS["window_scale"]
	fullscreen = DEFAULTS["fullscreen"]

## Reads the file; returns true when it was there and parsed.
func load_settings() -> bool:
	reset_to_defaults()
	last_load_problem = ""
	if not FileAccess.file_exists(path):
		last_load_problem = "missing"
		return false
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK:
		last_load_problem = "unreadable (%s)" % error_string(err)
		push_warning("Settings: %s is %s; using the defaults." % [path, last_load_problem])
		return false
	master_volume = _read_volume(cfg, "master_volume")
	music_volume = _read_volume(cfg, "music_volume")
	sfx_volume = _read_volume(cfg, "sfx_volume")
	var s: Variant = cfg.get_value(VIDEO, "window_scale", DEFAULTS["window_scale"])
	window_scale = clampi(int(s), MIN_SCALE, MAX_SCALE) if (s is int or s is float) else DEFAULTS["window_scale"]
	var f: Variant = cfg.get_value(VIDEO, "fullscreen", DEFAULTS["fullscreen"])
	fullscreen = f if f is bool else DEFAULTS["fullscreen"]
	return true

func _read_volume(cfg: ConfigFile, key: String) -> float:
	var v: Variant = cfg.get_value(AUDIO, key, DEFAULTS[key])
	if not (v is float or v is int) or is_nan(float(v)):
		return DEFAULTS[key]
	return clampf(float(v), 0.0, 1.0)

func save_settings() -> bool:
	var cfg := ConfigFile.new()
	for key in BUSES:
		cfg.set_value(AUDIO, key, get(key))
	cfg.set_value(VIDEO, "window_scale", window_scale)
	cfg.set_value(VIDEO, "fullscreen", fullscreen)
	var err := cfg.save(path)
	if err != OK:
		push_warning("Settings: couldn't write %s (%s)." % [path, error_string(err)])
	return err == OK

## Volume 0..1 for "master_volume", "music_volume" or "sfx_volume".
func set_volume(key: String, value: float) -> void:
	if not BUSES.has(key):
		return
	set(key, clampf(value, 0.0, 1.0))
	apply_audio()
	save_settings()
	changed.emit()

func set_window_scale(value: int) -> void:
	window_scale = clampi(value, MIN_SCALE, max_scale())
	apply_window()
	save_settings()
	changed.emit()

func set_fullscreen(value: bool) -> void:
	fullscreen = value
	apply_window()
	save_settings()
	changed.emit()

func apply_audio() -> void:
	for key in BUSES:
		var bus := AudioServer.get_bus_index(BUSES[key])
		if bus < 0:
			continue
		var linear: float = get(key)
		AudioServer.set_bus_mute(bus, linear <= 0.0)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(linear, 0.0001)))

## The biggest whole scale that fits the current screen (at least 1).
func max_scale() -> int:
	if _headless():
		return MAX_SCALE
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
	var fit := mini(usable.x / BASE_SIZE.x, usable.y / BASE_SIZE.y)
	return clampi(fit, MIN_SCALE, MAX_SCALE)

func apply_window() -> void:
	if _headless():
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var size := BASE_SIZE * clampi(window_scale, MIN_SCALE, max_scale())
	DisplayServer.window_set_size(size)
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)

func _headless() -> bool:
	return DisplayServer.get_name() == "headless"
