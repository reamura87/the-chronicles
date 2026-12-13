class_name TitleArt
extends RefCounted
## The main menu backdrop as pixel art, painted pixel by pixel in code (CANON.md L13).
##
## The look follows hand-made pixel art: every surface is a ramp of a few tones, light comes
## from the low sun on the upper left, tones meet in ordered dithering, and noise breaks every
## edge so nothing reads as a plain circle, triangle or box. Leaves, thatch, planks, bricks
## and clouds each get their own texture. Buildings throw shadows down and to the right and
## sit in contact shadow, and the air thickens with distance.
##
## [method render] takes a scene descriptor (TitleScene.describe) and returns an Image of
##
## Runs as: helper class (RefCounted); [method render] is static, one instance per painting.
## Uses: FastNoiseLite and RandomNumberGenerator (seeded from the descriptor, so the picture
##       is deterministic); no other game scripts.
## Used by: TitleScene.gd (builds the descriptor, calls render, caches the image under
##          [constant VERSION]).
## Add here: new scenery, buildings, lighting or palettes of the title picture.
## Not here: choosing what the scene shows (land, settlement, role, job) -> TitleScene.gd;
##           in-game town and building art -> scenes/world/CityArt.gd.
## W x H pixels, shown scaled up with nearest filtering. Same descriptor, same picture.

## Picture width in pixels.
const W: int = 428
## Picture height in pixels.
const H: int = 240
## Raise when the painting changes, so cached pictures are painted again.
const VERSION: int = 3

## 4x4 Bayer matrix (0..15) used for ordered dithering between tones.
const BAYER: Array[float] = [0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0]
## Direction the light comes from (upper left, a little in front), for shading clumps.
const LIGHT: Vector3 = Vector3(-0.62, -0.62, 0.48)

## Pixel buffer, W x H colours, row by row; every drawing helper writes here.
var buf: PackedColorArray = PackedColorArray()
## Seeded random source, so the same descriptor paints the same picture.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Large-scale noise (soft shapes: clouds, hills, clump outlines).
var noise: FastNoiseLite = FastNoiseLite.new()
## Fine noise (texture breaking up edges and flat areas).
var fine: FastNoiseLite = FastNoiseLite.new()
## The scene descriptor passed to [method render] (land, seed, settlement, role, job...).
var d: Dictionary = {}
## Palette of the current land type, built by [method _palette]; tone ramps by name (sky, grass, sea...).
var p: Dictionary = {}
## Position of the sun in the picture, in pixels (upper left).
var sun: Vector2 = Vector2(78, 52)
## Y in pixels of the horizon line.
var horizon: int = 118
## Ground line of the settlement terrace.
var ground_y: int = 168


## The picture for descriptor [param desc].
static func render(desc: Dictionary) -> Image:
	# one painter per picture (it holds the pixel buffer)
	var a := TitleArt.new()
	return a._paint(desc)


## Paints the whole picture for [param desc] from back to front (sky, far land, middle land,
## ground, settlement, foreground, light) and converts [member buf] to an RGB8 Image.
func _paint(desc: Dictionary) -> Image:
	# seed everything from the descriptor, so one descriptor always gives one picture
	d = desc
	var land: String = str(d.get("land", "tropic"))
	p = _palette(land)
	rng.seed = hash("titleart:%d:%s:%s:%s:%s" % [int(d.get("seed", 7)), land, d.get("settlement", ""), d.get("role", ""), d.get("job", "")])
	noise.seed = rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.frequency = 0.02
	fine.seed = rng.randi()
	fine.noise_type = FastNoiseLite.TYPE_SIMPLEX
	fine.frequency = 0.3
	# pixel buffer starts empty; painted back to front
	buf.resize(W * H)

	# back to front: sky, far land, middle land, ground, settlement, foreground, light
	_sky()
	_clouds()
	_far_land(land)
	_mid_land(land)
	_ground(land)
	_field_details(land)
	_settlement()
	_foreground(land)
	_light_and_air()

	# convert the float colours to 8-bit RGB for the Image
	var bytes := PackedByteArray()
	bytes.resize(W * H * 3)
	for i in W * H:
		var c: Color = buf[i]
		bytes[i * 3] = clampi(int(c.r * 255.0 + 0.5), 0, 255)
		bytes[i * 3 + 1] = clampi(int(c.g * 255.0 + 0.5), 0, 255)
		bytes[i * 3 + 2] = clampi(int(c.b * 255.0 + 0.5), 0, 255)
	return Image.create_from_data(W, H, false, Image.FORMAT_RGB8, bytes)


# =============================================================== palette

## Converts hex colour strings to Colors.
func _cols(hexes: Array) -> Array[Color]:
	var out: Array[Color] = []
	for h in hexes:
		out.append(Color(h))
	return out


## Tone ramps, dark to light, for one kind of land in late-afternoon light.
func _palette(land: String) -> Dictionary:
	var q: Dictionary = {
		"sky": _cols(["#2b4c8a", "#335a9b", "#3c69aa", "#4a7ab7", "#5b8cc3", "#709fcd", "#88b2d6", "#a3c4dc", "#c3d4da", "#e4dcc0", "#f4d9a0"]),
		"cloud": _cols(["#7d86a8", "#a3a9c2", "#c9c9d6", "#efe6dc", "#fff6e2"]),
		"far": _cols(["#3d4f7d", "#4f6592", "#667ea8", "#8299bd", "#a6b8d2"]),
		"snowcap": _cols(["#b9c6dc", "#e7eef6"]),
		"hill": _cols(["#2f4c4a", "#3b5e52", "#4b725a", "#5f8862"]),
		"leaf": _cols(["#173325", "#22492f", "#2f6236", "#43803d", "#64a046", "#93c15a"]),
		"grass": _cols(["#2b4a2f", "#3a6034", "#4f773a", "#6a8f43", "#8ea752"]),
		"dirt": _cols(["#5a3d2a", "#7a5538", "#9a7048", "#bb905e", "#d8b27a"]),
		"rock": _cols(["#3b3a40", "#55535a", "#74716f", "#96918a", "#b9b3a6"]),
		"bark": _cols(["#2b1d16", "#40291c", "#5a3a25", "#7a5232"]),
		"wood": _cols(["#3a2618", "#573a23", "#7a5432", "#9c7245", "#bf955f"]),
		"thatch": _cols(["#4a3418", "#6e4f24", "#93702f", "#b89442", "#d9b862", "#efd58a"]),
		"tile": _cols(["#4a1f17", "#6f2e1f", "#934029", "#b85a36", "#d47d4c"]),
		"brick": _cols(["#4f2219", "#723222", "#94452c", "#b4603b", "#cf8253"]),
		"stone": _cols(["#4b4a4c", "#67646a", "#868279", "#a59f91", "#c4bcaa"]),
		"cloth": _cols(["#5b1f1d", "#8a2d27", "#b4412f", "#d6683f"]),
		"skin": _cols(["#5a3423", "#8a5636", "#b07a4f"]),
		"haze": Color("#c9cfd6"),
		"sunlight": Color("#ffd99a"),
		"shadow": Color("#20263f"),
		"sea": _cols(["#1f4f7d", "#2d6c9b", "#4a8fb8", "#8cc0d6", "#e9f0e6"]),
		"snow": false,
		"trees": "broad",
	}
	match land:
		"tropic", "island":
			q["leaf"] = _cols(["#0f2e22", "#18452c", "#215f33", "#2f7d39", "#4f9e3e", "#8cc24f"])
			q["trees"] = "tropic"
		"grass":
			q["grass"] = _cols(["#4b5a2c", "#687538", "#8a913f", "#b0aa4e", "#d3c56a"])
			q["leaf"] = _cols(["#1f3a24", "#2d5230", "#40693a", "#5c8443", "#86a650", "#b4c467"])
			q["trees"] = "savanna"
		"desert":
			q["grass"] = _cols(["#8a5e3a", "#a87849", "#c39259", "#d9ac6d", "#ebc88a"])
			q["dirt"] = _cols(["#6e4a30", "#8c613d", "#a87b4d", "#c49663", "#ddb37c"])
			q["hill"] = _cols(["#7a5a4a", "#946c54", "#ad8262", "#c69b74"])
			q["far"] = _cols(["#8a6f78", "#a1828a", "#b99aa0", "#d1b5b2"])
			q["leaf"] = _cols(["#2f3a22", "#45502b", "#5c6834", "#768340", "#93a04d", "#b1b862"])
			q["sky"] = _cols(["#3a5d97", "#4d77b0", "#6a92c4", "#97b4d0", "#cfc8bd", "#f0d3a6", "#f8d896"])
			q["trees"] = "dry"
		"taiga", "mountain":
			q["leaf"] = _cols(["#0d2324", "#143331", "#1e4639", "#2c5c42", "#41764b", "#6a9a5c"])
			q["hill"] = _cols(["#26403f", "#30514a", "#3d6352", "#4f775b"])
			q["trees"] = "pine"
			q["snow"] = land == "mountain"
		"snow":
			q["grass"] = _cols(["#8b9bb4", "#a9b8cc", "#c7d3e0", "#e2eaf1", "#f7fafc"])
			q["leaf"] = _cols(["#0e2226", "#163235", "#21443f", "#2f5948", "#447155", "#6c9070"])
			q["hill"] = _cols(["#7d8ea8", "#96a7bf", "#b3c1d3", "#d2dce8"])
			q["trees"] = "pine"
			q["snow"] = true
	return q


# =============================================================== pixel helpers

## Writes colour [param c] at pixel (x, y); ignores points outside the picture.
func _put(x: int, y: int, c: Color) -> void:
	# ignore points outside the picture
	if x >= 0 and y >= 0 and x < W and y < H:
		buf[y * W + x] = c


## Colour at pixel (x, y); black outside the picture.
func _px(x: int, y: int) -> Color:
	if x >= 0 and y >= 0 and x < W and y < H:
		return buf[y * W + x]
	return Color.BLACK


## Blends colour [param c] over pixel (x, y) by [param a] (0..1); ignores points outside.
func _mix(x: int, y: int, c: Color, a: float) -> void:
	# ignore points outside the picture
	if x >= 0 and y >= 0 and x < W and y < H:
		var i: int = y * W + x
		buf[i] = buf[i].lerp(c, clampf(a, 0.0, 1.0))


## Ordered-dither threshold (0..1) for pixel (x, y), from [constant BAYER].
func _dith(x: int, y: int) -> float:
	return (BAYER[(y & 3) * 4 + (x & 3)] + 0.5) / 16.0


## A tone from [param tones] (dark to light) for brightness [param t] in 0..1. Steps meet in
## a narrow band of ordered dithering, the way pixel artists blend two tones.
func _ramp(tones: Array, t: float, x: int, y: int, sharp: float = 2.6) -> Color:
	# pick a tone with a narrow dither between neighbouring tones
	var n: int = tones.size() - 1
	var f: float = clampf(t, 0.0, 0.9999) * n
	var i: int = int(f)
	var frac: float = clampf((f - i - 0.5) * sharp + 0.5, 0.0, 1.0)
	if i < n and frac > _dith(x, y):
		return tones[i + 1]
	return tones[i]


## Darkens or tints the pixels of a region by [param a] (a cast or contact shadow), in two
## dithered steps so the shadow edge stays crisp.
func _shade(x: int, y: int, a: float) -> void:
	var step: float = 1.0 if a > _dith(x, y) * 0.9 + 0.05 else 0.0
	if step > 0.0:
		_mix(x, y, p["shadow"], 0.34 * clampf(a + 0.3, 0.0, 1.0))


## A clump: a lumpy sphere lit from the upper left, in the tones of [param tones]. Leaves,
## bushes, cloud puffs and boulders are all clumps; [param tex] is how much small-scale
## noise breaks the shading into clusters, [param rough] how ragged the outline is.
func _clump(cx: float, cy: float, r: float, tones: Array, rough: float = 0.28, tex: float = 0.3,
		bias: float = 0.0, haze: float = 0.0, sx: float = 1.0, flat_below: float = 99999.0, tex_freq: float = 0.55) -> void:
	var rx: float = r * sx
	for y in range(int(cy - r * 1.4) - 1, int(cy + r * 1.4) + 2):
		if y < 0 or y >= H or float(y) > flat_below:
			continue
		for x in range(int(cx - rx * 1.4) - 1, int(cx + rx * 1.4) + 2):
			if x < 0 or x >= W:
				continue
			var dx: float = (x - cx) / rx
			var dy: float = (y - cy) / r
			var dist: float = sqrt(dx * dx + dy * dy)
			var edge: float = 1.0 + rough * noise.get_noise_2d(x * 3.1 + cx * 13.0, y * 3.1 + cy * 7.0)
			if dist > edge:
				continue
			var nz: float = sqrt(maxf(0.0, 1.0 - minf(1.0, dist * dist)))
			var lam: float = dx * LIGHT.x + dy * LIGHT.y + nz * LIGHT.z
			var t: float = 0.5 + 0.55 * lam + bias + tex * fine.get_noise_2d(x * tex_freq * 3.0, y * tex_freq * 3.0)
			if dist > edge - 0.16 and lam < 0.15:
				t -= 0.3
			var c: Color = _ramp(tones, t, x, y)
			if haze > 0.0:
				c = c.lerp(p["haze"], haze)
			_put(x, y, c)


## Fills the polygon [param poly] row by row, calling [param shader](x, y) -> Color.
func _fill(poly: PackedVector2Array, shader: Callable) -> void:
	var y0: int = H
	var y1: int = 0
	for v in poly:
		y0 = mini(y0, int(floor(v.y)))
		y1 = maxi(y1, int(ceil(v.y)))
	for y in range(maxi(0, y0), mini(H - 1, y1) + 1):
		var xs: Array[float] = []
		var fy: float = y + 0.5
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			if (a.y <= fy and b.y > fy) or (b.y <= fy and a.y > fy):
				xs.append(a.x + (fy - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			for x in range(maxi(0, int(round(xs[k]))), mini(W - 1, int(round(xs[k + 1]) - 1)) + 1):
				var c: Variant = shader.call(x, y)
				if c is Color:
					_put(x, y, c)


# =============================================================== sky and clouds

## Paints the sky gradient and the sun glow.
func _sky() -> void:
	# sky gradient from p["sky"], then the sun disc
	var tones: Array = p["sky"]
	for y in H:
		for x in W:
			var t: float = clampf(float(y) / (horizon + 12), 0.0, 1.0)
			var glow: float = clampf(1.0 - sun.distance_to(Vector2(x, sun.y + (y - sun.y) * 1.8)) / 230.0, 0.0, 1.0)
			_put(x, y, _ramp(tones, t * 0.82 + glow * glow * 0.42, x, y, 12.0))
	# The sun: a soft disc with a bright core.
	for y in range(int(sun.y) - 14, int(sun.y) + 15):
		for x in range(int(sun.x) - 14, int(sun.x) + 15):
			var dd: float = Vector2(x, y).distance_to(sun)
			if dd < 7.5:
				_put(x, y, Color("#fffbe8") if dd < 6.0 else Color("#ffeec0"))
			elif dd < 10.0:
				_mix(x, y, Color("#ffe9b8"), 0.35)


## Paints thin light streaks low in the sky and a few cumulus banks.
func _clouds() -> void:
	var tones: Array = p["cloud"]
	# Thin streaks low in the sky, catching the light.
	for i in 7:
		var cy: float = rng.randf_range(horizon - 42, horizon - 8)
		var cx: float = rng.randf_range(-20, W + 20)
		for k in rng.randi_range(4, 8):
			_clump(cx + k * rng.randf_range(5, 9), cy + rng.randf_range(-1, 1), rng.randf_range(2.0, 3.5), tones,
				0.35, 0.2, 0.05, 0.35, 3.2, cy + 1.5)
	# Cumulus: piles of puffs on a flat, shaded base.
	var banks: Array[Vector2] = [Vector2(rng.randf_range(150, 230), rng.randf_range(40, 62)),
		Vector2(rng.randf_range(300, 400), rng.randf_range(26, 50)), Vector2(rng.randf_range(-10, 40), rng.randf_range(22, 34))]
	for bank in banks:
		var width: float = rng.randf_range(50, 90)
		var base: float = bank.y
		var puffs: Array[Vector3] = []
		for k in 16:
			var u: float = rng.randf_range(-1.0, 1.0)
			var tall: float = (1.0 - u * u) * rng.randf_range(10.0, 18.0)
			var r: float = rng.randf_range(5.0, 9.0) + (1.0 - absf(u)) * 6.0
			puffs.append(Vector3(bank.x + u * width * 0.5, base - tall * 0.8 - r * 0.25, r))
		puffs.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y > b.y)
		for pf in puffs:
			_clump(pf.x, pf.y, pf.z, tones, 0.22, 0.16, 0.08, 0.0, 1.15, base + 2.0, 0.35)
		# Flat underside in the shade tone.
		for x in range(int(bank.x - width * 0.55), int(bank.x + width * 0.55)):
			for y in range(int(base) - 2, int(base) + 2):
				var c: Color = _px(x, y)
				if c.b > 0.75 and c.r > 0.6:
					_put(x, y, _ramp(tones, 0.15 + 0.1 * fine.get_noise_2d(x * 2.0, y * 2.0), x, y))


# =============================================================== far and middle land

## Paints the far land by [param land]: the sea for an island, mountain ranges ([method _range]) otherwise, plus mesas in the desert.
func _far_land(land: String) -> void:
	if land == "island":
		_sea()
		return
	var tall: float = 64.0 if land in ["mountain", "snow", "taiga"] else (30.0 if land == "desert" else 44.0)
	for layer in 2:
		_range(layer, horizon + 4 + layer * 10, tall * (1.0 - layer * 0.42), 0.3 - layer * 0.16)
	if land == "desert":
		for i in 3:
			_mesa(rng.randf_range(170, 400), horizon + 14, rng.randf_range(16, 34), rng.randf_range(12, 22))


## One mountain range: overlapping peaks, each with a lit face on the left and a shaded face
## on the right split by a wandering ridge line, erosion gullies running down both faces,
## snow above a ragged snow line, and haze thickening toward the foot.
func _range(layer: int, base: float, amp: float, haze: float) -> void:
	var tones: Array = p["far"]
	var peaks: Array[Vector3] = []
	var x0: float = -30.0
	while x0 < W + 30:
		var hw: float = rng.randf_range(34, 70) * (1.0 - layer * 0.25)
		var ph: float = amp * rng.randf_range(0.55, 1.0)
		peaks.append(Vector3(x0 + hw * 0.5, ph, hw))
		# Shoulders: lower sub-peaks on the flanks, so no peak is a clean triangle.
		for side in [-1.0, 1.0]:
			if rng.randf() < 0.75:
				var off: float = hw * rng.randf_range(0.25, 0.5) * side
				peaks.append(Vector3(x0 + hw * 0.5 + off, ph * rng.randf_range(0.6, 0.82), hw * rng.randf_range(0.35, 0.55)))
		x0 += hw * rng.randf_range(0.55, 0.9)
	for x in W:
		# The front-most surface at this column wins; remember whose peak it is.
		var best: float = -1.0
		var owner := Vector3.ZERO
		for pk in peaks:
			var u: float = absf(x - pk.x) / pk.z
			if u >= 1.0:
				continue
			var hgt: float = pk.y * pow(1.0 - u, 1.25)
			if hgt > best:
				best = hgt
				owner = pk
		if best < 0.0:
			continue
		best += (2.2 * noise.get_noise_2d(x * 3.0, layer * 31.0) + 3.5 * noise.get_noise_2d(x * 1.2, layer * 31.0 + 9.0)) * (best / amp)
		var top: float = base - best
		var peak_y: float = base - owner.y
		for y in range(maxi(0, int(top)), mini(H, int(base) + 30)):
			var down: float = y - peak_y
			var ridge_x: float = owner.x + down * 0.18 + 5.0 * noise.get_noise_2d(y * 1.4, owner.x)
			var lit_side: bool = x < ridge_x
			var dist: float = absf(x - ridge_x) / maxf(4.0, owner.z * 0.6)
			# Gullies follow the fall line: down-left on the lit face, down-right on the other.
			var along: float = x + (y - top) * (0.7 if lit_side else -0.7)
			var gully: float = noise.get_noise_2d(along * 0.9, owner.x * 0.1 + layer * 50.0)
			var t: float
			if lit_side:
				t = 0.78 - dist * 0.18
			else:
				t = 0.36 - dist * 0.1
			if gully > 0.32:
				t -= 0.2
			elif gully < -0.45:
				t += 0.1
			t -= clampf((y - top) / 40.0, 0.0, 1.0) * 0.12
			var c: Color = _ramp(tones, t, x, y, 3.5)
			var snowline: float = peak_y + owner.y * (0.32 + 0.12 * noise.get_noise_2d(x * 1.8, owner.x * 0.3)) + (gully * 6.0)
			if p["snow"] and y < snowline and layer == 0:
				c = _ramp(p["snowcap"], 0.85 if lit_side else 0.4, x, y, 3.5)
			elif not p["snow"] and owner.y > amp * 0.85 and y < peak_y + owner.y * 0.12 and lit_side and layer == 0:
				c = c.lerp(Color("#e8ecf2"), 0.5)
			c = c.lerp(p["haze"], haze + clampf((y - (base - 16.0)) / 20.0, 0.0, 1.0) * 0.35)
			_put(x, y, c)


## Paints one flat-topped hill (mesa) centred at [param cx] on [param base] with [param half] width and [param height] (pixels); lit on the left, shaded on the right, hazy.
func _mesa(cx: float, base: float, half: float, height: float) -> void:
	var tones: Array = p["hill"]
	for x in range(int(cx - half), int(cx + half)):
		var u: float = absf(x - cx) / half
		var top: float = base - height * (1.0 if u < 0.7 else 1.0 - (u - 0.7) / 0.3)
		top += 1.5 * noise.get_noise_2d(x * 2.0, 3.0)
		for y in range(int(top), int(base) + 4):
			var band: float = 0.12 * sin((y - top) * 0.9) + 0.1 * fine.get_noise_2d(x * 0.8, y * 0.4)
			var t: float = (0.75 if x < cx else 0.35) + band - (y - top) / height * 0.2
			_put(x, y, _ramp(tones, t, x, y).lerp(p["haze"], 0.3))


## Paints the sea from the horizon down (tone from noise, bright glints under the sun) and three small hazy islets on the horizon.
func _sea() -> void:
	var tones: Array = p["sea"]
	for y in range(horizon - 2, H):
		for x in W:
			var t: float = 0.25 + (y - horizon) / 160.0 + 0.12 * fine.get_noise_2d(x * 0.15, y * 1.2)
			var glint: float = clampf(1.0 - absf(x - sun.x) / 90.0, 0.0, 1.0)
			if glint > 0.0 and fine.get_noise_2d(x * 0.6, y * 2.5) > 0.55 - glint * 0.25:
				t = 0.95
			_put(x, y, _ramp(tones, t, x, y))
	for i in 3:
		var cx: float = rng.randf_range(200, 420)
		var hw: float = rng.randf_range(14, 30)
		for x in range(int(cx - hw), int(cx + hw)):
			var u: float = (x - cx) / hw
			var top: float = horizon - 1 - (1.0 - u * u) * rng.randf_range(7, 9) - 1.5 * noise.get_noise_2d(x * 2.0, cx)
			for y in range(int(top), horizon):
				_put(x, y, _ramp(p["hill"], 0.55 - (y - top) * 0.04 + (0.25 if u < 0 else -0.1), x, y).lerp(p["haze"], 0.4))


## The forest (or plain) between the far land and the settlement, in two rows.
func _mid_land(land: String) -> void:
	var trees: String = p["trees"]
	if land == "island":
		_shore()
		return
	for row in 2:
		var base: float = horizon + 14 + row * 14
		var haze: float = 0.42 - row * 0.2
		# The land under the row.
		for x in W:
			var top: float = base - 3.0 - 4.0 * noise.get_noise_2d(x * 0.8, 200.0 + row * 33.0)
			for y in range(int(top), H):
				var t: float = 0.42 + 0.18 * noise.get_noise_2d(x * 1.5, y * 3.0) - (y - top) * 0.012
				_put(x, y, _ramp(p["leaf"], t * 0.8, x, y).lerp(p["haze"], haze * 0.8))
		if land in ["desert", "snow"] and row == 0:
			continue
		var x: float = -6.0
		while x < W + 6:
			var s: float = rng.randf_range(5.0, 8.0) * (1.0 + row * 0.35)
			var gy: float = base - 2.0 - 4.0 * noise.get_noise_2d(x * 0.8, 200.0 + row * 33.0)
			_tree_small(Vector2(x, gy), s, trees, haze)
			x += s * (0.7 if trees in ["tropic", "broad", "pine"] else rng.randf_range(2.5, 5.0))


## Island: the sea runs to a near beach of pale sand with wet dark edge and foam,
## with palms standing along the shore.
func _shore() -> void:
	var sand: Array = p["dirt"]
	for x in W:
		var top: float = horizon + 30.0 + 5.0 * noise.get_noise_2d(x * 0.7, 410.0) + (W - x) * 0.02
		for y in range(int(top) - 2, H):
			var d: float = y - top
			var c: Color
			if d < 0.0:
				c = Color("#e9f2f2") if fine.get_noise_2d(x * 1.5, y * 3.0) > -0.2 else _ramp(p["sea"], 0.85, x, y)
			elif d < 2.0:
				c = _ramp(sand, 0.3, x, y)
			else:
				c = _ramp(sand, 0.72 + 0.15 * fine.get_noise_2d(x * 0.9, y * 1.6) - d * 0.006, x, y)
			_put(x, y, c)
	var x: float = 250.0
	while x < W + 6:
		var gy: float = horizon + 33.0 + rng.randf_range(0, 6)
		_palm(Vector2(x, gy), rng.randf_range(22, 34), 0.05)
		x += rng.randf_range(16, 40)


## A distant tree: a few leaf clumps (or a pine's stacked boughs) over a dark trunk.
func _tree_small(at: Vector2, s: float, kind: String, haze: float) -> void:
	var leaf: Array = p["leaf"]
	if kind == "pine":
		_pine(at, s * 2.2, haze)
		return
	if kind == "tropic" and rng.randf() < 0.25:
		_palm(at, s * 2.4, haze)
		return
	if kind == "dry" and rng.randf() < 0.6:
		_clump(at.x, at.y - s * 0.3, s * 0.45, leaf, 0.4, 0.3, -0.05, haze, 1.3)
		return
	var lift: float = s * (1.4 if kind == "savanna" else 1.0)
	# Trunk and a fork, then a crown of uneven leaf clumps, back ones first and darker.
	var trunk_top: float = at.y - lift - s * 0.3
	for yy in range(int(trunk_top), int(at.y) + 1 if haze < 0.2 else int(trunk_top)):
		_put(int(at.x), yy, (p["bark"] as Array)[1].lerp(p["haze"], haze))
		_put(int(at.x) + 1, yy, (p["bark"] as Array)[0].lerp(p["haze"], haze))
	var n: int = rng.randi_range(5, 7)
	for i in n:
		var a: float = rng.randf_range(-PI, 0.0)
		var rr: float = s * rng.randf_range(0.25, 0.7)
		var cx: float = at.x + cos(a) * rr * (1.5 if kind == "savanna" else 1.0)
		var cy: float = trunk_top - s * 0.2 + sin(a) * rr * 0.8
		_clump(cx, cy, s * rng.randf_range(0.35, 0.55), leaf, 0.4, 0.4, -0.18 + float(i) / n * 0.22, haze, 1.3 if kind == "savanna" else 1.1)


## A conifer: tiers of drooping boughs, each wider than the one above, lit on the left,
## with the shadow of each tier on the one below and (in snow) snow on the tier tops.
func _pine(at: Vector2, h: float, haze: float) -> void:
	var leaf: Array = p["leaf"]
	var tiers: int = maxi(3, int(h / 7.0))
	var trunk_h: float = h * 0.1
	var crown_h: float = h - trunk_h
	for y in range(int(at.y - trunk_h), int(at.y) + 1):
		for x in range(int(at.x - maxf(0.0, h * 0.02)), int(at.x + maxf(1.0, h * 0.02)) + 1):
			_put(x, y, _ramp(p["bark"], 0.6 - (x - at.x) * 0.2, x, y).lerp(p["haze"], haze))
	for i in tiers:
		var ty: float = at.y - trunk_h - crown_h + crown_h * float(i) / tiers
		var th: float = crown_h / tiers * 1.55
		var bw: float = (0.18 + 0.82 * float(i + 1) / tiers) * h * (0.24 if h > 40.0 else 0.32)
		for y in range(int(ty), int(ty + th) + 1):
			var v: float = (y - ty) / th
			var hw: float = bw * pow(v, 0.75)
			for x in range(int(at.x - hw) - 1, int(at.x + hw) + 2):
				var side: float = (x - at.x) / maxf(1.0, hw)
				var droop: float = 1.0 - 0.28 * side * side
				if v > droop + 0.08 * fine.get_noise_2d(x * 2.2, y * 0.8):
					continue
				if absf(side) > 1.0 + 0.25 * fine.get_noise_2d(x * 1.7, y * 2.3):
					continue
				var t: float = 0.5 + (-side * 0.38 - v * 0.25 + 0.22 * fine.get_noise_2d(x * 1.4, y * 1.9)) * (1.0 - haze * 1.2)
				if v > droop - 0.18:
					t -= 0.22
				var c: Color = _ramp(leaf, t, x, y)
				if p["snow"] and v < 0.22 + 0.1 * fine.get_noise_2d(x * 2.0, y) and side < 0.5:
					c = _ramp(p["snowcap"], 0.55 - side * 0.3, x, y)
				_put(x, y, c.lerp(p["haze"], haze))


## Paints a palm tree at [param at] of height [param h], tinted toward the haze by [param haze] (0..1).
func _palm(at: Vector2, h: float, haze: float) -> void:
	var bark: Array = p["bark"]
	var lean: float = rng.randf_range(-0.25, 0.35)
	var crown := at + Vector2(lean * h, -h)
	for k in int(h):
		var u: float = float(k) / h
		var q: Vector2 = at.lerp(crown, u) + Vector2(sin(u * 3.0) * 1.2, 0)
		_put(int(q.x), int(q.y), _ramp(bark, 0.7 if k % 3 == 0 else 0.4, int(q.x), int(q.y)).lerp(p["haze"], haze))
		_put(int(q.x) + 1, int(q.y), _ramp(bark, 0.15, int(q.x), int(q.y)).lerp(p["haze"], haze))
	var leaf: Array = p["leaf"]
	var fronds: int = 9
	for f in fronds:
		var ang: float = -PI * 1.05 + f * PI * 1.1 / (fronds - 1) + rng.randf_range(-0.12, 0.12)
		var len: float = h * rng.randf_range(0.42, 0.56)
		var droop: float = rng.randf_range(0.5, 0.8)
		var prev: Vector2 = crown
		var steps: int = int(len * 1.5)
		for k in steps:
			var u: float = float(k) / steps
			var q: Vector2 = crown + Vector2(cos(ang), sin(ang) * 0.6) * len * u + Vector2(0, u * u * len * droop)
			var dir: Vector2 = (q - prev).normalized() if k > 0 else Vector2(cos(ang), sin(ang))
			prev = q
			var lit: float = 0.82 - u * 0.35 - (0.22 if cos(ang) > 0.2 else 0.0) - (0.15 if f % 2 == 1 else 0.0)
			_put(int(q.x), int(q.y), _ramp(leaf, lit - 0.15, int(q.x), int(q.y)).lerp(p["haze"], haze))
			if k % 2 == 0 and u > 0.08:
				var perp := Vector2(-dir.y, dir.x)
				var leaflet: float = (1.0 - u * 0.7) * h * 0.09 + 1.0
				for side in [-1.0, 1.0]:
					for j in int(leaflet):
						var e: Vector2 = q + (perp * side * 0.8 + Vector2(0, 0.75) + dir * 0.35).normalized() * (j + 1)
						var tt: float = lit - (0.1 if side > 0 else 0.0) - j * 0.04
						_put(int(e.x), int(e.y), _ramp(leaf, tt, int(e.x), int(e.y)).lerp(p["haze"], haze))


# =============================================================== ground

## Path of the dirt track: its centre x at row [param y].
func _path_x(y: float) -> float:
	return 150.0 + (y - ground_y) * 1.6 + 10.0 * sin((y - ground_y) * 0.07)


## Paints the settlement terrace for [param land]: grass shaded by noise, the dirt track (see [method _path_x]), then grass blades and small flowers (not on snow or desert).
func _ground(land: String) -> void:
	# grass and dirt tone ramps from the palette
	var grass: Array = p["grass"]
	var dirt: Array = p["dirt"]
	for y in range(ground_y - 14, H):
		for x in W:
			var top: float = ground_y - 10.0 + 6.0 * noise.get_noise_2d(x * 0.6, 77.0) + (x - 140) * (x - 140) * 0.00012
			if y < top:
				continue
			var t: float = 0.5 + 0.2 * noise.get_noise_2d(x * 2.0, y * 4.0) + 0.16 * fine.get_noise_2d(x * 0.9, y * 1.8) - (y - ground_y) * 0.0035
			t += 0.16 * noise.get_noise_2d(x * 0.35 + 40.0, y * 0.9)
			if noise.get_noise_2d(x * 0.16 + 300.0, y * 0.45) > 0.18 + _dith(x, y) * 0.08:
				t -= 0.24
			if y < top + 2:
				t += 0.22
			var c: Color = _ramp(grass, t, x, y)
			var pw: float = 3.0 + (y - ground_y) * 0.16
			var off: float = absf(x - _path_x(y))
			if y > ground_y - 2 and off < pw + 1.5 * fine.get_noise_2d(x * 0.5, y * 0.5):
				var dt: float = 0.55 + 0.25 * fine.get_noise_2d(x * 1.3, y * 2.2) - off / pw * 0.25
				c = _ramp(dirt, dt, x, y)
				if fine.get_noise_2d(x * 2.7, y * 2.7) > 0.62:
					c = (p["rock"] as Array)[3]
			_put(x, y, c)
	# Grass blades and small flowers over the field.
	if land != "snow" and land != "desert":
		for i in 1400:
			var gx: int = rng.randi_range(0, W - 1)
			var gy: int = rng.randi_range(ground_y - 4, H - 1)
			if absf(gx - _path_x(gy)) < 4.0 + (gy - ground_y) * 0.16:
				continue
			var len: int = 1 + int((gy - ground_y) / 22.0) + rng.randi_range(0, 1)
			var c: Color = (grass as Array)[rng.randi_range(2, 4)]
			for k in len:
				_put(gx + (1 if k == len - 1 and rng.randf() < 0.3 else 0), gy - k, c)
		for i in 90:
			var fx: int = rng.randi_range(0, W - 1)
			var fy: int = rng.randi_range(ground_y + 6, H - 1)
			_put(fx, fy, [Color("#f2e6a6"), Color("#e9a6b8"), Color("#f4f1ea"), Color("#e7c35a")][rng.randi_range(0, 3)])


## Bushes, stones and small trees scattered over the field, so the land has things in it,
## kept off the path and away from where the settlement stands.
func _field_details(land: String) -> void:
	var trees: String = p["trees"]
	for i in 7:
		var tx: float = rng.randf_range(262, 420)
		var ty: float = ground_y - 8 + rng.randf_range(-2, 6)
		_ground_shadow(tx - 4, ty, 8, 10)
		if trees == "pine":
			_pine(Vector2(tx, ty), rng.randf_range(18, 28), 0.08)
		elif trees == "tropic" and rng.randf() < 0.4:
			_palm(Vector2(tx, ty), rng.randf_range(22, 30), 0.08)
		elif land != "snow":
			for k in 4:
				_clump(tx + rng.randf_range(-5, 5), ty - 9 - rng.randf_range(0, 7), rng.randf_range(4.5, 6.5), p["leaf"], 0.3, 0.35, -0.05 + k * 0.05, 0.08)
			for yy in range(int(ty - 5), int(ty) + 1):
				_put(int(tx), yy, (p["bark"] as Array)[2])
				_put(int(tx) + 1, yy, (p["bark"] as Array)[0])
	for i in 26:
		var bx: float = rng.randf_range(0, W)
		var by: float = rng.randf_range(ground_y + 8, H - 14)
		if absf(bx - _path_x(by)) < 10.0 + (by - ground_y) * 0.2 or (bx < 262 and by < ground_y + 62):
			continue
		var r: float = rng.randf_range(2.5, 5.5) * (1.0 + (by - ground_y) / 80.0)
		if rng.randf() < 0.3:
			_ground_shadow(bx - r, by + r * 0.3, r * 2, r)
			_clump(bx, by, r * 0.7, p["rock"], 0.3, 0.3, 0.05, 0.0, 1.3, by + r * 0.4)
		elif land not in ["desert", "snow"]:
			_ground_shadow(bx - r, by + r * 0.5, r * 2, r * 1.5)
			_clump(bx, by, r, p["leaf"], 0.35, 0.4, -0.02, 0.0, 1.4, by + r * 0.55)


# =============================================================== settlement

## The life on the hill: what is built depends on the era's settlement style and the role.
func _settlement() -> void:
	var style: String = str(d.get("settlement", "camp"))
	var role: String = str(d.get("role", "commoner"))
	var items: Array[Dictionary] = []
	match role:
		"leader":
			var hall_w: int = 78 if style != "camp" else 64
			items.append({"kind": "hall", "x": 92, "y": ground_y + 18, "w": hall_w})
			var spots: Array[Vector3] = [Vector3(190, ground_y + 8, 42), Vector3(50, ground_y + 2, 38), Vector3(236, ground_y - 4, 32),
				Vector3(150, ground_y - 9, 28), Vector3(214, ground_y + 44, 46), Vector3(104, ground_y - 12, 26)]
			var n: int = 3 + ["camp", "village", "town", "city"].find(style)
			for i in mini(n, spots.size()):
				items.append({"kind": "house", "x": spots[i].x, "y": spots[i].y, "w": spots[i].z})
			if style in ["town", "city"]:
				items.append({"kind": "wall", "x": 44, "y": ground_y + 58, "w": 220})
			if style == "city":
				items.append({"kind": "gate", "x": _path_x(ground_y + 58) - 16, "y": ground_y + 58, "w": 32})
			items.append({"kind": "banner", "x": 150, "y": ground_y + 24, "w": 0})
			for i in 7:
				items.append({"kind": "person", "x": rng.randf_range(60, 240), "y": ground_y + rng.randf_range(14, 50), "w": 0})
		"worker":
			items.append({"kind": "house", "x": 64, "y": ground_y + 26, "w": 72})
			items.append({"kind": "work", "x": 170, "y": ground_y + 36, "w": 52})
			items.append({"kind": "house", "x": 226, "y": ground_y - 4, "w": 32})
			items.append({"kind": "house", "x": 168, "y": ground_y - 8, "w": 26})
			items.append({"kind": "person", "x": 182, "y": ground_y + 40, "w": 0})
			items.append({"kind": "person", "x": 150, "y": ground_y + 30, "w": 0})
		_:
			items.append({"kind": "house", "x": 66, "y": ground_y + 30, "w": 92})
			items.append({"kind": "fire", "x": 196, "y": ground_y + 38, "w": 0})
			items.append({"kind": "house", "x": 228, "y": ground_y - 4, "w": 30})
			items.append({"kind": "house", "x": 176, "y": ground_y - 8, "w": 24})
			for i in 3:
				items.append({"kind": "person", "x": 178 + i * 11, "y": ground_y + 34 + (i % 2) * 5, "w": 0})
	# Far things first, near things last.
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for it in items:
		var x: float = float(it["x"])
		var y: float = float(it["y"])
		var w: float = float(it["w"])
		match str(it["kind"]):
			"house":
				_building(style, x, y, w, false)
			"hall":
				_building(style, x, y, w, true)
			"wall":
				_wall(style, x, y, w)
			"gate":
				_gate(x, y, w)
			"banner":
				_banner(x, y)
			"person":
				_person(x, y)
			"work":
				_work(x, y, w)
			"fire":
				_fire(x, y)


## Contact and cast shadow under something [param w] wide standing at ([param x], [param y]):
## dark right under it, stretching down and to the right, away from the sun.
func _ground_shadow(x: float, y: float, w: float, len: float) -> void:
	for yy in range(int(y) - 2, int(y + len * 0.35) + 1):
		var u: float = (yy - (y - 2)) / maxf(1.0, len * 0.35 + 2)
		var x0: float = x - 1 + u * len * 0.6
		var x1: float = x + w + 2 + u * len
		for xx in range(int(x0), int(x1)):
			_shade(xx, yy, 0.85 - u * 0.6)


## One building in the era's way of building. Width [param w]; a hall is grander.
func _building(style: String, x: float, y: float, w: float, hall: bool) -> void:
	match style:
		"camp":
			_hut(x, y, w, hall)
		"city":
			_house_raised(x, y, w, hall, "tile", true)
		"town":
			_house_raised(x, y, w, hall, "thatch", true)
		_:
			_house_raised(x, y, w, hall, "thatch", false)


## A dome hut of bent poles under layers of leaves and grass, with a dark doorway.
func _hut(x: float, y: float, w: float, hall: bool) -> void:
	var h: float = w * 0.62
	_ground_shadow(x, y, w, h * 0.9)
	var cx: float = x + w * 0.5
	var thatch: Array = p["thatch"]
	for yy in range(int(y - h), int(y) + 1):
		for xx in range(int(x), int(x + w) + 1):
			var u: float = (xx - cx) / (w * 0.5)
			var v: float = (y - yy) / h
			var edge: float = 1.0 - u * u
			edge += 0.06 * noise.get_noise_2d(xx * 3.0, yy * 3.0)
			if v > edge or v < 0.0:
				continue
			var t: float = 0.55 - u * 0.3 + (v - 0.5) * 0.25 + 0.22 * fine.get_noise_2d(xx * 1.4, yy * 0.4)
			if int(y - yy + 2.0 * sin(xx * 0.7)) % 3 == 0:
				t -= 0.25
			if v > edge - 0.06:
				t -= 0.2
			var c: Color = _ramp(thatch, t, xx, yy)
			if p["snow"] and v > edge - 0.22 + 0.08 * fine.get_noise_2d(xx * 2.0, 4.0) and u < 0.7:
				c = _ramp(p["snowcap"], 0.75 - u * 0.25, xx, yy)
			_put(xx, yy, c)
	# Doorway with a hanging hide.
	var dw: float = w * 0.2
	for yy in range(int(y - h * 0.48), int(y) + 1):
		for xx in range(int(cx - dw * 0.5), int(cx + dw * 0.5) + 1):
			var u: float = (xx - cx) / (dw * 0.5)
			if (y - yy) / (h * 0.48) <= 1.0 - u * u * 0.6:
				_put(xx, yy, Color("#1d140e") if xx > cx - dw * 0.15 else Color("#6e4a33"))
	# Pole ends crossing over the top.
	var top := Vector2(cx, y - h)
	for k in 4:
		var q: Vector2 = top + Vector2(-2 + k * 1.4, -1 - k % 2)
		_put(int(q.x), int(q.y), (p["wood"] as Array)[1])
		_put(int(q.x) + (1 if k < 2 else -1), int(q.y) - 1, (p["wood"] as Array)[2])
	if hall:
		_pole(x - 8, y, 30)


## A carved pole with painted bands, beside the chief's hut.
func _pole(x: float, y: float, h: float) -> void:
	var wood: Array = p["wood"]
	for yy in range(int(y - h), int(y) + 1):
		var band: int = int((y - yy) / 5.0) % 3
		for xx in range(int(x), int(x) + 3):
			var c: Color = _ramp(wood, 0.75 - (xx - x) * 0.25, xx, yy)
			if band == 1:
				c = _ramp(p["cloth"], 0.7 - (xx - x) * 0.25, xx, yy)
			_put(xx, yy, c)
	_ground_shadow(x, y, 3, 10)


## A house on posts with a long roof (rumah panggung), seen three-quarters on: a lit gable
## end on the left, the long front in half light, a deep eave shadow on the wall. The town
## era sweeps the ridge up at both ends; the city era roofs it with clay tiles on a brick
## footing.
func _house_raised(x: float, y: float, w: float, hall: bool, roof: String, swept: bool) -> void:
	var s: float = w / 40.0
	var post_h: float = (8.0 if not hall else 10.0) * s
	var wall_h: float = 11.0 * s
	var side: float = w * 0.3
	var roof_h: float = (12.0 if not swept else 13.0) * s
	var floor_y: float = y - post_h
	var wall_top: float = floor_y - wall_h
	var front_x: float = x + side
	var front_w: float = w - side
	_ground_shadow(x, y, w, roof_h + wall_h)
	var wood: Array = p["wood"]
	if roof == "tile":
		# Brick footing instead of open posts.
		for yy in range(int(floor_y), int(y) + 1):
			for xx in range(int(x), int(x + w) + 1):
				var row: int = int(yy - floor_y) / 2
				var joint: bool = (yy - int(floor_y)) % 2 == 1 or (xx + row * 2) % 5 == 0
				var t: float = (0.75 if xx < front_x else 0.45) + 0.12 * fine.get_noise_2d(xx * 1.7, yy * 1.7)
				_put(xx, yy, _ramp(p["brick"], t - (0.35 if joint else 0.0), xx, yy))
	else:
		# Posts, the dark space under the floor, and a ladder.
		for yy in range(int(floor_y), int(y) + 1):
			for xx in range(int(x) + 1, int(x + w)):
				_shade(xx, yy, 0.9)
		var n_posts: int = maxi(3, int(w / 9.0))
		for i in n_posts + 1:
			var px: int = int(x + 1 + (w - 3) * i / n_posts)
			for yy in range(int(floor_y), int(y) + 1):
				_put(px, yy, _ramp(wood, 0.7, px, yy))
				_put(px + 1, yy, _ramp(wood, 0.25, px + 1, yy))
		var lx: float = front_x + front_w * 0.42
		for yy in range(int(floor_y), int(y) + 1):
			_put(int(lx), yy, wood[2])
			_put(int(lx + 4 * s), yy, wood[1])
			if (int(y) - yy) % 3 == 0:
				for xx in range(int(lx), int(lx + 4 * s)):
					_put(xx, yy, wood[3])
	# Floor beam.
	for xx in range(int(x - 1), int(x + w + 2)):
		_put(xx, int(floor_y), wood[3])
		_put(xx, int(floor_y) + 1, wood[1])
	# Gable-end wall (lit) and front wall (half light), woven bamboo and planks.
	for yy in range(int(wall_top), int(floor_y)):
		for xx in range(int(x), int(x + w) + 1):
			var front: bool = xx >= front_x
			var t: float = 0.72 if not front else 0.48
			t += (0.12 if (xx % 3 == 0) else 0.0) - (0.1 if (yy % 4 == 0 and front) else 0.0)
			t += 0.1 * fine.get_noise_2d(xx * 1.1, yy * 0.5)
			if front and yy - wall_top < 3.0 * s:
				t -= 0.4
			_put(xx, yy, _ramp(wood, t, xx, yy))
	# A door and a window on the front, a small window on the gable end.
	_opening(front_x + front_w * 0.18, floor_y - wall_h * 0.82, 5.0 * s, wall_h * 0.8, true)
	_opening(front_x + front_w * 0.62, floor_y - wall_h * 0.7, 6.0 * s, wall_h * 0.38, false)
	_opening(x + side * 0.32, floor_y - wall_h * 0.68, 4.0 * s, wall_h * 0.34, false)
	# Gable triangle.
	var apex := Vector2(x + side * 0.5, wall_top - roof_h)
	_fill(PackedVector2Array([Vector2(x, wall_top + 1), apex, Vector2(x + side, wall_top + 1)]),
		func(xx: int, yy: int) -> Color:
			var t: float = 0.66 + (0.1 if xx % 2 == 0 else 0.0) + 0.08 * fine.get_noise_2d(xx * 1.3, yy * 1.3)
			return _ramp(wood, t, xx, yy))
	# The roof: front slope from ridge to eave, columns from left to right.
	var eave_y: float = wall_top + 3.0 * s
	var left: float = x - (5.0 if swept else 2.0) * s
	var right: float = x + w + (6.0 if swept else 3.0) * s
	var ridge_l: float = apex.x
	var ridge_r: float = apex.x + front_w + 2.0 * s
	var horn: float = (4.5 if swept else 0.0) * s * (1.2 if hall else 1.0)
	var tones: Array = p[roof]
	for xx in range(int(left), int(right) + 1):
		var u: float = clampf((xx - left) / (right - left), 0.0, 1.0)
		var curl: float = pow(absf(u * 2.0 - 1.0), 3.0)
		var top: float
		if swept:
			var e: float = pow(absf(u * 2.0 - 1.0), 2.2)
			top = apex.y + horn * 0.5 - horn * 1.3 * e
			var bot: float = eave_y - horn * 0.5 * e + 1.2 * fine.get_noise_2d(xx * 0.9, 5.0)
			bot = maxf(bot, top + 1.0 + (1.0 - e) * 2.0)
			_roof_column(xx, top, bot, u, ridge_l, roof, tones)
			# The underside of the upswept eave: a dark band that gives the roof its thickness.
			for yy in range(int(bot) + 2, int(minf(eave_y + 1.0, bot + 2.0 + 3.0 * s * e)) + 1):
				_put(xx, yy, _ramp(p["wood"], 0.12 + 0.1 * (1.0 - e), xx, yy))
			continue
		elif xx < ridge_l:
			top = lerpf(eave_y + 1.0, apex.y, (xx - left) / maxf(1.0, ridge_l - left))
		elif xx > ridge_r:
			top = lerpf(apex.y, eave_y + 1.0, (xx - ridge_r) / maxf(1.0, right - ridge_r))
		else:
			top = apex.y
		top -= horn * curl
		var bottom: float = eave_y - horn * 0.55 * curl + 1.2 * fine.get_noise_2d(xx * 0.9, 5.0)
		_roof_column(xx, top, bottom, u, ridge_l, roof, tones)
	if not swept:
		for xx in range(int(ridge_l), int(ridge_r) + 1):
			_put(xx, int(apex.y) - 1, tones[1])


## One column of roof from [param top] to [param bottom]: thatch strands in layers, or rows
## of clay tiles, lit along the ridge and on the left, with a ragged dark fringe at the eave.
func _roof_column(xx: int, top: float, bottom: float, u: float, ridge_l: float, roof: String, tones: Array) -> void:
	for yy in range(int(top), int(bottom) + 1):
		var v: float = (yy - top) / maxf(1.0, bottom - top)
		var t: float
		if roof == "tile":
			var rowp: int = int(yy - top) % 4
			t = 0.62 - v * 0.2 - (0.3 if rowp == 3 else 0.0) + (0.15 if rowp == 0 else 0.0)
			t -= 0.18 if (xx + int(yy - top) / 4 * 2) % 4 == 0 else 0.0
		else:
			t = 0.6 - v * 0.15 + 0.28 * fine.get_noise_2d(xx * 1.6, yy * 0.25)
			if int(yy - top + 1.5 * sin(xx * 0.5)) % 4 == 3:
				t -= 0.25
		t += (0.18 if xx < ridge_l + 2 else 0.0) - u * 0.15
		if yy < top + 1.5:
			t += 0.22
		_put(xx, yy, _ramp(tones, t, xx, yy))
	var fringe: int = 1 + (rng.randi_range(0, 1) if roof == "thatch" else 0)
	for k in fringe:
		_put(xx, int(bottom) + 1 + k, tones[0])
	_put(xx, int(top) - 1, tones[1])


## A window or a doorway: a dark opening with a lit frame on its left and top.
func _opening(x: float, y: float, w: float, h: float, door: bool) -> void:
	var wood: Array = p["wood"]
	for yy in range(int(y), int(y + h)):
		for xx in range(int(x), int(x + w)):
			var c: Color = Color("#1a120c")
			if door and xx > x + w * 0.55:
				c = _ramp(wood, 0.3, xx, yy)
			elif not door and yy > y + h * 0.5:
				c = Color("#2a1d14")
			_put(xx, yy, c)
	for yy in range(int(y) - 1, int(y + h)):
		_put(int(x) - 1, yy, wood[4])
	for xx in range(int(x) - 1, int(x + w) + 1):
		_put(xx, int(y) - 1, wood[4])
		_put(xx, int(y + h), wood[1])


## A palisade (town) or a red-brick wall (city) across the front of the settlement.
func _wall(style: String, x: float, y: float, w: float) -> void:
	_ground_shadow(x, y, w, 8)
	if style == "city":
		var brick: Array = p["brick"]
		var gx: float = _path_x(y)
		for xx in range(int(x), int(x + w)):
			if absf(xx - gx) < 14:
				continue
			var top: float = y - 12 - (3 if (xx / 6) % 2 == 0 else 0)
			for yy in range(int(top), int(y) + 1):
				var row: int = (yy - int(top)) / 2
				var joint: bool = (yy - int(top)) % 2 == 1 or (xx + row * 3) % 6 == 0
				var t: float = 0.55 + 0.15 * fine.get_noise_2d(xx * 1.5, yy * 1.5) - (yy - top) * 0.02
				if yy < top + 1:
					t += 0.3
				_put(xx, yy, _ramp(brick, t - (0.3 if joint else 0.0), xx, yy))
		return
	var wood: Array = p["wood"]
	var gx2: float = _path_x(y)
	var xx2: int = int(x)
	while xx2 < int(x + w):
		if absf(xx2 - gx2) > 8:
			var hgt: float = 13.0 + rng.randf_range(-1.5, 1.5)
			for yy in range(int(y - hgt), int(y) + 1):
				_put(xx2, yy, _ramp(wood, 0.72 + 0.1 * fine.get_noise_2d(xx2, yy * 0.6), xx2, yy))
				if yy > int(y - hgt):
					_put(xx2 + 1, yy, _ramp(wood, 0.35, xx2 + 1, yy))
			for yy in [int(y - 9), int(y - 4)]:
				_put(xx2, yy, wood[1])
				_put(xx2 + 1, yy, wood[1])
		xx2 += 3


## A split gate (candi bentar) of red brick, the two halves stepping up to a point.
func _gate(x: float, y: float, w: float) -> void:
	var brick: Array = p["brick"]
	for half in 2:
		var x0: float = x + (0.0 if half == 0 else w * 0.62)
		var hw: float = w * 0.38
		for yy in range(int(y - 34), int(y) + 1):
			var tier: int = int((y - yy) / 7.0)
			var inset: float = tier * 1.6
			var lo: float = x0 + inset + (inset * 0.6 if half == 1 else 0.0)
			var hi: float = x0 + hw - inset + (0.0 if half == 1 else -inset * 0.6)
			for xx in range(int(lo), int(hi) + 1):
				var inner: bool = (half == 0 and xx > hi - 2) or (half == 1 and xx < lo + 2)
				var t: float = (0.75 if xx < lo + hw * 0.35 else 0.48) + 0.12 * fine.get_noise_2d(xx * 1.6, yy * 1.6)
				if int(y - yy) % 7 == 0:
					t += 0.25
				if inner:
					t -= 0.25
				_put(xx, yy, _ramp(brick, t, xx, yy))
	_ground_shadow(x, y, w, 14)


## The red banner of the one who leads, on a tall pole.
func _banner(x: float, y: float) -> void:
	var wood: Array = p["wood"]
	for yy in range(int(y - 54), int(y) + 1):
		_put(int(x), yy, wood[3])
		_put(int(x) + 1, yy, wood[1])
	var cloth: Array = p["cloth"]
	for yy in range(int(y - 53), int(y - 30)):
		var v: float = (yy - (y - 53)) / 23.0
		var lenx: float = 16.0 - v * 3.0 + 2.0 * sin(yy * 0.5)
		for xx in range(int(x) + 2, int(x + 2 + lenx)):
			var t: float = 0.55 + 0.3 * sin((xx - x) * 0.55 - yy * 0.2) - (xx - x) * 0.012
			_put(xx, yy, _ramp(cloth, t, xx, yy))
	_ground_shadow(x, y, 2, 20)


## A person, a few pixels tall: dark hair, skin lit on the left, a wrap of cloth.
func _person(x: float, y: float) -> void:
	var skin: Array = p["skin"]
	var cloth: Array = [p["cloth"], p["thatch"], p["wood"]][rng.randi_range(0, 2)]
	var xi: int = int(x)
	var yi: int = int(y)
	for k in 4:
		_shade(xi + k, yi + 1, 0.9 - k * 0.15)
	# Legs, a wrap from waist to knee, bare chest or a shoulder cloth, head and hair.
	# In cold lands the whole body is wrapped in hide.
	var cold: bool = p["snow"] or p["trees"] == "pine"
	var body: Array = (p["wood"] if cold else skin)
	for k in 3:
		_put(xi, yi - k, body[1] if k > 0 else body[0])
		_put(xi + 2, yi - k, body[0])
	for k in 3:
		for j in 3:
			_put(xi + j, yi - 3 - k, cloth[3 - j])
	for k in 3:
		_put(xi, yi - 6 - k, body[2] if not cold else cloth[3])
		_put(xi + 1, yi - 6 - k, body[1] if not cold else cloth[2])
		_put(xi + 2, yi - 6 - k, body[0] if not cold else cloth[1])
	_put(xi - 1, yi - 6, skin[1])
	_put(xi - 1, yi - 7, body[2] if not cold else cloth[2])
	_put(xi + 3, yi - 6, skin[0])
	_put(xi + 3, yi - 7, body[1] if not cold else cloth[1])
	_put(xi, yi - 9, skin[2])
	_put(xi + 1, yi - 9, skin[1])
	_put(xi + 2, yi - 9, skin[0])
	_put(xi, yi - 10, skin[1])
	_put(xi + 1, yi - 10, skin[1])
	_put(xi + 2, yi - 10, Color("#1a120d"))
	for j in 3:
		_put(xi + j, yi - 11, Color("#1a120d"))


## A small fire in a ring of stones, with a thread of smoke.
func _fire(x: float, y: float) -> void:
	for k in 7:
		var a: float = k * TAU / 7.0
		_clump(x + cos(a) * 4.0, y + sin(a) * 1.6, 1.3, p["rock"], 0.2, 0.2)
	var flame: Array = _cols(["#9c2a12", "#d8521c", "#f39a2c", "#ffd66a", "#fff2c0"])
	for yy in range(int(y - 7), int(y) + 1):
		var v: float = (y - yy) / 7.0
		var hw: float = 2.4 * (1.0 - v)
		for xx in range(int(x - hw), int(x + hw) + 1):
			var t: float = 0.9 - v * 0.6 - absf(xx - x) / 3.0 * 0.5 + 0.2 * fine.get_noise_2d(xx * 3.0, yy * 3.0)
			_put(xx, yy, _ramp(flame, t, xx, yy))
	for k in 26:
		var sy: float = y - 9 - k * 1.3
		var sx: float = x + sin(k * 0.35) * (1.0 + k * 0.15) + k * 0.25
		if (k * 0.03 + 0.2) < 0.9:
			_mix(int(sx), int(sy), Color("#d9d6d0"), 0.45 - k * 0.014)
			_mix(int(sx) + 1, int(sy), Color("#d9d6d0"), 0.3 - k * 0.01)
	for yy in range(int(y) - 1, int(y) + 3):
		for xx in range(int(x) - 8, int(x) + 9):
			_mix(xx, yy, Color("#ffb560"), 0.1)


## The work of the player's job, laid out beside the house.
func _work(x: float, y: float, w: float) -> void:
	var wood: Array = p["wood"]
	match str(d.get("job", "")):
		"penebang":
			_ground_shadow(x - 4, y, 30, 10)
			for row in 3:
				for k in 4 - row:
					var cx: float = x + k * 7 + row * 3.5
					var cy: float = y - 3 - row * 5.5
					for yy in range(int(cy - 3), int(cy) + 3):
						for xx in range(int(cx) - 3, int(cx) + 3):
							var dd: float = Vector2(xx - cx, (yy - cy) * 1.1).length()
							if dd < 3.0:
								var ring: float = 0.75 - (0.25 if int(dd * 1.8) % 2 == 0 else 0.0)
								_put(xx, yy, _ramp(p["thatch"], ring, xx, yy) if dd < 2.2 else _ramp(p["bark"], 0.5 - (yy - cy) * 0.1, xx, yy))
			_clump(x + 34, y - 2, 3.5, p["bark"], 0.1, 0.2, 0.15, 0.0, 1.3, y)
		"penambang":
			for k in 9:
				_clump(x + rng.randf_range(0, 26), y - rng.randf_range(0, 8), rng.randf_range(2.0, 4.0), p["rock"], 0.25, 0.3)
		"petani":
			# Tilled beds of dark soil, rows of young plants as small lit leaf tufts.
			for row in 5:
				var yy0: int = int(y - 12 + row * 5)
				var x0: int = int(x - 8 + row * 2)
				for xx in range(x0, int(x0 + w)):
					for k in 3:
						_put(xx, yy0 + k, _ramp(p["dirt"], 0.2 + k * 0.12 + 0.1 * fine.get_noise_2d(xx, yy0 + k), xx, yy0 + k))
				var xx2: float = x0 + 1.0
				while xx2 < x0 + w - 2:
					_clump(xx2, yy0 - 0.5, 1.6 + rng.randf_range(0, 0.7), p["leaf"], 0.4, 0.5, 0.08, 0.0, 1.2, yy0 + 0.5, 2.0)
					xx2 += rng.randf_range(3.0, 4.2)
		_:
			for k in 2:
				var bx: float = x + k * 12
				for yy in range(int(y - 7), int(y) + 1):
					for xx in range(int(bx), int(bx + 8)):
						var t: float = 0.6 - (xx - bx) * 0.05 + (0.2 if (xx + yy) % 2 == 0 else 0.0)
						_put(xx, yy, _ramp(p["thatch"], t, xx, yy))
				_ground_shadow(bx, y, 8, 6)


# =============================================================== foreground

## Paints the foreground framing the picture (a big tree in the upper left, plants low in the corners) for [param land].
func _foreground(land: String) -> void:
	# A big tree framing the upper left, its canopy over the corner.
	var kind: String = p["trees"]
	if kind == "pine":
		_big_pine(Vector2(22, H + 4))
	else:
		_big_tree(Vector2(18, H + 6))
	# Bushes and tall grass along the bottom edge, darker at the very front.
	var x: float = -10.0
	while x < W + 10:
		var r: float = rng.randf_range(6.0, 11.0)
		if land not in ["desert", "snow"] or rng.randf() < 0.3:
			_clump(x, H + 2 - rng.randf_range(0, 4), r, p["leaf"], 0.35, 0.35, -0.22, 0.0, 1.4)
		x += r * rng.randf_range(1.3, 2.4)
	for i in 260:
		var gx: int = rng.randi_range(0, W - 1)
		var len: int = rng.randi_range(4, 11)
		var lean: float = rng.randf_range(-0.4, 0.4)
		for k in len:
			_put(gx + int(lean * k), H - 1 - k, (p["leaf"] as Array)[1 if k < len - 2 else 2])


## A tall conifer framing the left edge: a straight trunk, and drooping boughs built from
## needle sprays, lit on top and on the left, dark underneath, with snow on the tops in snow.
func _big_pine(at: Vector2) -> void:
	var bark: Array = p["bark"]
	var leaf: Array = p["leaf"]
	for yy in range(-6, int(at.y) + 1):
		var hw: float = 2.0 + (yy / at.y) * 4.0
		for xx in range(int(at.x - hw), int(at.x + hw) + 1):
			var t: float = 0.6 - (xx - at.x) / hw * 0.3 + 0.2 * fine.get_noise_2d(xx * 0.8, yy * 0.2)
			_put(xx, yy, _ramp(bark, t, xx, yy))
	# Boughs from the top down; each is a run of overlapping needle tufts that droops and
	# thins toward its tip. Shorter at the top, staggered left and right.
	var y: float = -10.0
	while y < at.y - 50:
		for side in [-1.0, 1.0]:
			var by: float = y + rng.randf_range(-3, 3) + (2.0 if side > 0 else 0.0)
			var len: float = (9.0 + (by + 12.0) * 0.2) * rng.randf_range(0.65, 1.15) * (0.75 if side > 0 else 1.0)
			var droop: float = rng.randf_range(0.25, 0.5)
			var k: float = 0.0
			while k < len:
				var u: float = k / len
				var q := Vector2(at.x + side * k, by + u * u * len * droop + rng.randf_range(-1, 1))
				var r: float = (1.0 - u * 0.55) * rng.randf_range(2.2, 3.4)
				var bias: float = -0.12 - (0.16 if side > 0 else 0.0) + (1.0 - u) * 0.05
				_clump(q.x, q.y, r, leaf, 0.55, 0.6, bias, 0.0, 1.5, q.y + r * 0.5, 2.2)
				if p["snow"] and side < 0.5 and rng.randf() < 0.6:
					for sx in range(int(q.x - r * 0.8), int(q.x + r * 0.6)):
						_put(sx, int(q.y - r * 0.45), _ramp(p["snowcap"], 0.75, sx, int(q.y)))
				k += r * rng.randf_range(0.8, 1.2)
		y += rng.randf_range(6, 9)


## A broadleaf tree: a dark trunk with bark, and a crown built from many leaf clumps, back
## ones shaded, front-left ones lit.
func _big_tree(at: Vector2) -> void:
	var bark: Array = p["bark"]
	for yy in range(-10, int(at.y) + 1):
		var u: float = (at.y - yy) / at.y
		var hw: float = 9.0 - u * 4.0 + maxf(0.0, 0.12 - u) * 60.0
		var cx: float = at.x + sin(u * 2.4) * 6.0
		for xx in range(int(cx - hw), int(cx + hw) + 1):
			var t: float = 0.65 - (xx - (cx - hw)) / (hw * 2.0) * 0.6 + 0.25 * fine.get_noise_2d(xx * 0.7, yy * 0.15)
			# Bark: dark furrows that wander down the trunk, and moss on the shaded side.
			if fine.get_noise_2d(xx * 1.1 + sin(yy * 0.08) * 2.0, yy * 0.05) > 0.35:
				t -= 0.35
			var c: Color = _ramp(bark, t, xx, yy)
			if xx > cx + hw * 0.3 and noise.get_noise_2d(xx * 2.0, yy * 1.0) > 0.2:
				c = _ramp(p["leaf"], 0.25, xx, yy)
			_put(xx, yy, c)
	var leaf: Array = p["leaf"]
	var clumps: Array[Vector3] = []
	# Two boughs reaching right, then the crown over them.
	for b in 2:
		var by: float = 70.0 + b * 26.0
		for k in 34:
			var u: float = k / 34.0
			var q := Vector2(at.x + 4 + u * (44.0 - b * 10.0), by - u * (20.0 - b * 4.0) - sin(u * 3.0) * 3.0)
			for t in range(-int(3.0 - u * 2.0), int(3.0 - u * 2.0) + 1):
				_put(int(q.x), int(q.y) + t, _ramp(bark, 0.55 - t * 0.12, int(q.x), int(q.y) + t))
	# A low bough with its own spray of leaves, so the trunk is not bare.
	var low := Vector2(at.x + 6, 150)
	for k in 30:
		var u: float = k / 30.0
		var q := low + Vector2(u * 34.0, -u * 14.0 + sin(u * 4.0) * 2.0)
		for t in range(-int(2.5 - u * 1.5), int(2.5 - u * 1.5) + 1):
			_put(int(q.x), int(q.y) + t, _ramp(bark, 0.55 - t * 0.14, int(q.x), int(q.y) + t))
	for k in 9:
		var cl := low + Vector2(rng.randf_range(20, 48), rng.randf_range(-24, -4))
		clumps.append(Vector3(cl.x, cl.y, rng.randf_range(6, 10)))
	for i in 64:
		var cx: float = rng.randf_range(-28, 96)
		var cy: float = rng.randf_range(-18, 92 - maxf(0.0, cx - 30.0) * 0.6)
		clumps.append(Vector3(cx, cy, rng.randf_range(8, 15)))
	clumps.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x + a.y * 0.5 > b.x + b.y * 0.5)
	for c in clumps:
		var bias: float = -0.32 + clampf(1.0 - (c.x + c.y) / 100.0, 0.0, 1.0) * 0.25
		_clump(c.x, c.y, c.z, leaf, 0.3, 0.4, bias, 0.0, 1.0, 99999.0, 0.7)


# =============================================================== light and air

## Sun shafts, warm light on everything facing the sun, mist near the horizon, and a calm
## dark band on the right behind the menu.
func _light_and_air() -> void:
	# sunlight tint, drawn warmest near the sun
	var sl: Color = p["sunlight"]
	for y in H:
		for x in W:
			var to := Vector2(x, y) - sun
			var dist: float = to.length()
			var ang: float = to.angle()
			var warm: float = clampf(1.0 - dist / 260.0, 0.0, 1.0)
			warm = warm * warm * (0.8 + 0.4 * maxf(0.0, noise.get_noise_2d(ang * 40.0, 3.0)))
			if warm > 0.05:
				_mix(x, y, sl, floor(warm * 3.0 + _dith(x, y)) / 3.0 * 0.16)
			# mist band at the horizon on the right
			var mist: float = clampf(1.0 - absf(y - horizon - 16) / 16.0, 0.0, 1.0) * 0.5
			if mist > _dith(x, y) and x > 110:
				_mix(x, y, p["haze"], 0.18)
			# Grade: light tones warm, dark tones cool, as in late-afternoon sun.
			var c0: Color = buf[y * W + x]
			var lum: float = c0.get_luminance()
			if lum > 0.45:
				buf[y * W + x] = c0.lerp(Color(minf(1.0, c0.r * 1.08), c0.g * 1.0, c0.b * 0.88), (lum - 0.45) * 1.2)
			else:
				buf[y * W + x] = c0.lerp(Color("#232a48"), (0.45 - lum) * 0.35)
			# vignette darkens the corners
			var vig: float = Vector2((x - W * 0.5) / (W * 0.5), (y - H * 0.45) / (H * 0.55)).length()
			var vs: float = clampf((vig - 0.85) * 1.6, 0.0, 1.0)
			if vs > _dith(x, y) * 0.5:
				_mix(x, y, Color("#0d1020"), vs * 0.35)
			# dark band along the bottom edge so the menu text reads
			var calm: float = clampf((y - H * 0.86) / (H * 0.14), 0.0, 1.0) * 0.5
			if calm > 0.0:
				var f: float = calm * 4.0
				var step: float = floor(f) + (1.0 if clampf((f - floor(f) - 0.5) * 5.0 + 0.5, 0.0, 1.0) > _dith(x, y) else 0.0)
				_mix(x, y, Color("#0b0f1c"), step / 4.0 * 0.62)
