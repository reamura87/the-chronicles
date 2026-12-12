class_name CharacterComposer
extends RefCounted
## Composes the organic, painterly dialogue portrait from a villager's appearance dict.
## Each villager also gets traits (eye, lip and face-age type; head turn and tilt; neck
## length; body lean) from FaceRenderer.pick_traits, so no two share one face or pose.
## It resolves the appearance exactly as the world sprite does (same keys, same defaults,
## same palette function), seeds the character's natural asymmetry from the appearance,
## then layers: back hair, cape, figure, garment, ears, face, front hair and accessories,
## and rasterizes the result to a 240x300 Image.
##
## `source` supplies the shared recipe: an object with get_appearance_colors(),
## _hm_param_fitur() and _hm_param_wajah() (the PixelArtFactory autoload in the game).
## Passing it in keeps the composer testable without the autoload.
##
## Story 012 (design/game-brief.md Features item 10).

## Canvas size in SVG units; the raster is this size at scale 1.
const CANVAS_W: float = 240.0
const CANVAS_H: float = 300.0
## Material colours the sprite keeps out of get_appearance_colors (same values).
const LEATHER: Color = Color("#5c3a21")
const ROPE: Color = Color("#a08052")
const BONE: Color = Color("#e8dcc0")
const CAPE_LATE: Color = Color("#991b1b")
const CAPE_EARLY: Color = Color("#78350f")
## Global light over the whole figure: warm key light and cool shade colours, strengths,
## and the resolution of that soft pass.
const GLOBAL_WARM: Color = Color("#ffdcae")
const GLOBAL_COOL: Color = Color("#1f2a44")
const GLOBAL_WARM_STRENGTH: float = 0.36
const GLOBAL_COOL_STRENGTH: float = 0.62
const GLOBAL_LIGHT_RES: float = 0.12
## Edge sharpness per part (resolution of its crisp layers): the face is the focus and
## stays sharp; hair and clothes are softened like paint away from the focus.
const EDGE_RES_FACE: float = 1.0
const EDGE_RES_FRONT_HAIR: float = 0.7
const EDGE_RES_BACK_HAIR: float = 0.55
const EDGE_RES_BODY: float = 0.72
## Highest era drawn (the sprite clamps to the same range).
const ERA_MAX: int = 3

var face: FaceRenderer = FaceRenderer.new()
var hair: HairRenderer = HairRenderer.new()
var clothing: ClothingRenderer = ClothingRenderer.new()


## The appearance resolved with the sprite's rules (PixelArtFactory._hm_render):
## gender "perempuan" or not, gaya mod 5, fitur 0-5 (default 0), tekstur from the fitur's
## hair texture when absent, wajah 0-3, baju 0-3, era 0-3.
func resolve_recipe(appearance: Dictionary, era: int, source: Object) -> Dictionary:
	var fitur: int = clampi(int(appearance.get("fitur", 0)), 0, 5)
	var f: Dictionary = _fitur_params(fitur, source)
	return {
		"female": str(appearance.get("gender", "laki")) == "perempuan",
		"gaya": int(appearance.get("gaya", 0)) % 5,
		"fitur": fitur,
		"tekstur": clampi(int(appearance.get("tekstur", int(f["hair_tex"]))), 0, 3),
		"wajah": clampi(int(appearance.get("wajah", 0)), 0, 3),
		"baju": clampi(int(appearance.get("baju", 0)), 0, 3),
		"era": clampi(era, 0, ERA_MAX),
		"f": f,
	}


## Portrait image of the appearance with the given expression ("netral", "senang",
## "ragu", "bangga"). `scale` multiplies the 240x300 raster size. Null if rasterizing fails.
## `variant` picks a frame of the same expression: "" the still face, "m1" mouth slightly
## open, "m2" mouth open (talking), "b" eyes closed (blink). Everything else is identical,
## so the frames line up exactly.
## `wounds` 0 = untouched; 1..5 paints battle damage over the face and clothes, worse each
## step (4 and 5 are heavy gore for a villager past zero HP).
## `moment` 0 = the person's usual face for the expression; another number is another
## occasion of it (FaceExpressionModel.controls).
func render(appearance: Dictionary, era: int, expression: String, chief: bool, source: Object, scale: float = 1.0, variant: String = "", wounds: int = 0, moment: int = 0) -> Image:
	var rec: Dictionary = resolve_recipe(appearance, era, source)
	var seed_base: int = appearance_seed(appearance)
	var r: OrganicPathRenderer = OrganicPathRenderer.new(CANVAS_W, CANVAS_H, seed_base)
	var ctx: Dictionary = rec.duplicate()
	ctx["r"] = r
	ctx["s"] = PainterlyShadingRenderer.new(r)
	ctx["chief"] = chief
	ctx["expr"] = expression
	ctx["w"] = _wajah_params(int(rec["wajah"]), bool(rec["female"]), source)
	ctx["e"] = FaceRenderer.variant_params(expression, variant, seed_base, moment)
	ctx["blink"] = 1.0 if variant == "b" else 0.0
	ctx["gray"] = bool(ctx["w"]["gray"])
	ctx["traits"] = FaceRenderer.pick_traits(appearance, int(rec["fitur"]), int(rec["wajah"]), seed_base)
	_palette(ctx, appearance, int(rec["era"]), chief, source)
	ctx["wounds"] = clampi(wounds, 0, 5)

	# each layer reseeds, so an expression change never shifts another layer's wobble
	r.rng.seed = seed_base + 1
	ctx["g"] = face.layout(ctx)
	r.rng.seed = seed_base + 2
	ctx["hair_geo"] = hair.layout(ctx)
	# pose: the head turns a little (in the face geometry) and tilts about the chin, the
	# neck length varies, the body leans so one shoulder sits lower
	var tr: Dictionary = ctx["traits"]
	var chin: Vector2 = ctx["g"]["chin"]
	var head_xf: String = "translate(0 %.2f) rotate(%.2f %.1f %.1f)" % [float(tr["head_dy"]), float(tr["roll"]), chin.x, chin.y - 6.0]
	var body_xf: String = "rotate(%.2f %.1f %.1f)" % [float(tr["body_tilt"]), CANVAS_W * 0.5, CANVAS_H]
	r.transform = head_xf
	r.crisp_res = EDGE_RES_BACK_HAIR
	r.rng.seed = seed_base + 3
	hair.draw_back(ctx)
	r.transform = body_xf
	r.crisp_res = EDGE_RES_BODY
	r.rng.seed = seed_base + 4
	clothing.draw_cape_back(ctx)
	r.rng.seed = seed_base + 5
	clothing.draw_figure(ctx)
	r.rng.seed = seed_base + 6
	clothing.draw_garment(ctx)
	if int(ctx["wounds"]) > 0:
		r.rng.seed = seed_base + 10
		face.draw_blood_drops(ctx, int(ctx["wounds"]) * 3)
	r.transform = head_xf
	r.crisp_res = EDGE_RES_FACE
	r.rng.seed = seed_base + 7
	face.draw_ears(ctx)
	r.rng.seed = seed_base + 8
	face.draw(ctx)
	r.crisp_res = EDGE_RES_FRONT_HAIR
	r.rng.seed = seed_base + 9
	hair.draw_front(ctx)
	r.crisp_res = 1.0
	r.transform = ""
	_global_light(r)
	return r.rasterize(scale)


## One light over the whole figure: warm from the upper left, cool shade to the lower
## right, falling off toward the bottom. It ties hair, face and clothes into one lit scene.
func _global_light(r: OrganicPathRenderer) -> void:
	r.begin_soft(OrganicPathRenderer.MASK_ALL, GLOBAL_LIGHT_RES)
	r.soft_blob(GLOBAL_WARM, Vector2(CANVAS_W * 0.2, CANVAS_H * 0.18), CANVAS_W * 0.6, CANVAS_H * 0.42, -20.0, GLOBAL_WARM_STRENGTH)
	r.soft_blob(GLOBAL_COOL, Vector2(CANVAS_W * 0.88, CANVAS_H * 0.74), CANVAS_W * 0.55, CANVAS_H * 0.45, -20.0, GLOBAL_COOL_STRENGTH)
	r.soft_blob(GLOBAL_COOL, Vector2(CANVAS_W * 0.5, CANVAS_H * 1.05), CANVAS_W * 0.75, CANVAS_H * 0.22, 0.0, GLOBAL_COOL_STRENGTH * 0.8)


## Stable seed from the appearance's contents (sorted keys), so the same villager always
## gets the same asymmetry, whatever order the dict was built in.
static func appearance_seed(appearance: Dictionary) -> int:
	var keys: Array = appearance.keys()
	keys.sort()
	var s: String = ""
	for k in keys:
		s += "%s=%s;" % [str(k), str(appearance[k])]
	return hash(s)


# ==============================================================================
# SHARED RECIPE
# ==============================================================================
func _palette(ctx: Dictionary, appearance: Dictionary, era: int, chief: bool, source: Object) -> void:
	var cols: Dictionary = {}
	if source != null and source.has_method("get_appearance_colors"):
		cols = source.call("get_appearance_colors", appearance, era, chief)
	var skin: Color = _mid(cols, "skin", Color("#d99b6c"))
	var hair_c: Color = _mid(cols, "hair", Color("#1f1916"))
	if bool(ctx["gray"]):
		hair_c = hair_c.lerp(HairRenderer.GRAY, HairRenderer.GRAY_MIX)
	ctx["skin"] = PainterlyShadingRenderer.ramp(skin)
	ctx["hair"] = PainterlyShadingRenderer.ramp(hair_c)
	ctx["cloth"] = PainterlyShadingRenderer.ramp(_mid(cols, "cloth", Color("#b86b35")))
	ctx["cloth2"] = PainterlyShadingRenderer.ramp(_mid(cols, "cloth2", Color("#8a4f27")))
	ctx["trim"] = PainterlyShadingRenderer.ramp(_mid(cols, "trim", Color("#5c3a21")))
	ctx["leather"] = PainterlyShadingRenderer.ramp(LEATHER)
	ctx["rope"] = PainterlyShadingRenderer.ramp(ROPE)
	ctx["bone"] = PainterlyShadingRenderer.ramp(BONE)
	ctx["cape"] = PainterlyShadingRenderer.ramp(CAPE_LATE if era >= 3 else CAPE_EARLY)
	ctx["ears"] = str(cols.get("ears", "round"))


## Middle tone of a [dark, mid, hi] colour triple from get_appearance_colors.
static func _mid(cols: Dictionary, key: String, fallback: Color) -> Color:
	var tri: Variant = cols.get(key)
	if tri is Array and (tri as Array).size() >= 2:
		return (tri as Array)[1]
	return fallback


func _fitur_params(idx: int, source: Object) -> Dictionary:
	if source != null and source.has_method("_hm_param_fitur"):
		return source.call("_hm_param_fitur", idx)
	return {
		"rx_mul": 1.0, "ry_mul": 1.0, "jaw_mul": 1.0, "cheek": 0.4, "eye_w": 1.0, "eye_open": 1.0, "eye_gap": 0.0,
		"fold": 0.0, "lid": 0.0, "ridge": 0.3, "nose_w": 1.0, "nose_len": 1.0, "bridge": 0.5, "flare": 0.5,
		"lip_u": 0.5, "lip_l": 0.6, "hair_tex": 0,
	}


func _wajah_params(idx: int, female: bool, source: Object) -> Dictionary:
	if source != null and source.has_method("_hm_param_wajah"):
		return source.call("_hm_param_wajah", idx, female)
	return {
		"rx_add": 0.0, "jaw_w": 1.0, "eye_open": 1.0, "eye_w": 1.0, "eye_gap": 0.46, "eye_tilt": 0.0,
		"brow_r": 0.3 if female else 0.45, "brow_in": 0.0, "brow_y": -2.0, "brow_arch": 0.0, "nose": 1.0,
		"mouth": 0.0, "mouth_w": 1.0, "scar": false, "wrinkle": false, "stubble": false, "beard": false,
		"bags": false, "blush": false, "cleft": false, "gray": false,
	}
