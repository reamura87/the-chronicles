class_name CityDistrictArt
extends RefCounted
## Pixel art of the city districts (CityPlan.DISTRICT_IDS): shop, cafe, office, apartment
## block, factory, warehouse, school, park and railway station. Each stands on a town-house
## lot (CityArt.FOOT, 224 x 154 world px, as deep as the later eras' houses) and comes in
## three styles by era (style_of): the industrial age (brick, cast iron, gas light), the
## mid-century (render, concrete, steel windows) and today (glass, metal cladding, signs).
## Painted with CityArt's helpers and ramps, lit from the upper left, shadows east.
##
## Runs as: static helper class, never instanced.
## Uses: CityArt (canvas, helpers, ramps).
## Used by: CityArt.build_image (ids in CityPlan.DISTRICT_IDS), Building.gd (style_of for
##          the look it asks for).
## Add here: a new district building (its id in CityPlan.DISTRICT_IDS and CityArt FOOT/SHAPE),
##           a new style.
## Not here: where they stand -> CityPlan / VillageDiplomacyManager.gd; houses -> CityArt.gd.


## Looks per style; a building's variant is look + LOOKS * style.
const LOOKS: int = 4
## Fascia and sign colours of shops and cafes.
const SIGN: Array = [
	[Color("#3d0f18"), Color("#6f1a2b"), Color("#a32a32"), Color("#cf4a3c"), Color("#ec7b56")],
	[Color("#0f2a24"), Color("#1c4c35"), Color("#2c6e40"), Color("#4a9450"), Color("#7dbd68")],
	[Color("#121d45"), Color("#1c3472"), Color("#2a55a2"), Color("#4380c8"), Color("#79b2e2")],
	[Color("#4a2c12"), Color("#82541a"), Color("#b8851f"), Color("#e0b53a"), Color("#f7e07a")],
]


## The style of the city buildings in era [param era]: 0 industrial (up to the Industrial
## age), 1 mid-century (Imperial and Modern), 2 today (Contemporary).
static func style_of(era: int) -> int:
	return 0 if era <= 8 else (1 if era <= 10 else 2)


## The image of district building [param id] as [param variant] (look + LOOKS * style).
static func build(id: String, variant: int) -> Image:
	var style: int = clampi(variant / LOOKS, 0, 2)
	var look: int = posmod(variant, LOOKS)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s#%d" % [id, variant])
	var img := CityArt._canvas(232, 340)
	match id:
		"shop": _shop(img, style, look, rng, false)
		"cafe": _shop(img, style, look, rng, true)
		"office": _office(img, style, look, rng)
		"apartment": _apartment(img, style, look, rng)
		"factory": _factory(img, style, look, rng)
		"warehouse": _warehouse(img, style, look, rng)
		"school": _school(img, style, look, rng)
		"park": _park(img, style, look, rng)
		"station": _station(img, style, look, rng)
	CityArt._outline(img)
	return img


# ------------------------------------------------------------------ shared parts

## The ground line of a canvas.
static func _g(img: Image) -> int:
	return img.get_height() - CityArt.GROUND_PAD * CityArt.ART


## A block's body from [param x0] to [param x1], [param floors] storeys of [param fh] on
## ground line [param g]: its shadow east and on the ground, the wall in [param wall]
## (brick coursed, render or stone), the flat roof seen from above [param depth] back.
## Returns the top of the wall.
static func _body(img: Image, x0: int, x1: int, g: int, floors: int, fh: int, wall: Array[Color], kind: int, depth: int, seed: int) -> int:
	var top: int = g - floors * fh - 10
	CityArt._cast_shadow(img, x1 - 6, g, 34, depth + floors * fh / 2)
	CityArt._ground_shadow(img, (x0 + x1) / 2 + 8, g + 2, (x1 - x0) / 2 + 12, 12)
	match kind:
		0: CityArt._ashlar(img, x0, top, x1 - x0, g - top, wall, 14, 7, 0.56, seed)
		1: CityArt._plaster(img, x0, top, x1 - x0, g - top, wall, seed)
		_: CityArt._ashlar(img, x0, top, x1 - x0, g - top, wall, 40, 16, 0.62, seed)
	return top


## Finishes a body: wall light, a cornice or coping at [param top], the flat roof behind.
static func _finish(img: Image, x0: int, x1: int, g: int, top: int, depth: int, wall: Array[Color], seed: int) -> void:
	CityArt._wall_light(img, x0, top, x1 - x0, g - top)
	CityArt._flat_roof(img, x0 - 6, x1 + 6, top + 4, depth, wall, CityArt.ROOF_FLAT, seed)


## A row of windows at [param y] of height [param h] across [param x0]..[param x1], about
## [param pitch] apart: [param kind] 0 sash windows with stone heads, 1 steel strip windows,
## 2 tall glass.
static func _window_row(img: Image, x0: int, x1: int, y: int, h: int, pitch: int, kind: int, frame: Array[Color]) -> void:
	var n: int = maxi(1, (x1 - x0) / pitch)
	var step: float = float(x1 - x0) / float(n)
	for i in n:
		var cx: int = x0 + int(step * (float(i) + 0.5))
		match kind:
			0:
				CityArt._rect_shaded(img, cx - 17, y - 8, 34, 7, CityArt.STONE, 0.78, 0.02)
				CityArt._window(img, cx - 13, y, 26, h, false, CityArt.WOOD)
				CityArt._rect(img, cx - 13, y + h / 2, 26, 3, Color("#e8e2d2"))
			1:
				CityArt._glass_band(img, cx - int(step * 0.42), y, int(step * 0.84), h, frame, 14)
			_:
				CityArt._glass_band(img, cx - int(step * 0.47), y, int(step * 0.94), h, frame, 26)


## A sign board at ([param x], [param y]) [param w] x [param h] in [param col]: a lit
## border, and pale marks that read as lettering from afar.
static func _sign(img: Image, x: int, y: int, w: int, h: int, col: Array, seed: int) -> void:
	var ramp: Array[Color] = []
	for c in col:
		ramp.append(c)
	CityArt._rect_shaded(img, x, y, w, h, ramp, 0.55, 0.02)
	CityArt._rect(img, x, y, w, 2, ramp[4])
	CityArt._rect(img, x, y + h - 2, w, 2, ramp[0])
	var cx: int = x + 8
	var r: float = 0.0
	while cx < x + w - 10:
		r = CityArt._hash(cx * 13 + seed)
		var lw: int = 4 + int(r * 5.0)
		CityArt._rect(img, cx, y + h / 2 - 3, lw, 6, Color("#f6efd8"))
		CityArt._rect(img, cx, y + h / 2 + 3, lw, 1, ramp[1])
		cx += lw + 3 + (6 if r > 0.8 else 0)


## A shop window [param w] x [param h] with goods on shelves behind the glass.
static func _shop_window(img: Image, x: int, y: int, w: int, h: int, frame: Array[Color], goods: int, cloth: Array[Color]) -> void:
	CityArt._glass_band(img, x, y, w, h, frame, w)
	for sh in 2:
		var sy: int = y + h / 3 + sh * h / 3
		CityArt._rect(img, x + 3, sy, w - 6, 2, CityArt.WOOD[2])
		CityArt._shop_wares(img, (goods + sh) % 3, x + 2, sy, w - 4, cloth)


## A door of glass panes in a metal frame, [param w] wide on ground line [param g].
static func _glass_door(img: Image, cx: int, g: int, w: int, h: int, frame: Array[Color]) -> void:
	CityArt._glass_band(img, cx - w / 2, g - h, w, h, frame, w / 2)
	CityArt._rect(img, cx - 2, g - h / 2, 1, 8, frame[4])
	CityArt._rect(img, cx + 1, g - h / 2, 1, 8, frame[4])


## A tree on the street or in a park: a lit canopy of many clumps on a trunk, its shadow.
static func _tree(img: Image, x: int, g: int, r: int, seed: int) -> void:
	for k in 14:
		CityArt._shade_px(img, x + 8 + k, g - 2, 0.3)
		for yy in 6:
			CityArt._shade_px(img, x - r + k * 2, g - 3 + yy / 2, 0.2)
	for y in range(g - r * 2, g):
		for i in 5:
			var t: float = 0.6 - float(i) / 5.0 * 0.45
			CityArt._put(img, x - 2 + i, y, CityArt._ramp(CityArt.WOOD, t, x - 2 + i, y))
	var cy: float = float(g - r * 2 - r / 2)
	for i in 11:
		var a: float = float(i) / 11.0 * TAU + float(seed)
		var px: float = float(x) + cos(a) * float(r) * 0.62
		var py: float = cy + sin(a) * float(r) * 0.5
		CityArt._ball(img, px, py, float(r) * 0.5, float(r) * 0.45, CityArt.LEAF, -0.08 + 0.1 * sin(a + 2.3))
	CityArt._ball(img, float(x - r / 4), cy - float(r) * 0.25, float(r) * 0.55, float(r) * 0.48, CityArt.LEAF, 0.14)


## A bench seen from the front at ([param x], [param g]).
static func _bench(img: Image, x: int, g: int) -> void:
	CityArt._rect_shaded(img, x, g - 12, 36, 4, CityArt.WOOD, 0.62, 0.02)
	CityArt._rect_shaded(img, x, g - 20, 36, 4, CityArt.WOOD, 0.7, 0.02)
	for lx in [x + 3, x + 30]:
		CityArt._rect(img, lx, g - 12, 3, 12, CityArt.IRON[1])
	for k in 36:
		CityArt._shade_px(img, x + k + 3, g + 1, 0.3)


## A small car parked at ([param x], [param g]) seen from the side, in [param body].
static func _parked_car(img: Image, x: int, g: int, body: Array[Color]) -> void:
	for k in 64:
		CityArt._shade_px(img, x + k + 4, g + 1, 0.35)
	CityArt._rect_shaded(img, x, g - 18, 64, 12, body, 0.6, 0.02)
	CityArt._rect(img, x, g - 18, 64, 2, body[4])
	for yy in 12:
		var inset: int = 10 - yy * 10 / 12
		for xx in range(x + 12 + inset, x + 50 - inset / 2):
			CityArt._put(img, xx, g - 30 + yy, CityArt._ramp(body, 0.55, xx, g - 30 + yy))
	CityArt._glass_band(img, x + 18, g - 27, 26, 8, body, 13)
	for wx in [x + 14, x + 50]:
		CityArt._disc(img, float(wx), float(g - 5), 6.0, 6.0, CityArt.IRON, 0.15)
		CityArt._disc(img, float(wx), float(g - 5), 2.5, 2.5, CityArt.IRON, 0.7)


# ------------------------------------------------------------------ shop and cafe

## A shop (or with [param cafe] a cafe with its terrace): two or three storeys over a
## shopfront of big windows under an awning and a sign.
static func _shop(img: Image, style: int, look: int, rng: RandomNumberGenerator, cafe: bool) -> void:
	var w: int = img.get_width()
	var g: int = _g(img)
	var wt: int = 380
	var x0: int = (w - wt) / 2 - 4
	var x1: int = x0 + wt
	var floors: int = 2 + (look % 2) + (1 if style == 1 else 0)
	var fh: int = 76
	var sign_col: Array = SIGN[(look + (2 if cafe else 0)) % SIGN.size()]
	var walls: Array = [[CityArt.BRICK, CityArt.OCHRE, CityArt.BRICK, CityArt.ROSE], [CityArt.LIME, CityArt.OCHRE, CityArt.ROSE, CityArt.PLASTER], [CityArt.LIME, CityArt.GRANITE, CityArt.LIME, CityArt.PLASTER]][style]
	var wall: Array[Color] = walls[look]
	var kind: int = 0 if wall == CityArt.BRICK else 1
	if style == 2:
		kind = 2 if look % 2 == 1 else 1
	var depth: int = 150
	var top: int = _body(img, x0, x1, g, floors, fh, wall, kind, depth, 300 + look)
	# upper floors
	for f in range(1, floors):
		var fy: int = g - f * fh - 4
		if style == 0:
			_window_row(img, x0 + 12, x1 - 12, fy - fh + 22, 42, 76, 0, CityArt.WOOD)
			CityArt._rect_shaded(img, x0, fy - 2, wt, 5, CityArt.STONE, 0.7, 0.02)
		elif style == 1:
			_window_row(img, x0 + 16, x1 - 16, fy - fh + 22, 34, 90, 1, CityArt.IRON)
			if f == 1 and look % 2 == 0:
				CityArt._balcony(img, x0 + 30, fy - 6, 120)
		else:
			_window_row(img, x0 + 10, x1 - 10, fy - fh + 14, fh - 22, 120, 2, CityArt.GRANITE)
	# the shopfront
	var sf_y: int = g - 70
	var frame: Array[Color] = CityArt.WOOD_DARK if style == 0 else (CityArt.IRON if style == 1 else CityArt.GRANITE)
	CityArt._rect_shaded(img, x0 + 6, g - fh + 2, wt - 12, fh - 2, frame, 0.42, 0.02)
	_shop_window(img, x0 + 16, sf_y + 4, 130, 58, frame, look, CityArt.CLOTH_RED)
	_shop_window(img, x1 - 146, sf_y + 4, 130, 58, frame, look + 1, CityArt.CLOTH_BLUE)
	if style == 0:
		CityArt._plank_door(img, (x0 + x1) / 2, g, 40, 66, CityArt.WOOD_DARK)
	else:
		_glass_door(img, (x0 + x1) / 2, g, 50, 64, frame)
	# fascia sign
	_sign(img, x0 + 10, g - fh - 18, wt - 20, 20, sign_col, look * 7 + style)
	if style < 2:
		var cl: Array[Color] = []
		for c in sign_col:
			cl.append(c)
		cl.append(sign_col[4])
		CityArt._awning(img, x0 + 12, g - fh + 4, wt - 24, 16, cl)
	else:
		# a canopy of glass and steel, and a lit panel by the door
		CityArt._rect_shaded(img, x0 + 4, g - fh + 4, wt - 8, 6, CityArt.GRANITE, 0.75, 0.02)
		CityArt._gradient_dark(img, x0 + 6, g - fh + 10, wt - 12, 10, 0.4)
		CityArt._rect_shaded(img, (x0 + x1) / 2 + 32, g - 58, 14, 40, CityArt.GLOW, 0.6, 0.02)
		CityArt._ac_unit(img, x1 - 60, top - 40)
	CityArt._wall_light(img, x0, top, wt, g - top)
	CityArt._rect_shaded(img, x0 - 6, top - 6, wt + 12, 10, CityArt.STONE if style == 0 else CityArt.GRANITE, 0.72, 0.02)
	CityArt._flat_roof(img, x0 - 6, x1 + 6, top + 4, depth, CityArt.STONE if style == 0 else CityArt.LIME, CityArt.ROOF_FLAT, look)
	if style == 0:
		CityArt._chimney_stack(img, x0 + 30, top - depth + 40, 24, 44, 40 + look)
	if cafe:
		# the terrace: tables with chairs, and parasols over them
		for k in 3:
			var tx: int = x0 + 40 + k * 120
			var tg: int = g + 6
			for cx2 in [tx - 16, tx + 16]:
				CityArt._rect_shaded(img, cx2 - 4, tg - 14, 8, 14, CityArt.WOOD if style == 0 else CityArt.IRON, 0.6, 0.02)
			CityArt._disc(img, float(tx), float(tg - 20), 14.0, 4.0, CityArt.LIME, 0.7)
			CityArt._rect(img, tx - 1, tg - 20, 3, 18, CityArt.IRON[1])
			if style > 0 or k != 1:
				var um: Array[Color] = [CityArt.CLOTH_CREAM, CityArt.CLOTH_RED, CityArt.CLOTH_GREEN][(k + look) % 3]
				CityArt._rect(img, tx - 1, tg - 64, 2, 44, CityArt.IRON[2])
				for yy in 16:
					var hw: int = 4 + yy * 2
					for xx in range(tx - hw, tx + hw):
						var stripe: bool = ((xx - tx + 64) / 10) % 2 == 0
						CityArt._put(img, xx, tg - 70 + yy, CityArt._ramp(um if stripe else CityArt.CLOTH_CREAM, 0.72 - 0.3 * float(yy) / 16.0 - 0.15 * float(xx - tx + hw) / float(hw * 2), xx, tg - 70 + yy))
	else:
		CityArt._house_props(img, rng.randi() % 64, x0 + 12, x1 - 12, (x0 + x1) / 2, g)


# ------------------------------------------------------------------ office

## An office: a stone bank with columns (industrial), a concrete block with strip windows
## (mid-century) or a glass tower over a lobby (today).
static func _office(img: Image, style: int, look: int, rng: RandomNumberGenerator) -> void:
	var w: int = img.get_width()
	var g: int = _g(img)
	var wt: int = 384
	var x0: int = (w - wt) / 2 - 4
	var x1: int = x0 + wt
	var cxh: int = (x0 + x1) / 2
	var depth: int = 150
	match style:
		0:
			var top: int = _body(img, x0, x1, g, 3, 80, CityArt.LIME, 2, depth, 500 + look)
			CityArt._ashlar(img, x0, g - 90, wt, 90, CityArt.STONE, 32, 15, 0.6, 501)
			for f in range(1, 3):
				_window_row(img, x0 + 16, x1 - 16, g - 90 - f * 80 + 18, 50, 64, 0, CityArt.WOOD)
			# portico: four columns and a pediment over the door
			for k in 4:
				CityArt._column(img, cxh - 72 + k * 48, g - 96, g, 16, CityArt.MARBLE)
			CityArt._rect_shaded(img, cxh - 92, g - 108, 184, 14, CityArt.MARBLE, 0.8, 0.02)
			CityArt._tri(img, Vector2(cxh - 96, g - 108), Vector2(cxh, g - 140), Vector2(cxh + 96, g - 108), func(x: int, y: int) -> Color:
				return CityArt._ramp(CityArt.MARBLE, 0.82 - 0.25 * float(x - (cxh - 96)) / 192.0, x, y))
			CityArt._arch_door(img, cxh, g, 40, 70)
			CityArt._wall_light(img, x0, top, wt, g - top)
			CityArt._rect_shaded(img, x0 - 8, top - 8, wt + 16, 12, CityArt.MARBLE, 0.8, 0.02)
			CityArt._flat_roof(img, x0 - 8, x1 + 8, top + 4, depth, CityArt.LIME, CityArt.ROOF_FLAT, look)
			CityArt._clock(img, cxh, top - 30, 14)
		1:
			var floors: int = 4
			var top2: int = _body(img, x0, x1, g, floors, 74, [CityArt.LIME, CityArt.GRANITE, CityArt.OCHRE, CityArt.LIME][look], 1, depth, 510 + look)
			for f in range(1, floors):
				var fy: int = g - f * 74
				CityArt._rect_shaded(img, x0 - 4, fy - 6, wt + 8, 7, CityArt.GRANITE, 0.74, 0.02)
				CityArt._glass_band(img, x0 + 14, fy - 66, wt - 28, 40, CityArt.IRON, 24)
			CityArt._rect_shaded(img, cxh - 70, g - 74, 140, 74, CityArt.GRANITE, 0.4, 0.02)
			_glass_door(img, cxh, g, 80, 62, CityArt.IRON)
			_sign(img, cxh - 64, g - 92, 128, 16, SIGN[look], look)
			CityArt._wall_light(img, x0, top2, wt, g - top2)
			CityArt._flat_roof(img, x0 - 6, x1 + 6, top2 + 4, depth, CityArt.LIME, CityArt.ROOF_FLAT, look)
			CityArt._water_tank(img, x1 - 70, top2 - depth / 2, look)
		_:
			var floors3: int = 6
			var fh: int = 70
			var top3: int = g - floors3 * fh - 10
			CityArt._cast_shadow(img, x1 - 6, g, 34, depth + floors3 * fh / 2)
			CityArt._ground_shadow(img, cxh + 8, g + 2, wt / 2 + 12, 12)
			# curtain wall: glass in a grid of mullions and spandrels, sky reflected
			var tint: Array[Color] = CityArt.GLASS
			for y in range(top3, g - 80):
				for x in range(x0, x1):
					var fy2: int = (y - top3) % fh
					var t: float = 0.35 + 0.35 * (1.0 - float(y - top3) / float(g - top3)) - 0.15 * float(x - x0) / float(wt)
					if posmod(x - (y - top3) / 3, 90) < 12:
						t += 0.25
					var c: Color = CityArt._ramp(tint, t, x, y)
					if fy2 < 8:
						c = CityArt._ramp(CityArt.GRANITE, 0.55 - 0.2 * float(x - x0) / float(wt), x, y)
					elif (x - x0) % 48 < 3:
						c = CityArt._ramp(CityArt.IRON, 0.72 if (x - x0) % 48 == 0 else 0.4, x, y)
					CityArt._put(img, x, y, c)
			CityArt._rect_shaded(img, x0, g - 80, wt, 80, CityArt.GRANITE, 0.5, 0.02)
			CityArt._glass_band(img, x0 + 20, g - 70, wt - 40, 70, CityArt.IRON, 60)
			_glass_door(img, cxh, g, 70, 64, CityArt.IRON)
			CityArt._rect_shaded(img, x0 - 6, g - 86, wt + 12, 8, CityArt.GRANITE, 0.8, 0.02)
			_sign(img, x0 + 20, g - 104, 150, 16, SIGN[(look + 2) % 4], look + 30)
			CityArt._wall_light(img, x0, top3, wt, g - top3)
			CityArt._flat_roof(img, x0 - 4, x1 + 4, top3 + 4, depth, CityArt.GRANITE, CityArt.ROOF_FLAT, look)
			CityArt._ac_unit(img, x0 + 30, top3 - 50)
			CityArt._ac_unit(img, x0 + 90, top3 - 50)
			CityArt._solar_panels(img, x0 + 160, top3 - depth + 20, 180, 80)
	CityArt._house_props(img, rng.randi() % 64, x0 + 12, x1 - 12, cxh, g)


# ------------------------------------------------------------------ apartment

## An apartment block of five or six storeys: balconies stacked up its front with washing
## and plants on them, a stair core, water tanks and aerials on the roof.
static func _apartment(img: Image, style: int, look: int, rng: RandomNumberGenerator) -> void:
	var w: int = img.get_width()
	var g: int = _g(img)
	var wt: int = 392
	var x0: int = (w - wt) / 2 - 4
	var x1: int = x0 + wt
	var floors: int = 5 + look % 2
	var fh: int = 70
	var wall: Array[Color] = [[CityArt.BRICK, CityArt.OCHRE, CityArt.BRICK, CityArt.ROSE], [CityArt.LIME, CityArt.ROSE, CityArt.OCHRE, CityArt.PLASTER], [CityArt.LIME, CityArt.PLASTER, CityArt.LIME, CityArt.GRANITE]][style][look]
	var depth: int = 140
	var top: int = _body(img, x0, x1, g, floors, fh, wall, 0 if wall == CityArt.BRICK else 1, depth, 600 + look)
	var core_x: int = (x0 + x1) / 2 - 22
	for f in floors:
		var fy: int = g - f * fh
		CityArt._rect_shaded(img, x0 - 2, fy - 5, wt + 4, 5, CityArt.GRANITE, 0.7, 0.02)
		# the stair core: a tall strip of glass blocks
		for y in range(fy - fh + 14, fy - 10):
			for x in range(core_x, core_x + 44):
				var t: float = 0.5 + (0.2 if (x - core_x) % 8 == 0 or (y % 8 == 0) else 0.0) - 0.1 * float(x - core_x) / 44.0
				CityArt._put(img, x, y, CityArt._ramp(CityArt.LIME, t, x, y))
		for side in 2:
			var bx: int = x0 + 16 if side == 0 else core_x + 60
			var bw: int = core_x - x0 - 32
			if f == 0:
				if side == 0:
					CityArt._glass_band(img, bx + 10, fy - 56, bw - 20, 30, CityArt.IRON, 30)
				else:
					CityArt._glass_band(img, bx + 10, fy - 56, bw - 20, 30, CityArt.IRON, 30)
				continue
			CityArt._window(img, bx + 12, fy - fh + 18, 30, 40, false, CityArt.WOOD)
			CityArt._glass_band(img, bx + 56, fy - fh + 18, bw - 70, 40, CityArt.IRON, 26)
			# the balcony slab and railing, washing or plants on it
			CityArt._rect_shaded(img, bx + 4, fy - 14, bw - 8, 6, CityArt.GRANITE, 0.75, 0.02)
			CityArt._gradient_dark(img, bx + 4, fy - 8, bw - 8, 6, 0.35)
			for rx in range(bx + 6, bx + bw - 6, 5):
				CityArt._rect(img, rx, fy - 30, 1, 16, CityArt.IRON[2])
			CityArt._rect(img, bx + 4, fy - 32, bw - 8, 2, CityArt.IRON[3])
			var r: float = CityArt._hash(f * 31 + side * 7 + look)
			if r < 0.4:
				for k in 5:
					var cl: Array[Color] = [CityArt.CLOTH_RED, CityArt.CLOTH_BLUE, CityArt.CLOTH_CREAM, CityArt.CLOTH_GREEN][(k + f) % 4]
					CityArt._rect_shaded(img, bx + 16 + k * 18, fy - 44, 12, 14 + (k % 2) * 6, cl, 0.6, 0.03)
				CityArt._rect(img, bx + 10, fy - 45, bw - 20, 1, CityArt.IRON[1])
			elif r < 0.75:
				CityArt._shrub(img, bx + 20, fy - 14, 8)
				CityArt._olive_pot(img, bx + bw - 24, fy - 14)
			if style > 0 and r > 0.5:
				CityArt._ac_unit(img, bx + bw - 54, fy - fh + 20)
	_glass_door(img, core_x + 22, g, 40, 58, CityArt.IRON)
	CityArt._wall_light(img, x0, top, wt, g - top)
	CityArt._rect_shaded(img, x0 - 6, top - 6, wt + 12, 10, CityArt.GRANITE, 0.72, 0.02)
	CityArt._flat_roof(img, x0 - 6, x1 + 6, top + 4, depth, CityArt.LIME, CityArt.ROOF_FLAT, look)
	CityArt._water_tank(img, x0 + 40, top - depth / 2 - 10, look)
	CityArt._water_tank(img, x1 - 90, top - depth / 2 - 10, look + 1)
	if style == 2:
		CityArt._solar_panels(img, x0 + 110, top - depth + 20, 160, 80)
	CityArt._house_props(img, rng.randi() % 64, x0 + 12, x1 - 12, (x0 + x1) / 2, g)


# ------------------------------------------------------------------ factory and warehouse

## A factory hall: a saw-tooth roof of north lights, tall arched windows (or ribbon glass,
## or metal cladding today), a big loading door and a tall chimney with a wisp of smoke.
static func _factory(img: Image, style: int, look: int, rng: RandomNumberGenerator) -> void:
	var w: int = img.get_width()
	var g: int = _g(img)
	var wt: int = 400
	var x0: int = (w - wt) / 2 - 4
	var x1: int = x0 + wt
	var depth: int = 160
	var fh: int = 140
	var wall: Array[Color] = CityArt.BRICK if style == 0 else (CityArt.LIME if style == 1 else CityArt.IRON)
	var top: int = g - fh
	CityArt._cast_shadow(img, x1 - 6, g, 34, depth + fh / 2)
	CityArt._ground_shadow(img, (x0 + x1) / 2 + 8, g + 2, wt / 2 + 12, 12)
	if style == 2:
		# ribbed metal cladding
		for y in range(top, g):
			for x in range(x0, x1):
				var rib: int = (x - x0) % 10
				var t: float = 0.6 - 0.2 * float(x - x0) / float(wt) + (0.12 if rib == 0 else (-0.15 if rib == 9 else 0.0))
				CityArt._put(img, x, y, CityArt._ramp([CityArt.GRANITE, CityArt.IRON, CityArt.LIME, CityArt.IRON][look], t, x, y))
		CityArt._rect_shaded(img, x0, top + 10, wt, 18, _sign_ramp(look), 0.55, 0.02)
		_sign(img, x0 + 20, top + 10, 180, 18, SIGN[look], look + 50)
	else:
		CityArt._ashlar(img, x0, top, wt, fh, wall, 14 if style == 0 else 40, 7 if style == 0 else 16, 0.56, 700 + look)
		for k in 4:
			var wx: int = x0 + 24 + k * 92
			if k == 1:
				continue
			if style == 0:
				CityArt._arched_window(img, wx, top + 26, 52, 76, CityArt.GLASS)
			else:
				CityArt._glass_band(img, wx, top + 30, 70, 60, CityArt.IRON, 14)
	# the loading door
	CityArt._roll_door(img, x0 + 110, g, 90, 90)
	CityArt._rect_shaded(img, x0 + 104, g - 100, 102, 8, CityArt.GRANITE, 0.72, 0.02)
	CityArt._plank_door(img, x1 - 50, g, 30, 60, CityArt.WOOD_DARK)
	CityArt._wall_light(img, x0, top, wt, fh)
	# the saw-tooth roof: a row of north lights, each a glazed vertical face and a sloping back
	var teeth: int = 5
	var tw: int = wt / teeth
	for i in teeth:
		var ax: int = x0 + i * tw
		for y in range(top - depth, top):
			var k: float = float(y - (top - depth)) / float(depth)
			for x in range(ax, ax + tw):
				var u: float = float(x - ax) / float(tw)
				var t: float
				var mat: Array[Color] = CityArt.SLATE if style == 0 else CityArt.ROOF_FLAT
				if u < 0.22:
					mat = CityArt.GLASS
					t = 0.55 - 0.3 * k
				else:
					t = 0.42 + 0.25 * (u - 0.22) - 0.06 * k
				if posmod(y, 14) == 0 and u >= 0.22:
					t -= 0.12
				CityArt._put(img, x, y, CityArt._ramp(mat, t, x, y))
		CityArt._rect(img, ax, top - depth, 2, depth, CityArt.INK)
	CityArt._rect_shaded(img, x0 - 4, top - 6, wt + 8, 8, CityArt.GRANITE, 0.66, 0.02)
	# the chimney, its smoke drifting east
	var chx: int = x0 + 30
	var ch_top: int = top - depth - 150
	for y in range(ch_top, top - depth + 20):
		var hw: int = 14 - (y - ch_top) / 40
		for x in range(chx - hw, chx + hw):
			var u2: float = float(x - (chx - hw)) / float(hw * 2)
			var t2: float = 0.72 - 0.5 * u2 + (0.1 if posmod(y, 9) == 0 else 0.0) * (1.0 - u2)
			CityArt._put(img, x, y, CityArt._ramp(CityArt.BRICK if style < 2 else CityArt.IRON, t2, x, y))
	CityArt._rect_shaded(img, chx - 17, ch_top - 6, 34, 8, CityArt.STONE, 0.6, 0.02)
	if style < 2:
		for k in 7:
			var sx: float = float(chx + 6 + k * 14)
			var sy: float = float(ch_top - 14 - k * 9)
			CityArt._ball(img, sx, sy, 9.0 + float(k) * 2.0, 7.0 + float(k), [CityArt.LIME, CityArt.STONE][k % 2], 0.15)
	CityArt._house_props(img, rng.randi() % 64, x0 + 12, x1 - 12, (x0 + x1) / 2, g)


## The ramp of a sign colour [param look] as a typed ramp.
static func _sign_ramp(look: int) -> Array[Color]:
	var out: Array[Color] = []
	for c in SIGN[posmod(look, SIGN.size())]:
		out.append(c)
	out.append(SIGN[posmod(look, SIGN.size())][4])
	return out


## A warehouse: a long gabled shed with loading doors, crates and barrels stacked at its
## dock, a hoist beam over the upper door.
static func _warehouse(img: Image, style: int, look: int, rng: RandomNumberGenerator) -> void:
	var w: int = img.get_width()
	var g: int = _g(img)
	var wt: int = 392
	var x0: int = (w - wt) / 2 - 4
	var x1: int = x0 + wt
	var depth: int = 160
	var fh: int = 150
	var top: int = g - fh
	CityArt._cast_shadow(img, x1 - 6, g, 34, depth + fh / 2)
	CityArt._ground_shadow(img, (x0 + x1) / 2 + 8, g + 2, wt / 2 + 12, 12)
	if style == 0:
		CityArt._ashlar(img, x0, top, wt, fh, CityArt.BRICK, 14, 7, 0.55, 800 + look)
	else:
		for y in range(top, g):
			for x in range(x0, x1):
				var rib: int = (x - x0) % 12
				var t: float = 0.58 - 0.2 * float(x - x0) / float(wt) + (0.12 if rib == 0 else (-0.14 if rib == 11 else 0.0))
				CityArt._put(img, x, y, CityArt._ramp([CityArt.TEAL, CityArt.IRON, CityArt.CLOTH_GREEN, CityArt.GRANITE][look], t, x, y))
	for k in 3:
		var dx: int = x0 + 30 + k * 124
		if style == 0:
			CityArt._rect_shaded(img, dx - 6, g - 96, 88, 8, CityArt.STONE, 0.72, 0.02)
			CityArt._planks(img, dx, g - 88, 76, 88, true, dx)
			CityArt._rect(img, dx + 37, g - 88, 2, 88, CityArt.WOOD[0])
		else:
			CityArt._roll_door(img, dx, g, 76, 86)
	CityArt._window(img, (x0 + x1) / 2 - 16, top + 18, 32, 34, false, CityArt.WOOD)
	CityArt._rect(img, (x0 + x1) / 2 - 2, top - 4, 4, 22, CityArt.WOOD_DARK[2])
	CityArt._rect(img, (x0 + x1) / 2 - 2, top - 4, 44, 4, CityArt.WOOD_DARK[2])
	CityArt._wall_light(img, x0, top, wt, fh)
	CityArt._side_gable_roof(img, x0 - 4, x1 + 4, top, depth, CityArt.PLASTER, CityArt.WOOD, CityArt.SLATE if style == 0 else CityArt.ROOF_FLAT, 2, look, 0, false)
	for k in 3:
		CityArt._crate(img, x0 + 8 + k * 26, g - 20, 24, 20)
	CityArt._crate(img, x0 + 20, g - 40, 24, 20)
	CityArt._barrel(img, x1 - 20, g)
	CityArt._barrel(img, x1 - 42, g + 2)


# ------------------------------------------------------------------ school

## A school: a long block of classrooms in two or three storeys round a central entrance,
## big windows, a red-and-white flag on its pole in the yard, a clock (industrial) or a
## name board over the door.
static func _school(img: Image, style: int, look: int, rng: RandomNumberGenerator) -> void:
	var w: int = img.get_width()
	var g: int = _g(img)
	var wt: int = 404
	var x0: int = (w - wt) / 2 - 8
	var x1: int = x0 + wt
	var cxh: int = (x0 + x1) / 2
	var floors: int = 2 if style == 0 else 3
	var fh: int = 80
	var wall: Array[Color] = [CityArt.BRICK, CityArt.LIME, CityArt.PLASTER][style]
	var depth: int = 150
	var top: int = _body(img, x0, x1, g, floors, fh, wall, 0 if style == 0 else 1, depth, 900 + look)
	for f in floors:
		var fy: int = g - f * fh
		CityArt._rect_shaded(img, x0, fy - 4, wt, 5, CityArt.STONE if style == 0 else CityArt.GRANITE, 0.72, 0.02)
		for side in 2:
			var sx0: int = x0 + 14 if side == 0 else cxh + 44
			var sx1: int = cxh - 44 if side == 0 else x1 - 14
			if style == 0:
				_window_row(img, sx0, sx1, fy - fh + 18, 48, 54, 0, CityArt.WOOD)
			else:
				_window_row(img, sx0, sx1, fy - fh + 18, 42, 70, 1, CityArt.CLOTH_GREEN if style == 1 else CityArt.IRON)
	# the entrance bay, standing a little proud, with its gable or canopy
	CityArt._rect_shaded(img, cxh - 44, top - 20, 88, g - top + 20, wall, 0.66, 0.03)
	if style == 0:
		CityArt._arch_door(img, cxh, g, 44, 76)
		CityArt._clock(img, cxh, top + 18, 16)
		CityArt._tri(img, Vector2(cxh - 52, top - 20), Vector2(cxh, top - 56), Vector2(cxh + 52, top - 20), func(x: int, y: int) -> Color:
			return CityArt._ramp(CityArt.TERRA, 0.7 - 0.3 * float(x - (cxh - 52)) / 104.0, x, y))
	else:
		_glass_door(img, cxh, g, 56, 64, CityArt.IRON)
		CityArt._rect_shaded(img, cxh - 60, g - 84, 120, 8, CityArt.GRANITE, 0.8, 0.02)
		_sign(img, cxh - 40, top + 6, 80, 18, [Color("#0f2a24"), Color("#1c4c35"), Color("#2c6e40"), Color("#4a9450"), Color("#7dbd68")], look + 70)
	CityArt._wall_light(img, x0, top, wt, g - top)
	if style == 0:
		CityArt._side_gable_roof(img, x0 - 4, x1 + 4, top, depth, wall, CityArt.WOOD, CityArt.TERRA, 0, look, 0, false)
	else:
		CityArt._rect_shaded(img, x0 - 6, top - 6, wt + 12, 10, CityArt.GRANITE, 0.72, 0.02)
		CityArt._flat_roof(img, x0 - 6, x1 + 6, top + 4, depth, CityArt.LIME, CityArt.ROOF_FLAT, look)
	# the flag on its pole by the entrance: red over white
	var px: int = x0 - 2
	CityArt._rect(img, px, g - 230, 3, 230, CityArt.IRON[4])
	CityArt._rect(img, px + 3, g - 230, 1, 230, CityArt.IRON[1])
	CityArt._disc(img, float(px + 1), float(g - 232), 3.0, 3.0, CityArt.GOLD, 0.6)
	for y in 28:
		for x in 46:
			var wave: int = int(2.0 * sin(float(x) * 0.25))
			var red: bool = y < 14
			var t: float = 0.62 + 0.12 * sin(float(x) * 0.25 + 1.2)
			CityArt._put(img, px + 4 + x, g - 226 + y + wave, CityArt._ramp(CityArt.CLOTH_RED if red else CityArt.CLOTH_CREAM, t, px + 4 + x, g - 226 + y))
	for k in 3:
		CityArt._shrub(img, x1 - 20 - k * 22, g + 2, 8)


# ------------------------------------------------------------------ park

## A park on its lot: lawns crossed by gravel paths, shade trees, a fountain in the
## middle, benches and lamps; flower beds, and a playground today.
static func _park(img: Image, style: int, look: int, rng: RandomNumberGenerator) -> void:
	var w: int = img.get_width()
	var g: int = _g(img)
	var x0: int = 16
	var x1: int = w - 16
	var y0: int = g - 300
	var cx: int = w / 2
	var cy: int = g - 150
	# lawn with mown stripes, a gravel cross of paths
	for y in range(y0, g):
		for x in range(x0, x1):
			var t: float = 0.5 + 0.06 * CityArt._nz(float(x) * 0.2, float(y) * 0.2) + (0.05 if ((x - x0) / 24) % 2 == 0 else 0.0)
			var mat: Array[Color] = CityArt.LEAF
			if absi(x - cx) < 16 or absi(y - cy) < 12 or Vector2(x - cx, (y - cy) * 1.6).length() < 90.0:
				mat = CityArt.OCHRE
				t = 0.6 + 0.08 * (CityArt._hash(x * 7 + y * 13) - 0.5)
			CityArt._put(img, x, y, CityArt._ramp(mat, t, x, y))
	# a low border hedge round the lawn
	for x in range(x0, x1, 10):
		if absi(x - cx) > 24:
			CityArt._ball(img, float(x), float(g - 4), 7.0, 5.0, CityArt.LEAF, -0.02)
	# fountain: a stone basin, water, a jet
	CityArt._disc(img, float(cx), float(cy + 6), 58.0, 22.0, CityArt.STONE, 0.55)
	CityArt._disc(img, float(cx), float(cy + 4), 50.0, 17.0, CityArt.TEAL, 0.5)
	for i in 30:
		var a: float = float(i) / 30.0 * TAU
		CityArt._put(img, cx + int(cos(a) * 40.0), cy + 4 + int(sin(a) * 13.0), CityArt.TEAL[5])
	CityArt._rect_shaded(img, cx - 6, cy - 30, 12, 34, CityArt.STONE, 0.65, 0.02)
	CityArt._disc(img, float(cx), float(cy - 30), 18.0, 6.0, CityArt.STONE, 0.7)
	for k in 9:
		var a2: float = PI + float(k) / 8.0 * PI
		var tip := Vector2(cx, cy - 48) + Vector2(cos(a2) * 22.0, sin(a2) * 10.0 + 26.0)
		CityArt._limb(img, Vector2(cx, cy - 50), tip, 1.2, 1.0, CityArt.TEAL)
	CityArt._ball(img, float(cx), float(cy - 52), 4.0, 5.0, CityArt.TEAL, 0.4)
	# trees in the four lawns, benches on the paths, flower beds
	var spots: Array = [Vector2i(x0 + 60, y0 + 120), Vector2i(x1 - 60, y0 + 110), Vector2i(x0 + 70, g - 40), Vector2i(x1 - 80, g - 36)]
	for i in spots.size():
		var p: Vector2i = spots[i]
		_tree(img, p.x, p.y, 34 + (i + look) % 3 * 6, i + look)
	_bench(img, cx - 110, cy - 6)
	_bench(img, cx + 74, cy - 6)
	for k in 6:
		var fx: int = cx - 60 + k * 24
		for j in 4:
			var col: Array[Color] = [CityArt.CLOTH_RED, CityArt.GOLD, CityArt.ROSE, CityArt.CLOTH_BLUE][(k + j + look) % 4]
			CityArt._ball(img, float(fx + j * 5), float(g - 66 + (j % 2) * 3), 3.0, 2.6, col, 0.1)
	if style == 2:
		# a playground: a slide and swings
		CityArt._rect(img, x1 - 150, y0 + 40, 3, 50, CityArt.IRON[2])
		CityArt._rect(img, x1 - 110, y0 + 40, 3, 50, CityArt.IRON[2])
		CityArt._rect(img, x1 - 150, y0 + 40, 43, 3, CityArt.IRON[3])
		for sx in [x1 - 140, x1 - 122]:
			CityArt._rect(img, sx, y0 + 43, 1, 30, CityArt.IRON[1])
			CityArt._rect_shaded(img, sx - 4, y0 + 73, 10, 3, CityArt.CLOTH_RED, 0.6, 0.02)
	CityArt._wall_lamp(img, cx - 30, cy - 70)


# ------------------------------------------------------------------ station

## A railway station: the booking hall with a clock tower over its door, its long platform
## canopy behind it along the tracks, a name board, and a bench and a luggage cart.
static func _station(img: Image, style: int, look: int, rng: RandomNumberGenerator) -> void:
	var w: int = img.get_width()
	var g: int = _g(img)
	var wt: int = 400
	var x0: int = (w - wt) / 2 - 4
	var x1: int = x0 + wt
	var cxh: int = (x0 + x1) / 2
	var depth: int = 150
	var fh: int = 120
	var top: int = g - fh
	var wall: Array[Color] = [CityArt.BRICK, CityArt.OCHRE, CityArt.LIME][style]
	# the platform canopy behind, on iron columns (seen above the hall's roof)
	var cy0: int = top - (depth - 30) - 46
	for x in range(x0 - 10, x1 + 10):
		for y in range(cy0, cy0 + 40):
			var t: float = 0.62 - 0.25 * float(y - cy0) / 40.0 + (0.1 if posmod(x, 16) == 0 else 0.0)
			CityArt._put(img, x, y, CityArt._ramp(CityArt.SLATE if style < 2 else CityArt.GRANITE, t, x, y))
	for k in 6:
		CityArt._rect(img, x0 + k * 80, cy0 + 40, 4, top - cy0 - 40, CityArt.IRON[2])
	CityArt._rect_shaded(img, x0 - 10, cy0 + 38, wt + 20, 4, CityArt.IRON, 0.4, 0.02)
	CityArt._cast_shadow(img, x1 - 6, g, 34, depth + fh / 2)
	CityArt._ground_shadow(img, cxh + 8, g + 2, wt / 2 + 12, 12)
	if wall == CityArt.BRICK:
		CityArt._ashlar(img, x0, top, wt, fh, wall, 14, 7, 0.56, 950)
	else:
		CityArt._plaster(img, x0, top, wt, fh, wall, 951 + look)
	CityArt._quoins(img, x0, x1, top, g)
	for k in 6:
		var wx: int = x0 + 26 + k * 62
		if absi(wx + 14 - cxh) < 50:
			continue
		CityArt._arched_window(img, wx, top + 30, 30, 64, CityArt.GLASS)
	CityArt._arch_door(img, cxh, g, 56, 84)
	CityArt._rect_shaded(img, cxh - 70, g - 104, 140, 16, CityArt.WOOD_DARK, 0.4, 0.02)
	_sign(img, cxh - 66, g - 102, 132, 12, [Color("#121d45"), Color("#1c3472"), Color("#2a55a2"), Color("#4380c8"), Color("#79b2e2")], 77 + look)
	CityArt._wall_light(img, x0, top, wt, fh)
	CityArt._side_gable_roof(img, x0 - 4, x1 + 4, top, depth - 30, wall, CityArt.WOOD, CityArt.SLATE, 2, look, 0, false)
	# the clock tower over the entrance, standing in front of the roof
	var tw: int = 72
	for yy in range(top - 150, top):
		for k in 10:
			CityArt._shade_px(img, cxh + tw / 2 + k, yy + k / 2, 0.35)
	CityArt._ashlar(img, cxh - tw / 2, top - 150, tw, 150, wall if wall == CityArt.BRICK else CityArt.STONE, 14, 7, 0.62, 952)
	CityArt._rect_shaded(img, cxh + tw / 2 - 10, top - 150, 10, 150, CityArt.STONE, 0.3, 0.02)
	CityArt._clock(img, cxh, top - 100, 18)
	CityArt._rect_shaded(img, cxh - tw / 2 - 4, top - 156, tw + 8, 8, CityArt.STONE, 0.7, 0.02)
	CityArt._cone(img, cxh, top - 156, tw / 2 + 6, 60, CityArt.SLATE)
	_bench(img, x0 + 20, g)
	# a luggage cart
	CityArt._rect_shaded(img, x1 - 70, g - 14, 46, 6, CityArt.WOOD, 0.6, 0.02)
	CityArt._crate(img, x1 - 66, g - 32, 18, 18)
	CityArt._crate(img, x1 - 46, g - 28, 16, 14)
	for wx2 in [x1 - 64, x1 - 30]:
		CityArt._disc(img, float(wx2), float(g - 4), 4.0, 4.0, CityArt.IRON, 0.3)
	if style == 2:
		_parked_car(img, x0 + 70, g + 8, CityArt.CLOTH_BLUE)
