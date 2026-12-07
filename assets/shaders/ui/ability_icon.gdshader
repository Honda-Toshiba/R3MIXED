shader_type canvas_item;
render_mode unshaded;

uniform float cooldown_progress : hint_range(0.0, 1.0) = 1.0;
uniform float ready_glow : hint_range(0.0, 1.0) = 1.0;
uniform float dark_brightness : hint_range(0.0, 1.0) = 0.23;
uniform float fill_top : hint_range(0.0, 1.0) = 0.0;
uniform float fill_bottom : hint_range(0.0, 1.0) = 1.0;
uniform vec4 source_region = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 icon_region = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec2 icon_pixel_size = vec2(0.007407407, 0.012048193);
uniform vec4 glow_color : source_color = vec4(0.72, 1.0, 0.58, 1.0);
uniform float glow_strength : hint_range(0.0, 1.0) = 0.85;

varying vec4 item_modulate;

void vertex() {
	item_modulate = COLOR;
}

vec2 source_uv(vec2 icon_uv) {
	vec2 relative = (icon_uv - icon_region.xy) / icon_region.zw;
	return source_region.xy + clamp(relative, vec2(0.0), vec2(1.0)) * source_region.zw;
}

float inside_icon(vec2 icon_uv) {
	vec2 start = step(icon_region.xy, icon_uv);
	vec2 end = step(icon_uv, icon_region.xy + icon_region.zw);
	return start.x * start.y * end.x * end.y;
}

void fragment() {
	vec4 icon = texture(TEXTURE, source_uv(UV));
	icon.a *= inside_icon(UV);
	float boundary = mix(fill_bottom, fill_top, cooldown_progress);
	float lit = smoothstep(boundary - icon_pixel_size.y * 0.75, boundary + icon_pixel_size.y * 0.75, UV.y);
	if (cooldown_progress <= 0.0) {
		lit = 0.0;
	} else if (cooldown_progress >= 1.0) {
		lit = 1.0;
	}
	vec3 icon_color = icon.rgb * mix(dark_brightness, 1.0, lit);
	float halo = 0.0;
	if (ready_glow > 0.0) {
		for (int ring = 0; ring < 2; ring++) {
			vec2 radius = icon_pixel_size * (ring == 0 ? 2.5 : 6.0);
			float total = 0.0;
			for (int direction = 0; direction < 8; direction++) {
				float angle = float(direction) * 0.785398163;
				vec2 neighbor_uv = UV + vec2(cos(angle), sin(angle)) * radius;
				total += texture(TEXTURE, source_uv(neighbor_uv)).a * inside_icon(neighbor_uv);
			}
			halo += total * 0.125 * (ring == 0 ? 0.65 : 0.35);
		}
		halo *= glow_strength * ready_glow * (1.0 - icon.a);
	}
	float alpha = icon.a + halo;
	vec3 color = (icon_color * icon.a + glow_color.rgb * halo) / max(alpha, 0.00001);
	COLOR = vec4(color, alpha) * item_modulate;
}
