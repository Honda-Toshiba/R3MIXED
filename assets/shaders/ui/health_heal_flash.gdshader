shader_type canvas_item;

uniform float heal_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 heal_color : source_color = vec4(0.2, 1.0, 0.35, 1.0);

void fragment() {
	// Recolor the red texture while keeping its pattern and transparency.
	float brightness = max(COLOR.r, max(COLOR.g, COLOR.b));
	COLOR.rgb = mix(COLOR.rgb, heal_color.rgb * brightness, heal_flash);
}
