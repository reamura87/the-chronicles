class_name VehicleArt
extends RefCounted
## Pixel art of the vehicles on a city's streets (CityTraffic.gd): a horse-drawn carriage,
## cars of several colours and a city bus, each seen from the side (driving east; west is
## the same flipped), from behind (north) and from the front (south). Painted with CityArt's
## helpers at its ART scale, lit from the upper left, with a soft shadow under the wheels.
##
## Runs as: static helper class, never instanced; textures cached by kind, view and colour.
## Uses: CityArt (canvas helpers and ramps).
## Used by: scenes/world/CityTraffic.gd.
## Add here: a new vehicle kind or view.
## Not here: how vehicles drive -> CityTraffic.gd; which ones a city has -> CityPlan.

## Body colours of cars and buses (ramps dark to light).
const PAINTS: Array = [
	[Color("#3e0f22"), Color("#6f1a2b"), Color("#a32a32"), Color("#cf4a3c"), Color("#ec7b56"), Color("#fbb07c")],
	[Color("#121d45"), Color("#1c3472"), Color("#2a55a2"), Color("#4380c8"), Color("#79b2e2"), Color("#b8e0f2")],
	[Color("#4f4a63"), Color("#7d7891"), Color("#a7a3b5"), Color("#cdcad3"), Color("#e9e6e6"), Color("#fbf8ef")],
	[Color("#1d1e28"), Color("#2a2c38"), Color("#3c3f4f"), Color("#555a6e"), Color("#7f8a9b"), Color("#b4bfcd")],
	[Color("#4a2c12"), Color("#82541a"), Color("#b8851f"), Color("#e0b53a"), Color("#f7e07a"), Color("#fffbd0")],
	[Color("#12302a"), Color("#1c4c35"), Color("#2c6e40"), Color("#4a9450"), Color("#7dbd68"), Color("#bfe28f")],
]

static var _cache: Dictionary = {}


## The texture of vehicle [param kind] ("horse_carriage", "car", "bus") seen as [param view]
## ("side" driving east, "back" driving north, "front" driving south) in paint
## [param paint]; [param era] picks the car's shape (rounded before the Contemporary age).
## Its foot (the road under its middle) is at the bottom centre.
static func texture(kind: String, view: String, paint: int, era: int) -> ImageTexture:
	var key: String = "%s|%s|%d|%d" % [kind, view, paint, 1 if era >= 11 else 0]
	if _cache.has(key):
		return _cache[key]
	var p: Array[Color] = []
	for c in PAINTS[posmod(paint, PAINTS.size())]:
		p.append(c)
	var img: Image
	match kind:
		"horse_carriage": img = _carriage(view, p)
		"bus": img = _bus(view, p)
		_: img = _car(view, p, era >= 11)
	# the vehicles are drawn half size and doubled with Scale2x, which keeps the pixels as
	# fine as the buildings' and the people's and rounds the diagonals
	var tex := CityArt.texture_of(_scale2x(img))
	_cache[key] = tex
	return tex


## A soft shadow ellipse under a vehicle.
static func _shadow(img: Image, cx: int, cy: int, rx: int, ry: int) -> void:
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			var d: float = Vector2(float(x - cx) / float(rx), float(y - cy) / float(ry)).length()
			if d <= 1.0:
				CityArt._shade_px(img, x, y, 0.45 * (1.0 - d * d))


## A wheel of radius [param r] at ([param x], [param y]): tyre, rim, hub.
static func _wheel(img: Image, x: int, y: int, r: int, spoked: bool) -> void:
	CityArt._disc(img, float(x), float(y), float(r), float(r), CityArt.IRON, 0.12)
	if spoked:
		CityArt._disc(img, float(x), float(y), float(r) - 2.0, float(r) - 2.0, CityArt.WOOD, 0.55)
		for k in 6:
			var a: float = float(k) / 6.0 * PI
			CityArt._limb(img, Vector2(x, y) - Vector2(cos(a), sin(a)) * float(r - 3), Vector2(x, y) + Vector2(cos(a), sin(a)) * float(r - 3), 0.7, 0.7, CityArt.WOOD_DARK)
		CityArt._disc(img, float(x), float(y), 2.0, 2.0, CityArt.GOLD, 0.6)
	else:
		CityArt._disc(img, float(x), float(y), float(r) * 0.55, float(r) * 0.55, CityArt.IRON, 0.7)
		CityArt._disc(img, float(x), float(y), 1.5, 1.5, CityArt.IRON, 0.3)


# ------------------------------------------------------------------ car

static func _car(view: String, p: Array[Color], modern: bool) -> Image:
	if view == "side":
		var img := Image.create_empty(96, 50, false, Image.FORMAT_RGBA8)
		_shadow(img, 50, 45, 44, 5)
		# body: a long box rounded at both ends, lit along its top
		for y in range(24, 42):
			var k: float = float(y - 24) / 18.0
			var round_in: int = int(4.0 * pow(absf(k - 0.4) * 1.6, 2.0))
			for x in range(6 + round_in, 90 - round_in):
				var t: float = 0.78 - 0.5 * k - 0.08 * float(x) / 96.0
				CityArt._put(img, x, y, CityArt._ramp(p, t, x, y))
		# the cabin: a glasshouse set back from the bonnet
		var c0: int = 26 if modern else 30
		var c1: int = 72 if modern else 66
		for y in range(10, 24):
			var k2: float = float(y - 10) / 14.0
			var front_in: int = int((1.0 - k2) * (16.0 if modern else 10.0))
			var back_in: int = int((1.0 - k2) * 6.0)
			for x in range(c0 + back_in, c1 - front_in):
				var glass: bool = y > 12 and x > c0 + back_in + 2 and x < c1 - front_in - 2 and absi(x - (c0 + c1) / 2) > 1
				var t2: float = 0.7 - 0.25 * k2
				CityArt._put(img, x, y, CityArt._ramp(CityArt.GLASS, 0.3 + 0.4 * (1.0 - k2) + (0.25 if (x - y) % 13 < 2 else 0.0), x, y) if glass else CityArt._ramp(p, t2, x, y))
		CityArt._rect(img, c0 + 6, 10, c1 - c0 - 18, 2, p[5])
		# a door seam, the handle, lights front and back, a bumper
		CityArt._rect(img, 50, 25, 1, 14, p[1])
		CityArt._rect(img, 54, 28, 5, 1, p[5])
		CityArt._rect(img, 86, 27, 4, 4, Color("#fff2b0"))
		CityArt._rect(img, 6, 27, 3, 4, Color("#e0402e"))
		CityArt._rect(img, 4, 39, 88, 2, CityArt.IRON[3] if not modern else p[1])
		_wheel(img, 22, 40, 8, false)
		_wheel(img, 74, 40, 8, false)
		return img
	var img2 := Image.create_empty(48, 56, false, Image.FORMAT_RGBA8)
	_shadow(img2, 24, 51, 22, 5)
	var front: bool = view == "front"
	# body seen end on: the bonnet or boot lit on top, a glasshouse above it
	for y in range(18, 50):
		for x in range(4, 44):
			var k: float = float(y - 18) / 32.0
			var t: float = 0.75 - 0.45 * k - 0.12 * float(x - 4) / 40.0
			CityArt._put(img2, x, y, CityArt._ramp(p, t, x, y))
	for y in range(4, 18):
		var inset: int = (18 - y) / 3
		for x in range(8 + inset, 40 - inset):
			var glass2: bool = y > 6 and x > 10 + inset and x < 38 - inset
			CityArt._put(img2, x, y, CityArt._ramp(CityArt.GLASS, 0.35 + 0.3 * float(18 - y) / 14.0, x, y) if glass2 else CityArt._ramp(p, 0.8, x, y))
	CityArt._rect(img2, 10, 4, 28, 2, p[5])
	if front:
		CityArt._rect(img2, 6, 30, 7, 5, Color("#fff2b0"))
		CityArt._rect(img2, 35, 30, 7, 5, Color("#fff2b0"))
		CityArt._rect(img2, 16, 31, 16, 5, CityArt.IRON[1])
	else:
		CityArt._rect(img2, 6, 30, 7, 4, Color("#e0402e"))
		CityArt._rect(img2, 35, 30, 7, 4, Color("#e0402e"))
		CityArt._rect(img2, 18, 36, 12, 4, Color("#f2efe4"))
	CityArt._rect(img2, 3, 42, 42, 3, CityArt.IRON[3])
	CityArt._rect(img2, 4, 45, 6, 6, CityArt.IRON[0])
	CityArt._rect(img2, 38, 45, 6, 6, CityArt.IRON[0])
	return img2


# ------------------------------------------------------------------ bus

static func _bus(view: String, p: Array[Color]) -> Image:
	if view == "side":
		var img := Image.create_empty(184, 70, false, Image.FORMAT_RGBA8)
		_shadow(img, 92, 65, 86, 5)
		for y in range(8, 60):
			for x in range(6, 178):
				var k: float = float(y - 8) / 52.0
				var t: float = 0.72 - 0.4 * k - 0.06 * float(x) / 184.0
				var mat: Array[Color] = p if y > 40 or y < 14 else CityArt.LIME
				CityArt._put(img, x, y, CityArt._ramp(mat, t + (0.1 if mat == CityArt.LIME else 0.0), x, y))
		# a row of windows, the driver's big windscreen, a door
		for wx in range(14, 150, 24):
			CityArt._glass_band(img, wx, 16, 20, 20, CityArt.IRON, 20)
		CityArt._glass_band(img, 156, 14, 20, 28, CityArt.IRON, 20)
		CityArt._glass_band(img, 136, 22, 16, 34, CityArt.IRON, 8)
		CityArt._rect(img, 6, 42, 172, 3, p[5])
		CityArt._rect(img, 174, 46, 4, 5, Color("#fff2b0"))
		CityArt._rect(img, 6, 46, 3, 5, Color("#e0402e"))
		CityArt._rect(img, 6, 8, 172, 2, CityArt.LIME[5])
		_wheel(img, 34, 58, 9, false)
		_wheel(img, 150, 58, 9, false)
		return img
	var img2 := Image.create_empty(60, 78, false, Image.FORMAT_RGBA8)
	_shadow(img2, 30, 73, 28, 5)
	for y in range(4, 70):
		for x in range(4, 56):
			var k2: float = float(y - 4) / 66.0
			var mat2: Array[Color] = p if y > 44 or y < 10 else CityArt.LIME
			CityArt._put(img2, x, y, CityArt._ramp(mat2, 0.72 - 0.35 * k2 - 0.1 * float(x - 4) / 52.0, x, y))
	CityArt._glass_band(img2, 8, 12, 44, 28, CityArt.IRON, 22)
	CityArt._rect(img2, 8, 4, 44, 6, Color("#1c1c24"))
	CityArt._rect(img2, 12, 5, 30, 4, Color("#f4b23a"))
	var lit: Color = Color("#fff2b0") if view == "front" else Color("#e0402e")
	CityArt._rect(img2, 7, 52, 8, 6, lit)
	CityArt._rect(img2, 45, 52, 8, 6, lit)
	CityArt._rect(img2, 4, 64, 52, 3, CityArt.IRON[3])
	return img2


# ------------------------------------------------------------------ carriage

static func _carriage(view: String, p: Array[Color]) -> Image:
	var horse: Array[Color] = [Color("#1e1218"), Color("#3a2220"), Color("#5e3828"), Color("#855232"), Color("#a8703f"), Color("#c99459")]
	var mane: Array[Color] = [horse[0], horse[0], horse[1], horse[1]]
	var skin: Array[Color] = [Color("#6b4433"), Color("#a7714f"), Color("#d39a73"), Color("#f0c49a")]
	if view == "side":
		var img := Image.create_empty(150, 74, false, Image.FORMAT_RGBA8)
		_shadow(img, 74, 69, 68, 5)
		# the horse in front (east): body, neck and head, legs, tail
		CityArt._ball(img, 118.0, 40.0, 17.0, 9.0, horse, 0.1)
		CityArt._limb(img, Vector2(130, 36), Vector2(138, 22), 5.0, 4.0, horse)
		CityArt._ball(img, 142.0, 22.0, 6.0, 4.0, horse, 0.15)
		for lx in [106, 112, 124, 130]:
			CityArt._limb(img, Vector2(lx, 46), Vector2(lx + (2 if lx % 4 == 0 else -1), 66), 2.2, 1.6, horse)
		CityArt._limb(img, Vector2(102, 38), Vector2(98, 52), 1.8, 1.2, mane)
		CityArt._rect(img, 133, 16, 6, 3, horse[1])
		# shafts to the carriage
		CityArt._rect(img, 84, 44, 28, 2, CityArt.WOOD_DARK[2])
		# the carriage: a black lacquered box with a window, a lamp, the coachman's seat
		for y in range(18, 52):
			for x in range(20, 84):
				var k: float = float(y - 18) / 34.0
				CityArt._put(img, x, y, CityArt._ramp(p, 0.62 - 0.4 * k - 0.08 * float(x - 20) / 64.0, x, y))
		CityArt._rect(img, 20, 16, 64, 3, p[4])
		CityArt._glass_band(img, 36, 22, 24, 16, CityArt.GOLD, 24)
		CityArt._rect(img, 66, 22, 1, 26, p[0])
		CityArt._rect(img, 86, 18, 3, 8, CityArt.GOLD[3])
		CityArt._rect(img, 72, 10, 14, 6, CityArt.WOOD_DARK[3])
		# the coachman on his seat, in a top hat
		CityArt._ball(img, 78.0, 4.0, 3.0, 3.0, skin, 0.2)
		CityArt._rect(img, 75, 0, 7, 2, CityArt.IRON[0])
		CityArt._rect(img, 74, 7, 9, 8, CityArt.CLOTH_GREEN[1])
		_wheel(img, 34, 58, 12, true)
		_wheel(img, 74, 60, 10, true)
		return img
	var img2 := Image.create_empty(52, 84, false, Image.FORMAT_RGBA8)
	_shadow(img2, 26, 79, 24, 5)
	if view == "back":
		# going away: the carriage's back fills the view, the horse's ears and poll over its roof
		CityArt._ball(img2, 26.0, 10.0, 6.0, 7.0, horse, 0.15)
		CityArt._limb(img2, Vector2(22, 6), Vector2(21, 0), 1.6, 0.8, horse)
		CityArt._limb(img2, Vector2(30, 6), Vector2(31, 0), 1.6, 0.8, horse)
		for y in range(14, 66):
			for x in range(6, 46):
				CityArt._put(img2, x, y, CityArt._ramp(p, 0.6 - 0.32 * float(y - 14) / 52.0 - 0.12 * float(x - 6) / 40.0, x, y))
		CityArt._rect(img2, 4, 12, 44, 4, p[4])
		CityArt._glass_band(img2, 14, 22, 24, 16, CityArt.GOLD, 12)
		CityArt._rect(img2, 10, 46, 32, 2, CityArt.GOLD[2])
		CityArt._rect(img2, 8, 66, 36, 3, CityArt.WOOD_DARK[2])
		for wx in [6, 44]:
			CityArt._rect_shaded(img2, wx - 3, 52, 6, 28, CityArt.WOOD_DARK, 0.5, 0.02)
			CityArt._rect(img2, wx - 3, 64, 6, 2, CityArt.GOLD[3])
		return img2
	# coming on: the horse in front, its long face with a white blaze and blinkers, the
	# carriage and its coachman behind
	for y in range(4, 40):
		for x in range(8, 44):
			CityArt._put(img2, x, y, CityArt._ramp(p, 0.62 - 0.3 * float(y - 4) / 36.0 - 0.12 * float(x - 8) / 36.0, x, y))
	CityArt._rect(img2, 6, 2, 40, 4, p[4])
	CityArt._ball(img2, 26.0, 10.0, 3.0, 3.0, skin, 0.2)
	CityArt._rect(img2, 23, 5, 7, 2, CityArt.IRON[0])
	CityArt._rect(img2, 22, 13, 9, 9, CityArt.CLOTH_GREEN[1])
	for wx in [6, 46]:
		CityArt._rect_shaded(img2, wx - 3, 30, 6, 30, CityArt.WOOD_DARK, 0.5, 0.02)
	CityArt._ball(img2, 26.0, 50.0, 12.0, 11.0, horse, 0.1)
	for lx in [20, 32]:
		CityArt._limb(img2, Vector2(lx, 54), Vector2(lx, 78), 2.6, 2.0, horse)
		CityArt._rect(img2, lx - 2, 76, 5, 2, horse[0])
	CityArt._limb(img2, Vector2(26, 30), Vector2(26, 52), 5.0, 4.0, horse)
	CityArt._limb(img2, Vector2(22, 28), Vector2(21, 22), 1.6, 0.8, horse)
	CityArt._limb(img2, Vector2(30, 28), Vector2(31, 22), 1.6, 0.8, horse)
	CityArt._rect(img2, 25, 34, 2, 14, Color("#efe6d2"))
	CityArt._rect(img2, 20, 34, 3, 4, CityArt.IRON[0])
	CityArt._rect(img2, 29, 34, 3, 4, CityArt.IRON[0])
	CityArt._rect(img2, 22, 50, 8, 2, CityArt.GOLD[3])
	return img2


## [param img] at twice the size by Scale2x (EPX): each pixel becomes four, the corners
## taking a neighbour's colour where two neighbours agree, so edges stay smooth.
static func _scale2x(img: Image) -> Image:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var out := Image.create_empty(w * 2, h * 2, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var p: Color = img.get_pixel(x, y)
			var a: Color = img.get_pixel(x, maxi(y - 1, 0))
			var b: Color = img.get_pixel(mini(x + 1, w - 1), y)
			var c: Color = img.get_pixel(maxi(x - 1, 0), y)
			var d: Color = img.get_pixel(x, mini(y + 1, h - 1))
			out.set_pixel(x * 2, y * 2, a if c == a and c != d and a != b else p)
			out.set_pixel(x * 2 + 1, y * 2, b if a == b and a != c and b != d else p)
			out.set_pixel(x * 2, y * 2 + 1, c if d == c and d != b and c != a else p)
			out.set_pixel(x * 2 + 1, y * 2 + 1, d if b == d and b != a and d != c else p)
	return out
