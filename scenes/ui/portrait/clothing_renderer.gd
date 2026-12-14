class_name ClothingRenderer
extends RefCounted
## Figure and garments of the organic portrait.
##
## The figure (neck, shoulders, upper arms and chest) is ONE contour, so the arms grow out
## of the shoulders. Garments follow the world sprite's cut for each era (0-3), gender and
## outfit number (`baju` 0-3; outfit 1 striped, outfit 3 plain, the others spotted) and are
## dressed with hand-made detail:
##   era 0 woman: a fur wrap of layered tufts, a braided leather strap with a bone toggle,
##       side lacing, a two-strand necklace of bone teeth and stone beads;
##   era 0 man: a pelt over one shoulder with a hanging tail, a stitched leather strap with
##       a bone toggle, a tooth pendant and a laced arm band;
##   era 1: a woven tunic with a laced V neck, a zigzag woven band and a shell pendant;
##   era 2: an embroidered collar; a fringed shawl (woman) or a stitched bag strap (man);
##   era 3: a layered bodice with a jewelled pendant and sash (woman), or leather shoulder
##       plates with a buckled chest strap (man); the chief's cape from era 2.
## A worker (appearance "kerja") wears the job's clothes over the tunic instead of the era's
## extras, as the sprite does (PixelArtFactory._hm_kerja_badan): a soldier's cuirass, a
## merchant's sash and purse strap, a scholar's stole, a sculptor's leather apron.
## Each surface is shaded by a soft pass cut by its own silhouette.
##
## Story 012 (design/game-brief.md Features item 10).
##
## Runs as: helper class (RefCounted) held as [code]clothing[/code] by CharacterComposer.gd;
##          draws into the portrait's OrganicPathRenderer taken from the [code]ctx[/code] dictionary.
## Uses: OrganicPathRenderer (paths, ribbons, masks), PainterlyShadingRenderer (colour ramps,
##       patches, brush strokes), HairRenderer.contour_x (neckline against the hair).
## Used by: character_composer.gd (draw_cape_back, draw_figure, draw_garment).
## Add here: new garments per era, body or shoulder shape, necklaces, pendants, cloth patterns.
## Not here: face and ears -> face_renderer.gd; hair and head accessories -> hair_renderer.gd;
##           which outfit a villager wears and the colours -> PixelArtFactory.gd
##           (get_appearance_colors, appearance key baju).

## Horizontal centre of the figure on the 240-wide canvas (SVG units).
const CX: float = 120.0
## Bottom edge the figure runs past (the canvas is 300 tall).
const BOTTOM: float = 306.0
## Neck half width for a woman and a man.
const NECK_HW_F: float = 14.5
## Neck half width of a man (SVG units).
const NECK_HW_M: float = 19.0
## Shoulder width multiplier for a woman and a man.
const SHOULDER_F: float = 0.92
## Shoulder width multiplier of a man.
const SHOULDER_M: float = 1.08
## Y of the shoulder line where the neck meets the trapezius.
const NECK_BASE_Y: float = 214.0
## Y of the top edge of an era-0 fur wrap for a woman.
const WRAP_TOP_F: float = 258.0
## Resolution of the soft shading passes on skin and cloth.
const SOFT_RES: float = 0.25
## Resolution of passes shaded halfway between crisp and soft.
const SEMI_SOFT_RES: float = 0.5


# ==============================================================================
# FIGURE
# ==============================================================================
## The figure's contour points: left arm bottom -> left neck top, right neck top -> right
## arm bottom.
func figure_points(ctx: Dictionary) -> PackedVector2Array:
	var r: OrganicPathRenderer = ctx["r"]
	var g: Dictionary = ctx["g"]
	var female: bool = ctx["female"]
	# neck half width: narrower for a woman, nudged by the jaw width
	var nw: float = (NECK_HW_F if female else NECK_HW_M) * lerpf(1.0, float(g["jaw"]), 0.3)
	var sh: float = SHOULDER_F if female else SHOULDER_M
	var neck_top: float = float(g["chin"].y) - 26.0 + float(ctx["traits"]["head_dy"])
	# right half of the contour from neck top to the bottom edge; the left half mirrors it
	var right: PackedVector2Array = [
		Vector2(CX + nw, neck_top), Vector2(CX + nw + 0.6, NECK_BASE_Y), Vector2(CX + nw + 16.0, 226.0), Vector2(CX + 60.0 * sh, 236.0),
		Vector2(CX + 80.0 * sh, 248.0), Vector2(CX + 90.0 * sh, 266.0), Vector2(CX + 93.0 * sh, 290.0), Vector2(CX + 94.0 * sh, BOTTOM)]
	var left: PackedVector2Array = OrganicPathRenderer.mirror(right, CX)
	right = r.jitter(right, 1.0)
	left = r.jitter(left, 1.0)
	var pts: PackedVector2Array = []
	for i in range(left.size() - 1, -1, -1):
		pts.append(left[i])
	pts.append_array(right)
	return pts


## Index of the right neck-top point in figure_points() (the left one is just before it).
static func neck_index(pts: PackedVector2Array) -> int:
	return floori(pts.size() / 2.0)


## Skin of the figure with soft anatomy: neck shadow, collarbones, deltoids, armpits.
func draw_figure(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var s: PainterlyShadingRenderer = ctx["s"]
	var g: Dictionary = ctx["g"]
	var sk: Dictionary = ctx["skin"]
	var female: bool = ctx["female"]
	# one closed contour: neck, shoulders and arms
	var pts: PackedVector2Array = figure_points(ctx)
	ctx["figure"] = pts
	var n: int = pts.size()
	var ni: int = neck_index(pts)
	# sharp corners at the neck top and the bottom edge
	var d: String = OrganicPathRenderer.smooth_closed(pts, [0, ni - 1, ni, n - 1])
	var chin: Vector2 = g["chin"]
	var sh: float = SHOULDER_F if female else SHOULDER_M
	var nw: float = absf(pts[ni].x - CX)
	# skin base fill, then soft light and shadow cut by the "figure" mask
	r.begin_crisp()
	r.fill_masked(d, r.linear(sk["hi"], sk["mid"], Vector2(CX - 70.0, 220.0), Vector2(CX + 60.0, BOTTOM)), "figure")
	r.begin_soft("figure", SOFT_RES)
	s.glow(sk["hi"], Vector2(CX - 80.0 * sh, 252.0), 18.0, 14.0, -30.0, 0.5)
	s.glow(sk["deep"], Vector2(CX + 84.0 * sh, 276.0), 16.0, 34.0, 0.0, 0.45)
	s.glow(sk["sh"], Vector2(CX + 18.0, 266.0), 34.0, 18.0, 0.0, 0.26)
	s.glow(Color("#d0605a"), Vector2(CX, 240.0), 40.0, 10.0, 0.0, 0.06)
	# light falls off down the body; hair beside the neck shades the neck and shoulders
	s.glow(sk["deep"], Vector2(CX, BOTTOM), 100.0, 26.0, 0.0, 0.28)
	if float(ctx["hair_geo"].get("back_len", 0.0)) > 0.0:
		for side: float in [-1.0, 1.0]:
			s.glow(sk["deep"], Vector2(CX + side * (nw + 8.0), chin.y + 6.0), 9.0, 22.0, 0.0, 0.4 if side > 0.0 else 0.28)
			s.glow(sk["deep"], Vector2(CX + side * 52.0 * sh, 234.0), 16.0, 6.0, 0.0, 0.28 if side > 0.0 else 0.18)
	# form shadows under the chin, collarbone and deltoid creases
	r.begin_soft("figure", SEMI_SOFT_RES)
	s.contour_strokes(pts, sk["hi"], sk["sh"], CX, 10)
	s.form_shadow(PackedVector2Array([Vector2(CX - nw - 4.0, chin.y - 30.0), Vector2(CX + nw + 4.0, chin.y - 30.0), Vector2(CX + nw + 3.0, chin.y - 10.0),
		Vector2(CX + 4.0, chin.y + 10.0), Vector2(CX - 6.0, chin.y + 7.0), Vector2(CX - nw - 3.0, chin.y - 8.0)]), sk["sh"], 0.8, 1.2)
	s.form_shadow(PackedVector2Array([Vector2(CX + nw * 0.45, chin.y - 4.0), Vector2(CX + nw + 3.0, chin.y - 6.0), Vector2(CX + nw + 4.0, NECK_BASE_Y + 6.0), Vector2(CX + nw * 0.55, NECK_BASE_Y - 2.0)]), sk["deep"], 0.3, 1.0)
	if not female:
		for side: float in [-1.0, 1.0]:
			s.crease(PackedVector2Array([Vector2(CX + side * nw * 0.85, chin.y - 4.0), Vector2(CX + side * nw * 0.45, chin.y + 14.0), Vector2(CX + side * 4.0, 222.0)]), sk["sh"], 2.6, 0.32)
		s.glow(sk["hi"], Vector2(CX - 1.0, chin.y + 12.0), 3.0, 4.5, 0.0, 0.45)
		s.glow(sk["sh"], Vector2(CX + 1.5, chin.y + 16.5), 3.0, 1.6, 0.0, 0.4)
	s.glow(sk["sh"], Vector2(CX, 223.0), 6.0, 4.0, 0.0, 0.5)
	for side: float in [-1.0, 1.0]:
		var c: PackedVector2Array = [Vector2(CX + side * 7.0, 226.0), Vector2(CX + side * 22.0, 231.0), Vector2(CX + side * 40.0 * sh, 229.0), Vector2(CX + side * 52.0 * sh, 233.0)]
		s.crease(c, sk["sh"], 2.8, 0.45 if side > 0.0 else 0.32)
		r.ribbon(OrganicPathRenderer.shifted(c, Vector2(0, -2.4)), 0.2, 1.8, 0.2, OrganicPathRenderer.hex(sk["hi"]), 0.35, 0.45)
	s.crease(PackedVector2Array([Vector2(CX - 64.0 * sh, 256.0), Vector2(CX - 68.0 * sh, 276.0), Vector2(CX - 66.0 * sh, BOTTOM)]), sk["sh"], 5.0, 0.45)
	s.crease(PackedVector2Array([Vector2(CX + 64.0 * sh, 256.0), Vector2(CX + 68.0 * sh, 276.0), Vector2(CX + 66.0 * sh, BOTTOM)]), sk["deep"], 6.0, 0.45)
	# warm scattering at the shoulder's shadow edge, cool rim along the shadow-side contour
	s.crease(PackedVector2Array([Vector2(CX + 58.0 * sh, 246.0), Vector2(CX + 62.0 * sh, 276.0), Vector2(CX + 60.0 * sh, BOTTOM)]), PainterlyShadingRenderer.sss(sk["mid"]), 4.0, 0.2)
	var rim: PackedVector2Array = []
	for i in range(ni + 2, n):
		rim.append(pts[i] + Vector2(-2.5, 0.5))
	s.crease(rim, PainterlyShadingRenderer.RIM_LIGHT, 3.0, 0.22)
	r.begin_crisp()
	s.lost_and_found_line(pts, sk["line"], 0.8, CX)


# ==============================================================================
# CAPE (behind the figure)
# ==============================================================================
## The chief's cape from era 2, drawn before the figure so it falls behind the shoulders.
func draw_cape_back(ctx: Dictionary) -> void:
	if not (bool(ctx["chief"]) and int(ctx["era"]) >= 2) or int(ctx.get("era_real", 0)) >= 8:
		return
	# the chief's cape exists from era 2 only
	var r: OrganicPathRenderer = ctx["r"]
	var cape: Dictionary = ctx["cape"]
	var sh: float = SHOULDER_F if bool(ctx["female"]) else SHOULDER_M
	var back: PackedVector2Array = r.jitter(PackedVector2Array([
		Vector2(CX - 40.0, 214.0), Vector2(CX + 40.0, 214.0), Vector2(CX + 96.0 * sh, 246.0), Vector2(CX + 110.0 * sh, BOTTOM),
		Vector2(CX - 110.0 * sh, BOTTOM), Vector2(CX - 96.0 * sh, 246.0)]), 1.0)
	r.begin_crisp()
	r.fill(OrganicPathRenderer.smooth_closed(back, [3, 4]), r.linear(cape["mid"], cape["deep"], Vector2(CX - 90.0, 230.0), Vector2(CX + 90.0, BOTTOM)))


# ==============================================================================
# GARMENTS
# ==============================================================================
## The outfit for the character's era, gender and outfit number.
func draw_garment(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var era: int = ctx["era"]
	r.begin_crisp()
	# -> Renaissance and later: shirts, coats, suits, uniforms, T-shirts and dresses
	if int(ctx.get("era_real", 0)) >= 7:
		_later_garment(ctx)
		if bool(ctx["chief"]) and int(ctx["era_real"]) == 7:
			r.begin_crisp()
			_cape_front(ctx)
		_flush_contact_shadows(ctx)
		return
	# -> era 0: fur wrap (woman) or pelt (man); later eras: woven tunic
	if era == 0:
		if bool(ctx["female"]):
			_fur_wrap(ctx)
		else:
			_fur_pelt(ctx)
	else:
		_tunic(ctx)
	# -> the job's clothes over the garment (soldier, merchant, scholar, sculptor)
	if str(ctx.get("kerja", "")) != "":
		r.begin_crisp()
		_job_clothes(ctx)
	# the chief's cape front goes over the garment
	if bool(ctx["chief"]) and era >= 2:
		r.begin_crisp()
		_cape_front(ctx)
	# paint the contact shadows collected while drawing
	_flush_contact_shadows(ctx)


## Era 0, woman.
func _fur_wrap(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var s: PainterlyShadingRenderer = ctx["s"]
	var cl: Dictionary = ctx["cloth"]
	var lt: Dictionary = ctx["leather"]
	var sh: float = SHOULDER_F
	var fig: PackedVector2Array = ctx["figure"]
	var ni: int = neck_index(fig)
	var shoulder: Vector2 = fig[ni - 3].lerp(fig[ni - 4], 0.45) + Vector2(0, 4.0)
	var strap_end: Vector2 = Vector2(CX - 40.0, WRAP_TOP_F + 6.0)
	var strap: PackedVector2Array = [shoulder, shoulder.lerp(strap_end, 0.5) + Vector2(-2.0, 0), strap_end]
	r.ribbon_masked(strap, 7.0, 7.4, 7.0, OrganicPathRenderer.hex(lt["mid"]), "garment", 1.0, 0.5)
	_contact_shadow(ctx, strap, Vector2(2.5, 2.0), 8.0, 0.4)
	_braid_marks(ctx, strap, 6.0, lt)
	var top: PackedVector2Array = []
	var corners: Array = []
	var x0: float = CX - 90.0 * sh
	var x1: float = CX + 90.0 * sh
	var tufts: int = 15
	for i in range(tufts + 1):
		var t: float = float(i) / float(tufts)
		var x: float = lerpf(x0, x1, t)
		var sag: float = sin(t * PI) * -4.0 + (6.0 if i == 0 or i == tufts else 0.0)
		top.append(Vector2(x + r.rand(-1.5, 1.5), WRAP_TOP_F + sag + r.rand(2.0, 4.0)))
		if i < tufts:
			corners.append(top.size())
			top.append(Vector2(x + (x1 - x0) / float(tufts) * 0.5 + r.rand(-1.5, 1.5), WRAP_TOP_F + sag - r.rand(3.0, 6.5)))
	var wrap: PackedVector2Array = top.duplicate()
	wrap.append(Vector2(x1 + 4.0, BOTTOM))
	wrap.append(Vector2(x0 - 4.0, BOTTOM))
	corners.append(wrap.size() - 2)
	corners.append(wrap.size() - 1)
	var wd: String = OrganicPathRenderer.smooth_closed(wrap, corners, 0.7)
	r.fill_masked(wd, r.linear(cl["hi"], cl["sh"], Vector2(CX - 70.0, WRAP_TOP_F), Vector2(CX + 70.0, BOTTOM)), "garment")
	_contact_shadow(ctx, top, Vector2(0.0, -2.5), 6.0, 0.36)
	r.begin_clip(wd)
	_pattern(ctx, Rect2(x0, WRAP_TOP_F + 6.0, x1 - x0, BOTTOM - WRAP_TOP_F), cl)
	for row in range(4):
		var y: float = WRAP_TOP_F + 2.0 + float(row) * 12.0
		_tuft_row(ctx, Vector2(x0 - 4.0, y), Vector2(x1 + 4.0, y + 2.0), 16, 12.0, 4.6, cl)
	r.end_clip()
	for i in range(0, top.size(), 2):
		var p: Vector2 = top[i]
		r.ribbon(PackedVector2Array([p + Vector2(0, 3.0), p + Vector2(r.rand(-1.5, 1.5), -1.0), p + Vector2(r.rand(-2.5, 2.5), -4.5)]), 3.0, 2.4, 0.0, OrganicPathRenderer.hex(cl["hi"]), 0.8, 0.3)
	_lacing(ctx, Vector2(CX - 34.0, WRAP_TOP_F + 8.0), Vector2(CX - 30.0, 300.0), 3, 4.0, ctx["rope"])
	r.ribbon(PackedVector2Array([strap_end + Vector2(-4.5, 0.5), strap_end, strap_end + Vector2(4.5, -0.5)]), 2.4, 3.0, 2.4, OrganicPathRenderer.hex(ctx["bone"]["mid"]), 1.0, 0.5)
	r.begin_soft("garment", SOFT_RES)
	s.glow(cl["deep"], Vector2(CX + 60.0, 290.0), 44.0, 26.0, 0.0, 0.45)
	s.glow(cl["deep"], Vector2(CX, WRAP_TOP_F + 6.0), 90.0, 6.0, 0.0, 0.32)
	s.glow(cl["hi"], Vector2(CX - 54.0, WRAP_TOP_F + 18.0), 26.0, 12.0, 0.0, 0.3)
	s.colour_patches(Rect2(x0, WRAP_TOP_F, x1 - x0, BOTTOM - WRAP_TOP_F), cl["mid"], 5)
	s.glow(cl["deep"], Vector2(CX, BOTTOM), 100.0, 22.0, 0.0, 0.3)
	r.begin_crisp()
	_necklace(ctx, true)


## Era 0, man.
func _fur_pelt(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var s: PainterlyShadingRenderer = ctx["s"]
	var cl: Dictionary = ctx["cloth"]
	var lt: Dictionary = ctx["leather"]
	var sh: float = SHOULDER_M
	var strap: PackedVector2Array = [Vector2(CX - 58.0 * sh, 230.0), Vector2(CX - 4.0, 262.0), Vector2(CX + 54.0 * sh, BOTTOM)]
	r.ribbon_masked(strap, 7.0, 7.4, 7.0, r.linear(lt["hi"], lt["sh"], strap[0], strap[2]), "garment", 1.0, 0.5)
	_contact_shadow(ctx, strap, Vector2(2.0, 2.5), 8.0, 0.38)
	_stitches(ctx, OrganicPathRenderer.shifted(strap, Vector2(0, -2.4)), lt["hi"])
	_stitches(ctx, OrganicPathRenderer.shifted(strap, Vector2(0, 2.4)), lt["deep"])
	var a0: Vector2 = Vector2(CX + 30.0, 220.0)
	var a1: Vector2 = Vector2(CX + 92.0 * sh, 252.0)
	var b0: Vector2 = Vector2(CX - 84.0, BOTTOM)
	var b1: Vector2 = Vector2(CX - 30.0, BOTTOM)
	var edge_l: PackedVector2Array = []
	var edge_r: PackedVector2Array = []
	var steps: int = 11
	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		var dir: Vector2 = (b0 - a0).normalized()
		var nor: Vector2 = Vector2(-dir.y, dir.x)
		var tuft: float = 0.0 if i % 2 == 0 else 4.0
		edge_l.append(a0.lerp(b0, t) + nor * (tuft + r.rand(-0.8, 0.8)))
		edge_r.append(a1.lerp(b1, t) - nor * (tuft + r.rand(-0.8, 0.8)))
	var pelt: PackedVector2Array = edge_l.duplicate()
	var corners: Array = []
	for i in range(edge_l.size()):
		if i % 2 == 1:
			corners.append(i)
	var base_idx: int = pelt.size()
	for i in range(edge_r.size() - 1, -1, -1):
		pelt.append(edge_r[i])
		if i % 2 == 1:
			corners.append(base_idx + (edge_r.size() - 1 - i))
	var pd: String = OrganicPathRenderer.smooth_closed(pelt, corners, 0.7)
	_contact_shadow(ctx, PackedVector2Array([a1, a1.lerp(b1, 0.5), b1]), Vector2(4.0, 4.0), 9.0, 0.42)
	_contact_shadow(ctx, PackedVector2Array([a0, a0.lerp(b0, 0.3)]), Vector2(-1.5, -2.5), 5.0, 0.3)
	r.fill_masked(pd, r.linear(cl["hi"], cl["sh"], a0, b0.lerp(b1, 0.5)), "garment")
	r.begin_clip(pd)
	_pattern(ctx, Rect2(CX - 80.0, 226.0, 170.0, 84.0), cl)
	for row in range(6):
		var t0: float = float(row) / 6.0
		_tuft_row(ctx, a0.lerp(b0, t0) + Vector2(4.0, 2.0), a1.lerp(b1, t0) + Vector2(-4.0, 2.0), 7, 12.0, 4.6, cl)
	r.end_clip()
	var tail: PackedVector2Array = [Vector2(CX + 70.0 * sh, 236.0), Vector2(CX + 74.0 * sh, 256.0), Vector2(CX + 70.0 * sh, 282.0)]
	r.ribbon_masked(tail, 9.0, 10.0, 0.0, r.linear(cl["mid"], cl["deep"], tail[0], tail[2]), "garment", 1.0, 0.4)
	_tuft_row(ctx, tail[1] + Vector2(-4.0, 8.0), tail[1] + Vector2(4.0, 12.0), 3, 10.0, 3.6, cl)
	var toggle: Vector2 = Vector2(CX - 18.0, 254.0)
	r.ribbon(PackedVector2Array([toggle + Vector2(-5.0, -1.5), toggle, toggle + Vector2(5.0, 1.5)]), 2.4, 3.2, 2.4, r.linear(ctx["bone"]["hi"], ctx["bone"]["sh"], toggle + Vector2(-5, 0), toggle + Vector2(5, 0)), 1.0, 0.5)
	_arm_band(ctx, -1.0)
	r.begin_soft("garment", SOFT_RES)
	s.glow(cl["deep"], b1 + Vector2(-8.0, -14.0), 26.0, 22.0, 0.0, 0.4)
	s.glow(cl["hi"], a0.lerp(a1, 0.4) + Vector2(0, 8.0), 20.0, 10.0, 25.0, 0.35)
	s.glow(cl["deep"], a1 + Vector2(-2.0, 10.0), 10.0, 18.0, 0.0, 0.35)
	s.colour_patches(Rect2(CX - 80.0, 226.0, 170.0, 80.0), cl["mid"], 5)
	s.glow(cl["deep"], Vector2(CX, BOTTOM), 100.0, 22.0, 0.0, 0.3)
	r.begin_crisp()
	_necklace(ctx, false)


## Eras 1-3: a sleeveless tunic with a shaped neckline and the era's dressing.
func _tunic(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var s: PainterlyShadingRenderer = ctx["s"]
	var era: int = ctx["era"]
	var female: bool = ctx["female"]
	var cl: Dictionary = ctx["cloth2"] if (female and era == 3) else ctx["cloth"]
	var trim: Dictionary = ctx["trim"]
	var fig: PackedVector2Array = ctx["figure"]
	var nw: float = absf(fig[neck_index(fig)].x - CX)
	var sh: float = SHOULDER_F if female else SHOULDER_M
	var neck_dip: float = 240.0 if era == 1 else (236.0 if female else 232.0)
	var right: PackedVector2Array = [
		Vector2(CX + nw + 4.0, NECK_BASE_Y + 4.0), Vector2(CX + nw + 18.0, 226.0), Vector2(CX + 56.0 * sh, 236.0),
		Vector2(CX + 64.0 * sh, 256.0), Vector2(CX + 66.0 * sh, 280.0), Vector2(CX + 67.0 * sh, BOTTOM)]
	var left: PackedVector2Array = r.jitter(OrganicPathRenderer.mirror(right, CX), 0.8)
	right = r.jitter(right, 0.8)
	var neck_curve: PackedVector2Array = [Vector2(CX + nw * 0.6, NECK_BASE_Y + 14.0), Vector2(CX + r.rand(-1.0, 1.0), neck_dip), Vector2(CX - nw * 0.6, NECK_BASE_Y + 14.0)]
	# outline: up the left side, across the neckline, down the right side; the hem closes it
	var tunic: PackedVector2Array = []
	for i in range(left.size() - 1, -1, -1):
		tunic.append(left[i])
	tunic.append(neck_curve[2])
	tunic.append(neck_curve[1])
	tunic.append(neck_curve[0])
	tunic.append_array(right)
	var td: String = OrganicPathRenderer.smooth_closed(tunic, [0, left.size() - 1, left.size() + 3, tunic.size() - 1])
	r.fill_masked(td, r.linear(cl["hi"], cl["sh"], Vector2(CX - 60.0, 226.0), Vector2(CX + 60.0, BOTTOM)), "garment")
	_contact_shadow(ctx, PackedVector2Array([left[0], neck_curve[2], neck_curve[1], neck_curve[0], right[0]]), Vector2(0.0, -2.5), 5.0, 0.34)
	_contact_shadow(ctx, PackedVector2Array([right[2], right[3], right[4], right[5]]), Vector2(2.5, 0.0), 6.0, 0.36)
	_contact_shadow(ctx, PackedVector2Array([left[2], left[3], left[4], left[5]]), Vector2(-2.5, 0.0), 5.0, 0.24)
	r.begin_clip(td)
	_weave(ctx, Rect2(CX - 70.0 * sh, 226.0, 140.0 * sh, 82.0), cl)
	_pattern(ctx, Rect2(CX - 60.0 * sh, 246.0, 120.0 * sh, 60.0), cl)
	if female and era == 3:
		var skirt: Dictionary = ctx["cloth"]
		var waist: PackedVector2Array = [Vector2(CX - 80.0, 290.0), Vector2(CX, 284.0 + r.rand(-1, 1)), Vector2(CX + 80.0, 291.0), Vector2(CX + 80.0, BOTTOM + 4.0), Vector2(CX - 80.0, BOTTOM + 4.0)]
		r.fill(OrganicPathRenderer.smooth_closed(waist, [0, 2, 3, 4]), r.linear(skirt["hi"], skirt["sh"], Vector2(CX - 40.0, 284.0), Vector2(CX + 40.0, BOTTOM)))
	r.end_clip()
	r.begin_soft("garment", SEMI_SOFT_RES)
	for k in range(5):
		var x: float = CX - 50.0 * sh + float(k) * 25.0 * sh + r.rand(-4.0, 4.0)
		s.crease(PackedVector2Array([Vector2(x, 244.0 + r.rand(0, 8)), Vector2(x + r.rand(-3, 3), 270.0), Vector2(x + (CX - x) * 0.12, BOTTOM)]), cl["sh"], 4.0, 0.42)
		r.ribbon(PackedVector2Array([Vector2(x - 4.0, 250.0), Vector2(x - 5.0, 276.0), Vector2(x - 4.0, BOTTOM)]), 0.2, 2.4, 0.6, OrganicPathRenderer.hex(cl["hi"]), 0.24, 0.5)
	r.begin_soft("garment", SOFT_RES)
	s.glow(cl["deep"], Vector2(CX + 54.0 * sh, 280.0), 24.0, 38.0, 0.0, 0.45)
	s.glow(cl["hi"], Vector2(CX - 44.0 * sh, 246.0), 22.0, 13.0, -20.0, 0.32)
	s.glow(cl["deep"], Vector2(CX, NECK_BASE_Y + 24.0), 30.0, 8.0, 0.0, 0.3)
	s.colour_patches(Rect2(CX - 64.0 * sh, 232.0, 128.0 * sh, 74.0), cl["mid"], 6)
	s.glow(cl["deep"], Vector2(CX, BOTTOM), 100.0, 22.0, 0.0, 0.3)
	r.begin_crisp()
	_stitches(ctx, PackedVector2Array([right[0] + Vector2(-1, 2), right[1] + Vector2(0, 2), right[2] + Vector2(0, 2)]), cl["deep"])
	_stitches(ctx, PackedVector2Array([left[0] + Vector2(1, 2), left[1] + Vector2(0, 2), left[2] + Vector2(0, 2)]), cl["deep"])
	var hem: PackedVector2Array = [left[0] + Vector2(1.0, 1.0), neck_curve[2] + Vector2(0, 1.0), neck_curve[1] + Vector2(0, 1.2), neck_curve[0] + Vector2(0, 1.0), right[0] + Vector2(-1.0, 1.0)]
	if era == 1:
		_motif_band(ctx, hem, 5.0, trim, false)
		_lacing(ctx, neck_curve[1] + Vector2(0, -14.0), neck_curve[1] + Vector2(0, 2.0), 2, 4.0, ctx["rope"])
		_shell_pendant(ctx, Vector2(CX + 1.0, neck_dip + 10.0))
	else:
		_motif_band(ctx, hem, 6.4, trim, true)
		if str(ctx.get("kerja", "")) != "":
			pass  # a worker wears the job's clothes instead (_job_clothes)
		elif era == 2:
			if female:
				_shawl(ctx)
			else:
				_bag_strap(ctx)
		elif female:
			_sash(ctx)
			_jewel_pendant(ctx, Vector2(CX, neck_dip + 8.0))
		else:
			_pauldrons(ctx)
			_chest_strap(ctx)
	if bool(ctx["chief"]) and era >= 2:
		var brooch: Vector2 = Vector2(CX + 30.0, 234.0)
		r.ellipse(brooch, 3.6, 3.2, r.radial(trim["hi"], trim["mid"], trim["deep"], brooch + Vector2(-1, -1), 4.0))


# ==============================================================================
# LATER ERAS (Renaissance to Contemporary, era_real 7..11)
# ==============================================================================
## The later eras' clothes, cut as the world sprite wears them (ctx "gaya_baju" from
## PixelArtFactory._hm_palet_zaman): shirts, waistcoats, coats, suits, uniforms, T-shirts,
## hoodies, gowns and dresses. A shaped body of the main tone, then collars, lapels, ties,
## buttons, pockets and hoods over it.
func _later_garment(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var s: PainterlyShadingRenderer = ctx["s"]
	var female: bool = ctx["female"]
	var gaya_b: String = str(ctx.get("gaya_baju", "kaos"))
	var cl: Dictionary = ctx["cloth"]
	var c2: Dictionary = ctx["cloth2"]
	var trim: Dictionary = ctx["trim"]
	var fig: PackedVector2Array = ctx["figure"]
	var nw: float = absf(fig[neck_index(fig)].x - CX)
	var sh: float = SHOULDER_F if female else SHOULDER_M
	# the base of the garment: a white shirt or blouse under a waistcoat, else the main cloth
	var base: Dictionary = c2 if gaya_b in ["rompi", "blus_rok"] else cl
	var neck_dip: float = NECK_BASE_Y + 12.0
	match gaya_b:
		"gaun_korset", "kaos", "gaun_lutut":
			neck_dip = NECK_BASE_Y + 24.0
		"gaun_panjang", "hoodie":
			neck_dip = NECK_BASE_Y + 4.0
	# sleeved: the outline runs out past the shoulders and arms, and the figure mask cuts it
	var right: PackedVector2Array = [
		Vector2(CX + nw + 2.0, NECK_BASE_Y + 2.0), Vector2(CX + nw + 24.0, 220.0), Vector2(CX + 84.0 * sh, 228.0),
		Vector2(CX + 112.0 * sh, 250.0), Vector2(CX + 118.0 * sh, 280.0), Vector2(CX + 120.0 * sh, BOTTOM)]
	var left: PackedVector2Array = r.jitter(OrganicPathRenderer.mirror(right, CX), 0.5)
	right = r.jitter(right, 0.5)
	var neck_curve: PackedVector2Array = [Vector2(CX + nw * 0.7, NECK_BASE_Y + 8.0), Vector2(CX, neck_dip), Vector2(CX - nw * 0.7, NECK_BASE_Y + 8.0)]
	var body: PackedVector2Array = []
	for i in range(left.size() - 1, -1, -1):
		body.append(left[i])
	body.append(neck_curve[2])
	body.append(neck_curve[1])
	body.append(neck_curve[0])
	body.append_array(right)
	var bd: String = OrganicPathRenderer.smooth_closed(body, [0, left.size() - 1, left.size() + 3, body.size() - 1])
	r.fill_masked(bd, r.linear(base["hi"], base["sh"], Vector2(CX - 60.0, 224.0), Vector2(CX + 70.0, BOTTOM)), "garment")
	_contact_shadow(ctx, PackedVector2Array([left[0], neck_curve[2], neck_curve[1], neck_curve[0], right[0]]), Vector2(0.0, -2.5), 5.0, 0.34)
	r.begin_clip(bd)
	match gaya_b:
		"rompi":
			# the waistcoat over the shirt: two front panels below the collarbones
			for side: float in [-1.0, 1.0]:
				var p: PackedVector2Array = [Vector2(CX + side * 2.0, 232.0), Vector2(CX + side * 46.0, 236.0), Vector2(CX + side * 56.0 * sh, 250.0), Vector2(CX + side * 60.0 * sh, BOTTOM + 4.0), Vector2(CX + side * 4.0, BOTTOM + 4.0)]
				r.fill(OrganicPathRenderer.smooth_closed(p, [0, 3, 4]), r.linear(cl["hi"] if side < 0.0 else cl["mid"], cl["deep"], p[0], p[3]))
			for k in range(4):
				var b: Vector2 = Vector2(CX + 5.0, 246.0 + float(k) * 15.0)
				r.ellipse(b, 2.4, 2.4, r.radial(trim["hi"], trim["mid"], trim["deep"], b + Vector2(-0.6, -0.6), 2.6))
		"blus_rok":
			var sk: PackedVector2Array = [Vector2(CX - 90.0, 292.0), Vector2(CX, 288.0), Vector2(CX + 90.0, 293.0), Vector2(CX + 90.0, BOTTOM + 4.0), Vector2(CX - 90.0, BOTTOM + 4.0)]
			r.fill(OrganicPathRenderer.smooth_closed(sk, [0, 2, 3, 4]), r.linear(cl["hi"], cl["sh"], Vector2(CX - 40.0, 288.0), Vector2(CX + 40.0, BOTTOM)))
		"gaun_korset":
			# the bodice laced over the gown, a chemise edge in the square neckline
			var bod: PackedVector2Array = [Vector2(CX - 40.0, 238.0), Vector2(CX + 40.0, 238.0), Vector2(CX + 46.0 * sh, BOTTOM + 4.0), Vector2(CX - 46.0 * sh, BOTTOM + 4.0)]
			r.fill(OrganicPathRenderer.smooth_closed(bod, [0, 1, 2, 3]), r.linear(c2["hi"], c2["sh"], bod[0], bod[2]))
			r.ribbon(PackedVector2Array([Vector2(CX - 40.0, 239.0), Vector2(CX, 240.0), Vector2(CX + 40.0, 239.0)]), 3.0, 3.4, 3.0, OrganicPathRenderer.hex(Color("#efe8d8")), 1.0, 0.5)
			_lacing(ctx, Vector2(CX, 246.0), Vector2(CX, BOTTOM - 4.0), 4, 6.0, trim)
		"jas_panjang", "setelan":
			# a coat or suit jacket open over a white shirt: two lapels and the shirt between
			var vee: PackedVector2Array = [Vector2(CX - nw * 0.7, NECK_BASE_Y + 6.0), Vector2(CX + nw * 0.7, NECK_BASE_Y + 6.0), Vector2(CX + 4.0, 282.0), Vector2(CX - 4.0, 282.0)]
			r.fill(OrganicPathRenderer.smooth_closed(vee, [0, 1, 2, 3]), r.linear(c2["hi"], c2["mid"], vee[0], vee[2]))
			for side: float in [-1.0, 1.0]:
				var lap: PackedVector2Array = [Vector2(CX + side * nw * 0.75, NECK_BASE_Y + 6.0), Vector2(CX + side * (nw + 14.0), 232.0), Vector2(CX + side * 20.0, 258.0), Vector2(CX + side * 4.0, 282.0)]
				r.fill(OrganicPathRenderer.smooth_closed(lap, [0, 1, 2, 3]), r.linear(cl["hi"] if side < 0.0 else cl["mid"], cl["deep"], lap[0], lap[3]))
				_contact_shadow(ctx, PackedVector2Array([lap[0], lap[2], lap[3]]), Vector2(-side * 2.0, 1.0), 4.0, 0.3)
			if gaya_b == "setelan":
				var tie: PackedVector2Array = [Vector2(CX - 4.0, NECK_BASE_Y + 12.0), Vector2(CX + 4.0, NECK_BASE_Y + 12.0), Vector2(CX + 7.0, 272.0), Vector2(CX, 282.0), Vector2(CX - 7.0, 272.0)]
				r.fill(OrganicPathRenderer.smooth_closed(tie, [0, 1, 2, 3, 4]), r.linear(trim["hi"], trim["deep"], tie[0], tie[3]))
				r.ellipse(Vector2(CX, NECK_BASE_Y + 12.0), 5.0, 4.0, r.radial(trim["hi"], trim["mid"], trim["deep"], Vector2(CX - 1.0, NECK_BASE_Y + 11.0), 5.0))
			else:
				r.ellipse(Vector2(CX, NECK_BASE_Y + 14.0), 9.0, 6.0, r.radial(Color("#ffffff"), c2["mid"], c2["sh"], Vector2(CX - 2.0, NECK_BASE_Y + 12.0), 9.0))
			for k in range(2):
				var b2: Vector2 = Vector2(CX + 10.0, 288.0 + float(k) * 12.0)
				r.ellipse(b2, 2.6, 2.6, r.radial(trim["hi"], trim["mid"], trim["deep"], b2, 2.8))
		"doublet":
			# slashes showing the shirt, a row of gold buttons
			for k in range(-2, 3):
				var x: float = CX + float(k) * 16.0
				r.ribbon(PackedVector2Array([Vector2(x, 240.0), Vector2(x + 1.0, 262.0), Vector2(x, 284.0)]), 1.2, 2.4, 1.2, OrganicPathRenderer.hex(c2["mid"]), 1.0, 0.5)
			for k in range(5):
				var b3: Vector2 = Vector2(CX, 236.0 + float(k) * 14.0)
				r.ellipse(b3, 2.6, 2.6, r.radial(trim["hi"], trim["mid"], trim["deep"], b3 + Vector2(-0.6, -0.6), 2.8))
		"kemeja", "seragam", "seragam_sekolah":
			# placket and buttons; pockets for a uniform; a tie and badge for a school uniform
			r.ribbon(PackedVector2Array([Vector2(CX, NECK_BASE_Y + 10.0), Vector2(CX + 0.5, 262.0), Vector2(CX, BOTTOM)]), 1.0, 1.0, 1.0, OrganicPathRenderer.hex(cl["sh"]), 0.8, 0.5)
			for k in range(4):
				var b4: Vector2 = Vector2(CX + 3.0, 240.0 + float(k) * 18.0)
				r.ellipse(b4, 1.8, 1.8, r.radial(cl["hi"], cl["mid"], cl["deep"], b4, 2.0))
			if gaya_b == "seragam":
				for side: float in [-1.0, 1.0]:
					var pk: PackedVector2Array = [Vector2(CX + side * 18.0, 250.0), Vector2(CX + side * 44.0, 250.0), Vector2(CX + side * 44.0, 276.0), Vector2(CX + side * 18.0, 276.0)]
					r.fill(OrganicPathRenderer.smooth_closed(pk, [0, 1, 2, 3]), r.linear(cl["mid"], cl["deep"], pk[0], pk[2]), 0.6)
					r.ribbon(PackedVector2Array([Vector2(CX + side * 50.0 * sh, 226.0), Vector2(CX + side * 64.0 * sh, 234.0)]), 3.0, 3.4, 3.0, OrganicPathRenderer.hex(trim["mid"]), 1.0, 0.4)
				r.ellipse(Vector2(CX - 30.0, 244.0), 4.0, 4.0, r.radial(trim["hi"], trim["mid"], trim["deep"], Vector2(CX - 31.0, 243.0), 4.4))
			elif gaya_b == "seragam_sekolah":
				var tie2: PackedVector2Array = [Vector2(CX - 4.0, NECK_BASE_Y + 12.0), Vector2(CX + 4.0, NECK_BASE_Y + 12.0), Vector2(CX + 6.0, 270.0), Vector2(CX, 279.0), Vector2(CX - 6.0, 270.0)]
				r.fill(OrganicPathRenderer.smooth_closed(tie2, [0, 1, 2, 3, 4]), r.linear(trim["hi"], trim["deep"], tie2[0], tie2[3]))
				var badge: PackedVector2Array = [Vector2(CX - 44.0, 246.0), Vector2(CX - 26.0, 246.0), Vector2(CX - 26.0, 262.0), Vector2(CX - 35.0, 268.0), Vector2(CX - 44.0, 262.0)]
				r.fill(OrganicPathRenderer.smooth_closed(badge, [0, 1, 2, 3, 4]), r.linear(Color("#e8c050"), Color("#8a6420"), badge[0], badge[3]))
		"hoodie":
			r.ribbon(PackedVector2Array([Vector2(CX - 8.0, NECK_BASE_Y + 14.0), Vector2(CX - 9.0, 250.0), Vector2(CX - 8.0, 262.0)]), 1.2, 1.4, 1.2, OrganicPathRenderer.hex(Color("#f1f1ee")), 1.0, 0.5)
			r.ribbon(PackedVector2Array([Vector2(CX + 8.0, NECK_BASE_Y + 14.0), Vector2(CX + 9.0, 252.0), Vector2(CX + 8.0, 264.0)]), 1.2, 1.4, 1.2, OrganicPathRenderer.hex(Color("#f1f1ee")), 1.0, 0.5)
			var pocket: PackedVector2Array = [Vector2(CX - 40.0, 282.0), Vector2(CX + 40.0, 282.0), Vector2(CX + 48.0, BOTTOM + 4.0), Vector2(CX - 48.0, BOTTOM + 4.0)]
			r.fill(OrganicPathRenderer.smooth_closed(pocket, [0, 1, 2, 3]), r.linear(cl["mid"], cl["deep"], pocket[0], pocket[2]), 0.55)
		"kaos":
			if int(ctx.get("zv", 0)) % 3 == 1:
				r.ellipse(Vector2(CX + 2.0, 268.0), 16.0, 12.0, r.radial(cl["hi"].lightened(0.3), cl["hi"], cl["mid"], Vector2(CX - 2.0, 264.0), 16.0), 0.8)
	r.end_clip()
	# folds and light, as on the tunic
	r.begin_soft("garment", SEMI_SOFT_RES)
	for k in range(4):
		var x2: float = CX - 44.0 * sh + float(k) * 29.0 * sh + r.rand(-4.0, 4.0)
		s.crease(PackedVector2Array([Vector2(x2, 246.0 + r.rand(0, 8)), Vector2(x2 + r.rand(-3, 3), 272.0), Vector2(x2 + (CX - x2) * 0.12, BOTTOM)]), base["sh"], 3.4, 0.34)
	r.begin_soft("garment", SOFT_RES)
	s.glow(base["deep"], Vector2(CX + 56.0 * sh, 280.0), 24.0, 38.0, 0.0, 0.42)
	s.glow(base["hi"], Vector2(CX - 44.0 * sh, 244.0), 22.0, 13.0, -20.0, 0.3)
	s.glow(base["deep"], Vector2(CX, BOTTOM), 100.0, 22.0, 0.0, 0.3)
	r.begin_crisp()
	# collars over everything at the neck
	match gaya_b:
		"kemeja", "seragam", "seragam_sekolah", "rompi", "doublet", "setelan", "jas_panjang", "blus_rok":
			var col_mat: Dictionary = c2 if gaya_b in ["rompi", "setelan", "jas_panjang", "doublet", "blus_rok"] else cl
			for side: float in [-1.0, 1.0]:
				var pt: PackedVector2Array = [Vector2(CX + side * (nw * 0.8), NECK_BASE_Y), Vector2(CX + side * (nw + 10.0), NECK_BASE_Y + 8.0), Vector2(CX + side * 4.0, NECK_BASE_Y + 20.0)]
				if gaya_b == "blus_rok":
					pt[2] = Vector2(CX + side * 10.0, NECK_BASE_Y + 14.0)
				r.fill(OrganicPathRenderer.smooth_closed(pt, [0, 1, 2]), r.linear(col_mat["hi"], col_mat["mid"], pt[0], pt[2]))
				_contact_shadow(ctx, PackedVector2Array([pt[1], pt[2]]), Vector2(0.0, 2.0), 3.0, 0.3)
		"kaos":
			r.ribbon(PackedVector2Array([neck_curve[0], neck_curve[1], neck_curve[2]]), 3.0, 3.4, 3.0, OrganicPathRenderer.hex(cl["sh"]), 1.0, 0.5)
		"hoodie":
			# the hood bunched round the neck
			var hood: PackedVector2Array = [Vector2(CX - nw - 18.0, NECK_BASE_Y + 6.0), Vector2(CX - nw * 0.3, NECK_BASE_Y - 6.0), Vector2(CX + nw * 0.3, NECK_BASE_Y - 6.0), Vector2(CX + nw + 18.0, NECK_BASE_Y + 6.0), Vector2(CX + nw * 0.6, NECK_BASE_Y + 14.0), Vector2(CX - nw * 0.6, NECK_BASE_Y + 14.0)]
			r.fill(OrganicPathRenderer.smooth_closed(hood, [0, 3]), r.linear(cl["hi"], cl["deep"], hood[0], hood[3]))
		"gaun_panjang":
			r.ribbon(PackedVector2Array([Vector2(CX - nw - 2.0, NECK_BASE_Y - 6.0), Vector2(CX, NECK_BASE_Y - 4.0), Vector2(CX + nw + 2.0, NECK_BASE_Y - 6.0)]), 4.0, 4.4, 4.0, OrganicPathRenderer.hex(trim["mid"]), 1.0, 0.5)
			var cameo: Vector2 = Vector2(CX, NECK_BASE_Y + 8.0)
			r.ellipse(cameo, 5.0, 6.0, r.radial(trim["hi"], trim["mid"], trim["deep"], cameo + Vector2(-1, -1), 6.0))


# ==============================================================================
# JOB CLOTHES (appearance "kerja", from the Axial age on)
# ==============================================================================
## The job's clothes over the tunic, in the job colours from PixelArtFactory._hm_kerja_palet.
func _job_clothes(ctx: Dictionary) -> void:
	match str(ctx["kerja"]):
		"prajurit":
			_cuirass(ctx)
		"pedagang":
			_merchant_sash(ctx)
		"cendekiawan":
			_stole(ctx)
		"pemahat":
			_apron(ctx)


## Soldier: a shaped cuirass (bronze, steel from era 6) with a trimmed rim, leather shoulder
## straps over the red tunic and rivets; the late one is built of riveted lames.
func _cuirass(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var s: PainterlyShadingRenderer = ctx["s"]
	var ar: Dictionary = ctx["armor"]
	var lt: Dictionary = ctx["leather"]
	var trim: Dictionary = ctx["trim"]
	var female: bool = ctx["female"]
	var sh: float = SHOULDER_F if female else SHOULDER_M
	var late: bool = int(ctx.get("era_real", 0)) >= 6
	var right: PackedVector2Array = [Vector2(CX + 20.0, 226.0), Vector2(CX + 36.0 * sh, 232.0), Vector2(CX + 44.0 * sh, 250.0),
		Vector2(CX + 50.0 * sh, 276.0), Vector2(CX + 54.0 * sh, BOTTOM + 2.0)]
	var left: PackedVector2Array = r.jitter(OrganicPathRenderer.mirror(right, CX), 0.5)
	right = r.jitter(right, 0.5)
	# outline: up the left side, across the neckline, down the right side; the hem closes it
	var plate: PackedVector2Array = []
	for i in range(left.size() - 1, -1, -1):
		plate.append(left[i])
	plate.append_array(PackedVector2Array([Vector2(CX - 12.0, 233.0), Vector2(CX, 238.0), Vector2(CX + 12.0, 233.0)]))
	plate.append_array(right)
	var d: String = OrganicPathRenderer.smooth_closed(plate, [0, left.size() - 1, left.size() + 3, plate.size() - 1])
	_contact_shadow(ctx, PackedVector2Array([right[1], right[2], right[3], right[4]]), Vector2(3.0, 1.0), 6.0, 0.4)
	r.fill_masked(d, r.linear(ar["hi"], ar["sh"], Vector2(CX - 40.0, 230.0), Vector2(CX + 50.0, BOTTOM)), "garment")
	r.begin_clip(d)
	if late:
		# steel lames: overlapping horizontal plates, each lit along its top edge
		for k in range(5):
			var y: float = 252.0 + float(k) * 12.0
			var band: PackedVector2Array = [Vector2(CX - 80.0, y), Vector2(CX, y + 3.0), Vector2(CX + 80.0, y)]
			r.ribbon(OrganicPathRenderer.shifted(band, Vector2(0, 1.8)), 2.2, 2.6, 2.2, OrganicPathRenderer.hex(ar["deep"]), 0.6, 0.5)
			r.ribbon(OrganicPathRenderer.shifted(band, Vector2(0, -0.6)), 0.8, 1.1, 0.8, OrganicPathRenderer.hex(ar["hi"]), 0.7, 0.5)
			for sd: float in [-1.0, 1.0]:
				var rv: Vector2 = Vector2(CX + sd * 30.0 * sh, y + 5.5)
				r.ellipse(rv, 1.5, 1.4, r.radial(ar["hi"], ar["mid"], ar["deep"], rv + Vector2(-0.5, -0.5), 1.6))
	else:
		# a muscled breastplate: pectoral curves and a ridge down the middle
		for sd: float in [-1.0, 1.0]:
			var pec: PackedVector2Array = [Vector2(CX + sd * 3.0, 262.0), Vector2(CX + sd * 18.0, 268.0), Vector2(CX + sd * 34.0 * sh, 258.0)]
			r.ribbon(pec, 0.6, 2.6, 0.6, OrganicPathRenderer.hex(ar["sh"]), 0.75, 0.5)
			r.ribbon(OrganicPathRenderer.shifted(pec, Vector2(0, -2.4)), 0.4, 1.2, 0.4, OrganicPathRenderer.hex(ar["hi"]), 0.5, 0.5)
		r.ribbon(PackedVector2Array([Vector2(CX, 244.0), Vector2(CX + 0.5, 270.0), Vector2(CX, BOTTOM)]), 0.6, 1.6, 0.8, OrganicPathRenderer.hex(ar["sh"]), 0.55, 0.5)
		r.ribbon(PackedVector2Array([Vector2(CX - 2.0, 246.0), Vector2(CX - 1.5, 270.0), Vector2(CX - 2.0, BOTTOM)]), 0.4, 1.0, 0.4, OrganicPathRenderer.hex(ar["hi"]), 0.45, 0.5)
	r.end_clip()
	r.begin_soft("garment", SOFT_RES)
	s.specular(Vector2(CX - 24.0 * sh, 256.0), 9.0, 15.0, -18.0, 0.55)
	s.glow(ar["deep"], Vector2(CX + 44.0 * sh, 286.0), 18.0, 34.0, 0.0, 0.5)
	r.begin_crisp()
	# rolled rim along the neck and the armholes, in the trim metal
	var rim_n: PackedVector2Array = [left[0], Vector2(CX - 12.0, 233.0), Vector2(CX, 238.0), Vector2(CX + 12.0, 233.0), right[0]]
	r.ribbon(rim_n, 2.4, 3.0, 2.4, r.linear(trim["hi"], trim["sh"], rim_n[0], rim_n[4]), 1.0, 0.5)
	r.ribbon(OrganicPathRenderer.shifted(rim_n, Vector2(0, -1.0)), 0.5, 0.9, 0.5, OrganicPathRenderer.hex(trim["hi"]), 0.8, 0.5)
	for side: Array in [left, right]:
		var arm: PackedVector2Array = [side[0], side[1], side[2], side[3]]
		r.ribbon(arm, 2.0, 2.6, 2.0, OrganicPathRenderer.hex(trim["sh"]), 1.0, 0.5)
	# leather shoulder straps over the tunic, buckled to the plate
	for sd: float in [-1.0, 1.0]:
		var strap: PackedVector2Array = [Vector2(CX + sd * 26.0, 220.0), Vector2(CX + sd * 40.0 * sh, 226.0), Vector2(CX + sd * 40.0 * sh, 242.0)]
		r.ribbon(OrganicPathRenderer.shifted(strap, Vector2(sd * 1.5, 2.0)), 6.0, 6.0, 5.0, OrganicPathRenderer.hex(ctx["cloth"]["deep"]), 0.35, 0.5)
		r.ribbon(strap, 6.4, 6.8, 6.0, r.linear(lt["hi"], lt["sh"], strap[0], strap[2]), 1.0, 0.5)
		_stitches(ctx, OrganicPathRenderer.shifted(strap, Vector2(-sd * 2.0, 0.0)), lt["hi"])
		var bk: Vector2 = strap[2] + Vector2(0.0, -1.0)
		r.ellipse(bk, 3.0, 2.6, r.radial(trim["hi"], trim["mid"], trim["deep"], bk + Vector2(-0.8, -0.8), 3.2))
	# rivets down the sides
	for sd: float in [-1.0, 1.0]:
		for k in range(3):
			var p: Vector2 = Vector2(CX + sd * (40.0 + float(k) * 3.0) * sh, 256.0 + float(k) * 16.0)
			r.ellipse(p, 1.4, 1.3, r.radial(ar["hi"], ar["mid"], ar["deep"], p + Vector2(-0.4, -0.4), 1.5))


## Merchant: a wide sash knotted at the hip with hanging ends, gold edges, and a leather
## purse strap across the chest.
func _merchant_sash(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var s: PainterlyShadingRenderer = ctx["s"]
	var c2: Dictionary = ctx["cloth2"]
	var trim: Dictionary = ctx["trim"]
	var lt: Dictionary = ctx["leather"]
	var sh: float = SHOULDER_F if bool(ctx["female"]) else SHOULDER_M
	# purse strap from the left shoulder to the right hip
	var strap: PackedVector2Array = [Vector2(CX - 50.0 * sh, 230.0), Vector2(CX - 4.0, 258.0), Vector2(CX + 50.0 * sh, 292.0)]
	r.ribbon(OrganicPathRenderer.shifted(strap, Vector2(2.0, 3.0)), 4.0, 4.0, 4.0, OrganicPathRenderer.hex(ctx["cloth"]["deep"]), 0.35, 0.5)
	r.ribbon_masked(strap, 4.6, 5.0, 4.6, r.linear(lt["hi"], lt["sh"], strap[0], strap[2]), "garment", 1.0, 0.5)
	_stitches(ctx, OrganicPathRenderer.shifted(strap, Vector2(0, -1.4)), lt["hi"])
	# the sash: a wide band low on the chest, curving with the body
	var top: PackedVector2Array = r.jitter(PackedVector2Array([Vector2(CX - 76.0 * sh, 290.0), Vector2(CX, 293.0), Vector2(CX + 76.0 * sh, 289.0)]), 0.5)
	var band: PackedVector2Array = [top[0], top[1], top[2], Vector2(CX + 78.0 * sh, BOTTOM + 4.0), Vector2(CX - 78.0 * sh, BOTTOM + 4.0)]
	var d: String = OrganicPathRenderer.smooth_closed(band, [0, 2, 3, 4])
	_contact_shadow(ctx, top, Vector2(0.0, -2.2), 5.0, 0.38)
	r.fill_masked(d, r.linear(c2["hi"], c2["sh"], Vector2(CX - 50.0, 282.0), Vector2(CX + 60.0, BOTTOM)), "garment")
	r.begin_clip(d)
	for k in range(4):
		var x: float = CX - 48.0 + float(k) * 30.0 + r.rand(-3.0, 3.0)
		s.crease(PackedVector2Array([Vector2(x, 284.0), Vector2(x + 6.0, 296.0), Vector2(x + 9.0, BOTTOM + 2.0)]), c2["deep"], 2.6, 0.45)
	r.end_clip()
	r.ribbon(OrganicPathRenderer.shifted(top, Vector2(0, 1.4)), 1.6, 2.0, 1.6, OrganicPathRenderer.hex(trim["mid"]), 1.0, 0.5)
	r.ribbon(OrganicPathRenderer.shifted(top, Vector2(0, 0.6)), 0.4, 0.7, 0.4, OrganicPathRenderer.hex(trim["hi"]), 0.8, 0.5)
	# knot at the right hip with two hanging ends
	var knot: Vector2 = Vector2(CX + 40.0 * sh, 297.0)
	for e in range(2):
		var end_p: PackedVector2Array = [knot, knot + Vector2(3.0 + float(e) * 5.0, 8.0), knot + Vector2(1.0 + float(e) * 8.0, 16.0)]
		r.ribbon(end_p, 4.0, 4.6, 3.6, r.linear(c2["mid"], c2["deep"], end_p[0], end_p[2]), 1.0, 0.5)
	r.ellipse(knot, 6.0, 5.0, r.radial(c2["hi"], c2["mid"], c2["deep"], knot + Vector2(-1.5, -1.5), 6.4))
	r.stroke(OrganicPathRenderer.smooth_open(PackedVector2Array([knot + Vector2(-4.0, -1.0), knot + Vector2(0, 1.5), knot + Vector2(4.0, -0.5)])), OrganicPathRenderer.hex(c2["deep"]), 0.9, 0.7)


## Scholar: a stole hanging from both sides of the neck, edged, with a woven motif and a fringe.
func _stole(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var tr: Dictionary = ctx["trim"]
	var fig: PackedVector2Array = ctx["figure"]
	var nw: float = absf(fig[neck_index(fig)].x - CX)
	for sd: float in [-1.0, 1.0]:
		var band: PackedVector2Array = r.jitter(PackedVector2Array([Vector2(CX + sd * (nw + 2.0), NECK_BASE_Y + 2.0), Vector2(CX + sd * (nw + 4.0), 240.0),
			Vector2(CX + sd * 24.0, 272.0), Vector2(CX + sd * 22.0, BOTTOM + 2.0)]), 0.4)
		_contact_shadow(ctx, band, Vector2(sd * 3.0, 1.5), 9.0, 0.36)
		r.ribbon_masked(band, 8.0, 10.0, 10.0, r.linear(tr["hi"] if sd < 0.0 else tr["mid"], tr["deep"], band[0], band[3]), "garment", 1.0, 0.4)
		# edges and a stitched centre line
		for off: float in [-4.2, 4.2]:
			r.ribbon(OrganicPathRenderer.shifted(band, Vector2(off, 0.0)), 0.6, 0.8, 0.8, OrganicPathRenderer.hex(tr["deep"]), 0.8, 0.4)
		_stitches(ctx, band, tr["hi"])
		# a small woven cross every few px down the band
		var pts: PackedVector2Array = OrganicPathRenderer.sample_curve(band, 7)
		for k in range(2, pts.size() - 1, 2):
			var p: Vector2 = pts[k]
			r.ribbon(PackedVector2Array([p + Vector2(-2.6, -2.6), p + Vector2(2.6, 2.6)]), 0.6, 0.6, 0.6, OrganicPathRenderer.hex(tr["hi"]), 0.7, 0.3)
			r.ribbon(PackedVector2Array([p + Vector2(2.6, -2.6), p + Vector2(-2.6, 2.6)]), 0.6, 0.6, 0.6, OrganicPathRenderer.hex(tr["hi"]), 0.7, 0.3)


## Sculptor: a leather apron on neck straps over the tunic, scuffed and dusted with stone.
func _apron(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var s: PainterlyShadingRenderer = ctx["s"]
	var lt: Dictionary = ctx["leather"]
	var dust: Dictionary = ctx["cloth2"]
	var fig: PackedVector2Array = ctx["figure"]
	var nw: float = absf(fig[neck_index(fig)].x - CX)
	var bib: PackedVector2Array = r.jitter(PackedVector2Array([Vector2(CX - 28.0, 244.0), Vector2(CX, 242.0), Vector2(CX + 28.0, 244.0),
		Vector2(CX + 34.0, 270.0), Vector2(CX + 44.0, BOTTOM + 4.0), Vector2(CX - 44.0, BOTTOM + 4.0), Vector2(CX - 34.0, 270.0)]), 0.7)
	var d: String = OrganicPathRenderer.smooth_closed(bib, [0, 2, 4, 5])
	# neck straps: from the bib's top corners up round the neck
	for sd: float in [-1.0, 1.0]:
		var st: PackedVector2Array = [Vector2(CX + sd * 25.0, 246.0), Vector2(CX + sd * (nw + 6.0), 230.0), Vector2(CX + sd * (nw + 1.0), NECK_BASE_Y - 2.0)]
		r.ribbon(OrganicPathRenderer.shifted(st, Vector2(sd * 1.5, 1.5)), 2.6, 2.6, 2.4, OrganicPathRenderer.hex(ctx["cloth"]["deep"]), 0.35, 0.5)
		r.ribbon(st, 2.8, 3.0, 2.6, OrganicPathRenderer.hex(lt["sh"]), 1.0, 0.5)
	_contact_shadow(ctx, PackedVector2Array([bib[2], bib[3], bib[4]]), Vector2(3.0, 0.0), 6.0, 0.4)
	_contact_shadow(ctx, PackedVector2Array([bib[0], bib[1], bib[2]]), Vector2(0.0, -2.0), 4.0, 0.3)
	r.fill_masked(d, r.linear(lt["hi"], lt["sh"], Vector2(CX - 40.0, 244.0), Vector2(CX + 40.0, BOTTOM)), "garment")
	r.begin_clip(d)
	# scuffs: lighter worn patches and dark scratches
	for k in range(7):
		var p: Vector2 = Vector2(CX + r.rand(-30.0, 30.0), r.rand(254.0, 300.0))
		r.ribbon(PackedVector2Array([p, p + Vector2(r.rand(3.0, 7.0), r.rand(-2.0, 2.0))]), 0.4, 0.7, 0.4, OrganicPathRenderer.hex(lt["deep"]), 0.5, 0.3)
	# stone dust from the chisel work
	for k in range(26):
		var q: Vector2 = Vector2(CX + r.rand(-34.0, 34.0), r.rand(262.0, 304.0))
		r.ellipse(q, r.rand(0.6, 1.4), r.rand(0.5, 1.1), OrganicPathRenderer.hex(dust["hi"]), r.rand(0.35, 0.75))
	r.end_clip()
	r.begin_soft("garment", SOFT_RES)
	s.glow(lt["hi"], Vector2(CX - 14.0, 260.0), 16.0, 12.0, -10.0, 0.35)
	s.glow(lt["deep"], Vector2(CX + 30.0, 290.0), 14.0, 24.0, 0.0, 0.45)
	r.begin_crisp()
	_stitches(ctx, PackedVector2Array([bib[0] + Vector2(2.0, 3.0), bib[1] + Vector2(0, 3.0), bib[2] + Vector2(-2.0, 3.0)]), lt["hi"])
	# a hem stitched round the apron's edge and a pocket with a chisel in it
	var pocket: PackedVector2Array = [Vector2(CX - 18.0, 280.0), Vector2(CX + 2.0, 279.0), Vector2(CX + 3.0, 298.0), Vector2(CX - 17.0, 299.0)]
	r.fill(OrganicPathRenderer.smooth_closed(pocket, [0, 1, 2, 3], 0.3), r.linear(lt["mid"], lt["deep"], pocket[0], pocket[2]))
	_stitches(ctx, PackedVector2Array([pocket[0] + Vector2(1.5, 2.0), pocket[1] + Vector2(-1.5, 2.0)]), lt["hi"])
	r.ribbon(PackedVector2Array([Vector2(CX - 12.0, 270.0), Vector2(CX - 11.0, 284.0)]), 1.6, 1.8, 1.6, OrganicPathRenderer.hex(Color("#6b6e74")), 1.0, 0.3)
	r.ribbon(PackedVector2Array([Vector2(CX - 12.6, 270.5), Vector2(CX - 11.8, 280.0)]), 0.4, 0.5, 0.4, OrganicPathRenderer.hex(Color("#c9ccd2")), 0.9, 0.3)


## Era 2 woman: a fringed shawl over the left shoulder, falling to the right hip.
func _shawl(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var s: PainterlyShadingRenderer = ctx["s"]
	var c2: Dictionary = ctx["cloth2"]
	var trim: Dictionary = ctx["trim"]
	var sh: float = SHOULDER_F
	var shawl: PackedVector2Array = r.jitter(PackedVector2Array([Vector2(CX - 70.0 * sh, 232.0), Vector2(CX - 40.0, 226.0), Vector2(CX + 10.0, 262.0), Vector2(CX + 60.0 * sh, 296.0),
		Vector2(CX + 44.0 * sh, BOTTOM), Vector2(CX - 6.0, 284.0), Vector2(CX - 56.0 * sh, 262.0), Vector2(CX - 80.0 * sh, 256.0)]), 0.8)
	var d: String = OrganicPathRenderer.smooth_closed(shawl, [3, 4])
	r.fill_masked(d, r.linear(c2["hi"], c2["sh"], shawl[0], shawl[4]), "garment")
	r.begin_clip(d)
	for k in range(4):
		var a: Vector2 = shawl[0].lerp(shawl[7], 0.3 + float(k) * 0.15)
		s.crease(PackedVector2Array([a, a.lerp(shawl[3], 0.5) + Vector2(0, 4.0), shawl[3].lerp(shawl[4], float(k) / 4.0)]), c2["deep"], 2.6, 0.38)
	r.end_clip()
	_motif_band(ctx, PackedVector2Array([shawl[1], shawl[2], shawl[3]]), 3.6, trim, false)
	for k in range(6):
		var p: Vector2 = shawl[3].lerp(shawl[4], float(k) / 5.0)
		r.ribbon(PackedVector2Array([p, p + Vector2(1.0, 4.0), p + Vector2(1.6, 8.0)]), 1.4, 1.2, 0.0, OrganicPathRenderer.hex(trim["mid"]), 0.9, 0.3)


## Era 2 man: a stitched leather bag strap from the right shoulder to the left hip.
func _bag_strap(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var lt: Dictionary = ctx["leather"]
	var strap: PackedVector2Array = [Vector2(CX + 60.0 * SHOULDER_M, 232.0), Vector2(CX + 6.0, 264.0), Vector2(CX - 52.0 * SHOULDER_M, BOTTOM)]
	r.ribbon(OrganicPathRenderer.shifted(strap, Vector2(2.0, 3.0)), 6.0, 6.0, 6.0, OrganicPathRenderer.hex(ctx["cloth"]["deep"]), 0.35, 0.5)
	r.ribbon_masked(strap, 6.4, 6.8, 6.4, r.linear(lt["hi"], lt["sh"], strap[0], strap[2]), "garment", 1.0, 0.5)
	_stitches(ctx, OrganicPathRenderer.shifted(strap, Vector2(0, -2.2)), lt["hi"])
	var ring: Vector2 = strap[1]
	r.ellipse(ring, 3.2, 3.2, r.radial(ctx["trim"]["hi"], ctx["trim"]["mid"], ctx["trim"]["deep"], ring + Vector2(-1, -1), 3.6))


## Era 3 woman: a sash across the bodice.
func _sash(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var cl: Dictionary = ctx["cloth"]
	var trim: Dictionary = ctx["trim"]
	var sash: PackedVector2Array = [Vector2(CX - 60.0 * SHOULDER_F, 238.0), Vector2(CX, 266.0), Vector2(CX + 64.0 * SHOULDER_F, 290.0)]
	r.ribbon_masked(sash, 9.0, 11.0, 9.0, r.linear(cl["hi"], cl["sh"], sash[0], sash[2]), "garment", 1.0, 0.5)
	r.ribbon(OrganicPathRenderer.shifted(sash, Vector2(0, -4.6)), 1.2, 1.4, 1.2, OrganicPathRenderer.hex(trim["mid"]), 0.9, 0.5)
	r.ribbon(OrganicPathRenderer.shifted(sash, Vector2(0, 4.6)), 1.2, 1.4, 1.2, OrganicPathRenderer.hex(trim["sh"]), 0.9, 0.5)


## Era 3 man: layered leather plates over each shoulder, stitched.
func _pauldrons(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var lt: Dictionary = ctx["leather"]
	var sh: float = SHOULDER_M
	for side: float in [-1.0, 1.0]:
		for layer in range(2):
			var y0: float = 228.0 + float(layer) * 9.0
			var plate: PackedVector2Array = r.jitter(PackedVector2Array([
				Vector2(CX + side * 46.0 * sh, y0), Vector2(CX + side * 72.0 * sh, y0 + 2.0), Vector2(CX + side * 92.0 * sh, y0 + 14.0),
				Vector2(CX + side * 96.0 * sh, y0 + 26.0), Vector2(CX + side * 78.0 * sh, y0 + 20.0), Vector2(CX + side * 54.0 * sh, y0 + 14.0)]), 0.6)
			var col_a: Color = lt["hi"] if side < 0.0 else lt["mid"]
			r.fill_masked(OrganicPathRenderer.smooth_closed(plate, [3]), r.linear(col_a, lt["deep"], plate[0], plate[3]), "garment")
			r.stroke(OrganicPathRenderer.smooth_open(PackedVector2Array([plate[5] + Vector2(0, -2.5), plate[4] + Vector2(0, -2.5)])), OrganicPathRenderer.hex(lt["hi"]), 0.8, 0.5)
			_stitches(ctx, PackedVector2Array([plate[5] + Vector2(0, -4.0), plate[4] + Vector2(0, -4.0)]), lt["deep"])


## Era 3 man: a buckled leather strap across the chest.
func _chest_strap(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var lt: Dictionary = ctx["leather"]
	var trim: Dictionary = ctx["trim"]
	var strap: PackedVector2Array = [Vector2(CX - 56.0 * SHOULDER_M, 240.0), Vector2(CX, 270.0), Vector2(CX + 60.0 * SHOULDER_M, BOTTOM)]
	r.ribbon_masked(strap, 7.0, 7.4, 7.0, r.linear(lt["hi"], lt["sh"], strap[0], strap[2]), "garment", 1.0, 0.5)
	_stitches(ctx, OrganicPathRenderer.shifted(strap, Vector2(0, -2.6)), lt["hi"])
	var b: Vector2 = strap[1]
	var buckle: PackedVector2Array = [b + Vector2(-5.0, -4.5), b + Vector2(5.0, -2.5), b + Vector2(5.0, 4.5), b + Vector2(-5.0, 2.5)]
	r.fill(OrganicPathRenderer.smooth_closed(buckle, [0, 1, 2, 3], 0.4), r.linear(trim["hi"], trim["deep"], buckle[0], buckle[2]))
	r.fill(OrganicPathRenderer.smooth_closed(OrganicPathRenderer.scaled(buckle, b, Vector2(0.5, 0.45)), [0, 1, 2, 3], 0.4), OrganicPathRenderer.hex(lt["deep"]))


## Chief's cape edges falling over the front of the shoulders, with a clasp.
func _cape_front(ctx: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var cape: Dictionary = ctx["cape"]
	var trim: Dictionary = ctx["trim"]
	var sh: float = SHOULDER_F if bool(ctx["female"]) else SHOULDER_M
	for side: float in [-1.0, 1.0]:
		var lap: PackedVector2Array = r.jitter(PackedVector2Array([
			Vector2(CX + side * 30.0, 222.0), Vector2(CX + side * 70.0 * sh, 232.0), Vector2(CX + side * 98.0 * sh, 256.0),
			Vector2(CX + side * 100.0 * sh, BOTTOM), Vector2(CX + side * 84.0 * sh, BOTTOM), Vector2(CX + side * 76.0 * sh, 258.0), Vector2(CX + side * 46.0, 236.0)]), 0.8)
		r.fill(OrganicPathRenderer.smooth_closed(lap, [3, 4]), r.linear(cape["hi"] if side < 0.0 else cape["mid"], cape["deep"], lap[0], lap[3]))
		_stitches(ctx, PackedVector2Array([lap[6] + Vector2(-side * 2.0, 0), lap[5] + Vector2(-side * 2.0, 0), lap[4] + Vector2(-side * 2.0, -6.0)]), trim["mid"])
	var clasp: Vector2 = Vector2(CX, 232.0)
	r.ribbon(PackedVector2Array([Vector2(CX - 30.0, 226.0), clasp, Vector2(CX + 30.0, 226.0)]), 1.4, 1.8, 1.4, OrganicPathRenderer.hex(trim["mid"]), 1.0, 0.5)
	r.ellipse(clasp, 4.2, 3.8, r.radial(trim["hi"], trim["mid"], trim["deep"], clasp + Vector2(-1, -1), 4.6))


# ==============================================================================
# DETAIL HELPERS
# ==============================================================================
## A soft contact shadow on the skin along `path` (a strap, a garment edge, a cord),
## offset away from the light; painted in a soft pass cut by the figure's silhouette.
## They are collected and painted together in one soft pass at the end of draw_garment().
func _contact_shadow(ctx: Dictionary, path: PackedVector2Array, offset: Vector2, width: float, opacity: float) -> void:
	if not ctx.has("contact"):
		ctx["contact"] = []
	(ctx["contact"] as Array).append([OrganicPathRenderer.shifted(path, offset), width, opacity])


## Paint every collected contact shadow in one soft pass cut by the figure's silhouette.
func _flush_contact_shadows(ctx: Dictionary) -> void:
	var list: Array = ctx.get("contact", [])
	if list.is_empty():
		return
	var r: OrganicPathRenderer = ctx["r"]
	r.begin_soft("figure", SEMI_SOFT_RES)
	var col: String = OrganicPathRenderer.hex(ctx["skin"]["deep"])
	for c: Array in list:
		var w: float = c[1]
		r.ribbon(c[0], w * 0.5, w, w * 0.5, col, float(c[2]), 0.5)
	ctx["contact"] = []


## A row of overlapping fur tufts between two points, each a tapered lock hanging down.
func _tuft_row(ctx: Dictionary, a: Vector2, b: Vector2, count: int, length: float, w: float, cl: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	for i in range(count):
		var t: float = (float(i) + r.rand(0.0, 0.8)) / float(count)
		var p: Vector2 = a.lerp(b, t)
		var lean: float = (p.x - CX) * 0.03 + r.rand(-1.5, 1.5)
		var l: float = length * r.rand(0.75, 1.15)
		var c: Color = cl["hi"] if (i % 3 == 0 and p.x < CX + 20.0) else (cl["mid"] if i % 3 == 1 else cl["sh"])
		r.ribbon(PackedVector2Array([p, p + Vector2(lean * 0.5, l * 0.5), p + Vector2(lean, l)]), w, w * 0.9, 0.0, OrganicPathRenderer.hex(c), 0.85, 0.3)
		r.ribbon(PackedVector2Array([p + Vector2(0.6, 1.0), p + Vector2(lean * 0.5 + 0.6, l * 0.55), p + Vector2(lean + 0.4, l * 0.95)]), 0.2, 0.6, 0.0, OrganicPathRenderer.hex(cl["deep"]), 0.45, 0.4)


## Criss-cross lacing between two points: eyelets either side and crossing cords.
func _lacing(ctx: Dictionary, top: Vector2, bottom: Vector2, crosses: int, half_w: float, cord: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var dir: Vector2 = (bottom - top).normalized()
	var nor: Vector2 = Vector2(-dir.y, dir.x)
	for k in range(crosses + 1):
		var p: Vector2 = top.lerp(bottom, float(k) / float(crosses))
		for side: float in [-1.0, 1.0]:
			r.ellipse(p + nor * side * half_w, 1.0, 1.0, OrganicPathRenderer.hex(cord["deep"]), 0.9)
	for k in range(crosses):
		var p0: Vector2 = top.lerp(bottom, float(k) / float(crosses))
		var p1: Vector2 = top.lerp(bottom, float(k + 1) / float(crosses))
		r.ribbon(PackedVector2Array([p0 - nor * half_w, p1 + nor * half_w]), 1.2, 1.4, 1.2, OrganicPathRenderer.hex(cord["mid"]), 1.0, 0.5)
		r.ribbon(PackedVector2Array([p0 + nor * half_w, p1 - nor * half_w]), 1.2, 1.4, 1.2, OrganicPathRenderer.hex(cord["hi"]), 1.0, 0.5)


## Short stitch dashes along a path.
func _stitches(ctx: Dictionary, path: PackedVector2Array, col: Color) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var pts: PackedVector2Array = OrganicPathRenderer.sample_curve(path, 14)
	for k in range(0, pts.size() - 1, 2):
		r.ribbon(PackedVector2Array([pts[k], pts[k].lerp(pts[k + 1], 0.8)]), 0.5, 0.8, 0.5, OrganicPathRenderer.hex(col), 0.75, 0.5)


## Braided look along a strap: alternating diagonal strands.
func _braid_marks(ctx: Dictionary, path: PackedVector2Array, w: float, lt: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var pts: PackedVector2Array = OrganicPathRenderer.sample_curve(path, 10)
	for k in range(pts.size() - 1):
		var dir: Vector2 = (pts[k + 1] - pts[k]).normalized()
		var nor: Vector2 = Vector2(-dir.y, dir.x)
		var flip: float = 1.0 if k % 2 == 0 else -1.0
		r.ribbon(PackedVector2Array([pts[k] - nor * flip * w * 0.4, pts[k + 1] + nor * flip * w * 0.4]), 1.0, 2.4, 1.0, OrganicPathRenderer.hex(lt["hi"] if k % 2 == 0 else lt["sh"]), 0.8, 0.5)


## A band along a path in the trim colour with a woven zigzag (or embroidered diamonds).
func _motif_band(ctx: Dictionary, path: PackedVector2Array, w: float, trim: Dictionary, diamonds: bool) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	r.ribbon(OrganicPathRenderer.shifted(path, Vector2(0, 2.4)), w * 0.6, w * 0.8, w * 0.6, OrganicPathRenderer.hex(trim["deep"]), 0.35, 0.5)
	r.ribbon(path, w * 0.75, w, w * 0.75, r.linear(trim["hi"], trim["sh"], path[0], path[path.size() - 1]), 1.0, 0.5)
	var pts: PackedVector2Array = OrganicPathRenderer.sample_curve(path, 18)
	for k in range(1, pts.size() - 1):
		var dir: Vector2 = (pts[k + 1] - pts[k - 1]).normalized()
		var nor: Vector2 = Vector2(-dir.y, dir.x)
		if diamonds:
			if k % 2 == 0:
				var dm: PackedVector2Array = [pts[k] - dir * 1.8, pts[k] + nor * w * 0.32, pts[k] + dir * 1.8, pts[k] - nor * w * 0.32]
				r.fill(OrganicPathRenderer.smooth_closed(dm, [0, 1, 2, 3], 0.3), OrganicPathRenderer.hex(trim["deep"]), 0.7)
		else:
			var flip: float = 1.0 if k % 2 == 0 else -1.0
			r.ribbon(PackedVector2Array([pts[k - 1] + nor * flip * w * 0.3, pts[k] - nor * flip * w * 0.3]), 0.5, 0.8, 0.5, OrganicPathRenderer.hex(trim["deep"]), 0.65, 0.5)


## Woven cloth: two directions of fine short strokes, lighter on the lit side.
func _weave(ctx: Dictionary, area: Rect2, cl: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	for i in range(46):
		var a: Vector2 = Vector2(r.rand(area.position.x, area.end.x), r.rand(area.position.y, area.end.y))
		var d: Vector2 = Vector2(1.0, 0.15) if i % 2 == 0 else Vector2(0.1, 1.0)
		var c: Color = cl["hi"] if a.x < CX - 10.0 else cl["deep"]
		r.ribbon(PackedVector2Array([a, a + d * 3.0, a + d * 6.0]), 0.2, 0.8, 0.2, OrganicPathRenderer.hex(c), 0.22, 0.5)


## Outfit pattern, as on the sprite: outfit 1 striped, outfit 3 plain, others patches.
func _pattern(ctx: Dictionary, area: Rect2, cl: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var b_idx: int = ctx["baju"]
	if b_idx == 3:
		return
	if b_idx == 1:
		for k in range(5):
			var x: float = area.position.x + area.size.x * (0.1 + float(k) * 0.2) + r.rand(-3, 3)
			r.ribbon(PackedVector2Array([Vector2(x, area.position.y), Vector2(x + 4.0, area.position.y + area.size.y * 0.5), Vector2(x + 2.0, area.end.y)]), 2.0, 4.2, 2.6, OrganicPathRenderer.hex(cl["deep"]), 0.5, 0.5)
		return
	for i in range(6):
		var p: Vector2 = Vector2(r.rand(area.position.x + 8.0, area.end.x - 8.0), r.rand(area.position.y + 6.0, area.end.y - 4.0))
		var spot: PackedVector2Array = []
		var rad: float = r.rand(4.5, 7.5)
		for k in range(7):
			var ang: float = TAU * float(k) / 7.0
			spot.append(p + Vector2(cos(ang) * 1.3, sin(ang) * 0.7) * rad * r.rand(0.65, 1.25))
		r.fill(OrganicPathRenderer.smooth_closed(spot), OrganicPathRenderer.hex(cl["deep"]), 0.3)


## Necklace: era-0 woman gets bone teeth on an inner cord plus stone beads and a pendant on
## a longer cord; era-0 man gets one big tooth pendant on a cord.
func _necklace(ctx: Dictionary, double: bool) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var bone: Dictionary = ctx["bone"]
	var rope: Dictionary = ctx["rope"]
	var fig: PackedVector2Array = ctx["figure"]
	var nw: float = absf(fig[neck_index(fig)].x - CX)
	var cord: PackedVector2Array = [Vector2(CX - nw - 8.0, 218.0), Vector2(CX - nw * 0.9, 229.0), Vector2(CX, 233.0), Vector2(CX + nw * 0.9, 229.0), Vector2(CX + nw + 8.0, 218.0)]
	_contact_shadow(ctx, cord, Vector2(1.5, 2.4), 3.0 if not double else 6.0, 0.38)
	r.stroke(OrganicPathRenderer.smooth_open(cord), OrganicPathRenderer.hex(rope["sh"]), 1.0, 0.9)
	var path: PackedVector2Array = OrganicPathRenderer.sample_curve(cord, 8)
	if double:
		for k in range(1, 8):
			var p: Vector2 = path[k]
			var dir: Vector2 = (p - Vector2(CX, 205.0)).normalized()
			var c: Color = bone["hi"] if p.x < CX else bone["mid"]
			r.ribbon(PackedVector2Array([p - dir * 0.5, p + dir * 3.2, p + dir * 6.4]), 3.0, 3.2, 0.5, OrganicPathRenderer.hex(c), 1.0, 0.35)
			r.ribbon(PackedVector2Array([p + dir * 1.0 + Vector2(1.0, 0), p + dir * 5.5 + Vector2(0.6, 0)]), 0.4, 0.9, 0.2, OrganicPathRenderer.hex(bone["sh"]), 0.7, 0.4)
		var outer: PackedVector2Array = [Vector2(CX - nw - 12.0, 220.0), Vector2(CX - nw * 0.8, 240.0), Vector2(CX, 246.0), Vector2(CX + nw * 0.8, 240.0), Vector2(CX + nw + 12.0, 220.0)]
		r.stroke(OrganicPathRenderer.smooth_open(outer), OrganicPathRenderer.hex(rope["mid"]), 0.9, 0.9)
		var opts: PackedVector2Array = OrganicPathRenderer.sample_curve(outer, 10)
		var stone: Dictionary = PainterlyShadingRenderer.ramp(Color("#6f8a7a"))
		for k: int in [2, 3, 7, 8]:
			_bead(ctx, opts[k], 2.2, stone)
		_bead(ctx, opts[5] + Vector2(0, 3.0), 3.6, PainterlyShadingRenderer.ramp(Color("#a7653a")))
	else:
		var p2: Vector2 = path[4]
		r.ribbon(PackedVector2Array([p2, p2 + Vector2(-0.6, 6.0), p2 + Vector2(1.0, 13.0)]), 4.6, 4.4, 0.0, r.linear(bone["hi"], bone["sh"], p2, p2 + Vector2(0, 13)), 1.0, 0.35)
		r.ribbon(PackedVector2Array([p2 + Vector2(1.4, 2.0), p2 + Vector2(1.2, 9.0)]), 0.4, 1.0, 0.2, OrganicPathRenderer.hex(bone["sh"]), 0.7, 0.4)
		for k: int in [2, 6]:
			_bead(ctx, path[k], 1.8, PainterlyShadingRenderer.ramp(Color("#7d5a3a")))


## A small organic bead with light and shadow (an irregular round, not a perfect circle).
func _bead(ctx: Dictionary, c: Vector2, rad: float, ramp: Dictionary) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var pts: PackedVector2Array = []
	for k in range(7):
		var ang: float = TAU * float(k) / 7.0
		pts.append(c + Vector2(cos(ang), sin(ang) * 0.9) * rad * r.rand(0.88, 1.1))
	r.fill(OrganicPathRenderer.smooth_closed(pts), r.radial(ramp["hi"], ramp["mid"], ramp["deep"], c + Vector2(-rad * 0.35, -rad * 0.35), rad * 1.3))
	r.soft_blob(Color("#ffffff"), c + Vector2(-rad * 0.35, -rad * 0.4), rad * 0.3, rad * 0.25, 0.0, 0.6)


## Era 1: a cockle-shell pendant on a cord.
func _shell_pendant(ctx: Dictionary, c: Vector2) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var shell: Dictionary = PainterlyShadingRenderer.ramp(Color("#e6d6bc"))
	r.stroke(OrganicPathRenderer.smooth_open(PackedVector2Array([c + Vector2(-16.0, -18.0), c + Vector2(-6.0, -6.0), c + Vector2(0, -4.0), c + Vector2(6.0, -6.0), c + Vector2(16.0, -18.0)])), OrganicPathRenderer.hex(ctx["rope"]["sh"]), 0.9, 0.9)
	var fan: PackedVector2Array = [c + Vector2(0, -4.5), c + Vector2(5.5, -1.0), c + Vector2(5.0, 4.0), c + Vector2(0, 6.0), c + Vector2(-5.0, 4.0), c + Vector2(-5.5, -1.0)]
	r.fill(OrganicPathRenderer.smooth_closed(fan, [0]), r.linear(shell["hi"], shell["sh"], c + Vector2(-5, -4), c + Vector2(5, 6)))
	for k in range(4):
		var x: float = -3.6 + float(k) * 2.4
		r.ribbon(PackedVector2Array([c + Vector2(0, -4.0), c + Vector2(x, 5.0)]), 0.2, 0.7, 0.3, OrganicPathRenderer.hex(shell["deep"]), 0.6, 0.5)


## Era 3 woman: a jewelled pendant under the collar.
func _jewel_pendant(ctx: Dictionary, c: Vector2) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var trim: Dictionary = ctx["trim"]
	var gem: Dictionary = PainterlyShadingRenderer.ramp(Color("#b8323a"))
	var setting: PackedVector2Array = [c + Vector2(0, -5.0), c + Vector2(4.5, 0), c + Vector2(0, 6.5), c + Vector2(-4.5, 0)]
	r.fill(OrganicPathRenderer.smooth_closed(setting, [0, 2], 0.6), r.linear(trim["hi"], trim["deep"], setting[0], setting[2]))
	r.fill(OrganicPathRenderer.smooth_closed(OrganicPathRenderer.scaled(setting, c, Vector2(0.62, 0.62)), [0, 2], 0.6), r.radial(gem["hi"], gem["mid"], gem["deep"], c + Vector2(-1, -1.5), 4.0))
	r.soft_blob(Color("#ffffff"), c + Vector2(-1.0, -1.6), 0.9, 0.7, 0.0, 0.8)


## Era 0 man: a laced leather band around one upper arm.
func _arm_band(ctx: Dictionary, side: float) -> void:
	var r: OrganicPathRenderer = ctx["r"]
	var lt: Dictionary = ctx["leather"]
	var sh: float = SHOULDER_M
	var band: PackedVector2Array = [Vector2(CX + side * 66.0 * sh, 286.0), Vector2(CX + side * 80.0 * sh, 289.0), Vector2(CX + side * 94.0 * sh, 286.0)]
	r.ribbon_masked(band, 6.0, 7.0, 6.0, r.linear(lt["hi"], lt["sh"], band[0], band[2]), "garment", 1.0, 0.5)
	_stitches(ctx, OrganicPathRenderer.shifted(band, Vector2(0, -2.6)), lt["hi"])
	_lacing(ctx, band[1] + Vector2(0, -3.0), band[1] + Vector2(0, 3.0), 1, 2.4, ctx["rope"])
