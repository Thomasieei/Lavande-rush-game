shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec4 glow_color : source_color = vec4(0.22, 0.53, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 1.3;
void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float r = length(p);
    float angle = atan(p.y, p.x);
    float ring = 1.0 - smoothstep(0.025, 0.10, abs(r - 0.78 - 0.025*sin(angle*7.0 + TIME*2.0)));
    float core = (1.0-smoothstep(0.0, 0.76, r)) * (0.25 + 0.12*sin(angle*5.0 - r*15.0 + TIME*2.0));
    ALBEDO = glow_color.rgb;
    ALPHA = clamp((ring + core) * intensity, 0.0, 1.0) * (1.0-smoothstep(0.92,1.0,r));
}
