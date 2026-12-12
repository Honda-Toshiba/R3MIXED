shader_type spatial;

uniform vec4 paint : source_color = vec4(0.40, 0.51, 0.48, 1.0);
uniform vec2 panel_size = vec2(3.0, 3.0);
uniform float joint_width = 0.018;
varying vec2 metres;

void vertex() {
    metres = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
    vec2 cell = metres / panel_size;
    vec2 edge = (0.5 - abs(fract(cell) - 0.5)) * panel_size;
    float distance_to_joint = min(edge.x, edge.y);
    float joint = smoothstep(0.0, joint_width + min(fwidth(distance_to_joint), 0.05), distance_to_joint);
    float tone = fract(sin(dot(floor(cell), vec2(27.1, 81.7))) * 129.4);
    float etch = sin(metres.x * 17.0 + sin(metres.y * 4.2)) * cos(metres.y * 13.0);
    ALBEDO = paint.rgb * mix(0.63, 0.92 + 0.08 * tone, joint) * (1.0 + 0.012 * etch);
    ROUGHNESS = mix(0.94, 0.77, joint);
}
