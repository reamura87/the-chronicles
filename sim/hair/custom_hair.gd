class_name CustomHair
extends RefCounted
## A hair style the player painted by hand (front view) plus the other views made from it.
##
## The painting is one 64x80 RGBA image of the front of the head and shoulders. HairSynth
## builds four more views from it (front diagonal, side, back diagonal, back) so the
## character is covered from every side the sprite turns to. A style is kept as one plain
## Dictionary inside the look ("custom_hair"), so it travels with the player in the world
## file and needs no image file on disk (CANON L13: assets are made by code or by the player).
##
## Runs as: static helper class, never instanced.
## Uses: nothing but Image and Marshalls (pure data, no nodes; CANON §5).
## Used by: HairSynth.gd, HairPlan.gd (make the views), scenes/ui/hair/hair_paint_editor.gd (the painter),
##          autoload/pixel_art/pa_hm_face.gd (world sprite), scenes/ui/portrait/character_composer.gd (portrait),
##          autoload/GameManager.gd (checks a loaded look).
## Add here: new fields of the stored style, new validity checks, the canvas size.
## Not here: how views are generated -> HairSynth.gd; how the style is drawn -> pa_hm_face.gd, character_composer.gd.
##
## Stored form (look["custom_hair"]):
##   {"v": 1, "id": "<hash of the painting>", "front": "<base64 PNG, 64x80>",
##    "views": {"d42": "<base64 PNG>", "side": ..., "d138": ..., "back": ...},
##    "plan": {...HairPlan...}, "by": "local" | "ai", "seed": 12345}
## "views" may be missing or damaged; then they are rebuilt from "front" and "plan".

## Version of the stored form; a reader ignores a style from a newer version.
const VERSION: int = 1
## Width of the painting canvas in cells.
const W: int = 64
## Height of the painting canvas in cells.
const H: int = 80
## Cell column of the head's centre line.
const FACE_CX: float = 32.0
## Cell row of the face's centre (the middle between hairline and chin).
const FACE_CY: float = 34.0
## Half width of the face in cells (the face is drawn this wide in every renderer).
const FACE_RX: float = 13.0
## Half height of the face in cells.
const FACE_RY: float = 16.0
## The views made from the painting, in turning order, with the body yaw of each in degrees
## (0 = facing the viewer, 180 = back to the viewer). "front" is the painting itself.
const VIEW_YAW: Dictionary = {"front": 0.0, "d42": 42.0, "side": 90.0, "d138": 138.0, "back": 180.0}
## Longest base64 text accepted for one image (a saved file is read as untrusted input).
const MAX_B64: int = 60000

## Decoded images by "<id>|<view>", so a sprite frame does not decode PNG again.
static var _cache: Dictionary = {}


## True when [param d] is a style this version can draw: the right version, a 64x80 front painting.
static func is_valid(d: Variant) -> bool:
	if not (d is Dictionary):
		return false
	var doc: Dictionary = d
	if int(doc.get("v", 0)) != VERSION or not (doc.get("front", null) is String):
		return false
	return front_image(doc) != null


## The style inside [param look], or an empty Dictionary when there is none or it is damaged.
static func of(look: Dictionary) -> Dictionary:
	var d: Variant = look.get("custom_hair", null)
	return (d as Dictionary) if is_valid(d) else {}


## [param look] with a damaged "custom_hair" removed (a look read from a save is cleaned with this).
static func clean_look(look: Dictionary) -> Dictionary:
	if look.has("custom_hair") and not is_valid(look["custom_hair"]):
		var out: Dictionary = look.duplicate(true)
		out.erase("custom_hair")
		return out
	return look


## Short stable id for painting [param front] (FNV-1a over its pixels), as 16 hex digits.
static func id_of(front: Image) -> String:
	return "%016x" % KeyedRng.fnv1a64(Marshalls.raw_to_base64(front.get_data()))


## A new stored style from [param front], its [param views] (id -> Image, may be empty),
## [param plan], the generator name [param by] ("local" or "ai") and [param seed_n].
static func make(front: Image, views: Dictionary, plan: Dictionary, by: String, seed_n: int) -> Dictionary:
	var vs: Dictionary = {}
	for k in views:
		# the front view is the painting itself, unless the generator added something to it (a topknot)
		if k != "front" or (views[k] as Image).get_data() != front.get_data():
			vs[str(k)] = encode_png(views[k] as Image)
	return {"v": VERSION, "id": id_of(front), "front": encode_png(front), "views": vs, "plan": plan.duplicate(true),
		"by": by, "seed": seed_n}


## [param img] as base64 PNG text.
static func encode_png(img: Image) -> String:
	return Marshalls.raw_to_base64(img.save_png_to_buffer())


## The image in base64 PNG [param text] as RGBA8 at exactly W x H, or null when it is not one.
static func decode_png(text: String) -> Image:
	if text.length() < 16 or text.length() > MAX_B64:
		return null
	var img := Image.new()
	if img.load_png_from_buffer(Marshalls.base64_to_raw(text)) != OK:
		return null
	if img.get_width() != W or img.get_height() != H:
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


## The front painting of [param doc] (cached), or null when it cannot be read.
static func front_image(doc: Dictionary) -> Image:
	return _cached(doc, "front", str(doc.get("front", "")))


## View [param view] ("front", "d42", "side", "d138", "back") of [param doc] (cached), or null when the
## style has no such readable view ("front" is the painting unless a topknot was added to it). The caller rebuilds missing views with HairSynth.ensure_views.
static func view_image(doc: Dictionary, view: String) -> Image:
	var vs: Variant = doc.get("views", {})
	if not (vs is Dictionary) or not (vs as Dictionary).has(view):
		return front_image(doc) if view == "front" else null
	if view == "front":
		var shown: Image = _cached(doc, view, str((vs as Dictionary)[view]))
		return shown if shown != null else front_image(doc)
	return _cached(doc, view, str((vs as Dictionary)[view]))


## Cache lookup for one image of [param doc]; decodes [param text] on a miss.
static func _cached(doc: Dictionary, view: String, text: String) -> Image:
	var key: String = "%s|%d|%s" % [str(doc.get("id", "")), text.length(), view]
	if _cache.has(key):
		return _cache[key]
	var img: Image = decode_png(text)
	if _cache.size() > 64:
		_cache.clear()
	_cache[key] = img
	return img


## The view of [param doc] that suits body yaw [param yaw_deg] (0..180): the nearest of the five.
static func nearest_view(yaw_deg: float) -> String:
	var best: String = "front"
	var best_d: float = 1e9
	for k in VIEW_YAW:
		var d: float = absf(float(VIEW_YAW[k]) - yaw_deg)
		if d < best_d:
			best_d = d
			best = str(k)
	return best
