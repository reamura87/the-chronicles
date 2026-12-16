extends PixelArtHmClothes
class_name PixelArtHumanoid
## Render akhir humanoid dan API publiknya: draw_player (chief), draw_npc (penduduk),
## draw_portrait (potret menu/dialog), cache tekstur, dan _hm_render yang menyusun semua
## bagian (jubah, rambut, lengan, kaki, leher, badan, item, wajah, topi) lalu mengecilkan
## hasil supersampling, memberi outline dan bayangan tanah.
## Ubah di sini: urutan gambar (apa di depan apa), ukuran/skala sprite, alur render.
## Detail tiap bagian ada di pa_hm_rig.gd, pa_hm_face.gd, pa_hm_clothes.gd.

# ==============================================================================
# PUBLIC API of the humanoid renderer
# ==============================================================================
## held = "<kind>:<material>" item drawn in the chief's hand ("" = empty hands).
func draw_player(dir_name: String, phase: int, is_acting: bool, era_idx: int, look: Dictionary, held: String = "") -> ImageTexture:
	return _hm_make(dir_name, phase, -1.0, is_acting, era_idx, look, _hm_is_female(look), true, WORLD_SCALE, Rect2i(0, 0, KW, KH), held)

## Same as draw_player but for a villager (no chief cape); the tool in the hand comes from
## look["job"] through HM_JOB_TOOL. Called by VillagerNPC.gd.
func draw_npc(dir_name: String, phase: int, is_acting: bool, era_idx: int, look: Dictionary) -> ImageTexture:
	var tool: String = str(HM_JOB_TOOL.get(str(look.get("job", "")), "")) if era_idx < 8 else ""
	return _hm_make(dir_name, phase, -1.0, is_acting, era_idx, look, _hm_is_female(look), false, WORLD_SCALE, Rect2i(0, 0, KW, KH), tool)

## What a worker carries, by job (look["job"]): "<kind>:<material>" for _hm_draw_item.
const HM_JOB_TOOL: Dictionary = {"soldier": "spear:iron", "scholar": "scroll", "sculptor": "mallet:wood"}

## Head-and-shoulders portrait for the character menu and dialogue.
## [param scale] 6 gives 144x180 px; face detail (iris, lid, nose, lips, cheekbones) appears from scale 3 up.
## expression = a key of HM_EXPRESSIONS ("neutral", "happy", "doubtful", "proud"); unknown keys draw "neutral".
##
## The close-up is the painted portrait (CharacterComposer, the same recipe as the dialogue
## portrait) at the old frame size: scale 6 -> 144x180. The pixel rig enlarged to this size
## read as a malformed model, so it is no longer used for close-ups; [param dir_name] is kept for
## callers and ignored (the painted portrait faces the viewer).
func draw_portrait(look: Dictionary, era_idx: int = 0, dir_name: String = "diag_down", scale: int = 6, chief: bool = true, expression: String = "neutral") -> ImageTexture:
	var key: String = "portrait2|%d|%s|%d|%d|%s|%s" % [Rulesets.stamp, str(look.hash()), era_idx, scale, str(chief), expression]
	if _cache.has(key):
		return _cache[key]
	# -> character_composer.gd paints the portrait; the pixel rig is only the fallback
	var img: Image = CharacterComposer.new().render(look, era_idx, expression if HM_EXPRESSIONS.has(expression) else "neutral", chief, self, float(scale) * float(KW / 2) / CharacterComposer.CANVAS_W)
	if img == null:
		return _hm_make(dir_name, 0, -1.0, false, era_idx, look, _hm_is_female(look), chief, scale, Rect2i(12, 0, 24, 30), "", expression)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

## Cache wrapper around _hm_render: builds the cache key from every argument, renders the figure with
## the pose from _hm_pose when it is not cached yet, and returns the texture.
func _hm_make(dir_name: String, phase: int, phi: float, acting: bool, era: int, look: Dictionary, female: bool, chief: bool, scale: int, crop: Rect2i, held: String = "", expression: String = "neutral") -> ImageTexture:
	# Rulesets.stamp: the same look is drawn in other colours under another ruleset
	var key: String = "hm4|%d|%s|%d|%.3f|%s|%d|%s|%s|%s|%d|%s|%s|%s" % [Rulesets.stamp, dir_name, phase, phi, str(acting), era, str(look.hash()), str(female), str(chief), scale, str(crop), held, expression]
	if _cache.has(key):
		return _cache[key]
	# Not cached yet: pose for this frame, then draw and downsample
	var tex: ImageTexture = _hm_render(dir_name, _hm_pose(phase, phi, acting), era, look, female, chief, scale, crop, held, expression)
	_cache[key] = tex
	return tex

# ==============================================================================
# MAIN RENDER
# ==============================================================================
## Renders one humanoid frame at output scale [param scale] and crop [param crop] (48x64 units).
## Order: cape, back hair, far arm, legs, neck, torso, near arm, held item, face, front hair,
## headwear; then downsample, outline and ground shadow. Returns the ImageTexture.
func _hm_render(dir_name: String, pose: Dictionary, era_in: int, look: Dictionary, female: bool, chief: bool, scale: int, crop: Rect2i, held: String = "", expression: String = "neutral") -> ImageTexture:
	var era: int = clampi(era_in, 0, 3)
	_sk = maxi(1, scale)
	_ss = SS_DEFAULT
	_detail = _sk >= 3
	_ox = float(crop.position.x)
	_oy = float(crop.position.y)
	var full: bool = (crop.size == Vector2i(KW, KH))
	var ow: int = crop.size.x * _sk
	var oh: int = crop.size.y * _sk
	var img: Image = Image.create_empty(ow * _ss, oh * _ss, false, Image.FORMAT_RGBA8)

	# Body yaw for this direction; cos/sin project the 3D rig onto the sprite
	var psi: float = _hm_psi(dir_name)
	var pc: float = cos(psi)
	var ps: float = sin(psi)
	var cx: float = 24.0
	var walk: float = float(pose["walk"])
	var bob: float = float(pose["bob"])
	var sa: float = float(pose["sa"])
	var sb: float = float(pose["sb"])
	var acting: bool = bool(pose["acting"])

	# Body proportions, lean and gait for this gender, direction and pose
	var sh_hw: float = 5.7 if female else 7.0
	var leg_x: float = 2.8 if female else 2.6
	var lean: float = ps * 0.7 * walk + pc * 0.35 * sa * walk
	var hair_style: int = int(look.get("hair_style", 0)) % HM_HAIR_STYLES
	var gait: float = absf(sa) * walk
	var features: int = clampi(int(look.get("features", 0)), 0, 5)
	# Face group (features) and hair texture, -> _hm_feature_params
	var gf: Dictionary = _hm_feature_params(features)
	var hair_texture: int = clampi(int(look.get("hair_texture", int(gf["hair_tex"]))), 0, 3)
	_hair_wave = [0.0, 0.5, 0.9, 1.1][hair_texture]

	# Colors for this appearance and era, -> _hm_palette
	var pal: Dictionary = _hm_palette(look, era, female, chief)
	# Context dictionary c: everything the part drawers (_hm_torso, _hm_face, ...) share
	var c: Dictionary = {
		"era": era, "female": female, "chief": chief, "hair_style": hair_style,
		"psi": psi, "pc": pc, "ps": ps, "cx": cx, "lean": lean, "bob": bob,
		"walk": walk, "sa": sa, "sb": sb, "gait": gait, "sh_hw": sh_hw,
		"body": _hm_keys_body(female, bob), "cxh": cx + lean, "yh": 11.0 + bob,
		"face_shape": clampi(int(look.get("face_shape", 0)), 0, 3), "features": features, "hair_texture": hair_texture, "expr": expression,
		"sway_hair": -ps * 1.2 * walk + pc * 0.5 * sa * walk,
		"sleeve": ([0.0, 0.45, 0.8, 1.0][era] if female else [0.0, 0.55, 0.6, 1.0][era])
	}
	for k in pal.keys():
		c[k] = pal[k]
	c["era_real"] = era_in
	# a hair style the player painted (empty when the look has none), see sim/hair/custom_hair.gd
	c["custom_hair"] = _hm_custom_doc(look)
	c["job"] = str(look.get("job", ""))
	if c["job"] != "":
		_hm_job_palette(c)
	# Renaissance and later: clothes of their own (_hm_era_palette, _hm_era_clothing)
	c["era_style"] = era_in if era_in >= 7 else 0
	if int(c["era_style"]) > 0:
		_hm_era_palette(c, look)

	# Legs and arms solved with IK for this pose
	var legs: Array = [
		_hm_legs(-leg_x, sa, float(pose["la"]), bob, cx, pc, ps),
		_hm_legs(leg_x, sb, float(pose["lb"]), bob, cx, pc, ps)
	]
	var main_is_a: bool = ps > 0.3
	var mode_a: int = 0
	var mode_b: int = 0
	if acting:
		mode_a = 1 if main_is_a else 2
		mode_b = 2 if main_is_a else 1
	var l1: float = 7.6 if female else 8.4
	var l2: float = 7.2 if female else 7.8
	var y_sh: float = 21.0 + bob
	var arm_x: float = sh_hw - 1.0
	var arms: Array = [
		_hm_arms(-arm_x, float(pose["aa"]), mode_a, l1, l2, y_sh, cx + lean, pc, ps),
		_hm_arms(arm_x, float(pose["ab"]), mode_b, l1, l2, y_sh, cx + lean, pc, ps)
	]

	# Draw order depends on facing: far limbs first, near limbs after the torso; cape and hair go behind or in front
	var near_a: bool = ps >= 0.0
	var far_idx: int = 1 if near_a else 0
	var near_idx: int = 0 if near_a else 1
	var back_facing: bool = pc < -0.2
	var has_cape: bool = chief and era >= 2 and era_in < 8
	var split_arms: bool = absf(ps) > 0.35

	if has_cape and not back_facing:
		_hm_robe(img, c)
	if not back_facing:
		_hm_hair_back(img, c)
	if split_arms:
		_hm_draw_arm(img, arms[far_idx], c)
	if full:
		_hm_draw_leg(img, legs[far_idx], c)
		_hm_draw_leg(img, legs[near_idx], c)
	_hm_neck(img, c)
	_hm_torso(img, c)
	if split_arms:
		_hm_draw_arm(img, arms[near_idx], c)
	else:
		_hm_draw_arm(img, arms[0], c)
		_hm_draw_arm(img, arms[1], c)
	_hm_draw_item(img, held, arms[0 if main_is_a else 1], c, acting)
	if back_facing:
		if has_cape:
			_hm_robe(img, c)
		_hm_hair_back(img, c)
	_hm_face(img, c)
	_hm_hair_front(img, c)
	if c["job"] != "":
		_hm_hat(img, c)

	# Downsample the supersampled image, then outline it (soft outline at portrait scale)
	var out: Image = _hm_lower(img, ow, oh)
	if _detail:
		_hm_soft_line(out)
	else:
		_apply_selout(out, 0.0, 0.0)
	if full:
		# Ground shadow only for a full figure
		var sh_w: float = 9.5 + (3.0 if (female and era > 0) else 0.0)
		var skf: float = float(_sk)
		_ground_shadow_blob(out, (cx + 0.8) * skf, 59.6 * skf, sh_w * skf, 2.4 * skf)
	_ox = 0.0
	_oy = 0.0
	return ImageTexture.create_from_image(out)
