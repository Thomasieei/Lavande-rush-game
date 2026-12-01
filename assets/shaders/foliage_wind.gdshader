shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float bend_start = 0.0;
uniform float bend_height : hint_range(0.1, 30.0) = 1.0;
uniform float strength : hint_range(0.0, 0.6) = 0.07;
uniform float speed : hint_range(0.0, 4.0) = 1.1;
void vertex() {
    vec3 origin = MODEL_MATRIX[3].xyz;
    float mask = clamp((VERTEX.y - bend_start) / bend_height, 0.0, 1.0);
    float phase = TIME * speed + origin.x * 0.24 + origin.z * 0.19;
    VERTEX.x += sin(phase + VERTEX.y) * strength * mask * mask;
    VERTEX.z += cos(phase * 0.83) * strength * mask * mask * 0.55;
}
void fragment() {
    vec4 tex = texture(albedo_texture, UV) * tint;
    ALBEDO = tex.rgb;
    ALPHA = tex.a;
    ALPHA_SCISSOR_THRESHOLD = 0.5;
    ROUGHNESS = 0.95;
}
