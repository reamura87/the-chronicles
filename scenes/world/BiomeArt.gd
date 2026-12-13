class_name BiomeArt
extends RefCounted
## Extends PixelArtFactory's built-in ground atlas with tiles for the newer biomes (desert, badlands, tropical forest, rainforest,
## taiga, tundra, snow, mountain rock) and draws a few biome decoration sprites (cactus, dry bush, tundra shrub), without
## changing PixelArtFactory. New atlas rows: 14 desert, 15 badlands, 16 tropical forest, 17 rainforest, 18 taiga, 19 tundra,
## 20 snow, 21 mountain rock (rows 0..13 are PixelArtFactory's own: sea, sand 5, grass 6, forest 7, river 8-11, cliff 13).
##
## Runs as: static helper class, never instanced (the atlas and sprites are cached in static vars).
## Uses: PixelArtFactory (drawing helpers, the base atlas, other sprites).
## Used by: scenes/world/WorldEnvironment.gd (terrain atlas and decoration sprites), scenes/ui/LoadingScreen.gd.
## Add here: ground tiles or decoration sprites for a new biome.
## Not here: base terrain art and most sprites -> PixelArtFactory.gd; which biome is where -> scenes/world/WorldGen.gd.

## Width of the ground atlas in world pixels (multiplied by PixelArtFactory._s texels per pixel when drawn).
const ATLAS_W: int = 512
## Height of the ground atlas in world pixels.
const ATLAS_H: int = 384

## Cached ground atlas, built on first use by create_atlas().
static var _atlas: ImageTexture = null
## Cache of decoration sprites made here: sprite name -> texture.
static var _sprites: Dictionary = {}


## Ground atlas, drawn at PixelArtFactory.ART_SCALE texels per world pixel (meta "art_scale").
static func create_atlas() -> ImageTexture:
	if _atlas == null:
		_atlas = PixelArtFactory._draw_hd(_build_atlas)
	return _atlas


## Builds the full atlas: PixelArtFactory's old atlas (rows 0..13) copied in, then one new row per new biome ground (rows 14..21).
## Each row holds the 15 rounded edge tiles (columns 1..15) and four plain tile variants (columns 16..19).
static func _build_atlas() -> ImageTexture:
	# Texels per world pixel, and the old atlas to extend (-> PixelArtFactory.gd).
	var s: int = PixelArtFactory._s
	var fs: float = float(s)
	var base_tex: ImageTexture = PixelArtFactory.create_environment_atlas()
	var base_img: Image = base_tex.get_image()
	var img: Image = Image.create_empty(ATLAS_W * s, ATLAS_H * s, false, Image.FORMAT_RGBA8)
	img.blit_rect(base_img, Rect2i(0, 0, base_img.get_width(), base_img.get_height()), Vector2i.ZERO)

	# ---- Desert: rippled sand ----
	# Each f_* is a fill function (x, y in texels -> Color) for one biome's ground; _ground_row() makes the tiles from it.
	var f_desert := func(x: int, y: int) -> Color:
		var n: float = PixelArtFactory._hash2d(x, y, 71)
		var rip: float = sin(float(x) / fs * TAU / 16.0 + float(y) / fs * TAU / 8.0)
		var c := Color("#e2c27c")
		if rip > 0.55:
			c = Color("#efd698")
		elif rip < -0.6:
			c = Color("#cfa95f")
		if n < 0.09:
			c = c.darkened(0.09)
		elif n > 0.94:
			c = c.lightened(0.12)
		return c
	_ground_row(img, 14, f_desert, Color("#8f6f35"), Color("#c19a52"), Color("#f4e0a8"), Color(0.25, 0.18, 0.08, 0.30), 71)

	# ---- Badlands: red clay strata ----
	var f_bad := func(x: int, y: int) -> Color:
		var bands: Array[Color] = [
			Color("#b5603a"), Color("#b5603a"), Color("#a4522f"), Color("#cf7d4e"),
			Color("#cf7d4e"), Color("#8e4326"), Color("#b5603a"), Color("#d99063"),
			Color("#a4522f"), Color("#a4522f"), Color("#c26e44"), Color("#c26e44"),
			Color("#8e4326"), Color("#b5603a"), Color("#cf7d4e"), Color("#a4522f")
		]
		var c: Color = bands[(y / s) % 16]
		var n: float = PixelArtFactory._hash2d(x, y, 72)
		if n < 0.10:
			c = c.darkened(0.12)
		elif n > 0.92:
			c = c.lightened(0.10)
		return c
	_ground_row(img, 15, f_bad, Color("#4f2312"), Color("#7e3a20"), Color("#e6a273"), Color(0.20, 0.08, 0.05, 0.32), 72)

	# ---- Tropical forest: lush green floor ----
	var f_jungle := func(x: int, y: int) -> Color:
		var n: float = PixelArtFactory._hash2d(x, y, 73)
		var c := Color("#2c8a3c")
		if n < 0.22:
			c = Color("#1f6b2e")
		elif n > 0.80:
			c = Color("#4fb352")
		elif n > 0.93:
			c = Color("#7fd46a")
		return c
	_ground_row(img, 16, f_jungle, Color("#0f3b1a"), Color("#1d6b2d"), Color("#8fe07a"), Color(0.04, 0.16, 0.06, 0.30), 73)

	# ---- Rainforest: dark damp floor ----
	var f_rain := func(x: int, y: int) -> Color:
		var n: float = PixelArtFactory._hash2d(x, y, 74)
		var c := Color("#1e5a2e")
		if n < 0.26:
			c = Color("#15441f")
		elif n > 0.82:
			c = Color("#2f7a3e")
		elif n > 0.94:
			c = Color("#4f9a55")
		return c
	_ground_row(img, 17, f_rain, Color("#082512"), Color("#12381c"), Color("#5fae62"), Color(0.02, 0.10, 0.05, 0.34), 74)

	# ---- Taiga: pine-needle litter and patches of snow ----
	# High-contrast flecks (snow, needle litter) are picked per world pixel so they read as
	# small clumps; only the subtle shade variation is per texel.
	var f_taiga := func(x: int, y: int) -> Color:
		var n: float = PixelArtFactory._hash2d(x, y, 75)
		var nc: float = PixelArtFactory._hash2d(x / s, y / s, 75)
		var c := Color("#2f4f3a")
		if nc > 0.90:
			c = Color("#dfe9ec") if n > 0.3 else Color("#c4d3d8")
		elif nc > 0.82:
			c = Color("#4a3b2c")
		elif n < 0.20:
			c = Color("#243e2e")
		elif n > 0.75:
			c = Color("#3d6149")
		return c
	_ground_row(img, 18, f_taiga, Color("#141f19"), Color("#2a4535"), Color("#cfe0e6"), Color(0.05, 0.10, 0.12, 0.32), 75)

	# ---- Tundra: frozen moss ----
	var f_tundra := func(x: int, y: int) -> Color:
		var n: float = PixelArtFactory._hash2d(x, y, 76)
		var nc: float = PixelArtFactory._hash2d(x / s, y / s, 76)
		var c := Color("#8c9a86")
		if nc > 0.91:
			c = Color("#dde7ea") if n > 0.3 else Color("#c6d2d4")
		elif n < 0.18:
			c = Color("#6e7b6a")
		elif n > 0.74:
			c = Color("#a8b5a2")
		return c
	_ground_row(img, 19, f_tundra, Color("#4a5446"), Color("#738068"), Color("#e4eef0"), Color(0.10, 0.14, 0.18, 0.30), 76)

	# ---- Snow / polar ice ----
	var f_snow := func(x: int, y: int) -> Color:
		var n: float = PixelArtFactory._hash2d(x, y, 77)
		var c := Color("#eaf2f7")
		if n < 0.20:
			c = Color("#d3e2ec")
		elif n > 0.95:
			c = Color("#ffffff")
		elif n > 0.86:
			c = Color("#f6fafc")
		return c
	_ground_row(img, 20, f_snow, Color("#7f9bb0"), Color("#b6cbda"), Color("#ffffff"), Color(0.20, 0.30, 0.42, 0.30), 77)

	# ---- Mountain rock ----
	var f_rock := func(x: int, y: int) -> Color:
		var n: float = PixelArtFactory._hash2d(x, y, 78)
		var c := Color("#7a7d84")
		if n < 0.20:
			c = Color("#5f6168")
		elif n > 0.86:
			c = Color("#9a9da4")
		elif n > 0.96:
			c = Color("#b8bbc2")
		if ((x / s) * 3 + (y / s) * 5) % 11 == 0 and n > 0.4:
			c = Color("#4b4d54")
		return c
	_ground_row(img, 21, f_rock, Color("#2e3036"), Color("#52555c"), Color("#b2b5bc"), Color(0.08, 0.08, 0.12, 0.34), 78)

	return ImageTexture.create_from_image(img)


## Draws atlas row [param row]: the 15 edge-mask tiles from [param fill_fn] with a three-tone rim ([param rim_dark], [param rim_mid], [param rim_light])
## and ground shadow, then four plain tile variants. [param _seed] is unused.
static func _ground_row(img: Image, row: int, fill_fn: Callable, rim_dark: Color, rim_mid: Color, rim_light: Color, shadow: Color, _seed: int) -> void:
	# One tile per neighbour mask (which of the 4 corners are this ground).
	for mask in range(1, 16):
		PixelArtFactory._draw_dual_rounded_tile(img, mask, row, mask, fill_fn, rim_dark, rim_mid, rim_light, shadow)
	# 4 variants of the full tile (columns 16..19)
	var t: int = 16 * PixelArtFactory._s
	for v in range(4):
		for y in range(t):
			for x in range(t):
				img.set_pixel((16 + v) * t + x, row * t + y, fill_fn.call(x + v * 37, y + v * 53))


## A decoration sprite by name: cactus, dry bush and tundra shrub are drawn here (cached); any other name goes to PixelArtFactory.get_sprite().
## Names are Indonesian ids used by the resource and decoration spawners (WorldEnvironment.gd).
static func sprite(sprite_name: String) -> Texture2D:
	if _sprites.has(sprite_name):
		return _sprites[sprite_name]
	var tex: ImageTexture = null
	match sprite_name:
		"kaktus":
			tex = PixelArtFactory._draw_hd(_kaktus)
		"semak_kering":
			tex = PixelArtFactory._draw_hd(_semak_kering)
		"semak_tundra":
			tex = PixelArtFactory._draw_hd(_semak_tundra)
		_:
			return PixelArtFactory.get_sprite(sprite_name)
	_sprites[sprite_name] = tex
	return tex


## Cactus sprite (36x52): main stem with two arms, spines and a small flower.
static func _kaktus() -> ImageTexture:
	var k: Dictionary = PixelArtFactory._buat_kanvas(36, 52)
	var img: Image = k["img"]
	var dark := Color("#1f4d2b")
	var mid := Color("#2f7a3e")
	var hi := Color("#58b05a")
	PixelArtFactory._oval(img, 18.0, 48.0, 12.0, 3.0, Color(0.15, 0.12, 0.06, 0.30))
	# main stem
	PixelArtFactory._tapered_limb(img, Vector2(18, 48), Vector2(18, 12), 5.2, 4.2, mid, dark, hi)
	PixelArtFactory._oval(img, 18.0, 10.0, 4.2, 3.4, mid)
	PixelArtFactory._oval(img, 17.0, 9.0, 2.4, 1.8, hi)
	# left arm
	PixelArtFactory._tapered_limb(img, Vector2(14, 36), Vector2(7, 35), 3.0, 2.8, mid, dark, hi)
	PixelArtFactory._tapered_limb(img, Vector2(7, 35), Vector2(7, 22), 2.8, 2.6, mid, dark, hi)
	PixelArtFactory._oval(img, 7.0, 21.0, 2.8, 2.4, hi)
	# right arm
	PixelArtFactory._tapered_limb(img, Vector2(22, 30), Vector2(29, 29), 3.0, 2.8, mid, dark, hi)
	PixelArtFactory._tapered_limb(img, Vector2(29, 29), Vector2(29, 17), 2.8, 2.6, mid, dark, hi)
	PixelArtFactory._oval(img, 29.0, 16.0, 2.8, 2.4, hi)
	# spines and flower
	for p in [Vector2(16, 20), Vector2(20, 26), Vector2(16, 32), Vector2(20, 38), Vector2(8, 28), Vector2(28, 22)]:
		PixelArtFactory._set_px(img, int(p.x), int(p.y), Color("#f1f5c8"))
	PixelArtFactory._set_px(img, 18, 5, Color("#f472b6"))
	PixelArtFactory._set_px(img, 19, 5, Color("#fb7185"))
	PixelArtFactory._apply_selout(img)
	return ImageTexture.create_from_image(img)


## Dry bush sprite (40x30) with bare twigs; desert and badlands decoration.
static func _semak_kering() -> ImageTexture:
	var k: Dictionary = PixelArtFactory._buat_kanvas(40, 30)
	var img: Image = k["img"]
	PixelArtFactory._oval(img, 20.0, 26.0, 14.0, 3.0, Color(0.15, 0.10, 0.05, 0.30))
	var pal: Array[Color] = [Color("#3a2a12"), Color("#5e4720"), Color("#8c6f33"), Color("#b8964a"), Color("#dcc27a")]
	PixelArtFactory._rumpun_daun_organik(img, 20.0, 18.0, 13.0, 7.0, pal, 301)
	# dry twigs
	var twig := Color("#4a371a")
	PixelArtFactory._tapered_limb(img, Vector2(20, 25), Vector2(10, 11), 1.2, 0.5, twig, twig, Color("#8c6f33"))
	PixelArtFactory._tapered_limb(img, Vector2(20, 25), Vector2(30, 10), 1.2, 0.5, twig, twig, Color("#8c6f33"))
	PixelArtFactory._tapered_limb(img, Vector2(20, 25), Vector2(20, 7), 1.3, 0.5, twig, twig, Color("#8c6f33"))
	PixelArtFactory._apply_selout(img)
	return ImageTexture.create_from_image(img)


## Snow-capped tundra shrub sprite (40x28).
static func _semak_tundra() -> ImageTexture:
	var k: Dictionary = PixelArtFactory._buat_kanvas(40, 28)
	var img: Image = k["img"]
	PixelArtFactory._oval(img, 20.0, 24.0, 14.0, 3.0, Color(0.10, 0.14, 0.18, 0.30))
	var pal: Array[Color] = [Color("#2e3f35"), Color("#46604f"), Color("#6b8670"), Color("#93ad98"), Color("#c3d6c6")]
	PixelArtFactory._rumpun_daun_organik(img, 20.0, 17.0, 13.0, 6.5, pal, 311)
	# snow cap on the bush
	PixelArtFactory._oval(img, 18.0, 11.0, 8.0, 2.6, Color("#e8f1f5"))
	PixelArtFactory._oval(img, 25.0, 13.0, 5.0, 1.8, Color("#f6fafc"))
	PixelArtFactory._apply_selout(img)
	return ImageTexture.create_from_image(img)
