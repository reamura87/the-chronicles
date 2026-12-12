class_name FaceRenderer
extends RefCounted
## Face of the organic portrait, in a semi-realistic painted style.
##
## Head shapes: a woman's head is full and rounded (face width about 0.8 of its length);
## a man's head is longer and square-jawed. The two are separate shapes.
##
## Identity: every villager has TRAITS that change the underlying geometry, not just where
## features sit:
##   eye type  (normal, sipit/narrow, besar/big, tegas/hunter, sayu/droopy): lid shapes,
##             opening, tilt, iris size, where the upper lid peaks and how flat it runs;
##   lip type  (normal = the chosen base face's small mouth, kecil, lebar, penuh, tipis);
##   iris      colour (dark brown, brown, amber, hazel, green, blue, grey);
##   face age  (normal, baby face, dewasa/mature): face length, roundness, eye line, nose
##             length, cheekbones, jaw;
##   pose      a slight turn of the head (features shift, the far side narrows) and tilt.
## Traits come from the appearance keys "mata", "bibir", "usia_wajah" when present, else
## from the appearance seed with odds set by the ancestry archetype (`fitur`). On top come
## small per-villager differences and the `fitur`/`wajah` tables the sprite uses
## (PixelArtFactory._hm_param_fitur / _hm_param_wajah, handed in through the context).
##
## Painting: crisp base shape, soft light and shadow (blurred, cut by the face silhouette),
## semi-soft shadow shapes and form-following brush strokes, then crisp features.
##
## Story 012 (design/game-brief.md Features item 10).

const CX: float = 120.0
## Top of the face contour (the hairline).
const FACE_TOP: float = 62.0
## Hairline-to-chin length, woman and man, before structure, age and variety scale it.
const FACE_LEN_F: float = 122.0
const FACE_LEN_M: float = 134.0
## Eye line as a fraction of the face length; nose length and mouth gap, woman / man.
const EYE_LINE: float = 0.47
const NOSE_LEN_F: float = 0.23
const NOSE_LEN_M: float = 0.245
const MOUTH_BELOW_NOSE: float = 0.11
## Eye half-width and opening, woman and man.
const EYE_W_F: float = 13.6
const EYE_W_M: float = 12.4
const EYE_H_F: float = 6.8
const EYE_H_M: float = 5.0
## Iris radius as a fraction of the eye half-width.
const IRIS_OF_EYE_W: float = 0.5
## How strongly the ancestry archetype (`fitur`) departs from the average face.
const FITUR_GAIN: float = 1.7
## White of the eye and how much skin colour tints it.
const SCLERA: Color = Color("#ece4da")
const SCLERA_SKIN_TINT: float = 0.22
## Lip tint mixed into the skin, woman and man.
const LIP_TINT: Color = Color("#b8505a")
const LIP_MIX_F: float = 0.40
const LIP_MIX_M: float = 0.14
## Blush colour and strength, woman and man.
const BLUSH: Color = Color("#de7a6e")
const BLUSH_F: float = 0.22
const BLUSH_M: float = 0.08
## Skin colour zones: golden forehead, ruddy middle third, cool lower third.
const ZONE_GOLD: Color = Color("#e8b860")
const ZONE_RED: Color = Color("#d0605a")
const ZONE_COOL: Color = Color("#6a7a8c")
## Pallor colour (trauma, exhaustion) and tear colour.
const PALLOR: Color = Color("#a3abb0")
const TEAR: Color = Color("#d8ecf6")
## Realism: light scattering at the shadow edge, cool rim light, bounce light from the
## clothes under the chin, and the strength of the specular glints.
const SSS_STRENGTH: float = 0.22
const RIM_STRENGTH: float = 0.24
const BOUNCE_LIGHT: float = 0.2
const SPECULAR_STRENGTH: float = 1.0
## How far the iris travels at gaze 1, as a fraction of the eye half-width / opening.
const GAZE_X: float = 0.4
const GAZE_Y: float = 0.38
## Resolution of the soft (blurred) and semi-soft passes, as a fraction of full size.
const SOFT_RES: float = 0.22
const SEMI_SOFT_RES: float = 0.5
## Head turn range (fraction of a quarter turn) and tilt range in degrees.
const YAW_MAX: float = 0.32
const ROLL_MAX: float = 3.5
## Head height offset range (negative = longer neck).
const HEAD_DY_MIN: float = -3.0
const HEAD_DY_MAX: float = 3.0
## Body lean range in degrees (one shoulder a little lower).
const BODY_TILT_MAX: float = 1.6

## Eye types. open: opening; w: width; tilt: outer corner up (+) / down (-); lid: heavier
## upper lid; peak: where the upper lid peaks (-1 inner .. +1 outer); flat: how straight the
## upper lid runs from the inner corner; lower: lower lid depth; iris: iris size; lash.
const EYE_TYPES: Array[Dictionary] = [
	{"name": "normal", "open": 1.0, "w": 1.0, "tilt": 0.0, "lid": 0.0, "peak": -0.12, "flat": 0.0, "lower": 1.0, "iris": 1.0, "lash": 1.0, "brow_dy": 0.0, "brow_tilt": 0.0},
	{"name": "sipit", "open": 0.58, "w": 1.06, "tilt": 0.9, "lid": 0.35, "peak": 0.0, "flat": 0.3, "lower": 0.78, "iris": 0.94, "lash": 0.8, "brow_dy": 0.5, "brow_tilt": 0.0},
	{"name": "besar", "open": 1.32, "w": 1.1, "tilt": 0.0, "lid": -0.1, "peak": -0.1, "flat": 0.0, "lower": 1.15, "iris": 1.08, "lash": 1.3, "brow_dy": -1.0, "brow_tilt": 0.0},
	{"name": "tegas", "open": 0.76, "w": 1.05, "tilt": 2.0, "lid": 0.15, "peak": 0.32, "flat": 0.7, "lower": 0.72, "iris": 0.98, "lash": 1.0, "brow_dy": 2.0, "brow_tilt": -0.8},
	{"name": "sayu", "open": 0.8, "w": 1.02, "tilt": -2.0, "lid": 0.42, "peak": -0.28, "flat": 0.2, "lower": 1.05, "iris": 1.0, "lash": 0.9, "brow_dy": 0.0, "brow_tilt": 0.9},
]
## Lip types. w: mouth width; u/l: upper/lower lip thickness; bow: cupid's bow depth.
## "normal" is the base face the user chose (2026-11-30): a small mouth with a defined bow;
## no type is wider than about the distance between the pupils.
const LIP_TYPES: Array[Dictionary] = [
	{"name": "normal", "w": 0.8, "u": 1.0, "l": 1.15, "bow": 1.25},
	{"name": "kecil", "w": 0.68, "u": 1.0, "l": 1.2, "bow": 1.35},
	{"name": "lebar", "w": 0.98, "u": 0.9, "l": 1.0, "bow": 0.9},
	{"name": "penuh", "w": 0.86, "u": 1.5, "l": 1.55, "bow": 1.15},
	{"name": "tipis", "w": 0.82, "u": 0.55, "l": 0.6, "bow": 0.7},
]
## Face ages. len: face length; lower_w: width of the lower face; eye_line: eye line shift;
## eye: eye size; nose/nose_w: nose length/width; mouth_gap; cheek: cheekbone; chin; jaw;
## brow: brow weight; mature: -1 baby .. +1 mature (shading of hollows and folds).
## The baby face stays within human proportions: rounder and a little shorter, never doll eyes.
const FACE_AGES: Array[Dictionary] = [
	{"name": "normal", "len": 1.0, "lower_w": 1.0, "eye_line": 0.0, "eye": 1.0, "nose": 1.0, "nose_w": 1.0, "mouth_gap": 1.0, "cheek": 0.0, "chin": 1.0, "jaw": 1.0, "brow": 1.0, "mature": 0.0},
	{"name": "baby", "len": 0.95, "lower_w": 1.03, "eye_line": 0.012, "eye": 1.03, "nose": 0.88, "nose_w": 0.92, "mouth_gap": 0.92, "cheek": -0.1, "chin": 0.92, "jaw": 0.96, "brow": 0.88, "mature": -0.7},
	{"name": "dewasa", "len": 1.05, "lower_w": 0.97, "eye_line": -0.012, "eye": 0.93, "nose": 1.08, "nose_w": 1.05, "mouth_gap": 1.06, "cheek": 0.38, "chin": 1.08, "jaw": 1.06, "brow": 1.06, "mature": 1.0},
]
## Odds of each eye / lip type when the appearance does not set one, by archetype group.
const EYE_ODDS_DEFAULT: Array[float] = [3.0, 1.5, 2.0, 2.0, 1.5]
const EYE_ODDS_EAST_ASIA: Array[float] = [2.0, 4.0, 1.0, 2.0, 1.5]
const LIP_ODDS_DEFAULT: Array[float] = [3.0, 2.0, 2.0, 1.5, 1.5]
const LIP_ODDS_FULL: Array[float] = [2.0, 1.0, 2.0, 4.0, 0.5]
const LIP_ODDS_THIN: Array[float] = [3.0, 2.0, 1.5, 0.8, 2.5]
const AGE_ODDS: Array[float] = [3.0, 2.0, 2.0]
## Largest combined eye width and opening from eye type x face age (keeps big eyes human).
const EYE_W_CAP: float = 1.1
const EYE_OPEN_CAP: float = 1.32
## Iris colours: dark brown, brown, amber, hazel, green, blue, grey.
const IRIS_COLOURS: Array[Color] = [Color("#3e2618"), Color("#5a3822"), Color("#9a6a2c"), Color("#7e6a3a"), Color("#4f7d4a"), Color("#4a78a2"), Color("#77858e")]
## Odds of each iris colour by archetype group (appearance key "warna_mata" 0-6 overrides).
const IRIS_ODDS_DEFAULT: Array[float] = [3.0, 3.0, 1.2, 1.2, 1.0, 1.0, 0.6]
const IRIS_ODDS_LIGHT: Array[float] = [0.6, 1.5, 0.8, 1.5, 2.0, 2.5, 1.2]
const IRIS_ODDS_DARK: Array[float] = [5.0, 3.0, 1.0, 0.6, 0.35, 0.35, 0.2]

## Expression shapes. brow: raise; brow_tilt: inner ends up (+, worried) or down (-, firm);
## lid: eye opening; lower_lid: lower lid push-up (smiling eyes); curve: mouth corners up;
## open: mouth opening; asym: right corner lower (+) or raised (-); brow_asym: right brow up;
## pupil: pupil size; tears, pallor, flush, furrow (frown lines), bags: 0..1; teeth: show;
## gaze_x / gaze_y: where the eyes look (-1..1; + is the viewer's right / down);
## mouth_w: mouth width (1 = the face's own; < 1 pursed or round, > 1 stretched);
## sneer: 0..1 nose wrinkled and upper lip pulled up (disgust, rage).
## Keys an expression leaves out take EXPRESSION_DEFAULTS. The names are the labels the
## NPC system derives for display (design/vision/NPC_SYSTEM.md 11.4), never decision inputs.
const EXPRESSION_DEFAULTS: Dictionary = {"brow": 0.0, "brow_tilt": 0.0, "lid": 1.0, "lower_lid": 0.0, "curve": 0.0, "open": 0.0, "asym": 0.0, "brow_asym": 0.0, "pupil": 1.0, "tears": 0.0, "pallor": 0.0, "flush": 0.0, "furrow": 0.0, "bags": 0.0, "teeth": 0.0, "gaze_x": 0.0, "gaze_y": 0.0, "mouth_w": 1.0, "sneer": 0.0}
const EXPRESSIONS: Dictionary = {
	"netral": {"brow": 0.0, "brow_tilt": 0.0, "lid": 1.0, "lower_lid": 0.0, "curve": 0.0, "open": 0.0, "asym": 0.0, "brow_asym": 0.0, "pupil": 1.0, "tears": 0.0, "pallor": 0.0, "flush": 0.0, "furrow": 0.0, "bags": 0.0, "teeth": 0.0},
	"senang": {"brow": 0.6, "brow_tilt": 0.3, "lid": 0.94, "lower_lid": 0.9, "curve": 2.2, "open": 0.0, "asym": 0.0, "brow_asym": 0.0, "pupil": 1.0, "tears": 0.0, "pallor": 0.0, "flush": 0.04, "furrow": 0.0, "bags": 0.0, "teeth": 0.0},
	"bahagia": {"brow": 1.4, "brow_tilt": 0.6, "lid": 0.70, "lower_lid": 2.2, "curve": 4.0, "open": 3.0, "asym": 0.0, "brow_asym": 0.0, "pupil": 1.0, "tears": 0.0, "pallor": 0.0, "flush": 0.10, "furrow": 0.0, "bags": 0.0, "teeth": 1.0},
	"ragu": {"brow": 1.0, "brow_tilt": 2.6, "lid": 0.98, "lower_lid": 0.2, "curve": -1.2, "open": 0.0, "asym": 1.8, "brow_asym": 1.4, "pupil": 1.0, "tears": 0.0, "pallor": 0.0, "flush": 0.0, "furrow": 0.0, "bags": 0.0, "teeth": 0.0},
	"bangga": {"brow": -0.4, "brow_tilt": -1.6, "lid": 0.82, "lower_lid": 0.5, "curve": 1.4, "open": 0.0, "asym": -2.2, "brow_asym": -1.2, "pupil": 1.0, "tears": 0.0, "pallor": 0.0, "flush": 0.0, "furrow": 0.0, "bags": 0.0, "teeth": 0.0},
	"menangis": {"brow": 1.8, "brow_tilt": 3.6, "lid": 0.80, "lower_lid": 0.9, "curve": -2.6, "open": 1.4, "asym": 0.4, "brow_asym": 0.0, "pupil": 1.0, "tears": 1.0, "pallor": 0.0, "flush": 0.16, "furrow": 0.3, "bags": 0.3, "teeth": 0.0},
	"trauma": {"brow": 2.4, "brow_tilt": 1.6, "lid": 1.30, "lower_lid": -0.3, "curve": -0.6, "open": 1.0, "asym": 0.0, "brow_asym": 0.0, "pupil": 0.55, "tears": 0.0, "pallor": 0.24, "flush": 0.0, "furrow": 0.0, "bags": 0.6, "teeth": 0.0},
	"marah": {"brow": -1.6, "brow_tilt": -3.6, "lid": 0.86, "lower_lid": 0.6, "curve": -1.6, "open": 0.0, "asym": 0.0, "brow_asym": 0.0, "pupil": 0.9, "tears": 0.0, "pallor": 0.0, "flush": 0.12, "furrow": 1.0, "bags": 0.0, "teeth": 0.0},
	"lelah": {"brow": 0.4, "brow_tilt": 1.0, "lid": 0.58, "lower_lid": 0.2, "curve": -0.6, "open": 0.5, "asym": 0.3, "brow_asym": 0.0, "pupil": 1.0, "tears": 0.0, "pallor": 0.10, "flush": 0.0, "furrow": 0.0, "bags": 1.0, "teeth": 0.0},
	"kesakitan": {"brow": 1.6, "brow_tilt": 2.8, "lid": 0.72, "lower_lid": 1.2, "curve": -1.8, "open": 1.1, "asym": 1.2, "brow_asym": 1.0, "pupil": 0.86, "tears": 0.35, "pallor": 0.18, "flush": 0.16, "furrow": 0.8, "bags": 0.5, "teeth": 1.0},
	# fear: brows up and drawn together, eyes wide, mouth stretched sideways, blood drains
	"takut": {"brow": 2.4, "brow_tilt": 3.0, "lid": 1.34, "lower_lid": -0.2, "curve": -1.0, "open": 3.8, "mouth_w": 1.22, "pupil": 0.6, "pallor": 0.22, "furrow": 0.35, "teeth": 1.0},
	# surprise: brows high and level, eyes wide, jaw dropped into a round mouth
	"terkejut": {"brow": 3.0, "brow_tilt": 0.4, "lid": 1.36, "lower_lid": -0.3, "open": 6.2, "mouth_w": 0.58, "pupil": 0.85},
	# suspicion: narrowed eyes looking aside, one brow up, mouth flat and pulled to one side
	"curiga": {"brow": -0.6, "brow_tilt": -1.4, "brow_asym": 1.8, "lid": 0.64, "lower_lid": 1.0, "curve": -0.5, "asym": 0.9, "gaze_x": 0.6, "mouth_w": 0.9},
	# contempt: heavy lids, one corner of the mouth up, looking down the nose
	"sinis": {"brow": 0.3, "brow_tilt": -0.8, "brow_asym": 1.4, "lid": 0.7, "lower_lid": 0.4, "curve": 0.7, "asym": -5.2, "gaze_y": 0.2},
	# disgust: nose wrinkled, upper lip up, brows down, cheeks push the lower lids
	"jijik": {"brow": -1.2, "brow_tilt": -2.0, "lid": 0.7, "lower_lid": 1.5, "curve": -2.0, "open": 1.4, "asym": 0.7, "furrow": 0.7, "sneer": 1.0},
	# shyness: looks down and away, flushed, small closed smile
	"malu": {"brow": 0.6, "brow_tilt": 1.5, "lid": 0.78, "lower_lid": 0.7, "curve": 1.3, "mouth_w": 0.86, "flush": 0.4, "gaze_x": -0.5, "gaze_y": 0.55},
	# quiet grief: inner brows up, lids low, eyes down, corners down, worn under the eyes
	"berduka": {"brow": 1.0, "brow_tilt": 3.2, "lid": 0.6, "lower_lid": 0.3, "curve": -2.8, "pallor": 0.08, "furrow": 0.2, "bags": 0.7, "gaze_y": 0.8},
	# anxiety: worried brows, lips pressed thin, glancing aside
	"cemas": {"brow": 1.3, "brow_tilt": 3.0, "lid": 1.08, "lower_lid": 0.3, "curve": -0.7, "asym": 0.6, "mouth_w": 0.72, "pupil": 0.85, "furrow": 0.65, "gaze_x": 0.45, "gaze_y": 0.1},
	# rage: brows crushed down, teeth bared, nose wrinkled, flushed
	"murka": {"brow": -2.2, "brow_tilt": -4.4, "lid": 0.94, "lower_lid": 0.9, "curve": -2.4, "open": 4.4, "mouth_w": 1.18, "pupil": 0.72, "flush": 0.24, "furrow": 1.0, "teeth": 1.0, "sneer": 0.7},
	# lost in thought: eyes up and aside, mouth slack and a little crooked
	"termenung": {"brow": 0.4, "brow_tilt": 0.9, "brow_asym": 0.7, "lid": 0.86, "curve": -0.3, "asym": 0.5, "mouth_w": 0.92, "gaze_x": -0.55, "gaze_y": -0.4},
}


## Expression parameters by name; unknown names give "netral".
static func expression_params(expression: String) -> Dictionary:
	var out: Dictionary = EXPRESSION_DEFAULTS.duplicate()
	out.merge(EXPRESSIONS.get(expression, EXPRESSIONS["netral"]), true)
	return out


## Mouth opening for the talking frames: "m1" slightly open, "m2" open. The mouth never closes
## below the expression's own opening (a laughing face stays open).
const TALK_OPEN_M1: float = 1.3
const TALK_OPEN_M2: float = 2.9


## Parameters for one frame of an expression: the expression itself, a talking frame with
## the mouth open, or a blink (eyes closed; the blink itself is applied in layout()).
static func variant_params(expression: String, variant: String) -> Dictionary:
	var base: Dictionary = expression_params(expression)
	if variant != "m1" and variant != "m2":
		return base
	var p: Dictionary = base
	var target: float = TALK_OPEN_M1 if variant == "m1" else TALK_OPEN_M2
	p["open"] = maxf(float(base["open"]), target)
	return p


## Names of every expression the face can draw.
static func expression_names() -> Array:
	return EXPRESSIONS.keys()


## A multiplier from the archetype table, pushed further from 1.0 by FITUR_GAIN.
static func _gain(v: float) -> float:
	return 1.0 + (v - 1.0) * FITUR_GAIN


## A 0..1 archetype value pushed further from its average `base` by FITUR_GAIN.
static func _gain_abs(v: float, base: float) -> float:
	return maxf(base + (v - base) * FITUR_GAIN, 0.0)


static func _pick(rng: RandomNumberGenerator, odds: Array[float]) -> int:
	var total: float = 0.0
	for o in odds:
		total += o
	var roll: float = rng.randf() * total
	for i in range(odds.size()):
		roll -= odds[i]
		if roll <= 0.0:
			return i
	return odds.size() - 1


## The villager's traits (eye type, lip type, face age, pose), stable for an appearance.
## Appearance keys "mata" (0-4), "bibir" (0-4), "usia_wajah" (0-2) and "warna_mata" (0-6)
## override the odds.
static func pick_traits(app: Dictionary, fitur: int, wajah: int, seed_value: int) -> Dictionary:
	var t: RandomNumberGenerator = RandomNumberGenerator.new()
	t.seed = hash("traits:%d" % seed_value)
	var eye_odds: Array[float] = EYE_ODDS_EAST_ASIA if fitur == 1 else EYE_ODDS_DEFAULT
	var lip_odds: Array[float] = LIP_ODDS_DEFAULT
	if fitur == 2 or fitur == 5:
		lip_odds = LIP_ODDS_FULL
	elif fitur == 1 or fitur == 4:
		lip_odds = LIP_ODDS_THIN
	var eye: int = _pick(t, eye_odds)
	var lip: int = _pick(t, lip_odds)
	var age: int = _pick(t, AGE_ODDS)
	var iris_odds: Array[float] = IRIS_ODDS_DEFAULT
	if fitur == 4:
		iris_odds = IRIS_ODDS_LIGHT
	elif fitur == 2 or fitur == 5:
		iris_odds = IRIS_ODDS_DARK
	var iris: int = _pick(t, iris_odds)
	if app.has("warna_mata"):
		iris = clampi(int(app["warna_mata"]), 0, IRIS_COLOURS.size() - 1)
	if wajah == 3:
		age = 2
	if app.has("mata"):
		eye = clampi(int(app["mata"]), 0, EYE_TYPES.size() - 1)
	if app.has("bibir"):
		lip = clampi(int(app["bibir"]), 0, LIP_TYPES.size() - 1)
	if app.has("usia_wajah"):
		age = clampi(int(app["usia_wajah"]), 0, FACE_AGES.size() - 1)
	return {
		"eye": eye, "lip": lip, "age": age, "iris": iris,
		"yaw": t.randf_range(-YAW_MAX, YAW_MAX), "roll": t.randf_range(-ROLL_MAX, ROLL_MAX),
		"head_dy": t.randf_range(HEAD_DY_MIN, HEAD_DY_MAX), "body_tilt": t.randf_range(-BODY_TILT_MAX, BODY_TILT_MAX),
	}


# ==============================================================================
# LAYOUT
# ==============================================================================
## Face geometry for this character: contour, features and the skull the hair is built
## around, including its traits and small differences. Stored in ctx["g"].
func layout(ctx: Dictionary) -> Dictionary:
	var r: OrganicPathRenderer = ctx["r"]
	var female: bool = ctx["female"]
	var f: Dictionary = ctx["f"]
	var w: Dictionary = ctx["w"]
	var e: Dictionary = ctx["e"]
	var tr: Dictionary = ctx["traits"]
	var et: Dictionary = EYE_TYPES[int(tr["eye"])]
	var lt: Dictionary = LIP_TYPES[int(tr["lip"])]
	var ag: Dictionary = FACE_AGES[int(tr["age"])]
	var yaw: float = tr["yaw"]
	var ind: Dictionary = {
		"face_w": r.rand(-0.045, 0.045), "face_l": r.rand(-0.035, 0.035), "eye_w": r.rand(-0.06, 0.06), "eye_h": r.rand(-0.08, 0.08),
		"tilt": r.rand(-0.6, 0.6), "gap": r.rand(-0.035, 0.035), "nose_l": r.rand(-0.06, 0.06), "nose_w": r.rand(-0.08, 0.08),
		"mouth": r.rand(-0.06, 0.06), "lip": r.rand(-0.15, 0.15), "brow_t": r.rand(-0.12, 0.12), "brow_arch": r.rand(-0.5, 0.5),
		"brow_h": r.rand(-1.0, 1.0), "jaw": r.rand(-0.05, 0.05), "chin": r.rand(-0.12, 0.12), "cheek": r.rand(-0.15, 0.15),
	}
	var wmul: float = _gain(float(f["rx_mul"])) * (1.0 + float(w["rx_add"]) * 0.05) * (1.0 + float(ind["face_w"]))
	var lmul: float = _gain(float(f["ry_mul"])) * (1.0 + float(ind["face_l"])) * float(ag["len"])
	var jaw: float = _gain(float(f["jaw_mul"])) * float(w["jaw_w"]) * (1.0 + float(ind["jaw"])) * float(ag["jaw"])
	var cheek: float = _gain_abs(float(f["cheek"]), 0.4) + float(ind["cheek"]) + float(ag["cheek"])
	var chin_k: float = (1.0 + float(ind["chin"])) * float(ag["chin"])
	var lw: float = ag["lower_w"]
	var length: float = (FACE_LEN_F if female else FACE_LEN_M) * lmul
	var profile: Array
	if female:
		profile = [[0.03, 34.0], [0.15, 47.5], [0.32, 49.5], [0.47, 49.5 + cheek * 2.2], [0.62, 47.5 * lerpf(1.0, jaw, 0.3) * lw],
			[0.75, 41.5 * jaw * lw], [0.87, 30.0 * jaw * lw], [0.955, 15.5 * chin_k]]
	else:
		profile = [[0.03, 35.0], [0.15, 48.5], [0.32, 50.5], [0.47, 51.0 + cheek * 2.2], [0.62, 50.0 * lerpf(1.0, jaw, 0.4) * lw],
			[0.77, 48.0 * jaw * lw], [0.89, 38.0 * jaw * lw], [0.97, 23.0 * jaw * chin_k]]
	# a turned head: the far side (turn direction) narrows, the near side widens
	var right: PackedVector2Array = []
	var left: PackedVector2Array = []
	for pr: Array in profile:
		var hw: float = float(pr[1])
		if float(pr[0]) < 0.9:
			hw *= wmul
		var y: float = FACE_TOP + float(pr[0]) * length
		right.append(Vector2(CX + hw * (1.0 - yaw * 0.12), y))
		left.append(Vector2(CX - hw * (1.0 + yaw * 0.12), y))
	right = r.jitter(right, 0.7)
	left = r.jitter(left, 0.7)
	var chin: Vector2 = Vector2(CX + yaw * 3.0 + r.rand(-0.8, 0.8), FACE_TOP + length)
	var pts: PackedVector2Array = [Vector2(CX + yaw * 2.0, FACE_TOP)]
	pts.append_array(right)
	pts.append(chin)
	for i in range(left.size() - 1, -1, -1):
		pts.append(left[i])

	var eye_y: float = FACE_TOP + (EYE_LINE + float(ag["eye_line"])) * length
	var ew: float = (EYE_W_F if female else EYE_W_M) * _gain(float(f["eye_w"])) * float(w["eye_w"]) * (1.0 + float(ind["eye_w"])) * minf(float(et["w"]) * float(ag["eye"]), EYE_W_CAP)
	var eye_dx: float = ew * 1.95 * lerpf(1.0, wmul, 0.6) * (1.0 + float(ind["gap"])) + float(f["eye_gap"]) * 4.0
	# a blink closes the lids: the opening collapses to a thin slit
	var blink: float = float(ctx.get("blink", 0.0))
	var eh: float = (EYE_H_F if female else EYE_H_M) * _gain(float(f["eye_open"])) * float(w["eye_open"]) * float(e["lid"]) * (1.0 + float(ind["eye_h"])) * minf(float(et["open"]) * float(ag["eye"]), EYE_OPEN_CAP) * (1.0 - blink * 0.93)
	var nose_tip_y: float = eye_y + (NOSE_LEN_F if female else NOSE_LEN_M) * length * _gain(float(f["nose_len"])) * (1.0 + float(ind["nose_l"])) * float(ag["nose"])
	var mouth_y: float = nose_tip_y + MOUTH_BELOW_NOSE * length * float(ag["mouth_gap"])
	var fx: float = CX + yaw * 6.0
	var iris: Color = IRIS_COLOURS[int(tr["iris"])]
	return {
		"pts": pts, "d": OrganicPathRenderer.smooth_closed(pts), "right": right, "left": left,
		"top": Vector2(CX, FACE_TOP), "chin": chin, "length": length, "wmul": wmul, "lmul": lmul, "jaw": jaw, "cheek": cheek,
		"temple_hw": 47.5 * wmul, "skull_hw": (50.0 if female else 51.5) * wmul, "jaw_hw": (41.5 if female else 48.0) * wmul * jaw * lw,
		"eye_y": eye_y, "eye_dx": eye_dx, "ew": ew, "eh": eh, "iris": iris, "ind": ind,
		"fx": fx, "nose_x": fx + yaw * 3.0, "mouth_x": fx + yaw * 1.5, "yaw": yaw,
		"eye_type": et, "lip_type": lt, "age": ag,
		"brow_y": eye_y - (13.0 if female else 10.0) - float(e["brow"]) + float(ind["brow_h"]) + float(et["brow_dy"]),
		"nose_tip_y": nose_tip_y, "mouth_y": mouth_y,
		"mouth_hw": eye_dx * (0.62 if female else 0.68) * float(w["mouth_w"]) * (1.0 + float(ind["mouth"])) * float(lt["w"]),
		"crown_y": FACE_TOP - 31.0 * lmul,
	}


## Centre x and half-width of one eye; the far eye of a turned head is narrower.
func _eye_geo(g: Dictionary, side: float) -> Vector2:
	var yaw: float = g["yaw"]
	var far: float = side * yaw
	var dx: float = float(g["eye_dx"]) * (1.0 - far * 0.14)
	return Vector2(float(g["fx"]) + side * dx, float(g["ew"]) * (1.0 - far * 0.18))


# ==============================================================================
# EARS (drawn before the face so the cheek overlaps their root)
# ==============================================================================
## Both ears, from the brow line to the nose base. They join the face mask, so the face's
## soft shading falls on them too.
func draw_ears(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	r.begin_crisp()
	var y0: float = float(g["brow_y"]) + 2.0
	var y1: float = float(g["nose_tip_y"]) + 2.0
	var hw: float = float(g["skull_hw"]) - 3.0
	var yaw: float = g["yaw"]
	for side: float in [-1.0, 1.0]:
		var x0: float = CX + side * hw * (1.0 - side * yaw * 0.12)
		var hgt: float = y1 - y0
		# "pointed" (races.json ears): the upper rim runs out to a long tip; same point count,
		# so the jitter draws the same random numbers as a round ear.
		var pointed: bool = str(ctx.get("ears", "round")) == "pointed"
		var rim: Vector2 = Vector2(x0 + side * 30.0, y0 - 13.0) if pointed else Vector2(x0 + side * 5.5, y0 - 1.0)
		var ear: PackedVector2Array = r.jitter(PackedVector2Array([
			Vector2(x0, y0 + 2.0), rim, Vector2(x0 + side * 8.5, y0 + hgt * 0.25),
			Vector2(x0 + side * 7.0, y0 + hgt * 0.62), Vector2(x0 + side * 3.6, y1), Vector2(x0 - side * 1.0, y1 - 3.0)]), 0.5)
		var ear_col: String = OrganicPathRenderer.hex(sk["mid"] if side < 0.0 else sk["sh"])
		if pointed:
			# the tip reaches past the face mask, so it is drawn unmasked
			r.fill(OrganicPathRenderer.smooth_closed(ear), ear_col)
		else:
			r.fill_masked(OrganicPathRenderer.smooth_closed(ear), ear_col, "face")
		r.ribbon(PackedVector2Array([Vector2(x0 + side * 5.0, y0 + 3.0), Vector2(x0 + side * 6.0, y0 + hgt * 0.4), Vector2(x0 + side * 3.6, y0 + hgt * 0.72)]), 0.3, 2.0, 0.3, OrganicPathRenderer.hex(sk["deep"]), 0.5)
		r.ribbon(PackedVector2Array([Vector2(x0 + side * 7.0, y0 + 2.0), Vector2(x0 + side * 8.0, y0 + hgt * 0.3), Vector2(x0 + side * 6.5, y0 + hgt * 0.55)]), 0.2, 1.2, 0.2, OrganicPathRenderer.hex(sk["hi"]), 0.4 if side < 0.0 else 0.2)
	g["ear_y"] = (y0 + y1) * 0.5
	g["ear_x"] = hw + 4.0


# ==============================================================================
# FACE
# ==============================================================================
## Face skin, soft planes of light and shadow, features and marks.
func draw(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var s: PainterlyShadingRenderer = ctx["s"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	r.begin_crisp()
	r.fill_masked(g["d"], r.linear(sk["hi"], sk["mid"], Vector2(CX - 34.0, FACE_TOP + 16.0), Vector2(CX + 26.0, float(g["chin"].y))), "face")
	r.begin_soft("face", SOFT_RES)
	_soft_light(ctx)
	r.begin_soft("face", SEMI_SOFT_RES)
	_semi_soft_shadows(ctx)
	s.contour_strokes(g["pts"], sk["hi"], sk["sh"], CX, 14)
	_marks_under(ctx)
	r.begin_crisp()
	s.lost_and_found_line(g["pts"], sk["line"], 0.75, CX)
	for side: float in [-1.0, 1.0]:
		_eye(ctx, side)
	for side: float in [-1.0, 1.0]:
		_brow(ctx, side)
	_furrow(ctx)
	_nose(ctx)
	_mouth(ctx)
	_speculars(ctx)
	_tears(ctx)
	_marks_over(ctx)
	if int(ctx.get("wounds", 0)) > 0:
		draw_wounds(ctx)

## Battle damage, drawn over the finished face: flushed, grimy skin, a bruise, a black eye
## and a split brow over the wound side, scratches across the cheek and nose, blood running
## down the brow and out of the nose and mouth, plus dark blood drops on the clothes.
## `ctx["wounds"]` 1 = hurt .. 3 = critical picks how much is drawn.
const WOUND_BRUISE: Color = Color("#5b2f5e")
const WOUND_BRUISE_DEEP: Color = Color("#3a1c3e")
const WOUND_FRESH: Color = Color("#a8231f")
const WOUND_CLOT: Color = Color("#6b1512")
const WOUND_DRY: Color = Color("#451311")
const WOUND_DIRT: Color = Color("#7a6148")

func draw_wounds(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	var sev: int = clampi(int(ctx.get("wounds", 1)), 1, 5)
	var w: float = clampf(float(sev) / 3.0, 0.34, 1.0)
	var ey: float = g["eye_y"]
	var ew: float = g["ew"]
	var nx: float = g["nose_x"]
	var nt: float = g["nose_tip_y"]
	var mx: float = g["mouth_x"]
	var my: float = g["mouth_y"]
	var mhw: float = g["mouth_hw"]
	var chin: Vector2 = g["chin"]
	var hit: Vector2 = _eye_geo(g, 1.0) + Vector2(ew * 0.95 + 6.0, -3.0)

	# flushed and grimy: the skin of someone just beaten
	r.begin_soft("face", SEMI_SOFT_RES)
	r.soft_blob(ZONE_RED.lerp(WOUND_FRESH, 0.35), hit, 26.0, 18.0, 0.0, 0.30 * w)
	r.soft_blob(ZONE_RED, Vector2(CX - 14.0, ey + 30.0), 26.0, 20.0, 0.0, 0.20 * w)
	r.soft_blob(WOUND_DIRT.lerp(sk["mid"], 0.45), Vector2(CX - 16.0, ey + 8.0), 20.0, 12.0, -15.0, 0.22 * w)
	r.soft_blob(WOUND_DIRT.lerp(sk["mid"], 0.5), Vector2(CX + 20.0, chin.y - 26.0), 16.0, 12.0, 20.0, 0.18 * w)
	r.begin_soft("face", SOFT_RES)
	r.soft_blob(WOUND_BRUISE, hit, 22.0, 15.0, -12.0, 0.55 * w)
	r.soft_blob(WOUND_BRUISE_DEEP, hit + Vector2(0, 2.0), 17.0, 11.0, -12.0, 0.30 * w)
	if sev >= 2:
		r.soft_blob(WOUND_BRUISE, Vector2(CX - 24.0, ey - 4.0), 12.0, 9.0, 0.0, 0.35 * w)
		r.soft_blob(WOUND_BRUISE.lerp(sk["sh"], 0.4), Vector2(chin.x - 8.0, chin.y - 12.0), 12.0, 8.0, 10.0, 0.30 * w)
		r.soft_blob(WOUND_FRESH, Vector2(nx + 4.0, nt - 2.0), 7.0, 5.0, 0.0, 0.30)
	r.begin_crisp()
	r.fill_masked(OrganicPathRenderer.smooth_closed(_puff(hit, ey + 1.0, ew, sev)), OrganicPathRenderer.hex(WOUND_BRUISE.lerp(sk["mid"], 0.18)), "face", 0.42)

	# a black eye: the lid swells and darkens
	var eg: Vector2 = _eye_geo(g, 1.0)
	var lash_c: String = OrganicPathRenderer.hex(Color(ctx["hair"]["deep"]).darkened(0.25))
	r.fill(OrganicPathRenderer.smooth_closed(PackedVector2Array([
		Vector2(eg.x - eg.y * 0.9, ey + 1.0), Vector2(eg.x - eg.y * 0.3, ey - 3.0 * w - 1.0),
		Vector2(eg.x + eg.y * 0.5, ey - 2.4 * w), Vector2(eg.x + eg.y * 1.4, ey + 1.5),
		Vector2(eg.x + eg.y * 0.4, ey + 3.0), Vector2(eg.x - eg.y * 0.5, ey + 3.0)])),
		OrganicPathRenderer.hex(Color(sk["sh"]).lerp(WOUND_BRUISE, 0.55)), 0.85)
	r.ribbon(PackedVector2Array([Vector2(eg.x - eg.y * 0.95, ey + 0.4), Vector2(eg.x - eg.y * 0.2, ey - 1.4 * w), Vector2(eg.x + eg.y * 1.15, ey + 0.6)]),
		1.1, 2.0, 0.6, lash_c, 0.75, 0.5)

	# a split brow on the wound side, and a cut on the other brow at higher severity
	r.ribbon(PackedVector2Array([_brow_point(g, 1.0, 0.15), _brow_point(g, 1.0, 0.45), _brow_point(g, 1.0, 0.75)]),
		1.2, 2.4, 1.0, OrganicPathRenderer.hex(WOUND_FRESH), 0.9, 0.5)
	for k in range(2):
		var bp: Vector2 = _brow_point(g, 1.0, 0.42 + 0.2 * float(k))
		r.ribbon(PackedVector2Array([bp + Vector2(-1.5, -1.5), bp + Vector2(1.8, 1.8)]), 0.3, 0.9, 0.2, "#ffffff", 0.45, 0.5)
	if sev >= 2:
		r.ribbon(PackedVector2Array([_brow_point(g, -1.0, 0.3), _brow_point(g, -1.0, 0.6)]), 1.0, 1.6, 0.6, OrganicPathRenderer.hex(WOUND_FRESH), 0.8, 0.5)

	# scratches across the cheek, and a scuffed nose and cheek
	_scratch(r, Vector2(CX + 16.0, ey + 10.0), Vector2(-1.0, 1.3), 22.0, w)
	_scratch(r, Vector2(CX + 27.0, ey + 20.0), Vector2(-1.0, 0.9), 15.0, w)
	if sev >= 2:
		_scratch(r, Vector2(nx + 2.0, nt), Vector2(-0.7, 1.0), 13.0, 1.0)
		_scratch(r, Vector2(CX - 20.0, ey + 24.0), Vector2(0.9, 1.1), 14.0, 1.0)
		r.ellipse(Vector2(nx + 3.0, nt - 0.5), 2.6, 1.9, OrganicPathRenderer.hex(WOUND_FRESH), 0.55)
	if sev >= 3:
		_scratch(r, Vector2(mx + mhw + 3.0, my - 2.0), Vector2(-0.2, 1.0), 16.0, 1.0)
		_scratch(r, Vector2(CX + 8.0, chin.y - 16.0), Vector2(-1.0, 0.6), 12.0, 1.0)

	# split lower lip, blood in the mouth line
	r.ribbon(PackedVector2Array([Vector2(mx + mhw * 0.55, my - 0.6), Vector2(mx + mhw * 0.35, my + 1.4), Vector2(mx + mhw * 0.6, my + 3.0)]),
		0.4, 1.1, 0.3, OrganicPathRenderer.hex(WOUND_CLOT), 0.85, 0.5)
	r.ribbon(PackedVector2Array([Vector2(mx - mhw * 0.75, my - 0.4), Vector2(mx + mhw * 0.2, my + 0.6), Vector2(mx + mhw * 0.85, my - 0.2)]),
		0.4, 1.0, 0.3, OrganicPathRenderer.hex(WOUND_CLOT), 0.5 + 0.3 * w, 0.5)

	# blood: out of the nose, from the split lip and the brow, down the jaw
	var nose_run: PackedVector2Array = [Vector2(nx + 2.5, nt + 1.0), Vector2(nx + 3.5, nt + 7.0), Vector2(nx + 2.0, nt + 15.0 + 6.0 * w)]
	r.ribbon(nose_run, 1.4, 1.2, 0.4, OrganicPathRenderer.hex(WOUND_FRESH), 0.9, 0.5)
	r.ellipse(nose_run[2] + Vector2(0.2, 1.6), 1.1, 1.5, OrganicPathRenderer.hex(WOUND_CLOT), 0.85)
	var mouth_run: PackedVector2Array = [Vector2(mx + mhw * 0.62, my + 2.0), Vector2(mx + mhw * 0.7, my + 8.0), Vector2(mx + mhw * 0.55, my + 15.0 * w + 4.0)]
	r.ribbon(mouth_run, 1.6, 1.3, 0.4, OrganicPathRenderer.hex(WOUND_FRESH), 0.85, 0.5)
	r.ellipse(mouth_run[2] + Vector2(0.0, 1.6), 1.2, 1.6, OrganicPathRenderer.hex(WOUND_CLOT), 0.8)
	var brow_run: PackedVector2Array = [Vector2(CX + 20.0, ey - 12.0), Vector2(CX + 23.0, ey - 1.0), Vector2(CX + 21.0, ey + 9.0 + 5.0 * w)]
	r.ribbon(brow_run, 1.2, 1.0, 0.4, OrganicPathRenderer.hex(WOUND_FRESH), 0.8, 0.5)
	if sev >= 3:
		# running down the jaw and the neck onto the clothes
		r.ribbon(PackedVector2Array([Vector2(chin.x + 9.0, chin.y - 9.0), Vector2(chin.x + 13.0, chin.y + 2.0), Vector2(chin.x + 11.0, chin.y + 14.0)]),
			1.6, 2.2, 1.0, OrganicPathRenderer.hex(WOUND_FRESH), 0.8, 0.5)
		r.ribbon(PackedVector2Array([Vector2(chin.x - 6.0, chin.y - 4.0), Vector2(chin.x - 10.0, chin.y + 8.0), Vector2(chin.x - 8.0, chin.y + 20.0)]),
			1.2, 1.6, 0.7, OrganicPathRenderer.hex(WOUND_CLOT), 0.75, 0.5)

	# dried-blood spatter across the face
	for k in range(sev * 3):
		var p: Vector2 = Vector2(r.rand(CX - 36.0, CX + 40.0), r.rand(ey - 14.0, chin.y - 6.0))
		r.ellipse(p, r.rand(0.5, 1.5) * w, r.rand(0.4, 1.1) * w, OrganicPathRenderer.hex(WOUND_CLOT if k % 3 else WOUND_DRY), 0.7)
	if sev >= 4:
		draw_heavy_gore(ctx, sev >= 5)

## Wounds past zero HP: the face is broken open. Deep gashes with the fat and bone showing,
## a torn cheek, a broken nose, blood sheeting down the whole face and a far more violent
## spatter. [param critical] (crippled) splits the lip to the jaw and exposes the skull.
func draw_heavy_gore(ctx: Dictionary, critical: bool) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	var ey: float = g["eye_y"]
	var ew: float = g["ew"]
	var nx: float = g["nose_x"]
	var nt: float = g["nose_tip_y"]
	var mx: float = g["mouth_x"]
	var my: float = g["mouth_y"]
	var mhw: float = g["mouth_hw"]
	var chin: Vector2 = g["chin"]
	var fx: float = g["fx"]
	var jhw: float = g["jaw_hw"]
	var bone: String = OrganicPathRenderer.hex(Color("#e6d7b4"))
	var fat: String = OrganicPathRenderer.hex(Color("#f0d47a"))
	var gash_c: String = OrganicPathRenderer.hex(WOUND_CLOT)

	# a raw wet flush over the whole face
	r.begin_soft("face", SEMI_SOFT_RES)
	r.soft_blob(WOUND_FRESH, Vector2(fx, ey + 20.0), 34.0, 30.0, 0.0, 0.22)
	r.begin_crisp()

	# deep cheek gash: split skin, fat at the edges, pink meat inside, bone at the bottom
	var gash: PackedVector2Array = [Vector2(CX + 12.0, ey + 6.0), Vector2(CX + 4.0, ey + 26.0), Vector2(CX - 1.0, ey + 46.0)]
	r.ribbon(gash, 5.0, 6.5, 3.0, OrganicPathRenderer.hex(Color("#c0453f")))
	r.ribbon(PackedVector2Array([gash[0] + Vector2(3.0, 0.0), gash[1] + Vector2(3.4, 0.0), gash[2] + Vector2(1.6, 0.0)]), 1.6, 2.0, 0.8, fat, 0.95)
	r.ribbon(PackedVector2Array([gash[0] - Vector2(2.4, 0.0), gash[1] - Vector2(2.8, 0.0), gash[2] - Vector2(1.4, 0.0)]), 1.4, 1.8, 0.7, fat, 0.85)
	r.ribbon(gash, 0.6, 1.0, 0.4, gash_c, 0.9)
	if critical:
		r.ribbon(PackedVector2Array([gash[1], gash[1] + Vector2(-12.0, 6.0), gash[1] + Vector2(-20.0, 16.0)]), 3.2, 4.2, 1.6, gash_c, 0.9)
		r.ribbon(PackedVector2Array([gash[1], gash[1] + Vector2(-12.0, 6.0), gash[1] + Vector2(-20.0, 16.0)]), 0.7, 1.1, 0.4, fat, 0.9)

	# forehead split open to the bone
	var skull: PackedVector2Array = [Vector2(CX + 26.0, ey - 26.0), Vector2(CX + 14.0, ey - 22.0), Vector2(CX + 2.0, ey - 26.0)]
	r.ribbon(skull, 4.4, 5.6, 3.2, OrganicPathRenderer.hex(Color("#b03a34")))
	r.ribbon(OrganicPathRenderer.shifted(skull, Vector2(0, 0.8)), 1.6, 2.2, 1.2, bone, 0.95)
	r.ribbon(skull, 0.5, 0.9, 0.4, gash_c, 0.9)

	# nose broken sideways, torn cheek under the black eye
	r.ellipse(Vector2(nx, nt), 3.4, 2.6, OrganicPathRenderer.hex(Color("#a8362f")), 0.9)
	r.ribbon(PackedVector2Array([Vector2(nx, nt + 2.0), Vector2(nx - 2.0, nt + 8.0), Vector2(nx - 5.0, nt + 13.0)]), 1.8, 1.4, 0.6, gash_c, 0.85)
	r.ellipse(Vector2(CX + 26.0, ey + 16.0), 6.0, 4.2, OrganicPathRenderer.hex(Color("#8f2a24")), 0.55)

	# split lip runs into the jaw on a crippled face
	r.ribbon(PackedVector2Array([Vector2(mx + mhw * 0.5, my - 1.0), Vector2(mx + mhw * 0.2, my + 4.0), Vector2(mx + mhw * 0.4, my + 12.0 + (8.0 if critical else 0.0))]),
		1.6, 2.4, 0.8, OrganicPathRenderer.hex(Color("#9e2c26")), 0.9)
	r.ribbon(PackedVector2Array([Vector2(mx + mhw * 0.2, my + 4.0), Vector2(mx + mhw * 0.2, my + 4.0)]), 0.4, 0.8, 0.4, bone, 0.6)

	# blood sheets: from every wound, off the chin, across the neck
	for i in range(4):
		var a: Vector2 = [Vector2(CX - 4.0, ey + 20.0), Vector2(CX + 22.0, ey + 10.0), Vector2(CX + 8.0, ey - 24.0), Vector2(nx - 3.0, nt + 4.0)][i]
		var run: PackedVector2Array = [a, a + Vector2(r.rand(-3.0, 3.0), 16.0), a + Vector2(r.rand(-6.0, 6.0), 34.0 + r.rand(0.0, 18.0))]
		r.ribbon(run, 2.2, 1.6, 0.5, OrganicPathRenderer.hex(WOUND_FRESH if i % 2 == 0 else WOUND_CLOT), 0.8)
		r.ellipse(run[2] + Vector2(0.0, 1.8), 1.4, 1.9, OrganicPathRenderer.hex(WOUND_CLOT), 0.85)
	r.ribbon(PackedVector2Array([Vector2(chin.x - 10.0, chin.y - 6.0), Vector2(chin.x - 4.0, chin.y + 10.0), Vector2(chin.x - 6.0, chin.y + 30.0)]),
		3.0, 3.8, 1.4, OrganicPathRenderer.hex(WOUND_FRESH), 0.75)
	r.ribbon(PackedVector2Array([Vector2(chin.x + 12.0, chin.y - 10.0), Vector2(chin.x + 15.0, chin.y + 6.0), Vector2(chin.x + 12.0, chin.y + 24.0)]),
		2.2, 2.8, 1.0, OrganicPathRenderer.hex(WOUND_CLOT), 0.7)

	# violent spatter over everything
	for k in range(34 if critical else 22):
		var p: Vector2 = Vector2(r.rand(CX - 44.0, CX + 46.0), r.rand(ey - 26.0, chin.y + 2.0))
		r.ellipse(p, r.rand(0.6, 2.4), r.rand(0.5, 1.7), OrganicPathRenderer.hex(WOUND_CLOT if k % 4 else WOUND_DRY), 0.8)
	if critical:
		# a hanging strip of skin and exposed jawbone at the edge of the cheek
		r.ribbon(PackedVector2Array([Vector2(CX + 30.0, ey + 12.0), Vector2(CX + 34.0, ey + 22.0), Vector2(CX + 31.0, ey + 30.0)]),
			3.0, 2.2, 0.6, OrganicPathRenderer.hex(Color("#c9836f")), 0.9)
		r.ribbon(PackedVector2Array([Vector2(chin.x - jhw * 0.9, chin.y - 4.0), Vector2(chin.x - jhw * 0.6, chin.y - 8.0)]), 1.2, 1.6, 0.6, bone, 0.7)

## Blood drops landing on the clothes (called by the composer after the garment).
func draw_blood_drops(ctx: Dictionary, drops: int) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var chin: Vector2 = (ctx["g"] as Dictionary)["chin"]
	for k in range(drops):
		var p: Vector2 = Vector2(r.rand(CX - 46.0, CX + 46.0), r.rand(chin.y + 12.0, chin.y + 62.0))
		var len_k: float = r.rand(2.0, 6.0)
		r.ribbon(PackedVector2Array([p, p + Vector2(r.rand(-1.0, 1.0), len_k)]), 1.4, 1.8, 0.5, OrganicPathRenderer.hex(WOUND_FRESH), 0.85, 0.5)
		r.ellipse(p + Vector2(0, len_k + 1.2), 1.2, 1.5, OrganicPathRenderer.hex(WOUND_CLOT), 0.8)

## The swollen lower lid of the black eye.
func _puff(c: Vector2, y: float, ew: float, sev: int) -> PackedVector2Array:
	var a: float = 2.0 + float(sev)
	return PackedVector2Array([
		Vector2(c.x - ew * 0.9, y + 3.0), Vector2(c.x - ew * 0.5, y + 6.0 + a), Vector2(c.x + ew * 0.3, y + 6.6 + a),
		Vector2(c.x + ew * 1.1, y + 4.0), Vector2(c.x + ew * 0.5, y + 1.6), Vector2(c.x - ew * 0.4, y + 1.4)])

## A point along one brow, fraction t from the inner (0) to the outer (1) end.
func _brow_point(g: Dictionary, side: float, t: float) -> Vector2:
	var eg: Vector2 = _eye_geo(g, side)
	return Vector2(eg.x + side * lerpf(eg.y * 0.75, eg.y * 1.5, t), float(g["eye_y"]) - 11.0 - sin(t * PI) * 2.6)

func _scratch(r: OrganicPathRenderer, a: Vector2, dir: Vector2, length: float, depth: float) -> void:
	var d: Vector2 = dir.normalized()
	var b: Vector2 = a + d * length
	var mid: Vector2 = a.lerp(b, 0.5) + Vector2(r.rand(-1.0, 1.0), r.rand(-1.0, 1.0))
	r.ribbon(PackedVector2Array([a, mid, b]), 0.3, 0.95 * depth + 0.35, 0.2, OrganicPathRenderer.hex(WOUND_FRESH), 0.85, 0.5)
	r.ribbon(OrganicPathRenderer.shifted(PackedVector2Array([a, mid, b]), Vector2(0.7, 0.4)), 0.2, 0.4 * depth + 0.2, 0.2, "#ffffff", 0.4, 0.5)
	r.ellipse(b, 0.9, 0.7, OrganicPathRenderer.hex(WOUND_CLOT), 0.55)


## Broad, melting light and colour: zones, sockets, cheek planes, blush, pallor, age.
func _soft_light(ctx: Dictionary) -> void:
	var s: PainterlyShadingRenderer = ctx["s"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	var f: Dictionary = ctx["f"]
	var w: Dictionary = ctx["w"]
	var e: Dictionary = ctx["e"]
	var female: bool = ctx["female"]
	var chin: Vector2 = g["chin"]
	var ey: float = g["eye_y"]
	var by: float = g["brow_y"]
	var ty: float = g["nose_tip_y"]
	var my: float = g["mouth_y"]
	var thw: float = g["temple_hw"]
	var jhw: float = g["jaw_hw"]
	var fx: float = g["fx"]
	var cheek: float = g["cheek"]
	var mature: float = float(g["age"]["mature"])
	s.glow(ZONE_GOLD, Vector2(CX - 4.0, FACE_TOP + 20.0), thw * 1.0, 22.0, 0.0, 0.16)
	s.glow(ZONE_RED, Vector2(fx, (ey + my) * 0.5), thw * 0.95, 24.0, 0.0, 0.12)
	s.glow(ZONE_COOL, Vector2(fx, (my + chin.y) * 0.5 + 2.0), jhw * 1.0, 18.0, 0.0, 0.10 if female else 0.22)
	s.glow(sk["deep"], Vector2(CX + thw * 0.95, (ey + my) * 0.5), thw * 0.45, (chin.y - FACE_TOP) * 0.6, 0.0, 0.55)
	s.glow(sk["hi"], Vector2(CX - thw * 0.4, ey - 6.0), thw * 0.5, 34.0, -10.0, 0.42)
	var ridge: float = _gain_abs(float(f["ridge"]), 0.3) * (1.0 if female else 1.7) + maxf(mature, 0.0) * 0.3
	s.glow(sk["hi"], Vector2(fx - float(g["eye_dx"]) * 0.9, by - 3.0), 14.0, 4.0, -4.0, 0.22 + ridge * 0.08)
	for side: float in [-1.0, 1.0]:
		var eg: Vector2 = _eye_geo(g, side)
		var dark: float = 1.0 if side > 0.0 else 0.7
		s.glow(sk["sh"], Vector2(eg.x, ey - 2.0), eg.y * 1.5, 8.0 + ridge * 2.0, 0.0, (0.38 + ridge * 0.12) * dark)
		s.glow(sk["deep"], Vector2(eg.x - side * eg.y * 0.95, ey - 4.0), 4.5, 6.0, 0.0, 0.30 * dark)
	s.glow(sk["sh"], Vector2(CX - thw * 0.92, by - 4.0), 8.0, 15.0, 0.0, 0.2)
	s.glow(sk["deep"], Vector2(CX + thw * 0.92, by - 4.0), 8.0, 15.0, 0.0, 0.28)
	s.glow(sk["hi"], Vector2(fx - float(g["eye_dx"]) - 3.0, ey + 12.0), 14.0, 6.0, -18.0, 0.32 + cheek * 0.12)
	var hollow: float = (0.06 if female else 0.16) + cheek * 0.05 + maxf(mature, 0.0) * 0.1
	s.glow(sk["sh"], Vector2(CX - thw * 0.72, ey + 24.0), 8.0, 13.0, 20.0, hollow)
	s.glow(sk["sh"], Vector2(CX + thw * 0.70, ey + 24.0), 9.0, 14.0, -20.0, hollow + 0.06)
	if mature < 0.0:
		for side: float in [-1.0, 1.0]:
			s.glow(sk["hi"], Vector2(fx + side * (float(g["eye_dx"]) + 2.0), ey + 22.0), 14.0, 10.0, 0.0, 0.2)
	s.glow(sk["hi"], Vector2(chin.x - 2.0, chin.y - 8.0), 8.0, 5.5, 0.0, 0.32)
	if not female or mature > 0.0:
		var right: PackedVector2Array = g["right"]
		var left: PackedVector2Array = g["left"]
		var jk: float = 1.0 if not female else 0.5
		s.glow(sk["deep"], right[5] + Vector2(-5, 0), 6.0, 13.0, 0.0, 0.3 * jk)
		s.glow(sk["sh"], left[5] + Vector2(5, 0), 5.0, 11.0, 0.0, 0.16 * jk)
	if g.has("ear_y"):
		for side: float in [-1.0, 1.0]:
			s.glow(ZONE_RED, Vector2(CX + side * float(g["ear_x"]), g["ear_y"]), 5.0, 12.0, 0.0, 0.28)
		s.glow(sk["deep"], Vector2(CX + float(g["ear_x"]), g["ear_y"]), 6.0, 14.0, 0.0, 0.3)
		if float(ctx["hair_geo"].get("back_len", 0.0)) > 0.0:
			for side: float in [-1.0, 1.0]:
				s.glow(Color(ctx["hair"]["deep"]), Vector2(CX + side * float(g["ear_x"]), float(g["ear_y"]) - 4.0), 8.0, 16.0, 0.0, 0.45)
	# realism: occlusion where the hair meets the skin, bounce light from the clothes under
	# the chin, the side locks' cast shadow on the cheeks, the far side of a turned head
	s.glow(sk["deep"], Vector2(CX, FACE_TOP + 2.0), thw * 0.95, 7.0, 0.0, 0.26)
	for side: float in [-1.0, 1.0]:
		s.glow(sk["deep"], Vector2(CX + side * thw * 0.86, FACE_TOP + 16.0), 7.0, 18.0, 0.0, 0.3 if side > 0.0 else 0.2)
	var bounce: Color = Color(ctx["cloth"]["mid"]).lerp(sk["hi"], 0.4)
	s.glow(bounce, Vector2(chin.x, chin.y - 4.0), jhw * 0.7, 5.0, 0.0, BOUNCE_LIGHT)
	if float(ctx["hair_geo"].get("back_len", 0.0)) > 0.0 or int(ctx["gaya"]) == 4:
		for side: float in [-1.0, 1.0]:
			s.glow(Color(ctx["hair"]["deep"]), Vector2(CX + side * thw * 0.92, ey + 18.0), 6.0, 22.0, 0.0, 0.32 if side > 0.0 else 0.2)
	var yaw: float = g["yaw"]
	if absf(yaw) > 0.05:
		s.glow(sk["sh"], Vector2(CX + signf(yaw) * thw * 0.8, ey + 10.0), thw * 0.35, 40.0, 0.0, absf(yaw) * 0.5)
	var lift: float = float(e["lower_lid"])
	var blush: float = (BLUSH_F if female else BLUSH_M) + (0.10 if bool(w["blush"]) else 0.0) + float(e["flush"]) + maxf(-mature, 0.0) * 0.06
	s.glow(BLUSH, Vector2(fx - float(g["eye_dx"]) - 3.0, ey + 17.0 - lift), 14.0, 7.5, 0.0, blush)
	s.glow(BLUSH, Vector2(fx + float(g["eye_dx"]) + 3.0, ey + 17.0 - lift), 13.0, 7.5, 0.0, blush * 0.85)
	s.glow(ZONE_RED, Vector2(float(g["nose_x"]), ty - 4.0), 5.5, 6.0, 0.0, 0.14 + float(e["flush"]) * 0.8)
	if float(e["tears"]) > 0.0:
		for side: float in [-1.0, 1.0]:
			var eg2: Vector2 = _eye_geo(g, side)
			s.glow(ZONE_RED, Vector2(eg2.x, ey + 1.0), eg2.y * 1.2, 7.0, 0.0, 0.25)
	if float(e["pallor"]) > 0.0:
		s.glow(PALLOR, Vector2(CX, (FACE_TOP + chin.y) * 0.5), thw * 1.2, (chin.y - FACE_TOP) * 0.6, 0.0, float(e["pallor"]))
	var bags: float = maxf(float(e["bags"]), 1.0 if bool(w["bags"]) else 0.0) + maxf(mature, 0.0) * 0.25
	if bags > 0.0:
		for side: float in [-1.0, 1.0]:
			var eg3: Vector2 = _eye_geo(g, side)
			s.glow(Color(sk["deep"]).lerp(Color("#6a5a78"), 0.3), Vector2(eg3.x, ey + float(g["eh"]) + 3.5), eg3.y * 0.9, 3.5, 0.0, 0.28 * minf(bags, 1.0))


## Shadow shapes with painted, slightly soft edges.
func _semi_soft_shadows(ctx: Dictionary) -> void:
	var s: PainterlyShadingRenderer = ctx["s"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	var chin: Vector2 = g["chin"]
	var ey: float = g["eye_y"]
	var my: float = g["mouth_y"]
	var thw: float = g["temple_hw"]
	var jhw: float = g["jaw_hw"]
	var right: PackedVector2Array = g["right"]
	var shadow: PackedVector2Array = [
		Vector2(CX + thw * 0.6, FACE_TOP - 2.0), right[1] + Vector2(10, 0), right[3] + Vector2(10, 0), right[5] + Vector2(8, 4), right[7] + Vector2(4, 8),
		chin + Vector2(4, 8), chin + Vector2(-4, 1), Vector2(CX + jhw * 0.42, chin.y - 13.0), Vector2(CX + thw * 0.62, my - 4.0),
		Vector2(CX + thw * 0.74, ey + 12.0), Vector2(CX + thw * 0.70, ey - 6.0), Vector2(CX + thw * 0.78, FACE_TOP + 22.0)]
	s.form_shadow(shadow, Color(sk["sh"]).lerp(sk["deep"], 0.35), 0.78)
	s.crease(PackedVector2Array([Vector2(CX + thw * 0.78, FACE_TOP + 20.0), Vector2(CX + thw * 0.70, ey - 6.0), Vector2(CX + thw * 0.75, ey + 12.0), Vector2(CX + thw * 0.62, my - 4.0), Vector2(CX + jhw * 0.42, chin.y - 12.0)]), sk["deep"], 6.0, 0.2)
	s.crease(PackedVector2Array([right[2] + Vector2(-3, 0), right[4] + Vector2(-3, 0), right[6] + Vector2(-3, 0)]), PainterlyShadingRenderer.warm(sk["sh"], 0.4), 5.0, 0.2)
	# light scattering through the skin: a warm band on the light side of the shadow edge
	s.crease(PackedVector2Array([Vector2(CX + thw * 0.72, FACE_TOP + 22.0), Vector2(CX + thw * 0.64, ey - 6.0), Vector2(CX + thw * 0.69, ey + 12.0), Vector2(CX + thw * 0.56, my - 4.0), Vector2(CX + jhw * 0.34, chin.y - 13.0)]), PainterlyShadingRenderer.sss(sk["mid"]), 5.0, SSS_STRENGTH)
	# cool rim light just inside the shadow-side contour
	s.crease(PackedVector2Array([right[1] + Vector2(-2.5, 0), right[3] + Vector2(-2.5, 0), right[5] + Vector2(-2.5, -1), right[6] + Vector2(-2.0, -2)]), PainterlyShadingRenderer.RIM_LIGHT, 3.0, RIM_STRENGTH)
	var fringe: PackedVector2Array = ctx["hair_geo"].get("fringe", PackedVector2Array())
	if fringe.size() >= 2:
		var cast: PackedVector2Array = [Vector2(fringe[0].x - 8.0, FACE_TOP - 30.0), Vector2(fringe[fringe.size() - 1].x + 8.0, FACE_TOP - 30.0)]
		for i in range(fringe.size() - 1, -1, -1):
			cast.append(fringe[i] + Vector2(2.0, 5.0))
		s.form_shadow(cast, sk["sh"], 0.55, 0.8)
	s.glow(sk["deep"], Vector2(float(g["nose_x"]) + 3.0, float(g["nose_tip_y"]) + 4.0), 6.5, 2.6, 8.0, 0.42)
	s.glow(sk["deep"], Vector2(float(g["mouth_x"]) + 1.0, my + 8.5), 6.5, 2.2, 0.0, 0.36)
	s.glow(sk["sh"], Vector2(chin.x + 1.0, chin.y - 1.5), 10.0, 2.8, 0.0, 0.3)


# ------------------------------------------------------------------------------
# EYES: shaped by the eye type (lid peak, flatness, tilt, opening)
# ------------------------------------------------------------------------------
func _eye(ctx: Dictionary, side: float) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	var hr: Dictionary = ctx["hair"]
	var f: Dictionary = ctx["f"]
	var w: Dictionary = ctx["w"]
	var e: Dictionary = ctx["e"]
	var ind: Dictionary = g["ind"]
	var et: Dictionary = g["eye_type"]
	var female: bool = ctx["female"]
	var eg: Vector2 = _eye_geo(g, side)
	var ex: float = eg.x + r.rand(-0.3, 0.3)
	var ey: float = float(g["eye_y"]) + r.rand(-0.4, 0.4)
	var ew: float = eg.y
	var eh: float = g["eh"]
	var lid_heavy: float = clampf(_gain_abs(float(f["lid"]), 0.0) + float(et["lid"]), 0.0, 1.0)
	var fold: float = clampf(_gain_abs(float(f["fold"]), 0.0), 0.0, 1.0)
	var tilt: float = float(w["eye_tilt"]) * 2.4 + fold * 1.0 + float(ind["tilt"]) + float(et["tilt"])
	var push: float = float(e["lower_lid"]) * 0.75
	var peak: float = et["peak"]
	var flat: float = et["flat"]
	var lower: float = et["lower"]
	var line_c: Color = PainterlyShadingRenderer.cool(sk["mid"], 1.25)
	var lash_c: Color = Color(hr["deep"]).lerp(line_c, 0.4).darkened(0.3)

	var inner: Vector2 = Vector2(ex - side * ew, ey + 0.8)
	var outer: Vector2 = Vector2(ex + side * ew, ey - 0.3 - tilt)
	var top_h: float = eh * (1.0 - lid_heavy * 0.25)
	var up_in: Vector2 = Vector2(ex - side * ew * 0.62, ey - top_h * 0.74 * (1.0 - flat * 0.45))
	var up_peak: Vector2 = Vector2(ex + side * ew * peak, ey - top_h - tilt * clampf(peak, 0.0, 1.0) * 0.5)
	var up_out: Vector2 = Vector2(ex + side * ew * maxf(0.56, peak + 0.3), ey - top_h * (0.86 if female else 0.94) * (1.0 - flat * 0.1) - tilt * 0.65)
	var low_mid: Vector2 = Vector2(ex + side * ew * 0.1, ey + eh * 0.6 * lower - push)
	var low_in: Vector2 = Vector2(ex - side * ew * 0.55, ey + eh * 0.48 * lower - push * 0.6)
	var low_out: Vector2 = Vector2(ex + side * ew * 0.6, ey + eh * 0.45 * lower - push - tilt * 0.4)
	var almond: PackedVector2Array = [inner, up_in, up_peak, up_out, outer, low_out, low_mid, low_in]
	var ad: String = OrganicPathRenderer.smooth_closed(almond, [0, 4])
	var sclera: Color = SCLERA.lerp(sk["mid"], SCLERA_SKIN_TINT)
	if float(e["tears"]) > 0.0:
		sclera = sclera.lerp(Color("#e8b0a8"), 0.3)

	var crease_h: float = top_h + 2.8 + (1.0 - lid_heavy) * 1.0
	var lid_plane: PackedVector2Array = [inner + Vector2(side * 0.5, -0.6), Vector2(ex - side * ew * 0.62, ey - crease_h * 0.86 * (1.0 - flat * 0.3)), Vector2(ex + side * ew * (peak - 0.05), ey - crease_h - 0.8 - tilt * 0.3),
		Vector2(ex + side * ew * 0.62, ey - crease_h * 0.85 - tilt * 0.7), outer + Vector2(side * 1.2, -0.8), up_out, up_peak, up_in]
	r.fill(OrganicPathRenderer.smooth_closed(lid_plane, [0, 4]), OrganicPathRenderer.hex(sk["sh"]), 0.36 + lid_heavy * 0.15)
	r.soft_blob(sk["hi"], Vector2(ex + side * ew * peak * 0.5, ey - top_h - 1.6), ew * 0.45, 1.6, 0.0, 0.3)

	r.fill(ad, OrganicPathRenderer.hex(sclera))
	r.begin_clip(ad)
	r.soft_blob(PainterlyShadingRenderer.cool(sclera, 0.6), inner + Vector2(side * 1.5, -0.5), ew * 0.45, eh, 0.0, 0.55)
	r.soft_blob(PainterlyShadingRenderer.cool(sclera, 0.6), outer + Vector2(-side * 1.5, 0.5), ew * 0.45, eh, 0.0, 0.5)
	r.fill(OrganicPathRenderer.smooth_closed(PackedVector2Array([Vector2(ex - 16.0, ey - 14.0), Vector2(ex + 16.0, ey - 14.0), Vector2(ex + 16.0, ey - top_h * 0.25), Vector2(ex, ey - top_h * 0.45), Vector2(ex - 16.0, ey - top_h * 0.25)])), OrganicPathRenderer.hex(sk["sh"]), 0.5)
	var ir: float = ew * IRIS_OF_EYE_W * float(et["iris"])
	var ic: Vector2 = Vector2(ex + side * 0.4 + float(g["yaw"]) * 1.5 + float(e["gaze_x"]) * ew * GAZE_X, ey - eh * 0.06 - push * 0.15 + float(e["gaze_y"]) * eh * GAZE_Y)
	var iris: Color = g["iris"]
	r.ellipse(ic, ir * 0.95, ir, r.radial(iris.lightened(0.34), iris, iris.darkened(0.7), ic + Vector2(0, ir * 0.3), ir * 1.05))
	for k in range(7):
		var ang: float = PI * 0.15 + float(k) * PI * 0.1
		var d: Vector2 = Vector2(cos(ang), sin(ang))
		r.ribbon(PackedVector2Array([ic + d * ir * 0.42, ic + d * ir * 0.85]), 0.2, 0.7, 0.2, OrganicPathRenderer.hex(iris.lightened(0.45)), 0.3, 0.5)
	r.fill(OrganicPathRenderer.smooth_closed(PackedVector2Array([ic + Vector2(-ir, -ir), ic + Vector2(ir, -ir), ic + Vector2(ir, -ir * 0.1), ic + Vector2(0, -ir * 0.3), ic + Vector2(-ir, -ir * 0.1)])), OrganicPathRenderer.hex(iris.darkened(0.7)), 0.5)
	var pr: float = ir * 0.37 * float(e["pupil"])
	r.ellipse(ic + Vector2(0, 0.2), pr, pr * 1.05, "#0c0806")
	var hl: Vector2 = ic + Vector2(-side * ir * 0.34 - 0.4, -ir * 0.36)
	r.fill(OrganicPathRenderer.smooth_closed(PackedVector2Array([hl + Vector2(-1.2, 0.0), hl + Vector2(0.1, -1.2), hl + Vector2(1.2, 0.0), hl + Vector2(0.0, 1.0)])), "#fbf6ee", 0.92)
	r.soft_blob(Color("#fbf6ee"), ic + Vector2(side * ir * 0.4, ir * 0.42), 1.2, 0.8, 0.0, 0.45)
	r.end_clip()

	r.soft_blob(ZONE_RED.lerp(sk["mid"], 0.4), inner + Vector2(side * 1.6, -0.2), 1.6, 1.2, 0.0, 0.55)
	var lid_line: PackedVector2Array = [inner + Vector2(side * 0.6, -0.3), up_in + Vector2(0, -0.3), up_peak + Vector2(0, -0.3), up_out + Vector2(0, -0.3), outer + Vector2(side * 0.7, -0.2)]
	var lw: float = ((1.9 if female else 1.25) + lid_heavy * 0.6) * (1.0 + flat * 0.25)
	r.ribbon(lid_line, 0.5, lw, lw * (0.95 if female else 0.6) * (1.0 + flat * 0.4), OrganicPathRenderer.hex(lash_c), 0.95, 0.62)
	var lash_n: int = int(round((4.0 if female else 1.0) * float(et["lash"])))
	for k in range(lash_n):
		var base: Vector2 = up_peak.lerp(outer, 0.2 + float(k) * 0.8 / maxf(float(lash_n), 1.0))
		r.ribbon(PackedVector2Array([base, base + Vector2(side * 1.4, -1.6), base + Vector2(side * 2.6, -2.4)]), 0.7, 0.5, 0.0, OrganicPathRenderer.hex(lash_c), 0.75, 0.3)
	if lid_heavy < 0.5:
		r.ribbon(PackedVector2Array([Vector2(ex - side * ew * 0.6, ey - crease_h * 0.84 * (1.0 - flat * 0.3)), Vector2(ex + side * ew * (peak - 0.05), ey - crease_h - 0.8 - tilt * 0.3), Vector2(ex + side * ew * 0.85, ey - crease_h * 0.8 - tilt * 0.7)]), 0.2, 0.9, 0.2, OrganicPathRenderer.hex(line_c), 0.42, 0.45)
	if fold > 0.05:
		r.ribbon(PackedVector2Array([inner + Vector2(side * 4.0, -top_h * 0.95), inner + Vector2(side * 1.2, -top_h * 0.45), inner + Vector2(side * 0.3, 0.3)]), 0.2, 0.8 + fold, 0.3, OrganicPathRenderer.hex(line_c), 0.3 + fold * 0.3, 0.5)
	r.ribbon(PackedVector2Array([low_in + Vector2(0, 0.9), low_mid + Vector2(0, 1.0), outer + Vector2(-side * 2.0, 0.6)]), 0.2, 1.2, 0.2, OrganicPathRenderer.hex(PainterlyShadingRenderer.warm(sk["mid"], 0.45)), 0.45, 0.45)
	r.ribbon(PackedVector2Array([low_mid + Vector2(side * 1.0, 0.2), low_out, outer + Vector2(-side * 0.5, 0.3)]), 0.2, 0.7 * (1.0 + flat * 0.5), 0.4, OrganicPathRenderer.hex(line_c), 0.45 + flat * 0.15, 0.45)
	r.ribbon(PackedVector2Array([Vector2(ex - side * ew * 0.8, ey + eh * lower + 1.5 - push), Vector2(ex, ey + eh * lower + 2.8 - push), Vector2(ex + side * ew * 0.7, ey + eh * lower + 1.4 - push)]), 0.2, 1.8, 0.2, OrganicPathRenderer.hex(sk["sh"]), 0.08 + push * 0.06, 0.45)


# ------------------------------------------------------------------------------
# BROWS
# ------------------------------------------------------------------------------
func _brow(ctx: Dictionary, side: float) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var w: Dictionary = ctx["w"]
	var e: Dictionary = ctx["e"]
	var hr: Dictionary = ctx["hair"]
	var ind: Dictionary = g["ind"]
	var et: Dictionary = g["eye_type"]
	var female: bool = ctx["female"]
	var eg: Vector2 = _eye_geo(g, side)
	var ex: float = eg.x
	var ew: float = eg.y
	var by: float = float(g["brow_y"]) + float(w["brow_y"]) + 2.0
	if side > 0.0:
		by -= float(e["brow_asym"])
	var inner_up: float = float(e["brow_tilt"]) - float(w["brow_in"]) * 1.4 + float(et["brow_tilt"])
	var arch: float = (float(w["brow_arch"]) * 1.8 + float(ind["brow_arch"])) * (1.0 if female else 0.4) + (0.8 if female else 0.0)
	var bw: float = (2.4 if female else 4.4) * (1.0 + float(w["brow_r"]) * 0.6) * (1.0 + float(ind["brow_t"])) * float(g["age"]["brow"])
	var brow: PackedVector2Array = r.jitter(PackedVector2Array([
		Vector2(ex - side * ew * 1.05, by + 1.6 - inner_up), Vector2(ex - side * ew * 0.2, by - 0.8 - arch * 0.5 - inner_up * 0.3),
		Vector2(ex + side * ew * 0.6, by - 0.8 - arch), Vector2(ex + side * ew * (1.2 if female else 1.1), by + (2.4 if female else 1.2))]), 0.25)
	var col: Color = Color(hr["deep"]).lerp(hr["mid"], 0.3)
	if bool(w["gray"]):
		col = col.lerp(Color("#b9b5ae"), 0.5)
	r.ribbon(brow, bw, bw * 0.82, 0.4 if female else 1.2, OrganicPathRenderer.hex(col), 0.62, 0.3)
	var path: PackedVector2Array = OrganicPathRenderer.sample_curve(brow, 16 if female else 20)
	for k in range(path.size() - 1):
		var t: float = float(k) / float(path.size() - 1)
		var p: Vector2 = path[k] + Vector2(0, bw * 0.35 * (1.0 - t))
		var dir: Vector2 = (path[k + 1] - path[k]).normalized()
		var grow: Vector2 = Vector2(0, -1).lerp(dir, clampf(t * 1.6, 0.0, 1.0)).normalized()
		var hl: float = bw * lerpf(1.1, 0.8, t)
		r.ribbon(PackedVector2Array([p, p + grow * hl * 0.5 + Vector2(r.rand(-0.3, 0.3), 0), p + grow * hl]), 0.6, 0.55, 0.0, OrganicPathRenderer.hex(col.darkened(0.15) if k % 2 == 0 else col), 0.55, 0.3)


## Frown lines between the brows (anger, crying).
func _furrow(ctx: Dictionary) -> void:
	var e: Dictionary = ctx["e"]
	var amt: float = float(e["furrow"])
	if amt <= 0.0:
		return
	var s: PainterlyShadingRenderer = ctx["s"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	var by: float = g["brow_y"]
	var fx: float = g["fx"]
	for side: float in [-1.0, 1.0]:
		s.crease(PackedVector2Array([Vector2(fx + side * 3.0, by - 4.0), Vector2(fx + side * 2.2, by + 1.0), Vector2(fx + side * 3.4, by + 5.0)]), sk["sh"], 1.6, 0.4 * amt)
	s.glow(sk["hi"], Vector2(fx, by - 1.0), 2.5, 4.0, 0.0, 0.25 * amt)


# ------------------------------------------------------------------------------
# NOSE
# ------------------------------------------------------------------------------
func _nose(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	var f: Dictionary = ctx["f"]
	var w: Dictionary = ctx["w"]
	var ind: Dictionary = g["ind"]
	var female: bool = ctx["female"]
	var cx: float = g["nose_x"]
	var top_x: float = g["fx"]
	var ey: float = g["eye_y"]
	var by: float = g["brow_y"]
	var ty: float = g["nose_tip_y"]
	var nw: float = (7.6 if female else 9.4) * _gain(float(f["nose_w"])) * float(w["nose"]) * (1.0 + float(ind["nose_w"])) * float(g["age"]["nose_w"])
	var bridge: float = clampf(_gain_abs(float(f["bridge"]), 0.5) + maxf(float(g["age"]["mature"]), 0.0) * 0.15, 0.0, 1.3)
	var flare: float = clampf(_gain_abs(float(f["flare"]), 0.5), 0.0, 1.3)
	r.ribbon(PackedVector2Array([Vector2(top_x - 1.5, by + 3.0), Vector2(lerpf(top_x, cx, 0.4) - 2.0, ey + 6.0), Vector2(lerpf(top_x, cx, 0.75) - 1.8, lerpf(ey, ty, 0.7)), Vector2(cx - 1.0, ty - 4.0)]), 1.4, 2.0 + bridge * 1.2, 0.8, OrganicPathRenderer.hex(sk["hi"]), 0.24 + bridge * 0.22, 0.5)
	r.ribbon(PackedVector2Array([Vector2(top_x + 4.0, ey - 2.0), Vector2(lerpf(top_x, cx, 0.5) + 4.6, lerpf(ey, ty, 0.5)), Vector2(cx + nw * 0.7, ty - 5.0)]), 1.0, 3.4 + bridge * 1.6, 2.2, OrganicPathRenderer.hex(sk["sh"]), 0.26 + bridge * 0.24, 0.6)
	r.soft_blob(sk["hi"], Vector2(cx - 1.3, ty - 3.3), 3.6, 2.8, 0.0, 0.5)
	r.fill(OrganicPathRenderer.smooth_closed(PackedVector2Array([Vector2(cx - nw * 0.42, ty - 0.6), Vector2(cx, ty + 1.6), Vector2(cx + nw * 0.45, ty - 0.8), Vector2(cx + nw * 0.2, ty + 0.4), Vector2(cx - nw * 0.2, ty + 0.5)]), [0, 2]), OrganicPathRenderer.hex(sk["sh"]), 0.65)
	for side: float in [-1.0, 1.0]:
		var dark: float = 1.0 if side > 0.0 else 0.55
		var wing: PackedVector2Array = [Vector2(cx + side * nw * 0.55, ty - 6.5), Vector2(cx + side * nw * (1.0 + flare * 0.2), ty - 2.8), Vector2(cx + side * nw * 0.9, ty + 0.8), Vector2(cx + side * nw * 0.55, ty + 0.4)]
		r.ribbon(wing, 0.3, 1.4 + flare * 0.8, 0.4, OrganicPathRenderer.hex(sk["sh"]), 0.45 * dark, 0.45)
		var nost: Vector2 = Vector2(cx + side * nw * (0.42 + flare * 0.12), ty + 0.6)
		r.ribbon(PackedVector2Array([nost + Vector2(-side * 1.7, -0.3), nost, nost + Vector2(side * 1.3, -0.8)]), 0.4, 1.4, 0.3, OrganicPathRenderer.hex(sk["deep"]), 0.72 * (1.0 if side > 0.0 else 0.85), 0.5)
	_sneer_lines(ctx, cx, top_x, ey, ty, nw)


## Disgust and rage: short creases across the bridge and deeper folds from the nose
## wings toward the mouth, scaled by the expression's `sneer`.
func _sneer_lines(ctx: Dictionary, cx: float, top_x: float, ey: float, ty: float, nw: float) -> void:
	var amt: float = float(ctx["e"]["sneer"])
	if amt <= 0.0:
		return
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	var line_c: String = OrganicPathRenderer.hex(sk["sh"])
	for k in range(3):
		var y: float = ey + 1.5 + float(k) * 2.6
		var x: float = lerpf(top_x, cx, 0.25 + float(k) * 0.12)
		r.ribbon(PackedVector2Array([Vector2(x - 3.2, y + 0.4), Vector2(x, y - 0.5), Vector2(x + 3.2, y + 0.4)]), 0.3, 0.9, 0.3, line_c, 0.5 * amt, 0.5)
		r.ribbon(PackedVector2Array([Vector2(x - 2.6, y - 0.8), Vector2(x + 2.6, y - 0.8)]), 0.2, 0.6, 0.2, OrganicPathRenderer.hex(sk["hi"]), 0.3 * amt, 0.5)
	var mx: float = g["mouth_x"]
	var my: float = g["mouth_y"]
	var mhw: float = float(g["mouth_hw"]) * float(ctx["e"]["mouth_w"])
	for side: float in [-1.0, 1.0]:
		var a: Vector2 = Vector2(cx + side * nw * 1.05, ty - 3.5)
		# arcs out around the cheek, then in to the mouth corner, so the pair never meets in a tent
		r.ribbon(PackedVector2Array([a, a + Vector2(side * 4.2, 2.6), Vector2(mx + side * (mhw + 3.2), my - 2.0), Vector2(mx + side * (mhw + 1.2), my + 0.5)]), 0.5, 1.3, 0.3, line_c, 0.34 * amt, 0.5)


# ------------------------------------------------------------------------------
# MOUTH: lip type sets width, thickness and the bow
# ------------------------------------------------------------------------------
func _mouth(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	var f: Dictionary = ctx["f"]
	var w: Dictionary = ctx["w"]
	var e: Dictionary = ctx["e"]
	var ind: Dictionary = g["ind"]
	var lt: Dictionary = g["lip_type"]
	var female: bool = ctx["female"]
	var cx: float = g["mouth_x"]
	var my: float = g["mouth_y"]
	var hw: float = float(g["mouth_hw"]) * float(e["mouth_w"])
	var curve: float = float(w["mouth"]) * 1.0 + float(e["curve"])
	var sneer: float = float(e["sneer"])
	var asym: float = float(e["asym"])
	var op: float = float(e["open"])
	var lip_k: float = (1.0 + float(ind["lip"])) * (1.0 if female else 0.8)
	var lu: float = (1.8 + _gain_abs(float(f["lip_u"]), 0.5) * 1.9) * lip_k * float(lt["u"])
	var ll: float = (2.8 + _gain_abs(float(f["lip_l"]), 0.6) * 2.8) * lip_k * float(lt["l"])
	var bow: float = lt["bow"]
	var lip: Color = Color(sk["mid"]).lerp(LIP_TINT, LIP_MIX_F if female else LIP_MIX_M)
	var cl: Vector2 = Vector2(cx - hw, my - curve * 0.7)
	var cr: Vector2 = Vector2(cx + hw, my - curve * 0.7 + asym * 0.65)
	var mid_y: float = my + 0.4 - curve * 0.1
	var smile_thin: float = clampf(curve * 0.08, 0.0, 0.35)

	r.soft_blob(sk["sh"], Vector2(cx + 0.8, my - lu - 3.5), 1.8, 3.5, 0.0, 0.22)
	r.ribbon(PackedVector2Array([Vector2(cx - 2.4, my - lu - 6.0), Vector2(cx - 2.0, my - lu - 0.5)]), 0.3, 1.0, 0.3, OrganicPathRenderer.hex(sk["hi"]), 0.28, 0.5)
	if op > 0.3:
		var inside: PackedVector2Array = [cl + Vector2(2.0, 0.2), Vector2(cx, mid_y - 0.3), cr + Vector2(-2.0, 0.2), Vector2(cx + hw * 0.42, mid_y + op * 0.95), Vector2(cx, mid_y + op * 1.2), Vector2(cx - hw * 0.42, mid_y + op * 0.95)]
		r.fill(OrganicPathRenderer.smooth_closed(inside, [0, 2]), "#4a1c1a", 0.95)
		if float(e["teeth"]) > 0.0:
			var teeth: PackedVector2Array = [cl + Vector2(3.6, 0.5), Vector2(cx, mid_y - 0.1), cr + Vector2(-3.6, 0.5), Vector2(cx + hw * 0.35, mid_y + op * 0.42), Vector2(cx, mid_y + op * 0.5), Vector2(cx - hw * 0.35, mid_y + op * 0.42)]
			r.fill(OrganicPathRenderer.smooth_closed(teeth, [0, 2]), r.linear(Color("#e6dccd"), Color("#b9ab9b"), Vector2(cx - hw, 0), Vector2(cx + hw, 0)), 0.82)
			r.soft_blob(Color("#7a3a36"), Vector2(cx, mid_y + op * 0.95), hw * 0.45, op * 0.3, 0.0, 0.5)
		else:
			r.soft_blob(Color("#7a3a36"), Vector2(cx, mid_y + op * 0.85), hw * 0.4, op * 0.35, 0.0, 0.55)
	var up_k: float = sneer * 2.6
	var upper: PackedVector2Array = [cl, Vector2(cx - hw * 0.5, my - lu * (1.0 - smile_thin) - curve * 0.3 - up_k), Vector2(cx - 1.6, my - lu * (0.95 + (bow - 1.0) * 0.1) - up_k * 0.8), Vector2(cx, my - lu * (1.0 - 0.26 * bow) - up_k * 0.6), Vector2(cx + 1.6, my - lu * (0.95 + (bow - 1.0) * 0.1) - up_k * 0.8), Vector2(cx + hw * 0.5, my - lu * (1.0 - smile_thin) - curve * 0.3 + asym * 0.3 - up_k), cr, Vector2(cx, mid_y - up_k * 0.5)]
	r.fill(OrganicPathRenderer.smooth_closed(upper, [0, 6]), OrganicPathRenderer.hex(PainterlyShadingRenderer.cool(lip, 0.38)), 0.92)
	r.ribbon(PackedVector2Array([cl + Vector2(2.0, -1.2), Vector2(cx - hw * 0.5, my - lu - curve * 0.3 - 0.9), Vector2(cx - 1.8, my - lu - 0.8)]), 0.2, 0.9, 0.2, OrganicPathRenderer.hex(sk["hi"]), 0.4, 0.5)
	var lower: PackedVector2Array = [cl + Vector2(1.5, 0.4), Vector2(cx, mid_y + 0.4 + op), cr + Vector2(-1.5, 0.4), Vector2(cx + hw * 0.55, my + ll * 0.82 + op - curve * 0.15), Vector2(cx, my + ll + op), Vector2(cx - hw * 0.55, my + ll * 0.82 + op - curve * 0.15)]
	r.fill(OrganicPathRenderer.smooth_closed(lower, [0, 2]), r.linear(PainterlyShadingRenderer.warm(lip, 0.12), PainterlyShadingRenderer.cool(lip, 0.16), Vector2(0, my), Vector2(0, my + ll + op)), 0.9)
	r.soft_blob(PainterlyShadingRenderer.warm(lip, 0.6), Vector2(cx - 2.5, my + ll * 0.45 + op), 3.2 * minf(float(lt["w"]), 1.1), 1.1, -5.0, 0.55)
	var line_c: Color = PainterlyShadingRenderer.cool(sk["mid"], 1.15)
	r.ribbon(PackedVector2Array([cl + Vector2(-0.6, -0.2), Vector2(cx - hw * 0.5, mid_y + 0.15), Vector2(cx, mid_y), Vector2(cx + hw * 0.5, mid_y + 0.15 + asym * 0.2), cr + Vector2(0.6, -0.2)]), 0.4, 1.0, 0.4, OrganicPathRenderer.hex(line_c), 0.75, 0.5)
	for c: Vector2 in [cl, cr]:
		r.soft_blob(line_c, c + Vector2(0, 0.3), 1.6, 1.3, 0.0, 0.35)
	if curve > 1.0:
		for side: float in [-1.0, 1.0]:
			r.soft_blob(sk["sh"], Vector2(cx + side * (hw + 2.0), my - curve * 0.9), 1.8, 2.6, 0.0, 0.25)


## Small specular glints where skin is oily or wet: nose tip and bridge, forehead,
## cheekbone, chin, the inner corners of the eyes.
func _speculars(ctx: Dictionary) -> void:
	var s: PainterlyShadingRenderer = ctx["s"]
	var g: Dictionary = ctx["g"]
	var ey: float = g["eye_y"]
	var ty: float = g["nose_tip_y"]
	var nx: float = g["nose_x"]
	var fx: float = g["fx"]
	var chin: Vector2 = g["chin"]
	s.specular(Vector2(nx - 1.6, ty - 3.8), 1.4, 1.0, 0.0, 0.6 * SPECULAR_STRENGTH)
	s.specular(Vector2(lerpf(fx, nx, 0.6) - 1.8, lerpf(ey, ty, 0.55)), 0.7, 3.2, 0.0, 0.24 * SPECULAR_STRENGTH)
	s.specular(Vector2(CX - 14.0, FACE_TOP + 24.0), 8.0, 3.5, -8.0, 0.15 * SPECULAR_STRENGTH)
	s.specular(Vector2(fx - float(g["eye_dx"]) - 4.0, ey + 11.0), 4.5, 2.0, -18.0, 0.2 * SPECULAR_STRENGTH)
	s.specular(Vector2(chin.x - 2.0, chin.y - 9.0), 3.6, 1.8, 0.0, 0.17 * SPECULAR_STRENGTH)
	for side: float in [-1.0, 1.0]:
		var eg: Vector2 = _eye_geo(g, side)
		s.specular(Vector2(eg.x - side * eg.y * 0.9, ey + 0.6), 0.7, 0.5, 0.0, 0.5 * SPECULAR_STRENGTH)


## Tears: wet lines from the lower lids down the cheeks, with a bead at the end.
func _tears(ctx: Dictionary) -> void:
	var e: Dictionary = ctx["e"]
	var amt: float = float(e["tears"])
	if amt <= 0.0:
		return
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var ey: float = g["eye_y"]
	var eh: float = g["eh"]
	for side: float in [-1.0, 1.0]:
		var eg: Vector2 = _eye_geo(g, side)
		var start: Vector2 = Vector2(eg.x - side * eg.y * 0.2, ey + eh * 0.7)
		var path: PackedVector2Array = [start, start + Vector2(side * 1.2, 9.0), start + Vector2(side * 0.4, 18.0), start + Vector2(side * 1.6, 26.0)]
		r.ribbon(path, 1.2, 2.0, 1.6, OrganicPathRenderer.hex(TEAR), 0.5 * amt, 0.5)
		r.ribbon(OrganicPathRenderer.shifted(path, Vector2(-side * 0.5, 0)), 0.3, 0.7, 0.3, "#ffffff", 0.7 * amt, 0.5)
		var bead: Vector2 = path[3] + Vector2(0, 2.0)
		r.ellipse(bead, 1.6, 2.0, OrganicPathRenderer.hex(TEAR), 0.7 * amt)
		r.ellipse(bead + Vector2(-0.5, -0.6), 0.5, 0.6, "#ffffff", 0.9 * amt)
		r.ribbon(PackedVector2Array([Vector2(start.x - side * eg.y * 0.6, start.y - 0.5), start, Vector2(start.x + side * eg.y * 0.5, start.y - 0.8)]), 0.3, 0.9, 0.3, "#ffffff", 0.5 * amt, 0.5)


# ------------------------------------------------------------------------------
# CHARACTER MARKS (wajah)
# ------------------------------------------------------------------------------
## Marks painted under the features (in the semi-soft pass, cut by the face mask).
func _marks_under(ctx: Dictionary) -> void:
	var s: PainterlyShadingRenderer = ctx["s"]
	var g: Dictionary = ctx["g"]
	var w: Dictionary = ctx["w"]
	var sk: Dictionary = ctx["skin"]
	var hr: Dictionary = ctx["hair"]
	var ey: float = g["eye_y"]
	var my: float = g["mouth_y"]
	var chin: Vector2 = g["chin"]
	var jhw: float = g["jaw_hw"]
	var fx: float = g["fx"]
	if bool(w["stubble"]) or bool(w["beard"]):
		s.glow(hr["deep"], Vector2(fx, chin.y - 8.0), jhw + 6.0, 16.0, 0.0, 0.16)
		s.glow(hr["deep"], Vector2(fx, my - 6.0), 14.0, 4.0, 0.0, 0.14)
		s.brush_texture(Rect2(fx - jhw, my - 8.0, jhw * 2.0, chin.y - my + 4.0), 22, Vector2(0.1, 1.0), hr["deep"], hr["deep"], 3.0, 0.8)
	if bool(w["wrinkle"]):
		for k in range(2):
			var y: float = FACE_TOP + 14.0 + float(k) * 6.0
			s.crease(PackedVector2Array([Vector2(CX - 18.0, y + 1.0), Vector2(CX - 4.0, y - 1.0), Vector2(CX + 10.0, y + 0.5), Vector2(CX + 20.0, y - 0.5)]), sk["sh"], 1.4, 0.35)
		for side: float in [-1.0, 1.0]:
			var a: Vector2 = Vector2(float(g["nose_x"]) + side * 10.0, float(g["nose_tip_y"]) - 2.0)
			s.crease(PackedVector2Array([a, a + Vector2(side * 4.0, 8.0), Vector2(float(g["mouth_x"]) + side * (float(g["mouth_hw"]) + 3.0), my + 3.0)]), sk["sh"], 2.0, 0.42)
			var eg: Vector2 = _eye_geo(g, side)
			var oc: Vector2 = Vector2(eg.x + side * (eg.y + 3.0), ey)
			for k in range(3):
				s.crease(PackedVector2Array([oc + Vector2(0, -3.0 + float(k) * 3.0), oc + Vector2(side * 5.0, -4.0 + float(k) * 4.0)]), sk["sh"], 0.9, 0.35)
	if bool(w["cleft"]):
		s.crease(PackedVector2Array([chin + Vector2(0.5, -9.0), chin + Vector2(0, -5.0), chin + Vector2(0.3, -2.0)]), sk["sh"], 1.8, 0.4)


## Marks painted over the features: beard and scar.
func _marks_over(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var w: Dictionary = ctx["w"]
	var sk: Dictionary = ctx["skin"]
	var hr: Dictionary = ctx["hair"]
	var my: float = g["mouth_y"]
	var chin: Vector2 = g["chin"]
	var jhw: float = g["jaw_hw"]
	var mhw: float = g["mouth_hw"]
	var mx: float = g["mouth_x"]
	if bool(w["beard"]):
		var beard_c: Color = Color(hr["mid"])
		if bool(w["gray"]):
			beard_c = beard_c.lerp(Color("#c9c5be"), 0.55)
		var b: Dictionary = PainterlyShadingRenderer.ramp(beard_c)
		var beard: PackedVector2Array = r.jitter(PackedVector2Array([
			Vector2(CX - jhw - 4.0, my - 14.0), Vector2(CX - jhw + 2.0, my + 2.0), Vector2(mx - mhw - 1.0, my + 5.0), Vector2(mx, my + 8.0),
			Vector2(mx + mhw + 1.0, my + 5.0), Vector2(CX + jhw - 2.0, my + 2.0), Vector2(CX + jhw + 4.0, my - 14.0),
			Vector2(CX + jhw + 2.0, chin.y - 8.0), Vector2(chin.x + 8.0, chin.y + 12.0), Vector2(chin.x - 4.0, chin.y + 14.0), Vector2(CX - jhw - 2.0, chin.y - 6.0)]), 1.2)
		r.fill(OrganicPathRenderer.smooth_closed(beard, [8, 9]), r.linear(b["mid"], b["sh"], Vector2(CX - 20.0, my), Vector2(CX + 20.0, chin.y + 12.0)))
		for k in range(9):
			var x: float = CX - jhw + 4.0 + float(k) * (jhw * 2.0 - 8.0) / 8.0
			r.ribbon(PackedVector2Array([Vector2(x, my + 6.0), Vector2(x + 1.0, chin.y - 2.0), Vector2(x + (CX - x) * 0.25, chin.y + 9.0)]), 0.3, 1.4, 0.0, OrganicPathRenderer.hex(b["hi"] if k % 3 == 0 else b["deep"]), 0.45, 0.4)
		for side: float in [-1.0, 1.0]:
			r.ribbon(PackedVector2Array([Vector2(mx + side * 1.0, my - 6.0), Vector2(mx + side * mhw * 0.6, my - 5.0), Vector2(mx + side * (mhw + 3.0), my + 1.0)]), 2.6, 3.4, 0.4, OrganicPathRenderer.hex(b["mid"]), 0.95, 0.4)
	if bool(w["scar"]):
		var eg: Vector2 = _eye_geo(g, 1.0)
		var a: Vector2 = Vector2(eg.x + 6.0, float(g["eye_y"]) + 8.0)
		var scar: PackedVector2Array = [a, a + Vector2(-5.0, 9.0), a + Vector2(-9.0, 19.0)]
		r.ribbon(scar, 0.4, 2.6, 0.3, OrganicPathRenderer.hex(Color(sk["hi"]).lerp(Color("#e8a0a0"), 0.35)), 0.85, 0.4)
		r.ribbon(OrganicPathRenderer.shifted(scar, Vector2(1.0, 0.2)), 0.2, 0.8, 0.2, OrganicPathRenderer.hex(sk["deep"]), 0.5, 0.4)
