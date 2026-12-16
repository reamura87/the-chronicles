class_name HairSynth
extends RefCounted
## Builds the views of a hand-painted hair style that the player did not paint.
##
## The player paints the front only. This turns that painting into a thin 3D shell of hair
## around an assumed head, neck and shoulders: the painted pixels become the front of the shell
## (their depth follows the width of the hair on that row, so a wide hairdo stays wide when seen
## from the side), the unseen half is filled in behind the head with the same colours a little
## darker and streaked, hair that hangs past the chin gets a curtain behind the neck, and the plan
## (HairPlan) says how long, how thick and whether it is tied up. The shell is then turned to each
## angle the sprite uses and flattened again, with the head, neck and body hiding what is behind
## them. Everything is plain deterministic maths: the same painting, plan and seed give the same
## images on every machine (CANON L9), and nothing here needs an AI service or an image file.
##
## Runs as: static helper class, never instanced.
## Uses: CustomHair (canvas size, views), HairPlan (the plan), KeyedRng (repeatable noise).
## Used by: scenes/ui/hair/hair_paint_editor.gd (makes the views when the player presses generate),
##          autoload/pixel_art/pa_hm_face.gd (ensure_views for a style saved without views).
## Add here: a new tie style or hair shape, better shading, extra views.
## Not here: the canvas format -> CustomHair.gd; reading numbers from the painting or from an AI -> HairPlan.gd.

## Cell row of the skull's centre.
const SK_CY: float = 28.0
## Half width of the skull in cells.
const SK_RX: float = 13.4
## Half height of the skull in cells.
const SK_RY: float = 17.0
## Half depth (front to back) of the skull in cells.
const SK_RZ: float = 12.0
## Rows above this one belong to the head; hair below it lies on the neck and shoulders.
const HEAD_END: float = 46.0
## Radius of the neck in cells.
const NECK_R: float = 5.0
## First row of the neck.
const NECK_TOP: float = 44.0
## First row of the torso.
const BODY_TOP: float = 52.0
## Half width of the shoulders in cells.
const BODY_A: float = 17.0
## Half depth of the torso in cells.
const BODY_B: float = 8.0
## How much nearer parts shift down on screen (the sprite rig uses the same 0.22).
const TILT: float = 0.22
## Largest gap between two sample points on the shell, in cells.
const STEP: float = 0.35
## Rows of the unseen side kept under a hem so it is not a straight line (cells of wobble).
const HEM_WOBBLE: float = 2.2
## Direction the light comes from, in view space (upper left, towards the viewer).
const LIGHT: Vector3 = Vector3(-0.35, -0.45, 0.82)
## The generated views (the front is the painting itself).
const VIEWS: Array[String] = ["d42", "side", "d138", "back"]


## A set of points with a colour each and the surface normal the colour was lit with.
class Cloud extends RefCounted:
	## x, y, z of every point (x from the head's centre line, y in canvas rows, z towards the viewer when facing front).
	var p: PackedVector3Array = PackedVector3Array()
	## Normal each colour was lit with.
	var n: PackedVector3Array = PackedVector3Array()
	## Colour of every point.
	var c: PackedColorArray = PackedColorArray()

	## Adds one point.
	func add(pos: Vector3, normal: Vector3, col: Color) -> void:
		p.append(pos)
		n.append(normal)
		c.append(col)


## The five views of the painting [param front] under [param plan] with noise seed [param seed_n]:
## {"front": Image, "d42": Image, "side": Image, "d138": Image, "back": Image}, every one 64x80 RGBA.
static func generate(front: Image, plan: Dictionary, seed_n: int) -> Dictionary:
	var fr: Image = _clean(front)
	var pl: Dictionary = HairPlan.sanitize(plan, HairPlan.default_plan())
	var model: Dictionary = _model(fr, pl, seed_n)
	var occ: Cloud = _occluders()
	var out: Dictionary = {"front": fr}
	if str(pl["tie"]) == "topknot" and not (model["tie"] as Cloud).p.is_empty():
		# a topknot also shows from the front, above the painting
		var knot: Image = _render_view(model["tie"], occ, 0.0)
		knot.blend_rect(fr, Rect2i(0, 0, CustomHair.W, CustomHair.H), Vector2i.ZERO)
		out["front"] = knot
	for id in VIEWS:
		out[id] = _render_view(model["hair"], occ, deg_to_rad(float(CustomHair.VIEW_YAW[id])))
	return out


## [param doc] with every view readable: views that are missing or damaged are rebuilt from the
## painting and the stored plan. A style whose views are all fine is returned as it is.
static func ensure_views(doc: Dictionary) -> Dictionary:
	var ok: bool = true
	for id in VIEWS:
		if CustomHair.view_image(doc, id) == null:
			ok = false
	if ok:
		return doc
	var fr: Image = CustomHair.front_image(doc)
	if fr == null:
		return doc
	var plan: Dictionary = HairPlan.sanitize(doc.get("plan", null), HairPlan.analyze(fr))
	var views: Dictionary = generate(fr, plan, int(doc.get("seed", 0)))
	return CustomHair.make(fr, views, plan, str(doc.get("by", "local")), int(doc.get("seed", 0)))


# ==============================================================================
# MODEL: the painting turned into a shell of points
# ==============================================================================

## The painting with alpha forced to 0 or 1 and RGBA8 format.
static func _clean(src: Image) -> Image:
	var img: Image = src.duplicate()
	img.convert(Image.FORMAT_RGBA8)
	for v in range(img.get_height()):
		for u in range(img.get_width()):
			var c: Color = img.get_pixel(u, v)
			img.set_pixel(u, v, Color(c.r, c.g, c.b, 1.0) if c.a >= HairPlan.SOLID else Color(0, 0, 0, 0))
	return img


## Everything built from the painting: {"hair": Cloud}.
static func _model(fr: Image, plan: Dictionary, seed_n: int) -> Dictionary:
	var h: int = CustomHair.H
	var w: int = CustomHair.W
	var cx: float = CustomHair.FACE_CX
	# Widest painted x on each row, then smoothed so the shell has no steps.
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(h)
	var row_col: Array[Color] = []
	var top_y: int = -1
	for v in range(h):
		var ext: float = 0.0
		var sr: float = 0.0
		var sg: float = 0.0
		var sb: float = 0.0
		var cnt: int = 0
		for u in range(w):
			var c: Color = fr.get_pixel(u, v)
			if c.a < 0.5:
				continue
			if top_y < 0:
				top_y = v
			ext = maxf(ext, maxf(absf(float(u) - cx), absf(float(u) + 1.0 - cx)))
			sr += c.r
			sg += c.g
			sb += c.b
			cnt += 1
		raw[v] = ext
		row_col.append(Color(sr / float(cnt), sg / float(cnt), sb / float(cnt), 1.0) if cnt > 0 else Color(0, 0, 0, 0))
	var cloud := Cloud.new()
	if top_y < 0:
		return {"hair": cloud}
	_fill_empty_rows(row_col)
	var reach: PackedFloat32Array = _shell_radius(raw)
	var rng: KeyedRng = KeyedRng.for_keys(["hair_synth", seed_n, CustomHair.id_of(fr)])
	# Noise per column for the strand streaks of the unseen side.
	var streak: PackedFloat32Array = PackedFloat32Array()
	for i in range(96):
		streak.append(rng.next_float())
	var hem_noise: PackedFloat32Array = PackedFloat32Array()
	for i in range(96):
		hem_noise.append(rng.next_float())
	_front_shell(cloud, fr, reach)
	_back_shell(cloud, fr, reach, row_col, plan, top_y, streak, hem_noise)
	var tie := Cloud.new()
	_tie(tie, plan, row_col, reach, top_y)
	cloud.p.append_array(tie.p)
	cloud.n.append_array(tie.n)
	cloud.c.append_array(tie.c)
	return {"hair": cloud, "tie": tie}


## Rows with no painted pixel take the colour of the nearest row that has one.
static func _fill_empty_rows(row_col: Array[Color]) -> void:
	var last: Color = Color(0, 0, 0, 0)
	for v in range(row_col.size()):
		if row_col[v].a > 0.0:
			last = row_col[v]
		elif last.a > 0.0:
			row_col[v] = last
	last = Color(0, 0, 0, 0)
	for v in range(row_col.size() - 1, -1, -1):
		if row_col[v].a > 0.0:
			last = row_col[v]
		elif last.a > 0.0:
			row_col[v] = last


## Half width of the hair shell on every row: exactly the painted width (so the outermost painted
## cells sit on the side of the shell and no gap opens between front and back when seen from the
## side), never narrower than the skull on head rows. Below the head an empty row keeps the row above.
static func _shell_radius(raw: PackedFloat32Array) -> PackedFloat32Array:
	var h: int = raw.size()
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(h)
	var carry: float = 0.0
	for v in range(h):
		var r: float = raw[v]
		var y: float = float(v) + 0.5
		if y <= HEAD_END:
			r = maxf(r, _skull_hw(y) * 0.97)
		elif r < 0.5:
			r = carry
		carry = maxf(r, 0.0)
		out[v] = r
	return out


## Half width of the skull at row [param y].
static func _skull_hw(y: float) -> float:
	var t: float = (y - SK_CY) / SK_RY
	return SK_RX * sqrt(maxf(0.0, 1.0 - t * t))


## Depth of the shell on a head row whose half width is [param r].
static func _depth(r: float) -> float:
	return clampf(0.92 * r, 8.0, SK_RZ * 1.15)


## z of the body surface at ([param x], [param y]) below the head: the neck, then the shoulders.
static func _body_z(x: float, y: float) -> float:
	var t: float = clampf((y - NECK_TOP) / (BODY_TOP + 6.0 - NECK_TOP), 0.0, 1.0)
	var neck: float = sqrt(maxf(0.0, NECK_R * NECK_R - x * x))
	var torso: float = BODY_B * sqrt(maxf(0.0, 1.0 - (x / BODY_A) * (x / BODY_A)))
	return lerpf(neck, maxf(neck, torso), t)


## Light on a surface with normal [param n] seen in view space.
static func _lit(n: Vector3) -> float:
	return 0.72 + 0.5 * clampf(n.dot(LIGHT.normalized()), -0.25, 1.0)


## The painted pixels as the front of the shell.
static func _front_shell(cloud: Cloud, fr: Image, reach: PackedFloat32Array) -> void:
	var cx: float = CustomHair.FACE_CX
	for v in range(CustomHair.H):
		var r: float = reach[v]
		var d: float = _depth(r)
		for u in range(CustomHair.W):
			var col: Color = fr.get_pixel(u, v)
			if col.a < 0.5:
				continue
			var x0: float = float(u) - cx
			var x1: float = x0 + 1.0
			for sy in range(2):
				var y: float = float(v) + 0.25 + 0.5 * float(sy)
				if y <= HEAD_END and r > 0.5:
					var p0: float = asin(clampf(x0 / r, -0.999, 0.999))
					var p1: float = asin(clampf(x1 / r, -0.999, 0.999))
					var pm: float = (p0 + p1) * 0.5
					var arc: float = sqrt(r * r * cos(pm) * cos(pm) + d * d * sin(pm) * sin(pm)) * absf(p1 - p0)
					var m: int = clampi(int(ceil(arc / STEP)), 2, 28)
					for k in range(m):
						var ph: float = lerpf(p0, p1, (float(k) + 0.5) / float(m))
						var x: float = r * sin(ph)
						var z: float = d * cos(ph)
						var nrm: Vector3 = Vector3(x / (r * r), 0.0, z / (d * d)).normalized()
						cloud.add(Vector3(x, y, z), nrm, col)
				else:
					for sx in range(3):
						var x: float = x0 + (float(sx) + 0.5) / 3.0
						cloud.add(Vector3(x, y, _body_z(x, y) + 1.2), Vector3(0, 0, 1), col)


## The unseen half: the back of the head, the curtain behind the neck, with a ragged hem.
static func _back_shell(cloud: Cloud, fr: Image, reach: PackedFloat32Array, row_col: Array[Color], plan: Dictionary, top_y: int, streak: PackedFloat32Array, hem_noise: PackedFloat32Array) -> void:
	var back_len: float = float(plan["back_len"])
	var parting: String = str(plan["parting"])
	var part_x: float = 0.0 if parting == "center" else -3.5
	var curtain: bool = bool(plan["curtain"])
	var shade: float = float(plan["shade"])
	var streaks: float = float(plan["streaks"])
	var cx: float = CustomHair.FACE_CX
	var last_row: int = mini(CustomHair.H - 1, int(back_len) + 3)
	for v in range(top_y, last_row + 1):
		var r: float = reach[v]
		if r < 0.5:
			continue
		var base: Color = row_col[v]
		for sy in range(2):
			var y: float = float(v) + 0.25 + 0.5 * float(sy)
			if y <= HEAD_END:
				var d: float = _depth(r)
				var arc_total: float = PI * sqrt((r * r + d * d) * 0.5)
				var m: int = clampi(int(ceil(arc_total / STEP)), 6, 120)
				for k in range(m):
					var ph: float = -PI * 0.5 + PI * (float(k) + 0.5) / float(m)
					var x: float = r * sin(ph)
					if y > _hem(back_len, x, r, hem_noise):
						continue
					var z: float = -d * cos(ph)
					var nrm: Vector3 = Vector3(x / (r * r), 0.0, z / (d * d)).normalized()
					var col: Color = _back_color(fr, base, x, y, shade, streaks, streak, cx)
					if parting != "none" and y < float(top_y) + 14.0 and absf(x - part_x) < 0.8:
						col = Color(col.r * 0.5, col.g * 0.5, col.b * 0.5, 1.0)   # the parting: a dark line over the crown
					cloud.add(Vector3(x, y, z), Vector3(0, 0, 1), col)
			elif curtain:
				var depth: float = (NECK_R if y < BODY_TOP else BODY_B) + 1.6
				var rr: float = maxf(r, 9.5)
				var nx: int = int(ceil(rr * 2.0 / STEP))
				for k in range(nx):
					var x: float = -rr + rr * 2.0 * (float(k) + 0.5) / float(nx)
					if y > _hem(back_len, x, rr, hem_noise):
						continue
					cloud.add(Vector3(x, y, -depth), Vector3(0, 0, 1), _back_color(fr, base, x, y, shade, streaks, streak, cx))


## y of the ragged lower edge of the hair behind the head at column [param x].
static func _hem(back_len: float, x: float, r: float, hem_noise: PackedFloat32Array) -> float:
	var i: int = clampi(int((x + 24.0) * 2.0), 0, hem_noise.size() - 1)
	var edge: float = (x / maxf(r, 1.0)) * (x / maxf(r, 1.0)) * 3.0
	return back_len + (hem_noise[i] - 0.5) * 2.0 * HEM_WOBBLE - edge


## Colour of an unseen-side point: the row's hair colour, a third of the painted colour where there
## is one, darker by [param shade] and streaked up and down like strands.
static func _back_color(fr: Image, base: Color, x: float, y: float, shade: float, streaks: float, streak: PackedFloat32Array, cx: float) -> Color:
	var c: Color = base
	var u: int = clampi(int(x + cx), 0, CustomHair.W - 1)
	var v: int = clampi(int(y), 0, CustomHair.H - 1)
	var pc: Color = fr.get_pixel(u, v)
	if pc.a >= 0.5:
		c = c.lerp(pc, 0.35)
	var si: int = clampi(int((x + 24.0) * 2.0), 0, streak.size() - 1)
	var k: float = 1.0 - shade + (streak[si] - 0.5) * 0.45 * streaks
	return Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0), 1.0)


## A ponytail or a topknot, when the plan asks for one.
static func _tie(cloud: Cloud, plan: Dictionary, row_col: Array[Color], reach: PackedFloat32Array, top_y: int) -> void:
	var tie: String = str(plan["tie"])
	if tie == "none":
		return
	var base: Color = row_col[top_y]
	var vol: float = float(plan["volume"])
	if tie == "topknot":
		var rad: float = 4.2 + 1.6 * vol
		var cy: float = float(top_y) - rad * 0.55
		for a in range(36):
			for b in range(18):
				var th: float = TAU * float(a) / 36.0
				var ph: float = PI * (float(b) + 0.5) / 18.0
				var nrm: Vector3 = Vector3(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th))
				cloud.add(Vector3(nrm.x * rad, cy + nrm.y * rad, nrm.z * rad - 0.5), nrm, base)
	elif tie == "ponytail":
		var length: float = float(plan["tie_len"])
		var yc: float = SK_CY - 7.0
		var zc: float = -_depth(reach[clampi(int(yc), 0, CustomHair.H - 1)]) - 0.5
		var steps: int = int(length / STEP)
		for s in range(steps):
			var t: float = float(s) / float(steps)
			var rad: float = lerpf(3.0 + 1.2 * vol, 1.1, t)
			var cy: float = yc + t * length
			var cz: float = zc - 6.0 * sin(t * PI * 0.5)
			for a in range(14):
				var th: float = TAU * float(a) / 14.0
				var nrm: Vector3 = Vector3(cos(th), 0.0, sin(th))
				var shade: float = 1.0 - 0.18 * t + (float((s * 7 + a * 3) % 5) - 2.0) * 0.015
				cloud.add(Vector3(nrm.x * rad, cy, cz + nrm.z * rad), nrm, Color(base.r * shade, base.g * shade, base.b * shade, 1.0))


# ==============================================================================
# RENDER: the shell turned to one angle and flattened
# ==============================================================================

## The head, neck and torso as points that only hide hair behind them (never drawn).
static func _occluders() -> Cloud:
	var oc := Cloud.new()
	for i in range(100):
		var lat: float = PI * (float(i) + 0.5) / 100.0
		for j in range(200):
			var lon: float = TAU * float(j) / 200.0
			oc.add(Vector3(SK_RX * 0.97 * sin(lat) * cos(lon), SK_CY + SK_RY * 0.97 * cos(lat), SK_RZ * 0.97 * sin(lat) * sin(lon)), Vector3.ZERO, Color.BLACK)
	for yi in range(int((BODY_TOP + 4.0 - NECK_TOP) / 0.3)):
		for j in range(60):
			var lon: float = TAU * float(j) / 60.0
			oc.add(Vector3(NECK_R * cos(lon), NECK_TOP + float(yi) * 0.3, NECK_R * sin(lon)), Vector3.ZERO, Color.BLACK)
	for yi in range(int((float(CustomHair.H) - BODY_TOP) / 0.3)):
		for j in range(160):
			var lon: float = TAU * float(j) / 160.0
			oc.add(Vector3(BODY_A * cos(lon), BODY_TOP + float(yi) * 0.3, BODY_B * sin(lon)), Vector3.ZERO, Color.BLACK)
	return oc


## The shell [param hair] seen with the body turned by [param yaw] radians (0 = facing the viewer).
static func _render_view(hair: Cloud, occ: Cloud, yaw: float) -> Image:
	var w: int = CustomHair.W
	var h: int = CustomHair.H
	var cx: float = CustomHair.FACE_CX
	var ct: float = cos(yaw)
	var st: float = sin(yaw)
	var zo: PackedFloat32Array = PackedFloat32Array()
	zo.resize(w * h)
	zo.fill(-1.0e9)
	for i in range(occ.p.size()):
		var q: Vector3 = occ.p[i]
		var px: int = int(floor(q.x * ct + q.z * st + cx))
		var d: float = q.z * ct - q.x * st
		var py: int = int(floor(q.y + TILT * (q.z * (ct - 1.0) - q.x * st)))
		if px < 0 or px >= w or py < 0 or py >= h:
			continue
		var idx: int = py * w + px
		if d > zo[idx]:
			zo[idx] = d
	var zh: PackedFloat32Array = PackedFloat32Array()
	zh.resize(w * h)
	zh.fill(-1.0e9)
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for i in range(hair.p.size()):
		var q: Vector3 = hair.p[i]
		var px: int = int(floor(q.x * ct + q.z * st + cx))
		var d: float = q.z * ct - q.x * st
		var py: int = int(floor(q.y + TILT * (q.z * (ct - 1.0) - q.x * st)))
		if px < 0 or px >= w or py < 0 or py >= h:
			continue
		var idx: int = py * w + px
		if d < zo[idx] - 0.7 or d <= zh[idx]:
			continue
		zh[idx] = d
		var n0: Vector3 = hair.n[i]
		var nv: Vector3 = Vector3(n0.x * ct + n0.z * st, n0.y, n0.z * ct - n0.x * st)
		var k: float = clampf(_lit(nv) / _lit(n0), 0.72, 1.18)
		var c: Color = hair.c[i]
		img.set_pixel(px, py, Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0), 1.0))
	_fill_holes(img)
	return img


## Fills every empty pixel that has at least five painted neighbours with their average colour.
static func _fill_holes(img: Image) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var src: Image = img.duplicate()
	for v in range(1, h - 1):
		for u in range(1, w - 1):
			if src.get_pixel(u, v).a > 0.5:
				continue
			var n: int = 0
			var r: float = 0.0
			var g: float = 0.0
			var b: float = 0.0
			for dv in range(-1, 2):
				for du in range(-1, 2):
					if du == 0 and dv == 0:
						continue
					var c: Color = src.get_pixel(u + du, v + dv)
					if c.a > 0.5:
						n += 1
						r += c.r
						g += c.g
						b += c.b
			if n >= 5:
				img.set_pixel(u, v, Color(r / float(n), g / float(n), b / float(n), 1.0))
