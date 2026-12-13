class_name TerrainEdits
extends RefCounted
## What people can do to the ground, tile by tile: dig a ditch, heap a mound, till a field,
## plant a sapling, tread a road, fence a pen (rules.json "terrain_edits"). Rules only; the world stores the edits and
## draws them (WorldEnvironment).
##
## - A ditch next to water fills with water and carries it on to every ditch it touches, so
##   a ditch dug from a river is irrigation (Fertility counts it as fresh water).
## - A mound heaped on a ditch fills the ditch back in; a ditch dug in a mound levels it.
## - A field takes seed and grows a crop. How fast and how much depend on how fertile the
##   tile is.
## - A sapling becomes a tree after its "grow_days".
##
## An edit is a Dictionary: {"k": kind, "d": game day it was made, "w": filled with water
## (ditches only), "f": fertility when sown (fields only)}.
## Pure functions, no Node.
##
## Runs as: static helper class, never instanced.
## Uses: nothing directly (Fertility supplies the irrigation meaning when callers read a wet ditch).
## Used by: scenes/world/WorldEnvironment.gd (stores and applies edits, ripens crops), scenes/world/TerrainEditArt.gd (draws them),
##          scenes/player/Chief.gd (the dig/till/plant actions), autoload/Rulesets.gd (loads and validates), autoload/VillageDiplomacyManager.gd.
## Add here: new kinds of ground work and their rules (can it be done here, what it becomes, growth timing).
## Not here: how an edit looks -> scenes/world/TerrainEditArt.gd; where edits are stored and saved -> scenes/world/WorldEnvironment.gd.

## Edit kinds (ids are Indonesian, they are stored in saves): ditch, mound, field, sapling, road, fence.
const KINDS: Array[String] = ["parit", "gundukan", "ladang", "bibit", "jalan", "pagar"]
## Fallback rules per kind; rules.json "terrain_edits" overrides keys. label: button text (player-facing),
## era_min: first era allowed, seed: resources spent, grow_days: days to ripen/grow, yield: food of a ripe field at fertility 1.
const DEFAULTS: Dictionary = {
	"parit": {"label": "Gali Parit", "era_min": 0},
	"gundukan": {"label": "Timbun Tanah", "era_min": 0},
	"ladang": {"label": "Garap Ladang", "era_min": 2, "seed": {"makanan": 1}, "grow_days": 60, "yield": 8},
	"bibit": {"label": "Tanam Pohon", "era_min": 0, "seed": {"makanan": 1}, "grow_days": 240},
	"jalan": {"label": "Buat Jalan", "era_min": 0},
	"pagar": {"label": "Pasang Pagar", "era_min": 1, "seed": {"kayu": 2}},
}
## Terrain codes (WorldEnvironment): open ground and forest floor can be worked.
const WORKABLE_CODES: Array[int] = [0, 1, 3]
## Terrain codes that hold water a ditch can draw from.
const WATER_CODES: Array[int] = [4, 5, 6, 11, 12, 13]
## Crop stages a field shows.
const STAGES: Array[String] = ["benih", "tunas", "muda", "masak"]


## The rules of [param kind], rules.json "terrain_edits" over DEFAULTS.
static func def(kind: String, own: Variant) -> Dictionary:
	# Start from the built-in rules, then overlay the ruleset's own keys.
	var out: Dictionary = (DEFAULTS.get(kind, {}) as Dictionary).duplicate(true)
	if own is Dictionary and (own as Dictionary).get(kind, null) is Dictionary:
		for k in own[kind]:
			out[k] = own[kind][k]
	return out


## Why [param kind] cannot be done on a tile, "" when it can. [param code] is the tile's
## terrain code without edits, [param existing] its edit ({} for none), [param era] the
## doer's era.
static func refusal(kind: String, code: int, existing: Dictionary, era: int, own: Variant) -> String:
	# Checks run in order: unknown kind, era, terrain, then what the tile already holds.
	if not kind in KINDS:
		return "Tidak dikenal."
	var d: Dictionary = def(kind, own)
	if era < int(d.get("era_min", 0)):
		return "%s belum dikenal di zaman ini." % str(d["label"])
	if not code in WORKABLE_CODES:
		return "Tanah di sini tidak bisa digarap." if not code in WATER_CODES else "Itu air."
	var have: String = str(existing.get("k", ""))
	# What may not be stacked on what: a field/sapling/fence needs an empty tile; a road may replace only a mound.
	match kind:
		"parit":
			if have in ["parit", "ladang", "bibit"]:
				return "Sudah ada %s di sini." % _name(have)
		"gundukan":
			if have in ["gundukan", "ladang", "bibit"]:
				return "Sudah ada %s di sini." % _name(have)
		"ladang", "bibit", "pagar":
			if have != "":
				return "Sudah ada %s di sini." % _name(have)
		"jalan":
			if have != "" and have != "gundukan":
				return "Sudah ada %s di sini." % _name(have)
	return ""


## The tile's edit after [param kind] is done on it on [param day]: {} when the work undoes
## what was there (a mound on a ditch, a ditch in a mound).
static func apply(kind: String, existing: Dictionary, day: int, fertility: float) -> Dictionary:
	var have: String = str(existing.get("k", ""))
	if (kind == "gundukan" and have == "parit") or (kind == "parit" and have == "gundukan") or (kind == "jalan" and have == "gundukan"):
		return {}
	# Fresh edit record; ditches start dry (wet_ditches() decides later), fields remember fertility at sowing.
	var e: Dictionary = {"k": kind, "d": day}
	if kind == "parit":
		e["w"] = false
	if kind == "ladang":
		e["f"] = snappedf(fertility, 0.01)
	return e


## Which ditch tiles hold water: every ditch in [param ditches] (tile -> true) connected,
## through other ditches, to a tile [param is_water] (Callable Vector2i -> bool, natural
## water only) says is water. Returns tile -> true for the wet ones.
static func wet_ditches(ditches: Dictionary, is_water: Callable) -> Dictionary:
	# Seed the flood fill with ditches that touch natural water.
	var wet: Dictionary = {}
	var queue: Array[Vector2i] = []
	for t in ditches:
		for n in _around(t):
			if not ditches.has(n) and is_water.call(n):
				wet[t] = true
				queue.append(t)
				break
	# Spread water from wet ditches to every ditch they touch.
	while not queue.is_empty():
		var t: Vector2i = queue.pop_back()
		for n in _around(t):
			if ditches.has(n) and not wet.has(n):
				wet[n] = true
				queue.append(n)
	return wet


## Days a crop takes on ground of [param fertility]: the base "grow_days", longer on poor
## ground (half again as long at 0.5, three times at 0).
static func crop_days(fertility: float, d: Dictionary) -> int:
	return int(round(float(d.get("grow_days", 60)) / (0.33 + 0.67 * clampf(fertility, 0.0, 1.0))))


## Growth stage index (STAGES) of a field sown on [param sown] at [param day].
static func crop_stage(e: Dictionary, day: int, d: Dictionary) -> int:
	var days: int = maxi(crop_days(float(e.get("f", 0.5)), d), 1)
	var age: int = day - int(e.get("d", day))
	return clampi(int(floor(float(age) * 3.0 / float(days))), 0, 3)


## Food a ripe field gives: "yield" times fertility, at least 1.
static func crop_yield(e: Dictionary, d: Dictionary) -> int:
	return maxi(1, int(round(float(d.get("yield", 8)) * float(e.get("f", 0.5)))))


## True when a sapling planted as [param e] has grown into a tree by [param day].
static func sapling_grown(e: Dictionary, day: int, d: Dictionary) -> bool:
	return day - int(e.get("d", day)) >= int(d.get("grow_days", 240))


## Problems in rules.json "terrain_edits" [param d]; empty when usable.
static func validate(d: Variant) -> Array[String]:
	var errs: Array[String] = []
	if d == null:
		return errs
	if not d is Dictionary:
		return ["rules.json: terrain_edits: must be an object"]
	for kind in d:
		if not kind in KINDS:
			errs.append("rules.json: terrain_edits.%s: one of %s" % [kind, ", ".join(KINDS)])
			continue
		if not d[kind] is Dictionary:
			errs.append("rules.json: terrain_edits.%s: must be an object" % kind)
			continue
		for k in d[kind]:
			if not k in ["label", "era_min", "seed", "grow_days", "yield"]:
				errs.append("rules.json: terrain_edits.%s.%s: unknown key" % [kind, k])
			elif k == "label" and not d[kind][k] is String:
				errs.append("rules.json: terrain_edits.%s.label: text" % kind)
			elif k == "seed" and not d[kind][k] is Dictionary:
				errs.append("rules.json: terrain_edits.%s.seed: resource -> amount" % kind)
			elif k in ["era_min", "grow_days", "yield"] and not (d[kind][k] is int or d[kind][k] is float):
				errs.append("rules.json: terrain_edits.%s.%s: a number" % [kind, k])
	return errs


## Player-facing noun for [param kind], used in refusal messages.
static func _name(kind: String) -> String:
	return {"parit": "parit", "gundukan": "gundukan", "ladang": "ladang", "bibit": "bibit pohon", "jalan": "jalan", "pagar": "pagar"}.get(kind, kind)


## The four neighbours of tile [param t] (no diagonals).
static func _around(t: Vector2i) -> Array[Vector2i]:
	return [t + Vector2i.LEFT, t + Vector2i.RIGHT, t + Vector2i.UP, t + Vector2i.DOWN]
