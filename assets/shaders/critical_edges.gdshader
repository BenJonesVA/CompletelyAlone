shader_type canvas_item;

// The critical-stats warning: the ColorRect's red, only at the screen's
// edges (Visual Style Guide v1: vignette edges, not a full-screen wash).
// The centre stays clear; alpha comes from the rect colour (hud.gd).
void fragment() {
	float edge = smoothstep(0.30, 0.75, length(UV - vec2(0.5)) * 1.41421);
	COLOR.a *= edge;
}
