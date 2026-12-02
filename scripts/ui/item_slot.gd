extends RefCounted
class_name ItemSlot

## Builds the square button used for an item stack in the inventory grid and
## the loot window: icon, count, a tooltip, and a tint when food has gone off.

const SIZE := Vector2(22, 22)

static func make(entry, stage: int = 0) -> Button:
	var button := Button.new()
	button.custom_minimum_size = SIZE
	button.focus_mode = Control.FOCUS_NONE
	if entry == null:
		button.disabled = true
		return button
	var item: ItemData = entry["item"]
	var tooltip := "%s x%d  (%.2f kg each)" % [item.display_name, entry["count"], item.weight]
	if Freshness.is_perishable(item):
		tooltip += "\n" + Freshness.label(stage).capitalize()
	button.tooltip_text = tooltip
	if item.icon != null:
		button.icon = item.icon
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.expand_icon = false
		if stage != Freshness.Stage.FRESH:
			var tint := Freshness.tint(stage)
			for name in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
				button.add_theme_color_override(name, tint)
	else:
		button.text = item.display_name.substr(0, 2)
	if entry["count"] > 1:
		var count := Label.new()
		count.text = str(entry["count"])
		# Stack counts may be 12 px, with a 1 px outline to stay readable.
		count.add_theme_font_size_override("font_size", 12)
		count.add_theme_constant_override("outline_size", 1)
		count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		count.grow_vertical = Control.GROW_DIRECTION_BEGIN
		count.offset_right = -1
		count.offset_bottom = 1
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(count)
	return button
