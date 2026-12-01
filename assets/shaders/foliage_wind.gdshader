shader_type spatial;
// Feuillages, herbes et fleurs : texture d'origine, découpe alpha, et balancement au vent
// (vertex uniquement : quelques instructions, ombres comprises). Phase tirée de la position
// mondiale de l'instance, amplitude croissante avec la hauteur du sommet.
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float alpha_cut = 0.35;
uniform float roughness = 0.85;
uniform float height_ref = 4.0;     // hauteur du modèle (m) : 0 au pied, 1 au sommet
uniform float sway = 0.08;          // amplitude au sommet (m)
uniform float speed = 1.3;
uniform vec2 wind_dir = vec2(0.8, 0.6);

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = clamp(VERTEX.y / height_ref, 0.0, 1.0);
	float k = h * h;
	float phase = dot(origin.xz, vec2(0.13, 0.17));
	float gust = 0.65 + 0.35 * sin(TIME * 0.37 + origin.x * 0.02);
	float w = sin(TIME * speed + phase) * gust + 0.35 * sin(TIME * speed * 2.3 + phase * 1.7 + VERTEX.x);
	VERTEX.xz += wind_dir * w * sway * k;
	VERTEX.y -= abs(w) * sway * 0.15 * k;
}

uniform float camera_fade = 2.6;     // feuillage tramé près de la caméra (jamais de mur vert à l'écran)

void fragment() {
	float d = length(VERTEX);
	if (d < camera_fade) {
		float bayer = fract(dot(floor(FRAGCOORD.xy), vec2(0.5, 0.25)) + fract(FRAGCOORD.y * 0.5) * 0.5);
		if (smoothstep(camera_fade * 0.45, camera_fade, d) < bayer) discard;
	}
	vec4 c = texture(albedo_tex, UV) * albedo_color;
	ALBEDO = c.rgb * COLOR.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = roughness;
	SPECULAR = 0.25;
}
