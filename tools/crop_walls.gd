extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## One-off: shortens the four 40x60 wall cubes to 40x44 by dropping 16 rows
## out of the shaft (rows 20..35); the top diamond (0..19) and bottom diamond
## and lower shaft (36..59) are kept. Style guide v1 P0 (walls).
## Run once: godot --headless --path . --script res://tools/crop_walls.gd
const FILES := ["wall_iso", "wall_blue_iso", "wall_brick_iso", "wall_cream_iso"]
const CUT_FROM := 20
const CUT_ROWS := 16

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "crop_walls"):
		return
	for name in FILES:
		var path := "res://assets/sprites/iso/%s.png" % name
		var src := Image.load_from_file(ProjectSettings.globalize_path(path))
		if src.get_height() != 60:
			print("skip ", name, " (", src.get_size(), ")")
			continue
		var out := Image.create(src.get_width(), 60 - CUT_ROWS, false, src.get_format())
		out.blit_rect(src, Rect2i(0, 0, src.get_width(), CUT_FROM), Vector2i(0, 0))
		out.blit_rect(src, Rect2i(0, CUT_FROM + CUT_ROWS, src.get_width(), 60 - CUT_FROM - CUT_ROWS), Vector2i(0, CUT_FROM))
		out.save_png(ProjectSettings.globalize_path(path))
		print("cropped ", name, " to ", out.get_size())
	quit()
