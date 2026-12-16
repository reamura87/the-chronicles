extends CharacterBody2D
## The player character (the chief): moves with WASD/arrows, swings to fight animals and villagers or gather resources, works the ground (ditch, mound, field, sapling),
## auto-deposits its bag at storage places, takes damage, and can climb stairs onto the decks of buildings (elevation).
##
## Runs as: script on the player node (CharacterBody2D "Chief", group "player") in the world scene; it creates missing Sprite2D / collider / Camera2D children itself.
## Uses: GameManager (bag, deposit, damage, band orders, era, appearance), SurvivalTechSystem (tools, weapons; autoload or group), PixelArtFactory (player sprite),
##       ResourceNode.gd (harvest), Fauna.gd / VillagerNPC.gd (take_damage), TerrainEdits / TerrainEditArt (ground work), world manager (work_ground), AudioManager (sfx).
## Used by: Building.gd (set_elevation, enter_deck, leave_deck), Fauna.gd and villagers (take_damage), most scripts look it up through group "player".
## Add here: player input, melee/gather actions, player animation and sprite choice, player damage reaction.
## Not here: HP, hunger, bag contents and inventory rules -> GameManager.gd; tool stats and techs -> SurvivalTechSystem; how resource nodes pay out -> ResourceNode.gd; HUD -> hud.gd.

## Walking speed in px/s.
const MOVE_SPEED: float = 138.0

# ---- Debug flight (typed as "debug-fly" in the console, see DebugConsole.gd) ----
## Debug flight speed in px/s (100 tiles/s: a map of 32000 tiles is crossed in about five minutes).
const DEBUG_FLY_SPEED: float = 1600.0
## Multiplier while Shift is held (400 tiles/s; chunk loading is the limit, not the speed).
const DEBUG_FLY_BOOST: float = 4.0
## Multiplier while Ctrl is held, for looking at a coastline or a biome border closely.
const DEBUG_FLY_SLOW: float = 0.15
## How far (tiles) to look for a free spot when debug flight ends on top of water, cliff or a building.
const DEBUG_LAND_RADIUS_TILES: int = 64
## Radius (px) of the free-space probe used to find that spot (a little wider than the 5-10 px collider).
const DEBUG_LAND_PROBE_RADIUS: float = 8.0
## The console script (command box and fly overlay), created in _ready().
const DebugConsoleScript := preload("res://scenes/ui/DebugConsole.gd")

# ---- Survival / tech integration ----
## Multiplier from weapon damage to damage dealt to animal HP (bare hands = 1 x scale).
const WEAPON_DAMAGE_SCALE: float = 2.0
## Base power sent to harvestable nodes (divided by the tool's time multiplier).
const GATHER_BASE_POWER: int = 20
## Base HP of a harvestable node (when the node has no meta "hp") per gather kind, before the tool's time multiplier; used only by the fallback harvest.
const BASE_NODE_HP := {
	"tree": 3, "big_tree": 6, "boulder": 3, "hard_rock": 6,
	"berry": 2, "branch": 1, "pebble": 1
}

## Player sprite (found as child "Sprite2D" or created in _ready()); the texture is swapped per direction/step/era.
var sprite: Sprite2D
## Facing: "up", "down", "side", "diag_up" (diagonal up), "diag_down" (diagonal down).
var facing: String = "down"
## Walk cycle step 0..4 (0 = standing).
var step_phase: int = 0
## True during the short swing animation after an action.
var is_acting: bool = false

## Seconds since the last walk-cycle step.
var _anim_timer: float = 0.0
## Key of the texture currently shown; avoids rebuilding the sprite when nothing changed.
var _last_tex_key: String = ""
## Seconds until the next swing is allowed.
var _attack_cd: float = 0.0
## Seconds of invulnerability left after being hit.
var _invuln_timer: float = 0.0
## Seconds left of the red hit flash.
var _hurt_flash_timer: float = 0.0
## Seconds until another "need" popup may be shown.
var _need_popup_cd: float = 0.0
## True when the last swing was a gather (show the tool in hand) rather than an attack.
var _action_used_tool: bool = false
## Cache whether PixelArtFactory.draw_player accepts a 6th parameter (held item): -1 unknown, 0 no, 1 yes.
var _factory_has_held: int = -1
## The ground work the action key does now ("" = the usual swing): TerrainEdits.KINDS,
## chosen with G (WORK_ORDER). Shown by a marker on the tile in front.
var _work_kind: String = ""
## Marker sprite on the tile in front while a ground-work mode is active.
var _work_marker: Sprite2D = null
## Cycle order of the G key: "" (normal swing), "ditch", "mound", "field", "sapling".
const WORK_ORDER: Array[String] = ["", "ditch", "mound", "field", "sapling"]

## True while debug flight is on: no collision, very fast, invulnerable (see [method toggle_debug_fly]).
var _debug_fly: bool = false
## Camera smoothing as it was before debug flight, restored when flight ends.
var _debug_cam_smoothing: bool = true
## The debug console node (command box, fly overlay).
var _debug_console: DebugConsoleScript = null

## Textures built by PixelArtFactory, shared by all instances, keyed by direction/step/action/era/appearance/held item.
static var _chief_tex_cache: Dictionary = {}

## Joins group "player", connects GameManager signals, builds missing sprite/collider/camera children and schedules the tech setup and starter forage.
func _ready() -> void:
	add_to_group("player")
	y_sort_enabled = true
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 1
	collision_mask = 1

	# Re-skin when the era changes (either signal name exists depending on GameManager version).
	for sig_name in ["era_upgraded", "era_changed"]:
		if GameManager.has_signal(sig_name):
			GameManager.connect(sig_name, _on_era_changed)

	# -> GameManager.gd: respawn and bag-full notifications.
	if GameManager.has_signal("player_respawned"):
		GameManager.player_respawned.connect(_on_player_respawned)
	GameManager.bag_full.connect(_on_bag_full)

	# Remove a leftover shadow node from older scenes.
	var old_shadow := get_node_or_null("Shadow")
	if old_shadow:
		old_shadow.queue_free()

	sprite = get_node_or_null("Sprite2D") as Sprite2D
	if not sprite:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	# Drawn at PixelArtFactory.WORLD_SCALE texels per world pixel: scale down, offset in texels.
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE / float(PixelArtFactory.WORLD_SCALE)
	sprite.offset = Vector2(0, -27) * float(PixelArtFactory.WORLD_SCALE)
	sprite.flip_h = false

	# Collision circle (px).
	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if not col:
		col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		var circle := CircleShape2D.new()
		circle.radius = 10.0
		col.shape = circle
		add_child(col)

	# Camera follows the player at 2x zoom with smoothing.
	var cam := get_node_or_null("Camera2D") as Camera2D
	if not cam:
		cam = Camera2D.new()
		cam.name = "Camera2D"
		cam.zoom = Vector2(2.0, 2.0)
		cam.position_smoothing_enabled = true
		cam.position_smoothing_speed = 8.0
		add_child(cam)
	cam.make_current()

	# Debug console: the backtick key opens a command box ("debug-fly").
	_debug_console = DebugConsoleScript.new()
	_debug_console.name = "DebugConsole"
	add_child(_debug_console)
	_debug_console.setup(self)

	# Initial sprite, then drop starter branches/pebbles after 1.5 s (when chunks are loaded).
	_update_visual()
	get_tree().create_timer(1.5).timeout.connect(_try_spawn_starter_forage.bind(0))

## Returns the SurvivalTechSystem node (autoload first, then group "survival_tech_system"), or null if it does not exist.
func _tech() -> Node:
	var n: Node = get_node_or_null("/root/SurvivalTechSystem")
	if n != null:
		return n
	return get_tree().get_first_node_in_group("survival_tech_system")


## Starter help: for a player without tools or techs, drops branches and pebbles near the chief so a first tool can be made. Retries up to 8 times once, per second, until world chunks are loaded.
## [param attempt] counts the retries.
func _try_spawn_starter_forage(attempt: int) -> void:
	if not is_inside_tree() or GameManager.is_dead:
		return
	# -> SurvivalTechSystem: skip if the player already has an axe/pickaxe or unlocked any tech.
	var tech: Node = _tech()
	if tech != null:
		if tech.has_method("has_axe") and (tech.has_axe() or tech.has_pickaxe()):
			return
		if not tech.unlocked_techs.is_empty():
			return
	# -> GameManager.gd: skip if the player already holds enough wood and stone.
	if GameManager.get_resource("wood") >= 3 and GameManager.get_resource("stone") >= 2:
		return

	# Count branches and pebbles within 260 px and remember any gatherable node as a script template.
	var template: Node = null
	var branch_near: int = 0
	var pebble_near: int = 0
	for g in get_tree().get_nodes_in_group("gatherable"):
		if not is_instance_valid(g) or g.is_queued_for_deletion():
			continue
		var rt: Variant = g.get("resource_type")
		if rt == null:
			continue
		if template == null:
			template = g
		if g.global_position.distance_to(global_position) <= 260.0:
			if str(rt) == "branch":
				branch_near += 1
			elif str(rt) == "pebble":
				pebble_near += 1

	# No gatherable exists yet (chunks still loading): try again in a second.
	if template == null:
		if attempt < 8:
			get_tree().create_timer(1.0).timeout.connect(_try_spawn_starter_forage.bind(attempt + 1))
		return

	# Reuse the script of an existing resource node (ResourceNode.gd) to build the new ones.
	var scr: Script = template.get_script()
	var parent: Node = get_parent()
	if scr == null or parent == null:
		return
	_spawn_forage_ring(parent, scr, "branch", maxi(0, 6 - branch_near))
	_spawn_forage_ring(parent, scr, "pebble", maxi(0, 5 - pebble_near))

## Spawns [param count] nodes of type [param kind] ("branch" or "pebble") with script [param scr] on a ring 46-120 px around the chief, as children of [param parent].
func _spawn_forage_ring(parent: Node, scr: Script, kind: String, count: int) -> void:
	for i in range(count):
		var ang: float = randf() * TAU
		var dist: float = randf_range(46.0, 120.0)
		var item := StaticBody2D.new()
		item.set_script(scr)
		item.set("resource_type", kind)
		item.set_meta("is_spawned_debris", true)
		parent.add_child(item)
		item.global_position = global_position + Vector2(cos(ang), sin(ang)) * dist

## True when the tech/crafting panel is open (then clicks must not trigger attacks).
func _is_tech_panel_open() -> bool:
	var ui: Node = get_tree().get_first_node_in_group("survival_tech_ui")
	return ui != null and ui.has_method("is_panel_open") and ui.is_panel_open()

## Era changed callback: forces the sprite to be rebuilt in the new era's style.
func _on_era_changed(_arg1 = null) -> void:
	_last_tex_key = ""
	_update_visual()

## Seconds until the next auto-deposit check.
var _deposit_timer: float = 0.0
## Seconds until the "bag full" message may be shown again.
var _bag_full_cd: float = 0.0

## Standing near one of the player's storage places (a campfire, a tent, the granary, or
## the village) puts what they and the followers near carry into the village stock.
func _auto_deposit(delta: float) -> void:
	_bag_full_cd -= delta
	_deposit_timer -= delta
	if _deposit_timer > 0.0:
		return
	# Check only every 0.8 s.
	_deposit_timer = 0.8
	if GameManager.bag.is_empty() and not _band_carries():
		return
	# -> GameManager.gd: storage_near finds a campfire/tent/granary/village; deposit_bags moves bags into the stock and returns what moved.
	var spot: Variant = GameManager.storage_near(global_position)
	if spot == null:
		return
	var moved: Dictionary = GameManager.deposit_bags(global_position)
	if moved.is_empty():
		return
	# Popup listing what was stored.
	var parts: Array[String] = []
	for k in moved:
		parts.append("%d %s" % [int(moved[k]), GameManager.resource_name(str(k))])
	_spawn_gather_popup("Stored: " + ", ".join(parts), global_position + Vector2(0, -46), Color("#86efac"), true)


## True when any follower in the band carries something in its bag.
func _band_carries() -> bool:
	for n in GameManager.followers():
		if not GameManager.npc_bag(n).is_empty():
			return true
	return false


## GameManager.bag_full callback: tells the player to store goods (at most every 4 s).
func _on_bag_full(_res_type: String, _lost: int) -> void:
	if _bag_full_cd > 0.0:
		return
	_bag_full_cd = 4.0
	_show_need_popup("Bag full! Store it first at a campfire, a tent or your village.")


## Picks the beast nearest [param at] (within 80 px) for the band to attack.
# -> GameManager.gd: leaves target mode; order_attack tells followers to attack [best] and returns how many obey.
func _order_attack_at(at: Vector2) -> void:
	GameManager.band_target_mode = false
	var best: Node2D = null
	var best_d: float = 80.0
	for f in get_tree().get_nodes_in_group("fauna"):
		if not is_instance_valid(f) or f.is_queued_for_deletion() or not f.has_method("is_alive") or f.call("is_alive") != true:
			continue
		var d: float = (f as Node2D).global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = f
	if best == null:
		_show_need_popup("No animal there. Order cancelled.")
		GameManager.band_changed.emit()
		return
	var n: int = GameManager.order_attack(best)
	_spawn_gather_popup("%d followers attack!" % n if n > 0 else "No follower can attack.", best.global_position + Vector2(0, -40), Color("#fca5a5"))
	GameManager.band_changed.emit()


## Per-physics-frame: timers, auto-deposit, work marker, hit flash, WASD/arrow movement and the walk cycle.
func _physics_process(delta: float) -> void:
	if GameManager.is_dead:
		velocity = Vector2.ZERO
		return

	if _attack_cd > 0.0:
		_attack_cd -= delta
	_auto_deposit(delta)
	_update_work_marker()
	if _need_popup_cd > 0.0:
		_need_popup_cd -= delta
	if _invuln_timer > 0.0:
		_invuln_timer -= delta
	if _hurt_flash_timer > 0.0:
		_hurt_flash_timer -= delta
		sprite.modulate = Color(1.0, 0.32, 0.32, 1.0)
	else:
		sprite.modulate = Color.WHITE

	# Read the movement keys (arrows and WASD) into a direction.
	var input_dir := Vector2.ZERO
	if Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A):
		input_dir.x -= 1.0
	if Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D):
		input_dir.x += 1.0
	if Input.is_action_pressed("ui_up") or Input.is_key_pressed(KEY_W):
		input_dir.y -= 1.0
	if Input.is_action_pressed("ui_down") or Input.is_key_pressed(KEY_S):
		input_dir.y += 1.0

	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()

	# The movement letters are text while a console command is typed.
	if _debug_console != null and _debug_console.is_open:
		input_dir = Vector2.ZERO

	if _debug_fly:
		# Debug flight: the position is set directly, so walls, water and cliffs do not stop the chief.
		var speed_mult: float = 1.0
		if Input.is_key_pressed(KEY_SHIFT):
			speed_mult = DEBUG_FLY_BOOST
		elif Input.is_key_pressed(KEY_CTRL):
			speed_mult = DEBUG_FLY_SLOW
		velocity = input_dir * DEBUG_FLY_SPEED * speed_mult
		global_position += velocity * delta
	else:
		velocity = input_dir * MOVE_SPEED
		move_and_slide()

	# Face the movement direction and advance the walk cycle every 0.16 s; footsteps on steps 1 and 3.
	if velocity.length() > 5.0:
		_update_direction(velocity)
		_anim_timer += delta
		if _anim_timer >= 0.16:
			_anim_timer = 0.0
			step_phase = (step_phase % 4) + 1
			if (step_phase == 1 or step_phase == 3) and not _debug_fly:
				_play_footstep_sfx()
	else:
		step_phase = 0

	_update_visual()

## Plays a footstep sound; a water version when the tile under the chief is water (asks the world manager).
func _play_footstep_sfx() -> void:
	var am := get_tree().get_first_node_in_group("audio_manager")
	if not am:
		return
	var on_water: bool = false
	var wm := get_tree().get_first_node_in_group("world_manager")
	if is_instance_valid(wm):
		var tx: int = int(floor(global_position.x / 16.0))
		var ty: int = int(floor(global_position.y / 16.0))
		if "water_cells" in wm and wm.water_cells.has(Vector2i(tx, ty)):
			on_water = true
		elif wm.has_method("_classify_tile"):
			var code: int = int(wm._classify_tile(tx, ty))
			if code in [4, 5, 6, 11, 12, 13]:
				on_water = true
	if on_water:
		am.play_sfx("step_water", randf_range(0.92, 1.10), 2.5)
	else:
		am.play_sfx("step", randf_range(0.90, 1.12), 3.0)

## Chooses the facing name and mirroring from movement vector [param v].
func _update_direction(v: Vector2) -> void:
	if absf(v.x) > absf(v.y) * 1.35:
		facing = "side"
		sprite.flip_h = (v.x < 0.0)
	elif v.y < 0.0:
		if absf(v.x) > 12.0:
			facing = "diag_up"
			sprite.flip_h = (v.x < 0.0)
		else:
			facing = "up"
			sprite.flip_h = false
	else:
		if absf(v.x) > 12.0:
			facing = "diag_down"
			sprite.flip_h = (v.x < 0.0)
		else:
			facing = "down"
			sprite.flip_h = false

## True when PixelArtFactory.draw_player takes a 6th parameter for the held item (checked once, cached).
func _factory_supports_held() -> bool:
	if _factory_has_held < 0:
		_factory_has_held = 0
		for m in PixelArtFactory.get_method_list():
			if m["name"] == "draw_player" and m["args"].size() >= 6:
				_factory_has_held = 1
	return _factory_has_held == 1

## Key of the item to draw in the hand, e.g. "axe:stone" or "spear:wood" ("" = bare hands). Uses the tool while gathering and the weapon otherwise.
func _held_key() -> String:
	var tech: Node = _tech()
	if tech == null or not tech.has_method("get_held_visual_key"):
		return ""
	if is_acting and _action_used_tool:
		return str(tech.get_held_visual_key(tech.equipped_tool))
	var w: String = str(tech.get_held_visual_key(tech.equipped_weapon))
	if w != "":
		return w
	return str(tech.get_held_visual_key(tech.equipped_tool))

## Rebuilds the sprite texture from PixelArtFactory (direction, step, action, era, appearance, held item) and caches it.
func _update_visual() -> void:
	var held: String = _held_key() if _factory_supports_held() else ""
	var key: String = "%d_%s_%d_%s_%d_%d_%s" % [
		Rulesets.stamp,   # a look is drawn in other colours under another ruleset
		facing,
		step_phase,
		str(is_acting),
		GameManager.current_era,
		GameManager.player_appearance.hash(),
		held
	]
	if key == _last_tex_key and sprite.texture != null:
		return
	_last_tex_key = key

	# -> PixelArtFactory.gd: draws the player at the current state; cached in _chief_tex_cache.
	if not _chief_tex_cache.has(key):
		var tex: Texture2D
		if _factory_supports_held():
			tex = PixelArtFactory.call("draw_player", facing, step_phase, is_acting,
				GameManager.current_era, GameManager.player_appearance, held)
		else:
			tex = PixelArtFactory.draw_player(facing, step_phase, is_acting,
				GameManager.current_era, GameManager.player_appearance)
		_chief_tex_cache[key] = tex
	sprite.texture = _chief_tex_cache[key]

## Input: band target picking, then Space/F or left click to act, H to eat, G to cycle ground work, Q to cycle weapon.
func _unhandled_input(event: InputEvent) -> void:
	if GameManager.is_dead or GameManager.is_building_mode:
		return
	if _is_tech_panel_open():
		return   # crafting/tech panel is open: do not attack

	# Picking a target for the band: the next click names it; right click or Esc cancels.
	if GameManager.band_target_mode:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_order_attack_at(get_global_mouse_position())
			else:
				GameManager.band_target_mode = false
				GameManager.band_changed.emit()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			GameManager.band_target_mode = false
			GameManager.band_changed.emit()
			get_viewport().set_input_as_handled()
			return

	# Keys and mouse that trigger an action; a click also turns the chief toward the click.
	var do_action: bool = false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_F]:
			do_action = true
		elif event.keycode == KEY_H:
			GameManager.eat_food_to_heal()
		elif event.keycode == KEY_G:
			_cycle_work()
		elif event.keycode == KEY_Q:
			var tech_q: Node = _tech()
			if tech_q != null and tech_q.has_method("cycle_weapon"):
				tech_q.cycle_weapon()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var click_world: Vector2 = get_global_mouse_position()
		# A click on a villager in talk reach is a talk/heal click (VillagerNPC handles it).
		# Further away the click is a swing toward them, so a distant villager can be struck.
		var npc_at: Node2D = _villager_at(click_world)
		if npc_at != null and npc_at.global_position.distance_to(global_position) <= 95.0:
			return
		var to_click: Vector2 = click_world - global_position
		if to_click.length() > 6.0 and to_click.length() <= 110.0:
			_update_direction(to_click)
			_update_visual()
		do_action = true
	if do_action and _attack_cd <= 0.0:
		if _work_kind != "":
			_work_ground_in_front()
		else:
			_perform_action_in_front()

## G: the next kind of ground work (WORK_ORDER), back to the usual swing after the last.
func _cycle_work() -> void:
	_work_kind = WORK_ORDER[(WORK_ORDER.find(_work_kind) + 1) % WORK_ORDER.size()]
	var own: Variant = Rulesets.rules().get("terrain_edits", {})
	var msg: String = "Back to the usual action." if _work_kind == "" else "Work mode: %s  [G switch, Space work]" % str(TerrainEdits.def(_work_kind, own).get("label", _work_kind))
	GameManager.job_notice.emit(msg)
	_update_work_marker()

## The world tile centre in front of the player's feet.
func _work_target() -> Vector2:
	var p: Vector2 = global_position + _get_facing_vector() * 14.0
	return Vector2(floor(p.x / 16.0) * 16.0 + 8.0, floor(p.y / 16.0) * 16.0 + 8.0)

## Shows or hides the pulsing marker on the target tile depending on whether a ground-work mode is active.
func _update_work_marker() -> void:
	if _work_kind == "":
		if _work_marker != null:
			_work_marker.visible = false
		return
	if _work_marker == null:
		_work_marker = Sprite2D.new()
		_work_marker.texture = TerrainEditArt.marker()
		_work_marker.scale = Vector2.ONE / float(TerrainEditArt.ART)
		_work_marker.top_level = true
		_work_marker.z_index = 5
		_work_marker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_work_marker)
	_work_marker.visible = true
	_work_marker.global_position = _work_target()
	_work_marker.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.008)

## Work the tile in front (WorldEnvironment.work_ground): dig, heap, till and sow, plant,
## or harvest a ripe field.
func _work_ground_in_front() -> void:
	_attack_cd = 0.55
	is_acting = true
	_action_used_tool = true
	_update_visual()
	var world: Node = get_tree().get_first_node_in_group("world_manager")
	var target: Vector2 = _work_target()
	if world != null and world.has_method("work_ground"):
		# -> world manager (WorldEnvironment.gd work_ground): edits the tile and returns {ok, msg, food}.
		var r: Dictionary = world.work_ground(target, _work_kind, GameManager.current_era)
		if int(r.get("food", 0)) > 0:
			GameManager.pick_up("food", int(r["food"]))
		# Digging a ditch turns up clay.
		if r.get("ok", false) and _work_kind == "ditch":
			var clay: int = int(GameManager.inventory_rules()["dig_clay"])
			if clay > 0:
				GameManager.pick_up("clay", clay)
				r["msg"] = str(r.get("msg", "")) + "  +%d Clay" % clay
		_spawn_gather_popup(str(r.get("msg", "")), target + Vector2(0, -14), Color("#fef08a") if r.get("ok", false) else Color("#fca5a5"))
		# Swing sound on success.
		var am := get_node_or_null("/root/AudioManager")
		if am and r.get("ok", false):
			am.play_sfx("swing", randf_range(0.8, 0.9), 0.8)
	# End the swing animation shortly after.
	get_tree().create_timer(0.25).timeout.connect(func() -> void:
		is_acting = false
		_update_visual()
	)

## The villager whose click box holds world point [param p], or null. The NPC click box is
## a 32x54 rect centred 26 px above the villager's feet.
func _villager_at(p: Vector2) -> Node2D:
	for n in get_tree().get_nodes_in_group("npc"):
		if not (n is Node2D) or not is_instance_valid(n):
			continue
		var npc := n as Node2D
		if Rect2(npc.global_position + Vector2(-16, -53), Vector2(32, 54)).has_point(p):
			return npc
	return null


## Unit vector for the current facing, used to place the hit and work targets.
func _get_facing_vector() -> Vector2:
	match facing:
		"up":
			return Vector2.UP
		"down":
			return Vector2.DOWN
		"side":
			return Vector2.LEFT if sprite.flip_h else Vector2.RIGHT
		"diag_up":
			return Vector2(-0.7, -0.7) if sprite.flip_h else Vector2(0.7, -0.7)
		"diag_down":
			return Vector2(-0.7, 0.7) if sprite.flip_h else Vector2(0.7, 0.7)
	return Vector2.DOWN

## A swing in front of the chief: hits animals and villagers (weapon damage) and also harvests gatherable nodes in reach (tool), then shows the held item that matches what was hit.
func _perform_action_in_front() -> void:
	_attack_cd = 0.38
	is_acting = true
	_action_used_tool = false
	_update_visual()

	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.play_sfx("swing", randf_range(0.95, 1.06), 1.0)

	var tech: Node = _tech()
	var dir_vec: Vector2 = _get_facing_vector()

	# Weapon damage from SurvivalTechSystem (bare hands are weak); without it, damage depends on the era.
	var weapon_damage: int = 20
	var ranged: bool = false
	if tech != null and tech.has_method("get_attack_damage"):
		weapon_damage = maxi(1, int(round(float(tech.get_attack_damage()) * WEAPON_DAMAGE_SCALE)))
		ranged = tech.is_weapon_ranged()
	else:
		var era_powers: Array[int] = [20, 30, 45, 65]   # fallback damage by era when there is no tech system
		weapon_damage = era_powers[clampi(GameManager.current_era, 0, era_powers.size() - 1)]

	# Ranged weapons hit farther along the facing direction.
	var reach: float = 64.0 if ranged else 24.0
	var hit_radius: float = 60.0 if ranged else 46.0
	var hit_center: Vector2 = global_position + dir_vec * reach
	if ranged:
		_spawn_arrow_fx(dir_vec)

	# Hit every animal in reach (-> Fauna.gd take_damage), and villagers (_hit_villagers).
	var fauna_hits: int = 0
	for f in get_tree().get_nodes_in_group("fauna"):
		if is_instance_valid(f) and not f.is_queued_for_deletion():
			var near_front: bool = f.global_position.distance_to(hit_center) <= hit_radius
			var near_self: bool = (not ranged) and f.global_position.distance_to(global_position) <= 34.0
			if near_front or near_self:
				if f.has_method("take_damage"):
					f.take_damage(weapon_damage, global_position)
					fauna_hits += 1
	var npc_hits: int = _hit_villagers(weapon_damage, hit_center, hit_radius, ranged)
	if (fauna_hits > 0 or npc_hits > 0) and tech != null and tech.has_method("use_weapon"):
		tech.use_weapon()   # the weapon wears once per swing that hits

	# Gather: nodes in the gatherable group near the swing, plus anything overlapping child Area2Ds.
	var gather_center: Vector2 = global_position + dir_vec * 24.0
	var harvested_targets: Array[Node] = []
	for res in get_tree().get_nodes_in_group("gatherable"):
		if not is_instance_valid(res) or res.is_queued_for_deletion():
			continue
		var dist_front: float = res.global_position.distance_to(gather_center)
		var dist_self: float = res.global_position.distance_to(global_position)
		if dist_front <= 52.0 or dist_self <= 38.0:
			harvested_targets.append(res)

	for child in get_children():
		if child is Area2D:
			for body in child.get_overlapping_bodies():
				if is_instance_valid(body) and body.is_in_group("gatherable") and not harvested_targets.has(body):
					harvested_targets.append(body)
			for area in child.get_overlapping_areas():
				if is_instance_valid(area) and area.is_in_group("gatherable") and not harvested_targets.has(area):
					harvested_targets.append(area)

	for target in harvested_targets:
		_harvest_target(target)

	# A gather swing shows the tool in hand; an attack swing shows the weapon.
	_action_used_tool = (fauna_hits == 0 and npc_hits == 0 and not harvested_targets.is_empty())
	_update_visual()

	get_tree().create_timer(0.22).timeout.connect(func() -> void:
		is_acting = false
		_update_visual()
	)

## Story-013: one swing hits every villager in front of the player, on the same reach as
## fauna (a thrown weapon reaches too). Returns how many were hit. A villager already
## wounded is finished off by the blow.
func _hit_villagers(damage: int, center: Vector2, radius: float, ranged: bool) -> int:
	var hits: int = 0
	for n in get_tree().get_nodes_in_group("npc"):
		if not (n is Node2D) or not is_instance_valid(n) or n.is_queued_for_deletion():
			continue
		var npc := n as Node2D
		if npc.call("can_be_targeted") != true or not GameManager.may_strike(npc):
			continue
		var near_front: bool = npc.global_position.distance_to(center) <= radius
		var near_self: bool = (not ranged) and npc.global_position.distance_to(global_position) <= 34.0
		if near_front or near_self:
			npc.take_damage(damage, global_position)
			hits += 1
	return hits

## True when any of [param words] is a substring of [param t].
func _has_any(t: String, words: Array) -> bool:
	for w in words:
		if str(w) in t:
			return true
	return false

## Best guess of a node's resource type from its properties/meta (resource_type, kind, type, ...), else its name, lower-cased.
func _raw_type_of(res: Node) -> String:
	for prop in ["resource_type", "kind", "type", "item_type", "drop_type"]:
		if res.get(prop) != null and str(res.get(prop)) != "":
			return str(res.get(prop)).to_lower()
		if res.has_meta(prop):
			return str(res.get_meta(prop)).to_lower()
	return res.name.to_lower()

## Gather kind for a node: berry, branch, pebble, tree, big_tree, boulder or hard_rock ("" if unknown). A node can force it with property/meta "gather_kind".
## The keywords are substrings of the lower-cased type or name, checked in this order (branch and pebble before stone and tree).
func _classify_gather_kind(res: Node) -> String:
	if res.get("gather_kind") != null and str(res.get("gather_kind")) != "":
		return str(res.get("gather_kind"))
	if res.has_meta("gather_kind"):
		return str(res.get_meta("gather_kind"))
	var t: String = _raw_type_of(res)
	if _has_any(t, ["berry", "bush", "food"]):
		return "berry"
	if _has_any(t, ["branch", "stick", "twig"]):
		return "branch"
	if _has_any(t, ["pebble", "gravel"]):
		return "pebble"
	if _has_any(t, ["rock", "stone", "boulder"]):
		return "hard_rock" if _has_any(t, ["hard", "ore", "granite"]) else "boulder"
	if _has_any(t, ["tree", "wood", "log", "trunk"]):
		return "big_tree" if _has_any(t, ["large", "big", "giant"]) else "tree"
	return ""   # unknown kind: old behaviour (no tool restriction)

## Harvests one node. ResourceNode.gd handles its own tool rules, wear and yield (res.harvest); other nodes go through SurvivalTechSystem rules and [method _trigger_gatherable].
func _harvest_target(res: Node) -> void:
	var tech: Node = _tech()
	# The game's own harvest nodes (ResourceNode.gd) handle tool rules, wear and yield themselves.
	if res.has_method("harvest"):
		res.call("harvest", GATHER_BASE_POWER)
		return
	var kind: String = _classify_gather_kind(res)
	var eff_power: int = GATHER_BASE_POWER
	var chk: Dictionary = {}

	if tech != null and kind != "" and tech.has_method("check_gather"):
		chk = tech.check_gather(kind)
		if not chk["ok"]:
			_show_need_popup(str(chk["reason"]))
			return
		eff_power = maxi(1, int(round(float(GATHER_BASE_POWER) / float(chk["time_mult"]))))
		if str(chk["tool_id"]) != "" and tech.has_method("wear_tool_for"):
			tech.wear_tool_for(kind)   # the tool wears once per swing

	_trigger_gatherable(res, eff_power, kind, chk)

## Calls the first gather-like method the node has (gather, harvest, hit, interact, ...) with a matching argument list; falls back to [method _fallback_harvest_node] if none.
func _trigger_gatherable(res: Node, power: int, kind: String, chk: Dictionary) -> void:
	var candidate_methods: Array[String] = [
		"gather", "harvest", "collect", "mine", "chop",
		"hit", "damage", "take_damage", "interact", "use", "on_hit"
	]

	var method_arg_counts: Dictionary = {}
	for m in res.get_method_list():
		method_arg_counts[m["name"]] = m["args"].size()

	for m_name in candidate_methods:
		if method_arg_counts.has(m_name):
			var argc: int = int(method_arg_counts[m_name])
			if argc == 0:
				res.call(m_name)
			elif argc == 1:
				if m_name in ["interact", "use"]:
					res.call(m_name, self)
				else:
					res.call(m_name, power)
			else:
				res.call(m_name, power, global_position)
			return

	_fallback_harvest_node(res, power, kind, chk)

## Generic harvest for nodes without a harvest method: sound, shake, then pay out directly (small per hit in old mode, or once when the node's meta "hp" runs out).
func _fallback_harvest_node(res: Node, power: int, kind: String, chk: Dictionary) -> void:
	var raw_type: String = _raw_type_of(res)

	var res_key: String = "wood"
	var name_label: String = "Wood"
	if chk.has("resource") and str(chk["resource"]) != "":
		res_key = str(chk["resource"])
		name_label = res_key.capitalize()
	elif "rock" in raw_type or "stone" in raw_type:
		res_key = "stone"
		name_label = "Stone"
	elif "berry" in raw_type or "bush" in raw_type or "food" in raw_type:
		res_key = "food"
		name_label = "Food"

	var am := get_tree().get_first_node_in_group("audio_manager")
	if am:
		if res_key == "stone":
			am.play_sfx("mine_hit", randf_range(0.93, 1.07), 3.0)
		elif res_key == "food":
			am.play_sfx("forage", randf_range(0.95, 1.10), 2.5)
		else:
			am.play_sfx("chop_hit", randf_range(0.92, 1.08), 3.5)

	if res is Node2D:
		var orig_x: float = res.position.x
		var tw := res.create_tween()
		tw.tween_property(res, "position:x", orig_x + 3.0, 0.05)
		tw.tween_property(res, "position:x", orig_x - 3.0, 0.05)
		tw.tween_property(res, "position:x", orig_x, 0.05)

	var pos: Vector2 = res.global_position if res is Node2D else global_position

	if kind == "" or chk.is_empty():
		# Old behaviour: small yield on every hit.
		var gain: int = GameManager.skilled_yield(res_key, maxi(1, int(round(float(power) / 20.0))), "gather")
		GameManager.pick_up(res_key, gain)
		_spawn_gather_popup("+%d %s" % [gain, name_label], pos)
		var old_hp: int = int(res.get_meta("hp", 3)) - 1
		if old_hp <= 0:
			res.queue_free()
		else:
			res.set_meta("hp", old_hp)
		return

	# New behaviour: number of hits depends on material hardness vs tool strength; yield is paid when the node is used up.
	if not res.has_meta("hp"):
		var base_hp: int = int(BASE_NODE_HP.get(kind, 3))
		res.set_meta("hp", maxi(1, int(round(float(base_hp) * float(chk["time_mult"])))))
	var hp: int = int(res.get_meta("hp")) - 1
	if hp <= 0:
		var amount: int = GameManager.skilled_yield(res_key, maxi(1, int(chk["amount"])), "gather")
		GameManager.pick_up(res_key, amount)
		_spawn_gather_popup("+%d %s" % [amount, name_label], pos)
		res.queue_free()
	else:
		res.set_meta("hp", hp)

## Shows [param msg] above the chief (at most once per 1.3 s); used when a tool or tech is missing.
func _show_need_popup(msg: String) -> void:
	if _need_popup_cd > 0.0:
		return
	_need_popup_cd = 1.3
	_spawn_gather_popup(msg, global_position + Vector2(0.0, -4.0), Color("#fbbf24"), true)

## Floating text at [param pos] in [param color] that rises and fades; [param wrap] makes a wider centred multi-line label.
func _spawn_gather_popup(txt: String, pos: Vector2, color: Color = Color("#fef08a"), wrap: bool = false) -> void:
	var root: Node = get_tree().current_scene
	if not root:
		return
	var lbl := Label.new()
	lbl.text = txt
	lbl.z_index = 35
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	lbl.add_theme_constant_override("outline_size", 3)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(150.0, 0.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.global_position = pos + Vector2(-75.0, -64.0)
	else:
		lbl.global_position = pos + Vector2(-32.0, -36.0)
	root.add_child(lbl)

	var tw := lbl.create_tween()
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y - 22.0, 0.9 if wrap else 0.75)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.9 if wrap else 0.75)
	tw.tween_callback(lbl.queue_free)

## Short line effect flying away from the chief for a ranged weapon swing, along [param dir].
func _spawn_arrow_fx(dir: Vector2) -> void:
	var root: Node = get_tree().current_scene
	if not root:
		return
	var ln := Line2D.new()
	ln.width = 2.0
	ln.default_color = Color("#e8d5b5")
	ln.points = PackedVector2Array([Vector2.ZERO, dir * 9.0])
	ln.z_index = 34
	root.add_child(ln)
	ln.global_position = global_position + Vector2(0.0, -14.0) + dir * 10.0
	var tw := ln.create_tween()
	tw.tween_property(ln, "global_position", ln.global_position + dir * 90.0, 0.18)
	tw.parallel().tween_property(ln, "modulate:a", 0.0, 0.18)
	tw.tween_callback(ln.queue_free)

## Called by Fauna.gd / VillagerNPC.gd when something hits the chief: [param amount] is damage, [param source_pos] the global position of the attacker (knockback direction). Ignored while dead or invulnerable (0.65 s).
func take_damage(amount: int, source_pos: Vector2) -> void:
	if GameManager.is_dead or _invuln_timer > 0.0 or _debug_fly:
		return
	_invuln_timer = 0.65
	_hurt_flash_timer = 0.22
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.play_sfx("hurt", randf_range(0.94, 1.06), 2.5)
	velocity = (global_position - source_pos).normalized() * 170.0
	move_and_slide()
	# -> GameManager.gd: applies armour and HP loss.
	GameManager.take_player_damage(amount)

## GameManager.player_respawned callback: moves to the respawn point, brief invulnerability, and reloads world chunks around it.
func _on_player_respawned() -> void:
	var target_spawn: Vector2 = GameManager.get_respawn_position()
	global_position = target_spawn
	# back on the ground: no deck height or deck collision exceptions carried over
	reset_elevation()
	_invuln_timer = 2.0
	_hurt_flash_timer = 0.0
	sprite.modulate = Color.WHITE
	# -> world manager: load chunks around the new position.
	var wm := get_tree().get_first_node_in_group("world_manager")
	if wm and wm.has_method("_update_chunks_around"):
		wm._update_chunks_around(target_spawn)


## Current height in px above the ground (stairs/decks); sprite is drawn that much higher. Set by Building.gd via [method set_elevation].
var elevation: float = 0.0
## Stair/deck buildings the chief is currently on; their bodies are ignored for collisions.
var _deck_buildings: Array = []

## Called by Building.gd (stair buildings): eases [member elevation] toward [param h] px above ground and lifts the sprite. [param raised] draws the chief above the building's base layer (z_index 4).
func set_elevation(h: float, raised: bool = false) -> void:
	if h <= 0.01:
		elevation = lerpf(elevation, 0.0, 0.5)
		if elevation < 0.3:
			elevation = 0.0
	else:
		elevation = lerpf(elevation, h, 0.4)
		if absf(elevation - h) < 0.3:
			elevation = h
	if sprite:
		sprite.position.y = -elevation
	z_index = 4 if (raised or elevation > 0.5) else 0

## On a deck: ignores collisions with building [param b]'s body and obeys the deck fence (physics layer 2).
func enter_deck(b: Node) -> void:
	if not _deck_buildings.has(b):
		_deck_buildings.append(b)
	if b is CollisionObject2D:
		add_collision_exception_with(b)
	collision_mask |= 2

## Leaves the deck of building [param b]; the fence collision is switched off when no deck remains.
func leave_deck(b: Node) -> void:
	_deck_buildings.erase(b)
	if is_instance_valid(b) and b is CollisionObject2D:
		remove_collision_exception_with(b)
	if _deck_buildings.is_empty():
		collision_mask &= ~2

## Drops all decks and returns the chief to ground level.
func reset_elevation() -> void:
	for b in _deck_buildings.duplicate():
		leave_deck(b)
	elevation = 0.0
	if sprite:
		sprite.position.y = 0.0
	z_index = 0


# ============================== DEBUG FLIGHT ==============================
## True while debug flight is on.
func is_debug_fly() -> bool:
	return _debug_fly

## Current debug flight speed in px/s (0 when standing still or not flying); shown in the fly overlay.
func debug_fly_speed() -> float:
	return velocity.length() if _debug_fly else 0.0

## Turns debug flight on or off and returns a message for the player (Indonesian).
## On: no collision, [constant DEBUG_FLY_SPEED] px/s (Shift faster, Ctrl slower), invulnerable, camera without smoothing
## (it would lag behind a chief this fast). Off: the chief lands where it is, or on the nearest free spot when it is
## over water, a cliff or a building; if none is near, flight stays on so the chief is never stuck inside the terrain.
func toggle_debug_fly() -> String:
	var cam := get_node_or_null("Camera2D") as Camera2D
	if not _debug_fly:
		_debug_fly = true
		if cam != null:
			_debug_cam_smoothing = cam.position_smoothing_enabled
			cam.position_smoothing_enabled = false
		return "Debug-fly AKTIF: WASD / panah untuk terbang, Shift = sangat cepat, Ctrl = pelan"
	var landing: Vector2 = _debug_find_landing()
	if not landing.is_finite():
		return "Tidak bisa mendarat: tidak ada tempat kosong dalam %d tile. Terbang ke daratan dulu, lalu ketik debug-fly lagi." % DEBUG_LAND_RADIUS_TILES
	_debug_fly = false
	velocity = Vector2.ZERO
	var moved: bool = landing.distance_to(global_position) > 1.0
	if moved:
		global_position = landing
	reset_elevation()
	if cam != null:
		cam.position_smoothing_enabled = _debug_cam_smoothing
		if moved:
			cam.reset_smoothing()
	if moved:
		var wm := get_tree().get_first_node_in_group("world_manager")
		if is_instance_valid(wm) and wm.has_method("_update_chunks_around"):
			wm._update_chunks_around(global_position)
		return "Debug-fly nonaktif: karakter dipindah ke tempat kosong terdekat"
	return "Debug-fly nonaktif"

## Where the chief can stand now: the current position when it is free, else the nearest free tile centre within
## DEBUG_LAND_RADIUS_TILES (searched in square rings). Returns [constant Vector2.INF] when there is none.
func _debug_find_landing() -> Vector2:
	if _debug_spot_free(global_position):
		return global_position
	var origin := Vector2i(int(floor(global_position.x / 16.0)), int(floor(global_position.y / 16.0)))
	for r in range(1, DEBUG_LAND_RADIUS_TILES + 1):
		var best: Vector2 = Vector2.INF
		var best_d: float = INF
		for dy in range(-r, r + 1):
			var xs: Array[int] = []
			if absi(dy) == r:
				for dx in range(-r, r + 1):
					xs.append(dx)
			else:
				xs.append(-r)
				xs.append(r)
			for dx in xs:
				var p := Vector2(float(origin.x + dx) * 16.0 + 8.0, float(origin.y + dy) * 16.0 + 8.0)
				var d: float = p.distance_squared_to(global_position)
				if d < best_d and _debug_spot_free(p):
					best = p
					best_d = d
		if best.is_finite():
			return best
	return Vector2.INF

## True when a circle of DEBUG_LAND_PROBE_RADIUS px at [param p] touches no solid body (terrain, building, ...).
func _debug_spot_free(p: Vector2) -> bool:
	var probe := CircleShape2D.new()
	probe.radius = DEBUG_LAND_PROBE_RADIUS
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = probe
	q.transform = Transform2D(0.0, p)
	q.collision_mask = 1
	q.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()
