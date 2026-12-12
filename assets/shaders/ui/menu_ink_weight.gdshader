shader_type canvas_item;

uniform float stroke_width : hint_range(0.0, 12.0) = 0.0;

void fragment() {
	if (stroke_width > 0.0) {
		vec4 ink = COLOR;
		vec4 outline = ink;
		vec2 radius = TEXTURE_PIXEL_SIZE * stroke_width;
		for (int i = 0; i < 8; i++) {
			float angle = float(i) * PI * 0.25;
			vec4 neighbor = texture(TEXTURE, UV + vec2(cos(angle), sin(angle)) * radius);
			if (neighbor.a > outline.a) {
				outline = neighbor;
			}
		}
		COLOR = vec4(mix(outline.rgb, ink.rgb, ink.a), outline.a);
	}
}
