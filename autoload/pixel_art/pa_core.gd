extends Node
class_name PixelArtCore
## Dasar semua gambar prosedural: kanvas, primitif (oval, poligon, anggota badan),
## pipeline cahaya (shading, outline) dan bayangan tanah.
## Dipakai oleh semua file pa_*.gd; tidak ada sprite yang digambar di sini.
## Tambahkan di sini: primitif gambar baru yang dipakai banyak sprite.

## Texture cache shared by everything: key (sprite name, or a composed key such as "hm4|...") ->
## ImageTexture. Never cleared, so each sprite is drawn once per run.
var _cache: Dictionary = {}

## Art density. Recipes are written in world pixels; while [member _s] is above 1 every
## drawing primitive below works at _s texels per world pixel, so curves, limbs, foliage,
## outlines and grain come out finer while the recipe code stays the same. Textures drawn
## this way carry meta "art_scale" = _s; consumers show them at 1/art_scale (see art_scale_of).
const ART_SCALE: int = 2
## Current draw density in texels per world pixel. 1 normally; _draw_hd temporarily sets it to
## ART_SCALE while a sprite is being drawn, and every primitive below multiplies its coordinates by it.
var _s: int = 1

## Texels per world pixel of a texture made here (1 for textures drawn at world density).
func art_scale_of(tex: Texture2D) -> float:
	if tex == null:
		return 1.0
	return float(tex.get_meta("art_scale", 1))

## Runs [param draw] (returns an ImageTexture) with the primitives at ART_SCALE and tags the result.
func _draw_hd(draw: Callable) -> ImageTexture:
	var prev: int = _s
	_s = ART_SCALE
	var tex: ImageTexture = draw.call()
	_s = prev
	if tex != null:
		tex.set_meta("art_scale", ART_SCALE)
	return tex

## Creates a blank RGBA canvas of [param width] x [param height] world pixels (times _s texels).
## Returns {"img": Image, "px": Callable}; px.call(color, x, y, w, h) fills a world-pixel rectangle
## (color may be a Color or a hex string).
func _make_canvas(width: int, height: int) -> Dictionary:
	var sc: int = _s
	var img: Image = Image.create_empty(width * sc, height * sc, false, Image.FORMAT_RGBA8)
	var px := func(fill_col: Variant, x: int, y: int, l: int = 1, t: int = 1) -> void:
		var col: Color = fill_col if fill_col is Color else Color(str(fill_col))
		var rect := Rect2i(x * sc, y * sc, l * sc, t * sc).intersection(Rect2i(0, 0, width * sc, height * sc))
		if rect.has_area():
			img.fill_rect(rect, col)
	return { "img": img, "px": px }

## One world pixel (an _s x _s block of texels).
func _set_px(img: Image, x: int, y: int, col: Color) -> void:
	if _s == 1:
		_put(img, x, y, col)
		return
	var r := Rect2i(x * _s, y * _s, _s, _s).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if r.has_area():
		img.fill_rect(r, col)

## One texel, bounds-checked.
func _put(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and x < img.get_width() and y >= 0 and y < img.get_height():
		img.set_pixel(x, y, col)

## Fills a rectangle in world pixels (scaled by _s) on an icon image.
func _ik_rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	var r: Rect2i = Rect2i(x * _s, y * _s, w * _s, h * _s).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if r.has_area():
		img.fill_rect(r, col)

## Sets single world pixels at the points [param pts] on an icon image.
func _ik_pts(img: Image, pts: Array, col: Color) -> void:
	for p in pts:
		_set_px(img, int(p.x), int(p.y), col)

## Deterministic hash of ([param x], [param y], [param seed_val]) to a float in 0..1; used for
## repeatable noise and grain.
func _hash2d(x: int, y: int, seed_val: int = 0) -> float:
	var n: int = (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0

## Fills a solid ellipse centred at ([param cx], [param cy]) with radii [param rx], [param ry] (world
## pixels) in [param col].
func _oval(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	# Convert world pixels to texels (_s = current draw density)
	cx *= _s
	cy *= _s
	rx *= _s
	ry *= _s
	var w: int = img.get_width()
	var h: int = img.get_height()
	if rx <= 0.0 or ry <= 0.0:
		return
	# One horizontal span per row, from the ellipse equation (x+0.5-cx)^2/rx^2 + dy^2 <= 1
	for y in range(max(0, int(cy - ry - 1)), min(h, int(cy + ry + 2))):
		var dy: float = (float(y) + 0.5 - cy) / ry
		var q: float = 1.0 - dy * dy
		if q < 0.0:
			continue
		var half: float = rx * sqrt(q)
		var x0: int = maxi(0, int(ceil(cx - half - 0.5)))
		var x1: int = mini(w - 1, int(floor(cx + half - 0.5)))
		if x1 >= x0:
			img.fill_rect(Rect2i(x0, y, x1 - x0 + 1, 1), col)

## Fills the polygon [param pts_world] (world-pixel points) with [param col] using a scanline fill.
func _poly(img: Image, pts_world: Array[Vector2], col: Color) -> void:
	if pts_world.size() < 3:
		return
	# Scale the polygon to texels when drawing at a higher density
	var pts: Array[Vector2] = pts_world
	if _s != 1:
		pts = []
		for p in pts_world:
			pts.append(p * float(_s))
	var min_y: int = img.get_height()
	var max_y: int = 0
	for p in pts:
		min_y = min(min_y, int(floor(p.y)))
		max_y = max(max_y, int(ceil(p.y)))
	min_y = clampi(min_y, 0, img.get_height() - 1)
	max_y = clampi(max_y, 0, img.get_height() - 1)

	# Scanline fill: collect the edge crossings of each row, then fill between pairs
	for y in range(min_y, max_y + 1):
		var py: float = float(y) + 0.5
		var nodes: Array[float] = []
		var j: int = pts.size() - 1
		for i in range(pts.size()):
			var pi: Vector2 = pts[i]
			var pj: Vector2 = pts[j]
			if (pi.y < py and pj.y >= py) or (pj.y < py and pi.y >= py):
				nodes.append(pi.x + (py - pi.y) / (pj.y - pi.y) * (pj.x - pi.x))
			j = i
		nodes.sort()
		var idx: int = 0
		while idx + 1 < nodes.size():
			var x1: int = clampi(int(round(nodes[idx])), 0, img.get_width() - 1)
			var x2: int = clampi(int(round(nodes[idx + 1])), 0, img.get_width() - 1)
			for x in range(x1, x2 + 1):
				img.set_pixel(x, y, col)
			idx += 2

## Draws a limb from [param p1] to [param p2] whose radius tapers from [param r1] to [param r2], with
## base, shade (lower/right) and highlight (upper/left) colors.
func _tapered_limb(img: Image, p1: Vector2, p2: Vector2, r1: float, r2: float, c_base: Color, c_shade: Color, c_hi: Color) -> void:
	p1 *= float(_s)
	p2 *= float(_s)
	r1 *= _s
	r2 *= _s
	var dist: float = p1.distance_to(p2)
	# Stamp spacing follows the thinner end: wide limbs overlap fully at a larger step
	var spacing: float = clampf(minf(r1, r2) * 0.35, 0.4, 2.5)
	var steps: int = max(1, int(ceil(dist / spacing)))
	var dir: Vector2 = (p2 - p1).normalized()
	var perp := Vector2(-dir.y, dir.x)

	# Stamp discs along the limb: shade on the lower/right side, highlight on the upper/left
	for s in range(steps + 1):
		var t: float = float(s) / float(steps)
		var center: Vector2 = p1.lerp(p2, t)
		var rad: float = lerpf(r1, r2, t)
		var irad: int = int(ceil(rad + 1.0))
		for dy in range(-irad, irad + 1):
			for dx in range(-irad, irad + 1):
				var offset := Vector2(float(dx), float(dy))
				if offset.length() <= rad:
					var px_x: int = int(round(center.x + dx))
					var px_y: int = int(round(center.y + dy))
					var side: float = offset.dot(perp)
					var col: Color = c_base
					if side > rad * 0.35 or dy > rad * 0.45:
						col = c_shade
					elif side < -rad * 0.35 and dy < 0:
						col = c_hi
					_put(img, px_x, px_y, col)

# ==============================================================================
# LIGHTING AND OUTLINE PIPELINE: volume shading, selective outline, ground shadow
# ==============================================================================

## Light direction used by the volume shading: from the top left, facing the viewer.
const LIGHT_DIR: Vector3 = Vector3(-0.50, -0.62, 0.60)
## 4x4 Bayer ordered-dither matrix (values 0..15) used by _shade_pass to break up shading bands.
const BAYER4 = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
## Size of one shading step (brightness change per band) in _shade_pass.
const SHADING_STEPS: float = 0.10

# ---- Global shading knobs (raise or lower to taste) ----
## Global strength of the volume shading (0.0 off, 1.0 default). Read by _apply_selout.
var realism_strength: float = 1.0   # 0.0 = off, 1.0 = default, 1.5 = strong contrast
## Global multiplier of the material grain added by the shading pass.
var realism_grain: float = 1.0   # multiplier for the material grain texture

## Final pass for almost every sprite made here: volume shading, then the selective outline.
## [param img] is edited in place. [param shade] is the volume-shading strength (0.0 skips it, good for fire and light effects). [param grain] is the material grain (-1.0 = automatic by sprite size). Calls _shade_pass then _outline_pass.
func _apply_selout(img: Image, shade: float = 1.0, grain: float = -1.0) -> void:
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var small: bool = mini(w, h) < 40

	# Automatic grain: none on small sprites, light on medium, more on large ones
	if grain < 0.0:
		if mini(w, h) >= 96:
			grain = 0.05
		elif not small:
			grain = 0.03
		else:
			grain = 0.0

	# Volume shading first, then the outline around the silhouette
	if shade > 0.0 and realism_strength > 0.0:
		_shade_pass(img, w, h, shade * realism_strength, grain * realism_grain, small)
	_outline_pass(img, w, h)

# ---------- Volume shading ----------
## Builds a height map from the distance to the silhouette edge, derives surface normals from it,
## then applies the top-left light with Bayer dithering and a hue shift
## (shadows lean blue-violet, highlights lean warm yellow). Edits [param img] in place; [param strength] scales the effect, [param grain] adds grain, [param small] (small sprite) turns dithering off.
func _shade_pass(img: Image, w: int, h: int, strength: float, grain: float, small: bool) -> void:
	var data: PackedByteArray = img.get_data()
	var n: int = w * h

	# Mask of solid (nearly opaque) pixels and the vertical extent of the sprite
	var solid := PackedByteArray()
	solid.resize(n)
	var min_y: int = h
	var max_y: int = 0
	for i in range(n):
		if data[i * 4 + 3] >= 243:
			solid[i] = 1
			var yy: int = i / w
			min_y = mini(min_y, yy)
			max_y = maxi(max_y, yy)
	if max_y <= min_y:
		return

	# Distance to the edge (two-pass chamfer, 4 neighbours)
	var cap: int = clampi(mini(w, h) / 16, 2, 5)
	var dist := PackedInt32Array()
	dist.resize(n)
	for i in range(n):
		dist[i] = 999 if solid[i] == 1 else 0

	for y in range(h):
		for x in range(w):
			var idx: int = y * w + x
			if dist[idx] == 0:
				continue
			var d: int = dist[idx]
			d = mini(d, (dist[idx - 1] if x > 0 else 0) + 1)
			d = mini(d, (dist[idx - w] if y > 0 else 0) + 1)
			dist[idx] = d
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var idx2: int = y * w + x
			if dist[idx2] == 0:
				continue
			var d2: int = dist[idx2]
			d2 = mini(d2, (dist[idx2 + 1] if x < w - 1 else 0) + 1)
			d2 = mini(d2, (dist[idx2 + w] if y < h - 1 else 0) + 1)
			dist[idx2] = d2

	# Per pixel: normal from the distance map, light from the top left, Bayer-dithered step, grain
	var span: float = maxf(1.0, float(max_y - min_y))

	for y in range(min_y, max_y + 1):
		# Ambient: slightly brighter at the top, darker at the bottom (ground occlusion)
		var amb: float = lerpf(0.07, -0.12, float(y - min_y) / span)
		for x in range(w):
			var idx3: int = y * w + x
			if solid[idx3] == 0:
				continue

			var hl: float = float(mini(dist[idx3 - 1], cap)) if x > 0 else 0.0
			var hr: float = float(mini(dist[idx3 + 1], cap)) if x < w - 1 else 0.0
			var hu: float = float(mini(dist[idx3 - w], cap)) if y > 0 else 0.0
			var hd: float = float(mini(dist[idx3 + w], cap)) if y < h - 1 else 0.0

			var nx: float = (hl - hr) * 0.45
			var ny: float = (hu - hd) * 0.45
			var inv: float = 1.0 / sqrt(nx * nx + ny * ny + 1.0)
			var lam: float = (nx * LIGHT_DIR.x + ny * LIGHT_DIR.y + LIGHT_DIR.z) * inv
			var v: float = ((lam - LIGHT_DIR.z) * 0.9 + amb) * strength

			var lvl: float
			if small:
				lvl = roundf(v / SHADING_STEPS)
			else:
				var t: float = float(int(BAYER4[(y & 3) * 4 + (x & 3)])) / 16.0
				lvl = floorf(v / SHADING_STEPS + t)
			lvl = clampf(lvl, -3.0, 2.0)
			var q: float = lvl * SHADING_STEPS

			var c: Color = img.get_pixel(x, y)
			if q != 0.0:
				c = _shade_color(c, q)
			if grain > 0.0:
				var nz: float = _hash2d(x >> 1, y >> 1, 7) * 0.6 + _hash2d(x, y, 13) * 0.4 - 0.5
				c.v = clampf(c.v * (1.0 + nz * grain * 2.0), 0.0, 1.0)
			img.set_pixel(x, y, c)

## Moves [param hue] toward [param target] (both 0..1, wrapping) by the fraction [param amount];
## returns the new hue.
func _hue_toward(hue: float, target: float, amount: float) -> float:
	var d: float = fposmod(target - hue + 0.5, 1.0) - 0.5
	return fposmod(hue + d * clampf(amount, 0.0, 1.0), 1.0)

## Shifts [param c] by [param q]: q < 0 gives a shadow (darker, more saturated, leaning blue-violet),
## q > 0 gives a highlight (lighter, less saturated, leaning warm yellow). Returns the new color.
func _shade_color(c: Color, q: float) -> Color:
	var hh: float = c.h
	var ss: float = c.s
	var vv: float = c.v
	if q < 0.0:
		var a: float = -q
		hh = _hue_toward(hh, 0.68, a * 0.35)
		ss = clampf(ss * (1.0 + a * 0.35), 0.0, 1.0)
		vv = clampf(vv * (1.0 - a * 0.9), 0.0, 1.0)
	else:
		hh = _hue_toward(hh, 0.13, q * 0.30)
		ss = clampf(ss * (1.0 - q * 0.35), 0.0, 1.0)
		vv = clampf(vv * (1.0 + q * 0.7) + q * 0.03, 0.0, 1.0)
	return Color.from_hsv(hh, ss, vv, c.a)

# ---------- Selective outline ----------
## Draws a 1 px outline on transparent pixels next to the sprite. Its color is derived from the neighbouring
## pixel (darkened, leaning violet): lighter on the lit side (left/top), darker on the shadow side (right/bottom).
func _outline_pass(img: Image, w: int, h: int) -> void:
	var src: Image = img.duplicate()
	var dirs: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]

	for y in range(h):
		for x in range(w):
			if src.get_pixel(x, y).a > 0.05:
				continue
			for d in dirs:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx < 0 or nx >= w or ny < 0 or ny >= h:
					continue
				var nc: Color = src.get_pixel(nx, ny)
				if nc.a > 0.85:
					# A neighbour to the right/below means the outline sits on the left/top (lit) side
					var lit_side: bool = d.x > 0 or d.y > 0
					var v_mul: float = 0.46 if lit_side else 0.28
					var out_col := Color.from_hsv(
						_hue_toward(nc.h, 0.72, 0.30),
						clampf(nc.s * 1.1 + 0.08, 0.20, 0.85),
						clampf(nc.v * v_mul, 0.07, 0.30),
						1.0
					)
					img.set_pixel(x, y, out_col)
					break

# ---------- Ground shadow ----------
## Draws a dithered, slightly cool elliptical ground shadow at ([param cx], [param cy]) with radii ([param rx], [param ry]) in world pixels.
## It only writes to transparent pixels, so it never paints over feet, roots or trunks.
func _ground_shadow_blob(img: Image, cx: float, cy: float, rx: float, ry: float) -> void:
	cx *= _s
	cy *= _s
	rx *= _s
	ry *= _s
	var w: int = img.get_width()
	var h: int = img.get_height()
	for y in range(maxi(0, int(cy - ry - 1.0)), mini(h, int(cy + ry + 2.0))):
		for x in range(maxi(0, int(cx - rx - 1.0)), mini(w, int(cx + rx + 2.0))):
			if img.get_pixel(x, y).a > 0.05:
				continue
			var dx: float = (float(x) + 0.5 - cx) / rx
			var dy: float = (float(y) + 0.5 - cy) / ry
			var d2: float = dx * dx + dy * dy
			if d2 > 1.0:
				continue
			var checker: bool = ((x + y) & 1) == 0
			var a: float = 0.0
			if d2 < 0.45:
				a = 0.42
			elif d2 < 0.80:
				a = 0.30 if checker else 0.42
			else:
				a = 0.20 if checker else 0.0
			if a > 0.0:
				img.set_pixel(x, y, Color(0.07, 0.10, 0.14, a))
