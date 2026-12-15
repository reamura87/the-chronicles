class_name HairRenderer
extends RefCounted
## Hair of the organic portrait, built from independent tapered locks (a back mass, a crown
## cap, individually shaped bangs, side locks and the pieces of each style), then softened:
## a blurred light-and-shadow pass cut by the hair's own silhouette gives volume, fine
## semi-transparent strands follow each lock, and a thin rim of light separates the hair
## from the background. Five styles follow the world sprite's `hair_style` 0-4 silhouettes:
##   0 Wild Long (long, wild), 1 Ancient Ponytail (tied up in a knot), 2 Jungle Spiky (spiky),
##   3 Tough Crew Cut (bob for a woman, crop for a man), 4 Tribal Braid (two braids).
## Hair texture `hair_texture` 0-3 (straight, wavy, curly, coily) bends the locks, roughens the
## outline and grows the volume. Head accessories (feather, headband) sit on the hair.
##
## Story 012 (design/game-brief.md Features item 10).
##
## Runs as: helper class (RefCounted) held as [code]hair[/code] by CharacterComposer.gd;
##          draws into the portrait's OrganicPathRenderer taken from the [code]ctx[/code] dictionary.
## Uses: OrganicPathRenderer (paths, ribbons, masks), PainterlyShadingRenderer (colour ramps),
##       the face geometry in ctx["g"] (built by FaceRenderer.layout).
## Used by: character_composer.gd (layout, draw_back, draw_front); CharacterComposer also reads
##          GRAY / GRAY_MIX.
## Add here: new hair styles, hair textures, head accessories (feather, headband), hair light.
## Not here: face and ears -> face_renderer.gd; clothes, cape and body -> clothing_renderer.gd;
##           which style / texture a villager gets -> PixelArtFactory.gd (appearance keys
##           hair_style and hair_texture).

## Horizontal centre of the head on the 240-wide canvas (SVG units).
const CX: float = 120.0
## Y of the top of the face on the canvas (SVG units); hair styles are placed relative to it.
const FACE_TOP: float = 62.0
## Extra volume per hair texture (straight, wavy, curly, coily).
const TEXTURE_VOLUME: Array[float] = [0.0, 3.0, 6.0, 12.0]
## Sideways bend of a lock per texture, and how many waves along its length.
const TEXTURE_WAVE_AMP: Array[float] = [0.0, 3.6, 4.8, 2.6]
## (see TEXTURE_WAVE_AMP) Number of waves along a lock, per texture.
const TEXTURE_WAVE_CYCLES: Array[float] = [0.0, 1.5, 2.6, 4.5]
## Edge bumpiness of the hair mass per texture (0 = smooth contour).
const TEXTURE_BUMP: Array[float] = [0.0, 2.0, 3.6, 5.0]
## Lock length per texture: curly and coily hair springs up shorter.
const TEXTURE_LENGTH: Array[float] = [1.0, 0.97, 0.86, 0.66]
## Coil strokes laid over the hair per texture.
const TEXTURE_CURLS: Array[int] = [0, 6, 30, 52]
## Sheen strength per texture (coily hair scatters light).
const TEXTURE_SHEEN: Array[float] = [0.5, 0.42, 0.3, 0.2]
## Grey mixed into the hair of an old face (face_shape 3), and the grey itself.
const GRAY_MIX: float = 0.35
## Grey of aged hair, mixed in by [constant GRAY_MIX].
const GRAY: Color = Color("#c9c5be")
## Feather colour ramp source (era-0 head accessory), as on the sprite.
const FEATHER: Color = Color("#b5442a")
## Era-1 headband colour, as on the sprite.
const BAND_ERA1: Color = Color("#991b1b")
## Rim light colour (cool sky light on the shadow-side edge) and strength, in the soft pass.
const RIM: Color = Color("#d6e2f0")
## Opacity of the rim light, 0..1.
const RIM_OPACITY: float = 0.32
## Resolution of the soft light-and-shadow pass on the hair.
const SOFT_RES: float = 0.26
## Fine strands across the crown.
const CROWN_STRANDS: int = 34
## Points down each side of the hair cap and over its dome, and how thick the hair is
## where it meets the face at the temples.
const CAP_SIDE_STEPS: int = 5
## Points over the dome of the hair cap (more = smoother outline).
const CAP_DOME_STEPS: int = 10
## Thickness factor of the cap edge where it meets the face at the temples.
const CAP_EDGE_THICK: float = 1.2


# ==============================================================================
# LAYOUT
# ==============================================================================
## Skull size, fringe line and style lengths for this character; stored in ctx["hair_geo"].
func layout(ctx: Dictionary) -> Dictionary:
	# r: the portrait canvas (organic_path_renderer.gd); g: face geometry from face_renderer.gd layout
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var female: bool = ctx["female"]
	var hair_style: int = ctx["hair_style"]
	var tex: int = ctx["hair_texture"]
	var vol: float = TEXTURE_VOLUME[tex]
	var crop: bool = hair_style == 3 and not female
	# hair lies on the skull: a crop is thin, thick hair adds only part of its volume sideways
	var sw: float = float(g["skull_hw"]) + (3.0 if crop else 5.0) + vol * (0.35 if crop else 0.7)
	# a crop is cut close: its texture shows, but it adds little height over the skull
	var crown: float = float(g["crown_y"]) - vol * (0.25 if crop else 0.8) + (3.0 if crop else 0.0)
	var ey: float = g["eye_y"]
	var chin_y: float = g["chin"].y
	var hl: float = float(g.get("hairline_y", FACE_TOP + 3.0))

	# style decides where the fringe line sits and how many locks hang from it
	var fringe_y: float
	var n_locks: int
	var spiky: bool = hair_style == 2
	match hair_style:
		0:
			fringe_y = ey - 20.0
			n_locks = 7
		1:
			fringe_y = FACE_TOP + 8.0
			n_locks = 4
		2:
			fringe_y = ey - 24.0
			n_locks = 6
		3:
			fringe_y = (ey - 18.0) if female else (FACE_TOP + 9.0)
			n_locks = 8 if female else 6
		_:
			fringe_y = FACE_TOP + 12.0
			n_locks = 6
	# coiled hair hangs shorter, but from the same hairline: it never lifts above it
	fringe_y = maxf(lerpf(hl - 2.0, fringe_y, TEXTURE_LENGTH[tex]), hl - 2.0)
	# lock tips across the forehead: x spread over the skull width, y jittered per style
	var tips: PackedVector2Array = []
	var span: float = sw * (0.86 if hair_style != 1 else 0.6)
	for i in range(n_locks):
		var t: float = float(i) / float(n_locks - 1)
		var x: float = CX - span + t * span * 2.0
		var dy: float = r.rand(-3.0, 4.0)
		if hair_style == 0 and i % 3 == 1:
			dy += 6.0
		if hair_style == 3 and female:
			dy = r.rand(-1.0, 1.2)
		if hair_style == 4:
			dy = -absf(t - 0.5) * 6.0 + r.rand(-1.5, 1.5)
		var edge_lift: float = pow(absf(t - 0.5) * 2.0, 2.0) * (4.0 if hair_style == 3 else 10.0)
		tips.append(Vector2(x + r.rand(-2.0, 2.0), fringe_y + dy - edge_lift))
	var fringe: PackedVector2Array = []
	for i in range(tips.size()):
		fringe.append(tips[i])
		if i < tips.size() - 1:
			var m: Vector2 = tips[i].lerp(tips[i + 1], 0.5)
			fringe.append(Vector2(m.x, m.y - (9.0 if spiky else 6.0)))
	# length of the hair mass behind the shoulders (0 = none)
	var back_len: float
	match hair_style:
		0:
			back_len = 292.0 if female else 250.0
		2:
			back_len = ey + (30.0 if female else 18.0)
		3:
			back_len = chin_y + 6.0 if female else 0.0
		4:
			back_len = 238.0
		_:
			back_len = 0.0
	if back_len > 0.0 and hair_style != 3:
		back_len = lerpf(ey + 20.0, back_len, TEXTURE_LENGTH[tex])
	# geometry kept in ctx["hair_geo"] for the draw functions
	return {
		"sw": sw, "crown": crown, "vol": vol, "tips": tips, "fringe": fringe, "back_len": back_len,
		"wave_amp": TEXTURE_WAVE_AMP[tex], "wave_cycles": TEXTURE_WAVE_CYCLES[tex], "crop": crop, "cap_d": "", "hairline": hl,
	}


# ==============================================================================
# BACK (behind the figure)
# ==============================================================================
## The hair mass behind the head and shoulders, with an irregular, tipped hem.
func draw_back(ctx: Dictionary) -> void:
	# hair_geo from layout(); nothing to draw for short styles
	var hg: Dictionary = ctx["hair_geo"]
	var back_len: float = hg["back_len"]
	if back_len <= 0.0:
		return
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var g: Dictionary = ctx["g"]
	var sw: float = hg["sw"]
	var crown: float = hg["crown"]
	var ey: float = g["eye_y"]
	var tex: int = ctx["hair_texture"]
	# long styles hang wide past the shoulders
	var long_hair: bool = back_len > 240.0
	var hem_hw: float = sw + (22.0 if long_hair else 6.0) + float(hg["vol"])
	var right: PackedVector2Array = [Vector2(CX + sw * 0.7, crown + 8.0), Vector2(CX + sw + 3.0, FACE_TOP + 12.0), Vector2(CX + sw + 6.0, ey + 10.0)]
	if long_hair:
		right.append(Vector2(CX + sw + 12.0, ey + 70.0))
	# outline: crown, right side, jagged hem across the bottom, then the mirrored left side
	var outline: PackedVector2Array = [Vector2(CX, crown)]
	outline.append_array(right)
	var corners: Array = []
	var n_tips: int = 9 if long_hair else 7
	for i in range(n_tips + 1):
		var t: float = float(i) / float(n_tips)
		var x: float = CX + hem_hw - t * hem_hw * 2.0
		var is_tip: bool = i % 2 == 0
		var y: float = back_len - absf(t - 0.5) * (10.0 if long_hair else 4.0) + (r.rand(0.0, 8.0) if is_tip else -r.rand(10.0, 18.0))
		if tex == 3:
			y += r.rand(-3.0, 3.0)
		outline.append(Vector2(x + r.rand(-2.0, 2.0), y))
		if is_tip and int(ctx["hair_style"]) != 3:
			corners.append(outline.size() - 1)
	var left: PackedVector2Array = OrganicPathRenderer.mirror(right, CX)
	for i in range(left.size() - 1, -1, -1):
		outline.append(left[i])
	outline = r.jitter(outline, 1.4)
	if TEXTURE_BUMP[tex] > 0.0:
		outline = _bumpy(outline, TEXTURE_BUMP[tex], true)
		corners = []
	# fill the mass, then streaks and curl texture clipped to it
	var d: String = OrganicPathRenderer.smooth_closed(outline, corners, 0.9)
	r.begin_crisp()
	r.fill_masked(d, r.linear(hr["sh"], hr["deep"], Vector2(0, crown), Vector2(0, back_len)), "hair_back")
	r.begin_clip(d)
	for k in range(14):
		var x0: float = CX + r.rand(-hem_hw, hem_hw)
		var c: PackedVector2Array = [Vector2(lerpf(CX, x0, 0.6), ey - 10.0), Vector2(x0, (ey + back_len) * 0.5), Vector2(x0 + (x0 - CX) * 0.08, back_len + 4.0)]
		r.ribbon(c, 1.2, r.rand(3.0, 7.0), 0.0, OrganicPathRenderer.hex(hr["mid"] if k % 3 == 0 else hr["deep"]), 0.32, 0.4, float(hg["wave_amp"]), float(hg["wave_cycles"]))
	_curl_texture(ctx, Rect2(CX - hem_hw, ey - 20.0, hem_hw * 2.0, back_len - ey + 10.0), TEXTURE_CURLS[tex])
	r.end_clip()
	# soft pass: volume light and shadow cut by the hair_back mask
	r.begin_soft("hair_back", SOFT_RES)
	r.soft_blob(hr["deep"], Vector2(CX, ey + 50.0), 34.0, 60.0, 0.0, 0.55)
	r.soft_blob(hr["mid"], Vector2(CX - hem_hw * 0.7, ey + 20.0), 14.0, 50.0, 0.0, 0.3)
	r.soft_blob(hr["deep"], Vector2(CX + hem_hw * 0.8, back_len - 20.0), 20.0, 40.0, 0.0, 0.4)


# ==============================================================================
# FRONT (over the face)
# ==============================================================================
## Crown cap, style pieces, bangs, side locks; then the soft volume pass; then fine
## strands, sheen, rim light, grey streaks and head accessories.
func draw_front(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	# hair_style = style 0..4 (PixelArtFactory appearance key)
	var hair_style: int = ctx["hair_style"]
	var female: bool = ctx["female"]
	var g: Dictionary = ctx["g"]
	r.begin_crisp()
	# style pieces drawn under the cap: spikes, top knot back part
	if hair_style == 2 and not _head_covered(ctx):
		_spikes(ctx)
	if hair_style == 1 and not _head_covered(ctx):
		_top_knot(ctx, true)
	# cap over the skull, then the style-specific side pieces
	_cap(ctx)
	match hair_style:
		0:
			_side_locks(ctx, 236.0 if female else 168.0, 15.0)
			_stray_locks(ctx)
		1:
			_side_locks(ctx, float(g["eye_y"]) + 6.0, 6.0)
			if female:
				_side_rolls(ctx)
		2:
			_side_locks(ctx, float(g["eye_y"]) + (14.0 if female else 0.0), 10.0)
		3:
			if female:
				_side_locks(ctx, float(g["chin"].y) + 2.0, 17.0)
			else:
				_sideburns(ctx)
		4:
			_braids(ctx)
			_side_locks(ctx, float(g["eye_y"]) + 10.0, 8.0)
	# bangs and the front part of the knot sit on top of everything
	_bangs(ctx)
	if hair_style == 1 and not _head_covered(ctx):
		_top_knot(ctx, false)
	# soft volume pass, then fine strands, sheen, grey streaks and accessory
	r.begin_soft("hair", SOFT_RES)
	_soft_volume(ctx)
	r.begin_crisp()
	_crown_strands(ctx)
	_sheen(ctx)
	_gray_streaks(ctx)
	# a worker wears the job's headwear, as on the sprite (PixelArtFactory._hm_hat)
	if str(ctx.get("job", "")) != "":
		_job_headwear(ctx)
	else:
		_accessory(ctx)


## x of the face contour [param pts] (ordered top to bottom) at height [param y].
static func contour_x(pts: PackedVector2Array, y: float) -> float:
	if y <= pts[0].y:
		return pts[0].x
	for i in range(pts.size() - 1):
		if y <= pts[i + 1].y:
			return lerpf(pts[i].x, pts[i + 1].x, (y - pts[i].y) / maxf(pts[i + 1].y - pts[i].y, 0.001))
	return pts[pts.size() - 1].x


## The hair cap over the skull: the skull outline made thicker, fading to the hairline at
## the front. Drawn first in [method draw_front]; bangs and side locks sit on top of it.
func _cap(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var hg: Dictionary = ctx["hair_geo"]
	var g: Dictionary = ctx["g"]
	var sw: float = hg["sw"]
	var crown: float = hg["crown"]
	var ey: float = g["eye_y"]
	var vol: float = hg["vol"]
	var crop: bool = hg["crop"]
	var low: float = ey - (22.0 if crop else 15.0)
	var hl: float = hg["hairline"]
	# The cap is the skull's own outline made a little thicker: an ellipse over the dome
	# that becomes the face contour down the sides, so the hair always meets the head with
	# no overhang and no bare strip. The hair thins toward the temples, and the front edge
	# is the hairline: highest at the centre, curving down at the temples.
	var right_c: PackedVector2Array = g["right"]
	var left_c: PackedVector2Array = g["left"]
	var ecy: float = FACE_TOP + 16.0
	var erx: float = float(g["skull_hw"])
	var ery: float = ecy - crown
	var t_top: float = 2.0 + vol * (0.35 if crop else 0.7)
	var temple: float = hl + (8.0 if crop else 4.5)
	var side_r: PackedVector2Array = []
	var side_l: PackedVector2Array = []
	for i in range(CAP_SIDE_STEPS + 1):
		var y: float = lerpf(ecy, low, float(i) / float(CAP_SIDE_STEPS))
		var t: float = lerpf(t_top, CAP_EDGE_THICK, smoothstep(FACE_TOP + 4.0, low, y))
		var skull: float = erx - (y - ecy) * 0.12
		side_r.append(Vector2(maxf(CX + skull, contour_x(right_c, y)) + t, y))
		side_l.append(Vector2(minf(CX - skull, contour_x(left_c, y)) - t, y))
	var cap: PackedVector2Array = []
	for i in range(side_l.size() - 1, -1, -1):
		cap.append(side_l[i])
	for i in range(1, CAP_DOME_STEPS):
		var ang: float = PI * float(i) / float(CAP_DOME_STEPS)
		cap.append(Vector2(CX - cos(ang) * (erx + t_top), ecy - sin(ang) * (ery + t_top * 0.6)))
	cap.append_array(side_r)
	# the hairline: a soft M, receding a little at the temples
	var tx: float = (contour_x(right_c, temple) - CX) * 0.62
	var front: PackedVector2Array = [Vector2(CX + tx, temple), Vector2(CX + tx * 0.5, hl + 1.6), Vector2(CX, hl - (0.0 if crop else 1.0)), Vector2(CX - tx * 0.5, hl + 1.6), Vector2(CX - tx, temple)]
	cap.append_array(front)
	cap = r.jitter(cap, 0.6)
	var tex: int = ctx["hair_texture"]
	# the corner where the right side meets the hairline (the left one is point 0)
	var corner: int = cap.size() - front.size() - 1
	if TEXTURE_BUMP[tex] > 0.0:
		# textured hair is uneven over the dome and soft (not ruled) along the hairline
		var top_part: PackedVector2Array = _bumpy(cap.slice(0, cap.size() - front.size()), TEXTURE_BUMP[tex] * 0.8, false)
		corner = top_part.size() - 1
		top_part.append_array(_bumpy(cap.slice(cap.size() - front.size()), TEXTURE_BUMP[tex] * 0.35, false))
		cap = top_part
	var d: String = OrganicPathRenderer.smooth_closed(cap, [0, corner])
	hg["cap_d"] = d
	hg["cap_pts"] = cap
	r.fill_masked(d, r.linear(hr["mid"], hr["sh"], Vector2(CX - sw, crown), Vector2(CX + sw, low)), "hair")
	if int(ctx["hair_style"]) == 4:
		r.begin_clip(d)
		r.ribbon(PackedVector2Array([Vector2(CX + 1.0, crown + 4.0), Vector2(CX, crown + 20.0), Vector2(CX + 1.0, FACE_TOP)]), 0.4, 1.6, 0.6, OrganicPathRenderer.hex(ctx["skin"]["sh"]), 0.75, 0.5)
		r.end_clip()


## Bangs: one tapered lock per fringe tip, each with a dark under-layer for depth and
## fine strands that follow it, all leaning a little differently.
func _bangs(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var hg: Dictionary = ctx["hair_geo"]
	var tips: PackedVector2Array = hg["tips"]
	var sw: float = hg["sw"]
	var crown: float = hg["crown"]
	var hair_style: int = ctx["hair_style"]
	var n: int = tips.size()
	var lock_w: float = sw * 2.0 / float(n) * (1.55 if hair_style != 2 else 1.25)
	var wa: float = float(hg["wave_amp"]) * 0.6
	var wc: float = float(hg["wave_cycles"]) * 0.6
	var locks: Array = []
	for i in range(n):
		var tip: Vector2 = tips[i]
		var root: Vector2 = Vector2(CX + (tip.x - CX) * (0.35 if hair_style != 4 else 0.15), crown + 10.0 + r.rand(-2, 2))
		var sway: float = (tip.x - CX) * 0.14 + r.rand(-5.0, 5.0)
		if hair_style == 4:
			sway = (tip.x - CX) * 0.35
		var mid: Vector2 = root.lerp(tip, 0.55) + Vector2(sway, 0)
		# each clump its own width, and some split into a second, thinner tip
		var wf: float = r.rand(0.7, 1.3)
		var fork: bool = hair_style != 3 and r.rng.randf() < 0.38
		var fork_tip: Vector2 = tip + Vector2(r.rand(-5.0, 5.0), r.rand(-4.0, 3.0))
		locks.append([PackedVector2Array([root, mid, tip]), 0.0 if hair_style != 3 else lock_w * 0.55, wf, fork, fork_tip])
	for L: Array in locks:
		var lw0: float = lock_w * float(L[2])
		r.ribbon(OrganicPathRenderer.shifted(L[0], Vector2(1.6, 2.4)), lw0 * 0.8, lw0, float(L[1]), OrganicPathRenderer.hex(hr["deep"]), 0.45, 0.35, wa, wc)
	var order: Array = range(n)
	order.sort_custom(func(a: int, b: int) -> bool: return absf(tips[a].x - CX) > absf(tips[b].x - CX))
	for idx: int in order:
		var L2: Array = locks[idx]
		var c2: PackedVector2Array = L2[0]
		var lw2: float = lock_w * float(L2[2])
		var paint: String = r.linear(hr["mid"], hr["sh"], Vector2(0, crown + 10.0), Vector2(0, c2[2].y))
		r.ribbon_masked(c2, lw2 * 0.8, lw2, float(L2[1]), paint, "hair", 1.0, 0.35, wa, wc)
		if bool(L2[3]):
			var ft: Vector2 = L2[4]
			r.ribbon_masked(PackedVector2Array([c2[1], c2[1].lerp(ft, 0.6) + Vector2(r.rand(-1.5, 1.5), 0), ft]), lw2 * 0.4, lw2 * 0.42, 0.0, paint, "hair", 1.0, 0.3, wa, wc)
		for k in range(4):
			var nrm: Vector2 = Vector2((float(k) - 1.5) * lw2 * 0.16, 0)
			var col: Color = hr["hi"] if k == 1 else (hr["deep"] if k % 2 == 0 else hr["sh"])
			r.ribbon(PackedVector2Array([c2[0] + nrm * 0.5 + Vector2(0, 3.0), c2[1] + nrm, c2[2] + nrm * 0.3 + Vector2(0, -2.5)]), 0.2, 0.75, 0.0, OrganicPathRenderer.hex(col), 0.35 if k == 1 else 0.3, 0.4, wa, wc)


## Locks framing the face from the temples down to `length_in`.
func _side_locks(ctx: Dictionary, length_in: float, w: float) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var hg: Dictionary = ctx["hair_geo"]
	var sw: float = hg["sw"]
	var hair_style: int = ctx["hair_style"]
	var blunt: bool = hair_style == 3
	var length: float = length_in if blunt else lerpf(FACE_TOP + 20.0, length_in, TEXTURE_LENGTH[int(ctx["hair_texture"])])
	var wa: float = float(hg["wave_amp"])
	var wc: float = float(hg["wave_cycles"])
	for side: float in [-1.0, 1.0]:
		var top: Vector2 = Vector2(CX + side * (sw - 4.0), FACE_TOP + 6.0)
		var c: PackedVector2Array = r.jitter(PackedVector2Array([top, Vector2(CX + side * (sw + 3.0), lerpf(top.y, length, 0.4)), Vector2(CX + side * (sw + 1.0), lerpf(top.y, length, 0.75)), Vector2(CX + side * (sw + 4.0), length)]), 1.2)
		if blunt:
			c[3] = Vector2(CX + side * (sw - 6.0), length)
			c[2] = Vector2(CX + side * (sw + 1.0), lerpf(top.y, length, 0.72))
		var end_w: float = w * 0.7 if blunt else 0.0
		r.ribbon(OrganicPathRenderer.shifted(c, Vector2(side * 1.5, 2.0)), w * 0.9, w, end_w, OrganicPathRenderer.hex(hr["deep"]), 0.45, 0.3, wa, wc)
		r.ribbon_masked(c, w * 0.9, w, end_w, r.linear(hr["mid"] if side < 0.0 else hr["sh"], hr["deep"], Vector2(0, top.y), Vector2(0, length)), "hair", 1.0, 0.3, wa, wc)
		for k in range(4):
			var off: Vector2 = Vector2((float(k) - 1.5) * w * 0.17, 0)
			var col: Color = hr["hi"] if (k == 1 and side < 0.0) else (hr["deep"] if k % 2 == 0 else hr["sh"])
			r.ribbon(PackedVector2Array([c[0] + off + Vector2(0, 5.0), c[1] + off, c[2] + off * 0.7, c[3] + off * 0.3 + Vector2(0, -3.0)]), 0.2, 0.8, 0.0, OrganicPathRenderer.hex(col), 0.32, 0.4, wa, wc)


## A few locks breaking out of a wild mane.
func _stray_locks(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var hg: Dictionary = ctx["hair_geo"]
	var sw: float = hg["sw"]
	var crown: float = hg["crown"]
	for k in range(4):
		var side: float = -1.0 if k % 2 == 0 else 1.0
		var root: Vector2 = Vector2(CX + side * sw * r.rand(0.55, 0.9), crown + r.rand(10.0, 30.0))
		var dir: Vector2 = Vector2(side * r.rand(0.6, 1.0), r.rand(-0.6, 0.3)).normalized()
		var tip: Vector2 = root + dir * r.rand(12.0, 20.0)
		r.ribbon_masked(PackedVector2Array([root, root.lerp(tip, 0.5) + Vector2(0, -3.0), tip]), 5.0, 5.5, 0.0, OrganicPathRenderer.hex(hr["mid"] if side < 0.0 else hr["sh"]), "hair", 1.0, 0.3)


## Spikes radiating from the crown (Jabrik Rimba); drawn before the cap so their roots hide.
func _spikes(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var hg: Dictionary = ctx["hair_geo"]
	var sw: float = hg["sw"]
	var crown: float = hg["crown"]
	var centre: Vector2 = Vector2(CX, FACE_TOP + 14.0)
	var count: int = 11
	for i in range(count):
		var t: float = float(i) / float(count - 1)
		var ang: float = lerpf(-3.05, -0.09, t) + r.rand(-0.06, 0.06)
		var dir: Vector2 = Vector2(cos(ang), sin(ang))
		var base: Vector2 = centre + Vector2(dir.x * sw * 0.86, dir.y * (FACE_TOP + 14.0 - crown) * 0.92)
		var length: float = r.rand(20.0, 32.0) * (1.0 - absf(t - 0.5) * 0.45)
		var tip: Vector2 = base + dir.rotated(r.rand(-0.15, 0.15)) * length
		var bend: Vector2 = base.lerp(tip, 0.55) + dir.rotated(PI * 0.5) * r.rand(-3.0, 3.0)
		var spike_w: float = r.rand(11.0, 18.0)
		r.ribbon_masked(PackedVector2Array([base - dir * 6.0, bend, tip]), spike_w, spike_w * 0.8, 0.0, r.linear(hr["mid"] if dir.x < 0.2 else hr["sh"], hr["hi"] if dir.x < 0.0 else hr["mid"], base, tip), "hair", 1.0, 0.25)
		r.ribbon(PackedVector2Array([base, bend + dir.rotated(PI * 0.5) * 1.5, tip]), 0.2, 1.2, 0.0, OrganicPathRenderer.hex(hr["deep"]), 0.4, 0.4)
		r.ribbon(PackedVector2Array([base - dir.rotated(PI * 0.5) * 2.5, bend - dir.rotated(PI * 0.5) * 1.5, tip]), 0.2, 0.8, 0.0, OrganicPathRenderer.hex(hr["hi"]), 0.3, 0.4)


## Tied hair (Kuncir Purba): the knot at the crown. Called twice: once behind the cap for
## the knot body, once after the bangs for the tie band.
func _top_knot(ctx: Dictionary, body_pass: bool) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var hg: Dictionary = ctx["hair_geo"]
	var crown: float = hg["crown"]
	var vol: float = hg["vol"]
	var c: Vector2 = Vector2(CX + 3.0, crown - 8.0 - vol * 0.3)
	var rad: float = 13.0 + vol * 0.6
	if body_pass:
		var blob: PackedVector2Array = []
		for k in range(8):
			var ang: float = TAU * float(k) / 8.0
			blob.append(c + Vector2(cos(ang) * rad * r.rand(0.85, 1.12), sin(ang) * rad * 0.82 * r.rand(0.85, 1.12)))
		if int(ctx["hair_texture"]) == 3:
			blob = _bumpy(blob, 2.5, true)
		var d: String = OrganicPathRenderer.smooth_closed(blob)
		r.fill_masked(d, r.linear(hr["mid"], hr["sh"], c + Vector2(-rad, -rad), c + Vector2(rad, rad)), "hair")
		r.begin_clip(d)
		for k in range(3):
			var a0: float = -2.6 + float(k) * 1.6
			var swirl: PackedVector2Array = []
			for j in range(4):
				var a: float = a0 + float(j) * 0.7
				swirl.append(c + Vector2(cos(a), sin(a) * 0.8) * rad * (0.95 - float(j) * 0.18))
			r.ribbon(swirl, 3.0, 5.0, 0.0, OrganicPathRenderer.hex(hr["deep"]), 0.5, 0.4)
			r.ribbon(OrganicPathRenderer.shifted(swirl, Vector2(-1.2, -1.2)), 0.2, 1.4, 0.0, OrganicPathRenderer.hex(hr["hi"]), 0.5, 0.4)
		r.end_clip()
	else:
		var band: Dictionary = ctx["leather"]
		r.ribbon(PackedVector2Array([c + Vector2(-rad * 0.8, rad * 0.62), c + Vector2(0, rad * 0.86), c + Vector2(rad * 0.8, rad * 0.6)]), 2.6, 4.0, 2.6, r.linear(band["hi"], band["deep"], c + Vector2(-rad, 0), c + Vector2(rad, 0)), 1.0, 0.5)


## Woman's side rolls for the tied style: coiled locks at the temples.
func _side_rolls(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var hg: Dictionary = ctx["hair_geo"]
	var g: Dictionary = ctx["g"]
	var sw: float = hg["sw"]
	for side: float in [-1.0, 1.0]:
		var c: Vector2 = Vector2(CX + side * (sw + 1.0), float(g["eye_y"]) - 10.0)
		var blob: PackedVector2Array = []
		for k in range(7):
			var ang: float = TAU * float(k) / 7.0
			blob.append(c + Vector2(cos(ang) * 9.0 * r.rand(0.85, 1.1), sin(ang) * 11.0 * r.rand(0.85, 1.1)))
		var d: String = OrganicPathRenderer.smooth_closed(blob)
		r.fill_masked(d, r.linear(hr["mid"] if side < 0.0 else hr["sh"], hr["deep"], c + Vector2(0, -11), c + Vector2(0, 11)), "hair")
		r.begin_clip(d)
		var coil: PackedVector2Array = []
		for j in range(5):
			var a: float = -1.6 + float(j) * 1.1 * side
			coil.append(c + Vector2(cos(a), sin(a)) * (8.0 - float(j) * 1.4))
		r.ribbon(coil, 2.4, 3.6, 0.0, OrganicPathRenderer.hex(hr["deep"]), 0.55, 0.4)
		r.ribbon(OrganicPathRenderer.shifted(coil, Vector2(-1.0, -1.0)), 0.2, 1.3, 0.0, OrganicPathRenderer.hex(hr["hi"]), 0.45, 0.4)
		r.end_clip()


## Man's crop: short sideburns in front of the ears.
func _sideburns(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var g: Dictionary = ctx["g"]
	# just inside the face's edge, from the temple down past the ear's top, tapering
	var ey: float = g["eye_y"]
	for side: float in [-1.0, 1.0]:
		var edge: PackedVector2Array = g["right"] if side > 0.0 else g["left"]
		var c: PackedVector2Array = []
		for y in [ey - 22.0, ey - 8.0, ey + 6.0]:
			c.append(Vector2(contour_x(edge, y) - side * 2.2, y))
		r.ribbon_masked(c, 4.2, 3.4, 1.0, OrganicPathRenderer.hex(hr["mid"] if side < 0.0 else hr["sh"]), "hair", 0.92, 0.4)


## Two braids hanging over the front of the shoulders (Kepang Suku), built from
## interlocking leaf-shaped sections, tied off with a band, a tuft and beads.
func _braids(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var hg: Dictionary = ctx["hair_geo"]
	var g: Dictionary = ctx["g"]
	var trim: Dictionary = ctx["trim"]
	var bone: Dictionary = ctx["bone"]
	var sw: float = hg["sw"]
	var end_y: float = 288.0 if bool(ctx["female"]) else 264.0
	var bw: float = 16.0 + float(hg["vol"]) * 0.4
	for side: float in [-1.0, 1.0]:
		var top: Vector2 = Vector2(CX + side * (sw - 2.0), float(g["eye_y"]) - 2.0)
		var spine: PackedVector2Array = r.jitter(PackedVector2Array([top, Vector2(CX + side * (sw + 6.0), lerpf(top.y, end_y, 0.35)), Vector2(CX + side * (sw + 4.0), lerpf(top.y, end_y, 0.7)), Vector2(CX + side * (sw - 2.0), end_y)]), 1.0)
		var pts: PackedVector2Array = OrganicPathRenderer.sample_curve(spine, 8)
		r.ribbon(OrganicPathRenderer.shifted(spine, Vector2(side * 2.0, 3.0)), bw * 0.8, bw, bw * 0.6, OrganicPathRenderer.hex(ctx["skin"]["deep"]), 0.25, 0.4)
		for j in range(pts.size() - 1):
			var a: Vector2 = pts[j]
			var b: Vector2 = pts[j + 1]
			var dir: Vector2 = (b - a).normalized()
			var nor: Vector2 = Vector2(-dir.y, dir.x)
			var flip: float = 1.0 if j % 2 == 0 else -1.0
			var wj: float = bw * lerpf(1.0, 0.72, float(j) / float(pts.size()))
			var p0: Vector2 = a - nor * flip * wj * 0.42 - dir * 2.0
			var p1: Vector2 = b + nor * flip * wj * 0.42 + dir * 1.0
			var lit: bool = (flip * side) < 0.0
			r.ribbon_masked(PackedVector2Array([p0, a.lerp(b, 0.5), p1]), 2.0, wj * 0.72, 2.0, r.linear(hr["mid"] if lit else hr["sh"], hr["deep"], p0, p1), "hair", 1.0, 0.5)
			r.ribbon(PackedVector2Array([p0 + nor * flip * 1.0, a.lerp(b, 0.5) - nor * flip * 1.2, p1 + nor * flip * 1.0]), 0.2, 1.0, 0.2, OrganicPathRenderer.hex(hr["hi"] if lit else hr["deep"]), 0.4, 0.5)
		var tie: Vector2 = pts[pts.size() - 1]
		var dir_end: Vector2 = (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized()
		for k in range(3):
			var spread: float = (float(k) - 1.0) * 0.35
			var tip: Vector2 = tie + dir_end.rotated(spread) * 11.0
			r.ribbon_masked(PackedVector2Array([tie, tie.lerp(tip, 0.5), tip]), 4.0, 3.6, 0.0, OrganicPathRenderer.hex(hr["mid"] if k == 0 else hr["sh"]), "hair", 1.0, 0.3)
		r.ribbon(PackedVector2Array([tie - Vector2(dir_end.y, -dir_end.x) * 5.0, tie, tie + Vector2(dir_end.y, -dir_end.x) * 5.0]), 3.0, 3.6, 3.0, OrganicPathRenderer.hex(trim["mid"]), 1.0, 0.5)
		r.ellipse(tie + dir_end * 2.5 + Vector2(side * 4.0, 0), 2.2, 2.6, r.radial(bone["hi"], bone["mid"], bone["sh"], tie + Vector2(side * 3.0, 1.0), 2.8))


## Soft volume: shadow where hair turns away and close to the face, a broad glow where
## the crown faces the light, cut by the hair's silhouette.
func _soft_volume(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var hg: Dictionary = ctx["hair_geo"]
	var g: Dictionary = ctx["g"]
	var sw: float = hg["sw"]
	var crown: float = hg["crown"]
	var ey: float = g["eye_y"]
	var ry: float = FACE_TOP + 18.0 - crown
	var sheen: float = TEXTURE_SHEEN[int(ctx["hair_texture"])]
	if bool(hg["crop"]):
		sheen *= 0.6
	r.soft_blob(hr["hi"], Vector2(CX - sw * 0.35, crown + ry * 0.42), sw * 0.6, ry * 0.36, -18.0, sheen * 0.8)
	# a tighter, brighter core inside the broad sheen, and occlusion at the roots by the face
	r.soft_blob(PainterlyShadingRenderer.warm(hr["hi"], 0.4), Vector2(CX - sw * 0.38, crown + ry * 0.38), sw * 0.26, 4.0, -16.0, sheen * 0.7)
	var hl: float = hg["hairline"]
	r.soft_blob(hr["deep"], Vector2(CX, hl), sw * 0.7, 6.0, 0.0, 0.3)
	r.soft_blob(hr["deep"], Vector2(CX + sw * 0.75, hl + 2.0), sw * 0.5, 40.0, 0.0, 0.62)
	var fringe: PackedVector2Array = hg["fringe"]
	var fy: float = hl + 4.0
	for p in fringe:
		fy = maxf(fy, p.y)
	r.soft_blob(hr["deep"], Vector2(CX, fy - 4.0), sw * 0.85, 8.0, 0.0, 0.42)
	for side: float in [-1.0, 1.0]:
		r.soft_blob(hr["deep"], Vector2(CX + side * (sw - 2.0), ey + 10.0), 8.0, 46.0, 0.0, 0.45 if side > 0.0 else 0.3)
		r.soft_blob(hr["deep"], Vector2(CX + side * (sw + 4.0), 250.0), 14.0, 40.0, 0.0, 0.35)
	r.soft_blob(PainterlyShadingRenderer.warm(hr["mid"], 0.5), Vector2(CX - sw * 0.85, ey), 8.0, 30.0, 0.0, 0.16)
	# rim of cool sky light along the shadow-side outer edge (soft, so it follows the real
	# silhouette that the mask cuts, not any one lock's outline)
	r.soft_blob(RIM, Vector2(CX + sw + 4.0, FACE_TOP + 4.0), 7.0, 38.0, -8.0, RIM_OPACITY)


## Fine strands across the crown, clipped to the cap: light ones on the lit side. They stay
## off the cap's outer edge, where a strand would trace the outline as one long line.
func _crown_strands(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var hg: Dictionary = ctx["hair_geo"]
	var d: String = hg["cap_d"]
	if d == "":
		return
	var sw: float = hg["sw"]
	var crown: float = hg["crown"]
	var tied: bool = int(ctx["hair_style"]) == 1
	var wa: float = float(hg["wave_amp"]) * 0.4
	var wc: float = float(hg["wave_cycles"]) * 0.5
	r.begin_clip(d)
	for k in range(CROWN_STRANDS):
		var u: float = r.rand(-0.78, 0.78)
		var x: float = CX + u * sw
		var root: Vector2 = Vector2(CX + (x - CX) * 0.2, crown + r.rand(2.0, 8.0))
		var end: Vector2 = Vector2(x + (x - CX) * 0.1, FACE_TOP + r.rand(-2.0, 12.0))
		if tied:
			var tmp: Vector2 = root
			root = end
			end = tmp
		var col: Color = hr["hi"] if (x < CX and k % 3 == 0) else (hr["deep"] if k % 2 == 0 else hr["sh"])
		r.ribbon(PackedVector2Array([root, root.lerp(end, 0.5) + Vector2((x - CX) * 0.08, 0), end]), 0.1, r.rand(0.5, 0.9), 0.0, OrganicPathRenderer.hex(col), r.rand(0.18, 0.32) * (1.0 - absf(u) * 0.6), 0.4, wa, wc)
	if int(ctx["hair_texture"]) > 0:
		_curl_texture(ctx, Rect2(CX - sw, crown, sw * 2.0, FACE_TOP - crown + 10.0), int(TEXTURE_CURLS[int(ctx["hair_texture"])] * 0.6))
	r.end_clip()


## Light on the hair: fine lit strands across the turn of the skull (the broad glow is in
## the soft pass), so the shine reads as hair, not as a painted band.
func _sheen(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	var hg: Dictionary = ctx["hair_geo"]
	var sw: float = hg["sw"]
	var crown: float = hg["crown"]
	var op: float = TEXTURE_SHEEN[int(ctx["hair_texture"])]
	if bool(hg["crop"]):
		op *= 0.6
	var ry: float = FACE_TOP + 18.0 - crown
	for k in range(15):
		var ang: float = lerpf(-2.6, -1.05, float(k) / 14.0) + r.rand(-0.05, 0.05)
		var p: Vector2 = Vector2(CX + cos(ang) * (sw - 4.0), FACE_TOP + 16.0 + sin(ang) * ry * 0.78)
		var down: Vector2 = Vector2(cos(ang) * 0.35, 1.0).normalized()
		var length: float = r.rand(6.0, 14.0)
		var fade: float = 1.0 - absf(float(k) / 14.0 - 0.35) * 1.2
		r.ribbon(PackedVector2Array([p - down * length * 0.4, p, p + down * length * 0.6]), 0.2, r.rand(0.6, 1.2), 0.0, OrganicPathRenderer.hex(hr["hi"]), clampf(op * fade, 0.0, 1.0), 0.4)


## Grey locks for an old face (face_shape 3).
func _gray_streaks(ctx: Dictionary) -> void:
	if not bool(ctx["gray"]):
		return
	var r: OrganicPathRenderer = ctx["r"]
	var hg: Dictionary = ctx["hair_geo"]
	var sw: float = hg["sw"]
	var crown: float = hg["crown"]
	for k in range(5):
		var x: float = CX + r.rand(-sw * 0.8, sw * 0.8)
		r.ribbon(PackedVector2Array([Vector2(CX + (x - CX) * 0.3, crown + 8.0), Vector2(x, FACE_TOP - 4.0), Vector2(x + (x - CX) * 0.15, FACE_TOP + 10.0)]), 0.3, 2.0, 0.0, OrganicPathRenderer.hex(GRAY), 0.5, 0.4)


## Head accessory, when the sprite shows one (chief, or styles 2-4): an era-0 feather, a
## headband from era 1 (red in era 1, the trim colour later) with a front bead from era 2.
func _accessory(ctx: Dictionary) -> void:
	var hair_style: int = ctx["hair_style"]
	if not (bool(ctx["chief"]) or hair_style >= 2):
		return
	var r: OrganicPathRenderer = ctx["r"]
	var hg: Dictionary = ctx["hair_geo"]
	var sw: float = hg["sw"]
	var crown: float = hg["crown"]
	var era: int = ctx["era"]
	if era == 0:
		var fe: Dictionary = PainterlyShadingRenderer.ramp(FEATHER)
		var base: Vector2 = Vector2(CX - sw * 0.55, crown + 14.0)
		var spine: PackedVector2Array = [base, base + Vector2(-6.0, -14.0), base + Vector2(-8.0, -30.0)]
		r.ribbon(spine, 2.0, 8.0, 0.0, r.linear(fe["hi"], fe["sh"], spine[0], spine[2]), 1.0, 0.45)
		var spine_pts: PackedVector2Array = OrganicPathRenderer.sample_curve(spine, 8)
		for k in range(6):
			var p: Vector2 = spine_pts[k + 1]
			r.ribbon(PackedVector2Array([p, p + Vector2(3.0, -2.0)]), 0.6, 0.8, 0.0, OrganicPathRenderer.hex(fe["deep"]), 0.6, 0.4)
		r.stroke(OrganicPathRenderer.smooth_open(spine), OrganicPathRenderer.hex(fe["hi"]), 0.6, 0.8)
		return
	var band_c: Color = BAND_ERA1 if era == 1 else Color(ctx["trim"]["mid"])
	var band: Dictionary = PainterlyShadingRenderer.ramp(band_c)
	var y: float = FACE_TOP - 4.0
	var arc: PackedVector2Array = [Vector2(CX - sw - 1.0, y + 10.0), Vector2(CX - sw * 0.5, y - 1.0), Vector2(CX, y - 3.0), Vector2(CX + sw * 0.5, y - 1.0), Vector2(CX + sw + 1.0, y + 10.0)]
	r.ribbon(OrganicPathRenderer.shifted(arc, Vector2(0, 2.5)), 3.0, 4.0, 3.0, OrganicPathRenderer.hex(ctx["hair"]["deep"]), 0.4, 0.5)
	r.ribbon(arc, 4.4, 5.4, 4.4, r.linear(band["hi"], band["sh"], Vector2(CX - sw, y), Vector2(CX + sw, y)), 1.0, 0.5)
	r.ribbon(OrganicPathRenderer.shifted(arc, Vector2(0, -1.6)), 0.6, 1.3, 0.6, OrganicPathRenderer.hex(band["hi"]), 0.55, 0.5)
	if era >= 2:
		var bead: Vector2 = Vector2(CX, y - 1.0)
		var trim: Dictionary = ctx["trim"]
		r.ellipse(bead, 3.4, 3.0, r.radial(trim["hi"], trim["mid"], trim["deep"], bead + Vector2(-1, -1), 3.6))


## True when the job's headwear covers the top of the head (all but the early scholar's
## laurel), so a top knot or spikes are tucked under it.
func _head_covered(ctx: Dictionary) -> bool:
	var job: String = str(ctx.get("job", ""))
	return job != "" and not (job == "scholar" and int(ctx.get("era_real", 0)) < 6)


## Headwear of a job, drawn over the hair: a soldier's crested helmet, a merchant's turban,
## a scholar's laurel (a cap from era 6), a sculptor's head cloth.
func _job_headwear(ctx: Dictionary) -> void:
	match str(ctx["job"]):
		"soldier":
			# from the Industrial age a soldier or policeman wears a peaked cap
			if int(ctx.get("era_real", 0)) >= 8:
				_peaked_cap(ctx)
			else:
				_helmet(ctx)
		"merchant":
			_turban(ctx)
		"scholar":
			if int(ctx.get("era_real", 0)) >= 6:
				_scholar_cap(ctx)
			else:
				_laurel(ctx)
		"sculptor":
			_head_cloth(ctx)


## Outline of a covering over the skull: a dome [param rise] above the crown, [param out]
## wider than the hair, its lower edge at [param brow] (dipping [param dip] at the centre).
func _dome(ctx: Dictionary, out: float, rise: float, brow: float, dip: float) -> PackedVector2Array:
	var hg: Dictionary = ctx["hair_geo"]
	var w: float = float(hg["sw"]) + out
	var top: float = float(hg["crown"]) - rise
	var pts: PackedVector2Array = []
	for i in range(13):
		var ang: float = PI * float(i) / 12.0
		pts.append(Vector2(CX - cos(ang) * w, brow - sin(ang) * (brow - top)))
	pts.append(Vector2(CX + w * 0.5, brow + dip * 0.8))
	pts.append(Vector2(CX, brow + dip))
	pts.append(Vector2(CX - w * 0.5, brow + dip * 0.8))
	return pts


## Soldier: a helmet (bronze, steel from era 6) with a brow band, cheek guards and a
## transverse crest in the tunic's colour.
func _helmet(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var ar: Dictionary = ctx["armor"]
	var cr: Dictionary = ctx["cloth"]
	var g: Dictionary = ctx["g"]
	var hg: Dictionary = ctx["hair_geo"]
	var brow: float = float(hg["hairline"]) + 6.0
	var w: float = float(hg["sw"]) + 3.0
	var top: float = float(hg["crown"]) - 4.0
	# crest behind the dome: plumes fanned across the top
	for i in range(15):
		var a: float = deg_to_rad(-74.0 + float(i) * (148.0 / 14.0))
		var base: Vector2 = Vector2(CX + sin(a) * w * 0.55, top + 10.0 - cos(a) * 6.0)
		var tip: Vector2 = base + Vector2(sin(a) * 16.0, -cos(a) * 18.0 - 4.0)
		var col: Color = cr["hi"] if i % 3 == 0 else (cr["mid"] if i % 3 == 1 else cr["sh"])
		r.ribbon(PackedVector2Array([base, base.lerp(tip, 0.5) + Vector2(r.rand(-1.5, 1.5), 0.0), tip]), 4.6, 4.4, 0.6, OrganicPathRenderer.hex(col), 1.0, 0.45)
	# cheek guards hanging from the brow band, outside the cheeks
	for sd: float in [-1.0, 1.0]:
		var cx_side: float = contour_x(g["right"] if sd > 0.0 else g["left"], brow + 10.0)
		var guard: PackedVector2Array = r.jitter(PackedVector2Array([Vector2(cx_side - sd * 4.0, brow - 2.0), Vector2(cx_side + sd * 8.0, brow - 2.0),
			Vector2(cx_side + sd * 7.0, float(g["eye_y"]) + 18.0), Vector2(cx_side - sd * 1.0, float(g["eye_y"]) + 22.0), Vector2(cx_side - sd * 3.0, brow + 12.0)]), 0.4)
		r.fill(OrganicPathRenderer.smooth_closed(guard, [0, 1]), r.linear(ar["mid"] if sd < 0.0 else ar["sh"], ar["deep"], guard[0], guard[3]))
		r.stroke(OrganicPathRenderer.smooth_open(PackedVector2Array([guard[4], guard[3]])), OrganicPathRenderer.hex(ar["hi"]), 0.7, 0.6)
		var rv: Vector2 = guard[0].lerp(guard[2], 0.5)
		r.ellipse(rv, 1.3, 1.3, r.radial(ar["hi"], ar["mid"], ar["deep"], rv + Vector2(-0.4, -0.4), 1.4))
	# the dome, lit from the upper left
	var dome: PackedVector2Array = r.jitter(_dome(ctx, 3.0, 4.0, brow, 3.0), 0.3)
	var d: String = OrganicPathRenderer.smooth_closed(dome, [0, 12])
	r.fill(d, r.radial(ar["hi"], ar["mid"], ar["deep"], Vector2(CX - w * 0.35, top + 12.0), w * 1.7))
	r.begin_clip(d)
	# a raised ridge over the top and a specular streak
	r.ribbon(PackedVector2Array([Vector2(CX, top + 1.0), Vector2(CX + 0.5, (top + brow) * 0.5), Vector2(CX, brow)]), 1.0, 2.6, 1.0, OrganicPathRenderer.hex(ar["sh"]), 0.6, 0.5)
	r.ribbon(PackedVector2Array([Vector2(CX - w * 0.55, brow - 6.0), Vector2(CX - w * 0.45, top + 16.0), Vector2(CX - w * 0.15, top + 6.0)]), 0.6, 2.4, 0.6, OrganicPathRenderer.hex(ar["hi"].lightened(0.3)), 0.55, 0.5)
	r.end_clip()
	# brow band with rivets
	var band: PackedVector2Array = [dome[0] + Vector2(0, -1.0), Vector2(CX - w * 0.5, brow + 1.4), Vector2(CX, brow + 2.0), Vector2(CX + w * 0.5, brow + 1.4), dome[12] + Vector2(0, -1.0)]
	r.ribbon(band, 3.0, 3.6, 3.0, r.linear(ar["mid"], ar["deep"], band[0], band[4]), 1.0, 0.5)
	r.ribbon(OrganicPathRenderer.shifted(band, Vector2(0, -1.4)), 0.5, 0.9, 0.5, OrganicPathRenderer.hex(ar["hi"]), 0.8, 0.5)
	for k in range(5):
		var p: Vector2 = OrganicPathRenderer.sample_curve(band, 6)[k + 1]
		r.ellipse(p, 1.1, 1.1, r.radial(ar["hi"], ar["mid"], ar["deep"], p + Vector2(-0.3, -0.3), 1.2))


## Soldier or policeman of the Industrial age on: a peaked cap in the uniform's colour with a
## gold band, a badge and a black visor shading the brow.
func _peaked_cap(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var cl: Dictionary = ctx["cloth"]
	var tr: Dictionary = ctx["trim"]
	var hg: Dictionary = ctx["hair_geo"]
	var brow: float = float(hg["hairline"]) + 4.0
	var w: float = float(hg["sw"]) + 5.0
	var dome: PackedVector2Array = r.jitter(_dome(ctx, 6.0, -2.0, brow, 1.0), 0.3)
	var d: String = OrganicPathRenderer.smooth_closed(dome, [0, 12])
	r.fill(d, r.radial(cl["hi"], cl["mid"], cl["deep"], Vector2(CX - w * 0.35, brow - 18.0), w * 1.6))
	var band: PackedVector2Array = [dome[0] + Vector2(1.0, -4.0), Vector2(CX, brow - 3.0), dome[12] + Vector2(-1.0, -4.0)]
	r.ribbon(band, 4.0, 4.4, 4.0, r.linear(tr["hi"], tr["deep"], band[0], band[2]), 1.0, 0.5)
	var visor: PackedVector2Array = [Vector2(CX - w * 0.8, brow - 1.0), Vector2(CX, brow + 7.0), Vector2(CX + w * 0.8, brow - 1.0)]
	r.ribbon(visor, 3.0, 5.0, 3.0, r.linear(Color("#3a3a44"), Color("#0e0e12"), visor[0], visor[2]), 1.0, 0.5)
	var badge: Vector2 = Vector2(CX, brow - 12.0)
	r.ellipse(badge, 4.0, 4.6, r.radial(tr["hi"], tr["mid"], tr["deep"], badge + Vector2(-1, -1), 4.8))


## Merchant: a wrapped turban in the second cloth colour with a jewel at the front.
func _turban(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var c2: Dictionary = ctx["cloth2"]
	var trim: Dictionary = ctx["trim"]
	var hg: Dictionary = ctx["hair_geo"]
	var brow: float = float(hg["hairline"]) + 5.0
	var w: float = float(hg["sw"]) + 7.0
	var top: float = float(hg["crown"]) - 9.0
	var dome: PackedVector2Array = r.jitter(_dome(ctx, 7.0, 9.0, brow, 2.0), 1.0)
	var d: String = OrganicPathRenderer.smooth_closed(dome, [0, 12])
	r.fill(d, r.radial(c2["hi"], c2["mid"], c2["deep"], Vector2(CX - w * 0.3, top + 10.0), w * 1.6))
	r.begin_clip(d)
	# wraps: bands crossing from the lower sides up over the top, each lit on its upper edge
	for k in range(5):
		var y0: float = brow - 4.0 - float(k) * 7.0
		var sd: float = 1.0 if k % 2 == 0 else -1.0
		var wrap: PackedVector2Array = [Vector2(CX - sd * w, y0 + 4.0), Vector2(CX, y0 - 3.0 + r.rand(-1, 1)), Vector2(CX + sd * w, y0 - 10.0)]
		r.ribbon(OrganicPathRenderer.shifted(wrap, Vector2(0, 2.2)), 1.2, 2.6, 1.2, OrganicPathRenderer.hex(c2["deep"]), 0.7, 0.5)
		r.ribbon(OrganicPathRenderer.shifted(wrap, Vector2(0, -1.0)), 0.6, 1.6, 0.6, OrganicPathRenderer.hex(c2["hi"]), 0.55, 0.5)
	r.end_clip()
	# rolled lower edge, then the jewel with its gold setting
	var edge: PackedVector2Array = [dome[0] + Vector2(1.0, -1.0), Vector2(CX - w * 0.5, brow + 2.0), Vector2(CX, brow + 2.6), Vector2(CX + w * 0.5, brow + 2.0), dome[12] + Vector2(-1.0, -1.0)]
	r.ribbon(edge, 3.2, 4.4, 3.2, r.linear(c2["mid"], c2["deep"], edge[0], edge[4]), 1.0, 0.5)
	r.ribbon(OrganicPathRenderer.shifted(edge, Vector2(0, -1.6)), 0.6, 1.2, 0.6, OrganicPathRenderer.hex(c2["hi"]), 0.7, 0.5)
	var j: Vector2 = Vector2(CX, brow - 8.0)
	r.ellipse(j, 5.0, 5.6, r.radial(trim["hi"], trim["mid"], trim["deep"], j + Vector2(-1.2, -1.2), 5.6))
	r.ellipse(j, 2.6, 3.0, r.radial(Color("#f08a8a"), Color("#b0202c"), Color("#4a0a14"), j + Vector2(-0.8, -0.9), 3.0))
	r.ellipse(j + Vector2(-0.9, -1.1), 0.8, 0.7, OrganicPathRenderer.hex(Color("#ffe8e0")), 0.9)


## Early scholar: a laurel wreath round the head at the hairline.
func _laurel(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hg: Dictionary = ctx["hair_geo"]
	var sw: float = hg["sw"]
	var y: float = float(hg["hairline"]) - 2.0
	var arc: PackedVector2Array = [Vector2(CX - sw - 1.0, y + 12.0), Vector2(CX - sw * 0.5, y + 1.0), Vector2(CX, y - 1.0), Vector2(CX + sw * 0.5, y + 1.0), Vector2(CX + sw + 1.0, y + 12.0)]
	var leaf_d: Color = Color("#2f5a28")
	var leaf_m: Color = Color("#4f8a36")
	var leaf_h: Color = Color("#9cc962")
	r.ribbon(OrganicPathRenderer.shifted(arc, Vector2(0, 2.0)), 2.0, 2.6, 2.0, OrganicPathRenderer.hex(ctx["hair"]["deep"]), 0.45, 0.5)
	r.ribbon(arc, 1.0, 1.4, 1.0, OrganicPathRenderer.hex(Color("#6b4a22")), 1.0, 0.5)
	var pts: PackedVector2Array = OrganicPathRenderer.sample_curve(arc, 16)
	for k in range(1, pts.size() - 1):
		var p: Vector2 = pts[k]
		var dir: Vector2 = (pts[k + 1] - pts[k - 1]).normalized()
		# leaves point toward the front centre from both sides
		if p.x > CX:
			dir = -dir
		var nrm: Vector2 = Vector2(-dir.y, dir.x)
		for sd: float in [-1.0, 1.0]:
			var tip: Vector2 = p + dir * 8.0 + nrm * sd * 4.6
			var col: Color = leaf_h if sd < 0.0 else leaf_m
			r.ribbon(PackedVector2Array([p, p.lerp(tip, 0.5) + nrm * sd * 1.0, tip]), 0.4, 3.2, 0.2, r.linear(col, leaf_d, p, tip), 1.0, 0.5)
	# the two branches meet at the front with a tied ribbon
	r.ellipse(Vector2(CX, y - 1.0), 2.2, 1.8, OrganicPathRenderer.hex(ctx["trim"]["mid"]))


## Late scholar: a soft round cap with a corded tassel on the right.
func _scholar_cap(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var cl: Dictionary = ctx["cloth"]
	var trim: Dictionary = ctx["trim"]
	var hg: Dictionary = ctx["hair_geo"]
	var brow: float = float(hg["hairline"]) + 3.0
	var w: float = float(hg["sw"]) + 4.0
	var top: float = float(hg["crown"]) - 6.0
	var dome: PackedVector2Array = r.jitter(_dome(ctx, 4.0, 6.0, brow, 1.0), 0.8)
	# a soft, slightly flattened crown that droops to the right
	for i in range(1, 12):
		var t: float = sin(PI * float(i) / 12.0)
		dome[i] += Vector2(2.0 * t * t, 3.0 * t * t)
	var d: String = OrganicPathRenderer.smooth_closed(dome, [0, 12])
	r.fill(d, r.radial(cl["hi"], cl["mid"], cl["deep"], Vector2(CX - w * 0.3, top + 10.0), w * 1.6))
	r.begin_clip(d)
	for k in range(5):
		var x: float = CX - w * 0.6 + float(k) * w * 0.3
		r.ribbon(PackedVector2Array([Vector2(x, top + 2.0), Vector2(x + 2.0, (top + brow) * 0.5), Vector2(x + 1.0, brow)]), 0.4, 1.8, 0.6, OrganicPathRenderer.hex(cl["deep"]), 0.45, 0.5)
	r.end_clip()
	var edge: PackedVector2Array = [dome[0] + Vector2(1.0, -1.0), Vector2(CX - w * 0.5, brow + 1.0), Vector2(CX, brow + 1.6), Vector2(CX + w * 0.5, brow + 1.0), dome[12] + Vector2(-1.0, -1.0)]
	r.ribbon(edge, 2.6, 3.2, 2.6, r.linear(trim["mid"], trim["deep"], edge[0], edge[4]), 1.0, 0.5)
	r.ribbon(OrganicPathRenderer.shifted(edge, Vector2(0, -1.2)), 0.5, 0.8, 0.5, OrganicPathRenderer.hex(trim["hi"]), 0.7, 0.5)
	# tassel: a cord from the top over the right side, ending in a bound bunch of threads
	var cord: PackedVector2Array = [Vector2(CX + 4.0, top + 4.0), Vector2(CX + w * 0.7, top + 8.0), Vector2(CX + w + 3.0, brow + 6.0)]
	r.ribbon(cord, 1.0, 1.2, 1.0, OrganicPathRenderer.hex(trim["mid"]), 1.0, 0.5)
	r.ellipse(cord[0], 2.4, 2.0, r.radial(trim["hi"], trim["mid"], trim["deep"], cord[0] + Vector2(-0.6, -0.6), 2.6))
	var tb: Vector2 = cord[2]
	for k in range(6):
		var x: float = tb.x - 2.4 + float(k) * 1.0
		r.ribbon(PackedVector2Array([Vector2(x, tb.y), Vector2(x + r.rand(-0.5, 0.5), tb.y + 10.0 + r.rand(0, 2))]), 0.8, 0.7, 0.4, OrganicPathRenderer.hex(trim["mid"] if k % 2 == 0 else trim["sh"]), 1.0, 0.3)
	r.ellipse(tb + Vector2(0.0, 1.0), 3.0, 1.6, r.linear(trim["hi"], trim["deep"], tb + Vector2(-3, 0), tb + Vector2(3, 2)))


## Sculptor: a head cloth tied tight over the hair, knotted at the side with two short ends.
func _head_cloth(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var c2: Dictionary = ctx["cloth2"]
	var hg: Dictionary = ctx["hair_geo"]
	var brow: float = float(hg["hairline"]) + 4.0
	var w: float = float(hg["sw"]) + 2.0
	var top: float = float(hg["crown"]) - 2.0
	var dome: PackedVector2Array = r.jitter(_dome(ctx, 2.0, 2.0, brow, 1.5), 0.7)
	var d: String = OrganicPathRenderer.smooth_closed(dome, [0, 12])
	r.fill(d, r.radial(c2["hi"], c2["mid"], c2["deep"], Vector2(CX - w * 0.35, top + 10.0), w * 1.6))
	r.begin_clip(d)
	# folds pulled toward the knot on the left
	var knot: Vector2 = Vector2(CX - w + 1.0, brow - 6.0)
	for k in range(5):
		var a: Vector2 = Vector2(CX + w * 0.8 - float(k) * w * 0.32, top + 4.0 + float(k) * 2.0)
		r.ribbon(PackedVector2Array([a, a.lerp(knot, 0.5) + Vector2(0, 3.0), knot]), 0.4, 1.8, 0.4, OrganicPathRenderer.hex(c2["deep"]), 0.5, 0.5)
		r.ribbon(OrganicPathRenderer.shifted(PackedVector2Array([a, a.lerp(knot, 0.5) + Vector2(0, 3.0), knot]), Vector2(0, -2.0)), 0.3, 1.0, 0.3, OrganicPathRenderer.hex(c2["hi"]), 0.4, 0.5)
	# stone dust on the cloth
	for k in range(10):
		var q: Vector2 = Vector2(CX + r.rand(-w * 0.7, w * 0.7), r.rand(top + 6.0, brow - 2.0))
		r.ellipse(q, r.rand(0.5, 1.0), r.rand(0.4, 0.8), OrganicPathRenderer.hex(c2["hi"].lightened(0.3)), 0.6)
	r.end_clip()
	var edge: PackedVector2Array = [dome[0], Vector2(CX - w * 0.5, brow + 1.2), Vector2(CX, brow + 1.6), Vector2(CX + w * 0.5, brow + 1.2), dome[12]]
	r.ribbon(edge, 1.6, 2.4, 1.6, OrganicPathRenderer.hex(c2["deep"]), 0.9, 0.5)
	for e in range(2):
		var tail: PackedVector2Array = [knot, knot + Vector2(-4.0 - float(e) * 2.0, 6.0), knot + Vector2(-3.0 - float(e) * 4.0, 13.0 - float(e) * 2.0)]
		r.ribbon(tail, 3.0, 3.4, 1.4, r.linear(c2["mid"], c2["deep"], tail[0], tail[2]), 1.0, 0.5)
	r.ellipse(knot, 4.2, 3.6, r.radial(c2["hi"], c2["mid"], c2["deep"], knot + Vector2(-1.0, -1.0), 4.4))


# ==============================================================================
# HELPERS
# ==============================================================================
## Tight coils as short curved strokes over an area (curly and coily hair).
func _curl_texture(ctx: Dictionary, area: Rect2, count: int) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var hr: Dictionary = ctx["hair"]
	for i in range(count):
		var a: Vector2 = Vector2(r.rand(area.position.x, area.end.x), r.rand(area.position.y, area.end.y))
		var c: Color = hr["hi"] if i % 3 == 0 else hr["deep"]
		var rad: float = r.rand(2.0, 3.6)
		var a0: float = r.rand(0.0, TAU)
		var coil: PackedVector2Array = []
		for j in range(4):
			var ang: float = a0 + float(j) * 1.25
			coil.append(a + Vector2(cos(ang), sin(ang)) * rad * (1.0 - float(j) * 0.15))
		r.ribbon(coil, 0.3, 1.3, 0.0, OrganicPathRenderer.hex(c), 0.42, 0.4)


## Outline with a small outward-pushed bump inserted between every pair of points: the
## irregular, cloud-like edge of coily hair (not a chain of circles: bumps vary in size).
## An open outline (`closed` false) gets no bump between its last and first point.
func _bumpy(p: PackedVector2Array, amp: float, closed: bool) -> PackedVector2Array:
	var r_out: PackedVector2Array = []
	var n: int = p.size()
	var centre: Vector2 = Vector2.ZERO
	for v in p:
		centre += v
	centre /= float(n)
	for i in range(n):
		var a: Vector2 = p[i]
		r_out.append(a)
		if not closed and i == n - 1:
			break
		var b: Vector2 = p[(i + 1) % n]
		var m: Vector2 = a.lerp(b, 0.5)
		var out: Vector2 = (m - centre).normalized()
		r_out.append(m + out * amp * (0.6 + 0.8 * float(i % 3) / 2.0))
	return r_out
