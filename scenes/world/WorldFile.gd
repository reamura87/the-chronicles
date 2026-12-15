class_name WorldFile
extends RefCounted
## The world file: one save as readable JSON (docs/modding/world-file.md, step 4).
##
## Top level: who and what exists (cultures, religions, dynasties, villages, characters,
## events, the player) with their ids, so a world can be read in any text editor. Under
## "game": everything else the save holds (resources, tech, buildings, chunks, time...).
##
## Values JSON cannot hold are written as text starting with "@", in Godot's own notation,
## and read back exactly: "@Vector2(12.5, -3)", "@Vector2i(4, 9)". A whole-number float is
## "@100.0" so it stays a float; every other number is a plain JSON number. A dictionary key
## that is not text is written the same way ("@Vector2i(3, 4)": ...). Text that itself
## starts with "@" gets a second "@".
##
## Runs as: static helper class, never instanced.
## Uses: WorldPopulation (scenes/world/WorldPopulation.gd: the world entries inside a save).
## Used by: autoload/GameManager.gd (save, load and the debug copy).
## Add here: changes to the save file layout (new top-level fields, new encodable types, format version bumps).
## Not here: what goes into a save -> GameManager._collect_current_state; the world entries themselves -> scenes/world/WorldPopulation.gd.

## Version of this layout; a reader refuses a newer one.
const FORMAT: int = 1
## State keys that live at the top of the file instead of under "game".
const TOP_KEYS: Array[String] = ["world_seed", "world_name", "ruleset", "timestamp", "save_label",
	"is_autosave", "playtime", "time_state", "player_name", "player_appearance"]


## The world-file document for save [param state] (GameManager._collect_current_state)
## and [param pop] (may be null: the world entries are then left out).
static func from_state(state: Dictionary, pop: WorldPopulation) -> Dictionary:
	# Top level: identity, date and the world's people and places (readable in a text editor).
	var doc: Dictionary = {
		"format": FORMAT,
		"seed": state.get("world_seed", 0),
		"world_name": state.get("world_name", ""),
		"ruleset": state.get("ruleset", {}),
		"saved_at": state.get("timestamp", ""),
		"label": state.get("save_label", ""),
		"autosave": state.get("is_autosave", false),
		"playtime": state.get("playtime", 0.0),
		"date": state.get("time_state", {}),
	}
	# -> WorldPopulation.gd: to_dict() gives the cultures, villages, characters and player entries.
	var world: Dictionary = pop.to_dict() if pop != null else {}
	for k in ["cultures", "religions", "dynasties", "villages", "characters"]:
		doc[k] = world.get(k, {})
	doc["events"] = []
	var player: Dictionary = (world.get("player", {}) as Dictionary).duplicate()
	player["name"] = state.get("player_name", "")
	player["look"] = state.get("player_appearance", {})
	doc["player"] = player
	# Everything else the save holds goes under "game".
	var game: Dictionary = {}
	for k in state:
		if not str(k) in TOP_KEYS:
			game[k] = state[k]
	doc["game"] = game
	return encode(doc)


## Save state from world-file document [param doc] (the inverse of from_state): the flat
## dictionary GameManager reads, plus "population" (the world entries, for
## WorldPopulation.from_dict) when the file has any. Empty when [param doc] is not a world
## file this version can read.
static func to_state(doc: Dictionary) -> Dictionary:
	if not is_world_file(doc) or int(doc["format"]) > FORMAT:
		return {}
	var d: Dictionary = decode(doc)
	var state: Dictionary = (d.get("game", {}) as Dictionary).duplicate()
	state["world_seed"] = d.get("seed", 0)
	state["world_name"] = d.get("world_name", "")
	state["ruleset"] = d.get("ruleset", {})
	state["timestamp"] = d.get("saved_at", "")
	state["save_label"] = d.get("label", "")
	state["is_autosave"] = d.get("autosave", false)
	state["playtime"] = d.get("playtime", 0.0)
	state["time_state"] = d.get("date", {})
	var player: Dictionary = d.get("player", {})
	state["player_name"] = player.get("name", "")
	state["player_appearance"] = player.get("look", {})
	# Pass the world entries on so WorldPopulation.from_dict can restore them.
	if not (d.get("villages", {}) as Dictionary).is_empty():
		state["population"] = {
			"cultures": d.get("cultures", {}), "religions": d.get("religions", {}),
			"dynasties": d.get("dynasties", {}), "villages": d.get("villages", {}),
			"characters": d.get("characters", {}), "player": player,
		}
	return state


## Whether [param d] is a world-file document (and not an old flat save).
static func is_world_file(d: Variant) -> bool:
	return d is Dictionary and (d as Dictionary).has("format") and (d as Dictionary).has("game")


## Writes [param doc] to [param path] as JSON: one compact line, or indented with tabs when
## [param pretty] (the debug copy, for reading in an editor). False when it cannot be written.
## The text goes to a temporary file beside [param path] first and replaces it only once it is
## fully written, so a crash, a full disk or a failed write leaves the previous save untouched
## (opening a file for writing empties it at once).
static func write(path: String, doc: Dictionary, pretty: bool = false) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp: String = path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	var stored: bool = f.store_string(JSON.stringify(doc, "\t" if pretty else "", false, true))
	var err: int = f.get_error()
	f.close()
	if not stored or err != OK:
		DirAccess.remove_absolute(tmp)
		return false
	if DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(tmp)
		return false
	return true


## The world-file document at [param path]; empty when missing or not a world file.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if is_world_file(parsed) else {}


## [param v] as plain JSON values (see the class notes).
static func encode(v: Variant) -> Variant:
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT:
			return v
		TYPE_FLOAT:
			var x: float = v
			# JSON has no nan/inf: written bare they make the whole file unreadable, so they are text too.
			return "@" + var_to_str(x) if not is_finite(x) or x == floorf(x) else x
		TYPE_STRING, TYPE_STRING_NAME:
			var s: String = str(v)
			return "@" + s if s.begins_with("@") else s
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in v:
				var key: String = encode(k) if (k is String or k is StringName) else "@" + var_to_str(k)
				out[key] = encode(v[k])
			return out
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, \
		TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			if typeof(v) != TYPE_ARRAY:
				return "@" + var_to_str(v)
			var arr: Array = []
			for e in v:
				arr.append(encode(e))
			return arr
		_:
			return "@" + var_to_str(v)


## [param v] read back from encode()'s form: whole JSON numbers are ints.
static func decode(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var x: float = v
			return int(x) if x == floorf(x) and absf(x) < 9.0e15 else x
		TYPE_STRING:
			return _decode_text(v)
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in v:
				out[_decode_text(str(k))] = decode(v[k])
			return out
		TYPE_ARRAY:
			var arr: Array = []
			for e in v:
				arr.append(decode(e))
			return arr
		_:
			return v


## Types a "@" value may hold; anything else (an Object, a Resource) is refused, so a
## shared save file cannot make the game build objects.
const ALLOWED_TYPES: Array[String] = ["Vector2", "Vector2i", "Vector3", "Vector3i", "Vector4",
	"Vector4i", "Rect2", "Rect2i", "Color", "PackedStringArray", "PackedInt32Array",
	"PackedInt64Array", "PackedFloat32Array", "PackedFloat64Array", "PackedVector2Array"]


## How var_to_str writes a float that is not a number or not finite (see encode).
const NON_FINITE: Array[String] = ["nan", "inf", "inf_neg"]


## One text value: plain text stays, "@@x" becomes "@x", "@Type(...)" is parsed back to the Godot value (allowed types only).
static func _decode_text(s: String) -> Variant:
	if not s.begins_with("@"):
		return s
	if s.begins_with("@@"):
		return s.substr(1)
	var body: String = s.substr(1)
	var paren: int = body.find("(")
	var head: String = body.substr(0, paren) if paren > 0 else ""
	if head != "" and not head in ALLOWED_TYPES:
		push_warning("[WorldFile] refused value %s" % s.left(60))
		return null
	if head == "" and body in NON_FINITE:
		return str_to_var(body)
	if head == "" and not body.is_valid_float():
		return s
	return str_to_var(body)
