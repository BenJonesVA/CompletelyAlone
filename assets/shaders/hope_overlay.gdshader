shader_type canvas_item;

// The world's grade, drawn under the HUD's panels so only the world is touched.
// Two layers: a time-of-day base grade (base_desat, lift, cap, vignette_base,
// set by hud.gd from DAY_GRADE / NIGHT_GRADE) and the hope layer on top
// (desaturation and vignette), which drains colour as hope falls and stacks
// with the base instead of replacing it.
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float desaturation : hint_range(0.0, 1.0) = 0.0;
uniform float vignette : hint_range(0.0, 1.0) = 0.0;
// Base grade (Visual Style Guide v1). Day values; hud.gd blends to night.
uniform float base_desat : hint_range(0.0, 1.0) = 0.35;
uniform vec3 lift = vec3(0.028, 0.026, 0.022);
uniform float cap : hint_range(0.0, 1.0) = 0.88;
uniform float vignette_base : hint_range(0.0, 1.0) = 0.18;

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	// Base and hope desaturation stack: 1 - (1 - a)(1 - b).
	float d = 1.0 - (1.0 - base_desat) * (1.0 - desaturation);
	vec3 col = mix(c, vec3(grey) * 0.95, d);
	// Lifted blacks (so shadows are never dead) and a capped white.
	col += lift * (1.0 - col);
	col = min(col, vec3(cap));
	float edge = smoothstep(0.35, 0.8, length(UV - vec2(0.5)));
	col *= 1.0 - edge * max(vignette_base, vignette) * 0.65;
	COLOR = vec4(col, 1.0);
}
