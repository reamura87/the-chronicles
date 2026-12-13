class_name WorldGen
extends RefCounted
## Deterministic world generator: from one seed it builds the whole map (land, sea, climate,
## mountains, archipelagos) and answers per-tile questions (elevation, biome, ocean type).
##
## The world is a torus: tiles -16000 .. 15999 on each axis wrap at the edges. Y is latitude
## (Y = 0 equator/tropics, |Y| -> 16000 the poles). Continents come from layered noise bent by
## a domain warp and cut at a quantile so land is always ~LAND_FRACTION of the map; coasts are a
## signed distance to the sea plus fractal noise (bays, peninsulas, island chains). Biomes are
## NOT stored per cell: they are computed continuously from latitude, moisture and mountain
## strength, so borders flow naturally. All elevation is computed here so the menu preview
## equals the real world.
##
## Runs as: RefCounted; one instance per seed, cached by [method get_for_seed]. Its static
##          helpers (wrap_*, biome_color, classify...) need no instance.
## Uses: FastNoiseLite (all terrain noise); RandomNumberGenerator (archipelago placement).
## Used by: GameManager.gd (world seed -> generator), WorldEnvironment.gd (per-tile terrain,
##          biome), BiomeArt.gd / EnvironmentFX.gd / UniqueResources.gd (biome lookups),
##          MainMenu.gd / TitleScene.gd / LoadingScreen.gd (map preview image), sim/core/keyed_rng.gd
##          (wrapping), VillageDiplomacyManager.gd (torus distances).
## Add here: anything about the shape of the map: land/sea, climate, biome rules, elevation,
##           world-map colours, torus wrapping maths, spawn-point candidates.
## Not here: how a biome is drawn tile by tile -> BiomeArt.gd; weather/lighting -> EnvironmentFX.gd;
##           cultures/religions on the map -> CultureMap.gd; placed resources -> UniqueResources.gd.

## World width and height in tiles.
const SIZE: int = 32000
## Half the world in tiles: tile coordinates run -HALF .. HALF-1.
const HALF: int = 16000
## Half the world in chunks (a chunk is 16 tiles), so chunk coordinates run -HALF_CHUNKS .. HALF_CHUNKS-1.
const HALF_CHUNKS: int = 1000
## [constant SIZE] as a float, for noise and modulo maths.
const SIZE_F: float = 32000.0
## Resolution of the macro raster: R x R cells cover the whole world.
const R: int = 128
## Size of one macro cell in tiles (SIZE / R).
const CELL: float = 250.0
## Number of macro cells (R * R).
const N: int = 16384
## Share of the map that is land (Earth is ~0.29; this world is made wider).
const LAND_FRACTION: float = 0.45
## Land or sea patches smaller than this many cells (250 tiles each) are merged into what
## surrounds them, so continents read as solid masses, not scattered specks.
const MIN_PATCH_CELLS: int = 90
## Tiles per unit of 'v' on the coast curve (see [method coast_curve]).
const SD_SCALE: float = 4000.0
## Amplitude in tiles of the fine coast wiggle added to the signed distance to the sea.
const COAST_DETAIL: float = 320.0

# ---- Biome ids (stored in cbiome / obiome, returned by classify) ----
## Open ocean.
const OCEAN: int = 0
## Sea close to land (shelf).
const SEA: int = 1
## Archipelago zone (shallow sea with island chains).
const ARCHI: int = 2
## Cold land near the poles, drier side.
const TUNDRA: int = 3
## Cold forest belt.
const TAIGA: int = 4
## Mid-latitude forest, wet.
const TEMPERATE: int = 5
## Plains and steppe.
const GRASSLAND: int = 6
## Hot and dry.
const DESERT: int = 7
## Semi-arid mesas and cliffs.
const BADLANDS: int = 8
## Warm wet forest.
const TROPICAL: int = 9
## Equatorial wet forest.
const RAINFOREST: int = 10
## High ridges (mountain strength > 0.42).
const MOUNTAIN: int = 11
## Ice cap at the poles.
const POLAR: int = 12
## Number of biome ids; ids are 0 .. BIOME_COUNT-1.
const BIOME_COUNT: int = 13

## Player-facing biome names, indexed by biome id.
const BIOME_NAMES: Array[String] = [
	"Samudera", "Laut", "Kepulauan", "Tundra", "Taiga", "Hutan Beriklim Sedang",
	"Padang Rumput", "Gurun", "Badlands", "Hutan Tropis", "Hutan Hujan Tropis",
	"Pegunungan", "Kutub Es"
]

## Generators already built, keyed by seed. Only the latest is kept (it clears on a new seed).
static var _cache: Dictionary = {}

## The seed this world was generated from.
var world_seed: int = 0
# ---- Result of the last sample()/elevation() call (read directly to avoid allocations) ----
## Signed distance to the coast in tiles; positive = land, negative = sea.
var s_sd: float = 0.0
## [member s_sd] plus the coast wiggle (tiles); set by [method elevation] only.
var s_sd_eff: float = 0.0
## Moisture 0..1 at the sampled point.
var s_mois: float = 0.0
## Mountain strength 0..1.
var s_mt: float = 0.0
## Archipelago zone strength 0..1.
var s_arch: float = 0.0
## Effective latitude 0..1 (0 equator, 1 pole).
var s_lat: float = 0.0

# ---- Macro raster (R x R cells, index = row * R + column) ----
## 1 where the cell is land, 0 where it is sea.
var landc := PackedByteArray()
## Sea type per cell (OCEAN / SEA / ARCHI); [constant OCEAN] on land cells.
var obiome := PackedByteArray()
## Land biome per cell, used for spawn candidates (sea cells get the climate biome of their latitude).
var cbiome := PackedByteArray()

## Packed sampling fields, 5 floats per cell: signed distance, moisture, mountain, archipelago, latitude. Read by [method sample].
var _f := PackedFloat32Array()
## Signed distance to coast per cell (tiles; + land).
var _sd_r := PackedFloat32Array()
## Moisture per cell 0..1.
var _m_r := PackedFloat32Array()
## Mountain strength per cell 0..1.
var _mt_r := PackedFloat32Array()
## Archipelago zone strength per cell 0..1.
var _a_r := PackedFloat32Array()
## Latitude per cell 0..1.
var _lat_r := PackedFloat32Array()
## For sea cells: distance in cells to the nearest land.
var _do := PackedFloat32Array()

# ---- Noise generators (built in [method _make_noises]) ----
## Domain-warp noise for the continent shape (x offset).
var _nw1: FastNoiseLite
## Domain-warp noise for the continent shape (y offset).
var _nw2: FastNoiseLite
## Continent noise, large scale (dominant term).
var _na: FastNoiseLite
## Continent noise, medium scale (bays and gulfs).
var _nb: FastNoiseLite
## Continent noise, fine scale (inner seas).
var _nc: FastNoiseLite
## Moisture variation noise.
var _nm: FastNoiseLite
## Latitude wobble noise (bends the climate bands).
var _nl: FastNoiseLite
## Three octaves of ridged noise that form mountain ranges.
var _nr: Array[FastNoiseLite] = []
## Mask: where mountain ranges are allowed to appear.
var _nmask: FastNoiseLite
## Fine coastline wiggle noise (used in [method elevation]).
var _ncoast: FastNoiseLite
## Terrain relief noise per tile.
var _nelev: FastNoiseLite
## Island bump noise inside archipelago zones.
var _nisl: FastNoiseLite
## Small jitter on biome borders so they are not perfectly smooth.
var _nbio: FastNoiseLite


# ---- Static API ----
## The generator for [param p_seed], built once and cached (building runs the whole macro pass).
## Only one world is cached at a time. Called by GameManager.gd and the menus.
static func get_for_seed(p_seed: int) -> WorldGen:
	if _cache.has(p_seed):
		return _cache[p_seed]
	var g := WorldGen.new(p_seed)
	_cache.clear()
	_cache[p_seed] = g
	return g

## Wraps tile coordinate [param t] into -HALF .. HALF-1 (torus). Returns the wrapped tile.
static func wrap_tile(t: int) -> int:
	return posmod(t + HALF, SIZE) - HALF

## Wraps chunk coordinate [param c] into -HALF_CHUNKS .. HALF_CHUNKS-1. Returns the wrapped chunk.
static func wrap_chunk(c: int) -> int:
	return posmod(c + HALF_CHUNKS, HALF_CHUNKS * 2) - HALF_CHUNKS

## Wraps a pixel coordinate [param v] (16 px per tile) around the world. Returns the wrapped pixels.
static func wrap_px(v: float) -> float:
	return fposmod(v + float(HALF) * 16.0, SIZE_F * 16.0) - float(HALF) * 16.0

## Wraps a pixel position [param p] around the world on both axes.
static func wrap_pos(p: Vector2) -> Vector2:
	return Vector2(wrap_px(p.x), wrap_px(p.y))

## Shortest vector in pixels from [param a] to [param b] across the world seam.
static func torus_delta_px(a: Vector2, b: Vector2) -> Vector2:
	return wrap_pos(b - a)

## Shortest distance in pixels between [param a] and [param b] on the torus.
static func torus_dist_px(a: Vector2, b: Vector2) -> float:
	return torus_delta_px(a, b).length()

## Periodic noise: blends 4 shifted samples of [param n] so it joins smoothly across the world edges. Takes tile position [param x], [param y]; returns about -1..1.
static func pn(n: FastNoiseLite, x: float, y: float) -> float:
	var xx: float = fposmod(x, SIZE_F)
	var yy: float = fposmod(y, SIZE_F)
	var u: float = xx / SIZE_F
	var t: float = yy / SIZE_F
	var a: float = n.get_noise_2d(xx, yy)
	var b: float = n.get_noise_2d(xx - SIZE_F, yy)
	var c: float = n.get_noise_2d(xx, yy - SIZE_F)
	var d: float = n.get_noise_2d(xx - SIZE_F, yy - SIZE_F)
	var w1: float = (1.0 - u) * (1.0 - t)
	var w2: float = u * (1.0 - t)
	var w3: float = (1.0 - u) * t
	var w4: float = u * t
	return (a * w1 + b * w2 + c * w3 + d * w4) / sqrt(w1 * w1 + w2 * w2 + w3 * w3 + w4 * w4)

## Latitude 0..1 of tile row [param ty] (0 equator, 1 pole).
static func lat_of_tile(ty: int) -> float:
	return absf(float(wrap_tile(ty))) / float(HALF)

## Flat colour of biome [param b] (magenta for an unknown id); used by legends and debug views.
static func biome_color(b: int) -> Color:
	match b:
		0: return Color("#143a63")
		1: return Color("#1f6a9c")
		2: return Color("#3c8cbe")
		3: return Color("#b7c4b8")
		4: return Color("#2e5e45")
		5: return Color("#3f8a3a")
		6: return Color("#9bbf4a")
		7: return Color("#e0b868")
		8: return Color("#b5603a")
		9: return Color("#2a9d4a")
		10: return Color("#0f6b34")
		11: return Color("#7b7f88")
		12: return Color("#eef6fb")
	return Color.MAGENTA

## Base moisture 0..1 for latitude [param l]: wet equator, dry subtropics, wetter temperate, dry poles (piecewise linear).
static func lat_moisture(l: float) -> float:
	var pts: Array[Vector2] = [
		Vector2(0.0, 0.78), Vector2(0.12, 0.74), Vector2(0.30, 0.18), Vector2(0.48, 0.60),
		Vector2(0.62, 0.62), Vector2(0.78, 0.45), Vector2(0.90, 0.25), Vector2(1.0, 0.15)
	]
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if l <= b.x:
			return lerpf(a.y, b.y, (l - a.x) / (b.x - a.x))
	return pts[pts.size() - 1].y

## The land biome id for latitude [param lat], moisture [param m] and mountain strength [param mt] (all 0..1).
static func classify(lat: float, m: float, mt: float) -> int:
	if mt > 0.42:
		return MOUNTAIN
	if lat >= 0.92:
		return POLAR
	if lat >= 0.80:
		return TUNDRA
	if lat >= 0.62:
		return TAIGA if m >= 0.32 else TUNDRA
	if lat >= 0.38:
		if m >= 0.50:
			return TEMPERATE
		if m >= 0.30:
			return GRASSLAND
		if m >= 0.17:
			return BADLANDS
		return DESERT
	if lat >= 0.20:
		if m >= 0.62:
			return TROPICAL
		if m >= 0.36:
			return GRASSLAND
		if m >= 0.19:
			return BADLANDS
		return DESERT
	if m >= 0.66:
		return RAINFOREST
	if m >= 0.42:
		return TROPICAL
	if m >= 0.26:
		return GRASSLAND
	return DESERT

## Maps scaled signed coast distance [param v] to a base elevation: steep drop below the shore, a gentle rise inland.
static func coast_curve(v: float) -> float:
	if v >= 0.045:
		return 0.03 + 0.20 * smoothstep(0.045, 0.8, v)
	return -0.62 + 0.65 * smoothstep(-0.10, 0.045, v)


# ---- Construction ----
## Builds the whole world for [param p_seed]: noises, then land, climate fields, archipelagos, final packing.
func _init(p_seed: int = 1) -> void:
	world_seed = p_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(p_seed * 7919 + 13)
	_make_noises(p_seed)

	landc.resize(N)
	obiome.resize(N)
	cbiome.resize(N)
	_f.resize(N * 5)
	_sd_r.resize(N)
	_m_r.resize(N)
	_mt_r.resize(N)
	_a_r.resize(N)
	_lat_r.resize(N)

	_build_land()
	_build_fields()
	_archipelagos(rng)
	_finalize()


## A simplex-smooth noise with seed [param s], frequency [param freq] and [param octaves] octaves.
func _mk(s: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = s
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	return n


## Creates every FastNoiseLite used by the generator from base seed [param s].
func _make_noises(s: int) -> void:
	_nw1 = _mk(s + 11, 3.0 / SIZE_F, 2)
	_nw2 = _mk(s + 12, 3.0 / SIZE_F, 2)
	_na = _mk(s + 21, 2.0 / SIZE_F, 2)
	_nb = _mk(s + 22, 6.0 / SIZE_F, 3)
	_nc = _mk(s + 23, 13.0 / SIZE_F, 3)
	_nm = _mk(s + 31, 6.0 / SIZE_F, 3)
	_nl = _mk(s + 32, 5.0 / SIZE_F, 2)
	_nr.clear()
	_nr.append(_mk(s + 41, 7.0 / SIZE_F, 1))
	_nr.append(_mk(s + 42, 14.0 / SIZE_F, 1))
	_nr.append(_mk(s + 43, 28.0 / SIZE_F, 1))
	_nmask = _mk(s + 44, 4.0 / SIZE_F, 2)
	_ncoast = _mk(s + 51, 60.0 / SIZE_F, 3)
	_nelev = _mk(s, 0.0065, 4)
	_nisl = _mk(s + 6161, 0.011, 2)
	_nbio = _mk(s + 5252, 0.0011, 2)


## The value below which a fraction [param q] (0..1) of [param arr] lies (copy sorted; arr unchanged).
func _quantile(arr: PackedFloat32Array, q: float) -> float:
	var srt: PackedFloat32Array = arr.duplicate()
	srt.sort()
	return srt[clampi(int(float(srt.size() - 1) * q), 0, srt.size() - 1)]


## Chamfer distance on the wrapping grid, in cells: distance from every cell to the nearest cell whose
## landc equals [param src_val] (0 = to sea, 1 = to land). Returns an N-length array.
func _chamfer(src_val: int) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(N)
	for k in range(N):
		d[k] = 0.0 if landc[k] == src_val else 1.0e9
	var sq2: float = 1.41421
	for _it in range(3):
		for j in range(R):
			var jm: int = (j + R - 1) % R
			for i in range(R):
				var im: int = (i + R - 1) % R
				var ip: int = (i + 1) % R
				var k: int = j * R + i
				var best: float = d[k]
				best = minf(best, d[j * R + im] + 1.0)
				best = minf(best, d[jm * R + i] + 1.0)
				best = minf(best, d[jm * R + im] + sq2)
				best = minf(best, d[jm * R + ip] + sq2)
				d[k] = best
		for j2 in range(R - 1, -1, -1):
			var jp: int = (j2 + 1) % R
			for i2 in range(R - 1, -1, -1):
				var im2: int = (i2 + R - 1) % R
				var ip2: int = (i2 + 1) % R
				var k2: int = j2 * R + i2
				var best2: float = d[k2]
				best2 = minf(best2, d[j2 * R + ip2] + 1.0)
				best2 = minf(best2, d[jp * R + i2] + 1.0)
				best2 = minf(best2, d[jp * R + ip2] + sq2)
				best2 = minf(best2, d[jp * R + im2] + sq2)
				d[k2] = best2
	return d


# ---- Pass 1: land and signed distance ----
## Builds [member landc] from warped noise cut at the land-fraction quantile, removes tiny patches,
## and fills [member _sd_r] (signed distance to coast in tiles) and [member _do].
func _build_land() -> void:
	var h := PackedFloat32Array()
	h.resize(N)
	for j in range(R):
		var y: float = (float(j) + 0.5) * CELL
		for i in range(R):
			var x: float = (float(i) + 0.5) * CELL
			# domain warp: bend the sample position so coasts are not straight
			var wx: float = x + 2600.0 * pn(_nw1, x, y)
			var wy: float = y + 2600.0 * pn(_nw2, x + 7000.0, y + 3000.0)
			# large continents first; the finer octaves only carve bays, gulfs and inner seas
			h[j * R + i] = 0.72 * pn(_na, wx, wy) + 0.24 * pn(_nb, wx, wy) + 0.09 * pn(_nc, wx, wy)
	# cut at the quantile so land is ~LAND_FRACTION of the cells
	var thr: float = _quantile(h, 1.0 - LAND_FRACTION)
	for k in range(N):
		landc[k] = 1 if h[k] > thr else 0
	_merge_small_patches(1)   # specks of land become sea
	_merge_small_patches(0)   # small enclosed seas become land

	var dl: PackedFloat32Array = _chamfer(0)  # land cell -> nearest sea
	_do = _chamfer(1)  # sea cell -> nearest land
	for k2 in range(N):
		if landc[k2] == 1:
			_sd_r[k2] = (dl[k2] - 0.5) * CELL
		else:
			_sd_r[k2] = -(_do[k2] - 0.5) * CELL


## Flood-fills every patch of cells with value [param v] (4-neighbour, wrapping) and turns
## the ones smaller than MIN_PATCH_CELLS into the other value.
func _merge_small_patches(v: int) -> void:
	var seen := PackedByteArray()
	seen.resize(N)
	for k0 in range(N):
		if seen[k0] == 1 or landc[k0] != v:
			continue
		var patch: Array[int] = [k0]
		seen[k0] = 1
		var head: int = 0
		while head < patch.size():
			var k: int = patch[head]
			head += 1
			var i: int = k % R
			var j: int = k / R
			for nb in [j * R + (i + 1) % R, j * R + (i + R - 1) % R, ((j + 1) % R) * R + i, ((j + R - 1) % R) * R + i]:
				if seen[nb] == 0 and landc[nb] == v:
					seen[nb] = 1
					patch.append(nb)
		if patch.size() < MIN_PATCH_CELLS:
			for k2 in patch:
				landc[k2] = 1 - v


# ---- Pass 2: latitude, moisture, mountains ----
## Fills latitude, moisture and mountain strength per cell. Moisture falls with latitude and with distance
## from the sea; mountains are ridged noise masked to inland areas, normalised so ~7-9% of land is mountain.
func _build_fields() -> void:
	var raw := PackedFloat32Array()
	raw.resize(N)
	var land_raw := PackedFloat32Array()
	for j in range(R):
		var y: float = (float(j) + 0.5) * CELL
		for i in range(R):
			var k: int = j * R + i
			var x: float = (float(i) + 0.5) * CELL
			var lat: float = clampf(absf(y - float(HALF)) / float(HALF) + 0.05 * pn(_nl, x, y), 0.0, 1.0)
			_lat_r[k] = lat
			var sdk: float = _sd_r[k]
			if sdk <= 0.0:
				_m_r[k] = 0.70
				raw[k] = 0.0
				continue
			var cont: float = exp(-sdk / 4200.0)
			_m_r[k] = lat_moisture(lat) * (0.45 + 0.55 * cont) + 0.17 * pn(_nm, x, y)
			# ridged multifractal: long branching ranges inside continents
			var r: float = 0.0
			var amp: float = 1.0
			var nrm: float = 0.0
			for o in range(3):
				r += amp * (1.0 - absf(pn(_nr[o], x, y)))
				nrm += amp
				amp *= 0.55
			r /= nrm
			var maskn: float = smoothstep(-0.25, 0.20, pn(_nmask, x, y))
			var inland: float = smoothstep(150.0, 900.0, sdk)
			raw[k] = r * maskn * inland
			land_raw.append(raw[k])
	# normalise by quantile: about 7-9% of land becomes mountain
	var p_lo: float = _quantile(land_raw, 0.88)
	var p_hi: float = _quantile(land_raw, 0.97)
	var span: float = maxf(p_hi - p_lo, 0.0001)
	for k2 in range(N):
		if landc[k2] == 1:
			_mt_r[k2] = clampf((raw[k2] - p_lo) / span, 0.0, 1.0)
		else:
			_mt_r[k2] = 0.0


## Fisher-Yates shuffle of [param arr] in place using [param rng].
func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


# ---- Pass 3: archipelago zones in shallow sea near continents ----
## Picks 2-3 well-separated centres in sea 4-14 cells from land (not near the poles) and
## writes an archipelago strength 0..1 around each into [member _a_r].
func _archipelagos(rng: RandomNumberGenerator) -> void:
	_a_r.fill(0.0)
	var cand: Array[int] = []
	for k in range(N):
		if landc[k] == 0 and _do[k] >= 4.0 and _do[k] <= 14.0 and _lat_r[k] < 0.8:
			cand.append(k)
	_shuffle(cand, rng)
	var n_zones: int = 2 + (1 if rng.randf() < 0.5 else 0)
	var zones: Array[Vector3] = []
	for k in cand:
		if zones.size() >= n_zones:
			break
		var i: int = k % R
		var j: int = k / R
		var ok: bool = true
		for z in zones:
			var ddx: float = float(mini(absi(i - int(z.x)), R - absi(i - int(z.x))))
			var ddy: float = float(mini(absi(j - int(z.y)), R - absi(j - int(z.y))))
			if ddx * ddx + ddy * ddy < 26.0 * 26.0:
				ok = false
				break
		if ok:
			zones.append(Vector3(float(i), float(j), rng.randf_range(8.0, 12.0)))
	for k2 in range(N):
		if landc[k2] == 1:
			continue
		var i2: int = k2 % R
		var j2: int = k2 / R
		var a: float = 0.0
		for z2 in zones:
			var ex: float = float(mini(absi(i2 - int(z2.x)), R - absi(i2 - int(z2.x))))
			var ey: float = float(mini(absi(j2 - int(z2.y)), R - absi(j2 - int(z2.y))))
			a = maxf(a, 1.0 - sqrt(ex * ex + ey * ey) / z2.z)
		_a_r[k2] = clampf(a * 1.6, 0.0, 1.0)


## Box-blurs [param arr] (R x R, wrapping) in place, [param passes] times.
func _blur(arr: PackedFloat32Array, passes: int) -> void:
	for _p in range(passes):
		var tmp: PackedFloat32Array = arr.duplicate()
		for j in range(R):
			for i in range(R):
				var s: float = 0.0
				for dj in range(-1, 2):
					var rj: int = ((j + dj + R) % R) * R
					for di in range(-1, 2):
						s += tmp[rj + ((i + di + R) % R)]
				arr[j * R + i] = s / 9.0


## Last pass: softens the fields, packs them into [member _f] and fills [member cbiome] / [member obiome].
func _finalize() -> void:
	_blur(_m_r, 1)
	_blur(_mt_r, 1)
	_blur(_a_r, 2)
	for k in range(N):
		_f[k * 5] = _sd_r[k]
		_f[k * 5 + 1] = _m_r[k]
		_f[k * 5 + 2] = _mt_r[k]
		_f[k * 5 + 3] = _a_r[k]
		_f[k * 5 + 4] = _lat_r[k]
		if landc[k] == 1:
			cbiome[k] = classify(_lat_r[k], _m_r[k], _mt_r[k])
			obiome[k] = OCEAN
		else:
			cbiome[k] = classify(_lat_r[k], 0.70, 0.0)
			if _a_r[k] > 0.35:
				obiome[k] = ARCHI
			elif _do[k] <= 6.0:
				obiome[k] = SEA
			else:
				obiome[k] = OCEAN


# ---- Per-tile reads ----
## Bilinearly samples the macro fields at tile position ([param x], [param y]) and stores the result in
## s_sd, s_mois, s_mt, s_arch and s_lat (no allocation).
func sample(x: float, y: float) -> void:
	var gx: float = fposmod(x, SIZE_F) / CELL - 0.5
	var gy: float = fposmod(y, SIZE_F) / CELL - 0.5
	var i0: int = int(floor(gx))
	var j0: int = int(floor(gy))
	var fx: float = gx - float(i0)
	var fy: float = gy - float(j0)
	var i1: int = posmod(i0 + 1, R)
	var j1: int = posmod(j0 + 1, R)
	i0 = posmod(i0, R)
	j0 = posmod(j0, R)
	var w00: float = (1.0 - fx) * (1.0 - fy)
	var w10: float = fx * (1.0 - fy)
	var w01: float = (1.0 - fx) * fy
	var w11: float = fx * fy
	var k00: int = (j0 * R + i0) * 5
	var k10: int = (j0 * R + i1) * 5
	var k01: int = (j1 * R + i0) * 5
	var k11: int = (j1 * R + i1) * 5
	s_sd = w00 * _f[k00] + w10 * _f[k10] + w01 * _f[k01] + w11 * _f[k11]
	s_mois = w00 * _f[k00 + 1] + w10 * _f[k10 + 1] + w01 * _f[k01 + 1] + w11 * _f[k11 + 1]
	s_mt = w00 * _f[k00 + 2] + w10 * _f[k10 + 2] + w01 * _f[k01 + 2] + w11 * _f[k11 + 2]
	s_arch = w00 * _f[k00 + 3] + w10 * _f[k10 + 3] + w01 * _f[k01 + 3] + w11 * _f[k11 + 3]
	s_lat = w00 * _f[k00 + 4] + w10 * _f[k10 + 4] + w01 * _f[k01 + 4] + w11 * _f[k11 + 4]


## Elevation of canonical tile ([param cx_f], [param cy_f]) (0..31999): coast shape, relief, badlands mesas
## and island bumps. Also calls [method sample], so s_* describe this tile afterwards.
func elevation(cx_f: float, cy_f: float) -> float:
	sample(cx_f + 0.5, cy_f + 0.5)
	s_sd_eff = s_sd + COAST_DETAIL * pn(_ncoast, cx_f, cy_f)
	var e0: float = coast_curve(s_sd_eff / SD_SCALE)
	var land_fac: float = clampf((e0 + 0.10) / 0.14, 0.0, 1.0)
	var m: float = s_mois
	var lat: float = s_lat
	# badlands: a semi-dry moisture band at subtropical/temperate latitudes gives mesas and cliffs
	var bad: float = smoothstep(0.14, 0.19, m) * (1.0 - smoothstep(0.30, 0.36, m)) \
		* smoothstep(0.17, 0.22, lat) * (1.0 - smoothstep(0.60, 0.64, lat))
	var relief: float = (0.40 + 0.55 * s_mt + 0.35 * bad) * (1.0 - 0.3 * smoothstep(0.8, 0.95, lat))
	var lift: float = 0.30 * s_mt + 0.16 * bad
	var n: float = pn(_nelev, cx_f, cy_f)
	var e: float = e0 + land_fac * (lift + relief * n) + (1.0 - land_fac) * n * 0.045
	if s_arch > 0.02 and land_fac < 0.5:
		var ni: float = pn(_nisl, cx_f, cy_f)
		e += (1.0 - land_fac) * s_arch * (0.30 + 0.62 * smoothstep(0.25, 0.65, ni))
	return e


## Unused leftover of the old generator; always empty because biomes are continuous now.
var region_counts: Dictionary = {}

## Land biome for latitude [param lat] and moisture [param m] with no mountains.
static func climate_biome(lat: float, m: float) -> int:
	return classify(lat, m, 0.0)

## Land biome at world tile [param x], [param y] (wraps the input, then samples).
func lbiome_at(x: float, y: float) -> int:
	return biome_at_tile(fposmod(x, SIZE_F) - 0.5, fposmod(y, SIZE_F) - 0.5)


## Land biome of the tile last passed to [method sample] / [method elevation] (with small border jitter).
func biome_here(cx_f: float, cy_f: float) -> int:
	return classify(s_lat, s_mois + 0.03 * pn(_nbio, cx_f, cy_f), s_mt)


## Land biome at canonical tile ([param cx_f], [param cy_f]); samples first.
func biome_at_tile(cx_f: float, cy_f: float) -> int:
	sample(cx_f + 0.5, cy_f + 0.5)
	return biome_here(cx_f, cy_f)


## Sea type (OCEAN / SEA / ARCHI) of the macro cell containing tile [param x], [param y].
func ocean_biome_at(x: float, y: float) -> int:
	var i: int = posmod(int(floor(fposmod(x, SIZE_F) / CELL)), R)
	var j: int = posmod(int(floor(fposmod(y, SIZE_F) / CELL)), R)
	return obiome[j * R + i]


## True when the macro cell containing tile [param x], [param y] is land.
func cell_is_land(x: float, y: float) -> bool:
	var i: int = posmod(int(floor(fposmod(x, SIZE_F) / CELL)), R)
	var j: int = posmod(int(floor(fposmod(y, SIZE_F) / CELL)), R)
	return landc[j * R + i] == 1


## A random start tile (-16000..15999) on friendly land (temperate, grassland, tropical, taiga or rainforest)
## at least 750 tiles from the coast. Tries up to 1500 cells; returns (0, 0) if none fits.
func pick_spawn_candidate(rng: RandomNumberGenerator) -> Vector2i:
	for _a in range(1500):
		var k: int = rng.randi() % N
		if landc[k] == 0 or _sd_r[k] < 750.0:
			continue
		var b: int = cbiome[k]
		if b != TEMPERATE and b != GRASSLAND and b != TROPICAL and b != TAIGA and b != RAINFOREST:
			continue
		if (b == TAIGA or b == RAINFOREST) and rng.randf() < 0.6:
			continue
		var i: int = k % R
		var j: int = k / R
		var tx: int = int((float(i) + rng.randf()) * CELL) - HALF
		var ty: int = int((float(j) + rng.randf()) * CELL) - HALF
		return Vector2i(tx, ty)
	return Vector2i(0, 0)


## Soft, map-like colours per land biome for the painted world map.
const MAP_LAND: Dictionary = {
	TUNDRA: Color("#b4b9a4"), TAIGA: Color("#4d6b47"), TEMPERATE: Color("#6c9446"),
	GRASSLAND: Color("#a9b768"), DESERT: Color("#d8bf89"), BADLANDS: Color("#bf8a5c"),
	TROPICAL: Color("#5e9a44"), RAINFOREST: Color("#3c7638"), MOUNTAIN: Color("#8c8676"),
	POLAR: Color("#e9eff2"),
}
## Colour biome [param b] has on the painted world map (legend swatches match the map).
static func map_color(b: int) -> Color:
	match b:
		OCEAN: return MAP_DEEP
		SEA: return MAP_SEA
		ARCHI: return MAP_SHALLOW
	return MAP_LAND.get(b, biome_color(b))


## Deep-ocean colour on the painted map.
const MAP_DEEP: Color = Color("#0b2238")
## Open-sea colour on the painted map.
const MAP_SEA: Color = Color("#1c5b7a")
## Shallow-shelf colour along coasts on the painted map.
const MAP_SHALLOW: Color = Color("#47b3bd")
## Beach tint where land meets sea on the painted map.
const MAP_BEACH: Color = Color("#e6d7a6")
## Rock tint blended into mountains on the painted map.
const MAP_ROCK: Color = Color("#9b9283")
## Snow colour on high peaks on the painted map.
const MAP_SNOW: Color = Color("#f4f7f8")


## The painted world map (main menu preview, in-game map): sea shaded by depth with a
## glowing shelf along every coast, land in soft biome colours, mountains drawn as lit
## ridges with snow on the high peaks, light from the upper left. [param res] pixels square.
func make_preview_image(res: int = 320) -> Image:
	var step: float = SIZE_F / float(res)
	var n: int = res * res
	var land := PackedByteArray()
	land.resize(n)
	var height := PackedFloat32Array()
	height.resize(n)
	var sea_d := PackedFloat32Array()
	sea_d.resize(n)
	var cols := PackedColorArray()
	cols.resize(n)
	var mts := PackedFloat32Array()
	mts.resize(n)
	# ---- sample every pixel: elevation, land mask, mountains, base colour ----
	for j in range(res):
		var y: float = (float(j) + 0.5) * step
		for i in range(res):
			var x: float = (float(i) + 0.5) * step
			var k: int = j * res + i
			var e: float = elevation(x, y)
			# inside a continent a dip of the fine relief noise is not sea (no pin-prick lakes)
			var is_land: bool = e >= -0.12 or s_sd_eff > 120.0
			land[k] = 1 if is_land else 0
			mts[k] = s_mt
			sea_d[k] = maxf(0.0, -s_sd_eff)
			# a smooth "map height" for the hillshade: plains rise gently inland, ranges sharply
			var ridge: float = 1.0 - absf(pn(_nr[1], x, y))
			var hgt: float = clampf(s_sd_eff / 6000.0, 0.0, 1.0) * 0.25 + s_mt * (0.7 + 0.9 * ridge) \
				+ 0.08 * pn(_nb, x, y)
			height[k] = hgt if is_land else 0.0
			if is_land:
				var b: int = biome_here(x, y)
				var c: Color = MAP_LAND.get(b, biome_color(b))
				# slow colour drift so wide plains are not one flat tone
				c = c.lightened(0.06 * pn(_nm, x * 3.0, y * 3.0)) if pn(_nm, x * 3.0, y * 3.0) > 0.0 \
					else c.darkened(-0.06 * pn(_nm, x * 3.0, y * 3.0))
				cols[k] = c
	# soften biome borders: average each land pixel with its land neighbours
	var soft := cols.duplicate()
	for j2 in range(res):
		for i2 in range(res):
			var k2: int = j2 * res + i2
			if land[k2] == 0:
				continue
			var acc := Color(0, 0, 0, 0)
			var cnt: float = 0.0
			for dj in range(-2, 3):
				for di in range(-2, 3):
					var kk: int = posmod(j2 + dj, res) * res + posmod(i2 + di, res)
					if land[kk] == 1:
						acc += cols[kk]
						cnt += 1.0
			soft[k2] = acc / cnt
	# a lone land pixel at sea is a speck, not an island worth drawing
	for k4 in range(n):
		if land[k4] == 1:
			var i4: int = k4 % res
			var j4: int = k4 / res
			var any: bool = false
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if land[posmod(j4 + o.y, res) * res + posmod(i4 + o.x, res)] == 1:
					any = true
			if not any:
				land[k4] = 0
	# ---- final pass: sea depth shading, land hillshade, beach, vignette ----
	var img := Image.create_empty(res, res, false, Image.FORMAT_RGBA8)
	for j3 in range(res):
		for i3 in range(res):
			var k3: int = j3 * res + i3
			var c3: Color
			if land[k3] == 0:
				# depth: shelf near the coast, open ocean further out
				var d: float = sea_d[k3]
				c3 = MAP_SHALLOW.lerp(MAP_SEA, smoothstep(0.0, 700.0, d)).lerp(MAP_DEEP, smoothstep(600.0, 3800.0, d))
				var wave: float = pn(_nc, float(i3) * step * 1.7, float(j3) * step * 1.7)
				c3 = c3.lightened(0.04 * wave) if wave > 0.0 else c3.darkened(-0.05 * wave)
			else:
				c3 = soft[k3]
				var mt: float = mts[k3]
				c3 = c3.lerp(MAP_ROCK, smoothstep(0.25, 0.6, mt) * 0.75)
				# hillshade, light from the upper left
				var h_nw: float = height[posmod(j3 - 1, res) * res + posmod(i3 - 1, res)]
				var h_se: float = height[posmod(j3 + 1, res) * res + posmod(i3 + 1, res)]
				var slope: float = clampf((h_nw - h_se) * 2.6, -1.0, 1.0)
				if slope > 0.0:
					c3 = c3.darkened(slope * 0.55)
				else:
					c3 = c3.lightened(-slope * 0.35)
				if mt > 0.55 and height[k3] > 1.0 and slope < 0.15:
					c3 = c3.lerp(MAP_SNOW, smoothstep(1.0, 1.4, height[k3]) * 0.85)
				# pale beach where land meets sea
				var coast: bool = false
				for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if land[posmod(j3 + o.y, res) * res + posmod(i3 + o.x, res)] == 0:
						coast = true
				if coast:
					c3 = c3.lerp(MAP_BEACH, 0.45).darkened(0.08)
			# soft vignette toward the frame
			var vx: float = (float(i3) / float(res) - 0.5) * 2.0
			var vy: float = (float(j3) / float(res) - 0.5) * 2.0
			c3 = c3.darkened(0.22 * smoothstep(0.55, 1.45, vx * vx + vy * vy))
			c3.a = 1.0
			img.set_pixel(i3, j3, c3)
	return img
