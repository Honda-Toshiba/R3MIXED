shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 paint_bounds = vec4(0.0, 0.0, 1024.0, 1024.0);
uniform float slant : hint_range(0.0, 1.0) = 0.0;

const float STROKES = 5.0;

void fragment() {
	vec2 point = (UV / TEXTURE_PIXEL_SIZE - paint_bounds.xy) / paint_bounds.zw;
	float inside = step(0.0, point.x) * step(point.x, 1.0) * step(0.0, point.y) * step(point.y, 1.0);

	// Reveal angled bands in alternating directions, like passes of a marker.
	float across = clamp((point.y + slant * point.x) / (1.0 + slant), 0.0, 0.9999) * STROKES;
	float stroke = floor(across);
	float along = mix(point.x, 1.0 - point.x, mod(stroke, 2.0));
	float painted_at = (stroke + clamp(along + (fract(across) - 0.5) * 0.12, 0.0, 1.0)) / STROKES;
	float tip = mix(-0.025, 1.025, progress);
	COLOR.a *= inside * smoothstep(painted_at - 0.02, painted_at + 0.02, tip);
}
