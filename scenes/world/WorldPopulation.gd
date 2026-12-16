class_name WorldPopulation
extends RefCounted
## Everyone who exists when a world begins (docs/modding/world-file.md, step 3): every
## village site of the map with its culture, religion and size, every village chief with
## their family (parents, spouse, children) as characters with ids, and their dynasties.
## Ordinary residents are a number per village ("people"); they become characters later,
## when the player meets them.
##
## Built from the world seed, the village sites and the player's start; the same inputs
## always give the same people with the same ids. Year 0 is the year the world begins, so
## people born before it have a negative "born".
##
## Characters keep their look in the in-memory form the renderers read (positions and
## recipes, see Rulesets.LOOK_KEYS); to_dict() writes it by id, as the world file does.
##
## Runs as: RefCounted object built once per new world (`build`) or restored from a save (`from_dict`); GameManager.gd
##          keeps it as `GameManager.population`. Never a node.
## Uses: Rulesets.gd (cultures, races, name picking, look <-> id conversion), CultureMap.gd (which culture and
##       religion a village site gets, world-file entries).
## Used by: GameManager.gd (owns and saves it), WorldFile.gd (world-file layout), VillageDiplomacyManager.gd,
##          NPCDialogueUI.gd, hud.gd, NpcInfoCard.gd, VillageAlmanac.gd, PlayerAffection.gd, VillagerNPC.gd,
##          WorldEnvironment.gd (reading villages, chiefs, families, kin to the player).
## Add here: anything about who exists at world start: village records, chiefs, families, dynasties, ages,
##           how looks are inherited, kin relations to the player.
## Not here: villagers' live behaviour and spawning -> VillagerNPC.gd / WorldEnvironment.gd; culture and
##           religion rules -> CultureMap.gd and data/ (Rulesets.gd); dynasty traits over time -> design/dynasty-traits-eras.md.

## Age range of a village chief when the world begins.
const CHIEF_AGE_MIN: int = 22
## Oldest age of a chief at world start (see [constant CHIEF_AGE_MIN]).
const CHIEF_AGE_MAX: int = 55
## Chance a chief old enough has a spouse.
const SPOUSE_CHANCE: float = 0.85
## Most children a chief's family can have at the start.
const CHILDREN_MAX: int = 4
## Youngest age at which someone has a child.
const PARENT_AGE_MIN: int = 16
## Engine constant (CANON.md §4): no culture, scenario or mod changes it. Only people this
## old stand in the world as villagers, so no child is ever there to be struck.
const ADULT_AGE: int = 18
## Age range of a father when the chief was born (years): x = min, y = max.
const FATHER_AGE_AT_BIRTH: Vector2i = Vector2i(18, 38)
## Age range of a mother when the chief was born (years): x = min, y = max.
const MOTHER_AGE_AT_BIRTH: Vector2i = Vector2i(16, 34)
## A parent of this age or younger is alive; from here to OLD_AGE the chance falls to 0.
const SURE_ALIVE_AGE: int = 45
## Age at and above which a parent is surely dead.
const OLD_AGE: int = 75
## Residents of a village besides the chief's family, when the world begins.
const RESIDENTS: Vector2i = Vector2i(4, 12)
## How long ago (years) a village was founded, at most.
const FOUNDED_MAX_YEARS_AGO: int = 200
## Chance a child takes the next skin shade instead of a parent's own.
const SKIN_DRIFT_CHANCE: float = 0.2
## The player's brothers and sisters: 0..SIBLINGS_MAX, born up to SIBLING_SPREAD years
## before or after the player, while the mother was MOTHER_AGE_AT_BIRTH old.
const SIBLINGS_MAX: int = 3
## Largest age gap in years between the player and a sibling.
const SIBLING_SPREAD: int = 10

## The world seed this population was built for; every random draw derives from it.
var world_seed: int = 0
## World culture entries: {"cul_0001": {"def", "name", "forgotten"}} (see CultureMap.world_entries).
var cultures: Dictionary = {}
## World religion entries by world id: {"rel_0001": {"def", "name"}}.
var religions: Dictionary = {}
## Dynasties by id: {"dyn_0001": {"id", "name", "founder", "head", "culture"}}
var dynasties: Dictionary = {}
## {"vil_0001": {"id", "name", "region", "tile", "pos", "biome", "culture", "religion",
##  "culture_def", "religion_def", "race", "chief", "people", "tier", "status", "founded"}}
## ([member villages] is keyed by village id; "people" counts residents besides the chief's family.)
var villages: Dictionary = {}
## {"chr_000001": {"id", "name", "gender", "born", "died", "race", "culture", "religion",
##  "dynasty", "village", "father", "mother", "spouse", "children", "look", "role"}}
## (Keyed by character id: chiefs, their families, the player and their kin.)
var characters: Dictionary = {}
## Id of the player's character.
var player_character: String = ""
## Id of the player's home village.
var home_village: String = ""

## Village id by centre tile, for [method village_at_tile].
var _by_tile: Dictionary = {}
## Culture lookup for the world seed; decides each village's culture and religion.
var _culture_map: CultureMap
## Last used village number (ids count up from vil_0001).
var _next_village: int = 0
## Last used character number (ids count up from chr_000001).
var _next_character: int = 0
## Last used dynasty number (ids count up from dyn_0001).
var _next_dynasty: int = 0


## The population of the world with [param world_seed].
## [param sites]: every village site, [{"region": Vector2i, "tile": Vector2i, "pos": Vector2,
## "biome": String}], in a fixed order (row by row of regions).
## [param home]: the player's start, {"tile", "pos", "biome"}.
## [param player]: {"name", "look" (in-memory form), "age"}.
static func build(world_seed: int, sites: Array[Dictionary], home: Dictionary, player: Dictionary) -> WorldPopulation:
	var p := WorldPopulation.new()
	p.world_seed = world_seed
	p._culture_map = CultureMap.build(world_seed)
	var entries: Dictionary = CultureMap.world_entries()
	p.cultures = entries["cultures"]
	p.religions = entries["religions"]
	p._add_home(home, player)
	for s in sites:
		p._add_village(s)
	return p


## The village whose centre is at [param tile]; empty when none.
func village_at_tile(tile: Vector2i) -> Dictionary:
	return villages.get(_by_tile.get(tile, ""), {})


## Character [param id]; empty when unknown.
func character(id: String) -> Dictionary:
	return characters.get(id, {})


## The chief of village [param vil_id], then the chief's living family who are grown
## ([param min_age] or older at year [param year]): spouse, children, parents.
func household(vil_id: String, min_age: int = ADULT_AGE, year: int = 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var chief: Dictionary = character(str(villages.get(vil_id, {}).get("chief", "")))
	if chief.is_empty():
		return out
	out.append(chief)
	var ids: Array = [chief["spouse"]] + (chief["children"] as Array) + [chief["father"], chief["mother"]]
	for id in ids:
		var c: Dictionary = character(str(id)) if id != null else {}
		if not c.is_empty() and c["died"] == null and year - int(c["born"]) >= min_age:
			out.append(c)
	return out


## Counts for a quick look: villages, characters, living characters, dynasties.
func stats() -> Dictionary:
	var living: int = 0
	for c in characters.values():
		if c["died"] == null:
			living += 1
	return {"villages": villages.size(), "characters": characters.size(), "living": living,
		"dynasties": dynasties.size()}


## The population in the world-file layout: plain JSON values, looks by id.
func to_dict() -> Dictionary:
	var vils: Dictionary = {}
	for id in villages:
		var v: Dictionary = villages[id].duplicate()
		v.erase("id")
		v["region"] = [v["region"].x, v["region"].y]
		v["tile"] = [v["tile"].x, v["tile"].y]
		v["pos"] = [roundi(v["pos"].x), roundi(v["pos"].y)]
		vils[id] = v
	var chars: Dictionary = {}
	for id in characters:
		var c: Dictionary = characters[id].duplicate()
		c.erase("id")
		c["look"] = Rulesets.look_to_ids(c["look"])
		chars[id] = c
	var dyns: Dictionary = {}
	for id in dynasties:
		var d: Dictionary = dynasties[id].duplicate()
		d.erase("id")
		dyns[id] = d
	return {"cultures": cultures, "religions": religions, "dynasties": dyns, "villages": vils,
		"characters": chars, "player": {"character": player_character, "village": home_village}}


## The population written by to_dict() (a world file's entries) for the world with
## [param world_seed]; looks are read back by id.
static func from_dict(world_seed: int, d: Dictionary) -> WorldPopulation:
	var p := WorldPopulation.new()
	p.world_seed = world_seed
	p._culture_map = CultureMap.build(world_seed)
	p.cultures = (d.get("cultures", {}) as Dictionary).duplicate(true)
	p.religions = (d.get("religions", {}) as Dictionary).duplicate(true)
	for id in d.get("dynasties", {}):
		var dy: Dictionary = (d["dynasties"][id] as Dictionary).duplicate(true)
		dy["id"] = id
		p.dynasties[id] = dy
	for id in d.get("villages", {}):
		var v: Dictionary = (d["villages"][id] as Dictionary).duplicate(true)
		v["id"] = id
		v["region"] = Vector2i(int(v["region"][0]), int(v["region"][1]))
		v["tile"] = Vector2i(int(v["tile"][0]), int(v["tile"][1]))
		v["pos"] = Vector2(float(v["pos"][0]), float(v["pos"][1]))
		p.villages[id] = v
		p._by_tile[v["tile"]] = id
	for id in d.get("characters", {}):
		var c: Dictionary = (d["characters"][id] as Dictionary).duplicate(true)
		c["id"] = id
		c["look"] = Rulesets.look_from_ids(c.get("look", {}))
		p.characters[id] = c
	var player: Dictionary = d.get("player", {})
	p.player_character = str(player.get("character", ""))
	p.home_village = str(player.get("village", ""))
	p._next_village = p.villages.size()
	p._next_character = p.characters.size()
	p._next_dynasty = p.dynasties.size()
	return p


# ------------------------------------------------------------------------------

## The player's home village: a village like any other, with its own chief and family;
## the player is one more character living there, head of their own house.
func _add_home(home: Dictionary, player: Dictionary) -> void:
	var v: Dictionary = _add_village({"region": Vector2i(-1, -1), "tile": home["tile"], "pos": home["pos"],
		"biome": home["biome"]})
	var look: Dictionary = (player.get("look", {}) as Dictionary).duplicate(true)
	look.erase("custom_hair")   # the painted hair is kept once, in the player entry (and the save), not again in the character
	var pc: Dictionary = _new_character(str(player.get("name", "")), str(look.get("gender", "male")),
		-int(player.get("age", 20)), v, look)
	pc["race"] = str(Rulesets.race_of(look)["id"])
	pc["role"] = "player"
	player_character = pc["id"]
	home_village = v["id"]
	_add_player_family(pc, v)


## The player's parents and brothers and sisters, in the home village (social-ladder.md §1).
## The player's look was chosen on the new-character screen, so the parents are made to
## fit it: one parent has the player's skin, the other a shade beside it, and one has the
## player's hair colour. The siblings inherit from the parents like any child.
func _add_player_family(pc: Dictionary, v: Dictionary) -> void:
	var rng := _rng("player_family")
	var culture: Dictionary = Rulesets.culture(str(v["culture_def"]))
	var race: Dictionary = Rulesets.race(str(pc["race"]))
	if race.is_empty():
		race = Rulesets.race(str(v["race"]))
	var born: int = int(pc["born"])
	var used: Array[String] = [str(pc["name"])]
	var father: Dictionary = _new_character(_fresh_name(culture, race, false, used, rng), "male",
		born - rng.randi_range(FATHER_AGE_AT_BIRTH.x, FATHER_AGE_AT_BIRTH.y), v, {})
	var mother: Dictionary = _new_character(_fresh_name(culture, race, true, used, rng), "female",
		born - rng.randi_range(MOTHER_AGE_AT_BIRTH.x, MOTHER_AGE_AT_BIRTH.y), v, {})
	for p in [father, mother]:
		p["race"] = str(pc["race"])
		p["look"] = _random_look(race, str(p["gender"]), -int(p["born"]), rng)
	_parents_fit(pc["look"], father, mother, race, rng)
	_maybe_died(father, born, rng)
	_maybe_died(mother, born, rng)
	_marry(father, mother)
	_add_child(father, mother, pc)
	var dyn: String = _new_dynasty(father, v)
	father["dynasty"] = dyn
	pc["dynasty"] = dyn

	var mother_born: int = int(mother["born"])
	for i in rng.randi_range(0, SIBLINGS_MAX):
		var sb: int = clampi(born + rng.randi_range(-SIBLING_SPREAD, SIBLING_SPREAD),
			mother_born + MOTHER_AGE_AT_BIRTH.x, mini(mother_born + MOTHER_AGE_AT_BIRTH.y + 10, 0))
		if sb == born:
			sb = mini(born + 1, 0) if born < 0 else born - 1
		var g: String = "male" if rng.randf() < 0.5 else "female"
		var age: int = -sb
		var look: Dictionary = _inherit_look(_random_look(race, g, age, rng), father["look"], mother["look"], race, age, rng)
		var sib: Dictionary = _new_character(_fresh_name(culture, race, g == "female", used, rng), g, sb, v, look)
		sib["race"] = str(pc["race"])
		sib["dynasty"] = dyn
		_add_child(father, mother, sib)
	if father["died"] != null:
		dynasties[dyn]["head"] = _eldest_living_son(father, pc)


## Sets the skin and hair of [param father] and [param mother] so a child with
## [param child_look] could be theirs.
static func _parents_fit(child_look: Dictionary, father: Dictionary, mother: Dictionary, race: Dictionary, rng: RandomNumberGenerator) -> void:
	var first: Dictionary = father if rng.randf() < 0.5 else mother
	var other: Dictionary = mother if first == father else father
	var skin: int = int(child_look.get("skin_index", 0))
	first["look"]["skin_index"] = skin
	var shades: Array[int] = _skins_by_shade(race)
	var at: int = shades.find(skin)
	if at >= 0:
		other["look"]["skin_index"] = shades[clampi(at + rng.randi_range(-1, 1), 0, shades.size() - 1)]
	var hair: int = int(child_look.get("hair_index", 0))
	var keeper: Dictionary = father if rng.randf() < 0.5 else mother
	if hair in _hairs_for_age(race, -int(keeper["born"])):
		keeper["look"]["hair_index"] = hair


## The eldest living son of [param father] (the player counts), or the player.
func _eldest_living_son(father: Dictionary, pc: Dictionary) -> String:
	var best: Dictionary = {}
	for id in father["children"]:
		var c: Dictionary = character(str(id))
		if c["died"] == null and str(c["gender"]) == "male" and (best.is_empty() or int(c["born"]) < int(best["born"])):
			best = c
	return str(best["id"]) if not best.is_empty() else str(pc["id"])


## A name not yet in [param used] (when the pool allows); adds it to [param used].
static func _fresh_name(culture: Dictionary, race: Dictionary, female: bool, used: Array[String], rng: RandomNumberGenerator) -> String:
	var nm: String = _pick_name(culture, race, female, rng)
	for i in 8:
		if not nm in used:
			break
		nm = _pick_name(culture, race, female, rng)
	used.append(nm)
	return nm


## The player's parents, brothers and sisters (oldest first), then spouse and children,
## living or dead.
func player_family() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pc: Dictionary = character(player_character)
	if pc.is_empty():
		return out
	for id in [pc["father"], pc["mother"]]:
		if id != null and not character(str(id)).is_empty():
			out.append(character(str(id)))
	var sibs: Array[Dictionary] = []
	for p in out:
		for id in p["children"]:
			var c: Dictionary = character(str(id))
			if str(id) != player_character and not c.is_empty() and not sibs.has(c):
				sibs.append(c)
	sibs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["born"]) < int(b["born"]))
	out.append_array(sibs)
	# the player's own household: spouse, then children
	var own: Array = ([pc["spouse"]] if pc.get("spouse") != null else []) + (pc.get("children", []) as Array)
	for id in own:
		var c: Dictionary = character(str(id))
		if not c.is_empty() and not out.has(c):
			out.append(c)
	return out


## What character [param id] is to the player: "Father", "Mother", "Older brother",
## "Younger sister" and so on; "" for anyone else.
func kin_to_player(id: String) -> String:
	var c: Dictionary = character(id)
	var female: bool = str(c.get("gender", "")) == "female"
	match kin_role(id):
		"parent":
			return "Mother" if female else "Father"
		"elder_sibling":
			return "Older sister" if female else "Older brother"
		"younger_sibling":
			return "Younger sister" if female else "Younger brother"
		"spouse":
			return "Wife" if female else "Husband"
		"child":
			return "Daughter" if female else "Son"
	return ""


## What character [param id] is to the player, as a role the dialogue reads (social.json
## "kin"): "parent", "elder_sibling", "younger_sibling", "spouse", "child", or "" for
## anyone else.
func kin_role(id: String) -> String:
	var pc: Dictionary = character(player_character)
	var c: Dictionary = character(id)
	if pc.is_empty() or c.is_empty() or id == player_character:
		return ""
	if id == pc["father"] or id == pc["mother"]:
		return "parent"
	if pc.get("spouse") != null and id == str(pc["spouse"]):
		return "spouse"
	if (pc.get("children", []) as Array).has(id) or c["father"] == player_character or c["mother"] == player_character:
		return "child"
	if c["father"] != null and (c["father"] == pc["father"] or c["mother"] == pc["mother"]):
		return "elder_sibling" if int(c["born"]) < int(pc["born"]) else "younger_sibling"
	return ""


## Creates a village at [param site] (see [method build]) with its chief, the chief's parents, spouse and children.
## Draws only from an rng keyed on the site's region, so the result is the same on every run. Returns the village record.
func _add_village(site: Dictionary) -> Dictionary:
	# deterministic rng keyed on the region of this site
	var rng := _rng("village:%d:%d" % [site["region"].x, site["region"].y])
	var v: Dictionary = _new_village(site, rng)
	# -> Rulesets.gd: culture and race data of this village
	var culture: Dictionary = Rulesets.culture(str(v["culture_def"]))
	var race: Dictionary = Rulesets.race(str(v["race"]))

	var chief_gender: String = "male" if rng.randf() < 0.5 else "female"
	var chief_age: int = rng.randi_range(CHIEF_AGE_MIN, CHIEF_AGE_MAX)
	var chief_born: int = -chief_age
	var chief_look: Dictionary = _random_look(race, chief_gender, chief_age, rng)

	# The chief's parents: the father founds the house; either may have died.
	var father: Dictionary = _new_character(_pick_name(culture, race, false, rng), "male",
		chief_born - rng.randi_range(FATHER_AGE_AT_BIRTH.x, FATHER_AGE_AT_BIRTH.y), v, {})
	var mother: Dictionary = _new_character(_pick_name(culture, race, true, rng), "female",
		chief_born - rng.randi_range(MOTHER_AGE_AT_BIRTH.x, MOTHER_AGE_AT_BIRTH.y), v, {})
	father["look"] = _random_look(race, "male", -int(father["born"]), rng)
	mother["look"] = _random_look(race, "female", -int(mother["born"]), rng)
	_maybe_died(father, chief_born, rng)
	_maybe_died(mother, chief_born, rng)
	_marry(father, mother)
	# The chief looks like a child of these parents.
	chief_look = _inherit_look(chief_look, father["look"], mother["look"], race, chief_age, rng)
	var chief: Dictionary = _new_character(_pick_name(culture, race, chief_gender == "female", rng),
		chief_gender, chief_born, v, chief_look)
	chief["role"] = "chief"
	_add_child(father, mother, chief)
	var dyn: String = _new_dynasty(father, v)
	father["dynasty"] = dyn
	chief["dynasty"] = dyn
	dynasties[dyn]["head"] = chief["id"]
	v["chief"] = chief["id"]

	if chief_age >= PARENT_AGE_MIN + 2 and rng.randf() < SPOUSE_CHANCE:
		var sp_gender: String = "female" if chief_gender == "male" else "male"
		var sp_age: int = clampi(chief_age + rng.randi_range(-8, 8), PARENT_AGE_MIN + 2, CHIEF_AGE_MAX + 8)
		var spouse: Dictionary = _new_character(_pick_name(culture, race, sp_gender == "female", rng),
			sp_gender, -sp_age, v, _random_look(race, sp_gender, sp_age, rng))
		_marry(chief, spouse)
		# Children are born once the younger parent is grown.
		var first_year: int = maxi(chief_born, -sp_age) + PARENT_AGE_MIN
		var n: int = rng.randi_range(0, CHILDREN_MAX) if first_year <= 0 else 0
		var births: Array[int] = []
		for i in n:
			births.append(rng.randi_range(first_year, 0))
		births.sort()
		for b in births:
			var g: String = "male" if rng.randf() < 0.5 else "female"
			var mom: Dictionary = spouse if sp_gender == "female" else chief
			var dad: Dictionary = chief if sp_gender == "female" else spouse
			var kid: Dictionary = _new_character(_pick_name(culture, race, g == "female", rng), g, b, v,
				_inherit_look(_random_look(race, g, -b, rng), dad["look"], mom["look"], race, -b, rng))
			kid["dynasty"] = dyn
			_add_child(dad, mom, kid)
	v["people"] = rng.randi_range(RESIDENTS.x, RESIDENTS.y)
	return v


## A village record at [param site]: id, name, culture, religion and race.
func _new_village(site: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	_next_village += 1
	var id: String = "vil_%04d" % _next_village
	var cul_def: String = _culture_map.culture_at(site["pos"], str(site["biome"]))
	var rel_def: String = _culture_map.religion_for(cul_def, id) if cul_def != "" else ""
	var culture: Dictionary = Rulesets.culture(cul_def)
	var races: Array[Dictionary] = Rulesets.culture_races(culture)
	var race: Dictionary = races[rng.randi() % races.size()] if not races.is_empty() else Rulesets.pick_race(rng.randi())
	var v: Dictionary = {
		"id": id,
		"name": village_name(culture, rng),
		"region": site["region"], "tile": site["tile"], "pos": site["pos"], "biome": str(site["biome"]),
		"culture": CultureMap.world_id_of(cultures, cul_def), "culture_def": cul_def,
		"religion": CultureMap.world_id_of(religions, rel_def), "religion_def": rel_def,
		"race": str(race["id"]),
		"chief": "", "people": 0, "tier": "camp", "status": "alive",
		"founded": -rng.randi_range(1, FOUNDED_MAX_YEARS_AGO),
	}
	villages[id] = v
	_by_tile[site["tile"]] = id
	return v


## A village name from [param culture]'s parts: "Blue Cape"; a lowercase suffix joins
## the prefix as one word ("Lirandor"). Two draws from [param rng].
static func village_name(culture: Dictionary, rng: RandomNumberGenerator) -> String:
	var prefixes: Array[String] = ["New"]
	var suffixes: Array[String] = ["Village"]
	if not culture.is_empty():
		prefixes = Rulesets.strings(culture["village_names"]["prefixes"])
		suffixes = Rulesets.strings(culture["village_names"]["suffixes"])
	var pre: String = prefixes[rng.randi() % prefixes.size()]
	var suf: String = suffixes[rng.randi() % suffixes.size()]
	return pre + suf if suf == suf.to_lower() else "%s %s" % [pre, suf]


## Creates and registers a character named [param nm] born in year [param born] (negative = before world start) living in village [param v]; race, culture and religion come from the village. Returns the record.
func _new_character(nm: String, gender: String, born: int, v: Dictionary, look: Dictionary) -> Dictionary:
	_next_character += 1
	var id: String = "chr_%06d" % _next_character
	var l: Dictionary = look.duplicate(true)
	l["gender"] = gender
	l.erase("is_village_chief")
	var c: Dictionary = {
		"id": id, "name": nm, "gender": gender, "born": born, "died": null,
		"race": str(v["race"]), "culture": str(v["culture"]), "religion": str(v["religion"]),
		"dynasty": null, "village": str(v["id"]),
		"father": null, "mother": null, "spouse": null, "children": [],
		"look": l, "role": "family",
	}
	characters[id] = c
	return c


## Creates a dynasty named after [param founder] in village [param v]'s culture. Returns its id.
func _new_dynasty(founder: Dictionary, v: Dictionary) -> String:
	_next_dynasty += 1
	var id: String = "dyn_%04d" % _next_dynasty
	dynasties[id] = {"id": id, "name": "House of %s" % str(founder["name"]), "founder": str(founder["id"]),
		"head": str(founder["id"]), "culture": str(v["culture"])}
	return id


## Marries [param a] and [param b] (sets each other's spouse id).
func _marry(a: Dictionary, b: Dictionary) -> void:
	a["spouse"] = b["id"]
	b["spouse"] = a["id"]


## Records [param kid] as the child of [param father] and [param mother] (both sides).
func _add_child(father: Dictionary, mother: Dictionary, kid: Dictionary) -> void:
	kid["father"] = father["id"]
	kid["mother"] = mother["id"]
	(father["children"] as Array).append(kid["id"])
	(mother["children"] as Array).append(kid["id"])


## Whether [param c] has died by year 0; if so, a death year after [param not_before].
func _maybe_died(c: Dictionary, not_before: int, rng: RandomNumberGenerator) -> void:
	var age: int = -int(c["born"])
	var alive: float = clampf(float(OLD_AGE - age) / float(OLD_AGE - SURE_ALIVE_AGE), 0.0, 1.0)
	if rng.randf() >= alive:
		c["died"] = rng.randi_range(not_before + 1, -1) if not_before + 1 <= -1 else -1


## A random look of [param race] (in-memory form) for someone aged [param age]: a hair
## colour with "age_min" (grey) only from that age on.
static func _random_look(race: Dictionary, gender: String, age: int, rng: RandomNumberGenerator) -> Dictionary:
	var styles: Array = race["hair_styles"]
	var faces: Array = race["faces"]
	var hairs: Array[int] = _hairs_for_age(race, age)
	var look: Dictionary = {
		"gender": gender,
		"skin_index": rng.randi() % (race["skin"] as Array).size(),
		"hair_index": hairs[rng.randi() % hairs.size()],
		"hair_style": int(styles[rng.randi() % styles.size()]["style"]),
		"face_shape": int(faces[rng.randi() % faces.size()]["face"]),
		"outfit_index": rng.randi() % (race["outfits"] as Array).size(),
	}
	Rulesets.tag_race(look, race)
	return look


## [param own] with skin, hair colour and face taken from one parent or the other
## (looks are inherited; dynasty-traits-eras.md §2). Sometimes the skin drifts one shade
## lighter or darker. Grey hair is not inherited: a parent's grey stands for the colour it
## was, so the child of a grey parent takes [param own]'s hair unless the other parent's
## fits [param age].
static func _inherit_look(own: Dictionary, dad: Dictionary, mom: Dictionary, race: Dictionary, age: int, rng: RandomNumberGenerator) -> Dictionary:
	var out: Dictionary = own.duplicate(true)
	var skin: int = int((dad if rng.randf() < 0.5 else mom).get("skin_index", out["skin_index"]))
	if rng.randf() < SKIN_DRIFT_CHANCE:
		var shades: Array[int] = _skins_by_shade(race)
		var at: int = shades.find(skin)
		skin = shades[clampi(at + (1 if rng.randf() < 0.5 else -1), 0, shades.size() - 1)]
	out["skin_index"] = skin
	var hairs: Array[int] = _hairs_for_age(race, age)
	var first: Dictionary = dad if rng.randf() < 0.5 else mom
	for parent in [first, mom if first == dad else dad]:
		var h: int = int(parent.get("hair_index", -1))
		if h in hairs:
			out["hair_index"] = h
			break
	out["face_shape"] = int((dad if rng.randf() < 0.5 else mom).get("face_shape", out.get("face_shape", 0)))
	return out


## Skin positions of [param race] from darkest to lightest.
static func _skins_by_shade(race: Dictionary) -> Array[int]:
	var skins: Array = race["skin"]
	var order: Array[int] = []
	for i in skins.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return Color(str(skins[a]["hex"])).get_luminance() < Color(str(skins[b]["hex"])).get_luminance())
	return order


## Hair colour positions of [param race] someone aged [param age] can have.
static func _hairs_for_age(race: Dictionary, age: int) -> Array[int]:
	var out: Array[int] = []
	var hairs: Array = race["hair"]
	for i in hairs.size():
		if age >= int(hairs[i].get("age_min", 0)):
			out.append(i)
	if out.is_empty():
		out.append(0)
	return out


## A personal name for someone of [param culture] and [param race]; [param female] picks the gender pool. -> Rulesets.person_name.
static func _pick_name(culture: Dictionary, race: Dictionary, female: bool, rng: RandomNumberGenerator) -> String:
	return Rulesets.person_name(culture, race, female, rng)


## A random generator seeded from the world seed and [param key], so each purpose gets its own repeatable stream.
func _rng(key: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("population:%d:%s" % [world_seed, key])
	return rng
