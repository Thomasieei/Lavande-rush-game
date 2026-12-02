shader_type spatial;
// Sol de région ETERNAL (mobile) : mélange par couleur de sommet
// R chemin de terre, G champ labouré, B sol forestier, A berge humide ; roche selon la pente.
// Textures procédurales à deux échelles (variation lointaine + détail proche), sans échantillon.
render_mode diffuse_lambert, specular_disabled;

uniform vec3 grass_a : source_color = vec3(0.30, 0.43, 0.19);
uniform vec3 grass_b : source_color = vec3(0.41, 0.50, 0.22);
uniform vec3 dirt : source_color = vec3(0.47, 0.37, 0.25);
uniform vec3 field : source_color = vec3(0.45, 0.34, 0.20);
uniform vec3 forest : source_color = vec3(0.24, 0.27, 0.15);
uniform vec3 bank : source_color = vec3(0.33, 0.30, 0.24);
uniform vec3 rock : source_color = vec3(0.45, 0.44, 0.41);
uniform vec3 dry_grass : source_color = vec3(0.52, 0.52, 0.27);
uniform vec3 moss : source_color = vec3(0.20, 0.33, 0.14);
uniform vec3 litter : source_color = vec3(0.36, 0.25, 0.14);

varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = wp.xz;
	float big = vnoise(p * 0.035) * 0.6 + vnoise(p * 0.11) * 0.4;
	float fine = vnoise(p * 1.7) * 0.6 + vnoise(p * 5.3) * 0.4;
	vec3 g = mix(grass_a, grass_b, smoothstep(0.3, 0.75, big)) * (0.86 + 0.24 * fine);
	// Variation du sol : plaques d'herbe sèche, mousse plus sombre, terre usée par endroits.
	float patch = vnoise(p * 0.06 + 13.0) * 0.7 + vnoise(p * 0.21) * 0.3;
	g = mix(g, dry_grass * (0.85 + 0.25 * fine), smoothstep(0.62, 0.82, patch) * 0.75);
	g = mix(g, moss * (0.9 + 0.2 * fine), smoothstep(0.38, 0.18, patch) * 0.6);
	float worn = smoothstep(0.8, 0.92, vnoise(p * 0.16 + 41.0) + (fine - 0.5) * 0.25);
	vec3 d = dirt * (0.82 + 0.3 * fine) + vec3(0.06) * step(0.86, vnoise(p * 9.0));
	float rows = 0.5 + 0.5 * sin(p.x * 5.2 + vnoise(p * 0.5) * 2.0);
	vec3 fl = mix(field * 0.8, field * 1.15, rows) * (0.9 + 0.15 * fine);
	vec3 fo = mix(forest, forest * 1.35 + vec3(0.05, 0.03, 0.0), fine);
	// Litière de feuilles et aiguilles : taches brunes irrégulières sous les arbres.
	fo = mix(fo, litter * (0.8 + 0.4 * fine), smoothstep(0.45, 0.75, vnoise(p * 0.45 + 7.0)) * 0.7);
	vec3 c = mix(g, dirt * (0.85 + 0.25 * fine), worn * 0.65);
	c = mix(c, fo, COLOR.b);
	c = mix(c, fl, COLOR.g);
	float path_edge = smoothstep(0.25, 0.75, COLOR.r + (fine - 0.5) * 0.35);
	c = mix(c, d, path_edge);
	c = mix(c, bank * (0.85 + 0.25 * fine), COLOR.a);
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);
	c = mix(c, rock * (0.8 + 0.35 * fine), smoothstep(0.32, 0.55, slope));
	ALBEDO = c;
	ROUGHNESS = mix(0.95, 0.55, COLOR.a);
}
