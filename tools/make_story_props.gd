extends SceneTree

const DevSaveGuard := preload("res://scripts/dev_save_guard.gd")

## Writes the two Zone B doorstep story props (PM: a wilted bouquet and a
## "Back soon" sign). PLACEHOLDER ART for the art director to replace; drawn
## in the house style (1 px dark outline, flat muted fills):
##   godot --headless --path . --script res://tools/make_story_props.gd
## Each row is one pixel row; '.' is clear, other letters index PALETTE.

const PALETTE := {
	"o": Color("1E1A17"), # outline
	"C": Color("C9CCC8"), # cellophane
	"c": Color("9EA3A2"), # cellophane shade
	"s": Color("5E5A2E"), # stems, gone olive
	"R": Color("8C5A5E"), # rose, dulled
	"r": Color("6A4045"), # rose shade
	"B": Color("7A5638"), # dead head, brown
	"b": Color("5A3E2A"),
	"A": Color("B08F5F"), # cardboard
	"a": Color("8A6E47"), # cardboard shade
	"k": Color("2B2620"), # marker
	"t": Color("D8D2BC"), # tape
}

const PROPS := {
	"wilted_bouquet_iso": [
		"..................",
		"..........oo......",
		"...oo....oRRo.....",
		"..oBBo..oRrRo.....",
		"..oBbo.ooRRo......",
		"...ooossssoo......",
		"....oCCCsss.oo....",
		"...oCCCCCo.oBbo...",
		"..oCcCCCo...oo....",
		"...oooooo.........",
	],
	"back_soon_sign_iso": [
		"...tt...tt..",
		".oooooooooo.",
		".oAAAAAAAAo.",
		".oAkkAkAkAo.",
		".oAkAAkkAAo.",
		".oAAAAAAAAo.",
		".oAkkAkkAko.",
		".oAkAAkAkAo.",
		".oaAAAAAAAo.",
		".oaaAAAAAAo.",
		".oooooooooo.",
		"............",
	],
}

func _initialize() -> void:
	if not DevSaveGuard.apply(self, "make_story_props"):
		return
	for prop in PROPS:
		var rows: Array = PROPS[prop]
		var image := Image.create_empty(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
		for y in rows.size():
			for x in rows[y].length():
				var key: String = rows[y][x]
				image.set_pixel(x, y, PALETTE.get(key, Color(0, 0, 0, 0)))
		image.save_png(ProjectSettings.globalize_path("res://assets/sprites/iso/%s.png" % prop))
	print("story props written")
	quit()
