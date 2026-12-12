shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;

instance uniform float progress : hint_range(0, 1) = 0.0;
uniform vec4 ivory : source_color = vec4(1.0, 0.96, 0.8, 1.0);
uniform vec4 ochre : source_color = vec4(0.91, 0.57, 0.14, 1.0);
varying flat float shade;

float hash(float i) {
	return fract(sin(i * 127.1 + 2.3) * 43758.5453);
}

void vertex() {
	float seed = float(INSTANCE_ID);
	float level = fract(hash(seed) + progress * 0.9);
	float angle = seed * 2.39996 + progress * 9.0 + level * 1.8;
	float radius = (0.15 + 0.64 * level + hash(seed + 7.0) * 0.20) * smoothstep(0.0, 0.12, progress);
	vec3 center = vec3(cos(angle) * radius, level * 1.48, sin(angle) * radius);
	float roll = angle + sin(progress * 8.0 + seed);
	float envelope = smoothstep(0.0, 0.12, progress) * (1.0 - smoothstep(0.70, 1.0, progress));
	vec2 leaf = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll))) * VERTEX.xy;
	vec3 view_center = (MODELVIEW_MATRIX * vec4(center, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(view_center + vec3(leaf * length(MODEL_MATRIX[0].xyz) * envelope, 0.0), 1.0);
	shade = hash(seed + 3.0);
}

void fragment() {
	// A tapered, curved feather with a split vane and a bright central shaft.
	float t = UV.y;
	float shaft = 0.45 + 0.20 * (t - 0.4) * (t - 0.4);
	float x = UV.x - shaft;
	float width = pow(max(0.0, sin(t * PI)), 0.73) * 0.47;
	float notch = smoothstep(0.70, 1.0, fract(t * 6.0 + abs(x) * 2.7));
	if (abs(x) > width * (1.0 - 0.43 * notch) && (abs(x) > 0.035 || t < 0.06)) {
		discard;
	}
	ALBEDO = mix(mix(ivory.rgb, ochre.rgb, shade * 0.87), ivory.rgb, float(abs(x) < 0.035));
}
