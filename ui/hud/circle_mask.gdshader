shader_type canvas_item;
// Découpe circulaire douce (portrait, mini-carte).
uniform float softness = 0.02;
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	COLOR = texture(TEXTURE, UV) * COLOR;
	COLOR.a *= 1.0 - smoothstep(1.0 - softness, 1.0, r);
}
