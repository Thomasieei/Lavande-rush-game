shader_type spatial;
// Matériau unique des bâtiments et accessoires MegaKit fusionnés.
// UV2.x = couche du Texture2DArray (une couche par texture MegaKit), COLOR = teinte de sommet.
render_mode cull_back, depth_draw_opaque;

uniform sampler2DArray albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float normal_strength = 1.0;

varying flat float layer;

void vertex() {
	layer = UV2.x;
}

void fragment() {
	vec3 uvw = vec3(UV, layer);
	ALBEDO = texture(albedo_tex, uvw).rgb * COLOR.rgb;
	vec3 orm = texture(orm_tex, uvw).rgb;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.0;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	NORMAL_MAP = texture(normal_tex, uvw).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
}
