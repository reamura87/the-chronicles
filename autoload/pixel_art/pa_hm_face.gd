extends PixelArtHmRig
class_name PixelArtHmFace
## Kepala humanoid: parameter karakter wajah (Friendly, Stern, Scarred, Wise), kelompok
## wajah per ras (Nusantara, Asia Timur, Melanesia, Asia Selatan, Eropa, Afrika), wajah
## (tengkorak, rahang, mata, alis, hidung, mulut, janggut, bekas luka), dan semua rambut
## (5 gaya, 4 tekstur, kuncir, ikal, kilau, aksesori kepala).
## Ubah di sini: bentuk wajah, ciri khas ras, gaya rambut baru, ekspresi wajah.

## Number of hair styles the rig can draw (look["hair_style"] is wrapped into 0..HM_HAIR_STYLES-1).
## 0 wild long, 1 ancient ponytail, 2 spiky, 3 crew cut, 4 tribal braids, 5 bob, 6 topknot.
const HM_HAIR_STYLES: int = 7
## Suggested menu names, in the order of look["hair_style"].
const HM_HAIR_STYLE_NAMES: Array[String] = ["Liar Panjang", "Kuncir Kuno", "Runcing", "Cepak", "Kepang Suku", "Bob", "Cepol"]

# ------------------------------------------------------------------------------
# FACE CHARACTER  (look["face_shape"])
# ------------------------------------------------------------------------------
## Returns the face-character parameters (brow, mouth, scar, wrinkles) for look["face_shape"] type
## [param kind].
func _hm_face_params(kind: int, female: bool) -> Dictionary:
	var p: Dictionary = {
		"rx_add": 0.0, "jaw_w": 1.0, "eye_open": 1.0, "eye_w": 1.0, "eye_gap": 0.46,
		"eye_tilt": 0.0, "brow_r": 0.3 if female else 0.45, "brow_in": 0.0, "brow_y": -2.0,
		"brow_arch": 0.0, "nose": 1.0, "mouth": 0.0, "mouth_w": 1.0,
		"scar": false, "wrinkle": false, "stubble": false, "beard": false,
		"bags": false, "blush": false, "cleft": false, "gray": false
	}
	match kind:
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
## Face-group parameters (look["features"] idx 0..5): broad archetypes of bone structure, eyes, nose, lips and hair texture, each value tunable. Keys:
##   rx_mul/ry_mul skull width/length   jaw_mul jaw   cheek cheekbones
##   eye_w/eye_open/eye_gap eye shape and spacing   fold epicanthic fold   lid heavy lid (narrow eyes)
##   ridge brow ridge   nose_w/nose_len/bridge/flare nose width, length, bridge height, nostril wings
##   lip_u/lip_l upper/lower lip thickness   hair_tex 0 straight 1 wavy 2 curly 3 very curly
# ------------------------------------------------------------------------------
## Returns the face-group parameter dictionary for [param idx] (0 Nusantara, 1 East Asia, 2
## Melanesia, 3 South Asia, 4 Europe, 5 Africa); keys are listed above. Used by _hm_render, _hm_face
## and the portrait code.
func _hm_feature_params(idx: int) -> Dictionary:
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
## the expression offsets in HM_EXPRESSIONS.
func _hm_face(img: Image, c: Dictionary) -> void:
	var female: bool = c["female"]
	var psi: float = c["psi"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var cxh: float = c["cxh"]
	var yh: float = c["yh"]
	var skin: Array[Color] = c["skin"]
	var hair: Array[Color] = c["hair"]
	var eye_col: Color = c["eye"]
	var f: Dictionary = _hm_face_params(int(c["face_shape"]), female)
	var g: Dictionary = _hm_feature_params(int(c["features"]))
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
	var ek: Dictionary = HM_EXPRESSIONS.get(str(c.get("expr", "neutral")), HM_EXPRESSIONS["neutral"])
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
		_hm_tint(img, Vector2(cxh - ps * 1.2, yh - 2.3), rx, 1.6, skin[0], HM_AO_HAIR)
		for sdj in [-1.0, 1.0]:
			var thj: float = psi + float(sdj) * 1.1
			if cos(thj) > 0.0:
				_hm_tint(img, Vector2(cxh + (rx - 0.6) * sin(thj), yh + 3.0), 1.0, 2.6, skin[0], HM_AO_JAW if sin(thj) > 0.0 else HM_AO_JAW * 0.5)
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
					_hm_tint(img, Vector2(cxh + 4.1 * sin(thb), yh + 2.7), (0.8 * cb + 0.2) * 1.5, 0.8, HM_BLUSH, HM_BLUSH_STRONG)
				else:
					_hm_ellipse(img, Vector2(cxh + 4.1 * sin(thb), yh + 2.7), 0.8 * cb + 0.2, 0.5, _hm_flat(skin[1].lerp(Color("#e58a80"), 0.35)))
	# expression blush (happy)
	if float(ek["blush"]) > 0.0:
		for sd3e in [-1.0, 1.0]:
			var the: float = psi + float(sd3e) * 0.72
			var ce: float = cos(the)
			if ce > 0.25 and _detail:
				_hm_tint(img, Vector2(cxh + 4.1 * sin(the), yh + 2.6 + float(ek["cheek_dy"])), (0.9 * ce + 0.25) * 1.5, 0.85, HM_BLUSH, float(ek["blush"]) * 1.1)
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
			_hm_portrait_eye(img, c, f, ex, ey, wx, op, sdf, th2, cth2, ew_mul, lid, fold, float(ek["iris_dx"]), lash_mat)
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
# HAND-PAINTED HAIR  (look["custom_hair"], see sim/hair/custom_hair.gd)
# ------------------------------------------------------------------------------
## Rig units per cell of a painted hair style, for a head of the male width; the face is 26 cells wide.
const HM_CUSTOM_K: float = 0.3615
## The female head is this much narrower than the male one (4.4 / 4.7), so a painted style is drawn smaller on it.
const HM_CUSTOM_FEMALE: float = 0.936
## Rig units the face centre row of the painting sits below the head's centre [c.yh].
const HM_CUSTOM_DY: float = 0.2

## Painted styles by "<id>|<length of the front text>" with every view readable (built once, HairSynth.ensure_views).
var _custom_docs: Dictionary = {}

## The painted hair style in [param look] with all its views, or an empty Dictionary when the look has none.
func _hm_custom_doc(look: Dictionary) -> Dictionary:
	if not look.has("custom_hair"):
		return {}
	var doc: Dictionary = CustomHair.of(look)
	if doc.is_empty():
		return doc
	var key: String = "%s|%d" % [str(doc.get("id", "")), str(doc.get("front", "")).length()]
	if not _custom_docs.has(key):
		_custom_docs[key] = HairSynth.ensure_views(doc)
	return _custom_docs[key]

## Draws the painted hair style [c["custom_hair"]] as one flat layer over the head: the view that
## suits the body's turn (front, front diagonal, side, back diagonal, back), placed on the head
## centre and scaled to the head's width. Replaces the built-in hair back and front.
func _hm_custom_hair(img: Image, c: Dictionary) -> void:
	var doc: Dictionary = c["custom_hair"]
	var view: Image = CustomHair.view_image(doc, CustomHair.nearest_view(clampf(rad_to_deg(float(c["psi"])), 0.0, 180.0)))
	if view == null:
		return
	var k: float = HM_CUSTOM_K * (HM_CUSTOM_FEMALE if bool(c["female"]) else 1.0)
	var cxh: float = c["cxh"]
	var yh: float = float(c["yh"]) + HM_CUSTOM_DY
	var s: float = float(_ss * _sk)
	var wi: int = img.get_width()
	var he: int = img.get_height()
	var px0: int = maxi(0, int(floor((cxh - CustomHair.FACE_CX * k - _ox) * s)))
	var px1: int = mini(wi, int(ceil((cxh + (float(CustomHair.W) - CustomHair.FACE_CX) * k - _ox) * s)))
	var py0: int = maxi(0, int(floor((yh - CustomHair.FACE_CY * k - _oy) * s)))
	var py1: int = mini(he, int(ceil((yh + (float(CustomHair.H) - CustomHair.FACE_CY) * k - _oy) * s)))
	for py in range(py0, py1):
		var v: float = (((float(py) + 0.5) / s + _oy) - yh) / k + CustomHair.FACE_CY - 0.5
		for px in range(px0, px1):
			var u: float = (((float(px) + 0.5) / s + _ox) - cxh) / k + CustomHair.FACE_CX - 0.5
			var col: Color = _hm_sample_hair(view, u, v)
			if col.a >= 0.5:
				img.set_pixel(px, py, Color(col.r, col.g, col.b, 1.0))

## Bilinear sample of [param view] at cell centre ([param u], [param v]), weighting colours by alpha so
## the edge of the hair does not pick up the empty cells' black. Returns alpha 0 outside the hair.
func _hm_sample_hair(view: Image, u: float, v: float) -> Color:
	var iu: int = int(floor(u))
	var iv: int = int(floor(v))
	var fu: float = u - float(iu)
	var fv: float = v - float(iv)
	var r: float = 0.0
	var g: float = 0.0
	var b: float = 0.0
	var a: float = 0.0
	for j in range(2):
		for i in range(2):
			var xx: int = iu + i
			var yy: int = iv + j
			if xx < 0 or yy < 0 or xx >= CustomHair.W or yy >= CustomHair.H:
				continue
			var w: float = (fu if i == 1 else 1.0 - fu) * (fv if j == 1 else 1.0 - fv)
			var t: Color = view.get_pixel(xx, yy)
			if t.a < 0.5:
				continue
			r += t.r * w
			g += t.g * w
			b += t.b * w
			a += w
	if a <= 0.0:
		return Color(0, 0, 0, 0)
	return Color(r / a, g / a, b / a, a)

# ------------------------------------------------------------------------------
# HAIR  (hair_style: 0 wild long, 1 ancient ponytail, 2 spiky, 3 crew cut, 4 tribal braids)
# ------------------------------------------------------------------------------
## Draws the hair that sits behind the head and body (long styles, braids, ponytail base).
func _hm_hair_back(img: Image, c: Dictionary) -> void:
	if not (c["custom_hair"] as Dictionary).is_empty():
		return   # a painted style is one layer, drawn in _hm_hair_front
	var female: bool = c["female"]
	var hair_style: int = c["hair_style"]
	var bob: float = c["bob"]
	var tex: int = c["hair_texture"]
	# Profile rows of the hair mass behind the head, chosen by style and gender
	var keys: Array = []
	var o: Dictionary = {"lean": c["lean"], "fold_amp": 0.14, "fold_freq": 6.0, "tex": 0.08, "ao": 0.12, "sway": c["sway_hair"]}
	if hair_style == 0:
		if female:
			keys = [[7.0, 4.9, 4.6, -1.0], [11.0, 5.5, 4.8, -1.6], [16.0, 5.9, 4.2, -2.0], [22.0, 6.1, 3.4, -2.4], [28.0, 5.7, 2.8, -2.4], [33.0, 4.4, 2.2, -2.0], [36.5, 2.6, 1.4, -1.8]]
		else:
			keys = [[7.5, 5.0, 4.6, -1.0], [12.0, 5.6, 4.8, -1.6], [18.0, 5.8, 4.0, -1.9], [24.0, 5.4, 3.2, -2.2], [29.5, 4.4, 2.6, -2.0]]
			o["jag"] = 1.6
	elif hair_style == 4:
		keys = [[7.0, 4.9, 4.6, -1.0], [11.0, 5.3, 4.5, -1.4], [15.0, 5.0, 3.8, -1.6], [19.5, 4.0, 2.8, -1.6]]
	elif hair_style == 5:
		# bob: a smooth bell of hair down to the jaw line, with a softly curved hem
		keys = [[7.0, 4.9, 4.6, -1.0], [11.0, 5.6, 4.8, -1.5], [15.5, 5.9, 4.4, -1.8], [19.0, 5.7, 3.9, -1.8]]
		o["fold_amp"] = 0.06
		o["fold_freq"] = 4.0
		o["tex"] = 0.05
		o["hem_wave"] = 0.6
		o["hem_ph"] = float(c["ps"]) * 2.0
	elif hair_style == 6:
		return   # topknot: the hair is pulled up, nothing hangs behind
	elif hair_style == 1:
		_hm_ponytail(img, c)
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

## Draws the ponytail of the "ancient ponytail" style.
func _hm_ponytail(img: Image, c: Dictionary) -> void:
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
func _hm_curl(img: Image, c: Dictionary, cxc: float, cyc: float, crx: float, cry: float, clip_y: float) -> void:
	# Curl clumps only for curly textures (hair_texture 2 and 3) and not for the spiky style
	var tex: int = c["hair_texture"]
	var hair_style: int = c["hair_style"]
	if tex < 2 or hair_style == 2:
		return
	var hair: Array[Color] = c["hair"]
	var tight: bool = hair_style == 3 or hair_style == 6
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
func _hm_hair_shine(img: Image, c: Dictionary, cxc: float, cyc: float, crx: float, cry: float, clip_y: float) -> void:
	var hair: Array[Color] = c["hair"]
	var soft: Array[Color] = _hm_flat(hair[1].lerp(hair[2], 0.55))
	var hi: Array[Color] = _hm_flat(hair[2].lerp(Color.WHITE, HM_SHINE_WHITE))
	var ctr := Vector2(cxc, cyc)
	for i in range(HM_SHINE_COUNT):
		var t: float = (float(i) + 0.5) / float(HM_SHINE_COUNT)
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
## hair line, wavy with hair_texture 1; curly textures (hair_texture >= 2) get small glints on the curls.
func _hm_hair_strand(img: Image, c: Dictionary, cxc: float, cyc: float, crx: float, cry: float, clip_y: float) -> void:
	# Curly hair gets glints on the curls; straight and wavy hair gets strand lines
	var hair: Array[Color] = c["hair"]
	var tex: int = c["hair_texture"]
	var hair_style: int = c["hair_style"]
	if tex >= 2 and hair_style != 2:
		var glint: Array[Color] = _hm_flat(hair[2])
		for i in range(HM_CURL_SHINE):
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
	for i in range(HM_STRAND_COUNT):
		var t: float = (float(i) + 0.5) / float(HM_STRAND_COUNT)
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
func _hm_hair_front(img: Image, c: Dictionary) -> void:
	if not (c["custom_hair"] as Dictionary).is_empty():
		_hm_custom_hair(img, c)
		_hm_head_accessory(img, c, bool(c["chief"]))   # the chief's feather, headband or crown goes over the painted hair
		return
	var female: bool = c["female"]
	var hair_style: int = c["hair_style"]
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
	var wise: bool = int(c["face_shape"]) == 3

	var cap_rx: float = rx + 0.6
	var cap_ry: float = 5.6
	var front_clip: float = 1.9
	if hair_style == 0:
		cap_rx = rx + 0.8
		cap_ry = 5.8
	elif hair_style == 1:
		cap_rx = rx + 0.4
		cap_ry = 5.5
		front_clip = 2.3
	elif hair_style == 3:
		cap_rx = rx + 0.25
		cap_ry = 5.35
		front_clip = 2.0
	elif hair_style == 5:
		cap_rx = rx + 0.75
		cap_ry = 5.7
	elif hair_style == 6:
		cap_rx = rx + 0.3
		cap_ry = 5.4
		front_clip = 2.2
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
		if hair_style == 3 or hair_style == 6:
			_hm_capsule(img, Vector2(cxh - ps * 2.6, yh - 0.6), Vector2(cxh - ps * 3.0, yh + 2.2), 2.3, 1.6, lock_mat)
		else:
			_hm_capsule(img, Vector2(cxh - ps * 2.4, yh - 1.0), Vector2(cxh - ps * 3.2, yh + 4.0), 2.6, 1.5, lock_mat)
	_hm_curl(img, c, cap_cx, cap_cy, cap_rx, cap_ry, clip_y)
	if _detail:
		_hm_hair_strand(img, c, cap_cx, cap_cy, cap_rx, cap_ry, clip_y)
		_hm_hair_shine(img, c, cap_cx, cap_cy, cap_rx, cap_ry, clip_y)

	# fringe
	if pc > 0.3:
		if hair_style == 5:
			# bob: a blunt fringe of straight strands that stops just above the brows
			for i in range(7):
				var kf: float = float(i) - 3.0
				var bxf: float = cxh + kf * 1.2 + ps * 1.0
				var tipf := Vector2(cxh + kf * 1.35 + ps * 1.6, yh - 2.0 + _hash2d(i, 6, 9) * 0.5)
				_hm_strand(img, Vector2(bxf, yh - 5.4), Vector2(bxf + kf * 0.5, yh - 3.8), tipf, 1.5, 0.9, hair)
		elif hair_style == 0:
			for i in range(6):
				var k: float = float(i) - 2.5
				var bx: float = cxh + k * 1.1 + ps * 1.0
				var tip := Vector2(cxh + k * 1.9 + ps * 2.0 + (_hash2d(i, 5, 9) - 0.5) * 1.2, yh - 0.6 + _hash2d(i, 6, 9) * 1.4)
				_hm_strand(img, Vector2(bx, yh - 5.4), Vector2(bx + k * 1.0, yh - 3.6), tip, 1.7, 0.4, hair)
		elif hair_style == 4:
			for sd in [-1.0, 1.0]:
				for j in range(2):
					var sdf: float = float(sd)
					var jf: float = float(j)
					var tip2 := Vector2(cxh + sdf * (4.2 + jf * 0.3) + ps * 1.5, yh - 0.8 + jf * 0.8)
					_hm_strand(img, Vector2(cxh + sdf * 0.4, yh - 5.6), Vector2(cxh + sdf * 2.6, yh - 5.0), tip2, 1.9, 0.5, hair)
	elif pc > -0.15 and ps > 0.45 and (hair_style == 0 or hair_style == 4 or hair_style == 5):
		_hm_strand(img, Vector2(cxh + 0.8, yh - 5.6), Vector2(cxh + 3.6, yh - 4.6), Vector2(cxh + rx * ps * 0.9, yh - 1.2), 1.8, 0.5, hair)

	# strands at the side of the face
	var lock_len: float = 0.0
	if hair_style == 0:
		lock_len = 15.0 if female else 8.5
	elif hair_style == 1:
		lock_len = 3.4
	elif hair_style == 4:
		lock_len = 4.6
	elif hair_style == 5:
		lock_len = 9.0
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
	if hair_style == 0:
		for i in range(3):
			var sdw: float = float(i - 1)
			_hm_strand(img, Vector2(cxh + sdw * 2.0, yh - 6.0), Vector2(cxh + sdw * 4.0, yh - 8.0), Vector2(cxh + sdw * 6.2, yh - 6.4 + _hash2d(i, 2, 4)), 0.9, 0.2, hair)
	elif hair_style == 1:
		if pc > -0.15:
			var kp: Vector2 = _hm_proj(0.0, yh - 5.9, -3.0, cxh, pc, ps)
			_hm_ellipse(img, kp, 1.6, 1.3, hair, 0.0, 0.1)
			_hm_ellipse(img, kp + Vector2(0.0, 1.0), 1.3, 0.5, trim)
	elif hair_style == 2:
		for i in range(7):
			var k2: float = float(i) - 3.0
			var bx2: float = cxh + k2 * 1.35 - ps * 0.8
			var tip3 := Vector2(bx2 + k2 * 1.7, yh - 8.8 + absf(k2) * 0.9 - _hash2d(i, 6, 3) * 1.4)
			_hm_strand(img, Vector2(bx2, yh - 5.0), Vector2(bx2 + k2 * 0.9, yh - 7.4), tip3, 1.6, 0.25, hair)
	elif hair_style == 4:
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

	if hair_style == 6 and str(c.get("job", "")) == "":
		# topknot: a bun on the crown tied with a band, same shape from every direction
		var bun := Vector2(cap_cx, yh - 8.0)
		_hm_ellipse(img, bun, 2.3, 2.0, hair, 0.0, 0.12)
		_hm_ellipse(img, Vector2(cap_cx, yh - 6.5), 1.9, 0.55, trim)
		if _detail:
			_hm_capsule(img, bun + Vector2(-0.9, -0.5), bun + Vector2(0.2, -1.2), 0.14, 0.1, _hm_flat(hair[2]))

	# the band / feather accessory stays on the original warrior styles 2..4 (and the chief)
	_hm_head_accessory(img, c, chief or (hair_style >= 2 and hair_style <= 4))

## Draws the head accessory (band or laurel) when [param active] is true.
func _hm_head_accessory(img: Image, c: Dictionary, active: bool) -> void:
	if not active:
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
