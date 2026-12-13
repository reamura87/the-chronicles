class_name TitleScene
extends Control
## The painted backdrop of the main menu: a side view of the life in the last save. The
## era picks how the settlement is built (rules.json eras[].settlement), the home biome
## picks the land and the sky, and the player's place in society picks what stands on the
## hill: a leader's settlement with its hall and banner, a worker's house with the tools
## of the job, or one family's house. The picture is pixel art painted in code by
## [TitleArt] (CANON.md L13) from the world seed, so the same save always gives the same
## picture. It is painted on a worker thread and kept in user://cache/ so the menu opens
## at once the next time.
##
## Runs as: a Control created with TitleScene.new() by MainMenu.gd and placed behind the menu.
## Uses: TitleArt.gd (paints the picture, VERSION for the cache name), Rulesets (era settlement styles),
##       WorkerThreadPool (background painting), user://cache/ (finished pictures).
## Used by: MainMenu.gd (describe() the save, then show_scene()).
## Add here: new things the title picture depends on (a new key in the scene dictionary and in cache_path()).
## Not here: how the pixels are painted -> TitleArt.gd; the menu buttons -> MainMenu.gd.

## Settlement styles a ruleset era can name in "settlement".
## Settlement styles a ruleset era can name in "settlement"; also the fallback order by era index.
const STYLES: Array[String] = ["camp", "village", "town", "city"]
## How the land looks, by biome name (WorldGen.BIOME_NAMES); unknown biomes use "grass".
const BIOME_LAND: Dictionary = {
	"Hutan Tropis": "tropic", "Hutan Hujan Tropis": "tropic", "Kepulauan": "island",
	"Laut": "island", "Samudera": "island", "Hutan Beriklim Sedang": "temperate",
	"Padang Rumput": "grass", "Gurun": "desert", "Badlands": "desert", "Taiga": "taiga",
	"Tundra": "snow", "Kutub Es": "snow", "Pegunungan": "mountain",
}
## What is painted: {"seed", "settlement", "land", "role", "job"}.
var scene: Dictionary = {}
## Shows the painted picture, covering the whole control.
var _picture: TextureRect
## Dark wash drawn over the picture (see _MenuShade) so the menu text is readable.
var _shade: Control
## Id of the running worker-thread paint job, or -1 when none.
var _task: int = -1
## A picture requested while a job was running; started when that job ends ({} = none).
var _pending: Dictionary = {}


## What to paint for the save whose metadata is [param meta] (GameManager.read_save_metadata),
## or for no save at all when it is empty: the first era, a tropical forest, one family.
static func describe(meta: Dictionary) -> Dictionary:
	# Defaults: first era camp, tropical land, ordinary family.
	var d: Dictionary = {"seed": int(meta.get("world_seed", 7)), "settlement": "camp",
		"land": "tropic", "role": "commoner", "job": ""}
	# Era picks the settlement style (rules.json eras[].settlement), falling back to the era index.
	var eras: Array = Rulesets.rules().get("eras", [])
	var era_idx: int = int(meta.get("current_era", 0))
	if era_idx >= 0 and era_idx < eras.size():
		var style: String = str((eras[era_idx] as Dictionary).get("settlement", ""))
		d["settlement"] = style if style in STYLES else STYLES[clampi(era_idx, 0, STYLES.size() - 1)]
	# The home village's biome picks the land.
	var pop: Dictionary = meta.get("population", {})
	var player: Dictionary = pop.get("player", {})
	var villages: Dictionary = pop.get("villages", {})
	var home: Dictionary = villages.get(str(player.get("village", "")), {})
	if home.has("biome"):
		d["land"] = BIOME_LAND.get(str(home["biome"]), "grass")
	# The player leads a village if they are its chief.
	var me: String = str(player.get("character", ""))
	for id in villages:
		if me != "" and str((villages[id] as Dictionary).get("chief", "")) == me:
			d["role"] = "leader"
	# Otherwise a player with a job is a worker.
	var job: Dictionary = meta.get("job", {})
	if d["role"] != "leader" and str(job.get("job_id", "")) != "":
		d["role"] = "worker"
		d["job"] = str(job["job_id"])
	return d


## Builds the layers: dark backdrop, the (initially transparent) picture, and the shade; all ignore the mouse.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = Color("#0d1020")
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	_picture = TextureRect.new()
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_picture.modulate.a = 0.0
	add_child(_picture)
	_shade = _MenuShade.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)


## Waits for a running paint job so the thread never outlives this node.
func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Shows the picture for [param d] (a [method describe] result): from the cache when it is
## there, otherwise painted on a worker thread and faded in when done.
func show_scene(d: Dictionary) -> void:
	if d == scene and _picture.texture != null:
		return
	scene = d
	# A cached picture opens at once; otherwise paint on a worker thread (one at a time, newest request waits in _pending).
	var path: String = cache_path(d)
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			_show(img, false)
			return
	if _task >= 0:
		_pending = d
		return
	_task = WorkerThreadPool.add_task(_paint_job.bind(d, path), false, "title art")


## Where the picture for [param d] is kept; the name changes when [constant TitleArt.VERSION] does.
static func cache_path(d: Dictionary) -> String:
	var key: String = "%s|%s|%s|%s|%s|v%d" % [d.get("seed"), d.get("settlement"), d.get("land"),
		d.get("role"), d.get("job"), TitleArt.VERSION]
	return "user://cache/title_%s.png" % key.md5_text().substr(0, 16)


## Worker-thread job: paints picture [param d] with TitleArt, saves it to [param path] (cache), and hands it back on the main thread.
func _paint_job(d: Dictionary, path: String) -> void:
	var img: Image = TitleArt.render(d)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)
	_painted.call_deferred(img, d)


## Main thread, after a paint job: shows the picture if it is still the wanted one, then starts the queued request if any.
func _painted(img: Image, d: Dictionary) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if d == scene:
		_show(img, true)
	if not _pending.is_empty():
		var next: Dictionary = _pending
		_pending = {}
		scene = {}
		show_scene(next)


## Puts [param img] on screen, fading it in over 0.6 s when [param fade] is true.
func _show(img: Image, fade: bool) -> void:
	_picture.texture = ImageTexture.create_from_image(img)
	if fade:
		_picture.modulate.a = 0.0
		create_tween().tween_property(_picture, "modulate:a", 1.0, 0.6)
	else:
		_picture.modulate.a = 1.0


## A dark wash on the right, where the menu stands, and along the bottom, under the credit,
## so the white words read on any picture.
class _MenuShade extends Control:
	## Draws the right-hand wash (a gradient into a solid band) and a fade along the bottom.
	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var clear := Color(0.03, 0.04, 0.08, 0.0)
		var dark := Color(0.03, 0.04, 0.08, 0.78)
		draw_polygon(PackedVector2Array([Vector2(w * 0.45, 0), Vector2(w * 0.8, 0), Vector2(w * 0.8, h), Vector2(w * 0.45, h)]),
			PackedColorArray([clear, dark, dark, clear]))
		draw_rect(Rect2(w * 0.8, 0, w * 0.2 + 1, h), dark)
		draw_polygon(PackedVector2Array([Vector2(0, h * 0.86), Vector2(w, h * 0.86), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([clear, clear, Color(dark, 0.5), Color(dark, 0.5)]))

	## Redraws when the control is resized.
	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()
