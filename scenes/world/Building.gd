extends StaticBody2D
## A building in the world (tent, campfire, house, market, statue, ...): picks its sprite and collision by [member building_id], animates the campfire,
## fades walls so the player stays visible behind big buildings, lets the player climb stairs onto decks, and handles [E] to claim a tent or open a market.
##
## Runs as: set_script on a StaticBody2D created in code (GameManager.gd placement, VillageDiplomacyManager.gd village layout, WorldEnvironment.gd, hud.gd build ghost);
##          [member building_id] is set before it enters the tree.
## Uses: PixelArtFactory (sprites, building plans, campfire frames), CityArt (statue art, collision sizes), GameManager (claim_home_tent, is_claimed_home_tent,
##       is_dead, home_tent_changed), Chief.gd (set_elevation, enter_deck, leave_deck, elevation), hud.gd (open_market).
## Used by: GameManager.gd, VillageDiplomacyManager.gd, WorldEnvironment.gd, hud.gd (they spawn it).
## Add here: per-building visuals, collision sizes, interaction prompts, stairs/deck behaviour.
## Not here: building costs and paying for them -> GameManager.gd (buildings, can_afford_building, purchase_building); sprite drawing -> PixelArtFactory.gd / CityArt.gd; trading UI -> hud.gd.


## Which building this is; key into PixelArtFactory.get_sprite(), BUILDING_SHAPES and building plans.
@export var building_id: String = "tenda_purba"

## Main body sprite (found as child "Sprite2D" or created in _ready()).
var sprite: Sprite2D
## Roof layer of a stair/deck building; drawn above the player and faded when the player is on the deck.
var roof_sprite: Sprite2D
## Collision shape for the building body (found or created in _ready()).
var collision: CollisionShape2D
## Deck fence body on physics layer 2; only affects the player while up on a deck.
var rails: StaticBody2D
## Campfire animation frames (PixelArtFactory.get_campfire_frames()).
var anim_frames: Array[Texture2D] = []
## Index of the campfire frame currently shown.
var anim_index: int = 0
## Seconds since the campfire frame last changed.
var anim_timer: float = 0.0
## Label "[E] ..." shown when the player is close enough to interact (tent claim or market).
var claim_prompt_lbl: Label
## Label "home" badge shown above a tent claimed as the player's home.
var home_badge_lbl: Label
## True while the player is within interaction range of this tent or market.
var _is_player_near_tent: bool = false
## Cached first node of group "player" (looked up lazily).
var _cached_player: Node2D

## Layout (stair buildings: rumah_panggung, rumah_joglo, rumah_bangsawan, benteng_desa, lumbung_desa) from PixelArtFactory.get_building_plan(): keys "foot" (ground rects), "stair" (x, half_w, run, rise), "deck" (Rect2). Empty for ordinary buildings.
var plan: Dictionary = {}
## True while the player stands on the deck of a stair building.
var _on_deck: bool = false
## True while the player is climbing the stairs.
var _on_stair: bool = false
## Current roof opacity 0..1, eased toward its target in _process.
var _roof_alpha: float = 1.0
## Sprites with an x-ray material; each element is [Sprite2D, ShaderMaterial].
var _xray_targets: Array = []

## Collision size (px) of buildings without stairs; ids not listed fall back to CityArt.SHAPE, then 40x22.
const BUILDING_SHAPES := {
	"rumah_purba": Vector2(92, 36),
	"gubuk_kayu": Vector2(84, 34),
	"rumah_batu": Vector2(150, 50),
	"bengkel_perunggu": Vector2(94, 36),
	"bengkel_batu_hitam": Vector2(88, 34)
}

## Canvas shader that cuts a dithered, semi-transparent hole around the player's position so the player stays visible behind big buildings.
## Uniforms are set per sprite in _process (tex_size, hole_center_px, hole_radius in texels, active 0/1).
const BUILDING_XRAY_SHADER := """
shader_type canvas_item;

uniform vec2 tex_size = vec2(176.0, 144.0);
uniform vec2 hole_center_px = vec2(-999.0, -999.0);
uniform float hole_radius = 44.0;
uniform float active = 0.0;

void fragment() {
	vec4 tex_col = texture(TEXTURE, UV);
	if (active > 0.5 && tex_col.a > 0.05) {
		vec2 px_pos = UV * tex_size;
		vec2 diff = (px_pos - hole_center_px) * vec2(1.0, 0.82);
		float dist = length(diff);
		float mask = smoothstep(hole_radius * 0.55, hole_radius, dist);
		float dither = mod(floor(px_pos.x) + floor(px_pos.y), 2.0) * 0.08;
		tex_col.a *= clamp(mix(0.24, 1.0, mask) + (1.0 - mask) * dither, 0.22, 1.0);
	}
	COLOR = tex_col;
}
"""

## Joins group "buildings", finds or creates the sprite/collision children, adds tent labels, then builds the visuals.
func _ready() -> void:
	# Group used by other systems to find all buildings.
	add_to_group("buildings")

	# Reuse a Sprite2D child from the scene if there is one, otherwise create it.
	sprite = get_node_or_null("Sprite2D")
	if not sprite:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	if sprite and sprite.texture == null:
		sprite.texture = PixelArtFactory.get_sprite("tenda_purba")
	# Warm tint only for the tent; other buildings keep their original colours.
	if building_id == "tenda_purba":
		sprite.modulate = Color(0.92, 0.85, 0.72, 1.0)

	# Tents are claimable as the player's home: add the badge and the prompt labels.
	if building_id == "tenda_purba":
		home_badge_lbl = Label.new()
		home_badge_lbl.text = "Tempat Tinggal"
		home_badge_lbl.position = Vector2(-52, -138)
		home_badge_lbl.add_theme_font_size_override("font_size", 11)
		home_badge_lbl.add_theme_color_override("font_color", Color("#fde047"))
		# -> GameManager.gd: whether this tent is the claimed home.
		home_badge_lbl.visible = GameManager.is_claimed_home_tent(global_position)
		add_child(home_badge_lbl)

		claim_prompt_lbl = Label.new()
		claim_prompt_lbl.text = "[E] Klaim Tempat Tinggal"
		claim_prompt_lbl.position = Vector2(-68, -154)
		claim_prompt_lbl.add_theme_font_size_override("font_size", 11)
		claim_prompt_lbl.add_theme_color_override("font_color", Color("#86efac"))
		claim_prompt_lbl.visible = false
		add_child(claim_prompt_lbl)

		# -> GameManager.gd: refresh the badge when the claimed home changes.
		if GameManager.has_signal("home_tent_changed"):
			GameManager.home_tent_changed.connect(_on_home_tent_changed)

	# Same for the collision shape.
	collision = get_node_or_null("CollisionShape2D")
	if not collision:
		collision = CollisionShape2D.new()
		collision.name = "CollisionShape2D"
		add_child(collision)

	_setup_building_visuals()

## When the building is removed (e.g. its chunk unloads) while the player is on its deck, put the player back on the ground.
func _exit_tree() -> void:
	# Building freed while the player is on the deck: return the player to the ground.
	if _on_deck or _on_stair:
		var p: Node = get_tree().get_first_node_in_group("player") if is_inside_tree() else null
		# -> Chief.gd: leave_deck / set_elevation release the player from the deck.
		if p != null and p.has_method("leave_deck"):
			p.leave_deck(self)
			p.set_elevation(0.0, false)

## Picks art, collision size and process mode for [member building_id]. Stair buildings are delegated to [method _setup_planned_building].
func _setup_building_visuals() -> void:
	# -> PixelArtFactory.gd: non-empty plan means a stair/deck building.
	plan = PixelArtFactory.get_building_plan(building_id)
	if not plan.is_empty():
		_setup_planned_building()
		return

	var shape := RectangleShape2D.new()

	# Campfire: animated frames, small collider, needs _process for the animation.
	if building_id == "api_unggun":
		anim_frames = PixelArtFactory.get_campfire_frames()
		sprite.texture = anim_frames[0]
		_fit_art(sprite, Vector2(0, -18))
		shape.size = Vector2(36, 18)
		collision.position = Vector2(0, -2)
		collision.shape = shape
		set_process(true)
		set_physics_process(false)
		return

	# Everything else: static sprite from the factory.
	sprite.texture = PixelArtFactory.get_sprite(building_id)
	if building_id == "patung":
		# each statue has its own subject: pose and stone come from its variant
		sprite.texture = CityArt.building("patung", int(get_meta("variant", absi(int(global_position.x) * 7 + int(global_position.y) * 13))))
	if sprite.texture:
		# Tents sit a bit higher on the ground than other buildings (world px above the sprite bottom).
		var bottom_pad: float = 16.0 if building_id == "tenda_purba" else 8.0
		_fit_art(sprite, Vector2(0, bottom_pad), true)

	# Collision and process mode per type: tent (x-ray + claim prompt), berry field (walkable, no collision), others (size from tables).
	if building_id == "tenda_purba":
		shape.size = Vector2(116, 36)
		collision.position = Vector2(0, -14)
		_attach_xray_shader(sprite)
		set_process(true)
	elif building_id == "ladang_berry":
		shape.size = Vector2(42, 24)
		collision.disabled = true
		z_index = -2
		set_process(false)
	else:
		var sz: Vector2 = BUILDING_SHAPES.get(building_id, CityArt.shape_of(building_id, lot_variant()))
		shape.size = sz
		collision.position = Vector2(0, -sz.y * 0.3)
		if building_id == "rumah_tingkat" or CityArt.ERA_HOUSES.has(building_id) or (building_id in CityPlan.DISTRICT_IDS and building_id != "taman"):
			# a deep town house: its body stands wholly behind its front wall
			collision.position = Vector2(0, -sz.y * 0.5 - 2.0)
		# Big buildings get the x-ray hole so the player stays visible when walking behind them.
		if sprite.texture and float(sprite.texture.get_height()) * sprite.scale.y >= 64.0:
			_attach_xray_shader(sprite)
			set_process(true)
		else:
			set_process(false)

	collision.shape = shape
	set_physics_process(false)
	_request_house_look()

## Sets up a stair/deck building: ground-level body from the plan's footprint, side blockers by the stairs, roof layer, deck fence and x-ray shaders.
func _setup_planned_building() -> void:
	sprite.texture = PixelArtFactory.get_sprite(building_id)
	_fit_art(sprite, Vector2(0, 8.0), true)

	# Roof layer: always above the player, fades when the player is on the deck.
	roof_sprite = Sprite2D.new()
	roof_sprite.name = "RoofSprite"
	roof_sprite.texture = PixelArtFactory.get_sprite(building_id + "_atap")
	roof_sprite.offset = sprite.offset
	roof_sprite.scale = sprite.scale
	roof_sprite.z_index = 6
	add_child(roof_sprite)

	# Body at ground level: cannot be walked through from the sides or back.
	collision.disabled = true
	var foot: Array = plan["foot"]
	for r in foot:
		_add_rect_shape(self, r as Rect2)

	# Blockers on both sides of the stairs so the player cannot jump sideways while climbing.
	var st: Dictionary = plan["stair"]
	var sx: float = float(st["x"])
	var hw: float = float(st["half_w"])
	var run: float = float(st["run"])
	_add_rect_shape(self, Rect2(sx - hw - 10.0, -run, 10.0, run))
	_add_rect_shape(self, Rect2(sx + hw, -run, 10.0, run))

	_build_rails()
	_attach_xray_shader(sprite)
	_attach_xray_shader(roof_sprite)
	set_process(true)
	set_physics_process(true)
	_request_house_look()

## This lot's look number: the "variant" meta when the spawner set one, else a hash of where
## the building stands, so the same lot always shows the same house.
func lot_variant() -> int:
	return int(get_meta("variant", absi(hash(Vector2i(global_position.round())))))

## Houses with a look per lot (PixelArtFactory.HOUSE_LOOKS) ask for this lot's look; it
## replaces the base art now if it is painted already, or when its worker thread finishes.
func _request_house_look() -> void:
	if not PixelArtFactory.HOUSE_LOOKS.has(building_id):
		return
	# -> PixelArtFactory.gd: painted off the main thread, cached per look
	var look: int = lot_variant()
	if building_id in CityPlan.DISTRICT_IDS:
		# a city building in the style of the era (CityDistrictArt.style_of)
		look = posmod(look, CityDistrictArt.LOOKS) + CityDistrictArt.LOOKS * CityDistrictArt.style_of(GameManager.current_era)
	var pair: Array = PixelArtFactory.house_look(building_id, look, _apply_house_look)
	if not pair.is_empty():
		_apply_house_look(pair)

## Shows the look [param pair] ([body, roof or null]); same canvas size as the base art, so
## the fit and the x-ray shaders stay as they are.
func _apply_house_look(pair: Array) -> void:
	if sprite and pair[0] != null:
		sprite.texture = pair[0]
	if roof_sprite and pair[1] != null:
		roof_sprite.texture = pair[1]
	# its windows lit after dark: a layer over the sprite, switched by CityTraffic.gd
	if sprite and pair.size() > 2 and pair[2] != null:
		var lights: Sprite2D = sprite.get_node_or_null("NightLights") as Sprite2D
		if lights == null:
			lights = Sprite2D.new()
			lights.name = "NightLights"
			lights.centered = sprite.centered
			lights.offset = sprite.offset
			lights.texture_filter = sprite.texture_filter
			lights.visible = false
			lights.add_to_group("city_window")
			lights.set_meta("building_id", building_id)
			sprite.add_child(lights)
		lights.texture = pair[2]

## Adds a rectangle collider covering [param r] (in [param parent]'s local px) as a child of [param parent].
func _add_rect_shape(parent: Node, r: Rect2) -> void:
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = r.size
	cs.shape = sh
	cs.position = r.position + r.size * 0.5
	parent.add_child(cs)

## Builds the invisible fence around the deck (physics layer 2) leaving the stair opening free.
func _build_rails() -> void:
	rails = StaticBody2D.new()
	rails.name = "Rails"
	rails.collision_layer = 2
	rails.collision_mask = 0
	add_child(rails)
	var d: Rect2 = plan["deck"]
	var st: Dictionary = plan["stair"]
	var sx: float = float(st["x"])
	var hw: float = float(st["half_w"])
	var t: float = 12.0
	_add_rect_shape(rails, Rect2(d.position.x - t, d.position.y - t, d.size.x + t * 2.0, t))
	_add_rect_shape(rails, Rect2(d.position.x - t, d.position.y - t, t, d.size.y + t * 2.0))
	_add_rect_shape(rails, Rect2(d.end.x, d.position.y - t, t, d.size.y + t * 2.0))
	var fy: float = d.end.y
	var l_w: float = (sx - hw) - (d.position.x - t)
	if l_w > 1.0:
		_add_rect_shape(rails, Rect2(d.position.x - t, fy, l_w, t))
	var r_x: float = sx + hw
	var r_w: float = (d.end.x + t) - r_x
	if r_w > 1.0:
		_add_rect_shape(rails, Rect2(r_x, fy, r_w, t))

## Stair/deck logic: derives the player's elevation from where it stands relative to the stairs and deck (only for buildings with a plan).
func _physics_process(_delta: float) -> void:
	# Only stair buildings need this.
	if plan.is_empty():
		return
	if not is_instance_valid(_cached_player):
		_cached_player = get_tree().get_first_node_in_group("player") as Node2D
	var p: Node2D = _cached_player
	if p == null or not p.has_method("set_elevation"):
		return
	# Skip when the player is far away and not on this building.
	if global_position.distance_to(p.global_position) > 420.0 and not _on_deck and not _on_stair:
		return

	# Stair geometry in local px: x position, half width, run (length) and rise (height).
	var st: Dictionary = plan["stair"]
	var sx: float = float(st["x"])
	var hw: float = float(st["half_w"])
	var run: float = float(st["run"])
	var rise: float = float(st["rise"])
	var lp: Vector2 = to_local(p.global_position)
	var in_col: bool = absf(lp.x - sx) <= hw + 2.0

	# Player is on the deck: leave when out of bounds/dead (full reset) or when stepping back onto the stairs.
	if _on_deck:
		var d: Rect2 = plan["deck"]
		var lost: bool = GameManager.is_dead or not d.grow(48.0).has_point(lp)
		if lost:
			_leave_deck(p, true)
		elif in_col and lp.y >= -run + 14.0:
			_leave_deck(p, false)
		else:
			# -> Chief.gd: set_elevation lifts the player sprite by [rise] px.
			p.set_elevation(rise, true)
	else:
		# On the ground: entering the stairs raises the player proportionally; reaching the top puts it on the deck.
		if in_col and lp.y <= 4.0 and lp.y >= -run - 2.0:
			var prog: float = clampf(-lp.y / run, 0.0, 1.0)
			_on_stair = true
			p.set_elevation(rise * prog, true)
			if lp.y <= -run + 8.0:
				_on_deck = true
				# -> Chief.gd: enter_deck makes the deck fence solid for the player.
				p.enter_deck(self)
				p.set_elevation(rise, true)
		elif _on_stair:
			_on_stair = false
			p.set_elevation(0.0, false)

## Takes the player off the deck. [param p] is the player; with [param full_reset] it is also set back to ground level.
func _leave_deck(p: Node2D, full_reset: bool) -> void:
	_on_deck = false
	# -> Chief.gd: leave_deck removes the fence collision for the player.
	p.leave_deck(self)
	if full_reset:
		_on_stair = false
		p.set_elevation(0.0, false)

## Shows [param spr]'s texture at world size: scale 1/art_scale, offset given in world pixels.
## With [param from_bottom], [param world_offset].y is the pad above the texture's bottom edge.
func _fit_art(spr: Sprite2D, world_offset: Vector2, from_bottom: bool = false) -> void:
	var art: float = PixelArtFactory.art_scale_of(spr.texture)
	spr.scale = Vector2.ONE / art
	var off: Vector2 = world_offset * art
	if from_bottom:
		off.y = -float(spr.texture.get_height()) * 0.5 + world_offset.y * art
	spr.offset = off

## Gives [param spr] an x-ray ShaderMaterial (BUILDING_XRAY_SHADER) and registers it in _xray_targets for _process.
func _attach_xray_shader(spr: Sprite2D) -> void:
	if not spr or not spr.texture:
		return
	var shader := Shader.new()
	shader.code = BUILDING_XRAY_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tex_size", Vector2(spr.texture.get_size()))
	# hole radius is in texels: keep it the same size in the world for HD textures
	mat.set_shader_parameter("hole_radius", 44.0 * PixelArtFactory.art_scale_of(spr.texture))
	spr.material = mat
	_xray_targets.append([spr, mat])

## Per-frame: campfire animation, roof fade, x-ray hole around the player, market prompt and tent claim prompt.
func _process(delta: float) -> void:
	# 1. Campfire: 6-frame animation.
	if building_id == "api_unggun" and anim_frames.size() > 0:
		anim_timer += delta
		if anim_timer >= 0.11:
			anim_timer = 0.0
			anim_index = (anim_index + 1) % anim_frames.size()
			sprite.texture = anim_frames[anim_index]
		return

	if not is_instance_valid(_cached_player):
		_cached_player = get_tree().get_first_node_in_group("player") as Node2D

	# 2. Roof fades when the player climbs onto the deck or stairs.
	if roof_sprite:
		var target: float = 1.0
		if _on_deck:
			target = 0.28
		elif _on_stair:
			target = 0.6
		_roof_alpha = lerpf(_roof_alpha, target, clampf(delta * 8.0, 0.0, 1.0))
		roof_sprite.modulate.a = _roof_alpha

	# 3. Transparent circle when the player walks behind a big building.
	if not _xray_targets.is_empty() and is_instance_valid(_cached_player):
		# Player elevation (px above ground) so the hole follows the player's torso.
		var elev: float = 0.0
		var ev: Variant = _cached_player.get("elevation")
		if ev != null:
			elev = float(ev)
		var dy: float = global_position.y - _cached_player.global_position.y
		var dx: float = absf(global_position.x - _cached_player.global_position.x)
		for entry in _xray_targets:
			var spr: Sprite2D = entry[0]
			var mat: ShaderMaterial = entry[1]
			if not is_instance_valid(spr) or spr.texture == null:
				continue
			var tex_size := Vector2(spr.texture.get_size())
			var world_size: Vector2 = tex_size * spr.scale.abs()
			var active: bool = dy > 6.0 and dy < world_size.y and dx < world_size.x * 0.52 and not (_on_deck or _on_stair)
			if active:
				var local_player: Vector2 = spr.to_local(_cached_player.global_position + Vector2(0, -34.0 - elev))
				var hole_px: Vector2 = local_player - spr.offset + tex_size * 0.5
				mat.set_shader_parameter("active", 1.0)
				mat.set_shader_parameter("hole_center_px", hole_px)
			else:
				mat.set_shader_parameter("active", 0.0)

	# Market: shows the [E] trade prompt when the player is at its stalls.
	if building_id == "pasar" and is_instance_valid(_cached_player):
		var near_market: bool = global_position.distance_to(_cached_player.global_position) <= 130.0
		if near_market and claim_prompt_lbl == null:
			claim_prompt_lbl = Label.new()
			claim_prompt_lbl.text = "[E] Berdagang"
			claim_prompt_lbl.position = Vector2(-40, -158)
			claim_prompt_lbl.add_theme_font_size_override("font_size", 11)
			claim_prompt_lbl.add_theme_color_override("font_color", Color("#fde047"))
			add_child(claim_prompt_lbl)
		if claim_prompt_lbl:
			claim_prompt_lbl.visible = near_market
		_is_player_near_tent = near_market

	# 4. Tent: shows the claim prompt, or the home badge once claimed.
	if building_id == "tenda_purba" and is_instance_valid(_cached_player):
		var dist_tent: float = global_position.distance_to(_cached_player.global_position)
		var is_claimed: bool = GameManager.is_claimed_home_tent(global_position)
		_is_player_near_tent = (dist_tent <= 68.0)
		if home_badge_lbl:
			home_badge_lbl.visible = is_claimed
		if claim_prompt_lbl:
			claim_prompt_lbl.visible = (_is_player_near_tent and not is_claimed)

## E key: opens the market (-> hud.gd open_market) or claims this tent as home (-> GameManager.gd claim_home_tent) when the player is near.
func _unhandled_input(event: InputEvent) -> void:
	if building_id == "pasar" and _is_player_near_tent and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		var hud: Node = get_tree().get_first_node_in_group("hud")
		if hud != null and hud.has_method("open_market"):
			hud.open_market(self)
			get_viewport().set_input_as_handled()
		return
	if building_id != "tenda_purba" or not _is_player_near_tent:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		if not GameManager.is_claimed_home_tent(global_position):
			GameManager.claim_home_tent(global_position)
			get_viewport().set_input_as_handled()

## GameManager.home_tent_changed callback: refreshes the home badge.
func _on_home_tent_changed(_has_home: bool, _pos: Vector2) -> void:
	if is_instance_valid(home_badge_lbl):
		home_badge_lbl.visible = GameManager.is_claimed_home_tent(global_position)
