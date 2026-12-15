extends PixelArtFauna
class_name PixelArtTerrain
## Atlas tile medan 512x256 (32x16 tile @16px): laut, laut dangkal, pasir, rumput, hutan,
## sungai, dataran tinggi, tebing, tangga, air terjun. Dipakai WorldEnvironment.gd / BiomeArt.gd.
## Tambahkan di sini: jenis medan baru (baris baru di atlas) atau variasi tile.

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
	var canvas := _make_canvas(512, 256)
	var img: Image = canvas["img"]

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
