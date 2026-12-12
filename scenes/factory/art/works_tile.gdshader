shader_type spatial;
uniform vec4 ceramic : source_color = vec4(0.77, 0.84, 0.76, 1.0);
uniform vec4 grout : source_color = vec4(0.42, 0.50, 0.46, 1.0);
uniform vec4 lower_glaze : source_color = vec4(0.13, 0.35, 0.33, 1.0);
uniform vec4 pinstripe : source_color = vec4(0.78, 0.56, 0.28, 1.0);
uniform float floor_height = 0.0;
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
    float across = abs(world_normal.x) > abs(world_normal.z) ? world_position.z : world_position.x;
    vec2 uv = vec2(across / 1.35, world_position.y / 0.68);
    uv.x += 0.5 * mod(floor(uv.y), 2.0);
    vec2 edge = 0.5 - abs(fract(uv) - 0.5);
    vec2 joint = smoothstep(vec2(0.007), vec2(0.024) + min(fwidth(uv), vec2(0.09)), edge);
    float variation = fract(sin(dot(floor(uv), vec2(18.2, 71.3))) * 367.4);
    float height = world_position.y - floor_height;
    vec3 glaze = height < 2.04 ? lower_glaze.rgb : ceramic.rgb;
    float stripe = 1.0 - smoothstep(0.025, 0.047, abs(height - 2.085));
    ALBEDO = mix(grout.rgb, glaze * (0.91 + variation * 0.09), joint.x * joint.y);
    // Above the tiled dado, the mill has broad, painted plaster bays.
    if (height > 2.12) {
        ALBEDO = ceramic.rgb * (0.98 + 0.02 * sin(across * 0.57 + height * 0.16));
    }
    ALBEDO = mix(ALBEDO, pinstripe.rgb, stripe);
    ROUGHNESS = mix(0.94, 0.58, joint.x * joint.y);
}
