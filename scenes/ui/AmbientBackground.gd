class_name AmbientBackground
extends Control
# Latar belakang animasi senja purba: langit gradasi, bintang berkedip, bulan,
# 3 lapis siluet gunung, cahaya api unggun berkedip, dan bara api beterbangan.
# Seluruhnya digambar lewat kode (tanpa aset gambar).

@export var ember_count: int = 46
@export var star_count: int = 70
@export var glow_pos: Vector2 = Vector2(0.5, 1.05)   # posisi cahaya api (normalisasi 0..1)
@export var glow_strength: float = 1.0

const RIDGE_POINTS: int = 48
const RIDGE_BASE: Array = [0.62, 0.73, 0.84]
const RIDGE_AMP: Array = [0.15, 0.11, 0.07]
const RIDGE_COL: Array = [Color("#2a1d2e"), Color("#1c1320"), Color("#110b0e")]

var _t: float = 0.0
var _stars: Array = []
var _embers: Array = []
var _ridges: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	for _i in range(star_count):
		_stars.append([rng.randf(), rng.randf() * 0.55, rng.randf_range(0.8, 2.2), rng.randf() * TAU])
	for _i in range(ember_count):
		_embers.append(_new_ember(true))

	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 3
	for layer in range(3):
		var arr := PackedFloat32Array()
		for i in range(RIDGE_POINTS + 1):
			var n: float = noise.get_noise_2d(float(i) * 12.0, float(layer) * 800.0)
			arr.append(float(RIDGE_BASE[layer]) + n * float(RIDGE_AMP[layer]))
		_ridges.append(arr)


func _new_ember(random_y: bool) -> Dictionary:
	return {
		"x": randf(),
		"y": randf() if random_y else 1.05,
		"speed": randf_range(0.03, 0.10),
		"size": randf_range(1.0, 2.6),
		"phase": randf() * TAU,
		"sway": randf_range(0.01, 0.04)
	}


func _process(delta: float) -> void:
	_t += delta
	for e in _embers:
		e["y"] = float(e["y"]) - float(e["speed"]) * delta
		e["x"] = float(e["x"]) + sin(_t * 0.8 + float(e["phase"])) * float(e["sway"]) * delta
		if float(e["y"]) < -0.05:
			e["y"] = 1.05
			e["x"] = randf()
	queue_redraw()


func _draw() -> void:
	var s: Vector2 = size
	if s.x <= 1.0 or s.y <= 1.0:
		return
	var u: float = s.y / 720.0

	# Langit
	var top := Color("#0d0919")
	var mid := Color("#2b1830")
	var low := Color("#8a4120")
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.y * 0.55), Vector2(0, s.y * 0.55)]),
		PackedColorArray([top, top, mid, mid]))
	draw_polygon(PackedVector2Array([Vector2(0, s.y * 0.55), Vector2(s.x, s.y * 0.55), Vector2(s.x, s.y), Vector2(0, s.y)]),
		PackedColorArray([mid, mid, low, low]))

	# Bintang berkedip
	for st in _stars:
		var a: float = 0.30 + 0.70 * (0.5 + 0.5 * sin(_t * 1.5 + float(st[3])))
		draw_rect(Rect2(Vector2(float(st[0]) * s.x, float(st[1]) * s.y), Vector2(float(st[2]), float(st[2]))),
			Color(1.0, 0.95, 0.8, a * 0.85))

	# Bulan + halo
	var moon := Vector2(s.x * 0.82, s.y * 0.2)
	var mr: float = minf(s.x, s.y) * 0.055
	for i in range(7):
		draw_circle(moon, mr * (1.0 + float(i) * 0.55), Color(1.0, 0.92, 0.7, 0.03))
	draw_circle(moon, mr, Color("#f5e6c4"))
	draw_circle(moon + Vector2(-mr * 0.3, -mr * 0.2), mr * 0.22, Color(0.85, 0.75, 0.55, 0.55))
	draw_circle(moon + Vector2(mr * 0.35, mr * 0.3), mr * 0.16, Color(0.85, 0.75, 0.55, 0.45))

	# Cahaya hangat di cakrawala
	draw_polygon(PackedVector2Array([Vector2(0, s.y * 0.62), Vector2(s.x, s.y * 0.62), Vector2(s.x, s.y * 0.9), Vector2(0, s.y * 0.9)]),
		PackedColorArray([Color(0.95, 0.45, 0.12, 0.0), Color(0.95, 0.45, 0.12, 0.0), Color(0.95, 0.45, 0.12, 0.20), Color(0.95, 0.45, 0.12, 0.20)]))

	# Siluet gunung 3 lapis
	for layer in range(_ridges.size()):
		var arr: PackedFloat32Array = _ridges[layer]
		var pts := PackedVector2Array()
		for i in range(RIDGE_POINTS + 1):
			pts.append(Vector2(float(i) / float(RIDGE_POINTS) * s.x, arr[i] * s.y))
		pts.append(Vector2(s.x, s.y))
		pts.append(Vector2(0, s.y))
		draw_colored_polygon(pts, RIDGE_COL[layer])

	# Cahaya api unggun berkedip
	var gc: Vector2 = Vector2(glow_pos.x * s.x, glow_pos.y * s.y)
	var flick: float = 0.85 + 0.15 * sin(_t * 9.0) + 0.05 * sin(_t * 23.0)
	for i in range(9):
		var r: float = (60.0 + float(i) * 55.0) * u
		draw_circle(gc, r, Color(1.0, 0.5, 0.1, 0.045 * glow_strength * flick * (1.0 - float(i) / 9.0)))

	# Bara api beterbangan
	for e in _embers:
		var p := Vector2(float(e["x"]) * s.x, float(e["y"]) * s.y)
		var a: float = clampf(float(e["y"]) * 1.4, 0.0, 1.0) * (0.55 + 0.45 * sin(_t * 6.0 + float(e["phase"])))
		var col := Color(1.0, 0.55 + 0.25 * sin(float(e["phase"])), 0.15, a * 0.9)
		var sz: float = float(e["size"]) * maxf(u, 0.8)
		draw_circle(p, sz, col)
		draw_circle(p, sz * 2.8, Color(col.r, col.g, col.b, a * 0.16))

	# Kabut & vinyet
	draw_polygon(PackedVector2Array([Vector2(0, s.y * 0.78), Vector2(s.x, s.y * 0.78), Vector2(s.x, s.y), Vector2(0, s.y)]),
		PackedColorArray([Color(0.04, 0.02, 0.02, 0.0), Color(0.04, 0.02, 0.02, 0.0), Color(0.04, 0.02, 0.02, 0.8), Color(0.04, 0.02, 0.02, 0.8)]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.y * 0.14), Vector2(0, s.y * 0.14)]),
		PackedColorArray([Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0)]))
