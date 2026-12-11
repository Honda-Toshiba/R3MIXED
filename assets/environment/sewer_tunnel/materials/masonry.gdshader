shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D stone_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fine_grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weather_mask : filter_linear_mipmap, repeat_enable;
uniform vec4 moss_color : source_color = vec4(0.24, 0.28, 0.135, 1.0);
uniform float wetness : hint_range(0.0, 1.0) = 0.78;
uniform float damp_height : hint_range(0.1, 4.0) = 1.15;
uniform float moss_amount : hint_range(0.0, 1.0) = 0.45;
uniform float relief : hint_range(0.0, 2.0) = 0.88;
uniform bool is_paving = false;
varying vec3 local_pos;
varying vec3 world_pos;
void vertex() {
    local_pos = VERTEX;
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
    vec3 stone = texture(stone_color, UV).rgb * COLOR.rgb;
    vec3 surface = texture(stone_surface, UV).rgb;
    vec2 wall_uv = vec2((world_pos.x * 0.123 + world_pos.z * 0.097), local_pos.y * 0.184);
    vec3 mask = texture(weather_mask, is_paving ? world_pos.xz * 0.082 : wall_uv).rgb;
    float low = 1.0 - smoothstep(0.0, damp_height, local_pos.y - (mask.r - 0.52) * 1.3);
    float damp = is_paving ? smoothstep(0.29, 0.64, mask.r * 0.72 + mask.g * 0.28)
                           : max(low * 0.84, smoothstep(0.58, 0.85, mask.g) * 0.46);
    float moss = moss_amount * smoothstep(0.39, 0.73, mask.r * 0.72 + mask.b * 0.28) * low;
    ALBEDO = mix(stone * (1.0 - wetness * damp * 0.36), moss_color.rgb, moss * 0.67);
    vec2 coarse = (surface.rg * 2.0 - 1.0) * relief;
    vec2 fine = (texture(fine_grain, UV * vec2(5.0, 4.0)).rg * 2.0 - 1.0) * 0.105;
    vec2 slope = clamp(coarse + fine, vec2(-0.68), vec2(0.68));
    NORMAL_MAP = vec3(slope, sqrt(max(0.01, 1.0 - dot(slope, slope)))) * 0.5 + 0.5;
    ROUGHNESS = clamp(surface.b - wetness * damp * (is_paving ? 0.49 : 0.35), 0.16, 0.96);
    SPECULAR = mix(0.35, 0.62, damp * wetness);
}
