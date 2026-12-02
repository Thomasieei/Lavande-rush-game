class_name IconAtlas
extends RefCounted
## Atlas d'icônes de l'interface : toutes les icônes du HUD (SVG des commandes, compétences,
## objets rapides) sont copiées une fois dans une seule texture. Les dessins qui les utilisent
## partagent donc la même texture et le moteur les regroupe en un seul appel de dessin
## (au lieu d'un appel par icône). Cellules de 128 px, 8 × 8.

const CELL := 128
const GRID := 8

static var _image: Image
static var _texture: ImageTexture
static var _regions := {}   # chemin -> Rect2

static func get_icon(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _regions.has(path):
		return _make(path)
	var src := load(path) as Texture2D
	if src == null:
		return null
	var img := src.get_image()
	if img == null:
		return src
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
	return _add(path, img, src)

## Disque plein blanc (fond de bouton, teinté au dessin) et anneau blanc (bordure).
static func disc() -> Texture2D:
	if not _regions.has("#disc"):
		_add("#disc", _ring_image(0.0, 63.0), null)
	return _make("#disc")

static func ring(width_px: float) -> Texture2D:
	var key := "#ring%d" % int(width_px * 10.0)
	if not _regions.has(key):
		_add(key, _ring_image(63.0 - width_px, 63.0), null)
	return _make(key)

static func _ring_image(inner: float, outer: float) -> Image:
	var img := Image.create(CELL, CELL, false, Image.FORMAT_RGBA8)
	var c := Vector2(CELL, CELL) * 0.5
	for y in CELL:
		for x in CELL:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var a := clampf(outer - d + 0.5, 0.0, 1.0)
			if inner > 0.0:
				a *= clampf(d - inner + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return img

static func _add(key: String, img: Image, fallback: Texture2D) -> Texture2D:
	if _image == null:
		_image = Image.create(CELL * GRID, CELL * GRID, false, Image.FORMAT_RGBA8)
	var i := _regions.size()
	if i >= GRID * GRID:
		return fallback
	var cell := Vector2i(i % GRID, i / GRID) * CELL
	_image.blit_rect(img, Rect2i(0, 0, CELL, CELL), cell)
	_regions[key] = Rect2(Vector2(cell) + Vector2(1, 1), Vector2(CELL - 2, CELL - 2))
	if _texture == null:
		_texture = ImageTexture.create_from_image(_image)
	else:
		_texture.update(_image)
	return _make(key)

static func _make(path: String) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = _texture
	at.region = _regions[path]
	return at

## Taille d'origine de l'icône (certaines illustrations sont dessinées plus petites dans leur cadre).
static func source_width(path: String) -> int:
	var src := load(path) as Texture2D
	return src.get_width() if src else CELL

## Remplace (ou crée) une cellule à partir d'une image (portrait rendu, par exemple).
static func put(key: String, img: Image) -> Texture2D:
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != CELL or img.get_height() != CELL:
		img.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
	if not _regions.has(key):
		return _add(key, img, null)
	var r: Rect2 = _regions[key]
	_image.blit_rect(img, Rect2i(0, 0, CELL, CELL), Vector2i(r.position) - Vector2i(1, 1))
	_texture.update(_image)
	return _make(key)

## Petit carré blanc opaque (centre du disque) : rectangles pleins teintés dans le même lot
## que les icônes.
static func white() -> Texture2D:
	disc()
	var at := AtlasTexture.new()
	at.atlas = _texture
	var r: Rect2 = _regions["#disc"]
	at.region = Rect2(r.get_center() - Vector2(4, 4), Vector2(8, 8))
	return at
