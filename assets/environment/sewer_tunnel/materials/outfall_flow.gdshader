shader_type spatial;
render_mode cull_disabled, depth_draw_never;

void fragment() {
    float travel = UV.y * 17.0 - TIME * 6.4;
    float warp = 0.45 * sin(travel * 0.48 + UV.x * 8.0);
    float ribbons = 0.5 + 0.5 * sin(UV.x * 24.0 + warp);
    float pulse = 0.5 + 0.5 * sin(travel + UV.x * 6.0);
    float glint = pow(ribbons, 3.0) * (0.30 + 0.70 * pulse);
    float edge = min(UV.x, 1.0 - UV.x);
    ALBEDO = mix(vec3(0.075, 0.16, 0.15), vec3(0.43, 0.54, 0.49), glint);
    EMISSION = vec3(0.035, 0.070, 0.060) * (0.32 + glint);
    ROUGHNESS = 0.18;
    ALPHA = (0.46 + 0.28 * glint) * smoothstep(0.0, max(0.07, fwidth(UV.x)), edge);
}
