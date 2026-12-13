class_name CultureMap
extends RefCounted
## Where each culture of the active ruleset lives in one world, and which faith a village
## of it follows (docs/modding/world-file.md, step 2).
##
## Every culture definition has "hearths": places it began, scattered over the round world
## from the world seed. A village belongs to the culture whose hearth is closest, weighed by
## how well the village's biome suits that culture (its "biomes"), so cultures form regions
## that bend along coasts, forests and mountains. The idea of culture types and spreading
## from centres follows Azgaar's Fantasy Map Generator (MIT); see CREDITS.md.
##
## Everything follows from the world seed and the position: nothing here is saved, and the
## same world always has the same cultures in the same places.
##
## Runs as: RefCounted object built per world (CultureMap.build(seed)); never an autoload or node.
## Uses: Rulesets (autoload/Rulesets.gd: culture and religion definitions).
## Used by: autoload/VillageDiplomacyManager.gd (assigns each village its culture and faith), scenes/world/WorldPopulation.gd (world entries).
## Add here: rules for where cultures and faiths lie on the map and how a place picks one.
## Not here: generating a world's own cultures -> sim/world/culture_forge.gd; names -> sim/world/name_language.gd.

## World size in tiles and pixels per tile (the world wraps on both axes; WorldEnvironment).
const WORLD_TILES: float = 32000.0
## Pixels per tile.
const TILE_PX: float = 16.0
## A culture's pull at a hearth's own position; added to the distance so pulls stay finite.
const HEARTH_REACH_TILES: float = 1500.0
## How much stronger a culture pulls in a biome it lists than in one it does not.
const BIOME_AFFINITY: float = 3.0
## Extra pull per point of a culture's "expansionism" (0 = stays home).
const EXPANSION_STEP: float = 0.25

## [{"culture": def id, "pos": Vector2 in tiles}]
## Where each culture began, scattered from the world seed. One entry per hearth.
var hearths: Array[Dictionary] = []
## World seed; also keys religion_for() so a village's faith is repeatable.
var _seed: int = 0


## The culture map of the world with [param world_seed], for the active ruleset.
static func build(world_seed: int) -> CultureMap:
	# A hearth is placed for every "hearths" count of each ruleset culture, anywhere on the round world.
	var m := CultureMap.new()
	m._seed = world_seed
	# Seeded from the world seed only, so the map never needs saving.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("culture_hearths:%d" % world_seed)
	# -> autoload/Rulesets.gd: the active ruleset's culture definitions (a forged world's own cultures included).
	for c in Rulesets.cultures():
		for i in int(c["hearths"]):
			m.hearths.append({"culture": str(c["id"]), "pos": Vector2(rng.randf() * WORLD_TILES, rng.randf() * WORLD_TILES)})
	return m


## The culture definition id of a place at [param world_px] whose biome is [param biome]
## (WorldEnvironment.get_biome_at); "" when the ruleset has no cultures.
func culture_at(world_px: Vector2, biome: String) -> String:
	# Each hearth pulls with strength = biome affinity * expansionism / (distance + reach); the strongest wins.
	var tile := world_px / TILE_PX
	var best: String = ""
	var best_pull: float = -1.0
	for h in hearths:
		var c: Dictionary = Rulesets.culture(str(h["culture"]))
		var affinity: float = 1.0
		for b in Rulesets.strings(c.get("biomes", [])):
			if biome.contains(b):
				affinity = BIOME_AFFINITY
				break
		var pull: float = affinity * (1.0 + EXPANSION_STEP * float(c.get("expansionism", 1))) / (torus_distance(tile, h["pos"]) + HEARTH_REACH_TILES)
		if pull > best_pull:
			best_pull = pull
			best = str(h["culture"])
	return best


## The religion definition id a village of culture [param culture_id] follows, drawn by the
## culture's religion weights from [param key] (the same key always gives the same faith).
func religion_for(culture_id: String, key: String) -> String:
	var c: Dictionary = Rulesets.culture(culture_id)
	var options: Array[Dictionary] = Rulesets.dicts(c.get("religions", []))
	var total: int = 0
	for e in options:
		total += maxi(0, int(e["weight"]))
	if total <= 0:
		return ""
	# Deterministic weighted draw: hash of seed and key picks a point inside the total weight.
	var roll: int = posmod(hash("religion:%d:%s" % [_seed, key]), total)
	for e in options:
		roll -= maxi(0, int(e["weight"]))
		if roll < 0:
			return str(e["id"])
	return str(options[0]["id"])


## Distance in tiles between [param a] and [param b] on the wrapping world.
static func torus_distance(a: Vector2, b: Vector2) -> float:
	var dx: float = absf(fposmod(a.x, WORLD_TILES) - fposmod(b.x, WORLD_TILES))
	var dy: float = absf(fposmod(a.y, WORLD_TILES) - fposmod(b.y, WORLD_TILES))
	return Vector2(minf(dx, WORLD_TILES - dx), minf(dy, WORLD_TILES - dy)).length()


## World entries for the active ruleset: {"cultures": {"cul_0001": {...}}, "religions":
## {"rel_0001": {...}}}, one per definition, numbered in definition order.
static func world_entries() -> Dictionary:
	var cul: Dictionary = {}
	var i: int = 0
	for c in Rulesets.cultures():
		i += 1
		cul["cul_%04d" % i] = {"def": str(c["id"]), "name": str(c["name"]), "forgotten": false}
	var rel: Dictionary = {}
	i = 0
	for r in Rulesets.religions():
		i += 1
		rel["rel_%04d" % i] = {"def": str(r["id"]), "name": str(r["name"])}
	return {"cultures": cul, "religions": rel}


## The world id in [param entries] (from world_entries) whose "def" is [param def_id]; "".
static func world_id_of(entries: Dictionary, def_id: String) -> String:
	for k in entries:
		if str(entries[k].get("def", "")) == def_id:
			return k
	return ""
