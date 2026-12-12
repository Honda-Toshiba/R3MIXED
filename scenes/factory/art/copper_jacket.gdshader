shader_type spatial;

// Rolled copper jackets on the decommissioned vats.
varying vec3 world_pos;
varying float wall_fraction;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall_fraction = UV.y;
}
void fragment() {
	float wash = sin(world_pos.x * 5.0 + world_pos.z * 3.1 + sin(world_pos.y * 0.6));
	float streak = smoothstep(0.48, 0.96, wash) * smoothstep(0.17, 0.92, wall_fraction);
	vec3 copper = mix(vec3(0.76, 0.32, 0.135), vec3(0.49, 0.175, 0.065), wall_fraction);
	ALBEDO = mix(copper, vec3(0.15, 0.27, 0.22), streak * 0.28);
	METALLIC = 0.32;
	ROUGHNESS = mix(0.38, 0.65, streak);
}
