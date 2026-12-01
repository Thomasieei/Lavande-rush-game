shader_type spatial;
// Grille de validation en coordonnées monde (1 m / 4 m) : rend tout glissement visible.
uniform vec4 base_color : source_color = vec4(0.46, 0.48, 0.50, 1.0);
uniform vec4 line_color : source_color = vec4(0.24, 0.26, 0.29, 1.0);
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float grid(vec2 uv) {
	vec2 g = abs(fract(uv - 0.5) - 0.5) / max(fwidth(uv), vec2(1e-4));
	return 1.0 - min(min(g.x, g.y), 1.0);
}
void fragment() {
	vec3 an = abs(wn);
	vec2 uv = an.y > 0.5 ? wp.xz : (an.x > 0.5 ? wp.zy : wp.xy);
	float l = max(grid(uv) * 0.55, grid(uv * 0.25));
	ALBEDO = mix(base_color.rgb, line_color.rgb, l);
	ROUGHNESS = 0.92;
}
