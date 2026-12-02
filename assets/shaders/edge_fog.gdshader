shader_type canvas_item;
render_mode unshaded;

// Map-edge mist (Visual Style Guide v1, P1 "Map edge"). Each pixel is
// unprojected to logical space and looks up a signed-distance mask of the
// playable area built by edge_fog.gd: R = distance inside (logical px),
// G = distance outside. The mist fades in over the last fade_inset px of
// ground and is solid fade_width px further out; past the edge it shades
// from the near colour to the far colour over far_width px.
// Colours arrive already divided by the CanvasModulate colour, so after
// the world's ambient multiplies them they land on the guide's hexes.
uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 mask_origin;
uniform vec2 mask_size;
uniform vec4 near_color : source_color;
uniform vec4 far_color : source_color;
uniform float fade_inset = 16.0;
uniform float fade_width = 48.0;
uniform float far_width = 160.0;

varying vec2 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 l = vec2(wp.x + 2.0 * wp.y, 2.0 * wp.y - wp.x); // IsoProjection.unproject
	vec2 uv = (l - mask_origin) / mask_size;
	vec2 d = vec2(0.0, 1.0e4);
	if (uv.x >= 0.0 && uv.y >= 0.0 && uv.x <= 1.0 && uv.y <= 1.0) {
		d = texture(mask, uv).rg;
	}
	float signed_out = d.g - d.r; // < 0 inside the playable area
	float alpha = smoothstep(-fade_inset, fade_width - fade_inset, signed_out);
	vec3 col = mix(near_color.rgb, far_color.rgb, smoothstep(0.0, far_width, d.g));
	COLOR = vec4(col, alpha);
}
