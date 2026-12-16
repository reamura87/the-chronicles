class_name CharacterComposer
extends RefCounted
## Composes the organic, painterly dialogue portrait from a villager's appearance dict.
##
## Runs as: static-style helper class (RefCounted), instanced by NPCPortraitGenerator.gd
##          (autoload) and PixelArtFactory.gd (close-up villager sprite).
## Uses: FaceRenderer / HairRenderer / ClothingRenderer (the three layer painters),
##       OrganicPathRenderer (SVG-like path rasterizer), PainterlyShadingRenderer (colour
##       ramps, soft light), PixelArtFactory (palette + face parameters via [param source]).
## Used by: NPCPortraitGenerator.gd (dialogue / HUD / info-card portrait), PixelArtFactory.gd.
## Add here: layer order, pose, global lighting, anything that changes how the whole
##           portrait is assembled.
## Not here: face shapes -> face_renderer.gd; hair -> hair_renderer.gd; clothes and body ->
##           clothing_renderer.gd; expression values -> face_expression_model.gd; caching
##           and texture handling -> autoload/NPCPortraitGenerator.gd.
## Each villager also gets traits (eye, lip and face-age type; head turn and tilt; neck
## length; body lean) from FaceRenderer.pick_traits, so no two share one face or pose.
## It resolves the appearance exactly as the world sprite does (same keys, same defaults,
## same palette function), seeds the character's natural asymmetry from the appearance,
## then layers: back hair, cape, figure, garment, ears, face, front hair and accessories,
## and rasterizes the result to a 240x300 Image.
##
## `source` supplies the shared recipe: an object with get_appearance_colors(),
## _hm_feature_params() and _hm_face_params() (the PixelArtFactory autoload in the game).
## Passing it in keeps the composer testable without the autoload.
##
## Story 012 (design/game-brief.md Features item 10).

## Canvas size in SVG units; the raster is this size at scale 1.
## Canvas width in SVG units (px at scale 1).
const CANVAS_W: float = 240.0
## Canvas height in SVG units (px at scale 1).
const CANVAS_H: float = 300.0
## Material colours the sprite keeps out of get_appearance_colors (same values).
## Leather colour (belts, straps).
const LEATHER: Color = Color("#5c3a21")
## Rope colour.
const ROPE: Color = Color("#a08052")
## Bone colour (necklaces, charms).
const BONE: Color = Color("#e8dcc0")
## Cape colour in the late era (era 3).
const CAPE_LATE: Color = Color("#991b1b")
## Cape colour in earlier eras.
const CAPE_EARLY: Color = Color("#78350f")
## Global light over the whole figure: warm key light and cool shade colours, strengths,
## and the resolution of that soft pass.
## Warm key-light colour (upper left).
const GLOBAL_WARM: Color = Color("#ffdcae")
## Cool shade colour (lower right and bottom).
const GLOBAL_COOL: Color = Color("#1f2a44")
## Warm light opacity, 0..1.
const GLOBAL_WARM_STRENGTH: float = 0.36
## Cool shade opacity, 0..1.
const GLOBAL_COOL_STRENGTH: float = 0.62
## Resolution factor of the soft global-light pass (lower = softer, cheaper).
const GLOBAL_LIGHT_RES: float = 0.12
## Edge sharpness per part (resolution of its crisp layers): the face is the focus and
## stays sharp; hair and clothes are softened like paint away from the focus.
## Crisp-layer resolution for the face, 0..1 (1 = sharpest).
const EDGE_RES_FACE: float = 1.0
## Crisp-layer resolution for front hair.
const EDGE_RES_FRONT_HAIR: float = 0.7
## Crisp-layer resolution for back hair.
const EDGE_RES_BACK_HAIR: float = 0.55
## Crisp-layer resolution for body and clothes.
const EDGE_RES_BODY: float = 0.72
## Highest era drawn (the sprite clamps to the same range).
## Highest era index drawn (0..3).
const ERA_MAX: int = 3

## Painter of the face, ears and blood drops.
var face: FaceRenderer = FaceRenderer.new()
## Painter of back and front hair.
var hair: HairRenderer = HairRenderer.new()
## Painter of cape, figure and garment.
var clothing: ClothingRenderer = ClothingRenderer.new()
## Where the head sat in the last [method render], in portrait units: {"cx", "cy", "hw"} (centre
## of the face outline and its half width), "roll" (degrees), "dy" (head offset) and "pivot".
## The hair painter (scenes/ui/hair) lines its canvas up with this frame.
var head_frame: Dictionary = {}
## Set by [method render_accessory]: draw only the head accessory (feather, headband, crown) on a clear canvas.
var accessory_only: bool = false


## The appearance resolved with the sprite's rules (PixelArtFactory._hm_render):
## gender "female" or not, hair_style mod 5, features 0-5 (default 0), hair_texture from the
## features' hair texture when absent, face_shape 0-3, outfit_index 0-3, era 0-3.
func resolve_recipe(appearance: Dictionary, era: int, source: Object) -> Dictionary:
	# features = ancestry archetype 0..5; its table comes from PixelArtFactory (via source)
	var features: int = clampi(int(appearance.get("features", 0)), 0, 5)
	var f: Dictionary = _feature_params(features, source)
	# one flat recipe dict, read by every layer painter
	return {
		"female": str(appearance.get("gender", "male")) == "female",
		"hair_style": int(appearance.get("hair_style", 0)) % 5,
		"features": features,
		"hair_texture": clampi(int(appearance.get("hair_texture", int(f["hair_tex"]))), 0, 3),
		"face_shape": clampi(int(appearance.get("face_shape", 0)), 0, 3),
		"outfit": clampi(int(appearance.get("outfit_index", 0)), 0, 3),
		"era": clampi(era, 0, ERA_MAX),
		# the real era and the job: job clothes (clothing_renderer.gd) and headwear (hair_renderer.gd)
		"era_real": maxi(era, 0),
		"job": str(appearance.get("job", "")),
		"f": f,
	}


## Portrait image of the appearance with the given expression ("neutral", "happy",
## "doubtful", "proud"). `scale` multiplies the 240x300 raster size. Null if rasterizing fails.
## `variant` picks a frame of the same expression: "" the still face, "m1" mouth slightly
## open, "m2" mouth open (talking), "b" eyes closed (blink). Everything else is identical,
## so the frames line up exactly.
## `wounds` 0 = untouched; 1..5 paints battle damage over the face and clothes, worse each
## step (4 and 5 are heavy gore for a villager past zero HP).
## `moment` 0 = the person's usual face for the expression; another number is another
## occasion of it (FaceExpressionModel.controls).
func render(appearance: Dictionary, era: int, expression: String, chief: bool, source: Object, scale: float = 1.0, variant: String = "", wounds: int = 0, moment: int = 0) -> Image:
	# -> PixelArtFactory.gd (via source): same defaults as the world sprite
	var rec: Dictionary = resolve_recipe(appearance, era, source)
	# stable per villager: all random asymmetry derives from this
	var seed_base: int = appearance_seed(appearance)
	# a hair style the player painted replaces the built-in hair; "bald" draws none (the painter's backdrop)
	var custom: Dictionary = CustomHair.of(appearance)
	var own_hair: bool = not custom.is_empty() or bool(appearance.get("bald", false))
	var acc_only: bool = accessory_only
	# -> organic_path_renderer.gd: the canvas all layers draw into
	var r: OrganicPathRenderer = OrganicPathRenderer.new(CANVAS_W, CANVAS_H, seed_base)
	# ctx is the shared context handed to every painter (recipe + renderer + palette + geometry)
	var ctx: Dictionary = rec.duplicate()
	ctx["r"] = r
	ctx["s"] = PainterlyShadingRenderer.new(r)
	ctx["chief"] = chief
	ctx["expr"] = expression
	# -> PixelArtFactory.gd: face-type table; ctx["e"] -> face_renderer.gd: expression values
	ctx["w"] = _face_params(int(rec["face_shape"]), bool(rec["female"]), source)
	ctx["e"] = FaceRenderer.variant_params(expression, variant, seed_base, moment)
	ctx["blink"] = 1.0 if variant == "b" else 0.0
	ctx["gray"] = bool(ctx["w"]["gray"])
	# -> face_renderer.gd pick_traits: eye / lip / face-age type and pose
	ctx["traits"] = FaceRenderer.pick_traits(appearance, int(rec["features"]), int(rec["face_shape"]), seed_base)
	# -> PixelArtFactory.get_appearance_colors: skin, hair and cloth colours as ramps
	_palette(ctx, appearance, int(rec["era_real"]), chief, source)
	ctx["wounds"] = clampi(wounds, 0, 5)

	# each layer reseeds, so an expression change never shifts another layer's wobble
	r.rng.seed = seed_base + 1
	# -> face_renderer.gd: face geometry; -> hair_renderer.gd: skull and fringe geometry
	ctx["g"] = face.layout(ctx)
	r.rng.seed = seed_base + 2
	ctx["hair_geo"] = hair.layout(ctx)
	# pose: the head turns a little (in the face geometry) and tilts about the chin, the
	# neck length varies, the body leans so one shoulder sits lower
	var tr: Dictionary = ctx["traits"]
	var chin: Vector2 = ctx["g"]["chin"]
	var head_xf: String = "translate(0 %.2f) rotate(%.2f %.1f %.1f)" % [float(tr["head_dy"]), float(tr["roll"]), chin.x, chin.y - 6.0]
	head_frame = _frame_of(ctx["g"])
	head_frame["roll"] = float(tr["roll"])
	head_frame["dy"] = float(tr["head_dy"])
	head_frame["pivot"] = Vector2(chin.x, chin.y - 6.0)
	var body_xf: String = "rotate(%.2f %.1f %.1f)" % [float(tr["body_tilt"]), CANVAS_W * 0.5, CANVAS_H]
	if acc_only:
		# only the accessory, on a clear canvas, for laying over a painted hair style
		r.transform = head_xf
		r.crisp_res = EDGE_RES_FRONT_HAIR
		r.rng.seed = seed_base + 9
		hair._accessory(ctx)
		r.transform = ""
		return r.rasterize(scale)
	r.transform = head_xf
	r.crisp_res = EDGE_RES_BACK_HAIR
	r.rng.seed = seed_base + 3
	# paint order back to front: back hair (head transform), cape, figure, garment, blood, ears, face, front hair
	if not own_hair:
		hair.draw_back(ctx)
	r.transform = body_xf
	r.crisp_res = EDGE_RES_BODY
	r.rng.seed = seed_base + 4
	# -> clothing_renderer.gd: cape, neck-and-shoulders figure, then the outfit
	clothing.draw_cape_back(ctx)
	r.rng.seed = seed_base + 5
	clothing.draw_figure(ctx)
	r.rng.seed = seed_base + 6
	clothing.draw_garment(ctx)
	# -> face_renderer.gd: blood drops fall on the clothes, so they come after the garment
	if int(ctx["wounds"]) > 0:
		r.rng.seed = seed_base + 10
		face.draw_blood_drops(ctx, int(ctx["wounds"]) * 3)
	r.transform = head_xf
	r.crisp_res = EDGE_RES_FACE
	r.rng.seed = seed_base + 7
	# -> face_renderer.gd: ears first so the cheek overlaps their root, then the face
	face.draw_ears(ctx)
	r.rng.seed = seed_base + 8
	face.draw(ctx)
	r.crisp_res = EDGE_RES_FRONT_HAIR
	r.rng.seed = seed_base + 9
	# -> hair_renderer.gd: crown cap, bangs and accessories over the face
	if not own_hair:
		hair.draw_front(ctx)
	r.crisp_res = 1.0
	r.transform = ""
	# one warm / cool light over the whole figure, then rasterize
	_global_light(r)
	var out: Image = r.rasterize(scale)
	if not custom.is_empty():
		_blit_custom_hair(out, custom, scale)
		if chief:
			# the feather, headband or crown goes over the painted hair, as it does over the built-in styles
			var acc: Image = render_accessory(appearance, era, expression, chief, source, scale)
			out.blend_rect(acc, Rect2i(0, 0, acc.get_width(), acc.get_height()), Vector2i.ZERO)
	return out


## The head accessory of the figure alone (clear background), at the same size and place as in [method render].
func render_accessory(appearance: Dictionary, era: int, expression: String, chief: bool, source: Object, scale: float = 1.0) -> Image:
	accessory_only = true
	var img: Image = render(appearance, era, expression, chief, source, scale)
	accessory_only = false
	return img


## The face outline of geometry [param g] as a frame: {"cx", "cy", "hw"} in portrait units.
static func _frame_of(g: Dictionary) -> Dictionary:
	var pts: PackedVector2Array = g["pts"]
	var lo: Vector2 = pts[0]
	var hi: Vector2 = pts[0]
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	return {"cx": (lo.x + hi.x) * 0.5, "cy": (lo.y + hi.y) * 0.5, "hw": (hi.x - lo.x) * 0.5}


## Lays the painted hair style [param doc] (its front painting) over the finished portrait [param out]
## (drawn at [param scale] pixels per unit): the painting's face rows are put on the face outline
## and turned and moved with the head, like the layers of the built-in hair.
func _blit_custom_hair(out: Image, doc: Dictionary, scale: float) -> void:
	var front: Image = CustomHair.view_image(doc, "front")
	if front == null:
		return
	var k: float = CustomHair.FACE_RX / float(head_frame["hw"])      # cells per portrait unit
	var roll: float = deg_to_rad(float(head_frame["roll"]))
	var dy: float = float(head_frame["dy"])
	var pivot: Vector2 = head_frame["pivot"]
	var cs: float = cos(-roll)
	var sn: float = sin(-roll)
	# bounds of the painting in portrait units, grown for the turn of the head
	var half_w: float = CustomHair.FACE_CX / k + 12.0
	var x0: int = maxi(0, int(floor((float(head_frame["cx"]) - half_w * 1.3) * scale)))
	var x1: int = mini(out.get_width(), int(ceil((float(head_frame["cx"]) + half_w * 1.3) * scale)))
	var y1: int = out.get_height()
	for py in range(0, y1):
		for px in range(x0, x1):
			# output pixel -> portrait unit -> undo the head's move and turn -> painting cell
			var q: Vector2 = Vector2((float(px) + 0.5) / scale, (float(py) + 0.5) / scale - dy) - pivot
			var l: Vector2 = Vector2(q.x * cs - q.y * sn, q.x * sn + q.y * cs) + pivot
			var u: float = CustomHair.FACE_CX + (l.x - float(head_frame["cx"])) * k - 0.5
			var v: float = CustomHair.FACE_CY + (l.y - float(head_frame["cy"])) * k - 0.5
			if u < -1.0 or v < -1.0 or u >= float(CustomHair.W) or v >= float(CustomHair.H):
				continue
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
					var t: Color = front.get_pixel(xx, yy)
					if t.a < 0.5:
						continue
					var w: float = (fu if i == 1 else 1.0 - fu) * (fv if j == 1 else 1.0 - fv)
					r += t.r * w
					g += t.g * w
					b += t.b * w
					a += w
			if a <= 0.0:
				continue
			var dst: Color = out.get_pixel(px, py)
			var src := Color(r / a, g / a, b / a, 1.0)
			out.set_pixel(px, py, Color(lerpf(dst.r, src.r, a), lerpf(dst.g, src.g, a), lerpf(dst.b, src.b, a), maxf(dst.a, a)))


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
		if k == "custom_hair" or k == "bald":
			continue   # painted hair and the bald backdrop must not change the face
		s += "%s=%s;" % [str(k), str(appearance[k])]
	return hash(s)


## Fills [param ctx] with colour ramps (skin, hair, cloth, trim, leather, rope, bone, cape)
## and the ear style. Colours come from [param source].get_appearance_colors (PixelArtFactory.gd);
## missing keys fall back to defaults. Grey hair is mixed in when the face type is aged.
func _palette(ctx: Dictionary, appearance: Dictionary, era: int, chief: bool, source: Object) -> void:
	# -> PixelArtFactory.get_appearance_colors: dictionary of [dark, mid, hi] triples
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
	# a soldier's cuirass and helmet (bronze, steel from era 6)
	ctx["armor"] = PainterlyShadingRenderer.ramp(_mid(cols, "armor", Color("#b5782c")))
	ctx["ears"] = str(cols.get("ears", "round"))
	# the later eras' cut (PixelArtFactory._hm_era_palette), drawn by ClothingRenderer._later_garment
	ctx["garment"] = str(cols.get("garment", ""))
	ctx["zv"] = int(cols.get("zv", 0))


## Middle tone of a [dark, mid, hi] colour triple from get_appearance_colors.
static func _mid(cols: Dictionary, key: String, fallback: Color) -> Color:
	var tri: Variant = cols.get(key)
	if tri is Array and (tri as Array).size() >= 2:
		return (tri as Array)[1]
	return fallback


## Face-shape parameters of feature type [param idx], asked from [param source]
## (PixelArtFactory._hm_feature_params); neutral defaults when no source is given.
func _feature_params(idx: int, source: Object) -> Dictionary:
	if source != null and source.has_method("_hm_feature_params"):
		return source.call("_hm_feature_params", idx)
	return {
		"rx_mul": 1.0, "ry_mul": 1.0, "jaw_mul": 1.0, "cheek": 0.4, "eye_w": 1.0, "eye_open": 1.0, "eye_gap": 0.0,
		"fold": 0.0, "lid": 0.0, "ridge": 0.3, "nose_w": 1.0, "nose_len": 1.0, "bridge": 0.5, "flare": 0.5,
		"lip_u": 0.5, "lip_l": 0.6, "hair_tex": 0,
	}


## Face-type parameters of [param idx] (gender [param female]), asked from [param source]
## (PixelArtFactory._hm_face_params); neutral defaults when no source is given.
func _face_params(idx: int, female: bool, source: Object) -> Dictionary:
	if source != null and source.has_method("_hm_face_params"):
		return source.call("_hm_face_params", idx, female)
	return {
		"rx_add": 0.0, "jaw_w": 1.0, "eye_open": 1.0, "eye_w": 1.0, "eye_gap": 0.46, "eye_tilt": 0.0,
		"brow_r": 0.3 if female else 0.45, "brow_in": 0.0, "brow_y": -2.0, "brow_arch": 0.0, "nose": 1.0,
		"mouth": 0.0, "mouth_w": 1.0, "scar": false, "wrinkle": false, "stubble": false, "beard": false,
		"bags": false, "blush": false, "cleft": false, "gray": false,
	}
