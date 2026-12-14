class_name TerrainEditArt
extends RefCounted
## Pixel art for ground people have worked (TerrainEdits): ditches dry and wet, mounds,
## tilled fields, crops in four stages and saplings. Painted at 2 texels per world pixel
## (ART), lit from the upper left like the rest of the world, and cached by their inputs.
##
## Ground marks are decals with transparent edges laid over the world's own ground; their
## shapes follow a 4-bit mask of the neighbours doing the same (N=1, E=2, S=4, W=8), so a
## row of ditch tiles reads as one channel and a block of field tiles as one field.
##
## Runs as: static helper class, never instanced (all functions are static; textures are cached in [member _cache]).
## Uses: Image / ImageTexture / FastNoiseLite / Geometry2D (pure pixel drawing, no other scripts).
## Used by: WorldEnvironment.gd (ground decals and plants for each edited tile), Chief.gd (the work-tile marker).
## Add here: pixel art for a new ground mark or plant stage; a new material ramp.
## Not here: what edits exist and how they change over time -> sim/world/terrain_edits.gd; where edits are stored,
##           placed and saved -> WorldEnvironment.gd; the natural ground and biome art -> BiomeArt.gd.

## Texels per world pixel.
const ART: int = 2
## Tile size in texels.
const S: int = 32
## Bump when the art changes.
const VERSION: int = 9
## Direction the light comes from (x, y on screen, z up); the world is lit from the upper left.
const LIGHT := Vector3(-0.62, -0.62, 0.48)
## 4x4 Bayer ordered-dither matrix (values 0..15) used to blend between two palette tones.
const BAYER: Array[float] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
## Material ramps, dark to light, darks toward purple and lights toward yellow.
## Dry soil ramp.
const SOIL: Array[Color] = [Color("#2b1b1d"), Color("#45291f"), Color("#633e27"), Color("#835a33"), Color("#a27744"), Color("#c19a5c")]
## Wet soil ramp (damp ground beside water).
const SOIL_WET: Array[Color] = [Color("#1f1519"), Color("#311f1e"), Color("#472d24"), Color("#61412d"), Color("#7c5737")]
## Water ramp for a flooded ditch.
const WATER: Array[Color] = [Color("#1b4670"), Color("#256f9c"), Color("#3497c2"), Color("#55bcdb"), Color("#8fdaea"), Color("#e2f8f5")]
## Grass ramp (also young crops and leaves).
const GRASS: Array[Color] = [Color("#22371f"), Color("#2f5226"), Color("#44712f"), Color("#5f913b"), Color("#86b04c"), Color("#b6cf6a")]
## Ramp for growing stalks.
const STALK: Array[Color] = [Color("#3b4a1f"), Color("#5a6a26"), Color("#7f8a31"), Color("#a9a63f"), Color("#d0c25a")]
## Ramp for ripe grain heads.
const GRAIN: Array[Color] = [Color("#6b4317"), Color("#94631d"), Color("#bf8c27"), Color("#deb23e"), Color("#f4d974")]
## Ramp for tree bark and the sapling stake.
const BARK: Array[Color] = [Color("#2a1c1b"), Color("#45302a"), Color("#654634"), Color("#866143")]
## Ramp for fence planks.
const PLANK: Array[Color] = [Color("#3a2620"), Color("#5e4130"), Color("#87613f"), Color("#b08656"), Color("#d2ae78")]
## Ramp for pebbles and stone.
const STONE: Array[Color] = [Color("#3a3640"), Color("#5c5860"), Color("#837d7c"), Color("#aaa196")]
## Ramp for paved (stone) roads.
const PAVE: Array[Color] = [Color("#2e2a36"), Color("#4a4550"), Color("#6b6468"), Color("#8f877f"), Color("#b3a998"), Color("#d3c9b2")]

## Finished textures by key (kind, mask, seed ...); key includes [constant VERSION] so old art is never reused.
static var _cache: Dictionary = {}
## Shared noise used by every painter; built on first use by [method _n].
static var _noise: FastNoiseLite = null


## The ground mark of [param kind] with neighbour [param mask]; [param wet] fills a ditch with water; [param seed] 0..3 varies it.
## [param kind] values are data ids: "parit" ditch, "gundukan" mound, "ladang" tilled field, "bibit" planting hole,
## "jalan" earth road, "jalan_batu" stone road, "pagar" trampled ground under a fence, "jembatan_v" /
## "jembatan_h" a plank bridge carrying a north-south / east-west road over water. Returns a cached 32x32 texture.
static func ground(kind: String, mask: int, wet: bool, seed: int) -> ImageTexture:
	var key: String = "g%d|%s|%d|%s|%d" % [VERSION, kind, mask, wet, seed]
	if not _cache.has(key):
		var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
		# one painter per kind; each draws into the empty image
		match kind:
			"parit":
				_paint_ditch(img, mask, wet, seed)
			"gundukan":
				_paint_mound(img, mask, seed)
			"ladang":
				_paint_field(img, mask, seed)
			"bibit":
				_paint_planting_hole(img, seed)
			"jalan":
				_paint_road(img, mask, seed)
			"jalan_batu":
				_paint_stone_road(img, mask, seed)
			"pagar":
				_paint_trampled(img, seed)
			"jembatan_v":
				_paint_bridge(img, mask, true, seed)
			"jembatan_h":
				_paint_bridge(img, mask, false, seed)
		# keep the finished texture (tagged with its art scale)
		_cache[key] = _tex(img)
	return _cache[key]


## What stands on the tile: a field's crop at [param stage] (0 sown .. 3 ripe), a sapling,
## or a fence piece (for "pagar", [param stage] is the neighbour mask).
static func plant(kind: String, stage: int, seed: int) -> ImageTexture:
	var key: String = "p%d|%s|%d|%d" % [VERSION, kind, stage, seed]
	if not _cache.has(key):
		# plants are 44 texels tall so a ripe crop can stand above its tile
		var img := Image.create(S, 44, false, Image.FORMAT_RGBA8)
		if kind == "bibit":
			_paint_sapling(img, seed)
		elif kind == "pagar":
			_paint_fence(img, stage, seed)
		else:
			_paint_crop(img, stage, seed)
		_cache[key] = _tex(img)
	return _cache[key]


## Corner brackets that mark the tile the player is about to work (world pixels: 20x20).
static func marker() -> ImageTexture:
	if not _cache.has("marker"):
		var img := Image.create(40, 40, false, Image.FORMAT_RGBA8)
		var lit := Color("#fff3c4")
		var dark := Color(0.1, 0.07, 0.12, 0.85)
		for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			for i in 10:
				for w in 2:
					var x: int = i if corner.x == 0 else 39 - i
					var y: int = w + 1 if corner.y == 0 else 38 - w
					var x2: int = w + 1 if corner.x == 0 else 38 - w
					var y2: int = i if corner.y == 0 else 39 - i
					img.set_pixel(x, y, lit)
					img.set_pixel(x2, y2, lit)
					img.set_pixel(x, clampi(y + (1 if corner.y == 0 else -1) * 2, 0, 39), dark)
					img.set_pixel(clampi(x2 + (1 if corner.x == 0 else -1) * 2, 0, 39), y2, dark)
		_cache["marker"] = _tex(img)
	return _cache["marker"]


# ------------------------------------------------------------------ helpers

## Wraps [param img] in a texture and tags it with the art scale (ART texels per world pixel) so callers can scale it down.
static func _tex(img: Image) -> ImageTexture:
	var t := ImageTexture.create_from_image(img)
	t.set_meta("art_scale", ART)
	return t


## The shared noise generator, created on first use (fixed seed so art is identical every run).
static func _n() -> FastNoiseLite:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 4127
		_noise.frequency = 0.09
		_noise.fractal_octaves = 3
	return _noise


## Ordered-dither threshold 0..1 for texel ([param x], [param y]).
static func _dith(x: int, y: int) -> float:
	return (BAYER[(y & 3) * 4 + (x & 3)] + 0.5) / 16.0


## Picks a colour from the ramp [param tones] (dark to light) at position [param t] 0..1, dithering between two neighbouring tones at texel ([param x], [param y]); [param sharp] makes the blend band narrower.
static func _ramp(tones: Array, t: float, x: int, y: int, sharp: float = 2.8) -> Color:
	var n: int = tones.size() - 1
	var f: float = clampf(t, 0.0, 0.9999) * n
	var i: int = int(f)
	var frac: float = clampf((f - i - 0.5) * sharp + 0.5, 0.0, 1.0)
	if i < n and frac > _dith(x, y):
		return tones[i + 1]
	return tones[i]


## Sets a pixel, ignoring coordinates outside the image.
static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


## Blend a shadow of strength [param a] into what is already at (x, y) (or lay it on empty).
static func _shade(img: Image, x: int, y: int, a: float) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	var c: Color = img.get_pixel(x, y)
	var sh := Color(0.12, 0.08, 0.16, a)
	if c.a <= 0.0:
		img.set_pixel(x, y, sh if _dith(x, y) < 0.75 else Color(0, 0, 0, 0))
	else:
		img.set_pixel(x, y, Color(c.r * (1.0 - a * 0.6), c.g * (1.0 - a * 0.6), c.b * (1.0 - a * 0.5), c.a))


## Distance from texel (x, y) to the band a mask draws: the tile centre joined to the middle
## of each connected edge. A tile with no neighbours is a short dash so it is not a dot.
static func _band_dist(x: float, y: float, mask: int) -> float:
	var c := Vector2(S * 0.5, S * 0.5)
	var p := Vector2(x, y)
	var ends: Array[Vector2] = []
	# each joined side runs to the neighbour's centre, so both tiles draw the same band
	if mask & 1: ends.append(Vector2(S * 0.5, -S * 0.5))
	if mask & 2: ends.append(Vector2(S * 1.5, S * 0.5))
	if mask & 4: ends.append(Vector2(S * 0.5, S * 1.5))
	if mask & 8: ends.append(Vector2(-S * 0.5, S * 0.5))
	# a filled corner (two joined sides and the diagonal): the square between the four
	# centres is all ditch, so a block of ditches is one wide pit with no island
	var corner: float = 1e9
	for q in 4:
		if mask & (16 << q):
			var o: Vector2 = [Vector2(0, -S), Vector2(0, 0), Vector2(-S, 0), Vector2(-S, -S)][q]
			var r := Rect2(c + o, Vector2(S, S))
			var dx: float = maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
			var dy: float = maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
			corner = minf(corner, sqrt(dx * dx + dy * dy))
	if ends.is_empty():
		ends = [Vector2(S * 0.22, S * 0.58), Vector2(S * 0.78, S * 0.42)]
	elif ends.size() == 1:
		# a dead end stops a little past the centre, rounded
		ends.append(c - (ends[0] - c).normalized() * 3.0)
	var best: float = corner
	for e in ends:
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, c, e).distance_to(p))
	return best


# ------------------------------------------------------------------ ditch

## Paints a ditch (dry, or filled with water if [param wet]) joined to neighbours by [param mask]: a distance field of the band gives the cut, the thrown-up bank and the lighting.
static func _paint_ditch(img: Image, mask: int, wet: bool, seed: int) -> void:
	var n: FastNoiseLite = _n()
	var ox: float = seed * 37.0
	var inner: float = 7.2
	var lip: float = 11.5
	var d: PackedFloat32Array = PackedFloat32Array()
	# distance field of the ditch band with a ragged edge
	d.resize(S * S)
	for y in S:
		for x in S:
			d[y * S + x] = _band_dist(x, y, mask) + 1.1 * n.get_noise_2d(x * 2.0 + ox, y * 2.0)
	for y in S:
		for x in S:
			var v: float = d[y * S + x]
			if v > lip:
				continue
			var gx: float = _dget(d, x + 1, y) - _dget(d, x - 1, y)
			var gy: float = _dget(d, x, y + 1) - _dget(d, x, y - 1)
			var gl: float = maxf(sqrt(gx * gx + gy * gy), 0.001)
			var nx: float = gx / gl
			var ny: float = gy / gl
			var tex: float = 0.22 * n.get_noise_2d(x * 6.0 + ox, y * 6.0)
			if v > inner:
				# thrown-up spoil on the rim: a low bank lit where it faces the light
				var k: float = (v - inner) / (lip - inner)
				var lam: float = -(nx * LIGHT.x + ny * LIGHT.y)
				var t: float = 0.55 + 0.45 * lam * (1.0 - k) + tex - 0.25 * k
				if k > 0.7 and _dith(x, y) < (k - 0.7) * 3.3:
					continue
				_put(img, x, y, _ramp(SOIL, t, x, y))
			else:
				# the cut: the wall nearer the light is in shade, the far wall catches it
				var depth: float = 1.0 - v / inner
				var lam2: float = nx * LIGHT.x + ny * LIGHT.y
				if wet and v < inner - 1.6:
					var wt: float = 0.55 + 0.2 * lam2 + 0.22 * n.get_noise_2d(x * 4.0 + ox, y * 9.0) - 0.12 * (1.0 - depth)
					var c: Color = _ramp(WATER, wt, x, y, 3.4)
					if n.get_noise_2d(x * 11.0 + ox, y * 5.0) > 0.42 and lam2 > -0.2:
						c = WATER[5]
					_put(img, x, y, c)
				else:
					var t2: float = 0.38 + 0.35 * lam2 - 0.2 * depth + tex
					_put(img, x, y, _ramp(SOIL_WET if wet else SOIL, t2 - (0.0 if wet else 0.08), x, y))
	# pebbles turned up on the bank
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + seed * 13 + mask
	for i in 3:
		var px: int = rng.randi_range(2, S - 4)
		var py: int = rng.randi_range(2, S - 4)
		var dv: float = d[py * S + px]
		if dv > inner + 1.0 and dv < lip - 1.0:
			_pebble(img, px, py, rng.randi_range(0, 1))


## Reads a value of the S x S field [param d] at ([param x], [param y]), clamping to the edges.
static func _dget(d: PackedFloat32Array, x: int, y: int) -> float:
	return d[clampi(y, 0, S - 1) * S + clampi(x, 0, S - 1)]


## Draws a small pebble at ([param x], [param y]); [param big] 1 adds a second row of texels.
static func _pebble(img: Image, x: int, y: int, big: int) -> void:
	_put(img, x, y, STONE[2])
	_put(img, x + 1, y, STONE[1])
	if big:
		_put(img, x, y - 1, STONE[3])
		_put(img, x + 1, y - 1, STONE[2])
	_put(img, x + 1, y + 1, Color(0.12, 0.08, 0.14, 0.6))
	_put(img, x + 2, y + 1, Color(0.12, 0.08, 0.14, 0.4))


# ------------------------------------------------------------------ mound

## Paints a heap of earth: a height field from the band distance, a cast shadow to the lower right, then lit soil with grass at the foot and a few pebbles.
static func _paint_mound(img: Image, mask: int, seed: int) -> void:
	var n: FastNoiseLite = _n()
	var ox: float = seed * 51.0
	var r: float = 14.0 if mask == 0 else 11.0
	var h := PackedFloat32Array()
	h.resize(S * S)
	for y in S:
		for x in S:
			var dist: float = (_band_dist(x, y, mask) if mask != 0 else Vector2(x - S * 0.5, (y - S * 0.56) * 1.3).length())
			dist += 1.3 * n.get_noise_2d(x * 2.2 + ox, y * 2.2)
			var k: float = clampf(1.0 - dist / r, 0.0, 1.0)
			h[y * S + x] = k * k * (3.0 - 2.0 * k)
	# cast shadow first, down and to the right
	for y in S:
		for x in S:
			if h[y * S + x] <= 0.0 and _dget(h, x - 4, y - 3) > 0.04:
				_shade(img, x, y, 0.5)
	for y in S:
		for x in S:
			var hv: float = h[y * S + x]
			if hv <= 0.0:
				continue
			var hh: float = sqrt(hv)
			var gx: float = (_dget(h, x + 1, y) - _dget(h, x - 1, y)) * 6.0
			var gy: float = (_dget(h, x, y + 1) - _dget(h, x, y - 1)) * 6.0
			var nrm := Vector3(-gx, -gy, 1.0).normalized()
			var lam: float = nrm.dot(LIGHT.normalized())
			var t: float = 0.12 + 0.75 * lam + 0.18 * hh + 0.16 * n.get_noise_2d(x * 7.0 + ox, y * 7.0)
			# a dark crease where the heap meets the ground, on the shaded side
			if hv < 0.12 and lam < 0.45:
				t -= 0.25
			var c: Color = _ramp(SOIL, t, x, y)
			# grass creeping back over the foot of the heap
			if hv < 0.22 and n.get_noise_2d(x * 9.0 + ox, y * 9.0) > 0.12:
				c = _ramp(GRASS, t - 0.05, x, y)
			_put(img, x, y, c)
	var rng := RandomNumberGenerator.new()
	rng.seed = 400 + seed * 7 + mask
	for i in 4:
		var px: int = rng.randi_range(4, S - 6)
		var py: int = rng.randi_range(4, S - 6)
		if h[py * S + px] > 0.35:
			_pebble(img, px, py, rng.randi_range(0, 1))


# ------------------------------------------------------------------ field

## Paints a tilled field piece: furrows run east-west, edges fray where [param mask] has no neighbouring field, clods sit on the ridges.
static func _paint_field(img: Image, mask: int, seed: int) -> void:
	var n: FastNoiseLite = _n()
	var ox: float = seed * 23.0
	for y in S:
		for x in S:
			# open sides fray: an inset with a ragged edge where no field continues
			var inset: float = 1e9
			if not (mask & 1): inset = minf(inset, float(y))
			if not (mask & 2): inset = minf(inset, float(S - 1 - x))
			if not (mask & 4): inset = minf(inset, float(S - 1 - y))
			if not (mask & 8): inset = minf(inset, float(x))
			if inset < 2.5 + 1.8 * (n.get_noise_2d(x * 3.0 + ox, y * 3.0) + 0.5):
				continue
			# furrows run east-west: a lit ridge, then the dark trough below it
			var row: float = fposmod(float(y) + 1.6 * n.get_noise_2d(x * 0.9 + ox, float(y / 8) * 17.0), 8.0)
			var t: float
			if row < 2.0:
				t = 0.72
			elif row < 4.0:
				t = 0.55
			elif row < 6.0:
				t = 0.36
			else:
				t = 0.18
			t += 0.16 * n.get_noise_2d(x * 8.0 + ox, y * 8.0)
			_put(img, x, y, _ramp(SOIL_WET if row >= 6.0 else SOIL, t, x, y))
	# clods on the ridges
	var rng := RandomNumberGenerator.new()
	rng.seed = 700 + seed * 11 + mask
	for i in 6:
		var px: int = rng.randi_range(3, S - 4)
		var py: int = int(rng.randi_range(0, 3)) * 8 + 1
		if img.get_pixel(px, py).a > 0.0:
			_put(img, px, py, SOIL[5])
			_put(img, px + 1, py + 1, SOIL[1])


## Paints the small hole in which a sapling is planted, centred low in the tile.
static func _paint_planting_hole(img: Image, seed: int) -> void:
	var n: FastNoiseLite = _n()
	for y in S:
		for x in S:
			var dx: float = (x - S * 0.5) / 9.0
			var dy: float = (y - S * 0.72) / 4.5
			var dist: float = sqrt(dx * dx + dy * dy) + 0.15 * n.get_noise_2d(x * 4.0 + seed * 9.0, y * 4.0)
			if dist > 1.0:
				continue
			var t: float = 0.5 - 0.35 * dx * LIGHT.x * -1.0 + 0.3 * (1.0 - dist) + 0.18 * n.get_noise_2d(x * 9.0, y * 9.0)
			_put(img, x, y, _ramp(SOIL, t - (0.25 if dist < 0.45 else 0.0), x, y))


# ------------------------------------------------------------------ road and pen

## A trodden earth road: a band joining its neighbours, dusty in the middle where feet and
## carts wear it, with ruts, pebbles and grass fraying in at the edges.
static func _paint_road(img: Image, mask: int, seed: int) -> void:
	var n: FastNoiseLite = _n()
	var ox: float = seed * 29.0
	var half: float = 10.5
	for y in S:
		for x in S:
			var v: float = _band_dist(x, y, mask) + 1.4 * n.get_noise_2d(x * 2.5 + ox, y * 2.5)
			if v > half:
				continue
			var k: float = v / half
			if k > 0.8 and _dith(x, y) < (k - 0.8) * 5.0:
				continue
			var t: float = 0.68 - 0.3 * k + 0.2 * n.get_noise_2d(x * 7.0 + ox, y * 7.0)
			# two ruts along the way, a tone darker
			if absf(v - half * 0.45) < 0.8 and n.get_noise_2d(x * 3.0, y * 3.0 + ox) > -0.3:
				t -= 0.22
			var c: Color = _ramp(SOIL, t, x, y)
			if k > 0.62 and n.get_noise_2d(x * 9.0 + ox, y * 9.0) > 0.25:
				c = _ramp(GRASS, 0.5 + 0.2 * n.get_noise_2d(x * 4.0, y * 4.0), x, y)
			_put(img, x, y, c)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1700 + seed * 5 + mask
	for i in 3:
		var px: int = rng.randi_range(4, S - 5)
		var py: int = rng.randi_range(4, S - 5)
		if _band_dist(px, py, mask) < half * 0.6:
			_pebble(img, px, py, 0)


## A road laid in stone (town eras): setts in courses across the band, each lit on its top
## and left edges, between kerbs of long stones; grass in the joints at the edges.
static func _paint_stone_road(img: Image, mask: int, seed: int) -> void:
	var n: FastNoiseLite = _n()
	var half: float = 11.0
	for y in S:
		for x in S:
			var v: float = _band_dist(x, y, mask) + 0.5 * n.get_noise_2d(x * 3.0 + seed * 11.0, y * 3.0)
			if v > half:
				continue
			var k: float = v / half
			var t: float
			if k > 0.84:
				# kerb stones
				var seg: int = (x + y) / 9
				t = 0.62 - 0.08 * float(seg % 2) - (0.3 if (x + y) % 9 == 0 else 0.0) - (0.2 if k > 0.95 else 0.0)
			else:
				var row: int = (y + seed * 3) / 5
				var sy: int = (y + seed * 3) % 5
				var sw: int = 6 + (row * 7 + seed) % 3
				var xo: int = x + (row % 2) * 3 + seed * 5
				var sx: int = xo % sw
				var cell: int = (xo / sw) * 31 + row * 17 + seed
				t = 0.52 + 0.18 * (fposmod(sin(float(cell) * 12.9898) * 43758.5, 1.0) - 0.5)
				if sy == 4 or sx == sw - 1:
					t = 0.08
				else:
					if sy == 0:
						t += 0.14
					elif sy == 3:
						t -= 0.08
					if sx == 0:
						t += 0.06
				t += 0.05 * n.get_noise_2d(x * 6.0, y * 6.0)
			var c: Color = _ramp(PAVE, t, x, y)
			if t < 0.1 and k > 0.5 and n.get_noise_2d(x * 5.0 + seed, y * 5.0) > 0.2:
				c = _ramp(GRASS, 0.45, x, y)
			_put(img, x, y, c)


## A piece of plank bridge over water. [param along_y] true: the road runs north-south, so
## the planks lie east-west; false: it runs east-west and the planks lie north-south.
## Where [param mask] (N=1 E=2 S=4 W=8, bridge or road on that side) has no neighbour
## across the road, the deck ends in a stringer beam with a post-and-rail guard; on the
## south side of an east-west bridge the beam's face shows, with posts going down into the
## water and the deck's shadow on it. Lit from the upper left.
static func _paint_bridge(img: Image, mask: int, along_y: bool, seed: int) -> void:
	var n: FastNoiseLite = _n()
	# the deck: planks 5 texels wide across the road, a dark seam between them, nail heads
	# near both ends, worn lighter down the middle where carts run
	for y in S:
		for x in S:
			var u: int = y if along_y else x     # along the road
			var w: int = x if along_y else y     # across the road
			var plank: int = (u + seed * 2) / 5
			var pu: int = (u + seed * 2) % 5
			var tone: float = 0.5 + 0.16 * (fposmod(sin(float(plank * 17 + seed * 5 + (w / 16) * 3) * 12.9898) * 43758.5, 1.0) - 0.5)
			tone += 0.06 * n.get_noise_2d(x * 4.0 + seed * 9.0, y * 0.8) + 0.03 * n.get_noise_2d(x * 9.0, y * 9.0)
			if pu == 4:
				tone = 0.06
			elif pu == 0:
				tone += 0.12
			elif pu == 3:
				tone -= 0.07
			# end grain and nails where the plank sits on the stringers
			if (w % 16 == 3 or w % 16 == 12) and pu == 2:
				tone = 0.2
			# light from the upper left: the west half of a north-south deck a touch brighter
			tone += 0.04 * (1.0 - float(x) / float(S)) - 0.03 * float(y) / float(S)
			_put(img, x, y, _ramp(PLANK, tone, x, y))
	var open_w: bool = not (mask & 8)
	var open_e: bool = not (mask & 2)
	var open_n: bool = not (mask & 1)
	var open_s: bool = not (mask & 4)
	if along_y:
		# side stringers and guard rails on the open west/east edges
		for side in [[open_w, 0], [open_e, S - 5]]:
			if not side[0]:
				continue
			var x0: int = int(side[1])
			for y in S:
				for k in 5:
					var t2: float = 0.64 - 0.11 * float(k) if x0 == 0 else 0.46 - 0.08 * float(k)
					if k == 0 or k == 4:
						t2 -= 0.2
					_put(img, x0 + k, y, _ramp(PLANK, t2, x0 + k, y))
			# posts every 16 texels, lit on the left face
			for py in [6, 22]:
				for yy in range(py - 3, py + 3):
					for k in range(1, 4):
						_put(img, x0 + k, yy, _ramp(BARK, 0.8 - 0.2 * float(k), x0 + k, yy))
				_put(img, x0 + 1, py - 3, PLANK[4])
			# the rail's shadow falls east onto the deck
			if x0 == 0:
				for y in S:
					_shade(img, 5, y, 0.35)
					_shade(img, 6, y, 0.18)
	else:
		if open_n:
			# north edge: the far stringer and rail, seen from above
			for x in S:
				for k in 5:
					var t3: float = 0.7 - 0.1 * float(k) - (0.22 if k == 4 else 0.0)
					_put(img, x, k, _ramp(PLANK, t3, x, k))
			for px in [6, 22]:
				for yy in range(0, 5):
					for k in range(px - 1, px + 2):
						_put(img, k, yy, _ramp(BARK, 0.75 - 0.18 * float(k - px + 1), k, yy))
			for x in S:
				_shade(img, x, 5, 0.32)
				_shade(img, x, 6, 0.16)
		if open_s:
			# south edge: the near rail on top of the beam, the beam's face in shade, posts
			# down into the water, and the deck's shadow on the water under it
			var top: int = S - 12
			for x in S:
				for k in 3:
					_put(img, x, top + k, _ramp(PLANK, 0.74 - 0.14 * float(k), x, top + k))
				for k in range(3, 8):
					var t4: float = 0.34 - 0.03 * float(k) + 0.04 * n.get_noise_2d(x * 3.0, k * 3.0)
					_put(img, x, top + k, _ramp(PLANK, t4, x, top + k))
				_put(img, x, top + 8, PLANK[0])
				for k in range(9, 12):
					_put(img, x, top + k, Color(0, 0, 0, 0))
					_shade(img, x, top + k, 0.5 - 0.12 * float(k - 9))
			for px in [7, 23]:
				for yy in range(top - 4, S):
					for k in range(px - 1, px + 2):
						var t5: float = 0.62 - 0.2 * float(k - px + 1) - (0.25 if yy > top + 8 else 0.0)
						_put(img, k, yy, _ramp(BARK, t5, k, yy))


## Bare, hoof-marked earth inside and under a fence.
static func _paint_trampled(img: Image, seed: int) -> void:
	var n: FastNoiseLite = _n()
	for y in S:
		for x in S:
			var e: float = n.get_noise_2d(x * 0.9 + seed * 17.0, y * 0.9) + 0.25 * n.get_noise_2d(x * 3.0, y * 3.0)
			if e < -0.05:
				continue
			var t: float = 0.42 + 0.25 * n.get_noise_2d(x * 2.0, y * 2.0 + seed) + (0.12 if e > 0.25 else 0.0)
			_put(img, x, y, _ramp(SOIL, t, x, y))


## A fence piece: a split post at the tile centre with two rails to each neighbouring piece
## ([param mask] N=1 E=2 S=4 W=8). Lit from the left; rails cast a thin shadow.
static func _paint_fence(img: Image, mask: int, seed: int) -> void:
	var h: int = img.get_height()
	var cx: int = S / 2
	var base: int = h - 16
	var post_h: int = 17 + (seed % 2)
	var rails: Array[int] = [base - 6, base - 13]
	# rails east and west run across the picture
	for side in [[2, 1], [8, -1]]:
		if not (mask & int(side[0])):
			continue
		var dir: int = int(side[1])
		for ry in rails:
			for i in range(1, S / 2 + 1):
				var x: int = cx + dir * i
				var sag: int = 1 if (i > 5 and i < 12) else 0
				_put(img, x, ry + sag, PLANK[4] if (x + seed) % 7 else PLANK[3])
				_put(img, x, ry + sag + 1, PLANK[2])
				_put(img, x, ry + sag + 2, PLANK[0])
				_put(img, x + 1, ry + sag + 4, Color(0.12, 0.08, 0.14, 0.35))
	# rails north and south go into the picture: they rise toward the far post
	for side in [[1, -1], [4, 1]]:
		if not (mask & int(side[0])):
			continue
		var dir2: int = int(side[1])
		for ry in rails:
			for i in range(1, 17):
				var y: int = ry + dir2 * i
				_put(img, cx - 1, y, PLANK[4])
				_put(img, cx, y, PLANK[3])
				_put(img, cx + 1, y, PLANK[1])
	# the post, drawn last so it stands in front of its own rails
	for i in post_h:
		var y2: int = base - i
		_put(img, cx - 1, y2, PLANK[3])
		_put(img, cx, y2, PLANK[2])
		_put(img, cx + 1, y2, PLANK[1])
		_put(img, cx + 2, y2, PLANK[0])
	_put(img, cx - 1, base - post_h, PLANK[4])
	_put(img, cx, base - post_h, PLANK[4])
	_put(img, cx + 1, base - post_h, PLANK[3])
	_put(img, cx + 2, base - post_h, PLANK[1])
	for i in 4:
		_put(img, cx + 2 + i, base + 1, Color(0.12, 0.08, 0.14, 0.45 - i * 0.08))


# ------------------------------------------------------------------ plants

## Plants stand in two rows on the tile; the texture's bottom is the tile's bottom.
static func _paint_crop(img: Image, stage: int, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1300 + seed * 17 + stage
	var h: int = img.get_height()
	var rows: Array[int] = [h - 27, h - 17, h - 7]
	for ry in rows:
		var x: int = 3 + rng.randi_range(0, 2)
		while x < S - 2:
			match stage:
				0:
					_seedling_dots(img, x, ry, rng)
				1:
					_sprout(img, x, ry, rng)
				2:
					_tillers(img, x, ry, rng, false)
				_:
					_tillers(img, x, ry, rng, true)
			x += rng.randi_range(5, 7) if stage >= 2 else rng.randi_range(4, 6)


## Draws a freshly sown spot: two or three green dots at ([param x], [param y]); crop stage 0.
static func _seedling_dots(img: Image, x: int, y: int, rng: RandomNumberGenerator) -> void:
	_put(img, x, y, GRASS[3])
	_put(img, x, y - 1, GRASS[4])
	if rng.randf() < 0.5:
		_put(img, x + 1, y - 1, GRASS[2])


## Draws a young sprout at ([param x], [param y]) with two leaves; crop stage 1.
static func _sprout(img: Image, x: int, y: int, rng: RandomNumberGenerator) -> void:
	var tall: int = rng.randi_range(6, 8)
	for i in tall:
		_put(img, x, y - i, _ramp(GRASS, 0.45 + 0.08 * i, x, y - i))
	# two leaves, the left one lit
	for i in 3:
		_put(img, x - 1 - i, y - tall + 1 + i / 2, GRASS[4 if i == 0 else 3])
		_put(img, x + 1 + i, y - tall + 2 + i / 2, GRASS[2])
	_put(img, x + 1, y + 1, Color(0.12, 0.08, 0.14, 0.45))


## A clump of rice-like stems; ripe ones turn gold and bow under their grain heads.
static func _tillers(img: Image, x: int, y: int, rng: RandomNumberGenerator, ripe: bool) -> void:
	var stems: int = rng.randi_range(6, 8)
	var height: int = rng.randi_range(18, 22) if ripe else rng.randi_range(14, 17)
	# contact shadow down-right
	for i in 5:
		_put(img, x + 1 + i, y + 1, Color(0.12, 0.08, 0.14, 0.5 - i * 0.08))
	for s in stems:
		var spread: float = (float(s) - float(stems - 1) * 0.5) * 0.55
		var lean: float = spread + rng.randf_range(-0.3, 0.3)
		var hh: int = height - absi(int(spread * 2.0)) - rng.randi_range(0, 2)
		var lit: float = 0.25 if spread > 0.0 else 0.0
		var px: float = float(x)
		var top := Vector2i(x, y)
		for i in hh:
			var k: float = float(i) / float(hh)
			px = float(x) + lean * k * k * 4.0
			var tone: float = 0.3 + 0.5 * k - lit
			_put(img, int(round(px)), y - i, _ramp(STALK if ripe else GRASS, tone, int(px), y - i))
			top = Vector2i(int(round(px)), y - i)
		if ripe:
			# the head droops from the top toward the side the stem leans
			var dir: int = 1 if lean >= 0.0 else -1
			for j in 5:
				var gx: int = top.x + dir * (j / 2 + 1)
				var gy: int = top.y + j
				var gt: float = 0.75 - 0.12 * j - (0.2 if dir > 0 else 0.0)
				_put(img, gx, gy, _ramp(GRAIN, gt, gx, gy))
				if j % 2 == 0:
					_put(img, gx + dir, gy, _ramp(GRAIN, gt - 0.2, gx, gy))
		else:
			# a long leaf blade arching out
			var dir2: int = 1 if lean >= 0.0 else -1
			for j in 4:
				_put(img, top.x + dir2 * (j + 1), top.y + 2 + j / 2, GRASS[4 if dir2 < 0 else 2])


## Paints a sapling: shadow, a thin kinked trunk, a supporting stake and overlapping leaf clumps at the top.
static func _paint_sapling(img: Image, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2100 + seed
	var h: int = img.get_height()
	var bx: int = S / 2
	var by: int = h - 6
	for i in 6:
		_put(img, bx + 1 + i, by + 1, Color(0.12, 0.08, 0.14, 0.5 - i * 0.07))
	# a thin trunk, lit on the left, with a kink
	var height: int = 18
	var x: float = float(bx)
	for i in height:
		x += rng.randf_range(-0.25, 0.25) if i > 3 else 0.0
		_put(img, int(x), by - i, BARK[3])
		_put(img, int(x) + 1, by - i, BARK[1])
	# a stake tied to it
	for i in 13:
		_put(img, bx + 4, by - i, BARK[2] if i % 4 else BARK[0])
	_put(img, bx + 3, by - 9, Color("#c9b483"))
	_put(img, bx + 2, by - 9, Color("#c9b483"))
	# leaves: overlapping lit clumps, back ones darker
	var tip := Vector2(x, by - height)
	var clumps: Array = [[-4, 2, 4.2, -0.15], [4, 3, 4.0, -0.18], [0, -2, 4.8, -0.05], [-3, -4, 3.6, 0.05], [3, -5, 3.4, 0.0], [-1, -7, 3.0, 0.12]]
	for c in clumps:
		_leaf_clump(img, tip.x + float(c[0]), tip.y + float(c[1]), float(c[2]), float(c[3]), seed)


## Draws one lit leaf clump of radius [param r] centred at ([param cx], [param cy]); [param bias] shifts its tone (negative = darker, back clumps).
static func _leaf_clump(img: Image, cx: float, cy: float, r: float, bias: float, seed: int) -> void:
	var n: FastNoiseLite = _n()
	for y in range(int(cy - r * 1.4) - 1, int(cy + r * 1.4) + 2):
		for x in range(int(cx - r * 1.4) - 1, int(cx + r * 1.4) + 2):
			var dx: float = (x - cx) / r
			var dy: float = (y - cy) / r
			var dist: float = sqrt(dx * dx + dy * dy)
			var edge: float = 1.0 + 0.32 * n.get_noise_2d(x * 3.1 + cx * 13.0 + seed, y * 3.1 + cy * 7.0)
			if dist > edge:
				continue
			var nz: float = sqrt(maxf(0.0, 1.0 - minf(1.0, dist * dist)))
			var lam: float = dx * LIGHT.x + dy * LIGHT.y + nz * LIGHT.z
			var t: float = 0.5 + 0.55 * lam + bias + 0.3 * n.get_noise_2d(x * 5.0, y * 5.0)
			if dist > edge - 0.18 and lam < 0.15:
				t -= 0.3
			_put(img, x, y, _ramp(GRASS, t, x, y))


# ------------------------------------------------------------------ city streets

## Asphalt ramp (dark blue-grey, worn lighter in the wheel tracks).
const ASPHALT: Array[Color] = [Color("#1c1d27"), Color("#272934"), Color("#343743"), Color("#444755"), Color("#575a66"), Color("#6e7079")]
## Road paint: white and its shade.
const PAINT: Array[Color] = [Color("#8d8f92"), Color("#c9c8c0"), Color("#ecebe2"), Color("#fbfaf2")]
## Sidewalk slabs (warm grey concrete).
const SLAB: Array[Color] = [Color("#4b4650"), Color("#6c6669"), Color("#8f8884"), Color("#aea69c"), Color("#c9c0b1"), Color("#e0d8c6")]
## Kerb stones (granite).
const KERB: Array[Color] = [Color("#25232d"), Color("#3c3a45"), Color("#5a5862"), Color("#7d7a82"), Color("#a4a0a4"), Color("#cfcac8")]
## Rail steel.
const STEEL: Array[Color] = [Color("#1e1c24"), Color("#3a3740"), Color("#5f5b62"), Color("#8f8a8c"), Color("#c9c4bf"), Color("#f2eee6")]
## Ballast gravel under a track.
const BALLAST: Array[Color] = [Color("#2c2830"), Color("#463f45"), Color("#625a5c"), Color("#827a76"), Color("#a29891")]


## The texture of a city ground piece: "aspal" an asphalt lane ([param ax] its road: 1
## north-south, 2 east-west, 3 a crossroads; [param ln] its lane across the road; [param
## zebra] a crossing), "trotoar" a sidewalk ([param mask] the sides where the road is, a
## kerb there), "rel" a railway track ([param mask] its joins, [param ln] 1 laid in a road).
## Cached 32x32.
static func street(kind: String, mask: int, ax: int, ln: int, zebra: bool, seed: int) -> ImageTexture:
	var key: String = "s%d|%s|%d|%d|%d|%s|%d" % [VERSION, kind, mask, ax, ln, zebra, seed]
	if not _cache.has(key):
		var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
		match kind:
			"aspal":
				_paint_asphalt(img, ax, ln, zebra, seed)
			"trotoar":
				_paint_sidewalk(img, mask, seed)
			"rel":
				_paint_rail(img, mask, ln == 1, seed)
		_cache[key] = _tex(img)
	return _cache[key]


## Asphalt: a fine dark grain with lighter worn tracks where the wheels run and a crack or
## patch here and there; the centre lane carries the dashed centre line, the outer lanes a
## thin edge line, a crossing white bars along the traffic. Lit flat (a road is level).
static func _paint_asphalt(img: Image, ax: int, ln: int, zebra: bool, seed: int) -> void:
	var n: FastNoiseLite = _n()
	var ox: float = float(seed) * 37.0
	for y in S:
		for x in S:
			# u runs along the road, v across it
			var u: int = x if ax != 1 else y
			var v: int = y if ax != 1 else x
			var t: float = 0.46 + 0.06 * n.get_noise_2d(x * 4.0 + ox, y * 4.0) + 0.08 * (fposmod(sin(float(x * 57 + y * 131 + seed) * 12.9898) * 43758.5, 1.0) - 0.5)
			if ax != 3 and (ln == 0 or ln == 2) and absf(float(v) - 16.0) < 6.0:
				t += 0.06   # the wheels' polish
			if n.get_noise_2d(x * 1.2 + ox, y * 1.2 - ox) > 0.55:
				t -= 0.12   # a patch of newer tar
			_put(img, x, y, _ramp(ASPHALT, t, x, y))
			if ax == 3:
				continue
			var paint: float = -1.0
			if zebra:
				# bars along the traffic, across the whole lane
				if posmod(v + 1, 8) < 4 and u > 1 and u < S - 2:
					paint = 0.8
			elif ln == 1 and absf(float(v) - 15.5) < 1.0 and u >= 4 and u < 24:
				paint = 0.85   # the dashed centre line
			elif ln == 0 and v >= 2 and v <= 3:
				paint = 0.55   # the edge line by the kerb
			elif ln == 2 and v >= 28 and v <= 29:
				paint = 0.55
			if paint > 0.0:
				# worn paint: the asphalt grain shows through in spots
				if n.get_noise_2d(x * 9.0 + ox, y * 9.0) > 0.45:
					continue
				var tw: float = paint + 0.15 * n.get_noise_2d(x * 6.0, y * 6.0 + ox)
				_put(img, x, y, _ramp(PAINT, tw, x, y))
	# a hairline crack
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + seed
	if rng.randf() < 0.35 and not zebra:
		var p := Vector2(rng.randf_range(4, 28), rng.randf_range(4, 28))
		var d := Vector2.RIGHT.rotated(rng.randf() * TAU)
		for i in 12:
			p += (d + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6))).normalized()
			_put(img, int(p.x), int(p.y), ASPHALT[0])


## A sidewalk: square concrete slabs, each lit on its top and left edges with a dark joint,
## worn and stained a little; along every side in [param road_mask] (N=1 E=2 S=4 W=8) a
## granite kerb, its top lit, and on the south side its face and the shadow it throws on
## the road side.
static func _paint_sidewalk(img: Image, road_mask: int, seed: int) -> void:
	var n: FastNoiseLite = _n()
	for y in S:
		for x in S:
			var sx: int = x % 16
			var sy: int = y % 16
			var cell: int = (x / 16) * 7 + (y / 16) * 13 + seed * 3
			var t: float = 0.6 + 0.1 * (fposmod(sin(float(cell) * 78.233) * 43758.5, 1.0) - 0.5) + 0.05 * n.get_noise_2d(x * 5.0 + seed, y * 5.0)
			if sx == 15 or sy == 15:
				t = 0.12
			elif sy == 0 or sx == 0:
				t += 0.12
			elif sy == 14 or sx == 14:
				t -= 0.08
			if n.get_noise_2d(x * 2.0 + seed * 9.0, y * 2.0) > 0.6:
				t -= 0.1   # a stain
			_put(img, x, y, _ramp(SLAB, t, x, y))
	# kerbs along the road sides
	for y in S:
		for x in S:
			var k: float = -1.0
			if road_mask & 1 and y < 4:
				k = 0.75 if y < 2 else 0.5
			if road_mask & 4 and y >= S - 6:
				k = 0.72 if y < S - 4 else (0.32 if y < S - 1 else 0.1)
			if road_mask & 8 and x < 4:
				k = 0.78 if x < 2 else 0.55
			if road_mask & 2 and x >= S - 4:
				k = 0.5 if x < S - 2 else 0.3
			if k >= 0.0:
				if (x + y) % 12 == 0:
					k -= 0.25   # joint between kerb stones
				_put(img, x, y, _ramp(KERB, k, x, y))


## A railway track running east-west (joined by [param mask] E=2, W=8): wooden sleepers on
## gravel ballast, or set in the road surface where it crosses one ([param in_road]), and
## two steel rails with a bright worn top and a shadow under their south side.
static func _paint_rail(img: Image, mask: int, in_road: bool, seed: int) -> void:
	var n: FastNoiseLite = _n()
	for y in S:
		for x in S:
			var t: float
			var c: Color
			if in_road:
				t = 0.44 + 0.06 * n.get_noise_2d(x * 4.0 + seed, y * 4.0)
				c = _ramp(ASPHALT, t, x, y)
			else:
				t = 0.5 + 0.22 * (fposmod(sin(float(x * 31 + y * 17 + seed) * 12.9898) * 43758.5, 1.0) - 0.5) - 0.18 * absf(float(y) - 16.0) / 16.0
				c = _ramp(BALLAST, t, x, y)
				if y >= 5 and y <= 27 and posmod(x + 2, 8) < 4:
					# a sleeper, lit on its top edge
					var st: float = 0.55 + 0.1 * n.get_noise_2d(x * 3.0, y * 8.0 + seed) + (0.15 if y == 5 else (-0.2 if y >= 26 else 0.0)) - (0.1 if posmod(x + 2, 8) == 3 else 0.0)
					c = _ramp(PLANK, st * 0.85, x, y)
			_put(img, x, y, c)
	for ry in [9, 21]:
		for x in S:
			_put(img, x, ry - 1, _ramp(STEEL, 0.95, x, ry - 1))
			_put(img, x, ry, _ramp(STEEL, 0.6, x, ry))
			_put(img, x, ry + 1, _ramp(STEEL, 0.25, x, ry + 1))
			_shade(img, x, ry + 2, 0.35)


## A street lamp, 24 texels wide and 96 tall, its foot at the bottom middle: [param style]
## 0 a gas lamp (black cast iron, a glass lantern), 1 an electric lamp (a grey pole curving
## over the road to a lamp head). [param lit] paints the glass glowing.
static func lamp(style: int, lit: bool) -> ImageTexture:
	var key: String = "l%d|%d|%s" % [VERSION, style, lit]
	if not _cache.has(key):
		var img := Image.create(24, 96, false, Image.FORMAT_RGBA8)
		var glow: Array[Color] = [Color("#7a5a2a"), Color("#c99439"), Color("#f4d27a"), Color("#fff4c8")]
		var dark_glass: Array[Color] = [Color("#1b2236"), Color("#2c3954"), Color("#4a5d7e"), Color("#8ea6c4")]
		if style == 0:
			# base, fluted post, cross bar, lantern with a cap
			for y in range(86, 96):
				for x in range(7, 17):
					_put(img, x, y, _ramp(STEEL, 0.38 - 0.25 * float(x - 7) / 10.0 + (0.15 if y == 86 else 0.0), x, y))
			for y in range(30, 86):
				for x in range(10, 14):
					_put(img, x, y, _ramp(STEEL, 0.42 - 0.3 * float(x - 10) / 4.0, x, y))
			for x in range(5, 19):
				_put(img, x, 30, STEEL[3])
				_put(img, x, 31, STEEL[1])
			for y in range(14, 30):
				var hw: int = 5 - (y - 14) / 6
				for x in range(12 - hw, 12 + hw):
					var edge: bool = x == 12 - hw or x == 11 + hw or (y - 14) % 8 == 0
					_put(img, x, y, STEEL[1] if edge else (glow[2 if x < 12 else 1] if lit else dark_glass[2 if x < 12 else 1]))
			for y in range(9, 14):
				for x in range(12 - (y - 8), 12 + (y - 8)):
					_put(img, x, y, _ramp(STEEL, 0.35 - 0.2 * float(x - 4) / 16.0, x, y))
			_put(img, 12, 8, STEEL[3])
		else:
			for y in range(88, 96):
				for x in range(9, 15):
					_put(img, x, y, _ramp(STEEL, 0.5 - 0.3 * float(x - 9) / 6.0, x, y))
			for y in range(12, 88):
				for x in range(10, 13):
					_put(img, x, y, _ramp(STEEL, 0.62 - 0.35 * float(x - 10) / 3.0, x, y))
			# the arm curving out to the head over the road side
			for i in 12:
				var ax: int = 11 + i
				var ay: int = 12 - int(sqrt(float(i)) * 1.6)
				_put(img, ax, ay, STEEL[3])
				_put(img, ax, ay + 1, STEEL[1])
			for y in range(5, 10):
				for x in range(15, 24):
					_put(img, x, y, _ramp(STEEL, 0.55 - 0.2 * float(y - 5) / 5.0, x, y))
			for x in range(16, 23):
				_put(img, x, 10, glow[3] if lit else dark_glass[2])
				_put(img, x, 11, glow[2] if lit else dark_glass[1])
		_cache[key] = _tex(img)
	return _cache[key]
