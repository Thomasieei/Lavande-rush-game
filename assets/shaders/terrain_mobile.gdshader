shader_type spatial;
uniform vec4 grass_color : source_color = vec4(0.25, 0.39, 0.20, 1.0);
uniform vec4 soil_color : source_color = vec4(0.45, 0.34, 0.22, 1.0);
uniform vec4 rock_color : source_color = vec4(0.38, 0.37, 0.34, 1.0);
uniform float patch_size : hint_range(0.05, 2.0) = 0.35;
varying vec3 world_position;
varying vec3 world_normal;
void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
    vec2 p = world_position.xz * patch_size;
    float field = 0.5 + 0.25 * sin(p.x + sin(p.y)) + 0.25 * sin(p.y * 1.7 + p.x);
    float slope = 1.0 - clamp(normalize(world_normal).y, 0.0, 1.0);
    vec3 ground = mix(grass_color.rgb, soil_color.rgb, smoothstep(0.50, 0.85, field));
    ALBEDO = mix(ground, rock_color.rgb, smoothstep(0.25, 0.65, slope));
    ROUGHNESS = 0.95;
}
