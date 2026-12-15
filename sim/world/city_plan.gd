class_name CityPlan
extends RefCounted
## How a town of the later eras grows into a city (rules.json "city"): its street grid
## (VillageGrowth.grid) is zoned into districts, block by block, and every district fills
## its lots with its own buildings: shops, cafes and offices in the centre, houses and
## apartment blocks where people live, factories and warehouses in the industrial quarter,
## a school, a park, a railway station on the line along the north edge.
##
## Its streets change with the era: paved sidewalks and street lamps, then asphalt with
## lane markings and zebra crossings; carriages, then cars and buses drive on them (on the
## left). A city clock (TimeManager.hour) runs its day: shops open and close, people go to
## school and work and home again, windows and lamps light up after dark.
##
## Runs as: static helper class, never instanced (rules only, no Node).
## Uses: VillageGrowth (the grid geometry).
## Used by: autoload/VillageDiplomacyManager.gd (districts, what each lot gets, the rail
##          line), scenes/world/WorldEnvironment.gd (how roads and sidewalks are painted),
##          scenes/world/CityTraffic.gd (lanes, vehicles), scenes/world/Building.gd (opening
##          hours, lit windows), autoload/Rulesets.gd (validate).
## Add here: a new district or what it builds, new street or traffic eras, opening hours.
## Not here: placing buildings in the world -> VillageDiplomacyManager.gd; the art ->
##           CityArt.gd / CityDistrictArt.gd / TerrainEditArt.gd / VehicleArt.gd.

## Fallback settings; rules.json "city" overrides any key.
const DEFAULTS: Dictionary = {
	## From this era a town is zoned as a city.
	"city_era": 7,
	## Paved sidewalks and street lamps (gas, electric from "electric_era").
	"sidewalk_era": 8,
	"electric_era": 9,
	## Asphalt roads with lane markings and zebra crossings.
	"asphalt_era": 9,
	## A railway along the north edge of the grid, with its station.
	"rail_era": 8,
	## A school block from this era.
	"school_era": 9,
	## The most buildings a city raises on its lots (houses included).
	"max_buildings": 40,
	## City buildings a city already has when the player first sees it.
	"seed_buildings": 16,
	## Tiles between street lamps along a sidewalk.
	"lamp_every": 7,
	## Vehicles driving round the player in a city, by the era that brings them: id -> count.
	"vehicles": {"8": {"horse_carriage": 4}, "10": {"car": 8, "bus": 1}, "11": {"car": 10, "bus": 2}},
	## Driving speed of each vehicle (px/s).
	"vehicle_speed": {"horse_carriage": 46.0, "car": 92.0, "bus": 66.0},
	## Special blocks (x, y round the plaza block 0, 0).
	"station_block": [0, -2],
	"school_block": [1, 1],
	"park_block": [-1, 1],
	## The column of blocks (x) that is the industrial quarter, from "industry_era".
	"industry_column": -2,
	"industry_era": 8,
	## What a district's lots get, by the era that sets the list (each lot takes the next
	## one round the list); "@house" is the house of the city's era.
	"buildings": {
		"downtown": {"7": ["shop", "cafe", "shop"], "9": ["shop", "office", "cafe"], "10": ["office", "shop", "cafe"]},
		"residential": {"7": ["@house"], "10": ["@house", "apartment"]},
		"industrial": {"8": ["factory", "warehouse"]},
		"station": {"8": ["station", "warehouse"]},
		"school": {"9": ["school", "park"]},
		"park": {"7": ["park", "park"]},
	},
	## Hours of the city clock: shops and offices open, school, dark.
	"hours": {"open": 8, "close": 21, "school_in": 7, "school_out": 14, "work_in": 8, "work_out": 17, "dark_from": 18.5, "dark_to": 5.5},
	## Seconds of real time a whole city day (24 hours) takes.
	"day_seconds": 480.0,
	## People walking a city's sidewalks round the player by day (fewer at night).
	"walkers": 12,
}

## The buildings of the city districts (art in CityDistrictArt.gd).
const DISTRICT_IDS: Array[String] = ["shop", "cafe", "office", "apartment", "factory", "warehouse", "school", "park", "station"]
## Of those, the ones that keep shop hours (closed signs and dark windows out of hours).
const SHOP_IDS: Array[String] = ["shop", "cafe"]


## The active ruleset's city settings, kept until the ruleset changes (read every frame).
static func current() -> Dictionary:
	# the Rulesets autoload, looked up at run time (this class also loads in tools and probes)
	var tree := Engine.get_main_loop() as SceneTree
	var rs: Node = tree.root.get_node_or_null("Rulesets") if tree != null else null
	if rs == null:
		return settings({}) if _cur.is_empty() else _cur
	var st: int = int(rs.get("stamp"))
	if _cur_stamp != st or _cur.is_empty():
		_cur = settings(rs.call("rules").get("city", {}))
		_cur_stamp = st
	return _cur

static var _cur: Dictionary = {}
static var _cur_stamp: int = -1


## Settings from rules.json "city" [param own], defaults filled in.
static func settings(own: Variant) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	if own is Dictionary:
		for k in own:
			out[k] = own[k]
	return out


## True when a town of [param era] is zoned as a city.
static func is_city(era: int, c: Dictionary) -> bool:
	return era >= int(c["city_era"])


## The district of block [param b] (plaza block 0, 0) in a city of [param era]: "plaza",
## "station", "school", "park", "industrial", "downtown" (the centre: the plaza row and the
## row north of it, inner ring) or "residential" (where people live).
static func district(b: Vector2i, era: int, c: Dictionary) -> String:
	if b == Vector2i.ZERO:
		return "plaza"
	if era >= int(c["rail_era"]) and b == _vec(c["station_block"]):
		return "station"
	if era >= int(c["school_era"]) and b == _vec(c["school_block"]):
		return "school"
	if b == _vec(c["park_block"]):
		return "park"
	if era >= int(c["industry_era"]) and b.x == int(c["industry_column"]):
		return "industrial"
	if maxi(absi(b.x), absi(b.y)) == 1 and b.y <= 0:
		return "downtown"
	return "residential"


## What lot number [param lot] (0 the first lot filled) of a [param dist] district gets in
## a city of [param era] whose houses are [param house].
static func lot_building(dist: String, lot: int, era: int, house: String, c: Dictionary) -> String:
	var lists: Dictionary = (c["buildings"] as Dictionary).get(dist, {})
	var best: Array = []
	for e in range(0, era + 1):
		best = lists.get(str(e), best)
	if best.is_empty():
		return house
	var id: String = str(best[posmod(lot, best.size())])
	return house if id == "@house" else id


## The tiles of the railway of grid [param gr]: two tracks along the back of the
## northernmost row of blocks, from the west outer road to the east one.
## [[tile, track 0 or 1], ...] west to east.
static func rail_tiles(gr: Dictionary, s: Dictionary) -> Array:
	var r: int = int(s["grid_rings"])
	var rw: int = int(gr["rw"])
	var west: Rect2i = VillageGrowth.block_rect(gr, Vector2i(-r, -r))
	var east: Rect2i = VillageGrowth.block_rect(gr, Vector2i(r, -r))
	var out: Array = []
	for x in range(west.position.x - rw, east.end.x + rw):
		for k in 2:
			out.append([Vector2i(x, west.position.y + 1 + k), k])
	return out


## The world px y of the railway's two tracks (middle of each) on grid [param gr].
static func rail_y(gr: Dictionary, s: Dictionary, tile_px: float) -> Array[float]:
	var r: int = int(s["grid_rings"])
	var top: int = VillageGrowth.block_rect(gr, Vector2i(-r, -r)).position.y
	return [(float(top + 1) + 0.5) * tile_px, (float(top + 2) + 0.5) * tile_px]


## The vehicles that drive in a city of [param era]: id -> count (the latest era's list).
static func vehicles(era: int, c: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	for e in range(0, era + 1):
		best = (c["vehicles"] as Dictionary).get(str(e), best)
	return best


## True when a building [param id] is open at hour [param h] (0..24): shops and offices
## keep "open".."close", a school "school_in".."school_out"; the rest are always open.
static func is_open(id: String, h: float, c: Dictionary) -> bool:
	var hr: Dictionary = c["hours"]
	if id in SHOP_IDS or id == "office":
		return h >= float(hr["open"]) and h < float(hr["close"])
	if id == "school":
		return h >= float(hr["school_in"]) and h < float(hr["school_out"])
	return true


## How dark it is at hour [param h]: 0 full day .. 1 full night, with an hour of dusk and
## of dawn round "dark_from" and "dark_to".
static func darkness(h: float, c: Dictionary) -> float:
	var hr: Dictionary = c["hours"]
	var from: float = float(hr["dark_from"])
	var to: float = float(hr["dark_to"])
	if h >= from + 1.0 or h < to - 1.0:
		return 1.0
	if h >= from - 1.0 and h < from + 1.0:
		return (h - (from - 1.0)) * 0.5
	if h >= to - 1.0 and h < to + 1.0:
		return 1.0 - (h - (to - 1.0)) * 0.5
	return 0.0


## Where a person of the city should be at hour [param h]: "school" (a pupil in school
## hours), "work" (a worker in working hours), "street" (out in the streets: the evening
## and the afternoon after school), "home" (at home at night).
static func routine(is_pupil: bool, h: float, c: Dictionary) -> String:
	var hr: Dictionary = c["hours"]
	if h < float(hr["school_in"]) - 0.5 or h >= 22.0:
		return "home"
	if is_pupil:
		return "school" if h < float(hr["school_out"]) else "street"
	return "work" if h >= float(hr["work_in"]) and h < float(hr["work_out"]) else "street"


## Problems in rules.json "city" [param d]; empty when usable.
static func validate(d: Variant) -> Array[String]:
	var errs: Array[String] = []
	if d == null:
		return errs
	if not d is Dictionary:
		return ["rules.json: city: must be an object"]
	for k in d:
		if not DEFAULTS.has(k):
			errs.append("rules.json: city.%s: unknown key" % k)
		elif typeof(d[k]) != typeof(DEFAULTS[k]) and not ((d[k] is int or d[k] is float) and (DEFAULTS[k] is int or DEFAULTS[k] is float)):
			errs.append("rules.json: city.%s: wrong type" % k)
	return errs


static func _vec(a: Variant) -> Vector2i:
	return Vector2i(int(a[0]), int(a[1]))
