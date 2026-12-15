extends PixelArtHumanoid
class_name PixelArtBuildings
## Semua bangunan desa dan sistem variasi rumah per lot:
##   - rumah purba (tenda kulit), pondok kayu, rumah batu, rumah panggung, lumbung,
##     rumah joglo, rumah bangsawan, benteng desa, bengkel perunggu, bengkel obsidian
##   - BUILDING_PLAN (kotak tabrakan, tangga, dek) dibaca Building.gd lewat get_building_plan
##   - house_look: variasi tampilan tiap lot, digambar di worker thread
##   - helper gambar bangunan (_bld_*): papan, bata, atap dua sisi, jendela, tangga, pagar
## Ubah di sini: desain bangunan, variasi rumah, kotak tabrakan dan tangga.
## Bangunan kota era modern ada di CityArt.gd, bukan di sini.

# ==============================================================================
# B. BUILDING SPRITES
# ==============================================================================
## Draws a plank surface (horizontal or [param vertical]) in a rectangle, with seams and grain.
func _bld_planks(img: Image, x: int, y: int, w: int, h: int, vertical: bool, seed_val: int) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			var u: int = (xx - x) if vertical else (yy - y)
			var col: Color = Color("#8c552b") if _plank_cols.is_empty() else _plank_cols[0]
			match u % 5:
				0: col = Color("#4a2912") if _plank_cols.is_empty() else _plank_cols[1]
				1: col = Color("#a26834") if _plank_cols.is_empty() else _plank_cols[2]
				3: col = Color("#764622") if _plank_cols.is_empty() else _plank_cols[3]
			var n: float = _hash2d(xx, yy, seed_val)
			if n > 0.90:
				col = col.lightened(0.12)
			elif n < 0.08:
				col = col.darkened(0.15)
			_set_px(img, xx, yy, col)

## Draws a stone-brick wall in a rectangle in the base color [param base].
func _bld_bricks(img: Image, x: int, y: int, w: int, h: int, seed_val: int, base: Color = Color("#7b8591")) -> void:
	for yy in range(h):
		var row: int = int(floor(float(yy) / 4.0))
		var off: int = 4 if (row % 2 == 1) else 0
		for xx in range(w):
			var mortar: bool = (yy % 4 == 3) or (((xx + off) % 9) == 8)
			var n: float = _hash2d(int(floor(float(xx + off) / 9.0)), row, seed_val)
			var col: Color = base.darkened(0.30) if mortar else base.lerp(base.lightened(0.20), n)
			if not mortar and yy % 4 == 0:
				col = col.lightened(0.10)
			if xx < 2 and not mortar:
				col = col.lightened(0.08)
			_set_px(img, x + xx, y + yy, col)

# ==============================================================================
# BUILDING SPRITES: oblique projection, long body running to the back, two-slope roofs
#
# Projection: a ground point d pixels deep to the back is drawn d pixels higher on screen;
# a height h is also h pixels higher. That is why the back roof slope shows above the ridge.
# ==============================================================================

## Per building id: "foot" collision footprint rects, "stair" (x, half_w, run, rise) and "deck"
## walkable platform rect, all in pixels relative to the building anchor. Read through
## get_building_plan by Building.gd.
const BUILDING_PLAN: Dictionary = {
	"stilt_house": {
		"foot": [Rect2(-90, -210, 180, 150)],
		"stair": {"x": 0.0, "half_w": 22.0, "run": 56.0, "rise": 44.0},
		"deck": Rect2(-90, -104, 180, 48)
	},
	"joglo_house": {
		"foot": [Rect2(-120, -210, 240, 166)],
		"stair": {"x": 0.0, "half_w": 30.0, "run": 40.0, "rise": 18.0},
		"deck": Rect2(-110, -100, 220, 60)
	},
	"noble_house": {
		"foot": [Rect2(-100, -200, 200, 160)],
		"stair": {"x": 0.0, "half_w": 26.0, "run": 36.0, "rise": 22.0},
		"deck": Rect2(-84, -84, 168, 48)
	},
	"village_fort": {
		"foot": [Rect2(-110, -110, 220, 58), Rect2(-152, -124, 44, 76), Rect2(108, -124, 44, 76), Rect2(-100, -176, 200, 64)],
		"stair": {"x": -70.0, "half_w": 20.0, "run": 48.0, "rise": 56.0},
		"deck": Rect2(-110, -88, 220, 40)
	},
	"village_granary": {
		"foot": [Rect2(-80, -160, 160, 124)],
		"stair": {"x": 0.0, "half_w": 20.0, "run": 32.0, "rise": 28.0},
		"deck": Rect2(-64, -72, 128, 40)
	}
}

## Returns the BUILDING_PLAN entry (foot, stair, deck) of building [param id], or {} when it has
## none. Called by Building.gd for collision and the walkable deck.
func get_building_plan(id: String) -> Dictionary:
	return BUILDING_PLAN.get(id, {})


# ---------------------------------------------------------------- House looks per lot
## Houses that get a look of their own per lot, and how many looks each has. Until a lot's
## look is painted the house shows its base sprite (get_sprite).
const HOUSE_LOOKS: Dictionary = {
	"stilt_house": 6, "joglo_house": 6, "stone_house": 6,
	"town_house": CityArt.HOUSE_VARIANTS, "multistory_house": CityArt.HOUSE_VARIANTS,
	"renaissance_house": CityArt.HOUSE_VARIANTS, "industrial_house": CityArt.HOUSE_VARIANTS, "imperial_house": CityArt.HOUSE_VARIANTS,
	"modern_house": CityArt.HOUSE_VARIANTS, "contemporary_house": CityArt.HOUSE_VARIANTS,
	"shop": CityArt.HOUSE_VARIANTS, "cafe": CityArt.HOUSE_VARIANTS, "office": CityArt.HOUSE_VARIANTS,
	"apartment": CityArt.HOUSE_VARIANTS, "factory": CityArt.HOUSE_VARIANTS, "warehouse": CityArt.HOUSE_VARIANTS,
	"school": CityArt.HOUSE_VARIANTS, "park": CityArt.HOUSE_VARIANTS, "station": CityArt.HOUSE_VARIANTS,
}
## Look being painted: -1 is the base look. Set only on a private painter (see house_look).
var _hv: int = -1
## Plank colours of the look being painted [mid, dark, light, shade]; empty = the base wood.
var _plank_cols: Array = []
## Finished looks: "id#look" -> [body texture, roof texture or null].
var _house_looks: Dictionary = {}
## Looks being painted: "id#look" -> {"task": WorkerThreadPool task id, "waiting": [Callable]}.
var _house_jobs: Dictionary = {}

## Textures of house [param id] (a HOUSE_LOOKS key) in the look of lot [param variant]:
## [body, roof] (roof is null for a house without a roof layer). While the look is still
## being painted on a worker thread this returns [] and calls [param on_ready] with the pair
## once it is done (skipped if its object is gone). Called by Building.gd.
func house_look(id: String, variant: int, on_ready: Callable) -> Array:
	var key: String = "%s#%d" % [id, posmod(variant, int(HOUSE_LOOKS[id]))]
	if _house_looks.has(key):
		return _house_looks[key]
	if _house_jobs.has(key):
		_house_jobs[key]["waiting"].append(on_ready)
		return []
	if id in CityArt.HOUSE_IDS:
		CityArt.warm_up()   # shared noise made here, never raced on a worker
	var look: int = posmod(variant, int(HOUSE_LOOKS[id]))
	# village houses: a private painter made here (the worker may not touch this autoload)
	var painter: Node = null
	if not id in CityArt.HOUSE_IDS:
		painter = (get_script() as GDScript).new()
		painter._hv = look
	var task: int = WorkerThreadPool.add_task(_paint_house_look.bind(id, look, key, painter), false, "house " + key)
	_house_jobs[key] = {"task": task, "waiting": [on_ready]}
	return []

## Worker thread: paints [param look] of [param id]. Village houses are drawn by
## [param painter], a private instance of this script outside the tree, so the autoload's
## drawing state (_s, the cache) is never shared between threads; town houses come from
## CityArt's pure recipes.
func _paint_house_look(id: String, look: int, key: String, painter: Node) -> void:
	var pair: Array = [null, null, null]
	if painter == null:
		var body: Image = CityArt.build_image(id, look)
		pair[0] = CityArt.texture_of(body)
		# from the Renaissance town houses on: their windows' night lights
		if CityArt.ERA_HOUSES.has(id) or id in CityPlan.DISTRICT_IDS:
			pair[2] = CityArt.texture_of(CityArt.night_lights(body))
	else:
		pair[0] = painter._draw_hd(func() -> ImageTexture: return painter._build_sprite(id))
		if BUILDING_PLAN.has(id):
			pair[1] = painter._draw_hd(func() -> ImageTexture: return painter._build_sprite(id + "_roof"))
	_house_look_done.call_deferred(id, look, key, pair, painter)

## Main thread: stores a painted look, frees its painter and hands it to whoever waits for it.
func _house_look_done(id: String, look: int, key: String, pair: Array, painter: Node) -> void:
	var job: Dictionary = _house_jobs.get(key, {})
	_house_jobs.erase(key)
	if job.has("task"):
		WorkerThreadPool.wait_for_task_completion(int(job["task"]))
	if painter != null:
		painter.free()
	if id in CityArt.HOUSE_IDS:
		CityArt.store(id, look, pair[0])
	_house_looks[key] = pair
	for cb in job.get("waiting", []):
		if (cb as Callable).is_valid():
			(cb as Callable).call(pair)

## On quit: waits for looks still being painted so no worker outlives the autoload.
func _exit_tree() -> void:
	for key in _house_jobs.keys():
		WorkerThreadPool.wait_for_task_completion(int(_house_jobs[key]["task"]))
	_house_jobs.clear()

## Option for the look being painted: 0 for the base look, else 0..[param n]-1 picked by the
## look number and [param salt].
func _hpick(salt: int, n: int) -> int:
	if _hv < 0:
		return 0
	return mini(n - 1, int(_hash2d(_hv, salt, 977) * float(n)))

## The main option of the look being painted (0 for the base look): steps through all
## [param n] choices in turn so neighbouring look numbers differ.
func _hmain(n: int) -> int:
	return 0 if _hv < 0 else posmod(_hv, n)

## The second option of the look being painted (0 for the base look): another cycle, so
## that with [method _hmain] no two of the first six looks share both choices.
func _hsecond(n: int) -> int:
	return 0 if _hv < 0 else posmod(_hv * 3 + 2 + _hv / 4, n)

# ---------------------------------------------------------------- Building drawing helpers
## Darkens an existing rectangle of the image by [param amt] (used for shadows under roofs and in
## doorways).
func _bld_dark(img: Image, x: int, y: int, w: int, h: int, amt: float) -> void:
	x *= _s
	y *= _s
	w *= _s
	h *= _s
	for yy in range(maxi(0, y), mini(img.get_height(), y + h)):
		for xx in range(maxi(0, x), mini(img.get_width(), x + w)):
			var c: Color = img.get_pixel(xx, yy)
			if c.a > 0.5:
				img.set_pixel(xx, yy, c.darkened(amt))

## Draws a vertical post from [param y0] to [param y1] with mid, dark and highlight tones.
func _bld_post(img: Image, x: int, y0: int, y1: int, w: int, mid: Color, dark: Color, hi: Color) -> void:
	var q: int = maxi(1, w / 4)
	_ik_rect(img, x, y0, w, y1 - y0, mid)
	_ik_rect(img, x, y0, q, y1 - y0, hi)
	_ik_rect(img, x + w - q, y0, q, y1 - y0, dark)

## Draws a small window with a lit interior [param glow] and a frame.
func _bld_window(img: Image, x: int, y: int, w: int, h: int, glow: Color, frame: Color) -> void:
	_ik_rect(img, x - 2, y - 2, w + 4, h + 4, frame)
	_ik_rect(img, x, y, w, h, glow)
	_ik_rect(img, x, y, w, 2, glow.darkened(0.35))
	_ik_rect(img, x + w / 2, y, 1, h, frame)
	_ik_rect(img, x, y + h / 2, w, 1, frame)
	_ik_rect(img, x - 3, y + h + 2, w + 6, 2, frame.lightened(0.15))

## Draws a low fence from [param x0] to [param x1] standing on [param y_base].
func _bld_fence(img: Image, x0: int, x1: int, y_base: int, h: int, mid: Color, hi: Color) -> void:
	for bx in range(x0 + 2, x1 - 1, 7):
		_ik_rect(img, bx, y_base - h + 3, 3, h - 3, mid)
		_ik_rect(img, bx, y_base - h + 3, 1, h - 3, hi)
	_ik_rect(img, x0, y_base - h, x1 - x0, 3, mid)
	_ik_rect(img, x0, y_base - h, x1 - x0, 1, hi)

## Draws a trapezoid roof. [param mode] 0 = fibre/thatch, 1 = tiles; [param rough] gives a jagged, darkened bottom edge.
func _bld_roof(img: Image, y_top: int, y_bot: int, xtl: float, xtr: float, xbl: float, xbr: float, base: Color, dark: Color, light: Color, mode: int, seed_val: int, rough: bool = true) -> void:
	# Row by row between the top and bottom edges, interpolating the left and right x
	var rows: int = y_bot - y_top
	for y in range(y_top, y_bot + 1):
		var t: float = float(y - y_top) / float(maxi(1, rows))
		var xl: float = lerpf(xtl, xbl, t)
		var xr: float = lerpf(xtr, xbr, t)
		var wd: float = maxf(1.0, xr - xl)
		for x in range(int(xl), int(xr) + 1):
			if rough and mode == 0 and (y_bot - y) < int(3.0 * absf(sin(float(x) * 0.55 + float(seed_val)))):
				continue
			var u: float = (float(x) - xl) / wd
			var col: Color = base
			var ry: int = y - y_top
			if mode == 0:
				var s: float = _hash2d(x >> 1, (y + x) / 5, seed_val)
				if s > 0.72:
					col = light
				elif s < 0.22:
					col = dark
				if ry % 10 == 0:
					col = dark
				elif ry % 10 == 1:
					col = col.darkened(0.12)
			else:
				var row: int = ry / 6
				var off: int = 4 if row % 2 == 1 else 0
				if (x + off) % 8 == 0 or ry % 6 == 5:
					col = dark
				elif ry % 6 == 0:
					col = light
				elif _hash2d(x, y, seed_val) > 0.9:
					col = light
			col = col.lightened(0.10 * (1.0 - u)).darkened(0.10 * u)
			if rough and y > y_bot - 3:
				col = col.darkened(0.35)
			_set_px(img, x, y, col)

## Two-slope roof (oblique projection): the back slope shows above the ridge, the front slope below it.
## e = front edge (y, left x, right x), r = ridge, b = back edge.
func _bld_roof_double(img: Image, y_e: int, xl_e: float, xr_e: float, y_r: int, xl_r: float, xr_r: float, y_b: int, xl_b: float, xr_b: float, base: Color, dark: Color, light: Color, mode: int, seed_val: int) -> void:
	_bld_roof(img, y_b, y_r, xl_b, xr_b, xl_r, xr_r, base.darkened(0.22), dark.darkened(0.15), light.darkened(0.2), mode, seed_val + 7, false)
	_bld_roof(img, y_r, y_e, xl_r, xr_r, xl_e, xr_e, base, dark, light, mode, seed_val, true)
	_ik_rect(img, int(xl_r), y_r - 2, int(xr_r - xl_r), 4, dark.darkened(0.25))
	_ik_rect(img, int(xl_r), y_r - 2, int(xr_r - xl_r), 1, light)

## Small dormer window on the front slope.
func _bld_dormer(img: Image, cx: int, y: int, w: int, h: int, wall: Color, roof: Color, roof_d: Color, glow: Color, frame: Color) -> void:
	_ik_rect(img, cx - w / 2, y, w, h, wall)
	_ik_rect(img, cx - w / 2, y, w, 2, wall.darkened(0.3))
	_bld_window(img, cx - w / 4, y + 4, w / 2, h - 9, glow, frame)
	_poly(img, [Vector2(cx - w / 2 - 4, y + 1), Vector2(cx, y - h / 2 - 2), Vector2(cx + w / 2 + 4, y + 1)], roof_d)
	_poly(img, [Vector2(cx - w / 2 - 2, y), Vector2(cx, y - h / 2 + 1), Vector2(cx + w / 2 + 2, y)], roof)

## Straight staircase running north (up the screen). Base at y_bot, top at y_bot - (run + rise).
func _bld_stairs(img: Image, cx: int, y_bot: int, half_w: int, run: float, rise: float, steps: int, tread: Color, riser: Color, edge: Color, stringer: Color) -> void:
	var per: float = (run + rise) / float(steps)
	var tread_h: int = maxi(2, int(round(run / float(steps))))
	var x0: int = cx - half_w
	var w: int = half_w * 2
	var top_y: int = int(round(float(y_bot) - float(steps) * per))
	_ik_rect(img, x0 - 3, top_y, 3, y_bot - top_y, stringer)
	_ik_rect(img, x0 + w, top_y, 3, y_bot - top_y, stringer)
	for k in range(steps - 1, -1, -1):
		var y_t: int = int(round(float(y_bot) - float(k + 1) * per))
		var y_b: int = int(round(float(y_bot) - float(k) * per))
		_ik_rect(img, x0, y_t, w, y_b - y_t, riser)
		_ik_rect(img, x0, y_t, w, tread_h, tread)
		_ik_rect(img, x0, y_t, w, 1, edge)
		_ik_rect(img, x0, y_t + tread_h, w, 1, riser.darkened(0.25))
		for sx in range(x0 + 2, x0 + w - 1, 6):
			if _hash2d(sx, k, 5) > 0.55:
				_ik_rect(img, sx, y_t + 2, 1, maxi(1, tread_h - 3), tread.darkened(0.12))

## Draws the handrails of a staircase made by _bld_stairs.
func _bld_stair_rail(img: Image, cx: int, half_w: int, y_top: int, y_bot: int, mid: Color, dark: Color) -> void:
	for side in [-1, 1]:
		var rx: int = cx + side * (half_w + 6)
		_ik_rect(img, rx - 1, y_top - 12, 3, y_bot - y_top + 12, mid)
		_ik_rect(img, rx - 1, y_top - 12, 1, y_bot - y_top + 12, mid.lightened(0.2))
		var yy: int = y_bot - 6
		while yy > y_top:
			_ik_rect(img, rx - 2, yy - 12, 5, 14, dark)
			yy -= 26

# ==============================================================================
# PRIMITIVE HOUSE (144x136): a dome house stretching to the back
# ==============================================================================
## Draws the primitive dome house (sprite "ancient_house", 144x136).
func _make_ancient_house() -> ImageTexture:
	var k := _make_canvas(144, 136)
	var img: Image = k["img"]
	var hide: Array[Color] = [Color("#2e1b18"), Color("#573530"), Color("#6e453f"), Color("#9c6b63"), Color("#c99991")]
	var bone: Array[Color] = [Color("#26211c"), Color("#4a423a"), Color("#70665b"), Color("#968b7e"), Color("#bab0a2"), Color("#dbd3c8"), Color("#f7f3ed")]
	var wd_m := Color("#7a4a26")
	var wd_d := Color("#3f2310")
	var wd_h := Color("#a8693a")
	# back dome (higher on screen = further back) plus the connecting ridge
	_oval(img, 72.0, 50.0, 54.0, 32.0, hide[0])
	_oval(img, 70.0, 48.0, 51.0, 30.0, hide[1])
	_oval(img, 66.0, 42.0, 40.0, 20.0, hide[2])
	_oval(img, 72.0, 72.0, 61.0, 34.0, hide[0])
	_oval(img, 70.0, 70.0, 58.0, 32.0, hide[1])
	# frame twigs sticking out of the ridge, plus the smoke hole
	for a in [-0.6, -0.3, 0.0, 0.3, 0.6]:
		_tapered_limb(img, Vector2(72.0, 24.0), Vector2(72.0 + sin(a) * 24.0, 24.0 - cos(a) * 20.0), 1.5, 0.6, wd_m, wd_d, wd_h)
	_oval(img, 72.0, 30.0, 7.0, 3.4, Color("#120807"))
	# layered front dome
	_oval(img, 72.0, 88.0, 64.0, 40.0, hide[0])
	_oval(img, 70.0, 86.0, 61.0, 38.0, hide[1])
	_oval(img, 66.0, 80.0, 52.0, 30.0, hide[2])
	_oval(img, 58.0, 70.0, 34.0, 18.0, hide[3])
	_oval(img, 52.0, 64.0, 16.0, 7.0, hide[4])
	# stitching between hide sheets
	for i in range(7):
		var bx: float = 72.0 + float(i - 3) * 9.0
		_tapered_limb(img, Vector2(72.0, 52.0), Vector2(bx, 122.0), 0.9, 0.9, hide[0], hide[0], hide[1])
		for sy in range(62, 120, 8):
			var t: float = float(sy - 52) / 70.0
			_oval(img, lerpf(72.0, bx, t), float(sy), 1.1, 0.8, hide[4])
	# door plus the covering hide flap
	_poly(img, [Vector2(58, 128), Vector2(58, 108), Vector2(64, 98), Vector2(80, 98), Vector2(86, 108), Vector2(86, 128)], Color("#120807"))
	_oval(img, 74.0, 122.0, 8.0, 5.0, Color("#6b3412"))
	_poly(img, [Vector2(58, 128), Vector2(58, 108), Vector2(63, 101), Vector2(71, 104), Vector2(67, 128)], hide[3])
	_draw_curved_tusk(img, Vector2(50.0, 126.0), Vector2(52.0, 88.0), Vector2(72.0, 84.0), 3.2, 1.0, bone)
	_draw_curved_tusk(img, Vector2(94.0, 126.0), Vector2(92.0, 88.0), Vector2(72.0, 84.0), 3.2, 1.0, bone)
	_draw_ancient_skull(img, Vector2(72.0, 76.0), 0.62, 0.0, bone)
	# stones around the base
	for i in range(11):
		var sx: float = 14.0 + float(i) * 11.6
		_oval(img, sx, 127.0, 6.5, 3.8, Color("#454e59"))
		_oval(img, sx - 0.5, 126.0, 5.2, 2.8, Color("#6c7682"))
		_oval(img, sx - 1.2, 125.0, 2.6, 1.2, Color("#9aa8ba"))
	# meat drying rack on the right
	_tapered_limb(img, Vector2(121.0, 127.0), Vector2(121.0, 94.0), 1.5, 1.3, wd_m, wd_d, wd_h)
	_tapered_limb(img, Vector2(139.0, 127.0), Vector2(139.0, 94.0), 1.5, 1.3, wd_m, wd_d, wd_h)
	_tapered_limb(img, Vector2(118.0, 96.0), Vector2(142.0, 96.0), 1.2, 1.2, wd_m, wd_d, wd_h)
	for i in range(5):
		var mx: int = 123 + i * 3 + (i % 2)
		_ik_rect(img, mx, 98, 2, 12 + (i % 3) * 3, Color("#8a3b2a") if i % 2 == 0 else Color("#5c2418"))
	_apply_selout(img)
	_ground_shadow_blob(img, 72.0, 128.0, 70.0, 5.0)
	_oval(img, 72.0, 22.0, 5.0, 3.0, Color(0.7, 0.7, 0.72, 0.45))
	_oval(img, 76.0, 14.0, 4.0, 2.6, Color(0.7, 0.7, 0.72, 0.3))
	return ImageTexture.create_from_image(img)

# ==============================================================================
# WOODEN HUT (120x136): log house, two-slope roof stretching to the back
# ==============================================================================
## Draws the log hut (sprite "wooden_hut", 120x136).
func _make_wooden_hut() -> ImageTexture:
	var k := _make_canvas(120, 136)
	var img: Image = k["img"]
	var log_m := Color("#7a4a26")
	var log_d := Color("#3f2310")
	var log_h := Color("#a8693a")
	var ring := Color("#d9aa73")
	var ring_d := Color("#9e6b3b")
	for i in range(9):
		_oval(img, 18.0 + float(i) * 10.5, 126.0, 6.5, 3.6, Color("#4b525b"))
		_oval(img, 17.5 + float(i) * 10.5, 125.0, 5.2, 2.7, Color("#7b8591"))
	# stacked log wall (6 rows) with protruding joints
	for r in range(6):
		var y: int = 86 + r * 7
		var ext: int = 5 if r % 2 == 0 else 0
		var xl: int = 20 - ext
		var wl: int = 80 + ext * 2
		_ik_rect(img, xl, y, wl, 7, log_m)
		_ik_rect(img, xl, y, wl, 2, log_h)
		_ik_rect(img, xl, y + 5, wl, 2, log_d)
		for gx in range(24, 98, 9):
			if _hash2d(gx, r, 31) > 0.5:
				_ik_rect(img, gx, y + 3, 4, 1, log_d)
		_oval(img, float(xl), float(y) + 3.5, 3.4, 3.6, ring_d)
		_oval(img, float(xl), float(y) + 3.5, 2.0, 2.2, ring)
		_oval(img, float(xl + wl), float(y) + 3.5, 3.4, 3.6, ring_d)
		_oval(img, float(xl + wl), float(y) + 3.5, 2.0, 2.2, ring)
	_ik_rect(img, 49, 96, 24, 32, log_d)
	_bld_planks(img, 51, 98, 20, 30, true, 33)
	_ik_rect(img, 66, 112, 2, 4, Color("#d4b07a"))
	_bld_window(img, 28, 98, 12, 10, Color("#e8b04a"), log_d)
	_bld_window(img, 84, 98, 12, 10, Color("#e8b04a"), log_d)
	_ik_rect(img, 26, 112, 16, 4, Color("#2f5a28"))
	for i in range(4):
		_oval(img, 29.0 + float(i) * 4.0, 111.0, 1.6, 1.6, Color("#ef4444") if i % 2 == 0 else Color("#fef08a"))
	# fibre roof: front slope plus back slope (stretching to the back)
	_bld_roof_double(img, 90, 2.0, 118.0, 42, 14.0, 106.0, 24, 10.0, 110.0, Color("#c9a24a"), Color("#8a6a22"), Color("#ecc96a"), 0, 35)
	_bld_dormer(img, 60, 62, 20, 16, log_m, Color("#c9a24a"), Color("#8a6a22"), Color("#e8b04a"), log_d)
	# stone chimney on the back slope
	_bld_bricks(img, 92, 12, 14, 38, 36, Color("#6c7682"))
	_ik_rect(img, 90, 9, 18, 3, Color("#454e59"))
	# firewood, stump and axe
	for row in range(3):
		for i in range(3 - row):
			var fx: float = 106.0 + float(i) * 5.4 + float(row) * 2.7
			_oval(img, fx, 122.0 - float(row) * 5.0, 3.0, 3.0, ring_d)
			_oval(img, fx, 122.0 - float(row) * 5.0, 1.8, 1.8, ring)
	_oval(img, 10.0, 125.0, 7.0, 3.5, log_d)
	_oval(img, 10.0, 123.0, 6.0, 3.0, ring_d)
	_oval(img, 10.0, 123.0, 3.6, 1.6, ring)
	_tapered_limb(img, Vector2(12.0, 123.0), Vector2(15.0, 113.0), 1.0, 1.0, log_m, log_d, log_h)
	_ik_rect(img, 13, 110, 6, 4, Color("#8b96a3"))
	_apply_selout(img)
	_ground_shadow_blob(img, 60.0, 128.0, 58.0, 4.5)
	_oval(img, 98.0, 5.0, 5.0, 3.0, Color(0.8, 0.8, 0.82, 0.45))
	return ImageTexture.create_from_image(img)

# ==============================================================================
# STONE HOUSE (208x200): stone walls, two-slope thatch roof, chimney
# ==============================================================================
## Draws the stone house (sprite "stone_house", 208x200).
func _make_stone_house() -> ImageTexture:
	var k := _make_canvas(208, 200)
	var img: Image = k["img"]
	var oy: int = 42
	# this lot's look (all option 0 for the base look): stone, roof, door wood, flowers, extras
	var sn: Array = [
		["#7b8591", "#a3adb9", "#4b525b", "#6c7682", "#59616b", "#454e59", "#8a8f98"],
		["#9a8f7e", "#c4b9a3", "#5c5347", "#857a69", "#70665a", "#4f463c", "#a89c88"],
		["#a0835e", "#c9ab7f", "#61492f", "#8a6e4c", "#735a3d", "#50392a", "#ad916a"],
		["#9a5a48", "#c48a70", "#5a2e24", "#7e4a3c", "#683c30", "#4a2620", "#a8705e"]][_hmain(4)]
	var rf: Array = [["#b07a3a", "#7d5226", "#d49a56"], ["#8f8064", "#5f5442", "#b3a383"],
		["#b04e30", "#74301e", "#d47048"], ["#7a5c32", "#4d3a1e", "#9e7c4c"]][_hsecond(4)]
	var wd: Array = [["#3b2210", "#7a4a26", "#a8693a"], ["#2a1a10", "#553422", "#7a5034"],
		["#1e3a2a", "#3a6a48", "#5a8a62"], ["#1e2a44", "#34507a", "#5070a0"]][_hpick(7, 4)]
	var fl: Array = [["#f472b6", "#fde047"], ["#f87171", "#fafafa"], ["#a78bfa", "#fde047"], ["#fb923c", "#fef3c7"]][_hpick(8, 4)]
	var chimney: bool = _hpick(3, 4) != 3
	var extra: int = _hpick(4, 3)        # 0 woodpile, 1 water jars, 2 nothing
	var lamp: bool = _hpick(5, 3) != 2
	var dormer: bool = _hpick(6, 3) != 2
	var wd_d := Color(wd[0])
	var wd_m := Color(wd[1])
	var wd_h := Color(wd[2])
	_bld_bricks(img, 24, oy + 66, 160, 84, 21 + maxi(_hv, 0) * 7, Color(sn[0]))
	for cy in range(oy + 66, oy + 150, 12):
		_ik_rect(img, 24, cy, 8, 10, Color(sn[1]))
		_ik_rect(img, 176, cy, 8, 10, Color(sn[1]))
	_ik_rect(img, 24, oy + 146, 160, 4, Color(sn[2]))
	_poly(img, [Vector2(86, oy + 150), Vector2(86, oy + 110), Vector2(92, oy + 100), Vector2(116, oy + 100), Vector2(122, oy + 110), Vector2(122, oy + 150)], wd_d)
	_poly(img, [Vector2(89, oy + 150), Vector2(89, oy + 111), Vector2(94, oy + 103), Vector2(114, oy + 103), Vector2(119, oy + 111), Vector2(119, oy + 150)], wd_m)
	_ik_rect(img, 103, oy + 103, 2, 47, wd_d)
	for hy in [112, 130]:
		_ik_rect(img, 89, oy + hy, 30, 2, Color("#3f4650"))
	_oval(img, 100.0, float(oy + 130), 1.6, 1.6, Color("#d4b07a"))
	_ik_rect(img, 82, oy + 150, 40, 4, Color(sn[3]))
	_ik_rect(img, 78, oy + 154, 48, 3, Color(sn[4]))
	for wx in [44, 144]:
		_ik_rect(img, wx - 8, oy + 86, 8, 22, wd_m)
		_ik_rect(img, wx + 24, oy + 86, 8, 22, wd_m)
		_bld_window(img, wx, oy + 86, 24, 22, Color("#e8b04a"), wd_d)
		_ik_rect(img, wx - 2, oy + 112, 28, 6, wd_m)
		_ik_rect(img, wx - 2, oy + 112, 28, 1, wd_h)
		for i in range(6):
			_oval(img, float(wx) + float(i) * 4.4, float(oy + 111), 2.2, 2.2, Color("#2f5a28"))
			_set_px(img, wx + i * 4 + (i % 2), oy + 108, Color(fl[0]) if i % 2 == 0 else Color(fl[1]))
	# two-slope thatch roof (the back slope shows above the ridge)
	_bld_roof_double(img, 114, 2.0, 206.0, 46, 22.0, 186.0, 16, 12.0, 196.0, Color(rf[0]), Color(rf[1]), Color(rf[2]), 0, 23)
	if dormer:
		_bld_dormer(img, 104, 74, 26, 20, Color(sn[6]), Color(rf[0]), Color(rf[1]), Color("#e8b04a"), wd_d)
	_ik_rect(img, 20, 100, 168, 2, wd_d)
	# chimney piercing the back slope
	if chimney:
		_bld_bricks(img, 148, 12, 16, 46, 24, Color(sn[3]))
		_ik_rect(img, 146, 9, 20, 4, Color(sn[5]))
	if extra == 0:
		for row in range(4):
			for i in range(5 - row):
				var fx: float = 170.0 + float(i) * 5.2 + float(row) * 2.6
				_oval(img, fx, float(oy + 146) - float(row) * 5.2, 3.0, 3.0, Color("#9e6b3b"))
				_oval(img, fx, float(oy + 146) - float(row) * 5.2, 1.8, 1.8, Color("#d9aa73"))
	elif extra == 1:
		for jx in [176.0, 190.0]:
			_oval(img, jx, float(oy + 140), 6.0, 8.0, Color("#7a3a22"))
			_oval(img, jx - 1.5, float(oy + 138), 4.2, 5.6, Color("#b0603a"))
			_oval(img, jx, float(oy + 132), 3.4, 1.4, Color("#3a1a10"))
	if lamp:
		_ik_rect(img, 130, oy + 98, 1, 6, wd_d)
		_oval(img, 130.5, float(oy + 107), 3.2, 4.2, Color("#ffcf5a"))
	_apply_selout(img)
	_ground_shadow_blob(img, 104.0, float(oy + 152), 100.0, 5.5)
	if chimney:
		_oval(img, 156.0, 5.0, 6.0, 3.4, Color(0.8, 0.8, 0.82, 0.45))
	return ImageTexture.create_from_image(img)

# ==============================================================================
# STILT HOUSE (232x328): long body to the back, two-slope roof, walkable stairs
# layer 0 = base   layer 1 = roof
# ==============================================================================
## Draws the stilt house; [param layer] 0 = base, 1 = roof (the roof fades when the chief walks
## behind it).
func _make_stilt_house(layer: int = 0) -> ImageTexture:
	var k := _make_canvas(232, 328)
	var img: Image = k["img"]
	var st: Dictionary = BUILDING_PLAN["stilt_house"]["stair"]
	var oy: int = 88
	# this lot's look (all option 0 for the base look): wood, thatch, hanging goods, horns, yard
	var wd: Array = [["#8c552b", "#4a2912", "#b57643"], ["#5e3a22", "#2c1a0c", "#84573a"],
		["#a88a4e", "#5e4a22", "#cdb578"], ["#8a4a2e", "#45200f", "#b2694a"]][_hmain(4)]
	var th: Array = [["#c8a04a", "#8a6a22", "#ecc96a"], ["#4a3c30", "#2a2018", "#6e5c48"],
		["#d6c088", "#9a8452", "#f2e2ae"], ["#a07840", "#6a4c20", "#c49a5c"]][_hsecond(4)]
	var hang: int = _hpick(3, 4)       # 0 maize and chillies, 1 dried fish, 2 nothing, 3 herbs
	var horns: int = _hpick(4, 3)      # 0 crossed, 1 none, 2 tall crossed
	var yard: int = _hpick(5, 3)       # 0 nothing, 1 water jars, 2 firewood
	var wd_m := Color(wd[0])
	var wd_d := Color(wd[1])
	var wd_h := Color(wd[2])
	if _hv >= 0:
		_plank_cols = [wd_m, wd_d, wd_m.lightened(0.14), wd_m.darkened(0.14)]
	if layer == 0:
		# dark space under the floor, wickerwork and tie beams
		_ik_rect(img, 28, oy + 140, 176, 38, Color("#1d1109"))
		_ik_rect(img, 28, oy + 140, 176, 6, Color("#120a05"))
		for bx in range(32, 202, 14):
			_ik_rect(img, bx, oy + 146, 2, 30, Color("#2a190c"))
		_ik_rect(img, 28, oy + 162, 176, 3, Color("#35200f"))
		for ptx in [30, 72, 152, 194]:
			_bld_post(img, ptx, oy + 136, oy + 178, 9, wd_m, wd_d, wd_h)
			_oval(img, float(ptx) + 4.5, float(oy + 178), 7.5, 3.2, Color("#59616b"))
			_oval(img, float(ptx) + 4.0, float(oy + 177), 6.0, 2.3, Color("#8a949e"))
		_bld_planks(img, 26, oy + 132, 180, 10, false, 71)
		_ik_rect(img, 26, oy + 141, 180, 2, wd_d)
		# veranda floor
		_bld_planks(img, 26, oy + 84, 180, 48, false, 72)
		_bld_dark(img, 26, oy + 84, 180, 8, 0.22)
		_ik_rect(img, 26, oy + 84, 180, 1, wd_d)
		# house wall (tall)
		_bld_planks(img, 34, oy + 18, 164, 66, true, 73)
		_bld_dark(img, 34, oy + 18, 164, 6, 0.25)
		_ik_rect(img, 34, oy + 80, 164, 4, wd_d)
		_bld_post(img, 30, oy + 14, oy + 88, 8, wd_m, wd_d, wd_h)
		_bld_post(img, 194, oy + 14, oy + 88, 8, wd_m, wd_d, wd_h)
		# open door
		_ik_rect(img, 99, oy + 42, 34, 44, wd_d)
		_ik_rect(img, 102, oy + 46, 28, 38, Color("#0e0805"))
		_ik_rect(img, 106, oy + 52, 22, 32, Color("#2b1a0c"))
		_oval(img, 120.0, float(oy + 70), 4.0, 8.0, Color("#6b3d12"))
		_bld_planks(img, 102, oy + 46, 8, 38, true, 74)
		_bld_window(img, 50, oy + 48, 26, 18, Color("#e8b04a"), wd_d)
		_bld_window(img, 156, oy + 48, 26, 18, Color("#e8b04a"), wd_d)
		if hang == 0:
			for i in range(3):
				_ik_rect(img, 84 + i * 5, oy + 46, 1, 6 + i * 2, wd_d)
				_oval(img, 84.5 + float(i) * 5.0, float(oy + 54 + i * 2), 2.0, 3.4, Color("#e0b030"))
			for i in range(4):
				_oval(img, 140.0 + float(i) * 3.6, float(oy + 52), 1.4, 3.0, Color("#dc2626"))
		elif hang == 1:
			for fx in [84, 90, 140, 146]:
				_ik_rect(img, fx, oy + 44, 1, 5, wd_d)
				_oval(img, float(fx) + 0.5, float(oy + 54), 1.8, 4.6, Color("#8e9aa6"))
				_oval(img, float(fx), float(oy + 53), 0.9, 3.0, Color("#cfd8e0"))
				_ik_rect(img, fx - 1, oy + 59, 3, 1, Color("#5e6a76"))
		elif hang == 3:
			for fx in [84, 89, 141, 146]:
				_ik_rect(img, fx, oy + 44, 1, 6, wd_d)
				_oval(img, float(fx) + 0.5, float(oy + 54), 2.2, 4.0, Color("#4a7a34"))
				_oval(img, float(fx), float(oy + 53), 1.2, 2.6, Color("#7aa84e"))
		# low veranda fence with a gap for the stairs
		_bld_post(img, 24, oy + 92, oy + 134, 7, wd_m, wd_d, wd_h)
		_bld_post(img, 201, oy + 92, oy + 134, 7, wd_m, wd_d, wd_h)
		_bld_fence(img, 26, 92, oy + 132, 10, wd_m, wd_h)
		_bld_fence(img, 140, 206, oy + 132, 10, wd_m, wd_h)
		_ik_rect(img, 26, oy + 100, 3, 32, wd_m)
		_ik_rect(img, 203, oy + 100, 3, 32, wd_m)
		# stairs
		if _hv < 0:
			_bld_stairs(img, 116, 320, int(st["half_w"]), float(st["run"]), float(st["rise"]), 8, Color("#c0894f"), Color("#7a4a26"), Color("#e0b078"), Color("#5a3219"))
		else:
			_bld_stairs(img, 116, 320, int(st["half_w"]), float(st["run"]), float(st["rise"]), 8, wd_h, wd_m.darkened(0.1), wd_h.lightened(0.2), wd_d)
		_bld_stair_rail(img, 116, int(st["half_w"]), oy + 132, 318, wd_m, wd_d)
		_ik_rect(img, 84, 318, 64, 4, Color("#6c7682"))
		if yard == 1:
			for jx in [44.0, 58.0, 186.0]:
				_oval(img, jx, 304.0, 6.0, 8.0, Color("#7a3a22"))
				_oval(img, jx - 1.5, 302.0, 4.2, 5.6, Color("#b0603a"))
				_oval(img, jx, 296.0, 3.4, 1.4, Color("#3a1a10"))
		elif yard == 2:
			for row in range(3):
				for i in range(4 - row):
					var fx: float = 40.0 + float(i) * 5.2 + float(row) * 2.6
					_oval(img, fx, 310.0 - float(row) * 5.2, 3.0, 3.0, Color("#9e6b3b"))
					_oval(img, fx, 310.0 - float(row) * 5.2, 1.8, 1.8, Color("#d9aa73"))
		_apply_selout(img)
		_ground_shadow_blob(img, 116.0, 276.0, 112.0, 15.0)
		_ground_shadow_blob(img, 116.0, 321.0, 36.0, 4.0)
	else:
		var straw := Color(th[0])
		var straw_d := Color(th[1])
		var straw_h := Color(th[2])
		_bld_roof_double(img, 126, 2.0, 230.0, 32, 14.0, 218.0, 6, 8.0, 224.0, straw, straw_d, straw_h, 0, 74)
		# dormer window, tie cords and smoke vent
		_bld_dormer(img, 116, 78, 34, 22, wd_m, straw, straw_d, Color("#e8b04a"), wd_d)
		for sy in [54, 98, 114]:
			var t: float = float(sy - 32) / 94.0
			_ik_rect(img, int(lerpf(14.0, 2.0, t)) + 3, sy, int(lerpf(204.0, 228.0, t)) - 6, 2, wd_d)
		_bld_post(img, 178, 8, 30, 8, wd_m, wd_d, wd_h)
		_oval(img, 182.0, 8.0, 7.0, 3.0, Color("#150c08"))
		# crossed ridge horns at both ends
		for sx in ([14, 218] if horns != 1 else []):
			var hl: float = 10.0 if horns == 0 else 14.0
			_tapered_limb(img, Vector2(float(sx), 36.0), Vector2(float(sx) - hl, 36.0 - hl * 1.6), 1.8, 0.8, wd_m, wd_d, wd_h)
			_tapered_limb(img, Vector2(float(sx), 36.0), Vector2(float(sx) + hl, 36.0 - hl * 1.6), 1.8, 0.8, wd_m, wd_d, wd_h)
		# left and right roof edge boards
		_ik_rect(img, 2, 118, 4, 8, wd_d)
		_ik_rect(img, 226, 118, 4, 8, wd_d)
		_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ==============================================================================
# VILLAGE GRANARY (224x272)
# ==============================================================================
## Draws the village granary; [param layer] 0 = base, 1 = roof.
func _make_village_granary(layer: int = 0) -> ImageTexture:
	var k := _make_canvas(224, 272)
	var img: Image = k["img"]
	var st: Dictionary = BUILDING_PLAN["village_granary"]["stair"]
	var oy: int = 80
	var wd_m := Color("#8c552b")
	var wd_d := Color("#4a2912")
	var wd_h := Color("#b57643")
	if layer == 0:
		_ik_rect(img, 30, oy + 134, 164, 20, Color("#1d1109"))
		_ik_rect(img, 30, oy + 134, 164, 4, Color("#120a05"))
		for ptx in [32, 78, 134, 180]:
			_bld_post(img, ptx, oy + 130, oy + 152, 9, wd_m, wd_d, wd_h)
			_oval(img, float(ptx) + 4.5, float(oy + 152), 8.0, 3.2, Color("#59616b"))
			_oval(img, float(ptx) + 4.5, float(oy + 130), 8.0, 2.4, Color("#aab0b8"))
		_bld_planks(img, 26, oy + 124, 172, 8, false, 111)
		_ik_rect(img, 26, oy + 131, 172, 2, wd_d)
		_bld_planks(img, 26, oy + 84, 172, 40, false, 112)
		_bld_dark(img, 26, oy + 84, 172, 6, 0.22)
		_bld_planks(img, 34, oy + 22, 156, 62, false, 113)
		_ik_rect(img, 34, oy + 80, 156, 4, wd_d)
		_bld_post(img, 30, oy + 18, oy + 88, 8, wd_m, wd_d, wd_h)
		_bld_post(img, 186, oy + 18, oy + 88, 8, wd_m, wd_d, wd_h)
		for vx in range(56, 70, 3):
			_ik_rect(img, vx, oy + 34, 2, 12, Color("#150c08"))
		for vx in range(150, 164, 3):
			_ik_rect(img, vx, oy + 34, 2, 12, Color("#150c08"))
		_ik_rect(img, 94, oy + 40, 36, 44, wd_d)
		_bld_planks(img, 97, oy + 44, 14, 40, true, 114)
		_bld_planks(img, 113, oy + 44, 14, 40, true, 115)
		_ik_rect(img, 97, oy + 58, 30, 3, Color("#3f4650"))
		_ik_rect(img, 97, oy + 72, 30, 3, Color("#3f4650"))
		_ik_rect(img, 110, oy + 44, 4, 40, wd_d)
		for sk in [Vector2(46, 100), Vector2(56, 106), Vector2(168, 100)]:
			_oval(img, sk.x, sk.y + float(oy), 7.0, 6.0, Color("#9a7b4f"))
			_oval(img, sk.x - 1.5, sk.y + float(oy) - 1.5, 5.0, 4.0, Color("#d6b97b"))
			_ik_rect(img, int(sk.x) - 2, oy + int(sk.y) - 8, 4, 2, Color("#6b5232"))
		_oval(img, 180.0, float(oy + 106), 8.0, 8.0, Color("#6e3a1e"))
		_oval(img, 179.0, float(oy + 105), 6.5, 6.5, Color("#a05a2c"))
		_ik_rect(img, 175, oy + 94, 9, 4, Color("#a05a2c"))
		_bld_fence(img, 26, 92, oy + 124, 10, wd_m, wd_h)
		_bld_fence(img, 132, 198, oy + 124, 10, wd_m, wd_h)
		_ik_rect(img, 26, oy + 92, 3, 32, wd_m)
		_ik_rect(img, 195, oy + 92, 3, 32, wd_m)
		_bld_stairs(img, 112, 264, int(st["half_w"]), float(st["run"]), float(st["rise"]), 5, Color("#c0894f"), Color("#7a4a26"), Color("#e0b078"), Color("#5a3219"))
		_bld_stair_rail(img, 112, int(st["half_w"]), oy + 124, 262, wd_m, wd_d)
		_apply_selout(img)
		_ground_shadow_blob(img, 112.0, float(oy + 164), 100.0, 12.0)
		_ground_shadow_blob(img, 112.0, 265.0, 32.0, 4.0)
	else:
		var straw := Color("#d6b24a")
		var straw_d := Color("#9a7a22")
		var straw_h := Color("#f2d56e")
		_bld_roof_double(img, 126, 2.0, 222.0, 32, 14.0, 210.0, 6, 8.0, 216.0, straw, straw_d, straw_h, 0, 116)
		_bld_dormer(img, 112, 76, 30, 20, wd_m, straw, straw_d, Color("#e8b04a"), wd_d)
		for sy in [52, 96, 112]:
			var t: float = float(sy - 32) / 94.0
			_ik_rect(img, int(lerpf(14.0, 2.0, t)) + 3, sy, int(lerpf(196.0, 220.0, t)) - 6, 2, wd_d)
		for sx in [14, 210]:
			_tapered_limb(img, Vector2(float(sx), 36.0), Vector2(float(sx) - 9.0, 20.0), 1.7, 0.8, wd_m, wd_d, wd_h)
			_tapered_limb(img, Vector2(float(sx), 36.0), Vector2(float(sx) + 9.0, 20.0), 1.7, 0.8, wd_m, wd_d, wd_h)
		_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ==============================================================================
# JOGLO HOUSE (272x318): pendopo plus a long inner house to the back, tiered roof
# ==============================================================================
## Draws the joglo house; [param layer] 0 = base, 1 = roof.
func _make_joglo_house(layer: int = 0) -> ImageTexture:
	var k := _make_canvas(272, 318)
	var img: Image = k["img"]
	var st: Dictionary = BUILDING_PLAN["joglo_house"]["stair"]
	var oy: int = 126
	# this lot's look (all option 0 for the base look): roof, pillars, trim, wall wood, floor
	var rf: Array = [["#b4532a", "#7a2f16", "#d9774a"], ["#6a5040", "#3e2c22", "#8e7262"],
		["#3e3834", "#201c1a", "#5e5650"], ["#b8873a", "#7a5420", "#d9a85a"]][_hmain(4)]
	var pl: Array = [["#7c2d12", "#3a0f05", "#b4532a"], ["#2d5a3a", "#12301e", "#4a8a5a"],
		["#8c552b", "#4a2912", "#b57643"], ["#2a2622", "#100e0c", "#4a443e"]][_hsecond(4)]
	var fl: Array = [["#b3a894", "#968c79", "#c9bfa9", "#8c826f"], ["#b0705a", "#8e5444", "#c88a72", "#7a4a3c"],
		["#8a8a86", "#6e6e6a", "#a2a29c", "#5e5e5a"]][_hpick(6, 3)]
	var red := Color(pl[0])
	var red_d := Color(pl[1])
	var red_h := Color(pl[2])
	var gold := Color("#e0a63a") if _hpick(4, 3) != 2 else red_h
	if _hv >= 0 and _hpick(5, 2) == 1:
		_plank_cols = [Color("#5e3a22"), Color("#2c1a0c"), Color("#84573a"), Color("#4a2c18")]
	if layer == 0:
		# pendopo floor
		_ik_rect(img, 22, oy + 66, 228, 60, Color(fl[0]))
		for gx in range(22, 250, 14):
			_ik_rect(img, gx, oy + 66, 1, 60, Color(fl[1]))
		for gy in range(oy + 66, oy + 126, 12):
			_ik_rect(img, 22, gy, 228, 1, Color(fl[1]))
		for i in range(70):
			var nx: int = 22 + int(_hash2d(i, 1, 85) * 226.0)
			var ny: int = oy + 66 + int(_hash2d(i, 2, 85) * 58.0)
			_set_px(img, nx, ny, Color(fl[2]) if i % 2 == 0 else Color(fl[3]))
		_bld_dark(img, 22, oy + 66, 228, 7, 0.22)
		# carved inner-house wall (visible when the roof fades)
		_bld_planks(img, 56, oy + 8, 160, 58, true, 81)
		_ik_rect(img, 56, oy + 8, 160, 3, gold)
		_ik_rect(img, 56, oy + 63, 160, 3, gold)
		_ik_rect(img, 120, oy + 14, 32, 52, red_d)
		_ik_rect(img, 123, oy + 17, 26, 49, Color("#120806"))
		_ik_rect(img, 123, oy + 17, 13, 49, Color("#5c2e12"))
		_ik_rect(img, 136, oy + 17, 13, 49, Color("#6e381a"))
		_bld_window(img, 68, oy + 24, 18, 14, Color("#e8b04a"), red_d)
		_bld_window(img, 186, oy + 24, 18, 14, Color("#e8b04a"), red_d)
		for cxx in [72, 200]:
			_bld_post(img, cxx, oy + 14, oy + 80, 8, red, red_d, red_h)
			_ik_rect(img, cxx - 1, oy + 36, 10, 2, gold)
			_ik_rect(img, cxx - 1, oy + 76, 10, 2, gold)
		_ik_rect(img, 94, oy + 58, 2, 20, red_d)
		_ik_rect(img, 116, oy + 58, 2, 20, red_d)
		_ik_rect(img, 94, oy + 58, 24, 2, red_d)
		_oval(img, 106.0, float(oy + 70), 7.0, 7.0, Color("#7a5520"))
		_oval(img, 106.0, float(oy + 70), 5.6, 5.6, Color("#c08a3e"))
		_oval(img, 105.0, float(oy + 69), 2.2, 2.2, Color("#ffd98a"))
		_ik_rect(img, 135, oy + 40, 1, 18, red_d)
		_oval(img, 135.5, float(oy + 62), 3.2, 4.4, Color("#ffcf5a"))
		# stone moat
		_bld_bricks(img, 22, oy + 126, 228, 18, 82, Color("#8f9399"))
		_ik_rect(img, 22, oy + 126, 228, 2, Color("#c3c7cc"))
		_ik_rect(img, 22, oy + 142, 228, 2, Color("#4a4f55"))
		# front corner posts holding up the roof edge (outside the chief's path)
		for cxx in [20, 243]:
			_bld_post(img, cxx, 176, oy + 130, 9, red, red_d, red_h)
			_ik_rect(img, cxx - 1, 176, 11, 2, gold)
			_ik_rect(img, cxx - 1, 228, 11, 2, gold)
			_oval(img, float(cxx) + 4.5, float(oy + 130), 8.0, 3.0, Color("#59616b"))
		_bld_stairs(img, 136, 310, int(st["half_w"]), float(st["run"]), float(st["rise"]), 4, Color("#aab0b8"), Color("#6b727b"), Color("#d3d8de"), Color("#4a4f55"))
		for lx in [96, 176]:
			_oval(img, float(lx), 284.0, 5.0, 8.0, Color("#6b727b"))
			_oval(img, float(lx) - 1.0, 282.0, 3.5, 5.0, Color("#aab0b8"))
		_apply_selout(img)
		_ground_shadow_blob(img, 136.0, 276.0, 128.0, 12.0)
		_ground_shadow_blob(img, 136.0, 311.0, 44.0, 4.0)
	else:
		var tile := Color(rf[0])
		var dark := Color(rf[1])
		var light := Color(rf[2])
		# penanggap (lower roof): front slope plus a very long back slope
		_bld_roof_double(img, 176, 4.0, 268.0, 66, 40.0, 232.0, 4, 30.0, 242.0, tile, dark, light, 1, 83)
		# brunjung (upper roof)
		_bld_roof_double(img, 82, 66.0, 206.0, 30, 92.0, 180.0, 20, 84.0, 188.0, tile.lightened(0.06), dark, light, 1, 84)
		_ik_rect(img, 92, 27, 88, 4, gold)
		_oval(img, 136.0, 24.0, 4.5, 4.5, gold)
		_ik_rect(img, 4, 174, 264, 2, gold)
		_ik_rect(img, 66, 80, 140, 2, gold)
		_ik_rect(img, 40, 64, 192, 2, gold)
		_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ==============================================================================
# NOBLE HOUSE (248x308)
# ==============================================================================
## Draws the noble house; [param layer] 0 = base, 1 = roof.
func _make_noble_house(layer: int = 0) -> ImageTexture:
	var k := _make_canvas(248, 308)
	var img: Image = k["img"]
	var st: Dictionary = BUILDING_PLAN["noble_house"]["stair"]
	var oy: int = 92
	var wd_m := Color("#6e3f20")
	var wd_d := Color("#2a160a")
	var wd_h := Color("#9a6a3c")
	var gold := Color("#e0a63a")
	if layer == 0:
		_ik_rect(img, 24, oy + 102, 200, 48, Color("#a39b8f"))
		for gx in range(24, 224, 16):
			_ik_rect(img, gx, oy + 102, 1, 48, Color("#857d71"))
		for gy in range(oy + 102, oy + 150, 12):
			_ik_rect(img, 24, gy, 200, 1, Color("#857d71"))
		_bld_dark(img, 24, oy + 102, 200, 7, 0.22)
		_bld_bricks(img, 24, oy + 150, 200, 22, 92, Color("#7b8591"))
		_ik_rect(img, 24, oy + 150, 200, 2, Color("#b3bcc6"))
		_ik_rect(img, 24, oy + 170, 200, 2, Color("#454e59"))
		_bld_bricks(img, 34, oy + 72, 180, 30, 93, Color("#7b8591"))
		_bld_planks(img, 34, oy + 42, 180, 30, true, 94)
		_ik_rect(img, 34, oy + 72, 180, 3, wd_d)
		_ik_rect(img, 34, oy + 42, 180, 3, gold)
		for px_x in [34, 98, 148, 206]:
			_bld_post(img, px_x, oy + 40, oy + 102, 8, wd_m, wd_d, wd_h)
		_poly(img, [Vector2(98, oy + 102), Vector2(98, oy + 74), Vector2(104, oy + 62), Vector2(144, oy + 62), Vector2(150, oy + 74), Vector2(150, oy + 102)], wd_d)
		_bld_planks(img, 101, oy + 66, 22, 36, true, 95)
		_bld_planks(img, 125, oy + 66, 22, 36, true, 96)
		_ik_rect(img, 123, oy + 66, 2, 36, wd_d)
		for sy in [72, 82, 92]:
			_ik_rect(img, 101, oy + sy, 46, 2, Color("#3f4650"))
		for i in range(6):
			_ik_pts(img, [Vector2(104 + i * 8, oy + 77), Vector2(104 + i * 8, oy + 87)], Color("#aab0b8"))
		_oval(img, 119.0, float(oy + 90), 2.0, 2.0, gold)
		_oval(img, 129.0, float(oy + 90), 2.0, 2.0, gold)
		_bld_window(img, 56, oy + 58, 22, 18, Color("#e8b04a"), wd_d)
		_bld_window(img, 170, oy + 58, 22, 18, Color("#e8b04a"), wd_d)
		_poly(img, [Vector2(40, oy + 46), Vector2(52, oy + 46), Vector2(52, oy + 82), Vector2(46, oy + 76), Vector2(40, oy + 82)], Color("#991b1b"))
		_poly(img, [Vector2(196, oy + 46), Vector2(208, oy + 46), Vector2(208, oy + 82), Vector2(202, oy + 76), Vector2(196, oy + 82)], Color("#991b1b"))
		_ik_rect(img, 42, oy + 50, 8, 2, gold)
		_ik_rect(img, 198, oy + 50, 8, 2, gold)
		for tx in [86, 160]:
			_ik_rect(img, tx, oy + 76, 3, 24, wd_m)
			_oval(img, float(tx) + 1.5, float(oy + 72), 3.2, 4.6, Color("#ea580c"))
			_oval(img, float(tx) + 1.5, float(oy + 73), 1.8, 2.6, Color("#fde047"))
		for cxx in [24, 215]:
			_bld_post(img, cxx, 158, oy + 150, 9, wd_m, wd_d, wd_h)
			_ik_rect(img, cxx - 1, 158, 11, 2, gold)
			_oval(img, float(cxx) + 4.5, float(oy + 150), 8.0, 3.0, Color("#59616b"))
		_bld_stairs(img, 124, 300, int(st["half_w"]), float(st["run"]), float(st["rise"]), 5, Color("#a9b2bd"), Color("#6b727b"), Color("#d3d8de"), Color("#454e59"))
		for bx in [90, 158]:
			_oval(img, float(bx), 282.0, 7.0, 10.0, Color("#6b727b"))
			_oval(img, float(bx) - 1.0, 279.0, 5.0, 6.0, Color("#aab0b8"))
		_apply_selout(img)
		_ground_shadow_blob(img, 124.0, float(oy + 176), 116.0, 12.0)
		_ground_shadow_blob(img, 124.0, 301.0, 40.0, 4.0)
	else:
		_bld_roof_double(img, 158, 6.0, 242.0, 49, 52.0, 196.0, 16, 40.0, 208.0, Color("#4a3a34"), Color("#2a1f1a"), Color("#6e5a50"), 1, 94)
		_bld_dormer(img, 124, 104, 34, 24, wd_m, Color("#4a3a34"), Color("#2a1f1a"), Color("#e8b04a"), wd_d)
		_ik_rect(img, 6, 156, 236, 2, gold)
		_ik_rect(img, 52, 47, 144, 2, gold)
		_tapered_limb(img, Vector2(124.0, 52.0), Vector2(112.0, 38.0), 1.6, 0.5, Color("#e8dcc0"), Color("#9a8c70"), Color("#fbf5e4"))
		_tapered_limb(img, Vector2(124.0, 52.0), Vector2(136.0, 38.0), 1.6, 0.5, Color("#e8dcc0"), Color("#9a8c70"), Color("#fbf5e4"))
		_bld_bricks(img, 164, 6, 14, 28, 97, Color("#6c7682"))
		_ik_rect(img, 162, 4, 18, 3, Color("#454e59"))
		_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ==============================================================================
# VILLAGE FORT (304x256): wall with barracks behind it, stairs to the rampart walk
# ==============================================================================
## Draws the village fort; [param layer] 0 = base, 1 = roof.
func _make_village_fort(layer: int = 0) -> ImageTexture:
	var k := _make_canvas(304, 256)
	var img: Image = k["img"]
	var st: Dictionary = BUILDING_PLAN["village_fort"]["stair"]
	var oy: int = 40
	var stone := Color("#6f7882")
	if layer == 0:
		# thatch-roofed barracks behind the wall (adds depth)
		for bx in [50, 156]:
			var x0: float = float(bx)
			_bld_roof_double(img, 96, x0, x0 + 98.0, 62, x0 + 10.0, x0 + 88.0, 44, x0 + 6.0, x0 + 92.0, Color("#b07a3a"), Color("#7d5226"), Color("#d49a56"), 0, 121 + bx)
		_bld_bricks(img, 78, 16, 14, 34, 122, Color("#6c7682"))
		_ik_rect(img, 76, 13, 18, 3, Color("#454e59"))
		# rampart walk
		_ik_rect(img, 42, oy + 64, 220, 40, Color("#8a929c"))
		for gx in range(42, 262, 14):
			_ik_rect(img, gx, oy + 64, 1, 40, Color("#6c747e"))
		for gy in range(oy + 64, oy + 104, 10):
			_ik_rect(img, 42, gy, 220, 1, Color("#6c747e"))
		_bld_dark(img, 42, oy + 64, 220, 6, 0.22)
		for mx in range(42, 262, 20):
			_bld_bricks(img, mx, oy + 48, 12, 16, 102 + mx, Color("#86909b"))
		_bld_bricks(img, 42, oy + 62, 220, 4, 103, Color("#6f7882"))
		# wall face and low front parapet
		_bld_bricks(img, 42, oy + 104, 220, 56, 101, stone)
		_ik_rect(img, 42, oy + 94, 220, 10, Color("#7b8591"))
		_ik_rect(img, 42, oy + 94, 220, 2, Color("#b3bcc6"))
		_ik_rect(img, 42, oy + 152, 220, 8, Color("#454e59"))
		# gate
		_poly(img, [Vector2(132, oy + 160), Vector2(132, oy + 128), Vector2(142, oy + 118), Vector2(162, oy + 118), Vector2(172, oy + 128), Vector2(172, oy + 160)], Color("#0b0705"))
		_bld_planks(img, 134, oy + 128, 16, 32, true, 105)
		_bld_planks(img, 154, oy + 128, 16, 32, true, 106)
		for gy in [134, 148]:
			_ik_rect(img, 134, oy + gy, 36, 2, Color("#3f4650"))
		_ik_rect(img, 150, oy + 124, 4, 36, Color("#2a1f12"))
		for tx in [124, 176]:
			_ik_rect(img, tx, oy + 122, 3, 24, Color("#6b4423"))
			_oval(img, float(tx) + 1.5, float(oy + 119), 3.2, 4.6, Color("#ea580c"))
			_oval(img, float(tx) + 1.5, float(oy + 120), 1.8, 2.6, Color("#fde047"))
		_poly(img, [Vector2(200, oy + 108), Vector2(214, oy + 108), Vector2(214, oy + 148), Vector2(207, oy + 141), Vector2(200, oy + 148)], Color("#991b1b"))
		_ik_rect(img, 203, oy + 114, 8, 2, Color("#e0a63a"))
		# tower
		for tx in [2, 260]:
			_bld_bricks(img, tx, oy + 40, 42, 120, 110 + tx, Color("#79838e"))
			for mx in range(tx, tx + 42, 12):
				_bld_bricks(img, mx, oy + 30, 8, 11, 111 + mx, Color("#86909b"))
			for sy in [60, 96, 130]:
				_ik_rect(img, tx + 18, oy + sy, 6, 14, Color("#150c08"))
			_ik_rect(img, tx, oy + 150, 42, 10, Color("#454e59"))
		var sx: int = 152 + int(float(st["x"]))
		_bld_stairs(img, sx, 248, int(st["half_w"]), float(st["run"]), float(st["rise"]), 10, Color("#9aa3ad"), Color("#5f6872"), Color("#c3ccd6"), Color("#454e59"))
		_apply_selout(img)
		_ground_shadow_blob(img, 152.0, float(oy + 166), 150.0, 12.0)
		_ground_shadow_blob(img, float(sx), 249.0, 28.0, 4.0)
	else:
		# pyramid tower roof: front slope plus back slope
		for tx2 in [23, 281]:
			var c: float = float(tx2)
			_bld_roof_double(img, 76, c - 25.0, c + 25.0, 40, c - 4.0, c + 4.0, 28, c - 9.0, c + 9.0, Color("#9b2c2c"), Color("#5b1010"), Color("#c24d4d"), 1, 120 + tx2)
			_ik_rect(img, tx2 - 1, 8, 2, 22, Color("#d5dde8"))
		_poly(img, [Vector2(24, 8), Vector2(38, 12), Vector2(24, 17)], Color("#c23a2b"))
		_poly(img, [Vector2(282, 8), Vector2(296, 12), Vector2(282, 17)], Color("#c23a2b"))
		_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ==============================================================================
# BRONZE WORKSHOP (136x144): open workshop with a two-slope roof
# ==============================================================================
## Draws the bronze workshop (sprite "bronze_workshop", 136x144).
func _make_bronze_workshop() -> ImageTexture:
	var k := _make_canvas(136, 144)
	var img: Image = k["img"]
	var oy: int = 32
	var wd_m := Color("#7a4a26")
	var wd_d := Color("#3f2310")
	var wd_h := Color("#a8693a")
	var clay := Color("#a0613a")
	_bld_planks(img, 18, oy + 44, 100, 54, true, 41)
	_bld_dark(img, 18, oy + 44, 100, 54, 0.4)
	_ik_rect(img, 10, oy + 96, 116, 8, Color("#5a4a3a"))
	_ik_rect(img, 10, oy + 96, 116, 1, Color("#7a6850"))
	_bld_post(img, 10, oy + 40, oy + 104, 8, wd_m, wd_d, wd_h)
	_bld_post(img, 118, oy + 40, oy + 104, 8, wd_m, wd_d, wd_h)
	for i in range(4):
		_ik_rect(img, 26 + i * 10, oy + 50, 1, 8, wd_d)
	_ik_rect(img, 24, oy + 56, 4, 14, Color("#8b96a3"))
	_ik_rect(img, 34, oy + 56, 3, 16, Color("#8b96a3"))
	_oval(img, 46.0, float(oy + 62), 3.0, 5.0, Color("#c47a2c"))
	# clay furnace
	_ik_rect(img, 76, oy + 68, 36, 30, clay)
	_ik_rect(img, 76, oy + 68, 6, 30, clay.lightened(0.15))
	_ik_rect(img, 106, oy + 68, 6, 30, clay.darkened(0.25))
	_oval(img, 94.0, float(oy + 68), 19.0, 13.0, clay.lightened(0.05))
	_oval(img, 90.0, float(oy + 64), 9.0, 5.0, clay.lightened(0.22))
	_poly(img, [Vector2(84, oy + 98), Vector2(84, oy + 86), Vector2(94, oy + 78), Vector2(104, oy + 86), Vector2(104, oy + 98)], Color("#1a0a05"))
	_oval(img, 94.0, float(oy + 92), 6.5, 5.5, Color("#dc2626"))
	_oval(img, 94.0, float(oy + 93), 4.5, 3.8, Color("#f97316"))
	_oval(img, 94.0, float(oy + 94), 2.4, 2.0, Color("#fde047"))
	# anvil and hammer
	_poly(img, [Vector2(30, oy + 88), Vector2(56, oy + 88), Vector2(52, oy + 94), Vector2(48, oy + 94), Vector2(48, oy + 100), Vector2(38, oy + 100), Vector2(38, oy + 94), Vector2(34, oy + 94)], Color("#59616b"))
	_ik_rect(img, 30, oy + 88, 26, 2, Color("#aab0b8"))
	_tapered_limb(img, Vector2(44.0, float(oy + 84)), Vector2(54.0, float(oy + 76)), 1.0, 1.0, wd_m, wd_d, wd_h)
	_ik_rect(img, 50, oy + 72, 8, 5, Color("#8b96a3"))
	_oval(img, 40.0, float(oy + 86), 2.6, 1.4, Color("#c47a2c"))
	# bellows, mould table, water barrel
	_oval(img, 66.0, float(oy + 90), 6.0, 8.0, Color("#6b4423"))
	_oval(img, 65.0, float(oy + 88), 3.6, 4.6, Color("#8c5a36"))
	_ik_rect(img, 70, oy + 92, 8, 2, Color("#4b525b"))
	_ik_rect(img, 14, oy + 78, 20, 3, wd_h)
	_ik_rect(img, 15, oy + 81, 3, 15, wd_d)
	_ik_rect(img, 30, oy + 81, 3, 15, wd_d)
	for i in range(2):
		_poly(img, [Vector2(16 + i * 8, oy + 76), Vector2(22 + i * 8, oy + 76), Vector2(23 + i * 8, oy + 78), Vector2(15 + i * 8, oy + 78)], Color("#d47e35"))
	_ik_rect(img, 106, oy + 80, 12, 18, Color("#59391b"))
	_oval(img, 112.0, float(oy + 80), 6.0, 2.4, Color("#2a7fa3"))
	for by in [84, 92]:
		_ik_rect(img, 106, oy + by, 12, 2, Color("#3a3f46"))
	# two-slope hide roof, chimney piercing the back slope
	_bld_roof_double(img, 78, 2.0, 134.0, 46, 22.0, 114.0, 28, 16.0, 120.0, Color("#6b4a3a"), Color("#3f2a20"), Color("#8c6652"), 0, 43)
	_bld_bricks(img, 98, 12, 10, 48, 44, clay.darkened(0.1))
	_ik_rect(img, 96, 9, 14, 3, clay.darkened(0.3))
	_apply_selout(img)
	_ground_shadow_blob(img, 68.0, float(oy + 104), 62.0, 4.5)
	_oval(img, 94.0, float(oy + 98), 28.0, 7.0, Color(0.95, 0.42, 0.08, 0.14))
	_oval(img, 103.0, 4.0, 5.0, 3.0, Color(0.7, 0.7, 0.72, 0.45))
	return ImageTexture.create_from_image(img)

# ==============================================================================
# OBSIDIAN WORKSHOP (128x140): obsidian hut with a two-slope hide roof
# ==============================================================================
## Draws the obsidian workshop (sprite "obsidian_workshop", 128x140).
func _make_obsidian_workshop() -> ImageTexture:
	var k := _make_canvas(128, 140)
	var img: Image = k["img"]
	var oy: int = 32
	var bone := Color("#e8dcc0")
	var bone_d := Color("#9a8c70")
	_bld_bricks(img, 14, oy + 48, 100, 50, 51, Color("#2a2540"))
	_bld_dark(img, 14, oy + 48, 100, 50, 0.1)
	for i in range(30):
		var bx: int = 16 + int(_hash2d(i, 1, 52) * 96.0)
		var by: int = oy + 50 + int(_hash2d(i, 2, 52) * 46.0)
		_set_px(img, bx, by, Color("#8a8ae6"))
	_ik_rect(img, 14, oy + 96, 100, 6, Color("#15121e"))
	for tx in [8, 116]:
		_ik_rect(img, tx, oy + 34, 5, 66, bone)
		_ik_rect(img, tx + 3, oy + 34, 2, 66, bone_d)
		_oval(img, float(tx) + 2.5, float(oy + 34), 4.0, 3.0, bone)
	_poly(img, [Vector2(48, oy + 98), Vector2(48, oy + 74), Vector2(56, oy + 64), Vector2(72, oy + 64), Vector2(80, oy + 74), Vector2(80, oy + 98)], Color("#05040a"))
	_oval(img, 64.0, float(oy + 90), 9.0, 7.0, Color("#4b3fb0"))
	_oval(img, 64.0, float(oy + 91), 6.0, 5.0, Color("#6d5bd0"))
	_oval(img, 64.0, float(oy + 92), 3.0, 3.0, Color("#c4b5fd"))
	for i in range(4):
		_tapered_limb(img, Vector2(58.0 + float(i) * 4.0, float(oy + 90)), Vector2(56.0 + float(i) * 5.0, float(oy + 70 - (i % 2) * 4)), 1.4, 0.4, Color("#6d5bd0"), Color("#4b3fb0"), Color("#c4b5fd"))
	_ik_rect(img, 86, oy + 80, 26, 4, Color("#7a4a26"))
	_ik_rect(img, 88, oy + 84, 3, 14, Color("#3f2310"))
	_ik_rect(img, 108, oy + 84, 3, 14, Color("#3f2310"))
	for i in range(6):
		var sx: float = 90.0 + float(i) * 3.6
		_poly(img, [Vector2(sx, oy + 79), Vector2(sx + 2.6, float(oy + 74 - (i % 3) * 2)), Vector2(sx + 3.6, oy + 79)], Color("#14121c"))
		_set_px(img, int(sx) + 1, oy + 77, Color("#8f8fe8"))
	for i in range(5):
		var ox: float = 18.0 + float(i) * 7.0
		_poly(img, [Vector2(ox, oy + 98), Vector2(ox + 3.0, float(oy + 88 - (i % 2) * 3)), Vector2(ox + 7.0, oy + 98)], Color("#1c1a28"))
		_set_px(img, int(ox) + 3, oy + 91, Color("#8f8fe8"))
	for i in range(3):
		_tapered_limb(img, Vector2(30.0 + float(i) * 4.0, float(oy + 98)), Vector2(26.0 + float(i) * 6.0, float(oy + 52)), 0.8, 0.6, Color("#7a4a26"), Color("#3f2310"), Color("#a8693a"))
		_poly(img, [Vector2(25.0 + float(i) * 6.0, oy + 54), Vector2(26.0 + float(i) * 6.0, oy + 46), Vector2(28.0 + float(i) * 6.0, oy + 54)], Color("#1c1a28"))
	# two-slope animal-hide roof
	_bld_roof_double(img, 84, 2.0, 126.0, 50, 20.0, 108.0, 32, 14.0, 114.0, Color("#6b4a3a"), Color("#3f2a20"), Color("#8c6652"), 0, 53)
	_oval(img, 64.0, 22.0, 3.0, 4.0, Color("#0e0c16"))
	_ik_rect(img, 63, 20, 1, 4, Color("#8a8ae6"))
	_apply_selout(img)
	_ground_shadow_blob(img, 64.0, float(oy + 100), 60.0, 4.5)
	_oval(img, 64.0, float(oy + 98), 24.0, 6.0, Color(0.42, 0.36, 0.82, 0.16))
	return ImageTexture.create_from_image(img)
