class_name WorldGen
extends RefCounted
# Generator dunia (deterministik dari seed), v2.
#  - Dunia torus: tile -16000 .. 15999 pada tiap sumbu, menyambung di tepi.
#  - Y = lintang: Y=0 khatulistiwa (tropis), |Y| -> 16000 = kutub.
#  - Benua dibentuk dari noise berlapis yang dilengkungkan (domain warp) lalu dipotong pada
#    ambang kuantil sehingga luas daratan selalu ~LAND_FRACTION. Pantai = jarak bertanda ke laut
#    (signed distance) + noise fraktal, jadi pantai berliku (teluk, semenanjung, pulau berantai).
#  - Bioma TIDAK disimpan per sel, tetapi dihitung kontinu dari lintang, kelembapan, dan pegunungan,
#    sehingga batas bioma mengalir alami (bukan petak) dan wilayah tetap utuh tanpa kantong kecil.
#  - Semua elevasi (termasuk pulau) dihitung di sini agar pratinjau menu = dunia sebenarnya.

const SIZE: int = 32000
const HALF: int = 16000
const HALF_CHUNKS: int = 1000
const SIZE_F: float = 32000.0
const R: int = 128                     # resolusi raster makro (tiap sel = 250 tile)
const CELL: float = 250.0
const N: int = 16384                   # R * R
const LAND_FRACTION: float = 0.45      # luas daratan (Bumi ~0.29; dibuat lebih luas)
## Land or sea patches smaller than this many cells (250 tiles each) are merged into what
## surrounds them, so continents read as solid masses, not scattered specks.
const MIN_PATCH_CELLS: int = 90
const SD_SCALE: float = 4000.0         # tile per satuan "v" pada kurva pantai
const COAST_DETAIL: float = 320.0      # amplitudo kelok pantai (tile)

# ID bioma
const OCEAN: int = 0       # samudera
const SEA: int = 1         # laut dekat daratan
const ARCHI: int = 2       # zona kepulauan
const TUNDRA: int = 3
const TAIGA: int = 4
const TEMPERATE: int = 5
const GRASSLAND: int = 6
const DESERT: int = 7
const BADLANDS: int = 8
const TROPICAL: int = 9
const RAINFOREST: int = 10
const MOUNTAIN: int = 11
const POLAR: int = 12
const BIOME_COUNT: int = 13

const BIOME_NAMES: Array[String] = [
	"Samudera", "Laut", "Kepulauan", "Tundra", "Taiga", "Hutan Beriklim Sedang",
	"Padang Rumput", "Gurun", "Badlands", "Hutan Tropis", "Hutan Hujan Tropis",
	"Pegunungan", "Kutub Es"
]

static var _cache: Dictionary = {}

var world_seed: int = 0
# hasil sample()/elevation() terakhir (dibaca langsung agar tanpa alokasi)
var s_sd: float = 0.0       # jarak bertanda ke pantai (tile), + = daratan
var s_sd_eff: float = 0.0   # s_sd + kelok pantai (diset elevation())
var s_mois: float = 0.0
var s_mt: float = 0.0       # kekuatan pegunungan 0..1
var s_arch: float = 0.0     # zona kepulauan 0..1
var s_lat: float = 0.0      # lintang efektif 0..1

var landc := PackedByteArray()
var obiome := PackedByteArray()     # tipe laut per sel (Samudera / Laut / Kepulauan)
var cbiome := PackedByteArray()     # bioma darat per sel (untuk titik awal)

var _f := PackedFloat32Array()      # 5 float per sel: sd, mois, mt, arch, lat
var _sd_r := PackedFloat32Array()
var _m_r := PackedFloat32Array()
var _mt_r := PackedFloat32Array()
var _a_r := PackedFloat32Array()
var _lat_r := PackedFloat32Array()
var _do := PackedFloat32Array()     # jarak sel laut ke daratan (sel)

var _nw1: FastNoiseLite
var _nw2: FastNoiseLite
var _na: FastNoiseLite
var _nb: FastNoiseLite
var _nc: FastNoiseLite
var _nm: FastNoiseLite
var _nl: FastNoiseLite
var _nr: Array[FastNoiseLite] = []
var _nmask: FastNoiseLite
var _ncoast: FastNoiseLite
var _nelev: FastNoiseLite
var _nisl: FastNoiseLite
var _nbio: FastNoiseLite


# ============================== API STATIK ==============================
static func get_for_seed(p_seed: int) -> WorldGen:
	if _cache.has(p_seed):
		return _cache[p_seed]
	var g := WorldGen.new(p_seed)
	_cache.clear()
	_cache[p_seed] = g
	return g

static func wrap_tile(t: int) -> int:
	return posmod(t + HALF, SIZE) - HALF

static func wrap_chunk(c: int) -> int:
	return posmod(c + HALF_CHUNKS, HALF_CHUNKS * 2) - HALF_CHUNKS

static func wrap_px(v: float) -> float:
	return fposmod(v + float(HALF) * 16.0, SIZE_F * 16.0) - float(HALF) * 16.0

static func wrap_pos(p: Vector2) -> Vector2:
	return Vector2(wrap_px(p.x), wrap_px(p.y))

static func torus_delta_px(a: Vector2, b: Vector2) -> Vector2:
	return wrap_pos(b - a)

static func torus_dist_px(a: Vector2, b: Vector2) -> float:
	return torus_delta_px(a, b).length()

# Noise periodik: dicampur 4 sampel agar menyambung mulus di tepi dunia (x dan y).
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

static func lat_of_tile(ty: int) -> float:
	return absf(float(wrap_tile(ty))) / float(HALF)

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

# Kelembapan dasar menurut lintang (khatulistiwa basah, subtropis kering, sedang basah, kutub kering)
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

# Bioma darat dari iklim kontinu.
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

static func coast_curve(v: float) -> float:
	if v >= 0.045:
		return 0.03 + 0.20 * smoothstep(0.045, 0.8, v)
	return -0.62 + 0.65 * smoothstep(-0.10, 0.045, v)


# ============================== PEMBUATAN ==============================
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


func _mk(s: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = s
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	return n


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


func _quantile(arr: PackedFloat32Array, q: float) -> float:
	var srt: PackedFloat32Array = arr.duplicate()
	srt.sort()
	return srt[clampi(int(float(srt.size() - 1) * q), 0, srt.size() - 1)]


# Jarak chamfer pada torus (satuan sel) dari tiap sel ke sel sumber terdekat (landc == src_val).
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


# ---------- 1. Daratan & jarak bertanda ----------
func _build_land() -> void:
	var h := PackedFloat32Array()
	h.resize(N)
	for j in range(R):
		var y: float = (float(j) + 0.5) * CELL
		for i in range(R):
			var x: float = (float(i) + 0.5) * CELL
			var wx: float = x + 2600.0 * pn(_nw1, x, y)
			var wy: float = y + 2600.0 * pn(_nw2, x + 7000.0, y + 3000.0)
			# large continents first; the finer octaves only carve bays, gulfs and inner seas
			h[j * R + i] = 0.72 * pn(_na, wx, wy) + 0.24 * pn(_nb, wx, wy) + 0.09 * pn(_nc, wx, wy)
	var thr: float = _quantile(h, 1.0 - LAND_FRACTION)
	for k in range(N):
		landc[k] = 1 if h[k] > thr else 0
	_merge_small_patches(1)   # specks of land become sea
	_merge_small_patches(0)   # small enclosed seas become land

	var dl: PackedFloat32Array = _chamfer(0)   # sel darat -> laut terdekat
	_do = _chamfer(1)                          # sel laut -> daratan terdekat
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


# ---------- 2. Lintang, kelembapan, pegunungan ----------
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
			# punggungan (ridged multifractal): jalur panjang bercabang di dalam benua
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
	# normalisasi lewat kuantil: ~7-9% daratan menjadi pegunungan
	var p_lo: float = _quantile(land_raw, 0.88)
	var p_hi: float = _quantile(land_raw, 0.97)
	var span: float = maxf(p_hi - p_lo, 0.0001)
	for k2 in range(N):
		if landc[k2] == 1:
			_mt_r[k2] = clampf((raw[k2] - p_lo) / span, 0.0, 1.0)
		else:
			_mt_r[k2] = 0.0


func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


# ---------- 3. Zona kepulauan di laut dangkal dekat benua ----------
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


# ============================== PEMBACAAN PER TILE ==============================
# x, y = koordinat tile (float). Hasil ditulis ke s_sd, s_mois, s_mt, s_arch, s_lat.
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


# Elevasi tile (cx_f, cy_f = tile kanonik 0..31999). Juga memanggil sample() (hasilnya di s_*).
func elevation(cx_f: float, cy_f: float) -> float:
	sample(cx_f + 0.5, cy_f + 0.5)
	s_sd_eff = s_sd + COAST_DETAIL * pn(_ncoast, cx_f, cy_f)
	var e0: float = coast_curve(s_sd_eff / SD_SCALE)
	var land_fac: float = clampf((e0 + 0.10) / 0.14, 0.0, 1.0)
	var m: float = s_mois
	var lat: float = s_lat
	# badlands: pita kelembapan semi-kering di lintang subtropis/sedang -> mesa & tebing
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


# --- Kompatibilitas dengan API generator lama ---
var region_counts: Dictionary = {}   # tidak lagi dihitung (bioma kontinu); dibiarkan kosong

static func climate_biome(lat: float, m: float) -> int:
	return classify(lat, m, 0.0)

func lbiome_at(x: float, y: float) -> int:
	return biome_at_tile(fposmod(x, SIZE_F) - 0.5, fposmod(y, SIZE_F) - 0.5)


# Bioma darat di tile yang barusan di-sample()/elevation().
func biome_here(cx_f: float, cy_f: float) -> int:
	return classify(s_lat, s_mois + 0.03 * pn(_nbio, cx_f, cy_f), s_mt)


func biome_at_tile(cx_f: float, cy_f: float) -> int:
	sample(cx_f + 0.5, cy_f + 0.5)
	return biome_here(cx_f, cy_f)


# Tipe laut (Samudera / Laut / Kepulauan) pada sel terdekat.
func ocean_biome_at(x: float, y: float) -> int:
	var i: int = posmod(int(floor(fposmod(x, SIZE_F) / CELL)), R)
	var j: int = posmod(int(floor(fposmod(y, SIZE_F) / CELL)), R)
	return obiome[j * R + i]


func cell_is_land(x: float, y: float) -> bool:
	var i: int = posmod(int(floor(fposmod(x, SIZE_F) / CELL)), R)
	var j: int = posmod(int(floor(fposmod(y, SIZE_F) / CELL)), R)
	return landc[j * R + i] == 1


# Kandidat titik awal (tile bertanda -16000..15999): daratan beriklim ramah, jauh dari pantai.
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


const MAP_DEEP: Color = Color("#0b2238")
const MAP_SEA: Color = Color("#1c5b7a")
const MAP_SHALLOW: Color = Color("#47b3bd")
const MAP_BEACH: Color = Color("#e6d7a6")
const MAP_ROCK: Color = Color("#9b9283")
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
