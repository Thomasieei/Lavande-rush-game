shader_type spatial;
// Cercle runique de l'arène du gardien : anneaux, glyphes et pulsation, additif et sans
// éclairage (une seule passe, aucune texture). La couleur passe au rouge en phase 2.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.35, 0.6, 1.0);
uniform float intensity = 0.55;

float ring(float r, float c, float w) { return smoothstep(w, 0.0, abs(r - c)); }

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;           // -1..1
	float r = length(p);
	float a = atan(p.y, p.x);
	float m = ring(r, 0.94, 0.018) + ring(r, 0.86, 0.008) + ring(r, 0.36, 0.012) * 0.8;
	// Glyphes : 16 secteurs entre les deux anneaux extérieurs, motif pseudo-aléatoire.
	float sector = floor((a + PI) / TAU * 16.0);
	float local = fract((a + PI) / TAU * 16.0);
	float g = step(0.2, local) * step(local, 0.8) * step(0.875, r) * step(r, 0.925);
	g *= step(0.35, fract(sin(sector * 12.9898) * 43758.5453));
	// Rayons intérieurs (étoile à six branches).
	float star = 0.0;
	for (int i = 0; i < 3; i++) {
		float ang = float(i) * PI / 3.0 + TIME * 0.05;
		vec2 dir = vec2(cos(ang), sin(ang));
		star += smoothstep(0.012, 0.0, abs(dot(p, vec2(-dir.y, dir.x)))) * step(r, 0.86) * step(0.36, r);
	}
	float pulse = 0.75 + 0.25 * sin(TIME * 1.6);
	float v = (m + g * 0.9 + star * 0.5) * pulse * intensity;
	v *= smoothstep(1.0, 0.95, r);
	ALBEDO = tint * v;
}
