shader_type spatial;
// Avertissement au sol d'une attaque du gardien : zone qui se remplit jusqu'à l'impact.
// shape 0 : disque, 1 : anneau (onde de choc), 2 : rectangle (charge, UV.y = longueur).
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color = vec4(1.0, 0.25, 0.12, 1.0);
uniform float progress = 0.0;
uniform int shape = 0;
void fragment() {
	float a = 0.0;
	if (shape == 2) {
		float edge = step(0.94, abs(UV.x - 0.5) * 2.0) + step(0.97, UV.y) ;
		a = 0.18 + 0.55 * step(1.0 - progress, 1.0 - UV.y) * 0.6 + edge * 0.6;
	} else {
		float r = length(UV - 0.5) * 2.0;
		if (r > 1.0) discard;
		float rim = smoothstep(0.9, 1.0, r);
		float fill = step(r, progress) * 0.45;
		if (shape == 1) fill = smoothstep(progress - 0.08, progress, r) * step(r, progress) * 0.8;
		a = 0.12 + fill + rim * 0.7;
	}
	ALBEDO = color.rgb;
	ALPHA = clamp(a, 0.0, 0.9) * color.a;
}
