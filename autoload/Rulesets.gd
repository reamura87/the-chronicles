extends Node
## Loads rulesets: folders of JSON files that hold the game's content.
##
## Runs as: autoload "Rulesets" (project.godot), first in the list so every other system can read it
##          while it is being created. Format and rules: docs/modding/rulesets.md.
## Uses: CultureForge (new peoples per world), NameLanguage (names), ActRegistry and Realizer (social
##       acts, speech), PlayerAffection (defaults); FaceExpressionModel, NpcAffect, TerrainEdits, Fertility,
##       VillageGrowth, DictionJudge, FaceRenderer (their validate() runs when a ruleset loads).
## Used by: nearly everything that reads game content: survival_tech_system.gd, GameManager.gd,
##          NPCDialogueUI.gd, and the village/NPC scripts in scenes/world (races, cultures, jobs, speech).
## Add here: a new content file type (add it to FILES, a getter and its validation); loading, merging
##           and validation rules of rulesets.
## Not here: the content itself (rulesets/<id>/*.json); how content is used (the system scripts above).
##
## A ruleset lives in res://rulesets/<id>/ (shipped) or user://rulesets/<id>/ (installed).
## "base" in ruleset.json inherits every file from another ruleset; the child overrides it:
##   - objects merge key by key;
##   - lists whose entries carry an "id" merge by id (new ids are appended);
##   - an entry or value of {"remove": true} deletes the inherited one.

## Id of the ruleset loaded at startup (res://rulesets/ancient_world/): the real ancient world,
## where each world seed makes its own peoples, languages and faiths.
const BASE_ID: String = "ancient_world"
## Folders searched for rulesets. The later one (user://) wins when an id exists in both.
const DIRS: Array[String] = ["res://rulesets/", "user://rulesets/"]
## The JSON files a ruleset may hold, besides ruleset.json. Loaded as each step of
## docs/modding/rulesets.md moves its data out of code.
const FILES: Array[String] = ["rules", "races", "cultures", "religions", "jobs", "social", "speech"]
## JSON has one number type. Numbers under these keys stay floats; every other whole
## number becomes an int, matching what the game code expects.
const FLOAT_KEYS: Array[String] = ["hardness", "reduction"]
## Ear shapes the character renderers draw (races.json "ears").
const EAR_SHAPES: Array[String] = ["round", "pointed"]
## Culture types (after Azgaar's Fantasy Map Generator): where a culture lives shapes how it
## grows. See docs/research/similar-games.md.
const CULTURE_TYPES: Array[String] = ["generic", "naval", "lake", "river", "highland", "hunting", "nomadic"]
## Religion types and forms (after Azgaar's Fantasy Map Generator).
const RELIGION_TYPES: Array[String] = ["folk", "organized", "cult", "heresy"]
const RELIGION_FORMS: Array[String] = ["animism", "ancestor_worship", "nature_worship", "totemism", "shamanism",
	"polytheism", "monotheism", "dualism", "pantheism", "philosophy"]
## Number of hair-style recipes the character renderers draw (races.json "style" is 0..count-1).
const HAIR_STYLE_COUNT: int = 5
## Number of face recipes the character renderers draw (races.json "face" is 0..count-1).
const FACE_COUNT: int = 4

## Manifest (ruleset.json) of the active ruleset.
var info: Dictionary = {}
## Merged content of the active ruleset: file name (without .json) -> parsed data.
var data: Dictionary = {}
## Problems found while loading the active ruleset: "file: path: problem".
var errors: Array[String] = []
## Goes up by one each time a ruleset is activated. Caches of pictures drawn from a look
## (PixelArtFactory, Chief.gd, VillagerNPC.gd, NPCPortraitGenerator) put it in their keys: the
## same look indices mean other colours in another ruleset (e.g. Elf Forest vs Ancient World).
var stamp: int = 0


## Engine constructor: loads the base ruleset, then the one named by the command line
## argument [code]--ruleset=<id>[/code] when given. Runs before any other autoload's _ready.
func _init() -> void:
	if not activate(BASE_ID):
		push_error("Base ruleset failed to load:\n" + "\n".join(errors))
	# Mod authors can start the game straight into a ruleset: godot --path . -- --ruleset=<id>
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ruleset="):
			var id: String = arg.trim_prefix("--ruleset=")
			if not activate(id):
				push_error("Ruleset \"%s\" not loaded:\n%s" % [id, "\n".join(errors)])


## Loads ruleset [param id] (and its base chain) and makes it active. Returns false and
## leaves the previous ruleset active when it has errors; [member errors] lists them.
func activate(id: String) -> bool:
	var found: Dictionary = _load_chain(id, [])
	var errs: Array[String] = found["errors"]
	if errs.is_empty():
		errs = validate(found["data"])
	if not errs.is_empty():
		errors = errs
		return false
	info = found["info"]
	data = found["data"]
	errors = []
	# Keep the authored cultures/religions/races so prepare_world() can restore or replace them.
	_authored = {"cultures": (data.get("cultures", {}) as Dictionary).duplicate(true),
		"religions": (data.get("religions", {}) as Dictionary).duplicate(true),
		"races": (data.get("races", {}) as Dictionary).duplicate(true)}
	_world_seed = -1
	_social = null
	_speech = null
	stamp += 1
	return true


## The authored cultures, religions and races files of the active ruleset, before
## [method prepare_world] replaced them with a world's own.
var _authored: Dictionary = {}
## The seed [method prepare_world] last made cultures for; -1 when the authored ones are active.
var _world_seed: int = -1


## Makes the active ruleset's cultures and faiths for the world with [param world_seed]. A
## ruleset whose rules.json has "world_cultures" gets new peoples with languages of their own
## (CultureForge); any other keeps its authored ones. Call before a world's villages are built.
func prepare_world(world_seed: int) -> void:
	if _authored.is_empty() or world_seed == _world_seed:
		return
	data["cultures"] = (_authored["cultures"] as Dictionary).duplicate(true)
	data["religions"] = (_authored["religions"] as Dictionary).duplicate(true)
	data["races"] = (_authored["races"] as Dictionary).duplicate(true)
	_world_seed = world_seed
	var cfg: Variant = rules().get("world_cultures", null)
	if not cfg is Dictionary or cultures().is_empty():
		return
	var made: Dictionary = CultureForge.forge(world_seed, cultures(), religions(), rules().get("name_generation", {}), cfg)
	(data["cultures"] as Dictionary)["cultures"] = made["cultures"]
	(data["religions"] as Dictionary)["religions"] = made["religions"]
	# People made outside any village (heirs, wanderers) take names from every people.
	var mixed: Dictionary = CultureForge.mixed_names(dicts(made["cultures"]))
	for r in dicts((data["races"] as Dictionary).get("races", [])):
		r["names"] = mixed.duplicate(true)
	_social = null
	_speech = null


## A personal name for a [param female] or male person of [param culture] (a culture
## definition), drawn with [param rng]: made from the culture's language when it has one, else
## picked from its name list, else from [param race]'s.
static func person_name(culture: Dictionary, race: Dictionary, female: bool, rng: RandomNumberGenerator) -> String:
	if culture.get("language") is Dictionary:
		return NameLanguage.from_dict(culture["language"]).person_name(rng, female)
	var src: Dictionary = culture if not culture.is_empty() else race
	var pool: Array[String] = strings((src["names"] as Dictionary)["female" if female else "male"])
	return pool[rng.randi() % pool.size()]


## Every ruleset found in [constant DIRS]: id -> {"info": manifest, "dir": folder path}.
## An id in user:// replaces a shipped one with the same id.
func list_rulesets() -> Dictionary:
	var out: Dictionary = {}
	for root in DIRS:
		var d: DirAccess = DirAccess.open(root)
		if d == null:
			continue
		for sub in d.get_directories():
			var manifest: Variant = _read_json(root + sub + "/ruleset.json")
			if manifest is Dictionary and str((manifest as Dictionary).get("id", "")) == sub:
				out[sub] = {"info": manifest, "dir": root + sub + "/"}
	return out


## The active ruleset's game rules (rules.json).
func rules() -> Dictionary:
	return data.get("rules", {})


## The active ruleset's races (races.json), in file order; the first is the default.
func races() -> Array[Dictionary]:
	return dicts((data.get("races", {}) as Dictionary).get("races", []))


## Race [param id]; the first race when [param id] is empty or unknown.
func race(id: String = "") -> Dictionary:
	var all: Array[Dictionary] = races()
	for r in all:
		if str(r["id"]) == id:
			return r
	return all[0]


## The race of a character appearance dict (key "race_id"; missing means the first race).
func race_of(appearance: Dictionary) -> Dictionary:
	return race(str(appearance.get("race_id", "")))


## A race chosen by "npc_weight" from the whole number [param roll]. With one race no
## roll is needed: callers pass any value and draw no random number.
func pick_race(roll: int) -> Dictionary:
	var all: Array[Dictionary] = races()
	var total: int = 0
	for r in all:
		total += maxi(0, int(r.get("npc_weight", 1)))
	if all.size() == 1 or total <= 0:
		return all[0]
	var x: int = posmod(roll, total)
	for r in all:
		x -= maxi(0, int(r.get("npc_weight", 1)))
		if x < 0:
			return r
	return all[0]


## True when appearances must name their race (more than one race to tell apart).
## With one race the "race_id" key is left out, so appearances (and the portrait seeds
## hashed from them) stay as they were before races existed.
func needs_race_tag() -> bool:
	return races().size() > 1


## Puts race [param r] into [param appearance] when [method needs_race_tag].
func tag_race(appearance: Dictionary, r: Dictionary) -> void:
	if needs_race_tag():
		appearance["race_id"] = str(r["id"])


# ------------------------------------------------------------------------------
# Looks by id (docs/modding/world-file.md, step 1)
#
# In memory an appearance uses list positions and render recipes: "skin_index", "hair_index"
# and "outfit_index" are positions in the race's skin, hair and outfits lists, "hair_style" and
# "face_shape" are the hair-style and face recipes, "race_id" the race (only with more than one race). What is
# saved uses ids instead, so a mod may reorder or add colours without changing anyone:
# {"race", "skin", "hair", "style", "face", "outfit"}. Other keys pass through unchanged.
# ------------------------------------------------------------------------------

## Look lists of a race, in-memory key -> [races.json list, recipe key or "" for a position].
const LOOK_KEYS: Dictionary = {
	"skin_index": ["skin", "skin", ""],
	"hair_index": ["hair", "hair", ""],
	"hair_style": ["style", "hair_styles", "style"],
	"face_shape": ["face", "faces", "face"],
	"outfit_index": ["outfit", "outfits", ""],
}

## [param appearance] (in-memory form) with ids in place of positions and recipes, and
## its race always named. An appearance already in id form is returned as a copy.
func look_to_ids(appearance: Dictionary) -> Dictionary:
	if is_id_look(appearance):
		return appearance.duplicate(true)
	var r: Dictionary = race_of(appearance)
	var out: Dictionary = appearance.duplicate(true)
	out.erase("race_id")
	out["race"] = str(r["id"])
	for mem_key in LOOK_KEYS:
		if not appearance.has(mem_key):
			continue
		out.erase(mem_key)
		var spec: Array = LOOK_KEYS[mem_key]
		var list: Array = r[spec[1]]
		var v: int = int(appearance[mem_key])
		var hit: Dictionary = {}
		if str(spec[2]) == "":
			if v >= 0 and v < list.size():
				hit = list[v]
		else:
			for e in list:
				if int(e[spec[2]]) == v:
					hit = e
					break
		out[spec[0]] = str(hit["id"]) if not hit.is_empty() else str(list[0]["id"])
	return out

## [param look] (id form, as saved) back in the in-memory form. Unknown ids (a colour a mod
## removed) fall back to the race's first entry with a warning; an unknown race to the
## first race. An old save's look (positions, no ids) is returned as a copy.
func look_from_ids(look: Dictionary) -> Dictionary:
	if not is_id_look(look):
		return look.duplicate(true)
	var r: Dictionary = race(str(look.get("race", "")))
	if str(look.get("race", "")) != str(r["id"]):
		push_warning("[Rulesets] look: unknown race \"%s\", using \"%s\"" % [look.get("race", ""), r["id"]])
	var out: Dictionary = look.duplicate(true)
	out.erase("race")
	for mem_key in LOOK_KEYS:
		var spec: Array = LOOK_KEYS[mem_key]
		if not look.has(spec[0]):
			continue
		out.erase(spec[0])
		var list: Array = r[spec[1]]
		var idx: int = -1
		for i in list.size():
			if str(list[i]["id"]) == str(look[spec[0]]):
				idx = i
				break
		if idx < 0:
			push_warning("[Rulesets] look: race \"%s\" has no %s \"%s\", using \"%s\"" % [r["id"], spec[0], look[spec[0]], list[0]["id"]])
			idx = 0
		out[mem_key] = idx if str(spec[2]) == "" else int(list[idx][spec[2]])
	tag_race(out, r)
	return out

## True when [param look] is in the saved id form (it names its skin by id).
static func is_id_look(look: Dictionary) -> bool:
	return look.get("skin") is String or look.get("race") is String


# ------------------------------------------------------------------------------
# Cultures and religions (docs/modding/world-file.md, step 2)
# ------------------------------------------------------------------------------

## Culture definitions of the active ruleset.
func cultures() -> Array[Dictionary]:
	return dicts((data.get("cultures", {}) as Dictionary).get("cultures", []))

## Culture definition [param id]; empty when unknown.
func culture(id: String) -> Dictionary:
	for c in cultures():
		if str(c["id"]) == id:
			return c
	return {}

## Religion definitions of the active ruleset.
func religions() -> Array[Dictionary]:
	return dicts((data.get("religions", {}) as Dictionary).get("religions", []))

## Religion definition [param id]; empty when unknown.
func religion(id: String) -> Dictionary:
	for r in religions():
		if str(r["id"]) == id:
			return r
	return {}

## Job definitions of the active ruleset (jobs.json; design/social-ladder.md §2).
func jobs() -> Array[Dictionary]:
	return dicts((data.get("jobs", {}) as Dictionary).get("jobs", []))

## Job definition [param id]; empty when unknown.
func job(id: String) -> Dictionary:
	for j in jobs():
		if str(j["id"]) == id:
			return j
	return {}

## How people's affection for the player starts and moves (rules.json "affection"):
## [constant PlayerAffection.DEFAULTS] with the ruleset's values over them.
func affection() -> Dictionary:
	var out: Dictionary = PlayerAffection.DEFAULTS.duplicate()
	var own: Variant = rules().get("affection", {})
	if own is Dictionary:
		for k in own:
			out[k] = float(own[k])
	return out

## How much people of era [param era] trust those of their own village (0 = each for
## themselves, 1 = one household): the era's "collectivism", else the last era that names
## one, else 1. Small early villages know and rely on everyone; later eras individualise.
func collectivism(era: int) -> float:
	var list: Array = dicts(rules().get("eras", []))
	var v: float = 1.0
	for i in range(mini(era + 1, list.size())):
		if list[i].has("collectivism"):
			v = float(list[i]["collectivism"])
	return clampf(v, 0.0, 1.0)

## Social acts of the active ruleset (social.json; design/vision/DIALOGUE_SYSTEM.md 4).
## Built once per activation; an empty registry when the ruleset has no social.json.
func social() -> ActRegistry:
	if _social == null:
		_social = ActRegistry.from_data(data.get("social", {}))
	return _social


## Cache of [method social]; set to null whenever the ruleset or world changes.
var _social: ActRegistry = null

## The words and sentence patterns villagers speak with (speech.json), built once per
## active ruleset.
func speech() -> Realizer:
	if _speech == null:
		_speech = Realizer.from_data(data.get("speech", {}))
	return _speech

## Cache of [method speech]; set to null whenever the ruleset or world changes.
var _speech: Realizer = null


## The "settings" object of jobs.json: quota misses, relation changes, skill steps.
func job_settings() -> Dictionary:
	return (data.get("jobs", {}) as Dictionary).get("settings", {})

## Tenet [param id] of the religions file; empty when unknown.
func tenet(id: String) -> Dictionary:
	for t in dicts((data.get("religions", {}) as Dictionary).get("tenets", [])):
		if str(t["id"]) == id:
			return t
	return {}

## The races of culture [param c] that exist in this ruleset (a mod may have removed some).
func culture_races(c: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rid in strings(c.get("races", [])):
		for r in races():
			if str(r["id"]) == rid:
				out.append(r)
	return out


## [param arr] as a typed Array[Dictionary] (JSON arrays are untyped).
static func dicts(arr: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if arr is Array:
		for v in arr:
			if v is Dictionary:
				out.append(v)
	return out


## [param arr] as a typed Array[String].
static func strings(arr: Variant) -> Array[String]:
	var out: Array[String] = []
	if arr is Array:
		for v in arr:
			out.append(str(v))
	return out


# ------------------------------------------------------------------------------
# Loading and merging
# ------------------------------------------------------------------------------
## Folder (with trailing "/") of ruleset [param id], searching user:// before res://; "" when not found.
func _find_dir(id: String) -> String:
	for i in range(DIRS.size() - 1, -1, -1):
		var dir: String = DIRS[i] + id + "/"
		if FileAccess.file_exists(dir + "ruleset.json"):
			return dir
	return ""


## Loads ruleset [param id] and, first, its "base" chain; [param seen] holds the ids already in the chain
## (loop guard). Returns {info, data, errors}: data is every FILES entry merged over the base.
func _load_chain(id: String, seen: Array) -> Dictionary:
	var result: Dictionary = {"info": {}, "data": {}, "errors": [] as Array[String]}
	var errs: Array[String] = result["errors"]
	if id in seen:
		errs.append("ruleset.json: base: loop through %s" % " -> ".join(seen + [id]))
		return result
	var dir: String = _find_dir(id)
	if dir == "":
		errs.append("ruleset.json: no ruleset with id \"%s\"" % id)
		return result
	var manifest: Variant = _read_json(dir + "ruleset.json")
	if not manifest is Dictionary:
		errs.append("%sruleset.json: not a JSON object" % dir)
		return result
	result["info"] = manifest
	var merged: Dictionary = {}
	var base_id: String = str((manifest as Dictionary).get("base", ""))
	if base_id != "":
		var base: Dictionary = _load_chain(base_id, seen + [id])
		errs.append_array(base["errors"])
		merged = base["data"]
	for f in FILES:
		var path: String = dir + f + ".json"
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = _read_json(path)
		if parsed == null:
			errs.append("%s: invalid JSON" % path)
			continue
		parsed = _normalize(parsed, "")
		merged[f] = _merge(merged.get(f, null), parsed)
	result["data"] = merged
	return result


## Parsed JSON of file [param path], or null when the file is missing or invalid.
func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## Whole numbers become ints, except under [constant FLOAT_KEYS].
func _normalize(v: Variant, key: String) -> Variant:
	if v is Dictionary:
		var out: Dictionary = {}
		for k in v:
			out[k] = _normalize(v[k], str(k))
		return out
	if v is Array:
		var arr: Array = []
		for item in v:
			arr.append(_normalize(item, key))
		return arr
	if v is float and not key in FLOAT_KEYS and v == floorf(v):
		return int(v)
	return v


## True for a {"remove": true} marker that deletes an inherited entry.
func _is_removal(v: Variant) -> bool:
	return v is Dictionary and bool((v as Dictionary).get("remove", false))


## Merges [param over] onto [param base] following the inheritance rules in the file header.
func _merge(base: Variant, over: Variant) -> Variant:
	if base is Dictionary and over is Dictionary:
		var out: Dictionary = (base as Dictionary).duplicate(true)
		for k in over:
			if _is_removal(over[k]):
				out.erase(k)
			else:
				out[k] = _merge(out.get(k, null), over[k])
		return out
	if base is Array and over is Array and _has_ids(base) and _has_ids(over):
		var out: Array = (base as Array).duplicate(true)
		for item in over:
			var idx: int = -1
			for i in out.size():
				if str(out[i]["id"]) == str(item["id"]):
					idx = i
					break
			if _is_removal(item):
				if idx >= 0:
					out.remove_at(idx)
			elif idx >= 0:
				out[idx] = _merge(out[idx], item)
			else:
				out.append(item)
		return out
	return over


## True when every entry of [param arr] is a Dictionary with an "id" (so the list merges by id).
func _has_ids(arr: Array) -> bool:
	for item in arr:
		if not (item is Dictionary and (item as Dictionary).has("id")):
			return false
	return true


# ------------------------------------------------------------------------------
# Validation
# ------------------------------------------------------------------------------
## Field types: "s" string, "i" int, "n" number, "b" bool, "o" object, "o[]" non-empty
## list of objects, "S" list of strings,
## "c" cost (object of resource -> int). A trailing "?" marks an optional field.
const SCHEMA: Dictionary = {
	"eras": {"id": "s", "name": "s", "desc": "s", "req_techs": "S",
		"upgrade_cost": "c?", "alt_upgrade": "o?", "settlement": "s?", "collectivism": "n?"},
	"techs": {"id": "s", "era": "i", "name": "s", "desc": "s", "cost": "c", "requires": "S",
		"accepts_alt": "b?", "satisfies": "s?", "path": "s?", "path_slot": "s?"},
	"recipes": {"id": "s", "name": "s", "category": "s", "material": "s", "max_durability": "i",
		"req_tech": "s", "req_era": "i", "cost": "c", "desc": "s",
		"power": "i?", "damage": "i?", "ranged": "b?", "reduction": "n?"},
	"gather": {"tool": "s", "resource": "s", "yield": "i",
		"min_power": "i?", "hardness": "n?", "need_msg": "s?", "extra": "o[]?"},
	"buildings": {"name": "s", "era": "i", "category": "s", "req_tech": "s", "cost": "c",
		"path": "s?", "min_people": "i?", "needs_village": "b?"},
	"races": {"id": "s", "name": "s", "desc": "s?", "ears": "s", "npc_weight": "i?",
		"skin": "o[]", "hair": "o[]", "hair_styles": "o[]", "faces": "o[]", "outfits": "o[]",
		"names": "o", "traits": "S"},
	"cultures": {"id": "s", "name": "s", "desc": "s?", "type": "s", "biomes": "S", "hearths": "i",
		"expansionism": "n", "races": "S?", "religions": "o[]", "names": "o", "village_names": "o",
		"display": "o?", "speech": "o?", "language": "o?"},
	"religions": {"id": "s", "name": "s", "desc": "s?", "type": "s", "form": "s", "spirit": "s",
		"deities": "S", "tenets": "S", "expansionism": "n"},
	"tenets": {"id": "s", "name": "s", "desc": "s?", "opposes": "s?"},
	"jobs": {"id": "s", "name": "s", "desc": "s?", "era_min": "i", "quota": "c", "pay": "c",
		"craft_quota": "c?", "skill": "o"},
	"affection": {"family_start": "n?", "home_start": "n?", "home_spread": "n?", "home_collective": "n?",
		"family_friend_bonus": "n?", "foreign_base": "n?", "foreign_from_village": "n?",
		"hit_victim": "n?", "hit_witness": "n?", "kill_witness": "n?", "kill_per_bond": "n?",
		"kill_village_relation": "n?", "heal_patient": "n?", "heal_close": "n?",
		"close_bond": "n?", "witness_radius": "n?", "refuse_below": "n?", "revenge_below": "n?",
		"revenge_sight": "n?"},
}
## Allowed values of a job's skill "source" (jobs.json).
const JOB_SKILL_SOURCES: Array[String] = ["gather", "hunt"]
## Allowed recipe categories (rules.json "recipes").
const RECIPE_CATEGORIES: Array[String] = ["axe", "pickaxe", "weapon", "armor"]


## Problems in merged ruleset [param d]; empty when it is usable.
func validate(d: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	var r: Variant = d.get("rules", null)
	if not r is Dictionary:
		errs.append("rules.json: missing")
		return errs
	var rd: Dictionary = r
	if not rd.get("start_resources", null) is Dictionary:
		errs.append("rules.json: start_resources: must be an object")
	for section in ["eras", "techs", "recipes"]:
		var list: Variant = rd.get(section, null)
		if not list is Array or (list as Array).is_empty():
			errs.append("rules.json: %s: must be a non-empty list" % section)
			continue
		for i in (list as Array).size():
			_check_fields(list[i], SCHEMA[section], "rules.json: %s[%d]" % [section, i], errs)
	for section in ["gather", "buildings"]:
		var obj: Variant = rd.get(section, null)
		if not obj is Dictionary:
			errs.append("rules.json: %s: must be an object" % section)
			continue
		for k in obj:
			_check_fields(obj[k], SCHEMA[section], "rules.json: %s.%s" % [section, k], errs)
	if rd.has("affection"):
		_check_fields(rd["affection"], SCHEMA["affection"], "rules.json: affection", errs)
		if rd["affection"] is Dictionary:
			for k in rd["affection"]:
				if not SCHEMA["affection"].has(k):
					errs.append("rules.json: affection.%s: unknown setting" % k)
	if errs.is_empty():
		_check_refs(rd, errs)
	_validate_races(d, errs)
	_validate_beliefs(d, errs)
	_validate_jobs(d, errs)
	if d.has("social"):
		if d["social"] is Dictionary:
			errs.append_array(ActRegistry.validate(d["social"], FaceRenderer.expression_names()))
		else:
			errs.append("social.json: must be a JSON object")
	errs.append_array(FaceExpressionModel.validate(FaceExpressionModel.data()))
	errs.append_array(NpcAffect.validate(NpcAffect.data()))
	errs.append_array(TerrainEdits.validate((d.get("rules", {}) as Dictionary).get("terrain_edits", null) if d.get("rules") is Dictionary else null))
	errs.append_array(Fertility.validate((d.get("rules", {}) as Dictionary).get("agriculture", null) if d.get("rules") is Dictionary else null))
	if rd.has("name_generation"):
		errs.append_array(NameLanguage.validate(rd["name_generation"], "rules.json: name_generation"))
	if rd.has("world_cultures") and not rd["world_cultures"] is Dictionary:
		errs.append("rules.json: world_cultures: must be an object")
	for c in dicts((d.get("cultures", {}) as Dictionary).get("cultures", []) if d.get("cultures") is Dictionary else []):
		if c.has("language"):
			errs.append_array(NameLanguage.validate(c["language"], "cultures.json: cultures.%s.language" % c.get("id", "?")))
	errs.append_array(VillageGrowth.validate((d.get("rules", {}) as Dictionary).get("village_growth", null) if d.get("rules") is Dictionary else null))
	errs.append_array(CityPlan.validate((d.get("rules", {}) as Dictionary).get("city", null) if d.get("rules") is Dictionary else null))
	for c in cultures():
		var disp: Variant = c.get("display", {})
		for k in (disp as Dictionary if disp is Dictionary else {}):
			if not k in ["expressiveness", "mask_negative", "leak"] or not (disp[k] is int or disp[k] is float) or float(disp[k]) < 0.0 or float(disp[k]) > 2.0:
				errs.append("cultures.json: %s.display.%s: expressiveness, mask_negative or leak, a number 0..2" % [c.get("id", "?"), k])
	errs.append_array(DictionJudge.validate((d["social"] as Dictionary).get("tones", null) if d.get("social") is Dictionary else null, cultures()))
	if d.has("speech"):
		if d["speech"] is Dictionary:
			errs.append_array(Realizer.validate(d["speech"]))
		else:
			errs.append("speech.json: must be a JSON object")
	return errs


## jobs.json (optional): resource or crafted-item quotas and the skill earned by completing them.
func _validate_jobs(d: Dictionary, errs: Array[String]) -> void:
	var raw: Variant = d.get("jobs", null)
	if raw == null:
		return
	if not raw is Dictionary or not (raw as Dictionary).get("jobs", null) is Array:
		errs.append("jobs.json: jobs: must be a list")
		return
	var recipe_ids: Dictionary = {}
	var rule_data: Variant = d.get("rules", {})
	if rule_data is Dictionary:
		for recipe in dicts((rule_data as Dictionary).get("recipes", [])):
			recipe_ids[str(recipe.get("id", ""))] = true
	var seen: Dictionary = {}
	var list: Array = raw["jobs"]
	for i in list.size():
		var where: String = "jobs.json: jobs[%d]" % i
		_check_fields(list[i], SCHEMA["jobs"], where, errs)
		if not list[i] is Dictionary:
			continue
		var j: Dictionary = list[i]
		if seen.has(str(j.get("id", ""))):
			errs.append("%s: id \"%s\" used twice" % [where, j.get("id", "")])
		seen[str(j.get("id", ""))] = true
		var resource_quota: Variant = j.get("quota", {})
		var craft_quota: Variant = j.get("craft_quota", {})
		var has_resource_quota: bool = resource_quota is Dictionary and not (resource_quota as Dictionary).is_empty()
		var has_craft_quota: bool = craft_quota is Dictionary and not (craft_quota as Dictionary).is_empty()
		if not has_resource_quota and not has_craft_quota:
			errs.append("%s: quota or craft_quota: must name at least one target" % where)
		if craft_quota is Dictionary:
			for recipe_id in craft_quota:
				if int(craft_quota[recipe_id]) < 1:
					errs.append("%s: craft_quota.%s: must be at least 1" % [where, recipe_id])
				if not recipe_ids.has(str(recipe_id)):
					errs.append("%s: craft_quota.%s: unknown recipe" % [where, recipe_id])
		var sk: Variant = j.get("skill", null)
		if sk is Dictionary:
			var has_gather_skill: bool = sk.has("source") or sk.has("resource")
			if has_gather_skill:
				if not str(sk.get("source", "")) in JOB_SKILL_SOURCES:
					errs.append("%s: skill.source: must be one of %s" % [where, ", ".join(JOB_SKILL_SOURCES)])
				if not sk.get("resource", null) is String:
					errs.append("%s: skill.resource: must be a string" % where)
			elif not sk.has("craft_categories"):
				errs.append("%s: skill: must define gather fields or craft_categories" % where)
			if sk.has("craft_categories"):
				var categories: Variant = sk["craft_categories"]
				if not categories is Array:
					errs.append("%s: skill.craft_categories: must be a list" % where)
				else:
					for category in categories:
						if not str(category) in RECIPE_CATEGORIES:
							errs.append("%s: skill.craft_categories: unknown category \"%s\"" % [where, category])
			if sk.has("durability_bonus_per_level"):
				var bonus: Variant = sk["durability_bonus_per_level"]
				if not (bonus is int or bonus is float) or float(bonus) < 0.0 or float(bonus) > 1.0:
					errs.append("%s: skill.durability_bonus_per_level: must be a number from 0 to 1" % where)


## cultures.json and religions.json: fields, types, and every reference by id.
func _validate_beliefs(d: Dictionary, errs: Array[String]) -> void:
	var rel_file: Dictionary = d.get("religions", {}) if d.get("religions") is Dictionary else {}
	var tenets: Dictionary = {}
	for t in _list_of(rel_file, "tenets", "religions.json", errs):
		var where: String = "religions.json: tenets[%s]" % str((t as Dictionary).get("id", "?"))
		_check_fields(t, SCHEMA["tenets"], where, errs)
		tenets[str((t as Dictionary).get("id", ""))] = t
	for t in tenets.values():
		var opp: String = str(t.get("opposes", ""))
		if opp != "" and not tenets.has(opp):
			errs.append("religions.json: tenets.%s.opposes: unknown tenet \"%s\"" % [t["id"], opp])
	var religion_ids: Dictionary = {}
	for r in _list_of(rel_file, "religions", "religions.json", errs):
		var where: String = "religions.json: religions.%s" % str((r as Dictionary).get("id", "?"))
		var n0: int = errs.size()
		_check_fields(r, SCHEMA["religions"], where, errs)
		if errs.size() > n0:
			continue
		if religion_ids.has(r["id"]):
			errs.append("%s: duplicate id" % where)
		religion_ids[r["id"]] = true
		if not str(r["type"]) in RELIGION_TYPES:
			errs.append("%s.type: must be one of %s" % [where, ", ".join(RELIGION_TYPES)])
		if not str(r["form"]) in RELIGION_FORMS:
			errs.append("%s.form: must be one of %s" % [where, ", ".join(RELIGION_FORMS)])
		var held: Array[String] = strings(r["tenets"])
		for tid in held:
			if not tenets.has(tid):
				errs.append("%s.tenets: unknown tenet \"%s\"" % [where, tid])
			elif str(tenets[tid].get("opposes", "")) in held and tid < str(tenets[tid]["opposes"]):
				errs.append("%s.tenets: \"%s\" and \"%s\" oppose each other" % [where, tid, tenets[tid]["opposes"]])
	var cul_file: Dictionary = d.get("cultures", {}) if d.get("cultures") is Dictionary else {}
	var culture_ids: Dictionary = {}
	for c in _list_of(cul_file, "cultures", "cultures.json", errs):
		var where: String = "cultures.json: cultures.%s" % str((c as Dictionary).get("id", "?"))
		var n0: int = errs.size()
		_check_fields(c, SCHEMA["cultures"], where, errs)
		if errs.size() > n0:
			continue
		if culture_ids.has(c["id"]):
			errs.append("%s: duplicate id" % where)
		culture_ids[c["id"]] = true
		if not str(c["type"]) in CULTURE_TYPES:
			errs.append("%s.type: must be one of %s" % [where, ", ".join(CULTURE_TYPES)])
		if int(c["hearths"]) < 1:
			errs.append("%s.hearths: must be 1 or more" % where)
		if (c["religions"] as Array).is_empty():
			errs.append("%s.religions: must name at least one religion" % where)
		for e in c["religions"]:
			if not religion_ids.has(str((e as Dictionary).get("id", ""))) or not (e as Dictionary).get("weight") is int:
				errs.append("%s.religions: each needs a known religion \"id\" and a whole-number \"weight\" (got %s)" % [where, JSON.stringify(e)])
		for key in ["names", "village_names"]:
			var parts: Array = ["male", "female"] if key == "names" else ["prefixes", "suffixes"]
			for part in parts:
				var lst: Variant = (c[key] as Dictionary).get(part)
				if not lst is Array or (lst as Array).is_empty():
					errs.append("%s.%s.%s: must be a non-empty list of text" % [where, key, part])


## The non-empty list [param key] of a beliefs file, or an error and an empty list.
func _list_of(file: Dictionary, key: String, fname: String, errs: Array[String]) -> Array:
	var v: Variant = file.get(key)
	if not v is Array or (v as Array).is_empty():
		errs.append("%s: %s: must be a non-empty list" % [fname, key])
		return []
	return v


## races.json: unique ids, ear shape, colour lists, hair/face recipes, outfits (3 colours), names, traits.
func _validate_races(d: Dictionary, errs: Array[String]) -> void:
	var rc: Variant = d.get("races", null)
	var list: Variant = rc.get("races", null) if rc is Dictionary else null
	if not list is Array or (list as Array).is_empty():
		errs.append("races.json: races: must be a non-empty list")
		return
	var seen: Dictionary = {}
	for i in (list as Array).size():
		var where: String = "races.json: races[%d]" % i
		var n0: int = errs.size()
		_check_fields(list[i], SCHEMA["races"], where, errs)
		if errs.size() > n0:
			continue
		var r: Dictionary = list[i]
		where = "races.json: races.%s" % r["id"]
		if seen.has(r["id"]):
			errs.append("%s: duplicate id" % where)
		seen[r["id"]] = true
		if not str(r["ears"]) in EAR_SHAPES:
			errs.append("%s.ears: must be one of %s" % [where, ", ".join(EAR_SHAPES)])
		for key in ["skin", "hair", "hair_styles", "faces", "outfits"]:
			_check_look_ids(r[key], "%s.%s" % [where, key], errs)
		for key in ["skin", "hair"]:
			for j in (r[key] as Array).size():
				var e: Dictionary = r[key][j]
				if not (e.get("name") is String and e.get("hex") is String and Color.html_is_valid(str(e["hex"]))):
					errs.append("%s.%s[%d]: needs \"name\" and a colour \"hex\"" % [where, key, j])
				if e.has("age_min") and not (e["age_min"] is int and int(e["age_min"]) >= 0):
					errs.append("%s.%s[%d].age_min: must be a whole number of years" % [where, key, j])
		_check_recipe_list(r["hair_styles"], "style", HAIR_STYLE_COUNT, "%s.hair_styles" % where, errs)
		_check_recipe_list(r["faces"], "face", FACE_COUNT, "%s.faces" % where, errs)
		for j in (r["outfits"] as Array).size():
			var o: Dictionary = r["outfits"][j]
			var ok: bool = o.get("name") is String
			for who in ["chief", "npc"]:
				var tri: Variant = o.get(who)
				ok = ok and tri is Array and (tri as Array).size() == 3
				if ok:
					for h in tri:
						ok = ok and h is String and Color.html_is_valid(str(h))
			if not ok:
				errs.append("%s.outfits[%d]: needs \"name\" and \"chief\"/\"npc\" lists of 3 colours (mid, dark, light)" % [where, j])
		for g in ["male", "female"]:
			var names: Variant = (r["names"] as Dictionary).get(g)
			if not names is Array or (names as Array).is_empty():
				errs.append("%s.names.%s: must be a non-empty list of text" % [where, g])
		if (r["traits"] as Array).is_empty():
			errs.append("%s.traits: must not be empty" % where)


## Every entry of a look list needs a unique "id" of lower-case letters, digits and "_".
func _check_look_ids(list: Array, where: String, errs: Array[String]) -> void:
	var seen: Dictionary = {}
	var re := RegEx.create_from_string("^[a-z0-9_]+$")
	for j in list.size():
		var id: Variant = (list[j] as Dictionary).get("id") if list[j] is Dictionary else null
		if not id is String or re.search(str(id)) == null:
			errs.append("%s[%d]: needs an \"id\" of lower-case letters, digits and _" % [where, j])
		elif seen.has(id):
			errs.append("%s: duplicate id \"%s\"" % [where, id])
		else:
			seen[id] = true


## Every entry of a hair-style/face list needs a "name" and a recipe number [param key] in 0..[param count]-1.
func _check_recipe_list(list: Array, key: String, count: int, where: String, errs: Array[String]) -> void:
	for j in list.size():
		var e: Dictionary = list[j]
		if not (e.get("name") is String and e.get(key) is int and int(e[key]) >= 0 and int(e[key]) < count):
			errs.append("%s[%d]: needs \"name\" and \"%s\" 0-%d" % [where, j, key, count - 1])


## Checks [param entry] against [param schema] (field -> type code, see [constant SCHEMA]); appends one
## message per problem to [param errs], prefixed with [param where].
func _check_fields(entry: Variant, schema: Dictionary, where: String, errs: Array[String]) -> void:
	if not entry is Dictionary:
		errs.append("%s: must be an object" % where)
		return
	for field in schema:
		var t: String = schema[field]
		var optional: bool = t.ends_with("?")
		t = t.trim_suffix("?")
		if not (entry as Dictionary).has(field):
			if not optional:
				errs.append("%s: missing \"%s\"" % [where, field])
			continue
		var v: Variant = entry[field]
		var ok: bool = true
		match t:
			"s": ok = v is String
			"i": ok = v is int
			"n": ok = v is int or v is float
			"b": ok = v is bool
			"o": ok = v is Dictionary
			"o[]":
				ok = v is Array and not (v as Array).is_empty()
				if ok:
					for o in v:
						ok = ok and o is Dictionary
			"S":
				ok = v is Array
				if ok:
					for s in v:
						ok = ok and s is String
			"c":
				ok = v is Dictionary
				if ok:
					for k in v:
						ok = ok and v[k] is int and int(v[k]) >= 0
		if not ok:
			errs.append("%s.%s: wrong type (expected %s)" % [where, field, _type_name(t)])


## Human-readable name of schema type code [param t], used in error messages.
func _type_name(t: String) -> String:
	match t:
		"s": return "text"
		"i": return "whole number"
		"n": return "number"
		"b": return "true/false"
		"o": return "object"
		"o[]": return "non-empty list of objects"
		"S": return "list of text"
		"c": return "cost object of whole numbers"
	return t


## Cross references in rules.json: tech ids in requires/satisfies/req_techs/req_tech exist, tech era is
## valid, recipe category is known, no duplicate tech ids.
func _check_refs(rd: Dictionary, errs: Array[String]) -> void:
	var tech_ids: Dictionary = {}
	for t in rd["techs"]:
		if tech_ids.has(t["id"]):
			errs.append("rules.json: techs: duplicate id \"%s\"" % t["id"])
		tech_ids[t["id"]] = true
	var era_count: int = (rd["eras"] as Array).size()
	for t in rd["techs"]:
		for req in t["requires"]:
			if not tech_ids.has(req):
				errs.append("rules.json: techs.%s.requires: unknown tech \"%s\"" % [t["id"], req])
		if str(t.get("satisfies", "")) != "" and not tech_ids.has(t["satisfies"]):
			errs.append("rules.json: techs.%s.satisfies: unknown tech \"%s\"" % [t["id"], t["satisfies"]])
		if int(t["era"]) < 0 or int(t["era"]) >= era_count:
			errs.append("rules.json: techs.%s.era: no era %d" % [t["id"], t["era"]])
	for e in rd["eras"]:
		for req in e["req_techs"]:
			if not tech_ids.has(req):
				errs.append("rules.json: eras.%s.req_techs: unknown tech \"%s\"" % [e["id"], req])
	for r in rd["recipes"]:
		if str(r["req_tech"]) != "" and not tech_ids.has(r["req_tech"]):
			errs.append("rules.json: recipes.%s.req_tech: unknown tech \"%s\"" % [r["id"], r["req_tech"]])
		if not str(r["category"]) in RECIPE_CATEGORIES:
			errs.append("rules.json: recipes.%s.category: must be one of %s" % [r["id"], ", ".join(RECIPE_CATEGORIES)])
	for k in rd["buildings"]:
		var b: Dictionary = rd["buildings"][k]
		if str(b["req_tech"]) != "" and not tech_ids.has(b["req_tech"]):
			errs.append("rules.json: buildings.%s.req_tech: unknown tech \"%s\"" % [k, b["req_tech"]])
