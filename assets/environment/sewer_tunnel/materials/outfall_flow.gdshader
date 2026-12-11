shader_type spatial;
render_mode cull_disabled, depth_draw_never;
void fragment() {
    float strands = sin(UV.x * 27.0 + sin(UV.y * 9.0 - TIME * 5.0)) * 0.5 + 0.5;
    float glint = pow(strands, 5.0) * (0.5 + 0.5 * sin(UV.y * 19.0 - TIME * 7.0 + UV.x * 3.0));
    ALBEDO = mix(vec3(0.038, 0.095, 0.093), vec3(0.48, 0.58, 0.53), glint);
    ROUGHNESS = 0.18;
    ALPHA = (0.35 + 0.35 * glint) * smoothstep(0.0, 0.09, min(UV.x, 1.0 - UV.x));
}
