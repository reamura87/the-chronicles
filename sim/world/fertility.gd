class_name Fertility
extends RefCounted
## How well the ground grows crops, and what a village lives on because of it.
##
## Ground near water is fertile, and so is ground in a wet climate. Ground far from water or
## in a dry climate is barren. A ditch dug from water counts as water: that is what
## irrigation is for. Where crops would fail but grass still grows, people keep herds
## instead; where neither works, they forage and hunt.
##
## Every number comes from the ruleset's rules.json "agriculture" (DEFAULTS fill gaps).
## Pure functions, no Node: the world supplies distances, moisture and biome.
##
## Runs as: static helper class, never instanced.
## Uses: nothing (the caller passes distances, moisture and biome name).
## Used by: autoload/Rulesets.gd (loads and validates the settings), scenes/world/WorldEnvironment.gd (builds the fertility map),
##          sim/world/village_growth.gd and sim/world/terrain_edits.gd (livelihood, irrigation), autoload/VillageDiplomacyManager.gd.
## Add here: new rules about soil, water or pasture quality, and what a village lives on.
## Not here: drawing fields -> scenes/world/WorldEnvironment.gd; ditches and dug land -> sim/world/terrain_edits.gd.

## Fallback settings; rules.json "agriculture" overrides any key.
## era_min: first era that farms/herds. scan_tiles: search radius (tiles) for water. water_reach: tiles over which water's help fades.
## sea_credit: how much sea water counts as fresh (0..1). w_water/w_climate: weights of the two fertility terms.
## arid_moisture/lush_moisture: moisture (0..1) where climate factor is 0 and 1. farm_min/herd_min: fertility/pasture needed.
## pasture_dry_floor: grass left in a dry climate (0..1). biome/pasture: per-biome soil and grass multipliers.
const DEFAULTS: Dictionary = {
	"era_min": 2,
	"scan_tiles": 12,
	"water_reach": 6.0,
	"sea_credit": 0.4,
	"w_water": 0.55,
	"w_climate": 0.45,
	"arid_moisture": 0.15,
	"lush_moisture": 0.6,
	"farm_min": 0.4,
	"herd_min": 0.3,
	"pasture_dry_floor": 0.55,
	"biome": {},
	"pasture": {},
}
## What a village lives on.
const LIVELIHOODS: Array[String] = ["farm", "herd", "forage"]


## Settings from rules.json "agriculture" [param own], defaults filled in.
static func settings(own: Variant) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	if own is Dictionary:
		for k in own:
			out[k] = own[k]
	return out


## How much the nearest water helps (0..1). [param fresh_tiles] is the distance in tiles to
## fresh water (a river, a lake, a ditch fed by them), [param sea_tiles] to the sea; -1 for
## none in range. Sea water helps only a little: it is salt.
static func water_factor(fresh_tiles: float, sea_tiles: float, s: Dictionary) -> float:
	var reach: float = maxf(float(s["water_reach"]), 0.01)
	var fresh: float = exp(-fresh_tiles / reach) if fresh_tiles >= 0.0 else 0.0
	var sea: float = float(s["sea_credit"]) * exp(-sea_tiles / reach) if sea_tiles >= 0.0 else 0.0
	return clampf(maxf(fresh, sea), 0.0, 1.0)


## How wet the climate is for crops (0 arid .. 1 lush), from the world's moisture 0..1.
static func climate_factor(moisture: float, s: Dictionary) -> float:
	var lo: float = float(s["arid_moisture"])
	var hi: float = maxf(float(s["lush_moisture"]), lo + 0.01)
	return clampf((moisture - lo) / (hi - lo), 0.0, 1.0)


## Fertility of a tile, 0..1: the biome's own soil ("biome", by biome name, default 1)
## times water and climate weighted together.
static func fertility(fresh_tiles: float, sea_tiles: float, moisture: float, biome: String, s: Dictionary) -> float:
	var soil: float = float((s["biome"] as Dictionary).get(biome, 1.0))
	var w: float = float(s["w_water"]) * water_factor(fresh_tiles, sea_tiles, s) + float(s["w_climate"]) * climate_factor(moisture, s)
	return clampf(soil * w, 0.0, 1.0)


## How well grazing animals do, 0..1: the biome's grass ("pasture", default 0.5), and they
## need some water to drink, though far less than crops; a dry climate thins the grass
## only down to "pasture_dry_floor", so dry lands stay herding country.
static func pasture(fresh_tiles: float, sea_tiles: float, moisture: float, biome: String, s: Dictionary) -> float:
	var grass: float = float((s["pasture"] as Dictionary).get(biome, 0.5))
	var drink: float = sqrt(water_factor(fresh_tiles, sea_tiles, s))
	var dry: float = float(s["pasture_dry_floor"])
	return clampf(grass * (0.5 + 0.5 * drink) * (dry + (1.0 - dry) * sqrt(climate_factor(moisture, s))), 0.0, 1.0)


## What a village of era [param era] lives on: "farm" once farming is known and the ground
## is fertile enough, else "herd" where grass is good enough, else "forage".
static func livelihood(era: int, fert: float, past: float, s: Dictionary) -> String:
	if era >= int(s["era_min"]) and fert >= float(s["farm_min"]):
		return "farm"
	if era >= int(s["era_min"]) and past >= float(s["herd_min"]):
		return "herd"
	return "forage"


## Problems in rules.json "agriculture" [param d]; empty when usable.
static func validate(d: Variant) -> Array[String]:
	var errs: Array[String] = []
	if d == null:
		return errs
	if not d is Dictionary:
		errs.append("rules.json: agriculture: must be an object")
		return errs
	for k in d:
		if not DEFAULTS.has(k):
			errs.append("rules.json: agriculture.%s: unknown key" % k)
		elif k in ["biome", "pasture"]:
			if not d[k] is Dictionary:
				errs.append("rules.json: agriculture.%s: an object of biome name -> 0..1" % k)
			else:
				for b in d[k]:
					if not (d[k][b] is int or d[k][b] is float) or float(d[k][b]) < 0.0 or float(d[k][b]) > 1.5:
						errs.append("rules.json: agriculture.%s.%s: a number 0..1.5" % [k, b])
		elif not (d[k] is int or d[k] is float):
			errs.append("rules.json: agriculture.%s: must be a number" % k)
	return errs
