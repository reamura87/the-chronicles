class_name AmbientBackground
extends Control
## Animated dusk background drawn entirely in code (no image assets): a gradient sky,
## twinkling stars, a moon, 3 layers of mountain silhouettes, a flickering campfire
## glow and drifting embers.
##
## Runs as: a Control created with AmbientBackground.new() by MainMenu.gd and LoadingScreen.gd,
##          which add it behind their own UI; it ignores the mouse.
## Uses: nothing outside the engine (FastNoiseLite for the ridge shapes, _draw() for rendering).
## Used by: MainMenu.gd, LoadingScreen.gd.
## Add here: more layers or effects of the shared menu/loading backdrop.
## Not here: the title-screen scene art -> TitleArt.gd / TitleScene.gd; in-game world visuals -> scenes/world.

## How many embers float up the screen.
@export var ember_count: int = 46
## How many stars twinkle in the upper sky.
@export var star_count: int = 70
## Campfire glow centre, as a fraction of the control size (0..1 on each axis; y > 1 puts it below the bottom edge).
@export var glow_pos: Vector2 = Vector2(0.5, 1.05)   # firelight position (normalised 0..1)
## Brightness multiplier of the campfire glow (1.0 = normal).
@export var glow_strength: float = 1.0

## Number of segments in each mountain ridge outline.
const RIDGE_POINTS: int = 48
## Average height of each ridge layer (0..1 of the control height), back to front.
const RIDGE_BASE: Array = [0.62, 0.73, 0.84]
## How far each ridge layer's noise moves it up/down (0..1 of the control height).
const RIDGE_AMP: Array = [0.15, 0.11, 0.07]
## Fill colour of each ridge layer, back to front (nearer layers are darker).
const RIDGE_COL: Array = [Color("#2a1d2e"), Color("#1c1320"), Color("#110b0e")]

## Animation clock in seconds, advanced in _process(); drives twinkle, flicker and sway.
var _t: float = 0.0
## Star data, one entry per star: [x 0..1, y 0..0.55, size px, twinkle phase].
var _stars: Array = []
## Ember dictionaries from _new_ember(): x, y (0..1), speed, size, phase, sway.
var _embers: Array = []
## Per-layer ridge heights (0..1 of control height), RIDGE_POINTS + 1 samples each, built once in _ready().
var _ridges: Array = []


## Sets up the control (full-screen, mouse-transparent) and builds the random stars, embers and ridge shapes once.
func _ready() -> void:
	# Cover the whole parent and let clicks pass through to the menu behind/above.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

	# Fixed seed so the star field looks the same on every launch.
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	for _i in range(star_count):
		_stars.append([rng.randf(), rng.randf() * 0.55, rng.randf_range(0.8, 2.2), rng.randf() * TAU])
	for _i in range(ember_count):
		_embers.append(_new_ember(true))

	# Smooth noise gives each ridge layer its own natural-looking skyline.
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 3
	for layer in range(3):
		var arr := PackedFloat32Array()
		for i in range(RIDGE_POINTS + 1):
			var n: float = noise.get_noise_2d(float(i) * 12.0, float(layer) * 800.0)
			arr.append(float(RIDGE_BASE[layer]) + n * float(RIDGE_AMP[layer]))
		_ridges.append(arr)


## Makes one ember. [param random_y] true scatters it over the screen at start-up; false starts it just below the bottom edge.
func _new_ember(random_y: bool) -> Dictionary:
	return {
		"x": randf(),
		"y": randf() if random_y else 1.05,
		"speed": randf_range(0.03, 0.10),
		"size": randf_range(1.0, 2.6),
		"phase": randf() * TAU,
		"sway": randf_range(0.01, 0.04)
	}


## Moves the embers upward with a sideways sway, recycles those that leave the top, and requests a redraw.
func _process(delta: float) -> void:
	_t += delta
	for e in _embers:
		e["y"] = float(e["y"]) - float(e["speed"]) * delta
		e["x"] = float(e["x"]) + sin(_t * 0.8 + float(e["phase"])) * float(e["sway"]) * delta
		if float(e["y"]) < -0.05:
			e["y"] = 1.05
			e["x"] = randf()
	queue_redraw()


## Draws every layer back to front: sky, stars, moon, horizon glow, ridges, campfire glow, embers, ground haze and top vignette.
func _draw() -> void:
	# s = current size; u = scale factor relative to a 720 px high layout.
	var s: Vector2 = size
	if s.x <= 1.0 or s.y <= 1.0:
		return
	var u: float = s.y / 720.0

	# Sky: two gradient bands (dark top to dusk purple, then purple to orange at the bottom).
	var top := Color("#0d0919")
	var mid := Color("#2b1830")
	var low := Color("#8a4120")
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.y * 0.55), Vector2(0, s.y * 0.55)]),
		PackedColorArray([top, top, mid, mid]))
	draw_polygon(PackedVector2Array([Vector2(0, s.y * 0.55), Vector2(s.x, s.y * 0.55), Vector2(s.x, s.y), Vector2(0, s.y)]),
		PackedColorArray([mid, mid, low, low]))

	# Twinkling stars.
	for st in _stars:
		var a: float = 0.30 + 0.70 * (0.5 + 0.5 * sin(_t * 1.5 + float(st[3])))
		draw_rect(Rect2(Vector2(float(st[0]) * s.x, float(st[1]) * s.y), Vector2(float(st[2]), float(st[2]))),
			Color(1.0, 0.95, 0.8, a * 0.85))

	# Moon with soft halo rings and two craters.
	var moon := Vector2(s.x * 0.82, s.y * 0.2)
	var mr: float = minf(s.x, s.y) * 0.055
	for i in range(7):
		draw_circle(moon, mr * (1.0 + float(i) * 0.55), Color(1.0, 0.92, 0.7, 0.03))
	draw_circle(moon, mr, Color("#f5e6c4"))
	draw_circle(moon + Vector2(-mr * 0.3, -mr * 0.2), mr * 0.22, Color(0.85, 0.75, 0.55, 0.55))
	draw_circle(moon + Vector2(mr * 0.35, mr * 0.3), mr * 0.16, Color(0.85, 0.75, 0.55, 0.45))

	# Warm glow along the horizon.
	draw_polygon(PackedVector2Array([Vector2(0, s.y * 0.62), Vector2(s.x, s.y * 0.62), Vector2(s.x, s.y * 0.9), Vector2(0, s.y * 0.9)]),
		PackedColorArray([Color(0.95, 0.45, 0.12, 0.0), Color(0.95, 0.45, 0.12, 0.0), Color(0.95, 0.45, 0.12, 0.20), Color(0.95, 0.45, 0.12, 0.20)]))

	# Mountain silhouettes, back to front.
	for layer in range(_ridges.size()):
		var arr: PackedFloat32Array = _ridges[layer]
		var pts := PackedVector2Array()
		for i in range(RIDGE_POINTS + 1):
			pts.append(Vector2(float(i) / float(RIDGE_POINTS) * s.x, arr[i] * s.y))
		pts.append(Vector2(s.x, s.y))
		pts.append(Vector2(0, s.y))
		draw_colored_polygon(pts, RIDGE_COL[layer])

	# Campfire glow: stacked translucent circles, flickering with two sine waves.
	var gc: Vector2 = Vector2(glow_pos.x * s.x, glow_pos.y * s.y)
	var flick: float = 0.85 + 0.15 * sin(_t * 9.0) + 0.05 * sin(_t * 23.0)
	for i in range(9):
		var r: float = (60.0 + float(i) * 55.0) * u
		draw_circle(gc, r, Color(1.0, 0.5, 0.1, 0.045 * glow_strength * flick * (1.0 - float(i) / 9.0)))

	# Drifting embers, each with a faint outer halo.
	for e in _embers:
		var p := Vector2(float(e["x"]) * s.x, float(e["y"]) * s.y)
		var a: float = clampf(float(e["y"]) * 1.4, 0.0, 1.0) * (0.55 + 0.45 * sin(_t * 6.0 + float(e["phase"])))
		var col := Color(1.0, 0.55 + 0.25 * sin(float(e["phase"])), 0.15, a * 0.9)
		var sz: float = float(e["size"]) * maxf(u, 0.8)
		draw_circle(p, sz, col)
		draw_circle(p, sz * 2.8, Color(col.r, col.g, col.b, a * 0.16))

	# Dark haze at the bottom and a vignette at the top for contrast with the UI.
	draw_polygon(PackedVector2Array([Vector2(0, s.y * 0.78), Vector2(s.x, s.y * 0.78), Vector2(s.x, s.y), Vector2(0, s.y)]),
		PackedColorArray([Color(0.04, 0.02, 0.02, 0.0), Color(0.04, 0.02, 0.02, 0.0), Color(0.04, 0.02, 0.02, 0.8), Color(0.04, 0.02, 0.02, 0.8)]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.y * 0.14), Vector2(0, s.y * 0.14)]),
		PackedColorArray([Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0)]))
