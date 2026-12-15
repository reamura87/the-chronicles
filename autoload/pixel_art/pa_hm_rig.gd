extends PixelArtIcons
class_name PixelArtHmRig
## Mesin dasar humanoid (karakter dan NPC 48x64): konstanta proporsi tubuh, supersampling,
## primitif berbayang (elips, kapsul, lathe), pose dan gaya jalan, IK kaki dan lengan,
## profil badan, serta detail portrait (mata, tint, collarbone, outline lembut).
## Tidak ada pakaian, wajah, atau rambut di sini; itu ada di pa_hm_face.gd dan pa_hm_clothes.gd.
## Ubah di sini: proporsi tubuh, cara menggambar anggota badan, pencahayaan karakter, pose jalan.

# ==============================================================================
# HUMANOID RENDERER (_hm_* functions): chief and villager sprites, 48x64 world px
#
# Drawn with 2x supersampling and analytic per-pixel shading (cylinders and ellipsoids lit
# from the top left, with a hue shift); legs and arms use two-bone IK; the result is averaged
# down so the silhouette stays crisp. look["features"] (0-5) picks the face group and
# look["hair_texture"] (0-3, optional) overrides the hair texture. look["gender"] == "female"
# selects the female body. Public API: draw_player, draw_npc and
# draw_portrait.
# ==============================================================================


## Painterly light on the character rig: lighting contrast, cool shadow tint and warm light tint.
const HM_PAINT_CONTRAST: float = 0.72
## Cool tint mixed into shadows of the humanoid rig.
const HM_PAINT_COOL: Color = Color("#3b3a6e")
## How much of HM_PAINT_COOL is mixed into shadows (0..1).
const HM_PAINT_COOL_MIX: float = 0.22
## Warm tint mixed into lights of the humanoid rig.
const HM_PAINT_WARM: Color = Color("#ffe2b8")
## How much of HM_PAINT_WARM is mixed into lights (0..1).
const HM_PAINT_WARM_MIX: float = 0.22
## Body proportions: ankles and knees closer to the centre line than the hips (a natural
## stance instead of two parallel posts), and limb radii (thigh, knee, calf, ankle;
## upper arm, forearm, hand), male / female.
const HM_KNEE_INWARD: float = 0.86
## Ankle x position as a fraction of the hip x (below 1 pulls the ankle toward the centre line).
const HM_ANKLE_INWARD: float = 0.68
## Leg radii [male, female], each [thigh, knee, calf, ankle], in 48x64 units.
const HM_LEG_R: Array = [[3.0, 2.1, 2.3, 1.4], [2.9, 2.0, 2.15, 1.3]]
## Arm radii [male, female], each [upper arm, forearm, hand], in 48x64 units.
const HM_ARM_R: Array = [[2.05, 1.65, 1.35], [1.8, 1.4, 1.15]]
## Width of a humanoid sprite in world pixels (48).
const KW: int = 48
## Height of a humanoid sprite in world pixels (64).
const KH: int = 64
## Internal supersampling factor of the humanoid renderer; the image is drawn this many times larger,
## then averaged down by _hm_lower.
const SS_DEFAULT: int = 2
## World characters are drawn at this many texels per world pixel (2 = 96x128 for a 48x64
## figure) and shown at 1/WORLD_SCALE scale, so they keep their world size with twice the detail.
const WORLD_SCALE: int = 2
## Thigh length of the leg IK solver, in 48x64 units.
const THIGH_LENGTH: float = 10.7
## Calf length of the leg IK solver, in 48x64 units.
const CALF_LENGTH: float = 10.5
## Hip height (y) of the standing figure, in 48x64 units.
const Y_HIP: float = 35.6
## Ankle height (y) of a planted foot, in 48x64 units.
const Y_WRIST: float = 56.6
## Body lean blend starts at this y (48x64 units, towards the head).
const LEAN_Y0: float = 19.0
## Body lean blend ends at this y (48x64 units, towards the hips).
const LEAN_Y1: float = 36.0
## Skirt/robe sway starts at this y (48x64 units).
const SWAY_Y0: float = 34.0

## Supersampling factor of the current humanoid render (set from SS_DEFAULT by _hm_render).
var _ss: int = SS_DEFAULT
## Output scale of the current humanoid render (texels per world pixel, from the scale argument).
var _sk: int = 1
## Crop origin x of the current humanoid render, in 48x64 units (0 for a full figure).
var _ox: float = 0.0
## Crop origin y of the current humanoid render, in 48x64 units.
var _oy: float = 0.0
## True while rendering at portrait scale (scale >= 3): enables the extra face, hair and outline
## detail.
var _detail: bool = false
## Waviness of hair strands for the current render (0 straight .. 1.1 very curly); set from the face
## group / hair_texture.
var _hair_wave: float = 0.0

## Dialogue-portrait expressions (story 012): offsets in sprite units (1 unit = scale px)
## applied by _hm_face. "neutral" is all-neutral so the world sprite is unchanged.
##   eye_open  x eyelid opening      eye_smile  lower-lid crescent (happy eyes)
##   iris_dx   glance sideways       brow_dy    whole brow up(-)/down(+)
##   brow_in_dy / brow_out_dy        inner / outer brow end up(-)/down(+)
##   mouth_curve  corners up(+)      mouth_tilt  one corner up, the other down
##   mouth_w   x mouth width         mouth_open  open smile with teeth (0..1)
##   cheek_dy / cheek_add  cheekbone raise and swell   blush  extra blush (0..1)
##   lift      eyes, brows, nose and mouth move up = chin-up feel
const HM_EXPRESSIONS: Dictionary = {
	"neutral": {"eye_open": 1.0, "eye_smile": 0.0, "iris_dx": 0.0, "brow_dy": 0.0, "brow_in_dy": 0.0, "brow_out_dy": 0.0,
		"mouth_curve": 0.0, "mouth_tilt": 0.0, "mouth_w": 1.0, "mouth_open": 0.0, "cheek_dy": 0.0, "cheek_add": 0.0, "blush": 0.0, "lift": 0.0},
	"happy": {"eye_open": 0.85, "eye_smile": 0.6, "iris_dx": 0.0, "brow_dy": -0.25, "brow_in_dy": 0.0, "brow_out_dy": 0.0,
		"mouth_curve": 1.3, "mouth_tilt": 0.0, "mouth_w": 1.2, "mouth_open": 1.0, "cheek_dy": -0.45, "cheek_add": 0.3, "blush": 0.35, "lift": 0.0},
	"doubtful": {"eye_open": 1.05, "eye_smile": 0.0, "iris_dx": 0.3, "brow_dy": -0.1, "brow_in_dy": -0.7, "brow_out_dy": 0.3,
		"mouth_curve": -0.3, "mouth_tilt": 0.5, "mouth_w": 0.85, "mouth_open": 0.0, "cheek_dy": 0.0, "cheek_add": 0.0, "blush": 0.0, "lift": 0.0},
	"proud": {"eye_open": 0.8, "eye_smile": 0.0, "iris_dx": 0.0, "brow_dy": 0.1, "brow_in_dy": -0.05, "brow_out_dy": 0.35,
		"mouth_curve": 0.8, "mouth_tilt": 0.2, "mouth_w": 1.05, "mouth_open": 0.0, "cheek_dy": -0.2, "cheek_add": 0.15, "blush": 0.0, "lift": 0.3},
}

# ------------------------------------------------------------------------------
# PORTRAIT DETAIL (story 012 stage 2) - used ONLY when _detail (scale >= 3); the world
# sprite (scale 1) never reaches these, so it renders exactly as before.
# ------------------------------------------------------------------------------
## Soft outline at portrait scale: value multiplier on the lit (top/left) and shadow side,
## and the value clamp. The world sprite keeps _outline_pass (0.46 / 0.28, max 0.30).
const HM_LINE_V_LIGHT: float = 0.72
## Soft outline value multiplier on the shadow side (portrait scale).
const HM_LINE_V_DARK: float = 0.50
## Lowest value the soft outline may take (portrait scale).
const HM_LINE_V_MIN: float = 0.14
## Highest value the soft outline may take (portrait scale).
const HM_LINE_V_MAX: float = 0.62
## Hue pull of the soft outline toward violet (world sprite: 0.30).
const HM_LINE_HUE: float = 0.18
## Eye at portrait scale: sclera width/height factors, iris radius base/gain, pupil and
## limbal-ring radii (fraction of iris radius), sclera colours.
const HM_EYE_WIDTH: float = 1.04
## Eyeball (sclera) height factor at portrait scale.
const HM_EYE_HEIGHT: float = 1.05
## Base iris radius factor at portrait scale.
const HM_IRIS_BASE: float = 0.50
## Extra iris radius gained from the eye opening, portrait scale.
const HM_IRIS_ADD: float = 0.42
## Pupil radius as a fraction of the iris radius.
const HM_PUPIL_R: float = 0.42
## Limbal ring (dark iris edge) radius as a fraction of the iris radius.
const HM_IRIS_RIM: float = 0.80
## Sclera (white of the eye) color.
const HM_SCLERA: Color = Color("#ece6dc")
## Sclera shadow color under the lid and at the corners.
const HM_SCLERA_SHADOW: Color = Color("#b6a59c")
## Pupil color.
const HM_PUPIL: Color = Color("#0d0907")
## Segments of the upper lash arc.
const HM_EYELASH_SEG: int = 6
## Soft skin occlusion strengths: under the hair line, jaw sides, jaw shadow on the neck.
const HM_AO_HAIR: float = 0.42
## Soft skin occlusion strength on the jaw sides.
const HM_AO_JAW: float = 0.30
## Strength of the jaw shadow cast on the neck.
const HM_AO_NECK: float = 0.50
## Blush tint colour and strength (portrait scale; the sprite keeps its flat blush).
const HM_BLUSH: Color = Color("#e58a80")
## Strength (0..1) of the portrait blush tint.
const HM_BLUSH_STRONG: float = 0.32
## Hair at portrait scale: clump lines over the cap, highlight-band dashes, curl glints,
## minimum lock width that gets strand lines, white mixed into the highlight.
const HM_STRAND_COUNT: int = 14
## Number of highlight-band dashes on the hair cap (portrait scale).
const HM_SHINE_COUNT: int = 12
## Number of curl glints on curly hair (portrait scale).
const HM_CURL_SHINE: int = 16
## Minimum lock width that gets strand lines (portrait scale).
const HM_STRAND_MIN_W: float = 0.8
## Amount of white mixed into the hair highlight (0..1).
const HM_SHINE_WHITE: float = 0.12
## Shoulder at portrait scale: how far the arm root sits below the shoulder joint, so the
## shoulder slopes into the neck instead of a ball standing above it.
const HM_SHOULDER_DROP: float = 0.55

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
func _hm_soft_line(img: Image) -> void:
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
					var v_mul: float = HM_LINE_V_LIGHT if lit else HM_LINE_V_DARK
					img.set_pixel(x, y, Color.from_hsv(
						_hue_toward(nc.h, 0.72, HM_LINE_HUE),
						clampf(nc.s * 1.05 + 0.10, 0.25, 0.80),
						clampf(nc.v * v_mul, HM_LINE_V_MIN, HM_LINE_V_MAX),
						1.0))
					break

## Portrait-scale eyeball in one pass, clipped to the eye opening: sclera shaded under the
## lid and at the corners, iris with a 3-tone vertical gradient (dark top -> light bottom),
## a darker limbal ring, the lid's shadow across its top, and the pupil.
func _hm_eyeball(img: Image, e: Vector2, wx: float, wy: float, ic: Vector2, ir: float, iry: float, eye_col: Color) -> void:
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
			var col: Color = HM_SCLERA.lerp(HM_SCLERA_SHADOW, 0.45 * top * top + 0.35 * au * au * au)
			var iu: float = (fx - icx) / irs
			var iv: float = (fy - icy) / irys
			var di: float = sqrt(iu * iu + iv * iv)
			if di <= 1.0:
				var t: float = clampf(iv * 0.5 + 0.5, 0.0, 1.0)
				var irc: Color = i_dark.lerp(eye_col, t * 2.0) if t < 0.5 else eye_col.lerp(i_light, (t - 0.5) * 2.0)
				if di > HM_IRIS_RIM:
					irc = irc.lerp(i_dark, 0.6 * (di - HM_IRIS_RIM) / (1.0 - HM_IRIS_RIM))
				if di < HM_PUPIL_R:
					irc = HM_PUPIL
				col = irc.lerp(lid_col, 0.35 * top * top)
			img.set_pixel(px, py, col)

## Portrait-scale eye: lid shadow, eyeball, two highlights, tear duct, thick lid / fold,
## upper lash arc with an outer flick, faint lower lash line and the eyelid crease.
func _hm_portrait_eye(img: Image, c: Dictionary, f: Dictionary, ex: float, ey: float, wx: float, op: float, sdf: float, th2: float, cth2: float, ew_mul: float, lid: float, fold: float, iris_dx: float, lash_mat: Array[Color]) -> void:
	# Eye shape from the face group and expression: width, opening and iris size
	var skin: Array[Color] = c["skin"]
	var eye_col: Color = c["eye"]
	var female: bool = c["female"]
	var tilt: float = float(f["eye_tilt"])
	var wxs: float = wx * HM_EYE_WIDTH
	var wys: float = HM_EYE_HEIGHT * op
	# Soft lid shadow above the eye
	_hm_tint(img, Vector2(ex, ey - wys * 0.75), wxs * 1.2, wys * 0.7 + 0.25, skin[0], 0.32)
	# Iris size and position, then the eyeball
	var ir: float = (HM_IRIS_BASE + HM_IRIS_ADD * cth2) * minf(1.0, ew_mul)
	var ic := Vector2(ex + 0.3 * sin(th2) + iris_dx, ey + 0.08)
	_hm_eyeball(img, Vector2(ex, ey), wxs, wys, ic, ir, ir * 1.06, eye_col)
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
	for k in range(HM_EYELASH_SEG + 1):
		var t: float = float(k) / float(HM_EYELASH_SEG)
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
func _hm_collarbone(img: Image, c: Dictionary) -> void:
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

## Returns true when [param t] (the appearance dictionary "look") has gender "female".
func _hm_is_female(t: Dictionary) -> bool:
	return str(t.get("gender", "male")) == "female"

# ==============================================================================
# POSE AND GAIT
# phase 0 = idle, 1 = contact A, 2 / 4 = passing, 3 = contact B. phi >= 0 overrides phase.
# ==============================================================================
## Builds the pose dictionary for walk phase [param phase] (or continuous [param phi] when >= 0): leg
## swing (sa, sb), leg lift (la, lb), body bob, arm swing (aa, ab), walk flag and the action flag.
func _hm_pose(phase: int, phi: float, acting: bool) -> Dictionary:
	var d: Dictionary = {"sa": 0.0, "sb": 0.0, "la": 0.0, "lb": 0.0, "bob": 0.0, "aa": 0.0, "ab": 0.0, "walk": 0.0, "acting": acting}
	# Fixed phases (phase 1..4) map to points of the continuous cycle p (0..1)
	var p: float = phi
	if p < 0.0:
		match phase:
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
func _hm_psi(dir_name: String) -> float:
	match dir_name:
		"diag_down":
			return deg_to_rad(42.0)
		"side":
			return deg_to_rad(90.0)
		"diag_up":
			return deg_to_rad(138.0)
		"up":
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
	var d: float = nx * LIGHT_DIR.x + ny * LIGHT_DIR.y + nz * LIGHT_DIR.z
	# softer falloff than a hard sphere: wide mid-tone band, gentle core shadow
	return clampf(0.58 + (d - LIGHT_DIR.z) * HM_PAINT_CONTRAST, 0.0, 1.0)

## Painterly ramp: shadows lean cool, lights lean warm, the mid-tone keeps the material colour.
func _hm_ramp(mat: Array[Color], l: float) -> Color:
	if l < 0.55:
		var dark: Color = mat[0].lerp(HM_PAINT_COOL, HM_PAINT_COOL_MIX)
		return dark.lerp(mat[1], smoothstep(0.0, 0.55, l))
	var light: Color = mat[2].lerp(HM_PAINT_WARM, HM_PAINT_WARM_MIX)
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
	if _detail and w0 >= HM_STRAND_MIN_W:
		# portrait: a dark clump line and a light strand line running along the lock
		var dk: Array[Color] = _hm_flat(mat[0].lerp(mat[1], 0.25))
		var lt: Array[Color] = _hm_flat(mat[1].lerp(mat[2], 0.6))
		for j in range(2, n - 1):
			var wj: float = lerpf(w0, w1, float(j) / float(n))
			_hm_capsule(img, pts[j - 1] + perp * wj * 0.3, pts[j] + perp * wj * 0.3, 0.07, 0.07, dk)
			_hm_capsule(img, pts[j - 1] - perp * wj * 0.35, pts[j] - perp * wj * 0.35, 0.06, 0.06, lt)

## Scatters [param count] spots or stripes (pelt pattern) along a line from [param a] to [param b] in
## [param col]; [param seed_v] keeps it repeatable.
func _hm_spots(img: Image, a: Vector2, b: Vector2, spread: float, count: int, col: Color, seed_v: int, stripe: bool) -> void:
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
func _hm_legs(xl: float, sw: float, lift: float, bob: float, cx: float, pc: float, ps: float) -> Dictionary:
	# Two-bone IK: hip to foot target, knee found from thigh and calf lengths
	var hip_y: float = Y_HIP + bob
	var dz: float = sw * 5.6
	var foot_y: float = Y_WRIST - lift * 3.6
	var dy: float = foot_y - hip_y
	var d: float = maxf(0.001, sqrt(dz * dz + dy * dy))
	var dd: float = minf(d, THIGH_LENGTH + CALF_LENGTH - 0.05)
	var dir := Vector2(dz, dy) / d
	var a: float = (THIGH_LENGTH * THIGH_LENGTH - CALF_LENGTH * CALF_LENGTH + dd * dd) / (2.0 * dd)
	var hh: float = sqrt(maxf(0.0, THIGH_LENGTH * THIGH_LENGTH - a * a))
	var perp := Vector2(dir.y, -dir.x)
	if perp.x < 0.0:
		perp = -perp
	var knee: Vector2 = Vector2(0.0, hip_y) + dir * a + perp * hh
	var ank: Vector2 = Vector2(0.0, hip_y) + dir * dd
	var heel_up: float = 1.6 * maxf(0.0, -sw)
	var out: Dictionary = {}
	# Pull knee and ankle toward the centre line for a natural stance, then project
	var xk: float = xl * HM_KNEE_INWARD
	var xa: float = xl * HM_ANKLE_INWARD
	out["hip"] = _hm_proj(xl, hip_y, 0.0, cx, pc, ps)
	out["knee"] = _hm_proj(xk, knee.y, knee.x, cx, pc, ps)
	out["ankle"] = _hm_proj(xa, ank.y, ank.x, cx, pc, ps)
	out["heel"] = _hm_proj(xa, ank.y + 1.5 - heel_up, ank.x - 1.5, cx, pc, ps)
	out["toe"] = _hm_proj(xa * 1.12, ank.y + 1.5, ank.x + 3.6, cx, pc, ps)
	return out

## Solves one arm (shoulder, elbow, hand) for swing [param swing] and [param mode] (0 relaxed, 1
## raised for the action, 2 other-hand action); returns the points in projected space.
func _hm_arms(xs: float, swing: float, mode: int, l1: float, l2: float, y_sh: float, cxs: float, pc: float, ps: float) -> Dictionary:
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
func _hm_keys_body(female: bool, bob: float) -> Array:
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
func _hm_keys_skirt(body: Array, bob: float, y_hem: float, flare_hw: float, flare_d: float, pad: float, gait: float) -> Array:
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

## Averages the supersampled image [param src] down to [param ow] x [param oh] pixels, keeping only
## pixels that are mostly covered so the silhouette stays crisp.
func _hm_lower(src: Image, ow: int, oh: int) -> Image:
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
