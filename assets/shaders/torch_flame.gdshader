shader_type spatial;
// Flamme de torche procédurale : billboard additif, aucun appel de texture, coût minime.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 core_color : source_color = vec3(1.0, 0.85, 0.45);
uniform vec3 edge_color : source_color = vec3(1.0, 0.32, 0.05);
uniform float intensity = 2.2;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

varying float seed;

void vertex() {
	// Billboard vertical (tourne autour de Y vers la caméra).
	seed = INSTANCE_ID > 0 ? float(INSTANCE_ID) * 1.37 : 0.0;
	vec3 cam = (INV_VIEW_MATRIX[3].xyz - (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	vec3 fwd = normalize(vec3(cam.x, 0.0, cam.z));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	VERTEX = right * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
}

void fragment() {
	vec2 uv = UV;
	float t = TIME * 2.6 + seed;
	float n = vnoise(vec2(uv.x * 4.0, uv.y * 3.0 + t * 1.8)) * 0.6 + vnoise(vec2(uv.x * 9.0, uv.y * 7.0 + t * 3.1)) * 0.4;
	float h = 1.0 - uv.y;                       // 0 en bas, 1 en haut
	float width = mix(0.42, 0.06, h) * (0.8 + 0.4 * n);
	float d = abs(uv.x - 0.5);
	float shape = smoothstep(width, width * 0.35, d) * smoothstep(1.0, 0.55 - n * 0.25, h) * smoothstep(0.0, 0.12, h);
	float core = smoothstep(width * 0.55, 0.0, d) * smoothstep(0.7, 0.1, h);
	vec3 col = mix(edge_color, core_color, core);
	ALBEDO = col * shape * intensity * (0.85 + 0.15 * sin(t * 7.0));
}
