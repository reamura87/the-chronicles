class_name OrganicPathRenderer
extends RefCounted
## Builds an organic, painterly illustration from SVG path data and rasterizes it with
## Godot's built-in SVG rasterizer (Image.load_svg_from_string). Every anatomical shape is a
## closed Catmull-Rom contour (converted to cubic Bezier segments) or a tapered ribbon along
## a curved centerline; circles and ellipses are left for minor details (iris, beads).
##
## Painting happens in LAYERS, composited in order:
##   - crisp layers are rasterized at full size (shapes, features, strands);
##   - soft layers are rasterized small and enlarged with cubic filtering, so their light
##     and shadow shapes melt like wet paint, then cut by a MASK (the silhouette of the
##     skin, hair or cloth they belong to), so the outer edge stays clean.
## The SVG rasterizer has no blur filter; this small-then-large pass is the blur.
## An optional canvas grain (GRAIN_ALPHA) can be laid over the finished figure; layers can
## carry an SVG transform (`transform`), used for the head's turn and the body's lean.
## The whole figure casts a soft drop shadow on the background (DROP_SHADOW_*).
##
## Story 012 (design/game-brief.md Features item 10): the dialogue portrait renderer.
##
## Runs as: helper class (RefCounted), one instance per portrait, created in
##          CharacterComposer.render (character_composer.gd); geometry helpers are static.
## Uses: Godot's Image.load_svg_from_string (SVG rasterizer) and Image blending.
## Used by: character_composer.gd (creates it, calls rasterize), PainterlyShadingRenderer,
##          FaceRenderer, HairRenderer, ClothingRenderer (draw through it).
## Add here: new low-level drawing primitives (path, gradient, clip, mask, layer kinds) or
##           output post-processing (contrast, shadow, grain).
## Not here: what to draw (faces, hair, clothes) -> face_renderer.gd, hair_renderer.gd,
##           clothing_renderer.gd; painterly light and brush strokes ->
##           painterly_shading_renderer.gd.

## Canvas width in SVG units (also the raster width at scale 1).
var width: float
## Canvas height in SVG units.
var height: float
## Seeded generator for the natural asymmetry and variety of one character.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

## Strength of the canvas grain laid over the figure (alpha of one grain speck). 0 turns
## it off: form-following brush strokes carry the texture instead of uniform noise.
const GRAIN_ALPHA: float = 0.0
## Seed of the shared grain pattern (the same paper under every portrait).
const GRAIN_SEED: int = 9137

## Soft shadow the whole figure casts on the background behind it (light from upper left).
const DROP_SHADOW_ALPHA: float = 0.38
## Offset of the drop shadow from the figure, in canvas units (down and right).
const DROP_SHADOW_OFFSET: Vector2 = Vector2(5.0, 4.0)
## Resolution of the drop shadow pass (lower = softer).
const DROP_SHADOW_RES: float = 0.14
## Colour of the drop shadow (a warm near-black).
const DROP_SHADOW_COLOUR: String = "#1a1008"

## Ribbon sampling: one step per this many canvas units, within these bounds.
const RIBBON_UNITS_PER_STEP: float = 4.0
## Fewest samples a ribbon centerline gets.
const RIBBON_MIN_STEPS: int = 4
## Most samples a ribbon centerline gets.
const RIBBON_MAX_STEPS: int = 14
## Filter used to enlarge soft and softened layers (bilinear: smooth enough for blurred
## light and shadow, several times cheaper than cubic).
const UPSCALE_FILTER: Image.Interpolation = Image.INTERPOLATE_BILINEAR
## Resolution masks are rasterized at. Full size: a coarse mask leaves stair-stepped edges
## where a soft pass is cut.
const MASK_RES: float = 1.0
## Name of the mask that holds every silhouette (the whole figure).
const MASK_ALL: String = "_all"
## Final contrast and saturation lift applied to the finished portrait.
const FINAL_CONTRAST: float = 1.07
## Saturation multiplier applied to the finished portrait.
const FINAL_SATURATION: float = 1.05

## Grain images already built, keyed by "WxH" (shared by all portraits of that size).
static var _grain_cache: Dictionary = {}

## Layers in paint order; each is a Dictionary: kind ("crisp"/"soft"), res, mask, xf, defs, body.
var _layers: Array[Dictionary] = []
## The layer currently being drawn into (the last entry of [member _layers]).
var _cur: Dictionary = {}
## Mask name -> Array[String] of SVG shapes forming that silhouette.
var _masks: Dictionary = {}
## Counter that makes gradient / clip-path ids unique within this document.
var _gid: int = 0
## SVG transform applied to layers and mask shapes started from now on (the head's turn and
## tilt, the body's lean). "" = none.
var transform: String = ""
## Resolution of crisp layers started from now on (1.0 = razor edges; lower values are drawn
## smaller and enlarged smoothly, softening edges the way paint does away from the focus).
var crisp_res: float = 1.0


## [param canvas_w], [param canvas_h]: canvas size in SVG units; [param seed_value]: seeds
## [member rng]. Starts with one crisp layer.
func _init(canvas_w: float, canvas_h: float, seed_value: int) -> void:
	width = canvas_w
	height = canvas_h
	rng.seed = seed_value
	begin_crisp()


# ==============================================================================
# LAYERS AND MASKS
# ==============================================================================
## Start a crisp layer: what follows is rasterized at full size.
func begin_crisp() -> void:
	_push({"kind": "crisp", "res": crisp_res, "mask": ""})


## Start a soft layer cut by the mask `mask_name`: what follows is rasterized at `res` of
## full size and enlarged (lower res = softer edges).
func begin_soft(mask_name: String, res: float = 0.3) -> void:
	_push({"kind": "soft", "res": clampf(res, 0.08, 1.0), "mask": mask_name})


## Add a shape to the named mask (the silhouette a soft layer is cut by).
func mask_add(mask_name: String, d: String) -> void:
	if d == "":
		return
	if not _masks.has(mask_name):
		var fresh: Array[String] = []
		_masks[mask_name] = fresh
	# the SVG shape of this silhouette, optionally under the current transform
	var shape: String = '<path d="%s" fill="#ffffff"/>' % d
	if transform != "":
		shape = '<g transform="%s">%s</g>' % [transform, shape]
	(_masks[mask_name] as Array[String]).append(shape)
	# every silhouette also joins the whole-figure mask used by the global lighting pass
	if mask_name != MASK_ALL:
		if not _masks.has(MASK_ALL):
			var all_shapes: Array[String] = []
			_masks[MASK_ALL] = all_shapes
		(_masks[MASK_ALL] as Array[String]).append(shape)


## Add a layer described by [param spec], unless it matches the current layer (then keep
## drawing into the current one). Stamps the active [member transform] on it.
func _push(spec: Dictionary) -> void:
	spec["xf"] = transform
	# a new layer just like the current one (same kind, softness, mask, transform) adds
	# nothing but another raster: keep drawing into the current one
	if not _cur.is_empty() and str(_cur["kind"]) == str(spec["kind"]) and is_equal_approx(float(_cur["res"]), float(spec["res"])) 			and str(_cur["mask"]) == str(spec["mask"]) and str(_cur["xf"]) == str(spec["xf"]):
		return
	var defs: Array[String] = []
	var body: Array[String] = []
	spec["defs"] = defs
	spec["body"] = body
	_layers.append(spec)
	_cur = spec


## Append an SVG element to the current layer's body.
func _emit(s: String) -> void:
	(_cur["body"] as Array[String]).append(s)


## Append an SVG definition (gradient, clip path) to the current layer's defs.
func _def(s: String) -> void:
	(_cur["defs"] as Array[String]).append(s)


# ==============================================================================
# COLOUR
# ==============================================================================
## Colour as an SVG hex string.
static func hex(c: Color) -> String:
	return "#" + c.to_html(false)


# ==============================================================================
# CURVES (static geometry helpers)
# ==============================================================================
## Closed smooth contour through every point (Catmull-Rom as cubic Bezier). Indices in
## `corners` stay sharp (a lock tip, a fur tuft). `tension` 1.0 = standard Catmull-Rom.
static func smooth_closed(p: PackedVector2Array, corners: Array = [], tension: float = 1.0) -> String:
	var n: int = p.size()
	if n < 3:
		return ""
	# path starts at the first point; each segment is a cubic Bezier from Catmull-Rom tangents
	var s: String = "M%.1f %.1f" % [p[0].x, p[0].y]
	for i in range(n):
		var p0: Vector2 = p[(i - 1 + n) % n]
		var p1: Vector2 = p[i]
		var p2: Vector2 = p[(i + 1) % n]
		var p3: Vector2 = p[(i + 2) % n]
		var c1: Vector2 = p1 if corners.has(i) else p1 + (p2 - p0) * (tension / 6.0)
		var c2: Vector2 = p2 if corners.has((i + 1) % n) else p2 - (p3 - p1) * (tension / 6.0)
		s += " C%.1f %.1f %.1f %.1f %.1f %.1f" % [c1.x, c1.y, c2.x, c2.y, p2.x, p2.y]
	return s + " Z"


## Open smooth curve through every point (for strokes).
static func smooth_open(p: PackedVector2Array, tension: float = 1.0) -> String:
	var n: int = p.size()
	if n < 2:
		return ""
	var s: String = "M%.1f %.1f" % [p[0].x, p[0].y]
	for i in range(n - 1):
		var p0: Vector2 = p[maxi(i - 1, 0)]
		var p1: Vector2 = p[i]
		var p2: Vector2 = p[i + 1]
		var p3: Vector2 = p[mini(i + 2, n - 1)]
		var c1: Vector2 = p1 + (p2 - p0) * (tension / 6.0)
		var c2: Vector2 = p2 - (p3 - p1) * (tension / 6.0)
		s += " C%.1f %.1f %.1f %.1f %.1f %.1f" % [c1.x, c1.y, c2.x, c2.y, p2.x, p2.y]
	return s


## Point on a Catmull-Rom segment p1->p2 at t in 0..1.
static func catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


## `steps + 1` evenly spaced (in parameter) points along an open smooth curve.
static func sample_curve(c: PackedVector2Array, steps: int) -> PackedVector2Array:
	var out: PackedVector2Array = []
	var n: int = c.size()
	if n < 2:
		return c
	var seg: int = n - 1
	for k in range(steps + 1):
		var u: float = float(k) / float(steps) * float(seg)
		var i: int = mini(int(u), seg - 1)
		var f: float = u - float(i)
		out.append(catmull(c[maxi(i - 1, 0)], c[i], c[i + 1], c[mini(i + 2, n - 1)], f))
	return out


## Outline of a tapered ribbon along a curved centerline: width w0 at the start, wm at the
## belly (at fraction `belly` of the length), w1 at the end. A width of 0 gives a sharp tip.
## `wave_amp`/`wave_cycles` bend the centerline sideways for wavy and curly hair.
static func taper_outline(c: PackedVector2Array, w0: float, wm: float, w1: float, belly: float = 0.35, steps: int = 12, wave_amp: float = 0.0, wave_cycles: float = 0.0) -> Dictionary:
	# centreline samples; the outline offsets them left and right by half the local width
	var pts: PackedVector2Array = sample_curve(c, steps)
	var n: int = pts.size()
	var left: PackedVector2Array = []
	var right: PackedVector2Array = []
	for i in range(n):
		var t: float = float(i) / float(n - 1)
		var tangent: Vector2 = (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var nor: Vector2 = Vector2(-tangent.y, tangent.x)
		var w: float
		if t < belly:
			w = lerpf(w0, wm, smoothstep(0.0, 1.0, t / maxf(belly, 0.001)))
		else:
			w = lerpf(wm, w1, smoothstep(0.0, 1.0, (t - belly) / maxf(1.0 - belly, 0.001)))
		var centre: Vector2 = pts[i] + nor * sin(t * TAU * wave_cycles) * wave_amp * t
		left.append(centre + nor * w * 0.5)
		right.append(centre - nor * w * 0.5)
	# left side down, right side back up; sharp tips become corners
	var poly: PackedVector2Array = []
	var corners: Array = []
	poly.append_array(left)
	if w1 <= 0.05:
		corners.append(poly.size() - 1)
		right.remove_at(n - 1)
	right.reverse()
	if w0 <= 0.05:
		right.remove_at(right.size() - 1)
		corners.append(0)
	poly.append_array(right)
	return {"points": poly, "corners": corners}


## SVG path of a tapered ribbon (see taper_outline).
static func taper(c: PackedVector2Array, w0: float, wm: float, w1: float, belly: float = 0.35, steps: int = 12, wave_amp: float = 0.0, wave_cycles: float = 0.0) -> String:
	var o: Dictionary = taper_outline(c, w0, wm, w1, belly, steps, wave_amp, wave_cycles)
	return smooth_closed(o["points"], o["corners"], 0.8)


## Samples for a ribbon along `c`: short strokes (strands, brow hairs, stitches) need few,
## long locks and waves more. Keeps the SVG small without visible facets.
static func ribbon_steps(c: PackedVector2Array, wave_cycles: float = 0.0) -> int:
	var length: float = 0.0
	for i in range(c.size() - 1):
		length += c[i].distance_to(c[i + 1])
	return clampi(int(length / RIBBON_UNITS_PER_STEP) + int(wave_cycles * 3.0), RIBBON_MIN_STEPS, RIBBON_MAX_STEPS)


## Points mirrored across the vertical line x = cx.
static func mirror(p: PackedVector2Array, cx: float) -> PackedVector2Array:
	var o: PackedVector2Array = []
	for v in p:
		o.append(Vector2(2.0 * cx - v.x, v.y))
	return o


## Points offset by `d`.
static func shifted(p: PackedVector2Array, d: Vector2) -> PackedVector2Array:
	var o: PackedVector2Array = []
	for v in p:
		o.append(v + d)
	return o


## Points scaled about `pivot`.
static func scaled(p: PackedVector2Array, pivot: Vector2, s: Vector2) -> PackedVector2Array:
	var o: PackedVector2Array = []
	for v in p:
		o.append(pivot + (v - pivot) * s)
	return o


# ==============================================================================
# SEEDED VARIATION
# ==============================================================================
## Each point nudged by up to `amount` units: the hand-drawn wobble of one character.
func jitter(p: PackedVector2Array, amount: float) -> PackedVector2Array:
	var o: PackedVector2Array = []
	for v in p:
		o.append(v + Vector2(rng.randf_range(-amount, amount), rng.randf_range(-amount, amount)))
	return o


## Random float in [a, b] from the character's seed.
func rand(a: float, b: float) -> float:
	return rng.randf_range(a, b)


# ==============================================================================
# DRAWING (into the current layer)
# ==============================================================================
## Filled path. `paint` is a hex colour or a gradient url from linear()/radial().
func fill(d: String, paint: String, opacity: float = 1.0, extra: String = "") -> void:
	if d == "" or opacity <= 0.001:
		return
	_emit('<path d="%s" fill="%s" fill-opacity="%.3f" %s/>' % [d, paint, clampf(opacity, 0.0, 1.0), extra])


## Filled path that also joins the named mask (a silhouette a soft layer will be cut by).
func fill_masked(d: String, paint: String, mask_name: String, opacity: float = 1.0) -> void:
	fill(d, paint, opacity)
	mask_add(mask_name, d)


## Filled tapered ribbon (shorthand for fill(taper(...))).
func ribbon(c: PackedVector2Array, w0: float, wm: float, w1: float, paint: String, opacity: float = 1.0, belly: float = 0.35, wave_amp: float = 0.0, wave_cycles: float = 0.0) -> void:
	if opacity <= 0.001:
		return
	fill(taper(c, w0, wm, w1, belly, ribbon_steps(c, wave_cycles), wave_amp, wave_cycles), paint, opacity)


## Filled tapered ribbon that also joins the named mask.
func ribbon_masked(c: PackedVector2Array, w0: float, wm: float, w1: float, paint: String, mask_name: String, opacity: float = 1.0, belly: float = 0.35, wave_amp: float = 0.0, wave_cycles: float = 0.0) -> void:
	var d: String = taper(c, w0, wm, w1, belly, ribbon_steps(c, wave_cycles), wave_amp, wave_cycles)
	fill(d, paint, opacity)
	mask_add(mask_name, d)


## Stroked open path with round caps.
func stroke(d: String, colour: String, w: float, opacity: float = 1.0) -> void:
	if d == "" or opacity <= 0.001:
		return
	_emit('<path d="%s" fill="none" stroke="%s" stroke-width="%.2f" stroke-opacity="%.3f" stroke-linecap="round" stroke-linejoin="round"/>' % [d, colour, w, clampf(opacity, 0.0, 1.0)])


## A small ellipse, for minor details only (iris, pupil, beads).
func ellipse(c: Vector2, rx: float, ry: float, paint: String, opacity: float = 1.0, rot_deg: float = 0.0) -> void:
	_emit('<ellipse cx="%.2f" cy="%.2f" rx="%.2f" ry="%.2f" fill="%s" fill-opacity="%.3f" transform="rotate(%.1f %.2f %.2f)"/>' % [c.x, c.y, rx, ry, paint, clampf(opacity, 0.0, 1.0), rot_deg, c.x, c.y])


## Linear gradient between two points in canvas units; returns a paint url.
func linear(c0: Color, c1: Color, a: Vector2, b: Vector2, o0: float = 1.0, o1: float = 1.0) -> String:
	_gid += 1
	_def('<linearGradient id="g%d" gradientUnits="userSpaceOnUse" x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f"><stop offset="0" stop-color="%s" stop-opacity="%.3f"/><stop offset="1" stop-color="%s" stop-opacity="%.3f"/></linearGradient>' % [_gid, a.x, a.y, b.x, b.y, hex(c0), o0, hex(c1), o1])
	return "url(#g%d)" % _gid


## Radial gradient with three stops (centre, middle, rim) in canvas units; returns a url.
func radial(c0: Color, c1: Color, c2: Color, centre: Vector2, r: float, o0: float = 1.0, o1: float = 1.0, o2: float = 1.0) -> String:
	_gid += 1
	_def('<radialGradient id="g%d" gradientUnits="userSpaceOnUse" cx="%.2f" cy="%.2f" r="%.2f"><stop offset="0" stop-color="%s" stop-opacity="%.3f"/><stop offset="0.68" stop-color="%s" stop-opacity="%.3f"/><stop offset="1" stop-color="%s" stop-opacity="%.3f"/></radialGradient>' % [_gid, centre.x, centre.y, r, hex(c0), o0, hex(c1), o1, hex(c2), o2])
	return "url(#g%d)" % _gid


## A soft-edged patch of colour: an elliptical, rotated radial falloff.
func soft_blob(c: Color, centre: Vector2, rx: float, ry: float, rot_deg: float, opacity: float) -> void:
	if opacity <= 0.001:
		return
	_gid += 1
	var rr: float = maxf(rx, ry)
	_def('<radialGradient id="g%d" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="1" gradientTransform="translate(%.2f %.2f) rotate(%.1f) scale(%.2f %.2f)"><stop offset="0" stop-color="%s" stop-opacity="%.3f"/><stop offset="0.5" stop-color="%s" stop-opacity="%.3f"/><stop offset="1" stop-color="%s" stop-opacity="0"/></radialGradient>' % [_gid, centre.x, centre.y, rot_deg, maxf(rx, 0.1), maxf(ry, 0.1), hex(c), clampf(opacity, 0.0, 1.0), hex(c), clampf(opacity, 0.0, 1.0) * 0.5, hex(c)])
	_emit('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="url(#g%d)"/>' % [centre.x - rr - 1.0, centre.y - rr - 1.0, rr * 2.0 + 2.0, rr * 2.0 + 2.0, _gid])


## Start a group clipped to `d` in the current layer; close it with end_clip().
func begin_clip(d: String) -> void:
	_gid += 1
	_def('<clipPath id="c%d"><path d="%s"/></clipPath>' % [_gid, d])
	_emit('<g clip-path="url(#c%d)">' % _gid)


## Close the group opened by begin_clip().
func end_clip() -> void:
	_emit("</g>")


# ==============================================================================
# OUTPUT
# ==============================================================================
## Wraps layer [param body] and [param defs] in a full SVG document of the canvas size,
## optionally under transform [param xf].
func _doc(defs: Array[String], body: Array[String], xf: String = "") -> String:
	var content: String = "".join(PackedStringArray(body))
	if xf != "":
		content = '<g transform="%s">%s</g>' % [xf, content]
	return '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d"><defs>%s</defs>%s</svg>' % [int(width), int(height), int(width), int(height), "".join(PackedStringArray(defs)), content]


## Rasterizes [param svg] at [param scale]; returns RGBA8, or null if Godot cannot parse it.
func _raster(svg: String, scale: float) -> Image:
	var img: Image = Image.new()
	if img.load_svg_from_string(svg, scale) != OK:
		return null
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img


## One layer as an SVG string (for debugging a single pass).
func layer_svg(index: int) -> String:
	var L: Dictionary = _layers[index]
	return _doc(L["defs"], L["body"], str(L.get("xf", "")))


## Rasterize every layer and composite them; `scale` 1.0 gives width x height pixels.
## Returns null if the base layer cannot be rasterized.
func rasterize(scale: float = 1.0) -> Image:
	var w: int = int(round(width * scale))
	var h: int = int(round(height * scale))
	var rect: Rect2i = Rect2i(0, 0, w, h)
	# blank transparent canvas the layers are composited onto
	var canvas: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var mask_imgs: Dictionary = {}
	var empty_defs: Array[String] = []
	# rasterize every mask silhouette once, at the final size
	for key in _masks.keys():
		var m: Image = _raster(_doc(empty_defs, _masks[key]), scale * MASK_RES)
		if m != null:
			if m.get_width() != w or m.get_height() != h:
				m.resize(w, h, Image.INTERPOLATE_BILINEAR)
			mask_imgs[key] = m
	var drew: bool = false
	# composite layers in paint order: crisp ones blended directly, soft ones enlarged then cut by their mask
	for L: Dictionary in _layers:
		var body: Array[String] = L["body"]
		if body.is_empty():
			continue
		var svg: String = _doc(L["defs"], body, str(L.get("xf", "")))
		if str(L["kind"]) == "crisp":
			var res: float = float(L["res"])
			var img: Image = _raster(svg, scale * res)
			if img == null:
				continue
			if res < 0.999:
				img.resize(w, h, UPSCALE_FILTER)
			canvas.blend_rect(img, Rect2i(0, 0, mini(img.get_width(), w), mini(img.get_height(), h)), Vector2i.ZERO)
			drew = true
		else:
			var small: Image = _raster(svg, scale * float(L["res"]))
			if small == null:
				continue
			small.resize(w, h, UPSCALE_FILTER)
			var mname: String = L["mask"]
			if mname != "" and mask_imgs.has(mname):
				canvas.blend_rect_mask(small, mask_imgs[mname], rect, Vector2i.ZERO)
			else:
				canvas.blend_rect(small, rect, Vector2i.ZERO)
	if not drew:
		push_warning("OrganicPathRenderer: SVG rasterization failed.")
		return null
	# optional canvas grain (off while GRAIN_ALPHA is 0)
	if GRAIN_ALPHA > 0.0:
		_apply_grain(canvas)
	# final contrast / saturation lift
	canvas.adjust_bcs(1.0, FINAL_CONTRAST, FINAL_SATURATION)
	# drop shadow goes behind the figure: paint the figure over it
	var shadow: Image = _drop_shadow(w, h, scale)
	if shadow != null:
		shadow.blend_rect(canvas, rect, Vector2i.ZERO)
		return shadow
	return canvas


## The figure's silhouette (every mask shape) as one soft, offset, translucent shadow.
func _drop_shadow(w: int, h: int, scale: float) -> Image:
	if DROP_SHADOW_ALPHA <= 0.0 or _masks.is_empty():
		return null
	# recolour the whole-figure mask as the shadow colour
	var shapes: Array[String] = []
	if not _masks.has(MASK_ALL):
		return null
	for key in [MASK_ALL]:
		for shape: String in _masks[key]:
			shapes.append(shape.replace('fill="#ffffff"', 'fill="%s"' % DROP_SHADOW_COLOUR))
	var body: Array[String] = ['<g opacity="%.3f" transform="translate(%.1f %.1f)">' % [DROP_SHADOW_ALPHA, DROP_SHADOW_OFFSET.x, DROP_SHADOW_OFFSET.y]]
	body.append_array(shapes)
	body.append("</g>")
	var empty_defs: Array[String] = []
	var small: Image = _raster(_doc(empty_defs, body), scale * DROP_SHADOW_RES)
	if small == null:
		return null
	small.resize(w, h, UPSCALE_FILTER)
	return small


## Lay the shared canvas grain over the painted figure only (its own alpha is the mask).
func _apply_grain(canvas: Image) -> void:
	var w: int = canvas.get_width()
	var h: int = canvas.get_height()
	# grain image is built once per canvas size
	var key: String = "%dx%d" % [w, h]
	if not _grain_cache.has(key):
		var g: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
		var gr: RandomNumberGenerator = RandomNumberGenerator.new()
		gr.seed = GRAIN_SEED
		for y in range(h):
			for x in range(w):
				var v: float = gr.randf()
				var light: bool = v > 0.5
				g.set_pixel(x, y, Color(1, 1, 1, (v - 0.5) * 2.0 * GRAIN_ALPHA) if light else Color(0.1, 0.07, 0.05, (0.5 - v) * 2.0 * GRAIN_ALPHA))
		_grain_cache[key] = g
	var mask: Image = canvas.duplicate()
	canvas.blend_rect_mask(_grain_cache[key], mask, Rect2i(0, 0, w, h), Vector2i.ZERO)
