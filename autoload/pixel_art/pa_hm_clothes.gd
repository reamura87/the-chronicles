extends PixelArtHmFace
class_name PixelArtHmClothes
## Palet dan perlengkapan humanoid: warna kulit/rambut/pakaian per ras (get_appearance_colors,
## _hm_palette), badan dan pakaian era 0-3, pakaian kerja (soldier, merchant, scholar,
## sculptor), topi, jubah chief, kaki dan sepatu, lengan dan lengan baju, pakaian era 7-11
## (Renaissance sampai Kontemporer), dan item di tangan (kapak, tombak, busur, dll.).
## Ubah di sini: model baju, warna pakaian, pakaian pekerjaan baru, item di tangan baru.

# ------------------------------------------------------------------------------
# PALETTE (in sync with the main menu swatches)
# ------------------------------------------------------------------------------
## Base colours of an appearance exactly as the world sprite draws them: skin, hair, the
## two cloth tones and the trim, each as [dark, mid, hi]. NPCPortraitGenerator builds its
## portrait palettes from this, so the dialogue portrait and the sprite can never disagree
## on skin, hair or clothes. Reads look["gender"], ["skin_index"], ["hair_index"], ["outfit_index"], and
## ["job"]: a worker's job colours replace the outfit's, as on the sprite (_hm_job_palette;
## "armor" is set for a soldier). [param era_idx] is the real era (0..6), not the clamped one.
func get_appearance_colors(look: Dictionary, era_idx: int, chief: bool = false) -> Dictionary:
	var pal: Dictionary = _hm_palette(look, clampi(era_idx, 0, 3), _hm_is_female(look), chief)
	pal["job"] = str(look.get("job", ""))
	pal["era_real"] = era_idx
	if pal["job"] != "":
		_hm_job_palette(pal)
	var out: Dictionary = {
		"skin": pal["skin"], "hair": pal["hair"],
		"cloth": pal["cloth"], "cloth2": pal["cloth2"], "trim": pal["trim"],
		"ears": pal["ears"]
	}
	if pal.has("armor"):
		out["armor"] = pal["armor"]
	if era_idx >= 7:
		# the later eras' clothes, as the sprite wears them
		pal["female"] = _hm_is_female(look)
		pal["chief"] = chief
		pal["era_style"] = era_idx
		_hm_era_palette(pal, look)
		out["cloth"] = pal["cloth"]
		out["cloth2"] = pal["cloth2"]
		out["trim"] = pal["trim"]
		out["garment"] = pal["garment"]
		out["zv"] = pal["zv"]
		for k in ["pants", "skirt", "sleeve_mat"]:
			if pal.has(k):
				out[k] = pal[k]
	return out

## Builds the full color set (skin, hair, cloth, trim, each as dark/mid/hi materials) for an
## appearance, era and gender. Reads the race from Rulesets.race_of (Rulesets.gd, races.json).
func _hm_palette(look: Dictionary, era: int, female: bool, chief: bool) -> Dictionary:
	# Skin, hair and outfit colours come from the character's race (races.json).
	var race: Dictionary = Rulesets.race_of(look)
	var skins: Array = race["skin"]
	var hairs: Array = race["hair"]
	var outfits: Array = race["outfits"]
	var s_idx: int = clampi(int(look.get("skin_index", 1)), 0, skins.size() - 1)
	var h_idx: int = clampi(int(look.get("hair_index", 0)), 0, hairs.size() - 1)
	var b_idx: int = clampi(int(look.get("outfit_index", 0)), 0, outfits.size() - 1)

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
	pal["outfit"] = b_idx
	pal["ears"] = str(race["ears"])
	return pal

# ==============================================================================
# BODY PARTS AND CLOTHING
# ==============================================================================
## Draws the neck (with a jaw shadow at portrait scale).
func _hm_neck(img: Image, c: Dictionary) -> void:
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
		_hm_collarbone(img, c)
	if era == 0 and not female and pc > 0.3:
		for sd in [-1.0, 1.0]:
			var pp: Vector2 = _hm_proj(float(sd) * 2.5, 23.8 + bob, 2.6, cx + lean * 0.8, pc, ps)
			_hm_ellipse(img, pp, 2.5, 2.0, skin, 0.0, 0.25)
		for i in range(3):
			var ay: float = 27.0 + float(i) * 1.8 + bob
			var a1: Vector2 = _hm_proj(-1.3, ay, 2.8, cx + lean * 0.4, pc, ps)
			var a2: Vector2 = _hm_proj(1.3, ay, 2.8, cx + lean * 0.4, pc, ps)
			_hm_capsule(img, a1, a2, 0.22, 0.22, _hm_flat(skin[0]))
	# -> _hm_clothing: clothes over the torso
	_hm_clothing(img, c)
	if _detail and pc > 0.3:
		# jaw shadow cast on the neck (the face, drawn later, covers its top half)
		_hm_tint(img, Vector2(float(c["cxh"]) + 0.3, float(c["yh"]) + 6.6), 2.3, 1.2, skin[0], HM_AO_NECK)

## Draws the clothes by era, gender and race outfit: tunic, dress, straps, trim and robes.
func _hm_clothing(img: Image, c: Dictionary) -> void:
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
	var b_idx: int = c["outfit"]
	var walk: float = c["walk"]
	var sway: float = -ps * 1.0 * walk + pc * 0.6 * float(c["sa"]) * walk
	var base_o: Dictionary = {"lean": lean, "sway": sway, "fold_amp": 0.10, "fold_freq": 2.6, "tex": 0.05, "ao": 0.10}
	# Renaissance and later eras have clothes of their own
	if int(c.get("era_style", 0)) > 0:
		_hm_era_clothing(img, c)
		return

	# Era 0: fur or pelt wrap (male skirt and shoulder sash, female strapped dress with bone necklace)
	if era == 0:
		var fur_hi: Array[Color] = _hm_mat(cloth[1], cloth[2], cloth[2].lightened(0.25))
		var stripe: bool = b_idx == 1
		if not female:
			var keys0: Array = _hm_keys_skirt(body, bob, 41.8, 1.0, 0.8, 0.5, gait)
			_hm_lathe(img, keys0, cx, psi, cloth, _hm_merge(base_o, {"clip0": 32.4 + bob, "jag": 1.9, "tex": 0.22, "fold_amp": 0.06}))
			if b_idx != 3:
				_hm_spots(img, _hm_proj(0.0, 34.5 + bob, 1.6, cx, pc, ps), _hm_proj(0.0, 40.0 + bob, 1.8, cx + sway * 0.6, pc, ps), 6.0, 5, cloth[0], 31, stripe)
			_hm_lathe(img, keys0, cx, psi, rope, _hm_merge(base_o, {"clip0": 32.4 + bob, "clip1": 33.8 + bob, "w_add": 0.12, "fold_amp": 0.0, "tex": 0.1}))
			var pa: Vector2 = _hm_proj(sh_hw * 0.60, 20.8 + bob, 0.6, cx + lean, pc, ps)
			var pb: Vector2 = _hm_proj(-sh_hw * 0.40, 32.6 + bob, 1.6, cx, pc, ps)
			_hm_capsule(img, pa, pb, 2.0, 2.5, cloth, 0.1)
			if b_idx != 3:
				_hm_spots(img, pa, pb, 2.2, 5, cloth[0], 17, stripe)
			for i in range(5):
				var tt: float = float(i) / 4.0
				var pp: Vector2 = pa.lerp(pb, tt)
				var perp: Vector2 = Vector2(-(pb - pa).y, (pb - pa).x).normalized()
				_hm_ellipse(img, pp + perp * 2.1, 0.9, 0.7, fur_hi, 0.0, 0.1)
		else:
			var keys0f: Array = _hm_keys_skirt(body, bob, 41.0, 1.6, 1.3, 0.5, gait)
			var s1: Vector2 = _hm_proj(sh_hw * 0.55, 20.8 + bob, 0.0, cx + lean, pc, ps)
			var s2: Vector2 = _hm_proj(1.8, 23.8 + bob, 1.4, cx + lean * 0.8, pc, ps)
			if _detail:
				# portrait: the strap tucks under the dress top instead of ending in a round blob on the chest
				_hm_capsule(img, s1, s2, 1.3, 1.3, cloth)
			_hm_lathe(img, keys0f, cx, psi, cloth, _hm_merge(base_o, {"clip0": 22.9 + bob, "jag": 2.0, "tex": 0.22, "fold_amp": 0.07}))
			_hm_lathe(img, keys0f, cx, psi, fur_hi, _hm_merge(base_o, {"clip0": 22.9 + bob, "clip1": 24.4 + bob, "w_add": 0.15, "fold_amp": 0.0, "tex": 0.2}))
			if b_idx != 3:
				_hm_spots(img, _hm_proj(0.0, 27.0 + bob, 3.0, cx + lean * 0.3, pc, ps), _hm_proj(0.0, 39.0 + bob, 3.0, cx + sway * 0.6, pc, ps), 7.0, 6, cloth[0], 41, stripe)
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
		var job: String = c.get("job", "")
		if job == "merchant" or job == "scholar":
			# a robe to the ankles
			hem = 55.5
			fh = 4.0 if not female else 5.0
			fd = 3.2 if not female else 3.8
		elif job == "soldier":
			hem = 44.0
			fh = 1.2
			fd = 1.0
		# Build and draw the garment body (the female era 3 dress gets a second tone on top)
		var keys: Array = _hm_keys_skirt(body, bob, hem, fh, fd, 0.55, gait)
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
		if era == 3 and not female and job == "":
			for sd in [-1.0, 1.0]:
				var mp: Vector2 = _hm_proj(float(sd) * sh_hw * 0.85, 21.0 + bob, 0.0, cx + lean, pc, ps)
				_hm_ellipse(img, mp, 3.3, 2.3, leather, 0.0, 0.1)
		# -> job clothes drawn over the garment
		_hm_job_body(img, c, keys, base_o)

## Work clothes (look["job"]): the colours of each job's outfit, from the Axial age on.
func _hm_job_palette(c: Dictionary) -> void:
	var job: String = c["job"]
	var late: bool = int(c["era_real"]) >= 6
	match job:
		"soldier":
			c["cloth"] = _hm_mat(Color("#4a1020"), Color("#8f1f2c"), Color("#cc4a3e"))
			c["trim"] = _hm_mat(Color("#6b3d12"), Color("#c48a2c"), Color("#f4d06b"))
			c["armor"] = _hm_mat(Color("#2f3442"), Color("#7c8798"), Color("#d6dee8")) if late else _hm_mat(Color("#5a3212"), Color("#b5782c"), Color("#f2c66a"))
			c["sleeve"] = 0.3
		"merchant":
			c["cloth"] = _hm_mat(Color("#103634"), Color("#1d6a64"), Color("#4fb0a0"))
			c["cloth2"] = _hm_mat(Color("#6b2c10"), Color("#c2621f"), Color("#f2a24a"))
			c["trim"] = _hm_mat(Color("#7a5214"), Color("#d6a330"), Color("#fbe27a"))
			c["sleeve"] = 1.0
		"scholar":
			if late:
				c["cloth"] = _hm_mat(Color("#131838"), Color("#263568"), Color("#4c66a8"))
				c["trim"] = _hm_mat(Color("#5a1020"), Color("#a52a34"), Color("#e06a5a"))
			else:
				c["cloth"] = _hm_mat(Color("#8a7d68"), Color("#d9ccb0"), Color("#fbf4e0"))
				c["trim"] = _hm_mat(Color("#1d2f6a"), Color("#3557a8"), Color("#7aa0e0"))
			c["sleeve"] = 1.0
		"sculptor":
			c["cloth"] = _hm_mat(Color("#4a3a2c"), Color("#8a7254"), Color("#bea07a"))
			c["cloth2"] = _hm_mat(Color("#6a6460"), Color("#a8a29c"), Color("#dedad2"))
			c["sleeve"] = 0.35


## Work clothes over the body: a soldier's cuirass and leather strips, a merchant's sash and
## purse, a scholar's stole, a sculptor's leather apron.
func _hm_job_body(img: Image, c: Dictionary, keys: Array, base_o: Dictionary) -> void:
	# Read the job and colors from the context
	var job: String = c.get("job", "")
	var bob: float = c["bob"]
	var psi: float = c["psi"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var cx: float = c["cx"]
	var lean: float = c["lean"]
	var leather: Array[Color] = c["leather"]
	var trim: Array[Color] = c["trim"]
	# One outfit per job: soldier, merchant, scholar, sculptor
	match job:
		"soldier":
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
		"merchant":
			var sash: Array[Color] = c["cloth2"]
			_hm_lathe(img, keys, cx, psi, sash, _hm_merge(base_o, {"clip0": 28.2 + bob, "clip1": 31.8 + bob, "w_add": 0.22, "fold_amp": 0.04, "tex": 0.06}))
			var side: float = 1.0 if ps >= 0.0 else -1.0
			var pp: Vector2 = _hm_proj(side * 5.4, 33.6 + bob, 1.6, cx + lean * 0.4, pc, ps)
			_hm_ellipse(img, pp, 1.9, 2.3, leather, 0.0, 0.1)
			_hm_ellipse(img, pp + Vector2(0.0, -1.6), 1.4, 0.6, trim)
		"scholar":
			if pc > -0.1:
				for sd in [-1.0, 1.0]:
					var a2: Vector2 = _hm_proj(sd * 2.6, 20.6 + bob, 2.4, cx + lean, pc, ps)
					var b2: Vector2 = _hm_proj(sd * 2.8, 47.0 + bob, 4.2, cx, pc, ps)
					_hm_capsule(img, a2, b2, 0.75, 0.85, trim)
		"sculptor":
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
func _hm_hat(img: Image, c: Dictionary) -> void:
	# Head center and the cap anchor point for this direction
	var job: String = c["job"]
	var cxh: float = c["cxh"]
	var yh: float = c["yh"]
	var ps: float = c["ps"]
	var pc: float = c["pc"]
	var cap := Vector2(cxh - ps * 1.2, yh - 1.6)
	# From the Industrial age on only a soldier or policeman wears a cap: a peaked cap
	if int(c.get("era_style", 0)) >= 8:
		if job == "soldier":
			var capm: Array[Color] = c["cloth"]
			var clip_z: float = (yh - 1.6) if pc > -0.15 else 9999.0
			_hm_ellipse(img, cap + Vector2(0.0, -2.2), 5.6, 3.4, capm, 0.0, 0.1, clip_z)
			_hm_ellipse(img, cap + Vector2(0.0, -1.4), 5.7, 0.8, c["trim"])
			if pc > 0.1:
				_hm_ellipse(img, cap + Vector2(0.0, -0.2), 4.4, 1.0, _hm_mat(Color("#0e0e12"), Color("#1c1c22"), Color("#4a4a56")))
		return
	# One headwear per job
	match job:
		"soldier":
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
		"merchant":
			var tur: Array[Color] = c["cloth2"]
			_hm_ellipse(img, cap + Vector2(0.0, -2.0), 5.9, 4.2, tur, 0.0, 0.1)
			for i in range(3):
				_hm_ellipse(img, cap + Vector2(0.0, -3.6 + float(i) * 1.5), 5.4 - float(i) * 0.3, 0.35, _hm_flat(tur[0]))
			if pc > 0.2:
				_hm_ellipse(img, cap + Vector2(0.0, -1.0), 0.9, 0.9, c["trim"])
		"scholar":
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
		"sculptor":
			var cl: Array[Color] = c["cloth2"]
			var clip2: float = (yh - 1.2) if pc > -0.15 else 9999.0
			_hm_ellipse(img, cap + Vector2(0.0, -0.4), 5.5, 5.4, cl, 0.0, 0.12, clip2)
			_hm_ellipse(img, cap + Vector2(-ps * 4.8, 1.4), 1.3, 1.1, cl)


## Draws the chief's cape behind the body (Axial age and later).
func _hm_robe(img: Image, c: Dictionary) -> void:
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
func _hm_draw_leg(img: Image, lg: Dictionary, c: Dictionary) -> void:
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
	var lr: Array = HM_LEG_R[1 if female else 0]
	var r_th: float = lr[0]
	var r_kn: float = lr[1]
	var r_ca: float = lr[2]
	var r_an: float = lr[3]
	var mid: Vector2 = knee.lerp(ankle, 0.30)
	# Renaissance and later: trousers or hose (or bare legs under a skirt) and shoes
	var era_style: int = int(c.get("era_style", 0))
	if era_style > 0:
		var pm: Array[Color] = c["pants"] if c.has("pants") else skin
		var add: float = 0.35 if c.has("pants") else 0.0
		_hm_capsule(img, hip, knee, r_th + add, r_kn + add, pm, 0.12)
		_hm_capsule(img, knee, mid, r_kn + add, r_ca + add, pm)
		_hm_capsule(img, mid, ankle, r_ca + add, r_an + add + 0.1, pm)
		var shoe: Array[Color] = c["shoe"]
		if era_style == 7 and not female:
			# short boots folded down at the top
			var top7: Vector2 = ankle.lerp(knee, 0.3)
			_hm_capsule(img, ankle, top7, r_an + 0.8, r_ca + 0.6, shoe)
			_hm_ellipse(img, top7, r_ca + 0.8, 0.8, shoe)
		_hm_capsule(img, heel, toe, 1.7, 1.3, shoe)
		_hm_ellipse(img, ankle + Vector2(0.0, 0.5), r_an + add + 0.45, 0.9, shoe)
		if era_style >= 11 and not c.has("garment") or (era_style >= 11 and str(c.get("garment", "")) in ["tshirt", "hoodie"]):
			# sneakers: a pale sole under a white upper
			_hm_capsule(img, heel + Vector2(0.0, 0.9), toe + Vector2(0.0, 0.9), 0.55, 0.5, _hm_flat(Color("#b8b4aa")))
		return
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
func _hm_draw_arm(img: Image, am: Dictionary, c: Dictionary) -> void:
	var era: int = c["era"]
	var female: bool = c["female"]
	var skin: Array[Color] = c["skin"]
	var cloth: Array[Color] = c.get("sleeve_mat", c["cloth"])
	var trim: Array[Color] = c["trim"]
	var sleeve: float = c["sleeve"]
	var el: Vector2 = am["el"]
	var ha: Vector2 = am["ha"]
	var sh: Vector2 = am["sh"]
	if _detail:
		sh += Vector2(0.0, HM_SHOULDER_DROP)
	var ar: Array = HM_ARM_R[1 if female else 0]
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
	if era >= 2 and sleeve < 0.95 and int(c.get("era_style", 0)) == 0:
		var wp: Vector2 = el.lerp(ha, 0.88)
		_hm_ellipse(img, wp, r2 * 0.85 + 0.4, 0.55, trim, atan2(fdir.y, fdir.x) + PI * 0.5)

# ==============================================================================
# CLOTHES OF THE LATER ERAS (Renaissance 7 .. Contemporary 11)
# ==============================================================================
## Mid tones of the later-era clothes, picked per character by _hm_era_pick.
const HM_ERA_COLORS: Dictionary = {
	"ren_top": ["#7a1f2b", "#1f4f3a", "#2b3f7a", "#6b4a1c", "#4a2a5c", "#8a5a1a"],
	"ren_hose": ["#2a2a30", "#5c1a1a", "#1f2f4a", "#3a3020"],
	"ind_vest": ["#3a3a3a", "#4a3a2a", "#2f3b4a", "#5a4a2a", "#3f2a2a"],
	"ind_pants": ["#4a4038", "#3a3a40", "#5a4a36", "#2e3238"],
	"ind_skirt": ["#3a2f4a", "#4a2a2a", "#2f3a4a", "#3f4a3a", "#5a4630"],
	"imp_coat": ["#1a1f2e", "#2a1a1a", "#1f2a24", "#3a2a1a", "#22222a"],
	"imp_dress": ["#6a1f3a", "#1f3a5a", "#2f5a4a", "#5a3a6a", "#a07a3a", "#7a2a1a"],
	"mod_shirt": ["#dfe6ee", "#c8d8e8", "#e8dcc0", "#b8c8a8", "#e8c8c8"],
	"mod_pants": ["#2f3440", "#4a4a4a", "#5a4a3a", "#3a4a5a", "#6a604c"],
	"mod_dress": ["#c2410c", "#1d4ed8", "#be185d", "#15803d", "#7c3aed", "#0f766e"],
	"con_tee": ["#ef4444", "#f59e0b", "#10b981", "#3b82f6", "#8b5cf6", "#ec4899", "#f1f1ee", "#1f2937", "#fde047", "#64748b"],
	"con_pants": ["#2f4a7a", "#3a5a8a", "#1f1f24", "#b8a070", "#56606e"],
	"con_skirt": ["#1f2937", "#7c2d12", "#be185d", "#334155", "#a16207"]
}

## A [dark, mid, hi] material from one mid tone.
func _hm_mat1(hex: String) -> Array[Color]:
	var m := Color(hex)
	return _hm_mat(_shade_color(m, -0.40), m, _shade_color(m, 0.22))

## Picks one colour of list [param key] for this character; [param salt] keeps the picks of one
## outfit apart so the top and the trousers do not always match.
func _hm_era_pick(c: Dictionary, key: String, salt: int) -> Array[Color]:
	var arr: Array = HM_ERA_COLORS[key]
	return _hm_mat1(str(arr[posmod(int(c["zv"]) * 7 + salt * 13 + salt * salt, arr.size())]))

## Sets the clothes of the later eras on the context [param c] (c["era_style"] 7..11): "cloth" the
## main garment, "cloth2" the second (bodice, shirt under a coat), "pants" (or none: legs bare or
## under a long skirt), "skirt", "shoe", "trim", "sleeve" and "sleeve_mat", and "garment", the
## cut drawn by _hm_era_clothing. A job (c["job"]) wears its own: a police or army uniform for a
## soldier, a suit for the mayor (chief), a school uniform for a student ("student").
func _hm_era_palette(c: Dictionary, look: Dictionary) -> void:
	var z: int = c["era_style"]
	var female: bool = c["female"]
	var v: int = absi(hash([int(look.get("outfit_index", 0)), int(look.get("hair_style", 0)), int(look.get("hair_index", 0)), int(look.get("skin_index", 0))]))
	c["zv"] = v
	var white: Array[Color] = _hm_mat1("#e9e4d6")
	var black_shoe: Array[Color] = _hm_mat(Color("#141218"), Color("#2a2630"), Color("#4a4452"))
	c["shoe"] = c["boot"]
	c.erase("pants")
	c.erase("skirt")
	c.erase("sleeve_mat")
	var job: String = c["job"]
	match z:
		7:
			c["cloth"] = _hm_era_pick(c, "ren_top", 1)
			c["trim"] = _hm_mat1("#d4a640")
			c["cloth2"] = white if not female else _hm_era_pick(c, "ren_top", 4)
			c["sleeve"] = 1.0
			if female:
				c["garment"] = "corset_gown"
			else:
				c["garment"] = "doublet"
				c["pants"] = _hm_era_pick(c, "ren_hose", 2)
		8:
			c["cloth2"] = white
			c["trim"] = _hm_mat1("#8a7a5a")
			c["shoe"] = black_shoe
			if female:
				c["garment"] = "blouse_skirt"
				c["cloth"] = _hm_era_pick(c, "ind_skirt", 1)
				c["sleeve"] = 1.0
				c["sleeve_mat"] = white
			else:
				c["garment"] = "vest"
				c["cloth"] = _hm_era_pick(c, "ind_vest", 1)
				c["pants"] = _hm_era_pick(c, "ind_pants", 2)
				c["sleeve"] = 0.8
				c["sleeve_mat"] = white
		9:
			c["shoe"] = black_shoe
			if female:
				c["garment"] = "long_gown"
				c["cloth"] = _hm_era_pick(c, "imp_dress", 1)
				c["cloth2"] = _hm_mat1("#efe8d8")
				c["trim"] = _hm_mat1("#e8dcc0")
				c["sleeve"] = 1.0
			else:
				c["garment"] = "long_coat"
				c["cloth"] = _hm_era_pick(c, "imp_coat", 1)
				c["cloth2"] = white
				c["pants"] = _hm_mat1(["#2a2a30", "#4a4a50", "#3a3428"][posmod(v, 3)])
				c["trim"] = _hm_mat1("#c9a24a")
				c["sleeve"] = 1.0
		10:
			c["shoe"] = black_shoe
			if female:
				c["garment"] = "knee_dress"
				c["cloth"] = _hm_era_pick(c, "mod_dress", 1)
				c["cloth2"] = c["cloth"]
				c["trim"] = _hm_mat1("#f1ede2")
				c["sleeve"] = 0.4
			else:
				c["garment"] = "shirt"
				c["cloth"] = _hm_era_pick(c, "mod_shirt", 1)
				c["cloth2"] = c["cloth"]
				c["pants"] = _hm_era_pick(c, "mod_pants", 2)
				c["trim"] = _hm_mat1("#3a3a40")
				c["sleeve"] = 1.0 if posmod(v, 3) != 0 else 0.4
		_:
			c["shoe"] = _hm_mat(Color("#9a968c"), Color("#e8e6e0"), Color("#ffffff"))
			c["cloth"] = _hm_era_pick(c, "con_tee", 1)
			c["cloth2"] = c["cloth"]
			c["trim"] = _hm_mat(c["cloth"][0], c["cloth"][0], c["cloth"][1])
			var hoodie: bool = posmod(v, 4) == 0
			c["garment"] = "hoodie" if hoodie else "tshirt"
			c["sleeve"] = 1.0 if hoodie else 0.35
			if female and posmod(v / 4, 2) == 0:
				c["skirt"] = _hm_era_pick(c, "con_skirt", 2)
			else:
				c["pants"] = _hm_era_pick(c, "con_pants", 2)
	# jobs and the chief, from the Industrial age on
	if z >= 8 and job == "soldier":
		c["garment"] = "uniform"
		c["cloth"] = _hm_mat1("#2b3a5a" if z >= 10 else "#3a4a2a")
		c["cloth2"] = c["cloth"]
		c["pants"] = c["cloth"]
		c.erase("skirt")
		c["trim"] = _hm_mat1("#d8b84a")
		c["sleeve"] = 1.0 if z < 11 else 0.45
		c.erase("sleeve_mat")
		c["shoe"] = black_shoe
	elif z >= 10 and job == "student":
		c["garment"] = "school_uniform"
		c["cloth"] = _hm_mat1("#f2f2ee")
		c["cloth2"] = c["cloth"]
		c["trim"] = _hm_mat1("#6b7280")
		c["sleeve"] = 0.4
		c.erase("sleeve_mat")
		c["shoe"] = black_shoe
		if female:
			c.erase("pants")
			c["skirt"] = _hm_mat1("#6b7280")
		else:
			c.erase("skirt")
			c["pants"] = _hm_mat1("#6b7280")
	elif z >= 10 and bool(c["chief"]):
		c["garment"] = "suit"
		c["cloth"] = _hm_mat1(["#1f2433", "#2a2a2e", "#33303a"][posmod(v, 3)])
		c["cloth2"] = white
		c["trim"] = _hm_mat1("#9b1c2c")
		c["sleeve"] = 1.0
		c.erase("sleeve_mat")
		c["shoe"] = black_shoe
		if female:
			c.erase("pants")
			c["skirt"] = c["cloth"]
		else:
			c.erase("skirt")
			c["pants"] = c["cloth"]


## Draws the clothes of the later eras (c["garment"], set by _hm_era_palette) over the bare
## torso: trousers over the hips, then the top (shirt, waistcoat, doublet, coat, T-shirt or
## hoodie) or the dress, a skirt, belts, buttons, collars and ties. Lit like the rest of the rig.
func _hm_era_clothing(img: Image, c: Dictionary) -> void:
	var female: bool = c["female"]
	var psi: float = c["psi"]
	var pc: float = c["pc"]
	var ps: float = c["ps"]
	var cx: float = c["cx"]
	var lean: float = c["lean"]
	var bob: float = c["bob"]
	var gait: float = c["gait"]
	var body: Array = c["body"]
	var skin: Array[Color] = c["skin"]
	var cloth: Array[Color] = c["cloth"]
	var cloth2: Array[Color] = c["cloth2"]
	var trim: Array[Color] = c["trim"]
	var walk: float = c["walk"]
	var sway: float = -ps * 1.0 * walk + pc * 0.6 * float(c["sa"]) * walk
	var base_o: Dictionary = {"lean": lean, "sway": sway, "fold_amp": 0.08, "fold_freq": 2.6, "tex": 0.04, "ao": 0.12}
	var garment: String = c["garment"]
	var nx0: float = cx + lean * 0.35
	# the body's own rows a little padded: a top that ends at or above the hips
	var fit: Array = _hm_keys_skirt(body, bob, 37.0, 0.0, 0.0, 0.45, gait)
	var top_o: Dictionary = _hm_merge(base_o, {"clip0": 18.9 + bob})
	# trousers over the hips (the legs carry them on)
	if c.has("pants"):
		_hm_lathe(img, fit, cx, psi, c["pants"], _hm_merge(base_o, {"clip0": 29.6 + bob, "fold_amp": 0.03}))
	match garment:
		"doublet":
			# a fitted jacket with a short flared skirt (peplum), slashed to show the shirt
			var keys_d: Array = _hm_keys_skirt(body, bob, 38.6, 1.4, 1.0, 0.5, gait)
			_hm_lathe(img, keys_d, cx, psi, cloth, top_o)
			_hm_lathe(img, keys_d, cx, psi, trim, _hm_merge(base_o, {"clip0": 30.0 + bob, "clip1": 31.2 + bob, "w_add": 0.12, "fold_amp": 0.0}))
			if pc > 0.25:
				for i in range(-2, 3):
					var a: Vector2 = _hm_proj(float(i) * 1.6, 22.4 + bob, 3.4 - absf(float(i)) * 0.3, cx + lean * 0.6, pc, ps)
					_hm_capsule(img, a, a + Vector2(0.0, 5.4), 0.3, 0.3, cloth2)
				for k in range(4):
					_hm_ellipse(img, Vector2(nx0, 21.6 + float(k) * 2.2 + bob), 0.45, 0.45, trim)
			_hm_collar(img, c, cloth2, true)
		"corset_gown", "long_gown":
			# a long gown: the skirt full to the ground, a bodice of the second tone (Renaissance)
			# or one colour with a high collar and a bustle behind (Imperial)
			var bustle: float = 1.6 if garment == "long_gown" else 0.0
			var keys_g: Array = _hm_keys_skirt(body, bob, 55.4, 5.2, 3.6 + bustle, 0.55, gait)
			_hm_lathe(img, keys_g, cx, psi, cloth, _hm_merge(top_o, {"hem_wave": 0.6, "hem_ph": ps * 2.0}))
			if garment == "corset_gown":
				_hm_lathe(img, keys_g, cx, psi, cloth2, _hm_merge(base_o, {"clip0": 18.9 + bob, "clip1": 30.6 + bob, "fold_amp": 0.03}))
				_hm_lathe(img, keys_g, cx, psi, trim, _hm_merge(base_o, {"clip0": 30.0 + bob, "clip1": 31.0 + bob, "w_add": 0.1, "fold_amp": 0.0}))
				_hm_lathe(img, keys_g, cx, psi, trim, _hm_merge(base_o, {"clip0": 53.4 + bob, "w_add": 0.1, "fold_amp": 0.02}))
				if pc > -0.1:
					# square neckline with the chemise edge showing
					_hm_ellipse(img, Vector2(nx0, 20.4 + bob), 3.0, 1.6, _hm_mat1("#efe8d8"))
					_hm_ellipse(img, Vector2(nx0, 20.2 + bob), 2.6, 1.3, skin)
			else:
				_hm_lathe(img, keys_g, cx, psi, trim, _hm_merge(base_o, {"clip0": 29.8 + bob, "clip1": 30.8 + bob, "w_add": 0.1, "fold_amp": 0.0}))
				for k in range(3):
					_hm_lathe(img, keys_g, cx, psi, _hm_flat(cloth[0]), _hm_merge(base_o, {"clip0": 42.0 + float(k) * 4.4 + bob, "clip1": 42.5 + float(k) * 4.4 + bob, "w_add": 0.12, "fold_amp": 0.0}))
				if pc > -0.1:
					_hm_ellipse(img, Vector2(nx0, 19.0 + bob), 2.6, 1.6, cloth)
					_hm_ellipse(img, Vector2(nx0, 18.4 + bob), 2.2, 0.7, trim)
		"blouse_skirt":
			# a blouse with a long skirt and an apron over it
			_hm_lathe(img, fit, cx, psi, cloth2, _hm_merge(top_o, {"clip1": 31.0 + bob}))
			var keys_r: Array = _hm_keys_skirt(body, bob, 55.0, 4.4, 3.2, 0.55, gait)
			_hm_lathe(img, keys_r, cx, psi, cloth, _hm_merge(base_o, {"clip0": 29.8 + bob, "hem_wave": 0.6, "hem_ph": ps * 2.0}))
			if pc > 0.1:
				var ap: Array[Color] = _hm_mat1("#d8d0bc")
				var a0: Vector2 = _hm_proj(0.0, 31.0 + bob, 3.6, cx + lean * 0.4, pc, ps)
				var a1: Vector2 = _hm_proj(0.0, 47.0 + bob, 4.6, cx + sway * 0.5, pc, ps)
				_hm_capsule(img, a0, a1, 2.6, 3.6, ap)
			_hm_lathe(img, keys_r, cx, psi, trim, _hm_merge(base_o, {"clip0": 29.6 + bob, "clip1": 30.8 + bob, "w_add": 0.14, "fold_amp": 0.0}))
			_hm_collar(img, c, cloth2, false)
		"vest":
			# shirt with the sleeves rolled, a waistcoat buttoned over it, a belt
			_hm_lathe(img, fit, cx, psi, cloth2, _hm_merge(top_o, {"clip1": 31.6 + bob}))
			_hm_lathe(img, fit, cx, psi, cloth, _hm_merge(base_o, {"clip0": 20.6 + bob, "clip1": 31.8 + bob, "w_add": 0.12}))
			if pc > 0.25:
				_hm_capsule(img, Vector2(nx0, 21.0 + bob), Vector2(nx0, 31.0 + bob), 0.6, 0.6, cloth2)
				for k in range(4):
					_hm_ellipse(img, Vector2(nx0 + 0.9, 23.0 + float(k) * 2.2 + bob), 0.4, 0.4, trim)
			_hm_lathe(img, fit, cx, psi, c["leather"], _hm_merge(base_o, {"clip0": 31.6 + bob, "clip1": 32.6 + bob, "w_add": 0.15, "fold_amp": 0.0}))
			_hm_collar(img, c, cloth2, true)
		"long_coat":
			# a frock coat to the knees, open over the shirt and waistcoat
			var keys_j: Array = _hm_keys_skirt(body, bob, 46.2, 1.8, 1.4, 0.55, gait)
			_hm_lathe(img, keys_j, cx, psi, cloth, top_o)
			if pc > 0.25:
				var o0: Vector2 = Vector2(nx0, 31.0 + bob)
				_hm_capsule(img, o0, Vector2(cx + sway * 0.5 + lean * 0.2, 46.0 + bob), 0.5, 1.6, _hm_flat(cloth[0]))
				_hm_ellipse(img, Vector2(nx0, 23.6 + bob), 1.6, 3.6, cloth2)
				_hm_ellipse(img, Vector2(nx0, 27.0 + bob), 1.4, 2.2, trim)
			_hm_collar(img, c, cloth2, true)
			if bool(c["chief"]):
				_hm_lathe(img, keys_j, cx, psi, _hm_mat1("#9b1c2c"), _hm_merge(base_o, {"clip0": 28.4 + bob, "clip1": 30.6 + bob, "w_add": 0.2, "fold_amp": 0.0}))
		"knee_dress":
			# a dress to the knee with a narrow belt
			var keys_l: Array = _hm_keys_skirt(body, bob, 45.0, 3.0, 2.2, 0.5, gait)
			_hm_lathe(img, keys_l, cx, psi, cloth, _hm_merge(top_o, {"hem_wave": 0.5, "hem_ph": ps * 2.0}))
			_hm_lathe(img, keys_l, cx, psi, trim, _hm_merge(base_o, {"clip0": 29.8 + bob, "clip1": 30.8 + bob, "w_add": 0.12, "fold_amp": 0.0}))
			if pc > -0.1:
				_hm_ellipse(img, Vector2(nx0, 20.2 + bob), 2.4, 1.7, skin)
		"shirt", "school_uniform", "uniform":
			# a shirt tucked into trousers or a skirt, collar and buttons; a uniform adds pockets
			# and shoulder boards; the school uniform a grey tie
			var tuck: float = 31.8
			_hm_lathe(img, fit, cx, psi, cloth, _hm_merge(top_o, {"clip1": tuck + bob}))
			if c.has("skirt"):
				_hm_short_skirt(img, c, 44.0)
			_hm_lathe(img, fit, cx, psi, c["leather"] if garment != "uniform" else _hm_mat1("#1a1a1e"), _hm_merge(base_o, {"clip0": tuck - 0.4 + bob, "clip1": tuck + 0.7 + bob, "w_add": 0.15, "fold_amp": 0.0}))
			if pc > 0.25:
				_hm_capsule(img, Vector2(nx0, 21.4 + bob), Vector2(nx0, tuck - 0.6 + bob), 0.25, 0.25, _hm_flat(cloth[0]))
				for k in range(3):
					_hm_ellipse(img, Vector2(nx0 + 0.6, 23.4 + float(k) * 2.6 + bob), 0.35, 0.35, _hm_flat(cloth[0]))
				if garment == "uniform":
					for sd in [-1.0, 1.0]:
						_hm_ellipse(img, Vector2(nx0 + sd * 2.6, 24.6 + bob), 1.3, 1.0, _hm_flat(cloth[0]))
					_hm_ellipse(img, Vector2(nx0 - 2.6, 23.2 + bob), 0.6, 0.6, trim)
				elif garment == "school_uniform":
					_hm_capsule(img, Vector2(nx0, 21.0 + bob), Vector2(nx0 + 0.2, 27.6 + bob), 0.55, 0.85, trim)
					_hm_ellipse(img, Vector2(nx0 - 2.8, 24.4 + bob), 0.9, 0.5, _hm_mat1("#c8a040"))
			if garment == "uniform":
				for sd in [-1.0, 1.0]:
					var bp: Vector2 = _hm_proj(sd * float(c["sh_hw"]) * 0.8, 20.8 + bob, 0.0, cx + lean, pc, ps)
					_hm_ellipse(img, bp, 1.8, 0.8, trim)
			_hm_collar(img, c, cloth, true)
		"suit":
			# a suit: jacket to the hips over a white shirt and a tie
			if c.has("skirt"):
				_hm_short_skirt(img, c, 45.0)
			var keys_s: Array = _hm_keys_skirt(body, bob, 38.2, 0.6, 0.5, 0.55, gait)
			_hm_lathe(img, keys_s, cx, psi, cloth, top_o)
			if pc > 0.25:
				_hm_tri(img, Vector2(nx0 - 2.0, 19.6 + bob), Vector2(nx0 + 2.0, 19.6 + bob), Vector2(nx0, 27.6 + bob), cloth2)
				_hm_capsule(img, Vector2(nx0, 20.6 + bob), Vector2(nx0, 27.0 + bob), 0.45, 0.75, trim)
				_hm_ellipse(img, Vector2(nx0 + 0.8, 29.4 + bob), 0.4, 0.4, _hm_flat(cloth[2]))
				_hm_ellipse(img, Vector2(nx0 + 0.8, 32.0 + bob), 0.4, 0.4, _hm_flat(cloth[2]))
			_hm_collar(img, c, cloth2, true)
		"tshirt", "hoodie":
			# a T-shirt (crew neck) or a hoodie (hood behind the neck, drawstrings, pocket)
			var hem_t: float = 34.6 if garment == "tshirt" else 35.6
			_hm_lathe(img, fit, cx, psi, cloth, _hm_merge(top_o, {"clip1": hem_t + bob}))
			_hm_lathe(img, fit, cx, psi, _hm_flat(cloth[0]), _hm_merge(base_o, {"clip0": hem_t - 0.8 + bob, "clip1": hem_t + bob, "w_add": 0.05, "fold_amp": 0.0}))
			if c.has("skirt"):
				_hm_short_skirt(img, c, 42.0, hem_t)
			if pc > -0.1:
				if garment == "hoodie":
					_hm_ellipse(img, Vector2(nx0, 19.6 + bob), 3.6, 1.8, _hm_flat(cloth[0]))
					_hm_ellipse(img, Vector2(nx0, 20.0 + bob), 2.2, 1.3, skin)
					if pc > 0.3:
						for sd in [-1.0, 1.0]:
							_hm_capsule(img, Vector2(nx0 + sd * 1.2, 21.0 + bob), Vector2(nx0 + sd * 1.3, 25.0 + bob), 0.2, 0.2, _hm_flat(Color("#f1f1ee")))
						_hm_ellipse(img, Vector2(nx0, 31.6 + bob), 3.4, 1.4, _hm_flat(cloth[0]))
				else:
					_hm_ellipse(img, Vector2(nx0, 20.0 + bob), 2.6, 1.7, _hm_flat(cloth[0]))
					_hm_ellipse(img, Vector2(nx0, 20.0 + bob), 2.1, 1.3, skin)
					# a print on the chest
					if pc > 0.4 and posmod(int(c["zv"]), 3) == 1:
						_hm_ellipse(img, Vector2(nx0 + 0.2, 25.2 + bob), 1.6, 1.3, _hm_flat(cloth[2].lightened(0.25)))
			elif garment == "hoodie":
				_hm_ellipse(img, Vector2(cx + lean * 0.35, 19.6 + bob), 4.0, 2.8, cloth, 0.0, 0.1)


## A skirt from the waist to [param hem] in c["skirt"], over the top's hem when [param top_hem] is given.
func _hm_short_skirt(img: Image, c: Dictionary, hem: float, top_hem: float = 30.0) -> void:
	var bob: float = c["bob"]
	var keys: Array = _hm_keys_skirt(c["body"], bob, hem, 2.6, 2.0, 0.5, c["gait"])
	var o: Dictionary = {"lean": c["lean"], "clip0": minf(top_hem, 31.0) - 0.6 + bob, "fold_amp": 0.14, "fold_freq": 5.0, "tex": 0.03, "ao": 0.12, "hem_wave": 0.3, "hem_ph": float(c["ps"]) * 2.0}
	_hm_lathe(img, keys, c["cx"], c["psi"], c["skirt"], o)


## A shirt collar ([param mat]) round the neck: two points when [param pointed], else a round edge.
func _hm_collar(img: Image, c: Dictionary, mat: Array[Color], pointed: bool) -> void:
	var pc: float = c["pc"]
	if pc <= -0.1:
		return
	var bob: float = c["bob"]
	var nx0: float = float(c["cx"]) + float(c["lean"]) * 0.35
	_hm_ellipse(img, Vector2(nx0, 20.0 + bob), 2.3, 1.4, c["skin"])
	if pointed and pc > 0.2:
		for sd in [-1.0, 1.0]:
			_hm_tri(img, Vector2(nx0 + sd * 0.4, 19.0 + bob), Vector2(nx0 + sd * 3.0, 19.4 + bob), Vector2(nx0 + sd * 1.0, 21.8 + bob), mat)
	else:
		_hm_ellipse(img, Vector2(nx0, 19.3 + bob), 2.8, 0.7, mat)


## A filled triangle in material [param mat] (lit flat with its mid tone, a dark lower edge).
func _hm_tri(img: Image, a: Vector2, b: Vector2, d: Vector2, mat: Array[Color]) -> void:
	var lo := Vector2(minf(a.x, minf(b.x, d.x)), minf(a.y, minf(b.y, d.y)))
	var hi := Vector2(maxf(a.x, maxf(b.x, d.x)), maxf(a.y, maxf(b.y, d.y)))
	var s: float = float(_ss * _sk)
	var poly := PackedVector2Array([(a - Vector2(_ox, _oy)) * s, (b - Vector2(_ox, _oy)) * s, (d - Vector2(_ox, _oy)) * s])
	for py in range(int((lo.y - _oy) * s), int((hi.y - _oy) * s) + 1):
		for px in range(int((lo.x - _ox) * s), int((hi.x - _ox) * s) + 1):
			if px < 0 or py < 0 or px >= img.get_width() or py >= img.get_height():
				continue
			if Geometry2D.is_point_in_polygon(Vector2(px, py), poly):
				var t: float = (float(py) / s + _oy - lo.y) / maxf(hi.y - lo.y, 0.1)
				img.set_pixel(px, py, mat[1] if t < 0.7 else mat[0])

# ==============================================================================
# HELD ITEMS: item in a character's hand, drawn by _hm_render via _hm_draw_item(held).
#   held = "<kind>:<material>", kinds: axe pickaxe spear club sword bow stick (plus job tools).
# ==============================================================================
## Direction vector of a held item in rig space, projected with yaw [param pc], [param ps]; used to
## aim tools and weapons.
func _hm_dir(x: float, y: float, z: float, pc: float, ps: float) -> Vector2:
	return Vector2(x * pc + z * ps, y + (z * pc - x * ps) * 0.22)

## Returns the 3-tone material of an item for [param material] (stone, obsidian, bronze, iron, wood,
## ...).
func _hm_item_mat(material: String) -> Dictionary:
	var shaft: Array[Color] = _hm_mat(Color("#3b2210"), Color("#6b4423"), Color("#9a6a3c"))
	var head: Array[Color] = shaft
	match material:
		"stone":
			head = _hm_mat(Color("#4b5560"), Color("#7b8794"), Color("#b4c0cd"))
		"obsidian":
			# black glass with a cold blue-violet sheen
			head = _hm_mat(Color("#0e0c16"), Color("#2a2540"), Color("#8a8ae6"))
		"bronze":
			head = _hm_mat(Color("#7a3e12"), Color("#c47a2c"), Color("#f4c26b"))
		"iron":
			head = _hm_mat(Color("#3f4650"), Color("#8b96a3"), Color("#dfe6ee"))
	return {"shaft": shaft, "head": head}

## Draws the item [param held] ("<kind>:<material>", e.g. "axe:stone") in the hand of arm [param am]; [param acting] is true while the character is mid-action (swing pose).
func _hm_draw_item(img: Image, held: String, am: Dictionary, c: Dictionary, acting: bool) -> void:
	if held == "":
		return
	var parts: PackedStringArray = held.split(":")
	# Parse "<kind>:<material>" and pick the item material
	var kind: String = parts[0]
	var material: String = parts[1] if parts.size() > 1 else "wood"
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
	if acting:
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
