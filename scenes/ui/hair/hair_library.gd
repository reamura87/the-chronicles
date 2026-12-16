class_name HairLibrary
extends RefCounted
## The player's own shelf of painted hair styles, kept as one JSON file per style in
## user://hair_styles/. It lets a style made in one world be used in another: the world file
## only ever holds the style the character wears (look["custom_hair"]), the shelf is outside
## any world and nothing in the game depends on it.
##
## Runs as: static helper class, never instanced.
## Uses: CustomHair (checks every style it reads), FileAccess, DirAccess.
## Used by: scenes/ui/hair/hair_paint_editor.gd.
## Add here: renaming, import/export.
## Not here: the style format -> sim/hair/custom_hair.gd; the world file -> scenes/world/WorldFile.gd.

## Folder of the shelf.
const DIR: String = "user://hair_styles/"
## Longest style name kept.
const NAME_MAX: int = 40


## [param raw] reduced to a safe file name: letters, digits, spaces, "-" and "_", at most NAME_MAX long.
## Empty when nothing usable is left.
static func clean_name(raw: String) -> String:
	var out: String = ""
	for ch in raw.strip_edges():
		var u: int = ch.unicode_at(0)
		var ok: bool = (u >= 48 and u <= 57) or (u >= 65 and u <= 90) or (u >= 97 and u <= 122) or ch == " " or ch == "-" or ch == "_"
		if ok:
			out += ch
	return out.strip_edges().substr(0, NAME_MAX)


## Names of the styles on the shelf, sorted.
static func names() -> Array[String]:
	var out: Array[String] = []
	var d: DirAccess = DirAccess.open(DIR)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".json"):
			out.append(f.trim_suffix(".json"))
	out.sort()
	return out


## Puts [param doc] on the shelf as [param raw_name]. False when the name is empty, the style is
## not valid, or the file cannot be written.
static func save(raw_name: String, doc: Dictionary) -> bool:
	var n: String = clean_name(raw_name)
	if n == "" or not CustomHair.is_valid(doc):
		return false
	DirAccess.make_dir_recursive_absolute(DIR)
	var f: FileAccess = FileAccess.open(DIR + n + ".json", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(doc))
	return true


## The style called [param raw_name], or an empty Dictionary when it is missing or damaged.
static func load_style(raw_name: String) -> Dictionary:
	var n: String = clean_name(raw_name)
	var path: String = DIR + n + ".json"
	if n == "" or not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not CustomHair.is_valid(json.data):
		return {}
	return json.data


## Removes the style called [param raw_name]. False when there was none.
static func remove(raw_name: String) -> bool:
	var n: String = clean_name(raw_name)
	if n == "" or not FileAccess.file_exists(DIR + n + ".json"):
		return false
	return DirAccess.remove_absolute(DIR + n + ".json") == OK
