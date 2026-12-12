shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec4 foam_tint : source_color = vec4(0.67, 0.76, 0.63, 0.68);
uniform bool single_impact = false;
instance uniform float time_offset = 0.0;
varying float particle_age;
void vertex() {
    particle_age = INSTANCE_CUSTOM.y;
}
float arc(vec2 p, float age, float phase) {
    float a = atan(p.y, p.x);
    float radial = length(p) + 0.009 * sin(5.0 * a + phase + age * 4.0);
    float radius = mix(0.055, 0.91, age);
    float aa = max(fwidth(radial), 0.008);
    float band = 1.0 - smoothstep(0.011, 0.024 + aa, abs(radial - radius));
    float breakup = smoothstep(-0.82, -0.04, sin(3.0 * a + phase) * 0.64 + sin(7.0 * a - age * 4.0) * 0.36);
    return band * breakup * (1.0 - smoothstep(0.30, 1.0, age)) * smoothstep(0.0, 0.08, age);
}
void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float t = TIME + time_offset;
    float foam;
    if (single_impact) {
        foam = arc(p, particle_age, 0.7) + 0.48 * arc(p, max(0.0, particle_age - 0.19), 2.6);
    } else {
        foam = arc(p - vec2(0.02, -0.06), fract(t * 0.83), 0.4);
        foam += 0.68 * arc(p + vec2(0.11, 0.13), fract(t * 0.83 + 0.46), 2.3);
        foam += 0.23 * (1.0 - smoothstep(0.02, 0.34, length(p))) * (0.65 + 0.35 * sin(t * 7.4 + p.x * 17.0));
    }
    ALBEDO = foam_tint.rgb;
    ALPHA = clamp(foam, 0.0, 1.0) * foam_tint.a;
}
