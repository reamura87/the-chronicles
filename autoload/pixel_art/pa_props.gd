extends PixelArtTerrain
class_name PixelArtProps
## Benda dunia dan ikon kecil: api unggun (6 frame), tenda kuno, jembatan, ladang beri,
## bijih logam, serta semua ikon HUD 16x16 (kayu, batu, makanan, logam, serat, kulit, tulang,
## batu api, tanah liat, getah, tas, hati, daging, warga, hubungan).
## Tambahkan di sini: ikon sumber daya baru atau benda dunia baru (non-bangunan, non-hewan).

# ---------- Animated campfire 72x68 (6 frames, multi-gradient) ----------
## Draws campfire animation frame [param frame] (0..5): ring stones, embers, logs, three flame
## tongues, sparks and smoke.
func _make_campfire_frame(frame: int) -> ImageTexture:
	var k := _make_canvas(72, 68)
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
	var draw_flint := func(sx: float, sy: float, rx: float, ry: float, fire_side_y: float) -> void:
		_oval(img, sx, sy + 1.0, rx + 0.6, ry + 0.5, st_dark)
		_oval(img, sx, sy, rx, ry, st_mid)
		_oval(img, sx - 0.5, sy - 0.6, rx * 0.82, ry * 0.78, st_base)
		_oval(img, sx - 0.8, sy - 1.2, rx * 0.52, ry * 0.45, st_hi)
		# Fire light reflected on the stone side facing the hearth
		_oval(img, sx, sy + fire_side_y, rx * 0.68, ry * 0.36, st_fire_rim)

	# 2. Back ring stones (drawn before the logs and fire)
	draw_flint.call(cx - 17.0, cy - 4.0, 4.5, 3.2, 1.3)
	draw_flint.call(cx - 9.0, cy - 6.5, 4.8, 3.3, 1.4)
	draw_flint.call(cx, cy - 7.5, 5.0, 3.4, 1.5)
	draw_flint.call(cx + 9.0, cy - 6.5, 4.8, 3.3, 1.4)
	draw_flint.call(cx + 17.0, cy - 4.0, 4.5, 3.2, 1.3)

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
	_draw_flame_tongue(img, cx - 7.5, cy - 1.5, 22.0 + sin(phase + 1.2) * 2.5, 7.5, phase + 1.1, 4.2, flame_pal)
	_draw_flame_tongue(img, cx + 7.5, cy - 1.5, 24.0 + cos(phase + 0.6) * 2.5, 8.0, phase + 2.4, 4.0, flame_pal)
	_draw_flame_tongue(img, cx, cy - 1.0, 33.0 + sin(phase) * 3.0, 11.5, phase, 3.6, flame_pal)

	# 6. Front ring stones (naturally covering the base of the logs)
	draw_flint.call(cx - 19.5, cy + 1.0, 4.8, 3.4, -1.2)
	draw_flint.call(cx - 12.0, cy + 4.8, 5.2, 3.6, -1.4)
	draw_flint.call(cx - 3.5, cy + 6.5, 5.0, 3.5, -1.5)
	draw_flint.call(cx + 5.0, cy + 6.3, 5.1, 3.5, -1.5)
	draw_flint.call(cx + 13.5, cy + 4.2, 5.0, 3.5, -1.3)
	draw_flint.call(cx + 20.0, cy + 0.5, 4.6, 3.3, -1.1)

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
func _draw_flame_tongue(img: Image, base_x: float, base_y: float, height: float, max_w: float, phase: float, freq: float, pal: Array[Color]) -> void:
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
## Draws the ancient tent of hides and mammoth tusks (176x144, sprite "ancient_tent"), the starting
## building of the village.
func _make_ancient_tent() -> ImageTexture:
	var k := _make_canvas(176, 144)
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
	_draw_curved_tusk(img, Vector2(42, 126), Vector2(58, 76), Vector2(102, 41), 4.6, 1.4, bone_pal)
	# Right tusk (rises from the lower right, crosses in front of the left tusk to the upper left)
	_draw_curved_tusk(img, Vector2(124, 124), Vector2(108, 72), Vector2(58, 33), 4.8, 1.3, bone_pal)

	# 6. Ancient skulls and antlers mounted on the tent
	# A. Main skull at the top (facing down above the tusk crossing)
	_draw_ancient_skull(img, Vector2(84, 21), 1.0, 0.12, bone_pal)
	# B. Branched antlers on the upper right slope
	_draw_antler(img, Vector2(96, 35), Vector2(122, 29), true, bone_pal)
	# C. Skull and wide antlers on the right tusk curve
	_draw_ancient_skull(img, Vector2(113, 52), 0.92, -0.78, bone_pal)
	_draw_antler(img, Vector2(121, 58), Vector2(142, 54), true, bone_pal)
	# D. Antlers on the left slope and left tusk base
	_draw_antler(img, Vector2(68, 42), Vector2(52, 28), false, bone_pal)
	_draw_antler(img, Vector2(49, 92), Vector2(36, 106), false, bone_pal)

	# 7. Ground details: mossy rocks on the left, bone pile and broad-leaf plants on the right
	# Mossy rocks at the left base
	_oval(img, 32.0, 123.0, 10.0, 6.5, Color("#3a4047"))
	_oval(img, 31.0, 121.5, 8.5, 5.2, Color("#66707a"))
	_oval(img, 29.5, 120.0, 5.5, 3.2, Color("#8f9ba8"))
	_oval(img, 42.0, 126.0, 6.5, 4.2, Color("#525a63"))
	var moss_pal: Array[Color] = [Color("#1e361a"), Color("#335929"), Color("#527d3b"), Color("#79a352"), Color("#a3c775")]
	_organic_leaf_clump(img, 28.0, 120.0, 6.5, 3.5, moss_pal, 811)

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
		_draw_broad_leaf(img, bl[0], bl[1], bl[2], moss_pal)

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
func _draw_curved_tusk(img: Image, p0: Vector2, p1: Vector2, p2: Vector2, r_base: float, r_tip: float, pal: Array[Color]) -> void:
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
func _draw_ancient_skull(img: Image, pos: Vector2, sc: float, angle_rad: float, pal: Array[Color]) -> void:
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
func _draw_antler(img: Image, base: Vector2, tip: Vector2, branch_up: bool, pal: Array[Color]) -> void:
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
func _draw_broad_leaf(img: Image, stem: Vector2, tip: Vector2, width: float, pal: Array[Color]) -> void:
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

# ---------- Bridge and berry field (dulu blok inline di _get_sprite_legacy) ----------
## Wooden bridge (48x32). Sprite "bridge".
func _make_bridge() -> ImageTexture:
	var k := _make_canvas(48, 32)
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
	return ImageTexture.create_from_image(k["img"])

## Tilled berry field (48x36). Sprite "berry_field".
func _make_berry_field() -> ImageTexture:
	var k := _make_canvas(48, 36)
	var px: Callable = k["px"]
	px.call("#4a2912", 2, 4, 44, 28)
	px.call("#734423", 4, 6, 40, 24)
	for ry in [8, 16, 24]:
		px.call("#3d2210", 6, ry, 36, 4)
		for cx in range(9, 39, 7):
			px.call("#26592b", cx, ry - 2, 5, 5)
			px.call("#67b543", cx + 1, ry - 2, 3, 3)
			px.call("#ef4444", cx + 1, ry + 1, 2, 2)
	return ImageTexture.create_from_image(k["img"])

# ---------- HUD resource icons (16x16, multi-gradient) ----------
## HUD wood icon (16x16), sprite "icon_wood".
func _make_icon_wood() -> ImageTexture:
	var k := _make_canvas(16, 16)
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
func _make_icon_fiber() -> ImageTexture:
	var img: Image = _make_canvas(16, 16)["img"]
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
func _make_icon_hide() -> ImageTexture:
	var img: Image = _make_canvas(16, 16)["img"]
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
func _make_icon_bone() -> ImageTexture:
	var img: Image = _make_canvas(16, 16)["img"]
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
func _make_icon_flint() -> ImageTexture:
	var img: Image = _make_canvas(16, 16)["img"]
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
func _make_icon_clay() -> ImageTexture:
	var img: Image = _make_canvas(16, 16)["img"]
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
func _make_icon_resin() -> ImageTexture:
	var img: Image = _make_canvas(16, 16)["img"]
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
func _make_icon_bag() -> ImageTexture:
	var img: Image = _make_canvas(16, 16)["img"]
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

## HUD stone icon (16x16), sprite "icon_stone".
func _make_icon_stone() -> ImageTexture:
	var k := _make_canvas(16, 16)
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
func _make_ore(vein: Array[Color], fleck: Color, glint: Color) -> ImageTexture:
	var k := _make_canvas(40, 32)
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
	_organic_leaf_clump(img, 8.0, 26.0, 5.5, 2.6, moss_pal, 11)
	_organic_leaf_clump(img, 33.0, 26.0, 5.0, 2.4, moss_pal, 22)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Metal ingot icon (16x16): a trapezoid with a bright top face. Colors: top, front, edge, shine, fleck.
func _make_icon_log(top: Color, front: Color, edge: Color, shine: Color, fleck: Color) -> ImageTexture:
	var k := _make_canvas(16, 16)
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
func _make_icon_nugget(dark: Color, mid: Color, light: Color, hi: Color, fleck: Color) -> ImageTexture:
	var k := _make_canvas(16, 16)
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

## HUD food icon (16x16): a cluster of red berries on a leaf, sprite "icon_food".
func _make_icon_food() -> ImageTexture:
	var k := _make_canvas(16, 16)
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
## Heart icon (16x16), sprite "icon_heart".
func _make_icon_heart() -> ImageTexture:
	var k := _make_canvas(16, 16)
	var img: Image = k["img"]
	_icon_heart_shape(img, Color("#991b1b"), Color("#dc2626"), Color("#ef4444"), Color("#ffffff"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Roasted meat on a bone (16x16): the meat icon and the world drop ("meat_drop" / "icon_meat").
func _make_icon_meat() -> ImageTexture:
	var k := _make_canvas(16, 16)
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

# ---------- Villager and relationship icons (16x16) ----------
## Villager icon (16x16): a head and shoulders, sprite "icon_citizens".
func _make_icon_citizens() -> ImageTexture:
	var k := _make_canvas(16, 16)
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

## Relationship heart icon (16x16), sprite "icon_relation".
func _make_icon_relation() -> ImageTexture:
	var k := _make_canvas(16, 16)
	var img: Image = k["img"]
	_icon_heart_shape(img, Color("#9d174d"), Color("#ec4899"), Color("#f472b6"), Color("#fbcfe8"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Heart in a 16x16 icon: two round lobes over a pointed base, lit from the top left.
func _icon_heart_shape(img: Image, dark: Color, mid: Color, light: Color, shine: Color) -> void:
	_oval(img, 5.0, 5.8, 3.5, 3.3, dark)
	_oval(img, 11.0, 5.8, 3.5, 3.3, dark)
	_poly(img, [Vector2(1.6, 6.8), Vector2(14.4, 6.8), Vector2(8.0, 14.6)] as Array[Vector2], dark)
	_oval(img, 5.0, 5.9, 2.8, 2.6, mid)
	_oval(img, 11.0, 5.9, 2.8, 2.6, mid)
	_poly(img, [Vector2(2.4, 6.9), Vector2(13.6, 6.9), Vector2(8.0, 13.5)] as Array[Vector2], mid)
	_oval(img, 4.8, 5.2, 1.8, 1.4, light)
	_oval(img, 4.3, 4.6, 0.7, 0.6, shine)
