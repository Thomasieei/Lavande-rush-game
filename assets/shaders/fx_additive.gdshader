shader_type spatial;
// Effets lumineux légers (traînées d'arme, anneaux, éclats) : additif, sans éclairage,
// fondu par UV et par paramètre « life ». Un seul shader pour tous les effets.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform float life = 1.0;          // 1 -> 0 au fil de l'effet
uniform float intensity = 2.0;
uniform int mode = 0;              // 0 traînée (u = arc, v = largeur), 1 anneau radial, 2 disque plein, 3 billboard rond
varying vec3 vpos;
void vertex() {
	if (mode == 3) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	}
	vpos = VERTEX;
}
void fragment() {
	float a = 1.0;
	if (mode == 0) {
		float edge = smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.55, UV.y);
		float along = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.7 - (1.0 - life) * 0.6, UV.x);
		a = edge * along;
	} else if (mode == 1) {
		float r = length(UV - 0.5) * 2.0;
		a = smoothstep(0.62, 0.9, r) * smoothstep(1.0, 0.92, r);
	} else if (mode == 2) {
		float r = length(UV - 0.5) * 2.0;
		a = smoothstep(1.0, 0.0, r);
	} else {
		float r = length(UV - 0.5) * 2.0;
		a = pow(max(0.0, 1.0 - r), 2.0);
	}
	ALBEDO = color.rgb * intensity * a * life * color.a;
}
