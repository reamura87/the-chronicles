extends StaticBody2D
## A gatherable thing in the world: tree ("kayu"), branch ("dahan"), rock ("batu"), pebble ("kerikil"), berry bush ("makanan") or an ore deposit.
## It has hit points; each hit by the player or a villager removes some HP and pays out a share of a fixed total yield. It shakes, loses leaves/chips on hits,
## and when used up falls (trees), shatters (rocks) or pops (bushes) and is removed.
##
## Runs as: ResourceNode.tscn root (StaticBody2D), or created in code with set_script (Fauna-style) for scattered branches and pebbles.
## Uses: UniqueResources.gd (ore data), PixelArtFactory (sprites), GameManager (pick_up, add_resource, resource_name, job.yield_mult),
##       SurvivalTechSystem (tool rules, wear, villager work speed; autoload or group "survival_tech_system"), Rulesets (extra by-products from rules.json),
##       AudioManager via group "audio_manager" (chop/mine sounds), the world manager (group "world_manager": record_resource_harvested).
## Used by: Chief.gd (harvest), VillagerWorker.gd (harvest_by_villager / harvest_for), WorldEnvironment.gd (spawns it).
## Add here: new gatherable kinds, how a node reacts to hits or falls, yield and HP rules.
## Not here: tool power, tool requirements and tech unlocks -> SurvivalTechSystem; ore types and values -> UniqueResources.gd; where nodes spawn -> WorldEnvironment.gd.

## What this node gives: "kayu" (tree, wood), "dahan" (small branch), "batu" (rock), "kerikil" (pebble), "makanan" (berry bush) or an ore id. Set before entering the tree.
@export_enum("kayu", "dahan", "batu", "kerikil", "makanan") var resource_type: String = "kayu"
## Maximum hit points; overwritten in _ready() from the constants below by resource_type.
@export var max_hp: int = 40
## Base yield factor: the node's total payout is max_hp * yield_per_hit / 2, paid out in proportion to the damage dealt.
@export var yield_per_hit: int = 2

# ---- HP per kind ----
# Tree variant order: [0 Oak, 1 Pine, 2 Banyan, 3 Birch, 4 Prehistoric fern, 5 Willow]
## HP of a tree by its variant index (see the order above).
const HP_POHON_PER_VARIAN: Array[int] = [48, 44, 56, 36, 32, 42]
## HP of a rock.
const HP_BATU: int = 45
## HP of a branch (dies in 2 hits).
const HP_DAHAN: int = 2
## HP of a pebble.
const HP_KERIKIL: int = 2
## HP of a berry bush.
const HP_SEMAK: int = 8

# ---- Animation tuning ----
## Camera shake strength in px when a tree lands.
const GETAR_KAMERA: float = 1.5
## Whether a felled tree leaves a stump sprite behind.
const TINGGALKAN_TUNGGUL: bool = true
## Final rotation in degrees of a fallen tree.
const SUDUT_REBAH: float = 88.0
## Seconds of the "crack" wobble before a tree starts to fall.
const WAKTU_RETAK: float = 0.25
## Pitch of the fall sound; the fall duration is derived from it so animation and sound end together.
const PITCH_SUARA_TUMBANG: float = 0.75
## Seconds the tree takes to fall (0.62 s sound length divided by the pitch, minus the crack time).
const WAKTU_TUMBANG: float = 0.62 / PITCH_SUARA_TUMBANG - WAKTU_RETAK
## Seconds the fallen trunk stays visible before it fades.
const WAKTU_DIAM_DI_TANAH: float = 1.4
## Stump scale per tree variant.
const SKALA_TUNGGUL: Array = [1.0, 0.85, 1.25, 0.55, 0.7, 1.0]

## Canvas shader for trees and bushes: wind sway at the top (wind_amp, wind_speed, wind_phase) and a dithered see-through hole around the player (hole_center_px, hole_radius, active) so the player stays visible behind the foliage.
const SHADER_VEGETASI := """
shader_type canvas_item;

uniform vec2 tex_size = vec2(224.0, 280.0);
uniform vec2 hole_center_px = vec2(-999.0, -999.0);
uniform float hole_radius = 48.0;
uniform float active = 0.0;
uniform float wind_amp = 1.6;
uniform float wind_speed = 1.3;
uniform float wind_phase = 0.0;

void vertex() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float gust = sin(TIME * wind_speed + wind_phase) + 0.45 * sin(TIME * wind_speed * 2.3 + wind_phase * 1.7);
	VERTEX.x += gust * wind_amp * h * h;
}

void fragment() {
	vec4 tex_col = texture(TEXTURE, UV);
	if (active > 0.5 && tex_col.a > 0.05) {
		vec2 px_pos = UV * tex_size;
		vec2 diff = (px_pos - hole_center_px) * vec2(1.0, 0.78);
		float dist = length(diff);
		float mask = smoothstep(hole_radius * 0.55, hole_radius, dist);
		float dither = mod(floor(px_pos.x) + floor(px_pos.y), 2.0) * 0.08;
		tex_col.a *= clamp(mix(0.22, 1.0, mask) + (1.0 - mask) * dither, 0.20, 1.0);
	}
	COLOR = tex_col;
}
"""

## Remaining hit points; the node is used up at 0.
var current_hp: int
## True once the node has been used up and is being removed.
var is_depleted: bool = false
## Main sprite (found as child "Sprite2D" or created in _ready()).
var sprite: Sprite2D
## Collision circle (found or created in _ready()).
var collision: CollisionShape2D
## Per-node material with the vegetation shader (trees and berry bushes only).
var tree_shader_mat: ShaderMaterial
## Dark background of the HP bar (hidden until the first hit).
var hp_bg: ColorRect
## Coloured fill of the HP bar.
var hp_fill: ColorRect

## Key of the sprite in PixelArtFactory, e.g. "kayu_2".
var _tex_key: String = ""
## Variant index: tree type 0..5 or bush type 0..1 (from meta "preset_variant" or random).
var _variant: int = 0
## Random per-node tint applied to the sprite; hit flashes fade back to it.
var _base_tint: Color = Color.WHITE
## Sprite scale after the random size variation (restored after hit squashes).
var _base_scale: Vector2 = Vector2.ONE
## Trunk length in world px; used to place the impact dust of a falling tree.
var _trunk_len: float = 100.0
## Active hit-reaction tween (killed when a new hit comes in).
var _hit_tween: Tween
## Stump sprite spawned when a tree begins to fall.
var _stump: Sprite2D
## Seconds until another "cannot harvest" warning may be shown.
var _warn_cooldown: float = 0.0
## Fractional yield not yet paid out (the payout is rounded to whole units per hit).
var _yield_acc: float = 0.0

## Shared vegetation Shader (one per class, built on first use).
static var _shader_cache: Shader
## Shared 1x1 white texture for chips, leaves and dust.
static var _px_tex: ImageTexture
## Cache of sprite images by texture key, used for shards and colour sampling.
static var _img_cache: Dictionary = {}
## Cache of the generated branch/pebble textures by key.
static var _debris_tex_cache: Dictionary = {}

## Sets groups, picks HP and yield by [member resource_type], builds sprite, collision, HP bar and shader, and scatters branches/pebbles around trees and rocks.
func _ready() -> void:
	# Groups let other code find gatherables (all or of one kind).
	add_to_group("gatherable")
	add_to_group("res_" + resource_type)
	y_sort_enabled = true
	# Make ancestors y-sort so the sprite sorts correctly against the player.
	_ensure_parent_ysort()

	# Per-kind HP, yield and texture key.
	_tex_key = resource_type
	match resource_type:
		"kayu":
			_variant = get_meta("preset_variant") if has_meta("preset_variant") else (randi() % 6)
			_tex_key = "kayu_%d" % _variant
			max_hp = HP_POHON_PER_VARIAN[clampi(_variant, 0, HP_POHON_PER_VARIAN.size() - 1)]
			yield_per_hit = 2
		"dahan":
			max_hp = HP_DAHAN
			yield_per_hit = 1
		"batu":
			max_hp = HP_BATU
			yield_per_hit = 2
		"kerikil":
			max_hp = HP_KERIKIL
			yield_per_hit = 1
		_:
			if UniqueResources.is_ore(resource_type):
				# Ore deposit (story-002): behaves like a big rock, values from UniqueResources.DATA.
				var ore: Dictionary = UniqueResources.DATA[UniqueResources.id_of_ore(resource_type)]
				max_hp = int(ore["hp"])
				yield_per_hit = int(ore["yield_per_hit"])
			else:
				_variant = get_meta("preset_variant") if has_meta("preset_variant") else (randi() % 2)
				_tex_key = "makanan_%d" % _variant
				max_hp = HP_SEMAK
				yield_per_hit = 2
	current_hp = max_hp

	# Reuse a Sprite2D child from the scene if present.
	sprite = get_node_or_null("Sprite2D")
	if not sprite:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)

	sprite.texture = _resolve_texture(_tex_key)
	if sprite.texture:
		var th: float = float(sprite.texture.get_height())
		# HD textures carry several texels per world pixel: offset in texels, scale down.
		var art: float = PixelArtFactory.art_scale_of(sprite.texture)
		var bottom_pad: float = (5.0 if resource_type == "kayu" else 3.0) * art
		sprite.offset = Vector2(0, -th * 0.5 + bottom_pad)

		# Optional size preset from meta "preset_scale" (set by the world spawner).
		var preset: Vector2 = Vector2.ONE
		if has_meta("preset_scale"):
			var ps: Variant = get_meta("preset_scale")
			if ps is Vector2:
				preset = ps
			elif ps is float or ps is int:
				preset = Vector2(float(ps), float(ps))

		if resource_type == "kayu":
			sprite.scale = preset * Vector2(randf_range(0.92, 1.12), randf_range(0.88, 1.18)) / art
		else:
			var s: float = randf_range(0.92, 1.12)
			sprite.scale = preset * Vector2(s, s) / art

		_base_scale = sprite.scale
		_trunk_len = (th - bottom_pad) * sprite.scale.y

		# Slight random brightness so neighbouring nodes do not look identical.
		var v: float = randf_range(0.93, 1.05)
		_base_tint = Color(v, v * randf_range(0.98, 1.02), v * randf_range(0.97, 1.03), 1.0)
		sprite.modulate = _base_tint

	# Collision circle (px): small for forage, bigger for trees and rocks.
	collision = get_node_or_null("CollisionShape2D")
	if not collision:
		collision = CollisionShape2D.new()
		collision.name = "CollisionShape2D"
		add_child(collision)
	var circle := CircleShape2D.new()
	if resource_type == "dahan" or resource_type == "kerikil":
		circle.radius = 5.0
	else:
		circle.radius = 7.0 if resource_type == "kayu" else 8.0
	collision.shape = circle
	collision.position = Vector2(0, -3)

	# Forage (branch/pebble) dies fast and gets no HP bar.
	if resource_type != "dahan" and resource_type != "kerikil":
		_setup_hp_bar()

	# Trees and bushes use the wind + see-through shader.
	if (resource_type == "kayu" or resource_type == "makanan") and sprite.texture:
		if _shader_cache == null:
			_shader_cache = Shader.new()
			_shader_cache.code = SHADER_VEGETASI
		tree_shader_mat = ShaderMaterial.new()
		tree_shader_mat.shader = _shader_cache
		var tex_h: float = float(sprite.texture.get_height())
		tree_shader_mat.set_shader_parameter("tex_size", Vector2(sprite.texture.get_size()))
		# The shader works in texels: keep the see-through hole and sway the same size in the world.
		var art_s: float = PixelArtFactory.art_scale_of(sprite.texture)
		tree_shader_mat.set_shader_parameter("hole_radius", 48.0 * art_s / max(0.8, sprite.scale.x * art_s))
		tree_shader_mat.set_shader_parameter("wind_amp", clampf(tex_h / art_s * 0.0065, 0.3, 2.2) * art_s)
		tree_shader_mat.set_shader_parameter("wind_speed", randf_range(1.0, 1.6))
		tree_shader_mat.set_shader_parameter("wind_phase", randf() * TAU)
		sprite.material = tree_shader_mat

	# Scatter small branches around trees and pebbles around big rocks so the player is never stuck without wood or stone.
	if not has_meta("is_spawned_debris"):
		call_deferred("_scatter_forage_debris")

	# Only trees need _process (the see-through hole follows the player).
	if resource_type != "kayu":
		set_process(false)


## Returns the sprite for [param key]: branches and pebbles are drawn here (PixelArtFactory returns an empty texture for them), others come from PixelArtFactory.get_sprite().
func _resolve_texture(key: String) -> Texture2D:
	if key == "dahan" or key == "kerikil":
		return _debris_texture(key)
	var tex: Texture2D = null
	if PixelArtFactory != null and PixelArtFactory.has_method("get_sprite"):
		tex = PixelArtFactory.get_sprite(key)
	return tex

## Texels per world pixel of the dahan / kerikil sprites.
const DEBRIS_ART: int = 2

## Draws (once, then cached) the sprite for "dahan" (branch with leaves) or "kerikil" (pebbles) at [constant DEBRIS_ART] texels per world pixel.
func _debris_texture(key: String) -> Texture2D:
	if _debris_tex_cache.has(key):
		return _debris_tex_cache[key]
	# Coordinates below stay in world pixels; [member k] scales them to texels.
	# Drawn at DEBRIS_ART texels per world pixel (coordinates below stay in world pixels)
	var k: int = DEBRIS_ART
	var im := Image.create_empty(28 * k, 18 * k, false, Image.FORMAT_RGBA8)
	if key == "dahan":
		var dark := Color("#3b200e")
		var mid := Color("#6b4423")
		var hi := Color("#a2693a")
		var leaf := Color("#4d8a31")
		var leaf_hi := Color("#86c455")
		# Main branch plus three twigs.
		_db_line(im, 3, 13, 24, 10, dark, mid, hi)
		_db_line(im, 10, 12, 15, 6, dark, mid, hi)
		_db_line(im, 17, 11, 22, 5, dark, mid, hi)
		_db_line(im, 6, 13, 9, 16, dark, mid, hi)
		# A few small leaves.
		for p in [Vector2i(15, 5), Vector2i(16, 4), Vector2i(22, 4), Vector2i(23, 3), Vector2i(21, 5)]:
			im.fill_rect(Rect2i(p.x * k, p.y * k, k, k), leaf)
		im.fill_rect(Rect2i(16 * k, 3 * k, k, k), leaf_hi)
		im.fill_rect(Rect2i(23 * k, 2 * k, k, k), leaf_hi)
	else:
		_db_pebble(im, 9.0 * k, 12.0 * k, 5.5 * k, 3.8 * k)
		_db_pebble(im, 18.0 * k, 13.0 * k, 4.5 * k, 3.2 * k)
		_db_pebble(im, 14.0 * k, 8.0 * k, 3.6 * k, 2.6 * k)
		_db_pebble(im, 22.5 * k, 10.0 * k, 2.8 * k, 2.2 * k)
	# Dark outline so the shapes read against grass.
	_db_outline(im)
	var t := ImageTexture.create_from_image(im)
	t.set_meta("art_scale", k)
	_debris_tex_cache[key] = t
	return t

## Draws a 3-tone wood line (shadow / base / highlight, each band one world pixel tall) from (x0,y0) to (x1,y1) in world pixels onto [param im].
func _db_line(im: Image, x0: int, y0: int, x1: int, y1: int, dark: Color, mid: Color, hi: Color) -> void:
	var k: int = DEBRIS_ART
	var a := Vector2(x0 * k, y0 * k)
	var b := Vector2(x1 * k, y1 * k)
	var steps: int = int(maxf(absf(b.x - a.x), absf(b.y - a.y)))
	var bounds := Rect2i(Vector2i.ZERO, im.get_size())
	for i in range(steps + 1):
		var t: float = float(i) / float(maxi(1, steps))
		var x: int = int(round(lerpf(a.x, b.x, t)))
		var y: int = int(round(lerpf(a.y, b.y, t)))
		for band in [[k, dark], [0, mid], [-k, hi]]:
			var r := Rect2i(x, y + int(band[0]), 1, k).intersection(bounds)
			if r.has_area():
				im.fill_rect(r, band[1])

## Draws a shaded pebble ellipse (centre [param cx],[param cy], radii [param rx],[param ry] in texels) onto [param im]; light comes from the upper left.
func _db_pebble(im: Image, cx: float, cy: float, rx: float, ry: float) -> void:
	var c_dark := Color("#3b424c")
	var c_mid := Color("#6b7582")
	var c_hi := Color("#a9b4c2")
	for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
		for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
			var dx: float = (float(x) + 0.5 - cx) / rx
			var dy: float = (float(y) + 0.5 - cy) / ry
			var d2: float = dx * dx + dy * dy
			if d2 > 1.0 or x < 0 or y < 0 or x >= im.get_width() or y >= im.get_height():
				continue
			var lum: float = 0.5 - (dx * 0.45 + dy * 0.55)
			var col: Color = c_mid
			if lum > 0.72:
				col = c_hi
			elif lum < 0.30:
				col = c_dark
			im.set_pixel(x, y, col)

## Adds a dark 1-px outline around every opaque shape in [param im].
func _db_outline(im: Image) -> void:
	var src: Image = im.duplicate()
	var w: int = im.get_width()
	var h: int = im.get_height()
	var oc := Color(0.08, 0.05, 0.03, 1.0)
	for y in range(h):
		for x in range(w):
			if src.get_pixel(x, y).a > 0.05:
				continue
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and src.get_pixel(nx, ny).a > 0.5:
					im.set_pixel(x, y, oc)
					break

## Gentle brightness pulse on the sprite so new players notice branches and pebbles (not called anywhere right now).
func _pulse_hint() -> void:
	if not is_instance_valid(sprite):
		return
	var tw := create_tween().set_loops()
	tw.tween_property(sprite, "modulate", Color(_base_tint.r * 1.28, _base_tint.g * 1.28, _base_tint.b * 1.28, 1.0), 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_property(sprite, "modulate", _base_tint, 0.9).set_trans(Tween.TRANS_SINE)

## Spawns 1-2 branches around a tree or 1-3 pebbles around a rock (flagged as debris so they do not spawn more).
func _scatter_forage_debris() -> void:
	if get_parent() == null:
		return
	if resource_type == "kayu" and randf() < 0.90:
		var n: int = 1 + (1 if randf() < 0.55 else 0)
		for i in range(n):
			var a: float = randf() * TAU
			_spawn_debris_item("dahan", global_position + Vector2(cos(a), sin(a) * 0.6) * randf_range(18.0, 40.0) + Vector2(0.0, 10.0))
	elif resource_type == "batu" and randf() < 0.95:
		var m: int = 1 + (randi() % 3)
		for j in range(m):
			var b: float = randf() * TAU
			_spawn_debris_item("kerikil", global_position + Vector2(cos(b), sin(b) * 0.6) * randf_range(18.0, 38.0) + Vector2(0.0, 10.0))

## Creates a branch/pebble [param debris_type] at global [param pos] as a sibling of this node, using the same script.
func _spawn_debris_item(debris_type: String, pos: Vector2) -> void:
	var item := StaticBody2D.new()
	item.set_script(get_script())
	item.resource_type = debris_type
	item.set_meta("is_spawned_debris", true)
	item.global_position = pos
	get_parent().add_child(item)

## Builds the small HP bar above the node (colour by kind); hidden until the first hit.
func _setup_hp_bar() -> void:
	var look: String = _look_kind()
	var bar_y: float = -44.0 if look == "kayu" else (-40.0 if look == "batu" else -34.0)
	hp_bg = ColorRect.new()
	hp_bg.size = Vector2(34, 5)
	hp_bg.position = Vector2(-17, bar_y)
	hp_bg.color = Color(0.08, 0.08, 0.08, 0.88)
	hp_bg.z_index = 5
	hp_bg.visible = false
	add_child(hp_bg)

	hp_fill = ColorRect.new()
	hp_fill.size = Vector2(32, 3)
	hp_fill.position = Vector2(1, 1)
	hp_fill.color = Color("#4ade80") if look == "kayu" else (Color("#94a3b8") if look == "batu" else Color("#facc15"))
	hp_bg.add_child(hp_fill)

## Resizes the HP bar fill to current_hp / max_hp, hiding the bar at 0.
func _update_hp_bar() -> void:
	if not is_instance_valid(hp_bg) or not is_instance_valid(hp_fill):
		return
	if current_hp <= 0:
		hp_bg.visible = false
		return
	hp_bg.visible = true
	var ratio: float = clampf(float(current_hp) / float(maxi(1, max_hp)), 0.0, 1.0)
	hp_fill.size.x = 32.0 * ratio

## Turns on y-sort for up to 3 ancestors so the node sorts by its Y against the player and animals.
func _ensure_parent_ysort() -> void:
	var ancestor: Node = get_parent()
	var depth: int = 0
	while is_instance_valid(ancestor) and depth < 3:
		if ancestor is CanvasLayer or ancestor is Viewport:
			break
		if ancestor is Node2D:
			(ancestor as Node2D).y_sort_enabled = true
		ancestor = ancestor.get_parent()
		depth += 1

## Per-frame (trees and bushes with the shader): ticks the warning cooldown and cuts a see-through hole in the foliage when the player stands behind it.
func _process(delta: float) -> void:
	if _warn_cooldown > 0.0:
		_warn_cooldown -= delta
	if is_depleted or not tree_shader_mat or not is_instance_valid(sprite) or not sprite.texture:
		return

	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not player:
		return

	var tex_size := Vector2(sprite.texture.get_size())
	var world_h: float = tex_size.y * sprite.scale.y
	var world_w: float = tex_size.x * sprite.scale.x
	var dy: float = global_position.y - player.global_position.y
	var dx: float = absf(global_position.x - player.global_position.x)

	if dy > 0.0 and dy < world_h and dx < world_w * 0.55:
		var local_player: Vector2 = sprite.to_local(player.global_position + Vector2(0, -34))
		var hole_px: Vector2 = local_player - sprite.offset + tex_size * 0.5
		tree_shader_mat.set_shader_parameter("active", 1.0)
		tree_shader_mat.set_shader_parameter("hole_center_px", hole_px)
	else:
		tree_shader_mat.set_shader_parameter("active", 0.0)


## Feedback for a refused hit: rattles the sprite, plays a dull sound, and shows [param msg] in colour [param col] (once per cooldown, also on the status bar).
func _reject_hit(msg: String, col: Color) -> void:
	var am := get_tree().get_first_node_in_group("audio_manager")
	if am:
		am.play_sfx_at("mine_hit", global_position, 0.55, 2.0)
	_hit_tween = create_tween()
	_hit_tween.tween_property(sprite, "position:x", 2.0, 0.04)
	_hit_tween.tween_property(sprite, "position:x", -2.0, 0.04)
	_hit_tween.tween_property(sprite, "position:x", 0.0, 0.04)
	if _warn_cooldown <= 0.0:
		_warn_cooldown = 1.1
		_spawn_floating_text(msg, col)
		# -> SurvivalTechSystem: status_message signal shows the text on the HUD.
		var sys := _get_tech_system()
		if sys != null:
			sys.status_message.emit(msg, col)

## Floating text above the node that rises and fades over 1 s ([param msg] in colour [param col]).
func _spawn_floating_text(msg: String, col: Color) -> void:
	if get_parent() == null:
		return
	var lbl := Label.new()
	lbl.text = msg
	lbl.modulate = col
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 3)
	lbl.z_index = 20
	lbl.global_position = global_position + Vector2(-55, -52)
	get_parent().add_child(lbl)

	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y - 22.0, 1.0)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.0).set_delay(0.35)
	tw.chain().tween_callback(lbl.queue_free)

## Finds the SurvivalTechSystem node (autoload path first, then group "survival_tech_system"); may return null.
func _get_tech_system() -> Node:
	if has_node("/root/SurvivalTechSystem"):
		return get_node("/root/SurvivalTechSystem")
	return get_tree().get_first_node_in_group("survival_tech_system")

## Called when HP reaches 0: records the node as harvested in the world manager (so it stays gone after chunk reload), disables it, then plays the fall/shatter/pop.
func _fell_and_remove() -> void:
	# -> world manager (group "world_manager"): remember this node was harvested so it does not respawn with its chunk.
	if has_meta("chunk_coord") and has_meta("resource_uid"):
		var wm := get_tree().get_first_node_in_group("world_manager")
		if wm and wm.has_method("record_resource_harvested"):
			wm.record_resource_harvested(get_meta("chunk_coord"), get_meta("resource_uid"))
	# Stop being a target and stop processing.
	is_depleted = true
	remove_from_group("gatherable")
	remove_from_group("res_" + resource_type)
	collision.set_deferred("disabled", true)
	set_process(false)
	if is_instance_valid(hp_bg):
		hp_bg.visible = false
	if tree_shader_mat:
		tree_shader_mat.set_shader_parameter("active", 0.0)
	if _hit_tween and _hit_tween.is_valid():
		_hit_tween.kill()

	match _look_kind():
		"kayu":
			await _fell_tree()
		"batu":
			_break_rock()
		_:
			await _pop_bush()

## Reaction to a non-final hit: flash plus a shake (tree), rock jolt with chips and dust, or a squash (bush).
func _hit_feedback() -> void:
	if _hit_tween and _hit_tween.is_valid():
		_hit_tween.kill()
	var dir: float = _dir_away_from_player()

	match _look_kind():
		"kayu":
			_flash(1.12)
			_hit_tween = create_tween()
			for a in [2.4, -1.7, 1.1, -0.6, 0.0]:
				_hit_tween.tween_property(sprite, "rotation_degrees", float(a) * dir, 0.07).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			_spawn_chips(3, dir)
			_shed_leaves(2 + (randi() % 2))
		"batu", "kerikil":
			_flash(1.35)
			_hit_tween = create_tween()
			for a in [2.0, -1.5, 1.0, 0.0]:
				_hit_tween.tween_property(sprite, "position:x", float(a), 0.04)
			_spawn_chips(3, 0.0)
			_spawn_dust(global_position + Vector2(0, -4), 2, Color(0.72, 0.74, 0.76), 8.0, 2.0)
		_:
			_flash(1.15)
			_hit_tween = create_tween()
			_hit_tween.tween_property(sprite, "scale", Vector2(_base_scale.x * 1.07, _base_scale.y * 0.90), 0.06)
			_hit_tween.tween_property(sprite, "scale", Vector2(_base_scale.x * 0.97, _base_scale.y * 1.04), 0.08)
			_hit_tween.tween_property(sprite, "scale", _base_scale, 0.08)

## Briefly brightens the sprite by [param strength] and fades back to the base tint.
func _flash(strength: float) -> void:
	if not is_instance_valid(sprite):
		return
	sprite.modulate = Color(_base_tint.r * strength, _base_tint.g * strength, _base_tint.b * strength, 1.0)
	var tw := create_tween()
	tw.tween_property(sprite, "modulate", _base_tint, 0.12)

## Tree fall animation: crack wobble, fall away from the player, bounce, rest, fade; leaves stump behind. Awaited by _fell_and_remove.
func _fell_tree() -> void:
	var dir: float = _dir_away_from_player()
	var lean: float = -dir * 2.2
	_spawn_chips(6, dir)
	_shed_leaves(8)

	if tree_shader_mat:
		var wa: float = float(tree_shader_mat.get_shader_parameter("wind_amp"))
		var wtw := create_tween()
		wtw.tween_method(func(v: float) -> void: tree_shader_mat.set_shader_parameter("wind_amp", v), wa, 0.0, WAKTU_RETAK)

	var tw := create_tween()
	tw.tween_property(sprite, "rotation_degrees", lean, WAKTU_RETAK * 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "rotation_degrees", lean * 0.35, WAKTU_RETAK * 0.2)
	tw.tween_property(sprite, "rotation_degrees", lean, WAKTU_RETAK * 0.2)
	tw.tween_property(sprite, "rotation_degrees", lean * 1.4, WAKTU_RETAK * 0.15)
	tw.tween_callback(_on_fall_start)
	tw.tween_property(sprite, "rotation_degrees", dir * SUDUT_REBAH, WAKTU_TUMBANG).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	tw.tween_callback(_on_impact.bind(dir))
	tw.tween_property(sprite, "rotation_degrees", dir * (SUDUT_REBAH - 5.0), 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "rotation_degrees", dir * SUDUT_REBAH, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(sprite, "rotation_degrees", dir * (SUDUT_REBAH - 1.5), 0.05)
	tw.tween_property(sprite, "rotation_degrees", dir * SUDUT_REBAH, 0.06)
	tw.tween_interval(WAKTU_DIAM_DI_TANAH)
	tw.tween_property(sprite, "modulate:a", 0.0, 0.9)
	await tw.finished

	if is_instance_valid(sprite):
		sprite.queue_free()
	if _stump == null:
		queue_free()

## Tween callback when the trunk starts to fall: spawns the stump and a stream of leaves.
func _on_fall_start() -> void:
	if TINGGALKAN_TUNGGUL:
		_spawn_stump()
	var leaf_tw := create_tween()
	var n: int = 7
	for i in range(n):
		leaf_tw.tween_callback(_shed_leaves.bind(3))
		leaf_tw.tween_interval(WAKTU_TUMBANG / float(n))

## Tween callback when the trunk hits the ground in direction [param dir] (+1 right, -1 left): dust, leaves, chips and camera shake.
func _on_impact(dir: float) -> void:
	var ang: float = deg_to_rad(SUDUT_REBAH) * dir
	var along := Vector2(sin(ang), -cos(ang))
	var tanah := Color(0.55, 0.47, 0.35)
	_spawn_dust(global_position + along * _trunk_len, 8, tanah, 16.0, 3.0)
	_spawn_dust(global_position + along * _trunk_len * 0.55, 4, tanah, 10.0, 3.0)
	_spawn_dust(global_position + Vector2(0, 4), 4, tanah, 8.0, 2.0)
	_shed_leaves(18, 1.8, 26.0)
	_spawn_chips(5, dir)
	_shake_camera(GETAR_KAMERA)

## Spawns the stump sprite (PixelArtFactory "tunggul") under the falling trunk.
func _spawn_stump() -> void:
	var t: Texture2D = PixelArtFactory.get_sprite("tunggul")
	if t == null:
		return
	_stump = Sprite2D.new()
	_stump.texture = t
	var art: float = PixelArtFactory.art_scale_of(t)
	_stump.offset = Vector2(0, -float(t.get_height()) * 0.5 + 6.0 * art)
	var k: float = float(SKALA_TUNGGUL[clampi(_variant, 0, SKALA_TUNGGUL.size() - 1)])
	_stump.scale = Vector2(k, k) / art
	if resource_type == "kayu" and _variant == 3:
		_stump.modulate = Color(1.7, 1.7, 1.65, 1.0)
	add_child(_stump)
	move_child(_stump, 0)

## Rock shatter: cuts the sprite into a 4x3 grid of shards that fly out, plus chips, dust and a small camera shake, then frees the node.
func _break_rock() -> void:
	var im: Image = _img()
	if im == null or not is_instance_valid(sprite):
		queue_free()
		return
	var ts := Vector2(im.get_size())
	var cols: int = 4
	var rows: int = 3
	var cw: int = int(ts.x) / cols
	var rh: int = int(ts.y) / rows
	for ry in range(rows):
		for cx in range(cols):
			var x0: int = cx * cw
			var y0: int = ry * rh
			var w: int = (int(ts.x) - x0) if cx == cols - 1 else cw
			var h: int = (int(ts.y) - y0) if ry == rows - 1 else rh
			var rect := Rect2i(x0, y0, w, h)
			var tex: ImageTexture = _make_shard(im, rect)
			if tex == null:
				continue
			var center := Vector2(rect.position) + Vector2(rect.size) * 0.5
			var piece: Sprite2D = _spawn_piece(tex, _base_tint, sprite.scale, _px_to_global(center))
			if piece == null:
				continue
			var rel: Vector2 = (center - ts * 0.5) / ts
			var vel := Vector2(rel.x * randf_range(180.0, 300.0) + randf_range(-25.0, 25.0), -randf_range(80.0, 170.0) + rel.y * 120.0)
			_launch(piece, vel, 540.0, global_position.y + randf_range(-1.0, 5.0), randf_range(0.5, 0.9), randf_range(-7.0, 7.0))
	_spawn_chips(6, 0.0)
	_spawn_dust(global_position + Vector2(0, -6), 7, Color(0.72, 0.74, 0.76), 14.0, 3.0)
	_shake_camera(GETAR_KAMERA * 0.4)
	sprite.visible = false
	queue_free()

## Cuts [param rect] out of [param src] along a random line to make a ragged shard texture; null if too few opaque pixels remain.
func _make_shard(src: Image, rect: Rect2i) -> ImageTexture:
	var shard: Image = src.get_region(rect)
	var w: int = shard.get_width()
	var h: int = shard.get_height()
	var ang: float = randf() * TAU
	var nrm := Vector2(cos(ang), sin(ang))
	var off: float = randf_range(-0.25, 0.25) * float(maxi(w, h))
	var center := Vector2(float(w), float(h)) * 0.5
	var opaque: int = 0
	for y in range(h):
		for x in range(w):
			var c: Color = shard.get_pixel(x, y)
			if c.a < 0.9:
				shard.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var d: float = (Vector2(float(x) + 0.5, float(y) + 0.5) - center).dot(nrm) - off
			if d > 0.0:
				shard.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				opaque += 1
	return ImageTexture.create_from_image(shard) if opaque >= 6 else null

## Bush removal: squashes and fades the sprite (with leaves for berry bushes), then frees the node.
func _pop_bush() -> void:
	if resource_type == "makanan":
		_shed_leaves(10, 1.4)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(sprite, "scale", Vector2(_base_scale.x * 1.12, _base_scale.y * 0.45), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(sprite, "modulate:a", 0.0, 0.24).set_delay(0.08)
	await tw.finished
	queue_free()

## Throws [param count] small chips coloured from the sprite, to the side opposite [param dir] (random side if 0).
func _spawn_chips(count: int, dir: float) -> void:
	if not is_instance_valid(sprite) or sprite.texture == null:
		return
	var ground_y: float = global_position.y + 6.0
	for i in range(count):
		var s: Dictionary = _sample_px(0.35, 0.65, 0.4, 0.9)
		if s.is_empty():
			continue
		var origin: Vector2 = global_position + Vector2(randf_range(-6.0, 6.0), randf_range(-12.0, -3.0))
		var piece: Sprite2D = _spawn_piece(_pixel_tex(), s["color"], Vector2(2.5, 2.0), origin)
		if piece == null:
			continue
		var side: float = -dir if dir != 0.0 else (1.0 if randf() > 0.5 else -1.0)
		var vel := Vector2(side * randf_range(20.0, 75.0), -randf_range(60.0, 125.0))
		_launch(piece, vel, 520.0, ground_y + randf_range(-2.0, 3.0), randf_range(0.4, 0.8), randf_range(-8.0, 8.0))

## Drops [param count] leaf pixels from the upper part of the sprite. [param speed] scales drift, [param fall_height] >= 0 makes them land that far below their start instead of at the trunk base.
func _shed_leaves(count: int, speed: float = 1.0, fall_height: float = -1.0) -> void:
	if not is_instance_valid(sprite) or sprite.texture == null:
		return
	for i in range(count):
		var s: Dictionary = _sample_px(0.08, 0.92, 0.02, 0.5)
		if s.is_empty():
			continue
		var origin: Vector2 = _px_to_global(s["px"])
		var piece: Sprite2D = _spawn_piece(_pixel_tex(), s["color"], Vector2(2.0, 2.0), origin)
		if piece == null:
			continue
		var gy: float = (origin.y + randf_range(fall_height * 0.6, fall_height)) if fall_height >= 0.0 else (global_position.y + 4.0)
		var vel := Vector2(randf_range(-26.0, 26.0) * speed, randf_range(-26.0, 4.0) * speed)
		_launch(piece, vel, 70.0, gy, randf_range(0.6, 1.1), randf_range(-5.0, 5.0), randf_range(3.0, 8.0))

## Puffs [param count] translucent dust squares of [param size] around [param at] within [param spread] px in colour [param col]; they rise, grow and fade.
func _spawn_dust(at: Vector2, count: int, col: Color, spread: float, size: float) -> void:
	for i in range(count):
		var p: Sprite2D = _spawn_piece(_pixel_tex(), Color(col.r, col.g, col.b, 0.55), Vector2(size, size), at + Vector2(randf_range(-spread, spread), randf_range(-2.0, 2.0)))
		if p == null:
			continue
		var life: float = randf_range(0.45, 0.8)
		var target: Vector2 = p.global_position + Vector2(randf_range(-14.0, 14.0), randf_range(-22.0, -8.0))
		var tw := p.create_tween()
		tw.set_parallel(true)
		tw.tween_property(p, "global_position", target, life).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "scale", p.scale * 2.6, life)
		tw.tween_property(p, "modulate:a", 0.0, life)
		tw.chain().tween_callback(p.queue_free)

## Shakes the current Camera2D for about 0.25 s by [param amount] px, restoring its original offset.
func _shake_camera(amount: float) -> void:
	if amount <= 0.0:
		return
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam == null:
		return
	var base: Vector2 = cam.get_meta("_shake_base") if cam.has_meta("_shake_base") else cam.offset
	cam.set_meta("_shake_base", base)
	var tw := cam.create_tween()
	for i in range(5):
		var k: float = 1.0 - float(i) / 5.0
		tw.tween_property(cam, "offset", base + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * amount * k, 0.04)
	tw.tween_property(cam, "offset", base, 0.04)
	tw.tween_callback(func() -> void:
		if is_instance_valid(cam) and cam.has_meta("_shake_base"):
			cam.remove_meta("_shake_base")
	)

## Returns the shared 1x1 white texture used for pixel particles.
static func _pixel_tex() -> ImageTexture:
	if _px_tex == null:
		var im := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
		im.set_pixel(0, 0, Color.WHITE)
		_px_tex = ImageTexture.create_from_image(im)
	return _px_tex

## Returns the (cached) Image of the current sprite texture, or null if unavailable.
func _img() -> Image:
	if _tex_key == "" or not is_instance_valid(sprite) or sprite.texture == null:
		return null
	if not _img_cache.has(_tex_key):
		_img_cache[_tex_key] = sprite.texture.get_image()
	return _img_cache[_tex_key]

## Picks a random opaque pixel inside the given fractional box (0..1) of the sprite image. Returns {"px": Vector2, "color": Color} or an empty Dictionary after 14 misses.
func _sample_px(x0: float, x1: float, y0: float, y1: float) -> Dictionary:
	var im: Image = _img()
	if im == null:
		return {}
	var w: int = im.get_width()
	var h: int = im.get_height()
	for _t in range(14):
		var px: int = clampi(int(lerpf(x0, x1, randf()) * float(w)), 0, w - 1)
		var py: int = clampi(int(lerpf(y0, y1, randf()) * float(h)), 0, h - 1)
		var c: Color = im.get_pixel(px, py)
		if c.a >= 0.9:
			return { "px": Vector2(float(px) + 0.5, float(py) + 0.5), "color": c }
	return {}

## Converts an image pixel position [param px] to a global position through the sprite's offset, scale and transform.
func _px_to_global(px: Vector2) -> Vector2:
	var ts := Vector2(sprite.texture.get_size())
	return sprite.to_global(sprite.offset + px - ts * 0.5)

## Returns +1.0 or -1.0: the side away from the player (random when the player is directly above/below).
func _dir_away_from_player() -> float:
	var p := get_tree().get_first_node_in_group("player") as Node2D
	if p and absf(p.global_position.x - global_position.x) > 2.0:
		return 1.0 if global_position.x > p.global_position.x else -1.0
	return 1.0 if randf() > 0.5 else -1.0

## Creates a decorative Sprite2D ([param tex], tinted [param color], scaled [param size]) at global [param at] as a sibling; null if the node has no parent.
func _spawn_piece(tex: Texture2D, color: Color, size: Vector2, at: Vector2) -> Sprite2D:
	var holder: Node = get_parent()
	if holder == null:
		return null
	var s := Sprite2D.new()
	s.texture = tex
	s.modulate = color
	s.scale = size
	s.z_index = 1
	holder.add_child(s)
	s.global_position = at
	return s

## Animates [param node] along a ballistic arc: initial velocity [param vel] px/s, gravity [param grav], stopping at [param ground_y]; rests [param rest_time] s, then fades and frees itself.
## [param spin] is the rotation speed, [param flutter] a sideways sine wobble amplitude (leaves).
func _launch(node: Node2D, vel: Vector2, grav: float, ground_y: float, rest_time: float, spin: float, flutter: float = 0.0) -> void:
	# Time of flight until ground_y is reached (quadratic solution), capped at 3 s.
	var start: Vector2 = node.global_position
	var t_land: float = 0.0
	var dy_g: float = ground_y - start.y
	if dy_g > 0.0:
		var disc: float = vel.y * vel.y + 2.0 * grav * dy_g
		t_land = minf(3.0, (-vel.y + sqrt(disc)) / grav)
	var total: float = maxf(0.05, t_land + rest_time)
	var phase: float = randf() * TAU

	var step := func(t: float) -> void:
		var tt: float = minf(t, t_land)
		var p: Vector2 = start + vel * tt + Vector2(0.0, 0.5 * grav * tt * tt)
		p.x += sin(tt * 8.0 + phase) * flutter
		node.global_position = p
		node.rotation = spin * tt

	var tw := node.create_tween()
	tw.tween_method(step, 0.0, total, total)
	tw.parallel().tween_property(node, "modulate:a", 0.0, minf(0.4, total * 0.5)).set_delay(maxf(0.0, total - 0.4))
	tw.tween_callback(node.queue_free)


## Look/effect kind: ore deposits count as "batu" (HP bar, shatter, sounds, particles); everything else is its own resource_type.
func _look_kind() -> String:
	return "batu" if UniqueResources.is_ore(resource_type) else resource_type

## Gather rule key for SurvivalTechSystem.GATHER_RULES and rules.json: ore id, "pohon"/"pohon_besar" (tree / banyan), "batu_besar", "dahan", "kerikil" or "berry".
func _gather_kind() -> String:
	if UniqueResources.is_ore(resource_type):
		return resource_type
	match resource_type:
		"kayu":
			return "pohon_besar" if _variant == 2 else "pohon"   # varian 2 = Beringin (HP 56)
		"batu":
			return "batu_besar"
		"dahan":
			return "dahan"
		"kerikil":
			return "kerikil"
	return "berry"

## True while the player's own swing is being applied: the yield goes to their bag.
var _by_player: bool = false

## Called by Chief.gd with the swing's base damage when the player hits this node. Applies tool rules and pays the yield to the player's bag. [param damage] is replaced by the tool's real power.
func harvest(damage: int) -> void:
	if is_depleted:
		return
	_by_player = true
	_harvest_player(damage)
	_by_player = false

## Player harvest: checks tech/tool rules (-> SurvivalTechSystem), computes real damage, maps the resource, then applies damage and yield.
func _harvest_player(damage: int) -> void:

	var sys := _get_tech_system()
	var kind: String = _gather_kind()
	var actual_damage: int = damage

	if sys != null:
		# Survival rules: trees need an axe, rocks need a pickaxe, the rest can be gathered by hand.
		var chk: Dictionary = sys.check_gather(kind)
		if not chk["ok"]:
			_reject_hit(str(chk["reason"]), Color("#fbbf24"))   # mis. "Buat Kapak dulu [C]" / "belum cukup kuat"
			return

		# -> SurvivalTechSystem: tool category for this kind, the tool's real power, and one wear per hit.
		var cat: String = "axe" if kind.begins_with("pohon") else ("pickaxe" if (kind.begins_with("batu") or UniqueResources.is_ore(kind)) else "")
		if cat != "":
			actual_damage = maxi(1, sys.get_tool_power(cat))   # kekuatan alat yang BENAR (kapak/beliung)
			sys.wear_tool_for(kind)                            # aus 1x per pukulan
			if kind.begins_with("pohon") and actual_damage <= 3 and current_hp > actual_damage and randf() < 0.35:
				_spawn_floating_text("-%d (Tugaskan Warga!)" % actual_damage, Color("#fde047"))

	# Branches give wood, pebbles give stone, ore gives its own item.
	var target_res: String = resource_type
	if resource_type == "dahan":
		target_res = "kayu"
	elif resource_type == "kerikil":
		target_res = "batu"
	elif UniqueResources.is_ore(resource_type):
		target_res = UniqueResources.id_of_ore(resource_type)

	# The player's job skill raises what they gather (design/social-ladder.md section 2).
	_apply_harvest(actual_damage, target_res, GameManager.job.yield_mult(target_res, "pungut"))

## True once the by-products have been handed out, so they are only given once.
var _extras_given: bool = false

## [param amount] of [param res] to whoever harvests: a village's sink, the player's bag, or
## (the player's villagers working) the village stock.
func _give(res: String, amount: int) -> void:
	if _sink.is_valid():
		_sink.call(res, amount)
	elif _by_player:
		GameManager.pick_up(res, amount)
	else:
		GameManager.add_resource(res, amount)

## The by-products of this node once it is used up (rules.json gather.<kind>.extra).
func _give_extras() -> void:
	var g: Dictionary = (Rulesets.rules().get("gather", {}) as Dictionary).get(_gather_kind(), {})
	var got: Array[String] = []
	for e in g.get("extra", []):
		if randf() < float(e.get("chance", 0.0)):
			var n: int = int(e.get("amount", 1))
			_give(str(e["resource"]), n)
			got.append("+%d %s" % [n, GameManager.resource_name(str(e["resource"]))])
	if not got.is_empty():
		_spawn_floating_text("  ".join(got), Color("#a7f3d0"))

## Where a harvest's yield goes instead of the player's stores (set by [method harvest_for]); invalid when unused.
var _sink: Callable = Callable()


## A villager of a village that keeps its own stores works this node: no player tech is needed (that village knows its trade),
## and the yield goes to [param sink] (resource name, amount) instead of the player. [param damage] is the hit's HP damage. Ore is left alone.
func harvest_for(damage: int, sink: Callable) -> void:
	if is_depleted or UniqueResources.is_ore(resource_type):
		return
	var target_res: String = "kayu" if resource_type == "dahan" else ("batu" if resource_type == "kerikil" else resource_type)
	_sink = sink
	_apply_harvest(damage, target_res)
	_sink = Callable()


## Called by VillagerNPC.gd for the player's villagers: damage and yield scale with SurvivalTechSystem upgrades, and chopping/mining needs the "villager tasks" tech. Pays into the village stock. Ore is never mined by villagers (story-002).
func harvest_by_villager(damage: int = 3) -> void:
	if is_depleted:
		return
	if UniqueResources.is_ore(resource_type):
		return   # thin version: villagers never mine ore (story-002)
	var sys := _get_tech_system()
	var kind: String = _gather_kind()
	var dmg: int = damage
	var yield_mult: float = 1.0

	if sys != null:
		# Villagers may chop or mine only after the tech "Pembagian Tugas Warga" (villager task assignment).
		if (kind.begins_with("pohon") and not sys.villagers_can_chop()) or (kind.begins_with("batu") and not sys.villagers_can_mine()):
			return
		dmg = maxi(1, int(round(float(damage) * sys.get_villager_work_speed(kind))))
		yield_mult = 1.0 + float(sys.get_villager_yield_bonus()) / float(maxi(1, yield_per_hit))

	var target_res: String = "kayu" if resource_type == "dahan" else ("batu" if resource_type == "kerikil" else resource_type)
	_apply_harvest(dmg, target_res, yield_mult)

## Shared by every harvest: removes HP, pays the proportional share of the total yield (max_hp * yield_per_hit / 2, times [param yield_mult]) to [param target_res], shows +N text, plays the sound and then reacts or removes the node.
## A better tool means faster, not less: the total per node stays fixed.
func _apply_harvest(damage: int, target_res: String, yield_mult: float = 1.0) -> void:
	var dealt: int = mini(damage, current_hp)
	current_hp = maxi(0, current_hp - damage)

	# Payout so far is proportional to the share of HP removed; fractions carry over in _yield_acc.
	var total_yield: float = float(max_hp) * float(yield_per_hit) * 0.5 * yield_mult
	_yield_acc += total_yield * float(dealt) / float(maxi(1, max_hp))
	var gain: int = int(_yield_acc)
	if current_hp <= 0:
		gain = int(ceil(_yield_acc - 0.0001))   # sisa pecahan dibulatkan saat node habis
	if gain > 0:
		_yield_acc -= float(gain)
		_give(target_res, gain)
		_spawn_floating_text("+%d %s" % [gain, GameManager.resource_name(target_res)], Color("#fef08a"))
	if current_hp <= 0 and not _extras_given:
		_extras_given = true
		_give_extras()
	_update_hp_bar()

	# Hit sound by kind; the last hit on a tree plays the fall sound.
	var am := get_tree().get_first_node_in_group("audio_manager")
	if am:
		if resource_type == "kayu" or resource_type == "dahan":
			if current_hp <= 0 and resource_type == "kayu":
				am.play_sfx_at("chop", global_position, PITCH_SUARA_TUMBANG * randf_range(0.97, 1.03), 3.5)
			else:
				am.play_sfx_at("chop_hit", global_position, randf_range(0.92, 1.08), 3.5)
		elif _look_kind() == "batu" or resource_type == "kerikil":
			var p: float = 0.85 if current_hp <= 0 else randf_range(0.93, 1.07)
			am.play_sfx_at("mine_hit", global_position, p, 3.0)
		else:
			am.play_sfx_at("forage", global_position, randf_range(0.95, 1.10), 2.5)

	if current_hp <= 0:
		_fell_and_remove()
	else:
		_hit_feedback()
