shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_burley, specular_schlick_ggx;

uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D current_mask : filter_linear_mipmap, repeat_enable;
uniform vec4 deep_tint : source_color = vec4(0.065, 0.165, 0.157, 1.0);
uniform vec4 shallow_tint : source_color = vec4(0.16, 0.285, 0.242, 1.0);
uniform float flow_speed : hint_range(0.0, 0.5) = 0.16;
uniform float ripple_strength : hint_range(0.0, 2.0) = 0.9;

void fragment() {
    // U increases downstream through each section. Integer U frequencies meet at the module seams.
    float t = TIME * flow_speed;
    vec2 a = texture(ripple_normal, vec2(UV.x * 2.0 - t * 0.13, UV.y * 4.0 + t * 0.016)).rg * 2.0 - 1.0;
    vec2 b = texture(ripple_normal, vec2(UV.x * 3.0 - t * 0.09, UV.y * 6.0 - t * 0.012)).rg * 2.0 - 1.0;
    vec3 broad = texture(current_mask, vec2(UV.x * 0.5 - t * 0.021, UV.y * 1.35)).rgb;
    vec3 broken = texture(current_mask, vec2(UV.x * 1.5 - t * 0.043, UV.y * 2.2 + t * 0.014)).rgb;
    float envelope = smoothstep(0.29, 0.68, 0.58 * broad.r + 0.42 * broken.b);
    float jitter = (broad.r - 0.5) * 14.0 + (broken.r - 0.5) * 4.1;
    float crest = sin(TAU * (6.0 * UV.x + UV.y) - t * 3.1 + jitter);
    float cross_ripple = sin(TAU * (9.0 * UV.x - 2.2 * UV.y) - t * 4.7 - jitter * 0.67 + (broken.b - 0.5) * 4.3);
    vec2 slope = (0.32 * a + 0.22 * b + envelope * vec2(crest * 0.12 + cross_ripple * 0.054, cross_ripple * 0.075) + (broken.rb - broad.rb) * 0.27) * ripple_strength;
    slope = clamp(slope, vec2(-0.62), vec2(0.62));
    NORMAL_MAP = vec3(slope, sqrt(max(0.01, 1.0 - dot(slope, slope)))) * 0.5 + 0.5;
    float edge = smoothstep(0.09, 0.20, abs(UV.y));
    float fleck = smoothstep(0.10, 0.55, a.x + b.y + 0.2 * crest);
    vec3 body_color = mix(deep_tint.rgb, shallow_tint.rgb, 0.16 + 0.34 * edge + 0.23 * fleck);
    float rippled_sky = smoothstep(0.28, 0.91, 0.54 * crest + 0.40 * cross_ripple + 0.48 * b.y);
    ALBEDO = body_color;
    EMISSION = body_color * (0.31 + 0.20 * rippled_sky * envelope);
    ROUGHNESS = 0.17 + 0.09 * (1.0 - fleck);
    SPECULAR = 0.6;
    ALPHA = 0.84 + 0.10 * (1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0));
}

void light() {
    vec3 h = normalize(VIEW + LIGHT);
    float nh = max(dot(NORMAL, h), 0.0);
    float nl = max(dot(NORMAL, LIGHT), 0.0);
    DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR * nl / PI;
    float glint = 0.23 * pow(nh, 12.0) + 1.35 * pow(nh, 78.0);
    SPECULAR_LIGHT += ATTENUATION * LIGHT_COLOR * glint;
}
