shader_type canvas_item;

// A 1 px outline around the player's silhouette, drawn over the walls that
// hide them (Visual Style Guide v1). The sprite's texture is padded by 1 px
// (occlusion_outline.gd) so the outline can sit outside the art. Pixels
// that were already part of the figure only get a faint fill, so a figure
// behind a dense wall doesn't vanish.
uniform vec4 outline_color : source_color = vec4(0.843, 0.824, 0.776, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float fill : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	float own = texture(TEXTURE, UV).a;
	float around = max(max(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
			max(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a));
	float edge = (1.0 - step(0.5, own)) * step(0.5, around);
	float body = step(0.5, own) * fill;
	COLOR = vec4(outline_color.rgb, max(edge, body) * strength);
}
