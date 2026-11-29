shader_type canvas_item;

// Drains colour out of the world as hope falls; a soft vignette closes in at
// the very bottom. Drawn under the HUD's panels, so only the world greys.
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float desaturation : hint_range(0.0, 1.0) = 0.0;
uniform float vignette : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 col = mix(c, vec3(grey) * 0.95, desaturation);
	float edge = smoothstep(0.35, 0.8, length(UV - vec2(0.5)));
	col *= 1.0 - edge * vignette * 0.65;
	COLOR = vec4(col, 1.0);
}
