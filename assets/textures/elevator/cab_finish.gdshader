shader_type spatial;

uniform sampler2D artwork : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain_map : filter_linear_mipmap, repeat_enable;
uniform vec4 panel_tint : source_color = vec4(1.0);
uniform vec4 ink_bounds = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool face_panel = false;
uniform bool tongue_tip = false;
uniform vec4 signal_color : source_color = vec4(1.0, 0.45, 0.07, 1.0);
uniform float signal_power = 0.0;

void fragment() {
	vec4 ink = texture(artwork, mix(ink_bounds.xy, ink_bounds.zw, UV));
	float flecks = texture(grain_map, UV * 3.0).r;
	float mottling = texture(grain_map, UV * 0.85).r;
	vec3 paint = ink.rgb * panel_tint.rgb * (0.69 + 0.34 * flecks + 0.24 * mottling);
	if (tongue_tip && ink.a < 0.5) {
		discard;
	}
	ALBEDO = mix(vec3(0.002), paint, ink.a);
	ROUGHNESS = 0.84;
	METALLIC = 0.06;
	// Leave the hollow mouth black, even during a warning flash.
	float mask = face_panel ? ink.a * smoothstep(0.03, 0.32, ink.r) : 0.20;
	EMISSION = signal_color.rgb * mask * signal_power;
}
