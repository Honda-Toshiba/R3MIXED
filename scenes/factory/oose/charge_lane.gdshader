shader_type spatial;
render_mode unshaded, cull_disabled;
void fragment() {
	float edge = abs(UV.x - 0.5) * 2.0;
	float chevron = fract(UV.y * 6.0 - abs(UV.x - 0.5) * 0.85);
	if (edge < 0.91 && chevron > 0.19) { discard; }
	ALBEDO = mix(vec3(0.65, 0.055, 0.008), vec3(1.0, 0.60, 0.08), float(edge > 0.91));
}
