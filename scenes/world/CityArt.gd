class_name CityArt
extends RefCounted
## Pixel art of the town eras (Axial, Classical, Medieval): market, statue, academy,
## town house, barracks, university, half-timbered house, and the paved plaza. Painted
## texel by texel at ART texels per world pixel, lit from the upper left (shadows fall
## down-right), with hue-shifted material ramps, and cached by id and variant.
##
## Every building texture's bottom edge sits a little below its anchor (Building._fit_art
## from_bottom); its ground line is GROUND_PAD world pixels above the bottom.
##
## Runs as: static helper class, never instanced.
## Uses: Image / ImageTexture / FastNoiseLite only (no game scripts).
## Used by: Building.gd (building and statue textures, ground line via GROUND_PAD and CityArt
##          sizes via FOOT / SHAPE), VillageDiplomacyManager.gd (plaza texture, FOOT),
##          GameManager.gd (FOOT["patung"]), PixelArtFactory.gd (coin icon, building ids).
## Add here: a new town building or prop (add its id to IDS, FOOT and SHAPE, a recipe function
##           and a match arm in [method building]), new material ramps, new drawing helpers.
## Not here: the buildings of the early eras and village houses -> PixelArtFactory.gd;
##           placing buildings in the world -> Building.gd / the world scenes; the title
##           backdrop -> scenes/ui/TitleArt.gd.

## Texels per world pixel.
const ART: int = 2
## Bump when the art changes.
const VERSION: int = 1
## World pixels between a building's ground line and the bottom of its texture.
const GROUND_PAD: int = 8
## 4x4 Bayer matrix (0..15) for ordered dithering between tones.
const BAYER: Array[float] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
## Direction the light comes from (upper left, a little in front); shadows fall down and right.
const LIGHT := Vector3(-0.55, -0.62, 0.56)

# Material ramps, dark to light: darks toward purple/blue, lights toward warm yellow.
## Material ramp: grey stone.
const STONE: Array[Color] = [Color("#2f2838"), Color("#4b4252"), Color("#6c6270"), Color("#8f8589"), Color("#b3a99f"), Color("#d6ccbb"), Color("#eee5d2")]
## Material ramp: dark granite.
const GRANITE: Array[Color] = [Color("#272431"), Color("#3e3a49"), Color("#585461"), Color("#757181"), Color("#97929d"), Color("#bdb6b9")]
## Material ramp: pale marble.
const MARBLE: Array[Color] = [Color("#4f4a63"), Color("#7d7891"), Color("#a7a3b5"), Color("#cdcad3"), Color("#e9e6e6"), Color("#fbf8ef")]
## Material ramp: terracotta roof tile.
const TERRA: Array[Color] = [Color("#371521"), Color("#622327"), Color("#93362b"), Color("#c25430"), Color("#e07a42"), Color("#f4a865")]
## Material ramp: teal glazed tile.
const TEAL: Array[Color] = [Color("#10243a"), Color("#173f55"), Color("#226478"), Color("#318c98"), Color("#55b4b0"), Color("#9ddccb")]
## Material ramp: wood.
const WOOD: Array[Color] = [Color("#22141c"), Color("#3f2725"), Color("#613d2e"), Color("#87583a"), Color("#ad7c4c"), Color("#d2a466")]
## Material ramp: plaster walls.
const PLASTER: Array[Color] = [Color("#5f5468"), Color("#8f8189"), Color("#b9aba3"), Color("#dbcdb9"), Color("#f2e7d0"), Color("#fff8e4")]
## Material ramp: red cloth.
const CLOTH_RED: Array[Color] = [Color("#3e0f22"), Color("#6f1a2b"), Color("#a32a32"), Color("#cf4a3c"), Color("#ec7b56"), Color("#fbb07c")]
## Material ramp: cream cloth.
const CLOTH_CREAM: Array[Color] = [Color("#6c5a4e"), Color("#a3907a"), Color("#cfbd9c"), Color("#ecdfbf"), Color("#fdf5df")]
## Material ramp: blue cloth.
const CLOTH_BLUE: Array[Color] = [Color("#121d45"), Color("#1c3472"), Color("#2a55a2"), Color("#4380c8"), Color("#79b2e2"), Color("#b8e0f2")]
## Material ramp: green cloth.
const CLOTH_GREEN: Array[Color] = [Color("#12302a"), Color("#1c4c35"), Color("#2c6e40"), Color("#4a9450"), Color("#7dbd68"), Color("#bfe28f")]
## Material ramp: gold.
const GOLD: Array[Color] = [Color("#4a2c12"), Color("#82541a"), Color("#b8851f"), Color("#e0b53a"), Color("#f7e07a"), Color("#fffbd0")]
## Material ramp: weathered bronze.
const BRONZE: Array[Color] = [Color("#16302e"), Color("#22504a"), Color("#33756a"), Color("#4f9a86"), Color("#7fc0a4"), Color("#c4e8cf")]
## Material ramp: iron.
const IRON: Array[Color] = [Color("#1d1e28"), Color("#363a48"), Color("#555d6e"), Color("#7f8a9b"), Color("#b4bfcd"), Color("#e6edf3")]
## Material ramp: foliage.
const LEAF: Array[Color] = [Color("#142a22"), Color("#1f4228"), Color("#2f5f2e"), Color("#4a8236"), Color("#73a845"), Color("#a8cf62")]
## Material ramp: window glass.
const GLASS: Array[Color] = [Color("#141a33"), Color("#1d2b4d"), Color("#2c4570"), Color("#4a6e9a"), Color("#8fb4cf")]
## Material ramp: lit windows and fire glow.
const GLOW: Array[Color] = [Color("#5a2a16"), Color("#a3541c"), Color("#e09a34"), Color("#f7cf63"), Color("#fff2b0")]
## Colour of cast and contact shadows (translucent).
const SHADOW := Color(0.09, 0.06, 0.15, 0.34)
## Dark outline colour mixed into edges.
const INK := Color("#1a1024")

## World-pixel footprint of each building around its anchor (front middle, on the ground).
const FOOT: Dictionary = {
	"pasar": Rect2(-104, -46, 208, 50),
	"patung": Rect2(-26, -22, 52, 26),
	"akademi": Rect2(-116, -74, 232, 78),
	"rumah_kota": Rect2(-82, -72, 164, 76),
	"barak": Rect2(-108, -62, 216, 66),
	"universitas": Rect2(-140, -96, 280, 100),
	"rumah_tingkat": Rect2(-74, -68, 148, 72),
}
## Collision box (world px) of each building, centred a little above the anchor.
const SHAPE: Dictionary = {
	"pasar": Vector2(196, 30),
	"patung": Vector2(40, 18),
	"akademi": Vector2(222, 46),
	"rumah_kota": Vector2(154, 44),
	"barak": Vector2(204, 40),
	"universitas": Vector2(264, 58),
	"rumah_tingkat": Vector2(140, 42),
}
## Ids painted here.
const IDS: Array[String] = ["pasar", "patung", "akademi", "rumah_kota", "barak", "universitas", "rumah_tingkat"]
## Statue variants: pose (0 orator, 1 warrior, 2 bearer) x material (marble, bronze).
const STATUE_VARIANTS: int = 6

## Built textures by key (version, id, variant); filled on first request.
static var _cache: Dictionary = {}
## Shared simplex noise (seed 9137) used by [method _nz]; created on first use.
static var _noise: FastNoiseLite = null


## The texture of town building [param id] (one of IDS); [param variant] picks a statue.
static func building(id: String, variant: int = 0) -> ImageTexture:
	# cached by version, id and variant
	var key: String = "b%d|%s|%d" % [VERSION, id, variant]
	if not _cache.has(key):
		var img: Image
		# -> one recipe function per building id (below); unknown ids give a tiny blank canvas
		match id:
			"pasar": img = _pasar()
			"patung": img = _patung(posmod(variant, STATUE_VARIANTS))
			"akademi": img = _akademi()
			"rumah_kota": img = _rumah_kota()
			"barak": img = _barak()
			"universitas": img = _universitas()
			"rumah_tingkat": img = _rumah_tingkat()
			_: img = _canvas(8, 8)
		_cache[key] = _tex(img)
	return _cache[key]


## A town plaza laid in stone setts: an oval of rings round a rosette, kerbed, 260x196 world
## pixels; [param variant] 0..3 shifts the stone and the wear.
static func plaza(variant: int) -> ImageTexture:
	# cached by version and variant
	var key: String = "plaza%d|%d" % [VERSION, variant]
	if not _cache.has(key):
		_cache[key] = _tex(_plaza(variant))
	return _cache[key]


## A coin stack icon (16x16 world px) for the HUD.
static func coin_icon() -> ImageTexture:
	# cached by version
	var key: String = "koin%d" % VERSION
	if not _cache.has(key):
		var img := _canvas(16, 16)
		# three stacked gold coins, then the front coin face and an outline
		for i in 3:
			var cy: int = 24 - i * 5
			_disc(img, 13.0 + float(i % 2), float(cy), 9.0, 4.0, GOLD, 0.25)
			for x in range(5, 23):
				_put(img, x, cy + 1, GOLD[1] if x > 18 else GOLD[2])
		_disc(img, 20.0, 12.0, 8.0, 8.0, GOLD, 0.5)
		_disc(img, 20.0, 12.0, 4.6, 4.6, GOLD, 0.35)
		_rect(img, 19, 10, 3, 4, GOLD[1])
		_put(img, 17, 8, GOLD[5])
		_outline(img)
		_cache[key] = _tex(img)
	return _cache[key]


# ============================================================ building recipes
# Coordinates below are texels (world px x ART). G = ground line.

## A market: three stalls under striped awnings (produce, pottery, cloth), with crates,
## sacks and barrels round them.
static func _pasar() -> Image:
	# canvas size in world px (times ART texels); g is the ground line
	var img := _canvas(216, 140)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	_ground_shadow(img, w / 2 + 6, g + 2, 206, 22)
	# a worn earthen floor under the stalls
	_ellipse_fill(img, float(w / 2), float(g - 30), 204.0, 44.0, func(x: int, y: int) -> Color:
		var t: float = 0.42 + 0.18 * _nz(x * 0.7, y * 0.7) - 0.1 * float(y - (g - 74)) / 88.0
		return _ramp(WOOD, t + 0.22, x, y))
	var stalls: Array = [[24, CLOTH_RED, 0], [160, CLOTH_BLUE, 1], [296, CLOTH_GREEN, 2]]
	for st in stalls:
		_stall(img, int(st[0]), g, st[1], int(st[2]))
	# sacks, crates and barrels between and round the stalls
	_sack(img, 140, g - 6, 0)
	_sack(img, 150, g + 2, 1)
	_crate(img, 274, g - 22, 24, 20)
	_crate(img, 280, g - 4, 22, 18)
	_barrel(img, 12, g - 4)
	_barrel(img, 412, g - 2)
	_amphora(img, 428, g - 30)
	_outline(img)
	return img


## Draws one market stall at [param x0] on ground line [param g]: posts, awning in [param cloth], and goods type [param goods] (0 produce, 1 pottery, 2 cloth).
static func _stall(img: Image, x0: int, g: int, cloth: Array[Color], goods: int) -> void:
	# stall width in texels
	var sw: int = 116
	# back posts and a back cloth in shade
	for px in [x0 + 6, x0 + sw - 12]:
		_post(img, px, g - 118, g - 26, 6)
	_rect_shaded(img, x0 + 12, g - 104, sw - 24, 44, WOOD, 0.22, 0.06)
	# goods on the back shelf
	for i in 6:
		var gx: int = x0 + 20 + i * 15
		match goods:
			0: _basket(img, gx, g - 68, [CLOTH_RED, LEAF, GOLD][i % 3])
			1: _amphora(img, gx + 4, g - 66)
			2: _cloth_bolt(img, gx, g - 82, [CLOTH_RED, CLOTH_BLUE, GOLD, CLOTH_GREEN, CLOTH_CREAM, CLOTH_RED][i])
	# the counter: planks, lit top edge
	_planks(img, x0, g - 46, sw, 42, false, x0)
	_rect(img, x0 - 2, g - 50, sw + 4, 6, WOOD[4])
	_rect(img, x0 - 2, g - 50, sw + 4, 1, WOOD[5])
	_rect(img, x0 - 2, g - 45, sw + 4, 1, WOOD[1])
	_rect(img, x0, g - 4, sw, 4, WOOD[0])
	# goods on the counter
	for i in 5:
		var cx: int = x0 + 12 + i * 21
		match goods:
			0: _produce_pile(img, cx, g - 52, i)
			1: _bowl(img, cx + 4, g - 52, i)
			2: _folded_cloth(img, cx, g - 52, [CLOTH_BLUE, CLOTH_CREAM, CLOTH_RED, GOLD, CLOTH_GREEN][i])
	# front posts
	for px in [x0 - 2, x0 + sw - 4]:
		_post(img, px, g - 112, g - 2, 6)
	# the awning: slopes down toward the viewer, striped, with a scalloped hem
	_awning(img, x0 - 10, g - 140, sw + 20, 40, cloth)
	# a hanging lantern
	_rect(img, x0 + sw / 2, g - 100, 1, 8, IRON[1])
	_disc(img, float(x0 + sw / 2), float(g - 88), 3.5, 4.5, GLOW, 0.6)


## A statue on a stepped plinth. Pose: 0 an orator with raised hand, 1 a warrior with spear
## and shield, 2 a robed bearer holding a bowl; variants 3..5 are the same cast in bronze.
static func _patung(variant: int) -> Image:
	var img := _canvas(64, 116)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	var cx: int = w / 2
	_ground_shadow(img, cx + 8, g + 2, 56, 12)
	# plinth: base slab, die with a bronze plaque, and a cap
	_ashlar(img, cx - 48, g - 18, 96, 18, GRANITE, 24, 9, 0.45, 3)
	_rect(img, cx - 48, g - 18, 96, 2, GRANITE[5])
	_ashlar(img, cx - 36, g - 70, 72, 52, GRANITE, 18, 13, 0.5, 4)
	_rect_shaded(img, cx - 20, g - 56, 40, 22, BRONZE, 0.42, 0.04)
	for i in 4:
		_rect(img, cx - 15 + (i % 2) * 2, g - 51 + i * 5, 26 - (i % 2) * 6, 1, BRONZE[1])
	_rect(img, cx - 42, g - 78, 84, 8, GRANITE[4])
	_rect(img, cx - 42, g - 78, 84, 2, GRANITE[5])
	_rect(img, cx - 42, g - 71, 84, 1, GRANITE[1])
	# small shrubs at the foot
	_shrub(img, cx - 52, g - 4, 10)
	_shrub(img, cx + 50, g - 2, 9)
	var mat: Array[Color] = BRONZE if variant >= 3 else MARBLE
	_figure(img, cx, g - 78, variant % 3, mat)
	_outline(img)
	return img


## A school of philosophers: a colonnade on three steps under a pediment with a carved
## frieze, terracotta roof behind, a dark hall with scrolls beyond the columns.
static func _akademi() -> Image:
	var img := _canvas(240, 182)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	_ground_shadow(img, w / 2 + 10, g + 2, 236, 22)
	var x0: int = 24
	var x1: int = w - 24
	# roof planes seen from above, behind the pediment
	var apex: Vector2 = Vector2(w / 2, g - 290)
	_quad(img, Vector2(x0 - 6, g - 206), apex, apex + Vector2(0, -42), Vector2(x0 - 6, g - 248), func(x: int, y: int, u: float, v: float) -> Color:
		return _tile_shade(x, y, g - 290, 0.62 - 0.1 * u))
	_quad(img, apex, Vector2(x1 + 6, g - 206), Vector2(x1 + 6, g - 248), apex + Vector2(0, -42), func(x: int, y: int, u: float, v: float) -> Color:
		return _tile_shade(x, y, g - 290, 0.44 - 0.08 * u))
	# the hall wall behind the colonnade, in the portico's shade
	_ashlar(img, x0 + 10, g - 176, x1 - x0 - 20, 152, STONE, 30, 12, 0.3, 7)
	_gradient_dark(img, x0 + 10, g - 176, x1 - x0 - 20, 40, 0.35)
	# doorway with scroll shelves inside
	var dx: int = w / 2 - 26
	_rect(img, dx - 4, g - 124, 60, 100, STONE[5])
	_rect(img, dx, g - 120, 52, 96, INK)
	for sy in [g - 104, g - 80, g - 56]:
		_rect(img, dx + 4, sy, 44, 3, WOOD[2])
		for i in 7:
			_disc(img, float(dx + 8 + i * 6), float(sy - 4), 2.6, 3.2, CLOTH_CREAM, 0.45)
	# niches with busts either side
	for nx in [x0 + 86, x1 - 86]:
		_rect(img, nx - 14, g - 140, 28, 56, STONE[0])
		_disc(img, float(nx), float(g - 140), 14.0, 10.0, [STONE[0], STONE[0]] as Array[Color], 0.0, true)
		_bust(img, nx, g - 92)
	# steps
	for i in 3:
		var sy2: int = g - 8 - i * 8
		_rect_shaded(img, x0 - 12 + i * 8, sy2, x1 - x0 + 24 - i * 16, 8, MARBLE, 0.55 - 0.05 * i, 0.04)
		_rect(img, x0 - 12 + i * 8, sy2, x1 - x0 + 24 - i * 16, 1, MARBLE[5])
		_rect(img, x0 - 12 + i * 8, sy2 + 7, x1 - x0 + 24 - i * 16, 1, MARBLE[1])
	# columns
	var cols: int = 7
	for i in cols:
		var ccx: int = x0 + 8 + int(float(i) * float(x1 - x0 - 16) / float(cols - 1))
		_column(img, ccx, g - 184, g - 24, 22, MARBLE)
	# entablature: architrave, triglyph frieze, cornice
	_rect_shaded(img, x0 - 8, g - 204, x1 - x0 + 16, 20, MARBLE, 0.62, 0.04)
	_rect(img, x0 - 8, g - 186, x1 - x0 + 16, 2, MARBLE[1])
	_rect_shaded(img, x0 - 8, g - 222, x1 - x0 + 16, 18, MARBLE, 0.55, 0.04)
	var tx: int = x0 - 4
	while tx < x1:
		_rect(img, tx, g - 220, 10, 14, MARBLE[2])
		_rect(img, tx + 3, g - 220, 1, 14, MARBLE[0])
		_rect(img, tx + 6, g - 220, 1, 14, MARBLE[0])
		tx += 26
	_rect(img, x0 - 14, g - 230, x1 - x0 + 28, 8, MARBLE[5])
	_rect(img, x0 - 14, g - 223, x1 - x0 + 28, 1, MARBLE[1])
	# pediment: recessed tympanum with a carved procession, raking cornices
	var lt := Vector2(x0 - 14, g - 230)
	var rt := Vector2(x1 + 14, g - 230)
	_tri(img, lt, apex + Vector2(0, 4), rt, func(x: int, y: int) -> Color:
		return _ramp(MARBLE, 0.36 + 0.1 * _nz(x, y), x, y))
	for i in 9:
		var fx: int = w / 2 - 128 + i * 32
		var depth: float = 1.0 - absf(float(fx - w / 2)) / 150.0
		_relief_figure(img, fx, g - 236, int(8.0 + 28.0 * depth))
	_rake(img, lt, apex, MARBLE, true)
	_rake(img, apex, rt, MARBLE, false)
	# acroteria
	_disc(img, apex.x, apex.y - 6, 7.0, 7.0, GOLD, 0.55)
	_disc(img, lt.x + 6, lt.y - 6, 5.0, 5.0, GOLD, 0.5)
	_disc(img, rt.x - 6, rt.y - 6, 5.0, 5.0, GOLD, 0.45)
	# a brazier on the steps and potted olives at the ends
	_brazier(img, x0 + 40, g - 26)
	_olive_pot(img, x0 - 18, g)
	_olive_pot(img, x1 + 18, g)
	_outline(img)
	return img


## A Classical town house: ashlar ground floor with an arched door, plastered upper floor
## with shuttered windows and flower boxes, a hipped terracotta roof and a chimney.
static func _rumah_kota() -> Image:
	var img := _canvas(176, 182)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	_ground_shadow(img, w / 2 + 10, g + 2, 166, 20)
	var x0: int = 30
	var x1: int = w - 30
	# ground floor
	_ashlar(img, x0, g - 98, x1 - x0, 98, STONE, 26, 12, 0.5, 11)
	# upper floor plaster with stone quoins
	_plaster(img, x0, g - 184, x1 - x0, 86, PLASTER, 12)
	for qy in range(g - 184, g - 98, 12):
		var long: bool = ((qy - (g - 184)) / 12) % 2 == 0
		_rect_shaded(img, x0, qy, 18 if long else 12, 11, STONE, 0.62, 0.03)
		_rect_shaded(img, x1 - (18 if long else 12), qy, 18 if long else 12, 11, STONE, 0.48, 0.03)
	# string course between the floors
	_rect_shaded(img, x0 - 6, g - 104, x1 - x0 + 12, 8, STONE, 0.66, 0.03)
	_rect(img, x0 - 6, g - 104, x1 - x0 + 12, 1, STONE[6])
	_rect(img, x0 - 6, g - 97, x1 - x0 + 12, 1, STONE[1])
	# the arched door with voussoirs and two steps
	var dcx: int = w / 2
	_arch_door(img, dcx, g, 36, 70)
	_rect_shaded(img, dcx - 30, g - 4, 60, 6, STONE, 0.6, 0.03)
	_rect(img, dcx - 30, g - 4, 60, 1, STONE[6])
	# ground floor windows with iron grilles
	for wx in [x0 + 26, x1 - 26 - 36]:
		_window(img, wx, g - 78, 36, 38, false, WOOD)
		for gx in range(wx + 6, wx + 34, 7):
			_rect(img, gx, g - 76, 1, 34, IRON[1])
	# upper floor: shuttered windows with flower boxes, a balcony over the door
	for wx in [x0 + 22, x1 - 22 - 30]:
		_window(img, wx, g - 166, 30, 40, true, CLOTH_GREEN)
		_flower_box(img, wx - 4, g - 124, 38)
	_window(img, dcx - 16, g - 170, 32, 48, true, CLOTH_GREEN)
	_balcony(img, dcx - 26, g - 124, 52)
	# hipped roof
	var eave: int = g - 184
	var ridge: int = g - 268
	_trap(img, ridge, eave, x0 + 42, x1 - 42, x0 - 16, x1 + 16, func(x: int, y: int, u: float, v: float) -> Color:
		return _tile_shade(x, y, ridge, 0.62 - 0.16 * u + 0.04 * v))
	# hips: the left one in sun, the right in shade
	_hip_edge(img, Vector2(x0 + 42, ridge), Vector2(x0 - 16, eave), TERRA, true)
	_hip_edge(img, Vector2(x1 - 42, ridge), Vector2(x1 + 16, eave), TERRA, false)
	_rect(img, x0 + 40, ridge - 3, x1 - x0 - 80, 5, TERRA[1])
	_rect(img, x0 + 40, ridge - 3, x1 - x0 - 80, 1, TERRA[5])
	_rect(img, x0 - 16, eave, x1 - x0 + 32, 3, TERRA[0])
	_gradient_dark(img, x0, eave + 3, x1 - x0, 10, 0.4)
	# chimney
	_ashlar(img, x1 - 70, ridge - 30, 18, 46, STONE, 9, 6, 0.5, 13)
	_rect(img, x1 - 73, ridge - 34, 24, 5, STONE[2])
	_rect(img, x1 - 73, ridge - 34, 24, 1, STONE[5])
	# a barrel and potted plants by the door
	_barrel(img, x0 - 10, g + 2)
	_shrub(img, dcx - 40, g - 2, 9)
	_shrub(img, dcx + 40, g - 2, 9)
	_wall_lamp(img, dcx + 30, g - 86)
	_outline(img)
	return img


## Barracks: a long stone hall under a terracotta roof, a banded gate between banners,
## shields along the wall, a spear rack and a straw training dummy.
static func _barak() -> Image:
	var img := _canvas(224, 158)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	_ground_shadow(img, w / 2 + 10, g + 2, 218, 20)
	var x0: int = 36
	var x1: int = w - 36
	_ashlar(img, x0, g - 116, x1 - x0, 116, GRANITE, 28, 13, 0.52, 21)
	# a darker plinth course
	_ashlar(img, x0 - 4, g - 22, x1 - x0 + 8, 22, GRANITE, 32, 11, 0.32, 22)
	# roof
	var eave: int = g - 116
	var ridge: int = g - 204
	_trap(img, ridge, eave, x0 + 20, x1 - 20, x0 - 14, x1 + 14, func(x: int, y: int, u: float, v: float) -> Color:
		return _tile_shade(x, y, ridge, 0.6 - 0.14 * u))
	_rect(img, x0 + 18, ridge - 3, x1 - x0 - 36, 5, TERRA[1])
	_rect(img, x0 + 18, ridge - 3, x1 - x0 - 36, 1, TERRA[5])
	_hip_edge(img, Vector2(x0 + 20, ridge), Vector2(x0 - 14, eave), TERRA, true)
	_hip_edge(img, Vector2(x1 - 20, ridge), Vector2(x1 + 14, eave), TERRA, false)
	_rect(img, x0 - 14, eave, x1 - x0 + 28, 3, TERRA[0])
	_gradient_dark(img, x0, eave + 3, x1 - x0, 10, 0.4)
	# gate
	var gcx: int = w / 2
	_rect_shaded(img, gcx - 34, g - 96, 68, 96, GRANITE, 0.66, 0.03)
	_disc(img, float(gcx), float(g - 96), 34.0, 22.0, GRANITE, 0.66, true)
	_planks(img, gcx - 26, g - 82, 52, 82, true, 23)
	_disc(img, float(gcx), float(g - 82), 26.0, 16.0, WOOD, 0.4, true)
	for by in [g - 66, g - 30]:
		_rect_shaded(img, gcx - 26, by, 52, 4, IRON, 0.45, 0.02)
		for bx in range(gcx - 22, gcx + 24, 9):
			_put(img, bx, by + 1, IRON[5])
	_rect(img, gcx, g - 92, 1, 92, WOOD[0])
	_disc(img, float(gcx - 6), float(g - 44), 2.5, 2.5, IRON, 0.6)
	_disc(img, float(gcx + 6), float(g - 44), 2.5, 2.5, IRON, 0.6)
	# arrow slits and round shields along the wall
	for i in 4:
		var sx: int = [x0 + 26, x0 + 92, x1 - 92, x1 - 26][i]
		_rect(img, sx - 2, g - 100, 5, 26, INK)
		_rect(img, sx - 3, g - 102, 7, 2, GRANITE[5])
		_shield(img, sx, g - 52, [CLOTH_RED, CLOTH_BLUE, CLOTH_RED, CLOTH_BLUE][i])
	# banners either side of the gate
	for bx2 in [gcx - 52, gcx + 46]:
		_banner(img, bx2, g - 112, CLOTH_RED)
	# a spear rack on the left, a training dummy on the right
	_spear_rack(img, x0 - 30, g + 2)
	_dummy(img, x1 + 24, g + 2)
	_crate(img, x1 - 4, g - 14, 22, 18)
	_outline(img)
	return img


## A university: a pale stone hall with a tall pointed window over its portal, a clock tower
## under a teal spire, two wings with arched windows and teal roofs, corner turrets.
static func _universitas() -> Image:
	var img := _canvas(288, 264)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	var cx: int = w / 2
	_ground_shadow(img, cx + 12, g + 2, 284, 24)
	# wings
	for side in [-1, 1]:
		var wx0: int = 24 if side < 0 else cx + 100
		var wx1: int = cx - 100 if side < 0 else w - 24
		var weave: int = g - 200
		var wridge: int = g - 268
		_trap(img, wridge, weave, wx0 + 22, wx1 - 22, wx0 - 10, wx1 + 10, func(x: int, y: int, u: float, v: float) -> Color:
			return _slate_shade(x, y, wridge, 0.62 - 0.18 * u))
		_hip_edge(img, Vector2(wx0 + 22, wridge), Vector2(wx0 - 10, weave), TEAL, true)
		_hip_edge(img, Vector2(wx1 - 22, wridge), Vector2(wx1 + 10, weave), TEAL, false)
		_rect(img, wx0 + 20, wridge - 3, wx1 - wx0 - 40, 5, TEAL[1])
		_rect(img, wx0 + 20, wridge - 3, wx1 - wx0 - 40, 1, TEAL[5])
		_ashlar(img, wx0, weave, wx1 - wx0, g - weave, STONE, 24, 12, 0.6 if side < 0 else 0.5, 31 + side)
		_rect(img, wx0 - 10, weave, wx1 - wx0 + 20, 3, TEAL[0])
		_gradient_dark(img, wx0, weave + 3, wx1 - wx0, 10, 0.38)
		for row in 2:
			for i in 3:
				var ax: int = wx0 + 18 + i * ((wx1 - wx0 - 36) / 3) + 4
				_arched_window(img, ax, weave + 22 + row * 84, 22, 50, GLASS)
		_rect_shaded(img, wx0 - 4, g - 112, wx1 - wx0 + 8, 6, STONE, 0.7, 0.02)
	# corner turrets
	for tcx in [22, w - 22]:
		_turret(img, tcx, g, 30, 196)
	# central hall
	var hx0: int = cx - 104
	var hx1: int = cx + 104
	var heave: int = g - 262
	var hridge: int = g - 318
	_trap(img, hridge, heave, hx0 + 20, hx1 - 20, hx0 - 10, hx1 + 10, func(x: int, y: int, u: float, v: float) -> Color:
		return _slate_shade(x, y, hridge, 0.6 - 0.16 * u))
	_ashlar(img, hx0, heave, hx1 - hx0, g - heave, STONE, 26, 13, 0.62, 41)
	_rect(img, hx0 - 10, heave, hx1 - hx0 + 20, 3, TEAL[0])
	_gradient_dark(img, hx0, heave + 3, hx1 - hx0, 10, 0.36)
	# buttresses
	for bx in [hx0, hx0 + 52, hx1 - 64, hx1 - 12]:
		_rect_shaded(img, bx, heave + 20, 12, g - heave - 20, STONE, 0.72, 0.03)
		_rect(img, bx, heave + 20, 12, 2, STONE[6])
	# great pointed window
	_gothic_window(img, cx, heave + 30, 64, 128)
	# portal with stairs
	_rect_shaded(img, cx - 40, g - 92, 80, 92, STONE, 0.74, 0.03)
	_pointed_arch(img, cx, g - 92, 40, 30, STONE, 0.74)
	_rect(img, cx - 28, g - 84, 56, 84, INK)
	_pointed_arch(img, cx, g - 84, 28, 22, [INK, INK, INK, INK] as Array[Color], 0.5)
	_planks(img, cx - 24, g - 70, 48, 70, true, 43)
	_rect(img, cx, g - 70, 1, 70, WOOD[0])
	for i in 3:
		var sy: int = g - 6 + i * 4 - 8
		_rect_shaded(img, cx - 52 - i * 6, sy + 8, 104 + i * 12, 5, STONE, 0.68, 0.02)
		_rect(img, cx - 52 - i * 6, sy + 8, 104 + i * 12, 1, STONE[6])
	for bnx in [cx - 66, cx + 58]:
		_banner(img, bnx, g - 150, CLOTH_BLUE)
	# clock tower and spire
	var tx0: int = cx - 40
	var tx1: int = cx + 40
	var ttop: int = g - 406
	_ashlar(img, tx0, ttop, tx1 - tx0, heave - ttop + 40, STONE, 20, 12, 0.66, 47)
	_rect_shaded(img, tx0 - 6, ttop, tx1 - tx0 + 12, 8, STONE, 0.74, 0.02)
	_rect(img, tx0 - 6, ttop, tx1 - tx0 + 12, 1, STONE[6])
	_clock(img, cx, ttop + 46, 26)
	_arched_window(img, cx - 9, ttop + 82, 18, 30, GLASS)
	_spire(img, cx, ttop, 58, 124)
	_outline(img)
	return img


## A Medieval half-timbered house: a stone shop floor with a striped awning, two jettied
## floors of timber frame and white plaster, a steep tiled roof with a dormer, and a sign.
static func _rumah_tingkat() -> Image:
	var img := _canvas(160, 214)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	_ground_shadow(img, w / 2 + 10, g + 2, 150, 20)
	var x0: int = 36
	var x1: int = w - 36
	# ground floor: stone, a shop window and a door
	_ashlar(img, x0, g - 92, x1 - x0, 92, STONE, 24, 12, 0.48, 51)
	_window(img, x0 + 14, g - 72, 62, 40, false, WOOD)
	for i in 4:
		_disc(img, float(x0 + 24 + i * 14), float(g - 40), 5.0, 3.5, GOLD, 0.45)
	_rect(img, x0 + 12, g - 32, 66, 4, WOOD[3])
	_arch_door(img, x1 - 34, g, 30, 66)
	_awning(img, x0 + 6, g - 104, 76, 24, CLOTH_RED)
	# first floor, jettied out over the street
	var f1b: int = g - 92
	var f1t: int = g - 184
	_rect_shaded(img, x0 - 10, f1b - 6, x1 - x0 + 20, 6, WOOD, 0.4, 0.02)
	_rect(img, x0 - 10, f1b - 6, x1 - x0 + 20, 1, WOOD[4])
	_timber_floor(img, x0 - 8, f1t, x1 - x0 + 16, f1b - 6 - f1t, 61)
	for wx in [x0 + 10, x1 - 40]:
		_window(img, wx, f1t + 22, 30, 40, false, WOOD)
		_flower_box(img, wx - 4, f1t + 64, 38)
	# second floor, jettied further
	var f2b: int = f1t
	var f2t: int = g - 272
	_rect_shaded(img, x0 - 18, f2b - 6, x1 - x0 + 36, 6, WOOD, 0.4, 0.02)
	_rect(img, x0 - 18, f2b - 6, x1 - x0 + 36, 1, WOOD[4])
	_timber_floor(img, x0 - 16, f2t, x1 - x0 + 32, f2b - 6 - f2t, 63)
	for wx in [x0 + 2, w / 2 - 14, x1 - 30]:
		_window(img, wx, f2t + 20, 28, 36, false, WOOD)
	# steep roof with a dormer
	var eave: int = f2t
	var ridge: int = g - 388
	_trap(img, ridge, eave, x0 + 8, x1 - 8, x0 - 30, x1 + 30, func(x: int, y: int, u: float, v: float) -> Color:
		return _tile_shade(x, y, ridge, 0.64 - 0.16 * u + 0.05 * v))
	_hip_edge(img, Vector2(x0 + 8, ridge), Vector2(x0 - 30, eave), TERRA, true)
	_hip_edge(img, Vector2(x1 - 8, ridge), Vector2(x1 + 30, eave), TERRA, false)
	_rect(img, x0 + 6, ridge - 3, x1 - x0 - 12, 5, TERRA[1])
	_rect(img, x0 + 6, ridge - 3, x1 - x0 - 12, 1, TERRA[5])
	_rect(img, x0 - 30, eave, x1 - x0 + 60, 3, TERRA[0])
	_gradient_dark(img, x0 - 16, eave + 3, x1 - x0 + 32, 10, 0.4)
	_dormer(img, w / 2, ridge + 64, 40, 34)
	# chimney
	_ashlar(img, x1 - 30, ridge - 24, 18, 52, STONE, 9, 6, 0.5, 67)
	_rect(img, x1 - 33, ridge - 28, 24, 5, STONE[2])
	_rect(img, x1 - 33, ridge - 28, 24, 1, STONE[5])
	# hanging shop sign
	_rect(img, x0 - 30, f1b - 30, 30, 3, IRON[1])
	_rect(img, x0 - 26, f1b - 27, 1, 6, IRON[1])
	_rect(img, x0 - 8, f1b - 27, 1, 6, IRON[1])
	_rect_shaded(img, x0 - 30, f1b - 21, 26, 20, WOOD, 0.55, 0.04)
	_disc(img, float(x0 - 17), float(f1b - 11), 7.0, 5.0, GOLD, 0.55)
	_barrel(img, x1 + 8, g + 2)
	_outline(img)
	return img


## The plaza: setts in rings round a rosette, a kerb of long dressed stones, worn paths.
static func _plaza(variant: int) -> Image:
	var img := _canvas(260, 196)
	var w: float = float(img.get_width())
	var h: float = float(img.get_height())
	var cxp: float = w * 0.5
	var cyp: float = h * 0.5
	var rx: float = w * 0.5 - 2.0
	var ry: float = h * 0.5 - 2.0
	var warm: float = [0.0, 0.05, -0.04, 0.02][variant % 4]
	for y in img.get_height():
		for x in img.get_width():
			var dx: float = (float(x) - cxp) / rx
			var dy: float = (float(y) - cyp) / ry
			var r: float = sqrt(dx * dx + dy * dy)
			var ragged: float = 0.012 * _nz(x * 1.3 + variant * 50.0, y * 1.3)
			if r > 1.0 + ragged:
				continue
			var c: Color
			if r > 0.93:
				# kerb: long stones round the edge
				var ang: float = atan2(dy, dx)
				var seg: float = fposmod(ang * 18.0, 1.0)
				var t: float = 0.58 + warm - 0.25 * (dy) * 0.5 - (0.3 if seg < 0.06 else 0.0) - (0.18 if r > 0.985 else 0.0)
				c = _ramp(STONE, t + 0.06 * _nz(x * 3.0, y * 3.0), x, y)
			elif r < 0.12:
				# rosette of wedge stones
				var ang2: float = atan2(dy, dx)
				var wedge: float = fposmod(ang2 * 8.0 / TAU, 1.0)
				var t2: float = 0.6 + warm - (0.32 if wedge < 0.12 or absf(r - 0.06) < 0.008 else 0.0) - dx * 0.08 - dy * 0.08
				c = _ramp(MARBLE if int(ang2 * 8.0 / TAU + 8.0) % 2 == 0 else STONE, t2, x, y)
			else:
				# setts laid in straight courses, each a little different, lit on its top
				# and left edges; a ring of pale stone halfway out
				var row_h: int = 7
				var row: int = y / row_h
				var sy_: int = y % row_h
				var sw: int = 11 + int(_hash(row * 53 + variant) * 4.0)
				var xo: int = x + int(_hash(row * 17 + variant) * float(sw))
				var col: int = xo / sw
				var sx_: int = xo % sw
				var cell: int = col * 131 + row * 977 + variant
				var ring_band: bool = absf(r - 0.56) < 0.035
				var mat: Array[Color] = MARBLE if ring_band else STONE
				var t3: float = 0.5 + warm + 0.16 * (_hash(cell) - 0.5) - (0.06 if ring_band else 0.0)
				if sy_ == row_h - 1 or sx_ == sw - 1:
					t3 = 0.14 + warm * 0.5
					mat = STONE
				else:
					if sy_ == 0:
						t3 += 0.12
					elif sy_ == row_h - 2:
						t3 -= 0.08
					if sx_ == 0:
						t3 += 0.06
					elif sx_ == sw - 2:
						t3 -= 0.06
				# feet wear the paths across the plaza smoother and lighter
				var path: float = maxf(0.0, 1.0 - minf(absf(dx), absf(dy)) * 5.0)
				t3 += 0.05 * path
				c = _ramp(mat, t3 + 0.05 * _nz(x * 2.0 + variant * 9.0, y * 2.0), x, y)
				if (sy_ == row_h - 1 or sx_ == sw - 1) and _nz(x * 0.4 + variant * 30.0, y * 0.4) > 0.42:
					c = _ramp(LEAF, 0.4 + 0.2 * _nz(x, y), x, y)
			_put(img, x, y, c)
	return img


# ============================================================ statue figure

## Draws a statue figure of [param pose] (0 orator, 1 warrior, 2 bearer) in material [param mat], centred on [param cx] with its feet at y = [param top].
static func _figure(img: Image, cx: int, top: int, pose: int, mat: Array[Color]) -> void:
	var feet: float = float(top)
	var hip: float = feet - 50.0
	var sh: float = feet - 86.0
	var head_y: float = feet - 100.0
	# cloak / robe body: a cone from the shoulders to the hem, folds down it
	var hem_hw: float = 17.0 if pose != 1 else 13.0
	var hem_y: float = feet - 2.0 if pose != 1 else feet - 26.0
	for y in range(int(sh), int(hem_y)):
		var k: float = (float(y) - sh) / (hem_y - sh)
		var hw: float = lerpf(11.0, hem_hw, k)
		for x in range(int(float(cx) - hw), int(float(cx) + hw) + 1):
			var u: float = (float(x) - float(cx)) / hw
			var nz: float = sqrt(maxf(0.0, 1.0 - u * u))
			var fold: float = 0.12 * sin(float(x) * 0.9 + k * 2.0) * k
			var t: float = 0.5 + 0.42 * (-u * 0.55 + nz * 0.3) + fold - 0.12 * k
			_put(img, x, y, _ramp(mat, t, x, y))
	if pose == 1:
		# bare legs under a short tunic
		for sd in [-1.0, 1.0]:
			_limb(img, Vector2(cx + sd * 6.0, hem_y - 2.0), Vector2(cx + sd * 7.0, feet - 2.0), 4.0, 3.2, mat)
	# torso and belt
	_ball(img, float(cx), sh + 10.0, 12.0, 12.0, mat, 0.08)
	_rect(img, cx - 12, int(hip) - 6, 24, 3, mat[1])
	# head
	_ball(img, float(cx), head_y, 7.0, 8.0, mat, 0.12)
	match pose:
		0:
			# orator: right arm raised, left holding a scroll at the hip
			_limb(img, Vector2(cx - 11, sh + 2.0), Vector2(cx - 20, sh - 14.0), 3.8, 3.0, mat)
			_limb(img, Vector2(cx - 20, sh - 14.0), Vector2(cx - 22, sh - 30.0), 3.0, 2.6, mat)
			_ball(img, float(cx - 22), sh - 33.0, 3.4, 3.4, mat, 0.1)
			_limb(img, Vector2(cx + 11, sh + 2.0), Vector2(cx + 14, sh + 22.0), 3.8, 3.2, mat)
			_limb(img, Vector2(cx + 14, sh + 22.0), Vector2(cx + 8, sh + 36.0), 3.2, 2.8, mat)
			_limb(img, Vector2(cx + 4, sh + 36.0), Vector2(cx + 14, sh + 34.0), 2.6, 2.6, mat)
			# hair curls
			_ball(img, float(cx), head_y - 5.0, 7.0, 4.0, mat, -0.05)
		1:
			# warrior: crested helmet, spear upright, round shield on the left arm
			_ball(img, float(cx), head_y - 3.0, 8.0, 6.5, mat, 0.0)
			for i in 12:
				_ball(img, float(cx - 6 + i), head_y - 10.0 - sin(float(i) / 11.0 * PI) * 5.0, 2.2, 2.2, mat, -0.1)
			_limb(img, Vector2(cx - 11, sh + 2.0), Vector2(cx - 18, sh + 18.0), 3.8, 3.2, mat)
			_limb(img, Vector2(cx - 18, sh + 18.0), Vector2(cx - 18, sh + 4.0), 3.2, 2.8, mat)
			_limb(img, Vector2(cx - 18, sh - 40.0), Vector2(cx - 18, feet - 4.0), 1.6, 1.6, mat)
			_ball(img, float(cx - 18), sh - 44.0, 2.6, 5.0, mat, 0.2)
			_ball(img, float(cx + 14), sh + 22.0, 13.0, 15.0, mat, 0.0)
			_ball(img, float(cx + 14), sh + 22.0, 4.0, 4.0, mat, 0.2)
		2:
			# bearer: veiled head, both hands holding a bowl forward
			_ball(img, float(cx), head_y - 1.0, 9.0, 9.0, mat, -0.02)
			_ball(img, float(cx), head_y + 1.0, 6.0, 6.5, mat, 0.14)
			for sd in [-1.0, 1.0]:
				_limb(img, Vector2(cx + sd * 11.0, sh + 2.0), Vector2(cx + sd * 12.0, sh + 22.0), 3.8, 3.2, mat)
				_limb(img, Vector2(cx + sd * 12.0, sh + 22.0), Vector2(cx + sd * 5.0, sh + 26.0), 3.2, 2.8, mat)
			_ball(img, float(cx), sh + 25.0, 10.0, 5.0, mat, 0.18)
			_rect(img, cx - 9, int(sh) + 22, 18, 2, mat[mini(5, mat.size() - 1)])


# ============================================================ props

## Draws a wooden post of width [param pw] from [param y0] to [param y1] at [param x].
static func _post(img: Image, x: int, y0: int, y1: int, pw: int) -> void:
	for y in range(y0, y1):
		for i in pw:
			var t: float = 0.66 - float(i) / float(pw) * 0.5 + 0.06 * _nz(x * 3.0, y * 0.4)
			_put(img, x + i, y, _ramp(WOOD, t, x + i, y))


## Fills a rectangle with wooden planks (vertical or horizontal), varied by [param seed].
static func _planks(img: Image, x0: int, y0: int, w: int, h: int, vertical: bool, seed: int) -> void:
	for y in h:
		for x in w:
			var along: int = x if not vertical else y
			var across: int = y if not vertical else x
			var board: int = across / 7
			var fa: int = across % 7
			var t: float = 0.48 + 0.14 * (_hash(board * 17 + seed) - 0.5) + 0.08 * _nz(float(along) * 0.15 + board * 13.0, float(across) * 1.7)
			if fa == 6:
				t = 0.12
			elif fa == 0:
				t += 0.12
			t -= 0.12 * float(y) / float(maxi(h, 1))
			_put(img, x0 + x, y0 + y, _ramp(WOOD, t, x0 + x, y0 + y))


## Draws a striped awning of [param cloth] over a stall.
static func _awning(img: Image, x0: int, y0: int, w: int, h: int, cloth: Array[Color]) -> void:
	var stripe: int = 12
	for y in h + 6:
		var k: float = float(y) / float(h)
		for x in w:
			var scal: float = 4.0 * absf(sin(float(x) / float(stripe) * PI))
			if y >= h and float(y - h) > scal:
				continue
			var band: bool = (x / stripe) % 2 == 0
			var ramp: Array[Color] = cloth if band else CLOTH_CREAM
			var t: float = 0.7 - 0.38 * k + 0.08 * _nz(x * 0.6, y * 0.6) - 0.06 * float(x) / float(w)
			if y >= h - 1:
				t -= 0.2
			_put(img, x0 + x, y0 + y, _ramp(ramp, t, x0 + x, y0 + y))
	_rect(img, x0, y0, w, 2, cloth[1])


## Draws a basket of fruit in colours [param fruit].
static func _basket(img: Image, x: int, y: int, fruit: Array[Color]) -> void:
	_disc(img, float(x + 6), float(y + 2), 7.0, 4.0, WOOD, 0.55)
	for i in 5:
		_disc(img, float(x + 2 + i * 2), float(y - 2 - (i % 2) * 2), 2.6, 2.6, fruit, 0.55)
	for i in 6:
		_put(img, x + i * 2, y + 3, WOOD[2])


## Draws a pile of produce; [param i] picks the kind.
static func _produce_pile(img: Image, x: int, y: int, i: int) -> void:
	var ramps: Array = [CLOTH_RED, LEAF, GOLD, CLOTH_RED, LEAF]
	var r: Array[Color] = ramps[i % ramps.size()]
	for j in 6:
		_disc(img, float(x + 2 + (j % 3) * 4), float(y - (j / 3) * 4), 2.8, 2.6, r, 0.55)


## Draws a clay amphora.
static func _amphora(img: Image, x: int, y: int) -> void:
	_disc(img, float(x), float(y), 5.0, 8.0, TERRA, 0.5)
	_rect(img, x - 2, y - 12, 4, 5, TERRA[3])
	_rect(img, x - 3, y - 13, 6, 2, TERRA[4])
	_rect(img, x - 4, y - 3, 8, 1, TERRA[1])
	_put(img, x - 6, y - 9, TERRA[2])
	_put(img, x + 5, y - 9, TERRA[1])


## Draws a bowl; [param i] picks the colour.
static func _bowl(img: Image, x: int, y: int, i: int) -> void:
	var r: Array[Color] = [TERRA, CLOTH_BLUE, TERRA, CLOTH_CREAM, TERRA][i % 5]
	_disc(img, float(x), float(y), 7.0, 4.0, r, 0.5)
	_disc(img, float(x), float(y - 2), 5.0, 1.6, r, 0.15)


## Draws a rolled bolt of cloth in ramp [param r].
static func _cloth_bolt(img: Image, x: int, y: int, r: Array[Color]) -> void:
	for yy in 18:
		for xx in 9:
			var t: float = 0.7 - float(xx) / 9.0 * 0.45 - (0.2 if yy % 6 == 5 else 0.0)
			_put(img, x + xx, y + yy, _ramp(r, t, x + xx, y + yy))


## Draws a folded stack of cloth in ramp [param r].
static func _folded_cloth(img: Image, x: int, y: int, r: Array[Color]) -> void:
	for k in 3:
		_rect(img, x, y - k * 3, 16, 3, r[2 + (k % 2)])
		_rect(img, x, y - k * 3, 16, 1, r[mini(4, r.size() - 1)])


## Draws a sack; [param i] varies its shape.
static func _sack(img: Image, x: int, y: int, i: int) -> void:
	_disc(img, float(x), float(y - 8), 8.0, 10.0, CLOTH_CREAM, 0.45 + 0.05 * i)
	_rect(img, x - 3, y - 20, 6, 3, CLOTH_CREAM[1])
	_disc(img, float(x), float(y - 21), 4.0, 2.0, GOLD, 0.6)


## Draws a wooden crate of size [param w] x [param h].
static func _crate(img: Image, x: int, y: int, w: int, h: int) -> void:
	_planks(img, x, y, w, h, false, x + y)
	_rect(img, x, y, w, 2, WOOD[5])
	_rect(img, x, y, 2, h, WOOD[4])
	_rect(img, x + w - 2, y, 2, h, WOOD[1])
	for i in h:
		_put(img, x + int(float(i) / float(h) * float(w)), y + i, WOOD[1])


## Draws a barrel.
static func _barrel(img: Image, x: int, y: int) -> void:
	for yy in 22:
		var k: float = float(yy) / 21.0
		var hw: float = 9.0 + 2.0 * sin(k * PI)
		for xx in range(int(-hw), int(hw) + 1):
			var u: float = float(xx) / hw
			var t: float = 0.55 - 0.4 * u + 0.05 * _nz(x + xx, y + yy)
			var r: Array[Color] = IRON if (yy == 3 or yy == 4 or yy == 17 or yy == 18) else WOOD
			_put(img, x + xx, y - 22 + yy, _ramp(r, t, x + xx, y + yy))
	_disc(img, float(x), float(y - 22), 9.0, 3.0, WOOD, 0.35)


## Draws a shrub of radius [param r].
static func _shrub(img: Image, x: int, y: int, r: int) -> void:
	_disc(img, float(x), float(y + 1), float(r) * 0.8, 3.0, TERRA, 0.4)
	for i in 7:
		var a: float = float(i) / 7.0 * TAU
		_ball(img, float(x) + cos(a) * float(r) * 0.55, float(y - r) + sin(a) * float(r) * 0.4, float(r) * 0.55, float(r) * 0.5, LEAF, 0.05)
	_ball(img, float(x - 2), float(y - r - 3), float(r) * 0.55, float(r) * 0.5, LEAF, 0.16)


## Draws an olive tree in a pot.
static func _olive_pot(img: Image, x: int, y: int) -> void:
	_rect_shaded(img, x - 8, y - 14, 16, 14, TERRA, 0.55, 0.03)
	_rect(img, x - 9, y - 16, 18, 3, TERRA[4])
	_rect(img, x - 1, y - 40, 3, 26, WOOD[2])
	for i in 8:
		var a: float = float(i) / 8.0 * TAU
		_ball(img, float(x) + cos(a) * 8.0, float(y - 46) + sin(a) * 6.0, 6.0, 5.0, LEAF, 0.0)
	_ball(img, float(x - 3), float(y - 50), 5.0, 4.0, LEAF, 0.18)


## Draws a fire brazier.
static func _brazier(img: Image, x: int, y: int) -> void:
	for sd in [-1, 1]:
		_limb(img, Vector2(x, y - 18), Vector2(x + sd * 7, y), 1.2, 1.2, BRONZE)
	_disc(img, float(x), float(y - 20), 9.0, 4.0, BRONZE, 0.45)
	_disc(img, float(x), float(y - 26), 5.0, 6.0, GLOW, 0.7)
	_disc(img, float(x), float(y - 29), 2.5, 3.5, GLOW, 0.95)


## Draws a small stone bust.
static func _bust(img: Image, x: int, y: int) -> void:
	_rect_shaded(img, x - 6, y, 12, 14, MARBLE, 0.5, 0.02)
	_ball(img, float(x), float(y - 6), 9.0, 6.0, MARBLE, 0.05)
	_ball(img, float(x), float(y - 18), 6.0, 7.0, MARBLE, 0.12)


## Draws a carved relief figure of height [param h] on a wall.
static func _relief_figure(img: Image, x: int, y: int, h: int) -> void:
	if h < 10:
		return
	var top: float = float(y) - float(h)
	_ball(img, float(x), top + 3.0, 2.6, 3.0, MARBLE, 0.2)
	for yy in range(int(top) + 6, y - 1):
		var k: float = (float(yy) - top) / float(h)
		var hw: int = int(2.0 + 3.0 * k)
		for xx in range(-hw, hw + 1):
			_put(img, x + xx, yy, MARBLE[4] if xx < 0 else MARBLE[3])


## Draws a sloped roof edge from [param a] to [param b] in [param mat]; [param lit] picks the lit or the shaded side.
static func _rake(img: Image, a: Vector2, b: Vector2, mat: Array[Color], lit: bool) -> void:
	var n: int = int(a.distance_to(b))
	for i in n:
		var p: Vector2 = a.lerp(b, float(i) / float(n))
		for k in 7:
			var t: float = (0.82 if lit else 0.55) - float(k) * 0.06
			if k == 6:
				t = 0.15
			_put(img, int(p.x), int(p.y) + k - 4, _ramp(mat, t, int(p.x), int(p.y) + k))


## Draws a shaded column of width [param cw] from [param y0] to [param y1].
static func _column(img: Image, cx: int, y0: int, y1: int, cw: int, mat: Array[Color]) -> void:
	var hw: int = cw / 2
	for y in range(y0 + 10, y1 - 6):
		var taper: float = 1.0 - 0.08 * float(y - y0) / float(y1 - y0)
		for x in range(-hw, hw + 1):
			var u: float = float(x) / (float(hw) * taper)
			if absf(u) > 1.0:
				continue
			var nz: float = sqrt(1.0 - u * u)
			var flute: float = 0.12 * cos(float(x) * 1.5)
			var t: float = 0.35 + 0.42 * (-u * 0.6 + nz * 0.5) + flute
			_put(img, cx + x, y, _ramp(mat, t, cx + x, y))
	# capital with volutes, base with torus
	_rect_shaded(img, cx - hw - 6, y0, cw + 12, 6, mat, 0.72, 0.03)
	_rect_shaded(img, cx - hw - 3, y0 + 6, cw + 6, 4, mat, 0.6, 0.03)
	_ball(img, float(cx - hw - 4), float(y0 + 7), 3.5, 3.5, mat, 0.05)
	_ball(img, float(cx + hw + 4), float(y0 + 7), 3.5, 3.5, mat, -0.05)
	_rect_shaded(img, cx - hw - 3, y1 - 6, cw + 6, 3, mat, 0.6, 0.03)
	_rect_shaded(img, cx - hw - 5, y1 - 3, cw + 10, 3, mat, 0.66, 0.03)


## Draws a glazed window with a stone surround, a wooden cross and sill; [param shutters] adds shutters coloured by [param frame].
static func _window(img: Image, x: int, y: int, w: int, h: int, shutters: bool, frame: Array[Color]) -> void:
	_rect(img, x - 2, y - 2, w + 4, h + 4, STONE[5])
	_rect(img, x - 2, y + h + 2, w + 4, 3, STONE[4])
	_rect(img, x - 2, y + h + 4, w + 4, 1, STONE[1])
	for yy in h:
		for xx in w:
			var t: float = 0.25 + 0.4 * float(yy) / float(h) * 0.0 + 0.5 * (1.0 - float(yy) / float(h)) * 0.4
			if absf(float(xx - yy) * 0.8 - float(w) * 0.2) < 2.0:
				t += 0.35
			_put(img, x + xx, y + yy, _ramp(GLASS, t, x + xx, y + yy))
	_rect(img, x + w / 2 - 1, y, 2, h, WOOD[1])
	_rect(img, x, y + h / 2 - 1, w, 2, WOOD[1])
	_rect(img, x, y, w, 2, WOOD[2])
	if shutters:
		for sd in [-1, 1]:
			var sx: int = x - w / 2 - 2 if sd < 0 else x + w + 2
			for yy in h:
				for xx in w / 2:
					var t2: float = 0.55 - 0.18 * float(xx) / float(w / 2) - (0.3 if yy % 6 == 5 else 0.0)
					_put(img, sx + xx, y + yy, _ramp(frame, t2, sx + xx, y + yy))


## Draws an arched window with [param glass].
static func _arched_window(img: Image, x: int, y: int, w: int, h: int, glass: Array[Color]) -> void:
	_disc(img, float(x + w / 2), float(y + w / 2), float(w / 2 + 3), float(w / 2 + 3), STONE, 0.78, true)
	_rect(img, x - 3, y + w / 2, w + 6, h - w / 2 + 3, STONE[5])
	_disc(img, float(x + w / 2), float(y + w / 2), float(w / 2), float(w / 2), glass, 0.3, true)
	for yy in range(w / 2, h):
		for xx in w:
			var t: float = 0.3 + 0.25 * (1.0 - float(yy) / float(h))
			if xx == w / 2 or yy % 12 == 0:
				t = 0.05
			_put(img, x + xx, y + yy, _ramp(glass, t, x + xx, y + yy))
	_rect(img, x - 3, y + h, w + 6, 3, STONE[4])


## Draws a gothic pointed window.
static func _gothic_window(img: Image, cx: int, y: int, w: int, h: int) -> void:
	_pointed_arch(img, cx, y + w / 2 + 6, w / 2 + 6, w / 2 + 14, STONE, 0.82)
	_rect_shaded(img, cx - w / 2 - 6, y + w / 2 + 6, w + 12, h - w / 2 - 6, STONE, 0.82, 0.02)
	var top: int = y + w / 2 + 10
	_pointed_arch(img, cx, top, w / 2, w / 2 + 10, GLASS, 0.35)
	for yy in range(top, y + h):
		for xx in range(-w / 2, w / 2):
			var t: float = 0.3 + 0.35 * float((xx * 7 + yy * 3) % 11) / 11.0
			if xx == 0 or xx == -w / 4 or xx == w / 4 or (yy - top) % 18 == 0:
				t = 0.82
				_put(img, cx + xx, yy, _ramp(STONE, t, cx + xx, yy))
				continue
			var gr: Array[Color] = CLOTH_RED if ((xx + 64) / 8 + yy / 18) % 5 == 0 else GLASS
			_put(img, cx + xx, yy, _ramp(gr, t, cx + xx, yy))
	_disc(img, float(cx), float(top - 6), 9.0, 9.0, STONE, 0.8)
	_disc(img, float(cx), float(top - 6), 6.0, 6.0, GOLD, 0.6)


## Draws a pointed arch of half width [param hw] and height [param rise]; [param t0] sets the base tone.
static func _pointed_arch(img: Image, cx: int, base_y: int, hw: int, rise: int, mat: Array[Color], t0: float) -> void:
	for yy in range(base_y - rise, base_y):
		var k: float = float(base_y - yy) / float(rise)
		var half: float = float(hw) * sqrt(maxf(0.0, 1.0 - k * k)) * (1.0 - 0.25 * k)
		for xx in range(int(-half), int(half) + 1):
			_put(img, cx + xx, yy, _ramp(mat, t0 - 0.2 * float(xx) / maxf(half, 1.0) * 0.5, cx + xx, yy))


## Draws an arched door on ground line [param g].
static func _arch_door(img: Image, cx: int, g: int, w: int, h: int) -> void:
	var hw: int = w / 2
	# voussoirs
	for i in 9:
		var a: float = PI + float(i) / 8.0 * PI
		var p: Vector2 = Vector2(cx, g - h + hw) + Vector2(cos(a), sin(a)) * float(hw + 5)
		_rect_shaded(img, int(p.x) - 3, int(p.y) - 3, 7, 7, STONE, 0.72 - 0.04 * float(i), 0.02)
	_rect_shaded(img, cx - hw - 6, g - h + hw, 6, h - hw, STONE, 0.72, 0.02)
	_rect_shaded(img, cx + hw, g - h + hw, 6, h - hw, STONE, 0.6, 0.02)
	_disc(img, float(cx), float(g - h + hw), float(hw), float(hw), WOOD, 0.35, true)
	_planks(img, cx - hw, g - h + hw, w, h - hw, true, cx)
	_rect(img, cx - hw, g - h + hw, w, 2, WOOD[1])
	_disc(img, float(cx + hw - 6), float(g - h / 2), 2.0, 2.0, GOLD, 0.6)


## Draws a window flower box.
static func _flower_box(img: Image, x: int, y: int, w: int) -> void:
	_rect_shaded(img, x, y, w, 6, WOOD, 0.5, 0.03)
	for i in w / 3:
		var fx: int = x + 1 + i * 3
		_ball(img, float(fx), float(y - 2), 2.6, 2.2, LEAF, 0.05)
		if _hash(fx * 7 + y) > 0.45:
			var col: Array[Color] = [CLOTH_RED, GOLD, CLOTH_RED][i % 3]
			_put(img, fx, y - 4, col[4])
			_put(img, fx + 1, y - 4, col[3])
			_put(img, fx, y - 3, col[2])


## Draws a balcony: a stone slab with an iron railing standing on it.
static func _balcony(img: Image, x: int, y: int, w: int) -> void:
	_rect_shaded(img, x, y, w, 5, STONE, 0.66, 0.03)
	_rect(img, x, y, w, 1, STONE[6])
	for bx in range(x + 2, x + w - 1, 6):
		_rect(img, bx, y - 16, 2, 16, IRON[2])
	_rect(img, x, y - 18, w, 2, IRON[3])
	_rect(img, x, y + 5, w, 2, STONE[1])


## Draws a lit wall lamp.
static func _wall_lamp(img: Image, x: int, y: int) -> void:
	_rect(img, x, y, 6, 2, IRON[1])
	_rect(img, x + 4, y, 2, 6, IRON[1])
	_disc(img, float(x + 5), float(y + 10), 4.0, 5.0, GLOW, 0.65)


## Draws a round shield in [param cloth] colours with a gold boss; the rim is bronze for blue cloth, gold otherwise.
static func _shield(img: Image, x: int, y: int, cloth: Array[Color]) -> void:
	_disc(img, float(x), float(y), 11.0, 11.0, BRONZE if cloth == CLOTH_BLUE else GOLD, 0.5)
	_disc(img, float(x), float(y), 9.0, 9.0, cloth, 0.5)
	_disc(img, float(x), float(y), 3.0, 3.0, GOLD, 0.65)


## Draws a hanging swallow-tail banner in [param cloth] colours under a gold rod, with a gold emblem.
static func _banner(img: Image, x: int, y: int, cloth: Array[Color]) -> void:
	_rect(img, x - 2, y - 4, 16, 3, GOLD[2])
	for yy in 54:
		for xx in 12:
			var cut: bool = yy > 46 and absf(float(xx) - 5.5) < float(yy - 46)
			if cut:
				continue
			var t: float = 0.62 - 0.3 * float(xx) / 12.0 + 0.08 * sin(float(yy) * 0.3)
			_put(img, x + xx, y + yy, _ramp(cloth, t, x + xx, y + yy))
	_disc(img, float(x + 6), float(y + 20), 4.0, 4.0, GOLD, 0.6)


## Draws a rack of spears.
static func _spear_rack(img: Image, x: int, y: int) -> void:
	_post(img, x - 10, y - 46, y, 4)
	_post(img, x + 12, y - 46, y, 4)
	_rect(img, x - 12, y - 30, 30, 3, WOOD[3])
	for i in 5:
		var sx: int = x - 6 + i * 4
		_rect(img, sx, y - 60, 1, 58, WOOD[3])
		_rect(img, sx - 1, y - 66, 3, 6, IRON[4])
		_put(img, sx, y - 67, IRON[5])


## Draws a training dummy: a post with a crossbar, a straw-coloured body and a cloth head.
static func _dummy(img: Image, x: int, y: int) -> void:
	_post(img, x - 2, y - 52, y, 4)
	_rect(img, x - 14, y - 40, 28, 3, WOOD[3])
	_disc(img, float(x), float(y - 34), 9.0, 12.0, GOLD, 0.48)
	for i in 6:
		_rect(img, x - 7, y - 42 + i * 4, 14, 1, GOLD[1])
	_ball(img, float(x), float(y - 52), 6.0, 6.0, CLOTH_CREAM, 0.1)


## Draws a round stone turret (block courses, one arched window) of width [param w] and height [param h] on ground line [param g], topped by a teal cone roof.
static func _turret(img: Image, cx: int, g: int, w: int, h: int) -> void:
	var hw: int = w / 2
	for y in range(g - h, g):
		for x in range(-hw, hw + 1):
			var u: float = float(x) / float(hw)
			var row: int = (y - (g - h)) / 12
			var joint: bool = (y - (g - h)) % 12 == 11 or posmod(x + (row % 2) * 5, 10) == 9
			var t: float = 0.32 + 0.4 * (-u * 0.6 + sqrt(maxf(0.0, 1.0 - u * u)) * 0.5)
			if joint:
				t -= 0.25
			_put(img, cx + x, y, _ramp(STONE, t, cx + x, y))
	_arched_window(img, cx - 5, g - h + 30, 10, 24, GLASS)
	_cone(img, cx, g - h, hw + 5, 56, TEAL)


## Draws a four-sided teal spire seen corner on (lit left face, shaded right face) with a gold finial.
static func _spire(img: Image, cx: int, base_y: int, hw: int, h: int) -> void:
	# a four-sided spire seen corner on: the lit left face and the shaded right face
	for yy in range(base_y - h, base_y):
		var k: float = float(base_y - yy) / float(h)
		var half: float = float(hw) * (1.0 - k)
		for xx in range(int(-half), int(half) + 1):
			var left: bool = xx < 0
			var row: int = (base_y - yy) / 6
			var scale: float = 0.1 if (base_y - yy) % 6 == 0 else 0.0
			var t: float = (0.7 if left else 0.38) - scale - 0.1 * absf(float(xx)) / maxf(half, 1.0) + 0.06 * float(row % 2)
			_put(img, cx + xx, yy, _ramp(TEAL, t, cx + xx, yy))
	_rect(img, cx - hw - 2, base_y - 2, hw * 2 + 4, 4, TEAL[0])
	_rect(img, cx, base_y - h - 18, 2, 18, GOLD[3])
	_disc(img, float(cx + 1), float(base_y - h - 10), 3.0, 3.0, GOLD, 0.7)


## Draws a shaded cone roof in [param mat] with a gold tip.
static func _cone(img: Image, cx: int, base_y: int, hw: int, h: int, mat: Array[Color]) -> void:
	for yy in range(base_y - h, base_y + 3):
		var k: float = clampf(float(base_y - yy) / float(h), 0.0, 1.0)
		var half: float = float(hw) * (1.0 - k)
		for xx in range(int(-half), int(half) + 1):
			var u: float = float(xx) / maxf(half, 1.0)
			var t: float = 0.36 + 0.4 * (-u * 0.6 + sqrt(maxf(0.0, 1.0 - u * u)) * 0.5) - (0.12 if (base_y - yy) % 6 == 0 else 0.0)
			_put(img, cx + xx, yy, _ramp(mat, t, cx + xx, yy))
	_rect(img, cx, base_y - h - 10, 1, 10, GOLD[3])


## Draws a clock face of radius [param r].
static func _clock(img: Image, cx: int, cy: int, r: int) -> void:
	_disc(img, float(cx), float(cy), float(r + 4), float(r + 4), GOLD, 0.55)
	_disc(img, float(cx), float(cy), float(r), float(r), CLOTH_CREAM, 0.7)
	for i in 12:
		var a: float = float(i) / 12.0 * TAU
		var p: Vector2 = Vector2(cx, cy) + Vector2(cos(a), sin(a)) * float(r - 4)
		_rect(img, int(p.x) - 1, int(p.y) - 1, 2, 2, INK)
	_limb(img, Vector2(cx, cy), Vector2(cx + 2, cy - r + 8), 1.0, 0.8, IRON)
	_limb(img, Vector2(cx, cy), Vector2(cx + r - 10, cy + 4), 1.2, 0.9, IRON)
	_disc(img, float(cx), float(cy), 2.0, 2.0, GOLD, 0.7)


## Draws a dormer window in a roof.
static func _dormer(img: Image, cx: int, y: int, w: int, h: int) -> void:
	_rect_shaded(img, cx - w / 2, y - h, w, h, PLASTER, 0.6, 0.03)
	_window(img, cx - w / 2 + 8, y - h + 8, w - 16, h - 14, false, WOOD)
	_tri(img, Vector2(cx - w / 2 - 6, y - h + 2), Vector2(cx, y - h - 22), Vector2(cx + w / 2 + 6, y - h + 2), func(x: int, yy: int) -> Color:
		return _tile_shade(x, yy, y - h - 22, 0.66 if x < cx else 0.44))


## Draws a half-timbered wall section (beams and plaster), varied by [param seed].
static func _timber_floor(img: Image, x0: int, y0: int, w: int, h: int, seed: int) -> void:
	_plaster(img, x0, y0, w, h, PLASTER, seed)
	var beam := func(ax: int, ay: int, bx: int, by: int) -> void:
		var n: int = maxi(absi(bx - ax), absi(by - ay))
		for i in n + 1:
			var px: int = ax + int(float(bx - ax) * float(i) / float(maxi(n, 1)))
			var py: int = ay + int(float(by - ay) * float(i) / float(maxi(n, 1)))
			for k in 4:
				_put(img, px + k, py, _ramp(WOOD, 0.55 - float(k) * 0.12, px + k, py))
	# sill, head and posts
	for x in range(x0, x0 + w):
		for k in 5:
			_put(img, x, y0 + k, _ramp(WOOD, 0.6 - float(k) * 0.1, x, y0 + k))
			_put(img, x, y0 + h - 5 + k, _ramp(WOOD, 0.5 - float(k) * 0.08, x, y0 + h - 5 + k))
	var step: int = 34
	var px2: int = x0
	while px2 < x0 + w - 2:
		beam.call(px2, y0, px2, y0 + h - 1)
		if px2 + step < x0 + w and ((px2 - x0) / step) % 2 == 0:
			beam.call(px2 + 2, y0 + h - 6, px2 + step - 2, y0 + 6)
		px2 += step
	beam.call(x0 + w - 4, y0, x0 + w - 4, y0 + h - 1)


## Draws the edge of a hip roof from [param a] to [param b]; [param lit] picks lit or shaded.
static func _hip_edge(img: Image, a: Vector2, b: Vector2, mat: Array[Color], lit: bool) -> void:
	var n: int = int(a.distance_to(b))
	for i in n:
		var p: Vector2 = a.lerp(b, float(i) / float(n))
		for k in 4:
			_put(img, int(p.x) + k - 2, int(p.y), mat[4 - k] if lit else mat[3 - mini(k, 3)])


# ============================================================ surfaces

## Colour of a roof-tile texel at (x, y), [param y_top] being the roof top and [param base] the base tone.
static func _tile_shade(x: int, y: int, y_top: int, base: float) -> Color:
	var row_h: int = 7
	var tile_w: int = 9
	var ry: int = posmod(y - y_top, row_h)
	var row: int = (y - y_top) / row_h
	var xo: int = x + (row % 2) * (tile_w / 2)
	var tx: float = float(posmod(xo, tile_w)) / float(tile_w)
	var curve: float = 1.0 - absf(tx - 0.35) * 1.8
	var t: float = base + 0.22 * curve - 0.12 + 0.1 * (_hash(int(floor(float(xo) / float(tile_w))) * 31 + row * 7) - 0.5)
	if ry >= row_h - 2:
		t -= 0.28
	elif ry == 0:
		t += 0.1
	return _ramp(TERRA, t + 0.04 * _nz(x * 0.8, y * 0.8), x, y)


## Teal slate-roof texel colour at (x, y): rows from [param y_top], tone [param base].
static func _slate_shade(x: int, y: int, y_top: int, base: float) -> Color:
	var row_h: int = 6
	var tile_w: int = 8
	var ry: int = posmod(y - y_top, row_h)
	var row: int = (y - y_top) / row_h
	var xo: int = x + (row % 2) * (tile_w / 2)
	var t: float = base + 0.12 * (_hash(int(floor(float(xo) / float(tile_w))) * 13 + row * 5) - 0.5)
	if ry == row_h - 1 or posmod(xo, tile_w) == 0:
		t -= 0.26
	elif ry == 0:
		t += 0.08
	return _ramp(TEAL, t, x, y)


## Fills a rectangle with cut stone blocks of [param bw] x [param bh], varied by [param seed].
static func _ashlar(img: Image, x0: int, y0: int, w: int, h: int, mat: Array[Color], bw: int, bh: int, base: float, seed: int) -> void:
	for y in h:
		var row: int = y / bh
		var ry: int = y % bh
		var off: int = (row % 2) * (bw / 2)
		for x in w:
			var col: int = (x + off) / bw
			var rx: int = (x + off) % bw
			var t: float
			if ry == bh - 1 or rx == bw - 1:
				t = base - 0.34
			else:
				t = base + 0.16 * (_hash(col * 97 + row * 31 + seed) - 0.5)
				if ry == 0:
					t += 0.13
				elif rx == 0:
					t += 0.07
				elif ry == bh - 2:
					t -= 0.08
				t += 0.05 * _nz(float(x0 + x) * 0.9, float(y0 + y) * 0.9)
			t -= 0.1 * float(x) / float(maxi(w, 1))
			_put(img, x0 + x, y0 + y, _ramp(mat, t, x0 + x, y0 + y))


## Fills a rectangle with plaster, varied by [param seed].
static func _plaster(img: Image, x0: int, y0: int, w: int, h: int, mat: Array[Color], seed: int) -> void:
	for y in h:
		for x in w:
			var t: float = 0.6 + 0.08 * _nz(float(x0 + x) * 0.35 + seed, float(y0 + y) * 0.35) + 0.04 * _nz(float(x) * 2.0, float(y) * 2.0) - 0.12 * float(x) / float(maxi(w, 1))
			_put(img, x0 + x, y0 + y, _ramp(mat, t, x0 + x, y0 + y))


## Fills a rectangle from ramp [param mat] with tone [param base] and noise [param noise].
static func _rect_shaded(img: Image, x0: int, y0: int, w: int, h: int, mat: Array[Color], base: float, noise: float) -> void:
	for y in h:
		for x in w:
			var t: float = base - 0.12 * float(x) / float(maxi(w, 1)) + noise * _nz(float(x0 + x) * 1.1, float(y0 + y) * 1.1)
			_put(img, x0 + x, y0 + y, _ramp(mat, t, x0 + x, y0 + y))


## Darkens the opaque texels of a rectangle toward [constant INK]: strongest at the top (by [param amt]), fading to nothing at the bottom.
static func _gradient_dark(img: Image, x0: int, y0: int, w: int, h: int, amt: float) -> void:
	for y in h:
		var k: float = amt * (1.0 - float(y) / float(h))
		for x in w:
			var c: Color = img.get_pixel(x0 + x, y0 + y) if _in(img, x0 + x, y0 + y) else Color(0, 0, 0, 0)
			if c.a > 0.5:
				img.set_pixel(x0 + x, y0 + y, c.lerp(INK, k))


# ============================================================ shapes

## Lit ellipse: normal-mapped from LIGHT; [param bias] lifts or drops its tone.
static func _ball(img: Image, cx: float, cy: float, rx: float, ry: float, mat: Array[Color], bias: float) -> void:
	for y in range(int(cy - ry), int(cy + ry) + 1):
		for x in range(int(cx - rx), int(cx + rx) + 1):
			var nx: float = (float(x) + 0.5 - cx) / rx
			var ny: float = (float(y) + 0.5 - cy) / ry
			var d: float = nx * nx + ny * ny
			if d > 1.0:
				continue
			var nz: float = sqrt(1.0 - d)
			var l: float = nx * LIGHT.x + ny * LIGHT.y + nz * LIGHT.z
			_put(img, x, y, _ramp(mat, 0.18 + 0.62 * l + bias, x, y))


## A flat-ish disc lit like _ball but flatter ([param base] its middle tone); [param top_only]
## keeps the upper half (arches).
static func _disc(img: Image, cx: float, cy: float, rx: float, ry: float, mat: Array[Color], base: float, top_only: bool = false) -> void:
	for y in range(int(cy - ry), int(cy + ry) + 1):
		if top_only and float(y) > cy:
			continue
		for x in range(int(cx - rx), int(cx + rx) + 1):
			var nx: float = (float(x) + 0.5 - cx) / maxf(rx, 0.5)
			var ny: float = (float(y) + 0.5 - cy) / maxf(ry, 0.5)
			var d: float = nx * nx + ny * ny
			if d > 1.0:
				continue
			var t: float = base + 0.22 * (-nx * 0.6 - ny * 0.7) * (0.4 + d)
			if d > 0.82:
				t -= 0.18
			_put(img, x, y, _ramp(mat, t, x, y))


## A lit capsule from [param a] to [param b], radius [param r1] to [param r2].
static func _limb(img: Image, a: Vector2, b: Vector2, r1: float, r2: float, mat: Array[Color]) -> void:
	var lo: Vector2 = Vector2(minf(a.x, b.x) - maxf(r1, r2), minf(a.y, b.y) - maxf(r1, r2))
	var hi: Vector2 = Vector2(maxf(a.x, b.x) + maxf(r1, r2), maxf(a.y, b.y) + maxf(r1, r2))
	var ab: Vector2 = b - a
	var ll: float = maxf(ab.length_squared(), 0.001)
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var s: float = clampf((p - a).dot(ab) / ll, 0.0, 1.0)
			var q: Vector2 = a + ab * s
			var r: float = lerpf(r1, r2, s)
			var dv: Vector2 = (p - q) / r
			var d: float = dv.length_squared()
			if d > 1.0:
				continue
			var nz: float = sqrt(1.0 - d)
			var l: float = dv.x * LIGHT.x + dv.y * LIGHT.y + nz * LIGHT.z
			_put(img, x, y, _ramp(mat, 0.2 + 0.6 * l, x, y))


## Fills a trapezoid between [param y_top] and [param y_bot]; [param shade] is a Callable (x, y) -> Color.
static func _trap(img: Image, y_top: int, y_bot: int, xl_t: int, xr_t: int, xl_b: int, xr_b: int, shade: Callable) -> void:
	for y in range(y_top, y_bot):
		var v: float = float(y - y_top) / float(maxi(y_bot - y_top, 1))
		var xl: float = lerpf(float(xl_t), float(xl_b), v)
		var xr: float = lerpf(float(xr_t), float(xr_b), v)
		for x in range(int(xl), int(xr) + 1):
			var u: float = (float(x) - xl) / maxf(xr - xl, 1.0)
			_put(img, x, y, shade.call(x, y, u, v))


## Fills the quad a-b-c-d; [param shade] is a Callable (x, y) -> Color.
static func _quad(img: Image, a: Vector2, b: Vector2, c: Vector2, d: Vector2, shade: Callable) -> void:
	var poly := PackedVector2Array([a, b, c, d])
	var lo: Vector2 = Vector2(minf(minf(a.x, b.x), minf(c.x, d.x)), minf(minf(a.y, b.y), minf(c.y, d.y)))
	var hi: Vector2 = Vector2(maxf(maxf(a.x, b.x), maxf(c.x, d.x)), maxf(maxf(a.y, b.y), maxf(c.y, d.y)))
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x, y), poly):
				_put(img, x, y, shade.call(x, y, (float(x) - lo.x) / maxf(hi.x - lo.x, 1.0), (float(y) - lo.y) / maxf(hi.y - lo.y, 1.0)))


## Fills the triangle a-b-c; [param shade] is a Callable (x, y) -> Color.
static func _tri(img: Image, a: Vector2, b: Vector2, c: Vector2, shade: Callable) -> void:
	var poly := PackedVector2Array([a, b, c])
	var lo: Vector2 = Vector2(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)))
	var hi: Vector2 = Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)))
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x, y), poly):
				_put(img, x, y, shade.call(x, y))


## Fills an ellipse; [param shade] is a Callable (x, y) -> Color.
static func _ellipse_fill(img: Image, cx: float, cy: float, rx: float, ry: float, shade: Callable) -> void:
	for y in range(int(cy - ry), int(cy + ry) + 1):
		for x in range(int(cx - rx), int(cx + rx) + 1):
			var nx: float = (float(x) - cx) / rx
			var ny: float = (float(y) - cy) / ry
			var d: float = nx * nx + ny * ny + 0.08 * _nz(x * 0.8, y * 0.8)
			if d <= 1.0:
				_put(img, x, y, shade.call(x, y))


## Paints a soft elliptical contact shadow on the ground.
static func _ground_shadow(img: Image, cx: int, cy: int, rx: int, ry: int) -> void:
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			var nx: float = float(x - cx) / float(rx)
			var ny: float = float(y - cy) / float(ry)
			var d: float = nx * nx + ny * ny
			if d > 1.0:
				continue
			if d > 0.7 and _dith(x, y) < (d - 0.7) / 0.3:
				continue
			_put(img, x, y, SHADOW)


## Fills a rectangle with flat colour [param c].
static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	var r := Rect2i(x, y, w, h).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if r.has_area():
		img.fill_rect(r, c)


## Darkens the rim of every opaque shape against the empty or shadowed ground: a hue-shifted
## selective outline, not a black line.
static func _outline(img: Image) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var src: Image = img.duplicate()
	for y in h:
		for x in w:
			var c: Color = src.get_pixel(x, y)
			if c.a < 0.9:
				continue
			var edge: bool = false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or src.get_pixel(q.x, q.y).a < 0.5:
					edge = true
					break
			if edge:
				img.set_pixel(x, y, c.darkened(0.45).lerp(INK, 0.35))


# ============================================================ low level

## New transparent image of [param w] x [param h] world pixels (times [constant ART] texels).
static func _canvas(w: int, h: int) -> Image:
	return Image.create_empty(w * ART, h * ART, false, Image.FORMAT_RGBA8)


## Wraps [param img] as an ImageTexture carrying the meta "art_scale" = [constant ART] (Building.gd reads it to size the sprite).
static func _tex(img: Image) -> ImageTexture:
	# -> Building.gd reads the "art_scale" meta to size the sprite
	var t := ImageTexture.create_from_image(img)
	t.set_meta("art_scale", ART)
	return t


## True when (x, y) lies inside [param img].
static func _in(img: Image, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height()


## Sets one texel, alpha-blending when [param c] is translucent; ignores texels outside the image.
static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if not _in(img, x, y):
		return
	if c.a >= 0.99:
		img.set_pixel(x, y, c)
		return
	var b: Color = img.get_pixel(x, y)
	if b.a < 0.01:
		img.set_pixel(x, y, c)
	else:
		var m: Color = b.lerp(Color(c.r, c.g, c.b, 1.0), c.a)
		m.a = maxf(b.a, c.a)
		img.set_pixel(x, y, m)


## A tone of [param tones] at 0..1 [param t]: hard steps with a narrow ordered dither only
## at each step.
static func _ramp(tones: Array[Color], t: float, x: int, y: int) -> Color:
	# pick a tone; the dither only shows near the boundary between two tones
	var n: int = tones.size()
	var v: float = clampf(t, 0.0, 0.999) * float(n - 1)
	var i: int = int(v)
	var f: float = v - float(i)
	var k: float = clampf((f - 0.5) * 3.0 + 0.5, 0.0, 1.0)
	if k > _dith(x, y):
		i += 1
	return tones[mini(i, n - 1)]


## Ordered-dither threshold (0..1) for texel (x, y), from [constant BAYER].
static func _dith(x: int, y: int) -> float:
	return (BAYER[(y & 3) * 4 + (x & 3)] + 0.5) / 16.0


## Deterministic pseudo-random 0..1 from integer [param n].
static func _hash(n: int) -> float:
	# integer hash scrambled to 0..1, deterministic
	var h: int = (n * 374761393 + 668265263) & 0x7fffffff
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0


## Shared simplex noise (-1..1) at (x, y).
static func _nz(x: float, y: float) -> float:
	# lazy-create the shared noise on first use
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		_noise.frequency = 0.08
		_noise.seed = 9137
	return _noise.get_noise_2d(x, y)
