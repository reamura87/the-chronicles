class_name PainterlyShadingRenderer
extends RefCounted
## Painterly light and colour for the organic portrait: warm lights and cool shadows from
## one base colour, irregular form shadows that follow anatomy, soft colour patches, sparse
## directional brush strokes, and a contour line that is found on the shadow side and lost
## on the light side. It draws through an OrganicPathRenderer.
##
## Light comes from the upper left of the picture, so shadow shapes sit on the right.
##
## Story 012 (design/game-brief.md Features item 10).
##
## Runs as: helper class (RefCounted) created per portrait by CharacterComposer.gd, with the
##          portrait's OrganicPathRenderer; colour-ramp functions are static.
## Uses: OrganicPathRenderer (organic_path_renderer.gd: fill, ribbon, stroke, soft_blob).
## Used by: face_renderer.gd, hair_renderer.gd, clothing_renderer.gd, character_composer.gd.
## Add here: new lighting / shading / brush-texture helpers and colour-ramp maths.
## Not here: shapes of specific body parts -> face_renderer.gd, hair_renderer.gd,
##           clothing_renderer.gd; path rasterizing itself -> organic_path_renderer.gd.

## Largest hue step (in hue units, 0..1 wheel) a shadow takes toward cool purple-blue,
## per unit of depth. Small, so yellow hair stays yellow in shadow instead of turning red.
const SHADOW_HUE_SHIFT: float = 0.035
## How much shadows darken per unit of depth.
const SHADOW_DARKEN: float = 0.56
## Largest hue step a light takes toward warm yellow-orange, per unit.
const LIGHT_HUE_SHIFT: float = 0.03
## How much lights brighten toward white per unit.
const LIGHT_LIFT: float = 0.70
## Hue that lights lean toward (warm sun).
const WARM_HUE: float = 0.10
## Hue that shadows lean toward (cool sky bounce).
const COOL_HUE: float = 0.72
## Warm, saturated colour where light scatters through skin at the edge of a shadow.
const SSS_TINT: Color = Color("#d4482e")
## Cool rim light on the shadow side of a form (sky behind the subject).
const RIM_LIGHT: Color = Color("#c9dcef")
## Opacity of one texture brush stroke.
const BRUSH_OPACITY: float = 0.07

## The path renderer all shading is drawn through (set in [method _init]).
var r: OrganicPathRenderer


## [param renderer]: the OrganicPathRenderer of the portrait being painted.
func _init(renderer: OrganicPathRenderer) -> void:
	r = renderer


# ==============================================================================
# COLOUR RAMPS
# ==============================================================================
## Base colour moved into shadow by `amt` (0..1+): darker, cooler, a little richer.
static func cool(c: Color, amt: float) -> Color:
	# move the hue a limited step toward cool blue-purple, then darken
	var h: float = c.h + signf(_hue_delta(c.h, COOL_HUE)) * minf(absf(_hue_delta(c.h, COOL_HUE)), SHADOW_HUE_SHIFT * amt)
	return Color.from_hsv(fposmod(h, 1.0), clampf(c.s * (1.0 + amt * 0.22), 0.0, 1.0), clampf(c.v * (1.0 - amt * SHADOW_DARKEN), 0.0, 1.0), c.a)


## Base colour moved into light by `amt`: brighter and warmer, slightly less saturated.
static func warm(c: Color, amt: float) -> Color:
	# move the hue a limited step toward warm yellow-orange, then brighten
	var h: float = c.h + signf(_hue_delta(c.h, WARM_HUE)) * minf(absf(_hue_delta(c.h, WARM_HUE)), LIGHT_HUE_SHIFT * amt)
	return Color.from_hsv(fposmod(h, 1.0), clampf(c.s * (1.0 - amt * 0.15), 0.0, 1.0), clampf(c.v + (1.0 - c.v) * amt * LIGHT_LIFT, 0.0, 1.0), c.a)


## Shortest signed hue distance from `from` to `to` on the 0..1 hue wheel.
static func _hue_delta(from: float, to: float) -> float:
	return fposmod(to - from + 0.5, 1.0) - 0.5


## Five-step painterly ramp of a base colour: hi, mid, sh, deep, line.
static func ramp(base: Color) -> Dictionary:
	return {
		"hi": warm(base, 0.38),
		"mid": base,
		"sh": cool(base, 0.42),
		"deep": cool(base, 0.78),
		"line": cool(base, 1.15),
	}


# ==============================================================================
# SHAPES OF LIGHT AND SHADOW
# ==============================================================================
## An irregular shadow shape through `points` (jittered so no two edges look ruled).
func form_shadow(points: PackedVector2Array, c: Color, opacity: float, wobble: float = 1.2, corners: Array = []) -> void:
	# -> organic_path_renderer.gd: jitter makes the edge hand-drawn, smooth_closed builds the path
	r.fill(OrganicPathRenderer.smooth_closed(r.jitter(points, wobble), corners), OrganicPathRenderer.hex(c), opacity)


## A soft patch of light or colour (no hard edge).
func glow(c: Color, centre: Vector2, rx: float, ry: float, rot_deg: float, opacity: float) -> void:
	r.soft_blob(c, centre, rx, ry, rot_deg, opacity)


## A soft crease or plane edge drawn as a tapered stroke (cheekbone, collarbone, fold).
func crease(points: PackedVector2Array, c: Color, w: float, opacity: float) -> void:
	r.ribbon(r.jitter(points, 0.5), 0.2, w, 0.2, OrganicPathRenderer.hex(c), opacity, 0.45)


## `count` faint directional strokes scattered in `area`, leaning along `dir`. Lights
## on the left half of `area`, shadows on the right, so the texture follows the light.
func brush_texture(area: Rect2, count: int, dir: Vector2, light: Color, shadow: Color, length: float = 18.0, w: float = 3.0) -> void:
	# lights go on the left half of the area, shadows on the right
	var d: Vector2 = dir.normalized()
	for i in range(count):
		var a: Vector2 = Vector2(r.rand(area.position.x, area.end.x), r.rand(area.position.y, area.end.y))
		var lean: Vector2 = d.rotated(r.rand(-0.25, 0.25))
		var c: Color = light if a.x < area.get_center().x else shadow
		var mid: Vector2 = a + lean * length * 0.5 + Vector2(r.rand(-1.2, 1.2), 0.0)
		r.ribbon(PackedVector2Array([a, mid, a + lean * length]), 0.2, w, 0.2, OrganicPathRenderer.hex(c), BRUSH_OPACITY)


## Contour line along a closed outline: firm on the shadow (right) side, fading out on
## the light side. `pts` are the outline points in drawing order.
func lost_and_found_line(pts: PackedVector2Array, c: Color, w: float, centre_x: float) -> void:
	var n: int = pts.size()
	for i in range(n):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		# stroke opacity rises toward the shadow (right) side and toward the bottom
		var side: float = ((a.x + b.x) * 0.5 - centre_x)
		var op: float = clampf(0.18 + side * 0.009, 0.05, 0.5)
		var bottom: float = clampf(((a.y + b.y) * 0.5 - pts[0].y) / 140.0, 0.0, 1.0)
		op = clampf(op + bottom * 0.12, 0.0, 0.55)
		r.stroke(OrganicPathRenderer.smooth_open(PackedVector2Array([a, a.lerp(b, 0.5), b])), OrganicPathRenderer.hex(c), w * (0.7 + op * 0.6), op)


## Brush strokes that follow a form: each stroke runs parallel to a stretch of the outline
## `pts`, a few units inside it, light on the lit (left) side and shadow on the other, so
## the texture describes the surface instead of sitting on it like noise.
func contour_strokes(pts: PackedVector2Array, light: Color, shadow: Color, centre_x: float, count: int) -> void:
	var n: int = pts.size()
	if n < 4:
		return
	# centroid of the outline; strokes are placed a few units toward it
	var centre: Vector2 = Vector2.ZERO
	for p in pts:
		centre += p
	centre /= float(n)
	for k in range(count):
		var i: int = r.rng.randi_range(0, n - 1)
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		var depth: float = r.rand(4.0, 16.0)
		var ia: Vector2 = a + (centre - a).normalized() * depth
		var ib: Vector2 = b + (centre - b).normalized() * depth
		var t0: float = r.rand(0.0, 0.4)
		var p0: Vector2 = ia.lerp(ib, t0)
		var p2: Vector2 = ia.lerp(ib, t0 + r.rand(0.4, 0.6))
		var mid: Vector2 = p0.lerp(p2, 0.5) + (centre - p0.lerp(p2, 0.5)).normalized() * r.rand(-1.0, 1.5)
		var c: Color = light if mid.x < centre_x else shadow
		r.ribbon(PackedVector2Array([p0, mid, p2]), 0.2, r.rand(2.0, 4.0), 0.2, OrganicPathRenderer.hex(c), r.rand(0.08, 0.14), 0.5)


## Irregular patches of slightly warmer and cooler colour over an area: the uneven colour
## of hand-painted cloth.
func colour_patches(area: Rect2, base: Color, count: int) -> void:
	for k in range(count):
		# blob centre
		var c: Vector2 = Vector2(r.rand(area.position.x, area.end.x), r.rand(area.position.y, area.end.y))
		var rad: float = r.rand(6.0, 14.0)
		var blob: PackedVector2Array = []
		for j in range(7):
			var ang: float = TAU * float(j) / 7.0
			blob.append(c + Vector2(cos(ang) * 1.3, sin(ang)) * rad * r.rand(0.6, 1.25))
		var col: Color = warm(base, 0.25) if k % 2 == 0 else cool(base, 0.3)
		r.fill(OrganicPathRenderer.smooth_closed(blob), OrganicPathRenderer.hex(col), r.rand(0.12, 0.2))


## Skin colour at the shadow edge, where light scatters through: warmer and redder.
static func sss(skin_mid: Color) -> Color:
	return skin_mid.lerp(SSS_TINT, 0.5)


## A small, bright specular glint (oily skin, wet lips, the eye's surface).
func specular(centre: Vector2, rx: float, ry: float, rot_deg: float, opacity: float) -> void:
	r.soft_blob(Color("#fff7ec"), centre, rx, ry, rot_deg, opacity)
