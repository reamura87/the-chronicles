class_name VillageGrowth
extends RefCounted
## How a village of the world grows on its own (rules.json "village_growth"): every few
## days its people gather what their livelihood gives, harvest their ripe fields, and put
## what they have into the next work their village needs.
##
## What comes first depends on how they live (Fertility.livelihood):
## - farmers till fields, then dig a ditch from the nearest water to them;
## - herders fence a pen and keep animals in it;
## - everyone treads a road out of the village, and builds houses for its people and a
##   granary for its harvest once they have the wood and stone for it.
##
## From "grid_era" a village lays itself out as a street grid (like the zoning of a city
## builder): a plaza block in the middle, roads 5 tiles wide round every block, and houses
## standing side by side on lots that front the road below their block. When every open
## block is full the village opens the next block out, nearest first, and lays its roads.
## Fields and pens move outside the blocks the grid keeps for itself.
##
## A village the player leads is never grown here: the player decides what it builds.
## Rules only, no Node: VillageDiplomacyManager places the work in the world.
##
## Runs as: static helper class, never instanced (rules only, no Node).
## Uses: Fertility (livelihood is decided there and passed in).
## Used by: autoload/VillageDiplomacyManager.gd (runs the growth step and places the work in the world),
##          scenes/world/WorldEnvironment.gd (field/ditch placement helpers), autoload/Rulesets.gd (loads and validates).
## Add here: new kinds of village project (add to PROJECTS and choose()), new growth numbers (DEFAULTS), tile-planning helpers.
## Not here: placing buildings and nodes in the scene -> autoload/VillageDiplomacyManager.gd; the ground edits themselves -> sim/world/terrain_edits.gd.

## Fallback settings; rules.json "village_growth" overrides any key. Resource ids are Indonesian (makanan food, kayu wood, batu stone).
## Distances are tiles unless marked px.
const DEFAULTS: Dictionary = {
	# Days between growth steps.
	"every_days": 15,
	# Working people = people_base + people_per_era * era.
	"people_base": 3,
	"people_per_era": 1,
	# Resources gathered per person per step, by livelihood.
	"income": {
		"farm": {"makanan": 1, "kayu": 2, "batu": 1},
		"herd": {"makanan": 2, "kayu": 2, "batu": 1},
		"forage": {"makanan": 2, "kayu": 2, "batu": 1},
	},
	# Stock a freshly seen village starts with.
	"start_stock": {"kayu": 20, "batu": 10, "makanan": 20},
	# Fields: [min, max] distance from the village centre; fields wanted per person; fields started per step; plan size (tiles);
	# and the weights of plan_fields() scoring (water pull, ring pull, random ragged edge).
	"field_ring": [12, 18],
	"fields_per_person": 3,
	"fields_per_step": 5,
	"field_plan": 60,
	"field_water_pull": 1.0,
	"field_ring_pull": 0.15,
	"field_ragged": 1.5,
	# Ditch: max distance searched for water; tiles dug per step.
	"ditch_reach": 20,
	"ditch_per_step": 6,
	# Road out of the village: length and tiles laid per step.
	"road_len": 14,
	"road_per_step": 6,
	# Herders' pen: distance from centre, size [w, h] in tiles, animals kept.
	"pen_ring": 13,
	"pen_size": [7, 5],
	"pen_animals": 4,
	# Houses: [min, max] ring distance, people housed per house, cap, and the house building id per era (key = era).
	"house_ring": [9, 12],
	"people_per_house": 2,
	"max_houses": 6,
	"houses": {"0": "rumah_purba", "1": "gubuk_kayu", "2": "rumah_panggung", "3": "rumah_joglo"},
	## From this era the village is a town: a paved plaza, streets out in four directions,
	## more houses, and civic buildings (statues, market, academy...) it raises itself.
	"town_era": 4,
	## From this era roads are laid in stone (cobbles) instead of trodden earth.
	"stone_road_era": 5,
	## Tiles of street a town lays, over all four directions.
	"town_road_len": 26,
	"town_max_houses": 10,
	## How far round a town's centre trees and rocks are cleared when it becomes a town (px).
	"town_clear_radius": 420.0,
	## Civic buildings a town raises, by the era that adds them (an id listed twice is built twice).
	"civic": {},
	## What the town pays from its own stock for each civic building.
	"civic_cost": {},
	## Buildings that already stand in a town of an era when it is first seen: [id, x, y]
	## around the plaza centre.
	"town_layout": {},
	## Street grid (tiles): from this era the village is laid out in blocks; road corridor
	## width (its middle "grid_road_lanes" are paved road, the rest a cleared verge); block
	## length along the road and depth from the road back; gap between neighbouring lots;
	## corridor tiles laid per step; and how many rings of blocks round the plaza it may fill.
	"grid_era": 2,
	"grid_road_width": 5,
	"grid_road_lanes": 3,
	"grid_block_len": 38,
	"grid_block_depth": 17,
	"grid_lot_gap": 3,
	"grid_road_per_step": 90,
	"grid_rings": 2,
	## Tiles south of a block's front road kept clear of trees (tall crowns hide the houses).
	"grid_clear_south": 10,
	## Houses a grid village already has when the player first sees it.
	"grid_seed_houses": 3,
	# Granary: building id, first era, and fields needed before it is built.
	"granary": "lumbung_desa",
	"granary_era": 1,
	"granary_fields": 8,
	# Max projects chosen by choose() per step.
	"projects_per_step": 2,
	# How far (px) villagers gather resources from, and the cap of stock per resource.
	"gather_reach": 420.0,
	"gather_cap": {"kayu": 120, "batu": 80, "makanan": 80},
}
## The work a village can take up, in the order it weighs them.
const PROJECTS: Array[String] = ["fields", "pen", "ditch", "road", "house", "granary", "civic"]


## Settings from rules.json "village_growth" [param own], defaults filled in.
static func settings(own: Variant) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	if own is Dictionary:
		for k in own:
			out[k] = own[k]
	return out


## How many working people a village of [param era] has.
static func people(era: int, s: Dictionary) -> int:
	return int(s["people_base"]) + int(s["people_per_era"]) * maxi(era, 0)


## What [param n] people living by [param livelihood] gather in one step.
static func income(livelihood: String, n: int, s: Dictionary) -> Dictionary:
	var per: Dictionary = (s["income"] as Dictionary).get(livelihood, {})
	var out: Dictionary = {}
	for k in per:
		out[k] = int(per[k]) * n
	return out


## The house a village of [param era] builds ("houses" by era, the latest era named).
static func house_for(era: int, s: Dictionary) -> String:
	var best: String = ""
	for e in range(0, era + 1):
		best = str((s["houses"] as Dictionary).get(str(e), best))
	return best


## True when a village of [param era] is a town (rules "town_era").
static func is_town(era: int, s: Dictionary) -> bool:
	return era >= int(s["town_era"])


## How many houses a village of [param era] builds at most.
static func max_houses(era: int, s: Dictionary) -> int:
	return int(s["town_max_houses"]) if is_town(era, s) else int(s["max_houses"])


## The civic building a town of [param era] raises next, given the ids it has [param built]
## (each id counted); "" when it has all its eras call for.
static func next_civic(era: int, built: Array, s: Dictionary) -> String:
	var have: Dictionary = {}
	for id in built:
		have[str(id)] = int(have.get(str(id), 0)) + 1
	var want: Dictionary = {}
	for e in range(0, era + 1):
		for id in (s["civic"] as Dictionary).get(str(e), []):
			want[str(id)] = int(want.get(str(id), 0)) + 1
			if int(have.get(str(id), 0)) < int(want[str(id)]):
				return str(id)
	return ""


## The buildings a town of [param era] already has when first seen: [{"id", "offset"}].
static func town_layout(era: int, s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var best: Array = []
	for e in range(0, era + 1):
		best = (s["town_layout"] as Dictionary).get(str(e), best)
	for row in best:
		out.append({"id": str(row[0]), "offset": Vector2(float(row[1]), float(row[2]))})
	return out


## A building cost as a village pays it: a village keeps only wood, stone and food, so fibre
## and resin count as wood, clay as stone and coin as food (what it trades for them).
static func village_cost(cost: Dictionary) -> Dictionary:
	var as_stock: Dictionary = {"serat": "kayu", "getah": "kayu", "kulit": "kayu", "tanah_liat": "batu", "batu_api": "batu", "tulang": "batu", "koin": "makanan"}
	var out: Dictionary = {}
	for k in cost:
		var key: String = str(as_stock.get(str(k), str(k)))
		if not key in ["kayu", "batu", "makanan"]:
			key = "kayu"
		out[key] = int(out.get(key, 0)) + int(cost[k])
	return out


## True when [param stock] holds at least every amount in [param cost] (resource -> amount).
static func can_afford(stock: Dictionary, cost: Dictionary) -> bool:
	for k in cost:
		if int(stock.get(k, 0)) < int(cost[k]):
			return false
	return true


## Subtracts [param cost] from [param stock] in place; callers check can_afford() first.
static func pay(stock: Dictionary, cost: Dictionary) -> void:
	for k in cost:
		stock[k] = int(stock.get(k, 0)) - int(cost[k])


## The projects a village takes up this step, most needed first, at most
## "projects_per_step". [param st] describes the village:
## {"era", "people", "livelihood", "farming_known" (bool), "fields" (count), "water_near" (bool),
##  "ditch_done", "road_done", "pen_done" (bools), "houses" (count), "granary" (bool),
##  "fields_full", "no_room" (bools: no more land for fields, no spot left to build),
##  "stock" (resource -> amount), "house_cost", "granary_cost" (costs),
##  "civic_next" (the civic building it raises next, "" none), "civic_cost"}.
static func choose(st: Dictionary, s: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var n: int = int(st.get("people", people(int(st.get("era", 0)), s)))
	var stock: Dictionary = (st.get("stock", {}) as Dictionary).duplicate()
	var liv: String = str(st.get("livelihood", "forage"))
	# Each rule below appends a project when it is needed and affordable; order = priority.
	var want_fields: int = n * int(s["fields_per_person"])
	if liv == "farm" and bool(st.get("farming_known", false)) and not bool(st.get("fields_full", false)) \
			and int(st.get("fields", 0)) < want_fields and int(stock.get("makanan", 0)) >= 1:
		out.append("fields")
	if liv == "herd" and not bool(st.get("pen_done", false)) and int(stock.get("kayu", 0)) >= 2 * _perimeter(s):
		out.append("pen")
	if liv == "farm" and int(st.get("fields", 0)) > 0 and bool(st.get("water_near", false)) and not bool(st.get("ditch_done", false)):
		out.append("ditch")
	if not bool(st.get("road_done", false)):
		out.append("road")
	var house_cost: Dictionary = st.get("house_cost", {})
	if not bool(st.get("no_room", false)) and int(st.get("houses", 0)) < mini(int(ceil(float(n) / float(s["people_per_house"]))), max_houses(int(st.get("era", 0)), s)) and can_afford(stock, house_cost):
		out.append("house")
		pay(stock, house_cost)
	if not bool(st.get("no_room", false)) and int(st.get("era", 0)) >= int(s["granary_era"]) and not bool(st.get("granary", false)) \
			and int(st.get("fields", 0)) >= int(s["granary_fields"]) and can_afford(stock, st.get("granary_cost", {})):
		out.append("granary")
	# a town raises its civic buildings (statues carved by its sculptors, a market, a school)
	var civic_cost: Dictionary = st.get("civic_cost", {})
	if not bool(st.get("no_room", false)) and str(st.get("civic_next", "")) != "" and can_afford(stock, civic_cost):
		out.append("civic")
		pay(stock, civic_cost)
	return out.slice(0, int(s["projects_per_step"]))


## Where a village's fields go, in the order it tills them: [param count] tiles grown out
## from the best tile on side [param best_dir] of [param center], each next one the free
## neighbour scoring best, so the fields spread along the river and round hills instead of
## filling a box. A tile scores higher the nearer it is to water ([param water_dist], tile
## -> steps; absent = far), the nearer the middle of "field_ring", plus a little noise so
## the edge is ragged. [param ok] says whether a tile can be tilled at all.
static func plan_fields(center: Vector2i, best_dir: Vector2i, count: int, ok: Callable, water_dist: Dictionary, noise_seed: int, s: Dictionary) -> Array[Vector2i]:
	# Band of allowed distances from the centre, and the tile-scoring function (higher = better).
	var ring: Array = s["field_ring"]
	var lo: float = float(ring[0])
	var hi: float = float(ring[1]) + 6.0
	var mid: float = (float(ring[0]) + float(ring[1])) * 0.5
	var score := func(t: Vector2i) -> float:
		var d: float = Vector2(t - center).length()
		var h: int = hash(Vector3i(t.x, t.y, noise_seed))
		return -float(water_dist.get(t, 40)) * float(s["field_water_pull"]) \
				- absf(d - mid) * float(s["field_ring_pull"]) + float(posmod(h, 1000)) / 1000.0 * float(s["field_ragged"])
	var fits := func(t: Vector2i) -> bool:
		var d: float = Vector2(t - center).length()
		return d >= lo and d <= hi and ok.call(t)
	# the seed: the best tile in the quarter facing best_dir
	var facing: Vector2 = Vector2(best_dir).normalized()
	var start := Vector2i(999999, 0)
	var start_s: float = -INF
	for y in range(-int(hi), int(hi) + 1):
		for x in range(-int(hi), int(hi) + 1):
			var t := center + Vector2i(x, y)
			if Vector2(x, y).normalized().dot(facing) < 0.7 or not fits.call(t):
				continue
			var sc: float = score.call(t)
			if sc > start_s:
				start_s = sc
				start = t
	var out: Array[Vector2i] = []
	if start.x == 999999:
		return out
	# Grow the plan: repeatedly take the best-scoring tile from the frontier and add its free neighbours.
	var seen: Dictionary = {start: true}
	var frontier: Array[Vector2i] = [start]
	while out.size() < count and not frontier.is_empty():
		var bi: int = 0
		var bs: float = -INF
		for i in frontier.size():
			var sc2: float = score.call(frontier[i])
			if sc2 > bs:
				bs = sc2
				bi = i
		var t2: Vector2i = frontier[bi]
		frontier.remove_at(bi)
		out.append(t2)
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t2 + o
			if not seen.has(n):
				seen[n] = true
				if fits.call(n):
					frontier.append(n)
	return out


## Fence pieces around a pen of "pen_size".
static func _perimeter(s: Dictionary) -> int:
	var w: int = int(s["pen_size"][0])
	var h: int = int(s["pen_size"][1])
	return 2 * (w + h) - 4


## The tiles of a fence around a pen whose top-left tile is [param origin].
static func pen_tiles(origin: Vector2i, s: Dictionary) -> Array[Vector2i]:
	var w: int = int(s["pen_size"][0])
	var h: int = int(s["pen_size"][1])
	var out: Array[Vector2i] = []
	for y in h:
		for x in w:
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				out.append(origin + Vector2i(x, y))
	return out


## Tiles of an L-shaped path from [param a] to [param b] (across, then along), [param a]
## included, [param b] excluded.
static func l_path(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var p: Vector2i = a
	while p.x != b.x:
		out.append(p)
		p.x += signi(b.x - p.x)
	while p.y != b.y:
		out.append(p)
		p.y += signi(b.y - p.y)
	return out


# ---- Street grid ----
## True when a village of [param era] lays itself out as a street grid.
static func is_grid(era: int, s: Dictionary) -> bool:
	return era >= int(s["grid_era"])


## The grid of a village whose centre is tile [param ct]: {"o" (tile where corridor 0 of
## both directions starts), "px", "py" (pitch: corridor + block, across and down), "rw"
## (corridor width), "lanes", "bl", "bd" (block length and depth)}. Block (0, 0) is the
## plaza, centred on [param ct].
static func grid(ct: Vector2i, s: Dictionary) -> Dictionary:
	var rw: int = int(s["grid_road_width"])
	var bl: int = int(s["grid_block_len"])
	var bd: int = int(s["grid_block_depth"])
	return {"o": ct - Vector2i(rw + bl / 2, rw + bd / 2), "px": rw + bl, "py": rw + bd, "rw": rw,
		"lanes": clampi(int(s["grid_road_lanes"]), 1, rw), "bl": bl, "bd": bd}


## The tiles inside block [param b] (no corridor), as a rect of tiles.
static func block_rect(gr: Dictionary, b: Vector2i) -> Rect2i:
	var o: Vector2i = gr["o"]
	return Rect2i(o.x + b.x * int(gr["px"]) + int(gr["rw"]), o.y + b.y * int(gr["py"]) + int(gr["rw"]), int(gr["bl"]), int(gr["bd"]))


## The ground the grid keeps for its blocks out to "grid_rings" (and their outer roads),
## where no field or pen is put: a rect of tiles.
static func reserve_rect(gr: Dictionary, s: Dictionary) -> Rect2i:
	var r: int = int(s["grid_rings"])
	var a: Rect2i = block_rect(gr, Vector2i(-r, -r))
	var b: Rect2i = block_rect(gr, Vector2i(r, r))
	var rw: int = int(gr["rw"])
	return Rect2i(a.position - Vector2i(rw, rw), b.end - a.position + Vector2i(rw * 2, rw * 2))


## The blocks round the plaza out to "grid_rings", ring by ring (the eight round the plaza,
## then the sixteen round those), nearest first within a ring (the plaza itself left out):
## the order the village opens them, so it grows out evenly on every side. Ties go north
## before south, west before east.
static func block_order(gr: Dictionary, s: Dictionary) -> Array[Vector2i]:
	var r: int = int(s["grid_rings"])
	var out: Array[Vector2i] = []
	for k in range(-r, r + 1):
		for i in range(-r, r + 1):
			if i != 0 or k != 0:
				out.append(Vector2i(i, k))
	var dist := func(b: Vector2i) -> float:
		return Vector2(float(b.x * int(gr["px"])), float(b.y * int(gr["py"]))).length()
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ra: int = maxi(absi(a.x), absi(a.y))
		var rb: int = maxi(absi(b.x), absi(b.y))
		if ra != rb:
			return ra < rb
		var da: float = dist.call(a)
		var db: float = dist.call(b)
		if absf(da - db) > 0.01:
			return da < db
		return a.y < b.y if a.y != b.y else a.x < b.x)
	return out


## The corridor tiles that serve block [param b]: the road along its front (below it) and
## the roads down both its sides, crossings included; with [param with_top] the road along
## its back too (blocks of the plaza row and north of it, whose back faces away from the
## roads already laid). Returns {"road": paved tiles, "verge":
## cleared tiles at the corridor edges}, each in the order they are laid (outward from the
## plaza side).
static func block_roads(gr: Dictionary, b: Vector2i, with_top: bool = false) -> Dictionary:
	var o: Vector2i = gr["o"]
	var px: int = int(gr["px"])
	var py: int = int(gr["py"])
	var rw: int = int(gr["rw"])
	var road: Array[Vector2i] = []
	var verge: Array[Vector2i] = []
	var seen: Dictionary = {}
	# a tile is paved when it lies in the lanes of either road through it, so two roads that
	# cross make a full crossroads instead of each one's verge cutting the other's lanes
	var add := func(t: Vector2i, _across: int) -> void:
		if seen.has(t):
			return
		seen[t] = true
		if lane_axis(gr, t) == 0:
			verge.append(t)
		else:
			road.append(t)
	# the two side roads, top to bottom (the north one first, so the plaza ring closes early)
	for side in [b.x, b.x + 1]:
		var x0: int = o.x + side * px
		for y in range(o.y + b.y * py, o.y + (b.y + 1) * py + rw):
			for a in rw:
				add.call(Vector2i(x0 + a, y), a)
	# the front road, west to east
	var y0: int = o.y + (b.y + 1) * py
	for x in range(o.x + b.x * px, o.x + (b.x + 1) * px + rw):
		for a in rw:
			add.call(Vector2i(x, y0 + a), a)
	if with_top:
		var y1: int = o.y + b.y * py
		for x in range(o.x + b.x * px, o.x + (b.x + 1) * px + rw):
			for a in rw:
				add.call(Vector2i(x, y1 + a), a)
	return {"road": road, "verge": verge}


## Which roads of grid [param gr] have a lane on tile [param t]: bit 1 a north-south road,
## bit 2 an east-west road (3 at a crossroads), 0 for a verge or a block.
static func lane_axis(gr: Dictionary, t: Vector2i) -> int:
	var o: Vector2i = gr["o"]
	var rw: int = int(gr["rw"])
	var lanes: int = int(gr["lanes"])
	var edge: int = (rw - lanes) / 2
	var lx: int = posmod(t.x - o.x, int(gr["px"]))
	var ly: int = posmod(t.y - o.y, int(gr["py"]))
	var axis: int = 0
	if lx < rw and lx >= edge and lx < edge + lanes:
		axis |= 1
	if ly < rw and ly >= edge and ly < edge + lanes:
		axis |= 2
	return axis


## Where a building [param w_tiles] wide may stand in block [param b], west to east with
## "grid_lot_gap" tiles left at each end: the tile x of its west edge for each place.
static func lot_columns(gr: Dictionary, b: Vector2i, w_tiles: int, s: Dictionary) -> Array[int]:
	var r: Rect2i = block_rect(gr, b)
	var gap: int = int(s["grid_lot_gap"])
	var out: Array[int] = []
	for x in range(r.position.x + gap, r.end.x - gap - w_tiles + 1):
		out.append(x)
	return out


## The world px anchor (front middle) of a building whose footprint is [param fp] (px,
## round its anchor) standing with its west edge at tile column [param col] in block
## [param b]: its front (stair included) on the edge of the road below the block. A
## Vector2.INF when the building is deeper than the block.
static func lot_anchor(gr: Dictionary, b: Vector2i, col: int, fp: Rect2, tile_px: float) -> Vector2:
	var r: Rect2i = block_rect(gr, b)
	var front: float = float(r.end.y) * tile_px
	var ay: float = front - fp.end.y - 1.0
	if ay + fp.position.y < float(r.position.y) * tile_px:
		return Vector2.INF
	return Vector2(float(col) * tile_px - fp.position.x, ay)


## Problems in rules.json "village_growth" [param d]; empty when usable.
static func validate(d: Variant) -> Array[String]:
	var errs: Array[String] = []
	if d == null:
		return errs
	if not d is Dictionary:
		return ["rules.json: village_growth: must be an object"]
	for k in d:
		if not DEFAULTS.has(k):
			errs.append("rules.json: village_growth.%s: unknown key" % k)
		elif typeof(d[k]) != typeof(DEFAULTS[k]) and not ((d[k] is int or d[k] is float) and (DEFAULTS[k] is int or DEFAULTS[k] is float)):
			errs.append("rules.json: village_growth.%s: wrong type" % k)
	return errs
