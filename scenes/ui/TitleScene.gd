class_name TitleScene
extends Control
## The painted backdrop of the main menu: a side view of the life in the last save. The
## era picks how the settlement is built (rules.json eras[].settlement), the home biome
## picks the land and the sky, and the player's place in society picks what stands on the
## hill: a leader's settlement with its hall and banner, a worker's house with the tools
## of the job, or one family's house. Everything is drawn in code (CANON.md L13), from the
## world seed, so the same save always gives the same picture.

## Settlement styles a ruleset era can name in "settlement".
const STYLES: Array[String] = ["camp", "village", "town", "city"]
## How the land looks, by biome name (WorldGen.BIOME_NAMES); unknown biomes use "grass".
const BIOME_LAND: Dictionary = {
	"Hutan Tropis": "tropic", "Hutan Hujan Tropis": "tropic", "Kepulauan": "island",
	"Laut": "island", "Samudera": "island", "Hutan Beriklim Sedang": "temperate",
	"Padang Rumput": "grass", "Gurun": "desert", "Badlands": "desert", "Taiga": "taiga",
	"Tundra": "snow", "Kutub Es": "snow", "Pegunungan": "mountain",
}
## Palette per land: sky top, sky horizon, far hills, near forest, rock lit, rock shade,
## ground cover.
const PALETTES: Dictionary = {
	"tropic": ["#1f6fb8", "#a9dcef", "#6fa3b8", "#2f6b4a", "#8a7d6b", "#4f463d", "#4f8f3a"],
	"island": ["#1d74c2", "#b4e4f2", "#7fb2c4", "#2f7552", "#9a8a72", "#5a4c3f", "#5a9b42"],
	"temperate": ["#2a6db0", "#b7d8ea", "#7d9fb4", "#3d6b45", "#8b8174", "#4d4740", "#6a9a45"],
	"grass": ["#2c74bd", "#c4e2ee", "#8aaab8", "#557a3e", "#988a70", "#594f42", "#8aa84a"],
	"desert": ["#3a7cc0", "#f1d9b0", "#c7a07a", "#8b7a4a", "#c99a63", "#7a5233", "#b8955a"],
	"taiga": ["#2b5f9e", "#c3d6e4", "#7b93a8", "#22443a", "#7f7c78", "#43403e", "#4c6b45"],
	"snow": ["#3f6f9f", "#dbe6ee", "#9fb2c4", "#4a5e5e", "#9aa3ab", "#5b6168", "#e8eef2"],
	"mountain": ["#24619f", "#bcd5e6", "#6f8ca3", "#35593f", "#86807a", "#4a4642", "#65894a"],
}

## What is painted: {"seed", "settlement", "land", "role", "job"}.
var scene: Dictionary = {}
var _clouds: Control


## What to paint for the save whose metadata is [param meta] (GameManager.read_save_metadata),
## or for no save at all when it is empty: the first era, a tropical forest, one family.
static func describe(meta: Dictionary) -> Dictionary:
	var d: Dictionary = {"seed": int(meta.get("world_seed", 7)), "settlement": "camp",
		"land": "tropic", "role": "commoner", "job": ""}
	var eras: Array = Rulesets.rules().get("eras", [])
	var era_idx: int = int(meta.get("current_era", 0))
	if era_idx >= 0 and era_idx < eras.size():
		var style: String = str((eras[era_idx] as Dictionary).get("settlement", ""))
		d["settlement"] = style if style in STYLES else STYLES[clampi(era_idx, 0, STYLES.size() - 1)]
	var pop: Dictionary = meta.get("population", {})
	var player: Dictionary = pop.get("player", {})
	var villages: Dictionary = pop.get("villages", {})
	var home: Dictionary = villages.get(str(player.get("village", "")), {})
	if home.has("biome"):
		d["land"] = BIOME_LAND.get(str(home["biome"]), "grass")
	var me: String = str(player.get("character", ""))
	for id in villages:
		if me != "" and str((villages[id] as Dictionary).get("chief", "")) == me:
			d["role"] = "leader"
	var job: Dictionary = meta.get("job", {})
	if d["role"] != "leader" and str(job.get("job_id", "")) != "":
		d["role"] = "worker"
		d["job"] = str(job["job_id"])
	return d


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clouds = _Clouds.new()
	_clouds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clouds.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_clouds)
	resized.connect(queue_redraw)


## Paints [param d] (a [method describe] result).
func show_scene(d: Dictionary) -> void:
	scene = d
	if _clouds:
		(_clouds as _Clouds).seed_value = int(d.get("seed", 7))
		_clouds.queue_redraw()
	queue_redraw()


func _pal(i: int) -> Color:
	return Color(PALETTES.get(str(scene.get("land", "tropic")), PALETTES["tropic"])[i])


func _draw() -> void:
	if scene.is_empty():
		return
	var w: float = size.x
	var h: float = size.y
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("title:%d:%s" % [int(scene["seed"]), str(scene["land"])])
	var land: String = str(scene["land"])
	var sky_top: Color = _pal(0)
	var sky_low: Color = _pal(1)

	# Sky, and a soft sun high on the left: light comes from the left.
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([sky_top, sky_top.lerp(sky_low, 0.25), sky_low, sky_low]))
	var sun := Vector2(w * 0.2, h * 0.16)
	for i in 16:
		draw_circle(sun, h * (0.22 - i * 0.0115), Color(1, 0.97, 0.86, 0.022))
	draw_circle(sun, h * 0.035, Color(1, 0.98, 0.9, 0.9))

	var horizon: float = h * 0.66
	# Far land: sea with islands, mesas, or ranges (snow-capped in the mountains).
	if land == "island":
		draw_rect(Rect2(0, horizon - h * 0.02, w, h), sky_low.lerp(Color("#2a7fb5"), 0.7))
		for i in 4:
			var cx: float = rng.randf_range(0.35, 0.95) * w
			var iw: float = rng.randf_range(0.06, 0.16) * w
			_ridge(cx - iw, cx + iw, horizon - h * 0.02, rng.randf_range(0.03, 0.08) * h, 7, sky_low.lerp(_pal(2), 0.6), rng)
	else:
		var peak: float = 0.3 if land == "mountain" else 0.14
		_ridge(-20, w + 20, horizon, peak * h, 9, sky_low.lerp(_pal(2), 0.55), rng, land == "mountain" or land == "snow" or land == "taiga")
		_ridge(-20, w + 20, horizon + h * 0.03, peak * 0.6 * h, 12, sky_low.lerp(_pal(2), 0.9), rng)
		if land == "desert":
			for i in 3:
				_mesa(rng.randf_range(0.35, 0.9) * w, horizon + h * 0.02, rng.randf_range(0.05, 0.1) * w, rng.randf_range(0.06, 0.12) * h, _pal(5).lerp(sky_low, 0.35))

	# The forest (or open land) in rows that come nearer and darker towards the bottom.
	var dense: bool = land in ["tropic", "taiga", "temperate", "island", "mountain"]
	var rows: Array[float] = [0.05, 0.13, 0.24]
	for r in rows.size():
		var y0: float = horizon + h * rows[r]
		var haze: float = 0.45 - r * 0.18
		var col: Color = _pal(3).lerp(sky_low, haze).darkened(r * 0.08)
		draw_rect(Rect2(0, y0, w, h - y0), col)
		var x: float = -10.0
		while x < w + 20:
			var s: float = h * rng.randf_range(0.05, 0.085) * (1.0 + r * 0.45)
			_tree(Vector2(x, y0 + rng.randf_range(0, h * 0.015)), s, col.lerp(sky_low, rng.randf_range(0.0, 0.12)).darkened(rng.randf_range(0.0, 0.08)), rng)
			x += s * (0.55 if dense else 2.4)

	# The hill in front, low on the left, with the life of the save on top of it.
	var top := Vector2(w * 0.29, h * 0.56)
	var hill := PackedVector2Array([Vector2(-10, h + 10), Vector2(-10, h * 0.66), Vector2(w * 0.06, h * 0.62),
		Vector2(w * 0.13, h * 0.585), top + Vector2(-w * 0.1, h * 0.002), top + Vector2(w * 0.1, h * 0.006),
		Vector2(w * 0.46, h * 0.6), Vector2(w * 0.53, h * 0.68), Vector2(w * 0.58, h * 0.8), Vector2(w * 0.62, h * 0.92),
		Vector2(w * 0.64, h + 10)])
	_facets(hill, rng)
	var cover: Color = _pal(6)
	draw_colored_polygon(PackedVector2Array([Vector2(w * 0.11, h * 0.592), Vector2(w * 0.13, h * 0.585),
		top + Vector2(-w * 0.1, h * 0.002), top + Vector2(w * 0.1, h * 0.006), Vector2(w * 0.46, h * 0.6),
		Vector2(w * 0.43, h * 0.607), top + Vector2(w * 0.07, h * 0.03), top + Vector2(-w * 0.04, h * 0.022),
		top + Vector2(-w * 0.13, h * 0.03)]), cover)
	for i in 30:
		var tp := Vector2(rng.randf_range(0.02, 0.58) * w, rng.randf_range(0.62, 0.98) * h)
		if Geometry2D.is_point_in_polygon(tp, hill):
			_tuft(tp, h * 0.02, cover.darkened(0.2), rng)

	_paint_life(top, h * 0.15, rng)

	# Shade behind the menu and the footer, so the words stay readable on any sky.
	draw_polygon(PackedVector2Array([Vector2(w * 0.55, 0), Vector2(w, 0), Vector2(w, h), Vector2(w * 0.55, h)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.32), Color(0, 0, 0, 0.32), Color(0, 0, 0, 0)]))
	draw_polygon(PackedVector2Array([Vector2(0, h * 0.86), Vector2(w, h * 0.86), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.45)]))


# ------------------------------------------------------------------ land pieces

func _ridge(x0: float, x1: float, base: float, height: float, steps: int, col: Color, rng: RandomNumberGenerator, caps: bool = false) -> void:
	var pts := PackedVector2Array([Vector2(x0, base + 400)])
	var tops: Array[Vector2] = []
	for i in steps + 1:
		var px: float = lerpf(x0, x1, float(i) / steps)
		var py: float = base - height * (rng.randf_range(0.35, 1.0) if i % 2 == 1 else rng.randf_range(0.0, 0.45))
		pts.append(Vector2(px, py))
		tops.append(Vector2(px, py))
	pts.append(Vector2(x1, base + 400))
	draw_colored_polygon(pts, col)
	if caps:
		for i in range(1, tops.size() - 1):
			var p: Vector2 = tops[i]
			if p.y < base - height * 0.6:
				var a: Vector2 = tops[i - 1]
				var b: Vector2 = tops[i + 1]
				draw_colored_polygon(PackedVector2Array([p, p.lerp(a, 0.28), p.lerp(a, 0.2) + Vector2(4, 3), p.lerp(b, 0.24)]),
					Color(0.95, 0.97, 1.0, 0.9))


func _mesa(cx: float, base: float, half: float, height: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(cx - half, base), Vector2(cx - half * 0.7, base - height),
		Vector2(cx + half * 0.6, base - height), Vector2(cx + half, base)]), col)
	draw_colored_polygon(PackedVector2Array([Vector2(cx + half * 0.6, base - height), Vector2(cx + half, base),
		Vector2(cx + half * 0.75, base)]), col.darkened(0.2))


## The hill as low-poly rock: the shape is cut into triangles, and each face is shaded by
## how much it turns to the light (from the upper left), so it reads as broken stone.
func _facets(hill: PackedVector2Array, rng: RandomNumberGenerator) -> void:
	var pts := PackedVector2Array(hill)
	var bounds := Rect2(hill[0], Vector2.ZERO)
	for p in hill:
		bounds = bounds.expand(p)
	var tries: int = 0
	while pts.size() < hill.size() + 70 and tries < 600:
		tries += 1
		var c := Vector2(rng.randf_range(bounds.position.x, bounds.end.x), rng.randf_range(bounds.position.y, bounds.end.y))
		if Geometry2D.is_point_in_polygon(c, hill):
			pts.append(c)
	var tris: PackedInt32Array = Geometry2D.triangulate_delaunay(pts)
	var lit: Color = _pal(4)
	var shade: Color = _pal(5)
	var light := Vector2(-0.7, -0.7).normalized()
	for t in range(0, tris.size(), 3):
		var a: Vector2 = pts[tris[t]]
		var b: Vector2 = pts[tris[t + 1]]
		var c: Vector2 = pts[tris[t + 2]]
		var mid: Vector2 = (a + b + c) / 3.0
		if not Geometry2D.is_point_in_polygon(mid, hill):
			continue
		# A made-up face normal: each facet tilts its own way; the higher, the more light.
		var tilt := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 0.4)).normalized()
		var k: float = clampf(0.5 + 0.45 * tilt.dot(light) - (mid.y / size.y - 0.6) * 0.5, 0.0, 1.0)
		draw_colored_polygon(PackedVector2Array([a, b, c]), shade.lerp(lit, k))


func _tuft(p: Vector2, s: float, col: Color, rng: RandomNumberGenerator) -> void:
	for i in 3:
		var dx: float = (i - 1) * s * 0.35
		draw_colored_polygon(PackedVector2Array([p + Vector2(dx - s * 0.12, 0), p + Vector2(dx + rng.randf_range(-0.3, 0.3) * s, -s * rng.randf_range(0.7, 1.2)),
			p + Vector2(dx + s * 0.12, 0)]), col)


## One tree of the land's kind, standing on [param p], about [param s] tall.
func _tree(p: Vector2, s: float, col: Color, rng: RandomNumberGenerator) -> void:
	match str(scene["land"]):
		"taiga", "mountain":
			for i in 3:
				var y: float = p.y - s * (0.25 + i * 0.28)
				var hw: float = s * (0.32 - i * 0.08)
				draw_colored_polygon(PackedVector2Array([Vector2(p.x - hw, y + s * 0.3), Vector2(p.x, y - s * 0.12), Vector2(p.x + hw, y + s * 0.3)]), col)
		"snow":
			if rng.randf() < 0.3:
				draw_colored_polygon(PackedVector2Array([Vector2(p.x - s * 0.2, p.y), Vector2(p.x, p.y - s * 0.7), Vector2(p.x + s * 0.2, p.y)]), col)
		"desert":
			draw_rect(Rect2(p.x - s * 0.04, p.y - s * 0.5, s * 0.08, s * 0.5), col)
			draw_rect(Rect2(p.x - s * 0.2, p.y - s * 0.35, s * 0.16, s * 0.06), col)
			draw_rect(Rect2(p.x - s * 0.2, p.y - s * 0.45, s * 0.06, s * 0.14), col)
		"grass":
			draw_rect(Rect2(p.x - s * 0.03, p.y - s * 0.55, s * 0.06, s * 0.55), col.darkened(0.2))
			draw_colored_polygon(PackedVector2Array([Vector2(p.x - s * 0.45, p.y - s * 0.5), Vector2(p.x - s * 0.2, p.y - s * 0.72),
				Vector2(p.x + s * 0.25, p.y - s * 0.74), Vector2(p.x + s * 0.45, p.y - s * 0.52)]), col)
		_:
			if rng.randf() < 0.3:
				# A palm: a bent trunk and drooping fronds.
				var crown := p + Vector2(s * 0.15, -s * 1.1)
				draw_line(p, crown, col.darkened(0.2), maxf(2.0, s * 0.06))
				for a in [-2.6, -2.0, -1.2, -0.5, 0.1]:
					var tip: Vector2 = crown + Vector2(cos(a), sin(a) + 0.9).normalized() * s * 0.5
					draw_colored_polygon(PackedVector2Array([crown, tip, crown + Vector2(0, s * 0.05)]), col)
			else:
				for i in 3:
					draw_circle(p + Vector2((i - 1) * s * 0.22, -s * (0.55 + (0.15 if i == 1 else 0.0))), s * 0.32, col)
				draw_circle(p + Vector2(0, -s * 0.95), s * 0.25, col.lightened(0.06))


# ------------------------------------------------------------------ the life on the hill

## What stands on the hill: decided by the role in the save.
func _paint_life(top: Vector2, s: float, rng: RandomNumberGenerator) -> void:
	var style: String = str(scene["settlement"])
	match str(scene["role"]):
		"leader":
			var n: int = 2 + STYLES.find(style)
			for i in n:
				var side: float = -1.0 if i % 2 == 0 else 1.0
				var off: float = (1.1 + (i / 2) * 0.85) * s * side
				_house(style, top + Vector2(off, s * 0.03 + absf(off) * 0.06), s * 0.62, rng)
			_hall(style, top, s)
			_banner(top + Vector2(s * 0.95, -s * 0.05), s)
			if style in ["town", "city"]:
				_wall(top, s, style == "city")
		"worker":
			_house(style, top + Vector2(-s * 0.35, 0), s * 0.8, rng)
			_job_props(top + Vector2(s * 0.75, s * 0.06), s * 0.55)
		_:
			_house(style, top, s, rng)
			_fire(top + Vector2(s * 0.85, s * 0.03), s * 0.25)


## One house in the era's way of building, standing on [param p], about [param s] tall.
func _house(style: String, p: Vector2, s: float, _rng: RandomNumberGenerator) -> void:
	var wall := Color("#a27a52")
	var wall_shade := Color("#6e4f33")
	var thatch := Color("#c8a15a")
	var thatch_shade := Color("#8a6a35")
	var dark := Color("#2c2118")
	match style:
		"camp":
			# A dome of branches and leaves.
			var pts := PackedVector2Array()
			for i in 13:
				var a: float = PI + PI * i / 12.0
				pts.append(p + Vector2(cos(a) * s * 0.6, sin(a) * s * 0.55))
			draw_colored_polygon(pts, thatch)
			var shade := PackedVector2Array([p])
			for i in range(6, 13):
				var a: float = PI + PI * i / 12.0
				shade.append(p + Vector2(cos(a) * s * 0.6, sin(a) * s * 0.55))
			draw_colored_polygon(shade, thatch_shade)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 0.13, 0), p + Vector2(-s * 0.1, -s * 0.25),
				p + Vector2(s * 0.1, -s * 0.25), p + Vector2(s * 0.13, 0)]), dark)
		"village", "town":
			# A house on posts (rumah panggung) with a steep roof; a town house has upswept ends.
			var fy: float = p.y - s * 0.3
			for px in [-0.4, -0.13, 0.13, 0.4]:
				draw_rect(Rect2(p.x + px * s - s * 0.025, fy, s * 0.05, s * 0.3), wall_shade)
			draw_rect(Rect2(p.x - s * 0.48, fy - s * 0.04, s * 0.96, s * 0.05), wall_shade)
			draw_rect(Rect2(p.x - s * 0.42, fy - s * 0.38, s * 0.84, s * 0.34), wall)
			draw_rect(Rect2(p.x + s * 0.12, fy - s * 0.38, s * 0.3, s * 0.34), wall_shade)
			draw_rect(Rect2(p.x - s * 0.1, fy - s * 0.3, s * 0.14, s * 0.26), dark)
			var ry: float = fy - s * 0.38
			var lift: float = s * 0.22 if style == "town" else 0.0
			draw_colored_polygon(PackedVector2Array([Vector2(p.x - s * 0.68, ry + s * 0.05 - lift), Vector2(p.x - s * 0.3, ry - s * 0.4),
				Vector2(p.x + s * 0.3, ry - s * 0.4), Vector2(p.x + s * 0.68, ry + s * 0.05 - lift), Vector2(p.x + s * 0.5, ry + s * 0.04),
				Vector2(p.x - s * 0.5, ry + s * 0.04)]), thatch)
			draw_colored_polygon(PackedVector2Array([Vector2(p.x, ry - s * 0.4), Vector2(p.x + s * 0.3, ry - s * 0.4),
				Vector2(p.x + s * 0.68, ry + s * 0.05 - lift), Vector2(p.x + s * 0.5, ry + s * 0.04), Vector2(p.x, ry + s * 0.04)]), thatch_shade)
		_:
			# City: a stone base, timber walls, and a roof in two tiers.
			var stone := Color("#9b9286")
			draw_rect(Rect2(p.x - s * 0.5, p.y - s * 0.16, s, s * 0.16), stone)
			draw_rect(Rect2(p.x + s * 0.15, p.y - s * 0.16, s * 0.35, s * 0.16), stone.darkened(0.25))
			draw_rect(Rect2(p.x - s * 0.4, p.y - s * 0.5, s * 0.8, s * 0.34), wall)
			draw_rect(Rect2(p.x + s * 0.12, p.y - s * 0.5, s * 0.28, s * 0.34), wall_shade)
			draw_rect(Rect2(p.x - s * 0.08, p.y - s * 0.42, s * 0.14, s * 0.26), dark)
			var tile := Color("#7a3b2a")
			for t in 2:
				var by: float = p.y - s * (0.5 + t * 0.26)
				var hw: float = s * (0.62 - t * 0.2)
				draw_colored_polygon(PackedVector2Array([Vector2(p.x - hw, by), Vector2(p.x - hw * 0.55, by - s * 0.24),
					Vector2(p.x + hw * 0.55, by - s * 0.24), Vector2(p.x + hw, by)]), tile)
				draw_colored_polygon(PackedVector2Array([Vector2(p.x, by - s * 0.24), Vector2(p.x + hw * 0.55, by - s * 0.24),
					Vector2(p.x + hw, by), Vector2(p.x, by)]), tile.darkened(0.25))


## The leader's hall: the largest building, raised on a stepped base from the town era on.
func _hall(style: String, p: Vector2, s: float) -> void:
	var base := Color("#8d8478")
	if style in ["town", "city"]:
		for i in 3:
			var hw: float = s * (0.85 - i * 0.15)
			draw_rect(Rect2(p.x - hw, p.y - s * 0.09 * (i + 1), hw * 2, s * 0.09), base.darkened(i * 0.06))
		_house(style, p + Vector2(0, -s * 0.27), s * 1.35, null)
	elif style == "village":
		_house(style, p, s * 1.4, null)
	else:
		_house(style, p, s * 1.15, null)
		# A carved pole beside the chief's hut.
		draw_rect(Rect2(p.x - s * 0.95, p.y - s * 0.9, s * 0.08, s * 0.9), Color("#5c4128"))
		draw_rect(Rect2(p.x - s * 1.0, p.y - s * 0.9, s * 0.18, s * 0.1), Color("#8c2f24"))


## A red banner on a pole: the mark of the one who leads.
func _banner(p: Vector2, s: float) -> void:
	draw_line(p, p + Vector2(0, -s * 1.5), Color("#3a2a1c"), maxf(2.0, s * 0.03))
	var top := p + Vector2(0, -s * 1.5)
	draw_colored_polygon(PackedVector2Array([top, top + Vector2(s * 0.36, s * 0.05), top + Vector2(s * 0.32, s * 0.2), top + Vector2(0, s * 0.22)]), Color("#b23a32"))


## A palisade (town) or a stone wall (city) in front of the settlement.
func _wall(p: Vector2, s: float, stone: bool) -> void:
	var col := Color("#8f877c") if stone else Color("#7a5634")
	var y: float = p.y + s * 0.12
	var x0: float = p.x - s * 2.6
	var x1: float = p.x + s * 2.6
	if stone:
		draw_rect(Rect2(x0, y - s * 0.28, x1 - x0, s * 0.28), col)
		var x: float = x0
		while x < x1:
			draw_rect(Rect2(x, y - s * 0.36, s * 0.12, s * 0.08), col)
			x += s * 0.24
		draw_rect(Rect2(p.x - s * 0.18, y - s * 0.24, s * 0.36, s * 0.24), Color("#2c2118"))
	else:
		var x: float = x0
		while x < x1:
			if absf(x - p.x) > s * 0.2:
				draw_colored_polygon(PackedVector2Array([Vector2(x, y), Vector2(x, y - s * 0.3), Vector2(x + s * 0.04, y - s * 0.36),
					Vector2(x + s * 0.08, y - s * 0.3), Vector2(x + s * 0.08, y)]), col)
			x += s * 0.1


## The tools of the player's job beside their house.
func _job_props(p: Vector2, s: float) -> void:
	var wood := Color("#8a5f3a")
	match str(scene["job"]):
		"penebang":
			for i in 3:
				draw_circle(p + Vector2(i * s * 0.26 - s * 0.26, -s * 0.12), s * 0.13, wood)
				draw_circle(p + Vector2(i * s * 0.26 - s * 0.26, -s * 0.12), s * 0.07, Color("#c79a63"))
			draw_circle(p + Vector2(0, -s * 0.34), s * 0.13, wood)
			draw_circle(p + Vector2(0, -s * 0.34), s * 0.07, Color("#c79a63"))
		"penambang":
			for i in 5:
				draw_circle(p + Vector2((i % 3) * s * 0.2 - s * 0.2, -s * (0.08 + (i / 3) * 0.16)), s * 0.12, Color("#8e8a84").darkened(i * 0.05))
		"petani":
			for i in 5:
				var x: float = p.x - s * 0.5 + i * s * 0.25
				draw_line(Vector2(x, p.y), Vector2(x, p.y - s * 0.4), Color("#6f9a3a"), 3.0)
				draw_circle(Vector2(x, p.y - s * 0.42), s * 0.06, Color("#d8b44a"))
		"pemburu":
			draw_line(p + Vector2(-s * 0.4, 0), p + Vector2(-s * 0.4, -s * 0.6), wood, 3.0)
			draw_line(p + Vector2(s * 0.4, 0), p + Vector2(s * 0.4, -s * 0.6), wood, 3.0)
			draw_line(p + Vector2(-s * 0.45, -s * 0.55), p + Vector2(s * 0.45, -s * 0.55), wood, 3.0)
			draw_rect(Rect2(p.x - s * 0.1, p.y - s * 0.55, s * 0.2, s * 0.3), Color("#9c6a4a"))
		_:
			draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 0.2, 0), p + Vector2(-s * 0.26, -s * 0.3),
				p + Vector2(s * 0.26, -s * 0.3), p + Vector2(s * 0.2, 0)]), Color("#b68a4e"))


## A small fire with a rising thread of smoke.
func _fire(p: Vector2, s: float) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 0.3, 0), p + Vector2(0, -s * 0.7), p + Vector2(s * 0.3, 0)]), Color("#e2762c"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 0.14, 0), p + Vector2(0, -s * 0.38), p + Vector2(s * 0.14, 0)]), Color("#f6c35a"))
	for i in 5:
		draw_circle(p + Vector2(sin(i * 1.3) * s * 0.3 + i * s * 0.2, -s * (1.0 + i * 0.6)), s * (0.2 + i * 0.06), Color(0.9, 0.9, 0.92, 0.32 - i * 0.05))


# ------------------------------------------------------------------ clouds

## Clouds that drift slowly to the right; only this layer redraws each frame.
class _Clouds extends Control:
	var seed_value: int = 7
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("clouds:%d" % seed_value)
		var w: float = size.x
		var h: float = size.y
		for i in 6:
			var base_x: float = rng.randf_range(0.0, 1.0) * (w + 400)
			var y: float = rng.randf_range(0.08, 0.5) * h
			var s: float = rng.randf_range(0.04, 0.08) * h
			var speed: float = rng.randf_range(4.0, 10.0)
			var x: float = fposmod(base_x + _t * speed, w + 400) - 200
			var white := Color(1, 1, 1, 0.95)
			var lifts: Array[float] = [0.0, 0.3, 0.6, 0.3, 0.0]
			for k in 5:
				var r: float = s * (1.0 - absf(k - 2) * 0.18)
				draw_circle(Vector2(x + (k - 2) * s * 0.9, y - s * lifts[k]), r, white)
			draw_rect(Rect2(x - s * 2.44, y - s * 0.1, s * 4.88, s * 0.74), white)
			draw_rect(Rect2(x - s * 2.44, y + s * 0.44, s * 4.88, s * 0.2), Color(0.85, 0.89, 0.95, 0.95))
