shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform vec4 deep_color : source_color = vec4(0.035, 0.26, 0.31, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.16, 0.58, 0.51, 1.0);
uniform float wave_height : hint_range(0.0, 0.5) = 0.065;
uniform float wave_scale : hint_range(0.1, 8.0) = 1.8;
uniform float flow_speed : hint_range(0.0, 4.0) = 0.7;
varying vec3 world_position;
void vertex() {
    vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    float t = TIME * flow_speed;
    VERTEX.y += wave_height * (sin(wp.x * wave_scale + t) + 0.5 * sin(wp.z * wave_scale * 1.4 - t * 1.3));
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
    vec2 p = world_position.xz;
    float t = TIME * flow_speed;
    float ripple = sin(p.x * 2.8 + p.y * 1.2 + t) * sin(p.y * 3.2 - p.x * 0.4 - t);
    float edge = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 3.0);
    ALBEDO = mix(deep_color.rgb, shallow_color.rgb, clamp(0.32 + ripple * 0.13 + edge * 0.48, 0.0, 1.0));
    ROUGHNESS = 0.32;
    SPECULAR = 0.4;
}
