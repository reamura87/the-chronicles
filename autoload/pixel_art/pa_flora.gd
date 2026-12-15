extends PixelArtCore
class_name PixelArtFlora
## Tumbuhan dan benda alam di tanah: pohon (6 jenis), semak beri, pakis, bunga liar,
## batu besar, tunggul, batang tumbang, serta helper dedaunan (daun, kulit kayu, sulur).
## Tambahkan di sini: pohon atau tanaman baru (lalu daftarkan namanya di
## PixelArtFactory._get_sprite_legacy dan, bila perlu, di HD_SPRITES).

# ---------- Foliage helpers (leaf-by-leaf clusters, not plain circles) ----------
## Draws one pointed leaf (diamond shape) at ([param cx], [param cy]) of radius [param rad] in [param
## col].
func _draw_leaf_blade(img: Image, cx: float, cy: float, rad: float, col: Color) -> void:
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
func _organic_leaf_clump(img: Image, cx: float, cy: float, rx: float, ry: float, pal: Array[Color], seed_val: int) -> void:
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
		_draw_leaf_blade(img, t["x"], t["y"] + 2.0 * step, t["sz"], pal[0])

	# 2. Dark-mid leaf layer
	for t in tufts:
		_draw_leaf_blade(img, t["x"], t["y"] + step, t["sz"], pal[1])

	# 3. Main jagged leaf layer
	for t in tufts:
		_draw_leaf_blade(img, t["x"], t["y"], t["sz"], pal[2])

	# 4. Lit leaves (upper-left of the cluster)
	for t in tufts:
		var rel_y: float = (t["y"] - cy) / max(1.0, ry)
		var rel_x: float = (t["x"] - cx) / max(1.0, rx)
		if rel_y + rel_x * 0.45 < 0.28:
			_draw_leaf_blade(img, t["x"], t["y"] - step, maxf(step, t["sz"] - step), pal[3])
			if rel_y < -0.18 and t["h"] > 0.35:
				if _s == 1:
					_set_px(img, int(t["x"]), int(t["y"]) - 2, pal[4])
					_set_px(img, int(t["x"]) - 1, int(t["y"]) - 1, pal[4])
				else:
					_put(img, int((t["x"] + 0.5) * _s), int((t["y"] - 2.0 * step + 0.5) * _s), pal[4])
					_put(img, int((t["x"] - step + 0.5) * _s), int((t["y"] - step + 0.5) * _s), pal[4])

## Draws a pine bough from [param base] to [param tip] with hanging needle tufts.
func _pine_branch(img: Image, base: Vector2, tip: Vector2, width: float, pal: Array[Color], seed_val: int) -> void:
	var steps: int = int(max(8.0, base.distance_to(tip) * 0.7))
	var dir: Vector2 = (tip - base).normalized()
	var perp := Vector2(-dir.y, dir.x)

	for s in range(steps + 1):
		var t: float = float(s) / float(steps)
		var p: Vector2 = base.lerp(tip, t)
		var w: float = width * (1.0 - t * 0.78)
		var jitter: float = (_hash2d(s, 7, seed_val) - 0.5) * 3.0
		var pos := p + perp * jitter

		_draw_leaf_blade(img, int(pos.x), int(pos.y) + 2, int(w + 1.0), pal[0])
		_draw_leaf_blade(img, int(pos.x), int(pos.y) + 1, int(w), pal[1])
		_draw_leaf_blade(img, int(pos.x), int(pos.y), int(max(1.0, w - 0.5)), pal[2])
		if t < 0.75:
			_draw_leaf_blade(img, int(pos.x), int(pos.y) - 1, int(max(1.0, w - 1.5)), pal[3])
			if s % 2 == 0:
				_set_px(img, int(pos.x), int(pos.y) - 2, pal[4])

## Draws one fern frond (midrib plus pinnate leaflets) from [param base] to [param tip].
func _fern_frond(img: Image, base: Vector2, tip: Vector2, leaf_len: float, pal: Array[Color]) -> void:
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
func _leaf_tendril(img: Image, top: Vector2, length: float, pal: Array[Color], seed_val: int) -> void:
	var steps: int = int(length / 2.2)
	var sway: float = (_hash2d(seed_val, 3, 99) - 0.5) * 6.0
	for s in range(steps):
		var t: float = float(s) / float(max(1, steps))
		var px_x: int = int(top.x + sin(t * PI) * sway)
		var px_y: int = int(top.y + float(s) * 2.2)
		var col: Color = pal[2] if t < 0.65 else pal[1]
		if t < 0.25:
			col = pal[3]
		_draw_leaf_blade(img, px_x, px_y, 2 if t < 0.8 else 1, col)
		if s % 3 == 0 and t < 0.5:
			_set_px(img, px_x - 1, px_y - 1, pal[4])

## Draws bark texture strokes on a trunk between [param bot] and [param top].
func _draw_bark_texture(img: Image, bot: Vector2, top: Vector2, radius: float, c_dark: Color, c_mid: Color, c_hi: Color, seed_val: int) -> void:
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

## Giant ancient oak (224 x 280 px). Sprite "wood" / "wood_0".
func _make_tree_oak() -> ImageTexture:
	var k := _make_canvas(224, 280)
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
	_draw_bark_texture(img, Vector2(cx, 246), Vector2(cx + 2, 144), 16.0, b_dark, b_mid, b_hi, 101)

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
	_organic_leaf_clump(img, cx - 64, 112, 32.0, 22.0, deep, 10)
	_organic_leaf_clump(img, cx + 66, 110, 32.0, 22.0, deep, 11)
	_organic_leaf_clump(img, cx, 78, 38.0, 25.0, deep, 12)

	_organic_leaf_clump(img, cx - 82, 118, 26.0, 19.0, pal, 13)
	_organic_leaf_clump(img, cx - 70, 86, 28.0, 21.0, pal, 14)
	_organic_leaf_clump(img, cx + 84, 116, 26.0, 19.0, pal, 15)
	_organic_leaf_clump(img, cx + 72, 84, 28.0, 21.0, pal, 16)

	_organic_leaf_clump(img, cx - 42, 58, 30.0, 22.0, pal, 17)
	_organic_leaf_clump(img, cx + 42, 56, 30.0, 22.0, pal, 18)
	_organic_leaf_clump(img, cx, 64, 32.0, 22.0, pal, 19)
	_organic_leaf_clump(img, cx - 20, 34, 27.0, 19.0, pal, 20)
	_organic_leaf_clump(img, cx + 20, 32, 27.0, 19.0, pal, 21)
	_organic_leaf_clump(img, cx, 22, 28.0, 18.0, pal, 22)

	# Forest vines hanging under the branches
	_leaf_tendril(img, Vector2(cx - 76, 132), 26.0, pal, 31)
	_leaf_tendril(img, Vector2(cx - 48, 130), 22.0, pal, 32)
	_leaf_tendril(img, Vector2(cx + 52, 128), 24.0, pal, 33)
	_leaf_tendril(img, Vector2(cx + 78, 130), 28.0, pal, 34)

	_organic_leaf_clump(img, cx - 18, 254, 13.0, 6.0, pal, 35)
	_organic_leaf_clump(img, cx + 20, 253, 12.0, 5.5, pal, 36)

	_apply_selout(img)
	_oval(img, cx, 266.0, 74.0, 12.0, Color(0.06, 0.14, 0.05, 0.34))
	return ImageTexture.create_from_image(img)

## Tall ancient pine / redwood (196 x 344 px, more than 4.3x the chief's height). Sprite "wood_1".
func _make_tree_pine() -> ImageTexture:
	var k := _make_canvas(196, 344)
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
	_draw_bark_texture(img, Vector2(cx, 312), Vector2(cx, 90), 13.0, b_dark, b_mid, b_hi, 202)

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
		_pine_branch(img, Vector2(cx - 2, ty - 2), Vector2(cx - span, ty + 18), b_w, pal, 300 + i * 3)
		_pine_branch(img, Vector2(cx + 2, ty - 2), Vector2(cx + span, ty + 18), b_w, pal, 301 + i * 3)
		_pine_branch(img, Vector2(cx, ty - 4), Vector2(cx - span * 0.45, ty + 20), b_w * 0.9, pal, 302 + i * 3)
		_pine_branch(img, Vector2(cx, ty - 4), Vector2(cx + span * 0.45, ty + 20), b_w * 0.9, pal, 303 + i * 3)

	# Pointed conifer tip
	_pine_branch(img, Vector2(cx, 32), Vector2(cx, 10), 6.0, pal, 399)

	_apply_selout(img)
	_oval(img, cx, 332.0, 58.0, 10.0, Color(0.06, 0.14, 0.05, 0.34))
	return ImageTexture.create_from_image(img)

## Giant banyan / fig with hanging roots (248 x 296 px). Sprite "wood_2".
func _make_tree_banyan() -> ImageTexture:
	var k := _make_canvas(248, 296)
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
	_organic_leaf_clump(img, cx - 72, 108, 38.0, 22.0, deep, 40)
	_organic_leaf_clump(img, cx + 72, 106, 38.0, 22.0, deep, 41)
	_organic_leaf_clump(img, cx, 84, 48.0, 25.0, deep, 42)

	_organic_leaf_clump(img, cx - 94, 102, 26.0, 18.0, pal, 43)
	_organic_leaf_clump(img, cx - 56, 78, 34.0, 21.0, pal, 44)
	_organic_leaf_clump(img, cx + 94, 100, 26.0, 18.0, pal, 45)
	_organic_leaf_clump(img, cx + 56, 76, 34.0, 21.0, pal, 46)
	_organic_leaf_clump(img, cx, 64, 42.0, 23.0, pal, 47)
	_organic_leaf_clump(img, cx - 26, 40, 32.0, 19.0, pal, 48)
	_organic_leaf_clump(img, cx + 26, 38, 32.0, 19.0, pal, 49)

	_apply_selout(img)
	_oval(img, cx, 280.0, 88.0, 13.0, Color(0.06, 0.14, 0.05, 0.34))
	return ImageTexture.create_from_image(img)

## Slender ancient birch (176 x 264 px). Sprite "wood_3".
func _make_tree_birch() -> ImageTexture:
	var k := _make_canvas(176, 264)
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
	_organic_leaf_clump(img, cx - 38, 86, 24.0, 18.0, deep, 60)
	_organic_leaf_clump(img, cx + 40, 84, 24.0, 18.0, deep, 61)
	_organic_leaf_clump(img, cx - 46, 82, 20.0, 16.0, pal, 62)
	_organic_leaf_clump(img, cx + 48, 80, 20.0, 16.0, pal, 63)
	_organic_leaf_clump(img, cx - 24, 56, 22.0, 18.0, pal, 64)
	_organic_leaf_clump(img, cx + 26, 54, 22.0, 18.0, pal, 65)
	_organic_leaf_clump(img, cx, 34, 24.0, 19.0, pal, 66)

	_apply_selout(img)
	_oval(img, cx, 252.0, 48.0, 9.0, Color(0.06, 0.14, 0.05, 0.32))
	return ImageTexture.create_from_image(img)

## Ancient tree fern / palm (192 x 248 px). Sprite "wood_4".
func _make_tree_ancient_fern() -> ImageTexture:
	var k := _make_canvas(192, 248)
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
		_fern_frond(img, crown, tip, 11.0, pal)

	_apply_selout(img)
	_oval(img, cx, 234.0, 56.0, 10.0, Color(0.06, 0.14, 0.05, 0.34))
	return ImageTexture.create_from_image(img)

## Weeping forest tree (216 x 268 px). Sprite "wood_5".
func _make_tree_willow() -> ImageTexture:
	var k := _make_canvas(216, 268)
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
	_draw_bark_texture(img, Vector2(cx, 238), Vector2(cx - 5, 136), 14.0, b_dark, b_mid, b_hi, 505)

	# Main branches curving outwards
	_tapered_limb(img, Vector2(cx - 6, 134), Vector2(cx - 62, 102), 9.0, 3.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx - 2, 134), Vector2(cx + 58, 100), 9.0, 3.0, b_base, b_dark, b_hi)
	_tapered_limb(img, Vector2(cx - 4, 128), Vector2(cx, 66), 8.5, 2.8, b_base, b_dark, b_hi)

	# Jagged crown clusters on top
	_organic_leaf_clump(img, cx - 54, 92, 32.0, 20.0, pal, 80)
	_organic_leaf_clump(img, cx + 54, 90, 32.0, 20.0, pal, 81)
	_organic_leaf_clump(img, cx, 64, 38.0, 22.0, pal, 82)
	_organic_leaf_clump(img, cx - 24, 38, 28.0, 18.0, pal, 83)
	_organic_leaf_clump(img, cx + 24, 38, 28.0, 18.0, pal, 84)

	# Curtains of long hanging leaf vines left and right of the trunk (the centre of the trunk stays visible)
	for i in range(14):
		var sx: float = cx - 84.0 + float(i) * 5.2
		var len_s: float = 52.0 + _hash2d(i, 1, 88) * 34.0
		_leaf_tendril(img, Vector2(sx, 96.0 + absf(sx - cx) * 0.12), len_s, pal, 700 + i)
	for i in range(14):
		var sx: float = cx + 16.0 + float(i) * 5.2
		var len_s: float = 52.0 + _hash2d(i, 2, 88) * 34.0
		_leaf_tendril(img, Vector2(sx, 96.0 + absf(sx - cx) * 0.12), len_s, pal, 750 + i)

	_apply_selout(img)
	_oval(img, cx, 256.0, 72.0, 12.0, Color(0.06, 0.14, 0.05, 0.34))
	return ImageTexture.create_from_image(img)

## Berry bush sprite for the food resource; [param variant] 0 = red (68x58), 1 = purple/gold (64x52).
## Sprites "food_0" / "food_1".
func _make_berry_bush(variant: int) -> ImageTexture:
	var w: int = 68 if variant == 0 else 64
	var h: int = 58 if variant == 0 else 52
	var k := _make_canvas(w, h)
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

	_organic_leaf_clump(img, cx - 14, float(h - 22), 14.0, 10.5, pal, 90 + variant)
	_organic_leaf_clump(img, cx + 14, float(h - 22), 14.0, 10.5, pal, 92 + variant)
	_organic_leaf_clump(img, cx, float(h - 32), 17.0, 13.0, pal, 94 + variant)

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

# ---------- Ground flora and natural props (dulu blok inline di _get_sprite_legacy) ----------
## Forest-floor fern (52x40). Sprite "forest_fern".
func _make_forest_fern() -> ImageTexture:
	var k := _make_canvas(52, 40)
	var img: Image = k["img"]
	_oval(img, 26.0, 35.0, 18.0, 3.5, Color(0.06, 0.14, 0.05, 0.30))
	var fern_pal: Array[Color] = [
		Color("#133018"), Color("#205226"), Color("#368234"), Color("#63b842"), Color("#9ee05a")
	]
	_fern_frond(img, Vector2(26, 34), Vector2(6, 22), 7.0, fern_pal)
	_fern_frond(img, Vector2(26, 34), Vector2(46, 22), 7.0, fern_pal)
	_fern_frond(img, Vector2(26, 33), Vector2(11, 12), 6.5, fern_pal)
	_fern_frond(img, Vector2(26, 33), Vector2(41, 12), 6.5, fern_pal)
	_fern_frond(img, Vector2(26, 32), Vector2(26, 8), 6.0, fern_pal)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Wild flower cluster (32x26). Sprite "wildflower".
func _make_wildflower() -> ImageTexture:
	var k := _make_canvas(32, 26)
	var img: Image = k["img"]
	var px: Callable = k["px"]
	var pal: Array[Color] = [
		Color("#16361c"), Color("#235728"), Color("#388535"), Color("#63b844"), Color("#9ee05a")
	]
	_organic_leaf_clump(img, 16.0, 18.0, 11.0, 6.0, pal, 42)
	for f in [Vector2i(10, 14), Vector2(16, 11), Vector2(22, 15), Vector2(14, 18)]:
		px.call("#f472b6", f.x, f.y, 3, 2)
		px.call("#fef08a", f.x + 1, f.y, 1, 1)
	return ImageTexture.create_from_image(img)

## Large mossy boulder (72x60). Sprite "stone".
func _make_boulder() -> ImageTexture:
	var k := _make_canvas(72, 60)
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
	_organic_leaf_clump(img, 17.0, 46.0, 9.0, 4.5, moss_pal, 11)
	_organic_leaf_clump(img, 53.0, 45.0, 8.5, 4.2, moss_pal, 22)
	_organic_leaf_clump(img, 26.0, 21.0, 6.5, 3.0, moss_pal, 33)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Old tree stump (44x36). Sprite "stump".
func _make_stump() -> ImageTexture:
	var k := _make_canvas(44, 36)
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
	return ImageTexture.create_from_image(img)

## Fallen mossy log (76x36). Sprite "fallen_log".
func _make_fallen_log() -> ImageTexture:
	var k := _make_canvas(76, 36)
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
	_organic_leaf_clump(img, 28.0, 15.0, 10.0, 4.5, moss_pal, 55)
	_organic_leaf_clump(img, 48.0, 16.0, 8.0, 3.8, moss_pal, 66)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)
