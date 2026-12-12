shader_type spatial;
uniform sampler2D weather_mask : filter_linear_mipmap, repeat_enable;
uniform vec4 base_color : source_color = vec4(0.26, 0.285, 0.28, 1.0);
uniform vec4 oxide_color : source_color = vec4(0.47, 0.245, 0.105, 1.0);
uniform float oxidation : hint_range(0.0, 1.0) = 0.55;
uniform float metallic : hint_range(0.0, 1.0) = 0.73;
varying vec3 sample_at;
void vertex() { sample_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    vec2 uv = vec2(sample_at.x + sample_at.z * 0.73, sample_at.y + sample_at.z * 0.42);
    vec3 pattern = texture(weather_mask, uv * 0.32).rgb;
    float pits = texture(weather_mask, uv * 1.9).b;
    float rust = smoothstep(0.58, 0.80, pattern.r * 0.65 + pits * 0.35 + oxidation * 0.12);
    ALBEDO = mix(base_color.rgb * (0.74 + 0.42 * pattern.g), oxide_color.rgb, rust) * COLOR.rgb;
    ROUGHNESS = mix(0.33 + pattern.b * 0.14, 0.83, rust);
    METALLIC = metallic * (1.0 - rust * 0.85);
}
