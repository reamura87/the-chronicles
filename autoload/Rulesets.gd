extends Node
## Loads rulesets: folders of JSON files that hold the game's content.
## Autoload "Rulesets", first in the autoload list so every other system can read it
## while it is being created. Format and rules: docs/modding/rulesets.md.
##
## A ruleset lives in res://rulesets/<id>/ (shipped) or user://rulesets/<id>/ (installed).
## "base" in ruleset.json inherits every file from another ruleset; the child overrides it:
##   - objects merge key by key;
##   - lists whose entries carry an "id" merge by id (new ids are appended);
##   - an entry or value of {"remove": true} deletes the inherited one.

const BASE_ID: String = "nusantara_purba"
const DIRS: Array[String] = ["res://rulesets/", "user://rulesets/"]
## The JSON files a ruleset may hold, besides ruleset.json. Loaded as each step of
## docs/modding/rulesets.md moves its data out of code.
const FILES: Array[String] = ["rules"]
## JSON has one number type. Numbers under these keys stay floats; every other whole
## number becomes an int, matching what the game code expects.
const FLOAT_KEYS: Array[String] = ["hardness", "reduction"]

## Manifest (ruleset.json) of the active ruleset.
var info: Dictionary = {}
## Merged content of the active ruleset: file name (without .json) -> parsed data.
var data: Dictionary = {}
## Problems found while loading the active ruleset: "file: path: problem".
var errors: Array[String] = []


func _init() -> void:
	if not activate(BASE_ID):
		push_error("Base ruleset failed to load:\n" + "\n".join(errors))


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
	return true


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
func _find_dir(id: String) -> String:
	for i in range(DIRS.size() - 1, -1, -1):
		var dir: String = DIRS[i] + id + "/"
		if FileAccess.file_exists(dir + "ruleset.json"):
			return dir
	return ""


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


func _is_removal(v: Variant) -> bool:
	return v is Dictionary and bool((v as Dictionary).get("remove", false))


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


func _has_ids(arr: Array) -> bool:
	for item in arr:
		if not (item is Dictionary and (item as Dictionary).has("id")):
			return false
	return true


# ------------------------------------------------------------------------------
# Validation
# ------------------------------------------------------------------------------
## Field types: "s" string, "i" int, "n" number, "b" bool, "S" list of strings,
## "c" cost (object of resource -> int). A trailing "?" marks an optional field.
const SCHEMA: Dictionary = {
	"eras": {"id": "s", "name": "s", "desc": "s", "req_techs": "S",
		"upgrade_cost": "c?", "alt_upgrade": "o?"},
	"techs": {"id": "s", "era": "i", "name": "s", "desc": "s", "cost": "c", "requires": "S",
		"accepts_alt": "b?", "satisfies": "s?", "path": "s?", "path_slot": "s?"},
	"recipes": {"id": "s", "name": "s", "category": "s", "material": "s", "max_durability": "i",
		"req_tech": "s", "req_era": "i", "cost": "c", "desc": "s",
		"power": "i?", "damage": "i?", "ranged": "b?", "reduction": "n?"},
	"gather": {"tool": "s", "resource": "s", "yield": "i",
		"min_power": "i?", "hardness": "n?", "need_msg": "s?"},
	"buildings": {"nama": "s", "era": "i", "kategori": "s", "req_tech": "s", "cost": "c",
		"path": "s?"},
}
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
	if errs.is_empty():
		_check_refs(rd, errs)
	return errs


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


func _type_name(t: String) -> String:
	match t:
		"s": return "text"
		"i": return "whole number"
		"n": return "number"
		"b": return "true/false"
		"o": return "object"
		"S": return "list of text"
		"c": return "cost object of whole numbers"
	return t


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
