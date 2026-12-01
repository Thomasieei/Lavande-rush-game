extends SceneTree
## Regroupe les matériaux opaques MegaKit (architecture + accessoires) dans trois Texture2DArray
## (albédo, normales, ORM) et un seul ShaderMaterial. Un bâtiment fusionné devient ainsi une seule
## surface opaque (+ vitres) au lieu d'une surface par matériau : bien moins d'appels de dessin.
## Les PNG sources ne sont pas modifiés ; seules des bandes dérivées sont écrites.
## Usage : godot --headless --path . --script tools/build_material_array.gd
## Puis : godot --headless --path . --import   (importe les bandes en Texture2DArray)

const SRC_DIRS := ["res://assets/architecture/glTF/", "res://assets/props/Exports/glTF/"]
const OUT := "res://assets/architecture/array/"
const ALBEDO_SIZE := 1024
const ORM_SIZE := 512

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var mats := {}   # nom -> StandardMaterial3D (première occurrence)
	for dir in SRC_DIRS:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gltf"):
				continue
			var scene := load(dir + f) as PackedScene
			if scene == null:
				continue
			var n := scene.instantiate()
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var m: Mesh = (mi as MeshInstance3D).mesh
				for s in m.get_surface_count():
					var mat := m.surface_get_material(s) as StandardMaterial3D
					if mat and not mats.has(mat.resource_name) and _eligible(mat):
						mats[mat.resource_name] = mat
			n.free()
	var names := mats.keys()
	names.sort()
	# Les variantes « _Vertex » et « _Wear » partagent la même texture : une seule couche par texture.
	var layers := {}   # clé texture -> index
	var layer_list := []
	var table := {}
	for nm in names:
		var mat: StandardMaterial3D = mats[nm]
		var key := "%s|%s|%s" % [mat.albedo_texture.resource_path, _path(mat.normal_texture), _path(mat.roughness_texture)]
		if not layers.has(key):
			layers[key] = layer_list.size()
			layer_list.append(mat)
		table[nm] = {"layer": layers[key], "vertex_color": mat.vertex_color_use_as_albedo,
			"tint": [mat.albedo_color.r, mat.albedo_color.g, mat.albedo_color.b]}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var n_layers := layer_list.size()
	var alb := Image.create_empty(ALBEDO_SIZE, ALBEDO_SIZE * n_layers, false, Image.FORMAT_RGBA8)
	var nor := Image.create_empty(ALBEDO_SIZE, ALBEDO_SIZE * n_layers, false, Image.FORMAT_RGBA8)
	var orm := Image.create_empty(ORM_SIZE, ORM_SIZE * n_layers, false, Image.FORMAT_RGBA8)
	for i in n_layers:
		var mat: StandardMaterial3D = layer_list[i]
		alb.blit_rect(_img(mat.albedo_texture, ALBEDO_SIZE, Color.WHITE), Rect2i(0, 0, ALBEDO_SIZE, ALBEDO_SIZE), Vector2i(0, i * ALBEDO_SIZE))
		nor.blit_rect(_img(mat.normal_texture if mat.normal_enabled else null, ALBEDO_SIZE, Color(0.5, 0.5, 1.0)), Rect2i(0, 0, ALBEDO_SIZE, ALBEDO_SIZE), Vector2i(0, i * ALBEDO_SIZE))
		orm.blit_rect(_orm(mat), Rect2i(0, 0, ORM_SIZE, ORM_SIZE), Vector2i(0, i * ORM_SIZE))
	alb.save_png(ProjectSettings.globalize_path(OUT + "megakit_albedo.png"))
	nor.save_png(ProjectSettings.globalize_path(OUT + "megakit_normal.png"))
	orm.save_png(ProjectSettings.globalize_path(OUT + "megakit_orm.png"))
	_write_import("megakit_albedo.png", n_layers, false)
	_write_import("megakit_normal.png", n_layers, true)
	_write_import("megakit_orm.png", n_layers, false)
	var meta := {"layers": n_layers, "materials": table,
		"note": "Bandes dérivées des textures MegaKit (CC0) ; reconstruire avec tools/build_material_array.gd"}
	FileAccess.open(ProjectSettings.globalize_path(OUT + "layers.json"), FileAccess.WRITE).store_string(JSON.stringify(meta, "  ") + "\n")
	print("ARRAY couches=%d matériaux=%d" % [n_layers, table.size()])
	for nm in names:
		print("  ", nm, " -> ", table[nm].layer)
	quit(0)

func _eligible(mat: StandardMaterial3D) -> bool:
	return mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_texture != null

func _path(t: Texture2D) -> String:
	return t.resource_path if t else ""

func _img(tex: Texture2D, size: int, fallback: Color) -> Image:
	var img: Image
	if tex and FileAccess.file_exists(tex.resource_path):
		img = Image.load_from_file(ProjectSettings.globalize_path(tex.resource_path))
	if img == null:
		img = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
		img.fill(fallback)
		return img
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != size:
		img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return img

## ORM : R = occlusion, G = rugosité, B = métal (selon les canaux déclarés par le matériau glTF).
func _orm(mat: StandardMaterial3D) -> Image:
	var out := Image.create_empty(ORM_SIZE, ORM_SIZE, false, Image.FORMAT_RGBA8)
	var r_img: Image = _img(mat.roughness_texture, ORM_SIZE, Color(1, 1, 1)) if mat.roughness_texture else null
	var m_img: Image = _img(mat.metallic_texture, ORM_SIZE, Color(0, 0, 0)) if mat.metallic_texture else null
	var a_img: Image = _img(mat.ao_texture, ORM_SIZE, Color(1, 1, 1)) if mat.ao_enabled and mat.ao_texture else null
	for y in ORM_SIZE:
		for x in ORM_SIZE:
			var rough := mat.roughness * (_ch(r_img.get_pixel(x, y), mat.roughness_texture_channel) if r_img else 1.0)
			var metal := mat.metallic * (_ch(m_img.get_pixel(x, y), mat.metallic_texture_channel) if m_img else 1.0)
			var ao := _ch(a_img.get_pixel(x, y), mat.ao_texture_channel) if a_img else 1.0
			out.set_pixel(x, y, Color(ao, rough, metal, 1.0))
	return out

func _ch(c: Color, channel: int) -> float:
	match channel:
		BaseMaterial3D.TEXTURE_CHANNEL_RED: return c.r
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN: return c.g
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE: return c.b
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA: return c.a
		_: return (c.r + c.g + c.b) / 3.0

func _write_import(file: String, n_layers: int, normal: bool) -> void:
	var txt := """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[deps]

source_file="%s"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/channel_pack=%d
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal=1
slices/vertical=%d
""" % [OUT + file, 1 if normal else 0, n_layers]
	FileAccess.open(ProjectSettings.globalize_path(OUT + file + ".import"), FileAccess.WRITE).store_string(txt)
