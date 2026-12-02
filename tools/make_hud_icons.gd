extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## Writes the 9x9 HUD stat glyphs (Visual Style Guide v1: 1 px dark outline,
## one flat colour from the bar), plus a danger-red variant for critical:
##   godot --headless --path . --script res://tools/make_hud_icons.gd
## Art below: '#' fill, 'o' outline, '.' clear.

const OUTLINE := Color("0B0E12")
const DANGER := Color("D94A3D")

const ICONS := {
	"food": ["#C9984C", [
		"..ooooo..",
		".o#####o.",
		".ooooooo.",
		".o#####o.",
		".o#####o.",
		".o#####o.",
		".ooooooo.",
		".o#####o.",
		"..ooooo..",
	]],
	"water": ["#6D9CC3", [
		"....o....",
		"...o#o...",
		"...o#o...",
		"..o###o..",
		".o#####o.",
		".o#####o.",
		".o#####o.",
		"..o###o..",
		"...ooo...",
	]],
	"energy": ["#8E86B8", [
		".....ooo.",
		"....o##o.",
		"...o##o..",
		"..o##o...",
		".o######o",
		"..oo##o..",
		"...o#o...",
		"..o#o....",
		"..oo.....",
	]],
	"health": ["#BC5B55", [
		".........",
		".oo...oo.",
		"o##o.o##o",
		"o###o###o",
		"o#######o",
		".o#####o.",
		"..o###o..",
		"...o#o...",
		"....o....",
	]],
}

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "make_hud_icons"):
		return
	for icon in ICONS:
		var fill := Color(ICONS[icon][0])
		_write("res://assets/sprites/ui/hud_%s.png" % icon, ICONS[icon][1], fill)
		_write("res://assets/sprites/ui/hud_%s_critical.png" % icon, ICONS[icon][1], DANGER)
	print("HUD icons written")
	quit()

func _write(path: String, rows: Array, fill: Color) -> void:
	var image := Image.create_empty(9, 9, false, Image.FORMAT_RGBA8)
	for y in 9:
		for x in 9:
			match rows[y][x]:
				"#":
					image.set_pixel(x, y, fill)
				"o":
					image.set_pixel(x, y, OUTLINE)
				_:
					image.set_pixel(x, y, Color(0, 0, 0, 0))
	image.save_png(ProjectSettings.globalize_path(path))
