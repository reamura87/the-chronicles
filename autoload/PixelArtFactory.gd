extends Node
## Procedural pixel-art factory: draws every sprite and icon of the game in code (no image files).
## That covers the humanoid renderer for the chief and villagers (the _hm_* functions), trees,
## resource nodes, fauna, the campfire and tent, houses and workshops, the terrain tile atlas,
## HUD resource icons, tech-tree icons and recipe icons. Every texture is cached by name.
##
## Runs as: autoload "PixelArtFactory" (project.godot); a plain Node, no scene.
## Uses: Rulesets (autoload; race skin/hair/outfit palettes in _hm_palet),
##   CityArt (scenes/world/CityArt.gd; city-era buildings and the coin icon in _build_sprite),
##   CharacterComposer (scenes/ui/portrait/character_composer.gd; painted portraits in gambar_potret).
## Used by: Chief.gd and VillagerNPC.gd (gambar_pemain / gambar_npc), Building.gd, PlacedBuilding.gd,
##   BuildSlot.gd, build_pad.gd (get_sprite, get_building_plan), ResourceNode.gd, Fauna.gd, MeatDrop.gd,
##   BloodFX.gd, EnvironmentFX.gd, WorldEnvironment.gd, BiomeArt.gd (get_sprite, create_environment_atlas),
##   hud.gd, MainMenu.gd, LoadingScreen.gd, era_roads_panel.gd, TechTreeScreen.gd, CraftingTechUI.gd
##   (icons, portraits), NPCPortraitGenerator.gd, face_renderer.gd, character_composer.gd
##   (get_appearance_colors, _hash2d and the drawing helpers).
## Add here: a new world sprite or icon (add a name to the match in _get_sprite_lama or _build_sprite,
##   and to HD_SPRITES / HD_BUILDINGS to draw it at ART_SCALE), a new building drawing, a new tech or
##   recipe icon, new clothes, hair or face parts for humanoids, new terrain tiles in the atlas.
## Not here: painted dialogue portraits (scenes/ui/portrait/*, autoload/NPCPortraitGenerator.gd),
##   city-era building art (scenes/world/CityArt.gd), where sprites are placed or animated
##   (the scene scripts), stats and costs of buildings or items (data files / GameManager.gd).

## Default skin tones (hex), light to dark; indexed by kustom["kulit"] in rupa_dari_kustom (legacy
## chief only; the live renderer takes colors from Rulesets races.json via _hm_palet).
const PALET_KULIT: Array[String] = ["#f7d3ae", "#e8b48a", "#cc8e60", "#a3683e", "#734425"]
## Default hair colors (hex) for the legacy chief drawing; indexed by kustom["rambut"].
const PALET_RAMBUT: Array[String] = ["#6e4936", "#2c2933", "#8a4822", "#d4a435", "#b5442a", "#cfd6e0"]
## Default tunic colors (hex) for the legacy chief drawing; indexed by kustom["baju"].
const PALET_BAJU: Array[String] = ["#d97a2b", "#b83228", "#2b5da3", "#388a48", "#c2881d", "#7546a3"]

## Texture cache shared by everything here: key (sprite name, or a composed key such as "hm4|...") ->
## ImageTexture. Never cleared, so each sprite is drawn once per run.
var _cache: Dictionary = {}

# ---------- Drawing primitives: canvas, ovals, polygons, limbs, hair locks, leaf clusters ----------
## Art density. Recipes are written in world pixels; while [member _s] is above 1 every
## drawing primitive below works at _s texels per world pixel, so curves, limbs, foliage,
## outlines and grain come out finer while the recipe code stays the same. Textures drawn
## this way carry meta "art_scale" = _s; consumers show them at 1/art_scale (see art_scale_of).
const ART_SCALE: int = 2
## Current draw density in texels per world pixel. 1 normally; _draw_hd temporarily sets it to
## ART_SCALE while a sprite is being drawn, and every primitive below multiplies its coordinates by
## it.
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

## Creates a blank RGBA canvas of [param lebar] x [param tinggi] world pixels (times _s texels).
## Returns {"img": Image, "px": Callable}; px.call(color, x, y, w, h) fills a world-pixel rectangle
## (color may be a Color or a hex string).
func _buat_kanvas(lebar: int, tinggi: int) -> Dictionary:
	var sc: int = _s
	var img: Image = Image.create_empty(lebar * sc, tinggi * sc, false, Image.FORMAT_RGBA8)
	var px := func(warna: Variant, x: int, y: int, l: int = 1, t: int = 1) -> void:
		var col: Color = warna if warna is Color else Color(str(warna))
		var rect := Rect2i(x * sc, y * sc, l * sc, t * sc).intersection(Rect2i(0, 0, lebar * sc, tinggi * sc))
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

## Draws one curved lock of hair along a quadratic Bezier (base, ctrl, tip), tapering from [param
## w_base], dark at the tip and highlighted near the middle.
func _hair_lock(img: Image, base: Vector2, ctrl: Vector2, tip: Vector2, w_base: float, c_dark: Color, c_base: Color, c_hi: Color) -> void:
	var steps: int = 24
	# Walk the Bezier curve and stamp ovals that thin out toward the tip
	for s in range(steps + 1):
		var t: float = float(s) / float(steps)
		var omt: float = 1.0 - t
		var pt: Vector2 = (omt * omt * base) + (2.0 * omt * t * ctrl) + (t * t * tip)
		var rad: float = max(0.45, w_base * (1.0 - pow(t, 1.35)))
		var col: Color = c_base
		if t > 0.72:
			col = c_dark
		elif t > 0.22 and t < 0.48:
			col = c_hi
		_oval(img, pt.x, pt.y, rad, rad * 0.9, col)

## Draws a five-layer round leaf cluster at ([param cx], [param cy]) using the five-color palette
## [param pal] (not called by anything at the moment; _rumpun_daun_organik replaced it).
func _klaster_daun(img: Image, cx: float, cy: float, rx: float, ry: float, pal: Array[Color]) -> void:
	_oval(img, cx, cy + 1.0, rx + 1.0, ry + 1.0, pal[0])
	_oval(img, cx, cy, rx, ry, pal[1])
	_oval(img, cx - 0.8, cy - 0.8, rx * 0.88, ry * 0.85, pal[2])
	_oval(img, cx - rx * 0.25, cy - ry * 0.28, rx * 0.62, ry * 0.58, pal[3])
	_oval(img, cx - rx * 0.35, cy - ry * 0.4, rx * 0.35, ry * 0.32, pal[4])

# ==============================================================================
# LIGHTING AND OUTLINE PIPELINE: volume shading, selective outline, ground shadow
# ==============================================================================

## Light direction used by the volume shading: from the top left, facing the viewer.
const CAHAYA: Vector3 = Vector3(-0.50, -0.62, 0.60)
## 4x4 Bayer ordered-dither matrix (values 0..15) used by _shade_pass to break up shading bands.
const BAYER4 = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
## Size of one shading step (brightness change per band) in _shade_pass.
const LANGKAH_SHADING: float = 0.10

# ---- Global shading knobs (raise or lower to taste) ----
## Global strength of the volume shading (0.0 off, 1.0 default). Read by _apply_selout.
var realisme_kekuatan: float = 1.0   # 0.0 = off, 1.0 = default, 1.5 = strong contrast
## Global multiplier of the material grain added by the shading pass.
var realisme_grain: float = 1.0   # multiplier for the material grain texture

## Final pass for almost every sprite made here: volume shading, then the selective outline.
## [param img] is edited in place. [param shade] is the volume-shading strength (0.0 skips it, good for fire and light effects). [param grain] is the material grain (-1.0 = automatic by sprite size). Calls _shade_pass then _outline_pass.
func _apply_selout(img: Image, shade: float = 1.0, grain: float = -1.0) -> void:
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var kecil: bool = mini(w, h) < 40

	# Automatic grain: none on small sprites, light on medium, more on large ones
	if grain < 0.0:
		if mini(w, h) >= 96:
			grain = 0.05
		elif not kecil:
			grain = 0.03
		else:
			grain = 0.0

	# Volume shading first, then the outline around the silhouette
	if shade > 0.0 and realisme_kekuatan > 0.0:
		_shade_pass(img, w, h, shade * realisme_kekuatan, grain * realisme_grain, kecil)
	_outline_pass(img, w, h)

# ---------- Volume shading ----------
## Builds a height map from the distance to the silhouette edge, derives surface normals from it,
## then applies the top-left light with Bayer dithering and a hue shift
## (shadows lean blue-violet, highlights lean warm yellow). Edits [param img] in place; [param strength] scales the effect, [param grain] adds grain, [param kecil] (small sprite) turns dithering off.
func _shade_pass(img: Image, w: int, h: int, strength: float, grain: float, kecil: bool) -> void:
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
			var lam: float = (nx * CAHAYA.x + ny * CAHAYA.y + CAHAYA.z) * inv
			var v: float = ((lam - CAHAYA.z) * 0.9 + amb) * strength

			var lvl: float
			if kecil:
				lvl = roundf(v / LANGKAH_SHADING)
			else:
				var t: float = float(int(BAYER4[(y & 3) * 4 + (x & 3)])) / 16.0
				lvl = floorf(v / LANGKAH_SHADING + t)
			lvl = clampf(lvl, -3.0, 2.0)
			var q: float = lvl * LANGKAH_SHADING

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
					var sisi_terang: bool = d.x > 0 or d.y > 0
					var v_mul: float = 0.46 if sisi_terang else 0.28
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
func _bayangan_tanah(img: Image, cx: float, cy: float, rx: float, ry: float) -> void:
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

## Turns a custom-appearance dictionary (indices "kulit", "rambut", "gaya", "baju") into hex colors
## and a hair style. Only used by the legacy _gambar_pemain_base.
func rupa_dari_kustom(kustom: Dictionary = {}) -> Dictionary:
	return {
		"kulit": PALET_KULIT[clampi(kustom.get("kulit", 1), 0, PALET_KULIT.size() - 1)],
		"rambut": PALET_RAMBUT[clampi(kustom.get("rambut", 0), 0, PALET_RAMBUT.size() - 1)],
		"gaya": clampi(kustom.get("gaya", 2), 0, 3),
		"baju": PALET_BAJU[clampi(kustom.get("baju", 0), 0, PALET_BAJU.size() - 1)]
	}

# ---------- Hand-placed 64x80 chief drawing (not called by anything now; the _hm_* renderer below is used instead) ----------
# arah (direction): "bawah" (down), "serong_bawah" (down-diagonal), "samping" (side), "serong_atas" (up-diagonal), "atas" (up)
# langkah (walk phase): 0 standing, 1 left step, 2 contact, 3 right step, 4 contact

## Legacy hand-placed 64x80 chief sprite: [param arah] direction, [param langkah] walk phase 0..4,
## [param serang] attacking, [param era] 0..2, [param kustom] appearance. Nothing calls it any more;
## gambar_pemain (the _hm_* renderer) replaced it. Cached in _cache.
func _gambar_pemain_base(arah: String = "serong_bawah", langkah: int = 0, serang: bool = false, era: int = 0, kustom: Dictionary = {}) -> ImageTexture:
	var rupa: Dictionary = rupa_dari_kustom(kustom)
	var key: String = "chief64v2_%s_%d_%s_%d_%s" % [arah, langkah, str(serang), era, str(rupa.hash())]
	if _cache.has(key):
		return _cache[key]

	var kanvas: Dictionary = _buat_kanvas(64, 80)
	var img: Image = kanvas["img"]
	var px: Callable = kanvas["px"]

	var c_kulit := Color(rupa["kulit"])
	var k_gelap: Color = c_kulit.darkened(0.34)
	var k_bayang: Color = c_kulit.darkened(0.16)
	var k_terang: Color = c_kulit.lightened(0.14)

	var c_rambut := Color(rupa["rambut"])
	var r_akar: Color = c_rambut.darkened(0.42)
	var r_gelap: Color = c_rambut.darkened(0.22)
	var r_terang: Color = c_rambut.lightened(0.22)
	var r_kilau: Color = c_rambut.lightened(0.42)

	var c_tunik := Color(rupa["baju"])
	var t_gelap: Color = c_tunik.darkened(0.35)
	var t_bayang: Color = c_tunik.darkened(0.18)
	var t_terang: Color = c_tunik.lightened(0.20)
	var t_totol := Color("#3b1c0a")
	var line_dalam := Color("#331c12")

	# 4-frame walk cycle kinematics (left and right legs swing in turn)
	var bob: float = 0.0
	var l_swing: float = 0.0   # -1.0 (back) to +1.0 (front)
	var l_lift: float = 0.0   # 0.0 to 1.0 (lifted off the ground)
	var r_swing: float = 0.0
	var r_lift: float = 0.0

	if not serang and langkah > 0:
		match langkah:
			1:   # Left leg swings forward, right leg pushes off behind
				bob = -1.6
				l_swing = 1.0; l_lift = 1.0
				r_swing = -0.9; r_lift = 0.0
			2:   # Left foot planted in front, right foot starts to lift past the middle
				bob = 0.6
				l_swing = 0.5; l_lift = 0.0
				r_swing = -0.2; r_lift = 0.45
			3:   # Right leg swings forward, left leg pushes off behind
				bob = -1.6
				l_swing = -0.9; l_lift = 0.0
				r_swing = 1.0; r_lift = 1.0
			4:   # Right foot planted in front, left foot starts to lift past the middle
				bob = 0.6
				l_swing = -0.2; l_lift = 0.45
				r_swing = 0.5; r_lift = 0.0

	# Helper: draws one leather boot with a fur cuff at the ankle
	var gambar_bot := func(ankle: Vector2, is_front: bool, dir_bias: float) -> void:
		var ax: float = ankle.x
		var ay: float = ankle.y
		var boot_main := Color("#854f29") if is_front else Color("#6b3e1f")
		var boot_dark := Color("#4f2b13")
		var boot_hi := Color("#b57443")
		var fur_cuff := Color("#decbb1") if is_front else Color("#baa68c")

		_oval(img, ax, ay, 4.2, 2.3, fur_cuff)
		_oval(img, ax, ay + 1.0, 4.0, 1.5, fur_cuff.darkened(0.2))

		var toe_ext: float = 3.5 + dir_bias * 3.2
		var heel_ext: float = 3.5 - dir_bias * 0.5
		var boot_pts: Array[Vector2] = [
			Vector2(ax - heel_ext, ay + 1.0),
			Vector2(ax + 3.5, ay + 1.0),
			Vector2(ax + toe_ext, ay + 5.5),
			Vector2(ax + toe_ext, ay + 8.5),
			Vector2(ax - heel_ext, ay + 8.5)
		]
		_poly(img, boot_pts, boot_main)
		_poly(img, [
			Vector2(ax - heel_ext, ay + 6.8),
			Vector2(ax + toe_ext, ay + 6.8),
			Vector2(ax + toe_ext, ay + 8.8),
			Vector2(ax - heel_ext, ay + 8.8)
		], boot_dark)
		_oval(img, ax + dir_bias * 2.0, ay + 4.2, 2.4, 1.3, boot_hi)
		px.call(line_dalam, int(ax - 1), int(ay + 3), 4, 1)
		px.call(line_dalam, int(ax), int(ay + 5), 4, 1)

	var ty: float = 27.0 + bob
	var hy: float = 8.0 + bob

	# ==================== 1. Pure side view (left / right) ====================
	if arah == "samping":
		var stride_px: float = 6.2
		# Back leg (right)
		var hip_b := Vector2(31.5, 47.5 + bob)
		var ankle_b := Vector2(31.5 + r_swing * stride_px, 65.5 - r_lift * 4.2)
		var knee_b := hip_b.lerp(ankle_b, 0.52) + Vector2(2.2 + r_lift * 1.5, 0.0)
		_tapered_limb(img, hip_b, knee_b, 3.6, 2.9, k_bayang, k_gelap, c_kulit)
		_tapered_limb(img, knee_b, ankle_b, 2.9, 2.4, k_bayang, k_gelap, c_kulit)
		gambar_bot.call(ankle_b, false, 1.0)

		# Weapon in the back hand
		var hand_b := Vector2(33.0 - l_swing * 4.5, ty + 15.0)
		if serang:
			hand_b = Vector2(44.0, ty + 9.0)
		_tapered_limb(img, Vector2(33, ty + 3), hand_b, 2.8, 2.1, k_bayang, k_gelap, c_kulit)
		_gambar_senjata_64(img, hand_b, serang, "samping", era)

		# Front leg (left)
		var hip_f := Vector2(30.5, 48.0 + bob)
		var ankle_f := Vector2(30.5 + l_swing * stride_px, 66.5 - l_lift * 4.5)
		var knee_f := hip_f.lerp(ankle_f, 0.52) + Vector2(2.8 + l_lift * 1.8, 0.0)
		_tapered_limb(img, hip_f, knee_f, 4.0, 3.2, c_kulit, k_bayang, k_terang)
		_tapered_limb(img, knee_f, ankle_f, 3.2, 2.5, c_kulit, k_bayang, k_terang)
		px.call(Color("#593319"), int(ankle_f.x - 2), int(ankle_f.y - 4), 5, 1)
		gambar_bot.call(ankle_f, true, 1.0)

		# Athletic profile torso (no cape)
		_poly(img, [
			Vector2(25, ty + 1), Vector2(37, ty + 1),
			Vector2(38, ty + 12), Vector2(36, ty + 20),
			Vector2(26, ty + 20), Vector2(25, ty + 12)
		], c_tunik)
		_poly(img, [
			Vector2(25, ty + 13), Vector2(37, ty + 13),
			Vector2(36, ty + 21), Vector2(26, ty + 21)
		], t_bayang)
		_oval(img, 28, ty + 8, 1.6, 1.2, t_totol)
		_oval(img, 33, ty + 11, 1.6, 1.2, t_totol)
		_oval(img, 29, ty + 18, 1.5, 1.2, t_totol)
		# Leather belt
		_poly(img, [
			Vector2(25, ty + 14), Vector2(37, ty + 14),
			Vector2(37, ty + 17), Vector2(25, ty + 17)
		], Color("#4d2912"))
		px.call(Color("#e6d8be"), 34, int(ty + 14), 3, 3)

		# Front arm swings opposite to the front leg
		var elbow_f := Vector2(29.0 - l_swing * 2.5, ty + 9.0)
		var hand_f := Vector2(31.0 - l_swing * 5.2, ty + 15.5 - absf(l_swing) * 1.2)
		_tapered_limb(img, Vector2(30, ty + 3), elbow_f, 3.3, 2.6, c_kulit, k_bayang, k_terang)
		_tapered_limb(img, elbow_f, hand_f, 2.6, 2.2, c_kulit, k_bayang, k_terang)
		_oval(img, 30.0, ty + 2.2, 4.5, 2.8, Color("#e3d2b8"))
		px.call(Color("#593319"), int(hand_f.x - 2), int(hand_f.y - 3), 4, 2)

		# Neck and round profile head
		_tapered_limb(img, Vector2(30, hy + 15), Vector2(30, ty + 2), 3.4, 3.8, c_kulit, k_gelap, k_terang)
		_oval(img, 31.0, hy + 9.5, 8.0, 7.2, c_kulit)
		_poly(img, [
			Vector2(24, hy + 8), Vector2(39, hy + 8),
			Vector2(39, hy + 13), Vector2(37, hy + 17),
			Vector2(31, hy + 18), Vector2(25, hy + 15)
		], c_kulit)
		_oval(img, 34.5, hy + 11.0, 2.8, 2.5, k_terang)
		_oval(img, 27.5, hy + 11.5, 2.0, 2.6, c_kulit)   # Ear
		_set_px(img, 27, int(hy + 11), k_bayang)
		# Expressive profile eye
		px.call(Color("#24140e"), 35, int(hy + 9), 3, 1)
		px.call(Color("#f7f5f0"), 35, int(hy + 10), 1, 3)
		px.call(Color("#2b1710"), 36, int(hy + 10), 2, 3)
		_set_px(img, 36, int(hy + 10), Color("#ffffff"))
		px.call(r_akar, 34, int(hy + 7), 4, 1)
		px.call(k_gelap, 36, int(hy + 15), 2, 1)

		_gambar_rambut_64(img, "samping", hy, c_rambut, r_akar, r_gelap, r_terang, r_kilau)

	# ==================== 2. Up-diagonal (back left / right) ====================
	elif arah == "serong_atas":
		_gambar_senjata_64(img, Vector2(41.0 + l_swing * 3.0, ty + 14.0), serang, "serong_atas", era)

		# Left (back-left) and right (front-right) legs swing clearly
		var hip_l := Vector2(26.5, 47.0 + bob)
		var ankle_l := Vector2(25.5 - l_swing * 2.5, 65.0 - l_lift * 4.5)
		var knee_l := hip_l.lerp(ankle_l, 0.52) + Vector2(-1.2, 0.0)
		_tapered_limb(img, hip_l, knee_l, 3.6, 2.9, k_bayang, k_gelap, c_kulit)
		_tapered_limb(img, knee_l, ankle_l, 2.9, 2.4, k_bayang, k_gelap, c_kulit)
		gambar_bot.call(ankle_l, false, 0.7)

		var hip_r := Vector2(35.5, 47.5 + bob)
		var ankle_r := Vector2(36.5 + r_swing * 2.8, 66.5 - r_lift * 4.5)
		var knee_r := hip_r.lerp(ankle_r, 0.52) + Vector2(1.5, 0.0)
		_tapered_limb(img, hip_r, knee_r, 3.9, 3.1, c_kulit, k_bayang, k_terang)
		_tapered_limb(img, knee_r, ankle_r, 3.1, 2.5, c_kulit, k_bayang, k_terang)
		gambar_bot.call(ankle_r, true, 0.8)

		# Muscular body and back
		_poly(img, [
			Vector2(22, ty + 1), Vector2(40, ty + 1),
			Vector2(38, ty + 13), Vector2(37, ty + 20),
			Vector2(25, ty + 20), Vector2(24, ty + 13)
		], c_kulit)
		_tapered_limb(img, Vector2(33, ty + 2), Vector2(33, ty + 14), 3.0, 2.0, k_bayang, k_gelap, c_kulit)

		# Asymmetric tiger-pelt tunic
		_poly(img, [
			Vector2(21, ty), Vector2(31, ty),
			Vector2(39, ty + 12), Vector2(38, ty + 22),
			Vector2(24, ty + 22), Vector2(23, ty + 10)
		], c_tunik)
		_poly(img, [
			Vector2(23, ty + 14), Vector2(38, ty + 14),
			Vector2(38, ty + 22), Vector2(24, ty + 22)
		], t_bayang)
		_oval(img, 27, ty + 6, 1.6, 1.2, t_totol)
		_oval(img, 31, ty + 11, 1.8, 1.2, t_totol)
		_oval(img, 26, ty + 16, 1.5, 1.2, t_totol)
		for fx in [24, 28, 32, 35]:
			_poly(img, [Vector2(fx, ty + 22), Vector2(fx + 3, ty + 22), Vector2(fx + 1.5, ty + 25)], t_gelap)
		_poly(img, [
			Vector2(24, ty + 15), Vector2(38, ty + 15),
			Vector2(38, ty + 18), Vector2(24, ty + 18)
		], Color("#4d2912"))

		# Left and right arms swing
		_tapered_limb(img, Vector2(21, ty + 3), Vector2(19.5 - l_swing * 2.0, ty + 15.5 - l_lift * 1.5), 3.1, 2.2, k_bayang, k_gelap, c_kulit)
		_oval(img, 22, ty + 2, 4.2, 2.8, Color("#decbb1"))
		_tapered_limb(img, Vector2(40, ty + 3), Vector2(41.5 + l_swing * 2.5, ty + 15.5), 3.3, 2.3, c_kulit, k_bayang, k_terang)

		# Head and spiky hair, 3/4 back view
		_oval(img, 31.0, hy + 10.0, 8.8, 7.8, c_rambut)
		_oval(img, 39.2, hy + 11.0, 1.6, 2.2, c_kulit)   # Right ear peeking out
		_gambar_rambut_64(img, "serong_atas", hy, c_rambut, r_akar, r_gelap, r_terang, r_kilau)

	# ==================== 3. Pure back view (up) ====================
	elif arah == "atas":
		_gambar_senjata_64(img, Vector2(43.0, ty + 14.0 - l_swing * 2.5), serang, "atas", era)

		# Left and right legs, symmetric, walking away
		var hip_l := Vector2(27.0, 47.5 + bob)
		var ankle_l := Vector2(26.5, 66.0 - l_lift * 4.8)
		_tapered_limb(img, hip_l, ankle_l, 3.8, 2.6, c_kulit, k_bayang, k_terang)
		gambar_bot.call(ankle_l, l_lift > 0.2, 0.0)

		var hip_r := Vector2(37.0, 47.5 + bob)
		var ankle_r := Vector2(37.5, 66.0 - r_lift * 4.8)
		_tapered_limb(img, hip_r, ankle_r, 3.8, 2.6, c_kulit, k_bayang, k_terang)
		gambar_bot.call(ankle_r, r_lift > 0.2, 0.0)

		# Broad back and shoulder muscles
		_poly(img, [
			Vector2(22, ty + 1), Vector2(42, ty + 1),
			Vector2(40, ty + 13), Vector2(39, ty + 20),
			Vector2(25, ty + 20), Vector2(24, ty + 13)
		], c_kulit)
		px.call(k_bayang, 31, int(ty + 3), 2, 11)   # Spine line

		# Tiger-pelt tunic crossing from the left shoulder
		_poly(img, [
			Vector2(22, ty), Vector2(31, ty),
			Vector2(40, ty + 12), Vector2(39, ty + 22),
			Vector2(25, ty + 22), Vector2(24, ty + 10)
		], c_tunik)
		_poly(img, [
			Vector2(24, ty + 14), Vector2(39, ty + 14),
			Vector2(39, ty + 22), Vector2(25, ty + 22)
		], t_bayang)
		_oval(img, 27, ty + 6, 1.6, 1.2, t_totol)
		_oval(img, 32, ty + 11, 1.8, 1.2, t_totol)
		_oval(img, 28, ty + 17, 1.6, 1.2, t_totol)
		for fx in [25, 29, 33, 36]:
			_poly(img, [Vector2(fx, ty + 22), Vector2(fx + 3, ty + 22), Vector2(fx + 1.5, ty + 25)], t_gelap)
		_poly(img, [
			Vector2(24, ty + 15), Vector2(39, ty + 15),
			Vector2(39, ty + 18), Vector2(24, ty + 18)
		], Color("#4d2912"))

		# Left and right arms swing in turn
		_tapered_limb(img, Vector2(22, ty + 3), Vector2(20, ty + 15.5 + l_swing * 2.5), 3.3, 2.3, c_kulit, k_bayang, k_terang)
		_oval(img, 22, ty + 2, 4.4, 2.8, Color("#e3d2b8"))
		_tapered_limb(img, Vector2(42, ty + 3), Vector2(44, ty + 15.5 - l_swing * 2.5), 3.3, 2.3, c_kulit, k_bayang, k_terang)

		# Back of the head with spiky hair and both ears
		_oval(img, 23.0, hy + 11.0, 1.7, 2.4, c_kulit)
		_oval(img, 41.0, hy + 11.0, 1.7, 2.4, c_kulit)
		_gambar_rambut_64(img, "atas", hy, c_rambut, r_akar, r_gelap, r_terang, r_kilau)

	# ==================== 4. Pure front view (down) ====================
	elif arah == "bawah":
		# Left and right legs stepping forward
		var hip_l := Vector2(27.0, 48.0 + bob)
		var ankle_l := Vector2(26.5, 66.5 - l_lift * 4.5)
		_tapered_limb(img, hip_l, ankle_l, 3.9, 2.6, c_kulit, k_bayang, k_terang)
		px.call(Color("#593319"), int(ankle_l.x - 2), int(ankle_l.y - 4), 5, 1)
		gambar_bot.call(ankle_l, true, 0.0)

		var hip_r := Vector2(37.0, 48.0 + bob)
		var ankle_r := Vector2(37.5, 66.5 - r_lift * 4.5)
		_tapered_limb(img, hip_r, ankle_r, 3.9, 2.6, c_kulit, k_bayang, k_terang)
		px.call(Color("#593319"), int(ankle_r.x - 2), int(ankle_r.y - 4), 5, 1)
		gambar_bot.call(ankle_r, true, 0.0)

		# Body and broad chest
		_poly(img, [
			Vector2(22, ty + 1), Vector2(42, ty + 1),
			Vector2(40, ty + 13), Vector2(39, ty + 20),
			Vector2(25, ty + 20), Vector2(24, ty + 13)
		], c_kulit)
		_oval(img, 36.5, ty + 5.5, 3.5, 2.5, k_terang)

		# Asymmetric tiger-pelt tunic
		_poly(img, [
			Vector2(22, ty), Vector2(31, ty),
			Vector2(40, ty + 12), Vector2(39, ty + 22),
			Vector2(25, ty + 22), Vector2(24, ty + 10)
		], c_tunik)
		_poly(img, [
			Vector2(24, ty + 14), Vector2(39, ty + 14),
			Vector2(39, ty + 22), Vector2(25, ty + 22)
		], t_bayang)
		_oval(img, 26, ty + 7, 1.5, 1.2, t_totol)
		_oval(img, 31, ty + 11, 1.7, 1.2, t_totol)
		_oval(img, 27, ty + 18, 1.5, 1.2, t_totol)
		_oval(img, 35, ty + 18, 1.6, 1.2, t_totol)
		for fx in [25, 29, 33, 36]:
			_poly(img, [Vector2(fx, ty + 22), Vector2(fx + 3, ty + 22), Vector2(fx + 1.5, ty + 25)], t_gelap)

		for tooth in [Vector2(27, ty + 2), Vector2(30, ty + 4), Vector2(34, ty + 4), Vector2(37, ty + 2)]:
			_set_px(img, int(tooth.x), int(tooth.y), Color("#f7f1e1"))
			_set_px(img, int(tooth.x), int(tooth.y + 1), Color("#cfc2a5"))

		_poly(img, [
			Vector2(24, ty + 14), Vector2(39, ty + 14),
			Vector2(39, ty + 17), Vector2(24, ty + 17)
		], Color("#4d2912"))
		px.call(Color("#e6d8be"), 30, int(ty + 14), 4, 3)

		# Left and right arms swing in turn, weapon in the right hand
		var hand_l := Vector2(20.0, ty + 15.5 + l_swing * 2.5)
		_tapered_limb(img, Vector2(22, ty + 3), hand_l, 3.3, 2.3, c_kulit, k_bayang, k_terang)
		_oval(img, 22, ty + 2, 4.4, 2.8, Color("#e3d2b8"))
		px.call(Color("#593319"), int(hand_l.x - 2), int(hand_l.y - 3), 4, 2)

		var hand_r := Vector2(44.0, ty + 15.5 - l_swing * 2.5)
		if serang:
			hand_r = Vector2(46.0, ty + 10.0)
		_tapered_limb(img, Vector2(42, ty + 3), hand_r, 3.3, 2.3, c_kulit, k_bayang, k_terang)
		px.call(Color("#593319"), int(hand_r.x - 2), int(hand_r.y - 3), 4, 2)
		_gambar_senjata_64(img, hand_r, serang, "bawah", era)

		# Neck and round head facing front
		_tapered_limb(img, Vector2(32, hy + 15), Vector2(32, ty + 2), 3.6, 4.0, c_kulit, k_gelap, k_terang)
		_oval(img, 23.0, hy + 11.0, 1.8, 2.5, c_kulit)
		_oval(img, 41.0, hy + 11.0, 1.8, 2.5, c_kulit)
		_oval(img, 32.0, hy + 9.0, 8.6, 7.2, c_kulit)
		_poly(img, [
			Vector2(24, hy + 8), Vector2(40, hy + 8),
			Vector2(40, hy + 13), Vector2(37, hy + 17),
			Vector2(34, hy + 18), Vector2(30, hy + 18),
			Vector2(27, hy + 17), Vector2(24, hy + 13)
		], c_kulit)
		_oval(img, 32.0, hy + 10.5, 4.0, 3.0, k_terang)

		# Symmetric left and right eyes
		px.call(Color("#24140e"), 27, int(hy + 9), 3, 1)
		px.call(Color("#f7f5f0"), 27, int(hy + 10), 1, 3)
		px.call(Color("#2b1710"), 28, int(hy + 10), 2, 3)
		_set_px(img, 28, int(hy + 10), Color("#ffffff"))

		px.call(Color("#24140e"), 34, int(hy + 9), 3, 1)
		px.call(Color("#f7f5f0"), 36, int(hy + 10), 1, 3)
		px.call(Color("#2b1710"), 34, int(hy + 10), 2, 3)
		_set_px(img, 35, int(hy + 10), Color("#ffffff"))

		px.call(r_akar, 27, int(hy + 7), 3, 1)
		px.call(r_akar, 34, int(hy + 7), 3, 1)
		_set_px(img, 32, int(hy + 13), k_bayang)
		px.call(k_gelap, 31, int(hy + 15), 2, 1)

		_gambar_rambut_64(img, "bawah", hy, c_rambut, r_akar, r_gelap, r_terang, r_kilau)

	# ==================== 5. Down-diagonal (default 3/4 left / right) ====================
	else:
		var b_hand := Vector2(41.0 - l_swing * 3.2, ty + 15.0)
		if serang:
			b_hand = Vector2(46.0, ty + 10.0)
		_tapered_limb(img, Vector2(39, ty + 3), Vector2(41, ty + 9), 3.0, 2.5, k_bayang, k_gelap, c_kulit)
		_tapered_limb(img, Vector2(41, ty + 9), b_hand, 2.5, 2.1, k_bayang, k_gelap, c_kulit)
		_gambar_senjata_64(img, b_hand, serang, "serong_bawah", era)

		# Back leg (right side of the screen)
		var hip_back := Vector2(35.0, 47.0 + bob)
		var ankle_back := Vector2(37.5 + r_swing * 4.2, 64.5 - r_lift * 3.8)
		var knee_back := hip_back.lerp(ankle_back, 0.52) + Vector2(1.4 + r_lift * 1.2, 0.0)
		_tapered_limb(img, hip_back, knee_back, 3.6, 3.0, k_bayang, k_gelap, c_kulit)
		_tapered_limb(img, knee_back, ankle_back, 3.0, 2.4, k_bayang, k_gelap, c_kulit)
		px.call(Color("#593319"), int(ankle_back.x - 2), int(ankle_back.y - 4), 5, 1)
		gambar_bot.call(ankle_back, false, 0.85)

		# Front leg (left-centre of the screen)
		var hip_front := Vector2(26.0, 48.0 + bob)
		var ankle_front := Vector2(26.0 + l_swing * 4.5, 66.5 - l_lift * 4.2)
		var knee_front := hip_front.lerp(ankle_front, 0.52) + Vector2(1.6 + l_lift * 1.4, 0.0)
		_tapered_limb(img, hip_front, knee_front, 4.0, 3.2, c_kulit, k_bayang, k_terang)
		_tapered_limb(img, knee_front, ankle_front, 3.2, 2.6, c_kulit, k_bayang, k_terang)
		px.call(Color("#593319"), int(ankle_front.x - 2), int(ankle_front.y - 4), 5, 1)
		gambar_bot.call(ankle_front, true, 0.9)

		# Athletic body and chest
		_poly(img, [
			Vector2(22, ty + 1), Vector2(40, ty + 1),
			Vector2(38, ty + 12), Vector2(37, ty + 19),
			Vector2(25, ty + 19), Vector2(24, ty + 12)
		], c_kulit)
		_oval(img, 35.0, ty + 5.5, 3.5, 2.5, k_terang)
		px.call(k_bayang, 31, int(ty + 4), 7, 1)
		px.call(k_bayang, 32, int(ty + 8), 5, 1)

		# Asymmetric tiger-pelt tunic
		_poly(img, [
			Vector2(21, ty), Vector2(30, ty),
			Vector2(38, ty + 11), Vector2(38, ty + 21),
			Vector2(24, ty + 21), Vector2(23, ty + 10)
		], c_tunik)
		_poly(img, [
			Vector2(23, ty + 14), Vector2(38, ty + 14),
			Vector2(38, ty + 21), Vector2(24, ty + 21)
		], t_bayang)
		_oval(img, 26.5, ty + 4.5, 3.2, 2.2, t_terang)
		_oval(img, 25, ty + 8, 1.5, 1.2, t_totol)
		_oval(img, 30, ty + 11, 1.7, 1.2, t_totol)
		_oval(img, 26, ty + 18, 1.5, 1.2, t_totol)
		_oval(img, 34, ty + 18, 1.6, 1.2, t_totol)

		for fx in [24, 28, 32, 35]:
			_poly(img, [
				Vector2(fx, ty + 21), Vector2(fx + 3, ty + 21),
				Vector2(fx + 1.5, ty + 24)
			], t_gelap)

		for tooth in [Vector2(26, ty + 2), Vector2(29, ty + 4), Vector2(32, ty + 4), Vector2(35, ty + 2)]:
			_set_px(img, int(tooth.x), int(tooth.y), Color("#f7f1e1"))
			_set_px(img, int(tooth.x), int(tooth.y + 1), Color("#cfc2a5"))

		_poly(img, [
			Vector2(24, ty + 14), Vector2(38, ty + 14),
			Vector2(38, ty + 17), Vector2(24, ty + 17)
		], Color("#4d2912"))
		px.call(Color("#e6d8be"), 31, int(ty + 14), 3, 3)
		px.call(Color("#8c7a5b"), 32, int(ty + 15), 1, 1)

		# Front arm swings opposite to the front leg
		var f_elbow := Vector2(20.0 - l_swing * 1.8, ty + 9.0)
		var f_hand := Vector2(22.0 - l_swing * 3.8, ty + 15.5 - absf(l_swing) * 1.0)
		_tapered_limb(img, Vector2(22, ty + 3), f_elbow, 3.2, 2.6, c_kulit, k_bayang, k_terang)
		_tapered_limb(img, f_elbow, f_hand, 2.6, 2.2, c_kulit, k_bayang, k_terang)
		_oval(img, 22.0, ty + 2.0, 4.4, 2.8, Color("#e3d2b8"))
		_oval(img, 22.0, ty + 3.2, 4.0, 1.5, Color("#b5a082"))
		px.call(Color("#593319"), int(f_hand.x - 2), int(f_hand.y - 3), 4, 2)

		# Neck and round 3/4 head
		_tapered_limb(img, Vector2(30, hy + 15), Vector2(30, ty + 2), 3.4, 3.8, c_kulit, k_gelap, k_terang)
		px.call(k_gelap, 27, int(hy + 16), 7, 2)

		_oval(img, 31.0, hy + 9.0, 8.2, 7.2, c_kulit)
		_poly(img, [
			Vector2(23, hy + 8), Vector2(39, hy + 8),
			Vector2(39, hy + 13), Vector2(37, hy + 16),
			Vector2(33, hy + 18), Vector2(29, hy + 18),
			Vector2(25, hy + 16), Vector2(23, hy + 13)
		], c_kulit)
		_poly(img, [
			Vector2(23, hy + 11), Vector2(25, hy + 16),
			Vector2(29, hy + 18), Vector2(33, hy + 18),
			Vector2(32, hy + 16), Vector2(27, hy + 15),
			Vector2(25, hy + 11)
		], k_bayang)
		_oval(img, 33.5, hy + 10.5, 3.2, 2.8, k_terang)

		_oval(img, 22.2, hy + 11.0, 1.8, 2.5, c_kulit)
		_set_px(img, 22, int(hy + 11), k_bayang)

		px.call(Color("#24140e"), 28, int(hy + 9), 3, 1)
		px.call(Color("#f7f5f0"), 28, int(hy + 10), 1, 3)
		px.call(Color("#2b1710"), 29, int(hy + 10), 2, 3)
		px.call(Color("#6e3f24"), 29, int(hy + 12), 2, 1)
		_set_px(img, 29, int(hy + 10), Color("#ffffff"))

		px.call(Color("#24140e"), 35, int(hy + 9), 2, 1)
		px.call(Color("#2b1710"), 35, int(hy + 10), 2, 3)
		px.call(Color("#6e3f24"), 35, int(hy + 12), 2, 1)
		_set_px(img, 35, int(hy + 10), Color("#ffffff"))

		px.call(r_akar, 27, int(hy + 7), 4, 1)
		px.call(r_akar, 35, int(hy + 7), 3, 1)
		_set_px(img, 33, int(hy + 13), k_bayang)
		px.call(k_gelap, 31, int(hy + 15), 2, 1)

		_gambar_rambut_64(img, "serong_bawah", hy, c_rambut, r_akar, r_gelap, r_terang, r_kilau)

	_apply_selout(img)
	_oval(img, 32.0, 74.5, 14.0, 3.2, Color(0.08, 0.14, 0.08, 0.34))

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex
# ==============================================================================
# HUMANOID RENDERER (_hm_* functions): chief and villager sprites, 48x64 world px
#
# Drawn with 2x supersampling and analytic per-pixel shading (cylinders and ellipsoids lit
# from the top left, with a hue shift); legs and arms use two-bone IK; the result is averaged
# down so the silhouette stays crisp. tampilan["fitur"] (0-5) picks the face group and
# tampilan["tekstur"] (0-3, optional) overrides the hair texture. tampilan["gender"] == "perempuan"
# selects the female body. Public API: gambar_pemain, gambar_npc, gambar_manusia_siklus,
# gambar_potret.
# ==============================================================================


## Painterly light on the character rig: lighting contrast, cool shadow tint and warm light tint.
const HM_CAT_KONTRAS: float = 0.72
## Cool tint mixed into shadows of the humanoid rig.
const HM_CAT_DINGIN: Color = Color("#3b3a6e")
## How much of HM_CAT_DINGIN is mixed into shadows (0..1).
const HM_CAT_DINGIN_MIX: float = 0.22
## Warm tint mixed into lights of the humanoid rig.
const HM_CAT_HANGAT: Color = Color("#ffe2b8")
## How much of HM_CAT_HANGAT is mixed into lights (0..1).
const HM_CAT_HANGAT_MIX: float = 0.22
## Body proportions: ankles and knees closer to the centre line than the hips (a natural
## stance instead of two parallel posts), and limb radii (thigh, knee, calf, ankle;
## upper arm, forearm, hand), male / female.
const HM_LUTUT_KE_DALAM: float = 0.86
## Ankle x position as a fraction of the hip x (below 1 pulls the ankle toward the centre line).
const HM_MATAKAKI_KE_DALAM: float = 0.68
## Leg radii [male, female], each [thigh, knee, calf, ankle], in 48x64 units.
const HM_KAKI_R: Array = [[3.0, 2.1, 2.3, 1.4], [2.9, 2.0, 2.15, 1.3]]
## Arm radii [male, female], each [upper arm, forearm, hand], in 48x64 units.
const HM_LENGAN_R: Array = [[2.05, 1.65, 1.35], [1.8, 1.4, 1.15]]
## Width of a humanoid sprite in world pixels (48).
const KW: int = 48
## Height of a humanoid sprite in world pixels (64).
const KH: int = 64
## Internal supersampling factor of the humanoid renderer; the image is drawn this many times larger,
## then averaged down by _hm_turunkan.
const SS_DEFAULT: int = 2
## World characters are drawn at this many texels per world pixel (2 = 96x128 for a 48x64
## figure) and shown at 1/SKALA_DUNIA scale, so they keep their world size with twice the detail.
const SKALA_DUNIA: int = 2
## Thigh length of the leg IK solver, in 48x64 units.
const PANJANG_PAHA: float = 10.7
## Calf length of the leg IK solver, in 48x64 units.
const PANJANG_BETIS: float = 10.5
## Hip height (y) of the standing figure, in 48x64 units.
const Y_PINGGUL: float = 35.6
## Ankle height (y) of a planted foot, in 48x64 units.
const Y_PERGELANGAN: float = 56.6
## Body lean blend starts at this y (48x64 units, towards the head).
const LEAN_Y0: float = 19.0
## Body lean blend ends at this y (48x64 units, towards the hips).
const LEAN_Y1: float = 36.0
## Skirt/robe sway starts at this y (48x64 units).
const SWAY_Y0: float = 34.0

## Supersampling factor of the current humanoid render (set from SS_DEFAULT by _hm_render).
var _ss: int = SS_DEFAULT
## Output scale of the current humanoid render (texels per world pixel, from the skala argument).
var _sk: int = 1
## Crop origin x of the current humanoid render, in 48x64 units (0 for a full figure).
var _ox: float = 0.0
## Crop origin y of the current humanoid render, in 48x64 units.
var _oy: float = 0.0
## True while rendering at portrait scale (skala >= 3): enables the extra face, hair and outline
## detail.
var _detail: bool = false
## Waviness of hair strands for the current render (0 straight .. 1.1 very curly); set from the face
## group / tekstur.
var _hair_wave: float = 0.0

## Dialogue-portrait expressions (story 012): offsets in sprite units (1 unit = skala px)
## applied by _hm_wajah. "netral" is all-neutral so the world sprite is unchanged.
##   eye_open  x eyelid opening      eye_smile  lower-lid crescent (happy eyes)
##   iris_dx   glance sideways       brow_dy    whole brow up(-)/down(+)
##   brow_in_dy / brow_out_dy        inner / outer brow end up(-)/down(+)
##   mouth_curve  corners up(+)      mouth_tilt  one corner up, the other down
##   mouth_w   x mouth width         mouth_open  open smile with teeth (0..1)
##   cheek_dy / cheek_add  cheekbone raise and swell   blush  extra blush (0..1)
##   lift      eyes, brows, nose and mouth move up = chin-up feel
const HM_EKSPRESI: Dictionary = {
	"netral": {"eye_open": 1.0, "eye_smile": 0.0, "iris_dx": 0.0, "brow_dy": 0.0, "brow_in_dy": 0.0, "brow_out_dy": 0.0,
		"mouth_curve": 0.0, "mouth_tilt": 0.0, "mouth_w": 1.0, "mouth_open": 0.0, "cheek_dy": 0.0, "cheek_add": 0.0, "blush": 0.0, "lift": 0.0},
	"senang": {"eye_open": 0.85, "eye_smile": 0.6, "iris_dx": 0.0, "brow_dy": -0.25, "brow_in_dy": 0.0, "brow_out_dy": 0.0,
		"mouth_curve": 1.3, "mouth_tilt": 0.0, "mouth_w": 1.2, "mouth_open": 1.0, "cheek_dy": -0.45, "cheek_add": 0.3, "blush": 0.35, "lift": 0.0},
	"ragu": {"eye_open": 1.05, "eye_smile": 0.0, "iris_dx": 0.3, "brow_dy": -0.1, "brow_in_dy": -0.7, "brow_out_dy": 0.3,
		"mouth_curve": -0.3, "mouth_tilt": 0.5, "mouth_w": 0.85, "mouth_open": 0.0, "cheek_dy": 0.0, "cheek_add": 0.0, "blush": 0.0, "lift": 0.0},
	"bangga": {"eye_open": 0.8, "eye_smile": 0.0, "iris_dx": 0.0, "brow_dy": 0.1, "brow_in_dy": -0.05, "brow_out_dy": 0.35,
		"mouth_curve": 0.8, "mouth_tilt": 0.2, "mouth_w": 1.05, "mouth_open": 0.0, "cheek_dy": -0.2, "cheek_add": 0.15, "blush": 0.0, "lift": 0.3},
}

# ------------------------------------------------------------------------------
# PORTRAIT DETAIL (story 012 stage 2) - used ONLY when _detail (skala >= 3); the world
# sprite (skala 1) never reaches these, so it renders exactly as before.
# ------------------------------------------------------------------------------
## Soft outline at portrait scale: value multiplier on the lit (top/left) and shadow side,
## and the value clamp. The world sprite keeps _outline_pass (0.46 / 0.28, max 0.30).
const HM_GARIS_V_TERANG: float = 0.72
## Soft outline value multiplier on the shadow side (portrait scale).
const HM_GARIS_V_GELAP: float = 0.50
## Lowest value the soft outline may take (portrait scale).
const HM_GARIS_V_MIN: float = 0.14
## Highest value the soft outline may take (portrait scale).
const HM_GARIS_V_MAX: float = 0.62
## Hue pull of the soft outline toward violet (world sprite: 0.30).
const HM_GARIS_HUE: float = 0.18
## Eye at portrait scale: sclera width/height factors, iris radius base/gain, pupil and
## limbal-ring radii (fraction of iris radius), sclera colours.
const HM_MATA_LEBAR: float = 1.04
## Eyeball (sclera) height factor at portrait scale.
const HM_MATA_TINGGI: float = 1.05
## Base iris radius factor at portrait scale.
const HM_IRIS_DASAR: float = 0.50
## Extra iris radius gained from the eye opening, portrait scale.
const HM_IRIS_TAMBAH: float = 0.42
## Pupil radius as a fraction of the iris radius.
const HM_PUPIL_R: float = 0.42
## Limbal ring (dark iris edge) radius as a fraction of the iris radius.
const HM_IRIS_TEPI: float = 0.80
## Sclera (white of the eye) color.
const HM_SKLERA: Color = Color("#ece6dc")
## Sclera shadow color under the lid and at the corners.
const HM_SKLERA_BAYANG: Color = Color("#b6a59c")
## Pupil color.
const HM_PUPIL: Color = Color("#0d0907")
## Segments of the upper lash arc.
const HM_BULU_MATA_SEG: int = 6
## Soft skin occlusion strengths: under the hair line, jaw sides, jaw shadow on the neck.
const HM_AO_RAMBUT: float = 0.42
## Soft skin occlusion strength on the jaw sides.
const HM_AO_RAHANG: float = 0.30
## Strength of the jaw shadow cast on the neck.
const HM_AO_LEHER: float = 0.50
## Blush tint colour and strength (portrait scale; the sprite keeps its flat blush).
const HM_RONA: Color = Color("#e58a80")
## Strength (0..1) of the portrait blush tint.
const HM_RONA_KUAT: float = 0.32
## Hair at portrait scale: clump lines over the cap, highlight-band dashes, curl glints,
## minimum lock width that gets strand lines, white mixed into the highlight.
const HM_HELAI_JUMLAH: int = 14
## Number of highlight-band dashes on the hair cap (portrait scale).
const HM_KILAU_JUMLAH: int = 12
## Number of curl glints on curly hair (portrait scale).
const HM_IKAL_KILAU: int = 16
## Minimum lock width that gets strand lines (portrait scale).
const HM_HELAI_MIN_W: float = 0.8
## Amount of white mixed into the hair highlight (0..1).
const HM_KILAU_PUTIH: float = 0.12
## Shoulder at portrait scale: how far the arm root sits below the shoulder joint, so the
## shoulder slopes into the neck instead of a ball standing above it.
const HM_BAHU_TURUN: float = 0.55

## Blends col into already-drawn pixels with a soft radial falloff (no hard edge).
## Portrait detail only; transparent pixels are left untouched.
func _hm_tint(img: Image, c: Vector2, rx: float, ry: float, col: Color, amt: float, rot: float = 0.0) -> void:
	# Texel-space centre and radii of the tint ellipse (_ss supersampling times _sk output scale)
	var s: float = float(_ss * _sk)
	var cx: float = (c.x - _ox) * s
	var cy: float = (c.y - _oy) * s
	var rxs: float = maxf(0.4, rx * s)
	var rys: float = maxf(0.4, ry * s)
	var cs: float = cos(rot)
	var sn: float = sin(rot)
	var ext: int = int(ceil(maxf(rxs, rys))) + 1
	# Blend only already-drawn pixels, with a squared radial falloff so there is no hard edge
	for py in range(maxi(0, int(cy) - ext), mini(img.get_height(), int(cy) + ext + 1)):
		for px in range(maxi(0, int(cx) - ext), mini(img.get_width(), int(cx) + ext + 1)):
			var dx: float = float(px) + 0.5 - cx
			var dy: float = float(py) + 0.5 - cy
			var u: float = (dx * cs + dy * sn) / rxs
			var v: float = (-dx * sn + dy * cs) / rys
			var d2: float = u * u + v * v
			if d2 >= 1.0:
				continue
			var cur: Color = img.get_pixel(px, py)
			if cur.a < 0.5:
				continue
			var k: float = 1.0 - d2
			img.set_pixel(px, py, Color(cur.lerp(col, amt * k * k), 1.0))

## Portrait-scale soft selective outline: coloured and lighter than the sprite's line.
func _hm_garis_lembut(img: Image) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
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
					var lit: bool = d.x > 0 or d.y > 0
					var v_mul: float = HM_GARIS_V_TERANG if lit else HM_GARIS_V_GELAP
					img.set_pixel(x, y, Color.from_hsv(
						_hue_toward(nc.h, 0.72, HM_GARIS_HUE),
						clampf(nc.s * 1.05 + 0.10, 0.25, 0.80),
						clampf(nc.v * v_mul, HM_GARIS_V_MIN, HM_GARIS_V_MAX),
						1.0))
					break

## Portrait-scale eyeball in one pass, clipped to the eye opening: sclera shaded under the
## lid and at the corners, iris with a 3-tone vertical gradient (dark top -> light bottom),
## a darker limbal ring, the lid's shadow across its top, and the pupil.
func _hm_mata_bola(img: Image, e: Vector2, wx: float, wy: float, ic: Vector2, ir: float, iry: float, eye_col: Color) -> void:
	# Convert eye and iris geometry from 48x64 units to texels; derive the iris tones
	var s: float = float(_ss * _sk)
	var cx: float = (e.x - _ox) * s
	var cy: float = (e.y - _oy) * s
	var rxs: float = maxf(0.4, wx * s)
	var rys: float = maxf(0.4, wy * s)
	var icx: float = (ic.x - _ox) * s
	var icy: float = (ic.y - _oy) * s
	var irs: float = maxf(0.4, ir * s)
	var irys: float = maxf(0.4, iry * s)
	var i_dark: Color = eye_col.darkened(0.55)
	var i_light: Color = eye_col.lightened(0.35)
	var lid_col: Color = i_dark.darkened(0.3)
	var ex_x: int = int(ceil(rxs)) + 1
	var ex_y: int = int(ceil(rys)) + 1
	# Per texel inside the eye opening: shaded sclera, then iris gradient, limbal ring and pupil
	for py in range(maxi(0, int(cy) - ex_y), mini(img.get_height(), int(cy) + ex_y + 1)):
		for px in range(maxi(0, int(cx) - ex_x), mini(img.get_width(), int(cx) + ex_x + 1)):
			var fx: float = float(px) + 0.5
			var fy: float = float(py) + 0.5
			var u: float = (fx - cx) / rxs
			var v: float = (fy - cy) / rys
			if u * u + v * v > 1.0:
				continue
			var top: float = clampf(0.5 - v * 0.5, 0.0, 1.0)
			var au: float = absf(u)
			var col: Color = HM_SKLERA.lerp(HM_SKLERA_BAYANG, 0.45 * top * top + 0.35 * au * au * au)
			var iu: float = (fx - icx) / irs
			var iv: float = (fy - icy) / irys
			var di: float = sqrt(iu * iu + iv * iv)
			if di <= 1.0:
				var t: float = clampf(iv * 0.5 + 0.5, 0.0, 1.0)
				var irc: Color = i_dark.lerp(eye_col, t * 2.0) if t < 0.5 else eye_col.lerp(i_light, (t - 0.5) * 2.0)
				if di > HM_IRIS_TEPI:
					irc = irc.lerp(i_dark, 0.6 * (di - HM_IRIS_TEPI) / (1.0 - HM_IRIS_TEPI))
				if di < HM_PUPIL_R:
					irc = HM_PUPIL
				col = irc.lerp(lid_col, 0.35 * top * top)
			img.set_pixel(px, py, col)

## Portrait-scale eye: lid shadow, eyeball, two highlights, tear duct, thick lid / fold,
## upper lash arc with an outer flick, faint lower lash line and the eyelid crease.
func _hm_mata_potret(img: Image, c: Dictionary, f: Dictionary, ex: float, ey: float, wx: float, op: float, sdf: float, th2: float, cth2: float, ew_mul: float, lid: float, fold: float, iris_dx: float, lash_mat: Array[Color]) -> void:
	# Eye shape from the face group and expression: width, opening and iris size
	var skin: Array[Color] = c["skin"]
	var eye_col: Color = c["eye"]
	var female: bool = c["female"]
	var tilt: float = float(f["eye_tilt"])
	var wxs: float = wx * HM_MATA_LEBAR
	var wys: float = HM_MATA_TINGGI * op
	# Soft lid shadow above the eye
	_hm_tint(img, Vector2(ex, ey - wys * 0.75), wxs * 1.2, wys * 0.7 + 0.25, skin[0], 0.32)
	# Iris size and position, then the eyeball
	var ir: float = (HM_IRIS_DASAR + HM_IRIS_TAMBAH * cth2) * minf(1.0, ew_mul)
	var ic := Vector2(ex + 0.3 * sin(th2) + iris_dx, ey + 0.08)
	_hm_mata_bola(img, Vector2(ex, ey), wxs, wys, ic, ir, ir * 1.06, eye_col)
	# Two catch-light highlights, then the tear duct
	_hm_ellipse(img, ic + Vector2(-0.34 * ir, -0.36 * ir), 0.24 * ir, 0.24 * ir, _hm_flat(Color("#ffffff")))
	_hm_ellipse(img, ic + Vector2(0.36 * ir, 0.34 * ir), 0.11 * ir + 0.02, 0.11 * ir + 0.02, _hm_flat(Color("#e8f0ff")))
	_hm_ellipse(img, Vector2(ex - sdf * wxs * 0.93, ey + 0.1), 0.18, 0.14, _hm_flat(Color("#d89a90")))
	# Heavy lid and epicanthic fold (narrow eyes)
	if lid > 0.05:
		_hm_ellipse(img, Vector2(ex, ey - 0.95 * op), wxs * 1.08, (0.35 + 0.3 * lid) * op + 0.1, _hm_flat(skin[1]))
	if fold > 0.05:
		_hm_ellipse(img, Vector2(ex - sdf * wxs * 0.9, ey + 0.05), 0.5 * fold + 0.1, 0.55 * op, _hm_flat(skin[1]))
	# upper lash arc, thin at the inner corner, thick at the outer one
	var prev := Vector2.ZERO
	var r_prev: float = 0.14
	for k in range(HM_BULU_MATA_SEG + 1):
		var t: float = float(k) / float(HM_BULU_MATA_SEG)
		var u: float = lerpf(-0.97, 1.0, t)
		var p := Vector2(ex + sdf * u * wxs, ey - wys * sqrt(maxf(0.0, 1.0 - u * u)) * 0.9 - tilt * t - 0.05)
		var r: float = lerpf(0.14, 0.3, t)
		if k > 0:
			_hm_capsule(img, prev, p, r_prev, r, lash_mat)
		prev = p
		r_prev = r
	var flick: Vector2 = Vector2(sdf * 0.9, -0.6) if female else Vector2(sdf * 0.55, -0.35)
	_hm_capsule(img, prev, prev + flick, 0.22, 0.06, lash_mat)
	if female:
		for k2 in range(3):
			var u2: float = 0.35 + float(k2) * 0.25
			var lp := Vector2(ex + sdf * u2 * wxs, ey - wys * sqrt(maxf(0.0, 1.0 - u2 * u2)) * 0.9 - tilt * (u2 + 0.97) / 1.97 - 0.05)
			_hm_capsule(img, lp, lp + Vector2(sdf * 0.25, -0.5), 0.09, 0.04, lash_mat)
	# faint lower lash line on the outer two thirds
	var low_mat: Array[Color] = _hm_flat(skin[0].lerp(lash_mat[0], 0.3))
	var lows: Array[float] = [-0.45, 0.1, 0.6, 0.98]
	for k3 in range(1, lows.size()):
		var ua: float = lows[k3 - 1]
		var ub: float = lows[k3]
		var pa := Vector2(ex + sdf * ua * wxs, ey + wys * sqrt(maxf(0.0, 1.0 - ua * ua)) * 0.97 + 0.04)
		var pb := Vector2(ex + sdf * ub * wxs, ey + wys * sqrt(maxf(0.0, 1.0 - ub * ub)) * 0.97 + 0.04)
		_hm_capsule(img, pa, pb, 0.07, 0.07, low_mat)
	# eyelid crease
	if lid < 0.5:
		var cr_mat: Array[Color] = _hm_flat(skin[0].lerp(skin[1], 0.3))
		var cprev := Vector2.ZERO
		for k4 in range(5):
			var t4: float = float(k4) / 4.0
			var u4: float = lerpf(-0.75, 0.95, t4)
			var cp := Vector2(ex + sdf * u4 * wxs, ey - (wys + 0.42) * sqrt(maxf(0.0, 1.0 - 0.85 * u4 * u4)) - tilt * 0.5 * t4)
			if k4 > 0:
				_hm_capsule(img, cprev, cp, 0.09, 0.08, cr_mat)
			cprev = cp

## Portrait-scale collarbones and the notch between them (clothes cover them where worn).
func _hm_tulang_selangka(img: Image, c: Dictionary) -> void:
	var skin: Array[Color] = c["skin"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var bob: float = c["bob"]
	var cxs: float = float(c["cx"]) + float(c["lean"]) * 0.6
	var line: Array[Color] = _hm_flat(skin[0].lerp(skin[1], 0.45))
	var hi: Array[Color] = _hm_flat(skin[2].lerp(skin[1], 0.3))
	for sd in [-1.0, 1.0]:
		var sdf: float = float(sd)
		var a: Vector2 = _hm_proj(sdf * 0.9, 19.5 + bob, 2.4, cxs, pc, ps)
		var m: Vector2 = _hm_proj(sdf * 2.6, 19.9 + bob, 2.6, cxs, pc, ps)
		var b: Vector2 = _hm_proj(sdf * 4.4, 19.6 + bob, 2.2, cxs, pc, ps)
		_hm_capsule(img, a + Vector2(0.0, -0.22), m + Vector2(0.0, -0.22), 0.12, 0.12, hi)
		_hm_capsule(img, a, m, 0.1, 0.11, line)
		_hm_capsule(img, m, b, 0.11, 0.08, line)
	_hm_tint(img, _hm_proj(0.0, 19.4 + bob, 2.4, cxs, pc, ps), 0.7, 0.6, skin[0], 0.35)

# ==============================================================================
# PUBLIC API of the humanoid renderer
# ==============================================================================
## Returns true when [param t] (the appearance dictionary "tampilan") has gender "perempuan".
func _hm_is_female(t: Dictionary) -> bool:
	return str(t.get("gender", "laki")) == "perempuan"

## held = "<kind>:<material>" item drawn in the chief's hand ("" = empty hands).
func gambar_pemain(arah: String, fase: int, sedang_aksi: bool, era_idx: int, tampilan: Dictionary, held: String = "") -> ImageTexture:
	return _hm_buat(arah, fase, -1.0, sedang_aksi, era_idx, tampilan, _hm_is_female(tampilan), true, SKALA_DUNIA, Rect2i(0, 0, KW, KH), held)

## Same as gambar_pemain but for a villager (no chief cape); the tool in the hand comes from
## tampilan["kerja"] through HM_KERJA_ALAT. Called by VillagerNPC.gd.
func gambar_npc(arah: String, fase: int, sedang_aksi: bool, era_idx: int, tampilan: Dictionary) -> ImageTexture:
	return _hm_buat(arah, fase, -1.0, sedang_aksi, era_idx, tampilan, _hm_is_female(tampilan), false, SKALA_DUNIA, Rect2i(0, 0, KW, KH), str(HM_KERJA_ALAT.get(str(tampilan.get("kerja", "")), "")))

## What a worker carries, by job (tampilan["kerja"]): "<kind>:<material>" for _hm_gambar_item.
const HM_KERJA_ALAT: Dictionary = {"prajurit": "spear:besi", "cendekiawan": "scroll", "pemahat": "mallet:kayu"}

## Draws one frame of a smooth walk cycle: [param phi] 0..1 is one full step cycle (for 8 frames use phi = i / 8.0). Other parameters as in gambar_npc; [param chief] picks the chief's palette and cape. Returns a cached ImageTexture.
func gambar_manusia_siklus(arah: String, phi: float, sedang_aksi: bool, era_idx: int, tampilan: Dictionary, chief: bool = false) -> ImageTexture:
	return _hm_buat(arah, 0, fposmod(phi, 1.0), sedang_aksi, era_idx, tampilan, _hm_is_female(tampilan), chief, SKALA_DUNIA, Rect2i(0, 0, KW, KH))

## Head-and-shoulders portrait for the character menu and dialogue.
## [param skala] 6 gives 144x180 px; face detail (iris, lid, nose, lips, cheekbones) appears from skala 3 up.
## ekspresi = a key of HM_EKSPRESI ("netral", "senang", "ragu", "bangga"); unknown keys draw "netral".
##
## The close-up is the painted portrait (CharacterComposer, the same recipe as the dialogue
## portrait) at the old frame size: skala 6 -> 144x180. The pixel rig enlarged to this size
## read as a malformed model, so it is no longer used for close-ups; [param arah] is kept for
## callers and ignored (the painted portrait faces the viewer).
func gambar_potret(tampilan: Dictionary, era_idx: int = 0, arah: String = "serong_bawah", skala: int = 6, chief: bool = true, ekspresi: String = "netral") -> ImageTexture:
	var key: String = "potret2|%s|%d|%d|%s|%s" % [str(tampilan.hash()), era_idx, skala, str(chief), ekspresi]
	if _cache.has(key):
		return _cache[key]
	# -> character_composer.gd paints the portrait; the pixel rig is only the fallback
	var img: Image = CharacterComposer.new().render(tampilan, era_idx, ekspresi if HM_EKSPRESI.has(ekspresi) else "netral", chief, self, float(skala) * float(KW / 2) / CharacterComposer.CANVAS_W)
	if img == null:
		return _hm_buat(arah, 0, -1.0, false, era_idx, tampilan, _hm_is_female(tampilan), chief, skala, Rect2i(12, 0, 24, 30), "", ekspresi)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

## Cache wrapper around _hm_render: builds the cache key from every argument, renders the figure with
## the pose from _hm_pose when it is not cached yet, and returns the texture.
func _hm_buat(arah: String, fase: int, phi: float, aksi: bool, era: int, tampilan: Dictionary, female: bool, chief: bool, skala: int, crop: Rect2i, held: String = "", ekspresi: String = "netral") -> ImageTexture:
	var key: String = "hm4|%s|%d|%.3f|%s|%d|%s|%s|%s|%d|%s|%s|%s" % [arah, fase, phi, str(aksi), era, str(tampilan.hash()), str(female), str(chief), skala, str(crop), held, ekspresi]
	if _cache.has(key):
		return _cache[key]
	# Not cached yet: pose for this frame, then draw and downsample
	var tex: ImageTexture = _hm_render(arah, _hm_pose(fase, phi, aksi), era, tampilan, female, chief, skala, crop, held, ekspresi)
	_cache[key] = tex
	return tex

# ==============================================================================
# POSE AND GAIT
# fase 0 = idle, 1 = contact A, 2 / 4 = passing, 3 = contact B. phi >= 0 overrides fase.
# ==============================================================================
## Builds the pose dictionary for walk phase [param fase] (or continuous [param phi] when >= 0): leg
## swing (sa, sb), leg lift (la, lb), body bob, arm swing (aa, ab), walk flag and the action flag.
func _hm_pose(fase: int, phi: float, aksi: bool) -> Dictionary:
	var d: Dictionary = {"sa": 0.0, "sb": 0.0, "la": 0.0, "lb": 0.0, "bob": 0.0, "aa": 0.0, "ab": 0.0, "walk": 0.0, "aksi": aksi}
	# Fixed phases (fase 1..4) map to points of the continuous cycle p (0..1)
	var p: float = phi
	if p < 0.0:
		match fase:
			1:
				p = 0.25
			3:
				p = 0.75
			2, 4:
				d["la"] = 0.30
				d["lb"] = 0.30
				d["bob"] = -0.2
				d["walk"] = 1.0
				return d
			_:
				return d
	# Continuous walk: legs swing as a sine, lift on the forward half, body bobs twice per cycle
	var sa: float = sin(TAU * p)
	d["sa"] = sa
	d["sb"] = -sa
	d["la"] = maxf(0.0, cos(TAU * p))
	d["lb"] = maxf(0.0, -cos(TAU * p))
	d["bob"] = 0.175 - 0.375 * cos(2.0 * TAU * p)
	d["aa"] = -sa
	d["ab"] = sa
	d["walk"] = 1.0
	return d

## Maps a direction name to the body yaw angle in radians (0 front, 90 deg side, 180 deg back).
func _hm_psi(arah: String) -> float:
	match arah:
		"serong_bawah":
			return deg_to_rad(42.0)
		"samping":
			return deg_to_rad(90.0)
		"serong_atas":
			return deg_to_rad(138.0)
		"atas":
			return deg_to_rad(180.0)
	return 0.0

## Projects a 3D rig point (x, y, z) around the centre [param cx] with yaw cos/sin [param pc], [param
## ps] to a 2D point (z shifts x, depth shifts y a little).
func _hm_proj(x: float, y: float, z: float, cx: float, pc: float, ps: float) -> Vector2:
	var sx: float = cx + x * pc + z * ps
	var depth: float = z * pc - x * ps
	return Vector2(sx, y + depth * 0.22)

## Builds a 3-tone material array [dark, mid, hi] from three colors.
func _hm_mat(dark: Color, mid: Color, hi: Color) -> Array[Color]:
	var m: Array[Color] = [dark, mid, hi]
	return m

## Builds a flat material (the same color in all three tones).
func _hm_flat(col: Color) -> Array[Color]:
	var m: Array[Color] = [col, col, col]
	return m

## Returns a copy of [param a] with every key of [param b] written over it.
func _hm_merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var r: Dictionary = a.duplicate()
	for k in b.keys():
		r[k] = b[k]
	return r

# ==============================================================================
# SHADED DRAWING PRIMITIVES (coordinates in 48x64 units; _ox/_oy = crop offset)
# ==============================================================================
## Lambert-style brightness (0..1) of a surface normal (nx, ny, nz) lit from the top left.
func _hm_lum(nx: float, ny: float, nz: float) -> float:
	var d: float = nx * CAHAYA.x + ny * CAHAYA.y + nz * CAHAYA.z
	# softer falloff than a hard sphere: wide mid-tone band, gentle core shadow
	return clampf(0.58 + (d - CAHAYA.z) * HM_CAT_KONTRAS, 0.0, 1.0)

## Painterly ramp: shadows lean cool, lights lean warm, the mid-tone keeps the material colour.
func _hm_ramp(mat: Array[Color], l: float) -> Color:
	if l < 0.55:
		var dark: Color = mat[0].lerp(HM_CAT_DINGIN, HM_CAT_DINGIN_MIX)
		return dark.lerp(mat[1], smoothstep(0.0, 0.55, l))
	var light: Color = mat[2].lerp(HM_CAT_HANGAT, HM_CAT_HANGAT_MIX)
	return mat[1].lerp(light, smoothstep(0.55, 1.0, l) * 0.85)

## Draws a shaded ellipsoid in 48x64 units into [param img]: [param mat] gives the dark/mid/light
## tones, [param rot] rotates it, [param ao] adds ambient occlusion, [param y_max] clips below that
## y, [param tex] adds texture noise.
func _hm_ellipse(img: Image, c: Vector2, rx: float, ry: float, mat: Array[Color], rot: float = 0.0, ao: float = 0.0, y_max: float = 9999.0, tex: float = 0.0) -> void:
	# Texel-space centre, radii and rotation of the ellipsoid
	var s: float = float(_ss * _sk)
	var cx: float = (c.x - _ox) * s
	var cy: float = (c.y - _oy) * s
	var rxs: float = maxf(0.4, rx * s)
	var rys: float = maxf(0.4, ry * s)
	var cs: float = cos(rot)
	var sn: float = sin(rot)
	var ext: int = int(ceil(maxf(rxs, rys))) + 1
	var wi: int = img.get_width()
	var he: int = img.get_height()
	var y_lim: int = mini(he, int((minf(y_max, 9000.0) - _oy) * s))
	# Per texel: normal of the ellipsoid, brightness from _hm_lum, color from the material ramp
	for py in range(maxi(0, int(cy) - ext), mini(y_lim, int(cy) + ext + 1)):
		for px in range(maxi(0, int(cx) - ext), mini(wi, int(cx) + ext + 1)):
			var dx: float = float(px) + 0.5 - cx
			var dy: float = float(py) + 0.5 - cy
			var u: float = (dx * cs + dy * sn) / rxs
			var v: float = (-dx * sn + dy * cs) / rys
			var d2: float = u * u + v * v
			if d2 > 1.0:
				continue
			var nz: float = sqrt(1.0 - d2)
			var nx: float = u * cs - v * sn
			var ny: float = u * sn + v * cs
			var l: float = _hm_lum(nx, ny, nz)
			if ao > 0.0:
				l -= ao * clampf(ny * 0.5 + 0.5, 0.0, 1.0)
			if tex > 0.0:
				l += (_hash2d(px, py, 3) - 0.5) * tex
			img.set_pixel(px, py, _hm_ramp(mat, clampf(l, 0.0, 1.0)))

## Draws a shaded capsule (tapered cylinder) from [param p1] to [param p2] with radii [param r1],
## [param r2] in material [param mat]; [param ao0] darkens the start end.
func _hm_capsule(img: Image, p1: Vector2, p2: Vector2, r1: float, r2: float, mat: Array[Color], ao0: float = 0.0) -> void:
	# Both ends and radii in texels
	var s: float = float(_ss * _sk)
	var off0 := Vector2(_ox, _oy)
	var a: Vector2 = (p1 - off0) * s
	var b: Vector2 = (p2 - off0) * s
	var ra: float = maxf(0.4, r1 * s)
	var rb: float = maxf(0.4, r2 * s)
	var ab: Vector2 = b - a
	var len2: float = maxf(0.0001, ab.length_squared())
	var ext: int = int(ceil(maxf(ra, rb))) + 1
	var x0: int = maxi(0, int(minf(a.x, b.x)) - ext)
	var x1: int = mini(img.get_width(), int(maxf(a.x, b.x)) + ext + 1)
	var y0: int = maxi(0, int(minf(a.y, b.y)) - ext)
	var y1: int = mini(img.get_height(), int(maxf(a.y, b.y)) + ext + 1)
	# Per texel: nearest point on the segment, radius there, shading from the surface normal
	for py in range(y0, y1):
		for px in range(x0, x1):
			var p := Vector2(float(px) + 0.5, float(py) + 0.5)
			var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
			var rad: float = lerpf(ra, rb, t)
			var off: Vector2 = p - (a + ab * t)
			if off.length() > rad:
				continue
			var n2: Vector2 = off / rad
			var nz: float = sqrt(maxf(0.0, 1.0 - n2.length_squared()))
			var l: float = _hm_lum(n2.x, n2.y, nz)
			if ao0 > 0.0:
				l -= ao0 * (1.0 - t)
			img.set_pixel(px, py, _hm_ramp(mat, clampf(l, 0.0, 1.0)))

## Reads value [param idx] of the profile key row at height [param y] (linear interpolation between
## neighbouring [param keys] rows).
func _hm_key(keys: Array, y: float, idx: int) -> float:
	var n: int = keys.size()
	if y <= float(keys[0][0]):
		return float(keys[0][idx])
	if y >= float(keys[n - 1][0]):
		return float(keys[n - 1][idx])
	var i: int = 0
	while i < n - 2 and y > float(keys[i + 1][0]):
		i += 1
	var y0: float = float(keys[i][0])
	var y1: float = float(keys[i + 1][0])
	var t: float = (y - y0) / maxf(0.0001, y1 - y0)
	var p0: float = float(keys[maxi(i - 1, 0)][idx])
	var p1: float = float(keys[i][idx])
	var p2: float = float(keys[i + 1][idx])
	var p3: float = float(keys[mini(i + 2, n - 1)][idx])
	return cubic_interpolate(p1, p2, p0, p3, t)

## Returns a copy of the profile rows [param keys] shifted down by [param dy].
func _hm_keys_dy(keys: Array, dy: float) -> Array:
	var out: Array = []
	for k in keys:
		out.append([float(k[0]) + dy, float(k[1]), float(k[2]), float(k[3])])
	return out

## Draws a body of revolution (torso, skirt, neck) from the profile rows [param keys] around the axis
## [param cx] with yaw [param psi]; the options in [param o] set outline, texture and clipping.
func _hm_lathe(img: Image, keys: Array, cx: float, psi: float, mat: Array[Color], o: Dictionary = {}) -> void:
	# Read the options: lean, clip range, folds, texture, occlusion, ragged or wavy hem, sway
	var s: float = float(_ss * _sk)
	var pc: float = absf(cos(psi))
	var ps: float = sin(psi)
	var lean: float = float(o.get("lean", 0.0))
	var clip0: float = float(o.get("clip0", -9999.0))
	var clip1: float = float(o.get("clip1", 9999.0))
	var fold_amp: float = float(o.get("fold_amp", 0.0))
	var fold_freq: float = float(o.get("fold_freq", 3.0))
	var fold_ph: float = float(o.get("fold_ph", 0.0))
	var tex: float = float(o.get("tex", 0.0))
	var ao: float = float(o.get("ao", 0.0))
	var jag: float = float(o.get("jag", 0.0))
	var hem_wave: float = float(o.get("hem_wave", 0.0))
	var hem_ph: float = float(o.get("hem_ph", 0.0))
	var sway: float = float(o.get("sway", 0.0))
	var w_add: float = float(o.get("w_add", 0.0))
	# Vertical extent of the body of revolution (first and last profile row, limited by clip)
	var y_top: float = float(keys[0][0])
	var y_full: float = float(keys[keys.size() - 1][0])
	var y_start: float = maxf(y_top, clip0)
	var y_end: float = minf(y_full, clip1)
	var wi: int = img.get_width()
	var he: int = img.get_height()
	# One pixel row at a time: half width and depth from the profile, shifted by lean and sway
	for py in range(maxi(0, int((y_start - _oy) * s)), mini(he, int((y_end - _oy) * s) + 1)):
		var y: float = (float(py) + 0.5) / s + _oy
		var hw: float = _hm_key(keys, y, 1) + w_add
		var dp: float = _hm_key(keys, y, 2) + w_add * 0.6
		var fw: float = _hm_key(keys, y, 3)
		var ew: float = maxf(0.3, sqrt(hw * hw * pc * pc + dp * dp * ps * ps))
		var lt: float = clampf((LEAN_Y1 - y) / (LEAN_Y1 - LEAN_Y0), 0.0, 1.0)
		var sw_t: float = clampf((y - SWAY_Y0) / maxf(0.5, y_full - SWAY_Y0), 0.0, 1.0)
		var cxu: float = cx + fw * ps + lean * lt + sway * sw_t * sw_t
		var px0: int = maxi(0, int((cxu - ew - _ox) * s))
		var px1: int = mini(wi, int((cxu + ew - _ox) * s) + 1)
		for px in range(px0, px1):
			var xu: float = (float(px) + 0.5) / s + _ox
			var v: float = (xu - cxu) / ew
			if absf(v) > 1.0:
				continue
			# Cut a wavy or ragged hem (skirts, pelts)
			if hem_wave > 0.0 or jag > 0.0:
				var cut: float = 0.0
				if hem_wave > 0.0:
					cut += hem_wave * (0.5 + 0.5 * sin(v * 4.0 + hem_ph))
				if jag > 0.0:
					cut += jag * absf(fposmod((xu - cxu) / 2.4 + 0.25, 1.0) - 0.5) * 2.0
				if y > y_full - cut:
					continue
			# Cylinder normal, then folds, occlusion and texture noise modulate the brightness
			var nz: float = sqrt(maxf(0.0, 1.0 - v * v))
			var l: float = _hm_lum(v, 0.0, nz)
			if fold_amp > 0.0:
				l += fold_amp * sin(v * fold_freq * PI + y * 0.28 + fold_ph)
			if ao > 0.0:
				l -= ao * clampf((y - y_top) / maxf(1.0, y_full - y_top), 0.0, 1.0)
			if tex > 0.0:
				l += (_hash2d(px, py, 5) - 0.5) * tex
			img.set_pixel(px, py, _hm_ramp(mat, clampf(l, 0.0, 1.0)))

## One curved hair strand from [param a] via [param b] to [param c]; _hair_wave adds waviness (wavy/curly hair).
func _hm_strand(img: Image, a: Vector2, b: Vector2, c: Vector2, w0: float, w1: float, mat: Array[Color]) -> void:
	var n: int = 10
	var prev: Vector2 = a
	var dirv: Vector2 = c - a
	var perp: Vector2 = Vector2(-dirv.y, dirv.x).normalized()
	var pts: Array[Vector2] = [a]
	for i in range(1, n + 1):
		var t: float = float(i) / float(n)
		var omt: float = 1.0 - t
		var p: Vector2 = omt * omt * a + 2.0 * omt * t * b + t * t * c
		if _hair_wave > 0.0:
			p += perp * sin(t * 11.0 + a.x) * _hair_wave * 0.6 * sin(t * PI)
		_hm_capsule(img, prev, p, lerpf(w0, w1, float(i - 1) / float(n)), lerpf(w0, w1, t), mat)
		prev = p
		pts.append(p)
	if _detail and w0 >= HM_HELAI_MIN_W:
		# portrait: a dark clump line and a light strand line running along the lock
		var dk: Array[Color] = _hm_flat(mat[0].lerp(mat[1], 0.25))
		var lt: Array[Color] = _hm_flat(mat[1].lerp(mat[2], 0.6))
		for j in range(2, n - 1):
			var wj: float = lerpf(w0, w1, float(j) / float(n))
			_hm_capsule(img, pts[j - 1] + perp * wj * 0.3, pts[j] + perp * wj * 0.3, 0.07, 0.07, dk)
			_hm_capsule(img, pts[j - 1] - perp * wj * 0.35, pts[j] - perp * wj * 0.35, 0.06, 0.06, lt)

## Scatters [param count] spots or stripes (pelt pattern) along a line from [param a] to [param b] in
## [param col]; [param seed_v] keeps it repeatable.
func _hm_totol(img: Image, a: Vector2, b: Vector2, spread: float, count: int, col: Color, seed_v: int, stripe: bool) -> void:
	var dirv: Vector2 = b - a
	var len_v: float = maxf(0.01, dirv.length())
	var perp := Vector2(-dirv.y, dirv.x) / len_v
	for i in range(count):
		var t: float = _hash2d(i, 1, seed_v)
		var off: float = (_hash2d(i, 2, seed_v) - 0.5) * spread
		var p: Vector2 = a.lerp(b, t) + perp * off
		var sz: float = _hash2d(i, 3, seed_v)
		if stripe:
			_hm_ellipse(img, p, 1.2 + sz * 0.6, 0.32, _hm_flat(col), 0.6 + _hash2d(i, 4, seed_v) * 0.5)
		else:
			_hm_ellipse(img, p, 0.55 + sz * 0.5, 0.45 + sz * 0.3, _hm_flat(col), _hash2d(i, 4, seed_v) * 3.0)

# ==============================================================================
# SKELETON (legs, arms, body profile keys)
# ==============================================================================
## Solves one leg with two-bone IK: hip to a foot at x [param xl] with swing [param sw] and lift
## [param lift]; returns hip, knee, ankle and foot points in projected space.
func _hm_kaki(xl: float, sw: float, lift: float, bob: float, cx: float, pc: float, ps: float) -> Dictionary:
	# Two-bone IK: hip to foot target, knee found from thigh and calf lengths
	var hip_y: float = Y_PINGGUL + bob
	var dz: float = sw * 5.6
	var foot_y: float = Y_PERGELANGAN - lift * 3.6
	var dy: float = foot_y - hip_y
	var d: float = maxf(0.001, sqrt(dz * dz + dy * dy))
	var dd: float = minf(d, PANJANG_PAHA + PANJANG_BETIS - 0.05)
	var dir := Vector2(dz, dy) / d
	var a: float = (PANJANG_PAHA * PANJANG_PAHA - PANJANG_BETIS * PANJANG_BETIS + dd * dd) / (2.0 * dd)
	var hh: float = sqrt(maxf(0.0, PANJANG_PAHA * PANJANG_PAHA - a * a))
	var perp := Vector2(dir.y, -dir.x)
	if perp.x < 0.0:
		perp = -perp
	var knee: Vector2 = Vector2(0.0, hip_y) + dir * a + perp * hh
	var ank: Vector2 = Vector2(0.0, hip_y) + dir * dd
	var heel_up: float = 1.6 * maxf(0.0, -sw)
	var out: Dictionary = {}
	# Pull knee and ankle toward the centre line for a natural stance, then project
	var xk: float = xl * HM_LUTUT_KE_DALAM
	var xa: float = xl * HM_MATAKAKI_KE_DALAM
	out["hip"] = _hm_proj(xl, hip_y, 0.0, cx, pc, ps)
	out["knee"] = _hm_proj(xk, knee.y, knee.x, cx, pc, ps)
	out["ankle"] = _hm_proj(xa, ank.y, ank.x, cx, pc, ps)
	out["heel"] = _hm_proj(xa, ank.y + 1.5 - heel_up, ank.x - 1.5, cx, pc, ps)
	out["toe"] = _hm_proj(xa * 1.12, ank.y + 1.5, ank.x + 3.6, cx, pc, ps)
	return out

## Solves one arm (shoulder, elbow, hand) for swing [param swing] and [param mode] (0 relaxed, 1
## raised for the action, 2 other-hand action); returns the points in projected space.
func _hm_lengan(xs: float, swing: float, mode: int, l1: float, l2: float, y_sh: float, cxs: float, pc: float, ps: float) -> Dictionary:
	# Upper arm and forearm angles from the swing; modes 1 and 2 override them for actions
	var out_s: float = signf(xs)
	var th1: float = swing * 0.40
	var th2: float = th1 + 0.12 + 0.28 * maxf(0.0, swing)
	var spread: float = 0.9
	var hand_in: float = 1.3
	if mode == 1:
		th1 = 2.25
		th2 = 1.75
		spread = 0.4
		hand_in = 0.2
	elif mode == 2:
		th1 = 0.95
		th2 = 1.55
		spread = 0.4
		hand_in = -1.4
	# Elbow and hand positions from the two segment lengths, then projected
	var ez: float = sin(th1) * l1
	var ey: float = y_sh + cos(th1) * l1
	var hz: float = ez + sin(th2) * l2
	var hy: float = ey + cos(th2) * l2
	var d: Dictionary = {}
	d["sh"] = _hm_proj(xs, y_sh, 0.0, cxs, pc, ps)
	d["el"] = _hm_proj(xs + out_s * spread, ey, ez, cxs, pc, ps)
	d["ha"] = _hm_proj(xs + out_s * hand_in, hy, hz, cxs, pc, ps)
	return d

## Returns the torso profile rows (y, half width, depth) for a male or female body, with the walk bob
## applied.
func _hm_keys_tubuh(female: bool, bob: float) -> Array:
	var sh: float = 5.7 if female else 7.0
	var wa: float = 3.9 if female else 5.1
	var hp: float = 6.0 if female else 5.4
	var k: Array = [
		[17.4, 2.0, 2.0, 0.0],
		[19.0, 4.4, 2.5, 0.0],
		[20.7, sh, 3.0, 0.0],
		[23.6, sh * 0.92, 3.5 if female else 3.6, 0.9 if female else 0.3],
		[27.0, sh * 0.80, 3.2, 0.3 if female else 0.15],
		[30.2, wa, 2.8 if female else 3.0, 0.0],
		[33.2, hp, 3.2, -0.4],
		[36.4, hp * 1.02, 3.5 if female else 3.3, -0.7 if female else -0.4]
	]
	return _hm_keys_dy(k, bob)

## Returns the profile rows of a skirt or robe that continues the body profile [param body] down to
## [param y_hem], with flare and gait sway.
func _hm_keys_rok(body: Array, bob: float, y_hem: float, flare_hw: float, flare_d: float, pad: float, gait: float) -> Array:
	var out: Array = []
	for k in body:
		out.append([float(k[0]), float(k[1]) + pad, float(k[2]) + pad * 0.8, float(k[3])])
	var last: Array = body[body.size() - 1]
	var y0: float = float(last[0])
	var hw0: float = float(last[1]) + pad
	var d0: float = float(last[2]) + pad * 0.8
	var hem: float = y_hem + bob
	for i in range(1, 4):
		var t: float = float(i) / 3.0
		var e: float = pow(t, 1.35)
		out.append([lerpf(y0, hem, t), hw0 + flare_hw * e + gait * 0.8 * e, d0 + flare_d * e + gait * 2.2 * e, lerpf(float(last[3]), 0.0, t)])
	return out

# ==============================================================================
# MAIN RENDER
# ==============================================================================
## Renders one humanoid frame at output scale [param skala] and crop [param crop] (48x64 units).
## Order: cape, back hair, far arm, legs, neck, torso, near arm, held item, face, front hair,
## headwear; then downsample, outline and ground shadow. Returns the ImageTexture.
func _hm_render(arah: String, pose: Dictionary, era_in: int, tampilan: Dictionary, female: bool, chief: bool, skala: int, crop: Rect2i, held: String = "", ekspresi: String = "netral") -> ImageTexture:
	var era: int = clampi(era_in, 0, 3)
	_sk = maxi(1, skala)
	_ss = SS_DEFAULT
	_detail = _sk >= 3
	_ox = float(crop.position.x)
	_oy = float(crop.position.y)
	var full: bool = (crop.size == Vector2i(KW, KH))
	var ow: int = crop.size.x * _sk
	var oh: int = crop.size.y * _sk
	var img: Image = Image.create_empty(ow * _ss, oh * _ss, false, Image.FORMAT_RGBA8)

	# Body yaw for this direction; cos/sin project the 3D rig onto the sprite
	var psi: float = _hm_psi(arah)
	var pc: float = cos(psi)
	var ps: float = sin(psi)
	var cx: float = 24.0
	var walk: float = float(pose["walk"])
	var bob: float = float(pose["bob"])
	var sa: float = float(pose["sa"])
	var sb: float = float(pose["sb"])
	var aksi: bool = bool(pose["aksi"])

	# Body proportions, lean and gait for this gender, direction and pose
	var sh_hw: float = 5.7 if female else 7.0
	var leg_x: float = 2.8 if female else 2.6
	var lean: float = ps * 0.7 * walk + pc * 0.35 * sa * walk
	var gaya: int = int(tampilan.get("gaya", 0)) % 5
	var gait: float = absf(sa) * walk
	var fitur: int = clampi(int(tampilan.get("fitur", 0)), 0, 5)
	# Face group (fitur) and hair texture, -> _hm_param_fitur
	var gf: Dictionary = _hm_param_fitur(fitur)
	var tekstur: int = clampi(int(tampilan.get("tekstur", int(gf["hair_tex"]))), 0, 3)
	_hair_wave = [0.0, 0.5, 0.9, 1.1][tekstur]

	# Colors for this appearance and era, -> _hm_palet
	var pal: Dictionary = _hm_palet(tampilan, era, female, chief)
	# Context dictionary c: everything the part drawers (_hm_torso, _hm_wajah, ...) share
	var c: Dictionary = {
		"era": era, "female": female, "chief": chief, "gaya": gaya,
		"psi": psi, "pc": pc, "ps": ps, "cx": cx, "lean": lean, "bob": bob,
		"walk": walk, "sa": sa, "sb": sb, "gait": gait, "sh_hw": sh_hw,
		"body": _hm_keys_tubuh(female, bob), "cxh": cx + lean, "yh": 11.0 + bob,
		"wajah": clampi(int(tampilan.get("wajah", 0)), 0, 3), "fitur": fitur, "tekstur": tekstur, "expr": ekspresi,
		"sway_hair": -ps * 1.2 * walk + pc * 0.5 * sa * walk,
		"sleeve": ([0.0, 0.45, 0.8, 1.0][era] if female else [0.0, 0.55, 0.6, 1.0][era])
	}
	for k in pal.keys():
		c[k] = pal[k]
	c["era_real"] = era_in
	c["kerja"] = str(tampilan.get("kerja", ""))
	if c["kerja"] != "":
		_hm_kerja_palet(c)

	# Legs and arms solved with IK for this pose
	var legs: Array = [
		_hm_kaki(-leg_x, sa, float(pose["la"]), bob, cx, pc, ps),
		_hm_kaki(leg_x, sb, float(pose["lb"]), bob, cx, pc, ps)
	]
	var main_is_a: bool = ps > 0.3
	var mode_a: int = 0
	var mode_b: int = 0
	if aksi:
		mode_a = 1 if main_is_a else 2
		mode_b = 2 if main_is_a else 1
	var l1: float = 7.6 if female else 8.4
	var l2: float = 7.2 if female else 7.8
	var y_sh: float = 21.0 + bob
	var arm_x: float = sh_hw - 1.0
	var arms: Array = [
		_hm_lengan(-arm_x, float(pose["aa"]), mode_a, l1, l2, y_sh, cx + lean, pc, ps),
		_hm_lengan(arm_x, float(pose["ab"]), mode_b, l1, l2, y_sh, cx + lean, pc, ps)
	]

	# Draw order depends on facing: far limbs first, near limbs after the torso; cape and hair go behind or in front
	var near_a: bool = ps >= 0.0
	var far_idx: int = 1 if near_a else 0
	var near_idx: int = 0 if near_a else 1
	var back_facing: bool = pc < -0.2
	var has_cape: bool = chief and era >= 2
	var split_arms: bool = absf(ps) > 0.35

	if has_cape and not back_facing:
		_hm_jubah(img, c)
	if not back_facing:
		_hm_rambut_belakang(img, c)
	if split_arms:
		_hm_gambar_lengan(img, arms[far_idx], c)
	if full:
		_hm_gambar_kaki(img, legs[far_idx], c)
		_hm_gambar_kaki(img, legs[near_idx], c)
	_hm_leher(img, c)
	_hm_torso(img, c)
	if split_arms:
		_hm_gambar_lengan(img, arms[near_idx], c)
	else:
		_hm_gambar_lengan(img, arms[0], c)
		_hm_gambar_lengan(img, arms[1], c)
	_hm_gambar_item(img, held, arms[0 if main_is_a else 1], c, aksi)
	if back_facing:
		if has_cape:
			_hm_jubah(img, c)
		_hm_rambut_belakang(img, c)
	_hm_wajah(img, c)
	_hm_rambut_depan(img, c)
	if c["kerja"] != "":
		_hm_topi(img, c)

	# Downsample the supersampled image, then outline it (soft outline at portrait scale)
	var out: Image = _hm_turunkan(img, ow, oh)
	if _detail:
		_hm_garis_lembut(out)
	else:
		_apply_selout(out, 0.0, 0.0)
	if full:
		# Ground shadow only for a full figure
		var sh_w: float = 9.5 + (3.0 if (female and era > 0) else 0.0)
		var skf: float = float(_sk)
		_bayangan_tanah(out, (cx + 0.8) * skf, 59.6 * skf, sh_w * skf, 2.4 * skf)
	_ox = 0.0
	_oy = 0.0
	return ImageTexture.create_from_image(out)

## Averages the supersampled image [param src] down to [param ow] x [param oh] pixels, keeping only
## pixels that are mostly covered so the silhouette stays crisp.
func _hm_turunkan(src: Image, ow: int, oh: int) -> Image:
	var out: Image = Image.create_empty(ow, oh, false, Image.FORMAT_RGBA8)
	var need: int = (_ss * _ss + 1) / 2
	for y in range(oh):
		for x in range(ow):
			var cnt: int = 0
			var rr: float = 0.0
			var gg: float = 0.0
			var bb: float = 0.0
			for dy in range(_ss):
				for dx in range(_ss):
					var px: Color = src.get_pixel(x * _ss + dx, y * _ss + dy)
					if px.a > 0.5:
						cnt += 1
						rr += px.r
						gg += px.g
						bb += px.b
			if cnt >= need:
				var inv: float = 1.0 / float(cnt)
				out.set_pixel(x, y, Color(rr * inv, gg * inv, bb * inv, 1.0))
	return out

# ==============================================================================
# BODY PARTS AND CLOTHING
# ==============================================================================
## Draws the neck (with a jaw shadow at portrait scale).
func _hm_leher(img: Image, c: Dictionary) -> void:
	var female: bool = c["female"]
	var skin: Array[Color] = c["skin"]
	var cxh: float = c["cxh"]
	var cx: float = c["cx"]
	var bob: float = c["bob"]
	var lean: float = c["lean"]
	var r: float = 1.5 if female else 1.9
	_hm_capsule(img, Vector2(cxh, 15.5 + bob), Vector2(cx + lean * 0.6, 19.6 + bob), r, r * 1.2, skin, 0.35)

## Draws the torso from the body profile (with the collar at portrait scale).
func _hm_torso(img: Image, c: Dictionary) -> void:
	# Read the shared context (c): era, gender, yaw, body profile, skin
	var era: int = c["era"]
	var female: bool = c["female"]
	var psi: float = c["psi"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var cx: float = c["cx"]
	var bob: float = c["bob"]
	var lean: float = c["lean"]
	var skin: Array[Color] = c["skin"]
	# Bare torso from the body profile
	_hm_lathe(img, c["body"], cx, psi, skin, {"lean": lean, "tex": 0.02})
	if _detail and pc > 0.3:
		_hm_tulang_selangka(img, c)
	if era == 0 and not female and pc > 0.3:
		for sd in [-1.0, 1.0]:
			var pp: Vector2 = _hm_proj(float(sd) * 2.5, 23.8 + bob, 2.6, cx + lean * 0.8, pc, ps)
			_hm_ellipse(img, pp, 2.5, 2.0, skin, 0.0, 0.25)
		for i in range(3):
			var ay: float = 27.0 + float(i) * 1.8 + bob
			var a1: Vector2 = _hm_proj(-1.3, ay, 2.8, cx + lean * 0.4, pc, ps)
			var a2: Vector2 = _hm_proj(1.3, ay, 2.8, cx + lean * 0.4, pc, ps)
			_hm_capsule(img, a1, a2, 0.22, 0.22, _hm_flat(skin[0]))
	# -> _hm_pakaian: clothes over the torso
	_hm_pakaian(img, c)
	if _detail and pc > 0.3:
		# jaw shadow cast on the neck (the face, drawn later, covers its top half)
		_hm_tint(img, Vector2(float(c["cxh"]) + 0.3, float(c["yh"]) + 6.6), 2.3, 1.2, skin[0], HM_AO_LEHER)

## Draws the clothes by era, gender and race outfit: tunic, dress, straps, trim and robes.
func _hm_pakaian(img: Image, c: Dictionary) -> void:
	# Read the shared context (c): colors, body profile and pose values
	var era: int = c["era"]
	var female: bool = c["female"]
	var chief: bool = c["chief"]
	var psi: float = c["psi"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var cx: float = c["cx"]
	var lean: float = c["lean"]
	var bob: float = c["bob"]
	var gait: float = c["gait"]
	var sh_hw: float = c["sh_hw"]
	var body: Array = c["body"]
	var skin: Array[Color] = c["skin"]
	var cloth: Array[Color] = c["cloth"]
	var cloth2: Array[Color] = c["cloth2"]
	var trim: Array[Color] = c["trim"]
	var leather: Array[Color] = c["leather"]
	var rope: Array[Color] = c["rope"]
	var bone: Array[Color] = c["bone"]
	var b_idx: int = c["baju"]
	var walk: float = c["walk"]
	var sway: float = -ps * 1.0 * walk + pc * 0.6 * float(c["sa"]) * walk
	var base_o: Dictionary = {"lean": lean, "sway": sway, "fold_amp": 0.10, "fold_freq": 2.6, "tex": 0.05, "ao": 0.10}

	# Era 0: fur or pelt wrap (male skirt and shoulder sash, female strapped dress with bone necklace)
	if era == 0:
		var fur_hi: Array[Color] = _hm_mat(cloth[1], cloth[2], cloth[2].lightened(0.25))
		var stripe: bool = b_idx == 1
		if not female:
			var keys0: Array = _hm_keys_rok(body, bob, 41.8, 1.0, 0.8, 0.5, gait)
			_hm_lathe(img, keys0, cx, psi, cloth, _hm_merge(base_o, {"clip0": 32.4 + bob, "jag": 1.9, "tex": 0.22, "fold_amp": 0.06}))
			if b_idx != 3:
				_hm_totol(img, _hm_proj(0.0, 34.5 + bob, 1.6, cx, pc, ps), _hm_proj(0.0, 40.0 + bob, 1.8, cx + sway * 0.6, pc, ps), 6.0, 5, cloth[0], 31, stripe)
			_hm_lathe(img, keys0, cx, psi, rope, _hm_merge(base_o, {"clip0": 32.4 + bob, "clip1": 33.8 + bob, "w_add": 0.12, "fold_amp": 0.0, "tex": 0.1}))
			var pa: Vector2 = _hm_proj(sh_hw * 0.60, 20.8 + bob, 0.6, cx + lean, pc, ps)
			var pb: Vector2 = _hm_proj(-sh_hw * 0.40, 32.6 + bob, 1.6, cx, pc, ps)
			_hm_capsule(img, pa, pb, 2.0, 2.5, cloth, 0.1)
			if b_idx != 3:
				_hm_totol(img, pa, pb, 2.2, 5, cloth[0], 17, stripe)
			for i in range(5):
				var tt: float = float(i) / 4.0
				var pp: Vector2 = pa.lerp(pb, tt)
				var perp: Vector2 = Vector2(-(pb - pa).y, (pb - pa).x).normalized()
				_hm_ellipse(img, pp + perp * 2.1, 0.9, 0.7, fur_hi, 0.0, 0.1)
		else:
			var keys0f: Array = _hm_keys_rok(body, bob, 41.0, 1.6, 1.3, 0.5, gait)
			var s1: Vector2 = _hm_proj(sh_hw * 0.55, 20.8 + bob, 0.0, cx + lean, pc, ps)
			var s2: Vector2 = _hm_proj(1.8, 23.8 + bob, 1.4, cx + lean * 0.8, pc, ps)
			if _detail:
				# portrait: the strap tucks under the dress top instead of ending in a round blob on the chest
				_hm_capsule(img, s1, s2, 1.3, 1.3, cloth)
			_hm_lathe(img, keys0f, cx, psi, cloth, _hm_merge(base_o, {"clip0": 22.9 + bob, "jag": 2.0, "tex": 0.22, "fold_amp": 0.07}))
			_hm_lathe(img, keys0f, cx, psi, fur_hi, _hm_merge(base_o, {"clip0": 22.9 + bob, "clip1": 24.4 + bob, "w_add": 0.15, "fold_amp": 0.0, "tex": 0.2}))
			if b_idx != 3:
				_hm_totol(img, _hm_proj(0.0, 27.0 + bob, 3.0, cx + lean * 0.3, pc, ps), _hm_proj(0.0, 39.0 + bob, 3.0, cx + sway * 0.6, pc, ps), 7.0, 6, cloth[0], 41, stripe)
			if not _detail:
				_hm_capsule(img, s1, s2, 1.3, 1.3, cloth)
			if pc > -0.2:
				for i in range(7):
					var th: float = deg_to_rad(-65.0 + float(i) * (130.0 / 6.0))
					var np: Vector2 = _hm_proj(3.3 * sin(th), 19.8 + bob + (1.0 - cos(th)) * 1.9, 2.3 * cos(th), cx + lean * 0.4, pc, ps)
					_hm_ellipse(img, np, 0.6, 0.85, bone)
	else:
		# Era 1..3: cloth garment with a hem length and flare chosen by gender and era
		var hem: float = 0.0
		var fh: float = 0.0
		var fd: float = 0.0
		if female:
			hem = [0.0, 49.0, 52.6, 55.0][era]
			fh = [0.0, 3.0, 3.8, 5.0][era]
			fd = [0.0, 2.2, 3.0, 3.8][era]
		else:
			hem = [0.0, 43.5, 45.0, 46.8][era]
			fh = [0.0, 1.0, 1.4, 1.8][era]
			fd = [0.0, 0.8, 1.1, 1.4][era]
		var kerja: String = c.get("kerja", "")
		if kerja == "pedagang" or kerja == "cendekiawan":
			# a robe to the ankles
			hem = 55.5
			fh = 4.0 if not female else 5.0
			fd = 3.2 if not female else 3.8
		elif kerja == "prajurit":
			hem = 44.0
			fh = 1.2
			fd = 1.0
		# Build and draw the garment body (the female era 3 dress gets a second tone on top)
		var keys: Array = _hm_keys_rok(body, bob, hem, fh, fd, 0.55, gait)
		var wave: float = 0.7 if female else 0.0
		var o_main: Dictionary = _hm_merge(base_o, {"clip0": 18.9 + bob, "hem_wave": wave, "hem_ph": ps * 2.0})
		if female and era == 3:
			_hm_lathe(img, keys, cx, psi, cloth, _hm_merge(o_main, {"clip0": 29.0 + bob}))
			_hm_lathe(img, keys, cx, psi, cloth2, _hm_merge(base_o, {"clip0": 18.9 + bob, "clip1": 30.0 + bob, "fold_amp": 0.05}))
		else:
			_hm_lathe(img, keys, cx, psi, cloth, o_main)

		# Belt: rope in era 1, leather or trim later
		var wy0: float = 29.6 + bob
		var wy1: float = 31.0 + bob
		var belt_o: Dictionary = _hm_merge(base_o, {"clip0": wy0, "clip1": wy1, "w_add": 0.12, "fold_amp": 0.0, "tex": 0.08})
		if era == 1:
			_hm_lathe(img, keys, cx, psi, rope, belt_o)
		elif era == 2:
			if female:
				_hm_lathe(img, keys, cx, psi, trim, _hm_merge(belt_o, {"clip0": 29.0 + bob, "clip1": 31.6 + bob}))
			else:
				_hm_lathe(img, keys, cx, psi, leather, belt_o)
		else:
			_hm_lathe(img, keys, cx, psi, trim if female else leather, belt_o)
		if (not female) and era >= 2 and pc > 0.25:
			_hm_ellipse(img, Vector2(cx + lean * 0.45, 30.3 + bob), 1.4, 1.0, trim)

		# Hem trim from era 2, a second trim line from era 3
		if era >= 2:
			_hm_lathe(img, keys, cx, psi, trim, _hm_merge(o_main, {"clip0": hem + bob - 2.0, "w_add": 0.1, "fold_amp": 0.02, "tex": 0.02}))
		if era >= 3:
			_hm_lathe(img, keys, cx, psi, trim, _hm_merge(o_main, {"clip0": hem + bob - 4.0, "clip1": hem + bob - 3.3, "w_add": 0.1, "fold_amp": 0.0, "tex": 0.02}))

		# Neckline and collar trim (only when seen from the front or side)
		if pc > -0.1:
			var nx0: float = cx + lean * 0.35
			if era >= 2:
				_hm_ellipse(img, Vector2(nx0, 19.9 + bob), 3.0, 2.0, trim)
			_hm_ellipse(img, Vector2(nx0, 20.1 + bob), 2.3, 1.8 if female else 1.3, skin)
			if chief and era >= 2:
				_hm_ellipse(img, Vector2(nx0 + 3.2 * ps, 20.6 + bob), 1.0, 0.9, trim)

		# Shoulder pads of the late male outfit
		if era == 3 and not female and kerja == "":
			for sd in [-1.0, 1.0]:
				var mp: Vector2 = _hm_proj(float(sd) * sh_hw * 0.85, 21.0 + bob, 0.0, cx + lean, pc, ps)
				_hm_ellipse(img, mp, 3.3, 2.3, leather, 0.0, 0.1)
		# -> job clothes drawn over the garment
		_hm_kerja_badan(img, c, keys, base_o)

## Work clothes (tampilan["kerja"]): the colours of each job's outfit, from the Axial age on.
func _hm_kerja_palet(c: Dictionary) -> void:
	var kerja: String = c["kerja"]
	var late: bool = int(c["era_real"]) >= 6
	match kerja:
		"prajurit":
			c["cloth"] = _hm_mat(Color("#4a1020"), Color("#8f1f2c"), Color("#cc4a3e"))
			c["trim"] = _hm_mat(Color("#6b3d12"), Color("#c48a2c"), Color("#f4d06b"))
			c["armor"] = _hm_mat(Color("#2f3442"), Color("#7c8798"), Color("#d6dee8")) if late else _hm_mat(Color("#5a3212"), Color("#b5782c"), Color("#f2c66a"))
			c["sleeve"] = 0.3
		"pedagang":
			c["cloth"] = _hm_mat(Color("#103634"), Color("#1d6a64"), Color("#4fb0a0"))
			c["cloth2"] = _hm_mat(Color("#6b2c10"), Color("#c2621f"), Color("#f2a24a"))
			c["trim"] = _hm_mat(Color("#7a5214"), Color("#d6a330"), Color("#fbe27a"))
			c["sleeve"] = 1.0
		"cendekiawan":
			if late:
				c["cloth"] = _hm_mat(Color("#131838"), Color("#263568"), Color("#4c66a8"))
				c["trim"] = _hm_mat(Color("#5a1020"), Color("#a52a34"), Color("#e06a5a"))
			else:
				c["cloth"] = _hm_mat(Color("#8a7d68"), Color("#d9ccb0"), Color("#fbf4e0"))
				c["trim"] = _hm_mat(Color("#1d2f6a"), Color("#3557a8"), Color("#7aa0e0"))
			c["sleeve"] = 1.0
		"pemahat":
			c["cloth"] = _hm_mat(Color("#4a3a2c"), Color("#8a7254"), Color("#bea07a"))
			c["cloth2"] = _hm_mat(Color("#6a6460"), Color("#a8a29c"), Color("#dedad2"))
			c["sleeve"] = 0.35


## Work clothes over the body: a soldier's cuirass and leather strips, a merchant's sash and
## purse, a scholar's stole, a sculptor's leather apron.
func _hm_kerja_badan(img: Image, c: Dictionary, keys: Array, base_o: Dictionary) -> void:
	# Read the job and colors from the context
	var kerja: String = c.get("kerja", "")
	var bob: float = c["bob"]
	var psi: float = c["psi"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var cx: float = c["cx"]
	var lean: float = c["lean"]
	var leather: Array[Color] = c["leather"]
	var trim: Array[Color] = c["trim"]
	# One outfit per job: soldier, merchant, scholar, sculptor
	match kerja:
		"prajurit":
			var armor: Array[Color] = c["armor"]
			_hm_lathe(img, keys, cx, psi, leather, _hm_merge(base_o, {"clip0": 30.0 + bob, "clip1": 38.5 + bob, "w_add": 0.3, "fold_amp": 0.0, "tex": 0.1}))
			if pc > -0.2:
				for i in range(-3, 4):
					var a: Vector2 = _hm_proj(float(i) * 1.6, 31.0 + bob, 3.6 - absf(float(i)) * 0.35, cx + lean * 0.5, pc, ps)
					_hm_capsule(img, a, a + Vector2(0.0, 7.0), 0.18, 0.18, _hm_flat(leather[0]))
			_hm_lathe(img, c["body"], cx, psi, armor, {"lean": lean, "clip0": 19.6 + bob, "clip1": 30.6 + bob, "w_add": 0.45, "tex": 0.04, "ao": 0.12})
			_hm_lathe(img, keys, cx, psi, trim, _hm_merge(base_o, {"clip0": 29.6 + bob, "clip1": 31.0 + bob, "w_add": 0.5, "fold_amp": 0.0, "tex": 0.05}))
			if pc > 0.25:
				_hm_ellipse(img, Vector2(cx + lean * 0.4, 24.0 + bob), 1.2, 2.4, _hm_flat(armor[2]), 0.0, 0.0)
		"pedagang":
			var sash: Array[Color] = c["cloth2"]
			_hm_lathe(img, keys, cx, psi, sash, _hm_merge(base_o, {"clip0": 28.2 + bob, "clip1": 31.8 + bob, "w_add": 0.22, "fold_amp": 0.04, "tex": 0.06}))
			var side: float = 1.0 if ps >= 0.0 else -1.0
			var pp: Vector2 = _hm_proj(side * 5.4, 33.6 + bob, 1.6, cx + lean * 0.4, pc, ps)
			_hm_ellipse(img, pp, 1.9, 2.3, leather, 0.0, 0.1)
			_hm_ellipse(img, pp + Vector2(0.0, -1.6), 1.4, 0.6, trim)
		"cendekiawan":
			if pc > -0.1:
				for sd in [-1.0, 1.0]:
					var a2: Vector2 = _hm_proj(sd * 2.6, 20.6 + bob, 2.4, cx + lean, pc, ps)
					var b2: Vector2 = _hm_proj(sd * 2.8, 47.0 + bob, 4.2, cx, pc, ps)
					_hm_capsule(img, a2, b2, 0.75, 0.85, trim)
		"pemahat":
			if pc > -0.1:
				var a3: Vector2 = _hm_proj(0.0, 24.5 + bob, 3.4, cx + lean * 0.7, pc, ps)
				var b3: Vector2 = _hm_proj(0.0, 41.5 + bob, 4.4, cx, pc, ps)
				_hm_capsule(img, a3, b3, 3.3, 4.2, leather, 0.1)
				_hm_capsule(img, a3 + Vector2(-3.0, -2.6), a3 + Vector2(-1.0, 0.0), 0.25, 0.25, _hm_flat(leather[0]))
				_hm_capsule(img, a3 + Vector2(3.0, -2.6), a3 + Vector2(1.0, 0.0), 0.25, 0.25, _hm_flat(leather[0]))
				var dust: Array[Color] = c["cloth2"]
				for i in 5:
					_hm_ellipse(img, a3.lerp(b3, 0.3 + float(i) * 0.12) + Vector2(float(i % 3) - 1.0, 0.0), 0.5, 0.4, _hm_flat(dust[2]))


## Headwear of a job: a soldier's crested helmet, a merchant's turban, a late scholar's cap,
## a sculptor's head cloth. Drawn over the hair.
func _hm_topi(img: Image, c: Dictionary) -> void:
	# Head center and the cap anchor point for this direction
	var kerja: String = c["kerja"]
	var cxh: float = c["cxh"]
	var yh: float = c["yh"]
	var ps: float = c["ps"]
	var pc: float = c["pc"]
	var cap := Vector2(cxh - ps * 1.2, yh - 1.6)
	# One headwear per job
	match kerja:
		"prajurit":
			var armor: Array[Color] = c["armor"]
			var clip: float = (yh - 0.9) if pc > -0.15 else 9999.0
			_hm_ellipse(img, cap, 5.7, 5.9, armor, 0.0, 0.1, clip)
			_hm_ellipse(img, Vector2(cap.x, yh - 1.1), 5.9, 1.0, _hm_mat(armor[0], armor[1], armor[1]))
			if pc > 0.3:
				_hm_capsule(img, Vector2(cxh, yh - 1.0), Vector2(cxh, yh + 2.0), 0.45, 0.35, armor)
			var crest: Array[Color] = c["cloth"]
			for i in range(7):
				var a: float = deg_to_rad(-70.0 + float(i) * 23.0)
				var p: Vector2 = cap + Vector2(-ps * sin(a) * 5.2, -cos(a) * 6.2 - 1.4)
				_hm_ellipse(img, p, 1.3, 1.5, crest)
		"pedagang":
			var tur: Array[Color] = c["cloth2"]
			_hm_ellipse(img, cap + Vector2(0.0, -2.0), 5.9, 4.2, tur, 0.0, 0.1)
			for i in range(3):
				_hm_ellipse(img, cap + Vector2(0.0, -3.6 + float(i) * 1.5), 5.4 - float(i) * 0.3, 0.35, _hm_flat(tur[0]))
			if pc > 0.2:
				_hm_ellipse(img, cap + Vector2(0.0, -1.0), 0.9, 0.9, c["trim"])
		"cendekiawan":
			if int(c["era_real"]) >= 6:
				var capm: Array[Color] = c["cloth"]
				_hm_ellipse(img, cap + Vector2(0.0, -3.8), 5.8, 2.8, capm, 0.0, 0.1)
				_hm_capsule(img, cap + Vector2(3.6, -4.2), cap + Vector2(4.6, 1.0), 0.3, 0.3, c["trim"])
				_hm_ellipse(img, cap + Vector2(4.6, 1.4), 0.7, 0.9, c["trim"])
			else:
				# a laurel round the head
				for i in range(9):
					var a2: float = deg_to_rad(-80.0 + float(i) * 20.0)
					var p2: Vector2 = cap + Vector2(sin(a2) * 5.2, -cos(a2) * 1.6 + 0.6)
					_hm_ellipse(img, p2, 1.0, 0.6, _hm_mat(Color("#2f5a28"), Color("#4f8a36"), Color("#8fbf5a")), a2)
		"pemahat":
			var cl: Array[Color] = c["cloth2"]
			var clip2: float = (yh - 1.2) if pc > -0.15 else 9999.0
			_hm_ellipse(img, cap + Vector2(0.0, -0.4), 5.5, 5.4, cl, 0.0, 0.12, clip2)
			_hm_ellipse(img, cap + Vector2(-ps * 4.8, 1.4), 1.3, 1.1, cl)


## Draws the chief's cape behind the body (Axial age and later).
func _hm_jubah(img: Image, c: Dictionary) -> void:
	var bob: float = c["bob"]
	var ps: float = c["ps"]
	var walk: float = c["walk"]
	var cape: Array[Color] = c["cape"]
	var keys: Array = _hm_keys_dy([
		[19.6, 5.8, 1.8, -1.6],
		[26.0, 7.8, 2.4, -2.2],
		[36.0, 9.2, 2.8, -2.6],
		[47.0, 10.6, 3.2, -2.8]
	], bob)
	var o: Dictionary = {
		"lean": c["lean"], "fold_amp": 0.16, "fold_freq": 3.4, "tex": 0.05, "ao": 0.12,
		"hem_wave": 1.8, "hem_ph": ps * 2.0, "sway": -ps * walk * 1.8
	}
	_hm_lathe(img, keys, c["cx"], c["psi"], cape, o)

## Draws one leg (thigh, calf, foot or boot) from the IK result [param lg].
func _hm_gambar_kaki(img: Image, lg: Dictionary, c: Dictionary) -> void:
	# Read colors and the leg joints (hip, knee, ankle, heel, toe) from the IK result
	var era: int = c["era"]
	var female: bool = c["female"]
	var skin: Array[Color] = c["skin"]
	var boot: Array[Color] = c["boot"]
	var leather: Array[Color] = c["leather"]
	var trim: Array[Color] = c["trim"]
	var cloth: Array[Color] = c["cloth"]
	var hip: Vector2 = lg["hip"]
	var knee: Vector2 = lg["knee"]
	var ankle: Vector2 = lg["ankle"]
	var heel: Vector2 = lg["heel"]
	var toe: Vector2 = lg["toe"]
	var lr: Array = HM_KAKI_R[1 if female else 0]
	var r_th: float = lr[0]
	var r_kn: float = lr[1]
	var r_ca: float = lr[2]
	var r_an: float = lr[3]
	var mid: Vector2 = knee.lerp(ankle, 0.30)
	# Thigh, upper calf and lower calf
	_hm_capsule(img, hip, knee, r_th, r_kn, skin, 0.12)
	_hm_capsule(img, knee, mid, r_kn, r_ca, skin)
	_hm_capsule(img, mid, ankle, r_ca, r_an, skin)
	# Footwear by era: bare foot with an ankle wrap (0), leather-soled foot (1), boots (2 and 3, taller in era 3)
	if era == 0:
		_hm_capsule(img, heel, toe, 1.5, 1.15, skin)
		_hm_ellipse(img, ankle + Vector2(0.0, 0.6), r_an + 0.5, 0.9, cloth)
	elif era == 1:
		_hm_capsule(img, heel, toe, 1.5, 1.15, skin)
		_hm_capsule(img, heel + Vector2(0.0, 0.9), toe + Vector2(0.0, 0.9), 0.7, 0.6, leather)
		_hm_ellipse(img, ankle + Vector2(0.0, 0.5), r_an + 0.4, 0.7, leather)
	else:
		var frac: float = 0.24
		if era == 3:
			frac = 0.42 if female else 0.58
		var top: Vector2 = ankle.lerp(knee, frac)
		var rt: float = lerpf(r_an, r_ca, clampf(frac / 0.7, 0.0, 1.0)) + 0.5
		_hm_capsule(img, ankle, top, r_an + 0.7, rt, boot)
		_hm_capsule(img, heel, toe, 1.75, 1.35, boot)
		_hm_ellipse(img, top, rt + 0.15, 0.8, trim if era == 3 else leather)

## Draws one arm (sleeve, forearm, hand) from the arm solution [param am], with shoulder shading at
## portrait scale.
func _hm_gambar_lengan(img: Image, am: Dictionary, c: Dictionary) -> void:
	var era: int = c["era"]
	var female: bool = c["female"]
	var skin: Array[Color] = c["skin"]
	var cloth: Array[Color] = c["cloth"]
	var trim: Array[Color] = c["trim"]
	var sleeve: float = c["sleeve"]
	var el: Vector2 = am["el"]
	var ha: Vector2 = am["ha"]
	var sh: Vector2 = am["sh"]
	if _detail:
		sh += Vector2(0.0, HM_BAHU_TURUN)
	var ar: Array = HM_LENGAN_R[1 if female else 0]
	var r1: float = ar[0]
	var r2: float = ar[1]
	var rh: float = ar[2]

	# shoulder cap: only slightly wider than the upper arm, so the shoulder rounds into the
	# arm instead of reading as a ball
	_hm_ellipse(img, sh, r1 + 0.15, r1 + 0.05, skin)
	_hm_capsule(img, sh, el, r1, r2 + 0.1, skin, 0.15)
	_hm_capsule(img, el, ha, r2 + 0.1, r2 * 0.8, skin)
	var fdir: Vector2 = (ha - el).normalized()
	_hm_ellipse(img, ha + fdir * 0.8, rh, rh * 1.15, skin)
	if _detail:
		# armpit / torso occlusion on the inner side, soft highlight on the deltoid
		var s_in: float = signf(float(c["cx"]) - sh.x)
		_hm_tint(img, sh.lerp(el, 0.4) + Vector2(s_in * r1 * 0.75, 0.0), 0.9, 2.2, skin[0], 0.35)
		_hm_tint(img, sh + Vector2(-0.5, -0.4), r1 * 0.6, r1 * 0.55, skin[2], 0.25)

	if sleeve > 0.0:
		_hm_ellipse(img, sh, r1 + 0.75, r1 + 0.6, cloth, 0.0, 0.08)
		var end_pt: Vector2 = sh
		var end_dir: Vector2 = el - sh
		var end_r: float = r1 + 0.5
		if sleeve <= 0.5:
			var tt: float = sleeve / 0.5
			end_pt = sh.lerp(el, tt)
			end_r = lerpf(r1, r2 + 0.1, tt) + 0.5
			_hm_capsule(img, sh, end_pt, r1 + 0.55, end_r, cloth)
		else:
			var tt2: float = (sleeve - 0.5) / 0.5
			_hm_capsule(img, sh, el, r1 + 0.55, r2 + 0.6, cloth)
			end_pt = el.lerp(ha, tt2)
			end_r = lerpf(r2 + 0.1, r2 * 0.8, tt2) + 0.45
			_hm_capsule(img, el, end_pt, r2 + 0.6, end_r, cloth)
			end_dir = ha - el
		if era >= 2:
			_hm_ellipse(img, end_pt, end_r + 0.15, 0.6, trim, atan2(end_dir.y, end_dir.x) + PI * 0.5)
	if era >= 2 and sleeve < 0.95:
		var wp: Vector2 = el.lerp(ha, 0.88)
		_hm_ellipse(img, wp, r2 * 0.85 + 0.4, 0.55, trim, atan2(fdir.y, fdir.x) + PI * 0.5)
		
# ==============================================================================
# PALETTE, FACE, FACE GROUPS AND HAIR OF THE HUMANOID RENDERER
#
# tampilan["wajah"]  0-3 : face character (Friendly, Stern, Scarred, Wise)
# tampilan["fitur"]  0-5 : face group (bone structure, eyes, nose, lips, default hair texture)
#                          0 Nusantara  1 East Asia  2 Melanesia  3 South Asia  4 Europe  5 Africa
# tampilan["tekstur"] 0-3: (optional) overrides hair texture: 0 straight 1 wavy 2 curly 3 very curly
# Skin colour is NOT tied to the face group; the two are chosen separately.
# ==============================================================================

# ------------------------------------------------------------------------------
# PALETTE (in sync with the main menu swatches)
# ------------------------------------------------------------------------------
## Base colours of an appearance exactly as the world sprite draws them: skin, hair, the
## two cloth tones and the trim, each as [dark, mid, hi]. NPCPortraitGenerator builds its
## portrait palettes from this, so the dialogue portrait and the sprite can never disagree
## on skin, hair or clothes. Reads tampilan["gender"], ["kulit"], ["rambut"], ["baju"].
func get_appearance_colors(tampilan: Dictionary, era_idx: int, chief: bool = false) -> Dictionary:
	var pal: Dictionary = _hm_palet(tampilan, clampi(era_idx, 0, 3), _hm_is_female(tampilan), chief)
	return {
		"skin": pal["skin"], "hair": pal["hair"],
		"cloth": pal["cloth"], "cloth2": pal["cloth2"], "trim": pal["trim"],
		"ears": pal["ears"]
	}

## Builds the full color set (skin, hair, cloth, trim, each as dark/mid/hi materials) for an
## appearance, era and gender. Reads the race from Rulesets.race_of (Rulesets.gd, races.json).
func _hm_palet(tampilan: Dictionary, era: int, female: bool, chief: bool) -> Dictionary:
	# Skin, hair and outfit colours come from the character's race (races.json).
	var race: Dictionary = Rulesets.race_of(tampilan)
	var skins: Array = race["skin"]
	var hairs: Array = race["hair"]
	var outfits: Array = race["outfits"]
	var s_idx: int = clampi(int(tampilan.get("kulit", 1)), 0, skins.size() - 1)
	var h_idx: int = clampi(int(tampilan.get("rambut", 0)), 0, hairs.size() - 1)
	var b_idx: int = clampi(int(tampilan.get("baju", 0)), 0, outfits.size() - 1)

	var sk_mid := Color(str(skins[s_idx]["hex"]))
	var skin: Array[Color] = _hm_mat(_shade_color(sk_mid, -0.34), sk_mid, _shade_color(sk_mid, 0.20))
	var hr_mid := Color(str(hairs[h_idx]["hex"]))
	var hair: Array[Color] = _hm_mat(_shade_color(hr_mid, -0.40), hr_mid, hr_mid.lightened(0.22))

	var ol: Array = outfits[b_idx]["chief" if chief else "npc"]
	var cm := Color(ol[0])
	var cd := Color(ol[1])
	var ch := Color(ol[2])
	var trim_col := Color("#5c3a21")
	if era == 1:
		cm = cm.lightened(0.08)
		ch = ch.lightened(0.10)
		trim_col = Color("#e5e7eb")
	elif era == 2:
		if female:
			cm = cm.lerp(Color("#0f766e"), 0.28)
			ch = ch.lerp(Color("#5eead4"), 0.25)
		else:
			cm = cm.lerp(Color("#b45309"), 0.25)
			ch = ch.lerp(Color("#fbbf24"), 0.25)
		trim_col = Color("#f59e0b")
	elif era >= 3:
		if female:
			cm = cm.lerp(Color("#1d4ed8"), 0.35)
			ch = ch.lerp(Color("#93c5fd"), 0.30)
		elif chief:
			cm = cm.lerp(Color("#991b1b"), 0.35)
			ch = ch.lerp(Color("#facc15"), 0.30)
		else:
			cm = cm.lerp(Color("#374151"), 0.35)
			ch = ch.lerp(Color("#9ca3af"), 0.30)
		trim_col = Color("#fde047")
	cd = cd.lerp(cm.darkened(0.45), 0.5)

	var pal: Dictionary = {}
	pal["skin"] = skin
	pal["hair"] = hair
	pal["cloth"] = _hm_mat(cd, cm, ch)
	pal["cloth2"] = _hm_mat(cd.darkened(0.25), cd.lerp(cm, 0.35), cm)
	pal["trim"] = _hm_mat(trim_col.darkened(0.45), trim_col, trim_col.lightened(0.30))
	pal["leather"] = _hm_mat(Color("#2e1a0e"), Color("#5c3a21"), Color("#8c5a36"))
	pal["rope"] = _hm_mat(Color("#6b5232"), Color("#a08052"), Color("#cdb283"))
	pal["boot"] = _hm_mat(Color("#2a170b"), Color("#4f2f19"), Color("#7e5232"))
	pal["bone"] = _hm_mat(Color("#b9a98a"), Color("#e8dcc0"), Color("#fbf5e4"))
	pal["feather"] = _hm_mat(Color("#7a2e1c"), Color("#b5442a"), Color("#e0745a"))
	if era >= 3:
		pal["cape"] = _hm_mat(Color("#450a0a"), Color("#991b1b"), Color("#dc2626"))
	else:
		pal["cape"] = _hm_mat(Color("#4a1f08"), Color("#78350f"), Color("#b45309"))
	pal["eye"] = Color("#2b1c14")
	pal["baju"] = b_idx
	pal["ears"] = str(race["ears"])
	return pal

# ------------------------------------------------------------------------------
# FACE CHARACTER  (tampilan["wajah"])
# ------------------------------------------------------------------------------
## Returns the face-character parameters (brow, mouth, scar, wrinkles) for tampilan["wajah"] type
## [param tipe].
func _hm_param_wajah(tipe: int, female: bool) -> Dictionary:
	var p: Dictionary = {
		"rx_add": 0.0, "jaw_w": 1.0, "eye_open": 1.0, "eye_w": 1.0, "eye_gap": 0.46,
		"eye_tilt": 0.0, "brow_r": 0.3 if female else 0.45, "brow_in": 0.0, "brow_y": -2.0,
		"brow_arch": 0.0, "nose": 1.0, "mouth": 0.0, "mouth_w": 1.0,
		"scar": false, "wrinkle": false, "stubble": false, "beard": false,
		"bags": false, "blush": false, "cleft": false, "gray": false
	}
	match tipe:
		0:
			p["rx_add"] = 0.25
			p["jaw_w"] = 0.92
			p["eye_open"] = 1.12
			p["eye_w"] = 1.05
			p["eye_tilt"] = 0.15
			p["brow_arch"] = 0.35
			p["nose"] = 0.85
			p["mouth"] = 0.6
			p["mouth_w"] = 1.1
			p["blush"] = true
		1:
			p["rx_add"] = -0.1
			p["jaw_w"] = 1.18
			p["eye_open"] = 0.80
			p["eye_tilt"] = -0.1
			p["brow_r"] = float(p["brow_r"]) + 0.1
			p["brow_in"] = 0.5
			p["brow_y"] = -2.15
			p["nose"] = 1.05
			p["mouth"] = -0.05
			p["mouth_w"] = 0.95
			p["cleft"] = true
		2:
			p["jaw_w"] = 1.08
			p["eye_open"] = 0.88
			p["brow_r"] = float(p["brow_r"]) + 0.15
			p["brow_in"] = 0.25
			p["nose"] = 1.12
			p["mouth"] = -0.3
			p["scar"] = true
			p["stubble"] = not female
		3:
			p["rx_add"] = 0.05
			p["eye_open"] = 0.92
			p["eye_w"] = 0.95
			p["brow_r"] = float(p["brow_r"]) + 0.2
			p["brow_arch"] = 0.15
			p["nose"] = 1.15
			p["mouth"] = 0.1
			p["wrinkle"] = true
			p["bags"] = true
			p["beard"] = not female
			p["gray"] = true
	return p

# ------------------------------------------------------------------------------
## Face-group parameters (tampilan["fitur"] idx 0..5): broad archetypes of bone structure, eyes, nose, lips and hair texture, each value tunable. Keys:
##   rx_mul/ry_mul skull width/length   jaw_mul jaw   cheek cheekbones
##   eye_w/eye_open/eye_gap eye shape and spacing   fold epicanthic fold   lid heavy lid (narrow eyes)
##   ridge brow ridge   nose_w/nose_len/bridge/flare nose width, length, bridge height, nostril wings
##   lip_u/lip_l upper/lower lip thickness   hair_tex 0 straight 1 wavy 2 curly 3 very curly
# ------------------------------------------------------------------------------
## Returns the face-group parameter dictionary for [param idx] (0 Nusantara, 1 East Asia, 2
## Melanesia, 3 South Asia, 4 Europe, 5 Africa); keys are listed above. Used by _hm_render, _hm_wajah
## and the portrait code.
func _hm_param_fitur(idx: int) -> Dictionary:
	var p: Dictionary = {
		"rx_mul": 1.0, "ry_mul": 1.0, "jaw_mul": 1.0, "cheek": 0.4,
		"eye_w": 1.0, "eye_open": 1.0, "eye_gap": 0.0, "fold": 0.0, "lid": 0.0, "ridge": 0.3,
		"nose_w": 1.0, "nose_len": 1.0, "bridge": 0.5, "flare": 0.5,
		"lip_u": 0.5, "lip_l": 0.6, "hair_tex": 0
	}
	match idx:
		0: # Nusantara
			p["rx_mul"] = 1.03
			p["cheek"] = 0.55
			p["eye_open"] = 0.95
			p["fold"] = 0.35
			p["lid"] = 0.2
			p["ridge"] = 0.25
			p["nose_w"] = 1.08
			p["nose_len"] = 0.92
			p["bridge"] = 0.35
			p["flare"] = 0.6
			p["lip_u"] = 0.55
			p["lip_l"] = 0.7
			p["hair_tex"] = 0
		1: # Asia Timur
			p["rx_mul"] = 1.06
			p["ry_mul"] = 0.97
			p["jaw_mul"] = 0.95
			p["cheek"] = 0.8
			p["eye_open"] = 0.72
			p["fold"] = 0.8
			p["lid"] = 0.7
			p["ridge"] = 0.15
			p["nose_w"] = 0.9
			p["nose_len"] = 0.85
			p["bridge"] = 0.2
			p["flare"] = 0.3
			p["lip_u"] = 0.45
			p["lip_l"] = 0.5
			p["hair_tex"] = 0
		2: # Melanesia
			p["ry_mul"] = 1.02
			p["jaw_mul"] = 1.05
			p["cheek"] = 0.5
			p["eye_w"] = 0.95
			p["eye_open"] = 0.95
			p["ridge"] = 0.8
			p["nose_w"] = 1.3
			p["bridge"] = 0.4
			p["flare"] = 0.9
			p["lip_u"] = 0.85
			p["lip_l"] = 1.0
			p["hair_tex"] = 3
		3: # Asia Selatan
			p["rx_mul"] = 0.98
			p["cheek"] = 0.45
			p["eye_w"] = 1.12
			p["eye_open"] = 1.1
			p["ridge"] = 0.6
			p["nose_len"] = 1.1
			p["bridge"] = 0.8
			p["lip_u"] = 0.7
			p["lip_l"] = 0.85
			p["hair_tex"] = 1
		4: # Eropa
			p["rx_mul"] = 0.96
			p["ry_mul"] = 1.04
			p["cheek"] = 0.35
			p["eye_open"] = 1.05
			p["ridge"] = 0.65
			p["nose_w"] = 0.85
			p["nose_len"] = 1.12
			p["bridge"] = 0.95
			p["flare"] = 0.25
			p["lip_u"] = 0.4
			p["lip_l"] = 0.5
			p["hair_tex"] = 1
		5: # Afrika
			p["rx_mul"] = 1.02
			p["cheek"] = 0.7
			p["eye_w"] = 1.05
			p["eye_open"] = 1.05
			p["ridge"] = 0.35
			p["nose_w"] = 1.25
			p["nose_len"] = 0.95
			p["bridge"] = 0.45
			p["flare"] = 0.85
			p["lip_u"] = 0.9
			p["lip_l"] = 1.05
			p["jaw_mul"] = 0.98
			p["hair_tex"] = 3
	return p

# ------------------------------------------------------------------------------
# FACE
# ------------------------------------------------------------------------------
## Draws the face: skull and jaw, cheekbones, ears, beard, eyes, brows, scar, nose and mouth, using
## the expression offsets in HM_EKSPRESI.
func _hm_wajah(img: Image, c: Dictionary) -> void:
	var female: bool = c["female"]
	var psi: float = c["psi"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var cxh: float = c["cxh"]
	var yh: float = c["yh"]
	var skin: Array[Color] = c["skin"]
	var hair: Array[Color] = c["hair"]
	var eye_col: Color = c["eye"]
	var f: Dictionary = _hm_param_wajah(int(c["wajah"]), female)
	var g: Dictionary = _hm_param_fitur(int(c["fitur"]))
	var rx: float = ((4.4 if female else 4.7) + float(f["rx_add"])) * float(g["rx_mul"])
	var ry: float = 5.7 * float(g["ry_mul"])
	var jaw_w: float = float(f["jaw_w"]) * float(g["jaw_mul"])
	var op: float = float(f["eye_open"]) * float(g["eye_open"])
	var ew_mul: float = float(f["eye_w"]) * float(g["eye_w"])
	var gap: float = float(f["eye_gap"]) + float(g["eye_gap"])
	var nzw: float = float(g["nose_w"])
	var nzl: float = float(g["nose_len"])
	var nzs: float = float(f["nose"])
	var bridge: float = float(g["bridge"])
	var flare: float = float(g["flare"])
	var ridge: float = float(g["ridge"])
	var fold: float = float(g["fold"])
	var lid: float = float(g["lid"])
	var cheek: float = float(g["cheek"])
	var gray := Color("#c9c5bd")
	var wise: bool = bool(f["gray"])
	var beard_mat: Array[Color] = _hm_mat(hair[0].lerp(gray, 0.25), hair[1].lerp(gray, 0.30), hair[2].lerp(gray, 0.35))
	var brow_mat: Array[Color] = _hm_flat(hair[0].lerp(gray, 0.30) if wise else hair[0])
	var wr_mat: Array[Color] = _hm_flat(skin[0])
	var lash_mat: Array[Color] = _hm_flat(Color("#2a1810"))
	var full_beard: bool = bool(f["beard"])
	var jx: float = cxh + ps * (0.4 if female else 0.5)
	var fv: float = clampf(pc, 0.0, 1.0)
	var tex_s: float = 0.03 if _detail else 0.0
	var ek: Dictionary = HM_EKSPRESI.get(str(c.get("expr", "netral")), HM_EKSPRESI["netral"])
	var lift: float = float(ek["lift"])
	op *= float(ek["eye_open"])

	# skull and jaw
	_hm_ellipse(img, Vector2(cxh, yh), rx, ry, skin, 0.0, 0.18, 9999.0, tex_s)
	if female:
		_hm_ellipse(img, Vector2(jx, yh + 3.4), 3.0 * jaw_w, 2.7, skin, 0.0, 0.12, 9999.0, tex_s)
	else:
		_hm_ellipse(img, Vector2(jx, yh + 3.3), 3.8 * jaw_w, 3.0, skin, 0.0, 0.12, 9999.0, tex_s)

	# cheekbones
	var cheek_mat: Array[Color] = _hm_mat(skin[1], skin[1].lerp(skin[2], 0.5), skin[2])
	for sdc in [-1.0, 1.0]:
		var thc2: float = psi + float(sdc) * 0.80
		var cc: float = cos(thc2)
		if cc > 0.12:
			var cpos := Vector2(cxh + (rx - 0.5) * sin(thc2), yh + 2.1 + float(ek["cheek_dy"]))
			var crx: float = (0.5 + 0.5 * cheek) * (0.5 + cc * 0.5) + 0.3 + float(ek["cheek_add"])
			var cry: float = 0.7 + 0.5 * cheek + float(ek["cheek_add"]) * 0.5
			if _detail:
				# soft cheekbone light and the hollow under it (no hard-edged disc)
				_hm_tint(img, cpos + Vector2(-0.2, -0.25), crx * 1.4, cry * 1.4, skin[2], 0.28)
				_hm_tint(img, cpos + Vector2(0.15, cry + 0.5), crx * 1.3, 0.7, skin[0], 0.16)
			else:
				_hm_ellipse(img, cpos, crx, cry, cheek_mat, 0.0, 0.1)

	# ears
	for sd in [-1.0, 1.0]:
		var th: float = psi + float(sd) * PI * 0.5
		var cth: float = cos(th)
		if cth > -0.12:
			var ear_w: float = 0.35 + 0.75 * maxf(0.0, cth)
			var ear_x: float = cxh + (rx - 0.1) * sin(th)
			_hm_ellipse(img, Vector2(ear_x, yh + 1.2), ear_w, 1.45, skin, 0.0, 0.1, 9999.0, tex_s)
			if str(c.get("ears", "round")) == "pointed":
				# a long leaf-shaped ear sweeping up and out from the round one
				var out: float = sin(th)
				_hm_capsule(img, Vector2(ear_x, yh + 1.0), Vector2(ear_x + out * 2.4, yh - 2.2), maxf(0.45, ear_w * 0.85), 0.18, skin)
			if _detail and cth > 0.4:
				_hm_ellipse(img, Vector2(ear_x + 0.05, yh + 1.3), ear_w * 0.55, 0.9, _hm_flat(skin[0].lerp(skin[1], 0.4)))

	# soft occlusion: under the hair line, on the jaw sides (shadow side stronger), under the chin
	if _detail and pc > 0.15:
		_hm_tint(img, Vector2(cxh - ps * 1.2, yh - 2.3), rx, 1.6, skin[0], HM_AO_RAMBUT)
		for sdj in [-1.0, 1.0]:
			var thj: float = psi + float(sdj) * 1.1
			if cos(thj) > 0.0:
				_hm_tint(img, Vector2(cxh + (rx - 0.6) * sin(thj), yh + 3.0), 1.0, 2.6, skin[0], HM_AO_RAHANG if sin(thj) > 0.0 else HM_AO_RAHANG * 0.5)
		_hm_tint(img, Vector2(jx + 0.3, yh + 5.6), 2.0 * jaw_w, 0.8, skin[0], 0.18)

	# light stubble shadow
	if bool(f["stubble"]) and pc > 0.15:
		var st_mat: Array[Color] = _hm_mat(skin[0].lerp(hair[0], 0.40), skin[1].lerp(hair[0], 0.35), skin[2].lerp(hair[0], 0.25))
		_hm_ellipse(img, Vector2(jx, yh + 4.3), 3.4 * jaw_w, 1.9, st_mat, 0.0, 0.1)

	# full beard
	if full_beard and pc > -0.25:
		_hm_ellipse(img, Vector2(cxh + ps * 1.1, yh + 4.2), rx * 0.95 + 0.4, 3.4, beard_mat, 0.0, 0.15, 9999.0, tex_s * 2.0)
		_hm_ellipse(img, Vector2(cxh + ps * 1.4, yh + 6.6), 3.0, 2.3, beard_mat, 0.0, 0.2, 9999.0, tex_s * 2.0)
		for sd2 in [-1.0, 1.0]:
			var thc: float = psi + float(sd2) * 1.35
			if cos(thc) > -0.1:
				_hm_capsule(img, Vector2(cxh + (rx - 0.2) * sin(thc), yh - 0.5), Vector2(cxh + (rx - 0.5) * sin(thc), yh + 3.6), 1.1, 1.5, beard_mat)

	# nose seen from the side
	if pc > -0.05 and ps > 0.45:
		_hm_ellipse(img, Vector2(cxh + rx * ps * 0.98 + 0.4 + 0.5 * bridge * nzl, yh + 2.4 * nzl), 1.0 * nzs * nzw, 1.25 * nzs, skin, 0.0, 0.1)

	# blushing cheeks
	if bool(f["blush"]):
		for sd3 in [-1.0, 1.0]:
			var thb: float = psi + float(sd3) * 0.72
			var cb: float = cos(thb)
			if cb > 0.25:
				if _detail:
					_hm_tint(img, Vector2(cxh + 4.1 * sin(thb), yh + 2.7), (0.8 * cb + 0.2) * 1.5, 0.8, HM_RONA, HM_RONA_KUAT)
				else:
					_hm_ellipse(img, Vector2(cxh + 4.1 * sin(thb), yh + 2.7), 0.8 * cb + 0.2, 0.5, _hm_flat(skin[1].lerp(Color("#e58a80"), 0.35)))
	# expression blush (happy)
	if float(ek["blush"]) > 0.0:
		for sd3e in [-1.0, 1.0]:
			var the: float = psi + float(sd3e) * 0.72
			var ce: float = cos(the)
			if ce > 0.25 and _detail:
				_hm_tint(img, Vector2(cxh + 4.1 * sin(the), yh + 2.6 + float(ek["cheek_dy"])), (0.9 * ce + 0.25) * 1.5, 0.85, HM_RONA, float(ek["blush"]) * 1.1)
			elif ce > 0.25:
				_hm_ellipse(img, Vector2(cxh + 4.1 * sin(the), yh + 2.6 + float(ek["cheek_dy"])), 0.9 * ce + 0.25, 0.5, _hm_flat(skin[1].lerp(Color("#e58a80"), float(ek["blush"]))))

	# eyes, brows, scar, wrinkles
	for sd4 in [-1.0, 1.0]:
		var sdf: float = float(sd4)
		var th2: float = psi + sdf * (float(f["eye_gap"]) + float(g["eye_gap"]))
		var cth2: float = cos(th2)
		if cth2 < 0.14:
			continue
		var ex: float = cxh + 4.2 * sin(th2)
		var ey: float = yh + 0.6 - lift
		var wx: float = (0.45 + 0.85 * cth2) * ew_mul

		# eye socket (brow ridge)
		if ridge > 0.15:
			_hm_ellipse(img, Vector2(ex, ey - 0.4), wx * 1.25, 1.15 * op + 0.3, _hm_flat(skin[1].lerp(skin[0], 0.15 + 0.25 * ridge)))
		if _detail:
			_hm_mata_potret(img, c, f, ex, ey, wx, op, sdf, th2, cth2, ew_mul, lid, fold, float(ek["iris_dx"]), lash_mat)
		else:
			# eyeball
			_hm_ellipse(img, Vector2(ex, ey), wx, 0.95 * op, _hm_flat(Color("#e9e3d8")))
			var iris_r: float = (0.4 + 0.4 * cth2) * minf(1.0, ew_mul)
			var iris_ry: float = 0.85 * minf(op, 1.0)
			var icx: float = ex + 0.3 * sin(th2) + float(ek["iris_dx"])
			_hm_ellipse(img, Vector2(icx, ey + 0.05), iris_r, iris_ry, _hm_flat(eye_col))
			_hm_ellipse(img, Vector2(ex - 0.15, ey - 0.3 * op), 0.2, 0.2, _hm_flat(Color("#ffffff")))
			# heavy lid (narrow eyes) and epicanthic fold
			if lid > 0.05:
				_hm_ellipse(img, Vector2(ex, ey - 0.95 * op), wx * 1.08, (0.35 + 0.3 * lid) * op, _hm_flat(skin[1]))
			if fold > 0.05:
				_hm_ellipse(img, Vector2(ex - sdf * wx * 0.9, ey + 0.05), 0.5 * fold + 0.1, 0.55 * op, _hm_flat(skin[1]))
			# lid line and lashes
			var inner := Vector2(ex - sdf * wx, ey - 0.65 * op)
			var outer := Vector2(ex + sdf * wx, ey - 0.8 * op - float(f["eye_tilt"]))
			_hm_capsule(img, inner, outer, 0.28, 0.28, lash_mat)
			if female:
				_hm_capsule(img, outer, outer + Vector2(sdf * 0.7, -0.6), 0.2, 0.12, lash_mat)
		# smiling eyes: the cheek rises over the lower eyeball into a crescent shape
		var smile_e: float = float(ek["eye_smile"])
		if smile_e > 0.0:
			_hm_ellipse(img, Vector2(ex, ey + 1.0 * op + 0.15), wx * 1.15, smile_e * op + 0.2, _hm_flat(skin[1]))
			_hm_capsule(img, Vector2(ex - wx * 0.85, ey + 0.55 * op), Vector2(ex, ey + 0.3 * op - 0.1), 0.09, 0.09, _hm_flat(skin[0].lerp(skin[1], 0.4)))
			_hm_capsule(img, Vector2(ex, ey + 0.3 * op - 0.1), Vector2(ex + wx * 0.85, ey + 0.55 * op), 0.09, 0.09, _hm_flat(skin[0].lerp(skin[1], 0.4)))
		if bool(f["bags"]):
			_hm_ellipse(img, Vector2(ex, ey + 1.35), wx * 0.9, 0.32, _hm_flat(skin[0].lerp(skin[1], 0.4)))
		if bool(f["wrinkle"]) and cth2 > 0.3:
			var cx0: float = ex + sdf * (wx + 0.3)
			_hm_capsule(img, Vector2(cx0, ey - 0.2), Vector2(cx0 + sdf * 0.9, ey - 0.8), 0.15, 0.12, wr_mat)
			_hm_capsule(img, Vector2(cx0, ey + 0.2), Vector2(cx0 + sdf * 1.0, ey + 0.3), 0.15, 0.12, wr_mat)
		# brows
		var by: float = ey + float(f["brow_y"]) + float(ek["brow_dy"])
		var br: float = float(f["brow_r"]) + 0.12 * ridge
		var arch: float = float(f["brow_arch"])
		var b_in := Vector2(ex - sdf * wx * 1.1, by + float(f["brow_in"]) * 0.9 + float(ek["brow_in_dy"]))
		var b_mid := Vector2(ex, by - 0.2 - arch * 0.8 + float(ek["brow_in_dy"]) * 0.35 + float(ek["brow_out_dy"]) * 0.2)
		var b_out := Vector2(ex + sdf * wx * 1.15, by - 0.3 - arch * 0.4 + float(ek["brow_out_dy"]))
		_hm_capsule(img, b_in, b_mid, br, br, brow_mat)
		_hm_capsule(img, b_mid, b_out, br, br * 0.8, brow_mat)
		# scar
		if bool(f["scar"]) and sdf < 0.0:
			var sc_col: Color = skin[2].lerp(Color("#d98b84"), 0.55)
			var sc_a := Vector2(ex + 0.7, by - 0.6)
			var sc_b := Vector2(ex - 0.5, ey + 3.4)
			_hm_capsule(img, sc_a, sc_b, 0.3, 0.26, _hm_flat(sc_col))
			for i in range(3):
				var mp: Vector2 = sc_a.lerp(sc_b, 0.25 + float(i) * 0.25)
				_hm_capsule(img, mp + Vector2(-0.5, -0.1), mp + Vector2(0.5, 0.1), 0.12, 0.12, wr_mat)

	# nose and mouth
	if pc > -0.05:
		var nx: float = cxh + 4.3 * ps
		var ny0: float = minf(yh + 2.9 * nzl, yh + 3.5) - lift * 0.8
		if _detail and fv > 0.35:
			# soft nose: shadow down the far side of the bridge, a thin bridge light,
			# shadow under the tip and wings, small warm nostrils, a light tip highlight
			var br_top: float = yh + 1.0 - lift
			_hm_tint(img, Vector2(nx + 0.6 * nzw, (br_top + ny0) * 0.5), 0.45 + 0.15 * bridge, (ny0 - br_top) * 0.5 + 0.4, skin[0], 0.45)
			_hm_capsule(img, Vector2(nx - 0.2, br_top + 0.1), Vector2(nx - 0.15, ny0 - 0.45), 0.1 + 0.08 * bridge, 0.12 + 0.06 * bridge, _hm_flat(skin[2].lerp(skin[1], 0.25)))
			_hm_tint(img, Vector2(nx + 0.15, ny0 + 0.6), (0.85 + 0.3 * flare) * nzw, 0.38, skin[0], 0.55)
			for sdn2 in [-1.0, 1.0]:
				var s_n: float = float(sdn2)
				_hm_tint(img, Vector2(nx + s_n * (0.6 + 0.45 * flare) * nzw, ny0 + 0.3), 0.45 + 0.2 * flare, 0.45, skin[0], 0.45 if s_n > 0.0 else 0.28)
			var nos: Array[Color] = _hm_flat(skin[0].darkened(0.3))
			_hm_ellipse(img, Vector2(nx - 0.35 * nzw, ny0 + 0.62), 0.2, 0.1, nos, 0.15)
			_hm_ellipse(img, Vector2(nx + 0.35 * nzw, ny0 + 0.62), 0.2, 0.1, nos, -0.15)
			_hm_tint(img, Vector2(nx - 0.15, ny0 - 0.05), 0.4 * nzs * nzw, 0.32 * nzs, skin[2].lightened(0.12), 0.75)
		elif fv > 0.25:
			_hm_capsule(img, Vector2(nx - 0.15, yh + 0.9 - lift), Vector2(nx - 0.1, ny0 - 0.3), 0.14 + 0.16 * bridge, 0.2 + 0.12 * bridge, _hm_flat(skin[2]))
			_hm_capsule(img, Vector2(nx + 0.5 * nzw, yh + 1.2 - lift), Vector2(nx + 0.65 * nzw, ny0 - 0.1), 0.13, 0.17, _hm_flat(skin[0].lerp(skin[1], 0.35)))
		if not (_detail and fv > 0.35):
			_hm_ellipse(img, Vector2(nx, ny0), (0.3 + 0.6 * fv) * nzs * nzw, 0.85 * nzs, _hm_flat(skin[0].lerp(skin[1], 0.5)))
			if fv > 0.35:
				for sdn in [-1.0, 1.0]:
					_hm_ellipse(img, Vector2(nx + float(sdn) * (0.55 + 0.5 * flare) * nzw * fv, ny0 + 0.55), 0.4 + 0.25 * flare, 0.36, _hm_flat(skin[0].lerp(skin[1], 0.45)))
				_hm_ellipse(img, Vector2(nx - 0.3 * nzw, ny0 + 0.75), 0.18, 0.14, lash_mat)
				_hm_ellipse(img, Vector2(nx + 0.3 * nzw, ny0 + 0.75), 0.18, 0.14, lash_mat)

		var mx: float = cxh + 4.4 * ps
		var hl: float = (0.3 + 0.9 * fv) * float(f["mouth_w"]) * float(ek["mouth_w"])
		var mc: float = float(f["mouth"]) + float(ek["mouth_curve"])
		var mt: float = float(ek["mouth_tilt"])
		var my: float = yh + 4.6 - lift * 0.6
		var lu: float = float(g["lip_u"])
		var ll: float = float(g["lip_l"])
		var lip_u_col: Color = Color("#a8514b") if female else skin[1].lerp(Color("#b5675c"), 0.4)
		var lip_l_col: Color = Color("#bf6a62") if female else skin[1].lerp(Color("#c07a6e"), 0.4)
		var mcol: Array[Color] = _hm_flat(Color("#5a2d25"))
		var soft_m: bool = _detail and fv > 0.3
		var m_left := Vector2(mx - hl, my - (mc + mt) * 0.45 + 0.05)
		var m_right := Vector2(mx + hl, my - (mc - mt) * 0.45 + 0.05)
		if not full_beard:
			if soft_m:
				# portrait: shaded upper lip, lighter lower lip, soft shadow under the lower lip
				_hm_tint(img, Vector2(mx, my + 1.05), hl * 0.7, 0.42, skin[0], 0.35)
				_hm_ellipse(img, Vector2(mx, my - 0.15), hl, 0.26 + 0.24 * lu + (0.08 if female else 0.0), _hm_mat(lip_u_col.darkened(0.2), lip_u_col, lip_u_col.lightened(0.12)))
				_hm_ellipse(img, Vector2(mx, my + 0.4), hl * 0.85, 0.28 + 0.3 * ll + (0.08 if female else 0.0), _hm_mat(lip_l_col, lip_l_col.lightened(0.1), lip_l_col.lightened(0.3)))
			else:
				_hm_ellipse(img, Vector2(mx, my - 0.15), hl, 0.26 + 0.24 * lu + (0.08 if female else 0.0), _hm_flat(lip_u_col))
				_hm_ellipse(img, Vector2(mx, my + 0.4), hl * 0.85, 0.28 + 0.3 * ll + (0.08 if female else 0.0), _hm_flat(lip_l_col))
		var m_open: float = float(ek["mouth_open"])
		if m_open > 0.0 and fv > 0.3:
			# open smile: mouth cavity plus the upper row of teeth
			_hm_ellipse(img, Vector2(mx, my + 0.3), hl * 0.8, 0.45 * m_open, mcol)
			_hm_ellipse(img, Vector2(mx, my + 0.1), hl * 0.62, 0.17 * m_open, _hm_flat(Color("#f1e9df")))
		if soft_m:
			# thinner, lip-coloured mouth line with soft shaded corners
			var mline: Array[Color] = _hm_flat(lip_u_col.darkened(0.55))
			_hm_capsule(img, m_left, Vector2(mx, my + 0.08), 0.1, 0.13, mline)
			_hm_capsule(img, Vector2(mx, my + 0.08), m_right, 0.13, 0.1, mline)
			_hm_tint(img, m_left, 0.38, 0.32, skin[0], 0.45)
			_hm_tint(img, m_right, 0.38, 0.32, skin[0], 0.45)
		else:
			_hm_capsule(img, m_left, Vector2(mx, my + 0.08), 0.18, 0.18, mcol)
			_hm_capsule(img, Vector2(mx, my + 0.08), m_right, 0.18, 0.18, mcol)
		if _detail and fv > 0.3 and not full_beard:
			_hm_ellipse(img, Vector2(mx - 0.2, my + 0.5 + 0.25 * m_open), hl * 0.35, 0.12, _hm_flat(lip_l_col.lightened(0.25)))
			_hm_capsule(img, Vector2(mx, yh + 3.7 - lift * 0.7), Vector2(mx, my - 0.4), 0.08, 0.08, _hm_flat(skin[0].lerp(skin[1], 0.5)))
		if full_beard:
			_hm_capsule(img, Vector2(mx - hl * 1.9, yh + 4.1), Vector2(mx, yh + 3.75), 0.5, 0.35, beard_mat)
			_hm_capsule(img, Vector2(mx, yh + 3.75), Vector2(mx + hl * 1.9, yh + 4.1), 0.35, 0.5, beard_mat)
		if bool(f["wrinkle"]):
			for sd5 in [-1.0, 1.0]:
				var s5: float = float(sd5)
				_hm_capsule(img, Vector2(nx + s5 * 1.3 * fv, yh + 3.3), Vector2(mx + s5 * hl * 1.15, yh + 4.7), 0.14, 0.12, wr_mat)
		if bool(f["cleft"]) and fv > 0.3:
			_hm_capsule(img, Vector2(mx, yh + 5.3), Vector2(mx, yh + 5.8), 0.15, 0.15, wr_mat)

# ------------------------------------------------------------------------------
# HAIR  (gaya: 0 wild long, 1 ancient ponytail, 2 spiky, 3 crew cut, 4 tribal braids)
# ------------------------------------------------------------------------------
## Draws the hair that sits behind the head and body (long styles, braids, ponytail base).
func _hm_rambut_belakang(img: Image, c: Dictionary) -> void:
	var female: bool = c["female"]
	var gaya: int = c["gaya"]
	var bob: float = c["bob"]
	var tex: int = c["tekstur"]
	# Profile rows of the hair mass behind the head, chosen by style and gender
	var keys: Array = []
	var o: Dictionary = {"lean": c["lean"], "fold_amp": 0.14, "fold_freq": 6.0, "tex": 0.08, "ao": 0.12, "sway": c["sway_hair"]}
	if gaya == 0:
		if female:
			keys = [[7.0, 4.9, 4.6, -1.0], [11.0, 5.5, 4.8, -1.6], [16.0, 5.9, 4.2, -2.0], [22.0, 6.1, 3.4, -2.4], [28.0, 5.7, 2.8, -2.4], [33.0, 4.4, 2.2, -2.0], [36.5, 2.6, 1.4, -1.8]]
		else:
			keys = [[7.5, 5.0, 4.6, -1.0], [12.0, 5.6, 4.8, -1.6], [18.0, 5.8, 4.0, -1.9], [24.0, 5.4, 3.2, -2.2], [29.5, 4.4, 2.6, -2.0]]
			o["jag"] = 1.6
	elif gaya == 4:
		keys = [[7.0, 4.9, 4.6, -1.0], [11.0, 5.3, 4.5, -1.4], [15.0, 5.0, 3.8, -1.6], [19.5, 4.0, 2.8, -1.6]]
	elif gaya == 1:
		_hm_kuncir(img, c)
		return
	if keys.is_empty():
		return
	# Curlier textures make the hair mass wider
	if tex > 0:
		var wide: float = 1.0 + 0.10 * float(tex)
		var k2: Array = []
		for k in keys:
			k2.append([k[0], float(k[1]) * wide, float(k[2]) * wide, k[3]])
		keys = k2
		o["fold_freq"] = 6.0 + 3.0 * float(tex)
		o["tex"] = 0.14
	keys = _hm_keys_dy(keys, bob)
	# Draw the hair mass as a body of revolution
	_hm_lathe(img, keys, c["cx"], c["psi"], c["hair"], o)

## Draws the ponytail of the "Kuncir Purba" style.
func _hm_kuncir(img: Image, c: Dictionary) -> void:
	var female: bool = c["female"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var cxh: float = c["cxh"]
	var yh: float = c["yh"]
	var hair: Array[Color] = c["hair"]
	var trim: Array[Color] = c["trim"]
	var sway: float = c["sway_hair"]
	var drop: float = 14.0 if female else 9.0
	for k in range(3):
		var xb: float = float(k - 1) * 0.9
		var base: Vector2 = _hm_proj(xb, yh - 4.8, -3.0, cxh, pc, ps)
		var ctrl: Vector2 = _hm_proj(xb * 1.4, yh - 2.5, -7.4, cxh, pc, ps)
		var tip: Vector2 = _hm_proj(xb * 1.8, yh + drop, -6.2, cxh, pc, ps) + Vector2(sway * 0.9, 0.0)
		_hm_strand(img, base, ctrl, tip, 1.7, 0.6, hair)
	_hm_ellipse(img, _hm_proj(0.0, yh - 4.6, -3.2, cxh, pc, ps), 1.5, 0.9, trim)

## Curly hair: small curl clumps around the hair cap (changes the silhouette).
func _hm_ikal(img: Image, c: Dictionary, cxc: float, cyc: float, crx: float, cry: float, clip_y: float) -> void:
	# Curl clumps only for curly textures (tekstur 2 and 3) and not for the spiky style
	var tex: int = c["tekstur"]
	var gaya: int = c["gaya"]
	if tex < 2 or gaya == 2:
		return
	var hair: Array[Color] = c["hair"]
	var tight: bool = gaya == 3
	var n: int = 30 if tight else (26 if tex == 2 else 34)
	var r: float = 0.85 if tight else (1.25 if tex == 2 else 1.5)
	var vol: float = 1.0 if (tight or tex == 2) else 1.18
	# Ring of curls around the cap, clipped above the hair line
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		var jt: float = _hash2d(i, 11, 5)
		var rr: float = 0.97 + jt * 0.06
		var py: float = cyc + sin(a) * cry * vol * rr
		if py > clip_y + 0.5:
			continue
		var rad: float = r * (0.85 + jt * 0.4)
		_hm_ellipse(img, Vector2(cxc + cos(a) * crx * vol * rr, py), rad, rad, hair, 0.0, 0.1)
	if not tight:
		for j in range(10):
			var a2: float = _hash2d(j, 12, 5) * TAU
			var d: float = 0.45 + _hash2d(j, 13, 5) * 0.4
			var py2: float = cyc + sin(a2) * cry * d
			if py2 > clip_y:
				continue
			_hm_ellipse(img, Vector2(cxc + cos(a2) * crx * d, py2), r * 0.9, r * 0.9, hair, 0.0, 0.1)

## Hair highlight band (portrait detail only): short radial dashes on the upper-left of the
## hair cap, following the strand direction, a soft tone under a brighter core.
func _hm_kilau_rambut(img: Image, c: Dictionary, cxc: float, cyc: float, crx: float, cry: float, clip_y: float) -> void:
	var hair: Array[Color] = c["hair"]
	var soft: Array[Color] = _hm_flat(hair[1].lerp(hair[2], 0.55))
	var hi: Array[Color] = _hm_flat(hair[2].lerp(Color.WHITE, HM_KILAU_PUTIH))
	var ctr := Vector2(cxc, cyc)
	for i in range(HM_KILAU_JUMLAH):
		var t: float = (float(i) + 0.5) / float(HM_KILAU_JUMLAH)
		var a: float = lerpf(-2.75, -0.95, t)
		var r0: float = 0.5 + 0.08 * _hash2d(i, 31, 3)
		var r1: float = r0 + 0.16 + 0.12 * sin(t * PI)
		var dirv := Vector2(cos(a) * crx, sin(a) * cry)
		var p0: Vector2 = ctr + dirv * r0
		var p1: Vector2 = ctr + dirv * r1
		if p0.y > clip_y or p1.y > clip_y:
			continue
		_hm_capsule(img, p0, p1, 0.2, 0.14, soft)
		if i % 2 == 0 or _hash2d(i, 32, 3) > 0.5:
			_hm_capsule(img, p0.lerp(p1, 0.2), p0.lerp(p1, 0.75), 0.09, 0.07, hi)

## Hair clump lines over the cap (portrait detail only): strands from the crown down to the
## hair line, wavy with tekstur 1; curly textures (tekstur >= 2) get small glints on the curls.
func _hm_helai_rambut(img: Image, c: Dictionary, cxc: float, cyc: float, crx: float, cry: float, clip_y: float) -> void:
	# Curly hair gets glints on the curls; straight and wavy hair gets strand lines
	var hair: Array[Color] = c["hair"]
	var tex: int = c["tekstur"]
	var gaya: int = c["gaya"]
	if tex >= 2 and gaya != 2:
		var glint: Array[Color] = _hm_flat(hair[2])
		for i in range(HM_IKAL_KILAU):
			var a0: float = lerpf(-2.9, -0.3, _hash2d(i, 21, 7))
			var d: float = 0.55 + 0.4 * _hash2d(i, 22, 7)
			var gp := Vector2(cxc + cos(a0) * crx * d, cyc + sin(a0) * cry * d)
			if gp.y > clip_y:
				continue
			_hm_capsule(img, gp, gp + Vector2(0.35, -0.15), 0.12, 0.08, glint)
		return
	# Strand lines run from the crown down to the hair line, alternating dark and light
	var crown := Vector2(cxc + 0.5, cyc - cry * 0.8)
	var ctr := Vector2(cxc, cyc)
	var dark: Array[Color] = _hm_flat(hair[0].lerp(hair[1], 0.2).darkened(0.12))
	var lite: Array[Color] = _hm_flat(hair[1].lerp(hair[2], 0.5))
	var seg: int = 6
	for i in range(HM_HELAI_JUMLAH):
		var t: float = (float(i) + 0.5) / float(HM_HELAI_JUMLAH)
		var a: float = lerpf(PI * 0.97, PI * 0.03, t)
		var e := Vector2(cxc + crx * 0.96 * cos(a), minf(cyc + cry * 0.96 * sin(a), clip_y - 0.1))
		var mid: Vector2 = crown.lerp(e, 0.5)
		var ctrl: Vector2 = mid + (mid - ctr).normalized() * 0.9
		var light: bool = i % 3 == 1
		var mat: Array[Color] = lite if light else dark
		var rad: float = 0.07 if light else 0.085
		var side: Vector2 = Vector2(-(e - crown).y, (e - crown).x).normalized()
		var prev := Vector2.ZERO
		for k in range(seg + 1):
			var tt: float = lerpf(0.18, 1.0, float(k) / float(seg))
			var omt: float = 1.0 - tt
			var p: Vector2 = omt * omt * crown + 2.0 * omt * tt * ctrl + tt * tt * e
			if _hair_wave > 0.0:
				p += side * sin(tt * 9.0 + float(i)) * _hair_wave * 0.3 * sin(tt * PI)
			if k > 0 and p.y <= clip_y and prev.y <= clip_y:
				_hm_capsule(img, prev, p, rad, rad * 0.8, mat)
			prev = p

## Draws the front hair: cap, fringe, side strands, grey temples and the signature feature of each
## style.
func _hm_rambut_depan(img: Image, c: Dictionary) -> void:
	var female: bool = c["female"]
	var gaya: int = c["gaya"]
	var chief: bool = c["chief"]
	var psi: float = c["psi"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var cxh: float = c["cxh"]
	var yh: float = c["yh"]
	var hair: Array[Color] = c["hair"]
	var trim: Array[Color] = c["trim"]
	var bone: Array[Color] = c["bone"]
	var rx: float = 4.4 if female else 4.7
	var wise: bool = int(c["wajah"]) == 3

	var cap_rx: float = rx + 0.6
	var cap_ry: float = 5.6
	var front_clip: float = 1.9
	if gaya == 0:
		cap_rx = rx + 0.8
		cap_ry = 5.8
	elif gaya == 1:
		cap_rx = rx + 0.4
		cap_ry = 5.5
		front_clip = 2.3
	elif gaya == 3:
		cap_rx = rx + 0.25
		cap_ry = 5.35
		front_clip = 2.0
	var clip_y: float = 9999.0
	if pc >= -0.15:
		clip_y = yh - 0.3 - (front_clip - 0.3) * clampf(pc, 0.0, 1.0)
	var cap_cx: float = cxh - ps * 1.2
	var cap_cy: float = yh - 1.5
	_hm_ellipse(img, Vector2(cap_cx, cap_cy), cap_rx, cap_ry, hair, 0.0, 0.15, clip_y, 0.04 if _detail else 0.0)
	if pc < -0.15:
		_hm_ellipse(img, Vector2(cxh, yh + 1.3), rx + 0.4, 4.6, hair, 0.0, 0.18)
	elif ps > 0.35:
		# hair at the back of the head, seen from the side: a lock that hangs from the crown
		# behind the ear (a short one for the crew cut), drawn flat so it does not read as a disc
		var lock_mat: Array[Color] = _hm_mat(hair[0], hair[0].lerp(hair[1], 0.55), hair[1])
		if gaya == 3:
			_hm_capsule(img, Vector2(cxh - ps * 2.6, yh - 0.6), Vector2(cxh - ps * 3.0, yh + 2.2), 2.3, 1.6, lock_mat)
		else:
			_hm_capsule(img, Vector2(cxh - ps * 2.4, yh - 1.0), Vector2(cxh - ps * 3.2, yh + 4.0), 2.6, 1.5, lock_mat)
	_hm_ikal(img, c, cap_cx, cap_cy, cap_rx, cap_ry, clip_y)
	if _detail:
		_hm_helai_rambut(img, c, cap_cx, cap_cy, cap_rx, cap_ry, clip_y)
		_hm_kilau_rambut(img, c, cap_cx, cap_cy, cap_rx, cap_ry, clip_y)

	# fringe
	if pc > 0.3:
		if gaya == 0:
			for i in range(6):
				var k: float = float(i) - 2.5
				var bx: float = cxh + k * 1.1 + ps * 1.0
				var tip := Vector2(cxh + k * 1.9 + ps * 2.0 + (_hash2d(i, 5, 9) - 0.5) * 1.2, yh - 0.6 + _hash2d(i, 6, 9) * 1.4)
				_hm_strand(img, Vector2(bx, yh - 5.4), Vector2(bx + k * 1.0, yh - 3.6), tip, 1.7, 0.4, hair)
		elif gaya == 4:
			for sd in [-1.0, 1.0]:
				for j in range(2):
					var sdf: float = float(sd)
					var jf: float = float(j)
					var tip2 := Vector2(cxh + sdf * (4.2 + jf * 0.3) + ps * 1.5, yh - 0.8 + jf * 0.8)
					_hm_strand(img, Vector2(cxh + sdf * 0.4, yh - 5.6), Vector2(cxh + sdf * 2.6, yh - 5.0), tip2, 1.9, 0.5, hair)
	elif pc > -0.15 and ps > 0.45 and (gaya == 0 or gaya == 4):
		_hm_strand(img, Vector2(cxh + 0.8, yh - 5.6), Vector2(cxh + 3.6, yh - 4.6), Vector2(cxh + rx * ps * 0.9, yh - 1.2), 1.8, 0.5, hair)

	# strands at the side of the face
	var lock_len: float = 0.0
	if gaya == 0:
		lock_len = 15.0 if female else 8.5
	elif gaya == 1:
		lock_len = 3.4
	elif gaya == 4:
		lock_len = 4.6
	if lock_len > 0.0:
		for sd2 in [-1.0, 1.0]:
			var th: float = psi + float(sd2) * 1.45
			if cos(th) < -0.25:
				continue
			var xt: float = cxh + (rx + 0.1) * sin(th)
			var tipy: float = yh - 2.0 + lock_len
			_hm_strand(img, Vector2(xt, yh - 2.2), Vector2(xt + float(sd2) * 0.9, yh + 3.5), Vector2(xt + float(sd2) * 0.8 - ps * 0.6, tipy), 1.7, 0.7, hair)

	# grey at the temples (Wise face)
	if wise:
		var gmat: Array[Color] = _hm_mat(Color("#8b8b94"), Color("#b8b8c2"), Color("#e5e5ea"))
		for sd3 in [-1.0, 1.0]:
			var th3: float = psi + float(sd3) * 1.2
			if cos(th3) > 0.0:
				var xg: float = cxh + (rx + 0.2) * sin(th3)
				_hm_strand(img, Vector2(xg, yh - 4.5), Vector2(xg + float(sd3) * 0.5, yh - 2.5), Vector2(xg + float(sd3) * 0.3, yh + 1.0), 0.9, 0.3, gmat)

	# the signature feature of each hair style
	if gaya == 0:
		for i in range(3):
			var sdw: float = float(i - 1)
			_hm_strand(img, Vector2(cxh + sdw * 2.0, yh - 6.0), Vector2(cxh + sdw * 4.0, yh - 8.0), Vector2(cxh + sdw * 6.2, yh - 6.4 + _hash2d(i, 2, 4)), 0.9, 0.2, hair)
	elif gaya == 1:
		if pc > -0.15:
			var kp: Vector2 = _hm_proj(0.0, yh - 5.9, -3.0, cxh, pc, ps)
			_hm_ellipse(img, kp, 1.6, 1.3, hair, 0.0, 0.1)
			_hm_ellipse(img, kp + Vector2(0.0, 1.0), 1.3, 0.5, trim)
	elif gaya == 2:
		for i in range(7):
			var k2: float = float(i) - 3.0
			var bx2: float = cxh + k2 * 1.35 - ps * 0.8
			var tip3 := Vector2(bx2 + k2 * 1.7, yh - 8.8 + absf(k2) * 0.9 - _hash2d(i, 6, 3) * 1.4)
			_hm_strand(img, Vector2(bx2, yh - 5.0), Vector2(bx2 + k2 * 0.9, yh - 7.4), tip3, 1.6, 0.25, hair)
	elif gaya == 4:
		var segs: int = 9 if female else 6
		var front: bool = pc > -0.2
		var zz: float = 1.8 if front else -2.4
		for sd4 in [-1.0, 1.0]:
			var s4: float = float(sd4)
			for i in range(segs):
				var yy: float = yh + 3.5 + float(i) * 3.2
				var xb: float = s4 * ((4.4 - float(i) * 0.12) if front else (2.6 - float(i) * 0.08))
				var bp: Vector2 = _hm_proj(xb, yy, zz, cxh, pc, ps)
				var alt: float = 0.5 if (i % 2 == 0) else -0.5
				_hm_ellipse(img, bp, 1.5 - float(i) * 0.07, 1.7, hair, alt, 0.1)
				if i == 3:
					_hm_ellipse(img, bp, 1.0, 0.45, bone)
			var tp: Vector2 = _hm_proj(s4 * (3.4 if front else 2.0), yh + 3.5 + float(segs) * 3.2, zz, cxh, pc, ps)
			_hm_ellipse(img, tp, 1.0, 0.8, bone)

	_hm_aksesori_kepala(img, c, chief or gaya >= 2)

## Draws the head accessory (band or laurel) when [param aktif] is true.
func _hm_aksesori_kepala(img: Image, c: Dictionary, aktif: bool) -> void:
	if not aktif:
		return
	# Read the context; nothing is drawn unless the accessory is active
	var era: int = c["era"]
	var psi: float = c["psi"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var cxh: float = c["cxh"]
	var yh: float = c["yh"]
	var trim: Array[Color] = c["trim"]
	var feather: Array[Color] = c["feather"]
	var chief: bool = c["chief"]
	var rx: float = 4.4 if c["female"] else 4.7

	# Era 0: a single feather
	if era == 0:
		var base := Vector2(cxh - 3.2 - ps * 1.0, yh - 4.4)
		_hm_capsule(img, base, base + Vector2(-2.4, -4.6), 0.9, 0.35, feather)
		return

	# Eras 1..3: a headband or laurel ring around the head
	var band_mat: Array[Color] = _hm_mat(Color("#5a0f0f"), Color("#991b1b"), Color("#dc2626")) if era == 1 else trim
	var prev := Vector2.ZERO
	var has_prev: bool = false
	var deg: int = -180
	while deg <= 180:
		var rel: float = deg_to_rad(float(deg))
		var th: float = psi + rel
		if cos(th) > 0.02:
			var p := Vector2(cxh + (rx + 0.3) * sin(th), yh - 2.6 + 0.9 * (1.0 - cos(rel)))
			if has_prev:
				_hm_capsule(img, prev, p, 0.55, 0.55, band_mat)
			prev = p
			has_prev = true
		else:
			has_prev = false
		deg += 14
	# Era 2 front gem
	if era == 2 and pc > 0.2:
		_hm_ellipse(img, Vector2(cxh + rx * ps, yh - 2.5), 0.9, 0.9, _hm_mat(Color("#3b0a0a"), Color("#dc2626"), Color("#fca5a5")))
	# Era 3 chief: crown points
	if era >= 3 and chief and pc > 0.1:
		for i in range(-2, 3):
			var th2: float = psi + float(i) * 0.32
			if cos(th2) > 0.1:
				var tx: float = cxh + (rx + 0.3) * sin(th2)
				_hm_capsule(img, Vector2(tx, yh - 2.9), Vector2(tx, yh - 4.7 + absf(float(i)) * 0.5), 0.5, 0.2, trim)	
	
## Hair for the legacy 64x80 chief drawing, per direction (used only by _gambar_pemain_base).
func _gambar_rambut_64(img: Image, arah: String, hy: float, c_base: Color, c_akar: Color, c_gelap: Color, c_terang: Color, c_kilau: Color) -> void:
	if arah == "samping":
		_oval(img, 30.0, hy + 6.0, 8.2, 5.2, c_base)
		_hair_lock(img, Vector2(24, hy + 7), Vector2(20, hy + 12), Vector2(20, hy + 18), 2.8, c_akar, c_gelap, c_base)
		_hair_lock(img, Vector2(26, hy + 8), Vector2(23, hy + 13), Vector2(24, hy + 18), 2.4, c_akar, c_base, c_terang)
		_hair_lock(img, Vector2(26, hy + 4), Vector2(22, hy), Vector2(19, hy - 2), 2.5, c_gelap, c_base, c_terang)
		_hair_lock(img, Vector2(29, hy + 3), Vector2(27, hy - 2), Vector2(26, hy - 4), 2.7, c_gelap, c_terang, c_kilau)
		_hair_lock(img, Vector2(33, hy + 3), Vector2(34, hy - 2), Vector2(35, hy - 4), 2.5, c_gelap, c_base, c_terang)
		_hair_lock(img, Vector2(35, hy + 5), Vector2(38, hy + 7), Vector2(39, hy + 9), 2.0, c_akar, c_base, c_terang)
		_oval(img, 30.5, hy + 3.8, 5.0, 1.3, c_kilau)
	elif arah == "serong_atas":
		_oval(img, 31.0, hy + 8.5, 8.8, 7.2, c_base)
		_hair_lock(img, Vector2(24, hy + 7), Vector2(21, hy + 13), Vector2(21, hy + 19), 2.5, c_akar, c_gelap, c_base)
		_hair_lock(img, Vector2(28, hy + 8), Vector2(26, hy + 14), Vector2(26, hy + 20), 2.8, c_akar, c_base, c_terang)
		_hair_lock(img, Vector2(32, hy + 8), Vector2(32, hy + 14), Vector2(32, hy + 20), 2.8, c_akar, c_base, c_terang)
		_hair_lock(img, Vector2(36, hy + 7), Vector2(38, hy + 13), Vector2(38, hy + 18), 2.5, c_akar, c_gelap, c_base)
		_hair_lock(img, Vector2(27, hy + 5), Vector2(24, hy + 1), Vector2(22, hy - 2), 2.4, c_gelap, c_base, c_terang)
		_hair_lock(img, Vector2(31, hy + 4), Vector2(31, hy), Vector2(31, hy - 3), 2.6, c_gelap, c_terang, c_kilau)
		_hair_lock(img, Vector2(35, hy + 5), Vector2(38, hy + 1), Vector2(40, hy - 1), 2.3, c_gelap, c_base, c_terang)
		_oval(img, 31.0, hy + 4.5, 6.2, 1.4, c_kilau)
	elif arah == "atas":
		_oval(img, 32.0, hy + 8.5, 9.0, 7.2, c_base)
		_hair_lock(img, Vector2(25, hy + 7), Vector2(23, hy + 13), Vector2(23, hy + 19), 2.6, c_akar, c_gelap, c_base)
		_hair_lock(img, Vector2(29, hy + 8), Vector2(28, hy + 14), Vector2(28, hy + 20), 2.8, c_akar, c_base, c_terang)
		_hair_lock(img, Vector2(35, hy + 8), Vector2(36, hy + 14), Vector2(36, hy + 20), 2.8, c_akar, c_base, c_terang)
		_hair_lock(img, Vector2(39, hy + 7), Vector2(41, hy + 13), Vector2(41, hy + 19), 2.6, c_akar, c_gelap, c_base)
		_hair_lock(img, Vector2(27, hy + 4), Vector2(25, hy), Vector2(23, hy - 3), 2.5, c_gelap, c_base, c_terang)
		_hair_lock(img, Vector2(32, hy + 3), Vector2(32, hy - 1), Vector2(32, hy - 4), 2.7, c_gelap, c_terang, c_kilau)
		_hair_lock(img, Vector2(37, hy + 4), Vector2(39, hy), Vector2(41, hy - 3), 2.5, c_gelap, c_base, c_terang)
		_oval(img, 32.0, hy + 4.2, 6.5, 1.4, c_kilau)
	elif arah == "bawah":
		_oval(img, 32.0, hy + 5.0, 8.8, 4.2, c_base)
		_hair_lock(img, Vector2(24, hy + 6), Vector2(22, hy + 11), Vector2(22, hy + 16), 2.4, c_akar, c_gelap, c_base)
		_hair_lock(img, Vector2(40, hy + 6), Vector2(42, hy + 11), Vector2(42, hy + 16), 2.4, c_akar, c_gelap, c_base)
		_hair_lock(img, Vector2(26, hy + 4), Vector2(24, hy), Vector2(22, hy - 2), 2.3, c_gelap, c_base, c_terang)
		_hair_lock(img, Vector2(30, hy + 3), Vector2(29, hy - 2), Vector2(28, hy - 4), 2.6, c_gelap, c_terang, c_kilau)
		_hair_lock(img, Vector2(34, hy + 3), Vector2(35, hy - 2), Vector2(36, hy - 4), 2.6, c_gelap, c_base, c_terang)
		_hair_lock(img, Vector2(38, hy + 4), Vector2(40, hy), Vector2(42, hy - 2), 2.3, c_gelap, c_base, c_terang)
		_hair_lock(img, Vector2(28, hy + 4), Vector2(27, hy + 7), Vector2(27, hy + 9), 1.8, c_akar, c_base, c_terang)
		_hair_lock(img, Vector2(32, hy + 4), Vector2(32, hy + 7), Vector2(32, hy + 10), 2.0, c_akar, c_base, c_terang)
		_hair_lock(img, Vector2(36, hy + 4), Vector2(37, hy + 7), Vector2(37, hy + 9), 1.8, c_akar, c_base, c_terang)
		_oval(img, 32.0, hy + 3.5, 6.0, 1.2, c_kilau)
	else: # "serong_bawah"
		_oval(img, 30.0, hy + 5.0, 8.5, 4.2, c_base)
		_hair_lock(img, Vector2(23, hy + 6), Vector2(20, hy + 11), Vector2(20, hy + 17), 2.6, c_akar, c_gelap, c_base)
		_hair_lock(img, Vector2(24, hy + 8), Vector2(23, hy + 13), Vector2(24, hy + 17), 2.0, c_akar, c_base, c_terang)
		_hair_lock(img, Vector2(25, hy + 4), Vector2(22, hy), Vector2(20, hy - 2), 2.3, c_gelap, c_base, c_terang)
		_hair_lock(img, Vector2(28, hy + 3), Vector2(27, hy - 2), Vector2(26, hy - 4), 2.6, c_gelap, c_terang, c_kilau)
		_hair_lock(img, Vector2(32, hy + 3), Vector2(33, hy - 2), Vector2(34, hy - 4), 2.5, c_gelap, c_base, c_terang)
		_hair_lock(img, Vector2(36, hy + 4), Vector2(39, hy + 1), Vector2(41, hy - 1), 2.2, c_gelap, c_base, c_terang)
		_hair_lock(img, Vector2(27, hy + 4), Vector2(26, hy + 7), Vector2(26, hy + 9), 1.8, c_akar, c_base, c_terang)
		_hair_lock(img, Vector2(31, hy + 4), Vector2(31, hy + 7), Vector2(32, hy + 10), 2.0, c_akar, c_base, c_terang)
		_hair_lock(img, Vector2(35, hy + 4), Vector2(36, hy + 7), Vector2(37, hy + 9), 1.7, c_akar, c_base, c_terang)
		_oval(img, 30.5, hy + 3.5, 5.5, 1.2, c_kilau)

## Weapon in the hand of the legacy 64x80 chief drawing, by era (used only by _gambar_pemain_base).
func _gambar_senjata_64(img: Image, hand_pos: Vector2, serang: bool, arah: String, era: int) -> void:
	var gagang := Color("#63391b")
	var gagang_hi := Color("#965c33")
	var kepala := Color("#7d4c2a") if era == 0 else (Color("#8c96a0") if era == 1 else Color("#d98234"))
	var kepala_hi := Color("#ab6e43") if era == 0 else (Color("#cfd8e0") if era == 1 else Color("#ffd875"))

	if arah == "serong_atas" or arah == "atas":
		var tip: Vector2 = hand_pos + (Vector2(8, -16) if serang else Vector2(4, -14))
		_tapered_limb(img, hand_pos, tip, 1.4, 1.8, gagang, gagang.darkened(0.25), gagang_hi)
		_oval(img, tip.x, tip.y, 3.8, 3.2, kepala)
		_oval(img, tip.x - 1, tip.y - 1, 2.0, 1.8, kepala_hi)
		return

	if serang:
		var tip: Vector2 = hand_pos + Vector2(14, -6)
		_tapered_limb(img, hand_pos, tip, 1.5, 2.0, gagang, gagang.darkened(0.25), gagang_hi)
		_oval(img, tip.x, tip.y, 4.5, 3.8, kepala)
		_oval(img, tip.x + 1, tip.y - 1, 2.5, 2.2, kepala_hi)
		_hair_lock(img, tip + Vector2(2, -7), tip + Vector2(7, 0), tip + Vector2(2, 8), 1.5, Color(1, 1, 0.85, 0.5), Color(1, 1, 0.9, 0.75), Color(1, 1, 1, 0.9))
	else:
		var tip: Vector2 = hand_pos + Vector2(7, 11)
		_tapered_limb(img, hand_pos - Vector2(2, 3), tip, 1.3, 1.9, gagang, gagang.darkened(0.25), gagang_hi)
		_oval(img, tip.x, tip.y, 3.8, 3.2, kepala)
		_oval(img, tip.x + 1, tip.y - 1, 2.0, 1.8, kepala_hi)

# ---------- World sprites by name: resources, trees, fauna, icons and legacy buildings ----------
## Original sprite factory: a big match on [param sprite_name] that draws trees, resources, ores,
## icons, fauna, ladders of simple buildings and the campfire. Reached from _build_sprite when no
## newer drawer or CityArt handles the name; results are cached.
func _get_sprite_lama(sprite_name: String) -> ImageTexture:
	if _cache.has(sprite_name):
		return _cache[sprite_name]

	# One branch per sprite name; each draws its texture, which is cached at the end
	var tex: ImageTexture
	match sprite_name:
		"kayu", "kayu_0":
			tex = _buat_pohon_oak()
		"kayu_1":
			tex = _buat_pohon_pinus()
		"kayu_2":
			tex = _buat_pohon_beringin()
		"kayu_3":
			tex = _buat_pohon_birch()
		"kayu_4":
			tex = _buat_pohon_pakis_purba()
		"kayu_5":
			tex = _buat_pohon_dedalu()

		"makanan", "makanan_0":   # Red toothed berry bush (68x58)
			tex = _buat_semak_berry(0)
		"makanan_1":   # Wild purple/gold berry bush (64x52)
			tex = _buat_semak_berry(1)
			
		"icon_warga":
			tex = _buat_ikon_warga()
		"icon_relasi":
			tex = _buat_ikon_relasi()
			
		"icon_kayu":
			tex = _buat_ikon_kayu()
		"icon_batu":
			tex = _buat_ikon_batu()
		"icon_makanan":
			tex = _buat_ikon_makanan()
		"icon_tembaga":   # orange copper nugget with green patina
			tex = _buat_ikon_nugget(Color("#6e300f"), Color("#c0651f"), Color("#e8923f"), Color("#ffd08a"), Color("#3fbf8a"))
		"icon_besi":   # dark grey rusty iron ingot
			tex = _buat_ikon_batang(Color("#9aa6b4"), Color("#566170"), Color("#2f3742"), Color("#dfe7f0"), Color("#a0462a"))
		"icon_emas":   # shiny gold ingot
			tex = _buat_ikon_batang(Color("#ffe27a"), Color("#e0a912"), Color("#9a6a08"), Color("#fff8c8"), Color("#fff1a0"))
		"icon_serat":
			tex = _buat_ikon_serat()
		"icon_kulit":
			tex = _buat_ikon_kulit()
		"icon_tulang":
			tex = _buat_ikon_tulang()
		"icon_batu_api":
			tex = _buat_ikon_batu_api()
		"icon_tanah_liat":
			tex = _buat_ikon_tanah_liat()
		"icon_getah":
			tex = _buat_ikon_getah()
		"icon_tas":
			tex = _buat_ikon_tas()

		"bijih_tembaga":   # mossy rock with orange-green copper veins (40x32)
			tex = _buat_bijih([Color("#d9772b"), Color("#8a3f14"), Color("#f4b25c")], Color("#3fbf8a"), Color("#9af0c8"))
		"bijih_besi":   # mossy rock with rust-red iron veins (40x32)
			tex = _buat_bijih([Color("#8f3b26"), Color("#4a190f"), Color("#c2603f")], Color("#6b2a1c"), Color("#d98a6a"))
		"bijih_emas":   # mossy rock with bright yellow gold glints (40x32)
			tex = _buat_bijih([Color("#f5c518"), Color("#a8780a"), Color("#fff3a0")], Color("#ffe14d"), Color("#ffffff"))

		"icon_hati":
			tex = _buat_ikon_hati()
		"icon_daging":
			tex = _buat_ikon_daging()
		"fauna_kelinci_1":
			tex = _buat_fauna_kelinci(0)
		"fauna_kelinci_2":
			tex = _buat_fauna_kelinci(1)
		"fauna_ayam_1":
			tex = _buat_fauna_ayam(0)
		"fauna_ayam_2":
			tex = _buat_fauna_ayam(1)
		"fauna_rusa_1":
			tex = _buat_fauna_rusa(0)
		"fauna_rusa_2":
			tex = _buat_fauna_rusa(1)
		"fauna_babi_1":
			tex = _buat_fauna_babi(0)
		"fauna_babi_2":
			tex = _buat_fauna_babi(1)
		"fauna_serigala_1":
			tex = _buat_fauna_serigala(0)
		"fauna_serigala_2":
			tex = _buat_fauna_serigala(1)
		"fauna_mamut_1":
			tex = _buat_fauna_mamut(0)
		"fauna_mamut_2":
			tex = _buat_fauna_mamut(1)
		"fauna_singa_gua_1":
			tex = _buat_fauna_singa_gua(0)
		"fauna_singa_gua_2":
			tex = _buat_fauna_singa_gua(1)
		"fauna_beruang_gua_1":
			tex = _buat_fauna_beruang_gua(0)
		"fauna_beruang_gua_2":
			tex = _buat_fauna_beruang_gua(1)
		"fauna_badak_berbulu_1":
			tex = _buat_fauna_badak_berbulu(0)
		"fauna_badak_berbulu_2":
			tex = _buat_fauna_badak_berbulu(1)
		"fauna_harimau_1":
			tex = _buat_fauna_harimau(0)
		"fauna_harimau_2":
			tex = _buat_fauna_harimau(1)

		"pakis_hutan":   # Forest-floor fern (52x40)
			var k := _buat_kanvas(52, 40)
			var img: Image = k["img"]
			_oval(img, 26.0, 35.0, 18.0, 3.5, Color(0.06, 0.14, 0.05, 0.30))
			var fern_pal: Array[Color] = [
				Color("#133018"), Color("#205226"), Color("#368234"), Color("#63b842"), Color("#9ee05a")
			]
			_pelepah_pakis(img, Vector2(26, 34), Vector2(6, 22), 7.0, fern_pal)
			_pelepah_pakis(img, Vector2(26, 34), Vector2(46, 22), 7.0, fern_pal)
			_pelepah_pakis(img, Vector2(26, 33), Vector2(11, 12), 6.5, fern_pal)
			_pelepah_pakis(img, Vector2(26, 33), Vector2(41, 12), 6.5, fern_pal)
			_pelepah_pakis(img, Vector2(26, 32), Vector2(26, 8), 6.0, fern_pal)
			_apply_selout(img)
			tex = ImageTexture.create_from_image(img)

		"bunga_liar":   # Wild flower cluster (32x26)
			var k := _buat_kanvas(32, 26)
			var img: Image = k["img"]
			var px: Callable = k["px"]
			var pal: Array[Color] = [
				Color("#16361c"), Color("#235728"), Color("#388535"), Color("#63b844"), Color("#9ee05a")
			]
			_rumpun_daun_organik(img, 16.0, 18.0, 11.0, 6.0, pal, 42)
			for f in [Vector2i(10, 14), Vector2(16, 11), Vector2(22, 15), Vector2(14, 18)]:
				px.call("#f472b6", f.x, f.y, 3, 2)
				px.call("#fef08a", f.x + 1, f.y, 1, 1)
			tex = ImageTexture.create_from_image(img)

		"batu":   # Large mossy boulder (72x60)
			var k := _buat_kanvas(72, 60)
			var img: Image = k["img"]
			_oval(img, 36.0, 52.0, 31.0, 6.5, Color(0.08, 0.14, 0.12, 0.36))
			_poly(img, [
				Vector2(8, 49), Vector2(11, 31), Vector2(22, 18),
				Vector2(42, 15), Vector2(58, 26), Vector2(64, 46),
				Vector2(55, 53), Vector2(16, 53)
			], Color("#495159"))
			_poly(img, [
				Vector2(12, 44), Vector2(15, 29), Vector2(25, 18),
				Vector2(42, 16), Vector2(55, 26), Vector2(58, 41),
				Vector2(45, 46), Vector2(20, 46)
			], Color("#6c7682"))
			_poly(img, [
				Vector2(18, 34), Vector2(22, 22), Vector2(38, 18),
				Vector2(49, 25), Vector2(44, 34), Vector2(26, 36)
			], Color("#94a0ad"))
			_poly(img, [
				Vector2(24, 26), Vector2(28, 20), Vector2(39, 20), Vector2(35, 26)
			], Color("#c2cdd9"))
			_tapered_limb(img, Vector2(35, 28), Vector2(31, 45), 1.2, 0.8, Color("#2c3136"), Color("#2c3136"), Color("#2c3136"))
			_tapered_limb(img, Vector2(46, 30), Vector2(51, 44), 1.1, 0.7, Color("#2c3136"), Color("#2c3136"), Color("#2c3136"))
			var moss_pal: Array[Color] = [
				Color("#1d4522"), Color("#2b6630"), Color("#43943c"), Color("#70c44b"), Color("#a3e362")
			]
			_rumpun_daun_organik(img, 17.0, 46.0, 9.0, 4.5, moss_pal, 11)
			_rumpun_daun_organik(img, 53.0, 45.0, 8.5, 4.2, moss_pal, 22)
			_rumpun_daun_organik(img, 26.0, 21.0, 6.5, 3.0, moss_pal, 33)
			_apply_selout(img)
			tex = ImageTexture.create_from_image(img)

		"tunggul":   # Old tree stump (44x36)
			var k := _buat_kanvas(44, 36)
			var img: Image = k["img"]
			var px: Callable = k["px"]
			_oval(img, 22.0, 30.0, 17.0, 4.5, Color(0.08, 0.16, 0.06, 0.32))
			_poly(img, [
				Vector2(11, 29), Vector2(14, 15), Vector2(30, 15),
				Vector2(33, 29), Vector2(27, 32), Vector2(17, 32)
			], Color("#543017"))
			px.call("#784824", 16, 17, 10, 13)
			px.call("#9c6234", 18, 18, 4, 11)
			_oval(img, 22.0, 15.0, 8.5, 3.8, Color("#deb078"))
			_oval(img, 22.0, 15.0, 5.5, 2.3, Color("#b5814a"))
			_oval(img, 22.0, 15.0, 2.5, 1.0, Color("#85562b"))
			_apply_selout(img)
			tex = ImageTexture.create_from_image(img)

		"kayu_tumbang":   # Fallen mossy log (76x36)
			var k := _buat_kanvas(76, 36)
			var img: Image = k["img"]
			var px: Callable = k["px"]
			_oval(img, 38.0, 29.0, 34.0, 5.0, Color(0.08, 0.16, 0.06, 0.34))
			px.call("#472712", 10, 14, 56, 15)
			px.call("#6e4020", 10, 15, 56, 11)
			px.call("#945a32", 12, 16, 52, 5)
			for gx in range(14, 62, 7):
				px.call("#3b1f0d", gx, 18, 5, 1)
				px.call("#3b1f0d", gx + 2, 23, 4, 1)
			_oval(img, 10.0, 21.5, 4.5, 7.5, Color("#d9aa73"))
			_oval(img, 10.0, 21.5, 2.5, 4.5, Color("#9e6b3b"))
			_oval(img, 66.0, 21.5, 4.5, 7.5, Color("#543017"))
			var moss_pal: Array[Color] = [
				Color("#1d4522"), Color("#2b6630"), Color("#43943c"), Color("#70c44b"), Color("#a3e362")
			]
			_rumpun_daun_organik(img, 28.0, 15.0, 10.0, 4.5, moss_pal, 55)
			_rumpun_daun_organik(img, 48.0, 16.0, 8.0, 3.8, moss_pal, 66)
			_apply_selout(img)
			tex = ImageTexture.create_from_image(img)

		"jembatan":
			var k := _buat_kanvas(48, 32)
			var px: Callable = k["px"]
			px.call("#2e190b", 4, 4, 40, 24)
			for y in range(5, 27, 3):
				px.call("#784824", 5, y, 38, 2)
				px.call("#9c6234", 6, y, 36, 1)
			px.call("#4a2912", 2, 2, 44, 3)
			px.call("#8c552b", 3, 2, 42, 1)
			px.call("#4a2912", 2, 27, 44, 3)
			px.call("#8c552b", 3, 27, 42, 1)
			for post_x in [2, 42]:
				for post_y in [1, 25]:
					px.call("#2e190b", post_x, post_y, 4, 6)
					px.call("#b57643", post_x + 1, post_y + 1, 2, 2)
			tex = ImageTexture.create_from_image(k["img"])


		"api_unggun", "api_unggun_0":
			tex = _buat_api_unggun_frame(0)
		"api_unggun_1":
			tex = _buat_api_unggun_frame(1)
		"api_unggun_2":
			tex = _buat_api_unggun_frame(2)
		"api_unggun_3":
			tex = _buat_api_unggun_frame(3)
		"api_unggun_4":
			tex = _buat_api_unggun_frame(4)
		"api_unggun_5":
			tex = _buat_api_unggun_frame(5)

		"tenda_purba":
			tex = _buat_tenda_purba()

		"gubuk_kayu":
			var k := _buat_kanvas(48, 44)
			var img: Image = k["img"]
			var px: Callable = k["px"]
			_oval(img, 24.0, 40.0, 21.0, 4.0, Color(0.1, 0.15, 0.08, 0.35))
			px.call("#4a2912", 7, 21, 34, 18)
			px.call("#8c552b", 8, 22, 32, 16)
			for by in range(25, 37, 4):
				px.call("#5c361a", 8, by, 32, 1)
			px.call("#291609", 20, 26, 8, 12)
			px.call("#ffd24c", 11, 26, 5, 4)
			for row in range(16):
				var hw: int = int(6 + row * 1.1)
				var straw := "#e3b22b" if row % 3 != 0 else "#b8881a"
				px.call("#523a08", 24 - hw - 1, 6 + row, (hw + 1) * 2, 1)
				px.call(straw, 24 - hw, 6 + row, hw * 2, 1)
			tex = ImageTexture.create_from_image(img)

		"ladang_berry":
			var k := _buat_kanvas(48, 36)
			var px: Callable = k["px"]
			px.call("#4a2912", 2, 4, 44, 28)
			px.call("#734423", 4, 6, 40, 24)
			for ry in [8, 16, 24]:
				px.call("#3d2210", 6, ry, 36, 4)
				for cx in range(9, 39, 7):
					px.call("#26592b", cx, ry - 2, 5, 5)
					px.call("#67b543", cx + 1, ry - 2, 3, 3)
					px.call("#ef4444", cx + 1, ry + 1, 2, 2)
			tex = ImageTexture.create_from_image(k["img"])

		"bengkel_perunggu":
			var k := _buat_kanvas(48, 44)
			var img: Image = k["img"]
			var px: Callable = k["px"]
			_oval(img, 24.0, 40.0, 21.0, 4.0, Color(0.1, 0.15, 0.08, 0.35))
			px.call("#3a4047", 7, 21, 34, 18)
			px.call("#78838f", 8, 22, 32, 16)
			px.call("#24272b", 19, 26, 10, 12)
			px.call("#f97316", 21, 30, 6, 8)
			px.call("#fef08a", 22, 32, 4, 5)
			for row in range(16):
				var hw: int = int(6 + row * 1.1)
				var bronze := "#d47e35" if row % 3 != 0 else "#96511c"
				px.call("#3d1f0a", 24 - hw - 1, 6 + row, (hw + 1) * 2, 1)
				px.call(bronze, 24 - hw, 6 + row, hw * 2, 1)
			tex = ImageTexture.create_from_image(img)

		"bengkel_batu_hitam":
			# Local road workshop: a knapping hut of black volcanic stone on a bone-pole
			# frame under a hide roof, lit by a cold blue-violet glow. Same 48x44 canvas as the
			# bronze workshop so both place on the same footprint.
			var k := _buat_kanvas(48, 44)
			var img: Image = k["img"]
			var px: Callable = k["px"]
			_oval(img, 24.0, 40.0, 21.0, 4.0, Color(0.1, 0.15, 0.08, 0.35))
			px.call("#0b0a10", 6, 22, 36, 18)
			for by in range(3):
				for bx in range(4):
					var ox: int = 7 + bx * 9 + (4 if by % 2 == 1 else 0)
					var bw: int = mini(8, 42 - ox)
					if bw <= 0:
						continue
					px.call("#2a2540" if (bx + by) % 2 == 0 else "#1c1a28", ox, 23 + by * 6, bw, 5)
					px.call("#4b4670", ox, 23 + by * 6, bw, 1)
			px.call("#05040a", 19, 27, 10, 13)
			px.call("#6d5bd0", 21, 31, 6, 7)
			px.call("#c4b5fd", 23, 33, 2, 4)
			for pole_x in [7, 40]:
				px.call("#e8dcc0", pole_x, 10, 2, 13)
				px.call("#9a8c70", pole_x + 1, 10, 1, 13)
			for row in range(14):
				var hw: int = int(5 + row * 1.35)
				var hide := "#6b4a3a" if row % 4 != 0 else "#3f2a20"
				px.call("#1a0f0a", 24 - hw - 1, 8 + row, (hw + 1) * 2, 1)
				px.call(hide, 24 - hw, 8 + row, hw * 2, 1)
			px.call("#0e0c16", 22, 3, 4, 6)
			px.call("#8a8ae6", 23, 4, 1, 4)
			tex = ImageTexture.create_from_image(img)

		"rumah_purba":
			tex = _buat_rumah_purba()
		"rumah_panggung":
			tex = _buat_rumah_panggung()
		"rumah_batu":
			tex = _buat_rumah_batu()
		"lumbung_desa":
			tex = _buat_lumbung_desa()
		"rumah_joglo":
			tex = _buat_rumah_joglo()
		"rumah_bangsawan":
			tex = _buat_rumah_bangsawan()
		"benteng_desa":
			tex = _buat_benteng_desa()
		_:
			var k := _buat_kanvas(16, 16)
			tex = ImageTexture.create_from_image(k["img"])

	_cache[sprite_name] = tex
	return tex

# ---------- Technology icons (32x32, procedural, cached per id) ----------
## Logical size (px) of a tech-tree icon; the texture is drawn at ART_SCALE and shown at this size.
const TECH_ICON_SIZE: int = 32
## Tech ids that have a hand-drawn icon; any other id gets the neutral "?" icon.
const TECH_ICON_IDS: Array[String] = [
	"perkakas_batu", "pembagian_kerja", "konstruksi_awal", "senjata_primitif",
	"asah_batu", "logistik_desa", "arsitektur_panggung", "pondasi_batu", "tombak_asah",
	"metalurgi_perunggu", "kerajinan_obsidian", "ahli_tebang", "peleburan_besi", "senjata_perunggu", "arsitektur_joglo",
	"tempa_besi", "senjata_besi", "arsitektur_benteng"
]

## 32x32 pixel-art icon for one technology, drawn procedurally and cached per id. An unknown [param tech_id]
## returns a neutral "?" icon (never an empty texture). Called by TechTreeScreen.gd and CraftingTechUI.gd.
func get_tech_icon(tech_id: String) -> ImageTexture:
	var key: String = "tech_icon:" + (tech_id if tech_id in TECH_ICON_IDS else "_fallback")
	if _cache.has(key):
		return _cache[key]
	# Drawn at ART_SCALE, shown at TECH_ICON_SIZE
	var tex: ImageTexture = _draw_hd(func() -> ImageTexture: return _build_tech_icon(tech_id))
	_cache[key] = tex
	return tex

## Draws one tech icon at the current art scale (see get_tech_icon; shown at TECH_ICON_SIZE).
func _build_tech_icon(tech_id: String) -> ImageTexture:
	var k := _buat_kanvas(TECH_ICON_SIZE, TECH_ICON_SIZE)
	var img: Image = k["img"]
	# One drawer per tech id; unknown ids get the neutral icon
	match tech_id:
		"perkakas_batu": _ikon_perkakas_batu(img)
		"pembagian_kerja": _ikon_pembagian_kerja(img)
		"konstruksi_awal": _ikon_konstruksi_awal(img)
		"senjata_primitif": _ikon_senjata_primitif(img)
		"asah_batu": _ikon_asah_batu(img)
		"logistik_desa": _ikon_logistik_desa(img)
		"arsitektur_panggung": _ikon_arsitektur_panggung(img)
		"pondasi_batu": _ikon_pondasi_batu(img)
		"tombak_asah": _ikon_tombak_asah(img)
		"metalurgi_perunggu": _ikon_metalurgi_perunggu(img)
		"kerajinan_obsidian": _ikon_kerajinan_obsidian(img)
		"ahli_tebang": _ikon_ahli_tebang(img)
		"peleburan_besi": _ikon_peleburan_besi(img)
		"senjata_perunggu": _ikon_senjata_perunggu(img)
		"arsitektur_joglo": _ikon_arsitektur_joglo(img)
		"tempa_besi": _ikon_tempa_besi(img)
		"senjata_besi": _ikon_senjata_besi(img)
		"arsitektur_benteng": _ikon_arsitektur_benteng(img)
		_: _ikon_tech_netral(img)
	# Shade and outline like every other sprite
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Fills a rectangle in world pixels (scaled by _s) on an icon image.
func _ik_rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	var r: Rect2i = Rect2i(x * _s, y * _s, w * _s, h * _s).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if r.has_area():
		img.fill_rect(r, col)

## Sets single world pixels at the points [param pts] on an icon image.
func _ik_pts(img: Image, pts: Array, col: Color) -> void:
	for p in pts:
		_set_px(img, int(p.x), int(p.y), col)

## Simple person (head + body) for the division-of-labour icon.
func _ik_orang(img: Image, cx: float, cy: float, baju: Color, kulit: Color, rambut: Color) -> void:
	var tengah: int = int(cx)
	_ik_rect(img, tengah - 3, int(cy) + 5, 3, 5, kulit.darkened(0.25))
	_ik_rect(img, tengah + 1, int(cy) + 5, 3, 5, kulit.darkened(0.25))
	var badan: Array[Vector2] = [Vector2(cx - 4, cy - 2), Vector2(cx + 4, cy - 2), Vector2(cx + 5, cy + 6), Vector2(cx - 5, cy + 6)]
	_poly(img, badan, baju)
	_oval(img, cx, cy - 5.5, 3.2, 3.4, kulit)
	_oval(img, cx, cy - 7.2, 3.3, 2.0, rambut)

## Trapezoid metal bar (bronze icons).
func _ik_batang(img: Image, x: int, y: int, w: int, h: int, c_top: Color, c_mid: Color, c_dark: Color) -> void:
	var pts: Array[Vector2] = [Vector2(x + 2, y), Vector2(x + w - 2, y), Vector2(x + w, y + h), Vector2(x, y + h)]
	_poly(img, pts, c_mid)
	_ik_rect(img, x + 2, y, w - 4, 2, c_top)
	_ik_rect(img, x, y + h - 1, w + 1, 1, c_dark)

## Tech icon "perkakas_batu" (stone tools).
func _ikon_perkakas_batu(img: Image) -> void:
	var wd := Color("#8a5229")
	_tapered_limb(img, Vector2(6, 27), Vector2(21, 11), 1.8, 1.8, wd, Color("#55301a"), Color("#b97c46"))
	var head: Array[Vector2] = [Vector2(15, 5), Vector2(26, 3), Vector2(30, 11), Vector2(23, 16), Vector2(17, 12)]
	_poly(img, head, Color("#454e59"))
	var head2: Array[Vector2] = [Vector2(16.5, 6), Vector2(25, 4.5), Vector2(28, 10.5), Vector2(22.5, 14), Vector2(18.5, 11)]
	_poly(img, head2, Color("#6c7886"))
	_ik_pts(img, [Vector2(18, 6), Vector2(20, 5), Vector2(22, 5), Vector2(24, 5)], Color("#b9c6d6"))
	var rope := Color("#e0c78e")
	_ik_rect(img, 18, 12, 5, 1, rope)
	_ik_rect(img, 17, 14, 5, 1, rope)

## Tech icon "pembagian_kerja" (division of labour: several people).
func _ikon_pembagian_kerja(img: Image) -> void:
	_ik_orang(img, 16, 12, Color("#2b5da3"), Color("#e8b48a"), Color("#2c2933"))
	_ik_orang(img, 8, 20, Color("#d97a2b"), Color("#cc8e60"), Color("#6e4936"))
	_ik_orang(img, 24, 20, Color("#388a48"), Color("#f7d3ae"), Color("#8a4822"))

## Tech icon "konstruksi_awal" (early construction).
func _ikon_konstruksi_awal(img: Image) -> void:
	var bark := Color("#874d27")
	var dark := Color("#4a2812")
	var hi := Color("#b57a45")
	for i in range(4):
		var y: float = 8.0 + float(i) * 5.5
		var x0: float = 3.0 if i % 2 == 0 else 6.0
		var x1: float = 27.0 if i % 2 == 0 else 29.0
		_tapered_limb(img, Vector2(x0 + 2.5, y), Vector2(x1 - 2.5, y), 2.7, 2.7, bark, dark, hi)
		_oval(img, x0 + 2.5, y, 2.4, 2.7, Color("#d49659"))
		_oval(img, x0 + 2.5, y, 1.2, 1.4, Color("#f2c48d"))
	_ik_rect(img, 27, 5, 2, 4, dark)

## Tech icon "senjata_primitif" (primitive weapons).
func _ikon_senjata_primitif(img: Image) -> void:
	var wd := Color("#8a5229")
	var wdk := Color("#55301a")
	var wh := Color("#b97c46")
	_tapered_limb(img, Vector2(5, 28), Vector2(24, 7), 1.3, 1.3, wd, wdk, wh)
	var tip: Array[Vector2] = [Vector2(21.5, 6), Vector2(25.5, 9.5), Vector2(29, 1.5)]
	_poly(img, tip, Color("#aab7c7"))
	_tapered_limb(img, Vector2(27, 28), Vector2(11, 12), 1.2, 2.6, Color("#9a5f33"), wdk, wh)
	_oval(img, 9.5, 10, 4.6, 4.2, Color("#454e59"))
	_oval(img, 9, 9.3, 3.6, 3.2, Color("#687482"))
	_oval(img, 8, 8.3, 1.6, 1.2, Color("#b9c6d6"))

## Tech icon "asah_batu" (stone sharpening).
func _ikon_asah_batu(img: Image) -> void:
	_oval(img, 16, 23, 13, 5, Color("#252a30"))
	_oval(img, 16, 21.5, 13, 5, Color("#454e59"))
	_oval(img, 16, 20.5, 11, 3.6, Color("#919fb0"))
	var blade: Array[Vector2] = [Vector2(8, 18), Vector2(20, 9), Vector2(25, 13), Vector2(16, 20)]
	_poly(img, blade, Color("#687482"))
	var blade2: Array[Vector2] = [Vector2(10, 17.5), Vector2(20, 10.5), Vector2(22.5, 12.5), Vector2(15, 18.5)]
	_poly(img, blade2, Color("#d3dde9"))
	var spark := Color("#fff3b0")
	for c in [Vector2(26, 6), Vector2(6, 8)]:
		_ik_pts(img, [c, c + Vector2(1, 0), c + Vector2(-1, 0), c + Vector2(0, 1), c + Vector2(0, -1)], spark)
	_ik_pts(img, [Vector2(23, 4), Vector2(9, 12)], spark)

## Tech icon "logistik_desa" (village logistics: jar and sack).
func _ikon_logistik_desa(img: Image) -> void:
	# Clay jar
	_oval(img, 12, 20, 9, 9, Color("#6e3a1e"))
	_oval(img, 11.5, 19.5, 8, 8, Color("#a05a2c"))
	_oval(img, 9.5, 17, 3, 3.5, Color("#c98550"))
	_ik_rect(img, 8, 8, 8, 4, Color("#a05a2c"))
	_oval(img, 12, 8, 6, 2.2, Color("#6e3a1e"))
	_oval(img, 12, 8, 4.6, 1.5, Color("#e3b94d"))
	_ik_rect(img, 7, 14, 10, 1, Color("#6e3a1e"))
	# Grain sack
	_oval(img, 24, 23, 6, 6, Color("#8c7347"))
	_oval(img, 23.5, 22.5, 5, 5, Color("#cdb383"))
	_ik_rect(img, 22, 16, 5, 3, Color("#cdb383"))
	_ik_rect(img, 21, 18, 7, 1, Color("#6e3a1e"))
	_ik_pts(img, [Vector2(5, 28), Vector2(7, 29), Vector2(9, 28), Vector2(27, 29)], Color("#e3b94d"))

## Tech icon "arsitektur_panggung" (stilt house).
func _ikon_arsitektur_panggung(img: Image) -> void:
	for x in [8, 15, 22]:
		_ik_rect(img, x, 19, 2, 11, Color("#5a3219"))
	_ik_rect(img, 3, 28, 26, 1, Color("#3b4a2a"))
	_ik_rect(img, 6, 18, 20, 2, Color("#874d27"))
	_ik_rect(img, 8, 11, 16, 7, Color("#b57a45"))
	_ik_rect(img, 14, 12, 4, 6, Color("#3a2010"))
	var atap: Array[Vector2] = [Vector2(3, 12), Vector2(16, 2), Vector2(29, 12)]
	_poly(img, atap, Color("#c9a24a"))
	_ik_pts(img, [Vector2(9, 9), Vector2(12, 7), Vector2(20, 7), Vector2(23, 9)], Color("#8a6a22"))
	_tapered_limb(img, Vector2(3, 29), Vector2(8, 19), 0.7, 0.7, Color("#8a5229"), Color("#55301a"), Color("#b97c46"))

## Tech icon "pondasi_batu" (stone foundation).
func _ikon_pondasi_batu(img: Image) -> void:
	_ik_rect(img, 2, 4, 28, 24, Color("#2a2f37"))
	var baris: Array = [
		[4, [[2, 13], [16, 14]]],
		[12, [[2, 7], [10, 12], [23, 7]]],
		[20, [[2, 10], [13, 8], [22, 8]]]
	]
	for b in baris:
		var y: int = int(b[0])
		for blk in b[1]:
			var x: int = int(blk[0])
			var w: int = int(blk[1])
			_ik_rect(img, x, y, w, 7, Color("#687482"))
			_ik_rect(img, x, y, w, 2, Color("#9aa8ba"))
			_ik_rect(img, x, y + 6, w, 1, Color("#454e59"))
	_ik_rect(img, 2, 27, 28, 1, Color("#454e59"))

## Tech icon "tombak_asah" (sharpened spear).
func _ikon_tombak_asah(img: Image) -> void:
	_tapered_limb(img, Vector2(9, 29), Vector2(16, 11), 1.3, 1.3, Color("#8a5229"), Color("#55301a"), Color("#b97c46"))
	var daun: Array[Vector2] = [Vector2(17, 1), Vector2(21.5, 8), Vector2(16.5, 14), Vector2(11.5, 8)]
	_poly(img, daun, Color("#687482"))
	var daun2: Array[Vector2] = [Vector2(17, 3), Vector2(19.5, 8), Vector2(16.5, 12), Vector2(14, 8)]
	_poly(img, daun2, Color("#c3cfdd"))
	_ik_rect(img, 15, 14, 3, 1, Color("#e0c78e"))
	_ik_rect(img, 15, 16, 3, 1, Color("#e0c78e"))
	# wooden bow and its string
	for i in range(0, 25):
		var t: float = float(i) / 24.0
		var ang: float = lerpf(-1.25, 1.25, t)
		_set_px(img, int(round(23.0 + 6.0 * cos(ang))), int(round(16.0 + 11.0 * sin(ang))), Color("#9a5f33"))
		_set_px(img, int(round(24.0 + 6.0 * cos(ang))), int(round(16.0 + 11.0 * sin(ang))), Color("#6a3d1e"))
	for yy in range(5, 28):
		_set_px(img, 25, yy, Color("#e8e0c8"))

## Tech icon "metalurgi_perunggu" (bronze metallurgy: bars and molten metal).
func _ikon_metalurgi_perunggu(img: Image) -> void:
	var top := Color("#f0b062")
	var mid := Color("#d47e35")
	var dark := Color("#8a4c18")
	_ik_batang(img, 3, 19, 13, 8, top, mid, dark)
	_ik_batang(img, 16, 19, 13, 8, top, mid, dark)
	_ik_batang(img, 9, 11, 14, 8, top, mid, dark)
	# molten metal drops and sparks
	_oval(img, 16, 5.5, 1.6, 2.2, Color("#ffb347"))
	_set_px(img, 16, 3, Color("#fff3b0"))
	_ik_pts(img, [Vector2(7, 8), Vector2(25, 7), Vector2(5, 14)], Color("#ffd27a"))

## Shiny black obsidian blade on a bone handle plus small flakes (local road).
func _ikon_kerajinan_obsidian(img: Image) -> void:
	var gelap := Color("#14121c")
	var tengah := Color("#2c2840")
	var kilau := Color("#8f8fe8")
	var putih := Color("#e4e6ff")
	var tulang := Color("#e8dcc0")
	var tulang_gelap := Color("#b9a67e")
	# bone handle with lashing
	_ik_rect(img, 5, 24, 5, 3, tulang)
	_ik_rect(img, 3, 27, 4, 3, tulang_gelap)
	_ik_rect(img, 7, 22, 4, 2, Color("#6b4423"))
	# main blade
	var bilah: Array[Vector2] = [Vector2(8, 24), Vector2(13, 11), Vector2(23, 3), Vector2(20, 14), Vector2(12, 25)]
	_poly(img, bilah, gelap)
	var faset: Array[Vector2] = [Vector2(13, 11), Vector2(23, 3), Vector2(16, 14)]
	_poly(img, faset, tengah)
	_ik_pts(img, [Vector2(14, 10), Vector2(16, 8), Vector2(18, 7), Vector2(20, 5), Vector2(22, 4)], kilau)
	_set_px(img, 17, 8, putih)
	# small flakes
	var serpih: Array[Vector2] = [Vector2(23, 18), Vector2(28, 20), Vector2(26, 26), Vector2(22, 23)]
	_poly(img, serpih, gelap)
	_ik_pts(img, [Vector2(24, 19), Vector2(26, 20)], kilau)
	_set_px(img, 25, 19, putih)

## Tech icon "ahli_tebang" (lumberjack: axe stuck in a log).
func _ikon_ahli_tebang(img: Image) -> void:
	_ik_rect(img, 7, 17, 17, 11, Color("#6b3d1d"))
	_ik_rect(img, 9, 17, 5, 11, Color("#874d27"))
	_ik_rect(img, 16, 19, 1, 8, Color("#4a2812"))
	_ik_rect(img, 20, 20, 1, 7, Color("#4a2812"))
	_oval(img, 15.5, 17, 8.5, 4, Color("#4a2812"))
	_oval(img, 15.5, 16.5, 7.5, 3.3, Color("#d49659"))
	_oval(img, 15.5, 16.5, 4.5, 1.9, Color("#f2c48d"))
	_oval(img, 15.5, 16.5, 1.8, 0.9, Color("#b57a45"))
	# embedded axe
	_tapered_limb(img, Vector2(26, 4), Vector2(18, 14), 1.3, 1.3, Color("#8a5229"), Color("#55301a"), Color("#b97c46"))
	var mata: Array[Vector2] = [Vector2(12, 8), Vector2(19, 11), Vector2(20, 18), Vector2(14, 16)]
	_poly(img, mata, Color("#d47e35"))
	_ik_pts(img, [Vector2(13, 9), Vector2(15, 10), Vector2(17, 11)], Color("#f0b062"))
	# wood chips
	_ik_pts(img, [Vector2(4, 22), Vector2(6, 25), Vector2(27, 24), Vector2(28, 21)], Color("#d49659"))

## Tech icon "peleburan_besi" (iron smelting).
func _ikon_peleburan_besi(img: Image) -> void:
	_ik_rect(img, 20, 4, 6, 12, Color("#454e59"))
	_ik_rect(img, 21, 4, 2, 12, Color("#687482"))
	_oval(img, 23, 3, 3, 1.6, Color("#aab0b8"))
	_oval(img, 26, 1, 2, 1.2, Color("#c6cbd2"))
	_oval(img, 16, 21, 12, 10, Color("#454e59"))
	_oval(img, 15.5, 20, 10.5, 9, Color("#687482"))
	_oval(img, 12, 15, 4, 3, Color("#919fb0"))
	_ik_rect(img, 3, 22, 26, 7, Color("#454e59"))
	_ik_rect(img, 3, 22, 26, 2, Color("#687482"))
	_oval(img, 15, 24, 5, 4.5, Color("#1b1008"))
	_ik_rect(img, 10, 24, 10, 5, Color("#1b1008"))
	_oval(img, 15, 25.5, 3.6, 3.2, Color("#e2571e"))
	_oval(img, 15, 26.5, 2.0, 1.8, Color("#ffd27a"))

## Tech icon "senjata_perunggu" (bronze weapons).
func _ikon_senjata_perunggu(img: Image) -> void:
	_oval(img, 21, 22, 8, 8, Color("#8a4c18"))
	_oval(img, 21, 22, 6.8, 6.8, Color("#d47e35"))
	_oval(img, 21, 22, 4.2, 4.2, Color("#a85f27"))
	_oval(img, 21, 22, 2.2, 2.2, Color("#f0b062"))
	_tapered_limb(img, Vector2(8, 22), Vector2(26, 4), 1.9, 0.9, Color("#e59a4a"), Color("#8a4c18"), Color("#ffd9a0"))
	_tapered_limb(img, Vector2(5, 15), Vector2(13, 23), 1.2, 1.2, Color("#a85f27"), Color("#6b3a12"), Color("#f0b062"))
	_tapered_limb(img, Vector2(8, 22), Vector2(4, 26), 1.1, 1.1, Color("#8a5229"), Color("#55301a"), Color("#b97c46"))
	_oval(img, 3.5, 27, 1.8, 1.8, Color("#d47e35"))

## Tech icon "arsitektur_joglo" (joglo house).
func _ikon_arsitektur_joglo(img: Image) -> void:
	_ik_rect(img, 4, 27, 24, 2, Color("#7b8696"))
	_ik_rect(img, 6, 18, 20, 9, Color("#3a2010"))
	_ik_rect(img, 13, 19, 6, 8, Color("#d9b27a"))
	for x in [6, 12, 18, 24]:
		_ik_rect(img, x, 18, 2, 9, Color("#874d27"))
	var bawah: Array[Vector2] = [Vector2(7, 10), Vector2(25, 10), Vector2(30, 18), Vector2(2, 18)]
	_poly(img, bawah, Color("#9a4a2a"))
	var atas: Array[Vector2] = [Vector2(12, 3), Vector2(20, 3), Vector2(23, 10), Vector2(9, 10)]
	_poly(img, atas, Color("#b95a33"))
	_ik_rect(img, 13, 2, 6, 1, Color("#e0a35c"))
	_ik_rect(img, 8, 10, 16, 1, Color("#e0a35c"))
	_ik_rect(img, 3, 17, 26, 1, Color("#6e2f19"))

## Tech icon "tempa_besi" (iron forging).
func _ikon_tempa_besi(img: Image) -> void:
	var landasan: Array[Vector2] = [Vector2(2, 15), Vector2(8, 14), Vector2(28, 14), Vector2(28, 18), Vector2(22, 19),
		Vector2(21, 23), Vector2(25, 27), Vector2(25, 30), Vector2(7, 30), Vector2(7, 27), Vector2(11, 23), Vector2(11, 19), Vector2(8, 18)]
	_poly(img, landasan, Color("#6b7686"))
	_ik_rect(img, 8, 14, 20, 2, Color("#b4c0d0"))
	_ik_rect(img, 7, 28, 19, 2, Color("#454e59"))
	_tapered_limb(img, Vector2(17, 10), Vector2(28, 2), 1.2, 1.2, Color("#8a5229"), Color("#55301a"), Color("#b97c46"))
	_tapered_limb(img, Vector2(12, 7), Vector2(19, 13), 2.7, 2.7, Color("#8e99a8"), Color("#4b5361"), Color("#d5dde8"))
	_ik_pts(img, [Vector2(5, 9), Vector2(8, 5), Vector2(4, 12), Vector2(11, 4)], Color("#ffb347"))
	_ik_pts(img, [Vector2(6, 7), Vector2(9, 11)], Color("#fff3b0"))

## Tech icon "senjata_besi" (iron weapons).
func _ikon_senjata_besi(img: Image) -> void:
	var badan: Array[Vector2] = [Vector2(6, 7), Vector2(12, 4), Vector2(14, 8), Vector2(18, 8), Vector2(20, 4), Vector2(26, 7),
		Vector2(26, 17), Vector2(22, 29), Vector2(10, 29), Vector2(6, 17)]
	_poly(img, badan, Color("#4b5361"))
	var dalam: Array[Vector2] = [Vector2(8, 8), Vector2(12, 6), Vector2(14, 10), Vector2(18, 10), Vector2(20, 6), Vector2(24, 8),
		Vector2(24, 16), Vector2(20, 27), Vector2(12, 27), Vector2(8, 16)]
	_poly(img, dalam, Color("#8e99a8"))
	_ik_rect(img, 15, 12, 2, 15, Color("#c4cfdd"))
	_ik_pts(img, [Vector2(10, 14), Vector2(22, 14), Vector2(11, 20), Vector2(21, 20)], Color("#d5dde8"))
	_tapered_limb(img, Vector2(6, 25), Vector2(28, 3), 1.7, 0.8, Color("#c4d3e6"), Color("#6f7f96"), Color("#ffffff"))
	_tapered_limb(img, Vector2(10, 17), Vector2(17, 24), 1.2, 1.2, Color("#d9b43c"), Color("#8a6a22"), Color("#ffe68a"))
	_tapered_limb(img, Vector2(5, 26), Vector2(3, 28), 1.1, 1.1, Color("#5a3219"), Color("#3a2010"), Color("#8a5229"))

## Tech icon "arsitektur_benteng" (fort architecture).
func _ikon_arsitektur_benteng(img: Image) -> void:
	_ik_rect(img, 9, 14, 14, 15, Color("#687482"))
	for x in [9, 13, 17, 21]:
		_ik_rect(img, x, 11, 2, 3, Color("#687482"))
	_ik_rect(img, 1, 8, 9, 21, Color("#7b8696"))
	_ik_rect(img, 22, 8, 9, 21, Color("#7b8696"))
	for x in [1, 4, 7]:
		_ik_rect(img, x, 5, 2, 3, Color("#7b8696"))
	for x in [22, 25, 28]:
		_ik_rect(img, x, 5, 2, 3, Color("#7b8696"))
	_ik_rect(img, 4, 13, 2, 4, Color("#1b1e27"))
	_ik_rect(img, 25, 13, 2, 4, Color("#1b1e27"))
	_ik_rect(img, 13, 20, 6, 9, Color("#2b1a0e"))
	_oval(img, 16, 20, 3, 2.4, Color("#2b1a0e"))
	_ik_rect(img, 15, 2, 1, 10, Color("#d5dde8"))
	var bendera: Array[Vector2] = [Vector2(16, 2), Vector2(23, 4), Vector2(16, 7)]
	_poly(img, bendera, Color("#c23a2b"))
	_ik_rect(img, 1, 28, 30, 1, Color("#454e59"))

## Fallback tech icon: a neutral shape with a "?" for unknown ids.
func _ikon_tech_netral(img: Image) -> void:
	_oval(img, 16, 16, 13, 13, Color("#3f4654"))
	_oval(img, 16, 16, 11.2, 11.2, Color("#6b7385"))
	var glif: Array[String] = [".###.", "#...#", "....#", "..##.", "..#..", ".....", "..#.."]
	for r in range(glif.size()):
		for c in range(glif[r].length()):
			if glif[r][c] == "#":
				_ik_rect(img, 11 + c * 2, 8 + r * 2, 2, 2, Color("#e5e9f0"))

# ---------- Foliage helpers (leaf-by-leaf clusters, not plain circles) ----------
## Draws one pointed leaf (diamond shape) at ([param cx], [param cy]) of radius [param rad] in [param
## col].
func _gambar_helai_daun(img: Image, cx: float, cy: float, rad: float, col: Color) -> void:
	# Evaluated per texel, so at ART_SCALE the blade keeps its size with a finer edge
	var r: float = (rad + 0.35) * _s
	var c := Vector2((cx + 0.5) * _s, (cy + 0.5) * _s)
	var bounds := Rect2i(0, 0, img.get_width(), img.get_height())
	# Diamond / pointed-leaf shape: |ox|*0.85 + |oy|*1.15 <= r, one span per row
	for ty in range(int(floor(c.y - r)), int(ceil(c.y + r)) + 1):
		var oy: float = absf(float(ty) + 0.5 - c.y)
		var half: float = (r - oy * 1.15) / 0.85
		if half < 0.0:
			continue
		var x0: int = int(ceil(c.x - half - 0.5))
		var x1: int = int(floor(c.x + half - 0.5))
		if x1 < x0:
			continue
		var span := Rect2i(x0, ty, x1 - x0 + 1, 1).intersection(bounds)
		if span.has_area():
			img.fill_rect(span, col)

## Draws a leaf cluster of many small leaves with layered shading (base shadow, dark-mid, main, lit)
## from the palette [param pal]; [param seed_val] keeps it repeatable.
func _rumpun_daun_organik(img: Image, cx: float, cy: float, rx: float, ry: float, pal: Array[Color], seed_val: int) -> void:
	# At ART_SCALE the clump keeps its outline but is built from _s^2 times as many leaves
	# of 1/_s the size, placed off the world-pixel grid: that is where the extra detail is.
	var fine: float = float(_s)
	var count: int = int(max(14.0, (rx * ry) * 0.095) * fine * fine)
	var tufts: Array[Dictionary] = []

	for i in range(count):
		var h1: float = _hash2d(i, 1, seed_val)
		var h2: float = _hash2d(i, 2, seed_val)
		var h3: float = _hash2d(i, 3, seed_val)
		var ang: float = h1 * TAU
		var dist: float = sqrt(h2) * 0.94
		var tx: float = cx + cos(ang) * rx * dist
		var ty: float = cy + sin(ang) * ry * dist
		var sz: float = clampf(round(2.0 + h3 * 2.4), 2.0, 4.0)
		if _s == 1:
			tx = float(int(tx))
			ty = float(int(ty))
		else:
			sz = maxf(1.0, sz / fine + (h3 - 0.5) * 0.5)
		tufts.append({ "x": tx, "y": ty, "sz": sz, "h": h3 })

	var step: float = 1.0 / fine   # layer offsets shrink with the leaves
	# 1. Notched base shadow
	for t in tufts:
		_gambar_helai_daun(img, t["x"], t["y"] + 2.0 * step, t["sz"], pal[0])

	# 2. Dark-mid leaf layer
	for t in tufts:
		_gambar_helai_daun(img, t["x"], t["y"] + step, t["sz"], pal[1])

	# 3. Main jagged leaf layer
	for t in tufts:
		_gambar_helai_daun(img, t["x"], t["y"], t["sz"], pal[2])

	# 4. Lit leaves (upper-left of the cluster)
	for t in tufts:
		var rel_y: float = (t["y"] - cy) / max(1.0, ry)
		var rel_x: float = (t["x"] - cx) / max(1.0, rx)
		if rel_y + rel_x * 0.45 < 0.28:
			_gambar_helai_daun(img, t["x"], t["y"] - step, maxf(step, t["sz"] - step), pal[3])
			if rel_y < -0.18 and t["h"] > 0.35:
				if _s == 1:
					_set_px(img, int(t["x"]), int(t["y"]) - 2, pal[4])
					_set_px(img, int(t["x"]) - 1, int(t["y"]) - 1, pal[4])
				else:
					_put(img, int((t["x"] + 0.5) * _s), int((t["y"] - 2.0 * step + 0.5) * _s), pal[4])
					_put(img, int((t["x"] - step + 0.5) * _s), int((t["y"] - step + 0.5) * _s), pal[4])

## Draws a pine bough from [param base] to [param tip] with hanging needle tufts.
func _dahan_pinus(img: Image, base: Vector2, tip: Vector2, width: float, pal: Array[Color], seed_val: int) -> void:
	var steps: int = int(max(8.0, base.distance_to(tip) * 0.7))
	var dir: Vector2 = (tip - base).normalized()
	var perp := Vector2(-dir.y, dir.x)

	for s in range(steps + 1):
		var t: float = float(s) / float(steps)
		var p: Vector2 = base.lerp(tip, t)
		var w: float = width * (1.0 - t * 0.78)
		var jitter: float = (_hash2d(s, 7, seed_val) - 0.5) * 3.0
		var pos := p + perp * jitter

		_gambar_helai_daun(img, int(pos.x), int(pos.y) + 2, int(w + 1.0), pal[0])
		_gambar_helai_daun(img, int(pos.x), int(pos.y) + 1, int(w), pal[1])
		_gambar_helai_daun(img, int(pos.x), int(pos.y), int(max(1.0, w - 0.5)), pal[2])
		if t < 0.75:
			_gambar_helai_daun(img, int(pos.x), int(pos.y) - 1, int(max(1.0, w - 1.5)), pal[3])
			if s % 2 == 0:
				_set_px(img, int(pos.x), int(pos.y) - 2, pal[4])

## Draws one fern frond (midrib plus pinnate leaflets) from [param base] to [param tip].
func _pelepah_pakis(img: Image, base: Vector2, tip: Vector2, leaf_len: float, pal: Array[Color]) -> void:
	var ctrl: Vector2 = base.lerp(tip, 0.5) + Vector2(0, -absf(tip.x - base.x) * 0.32 - 8.0)
	var steps: int = 22
	for s in range(steps + 1):
		var t: float = float(s) / float(steps)
		var omt: float = 1.0 - t
		var pt: Vector2 = (omt * omt * base) + (2.0 * omt * t * ctrl) + (t * t * tip)
		var tang: Vector2 = (2.0 * omt * (ctrl - base) + 2.0 * t * (tip - ctrl)).normalized()
		var norm := Vector2(-tang.y, tang.x)

		# Frond midrib
		_set_px(img, int(pt.x), int(pt.y), pal[3])
		_set_px(img, int(pt.x), int(pt.y) + 1, pal[1])

		# Pinnate leaflets on the left and right
		if s > 2:
			var span: float = leaf_len * sin(t * PI)
			for side in [-1.0, 1.0]:
				var leaflet_end: Vector2 = pt + (norm * side * span) + Vector2(0, span * 0.35)
				_tapered_limb(img, pt, leaflet_end, 1.3, 0.5, pal[2], pal[0], pal[4])

## Draws a hanging leaf vine from [param top] down by [param length].
func _sulur_daun(img: Image, top: Vector2, length: float, pal: Array[Color], seed_val: int) -> void:
	var steps: int = int(length / 2.2)
	var sway: float = (_hash2d(seed_val, 3, 99) - 0.5) * 6.0
	for s in range(steps):
		var t: float = float(s) / float(max(1, steps))
		var px_x: int = int(top.x + sin(t * PI) * sway)
		var px_y: int = int(top.y + float(s) * 2.2)
		var col: Color = pal[2] if t < 0.65 else pal[1]
		if t < 0.25:
			col = pal[3]
		_gambar_helai_daun(img, px_x, px_y, 2 if t < 0.8 else 1, col)
		if s % 3 == 0 and t < 0.5:
			_set_px(img, px_x - 1, px_y - 1, pal[4])

## Draws bark texture strokes on a trunk between [param bot] and [param top].
func _gambar_tekstur_batang(img: Image, bot: Vector2, top: Vector2, radius: float, c_dark: Color, c_mid: Color, c_hi: Color, seed_val: int) -> void:
	var h: float = absf(bot.y - top.y)
	var fissures: int = int(radius * 0.65 * _s)
	for i in range(fissures):
		var frac: float = (float(i) / float(max(1, fissures - 1))) * 2.0 - 1.0
		var offset_x: float = frac * (radius * 0.72)
		var y_start: float = bot.y - _hash2d(i, 1, seed_val) * (h * 0.25)
		var y_end: float = top.y + _hash2d(i, 2, seed_val) * (h * 0.25)
		var col: Color = c_dark if frac > 0.1 else (c_hi if frac < -0.35 else c_mid)
		_tapered_limb(img, Vector2(bot.x + offset_x, y_start), Vector2(top.x + offset_x * 0.75, y_end), 1.3 / _s, 0.8 / _s, col, c_dark, c_hi)

# ---------- Six giant tree species with varied height and silhouette ----------

## Giant ancient oak (224 x 280 px). Sprite "kayu" / "kayu_0".
func _buat_pohon_oak() -> ImageTexture:
	var k := _buat_kanvas(224, 280)
	var img: Image = k["img"]
	var cx: float = 112.0

	var b_dark := Color("#361d0d")
	var b_mid := Color("#5c351a")
	var b_base := Color("#7d4926")
	var b_hi := Color("#a86a3e")
	var pal: Array[Color] = [Color("#143018"), Color("#215226"), Color("#368033"), Color("#61b542"), Color("#9ce058")]
	var deep: Array[Color] = [pal[0], pal[0], pal[1], pal[2], pal[3]]

	# Roots gripping the ground
	_tapered_limb(img, Vector2(cx - 10, 238), Vector2(cx - 42, 266), 11.5, 3.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx - 4, 242), Vector2(cx - 20, 271), 9.5, 3.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 5, 242), Vector2(cx + 18, 272), 10.0, 3.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 11, 238), Vector2(cx + 44, 265), 11.5, 3.0, b_base, b_dark, b_hi)

	# Main trunk with notches and bark grooves
	_tapered_limb(img, Vector2(cx, 252), Vector2(cx - 3, 194), 22.0, 17.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx - 3, 194), Vector2(cx + 2, 136), 17.0, 14.0, b_base, b_dark, b_hi)
	_gambar_tekstur_batang(img, Vector2(cx, 246), Vector2(cx + 2, 144), 16.0, b_dark, b_mid, b_hi, 101)

	# Large branches and open twigs
	var branches: Array[Array] = [
		[Vector2(cx - 5, 148), Vector2(cx - 52, 122), Vector2(cx - 86, 98), 10.0, 3.0],
		[Vector2(cx - 48, 122), Vector2(cx - 68, 138), Vector2(cx - 88, 136), 4.5, 1.8],
		[Vector2(cx - 52, 118), Vector2(cx - 62, 92), Vector2(cx - 74, 72), 4.8, 1.8],
		[Vector2(cx + 7, 145), Vector2(cx + 54, 118), Vector2(cx + 88, 94), 10.0, 3.0],
		[Vector2(cx + 50, 118), Vector2(cx + 72, 134), Vector2(cx + 90, 130), 4.5, 1.8],
		[Vector2(cx + 54, 114), Vector2(cx + 64, 88), Vector2(cx + 76, 68), 4.8, 1.8],
		[Vector2(cx - 2, 136), Vector2(cx - 32, 86), Vector2(cx - 50, 50), 8.2, 2.5],
		[Vector2(cx + 4, 136), Vector2(cx + 34, 84), Vector2(cx + 52, 48), 8.2, 2.5],
		[Vector2(cx + 1, 132), Vector2(cx, 78), Vector2(cx - 2, 36), 8.5, 2.8]
	]
	for b in branches:
		_tapered_limb(img, b[0], b[1], b[3], b[3] * 0.65, b_base, b_dark, b_hi)
		_tapered_limb(img, b[1], b[2], b[3] * 0.65, b[4], b_base, b_dark, b_hi)

	# Jagged leaf clusters (leaving a branch gap in the middle)
	_rumpun_daun_organik(img, cx - 64, 112, 32.0, 22.0, deep, 10)
	_rumpun_daun_organik(img, cx + 66, 110, 32.0, 22.0, deep, 11)
	_rumpun_daun_organik(img, cx, 78, 38.0, 25.0, deep, 12)

	_rumpun_daun_organik(img, cx - 82, 118, 26.0, 19.0, pal, 13)
	_rumpun_daun_organik(img, cx - 70, 86, 28.0, 21.0, pal, 14)
	_rumpun_daun_organik(img, cx + 84, 116, 26.0, 19.0, pal, 15)
	_rumpun_daun_organik(img, cx + 72, 84, 28.0, 21.0, pal, 16)

	_rumpun_daun_organik(img, cx - 42, 58, 30.0, 22.0, pal, 17)
	_rumpun_daun_organik(img, cx + 42, 56, 30.0, 22.0, pal, 18)
	_rumpun_daun_organik(img, cx, 64, 32.0, 22.0, pal, 19)
	_rumpun_daun_organik(img, cx - 20, 34, 27.0, 19.0, pal, 20)
	_rumpun_daun_organik(img, cx + 20, 32, 27.0, 19.0, pal, 21)
	_rumpun_daun_organik(img, cx, 22, 28.0, 18.0, pal, 22)

	# Forest vines hanging under the branches
	_sulur_daun(img, Vector2(cx - 76, 132), 26.0, pal, 31)
	_sulur_daun(img, Vector2(cx - 48, 130), 22.0, pal, 32)
	_sulur_daun(img, Vector2(cx + 52, 128), 24.0, pal, 33)
	_sulur_daun(img, Vector2(cx + 78, 130), 28.0, pal, 34)

	_rumpun_daun_organik(img, cx - 18, 254, 13.0, 6.0, pal, 35)
	_rumpun_daun_organik(img, cx + 20, 253, 12.0, 5.5, pal, 36)

	_apply_selout(img)
	_oval(img, cx, 266.0, 74.0, 12.0, Color(0.06, 0.14, 0.05, 0.34))
	return ImageTexture.create_from_image(img)

## Tall ancient pine / redwood (196 x 344 px, more than 4.3x the chief's height). Sprite "kayu_1".
func _buat_pohon_pinus() -> ImageTexture:
	var k := _buat_kanvas(196, 344)
	var img: Image = k["img"]
	var cx: float = 98.0

	var b_dark := Color("#38180e")
	var b_mid := Color("#612c1a")
	var b_base := Color("#853e25")
	var b_hi := Color("#ad5839")
	var pal: Array[Color] = [Color("#0f291c"), Color("#19452e"), Color("#286b44"), Color("#469960"), Color("#78c989")]

	# Strong roots and a tall straight trunk
	_tapered_limb(img, Vector2(cx - 8, 304), Vector2(cx - 32, 332), 9.5, 2.5, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 8, 304), Vector2(cx + 32, 332), 9.5, 2.5, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx, 316), Vector2(cx, 32), 18.0, 3.5, b_base, b_dark, b_hi)
	_gambar_tekstur_batang(img, Vector2(cx, 312), Vector2(cx, 90), 13.0, b_dark, b_mid, b_hi, 202)

	# Tiered pine boughs from the bottom to the top
	var tiers: Array[Array] = [
		[246.0, 76.0, 11.0],
		[214.0, 68.0, 10.5],
		[182.0, 60.0, 10.0],
		[150.0, 52.0, 9.5],
		[118.0, 42.0, 8.5],
		[88.0, 32.0, 7.5],
		[60.0, 22.0, 6.5],
		[36.0, 13.0, 5.5]
	]

	for i in range(tiers.size()):
		var ty: float = tiers[i][0]
		var span: float = tiers[i][1]
		var b_w: float = tiers[i][2]

		# Wooden bough visible under the needle crown
		_tapered_limb(img, Vector2(cx - 3, ty), Vector2(cx - span * 0.85, ty + 14), 5.0, 1.8, b_base, b_dark, b_hi)
		_tapered_limb(img, Vector2(cx + 3, ty), Vector2(cx + span * 0.85, ty + 14), 5.0, 1.8, b_base, b_dark, b_hi)

		# Jagged hanging needle boughs on the left, right and centre
		_dahan_pinus(img, Vector2(cx - 2, ty - 2), Vector2(cx - span, ty + 18), b_w, pal, 300 + i * 3)
		_dahan_pinus(img, Vector2(cx + 2, ty - 2), Vector2(cx + span, ty + 18), b_w, pal, 301 + i * 3)
		_dahan_pinus(img, Vector2(cx, ty - 4), Vector2(cx - span * 0.45, ty + 20), b_w * 0.9, pal, 302 + i * 3)
		_dahan_pinus(img, Vector2(cx, ty - 4), Vector2(cx + span * 0.45, ty + 20), b_w * 0.9, pal, 303 + i * 3)

	# Pointed conifer tip
	_dahan_pinus(img, Vector2(cx, 32), Vector2(cx, 10), 6.0, pal, 399)

	_apply_selout(img)
	_oval(img, cx, 332.0, 58.0, 10.0, Color(0.06, 0.14, 0.05, 0.34))
	return ImageTexture.create_from_image(img)

## Giant banyan / fig with hanging roots (248 x 296 px). Sprite "kayu_2".
func _buat_pohon_beringin() -> ImageTexture:
	var k := _buat_kanvas(248, 296)
	var img: Image = k["img"]
	var cx: float = 124.0

	var b_dark := Color("#332114")
	var b_mid := Color("#543824")
	var b_base := Color("#734f36")
	var b_hi := Color("#996d4e")
	var pal: Array[Color] = [Color("#163315"), Color("#245420"), Color("#3c822c"), Color("#6bb53b"), Color("#a6e052")]
	var deep: Array[Color] = [pal[0], pal[0], pal[1], pal[2], pal[3]]

	# Compound main trunk (multi-stem banyan)
	_tapered_limb(img, Vector2(cx - 10, 266), Vector2(cx - 14, 146), 14.0, 10.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 10, 266), Vector2(cx + 12, 146), 14.0, 10.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx, 268), Vector2(cx, 142), 16.0, 12.0, b_mid, b_dark, b_base)
	_tapered_limb(img, Vector2(cx - 16, 254), Vector2(cx - 48, 280), 10.0, 3.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 16, 254), Vector2(cx + 48, 280), 10.0, 3.0, b_base, b_dark, b_hi)

	# Wide horizontal banyan branches
	_tapered_limb(img, Vector2(cx - 10, 148), Vector2(cx - 78, 114), 10.5, 3.5, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx - 78, 114), Vector2(cx - 104, 102), 4.0, 2.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 10, 148), Vector2(cx + 78, 112), 10.5, 3.5, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 78, 112), Vector2(cx + 104, 100), 4.0, 2.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx - 6, 142), Vector2(cx - 38, 82), 8.5, 2.8, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 6, 142), Vector2(cx + 38, 82), 8.5, 2.8, b_base, b_dark, b_hi)

	# Woody aerial roots reaching from the branches to the ground
	for rx in [-86, -64, -44, 46, 68, 88]:
		var root_top := Vector2(cx + float(rx), 124.0)
		var root_bot := Vector2(cx + float(rx) * 1.04, 266.0 + _hash2d(rx, 4, 77) * 12.0)
		_tapered_limb(img, root_top, root_bot, 2.2, 1.4, b_mid, b_dark, b_base)

	# Giant jagged umbrella canopy
	_rumpun_daun_organik(img, cx - 72, 108, 38.0, 22.0, deep, 40)
	_rumpun_daun_organik(img, cx + 72, 106, 38.0, 22.0, deep, 41)
	_rumpun_daun_organik(img, cx, 84, 48.0, 25.0, deep, 42)

	_rumpun_daun_organik(img, cx - 94, 102, 26.0, 18.0, pal, 43)
	_rumpun_daun_organik(img, cx - 56, 78, 34.0, 21.0, pal, 44)
	_rumpun_daun_organik(img, cx + 94, 100, 26.0, 18.0, pal, 45)
	_rumpun_daun_organik(img, cx + 56, 76, 34.0, 21.0, pal, 46)
	_rumpun_daun_organik(img, cx, 64, 42.0, 23.0, pal, 47)
	_rumpun_daun_organik(img, cx - 26, 40, 32.0, 19.0, pal, 48)
	_rumpun_daun_organik(img, cx + 26, 38, 32.0, 19.0, pal, 49)

	_apply_selout(img)
	_oval(img, cx, 280.0, 88.0, 13.0, Color(0.06, 0.14, 0.05, 0.34))
	return ImageTexture.create_from_image(img)

## Slender ancient birch (176 x 264 px). Sprite "kayu_3".
func _buat_pohon_birch() -> ImageTexture:
	var k := _buat_kanvas(176, 264)
	var img: Image = k["img"]
	var px: Callable = k["px"]
	var cx: float = 88.0

	var b_dark := Color("#5c636b")
	var b_base := Color("#dcd9d0")
	var b_hi := Color("#f7f5f0")
	var pal: Array[Color] = [Color("#243b14"), Color("#3c631e"), Color("#63992b"), Color("#94c93e"), Color("#c7eb65")]
	var deep: Array[Color] = [pal[0], pal[0], pal[1], pal[2], pal[3]]

	# Roots and a slim, graceful trunk
	_tapered_limb(img, Vector2(cx - 5, 226), Vector2(cx - 24, 252), 6.5, 2.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 5, 226), Vector2(cx + 24, 252), 6.5, 2.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx, 238), Vector2(cx + 3, 120), 11.5, 7.5, b_base, b_dark, b_hi)

	# Black birch-bark markings
	for y in range(126, 232, 9):
		var bx: int = int(cx + ((238 - y) / 118.0) * 3.0)
		px.call("#2c3036", bx - 5, y, 5, 2)
		px.call("#2c3036", bx + 1, y + 4, 4, 1)

	# V-forked upper branches
	_tapered_limb(img, Vector2(cx + 2, 124), Vector2(cx - 32, 74), 5.5, 1.8, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 3, 124), Vector2(cx + 34, 70), 5.5, 1.8, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx - 18, 96), Vector2(cx - 48, 86), 3.2, 1.4, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 20, 94), Vector2(cx + 50, 82), 3.2, 1.4, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 2, 118), Vector2(cx, 44), 5.0, 1.8, b_base, b_dark, b_hi)

	# Light golden-green leaf clusters
	_rumpun_daun_organik(img, cx - 38, 86, 24.0, 18.0, deep, 60)
	_rumpun_daun_organik(img, cx + 40, 84, 24.0, 18.0, deep, 61)
	_rumpun_daun_organik(img, cx - 46, 82, 20.0, 16.0, pal, 62)
	_rumpun_daun_organik(img, cx + 48, 80, 20.0, 16.0, pal, 63)
	_rumpun_daun_organik(img, cx - 24, 56, 22.0, 18.0, pal, 64)
	_rumpun_daun_organik(img, cx + 26, 54, 22.0, 18.0, pal, 65)
	_rumpun_daun_organik(img, cx, 34, 24.0, 19.0, pal, 66)

	_apply_selout(img)
	_oval(img, cx, 252.0, 48.0, 9.0, Color(0.06, 0.14, 0.05, 0.32))
	return ImageTexture.create_from_image(img)

## Ancient tree fern / palm (192 x 248 px). Sprite "kayu_4".
func _buat_pohon_pakis_purba() -> ImageTexture:
	var k := _buat_kanvas(192, 248)
	var img: Image = k["img"]
	var px: Callable = k["px"]
	var cx: float = 96.0

	var b_dark := Color("#362010")
	var b_base := Color("#694121")
	var b_hi := Color("#966136")
	var pal: Array[Color] = [Color("#123019"), Color("#1f5429"), Color("#33853a"), Color("#5cb84d"), Color("#96e068")]

	# Curved scaly trunk
	var p0 := Vector2(cx - 4, 222)
	var p1 := Vector2(cx + 6, 148)
	var p2 := Vector2(cx, 74)
	_tapered_limb(img, p0, p1, 13.0, 10.0, b_base, b_dark, b_hi)
	_tapered_limb(img, p1, p2, 10.0, 8.5, b_base, b_dark, b_hi)

	# Scale-ring texture of the fern trunk
	for s in range(18):
		var t: float = float(s) / 18.0
		var pt: Vector2 = p0.lerp(p2, t)
		px.call(b_dark, int(pt.x - 7), int(pt.y), 14, 2)
		px.call(b_hi, int(pt.x - 5), int(pt.y - 1), 6, 1)

	# 9 curved pinnate fronds
	var crown := Vector2(cx, 72)
	var tips: Array[Vector2] = [
		Vector2(cx - 82, 96), Vector2(cx + 82, 96),
		Vector2(cx - 74, 62), Vector2(cx + 74, 62),
		Vector2(cx - 52, 32), Vector2(cx + 52, 32),
		Vector2(cx - 24, 16), Vector2(cx + 24, 16),
		Vector2(cx, 12)
	]
	for tip in tips:
		_pelepah_pakis(img, crown, tip, 11.0, pal)

	_apply_selout(img)
	_oval(img, cx, 234.0, 56.0, 10.0, Color(0.06, 0.14, 0.05, 0.34))
	return ImageTexture.create_from_image(img)

## Weeping forest tree (216 x 268 px). Sprite "kayu_5".
func _buat_pohon_dedalu() -> ImageTexture:
	var k := _buat_kanvas(216, 268)
	var img: Image = k["img"]
	var cx: float = 108.0

	var b_dark := Color("#2e2116")
	var b_mid := Color("#4f3a27")
	var b_base := Color("#6e5238")
	var b_hi := Color("#947151")
	var pal: Array[Color] = [Color("#153322"), Color("#225737"), Color("#368551"), Color("#5eb875"), Color("#94e0a3")]

	# Thick twisted trunk
	_tapered_limb(img, Vector2(cx - 10, 230), Vector2(cx - 38, 256), 11.0, 3.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx + 10, 230), Vector2(cx + 38, 256), 11.0, 3.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx, 244), Vector2(cx - 5, 130), 20.0, 13.5, b_base, b_dark, b_hi)
	_gambar_tekstur_batang(img, Vector2(cx, 238), Vector2(cx - 5, 136), 14.0, b_dark, b_mid, b_hi, 505)

	# Main branches curving outwards
	_tapered_limb(img, Vector2(cx - 6, 134), Vector2(cx - 62, 102), 9.0, 3.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx - 2, 134), Vector2(cx + 58, 100), 9.0, 3.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx - 4, 128), Vector2(cx, 66), 8.5, 2.8, b_base, b_dark, b_hi)

	# Jagged crown clusters on top
	_rumpun_daun_organik(img, cx - 54, 92, 32.0, 20.0, pal, 80)
	_rumpun_daun_organik(img, cx + 54, 90, 32.0, 20.0, pal, 81)
	_rumpun_daun_organik(img, cx, 64, 38.0, 22.0, pal, 82)
	_rumpun_daun_organik(img, cx - 24, 38, 28.0, 18.0, pal, 83)
	_rumpun_daun_organik(img, cx + 24, 38, 28.0, 18.0, pal, 84)

	# Curtains of long hanging leaf vines left and right of the trunk (the centre of the trunk stays visible)
	for i in range(14):
		var sx: float = cx - 84.0 + float(i) * 5.2
		var len_s: float = 52.0 + _hash2d(i, 1, 88) * 34.0
		_sulur_daun(img, Vector2(sx, 96.0 + absf(sx - cx) * 0.12), len_s, pal, 700 + i)
	for i in range(14):
		var sx: float = cx + 16.0 + float(i) * 5.2
		var len_s: float = 52.0 + _hash2d(i, 2, 88) * 34.0
		_sulur_daun(img, Vector2(sx, 96.0 + absf(sx - cx) * 0.12), len_s, pal, 750 + i)

	_apply_selout(img)
	_oval(img, cx, 256.0, 72.0, 12.0, Color(0.06, 0.14, 0.05, 0.34))
	return ImageTexture.create_from_image(img)

## Berry bush sprite for the food resource; [param variant] 0 = red (68x58), 1 = purple/gold (64x52).
## Sprites "makanan_0" / "makanan_1".
func _buat_semak_berry(variant: int) -> ImageTexture:
	var w: int = 68 if variant == 0 else 64
	var h: int = 58 if variant == 0 else 52
	var k := _buat_kanvas(w, h)
	var img: Image = k["img"]
	var cx: float = float(w) * 0.5

	_oval(img, cx, float(h - 7), cx * 0.78, 5.5, Color(0.08, 0.16, 0.06, 0.36))
	_tapered_limb(img, Vector2(cx - 5, h - 8), Vector2(cx - 12, h - 22), 2.5, 1.3, Color("#5c361a"), Color("#3b200e"), Color("#85522d"))
	_tapered_limb(img, Vector2(cx + 4, h - 8), Vector2(cx + 12, h - 23), 2.6, 1.3, Color("#5c361a"), Color("#3b200e"), Color("#85522d"))

	var pal: Array[Color]
	if variant == 0:
		pal = [Color("#153019"), Color("#225227"), Color("#378233"), Color("#63b842"), Color("#9be058")]
	else:
		pal = [Color("#183316"), Color("#2a5722"), Color("#458a30"), Color("#78bf43"), Color("#b2e65c")]

	_rumpun_daun_organik(img, cx - 14, float(h - 22), 14.0, 10.5, pal, 90 + variant)
	_rumpun_daun_organik(img, cx + 14, float(h - 22), 14.0, 10.5, pal, 92 + variant)
	_rumpun_daun_organik(img, cx, float(h - 32), 17.0, 13.0, pal, 94 + variant)

	var berry_dark := Color("#6e1414") if variant == 0 else Color("#4c1d95")
	var berry_hi := Color("#ef4444") if variant == 0 else Color("#a855f7")
	var berries: Array[Vector2i] = [
		Vector2i(int(cx - 16), h - 26), Vector2i(int(cx - 8), h - 35),
		Vector2i(int(cx + 6), h - 36), Vector2i(int(cx + 16), h - 25),
		Vector2i(int(cx - 4), h - 22), Vector2i(int(cx + 9), h - 20)
	]
	for b in berries:
		_oval(img, float(b.x), float(b.y), 2.5, 2.5, berry_dark)
		_oval(img, float(b.x) - 0.3, float(b.y) - 0.3, 1.9, 1.9, berry_hi)
		_set_px(img, b.x - 1, b.y - 1, Color("#ffffff"))

	_apply_selout(img)
	return ImageTexture.create_from_image(img)


# ---------- Terrain tile atlas: dual-grid rounded tiles (512x256 = 32x16 tiles of 16x16) ----------
## Cached result of create_environment_atlas (built once, then reused).
var _cached_env_atlas: ImageTexture = null

## Builds (once) the 512x256 terrain atlas: 32x16 tiles of 16x16 (sea, shallow sea, sand, grass,
## forest, river, plateau, cliff, stairs, waterfall) drawn at ART_SCALE, as rounded dual-grid tiles.
## Called by WorldEnvironment.gd / BiomeArt.gd to build the TileSet.
func create_environment_atlas() -> ImageTexture:
	if _cached_env_atlas != null:
		return _cached_env_atlas
	# Tiles are 16 world pixels drawn at S texels each (T texels a side). Patterns are
	# evaluated per texel: noise grain gets finer, waves and edges get smoother.
	var S: int = _s
	var T: int = 16 * S
	var fS: float = float(S)
	var kanvas := _buat_kanvas(512, 256)
	var img: Image = kanvas["img"]

	# One world pixel (S x S texels) inside tile (col,row); x,y in 0..15
	var t_px := func(col: int, row: int, x: int, y: int, hex_col: String) -> void:
		if x >= 0 and x < 16 and y >= 0 and y < 16:
			img.fill_rect(Rect2i(col * T + x * S, row * T + y * S, S, S), Color(hex_col))

	# One texel inside tile (col,row); x,y in 0..T-1
	var t_tex := func(col: int, row: int, x: int, y: int, c: Color) -> void:
		img.set_pixel(col * T + x, row * T + y, c)

	var t_rect := func(col: int, row: int, x: int, y: int, w: int, h: int, hex_col: String) -> void:
		var r := Rect2i(x, y, w, h).intersection(Rect2i(0, 0, 16, 16))
		if r.has_area():
			img.fill_rect(Rect2i(col * T + r.position.x * S, row * T + r.position.y * S, r.size.x * S, r.size.y * S), Color(hex_col))

	# ==================== ROW 0: seamless deep blue sea (32 columns / 4 animation frames) ====================
	for col in range(32):
		var frame: int = col % 4
		var phase: float = float(frame) * (TAU / 4.0)
		for y in range(T):
			var v_ang: float = float(y) / fS * (TAU / 16.0)
			for x in range(T):
				var u_ang: float = float(x) / fS * (TAU / 16.0)
				var w1: float = sin(u_ang * 2.0 + v_ang - phase) + cos(u_ang - v_ang * 2.0 + phase) * 0.45
				var w2: float = sin(u_ang * 3.0 + v_ang * 2.0 - phase)
				var col_sea := Color("#164675")   # main deep sea blue
				if w1 < -0.65:
					col_sea = Color("#11375e")   # dark wave trough
				elif w1 > 1.05 and w2 > 0.30:
					col_sea = Color("#286fb3")   # wave crest glint
				elif w1 > 0.55:
					col_sea = Color("#1d5891")   # sea ripple
				img.set_pixel(col * T + x, y, col_sea)

	# ==================== ROWS 1..4: rounded shallow sea (16 shapes x 4 frames) ====================
	for f in range(4):
		for mask in range(1, 16):
			var fill_shallow := func(x: int, y: int) -> Color:
				var wv: float = sin((float(x) / fS + float(f * 4)) * 0.45 + float(y) / fS * 0.35)
				if wv > 0.52: return Color("#3b9bc2")
				if wv < -0.52: return Color("#226a8a")
				return Color("#2b7fa3")
			_draw_dual_rounded_tile(
				img, mask, 1 + f, mask,
				fill_shallow,
				Color("#133759"),   # deep-sea edge shadow
				Color("#5bb8db"),   # light blue ripple
				Color("#9ce3fa"),   # outer wave foam
				Color(0.06, 0.16, 0.28, 0.35)
			)

	# ==================== ROW 5: rounded beach sand (16 shapes + 4 variants) ====================
	var fill_sand := func(x: int, y: int) -> Color:
		var n: float = _hash2d(x, y, 50)
		if n < 0.20: return Color("#cbb076")
		if n > 0.84: return Color("#ebd39e")
		return Color("#dec38a")

	for mask in range(1, 16):
		_draw_dual_rounded_tile(
			img, mask, 5, mask,
			fill_sand,
			Color("#8f7445"),   # shaded wet-sand line at the water edge
			Color("#bfa269"),
			Color("#f2dca8"),
			Color(0.10, 0.25, 0.35, 0.28)
		)
	# Full sand tile variants (cols 16..19)
	for v in range(4):
		for y in range(T):
			for x in range(T):
				var n: float = _hash2d(x, y, 50 + v)
				var col := "#dec38a"
				if n < 0.22: col = "#cbb076"
				elif n > 0.84: col = "#ebd39e"
				t_tex.call(16 + v, 5, x, y, Color(col))
	t_rect.call(17, 5, 5, 6, 2, 2, "#f7f3eb")
	t_px.call(17, 5, 11, 11, "#9e8556")
	t_px.call(18, 5, 4, 10, "#f2a7b8")

	# ==================== ROW 6: rounded grassland (16 shapes + 4 variants) ====================
	var fill_meadow := func(x: int, y: int) -> Color:
		var n: float = _hash2d(x, y, 11)
		if n < 0.18: return Color("#56993b")
		if n > 0.82: return Color("#7cc754")
		if n > 0.93: return Color("#91d966")
		return Color("#68b347")

	for mask in range(1, 16):
		_draw_dual_rounded_tile(
			img, mask, 6, mask,
			fill_meadow,
			Color("#274d1e"),   # dark curved grass rim
			Color("#498531"),
			Color("#9be06c"),   # grass-tip glint on the edge
			Color(0.22, 0.16, 0.08, 0.30)
		)
	# Full grassland tile variants (cols 16..19)
	for v in range(4):
		for y in range(T):
			for x in range(T):
				var n: float = _hash2d(x, y, 10 + v)
				var col := "#68b347"
				if n < 0.16: col = "#56993b"
				elif n > 0.82: col = "#7cc754"
				elif n > 0.93: col = "#91d966"
				t_tex.call(16 + v, 6, x, y, Color(col))
		t_px.call(16 + v, 6, 3 + v * 2, 5, "#498531")
		t_px.call(16 + v, 6, 3 + v * 2, 4, "#8fd663")
	t_rect.call(17, 6, 5, 6, 2, 2, "#498531")
	t_px.call(17, 6, 5, 5, "#a3e673")
	t_px.call(18, 6, 4, 4, "#fef08a"); t_px.call(18, 6, 5, 4, "#facc15")
	t_px.call(18, 6, 11, 9, "#ffffff"); t_px.call(18, 6, 12, 10, "#f9a8d4")

	# ==================== ROW 7: rounded mossy forest (16 shapes + 4 variants) ====================
	var fill_forest := func(x: int, y: int) -> Color:
		var n: float = _hash2d(x, y, 31)
		if n < 0.24: return Color("#2b5925")
		if n > 0.78: return Color("#4c8f3d")
		if n > 0.92: return Color("#5ea649")
		return Color("#3b7532")

	for mask in range(1, 16):
		_draw_dual_rounded_tile(
			img, mask, 7, mask,
			fill_forest,
			Color("#1d4019"),   # dark forest moss rim
			Color("#2d5e26"),
			Color("#6ab34b"),
			Color(0.08, 0.20, 0.07, 0.25)
		)
	# Full forest tile variants (cols 16..19)
	for v in range(4):
		for y in range(T):
			for x in range(T):
				var n: float = _hash2d(x, y, 30 + v)
				var col := "#3b7532"
				if n < 0.22: col = "#2b5925"
				elif n > 0.78: col = "#4c8f3d"
				elif n > 0.92: col = "#5ea649"
				t_tex.call(16 + v, 7, x, y, Color(col))
	t_rect.call(17, 7, 3, 4, 4, 3, "#549e3e")
	t_px.call(17, 7, 4, 3, "#7cc758")
	t_rect.call(18, 7, 4, 5, 2, 1, "#8c5227")
	t_px.call(18, 7, 11, 4, "#b86f32")

	# ==================== ROWS 8..11: walkable clear gravel river (16 shapes x 4 frames) ====================
	for f in range(4):
		var flow_phase: float = float(f) * (TAU / 4.0)
		for mask in range(1, 16):
			var fill_river := func(x: int, y: int) -> Color:
				var u_ang: float = float(x) / fS * (TAU / 16.0)
				var v_ang: float = float(y) / fS * (TAU / 16.0)

				# Riverbed pebbles (visual marker of the shallow, walkable part)
				var pebble_a: float = sin(u_ang * 2.0 + 0.7) * cos(v_ang * 2.0 + 1.3)
				var pebble_b: float = sin(u_ang * 3.0 - 1.1) * sin(v_ang * 2.0 + 0.4)
				if pebble_a > 0.74 or pebble_b > 0.80:
					return Color("#57a8b3")
				if pebble_a > 0.62:
					return Color("#3c8491")

				# Clear water ripples flowing smoothly across tiles
				var wave: float = sin(v_ang - flow_phase + sin(u_ang * 2.0) * 0.65) + cos(u_ang * 2.0 + v_ang - flow_phase) * 0.35
				if wave > 1.05:
					return Color("#c4f7fc")
				if wave > 0.55:
					return Color("#79dbe6")
				if wave < -0.75:
					return Color("#2e8a9c")
				return Color("#47b4c2")

			_draw_dual_rounded_tile(
				img, mask, 8 + f, mask,
				fill_river,
				Color("#356934"),   # damp grass edge blending into the land
				Color("#4d916d"),   # shallow-water transition at the edge
				Color("#94edf7"),   # thin foam of clear water
				Color(0.12, 0.24, 0.12, 0.20)
			)

	# ==================== ROW 12: rounded plateau / cliff top ====================
	var fill_plateau := func(x: int, y: int) -> Color:
		var n: float = _hash2d(x, y, 55)
		if n < 0.22: return Color("#4a8535")
		if n > 0.80: return Color("#6eb34b")
		return Color("#5b9c40")

	for mask in range(1, 16):
		_draw_dual_rounded_tile(
			img, mask, 12, mask,
			fill_plateau,
			Color("#1b3b18"),   # firm dark cliff lip
			Color("#366927"),
			Color("#8fd663"),   # bright grass tips on the cliff lip
			Color(0.08, 0.10, 0.12, 0.42)
		)
	for v in range(4):
		for y in range(T):
			for x in range(T):
				var n: float = _hash2d(x, y, 53 + v)
				var col := "#5b9c40"
				if n < 0.24: col = "#4a8535"
				elif n > 0.80: col = "#6eb34b"
				t_tex.call(16 + v, 12, x, y, Color(col))
	t_rect.call(17, 12, 4, 5, 2, 2, "#757f8a")
	t_rect.call(18, 12, 10, 9, 3, 2, "#636b73")

	# ==================== ROW 13: rounded cliff wall, stairs and waterfall ====================
	for style in range(3):
		for y in range(T):
			var yl: float = float(y) / fS
			var edge_l: float = pow((15.0 - yl) / 15.0, 1.4) * 7.0
			var edge_r: float = 15.0 - edge_l
			for x in range(T):
				var xl: float = float(x) / fS
				if style == 1 and xl < edge_l:
					continue
				if style == 2 and xl > edge_r + 1.0:
					continue
				var layer: int = posmod(int(floor(yl)) + int(sin(xl * 0.5) * 1.2), 5)   # horizontal strata
				var col := "#68717a"
				if layer == 0: col = "#434a52"
				elif layer == 2: col = "#87929e"
				elif layer == 3: col = "#757f8a"
				if fmod(xl, 5.0) < 1.0 and fmod(yl, 4.0) >= 1.0:
					col = "#363c42"
				if (style == 1 and xl < edge_l + 1.0) or (style == 2 and xl >= edge_r):
					col = "#2b3036"
				t_tex.call(style, 13, x, y, Color(col))
		if style == 0:
			t_rect.call(0, 13, 2, 2, 3, 2, "#3b7532")
			t_rect.call(0, 13, 10, 7, 3, 2, "#3b7532")

	for style in range(3):
		for y in range(T):
			var yl: float = float(y) / fS
			var edge_l: float = pow(yl / 15.0, 1.4) * 7.0
			var edge_r: float = 15.0 - edge_l
			for x in range(T):
				var xl: float = float(x) / fS
				if style == 1 and xl < edge_l:
					continue
				if style == 2 and xl > edge_r + 1.0:
					continue
				var col := "#4b5259"
				var m4: float = fmod(xl, 4.0)
				if m4 < 1.0: col = "#2e3338"
				elif m4 >= 2.0 and m4 < 3.0: col = "#636c75"
				if yl >= 12.0: col = "#353b40"
				if (style == 1 and xl < edge_l + 1.0) or (style == 2 and xl >= edge_r):
					col = "#23272b"
				t_tex.call(3 + style, 13, x, y, Color(col))
		if style == 0:
			t_rect.call(3, 13, 2, 11, 4, 3, "#5a636b")
			t_rect.call(3, 13, 10, 12, 4, 3, "#5a636b")

	# Col 6: natural stone stairs (walkable ramp)
	for y in range(T):
		var yl: int = y / S
		for x in range(T):
			var xl: int = x / S
			var step: int = yl / 4
			var col := "#8a949e" if yl % 4 == 0 else ("#6c757d" if yl % 4 < 3 else "#3e444a")
			if (xl + step * 3) % 7 == 0:
				col = "#4a5159"
			t_tex.call(6, 13, x, y, Color(col))
	t_rect.call(6, 13, 0, 0, 2, 16, "#4c8f3d")
	t_rect.call(6, 13, 14, 0, 2, 16, "#4c8f3d")

	# Cols 8..11: waterfall (4 animation frames), streaks evaluated per texel
	for f in range(4):
		for y in range(T):
			for x in range(T):
				var streak: int = int(floor(fposmod(float(x) / fS * 3.0 + float(y) / fS - float(f * 4), 7.0)))
				var col := "#3898bd"
				if streak == 0 or streak == 1: col = "#e6f9ff"
				elif streak == 2 or streak == 5: col = "#7dd3f0"
				elif streak == 4: col = "#257394"
				t_tex.call(8 + f, 13, x, y, Color(col))
		t_rect.call(8 + f, 13, 0, 0, 1, 16, "#363c42")
		t_rect.call(8 + f, 13, 15, 0, 1, 16, "#363c42")

	# Cols 12..15: waterfall base foam and mist (4 animation frames)
	for f in range(4):
		for y in range(T):
			for x in range(T):
				t_tex.call(12 + f, 13, x, y, Color("#3484a3") if (x + y) % 2 == 0 else Color("#49a1c2"))
		for b in range(6):
			var bx: int = int(2 + ((b * 3 + f * 2) % 12))
			var by: int = int(2 + ((b * 2 + f) % 8))
			t_rect.call(12 + f, 13, bx, by, 3, 2, "#bae8f7")
			t_px.call(12 + f, 13, bx + 1, by, "#ffffff")

	_cached_env_atlas = ImageTexture.create_from_image(img)
	return _cached_env_atlas

## Draws one rounded dual-grid tile. The corner [param mask] 1..15 says which corners are filled (TL=1, TR=2, BL=4, BR=8); the other parameters select the colors and the fill. Used by create_environment_atlas.
func _draw_dual_rounded_tile(
	img: Image, col: int, row: int, mask: int,
	fill_fn: Callable, rim_dark: Color, rim_mid: Color, rim_light: Color, outer_shadow: Color
) -> void:
	var c00: float = 1.0 if (mask & 1) != 0 else 0.0 # Top-Left
	var c10: float = 1.0 if (mask & 2) != 0 else 0.0 # Top-Right
	var c01: float = 1.0 if (mask & 4) != 0 else 0.0 # Bottom-Left
	var c11: float = 1.0 if (mask & 8) != 0 else 0.0 # Bottom-Right

	# Evaluated per texel (T = 16 * _s a side); fill_fn gets texel coordinates
	var T: int = 16 * _s
	for y in range(T):
		var v: float = (float(y) + 0.5) / float(T)
		for x in range(T):
			var u: float = (float(x) + 0.5) / float(T)
			# Corner interpolation that gives a consistent rounded curve on every edge
			var base_f: float = (1.0 - u) * (1.0 - v) * c00 + u * (1.0 - v) * c10 + (1.0 - u) * v * c01 + u * v * c11
			# Organic wave that is 0 on all four tile edges so neighbouring tiles join seamlessly
			var organic: float = sin(u * PI) * sin(v * PI) * 0.05
			var val: float = base_f + organic

			var px_x: int = col * T + x
			var px_y: int = row * T + y

			if mask == 15 or val >= 0.50:
				if mask < 15 and val < 0.57:
					img.set_pixel(px_x, px_y, rim_light)
				elif mask < 15 and val < 0.63:
					img.set_pixel(px_x, px_y, rim_mid)
				else:
					img.set_pixel(px_x, px_y, fill_fn.call(x, y))
			elif val >= 0.43:
				img.set_pixel(px_x, px_y, rim_dark)
			elif val >= 0.37 and outer_shadow.a > 0.01:
				img.set_pixel(px_x, px_y, outer_shadow)
	
	## Returns the 6 animation frames of the campfire (72x68 each), built from the sprites "api_unggun_0".."api_unggun_5".
## Returns the 6 campfire animation frames (sprites "api_unggun_0".."api_unggun_5"), each 72x68. Used
## by the campfire building scene.
func get_campfire_frames() -> Array[Texture2D]:
	var frames: Array[Texture2D] = []
	for i in range(6):
		frames.append(get_sprite("api_unggun_%d" % i))
	return frames

# ---------- Animated campfire 72x68 (6 frames, multi-gradient) ----------
## Draws campfire animation frame [param frame] (0..5): ring stones, embers, logs, three flame
## tongues, sparks and smoke.
func _buat_api_unggun_frame(frame: int) -> ImageTexture:
	var k := _buat_kanvas(72, 68)
	var img: Image = k["img"]
	var cx: float = 36.0
	var cy: float = 49.0
	var phase: float = float(frame) * (TAU / 6.0)
	var pulse: float = sin(phase)

	# 1. Base shadow and a pulsing warm glow on the ground
	_oval(img, cx, cy + 5.0, 29.0, 8.0, Color(0.08, 0.05, 0.03, 0.38))
	_oval(img, cx, cy + 3.0, 32.0 + pulse * 1.5, 11.0 + pulse * 0.6, Color(0.95, 0.42, 0.08, 0.14))
	_oval(img, cx, cy + 2.0, 23.0 + pulse * 1.0, 8.0 + pulse * 0.4, Color(1.0, 0.65, 0.15, 0.18))

	# 6-level river-stone palette (including warm fire light reflection)
	var st_dark := Color("#23272b")
	var st_mid := Color("#464e57")
	var st_base := Color("#6b7582")
	var st_hi := Color("#97a3b3")
	var st_fire_rim := Color("#f58231")

	# Helper: draws a gradient river stone
	var gambar_batu_api := func(sx: float, sy: float, rx: float, ry: float, fire_side_y: float) -> void:
		_oval(img, sx, sy + 1.0, rx + 0.6, ry + 0.5, st_dark)
		_oval(img, sx, sy, rx, ry, st_mid)
		_oval(img, sx - 0.5, sy - 0.6, rx * 0.82, ry * 0.78, st_base)
		_oval(img, sx - 0.8, sy - 1.2, rx * 0.52, ry * 0.45, st_hi)
		# Fire light reflected on the stone side facing the hearth
		_oval(img, sx, sy + fire_side_y, rx * 0.68, ry * 0.36, st_fire_rim)

	# 2. Back ring stones (drawn before the logs and fire)
	gambar_batu_api.call(cx - 17.0, cy - 4.0, 4.5, 3.2, 1.3)
	gambar_batu_api.call(cx - 9.0, cy - 6.5, 4.8, 3.3, 1.4)
	gambar_batu_api.call(cx, cy - 7.5, 5.0, 3.4, 1.5)
	gambar_batu_api.call(cx + 9.0, cy - 6.5, 4.8, 3.3, 1.4)
	gambar_batu_api.call(cx + 17.0, cy - 4.0, 4.5, 3.2, 1.3)

	# 3. Bed of ash, charcoal and glowing embers at the base of the hearth
	_oval(img, cx, cy, 17.0, 5.5, Color("#1c1716"))
	_oval(img, cx, cy - 0.5, 14.0, 4.2, Color("#362926"))
	_oval(img, cx, cy - 1.0, 10.5, 3.0, Color("#7f1d1d"))
	_oval(img, cx, cy - 1.2, 7.5 + pulse * 0.8, 2.2, Color("#ea580c"))
	_oval(img, cx, cy - 1.4, 4.5 + pulse * 0.5, 1.4, Color("#facc15"))

	# 4. Crossed firewood pile in brown-to-charcoal shades
	var log_dark := Color("#1f0f07")
	var log_mid := Color("#4a2611")
	var log_base := Color("#733e1e")
	var log_hi := Color("#9e5930")

	_tapered_limb(img, Vector2(cx - 15, cy + 2), Vector2(cx + 12, cy - 5), 3.2, 2.4, log_base, log_dark, log_hi)
	_tapered_limb(img, Vector2(cx + 15, cy + 2), Vector2(cx - 12, cy - 5), 3.2, 2.4, log_base, log_dark, log_hi)
	_tapered_limb(img, Vector2(cx - 12, cy - 3), Vector2(cx + 14, cy + 3), 3.0, 2.5, log_mid, log_dark, log_base)
	_tapered_limb(img, Vector2(cx - 3, cy + 3), Vector2(cx + 4, cy - 7), 2.8, 2.0, log_base, log_dark, log_hi)

	# Glowing embers on the burning wood
	for i in range(8):
		var ex: int = int(cx - 8.0 + float(i) * 2.3)
		var ey: int = int(cy - 2.0 + sin(float(i) + phase) * 1.5)
		var ember_col := Color("#facc15") if (i + frame) % 2 == 0 else Color("#ef4444")
		_set_px(img, ex, ey, ember_col)

	# 5. Three flame tongues in 7 color layers, swaying dynamically
	var flame_pal: Array[Color] = [
		Color("#7f1d1d"),   # 0: outer maroon red
		Color("#dc2626"),   # 1: bright red
		Color("#ea580c"),   # 2: deep orange
		Color("#f97316"),   # 3: bright orange
		Color("#facc15"),   # 4: golden yellow
		Color("#fef08a"),   # 5: pale yellow
		Color("#ffffff")   # 6: white-hot core
	]
	_gambar_lidah_api(img, cx - 7.5, cy - 1.5, 22.0 + sin(phase + 1.2) * 2.5, 7.5, phase + 1.1, 4.2, flame_pal)
	_gambar_lidah_api(img, cx + 7.5, cy - 1.5, 24.0 + cos(phase + 0.6) * 2.5, 8.0, phase + 2.4, 4.0, flame_pal)
	_gambar_lidah_api(img, cx, cy - 1.0, 33.0 + sin(phase) * 3.0, 11.5, phase, 3.6, flame_pal)

	# 6. Front ring stones (naturally covering the base of the logs)
	gambar_batu_api.call(cx - 19.5, cy + 1.0, 4.8, 3.4, -1.2)
	gambar_batu_api.call(cx - 12.0, cy + 4.8, 5.2, 3.6, -1.4)
	gambar_batu_api.call(cx - 3.5, cy + 6.5, 5.0, 3.5, -1.5)
	gambar_batu_api.call(cx + 5.0, cy + 6.3, 5.1, 3.5, -1.5)
	gambar_batu_api.call(cx + 13.5, cy + 4.2, 5.0, 3.5, -1.3)
	gambar_batu_api.call(cx + 20.0, cy + 0.5, 4.6, 3.3, -1.1)

	# 7. Spark embers and thin smoke drifting upward
	for s in range(6):
		var prog: float = fmod(float(frame) / 6.0 + float(s) * 0.17, 1.0)
		var sx: int = int(cx + sin(prog * TAU + float(s) * 1.9) * (6.0 + float(s % 3) * 2.5))
		var sy: int = int((cy - 14.0) - prog * 28.0)
		if prog < 0.75:
			var sp_col := Color("#ffffff") if prog < 0.25 else (Color("#facc15") if prog < 0.5 else Color("#f97316"))
			_set_px(img, sx, sy, sp_col)
		else:
			# Thin smoke at the top
			_set_px(img, sx, sy, Color(0.75, 0.75, 0.78, 0.35))

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Draws one flame tongue with a 7-color gradient: [param base_x], [param base_y] base, [param
## height], [param max_w] width, [param phase] and [param freq] make it sway, [param pal] is the
## flame palette.
func _gambar_lidah_api(img: Image, base_x: float, base_y: float, height: float, max_w: float, phase: float, freq: float, pal: Array[Color]) -> void:
	var h_steps: int = int(ceil(height))
	for dy in range(h_steps + 1):
		var t: float = float(dy) / max(1.0, height)   # 0.0 at the base -> 1.0 at the tip
		var profile: float = pow(sin(clampf(t * 0.85 + 0.15, 0.0, 1.0) * PI), 0.62) * (1.0 - pow(t, 2.2) * 0.35)
		var half_w: float = max_w * profile
		var sway: float = sin(t * freq - phase) * (t * 5.8) + cos(t * freq * 1.6 + phase) * (t * 2.2)
		var row_cx: float = base_x + sway
		var py: int = int(round(base_y - float(dy)))

		if half_w < 0.45:
			if t < 0.96 or sin(phase * 2.0 + t * 10.0) > 0.0:
				_set_px(img, int(round(row_cx)), py, pal[3] if t > 0.8 else pal[4])
			continue

		var min_x: int = int(floor(row_cx - half_w))
		var max_x: int = int(ceil(row_cx + half_w))
		for px_x in range(min_x, max_x + 1):
			var dist_norm: float = absf(float(px_x) - row_cx) / max(0.5, half_w)
			if dist_norm <= 1.0:
				# 7-color gradient from the outer edge to the hot core
				var heat: float = (1.0 - dist_norm) * (1.0 - t * 0.68)
				var col_idx: int = clampi(int(round(heat * 6.4)), 0, 6)
				_set_px(img, px_x, py, pal[col_idx])

# ---------- Ancient tent of mammoth tusks and hides (176x144, multi-gradient) ----------
## Draws the ancient tent of hides and mammoth tusks (176x144, sprite "tenda_purba"), the starting
## building of the village.
func _buat_tenda_purba() -> ImageTexture:
	var k := _buat_kanvas(176, 144)
	var img: Image = k["img"]
	var px: Callable = k["px"]
	var cx: float = 86.0

	# 10-color ancient hide palette (smooth taupe-plum-umber gradient)
	var hide_pal: Array[Color] = [
		Color("#1c100e"),   # 0: deepest fold shadow
		Color("#2e1b18"),   # 1: dark fold gap
		Color("#422723"),   # 2: hide on the shadow side
		Color("#573530"),   # 3: dark brown-plum hide
		Color("#6e453f"),   # 4: main base hide
		Color("#855750"),   # 5: warm mid hide
		Color("#9c6b63"),   # 6: bright fold ridge
		Color("#b38179"),   # 7: hide highlight
		Color("#c99991"),   # 8: fold crest glint
		Color("#deb4ac")   # 9: sunlit edge
	]

	# 7-color palette for mammoth tusks, skulls and antlers
	var bone_pal: Array[Color] = [
		Color("#26211c"),   # 0: eye socket / deep crack
		Color("#4a423a"),   # 1: old bone shadow
		Color("#70665b"),   # 2: tusk dark side
		Color("#968b7e"),   # 3: tusk base
		Color("#bab0a2"),   # 4: tusk light
		Color("#dbd3c8"),   # 5: faded white tusk
		Color("#f7f3ed")   # 6: top tusk glint
	]

	# Dark interior and horizontal wooden slat palette
	var in_dark := Color("#0d0705")
	var in_deep := Color("#1c100a")
	var in_wood_dark := Color("#361d11")
	var in_wood_mid := Color("#59311c")
	var in_wood_hi := Color("#82492a")

	# 1. Wide ground shadow and the dirt path in front of the tent door
	_oval(img, cx + 2.0, 128.0, 74.0, 12.0, Color(0.06, 0.12, 0.05, 0.38))
	_oval(img, cx - 2.0, 130.0, 34.0, 7.0, Color("#5e432e"))
	_oval(img, cx - 2.0, 131.0, 24.0, 4.5, Color("#78583e"))

	# 2. Main hide tent body (asymmetric dome-cone shape)
	var top_y: float = 15.0
	var bot_y: float = 126.0
	for y in range(int(top_y), int(bot_y) + 1):
		var ty: float = (float(y) - top_y) / (bot_y - top_y)
		# The left side is slightly steeper, the right side curves outwards
		var x_left: float = cx - pow(ty, 0.85) * 60.0 + sin(ty * 10.0) * 1.4
		var x_right: float = cx + pow(ty, 0.78) * 68.0 + cos(ty * 8.0) * 1.4

		# Bent bottom hem of the hide for an organic look
		var hem_wave: float = sin(float(y) * 0.5) * 1.0
		var ix1: int = int(round(x_left + hem_wave))
		var ix2: int = int(round(x_right - hem_wave))

		for x in range(ix1, ix2 + 1):
			# Wavy bottom hem
			var u: float = (float(x) - x_left) / max(1.0, x_right - x_left)
			var bottom_cut: float = bot_y - 3.0 + sin(u * 26.0) * 2.5 + cos(u * 13.0) * 1.5
			if float(y) > bottom_cut:
				continue

			# Lighting gradient from dark left to bright right, plus hide fold ripples
			var fold_wave: float = sin(u * 20.0 - ty * 5.0) * 0.09 + cos(u * 34.0 + ty * 8.0) * 0.05
			var grain: float = (_hash2d(x, y, 71) - 0.5) * 0.06
			var lit: float = clampf(u * 0.78 + (1.0 - ty) * 0.22 + fold_wave + grain, 0.0, 1.0)
			var idx: int = clampi(int(round(lit * 7.5)) + 1, 1, 8)
			_set_px(img, x, y, hide_pal[idx])

	# 3. Thick hide folds and tension wrinkles radiating from the apex
	var drape_specs: Array[Array] = [
		[Vector2(84, 18), Vector2(62, 54), Vector2(34, 118), 3.2],
		[Vector2(85, 19), Vector2(72, 48), Vector2(46, 98), 2.8],
		[Vector2(88, 18), Vector2(104, 46), Vector2(138, 86), 3.4],
		[Vector2(89, 20), Vector2(114, 58), Vector2(148, 114), 3.6],
		[Vector2(92, 24), Vector2(124, 68), Vector2(152, 120), 3.0],
		[Vector2(86, 22), Vector2(98, 64), Vector2(132, 118), 2.6],
		[Vector2(80, 26), Vector2(54, 66), Vector2(28, 120), 2.8]
	]
	for d in drape_specs:
		var p0: Vector2 = d[0]
		var p1: Vector2 = d[1]
		var p2: Vector2 = d[2]
		var w_fold: float = d[3]
		# Fold shadow groove
		_drape_fold(img, p0, p1, p2, w_fold, hide_pal[0], hide_pal[2])
		# Highlight ridge right next to the fold
		_drape_fold(img, p0 + Vector2(2.2, 0.5), p1 + Vector2(2.5, 0.5), p2 + Vector2(2.5, 0.0), w_fold * 0.72, hide_pal[6], hide_pal[8])

	# Leather-cord stitching joining the hide sheets
	for st in range(10):
		var t_st: float = float(st) / 10.0
		var sx: int = int(lerpf(96.0, 144.0, t_st))
		var sy: int = int(lerpf(32.0, 116.0, t_st))
		_tapered_limb(img, Vector2(sx - 2, sy), Vector2(sx + 2, sy + 1), 0.7, 0.7, Color("#24120b"), Color("#24120b"), Color("#a67449"))

	# 4. Curved dark doorway with horizontal wooden slats inside
	var door_top := Vector2(85.0, 46.0)
	var door_bl := Vector2(46.0, 125.0)
	var door_br := Vector2(120.0, 125.0)

	# Thick fold edge around the doorway
	_poly(img, [
		Vector2(85, 43), Vector2(43, 125), Vector2(123, 125)
	], hide_pal[0])
	# Tent interior cavity
	_poly(img, [
		door_top, door_bl, door_br
	], in_dark)
	_poly(img, [
		Vector2(85, 56), Vector2(54, 125), Vector2(114, 125)
	], in_deep)

	# 9 horizontal frame slats inside the tent
	for pole_i in range(9):
		var py: float = 55.0 + float(pole_i) * 7.6
		var frac: float = (py - door_top.y) / (door_bl.y - door_top.y)
		var lx: float = lerpf(door_top.x, door_bl.x, frac) + 2.0
		var rx: float = lerpf(door_top.x, door_br.x, frac) - 2.0
		if rx > lx + 4.0:
			_tapered_limb(img, Vector2(lx, py), Vector2(rx, py + 0.5), 1.6, 1.5, in_wood_mid, in_wood_dark, in_wood_hi)
			# Warm hide gaps behind the slats
			px.call(Color("#452212"), int(lx + 2), int(py + 2), int(rx - lx - 4), 2)

	# Vertical support posts on the inner left and right of the door
	_tapered_limb(img, Vector2(74, 62), Vector2(64, 125), 2.2, 2.4, in_wood_mid, in_wood_dark, in_wood_hi)
	_tapered_limb(img, Vector2(96, 62), Vector2(106, 125), 2.2, 2.4, in_wood_mid, in_wood_dark, in_wood_hi)

	# 5. Two curved mammoth tusks crossed at the entrance
	# Left tusk (rises from the lower left, curves over the apex to the upper right)
	_gambar_gading_melengkung(img, Vector2(42, 126), Vector2(58, 76), Vector2(102, 41), 4.6, 1.4, bone_pal)
	# Right tusk (rises from the lower right, crosses in front of the left tusk to the upper left)
	_gambar_gading_melengkung(img, Vector2(124, 124), Vector2(108, 72), Vector2(58, 33), 4.8, 1.3, bone_pal)

	# 6. Ancient skulls and antlers mounted on the tent
	# A. Main skull at the top (facing down above the tusk crossing)
	_gambar_tengkorak_purba(img, Vector2(84, 21), 1.0, 0.12, bone_pal)
	# B. Branched antlers on the upper right slope
	_gambar_tanduk_rusa(img, Vector2(96, 35), Vector2(122, 29), true, bone_pal)
	# C. Skull and wide antlers on the right tusk curve
	_gambar_tengkorak_purba(img, Vector2(113, 52), 0.92, -0.78, bone_pal)
	_gambar_tanduk_rusa(img, Vector2(121, 58), Vector2(142, 54), true, bone_pal)
	# D. Antlers on the left slope and left tusk base
	_gambar_tanduk_rusa(img, Vector2(68, 42), Vector2(52, 28), false, bone_pal)
	_gambar_tanduk_rusa(img, Vector2(49, 92), Vector2(36, 106), false, bone_pal)

	# 7. Ground details: mossy rocks on the left, bone pile and broad-leaf plants on the right
	# Mossy rocks at the left base
	_oval(img, 32.0, 123.0, 10.0, 6.5, Color("#3a4047"))
	_oval(img, 31.0, 121.5, 8.5, 5.2, Color("#66707a"))
	_oval(img, 29.5, 120.0, 5.5, 3.2, Color("#8f9ba8"))
	_oval(img, 42.0, 126.0, 6.5, 4.2, Color("#525a63"))
	var moss_pal: Array[Color] = [Color("#1e361a"), Color("#335929"), Color("#527d3b"), Color("#79a352"), Color("#a3c775")]
	_rumpun_daun_organik(img, 28.0, 120.0, 6.5, 3.5, moss_pal, 811)

	# Pile of ancient animal bones on the front right ground
	var bone_pile: Array[Array] = [
		[Vector2(86, 132), Vector2(104, 129), 2.2],
		[Vector2(92, 134), Vector2(114, 133), 2.5],
		[Vector2(98, 128), Vector2(116, 135), 2.0],
		[Vector2(106, 136), Vector2(126, 134), 2.4],
		[Vector2(88, 135), Vector2(102, 137), 1.9]
	]
	for bp in bone_pile:
		_tapered_limb(img, bp[0], bp[1], bp[2], float(bp[2]) * 0.75, bone_pal[4], bone_pal[1], bone_pal[6])
		_oval(img, bp[0].x, bp[0].y, 2.5, 2.0, bone_pal[5])
		_oval(img, bp[1].x, bp[1].y, 2.5, 2.0, bone_pal[5])

	# Cluster of broad-leaf plants (like burdock / forest taro) right of the tent
	var broad_leaves: Array[Array] = [
		[Vector2(138, 124), Vector2(114, 102), 11.0],
		[Vector2(142, 124), Vector2(122, 88), 11.5],
		[Vector2(145, 124), Vector2(142, 84), 12.0],
		[Vector2(148, 125), Vector2(162, 96), 11.5],
		[Vector2(146, 126), Vector2(166, 114), 10.5],
		[Vector2(140, 126), Vector2(126, 118), 10.0],
		[Vector2(144, 126), Vector2(150, 118), 10.5]
	]
	for bl in broad_leaves:
		_gambar_daun_lebar(img, bl[0], bl[1], bl[2], moss_pal)

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Draws one curved fold of hide from [param p0] via [param p1] to [param p2] with a shadow groove
## and a highlight edge.
func _drape_fold(img: Image, p0: Vector2, p1: Vector2, p2: Vector2, width: float, col_base: Color, col_edge: Color) -> void:
	var steps: int = 32
	for s in range(steps + 1):
		var t: float = float(s) / float(steps)
		var omt: float = 1.0 - t
		var pt: Vector2 = (omt * omt * p0) + (2.0 * omt * t * p1) + (t * t * p2)
		var rad: float = width * sin(clampf(t * 0.9 + 0.1, 0.0, 1.0) * PI)
		if rad >= 0.45:
			_oval(img, pt.x, pt.y, rad, rad * 0.75, col_base)
			if rad > 1.2:
				_oval(img, pt.x + 0.5, pt.y, rad * 0.5, rad * 0.45, col_edge)

## Draws a curved tusk along the curve p0, p1, p2 from radius [param r_base] to [param r_tip].
func _gambar_gading_melengkung(img: Image, p0: Vector2, p1: Vector2, p2: Vector2, r_base: float, r_tip: float, pal: Array[Color]) -> void:
	var steps: int = 44
	for s in range(steps + 1):
		var t: float = float(s) / float(steps)
		var omt: float = 1.0 - t
		var pt: Vector2 = (omt * omt * p0) + (2.0 * omt * t * p1) + (t * t * p2)
		var rad: float = lerpf(r_base, r_tip, pow(t, 0.85))
		_oval(img, pt.x + 0.8, pt.y + 0.8, rad, rad, pal[1])
		_oval(img, pt.x, pt.y, rad, rad, pal[3])
		_oval(img, pt.x - 0.5, pt.y - 0.6, rad * 0.72, rad * 0.72, pal[5])
		if rad > 1.8:
			_set_px(img, int(pt.x - 0.8), int(pt.y - 1.0), pal[6])

## Draws an ancient animal skull at [param pos], scaled by [param sc] and rotated by [param
## angle_rad].
func _gambar_tengkorak_purba(img: Image, pos: Vector2, sc: float, angle_rad: float, pal: Array[Color]) -> void:
	var rot := func(v: Vector2) -> Vector2:
		return pos + v.rotated(angle_rad) * sc

	# Skull shadow on the tent hide
	_oval(img, pos.x + 1.5, pos.y + 2.0, 8.0 * sc, 11.0 * sc, Color(0.1, 0.05, 0.04, 0.45))

	# Cranium and cheekbones
	var cranium: Array[Vector2] = [
		rot.call(Vector2(-6, -9)), rot.call(Vector2(6, -9)),
		rot.call(Vector2(8, -2)), rot.call(Vector2(5, 4)),
		rot.call(Vector2(3, 12)), rot.call(Vector2(-3, 12)),
		rot.call(Vector2(-5, 4)), rot.call(Vector2(-8, -2))
	]
	_poly(img, cranium, pal[3])

	var highlight_plate: Array[Vector2] = [
		rot.call(Vector2(-4, -8)), rot.call(Vector2(4, -8)),
		rot.call(Vector2(5, -1)), rot.call(Vector2(2, 10)),
		rot.call(Vector2(-2, 10)), rot.call(Vector2(-5, -1))
	]
	_poly(img, highlight_plate, pal[5])

	# Left and right eye sockets plus nostril holes
	var eye_l: Vector2 = rot.call(Vector2(-4.2, -1.5))
	var eye_r: Vector2 = rot.call(Vector2(4.2, -1.5))
	var nose: Vector2 = rot.call(Vector2(0.0, 5.5))
	_oval(img, eye_l.x, eye_l.y, 2.2 * sc, 2.6 * sc, pal[0])
	_oval(img, eye_r.x, eye_r.y, 2.2 * sc, 2.6 * sc, pal[0])
	_oval(img, nose.x, nose.y, 1.5 * sc, 2.4 * sc, pal[1])

	# Small horn stubs at the base of the head
	_tapered_limb(img, rot.call(Vector2(-5, -8)), rot.call(Vector2(-11, -13)), 2.2 * sc, 0.8 * sc, pal[4], pal[1], pal[6])
	_tapered_limb(img, rot.call(Vector2(5, -8)), rot.call(Vector2(11, -13)), 2.2 * sc, 0.8 * sc, pal[4], pal[1], pal[6])

## Draws branched deer antlers from [param base] to [param tip]; [param branch_up] chooses the
## branching direction.
func _gambar_tanduk_rusa(img: Image, base: Vector2, tip: Vector2, branch_up: bool, pal: Array[Color]) -> void:
	var mid: Vector2 = base.lerp(tip, 0.52) + Vector2(0, -3.0 if branch_up else 3.0)
	_tapered_limb(img, base, mid, 2.6, 1.8, pal[4], pal[1], pal[6])
	_tapered_limb(img, mid, tip, 1.8, 0.8, pal[4], pal[1], pal[6])

	# Tapering antler branches (tines)
	var dir_y: float = -1.0 if branch_up else 1.0
	var b1_start: Vector2 = base.lerp(mid, 0.55)
	var b1_end: Vector2 = b1_start + Vector2((tip.x - base.x) * 0.25, dir_y * 9.0)
	_tapered_limb(img, b1_start, b1_end, 1.6, 0.6, pal[5], pal[2], pal[6])

	var b2_start: Vector2 = mid.lerp(tip, 0.35)
	var b2_end: Vector2 = b2_start + Vector2((tip.x - base.x) * 0.2, dir_y * 8.0)
	_tapered_limb(img, b2_start, b2_end, 1.4, 0.5, pal[5], pal[2], pal[6])

## Draws a broad leaf (burdock-like) from [param stem] to [param tip] with width [param width].
func _gambar_daun_lebar(img: Image, stem: Vector2, tip: Vector2, width: float, pal: Array[Color]) -> void:
	var ctrl: Vector2 = stem.lerp(tip, 0.5) + Vector2(0, -5.0)
	var steps: int = 20
	var dir: Vector2 = (tip - stem).normalized()
	var perp := Vector2(-dir.y, dir.x)

	# Leaf stalk
	_tapered_limb(img, stem, stem.lerp(tip, 0.35), 1.6, 1.1, pal[1], pal[0], pal[3])

	for s in range(3, steps + 1):
		var t: float = float(s) / float(steps)
		var omt: float = 1.0 - t
		var pt: Vector2 = (omt * omt * stem) + (2.0 * omt * t * ctrl) + (t * t * tip)
		var span: float = width * sin(pow((t - 0.15) / 0.85, 0.75) * PI)
		if span > 0.6:
			var p_l: Vector2 = pt - perp * span
			var p_r: Vector2 = pt + perp * span
			_tapered_limb(img, p_l, p_r, 1.6, 1.6, pal[2], pal[0], pal[3])
			if s % 2 == 0:
				_tapered_limb(img, pt, pt + perp * (span * 0.75), 0.9, 0.6, pal[3], pal[1], pal[4])
	# Leaf midrib
	_tapered_limb(img, stem.lerp(tip, 0.2), tip, 1.1, 0.5, pal[3], pal[1], pal[4])
	
	# ---------- HUD resource icons (16x16, multi-gradient) ----------
## HUD wood icon (16x16), sprite "icon_kayu".
func _buat_ikon_kayu() -> ImageTexture:
	var k := _buat_kanvas(16, 16)
	var img: Image = k["img"]

	# Slanted cylindrical log (4-level bark gradient)
	var bark_dark := Color("#3b1e0d")
	var bark_mid := Color("#613519")
	var bark_base := Color("#874d27")
	var bark_hi := Color("#ab6738")

	_tapered_limb(img, Vector2(3, 11), Vector2(11, 5), 3.6, 3.6, bark_base, bark_dark, bark_hi)
	# Bark texture strokes
	_set_px(img, 5, 8, bark_dark)
	_set_px(img, 6, 7, bark_dark)
	_set_px(img, 4, 11, bark_mid)
	_set_px(img, 7, 10, bark_dark)
	_set_px(img, 8, 9, bark_mid)

	# Round cut face at the upper right end (3-level gradient plus growth rings)
	_oval(img, 11.2, 5.2, 3.6, 3.6, bark_dark)
	_oval(img, 11.2, 5.2, 2.8, 2.8, Color("#d49659"))
	_oval(img, 11.0, 5.0, 2.0, 2.0, Color("#f2c48d"))
	_set_px(img, 11, 5, Color("#9e5d30"))   # Centre dot of the growth rings

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Material icons (16x16, lit from the top left) ----------
## A sheaf of plant fibre tied in the middle.
func _buat_ikon_serat() -> ImageTexture:
	var img: Image = _buat_kanvas(16, 16)["img"]
	# A sheaf of dried stalks: narrow at the tie, fanned at both ends, lit from the left.
	var tones: Array[Color] = [Color("#e6dc8f"), Color("#cfc266"), Color("#b3a748"), Color("#a39a3a"), Color("#8a8530"), Color("#6d6a22"), Color("#5b5a1c")]
	for i in 7:
		var off: float = float(i) - 3.0
		var mid := Vector2(8.0 + off * 0.55, 8.5)
		var top := Vector2(8.0 + off * 1.25 + 1.0, 1.0 + absf(off) * 0.5)
		var bot := Vector2(8.0 + off * 1.05 - 0.5, 15.0 - absf(off) * 0.3)
		for t in 9:
			var u: float = float(t) / 8.0
			var q1: Vector2 = mid.lerp(top, u)
			var q2: Vector2 = mid.lerp(bot, u)
			_set_px(img, int(round(q1.x)), int(round(q1.y)), tones[i])
			_set_px(img, int(round(q2.x)), int(round(q2.y)), tones[mini(6, i + 1)])
	for x in range(5, 12):                       # the tie
		_set_px(img, x, 8, Color("#8c5a2c"))
		_set_px(img, x, 9, Color("#5a3218"))
	_set_px(img, 5, 8, Color("#b07a40"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## A pelt laid flat, fur side up.
func _buat_ikon_kulit() -> ImageTexture:
	var img: Image = _buat_kanvas(16, 16)["img"]
	# A pelt laid flat: body with four leg flaps and a short tail, fur side up.
	var outline: Array[Vector2] = [Vector2(6, 1), Vector2(10, 1), Vector2(11, 3), Vector2(14, 2), Vector2(13, 6),
		Vector2(12, 8), Vector2(14, 12), Vector2(11, 12), Vector2(9, 15), Vector2(7, 15), Vector2(5, 12),
		Vector2(2, 12), Vector2(4, 8), Vector2(3, 6), Vector2(2, 2), Vector2(5, 3)]
	_poly(img, outline, Color("#4e2a12"))
	var inner: Array[Vector2] = [Vector2(6, 2), Vector2(10, 2), Vector2(10, 4), Vector2(13, 3), Vector2(12, 6),
		Vector2(11, 8), Vector2(13, 11), Vector2(10, 11), Vector2(9, 14), Vector2(7, 14), Vector2(6, 11),
		Vector2(3, 11), Vector2(5, 8), Vector2(4, 6), Vector2(3, 3), Vector2(6, 4)]
	_poly(img, inner, Color("#9a5c2c"))
	_oval(img, 7.4, 6.6, 2.4, 3.0, Color("#c4864a"))
	_oval(img, 6.8, 5.6, 1.1, 1.4, Color("#e3b27a"))
	for p in [Vector2i(9, 9), Vector2i(10, 6), Vector2i(7, 11), Vector2i(5, 8)]:
		_set_px(img, p.x, p.y, Color("#6e3b1a"))
	_set_px(img, 8, 3, Color("#6e3b1a"))       # the spine line
	_set_px(img, 8, 12, Color("#6e3b1a"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## A long bone with knobbed ends, lying diagonally.
func _buat_ikon_tulang() -> ImageTexture:
	var img: Image = _buat_kanvas(16, 16)["img"]
	var dark := Color("#8f8468")
	var mid := Color("#d9d0b4")
	var hi := Color("#f8f4e6")
	_tapered_limb(img, Vector2(4.5, 11.5), Vector2(11.5, 4.5), 1.6, 1.6, mid, dark, hi)
	for c in [Vector2(3.2, 11.0), Vector2(5.0, 12.8), Vector2(11.0, 3.2), Vector2(12.8, 5.0)]:
		_oval(img, c.x, c.y + 0.3, 1.9, 1.8, dark)
		_oval(img, c.x, c.y, 1.6, 1.5, mid)
	_set_px(img, 10, 2, hi)
	_set_px(img, 2, 10, hi)
	_set_px(img, 7, 7, hi)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## A knapped flint shard: dark glassy faces and a bright edge.
func _buat_ikon_batu_api() -> ImageTexture:
	var img: Image = _buat_kanvas(16, 16)["img"]
	_poly(img, [Vector2(8, 1), Vector2(13, 7), Vector2(11, 14), Vector2(5, 14), Vector2(3, 8)], Color("#1c1f2b"))
	_poly(img, [Vector2(8, 2), Vector2(12, 7), Vector2(8, 8), Vector2(4, 8)], Color("#4b5470"))
	_poly(img, [Vector2(4, 9), Vector2(8, 9), Vector2(7, 13), Vector2(5, 13)], Color("#353b52"))
	_poly(img, [Vector2(9, 9), Vector2(12, 8), Vector2(10, 13), Vector2(8, 13)], Color("#262a3b"))
	for p in [Vector2i(7, 3), Vector2i(6, 4), Vector2i(5, 6), Vector2i(8, 4)]:
		_set_px(img, p.x, p.y, Color("#9aa6c8"))
	_set_px(img, 7, 2, Color("#e6ecff"))
	_set_px(img, 11, 7, Color("#6e7a9e"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## A lump of wet clay with finger marks.
func _buat_ikon_tanah_liat() -> ImageTexture:
	var img: Image = _buat_kanvas(16, 16)["img"]
	_oval(img, 8.0, 10.6, 6.4, 4.0, Color("#5b2a17"))
	_oval(img, 8.0, 9.8, 6.0, 3.8, Color("#9b4a29"))
	_oval(img, 7.6, 8.6, 4.6, 2.8, Color("#c2683c"))
	_oval(img, 6.4, 7.6, 2.2, 1.2, Color("#e0915f"))
	_set_px(img, 5, 7, Color("#f4bf94"))
	for x in range(8, 12):                       # finger groove
		_set_px(img, x, 10, Color("#7d3a20"))
	_set_px(img, 9, 9, Color("#d27c4b"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## A drop of amber resin with a glint.
func _buat_ikon_getah() -> ImageTexture:
	var img: Image = _buat_kanvas(16, 16)["img"]
	_oval(img, 8.0, 10.2, 4.8, 4.4, Color("#7a3a06"))
	_poly(img, [Vector2(8, 2), Vector2(11, 8), Vector2(5, 8)], Color("#7a3a06"))
	_oval(img, 8.0, 10.0, 4.2, 3.9, Color("#c26a0c"))
	_poly(img, [Vector2(8, 3), Vector2(10, 8), Vector2(6, 8)], Color("#c26a0c"))
	_oval(img, 7.4, 9.4, 2.8, 2.6, Color("#f0a01e"))
	_oval(img, 6.6, 8.6, 1.2, 1.4, Color("#ffd772"))
	_set_px(img, 6, 8, Color("#fff6cf"))
	_set_px(img, 10, 12, Color("#9c4f08"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## A leather shoulder bag with a flap and strap.
func _buat_ikon_tas() -> ImageTexture:
	var img: Image = _buat_kanvas(16, 16)["img"]
	for i in 25:                                 # strap arc, unbroken
		var a: float = PI + float(i) * PI / 24.0
		_set_px(img, int(round(8.0 + cos(a) * 4.5)), int(round(7.0 + sin(a) * 5.0)), Color("#5a3218"))
	_oval(img, 8.0, 10.8, 5.8, 4.2, Color("#4a2810"))
	_oval(img, 8.0, 10.2, 5.4, 3.8, Color("#8c5226"))
	_oval(img, 6.8, 9.2, 3.0, 1.8, Color("#b5763d"))
	_poly(img, [Vector2(3, 7), Vector2(13, 7), Vector2(12, 11), Vector2(4, 11)], Color("#6b3d1b"))
	_poly(img, [Vector2(4, 7), Vector2(12, 7), Vector2(11, 10), Vector2(5, 10)], Color("#a5672f"))
	_set_px(img, 5, 8, Color("#d39a5c"))
	_set_px(img, 8, 11, Color("#e7c06a"))         # bone toggle
	_set_px(img, 8, 12, Color("#a9873e"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## HUD stone icon (16x16), sprite "icon_batu".
func _buat_ikon_batu() -> ImageTexture:
	var k := _buat_kanvas(16, 16)
	var img: Image = k["img"]

	# Faceted granite chunk (5-level blue-grey gradient)
	var st_shadow := Color("#252a30")
	var st_dark := Color("#454e59")
	var st_mid := Color("#687482")
	var st_light := Color("#919fb0")
	var st_hi := Color("#c4d0de")

	# Main rock body and a small companion rock
	_oval(img, 7.5, 9.2, 5.6, 4.4, st_shadow)
	_oval(img, 7.5, 8.5, 5.2, 4.0, st_dark)
	_oval(img, 7.2, 7.8, 4.4, 3.3, st_mid)
	# Bright lit top facet
	_oval(img, 6.6, 6.8, 3.0, 2.0, st_light)
	_oval(img, 6.0, 6.2, 1.6, 1.0, st_hi)

	# Small chunk at the lower right
	_oval(img, 11.8, 10.5, 2.5, 2.0, st_shadow)
	_oval(img, 11.6, 10.0, 2.1, 1.6, st_mid)
	_set_px(img, 11, 9, st_light)

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Metal ore (copper / iron / gold) ----------
## Mossy grey rock with clearly visible colored veins and flecks (40x32).
## [param vein] = [base, shadow, highlight], [param fleck] = small contrasting speck, [param glint] = bright glint color.
func _buat_bijih(vein: Array[Color], fleck: Color, glint: Color) -> ImageTexture:
	var k := _buat_kanvas(40, 32)
	var img: Image = k["img"]
	var px: Callable = k["px"]
	# Ground shadow, then the grey rock body in three polygons
	_oval(img, 20.0, 28.0, 17.0, 3.6, Color(0.08, 0.14, 0.12, 0.36))
	_poly(img, [
		Vector2(3, 27), Vector2(5, 16), Vector2(12, 8),
		Vector2(25, 5), Vector2(34, 12), Vector2(37, 24),
		Vector2(31, 29), Vector2(9, 29)
	], Color("#495159"))
	_poly(img, [
		Vector2(6, 24), Vector2(8, 16), Vector2(14, 10),
		Vector2(25, 8), Vector2(32, 14), Vector2(33, 23),
		Vector2(25, 26), Vector2(11, 26)
	], Color("#6c7682"))
	_poly(img, [
		Vector2(11, 17), Vector2(14, 11), Vector2(24, 9),
		Vector2(30, 14), Vector2(26, 18), Vector2(15, 19)
	], Color("#94a0ad"))
	# Ore veins (3 streaks) plus flecks
	_tapered_limb(img, Vector2(13, 25), Vector2(22, 12), 1.7, 1.0, vein[0], vein[1], vein[2])
	_tapered_limb(img, Vector2(24, 26), Vector2(30, 15), 1.5, 0.9, vein[0], vein[1], vein[2])
	_tapered_limb(img, Vector2(17, 21), Vector2(10, 15), 1.2, 0.7, vein[0], vein[1], vein[2])
	# Contrasting flecks and glints
	for f in [Vector2i(18, 15), Vector2i(26, 20), Vector2i(12, 21), Vector2i(21, 22), Vector2i(29, 12), Vector2i(15, 13)]:
		px.call(fleck, f.x, f.y, 2, 2)
		px.call(glint, f.x, f.y, 1, 1)
	# Moss clumps at the base
	var moss_pal: Array[Color] = [
		Color("#1d4522"), Color("#2b6630"), Color("#43943c"), Color("#70c44b"), Color("#a3e362")
	]
	_rumpun_daun_organik(img, 8.0, 26.0, 5.5, 2.6, moss_pal, 11)
	_rumpun_daun_organik(img, 33.0, 26.0, 5.0, 2.4, moss_pal, 22)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Metal ingot icon (16x16): a trapezoid with a bright top face. Colors: top, front, edge, shine, fleck.
func _buat_ikon_batang(top: Color, front: Color, edge: Color, shine: Color, fleck: Color) -> ImageTexture:
	var k := _buat_kanvas(16, 16)
	var img: Image = k["img"]
	_oval(img, 8.0, 13.2, 6.5, 1.6, Color(0.0, 0.0, 0.0, 0.28))
	_poly(img, [Vector2(2, 12), Vector2(2, 8), Vector2(14, 8), Vector2(14, 12)], front)
	_poly(img, [Vector2(5, 4), Vector2(11, 4), Vector2(14, 8), Vector2(2, 8)], top)
	_poly(img, [Vector2(2, 11), Vector2(14, 11), Vector2(14, 12), Vector2(2, 12)], edge)
	for x in range(3, 13):
		_set_px(img, x, 8, edge)
	_set_px(img, 6, 5, shine)
	_set_px(img, 7, 5, shine)
	_set_px(img, 5, 6, shine)
	_set_px(img, 4, 9, fleck)
	_set_px(img, 10, 10, fleck)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Metal nugget icon (16x16): a faceted oval lump with weathering flecks. Colors: dark, mid, light, hi, fleck.
func _buat_ikon_nugget(dark: Color, mid: Color, light: Color, hi: Color, fleck: Color) -> ImageTexture:
	var k := _buat_kanvas(16, 16)
	var img: Image = k["img"]
	_oval(img, 7.5, 9.4, 5.8, 4.5, dark)
	_oval(img, 7.4, 8.7, 5.3, 4.0, mid)
	_oval(img, 6.8, 7.6, 3.6, 2.4, light)
	_oval(img, 6.0, 6.8, 1.8, 1.1, hi)
	_oval(img, 12.0, 11.0, 2.4, 1.9, dark)
	_oval(img, 11.8, 10.5, 2.0, 1.5, mid)
	_set_px(img, 11, 10, light)
	_set_px(img, 4, 10, fleck)
	_set_px(img, 8, 11, fleck)
	_set_px(img, 9, 7, fleck)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## HUD food icon (16x16): a cluster of red berries on a leaf, sprite "icon_makanan".
func _buat_ikon_makanan() -> ImageTexture:
	var k := _buat_kanvas(16, 16)
	var img: Image = k["img"]

	# Fresh green leaf at the top
	var leaf_dark := Color("#1c451e")
	var leaf_mid := Color("#368032")
	var leaf_hi := Color("#74c947")

	_oval(img, 5.5, 4.2, 2.6, 1.5, leaf_dark)
	_oval(img, 5.5, 4.0, 2.0, 1.1, leaf_mid)
	_set_px(img, 5, 3, leaf_hi)

	_oval(img, 10.5, 4.2, 2.6, 1.5, leaf_dark)
	_oval(img, 10.5, 4.0, 2.0, 1.1, leaf_mid)
	_set_px(img, 10, 3, leaf_hi)
	_set_px(img, 8, 3, Color("#4a2810"))   # Small stalk

	# Cluster of 3 shiny red berries (4-level gradient plus white glint)
	var b_dark := Color("#691111")
	var b_mid := Color("#b81d1d")
	var b_hi := Color("#ef4444")
	var berries: Array[Vector2] = [
		Vector2(5.2, 8.2),
		Vector2(10.8, 8.2),
		Vector2(8.0, 11.0)
	]
	for b in berries:
		_oval(img, b.x, b.y + 0.4, 2.7, 2.6, b_dark)
		_oval(img, b.x, b.y, 2.3, 2.2, b_mid)
		_oval(img, b.x - 0.4, b.y - 0.4, 1.5, 1.4, b_hi)
		_set_px(img, int(b.x - 1.0), int(b.y - 1.0), Color("#ffffff"))

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Heart and meat icons (16x16); the meat is also the fauna drop ----------
## Heart icon (16x16), sprite "icon_hati".
func _buat_ikon_hati() -> ImageTexture:
	var k := _buat_kanvas(16, 16)
	var img: Image = k["img"]
	_ikon_bentuk_hati(img, Color("#991b1b"), Color("#dc2626"), Color("#ef4444"), Color("#ffffff"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Roasted meat on a bone (16x16): the meat icon and the world drop ("drop_daging" / "icon_daging").
func _buat_ikon_daging() -> ImageTexture:
	var k := _buat_kanvas(16, 16)
	var img: Image = k["img"]
	# White bone at both ends
	_oval(img, 3.2, 12.2, 1.8, 1.5, Color("#e5e7eb"))
	_oval(img, 4.2, 11.2, 1.6, 1.4, Color("#ffffff"))
	_oval(img, 12.6, 3.6, 1.8, 1.5, Color("#e5e7eb"))
	_oval(img, 11.8, 4.4, 1.5, 1.3, Color("#ffffff"))
	# Fatty roasted red meat cut
	_oval(img, 8.0, 8.0, 4.8, 3.8, Color("#7f1d1d"))
	_oval(img, 7.8, 7.6, 4.1, 3.1, Color("#b91c1c"))
	_oval(img, 7.3, 7.0, 2.8, 2.0, Color("#ef4444"))
	_oval(img, 8.8, 8.2, 1.4, 1.0, Color("#fde68a"))   # Fat fibres
	_set_px(img, 6, 6, Color("#fca5a5"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Safe fauna 1: ancient rabbit (24x20 px, small and quick) ----------
## Ancient rabbit sprite (24x20); [param frame] 0..1 is the hop animation frame. Sprites
## "fauna_kelinci_1/2", used by Fauna.gd.
func _buat_fauna_kelinci(frame: int) -> ImageTexture:
	var k := _buat_kanvas(24, 20)
	var img: Image = k["img"]
	var bob: float = -1.0 if frame == 1 else 0.0

	var fur_dark := Color("#6b5344")
	var fur_mid := Color("#9c7e68")
	var fur_hi := Color("#cbb099")

	# White cotton tail on the left
	_oval(img, 4.5, 12.5 + bob, 2.2, 2.2, Color("#e5e7eb"))
	_set_px(img, 4, int(12 + bob), Color("#ffffff"))

	# Rounded body
	_oval(img, 10.5, 13.0 + bob, 5.2, 3.8, fur_dark)
	_oval(img, 10.5, 12.4 + bob, 4.6, 3.2, fur_mid)
	_oval(img, 10.0, 11.5 + bob, 3.2, 1.8, fur_hi)

	# Hind and front legs
	var leg_shift: float = 1.5 if frame == 1 else 0.0
	_oval(img, 7.5 - leg_shift, 16.5, 2.4, 1.6, fur_dark)
	_oval(img, 14.5 + leg_shift, 16.5, 1.8, 1.4, fur_mid)

	# Head and long ears
	_oval(img, 16.2, 10.2 + bob, 3.4, 3.0, fur_mid)
	_oval(img, 16.0, 9.5 + bob, 2.5, 2.0, fur_hi)
	_oval(img, 14.2, 5.2 + bob, 1.3, 3.4, fur_dark)
	_oval(img, 15.8, 4.8 + bob, 1.3, 3.6, fur_mid)
	_set_px(img, 16, int(5 + bob), Color("#f9a8d4"))   # Inner ear

	# Eye and nose
	_set_px(img, 17, int(10 + bob), Color("#111827"))
	_set_px(img, 19, int(11 + bob), Color("#f472b6"))

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Safe fauna 2: ancient jungle fowl (28x28 px, bright comb) ----------
## Ancient jungle fowl sprite (28x28); [param frame] is the animation frame. Sprites
## "fauna_ayam_1/2".
func _buat_fauna_ayam(frame: int) -> ImageTexture:
	var k := _buat_kanvas(28, 28)
	var img: Image = k["img"]
	var bob: float = -1.0 if frame == 1 else 0.0

	# Slender yellow legs
	var l_off: int = -1 if frame == 1 else 1
	_set_px(img, 12 + l_off, 22, Color("#d97706"))
	_set_px(img, 12 + l_off, 23, Color("#f59e0b"))
	_set_px(img, 13 + l_off, 24, Color("#f59e0b"))
	_set_px(img, 16 - l_off, 22, Color("#d97706"))
	_set_px(img, 16 - l_off, 23, Color("#f59e0b"))
	_set_px(img, 17 - l_off, 24, Color("#f59e0b"))

	# Curved metallic green-blue tail feathers
	_oval(img, 6.5, 13.0 + bob, 3.2, 4.2, Color("#14532d"))
	_oval(img, 7.2, 12.2 + bob, 2.2, 3.0, Color("#15803d"))

	# Round body with warm plumage
	_oval(img, 13.5, 16.5 + bob, 5.6, 4.6, Color("#7c2d12"))
	_oval(img, 13.8, 15.8 + bob, 4.8, 3.8, Color("#c2410c"))
	_oval(img, 13.2, 15.6 + bob, 3.0, 2.2, Color("#ea580c"))   # Wing

	# Neck, head, red comb and beak
	_oval(img, 18.2, 11.2 + bob, 3.2, 3.4, Color("#ea580c"))
	_oval(img, 18.4, 10.2 + bob, 2.6, 2.4, Color("#f97316"))
	_oval(img, 18.0, 7.6 + bob, 2.0, 1.0, Color("#dc2626"))   # Comb: base plus 3 points
	for j in range(3):
		_oval(img, 16.8 + float(j) * 1.2, 6.4 + bob - (0.4 if j == 1 else 0.0), 0.75, 1.0, Color("#dc2626"))
	_set_px(img, 20, int(12 + bob), Color("#dc2626"))   # Wattle
	_set_px(img, 21, int(10 + bob), Color("#facc15"))   # Beak
	_set_px(img, 22, int(10 + bob), Color("#eab308"))
	_set_px(img, 19, int(9 + bob), Color("#111827"))   # Eye

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Safe fauna 3: ancient spotted deer (48x48 px, tall and antlered) ----------
## Ancient spotted deer sprite (48x48); [param frame] is the animation frame. Sprites
## "fauna_rusa_1/2".
func _buat_fauna_rusa(frame: int) -> ImageTexture:
	var k := _buat_kanvas(48, 48)
	var img: Image = k["img"]
	var stride: float = 2.5 if frame == 1 else -1.5

	var coat_dark := Color("#6e3b1e")
	var coat_mid := Color("#a85d32")
	var coat_hi := Color("#cf7e4a")
	var belly := Color("#ebd0b0")

	# 4 long slender legs
	_tapered_limb(img, Vector2(15, 29), Vector2(14 - stride, 43), 2.3, 1.3, coat_dark, coat_dark, coat_mid)
	_tapered_limb(img, Vector2(18, 30), Vector2(19 + stride, 44), 2.4, 1.3, coat_mid, coat_dark, coat_hi)
	_tapered_limb(img, Vector2(29, 30), Vector2(28 - stride, 44), 2.2, 1.3, coat_dark, coat_dark, coat_mid)
	_tapered_limb(img, Vector2(32, 29), Vector2(33 + stride, 43), 2.3, 1.3, coat_mid, coat_dark, coat_hi)

	# Small white tail
	_oval(img, 11.5, 23.5, 2.0, 2.2, Color("#f3f4f6"))

	# Deer body, cream belly and white spots
	_oval(img, 23.5, 25.5, 11.0, 6.2, coat_dark)
	_oval(img, 23.5, 24.5, 10.2, 5.4, coat_mid)
	_oval(img, 23.5, 27.5, 7.5, 2.4, belly)
	for spot in [Vector2(18, 22), Vector2(22, 21), Vector2(26, 22), Vector2(20, 24), Vector2(25, 24), Vector2(29, 23)]:
		_set_px(img, int(spot.x), int(spot.y), Color("#fef3c7"))

	# Long neck and head
	_tapered_limb(img, Vector2(32, 23), Vector2(35, 14), 4.0, 2.8, coat_mid, coat_dark, coat_hi)
	_oval(img, 36.5, 13.5, 4.4, 3.2, coat_mid)
	_oval(img, 39.5, 14.5, 2.6, 2.0, belly)   # Muzzle
	_set_px(img, 41, 14, Color("#1f2937"))   # Black nose
	_set_px(img, 37, 13, Color("#111827"))   # Eye

	# Branched antlers
	var horn := Color("#e5d5b7")
	_tapered_limb(img, Vector2(34, 10), Vector2(31, 3), 1.3, 0.8, horn, Color("#9ca3af"), Color("#ffffff"))
	_tapered_limb(img, Vector2(33, 7), Vector2(36, 4), 1.0, 0.7, horn, Color("#9ca3af"), Color("#ffffff"))
	_tapered_limb(img, Vector2(32, 5), Vector2(28, 4), 1.0, 0.7, horn, Color("#9ca3af"), Color("#ffffff"))

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Hostile fauna 1: tusked wild boar (42x32 px, sturdy and aggressive) ----------
## Tusked boar sprite (42x32); [param frame] is the animation frame. Sprites "fauna_babi_1/2".
func _buat_fauna_babi(frame: int) -> ImageTexture:
	var k := _buat_kanvas(42, 32)
	var img: Image = k["img"]
	var stride: float = 2.0 if frame == 1 else -1.5

	var fur_dark := Color("#291d18")
	var fur_mid := Color("#4a352b")
	var fur_hi := Color("#6e5143")

	# 4 short sturdy legs
	_tapered_limb(img, Vector2(12, 22), Vector2(11 - stride, 29), 2.6, 1.8, fur_dark, fur_dark, fur_mid)
	_tapered_limb(img, Vector2(16, 23), Vector2(17 + stride, 29), 2.6, 1.8, fur_mid, fur_dark, fur_hi)
	_tapered_limb(img, Vector2(27, 23), Vector2(26 - stride, 29), 2.6, 1.8, fur_dark, fur_dark, fur_mid)
	_tapered_limb(img, Vector2(31, 22), Vector2(32 + stride, 29), 2.6, 1.8, fur_mid, fur_dark, fur_hi)

	# Stocky coarse-furred body and back mane
	_oval(img, 21.0, 17.5, 11.5, 7.6, fur_dark)
	_oval(img, 21.0, 16.8, 10.6, 6.8, fur_mid)
	_oval(img, 20.0, 14.5, 8.0, 3.6, fur_hi)
	for sx in range(12, 29, 2):
		_set_px(img, sx, 9, fur_dark)
		_set_px(img, sx, 10, fur_hi)

	# Big head, flat snout and curved tusks
	_oval(img, 32.5, 17.5, 5.8, 5.2, fur_mid)
	_oval(img, 37.5, 19.0, 2.6, 2.8, Color("#9c6654"))   # Muzzle
	_set_px(img, 38, 18, Color("#1f2937"))
	_set_px(img, 33, 15, Color("#ef4444"))   # Fierce red eye

	# White tusks curving upward
	_tapered_limb(img, Vector2(35, 21), Vector2(39, 15), 1.4, 0.7, Color("#fef3c7"), Color("#d97706"), Color("#ffffff"))

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Hostile fauna 2: ancient wolf (46x34 px, fast and deadly) ----------
## Ancient wolf sprite (46x34); [param frame] is the animation frame. Sprites "fauna_serigala_1/2".
func _buat_fauna_serigala(frame: int) -> ImageTexture:
	var k := _buat_kanvas(46, 34)
	var img: Image = k["img"]
	var stride: float = 2.8 if frame == 1 else -2.0

	var w_dark := Color("#272b33")
	var w_mid := Color("#4b5563")
	var w_hi := Color("#9ca3af")

	# Bushy tail at the back
	_tapered_limb(img, Vector2(11, 18), Vector2(3, 22 if frame == 1 else 20), 3.2, 1.6, w_mid, w_dark, w_hi)

	# 4 muscular legs
	_tapered_limb(img, Vector2(14, 22), Vector2(12 - stride, 31), 2.4, 1.4, w_dark, w_dark, w_mid)
	_tapered_limb(img, Vector2(18, 22), Vector2(20 + stride, 31), 2.4, 1.4, w_mid, w_dark, w_hi)
	_tapered_limb(img, Vector2(29, 22), Vector2(27 - stride, 31), 2.4, 1.4, w_dark, w_dark, w_mid)
	_tapered_limb(img, Vector2(33, 22), Vector2(35 + stride, 31), 2.4, 1.4, w_mid, w_dark, w_hi)

	# Lean muscular body and thick shoulder mane
	_oval(img, 23.0, 18.5, 11.2, 5.8, w_dark)
	_oval(img, 23.0, 17.8, 10.2, 5.0, w_mid)
	_oval(img, 28.5, 16.5, 5.5, 4.8, w_hi)   # Thick neck mane

	# Wolf head, pointed ears and fanged jaw
	_oval(img, 35.5, 14.5, 4.8, 3.8, w_mid)
	_oval(img, 40.2, 15.5, 3.0, 2.0, w_hi)   # Muzzle
	# Pointed ears (triangles, stay sharp at ART_SCALE)
	_poly(img, [Vector2(31.8, 12.6), Vector2(33.2, 6.8), Vector2(35.0, 12.0)] as Array[Vector2], w_dark)
	_poly(img, [Vector2(34.0, 12.2), Vector2(35.8, 6.6), Vector2(37.2, 12.0)] as Array[Vector2], w_mid)
	_set_px(img, 36, 13, Color("#facc15"))   # Glowing yellow eye
	_set_px(img, 42, 15, Color("#111827"))   # Nose
	_set_px(img, 40, 17, Color("#ffffff"))   # Sharp fang

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Hostile fauna 3: sabertooth / smilodon (56x40 px, apex predator) ----------
## Sabertooth sprite (56x40); [param frame] is the animation frame. Sprites "fauna_harimau_1/2".
func _buat_fauna_harimau(frame: int) -> ImageTexture:
	var k := _buat_kanvas(56, 40)
	var img: Image = k["img"]
	var stride: float = 3.2 if frame == 1 else -2.2

	var t_dark := Color("#9a3412")
	var t_mid := Color("#ea580c")
	var t_hi := Color("#fb923c")
	var stripe := Color("#29170e")

	# Long tail with a dark tip
	_tapered_limb(img, Vector2(12, 20), Vector2(3, 15 if frame == 1 else 18), 2.4, 1.4, t_mid, t_dark, t_hi)

	# 4 big muscular legs
	_tapered_limb(img, Vector2(16, 25), Vector2(14 - stride, 37), 3.4, 2.2, t_dark, t_dark, t_mid)
	_tapered_limb(img, Vector2(21, 26), Vector2(23 + stride, 37), 3.4, 2.2, t_mid, t_dark, t_hi)
	_tapered_limb(img, Vector2(36, 26), Vector2(34 - stride, 37), 3.5, 2.2, t_dark, t_dark, t_mid)
	_tapered_limb(img, Vector2(41, 25), Vector2(43 + stride, 37), 3.5, 2.2, t_mid, t_dark, t_hi)

	# Long sturdy body and ancient tiger stripes
	_oval(img, 28.0, 21.5, 14.5, 7.5, t_dark)
	_oval(img, 28.0, 20.5, 13.5, 6.6, t_mid)
	_oval(img, 28.0, 24.5, 10.0, 2.6, Color("#fed7aa"))   # Light belly
	for lx in [19, 23, 27, 31, 35]:
		_tapered_limb(img, Vector2(lx, 15), Vector2(lx + 1, 21), 1.1, 0.7, stripe, stripe, stripe)

	# Big head, round ears and long saber fangs
	_oval(img, 44.5, 17.5, 6.2, 5.2, t_mid)
	_oval(img, 44.0, 16.5, 4.8, 3.8, t_hi)
	_oval(img, 49.5, 19.0, 3.2, 2.6, Color("#fed7aa"))
	_oval(img, 42.0, 12.2, 1.8, 1.8, t_dark)
	_set_px(img, 46, 16, Color("#fef08a"))   # Predator eye
	_set_px(img, 51, 18, Color("#111827"))   # Nose

	# Two long saber fangs reaching below the jaw
	_tapered_limb(img, Vector2(48, 21), Vector2(48, 27), 1.3, 0.5, Color("#f8fafc"), Color("#cbd5e1"), Color("#ffffff"))
	_tapered_limb(img, Vector2(50, 21), Vector2(50, 26), 1.2, 0.5, Color("#f8fafc"), Color("#cbd5e1"), Color("#ffffff"))

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Ice-age megafauna (old and new stone age) ----------
## Shaggy hair hanging from the lower edge of a body oval (cx, cy, rx, ry): [param n] strands,
## long and tapering, in the ramp [param pal] (dark, mid, light); [param seed_val] keeps it fixed.
func _fur_fringe(img: Image, cx: float, cy: float, rx: float, ry: float, n: int, length: float,
		pal: Array[Color], seed_val: int) -> void:
	for i in n:
		var t: float = (float(i) + 0.5) / float(n)
		var ang: float = PI * (0.08 + 0.84 * t)
		var root := Vector2(cx + cos(ang) * rx * -1.0 + 0.0, cy + sin(ang) * ry * 0.92)
		root.x = cx - rx + 2.0 * rx * t
		var l: float = length * (0.6 + 0.6 * _hash2d(i, seed_val, 7))
		var sway: float = (_hash2d(i, seed_val, 9) - 0.5) * 3.0
		var c: Color = pal[i % 3]
		_tapered_limb(img, root, root + Vector2(sway, l), 1.5, 0.5, c, pal[0], pal[2])


## Light hair streaks over a body oval: short strokes running back and down.
func _fur_streaks(img: Image, cx: float, cy: float, rx: float, ry: float, n: int, col: Color, seed_val: int) -> void:
	for i in n:
		var x: float = cx + (_hash2d(i, seed_val, 1) - 0.5) * rx * 1.6
		var y: float = cy + (_hash2d(i, seed_val, 2) - 0.75) * ry * 1.2
		var dx: float = (x - cx) / rx
		var dy: float = (y - cy) / ry
		if dx * dx + dy * dy > 0.8:
			continue
		var c: Color = col if _hash2d(i, seed_val, 3) < 0.5 else col.darkened(0.45)
		_tapered_limb(img, Vector2(x, y), Vector2(x - 1.0, y + 2.6), 0.6, 0.3, c, c, c)


## Woolly mammoth (104x84): giant herd animal, calm until disturbed.
func _buat_fauna_mamut(frame: int) -> ImageTexture:
	var k := _buat_kanvas(104, 84)
	var img: Image = k["img"]
	var st: float = 3.0 if frame == 1 else -2.4
	var pal: Array[Color] = [Color("#2e1a10"), Color("#5c3820"), Color("#8f5f36")]
	var hi := Color("#b98652")
	var tusk := Color("#ede2c4")
	var tusk_d := Color("#a8956c")
	_oval(img, 52.0, 79.0, 38.0, 4.5, Color(0.05, 0.06, 0.03, 0.32))   # contact shadow
	# far legs, darker
	_tapered_limb(img, Vector2(30, 52), Vector2(29 - st, 77), 6.5, 5.4, pal[0], pal[0], pal[1])
	_tapered_limb(img, Vector2(66, 50), Vector2(67 + st, 77), 6.8, 5.6, pal[0], pal[0], pal[1])
	# body: sloping back, high domed shoulder
	_oval(img, 46.0, 46.0, 31.0, 21.0, pal[0])
	_oval(img, 46.0, 44.5, 29.5, 19.5, pal[1])
	_oval(img, 62.0, 35.0, 19.0, 17.0, pal[1])          # shoulder hump, one mass with the body
	_oval(img, 44.0, 34.0, 22.0, 7.0, pal[2])           # lit back
	_oval(img, 60.0, 25.0, 11.0, 5.0, pal[2])           # sun on the hump
	# head: dome forward of the hump
	_oval(img, 80.0, 36.0, 12.0, 13.0, pal[1])
	_oval(img, 78.0, 28.0, 8.0, 6.0, pal[2])
	_oval(img, 72.0, 38.0, 5.0, 7.0, pal[0])            # small ear
	# trunk curling down
	_tapered_limb(img, Vector2(88, 42), Vector2(91, 58), 4.6, 3.4, pal[1], pal[0], pal[2])
	_tapered_limb(img, Vector2(91, 58), Vector2(88, 72), 3.4, 2.0, pal[1], pal[0], pal[2])
	_tapered_limb(img, Vector2(88, 72), Vector2(85, 74), 2.0, 1.4, pal[0], pal[0], pal[1])
	# near legs
	_tapered_limb(img, Vector2(36, 54), Vector2(35 + st, 78), 7.0, 5.8, pal[1], pal[0], pal[2])
	_tapered_limb(img, Vector2(72, 52), Vector2(73 - st, 78), 7.2, 6.0, pal[1], pal[0], pal[2])
	_oval(img, 35.0 + st, 78.0, 6.0, 1.8, Color("#3a3530"))   # toenails
	_oval(img, 73.0 - st, 78.0, 6.2, 1.8, Color("#3a3530"))
	# long shaggy coat hanging off the belly and flanks
	_fur_fringe(img, 46.0, 50.0, 30.0, 14.0, 22, 14.0, pal, 11)
	_fur_fringe(img, 72.0, 44.0, 10.0, 10.0, 7, 12.0, pal, 12)
	_fur_streaks(img, 46.0, 42.0, 28.0, 17.0, 24, hi, 13)
	_fur_streaks(img, 62.0, 32.0, 15.0, 14.0, 9, hi, 14)
	# great curved tusks, sweeping out and up
	_tapered_limb(img, Vector2(86, 47), Vector2(94, 56), 2.6, 2.2, tusk, tusk_d, Color.WHITE)
	_tapered_limb(img, Vector2(94, 56), Vector2(101, 50), 2.2, 1.5, tusk, tusk_d, Color.WHITE)
	_tapered_limb(img, Vector2(101, 50), Vector2(100, 42), 1.5, 0.6, tusk, tusk_d, Color.WHITE)
	_set_px(img, 82, 31, Color("#120a06"))              # eye
	_set_px(img, 83, 30, Color("#e8d6b0"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)


## Cave lion (68x44): calm pale-furred hunter, almost maneless.
func _buat_fauna_singa_gua(frame: int) -> ImageTexture:
	var k := _buat_kanvas(68, 44)
	var img: Image = k["img"]
	# Leg stride offset for the two animation frames, then the palette
	var st: float = 3.4 if frame == 1 else -2.6
	var d := Color("#7a5a32")
	var m := Color("#c19a62")
	var h := Color("#e4c690")
	var belly := Color("#efdcb6")
	# Ground shadow, tail, then the far legs
	_oval(img, 34.0, 41.5, 24.0, 2.6, Color(0.05, 0.06, 0.03, 0.30))
	_tapered_limb(img, Vector2(14, 22), Vector2(3, 17 if frame == 1 else 21), 2.2, 1.2, m, d, h)
	_oval(img, 3.0, 17.0 if frame == 1 else 21.0, 2.0, 2.0, Color("#3b2a18"))   # tail tuft
	_tapered_limb(img, Vector2(19, 28), Vector2(17 - st, 41), 3.6, 2.4, d, d, m)
	_tapered_limb(img, Vector2(46, 28), Vector2(48 + st, 41), 3.8, 2.6, d, d, m)
	# Body: dark rim, mid coat, light back and belly
	_oval(img, 32.0, 24.0, 17.0, 8.6, d)
	_oval(img, 32.0, 23.0, 16.0, 7.8, m)
	_oval(img, 30.0, 19.5, 12.0, 3.2, h)
	_oval(img, 32.0, 28.5, 12.0, 2.6, belly)
	_oval(img, 45.0, 21.0, 6.5, 7.5, m)                # shoulders
	# Near legs
	_tapered_limb(img, Vector2(24, 29), Vector2(25 + st, 41), 3.8, 2.6, m, d, h)
	_tapered_limb(img, Vector2(50, 28), Vector2(51 - st, 41), 4.0, 2.6, m, d, h)
	_oval(img, 54.0, 17.5, 7.0, 6.0, m)                # head
	_oval(img, 53.0, 15.5, 5.0, 3.6, h)
	_oval(img, 59.5, 20.0, 3.6, 2.8, belly)            # muzzle
	_oval(img, 50.5, 11.5, 2.0, 2.0, d)                # round ear
	_oval(img, 47.0, 19.0, 3.0, 5.0, Color("#a88452")) # faint ruff
	# Eye, nose
	_set_px(img, 56, 16, Color("#2a1a08"))
	_set_px(img, 57, 16, Color("#f6d36a"))
	_set_px(img, 62, 19, Color("#2a1a12"))
	# Fur streaks, then shading and outline
	_fur_streaks(img, 32.0, 22.0, 15.0, 7.0, 8, h, 21)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)


## Cave bear (70x54): humpbacked giant that guards its cave and territory.
func _buat_fauna_beruang_gua(frame: int) -> ImageTexture:
	var k := _buat_kanvas(70, 54)
	var img: Image = k["img"]
	# Leg stride offset for the two animation frames, then the palette
	var st: float = 2.4 if frame == 1 else -2.0
	var pal: Array[Color] = [Color("#24160e"), Color("#4a3020"), Color("#73503a")]
	var hi := Color("#94704f")
	# Ground shadow and the far legs
	_oval(img, 35.0, 51.0, 26.0, 3.0, Color(0.05, 0.06, 0.03, 0.32))
	_tapered_limb(img, Vector2(20, 34), Vector2(19 - st, 50), 5.4, 4.4, pal[0], pal[0], pal[1])
	_tapered_limb(img, Vector2(48, 33), Vector2(49 + st, 50), 5.6, 4.6, pal[0], pal[0], pal[1])
	# Body with the shoulder hump and lit back
	_oval(img, 32.0, 31.0, 20.0, 13.0, pal[0])
	_oval(img, 32.0, 30.0, 19.0, 12.0, pal[1])
	_oval(img, 44.0, 23.0, 11.0, 10.0, pal[1])         # shoulder hump
	_oval(img, 30.0, 23.5, 13.0, 4.6, pal[2])
	_oval(img, 43.0, 16.5, 7.0, 3.6, hi)
	# Near legs and claws
	_tapered_limb(img, Vector2(25, 36), Vector2(26 + st, 51), 5.8, 4.6, pal[1], pal[0], pal[2])
	_tapered_limb(img, Vector2(52, 34), Vector2(53 - st, 51), 6.0, 4.8, pal[1], pal[0], pal[2])
	_oval(img, 26.0 + st, 51.0, 4.6, 1.4, Color("#cfc2a8"))   # claws
	_oval(img, 53.0 - st, 51.0, 4.8, 1.4, Color("#cfc2a8"))
	# Head, muzzle and ears
	_oval(img, 57.0, 25.0, 8.5, 7.5, pal[1])           # big head
	_oval(img, 56.0, 22.0, 6.0, 4.0, pal[2])
	_oval(img, 64.0, 28.0, 4.0, 3.2, Color("#6b4c36")) # muzzle
	_oval(img, 51.5, 17.5, 2.4, 2.4, pal[0])           # ears
	_oval(img, 55.5, 16.5, 2.2, 2.2, pal[1])
	_set_px(img, 59, 23, Color("#0e0804"))
	_set_px(img, 67, 27, Color("#0e0804"))
	# Shaggy fur fringe and streaks
	_fur_fringe(img, 32.0, 36.0, 18.0, 8.0, 12, 6.0, pal, 31)
	_fur_streaks(img, 32.0, 28.0, 18.0, 11.0, 14, hi, 32)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)


## Woolly rhino (84x56): long curved horn, shaggy grey-brown coat.
func _buat_fauna_badak_berbulu(frame: int) -> ImageTexture:
	var k := _buat_kanvas(84, 56)
	var img: Image = k["img"]
	var st: float = 2.6 if frame == 1 else -2.0
	var pal: Array[Color] = [Color("#2f2a22"), Color("#5e5444"), Color("#8c7f68")]
	var hi := Color("#b3a68a")
	var horn := Color("#d9cdb0")
	var horn_d := Color("#8a7b5c")
	_oval(img, 40.0, 53.0, 30.0, 3.0, Color(0.05, 0.06, 0.03, 0.32))
	_tapered_limb(img, Vector2(22, 36), Vector2(21 - st, 52), 5.0, 4.2, pal[0], pal[0], pal[1])
	_tapered_limb(img, Vector2(54, 36), Vector2(55 + st, 52), 5.2, 4.4, pal[0], pal[0], pal[1])
	_oval(img, 38.0, 32.0, 25.0, 13.0, pal[0])
	_oval(img, 38.0, 31.0, 24.0, 12.0, pal[1])
	_oval(img, 50.0, 24.0, 11.0, 9.0, pal[1])          # neck hump
	_oval(img, 34.0, 24.5, 17.0, 4.6, pal[2])
	_tapered_limb(img, Vector2(28, 38), Vector2(29 + st, 53), 5.4, 4.4, pal[1], pal[0], pal[2])
	_tapered_limb(img, Vector2(58, 37), Vector2(59 - st, 53), 5.6, 4.6, pal[1], pal[0], pal[2])
	_oval(img, 66.0, 34.0, 10.0, 7.0, pal[1])          # long low head
	_oval(img, 64.0, 31.0, 7.0, 3.6, pal[2])
	_oval(img, 58.0, 25.0, 2.0, 3.0, pal[0])           # ear
	_set_px(img, 66, 32, Color("#0e0b06"))
	# two horns: the great front one sweeps forward and up
	_tapered_limb(img, Vector2(73, 33), Vector2(79, 22), 3.0, 1.6, horn, horn_d, Color.WHITE)
	_tapered_limb(img, Vector2(79, 22), Vector2(82, 15), 1.6, 0.5, horn, horn_d, Color.WHITE)
	_tapered_limb(img, Vector2(68, 30), Vector2(70, 25), 1.8, 0.8, horn, horn_d, Color.WHITE)
	_fur_fringe(img, 38.0, 38.0, 23.0, 8.0, 16, 9.0, pal, 41)
	_fur_streaks(img, 38.0, 29.0, 23.0, 11.0, 16, hi, 42)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)


# ---------- Villager and relationship icons (16x16) ----------
## Villager icon (16x16): a head and shoulders, sprite "icon_warga".
func _buat_ikon_warga() -> ImageTexture:
	var k := _buat_kanvas(16, 16)
	var img: Image = k["img"]
	# Head and hair
	_oval(img, 8.0, 5.2, 3.0, 3.0, Color("#f2c29b"))
	_oval(img, 8.0, 3.6, 3.2, 1.8, Color("#54331d"))
	_set_px(img, 7, 5, Color("#111827"))
	_set_px(img, 9, 5, Color("#111827"))
	# Shoulders and hide tunic
	_oval(img, 8.0, 12.2, 5.2, 3.6, Color("#b45309"))
	_oval(img, 8.0, 11.8, 4.2, 2.8, Color("#d97706"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Relationship heart icon (16x16), sprite "icon_relasi".
func _buat_ikon_relasi() -> ImageTexture:
	var k := _buat_kanvas(16, 16)
	var img: Image = k["img"]
	_ikon_bentuk_hati(img, Color("#9d174d"), Color("#ec4899"), Color("#f472b6"), Color("#fbcfe8"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Heart in a 16x16 icon: two round lobes over a pointed base, lit from the top left.
func _ikon_bentuk_hati(img: Image, dark: Color, mid: Color, light: Color, shine: Color) -> void:
	_oval(img, 5.0, 5.8, 3.5, 3.3, dark)
	_oval(img, 11.0, 5.8, 3.5, 3.3, dark)
	_poly(img, [Vector2(1.6, 6.8), Vector2(14.4, 6.8), Vector2(8.0, 14.6)] as Array[Vector2], dark)
	_oval(img, 5.0, 5.9, 2.8, 2.6, mid)
	_oval(img, 11.0, 5.9, 2.8, 2.6, mid)
	_poly(img, [Vector2(2.4, 6.9), Vector2(13.6, 6.9), Vector2(8.0, 13.5)] as Array[Vector2], mid)
	_oval(img, 4.8, 5.2, 1.8, 1.4, light)
	_oval(img, 4.3, 4.6, 0.7, 0.6, shine)

# ---------- GENERATOR SPRITE NPC LAKI-LAKI & PEREMPUAN (48x64 px - Setara Chief) ----------
# ==============================================================================
# HELD ITEMS AND BUILDING SPRITES
#   A. Item in a character's hand: drawn by _hm_render via _hm_gambar_item(held).
#      held = "<kind>:<material>", kinds: axe pickaxe spear club sword bow stick (plus job tools).
#   B. Building sprites (tech-unlocked houses and workshops), reached through get_sprite().
# ==============================================================================

# ==============================================================================
# A. HELD ITEMS
# ==============================================================================
## Direction vector of a held item in rig space, projected with yaw [param pc], [param ps]; used to
## aim tools and weapons.
func _hm_dir(x: float, y: float, z: float, pc: float, ps: float) -> Vector2:
	return Vector2(x * pc + z * ps, y + (z * pc - x * ps) * 0.22)

## Returns the 3-tone material of an item for [param material] (batu, obsidian, perunggu, besi, kayu,
## ...).
func _hm_item_mat(material: String) -> Dictionary:
	var shaft: Array[Color] = _hm_mat(Color("#3b2210"), Color("#6b4423"), Color("#9a6a3c"))
	var head: Array[Color] = shaft
	match material:
		"batu":
			head = _hm_mat(Color("#4b5560"), Color("#7b8794"), Color("#b4c0cd"))
		"obsidian":
			# black glass with a cold blue-violet sheen
			head = _hm_mat(Color("#0e0c16"), Color("#2a2540"), Color("#8a8ae6"))
		"perunggu":
			head = _hm_mat(Color("#7a3e12"), Color("#c47a2c"), Color("#f4c26b"))
		"besi":
			head = _hm_mat(Color("#3f4650"), Color("#8b96a3"), Color("#dfe6ee"))
	return {"shaft": shaft, "head": head}

## Draws the item [param held] ("<kind>:<material>", e.g. "axe:batu") in the hand of arm [param am]; [param aksi] is true while the character is mid-action (swing pose).
func _hm_gambar_item(img: Image, held: String, am: Dictionary, c: Dictionary, aksi: bool) -> void:
	if held == "":
		return
	var parts: PackedStringArray = held.split(":")
	# Parse "<kind>:<material>" and pick the item material
	var kind: String = parts[0]
	var material: String = parts[1] if parts.size() > 1 else "kayu"
	var mats: Dictionary = _hm_item_mat(material)
	var shaft: Array[Color] = mats["shaft"]
	var head: Array[Color] = mats["head"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var ha: Vector2 = am["ha"]
	var sh: Vector2 = am["sh"]

	var side: float = signf(sh.x - float(c["cx"]))
	if side == 0.0:
		side = 1.0
	var bs: float = signf(ps) if absf(ps) > 0.3 else side
	if bs == 0.0:
		bs = 1.0

	var dir: Vector2
	if aksi:
		dir = _hm_dir(0.5 * side, -0.45, 0.8, pc, ps)   # swung forward
	else:
		dir = _hm_dir(0.15 * side, -0.92, 0.35, pc, ps)   # held upright
	dir = dir.normalized()
	var perp := Vector2(-dir.y, dir.x)
	if perp.x * bs < 0.0:
		perp = -perp
	var base: Vector2 = ha - dir * 2.5

	match kind:
		"stick":
			_hm_capsule(img, base, base + dir * 14.0, 0.95, 0.75, shaft)
		"axe":
			var tip: Vector2 = base + dir * 14.0
			_hm_capsule(img, base, tip, 0.8, 0.7, shaft)
			_hm_ellipse(img, tip - dir * 1.4 + perp * 1.7, 3.0, 2.1, head, atan2(perp.y, perp.x))
		"pickaxe":
			var tip2: Vector2 = base + dir * 13.5
			_hm_capsule(img, base, tip2, 0.8, 0.7, shaft)
			_hm_capsule(img, tip2 - dir * 0.6, tip2 + perp * 4.6 - dir * 1.8, 1.1, 0.35, head)
			_hm_capsule(img, tip2 - dir * 0.6, tip2 - perp * 4.6 - dir * 1.8, 1.1, 0.35, head)
		"spear":
			var tip3: Vector2 = base + dir * 21.0
			_hm_capsule(img, base - dir * 2.0, tip3, 0.75, 0.6, shaft)
			_hm_capsule(img, tip3 - dir * 0.8, tip3 + dir * 3.6, 1.5, 0.15, head)
		"club":
			var tip4: Vector2 = base + dir * 9.0
			_hm_capsule(img, base, tip4, 0.9, 0.9, shaft)
			_hm_ellipse(img, tip4 + dir * 1.4, 2.8, 3.3, head, atan2(dir.y, dir.x))
		"sword":
			var guard: Vector2 = base + dir * 2.0
			_hm_capsule(img, base, guard, 0.85, 0.85, shaft)
			_hm_capsule(img, guard - perp * 2.0, guard + perp * 2.0, 0.6, 0.6, shaft)
			_hm_capsule(img, guard, guard + dir * 14.0, 1.1, 0.45, head)
		"scroll":
			var mid2: Vector2 = ha + Vector2(0.0, -0.5)
			_hm_capsule(img, mid2 - perp * 2.6, mid2 + perp * 2.6, 1.3, 1.3, _hm_mat(Color("#a89878"), Color("#e8dcc0"), Color("#fff8e8")))
			_hm_ellipse(img, mid2 - perp * 3.0, 0.7, 0.7, _hm_mat(Color("#4a2a12"), Color("#7a4a26"), Color("#a8693a")))
			_hm_ellipse(img, mid2 + perp * 3.0, 0.7, 0.7, _hm_mat(Color("#4a2a12"), Color("#7a4a26"), Color("#a8693a")))
		"mallet":
			var tip5: Vector2 = base + dir * 9.0
			_hm_capsule(img, base, tip5, 0.75, 0.75, shaft)
			# a pale hardwood head, bound in iron, so it reads against a leather apron
			var mh: Array[Color] = _hm_mat(Color("#8a6a3a"), Color("#d8b47a"), Color("#f6e0b0"))
			_hm_capsule(img, tip5 - perp * 2.6, tip5 + perp * 2.6, 2.0, 2.0, mh)
			_hm_capsule(img, tip5 - perp * 1.2, tip5 - perp * 0.6, 2.1, 2.1, _hm_mat(Color("#2a2c34"), Color("#5a606c"), Color("#a0a8b4")))
		"bow":
			var top: Vector2 = ha + Vector2(0.0, -8.5)
			var bot: Vector2 = ha + Vector2(0.0, 7.5)
			var mid: Vector2 = ha + Vector2(bs * 2.6, -0.5)
			_hm_capsule(img, top, mid, 0.6, 0.9, shaft)
			_hm_capsule(img, mid, bot, 0.9, 0.6, shaft)
			_hm_capsule(img, top, bot, 0.22, 0.22, _hm_flat(Color("#e8dcc0")))

# ==============================================================================
# B. BUILDING SPRITES
# ==============================================================================
## Draws a plank surface (horizontal or [param vertical]) in a rectangle, with seams and grain.
func _bld_planks(img: Image, x: int, y: int, w: int, h: int, vertical: bool, seed_val: int) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			var u: int = (xx - x) if vertical else (yy - y)
			var col := Color("#8c552b")
			match u % 5:
				0: col = Color("#4a2912")
				1: col = Color("#a26834")
				3: col = Color("#764622")
			var n: float = _hash2d(xx, yy, seed_val)
			if n > 0.90:
				col = col.lightened(0.12)
			elif n < 0.08:
				col = col.darkened(0.15)
			_set_px(img, xx, yy, col)

## Draws a stone-brick wall in a rectangle in the base color [param base].
func _bld_bricks(img: Image, x: int, y: int, w: int, h: int, seed_val: int, base: Color = Color("#7b8591")) -> void:
	for yy in range(h):
		var row: int = int(floor(float(yy) / 4.0))
		var off: int = 4 if (row % 2 == 1) else 0
		for xx in range(w):
			var mortar: bool = (yy % 4 == 3) or (((xx + off) % 9) == 8)
			var n: float = _hash2d(int(floor(float(xx + off) / 9.0)), row, seed_val)
			var col: Color = base.darkened(0.30) if mortar else base.lerp(base.lightened(0.20), n)
			if not mortar and yy % 4 == 0:
				col = col.lightened(0.10)
			if xx < 2 and not mortar:
				col = col.lightened(0.08)
			_set_px(img, x + xx, y + yy, col)

## Draws a triangular thatch gable from the apex down to [param base_y] in two tones.
func _bld_thatch(img: Image, apex_x: float, apex_y: float, half_w: float, base_y: float, c1: Color, c2: Color, seed_val: int) -> void:
	var rows: int = int(base_y - apex_y)
	for r in range(rows + 1):
		var t: float = float(r) / float(maxi(1, rows))
		var hw: float = half_w * t + 1.0
		var y: int = int(apex_y) + r
		for x in range(int(apex_x - hw), int(apex_x + hw) + 1):
			var n: float = _hash2d(x, y, seed_val)
			var col: Color = c1 if ((x + r) % 4 != 0) else c2
			if float(x) < apex_x:
				col = col.lightened(0.08)
			else:
				col = col.darkened(0.10)
			if n > 0.88:
				col = col.lightened(0.15)
			elif n < 0.10:
				col = col.darkened(0.20)
			_set_px(img, x, y, col)

## Draws roof-tile bands in a rectangle between [param y0] and [param y1].
func _bld_tile_bands(img: Image, y0: int, y1: int, x0: int, x1: int, base: Color, band: Color) -> void:
	# Band rows every 4 world pixels; each band is one texel tall (finer at ART_SCALE)
	for wy in range(y0, y1, 4):
		var y: int = wy * _s
		for x in range(x0 * _s, x1 * _s):
			if x >= 0 and x < img.get_width() and y >= 0 and y < img.get_height() and img.get_pixel(x, y) == base:
				img.set_pixel(x, y, band)

# ==============================================================================
# BUILDING SPRITES: oblique projection, long body running to the back, two-slope roofs
#
# Projection: a ground point d pixels deep to the back is drawn d pixels higher on screen;
# a height h is also h pixels higher. That is why the back roof slope shows above the ridge.
# ==============================================================================

## Per building id: "foot" collision footprint rects, "stair" (x, half_w, run, rise) and "deck"
## walkable platform rect, all in pixels relative to the building anchor. Read through
## get_building_plan by Building.gd / PlacedBuilding.gd.
const BUILDING_PLAN: Dictionary = {
	"rumah_panggung": {
		"foot": [Rect2(-90, -210, 180, 150)],
		"stair": {"x": 0.0, "half_w": 22.0, "run": 56.0, "rise": 44.0},
		"deck": Rect2(-90, -104, 180, 48)
	},
	"rumah_joglo": {
		"foot": [Rect2(-120, -210, 240, 166)],
		"stair": {"x": 0.0, "half_w": 30.0, "run": 40.0, "rise": 18.0},
		"deck": Rect2(-110, -100, 220, 60)
	},
	"rumah_bangsawan": {
		"foot": [Rect2(-100, -200, 200, 160)],
		"stair": {"x": 0.0, "half_w": 26.0, "run": 36.0, "rise": 22.0},
		"deck": Rect2(-84, -84, 168, 48)
	},
	"benteng_desa": {
		"foot": [Rect2(-110, -110, 220, 58), Rect2(-152, -124, 44, 76), Rect2(108, -124, 44, 76), Rect2(-100, -176, 200, 64)],
		"stair": {"x": -70.0, "half_w": 20.0, "run": 48.0, "rise": 56.0},
		"deck": Rect2(-110, -88, 220, 40)
	},
	"lumbung_desa": {
		"foot": [Rect2(-80, -160, 160, 124)],
		"stair": {"x": 0.0, "half_w": 20.0, "run": 32.0, "rise": 28.0},
		"deck": Rect2(-64, -72, 128, 40)
	}
}

## Returns the BUILDING_PLAN entry (foot, stair, deck) of building [param id], or {} when it has
## none. Called by Building.gd / PlacedBuilding.gd for collision and the walkable deck.
func get_building_plan(id: String) -> Dictionary:
	return BUILDING_PLAN.get(id, {})

# ---------------------------------------------------------------- Sprite lookup by name
## Main entry point of this autoload for world art: returns the cached texture for [param
## sprite_name] (building, resource, fauna, icon...). Names listed in HD_SPRITES / HD_BUILDINGS are
## drawn at ART_SCALE through _draw_hd. Called by most scenes (Building.gd, ResourceNode.gd,
## Fauna.gd, HUD, ...).
func get_sprite(sprite_name: String) -> ImageTexture:
	if _cache.has(sprite_name):
		return _cache[sprite_name]
	if sprite_name == "kayu" or sprite_name == "makanan":
		_cache[sprite_name] = get_sprite(sprite_name + "_0")   # same drawing, build once
		return _cache[sprite_name]
	# Names in HD_SPRITES / HD_BUILDINGS are drawn at ART_SCALE, the rest at world density
	var tex: ImageTexture = null
	if sprite_name in HD_SPRITES or sprite_name in HD_BUILDINGS:
		tex = _draw_hd(func() -> ImageTexture: return _build_sprite(sprite_name))
	else:
		tex = _build_sprite(sprite_name)
	_cache[sprite_name] = tex
	return tex

## Draws a sprite that get_sprite has not cached: first the new building drawers, then the CityArt
## autoload (city buildings), then _get_sprite_lama.
func _build_sprite(sprite_name: String) -> ImageTexture:
	var tex: ImageTexture = null
	match sprite_name:
		"drop_daging": tex = _buat_ikon_daging()   # world drop; "icon_daging" stays the UI size
		"rumah_purba": tex = _buat_rumah_purba()
		"gubuk_kayu": tex = _buat_gubuk_kayu()
		"rumah_batu": tex = _buat_rumah_batu()
		"bengkel_perunggu": tex = _buat_bengkel_perunggu()
		"bengkel_batu_hitam": tex = _buat_bengkel_batu_hitam()
		"rumah_panggung": tex = _buat_rumah_panggung(0)
		"rumah_panggung_atap": tex = _buat_rumah_panggung(1)
		"lumbung_desa": tex = _buat_lumbung_desa(0)
		"lumbung_desa_atap": tex = _buat_lumbung_desa(1)
		"rumah_joglo": tex = _buat_rumah_joglo(0)
		"rumah_joglo_atap": tex = _buat_rumah_joglo(1)
		"rumah_bangsawan": tex = _buat_rumah_bangsawan(0)
		"rumah_bangsawan_atap": tex = _buat_rumah_bangsawan(1)
		"benteng_desa": tex = _buat_benteng_desa(0)
		"benteng_desa_atap": tex = _buat_benteng_desa(1)
		"icon_koin": tex = CityArt.coin_icon()
	# -> CityArt.gd: city-era buildings
	if tex == null and sprite_name in CityArt.IDS:
		tex = CityArt.building(sprite_name, 0)
	if tex == null:
		# Everything else (trees, resources, fauna, icons, simple buildings)
		tex = _get_sprite_lama(sprite_name)
	return tex

## Sprites drawn at ART_SCALE (the rest stay at world density until their turn).
const HD_SPRITES: Array[String] = [
	"kayu", "kayu_0", "kayu_1", "kayu_2", "kayu_3", "kayu_4", "kayu_5",
	"makanan", "makanan_0", "makanan_1", "batu", "tunggul", "kayu_tumbang",
	"pakis_hutan", "bunga_liar", "bijih_tembaga", "bijih_besi", "bijih_emas",
	"fauna_mamut_1", "fauna_mamut_2", "fauna_singa_gua_1", "fauna_singa_gua_2",
	"fauna_beruang_gua_1", "fauna_beruang_gua_2", "fauna_badak_berbulu_1", "fauna_badak_berbulu_2"
]
## Buildings drawn at ART_SCALE (bodies, roof layers and campfire frames).
const HD_BUILDINGS: Array[String] = [
	"tenda_purba", "api_unggun", "api_unggun_0", "api_unggun_1", "api_unggun_2", "api_unggun_3",
	"api_unggun_4", "api_unggun_5", "ladang_berry", "jembatan",
	"rumah_purba", "gubuk_kayu", "rumah_batu", "bengkel_perunggu", "bengkel_batu_hitam",
	"rumah_panggung", "rumah_panggung_atap", "lumbung_desa", "lumbung_desa_atap",
	"rumah_joglo", "rumah_joglo_atap", "rumah_bangsawan", "rumah_bangsawan_atap",
	"benteng_desa", "benteng_desa_atap",
	"fauna_kelinci_1", "fauna_kelinci_2", "fauna_ayam_1", "fauna_ayam_2", "fauna_rusa_1", "fauna_rusa_2",
	"fauna_babi_1", "fauna_babi_2", "fauna_serigala_1", "fauna_serigala_2", "fauna_harimau_1", "fauna_harimau_2",
	"drop_daging",
	"icon_warga", "icon_relasi", "icon_kayu", "icon_batu", "icon_makanan", "icon_tembaga",
	"icon_besi", "icon_emas", "icon_hati", "icon_daging"
]

# ---------------------------------------------------------------- Building drawing helpers
## Darkens an existing rectangle of the image by [param amt] (used for shadows under roofs and in
## doorways).
func _bld_gelap(img: Image, x: int, y: int, w: int, h: int, amt: float) -> void:
	x *= _s
	y *= _s
	w *= _s
	h *= _s
	for yy in range(maxi(0, y), mini(img.get_height(), y + h)):
		for xx in range(maxi(0, x), mini(img.get_width(), x + w)):
			var c: Color = img.get_pixel(xx, yy)
			if c.a > 0.5:
				img.set_pixel(xx, yy, c.darkened(amt))

## Draws a vertical post from [param y0] to [param y1] with mid, dark and highlight tones.
func _bld_tiang(img: Image, x: int, y0: int, y1: int, w: int, mid: Color, dark: Color, hi: Color) -> void:
	var q: int = maxi(1, w / 4)
	_ik_rect(img, x, y0, w, y1 - y0, mid)
	_ik_rect(img, x, y0, q, y1 - y0, hi)
	_ik_rect(img, x + w - q, y0, q, y1 - y0, dark)

## Draws a small window with a lit interior [param glow] and a frame.
func _bld_jendela(img: Image, x: int, y: int, w: int, h: int, glow: Color, frame: Color) -> void:
	_ik_rect(img, x - 2, y - 2, w + 4, h + 4, frame)
	_ik_rect(img, x, y, w, h, glow)
	_ik_rect(img, x, y, w, 2, glow.darkened(0.35))
	_ik_rect(img, x + w / 2, y, 1, h, frame)
	_ik_rect(img, x, y + h / 2, w, 1, frame)
	_ik_rect(img, x - 3, y + h + 2, w + 6, 2, frame.lightened(0.15))

## Draws a low fence from [param x0] to [param x1] standing on [param y_base].
func _bld_pagar(img: Image, x0: int, x1: int, y_base: int, h: int, mid: Color, hi: Color) -> void:
	for bx in range(x0 + 2, x1 - 1, 7):
		_ik_rect(img, bx, y_base - h + 3, 3, h - 3, mid)
		_ik_rect(img, bx, y_base - h + 3, 1, h - 3, hi)
	_ik_rect(img, x0, y_base - h, x1 - x0, 3, mid)
	_ik_rect(img, x0, y_base - h, x1 - x0, 1, hi)

## Draws a trapezoid roof. [param mode] 0 = fibre/thatch, 1 = tiles; [param kasar] gives a jagged, darkened bottom edge.
func _bld_atap(img: Image, y_top: int, y_bot: int, xtl: float, xtr: float, xbl: float, xbr: float, base: Color, dark: Color, light: Color, mode: int, seed_val: int, kasar: bool = true) -> void:
	# Row by row between the top and bottom edges, interpolating the left and right x
	var rows: int = y_bot - y_top
	for y in range(y_top, y_bot + 1):
		var t: float = float(y - y_top) / float(maxi(1, rows))
		var xl: float = lerpf(xtl, xbl, t)
		var xr: float = lerpf(xtr, xbr, t)
		var wd: float = maxf(1.0, xr - xl)
		for x in range(int(xl), int(xr) + 1):
			if kasar and mode == 0 and (y_bot - y) < int(3.0 * absf(sin(float(x) * 0.55 + float(seed_val)))):
				continue
			var u: float = (float(x) - xl) / wd
			var col: Color = base
			var ry: int = y - y_top
			if mode == 0:
				var s: float = _hash2d(x >> 1, (y + x) / 5, seed_val)
				if s > 0.72:
					col = light
				elif s < 0.22:
					col = dark
				if ry % 10 == 0:
					col = dark
				elif ry % 10 == 1:
					col = col.darkened(0.12)
			else:
				var row: int = ry / 6
				var off: int = 4 if row % 2 == 1 else 0
				if (x + off) % 8 == 0 or ry % 6 == 5:
					col = dark
				elif ry % 6 == 0:
					col = light
				elif _hash2d(x, y, seed_val) > 0.9:
					col = light
			col = col.lightened(0.10 * (1.0 - u)).darkened(0.10 * u)
			if kasar and y > y_bot - 3:
				col = col.darkened(0.35)
			_set_px(img, x, y, col)

## Two-slope roof (oblique projection): the back slope shows above the ridge, the front slope below it.
## e = front edge (y, left x, right x), r = ridge, b = back edge.
func _bld_atap_dua(img: Image, y_e: int, xl_e: float, xr_e: float, y_r: int, xl_r: float, xr_r: float, y_b: int, xl_b: float, xr_b: float, base: Color, dark: Color, light: Color, mode: int, seed_val: int) -> void:
	_bld_atap(img, y_b, y_r, xl_b, xr_b, xl_r, xr_r, base.darkened(0.22), dark.darkened(0.15), light.darkened(0.2), mode, seed_val + 7, false)
	_bld_atap(img, y_r, y_e, xl_r, xr_r, xl_e, xr_e, base, dark, light, mode, seed_val, true)
	_ik_rect(img, int(xl_r), y_r - 2, int(xr_r - xl_r), 4, dark.darkened(0.25))
	_ik_rect(img, int(xl_r), y_r - 2, int(xr_r - xl_r), 1, light)

## Small dormer window on the front slope.
func _bld_dormer(img: Image, cx: int, y: int, w: int, h: int, wall: Color, roof: Color, roof_d: Color, glow: Color, frame: Color) -> void:
	_ik_rect(img, cx - w / 2, y, w, h, wall)
	_ik_rect(img, cx - w / 2, y, w, 2, wall.darkened(0.3))
	_bld_jendela(img, cx - w / 4, y + 4, w / 2, h - 9, glow, frame)
	_poly(img, [Vector2(cx - w / 2 - 4, y + 1), Vector2(cx, y - h / 2 - 2), Vector2(cx + w / 2 + 4, y + 1)], roof_d)
	_poly(img, [Vector2(cx - w / 2 - 2, y), Vector2(cx, y - h / 2 + 1), Vector2(cx + w / 2 + 2, y)], roof)

## Straight staircase running north (up the screen). Base at y_bot, top at y_bot - (run + rise).
func _bld_tangga(img: Image, cx: int, y_bot: int, half_w: int, run: float, rise: float, steps: int, tread: Color, riser: Color, edge: Color, stringer: Color) -> void:
	var per: float = (run + rise) / float(steps)
	var tread_h: int = maxi(2, int(round(run / float(steps))))
	var x0: int = cx - half_w
	var w: int = half_w * 2
	var top_y: int = int(round(float(y_bot) - float(steps) * per))
	_ik_rect(img, x0 - 3, top_y, 3, y_bot - top_y, stringer)
	_ik_rect(img, x0 + w, top_y, 3, y_bot - top_y, stringer)
	for k in range(steps - 1, -1, -1):
		var y_t: int = int(round(float(y_bot) - float(k + 1) * per))
		var y_b: int = int(round(float(y_bot) - float(k) * per))
		_ik_rect(img, x0, y_t, w, y_b - y_t, riser)
		_ik_rect(img, x0, y_t, w, tread_h, tread)
		_ik_rect(img, x0, y_t, w, 1, edge)
		_ik_rect(img, x0, y_t + tread_h, w, 1, riser.darkened(0.25))
		for sx in range(x0 + 2, x0 + w - 1, 6):
			if _hash2d(sx, k, 5) > 0.55:
				_ik_rect(img, sx, y_t + 2, 1, maxi(1, tread_h - 3), tread.darkened(0.12))

## Draws the handrails of a staircase made by _bld_tangga.
func _bld_pegangan_tangga(img: Image, cx: int, half_w: int, y_top: int, y_bot: int, mid: Color, dark: Color) -> void:
	for side in [-1, 1]:
		var rx: int = cx + side * (half_w + 6)
		_ik_rect(img, rx - 1, y_top - 12, 3, y_bot - y_top + 12, mid)
		_ik_rect(img, rx - 1, y_top - 12, 1, y_bot - y_top + 12, mid.lightened(0.2))
		var yy: int = y_bot - 6
		while yy > y_top:
			_ik_rect(img, rx - 2, yy - 12, 5, 14, dark)
			yy -= 26

# ==============================================================================
# PRIMITIVE HOUSE (144x136): a dome house stretching to the back
# ==============================================================================
## Draws the primitive dome house (sprite "rumah_purba", 144x136).
func _buat_rumah_purba() -> ImageTexture:
	var k := _buat_kanvas(144, 136)
	var img: Image = k["img"]
	var hide: Array[Color] = [Color("#2e1b18"), Color("#573530"), Color("#6e453f"), Color("#9c6b63"), Color("#c99991")]
	var bone: Array[Color] = [Color("#26211c"), Color("#4a423a"), Color("#70665b"), Color("#968b7e"), Color("#bab0a2"), Color("#dbd3c8"), Color("#f7f3ed")]
	var wd_m := Color("#7a4a26")
	var wd_d := Color("#3f2310")
	var wd_h := Color("#a8693a")
	# back dome (higher on screen = further back) plus the connecting ridge
	_oval(img, 72.0, 50.0, 54.0, 32.0, hide[0])
	_oval(img, 70.0, 48.0, 51.0, 30.0, hide[1])
	_oval(img, 66.0, 42.0, 40.0, 20.0, hide[2])
	_oval(img, 72.0, 72.0, 61.0, 34.0, hide[0])
	_oval(img, 70.0, 70.0, 58.0, 32.0, hide[1])
	# frame twigs sticking out of the ridge, plus the smoke hole
	for a in [-0.6, -0.3, 0.0, 0.3, 0.6]:
		_tapered_limb(img, Vector2(72.0, 24.0), Vector2(72.0 + sin(a) * 24.0, 24.0 - cos(a) * 20.0), 1.5, 0.6, wd_m, wd_d, wd_h)
	_oval(img, 72.0, 30.0, 7.0, 3.4, Color("#120807"))
	# layered front dome
	_oval(img, 72.0, 88.0, 64.0, 40.0, hide[0])
	_oval(img, 70.0, 86.0, 61.0, 38.0, hide[1])
	_oval(img, 66.0, 80.0, 52.0, 30.0, hide[2])
	_oval(img, 58.0, 70.0, 34.0, 18.0, hide[3])
	_oval(img, 52.0, 64.0, 16.0, 7.0, hide[4])
	# stitching between hide sheets
	for i in range(7):
		var bx: float = 72.0 + float(i - 3) * 9.0
		_tapered_limb(img, Vector2(72.0, 52.0), Vector2(bx, 122.0), 0.9, 0.9, hide[0], hide[0], hide[1])
		for sy in range(62, 120, 8):
			var t: float = float(sy - 52) / 70.0
			_oval(img, lerpf(72.0, bx, t), float(sy), 1.1, 0.8, hide[4])
	# door plus the covering hide flap
	_poly(img, [Vector2(58, 128), Vector2(58, 108), Vector2(64, 98), Vector2(80, 98), Vector2(86, 108), Vector2(86, 128)], Color("#120807"))
	_oval(img, 74.0, 122.0, 8.0, 5.0, Color("#6b3412"))
	_poly(img, [Vector2(58, 128), Vector2(58, 108), Vector2(63, 101), Vector2(71, 104), Vector2(67, 128)], hide[3])
	_gambar_gading_melengkung(img, Vector2(50.0, 126.0), Vector2(52.0, 88.0), Vector2(72.0, 84.0), 3.2, 1.0, bone)
	_gambar_gading_melengkung(img, Vector2(94.0, 126.0), Vector2(92.0, 88.0), Vector2(72.0, 84.0), 3.2, 1.0, bone)
	_gambar_tengkorak_purba(img, Vector2(72.0, 76.0), 0.62, 0.0, bone)
	# stones around the base
	for i in range(11):
		var sx: float = 14.0 + float(i) * 11.6
		_oval(img, sx, 127.0, 6.5, 3.8, Color("#454e59"))
		_oval(img, sx - 0.5, 126.0, 5.2, 2.8, Color("#6c7682"))
		_oval(img, sx - 1.2, 125.0, 2.6, 1.2, Color("#9aa8ba"))
	# meat drying rack on the right
	_tapered_limb(img, Vector2(121.0, 127.0), Vector2(121.0, 94.0), 1.5, 1.3, wd_m, wd_d, wd_h)
	_tapered_limb(img, Vector2(139.0, 127.0), Vector2(139.0, 94.0), 1.5, 1.3, wd_m, wd_d, wd_h)
	_tapered_limb(img, Vector2(118.0, 96.0), Vector2(142.0, 96.0), 1.2, 1.2, wd_m, wd_d, wd_h)
	for i in range(5):
		var mx: int = 123 + i * 3 + (i % 2)
		_ik_rect(img, mx, 98, 2, 12 + (i % 3) * 3, Color("#8a3b2a") if i % 2 == 0 else Color("#5c2418"))
	_apply_selout(img)
	_bayangan_tanah(img, 72.0, 128.0, 70.0, 5.0)
	_oval(img, 72.0, 22.0, 5.0, 3.0, Color(0.7, 0.7, 0.72, 0.45))
	_oval(img, 76.0, 14.0, 4.0, 2.6, Color(0.7, 0.7, 0.72, 0.3))
	return ImageTexture.create_from_image(img)

# ==============================================================================
# WOODEN HUT (120x136): log house, two-slope roof stretching to the back
# ==============================================================================
## Draws the log hut (sprite "gubuk_kayu", 120x136).
func _buat_gubuk_kayu() -> ImageTexture:
	var k := _buat_kanvas(120, 136)
	var img: Image = k["img"]
	var log_m := Color("#7a4a26")
	var log_d := Color("#3f2310")
	var log_h := Color("#a8693a")
	var ring := Color("#d9aa73")
	var ring_d := Color("#9e6b3b")
	for i in range(9):
		_oval(img, 18.0 + float(i) * 10.5, 126.0, 6.5, 3.6, Color("#4b525b"))
		_oval(img, 17.5 + float(i) * 10.5, 125.0, 5.2, 2.7, Color("#7b8591"))
	# stacked log wall (6 rows) with protruding joints
	for r in range(6):
		var y: int = 86 + r * 7
		var ext: int = 5 if r % 2 == 0 else 0
		var xl: int = 20 - ext
		var wl: int = 80 + ext * 2
		_ik_rect(img, xl, y, wl, 7, log_m)
		_ik_rect(img, xl, y, wl, 2, log_h)
		_ik_rect(img, xl, y + 5, wl, 2, log_d)
		for gx in range(24, 98, 9):
			if _hash2d(gx, r, 31) > 0.5:
				_ik_rect(img, gx, y + 3, 4, 1, log_d)
		_oval(img, float(xl), float(y) + 3.5, 3.4, 3.6, ring_d)
		_oval(img, float(xl), float(y) + 3.5, 2.0, 2.2, ring)
		_oval(img, float(xl + wl), float(y) + 3.5, 3.4, 3.6, ring_d)
		_oval(img, float(xl + wl), float(y) + 3.5, 2.0, 2.2, ring)
	_ik_rect(img, 49, 96, 24, 32, log_d)
	_bld_planks(img, 51, 98, 20, 30, true, 33)
	_ik_rect(img, 66, 112, 2, 4, Color("#d4b07a"))
	_bld_jendela(img, 28, 98, 12, 10, Color("#e8b04a"), log_d)
	_bld_jendela(img, 84, 98, 12, 10, Color("#e8b04a"), log_d)
	_ik_rect(img, 26, 112, 16, 4, Color("#2f5a28"))
	for i in range(4):
		_oval(img, 29.0 + float(i) * 4.0, 111.0, 1.6, 1.6, Color("#ef4444") if i % 2 == 0 else Color("#fef08a"))
	# fibre roof: front slope plus back slope (stretching to the back)
	_bld_atap_dua(img, 90, 2.0, 118.0, 42, 14.0, 106.0, 24, 10.0, 110.0, Color("#c9a24a"), Color("#8a6a22"), Color("#ecc96a"), 0, 35)
	_bld_dormer(img, 60, 62, 20, 16, log_m, Color("#c9a24a"), Color("#8a6a22"), Color("#e8b04a"), log_d)
	# stone chimney on the back slope
	_bld_bricks(img, 92, 12, 14, 38, 36, Color("#6c7682"))
	_ik_rect(img, 90, 9, 18, 3, Color("#454e59"))
	# firewood, stump and axe
	for row in range(3):
		for i in range(3 - row):
			var fx: float = 106.0 + float(i) * 5.4 + float(row) * 2.7
			_oval(img, fx, 122.0 - float(row) * 5.0, 3.0, 3.0, ring_d)
			_oval(img, fx, 122.0 - float(row) * 5.0, 1.8, 1.8, ring)
	_oval(img, 10.0, 125.0, 7.0, 3.5, log_d)
	_oval(img, 10.0, 123.0, 6.0, 3.0, ring_d)
	_oval(img, 10.0, 123.0, 3.6, 1.6, ring)
	_tapered_limb(img, Vector2(12.0, 123.0), Vector2(15.0, 113.0), 1.0, 1.0, log_m, log_d, log_h)
	_ik_rect(img, 13, 110, 6, 4, Color("#8b96a3"))
	_apply_selout(img)
	_bayangan_tanah(img, 60.0, 128.0, 58.0, 4.5)
	_oval(img, 98.0, 5.0, 5.0, 3.0, Color(0.8, 0.8, 0.82, 0.45))
	return ImageTexture.create_from_image(img)

# ==============================================================================
# STONE HOUSE (208x200): stone walls, two-slope thatch roof, chimney
# ==============================================================================
## Draws the stone house (sprite "rumah_batu", 208x200).
func _buat_rumah_batu() -> ImageTexture:
	var k := _buat_kanvas(208, 200)
	var img: Image = k["img"]
	var oy: int = 42
	var wd_d := Color("#3b2210")
	var wd_m := Color("#7a4a26")
	var wd_h := Color("#a8693a")
	_bld_bricks(img, 24, oy + 66, 160, 84, 21, Color("#7b8591"))
	for cy in range(oy + 66, oy + 150, 12):
		_ik_rect(img, 24, cy, 8, 10, Color("#a3adb9"))
		_ik_rect(img, 176, cy, 8, 10, Color("#a3adb9"))
	_ik_rect(img, 24, oy + 146, 160, 4, Color("#4b525b"))
	_poly(img, [Vector2(86, oy + 150), Vector2(86, oy + 110), Vector2(92, oy + 100), Vector2(116, oy + 100), Vector2(122, oy + 110), Vector2(122, oy + 150)], wd_d)
	_poly(img, [Vector2(89, oy + 150), Vector2(89, oy + 111), Vector2(94, oy + 103), Vector2(114, oy + 103), Vector2(119, oy + 111), Vector2(119, oy + 150)], wd_m)
	_ik_rect(img, 103, oy + 103, 2, 47, wd_d)
	for hy in [112, 130]:
		_ik_rect(img, 89, oy + hy, 30, 2, Color("#3f4650"))
	_oval(img, 100.0, float(oy + 130), 1.6, 1.6, Color("#d4b07a"))
	_ik_rect(img, 82, oy + 150, 40, 4, Color("#6c7682"))
	_ik_rect(img, 78, oy + 154, 48, 3, Color("#59616b"))
	for wx in [44, 144]:
		_ik_rect(img, wx - 8, oy + 86, 8, 22, wd_m)
		_ik_rect(img, wx + 24, oy + 86, 8, 22, wd_m)
		_bld_jendela(img, wx, oy + 86, 24, 22, Color("#e8b04a"), wd_d)
		_ik_rect(img, wx - 2, oy + 112, 28, 6, wd_m)
		_ik_rect(img, wx - 2, oy + 112, 28, 1, wd_h)
		for i in range(6):
			_oval(img, float(wx) + float(i) * 4.4, float(oy + 111), 2.2, 2.2, Color("#2f5a28"))
			_set_px(img, wx + i * 4 + (i % 2), oy + 108, Color("#f472b6") if i % 2 == 0 else Color("#fde047"))
	# two-slope thatch roof (the back slope shows above the ridge)
	_bld_atap_dua(img, 114, 2.0, 206.0, 46, 22.0, 186.0, 16, 12.0, 196.0, Color("#b07a3a"), Color("#7d5226"), Color("#d49a56"), 0, 23)
	_bld_dormer(img, 104, 74, 26, 20, Color("#8a8f98"), Color("#b07a3a"), Color("#7d5226"), Color("#e8b04a"), wd_d)
	_ik_rect(img, 20, 100, 168, 2, wd_d)
	# chimney piercing the back slope
	_bld_bricks(img, 148, 12, 16, 46, 24, Color("#6c7682"))
	_ik_rect(img, 146, 9, 20, 4, Color("#454e59"))
	for row in range(4):
		for i in range(5 - row):
			var fx: float = 170.0 + float(i) * 5.2 + float(row) * 2.6
			_oval(img, fx, float(oy + 146) - float(row) * 5.2, 3.0, 3.0, Color("#9e6b3b"))
			_oval(img, fx, float(oy + 146) - float(row) * 5.2, 1.8, 1.8, Color("#d9aa73"))
	_ik_rect(img, 130, oy + 98, 1, 6, wd_d)
	_oval(img, 130.5, float(oy + 107), 3.2, 4.2, Color("#ffcf5a"))
	_apply_selout(img)
	_bayangan_tanah(img, 104.0, float(oy + 152), 100.0, 5.5)
	_oval(img, 156.0, 5.0, 6.0, 3.4, Color(0.8, 0.8, 0.82, 0.45))
	return ImageTexture.create_from_image(img)

# ==============================================================================
# STILT HOUSE (232x328): long body to the back, two-slope roof, walkable stairs
# layer 0 = base   layer 1 = roof
# ==============================================================================
## Draws the stilt house; [param layer] 0 = base, 1 = roof (the roof fades when the chief walks
## behind it).
func _buat_rumah_panggung(layer: int = 0) -> ImageTexture:
	var k := _buat_kanvas(232, 328)
	var img: Image = k["img"]
	var st: Dictionary = BUILDING_PLAN["rumah_panggung"]["stair"]
	var oy: int = 88
	var wd_m := Color("#8c552b")
	var wd_d := Color("#4a2912")
	var wd_h := Color("#b57643")
	if layer == 0:
		# dark space under the floor, wickerwork and tie beams
		_ik_rect(img, 28, oy + 140, 176, 38, Color("#1d1109"))
		_ik_rect(img, 28, oy + 140, 176, 6, Color("#120a05"))
		for bx in range(32, 202, 14):
			_ik_rect(img, bx, oy + 146, 2, 30, Color("#2a190c"))
		_ik_rect(img, 28, oy + 162, 176, 3, Color("#35200f"))
		for ptx in [30, 72, 152, 194]:
			_bld_tiang(img, ptx, oy + 136, oy + 178, 9, wd_m, wd_d, wd_h)
			_oval(img, float(ptx) + 4.5, float(oy + 178), 7.5, 3.2, Color("#59616b"))
			_oval(img, float(ptx) + 4.0, float(oy + 177), 6.0, 2.3, Color("#8a949e"))
		_bld_planks(img, 26, oy + 132, 180, 10, false, 71)
		_ik_rect(img, 26, oy + 141, 180, 2, wd_d)
		# veranda floor
		_bld_planks(img, 26, oy + 84, 180, 48, false, 72)
		_bld_gelap(img, 26, oy + 84, 180, 8, 0.22)
		_ik_rect(img, 26, oy + 84, 180, 1, wd_d)
		# house wall (tall)
		_bld_planks(img, 34, oy + 18, 164, 66, true, 73)
		_bld_gelap(img, 34, oy + 18, 164, 6, 0.25)
		_ik_rect(img, 34, oy + 80, 164, 4, wd_d)
		_bld_tiang(img, 30, oy + 14, oy + 88, 8, wd_m, wd_d, wd_h)
		_bld_tiang(img, 194, oy + 14, oy + 88, 8, wd_m, wd_d, wd_h)
		# open door
		_ik_rect(img, 99, oy + 42, 34, 44, wd_d)
		_ik_rect(img, 102, oy + 46, 28, 38, Color("#0e0805"))
		_ik_rect(img, 106, oy + 52, 22, 32, Color("#2b1a0c"))
		_oval(img, 120.0, float(oy + 70), 4.0, 8.0, Color("#6b3d12"))
		_bld_planks(img, 102, oy + 46, 8, 38, true, 74)
		_bld_jendela(img, 50, oy + 48, 26, 18, Color("#e8b04a"), wd_d)
		_bld_jendela(img, 156, oy + 48, 26, 18, Color("#e8b04a"), wd_d)
		for i in range(3):
			_ik_rect(img, 84 + i * 5, oy + 46, 1, 6 + i * 2, wd_d)
			_oval(img, 84.5 + float(i) * 5.0, float(oy + 54 + i * 2), 2.0, 3.4, Color("#e0b030"))
		for i in range(4):
			_oval(img, 140.0 + float(i) * 3.6, float(oy + 52), 1.4, 3.0, Color("#dc2626"))
		# low veranda fence with a gap for the stairs
		_bld_tiang(img, 24, oy + 92, oy + 134, 7, wd_m, wd_d, wd_h)
		_bld_tiang(img, 201, oy + 92, oy + 134, 7, wd_m, wd_d, wd_h)
		_bld_pagar(img, 26, 92, oy + 132, 10, wd_m, wd_h)
		_bld_pagar(img, 140, 206, oy + 132, 10, wd_m, wd_h)
		_ik_rect(img, 26, oy + 100, 3, 32, wd_m)
		_ik_rect(img, 203, oy + 100, 3, 32, wd_m)
		# stairs
		_bld_tangga(img, 116, 320, int(st["half_w"]), float(st["run"]), float(st["rise"]), 8, Color("#c0894f"), Color("#7a4a26"), Color("#e0b078"), Color("#5a3219"))
		_bld_pegangan_tangga(img, 116, int(st["half_w"]), oy + 132, 318, wd_m, wd_d)
		_ik_rect(img, 84, 318, 64, 4, Color("#6c7682"))
		_apply_selout(img)
		_bayangan_tanah(img, 116.0, 276.0, 112.0, 15.0)
		_bayangan_tanah(img, 116.0, 321.0, 36.0, 4.0)
	else:
		var straw := Color("#c8a04a")
		var straw_d := Color("#8a6a22")
		var straw_h := Color("#ecc96a")
		_bld_atap_dua(img, 126, 2.0, 230.0, 32, 14.0, 218.0, 6, 8.0, 224.0, straw, straw_d, straw_h, 0, 74)
		# dormer window, tie cords and smoke vent
		_bld_dormer(img, 116, 78, 34, 22, wd_m, straw, straw_d, Color("#e8b04a"), wd_d)
		for sy in [54, 98, 114]:
			var t: float = float(sy - 32) / 94.0
			_ik_rect(img, int(lerpf(14.0, 2.0, t)) + 3, sy, int(lerpf(204.0, 228.0, t)) - 6, 2, wd_d)
		_bld_tiang(img, 178, 8, 30, 8, wd_m, wd_d, wd_h)
		_oval(img, 182.0, 8.0, 7.0, 3.0, Color("#150c08"))
		# crossed ridge horns at both ends
		for sx in [14, 218]:
			_tapered_limb(img, Vector2(float(sx), 36.0), Vector2(float(sx) - 10.0, 20.0), 1.8, 0.8, wd_m, wd_d, wd_h)
			_tapered_limb(img, Vector2(float(sx), 36.0), Vector2(float(sx) + 10.0, 20.0), 1.8, 0.8, wd_m, wd_d, wd_h)
		# left and right roof edge boards
		_ik_rect(img, 2, 118, 4, 8, wd_d)
		_ik_rect(img, 226, 118, 4, 8, wd_d)
		_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ==============================================================================
# VILLAGE GRANARY (224x272)
# ==============================================================================
## Draws the village granary; [param layer] 0 = base, 1 = roof.
func _buat_lumbung_desa(layer: int = 0) -> ImageTexture:
	var k := _buat_kanvas(224, 272)
	var img: Image = k["img"]
	var st: Dictionary = BUILDING_PLAN["lumbung_desa"]["stair"]
	var oy: int = 80
	var wd_m := Color("#8c552b")
	var wd_d := Color("#4a2912")
	var wd_h := Color("#b57643")
	if layer == 0:
		_ik_rect(img, 30, oy + 134, 164, 20, Color("#1d1109"))
		_ik_rect(img, 30, oy + 134, 164, 4, Color("#120a05"))
		for ptx in [32, 78, 134, 180]:
			_bld_tiang(img, ptx, oy + 130, oy + 152, 9, wd_m, wd_d, wd_h)
			_oval(img, float(ptx) + 4.5, float(oy + 152), 8.0, 3.2, Color("#59616b"))
			_oval(img, float(ptx) + 4.5, float(oy + 130), 8.0, 2.4, Color("#aab0b8"))
		_bld_planks(img, 26, oy + 124, 172, 8, false, 111)
		_ik_rect(img, 26, oy + 131, 172, 2, wd_d)
		_bld_planks(img, 26, oy + 84, 172, 40, false, 112)
		_bld_gelap(img, 26, oy + 84, 172, 6, 0.22)
		_bld_planks(img, 34, oy + 22, 156, 62, false, 113)
		_ik_rect(img, 34, oy + 80, 156, 4, wd_d)
		_bld_tiang(img, 30, oy + 18, oy + 88, 8, wd_m, wd_d, wd_h)
		_bld_tiang(img, 186, oy + 18, oy + 88, 8, wd_m, wd_d, wd_h)
		for vx in range(56, 70, 3):
			_ik_rect(img, vx, oy + 34, 2, 12, Color("#150c08"))
		for vx in range(150, 164, 3):
			_ik_rect(img, vx, oy + 34, 2, 12, Color("#150c08"))
		_ik_rect(img, 94, oy + 40, 36, 44, wd_d)
		_bld_planks(img, 97, oy + 44, 14, 40, true, 114)
		_bld_planks(img, 113, oy + 44, 14, 40, true, 115)
		_ik_rect(img, 97, oy + 58, 30, 3, Color("#3f4650"))
		_ik_rect(img, 97, oy + 72, 30, 3, Color("#3f4650"))
		_ik_rect(img, 110, oy + 44, 4, 40, wd_d)
		for sk in [Vector2(46, 100), Vector2(56, 106), Vector2(168, 100)]:
			_oval(img, sk.x, sk.y + float(oy), 7.0, 6.0, Color("#9a7b4f"))
			_oval(img, sk.x - 1.5, sk.y + float(oy) - 1.5, 5.0, 4.0, Color("#d6b97b"))
			_ik_rect(img, int(sk.x) - 2, oy + int(sk.y) - 8, 4, 2, Color("#6b5232"))
		_oval(img, 180.0, float(oy + 106), 8.0, 8.0, Color("#6e3a1e"))
		_oval(img, 179.0, float(oy + 105), 6.5, 6.5, Color("#a05a2c"))
		_ik_rect(img, 175, oy + 94, 9, 4, Color("#a05a2c"))
		_bld_pagar(img, 26, 92, oy + 124, 10, wd_m, wd_h)
		_bld_pagar(img, 132, 198, oy + 124, 10, wd_m, wd_h)
		_ik_rect(img, 26, oy + 92, 3, 32, wd_m)
		_ik_rect(img, 195, oy + 92, 3, 32, wd_m)
		_bld_tangga(img, 112, 264, int(st["half_w"]), float(st["run"]), float(st["rise"]), 5, Color("#c0894f"), Color("#7a4a26"), Color("#e0b078"), Color("#5a3219"))
		_bld_pegangan_tangga(img, 112, int(st["half_w"]), oy + 124, 262, wd_m, wd_d)
		_apply_selout(img)
		_bayangan_tanah(img, 112.0, float(oy + 164), 100.0, 12.0)
		_bayangan_tanah(img, 112.0, 265.0, 32.0, 4.0)
	else:
		var straw := Color("#d6b24a")
		var straw_d := Color("#9a7a22")
		var straw_h := Color("#f2d56e")
		_bld_atap_dua(img, 126, 2.0, 222.0, 32, 14.0, 210.0, 6, 8.0, 216.0, straw, straw_d, straw_h, 0, 116)
		_bld_dormer(img, 112, 76, 30, 20, wd_m, straw, straw_d, Color("#e8b04a"), wd_d)
		for sy in [52, 96, 112]:
			var t: float = float(sy - 32) / 94.0
			_ik_rect(img, int(lerpf(14.0, 2.0, t)) + 3, sy, int(lerpf(196.0, 220.0, t)) - 6, 2, wd_d)
		for sx in [14, 210]:
			_tapered_limb(img, Vector2(float(sx), 36.0), Vector2(float(sx) - 9.0, 20.0), 1.7, 0.8, wd_m, wd_d, wd_h)
			_tapered_limb(img, Vector2(float(sx), 36.0), Vector2(float(sx) + 9.0, 20.0), 1.7, 0.8, wd_m, wd_d, wd_h)
		_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ==============================================================================
# JOGLO HOUSE (272x318): pendopo plus a long inner house to the back, tiered roof
# ==============================================================================
## Draws the joglo house; [param layer] 0 = base, 1 = roof.
func _buat_rumah_joglo(layer: int = 0) -> ImageTexture:
	var k := _buat_kanvas(272, 318)
	var img: Image = k["img"]
	var st: Dictionary = BUILDING_PLAN["rumah_joglo"]["stair"]
	var oy: int = 126
	var gold := Color("#e0a63a")
	var red := Color("#7c2d12")
	var red_d := Color("#3a0f05")
	var red_h := Color("#b4532a")
	if layer == 0:
		# pendopo floor
		_ik_rect(img, 22, oy + 66, 228, 60, Color("#b3a894"))
		for gx in range(22, 250, 14):
			_ik_rect(img, gx, oy + 66, 1, 60, Color("#968c79"))
		for gy in range(oy + 66, oy + 126, 12):
			_ik_rect(img, 22, gy, 228, 1, Color("#968c79"))
		for i in range(70):
			var nx: int = 22 + int(_hash2d(i, 1, 85) * 226.0)
			var ny: int = oy + 66 + int(_hash2d(i, 2, 85) * 58.0)
			_set_px(img, nx, ny, Color("#c9bfa9") if i % 2 == 0 else Color("#8c826f"))
		_bld_gelap(img, 22, oy + 66, 228, 7, 0.22)
		# carved inner-house wall (visible when the roof fades)
		_bld_planks(img, 56, oy + 8, 160, 58, true, 81)
		_ik_rect(img, 56, oy + 8, 160, 3, gold)
		_ik_rect(img, 56, oy + 63, 160, 3, gold)
		_ik_rect(img, 120, oy + 14, 32, 52, red_d)
		_ik_rect(img, 123, oy + 17, 26, 49, Color("#120806"))
		_ik_rect(img, 123, oy + 17, 13, 49, Color("#5c2e12"))
		_ik_rect(img, 136, oy + 17, 13, 49, Color("#6e381a"))
		_bld_jendela(img, 68, oy + 24, 18, 14, Color("#e8b04a"), red_d)
		_bld_jendela(img, 186, oy + 24, 18, 14, Color("#e8b04a"), red_d)
		for cxx in [72, 200]:
			_bld_tiang(img, cxx, oy + 14, oy + 80, 8, red, red_d, red_h)
			_ik_rect(img, cxx - 1, oy + 36, 10, 2, gold)
			_ik_rect(img, cxx - 1, oy + 76, 10, 2, gold)
		_ik_rect(img, 94, oy + 58, 2, 20, red_d)
		_ik_rect(img, 116, oy + 58, 2, 20, red_d)
		_ik_rect(img, 94, oy + 58, 24, 2, red_d)
		_oval(img, 106.0, float(oy + 70), 7.0, 7.0, Color("#7a5520"))
		_oval(img, 106.0, float(oy + 70), 5.6, 5.6, Color("#c08a3e"))
		_oval(img, 105.0, float(oy + 69), 2.2, 2.2, Color("#ffd98a"))
		_ik_rect(img, 135, oy + 40, 1, 18, red_d)
		_oval(img, 135.5, float(oy + 62), 3.2, 4.4, Color("#ffcf5a"))
		# stone moat
		_bld_bricks(img, 22, oy + 126, 228, 18, 82, Color("#8f9399"))
		_ik_rect(img, 22, oy + 126, 228, 2, Color("#c3c7cc"))
		_ik_rect(img, 22, oy + 142, 228, 2, Color("#4a4f55"))
		# front corner posts holding up the roof edge (outside the chief's path)
		for cxx in [20, 243]:
			_bld_tiang(img, cxx, 176, oy + 130, 9, red, red_d, red_h)
			_ik_rect(img, cxx - 1, 176, 11, 2, gold)
			_ik_rect(img, cxx - 1, 228, 11, 2, gold)
			_oval(img, float(cxx) + 4.5, float(oy + 130), 8.0, 3.0, Color("#59616b"))
		_bld_tangga(img, 136, 310, int(st["half_w"]), float(st["run"]), float(st["rise"]), 4, Color("#aab0b8"), Color("#6b727b"), Color("#d3d8de"), Color("#4a4f55"))
		for lx in [96, 176]:
			_oval(img, float(lx), 284.0, 5.0, 8.0, Color("#6b727b"))
			_oval(img, float(lx) - 1.0, 282.0, 3.5, 5.0, Color("#aab0b8"))
		_apply_selout(img)
		_bayangan_tanah(img, 136.0, 276.0, 128.0, 12.0)
		_bayangan_tanah(img, 136.0, 311.0, 44.0, 4.0)
	else:
		var tile := Color("#b4532a")
		var dark := Color("#7a2f16")
		var light := Color("#d9774a")
		# penanggap (lower roof): front slope plus a very long back slope
		_bld_atap_dua(img, 176, 4.0, 268.0, 66, 40.0, 232.0, 4, 30.0, 242.0, tile, dark, light, 1, 83)
		# brunjung (upper roof)
		_bld_atap_dua(img, 82, 66.0, 206.0, 30, 92.0, 180.0, 20, 84.0, 188.0, tile.lightened(0.06), dark, light, 1, 84)
		_ik_rect(img, 92, 27, 88, 4, gold)
		_oval(img, 136.0, 24.0, 4.5, 4.5, gold)
		_ik_rect(img, 4, 174, 264, 2, gold)
		_ik_rect(img, 66, 80, 140, 2, gold)
		_ik_rect(img, 40, 64, 192, 2, gold)
		_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ==============================================================================
# NOBLE HOUSE (248x308)
# ==============================================================================
## Draws the noble house; [param layer] 0 = base, 1 = roof.
func _buat_rumah_bangsawan(layer: int = 0) -> ImageTexture:
	var k := _buat_kanvas(248, 308)
	var img: Image = k["img"]
	var st: Dictionary = BUILDING_PLAN["rumah_bangsawan"]["stair"]
	var oy: int = 92
	var wd_m := Color("#6e3f20")
	var wd_d := Color("#2a160a")
	var wd_h := Color("#9a6a3c")
	var gold := Color("#e0a63a")
	if layer == 0:
		_ik_rect(img, 24, oy + 102, 200, 48, Color("#a39b8f"))
		for gx in range(24, 224, 16):
			_ik_rect(img, gx, oy + 102, 1, 48, Color("#857d71"))
		for gy in range(oy + 102, oy + 150, 12):
			_ik_rect(img, 24, gy, 200, 1, Color("#857d71"))
		_bld_gelap(img, 24, oy + 102, 200, 7, 0.22)
		_bld_bricks(img, 24, oy + 150, 200, 22, 92, Color("#7b8591"))
		_ik_rect(img, 24, oy + 150, 200, 2, Color("#b3bcc6"))
		_ik_rect(img, 24, oy + 170, 200, 2, Color("#454e59"))
		_bld_bricks(img, 34, oy + 72, 180, 30, 93, Color("#7b8591"))
		_bld_planks(img, 34, oy + 42, 180, 30, true, 94)
		_ik_rect(img, 34, oy + 72, 180, 3, wd_d)
		_ik_rect(img, 34, oy + 42, 180, 3, gold)
		for px_x in [34, 98, 148, 206]:
			_bld_tiang(img, px_x, oy + 40, oy + 102, 8, wd_m, wd_d, wd_h)
		_poly(img, [Vector2(98, oy + 102), Vector2(98, oy + 74), Vector2(104, oy + 62), Vector2(144, oy + 62), Vector2(150, oy + 74), Vector2(150, oy + 102)], wd_d)
		_bld_planks(img, 101, oy + 66, 22, 36, true, 95)
		_bld_planks(img, 125, oy + 66, 22, 36, true, 96)
		_ik_rect(img, 123, oy + 66, 2, 36, wd_d)
		for sy in [72, 82, 92]:
			_ik_rect(img, 101, oy + sy, 46, 2, Color("#3f4650"))
		for i in range(6):
			_ik_pts(img, [Vector2(104 + i * 8, oy + 77), Vector2(104 + i * 8, oy + 87)], Color("#aab0b8"))
		_oval(img, 119.0, float(oy + 90), 2.0, 2.0, gold)
		_oval(img, 129.0, float(oy + 90), 2.0, 2.0, gold)
		_bld_jendela(img, 56, oy + 58, 22, 18, Color("#e8b04a"), wd_d)
		_bld_jendela(img, 170, oy + 58, 22, 18, Color("#e8b04a"), wd_d)
		_poly(img, [Vector2(40, oy + 46), Vector2(52, oy + 46), Vector2(52, oy + 82), Vector2(46, oy + 76), Vector2(40, oy + 82)], Color("#991b1b"))
		_poly(img, [Vector2(196, oy + 46), Vector2(208, oy + 46), Vector2(208, oy + 82), Vector2(202, oy + 76), Vector2(196, oy + 82)], Color("#991b1b"))
		_ik_rect(img, 42, oy + 50, 8, 2, gold)
		_ik_rect(img, 198, oy + 50, 8, 2, gold)
		for tx in [86, 160]:
			_ik_rect(img, tx, oy + 76, 3, 24, wd_m)
			_oval(img, float(tx) + 1.5, float(oy + 72), 3.2, 4.6, Color("#ea580c"))
			_oval(img, float(tx) + 1.5, float(oy + 73), 1.8, 2.6, Color("#fde047"))
		for cxx in [24, 215]:
			_bld_tiang(img, cxx, 158, oy + 150, 9, wd_m, wd_d, wd_h)
			_ik_rect(img, cxx - 1, 158, 11, 2, gold)
			_oval(img, float(cxx) + 4.5, float(oy + 150), 8.0, 3.0, Color("#59616b"))
		_bld_tangga(img, 124, 300, int(st["half_w"]), float(st["run"]), float(st["rise"]), 5, Color("#a9b2bd"), Color("#6b727b"), Color("#d3d8de"), Color("#454e59"))
		for bx in [90, 158]:
			_oval(img, float(bx), 282.0, 7.0, 10.0, Color("#6b727b"))
			_oval(img, float(bx) - 1.0, 279.0, 5.0, 6.0, Color("#aab0b8"))
		_apply_selout(img)
		_bayangan_tanah(img, 124.0, float(oy + 176), 116.0, 12.0)
		_bayangan_tanah(img, 124.0, 301.0, 40.0, 4.0)
	else:
		_bld_atap_dua(img, 158, 6.0, 242.0, 49, 52.0, 196.0, 16, 40.0, 208.0, Color("#4a3a34"), Color("#2a1f1a"), Color("#6e5a50"), 1, 94)
		_bld_dormer(img, 124, 104, 34, 24, wd_m, Color("#4a3a34"), Color("#2a1f1a"), Color("#e8b04a"), wd_d)
		_ik_rect(img, 6, 156, 236, 2, gold)
		_ik_rect(img, 52, 47, 144, 2, gold)
		_tapered_limb(img, Vector2(124.0, 52.0), Vector2(112.0, 38.0), 1.6, 0.5, Color("#e8dcc0"), Color("#9a8c70"), Color("#fbf5e4"))
		_tapered_limb(img, Vector2(124.0, 52.0), Vector2(136.0, 38.0), 1.6, 0.5, Color("#e8dcc0"), Color("#9a8c70"), Color("#fbf5e4"))
		_bld_bricks(img, 164, 6, 14, 28, 97, Color("#6c7682"))
		_ik_rect(img, 162, 4, 18, 3, Color("#454e59"))
		_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ==============================================================================
# VILLAGE FORT (304x256): wall with barracks behind it, stairs to the rampart walk
# ==============================================================================
## Draws the village fort; [param layer] 0 = base, 1 = roof.
func _buat_benteng_desa(layer: int = 0) -> ImageTexture:
	var k := _buat_kanvas(304, 256)
	var img: Image = k["img"]
	var st: Dictionary = BUILDING_PLAN["benteng_desa"]["stair"]
	var oy: int = 40
	var stone := Color("#6f7882")
	if layer == 0:
		# thatch-roofed barracks behind the wall (adds depth)
		for bx in [50, 156]:
			var x0: float = float(bx)
			_bld_atap_dua(img, 96, x0, x0 + 98.0, 62, x0 + 10.0, x0 + 88.0, 44, x0 + 6.0, x0 + 92.0, Color("#b07a3a"), Color("#7d5226"), Color("#d49a56"), 0, 121 + bx)
		_bld_bricks(img, 78, 16, 14, 34, 122, Color("#6c7682"))
		_ik_rect(img, 76, 13, 18, 3, Color("#454e59"))
		# rampart walk
		_ik_rect(img, 42, oy + 64, 220, 40, Color("#8a929c"))
		for gx in range(42, 262, 14):
			_ik_rect(img, gx, oy + 64, 1, 40, Color("#6c747e"))
		for gy in range(oy + 64, oy + 104, 10):
			_ik_rect(img, 42, gy, 220, 1, Color("#6c747e"))
		_bld_gelap(img, 42, oy + 64, 220, 6, 0.22)
		for mx in range(42, 262, 20):
			_bld_bricks(img, mx, oy + 48, 12, 16, 102 + mx, Color("#86909b"))
		_bld_bricks(img, 42, oy + 62, 220, 4, 103, Color("#6f7882"))
		# wall face and low front parapet
		_bld_bricks(img, 42, oy + 104, 220, 56, 101, stone)
		_ik_rect(img, 42, oy + 94, 220, 10, Color("#7b8591"))
		_ik_rect(img, 42, oy + 94, 220, 2, Color("#b3bcc6"))
		_ik_rect(img, 42, oy + 152, 220, 8, Color("#454e59"))
		# gate
		_poly(img, [Vector2(132, oy + 160), Vector2(132, oy + 128), Vector2(142, oy + 118), Vector2(162, oy + 118), Vector2(172, oy + 128), Vector2(172, oy + 160)], Color("#0b0705"))
		_bld_planks(img, 134, oy + 128, 16, 32, true, 105)
		_bld_planks(img, 154, oy + 128, 16, 32, true, 106)
		for gy in [134, 148]:
			_ik_rect(img, 134, oy + gy, 36, 2, Color("#3f4650"))
		_ik_rect(img, 150, oy + 124, 4, 36, Color("#2a1f12"))
		for tx in [124, 176]:
			_ik_rect(img, tx, oy + 122, 3, 24, Color("#6b4423"))
			_oval(img, float(tx) + 1.5, float(oy + 119), 3.2, 4.6, Color("#ea580c"))
			_oval(img, float(tx) + 1.5, float(oy + 120), 1.8, 2.6, Color("#fde047"))
		_poly(img, [Vector2(200, oy + 108), Vector2(214, oy + 108), Vector2(214, oy + 148), Vector2(207, oy + 141), Vector2(200, oy + 148)], Color("#991b1b"))
		_ik_rect(img, 203, oy + 114, 8, 2, Color("#e0a63a"))
		# tower
		for tx in [2, 260]:
			_bld_bricks(img, tx, oy + 40, 42, 120, 110 + tx, Color("#79838e"))
			for mx in range(tx, tx + 42, 12):
				_bld_bricks(img, mx, oy + 30, 8, 11, 111 + mx, Color("#86909b"))
			for sy in [60, 96, 130]:
				_ik_rect(img, tx + 18, oy + sy, 6, 14, Color("#150c08"))
			_ik_rect(img, tx, oy + 150, 42, 10, Color("#454e59"))
		var sx: int = 152 + int(float(st["x"]))
		_bld_tangga(img, sx, 248, int(st["half_w"]), float(st["run"]), float(st["rise"]), 10, Color("#9aa3ad"), Color("#5f6872"), Color("#c3ccd6"), Color("#454e59"))
		_apply_selout(img)
		_bayangan_tanah(img, 152.0, float(oy + 166), 150.0, 12.0)
		_bayangan_tanah(img, float(sx), 249.0, 28.0, 4.0)
	else:
		# pyramid tower roof: front slope plus back slope
		for tx2 in [23, 281]:
			var c: float = float(tx2)
			_bld_atap_dua(img, 76, c - 25.0, c + 25.0, 40, c - 4.0, c + 4.0, 28, c - 9.0, c + 9.0, Color("#9b2c2c"), Color("#5b1010"), Color("#c24d4d"), 1, 120 + tx2)
			_ik_rect(img, tx2 - 1, 8, 2, 22, Color("#d5dde8"))
		_poly(img, [Vector2(24, 8), Vector2(38, 12), Vector2(24, 17)], Color("#c23a2b"))
		_poly(img, [Vector2(282, 8), Vector2(296, 12), Vector2(282, 17)], Color("#c23a2b"))
		_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ==============================================================================
# BRONZE WORKSHOP (136x144): open workshop with a two-slope roof
# ==============================================================================
## Draws the bronze workshop (sprite "bengkel_perunggu", 136x144).
func _buat_bengkel_perunggu() -> ImageTexture:
	var k := _buat_kanvas(136, 144)
	var img: Image = k["img"]
	var oy: int = 32
	var wd_m := Color("#7a4a26")
	var wd_d := Color("#3f2310")
	var wd_h := Color("#a8693a")
	var clay := Color("#a0613a")
	_bld_planks(img, 18, oy + 44, 100, 54, true, 41)
	_bld_gelap(img, 18, oy + 44, 100, 54, 0.4)
	_ik_rect(img, 10, oy + 96, 116, 8, Color("#5a4a3a"))
	_ik_rect(img, 10, oy + 96, 116, 1, Color("#7a6850"))
	_bld_tiang(img, 10, oy + 40, oy + 104, 8, wd_m, wd_d, wd_h)
	_bld_tiang(img, 118, oy + 40, oy + 104, 8, wd_m, wd_d, wd_h)
	for i in range(4):
		_ik_rect(img, 26 + i * 10, oy + 50, 1, 8, wd_d)
	_ik_rect(img, 24, oy + 56, 4, 14, Color("#8b96a3"))
	_ik_rect(img, 34, oy + 56, 3, 16, Color("#8b96a3"))
	_oval(img, 46.0, float(oy + 62), 3.0, 5.0, Color("#c47a2c"))
	# clay furnace
	_ik_rect(img, 76, oy + 68, 36, 30, clay)
	_ik_rect(img, 76, oy + 68, 6, 30, clay.lightened(0.15))
	_ik_rect(img, 106, oy + 68, 6, 30, clay.darkened(0.25))
	_oval(img, 94.0, float(oy + 68), 19.0, 13.0, clay.lightened(0.05))
	_oval(img, 90.0, float(oy + 64), 9.0, 5.0, clay.lightened(0.22))
	_poly(img, [Vector2(84, oy + 98), Vector2(84, oy + 86), Vector2(94, oy + 78), Vector2(104, oy + 86), Vector2(104, oy + 98)], Color("#1a0a05"))
	_oval(img, 94.0, float(oy + 92), 6.5, 5.5, Color("#dc2626"))
	_oval(img, 94.0, float(oy + 93), 4.5, 3.8, Color("#f97316"))
	_oval(img, 94.0, float(oy + 94), 2.4, 2.0, Color("#fde047"))
	# anvil and hammer
	_poly(img, [Vector2(30, oy + 88), Vector2(56, oy + 88), Vector2(52, oy + 94), Vector2(48, oy + 94), Vector2(48, oy + 100), Vector2(38, oy + 100), Vector2(38, oy + 94), Vector2(34, oy + 94)], Color("#59616b"))
	_ik_rect(img, 30, oy + 88, 26, 2, Color("#aab0b8"))
	_tapered_limb(img, Vector2(44.0, float(oy + 84)), Vector2(54.0, float(oy + 76)), 1.0, 1.0, wd_m, wd_d, wd_h)
	_ik_rect(img, 50, oy + 72, 8, 5, Color("#8b96a3"))
	_oval(img, 40.0, float(oy + 86), 2.6, 1.4, Color("#c47a2c"))
	# bellows, mould table, water barrel
	_oval(img, 66.0, float(oy + 90), 6.0, 8.0, Color("#6b4423"))
	_oval(img, 65.0, float(oy + 88), 3.6, 4.6, Color("#8c5a36"))
	_ik_rect(img, 70, oy + 92, 8, 2, Color("#4b525b"))
	_ik_rect(img, 14, oy + 78, 20, 3, wd_h)
	_ik_rect(img, 15, oy + 81, 3, 15, wd_d)
	_ik_rect(img, 30, oy + 81, 3, 15, wd_d)
	for i in range(2):
		_poly(img, [Vector2(16 + i * 8, oy + 76), Vector2(22 + i * 8, oy + 76), Vector2(23 + i * 8, oy + 78), Vector2(15 + i * 8, oy + 78)], Color("#d47e35"))
	_ik_rect(img, 106, oy + 80, 12, 18, Color("#59391b"))
	_oval(img, 112.0, float(oy + 80), 6.0, 2.4, Color("#2a7fa3"))
	for by in [84, 92]:
		_ik_rect(img, 106, oy + by, 12, 2, Color("#3a3f46"))
	# two-slope hide roof, chimney piercing the back slope
	_bld_atap_dua(img, 78, 2.0, 134.0, 46, 22.0, 114.0, 28, 16.0, 120.0, Color("#6b4a3a"), Color("#3f2a20"), Color("#8c6652"), 0, 43)
	_bld_bricks(img, 98, 12, 10, 48, 44, clay.darkened(0.1))
	_ik_rect(img, 96, 9, 14, 3, clay.darkened(0.3))
	_apply_selout(img)
	_bayangan_tanah(img, 68.0, float(oy + 104), 62.0, 4.5)
	_oval(img, 94.0, float(oy + 98), 28.0, 7.0, Color(0.95, 0.42, 0.08, 0.14))
	_oval(img, 103.0, 4.0, 5.0, 3.0, Color(0.7, 0.7, 0.72, 0.45))
	return ImageTexture.create_from_image(img)

# ==============================================================================
# OBSIDIAN WORKSHOP (128x140): obsidian hut with a two-slope hide roof
# ==============================================================================
## Draws the obsidian workshop (sprite "bengkel_batu_hitam", 128x140).
func _buat_bengkel_batu_hitam() -> ImageTexture:
	var k := _buat_kanvas(128, 140)
	var img: Image = k["img"]
	var oy: int = 32
	var bone := Color("#e8dcc0")
	var bone_d := Color("#9a8c70")
	_bld_bricks(img, 14, oy + 48, 100, 50, 51, Color("#2a2540"))
	_bld_gelap(img, 14, oy + 48, 100, 50, 0.1)
	for i in range(30):
		var bx: int = 16 + int(_hash2d(i, 1, 52) * 96.0)
		var by: int = oy + 50 + int(_hash2d(i, 2, 52) * 46.0)
		_set_px(img, bx, by, Color("#8a8ae6"))
	_ik_rect(img, 14, oy + 96, 100, 6, Color("#15121e"))
	for tx in [8, 116]:
		_ik_rect(img, tx, oy + 34, 5, 66, bone)
		_ik_rect(img, tx + 3, oy + 34, 2, 66, bone_d)
		_oval(img, float(tx) + 2.5, float(oy + 34), 4.0, 3.0, bone)
	_poly(img, [Vector2(48, oy + 98), Vector2(48, oy + 74), Vector2(56, oy + 64), Vector2(72, oy + 64), Vector2(80, oy + 74), Vector2(80, oy + 98)], Color("#05040a"))
	_oval(img, 64.0, float(oy + 90), 9.0, 7.0, Color("#4b3fb0"))
	_oval(img, 64.0, float(oy + 91), 6.0, 5.0, Color("#6d5bd0"))
	_oval(img, 64.0, float(oy + 92), 3.0, 3.0, Color("#c4b5fd"))
	for i in range(4):
		_tapered_limb(img, Vector2(58.0 + float(i) * 4.0, float(oy + 90)), Vector2(56.0 + float(i) * 5.0, float(oy + 70 - (i % 2) * 4)), 1.4, 0.4, Color("#6d5bd0"), Color("#4b3fb0"), Color("#c4b5fd"))
	_ik_rect(img, 86, oy + 80, 26, 4, Color("#7a4a26"))
	_ik_rect(img, 88, oy + 84, 3, 14, Color("#3f2310"))
	_ik_rect(img, 108, oy + 84, 3, 14, Color("#3f2310"))
	for i in range(6):
		var sx: float = 90.0 + float(i) * 3.6
		_poly(img, [Vector2(sx, oy + 79), Vector2(sx + 2.6, float(oy + 74 - (i % 3) * 2)), Vector2(sx + 3.6, oy + 79)], Color("#14121c"))
		_set_px(img, int(sx) + 1, oy + 77, Color("#8f8fe8"))
	for i in range(5):
		var ox: float = 18.0 + float(i) * 7.0
		_poly(img, [Vector2(ox, oy + 98), Vector2(ox + 3.0, float(oy + 88 - (i % 2) * 3)), Vector2(ox + 7.0, oy + 98)], Color("#1c1a28"))
		_set_px(img, int(ox) + 3, oy + 91, Color("#8f8fe8"))
	for i in range(3):
		_tapered_limb(img, Vector2(30.0 + float(i) * 4.0, float(oy + 98)), Vector2(26.0 + float(i) * 6.0, float(oy + 52)), 0.8, 0.6, Color("#7a4a26"), Color("#3f2310"), Color("#a8693a"))
		_poly(img, [Vector2(25.0 + float(i) * 6.0, oy + 54), Vector2(26.0 + float(i) * 6.0, oy + 46), Vector2(28.0 + float(i) * 6.0, oy + 54)], Color("#1c1a28"))
	# two-slope animal-hide roof
	_bld_atap_dua(img, 84, 2.0, 126.0, 50, 20.0, 108.0, 32, 14.0, 114.0, Color("#6b4a3a"), Color("#3f2a20"), Color("#8c6652"), 0, 53)
	_oval(img, 64.0, 22.0, 3.0, 4.0, Color("#0e0c16"))
	_ik_rect(img, 63, 20, 1, 4, Color("#8a8ae6"))
	_apply_selout(img)
	_bayangan_tanah(img, 64.0, float(oy + 100), 60.0, 4.5)
	_oval(img, 64.0, float(oy + 98), 24.0, 6.0, Color(0.42, 0.36, 0.82, 0.16))
	return ImageTexture.create_from_image(img)
# ---------- Recipe icons (32x32, procedural, cached per id) ----------
## Logo for one crafting recipe: its tool or armour shape drawn in its material's colours.
## Shape comes from the recipe id (kapak, beliung, tombak, pedang, baju...), colours from
## the material in the id (batu, obsidian, perunggu, besi, kulit, kayu).
const ITEM_ICON_SIZE: int = 32

## Returns the cached 32x32 icon of crafting recipe [param recipe_id] (shape from the id, colors from
## the material in the id). Called by CraftingTechUI.gd and the HUD.
func get_item_icon(recipe_id: String) -> ImageTexture:
	var key: String = "item_icon:" + recipe_id
	if _cache.has(key):
		return _cache[key]
	# Drawn at ART_SCALE: shape from the recipe id, then shading and outline
	var tex: ImageTexture = _draw_hd(func() -> ImageTexture:
		var k := _buat_kanvas(ITEM_ICON_SIZE, ITEM_ICON_SIZE)
		var img: Image = k["img"]
		_draw_item_icon(img, recipe_id)
		_apply_selout(img)
		return ImageTexture.create_from_image(img))
	_cache[key] = tex
	return tex

## Material palette: [main, shade, highlight].
func _item_palette(recipe_id: String) -> Array[Color]:
	if recipe_id.contains("obsidian"):
		return [Color("#2d2834"), Color("#17131c"), Color("#8f7fb8")]
	if recipe_id.contains("perunggu"):
		return [Color("#c08a3e"), Color("#7a5520"), Color("#ffd98a")]
	if recipe_id.contains("besi"):
		return [Color("#aeb6c0"), Color("#5f6772"), Color("#f1f5fa")]
	if recipe_id.contains("kulit"):
		return [Color("#a8743f"), Color("#6b4524"), Color("#d6a46a")]
	if recipe_id.contains("batu"):
		return [Color("#7d8590"), Color("#4b525b"), Color("#c3cad2")]
	return [Color("#8a5229"), Color("#55301a"), Color("#b97c46")]   # wood

## Draws the tool or armour shape of [param recipe_id] (kapak, beliung, tongkat, gada, tombak, busur,
## pedang, pakaian/baju) into [param img].
func _draw_item_icon(img: Image, recipe_id: String) -> void:
	# Colors: the material palette plus the wood tones of handles
	var pal: Array[Color] = _item_palette(recipe_id)
	var main: Color = pal[0]
	var shade: Color = pal[1]
	var hi: Color = pal[2]
	var wood := Color("#8a5229")
	var wood_dark := Color("#55301a")
	var wood_hi := Color("#b97c46")
	var head: Array[Vector2]
	# Axe: wooden haft and a faceted head
	if recipe_id.begins_with("kapak"):
		_tapered_limb(img, Vector2(8, 28), Vector2(18, 12), 1.6, 1.6, wood, wood_dark, wood_hi)
		head = [Vector2(15, 4), Vector2(27, 3), Vector2(30, 11), Vector2(22, 15), Vector2(16, 11)]
		_poly(img, head, shade)
		var inner: Array[Vector2] = [Vector2(17, 5), Vector2(25, 4.5), Vector2(28, 10), Vector2(21.5, 13), Vector2(17.5, 10)]
		_poly(img, inner, main)
		_ik_pts(img, [Vector2(19, 6), Vector2(22, 5.5), Vector2(25, 6)], hi)
	# Adze: haft with the blade across it
	elif recipe_id.begins_with("beliung"):
		_tapered_limb(img, Vector2(8, 28), Vector2(18, 12), 1.6, 1.6, wood, wood_dark, wood_hi)
		head = [Vector2(4, 6), Vector2(14, 4), Vector2(18, 11), Vector2(12, 14), Vector2(4, 11)]
		_poly(img, head, shade)
		var inner2: Array[Vector2] = [Vector2(6, 7), Vector2(13, 6), Vector2(16, 11), Vector2(11, 12), Vector2(6, 10)]
		_poly(img, inner2, main)
		_ik_pts(img, [Vector2(7, 8), Vector2(10, 7)], hi)
		_ik_rect(img, 24, 3, 6, 2, shade)   # chisel on the other side
	# Staff: one long haft
	elif recipe_id.begins_with("tongkat"):
		_tapered_limb(img, Vector2(6, 27), Vector2(25, 6), 1.5, 1.5, wood, wood_dark, wood_hi)
	# Club: haft with a round head
	elif recipe_id.begins_with("gada"):
		_tapered_limb(img, Vector2(7, 27), Vector2(18, 15), 1.7, 1.7, wood, wood_dark, wood_hi)
		_oval(img, 21, 11, 6.0, 5.0, shade)
		_oval(img, 20, 10, 4.5, 3.8, main)
		_ik_pts(img, [Vector2(18, 8), Vector2(22, 9)], hi)
	# Spear: long haft and a pointed head
	elif recipe_id.begins_with("tombak"):
		_tapered_limb(img, Vector2(4, 28), Vector2(24, 8), 1.2, 1.0, wood, wood_dark, wood_hi)
		head = [Vector2(24, 2), Vector2(31, 8), Vector2(25, 11), Vector2(22, 7)]
		_poly(img, head, shade)
		_poly(img, [Vector2(25, 4), Vector2(29, 8), Vector2(25, 9), Vector2(24, 7)], main)
	# Bow: arc of tapered limbs plus the string
	elif recipe_id.begins_with("busur"):
		var arc: Array[Vector2] = []
		for i in range(13):
			var ang: float = lerpf(-1.1, 1.1, float(i) / 12.0)
			arc.append(Vector2(10.0 - cos(ang) * 6.0, 16.0 + sin(ang) * 12.0))
		for i in range(arc.size() - 1):
			_tapered_limb(img, arc[i], arc[i + 1], 1.2, 1.2, wood, wood_dark, wood_hi)
		_ik_rect(img, 7, 5, 1, 23, Color("#e0c78e"))   # bow string
	# Sword: blade, crossguard and grip
	elif recipe_id.begins_with("pedang"):
		head = [Vector2(15, 2), Vector2(20, 2), Vector2(22, 18), Vector2(19, 21), Vector2(16, 18)]
		_poly(img, head, shade)
		_poly(img, [Vector2(16, 3), Vector2(19, 3), Vector2(20, 17), Vector2(17.5, 18)], main)
		_ik_pts(img, [Vector2(17, 4), Vector2(17, 8), Vector2(18, 12)], hi)
		_ik_rect(img, 11, 20, 14, 2, Color("#6b5a3a"))   # crossguard
		_tapered_limb(img, Vector2(17.5, 23), Vector2(17.5, 29), 1.3, 1.3, wood, wood_dark, wood_hi)
	# Clothing: tunic silhouette with a centre line and trim
	elif recipe_id.begins_with("pakaian") or recipe_id.begins_with("baju"):
		head = [Vector2(9, 6), Vector2(14, 4), Vector2(18, 4), Vector2(23, 6), Vector2(27, 12), Vector2(24, 15),
			Vector2(23, 28), Vector2(9, 28), Vector2(8, 15), Vector2(5, 12)]
		_poly(img, head, shade)
		_poly(img, [Vector2(10, 8), Vector2(14, 6), Vector2(18, 6), Vector2(22, 8), Vector2(23, 26), Vector2(9, 26)], main)
		_ik_rect(img, 15, 6, 2, 22, hi)   # centre line
		_ik_pts(img, [Vector2(11, 12), Vector2(21, 12), Vector2(11, 20), Vector2(21, 20)], hi)
