extends CharacterBody2D
## A wild animal (rabbit, chicken, deer, boar, wolf, tiger and ice-age giants): wanders, flees or attacks, takes damage, drops meat when killed and shows wound overlays.
## Stats come from [constant SPECIES_CONFIG] by [member species_id]; non-hostile herds spawn companions; village livestock is tamed through meta "pen_center".
##
## Runs as: set_script on a CharacterBody2D created in code (WorldEnvironment.gd chunk spawning, VillageDiplomacyManager.gd for pens) or as an instance of a fauna scene.
## Uses: GameManager (is_dead, followers, add_resource, inventory_rules), PixelArtFactory (sprites), BloodFX.gd (wound/blood visuals), MeatDrop.gd (loot),
##       AudioManager via group "audio_manager" (cries), VillagerNPC.gd (can_be_targeted / is_wounded / join_hunt by duck typing).
## Used by: Chief.gd and VillagerNPC.gd (call take_damage), WorldEnvironment.gd (pick_weighted_species and spawning).
## Add here: new species (add to SPECIES_CONFIG and SPAWN_WEIGHTS), animal AI, hit reactions, drops.
## Not here: meat pickup -> MeatDrop.gd; blood textures -> BloodFX.gd; where and when animals spawn -> WorldEnvironment.gd; sprite art -> PixelArtFactory.gd.

## Species key into SPECIES_CONFIG: kelinci, ayam, rusa, babi, serigala, harimau, mamut, badak_berbulu, beruang_gua, singa_gua. Set before entering the tree.
@export var species_id: String = "kelinci" # kelinci, ayam, rusa, babi, serigala, harimau

## True when the animal attacks the player/villagers on sight; may change at runtime (see _enrage / _calm_down).
var is_hostile: bool = false
## Display name from the config (player-facing, Indonesian).
var species_name: String = "Kelinci Purba"
## Maximum hit points from the config.
var max_hp: int = 25
## Current hit points; the animal dies at 0.
var hp: int = 25
## Wander speed in px/s.
var move_speed: float = 42.0
## Speed in px/s when fleeing (prey) or chasing (predators).
var chase_speed: float = 78.0
## Damage per bite to a target (0 for harmless prey).
var attack_damage: int = 0
## Distance in px at which the animal notices a target (flee or attack).
var aggro_range: float = 135.0
## Distance in px at which a predator bites.
var attack_range: float = 34.0
## Minimum meat dropped on death.
var food_drop_min: int = 1
## Maximum meat dropped on death.
var food_drop_max: int = 2
## Wound overlay sprite made by BloodFX.attach_overlay().
var _wound_ov: Sprite2D

## Main body sprite.
var sprite: Sprite2D
## Dark background of the health bar (hidden until the first hit).
var hp_bg: ColorRect
## Coloured fill of the health bar (red for hostile, green otherwise).
var hp_fill: ColorRect
## "!" label shown above a predator that has a target.
var alert_lbl: Label

## Seconds since the walk-cycle frame last flipped.
var _anim_timer: float = 0.0
## Current walk frame, 0 or 1.
var _anim_frame: int = 0
## Seconds until the wander AI changes between moving and standing still.
var _ai_timer: float = 0.0
## True after the animal has noticed someone; reset when the target is out of range.
var _was_aggro: bool = false
## Time of this animal's last alert cry (ms); see ALERT_CRY_GAP_MS.
var _last_alert_ms: int = -1000000
## One animal raises the alarm at most once per this many milliseconds, however often the
## player walks in and out of its range.
const ALERT_CRY_GAP_MS: int = 10000
## Current wander heading (unit vector), or zero when standing still.
var _wander_dir: Vector2 = Vector2.ZERO
## Seconds until the predator may bite again.
var _attack_cooldown: float = 0.0
## Seconds left of the red hit flash.
var _hurt_timer: float = 0.0
## Knockback velocity in px/s from the last hit, decays over time.
var _knockback_vel: Vector2 = Vector2.ZERO
## Cached first node of group "player".
var _cached_player: Node2D
## True once the animal has died and is fading out; disables AI and damage.
var _is_dying: bool = false
## Villager currently chosen as target by a hostile animal (refreshed on a timer).
var _villager_target: Node2D
## Seconds until the next villager scan.
var _target_timer: float = 0.0

## Story-010 tunables: how often a hostile beast re-scans group "npc" for a villager target,
## and the random spread applied to each interval so beasts do not all scan on the same frame.
const TARGET_SEARCH_INTERVAL: float = 0.5
const TARGET_SEARCH_JITTER: float = 0.2
## Aggro memory: a beast forgets it was alerted only beyond aggro_range * this factor.
const AGGRO_RESET_FACTOR: float = 1.3

# Spawn weights (total 100: 92% harmless animals, 8% predators), used by [method pick_weighted_species].
const SPAWN_WEIGHTS: Dictionary = {
	"kelinci": 38,
	"ayam": 34,
	"rusa": 20,
	"babi": 4,
	"serigala": 3,
	"harimau": 1
}

# Chance (0..1) that a predator spawn is turned into a harmless animal, which makes real predators very rare.
const HOSTILE_DOWNGRADE_CHANCE: float = 0.82
## Maximum fauna within 420 px of a new animal; above this no herd companions are spawned.
const MAX_LOCAL_FAUNA: int = 20

## Per-species data. Keys: nama (name), hostile, hp, speed (wander px/s), chase (px/s), dmg, aggro (px), food_min/food_max (meat),
## radius (collider px); optional temper ("defend"), mega, era_max (last era it spawns in), herd (max extra herd members), cry (sound id), cry_pitch.
const SPECIES_CONFIG: Dictionary = {
	"kelinci": {
		"nama": "Kelinci Purba", "hostile": false, "hp": 20, "speed": 48.0, "chase": 95.0,
		"dmg": 0, "aggro": 85.0, "food_min": 1, "food_max": 2, "radius": 7.0
	},
	"ayam": {
		"nama": "Ayam Hutan Purba", "hostile": false, "hp": 25, "speed": 38.0, "chase": 82.0,
		"dmg": 0, "aggro": 80.0, "food_min": 2, "food_max": 3, "radius": 8.0
	},
	"rusa": {
		"nama": "Rusa Tutul Purba", "hostile": false, "hp": 45, "speed": 46.0, "chase": 110.0,
		"dmg": 0, "aggro": 115.0, "food_min": 4, "food_max": 6, "radius": 12.0
	},
	"babi": {
		"nama": "Babi Hutan Bertaring", "hostile": true, "hp": 65, "speed": 40.0, "chase": 88.0,
		"dmg": 14, "aggro": 110.0, "food_min": 4, "food_max": 6, "radius": 12.0
	},
	"serigala": {
		"nama": "Serigala Purba", "hostile": true, "hp": 55, "speed": 52.0, "chase": 106.0,
		"dmg": 12, "aggro": 140.0, "food_min": 3, "food_max": 5, "radius": 11.0
	},
	"harimau": {
		"nama": "Harimau Gigi Pedang", "hostile": true, "hp": 110, "speed": 48.0, "chase": 114.0,
		"dmg": 22, "aggro": 148.0, "food_min": 7, "food_max": 10, "radius": 14.0
	},
	# Ice-age megafauna (eras up to "era_max"): far too strong for one hunter; a band hunts
	# them together. "temper" defend = calm until hurt, then it and its herd charge.
	"mamut": {
		"nama": "Mamut Berbulu", "hostile": false, "temper": "defend", "mega": true, "era_max": 1,
		"hp": 480, "speed": 24.0, "chase": 74.0, "dmg": 22, "aggro": 60.0,
		"food_min": 28, "food_max": 36, "radius": 26.0, "herd": 2, "cry": "fauna_babi", "cry_pitch": 0.5
	},
	"badak_berbulu": {
		"nama": "Badak Berbulu", "hostile": false, "temper": "defend", "mega": true, "era_max": 1,
		"hp": 360, "speed": 26.0, "chase": 96.0, "dmg": 24, "aggro": 60.0,
		"food_min": 18, "food_max": 24, "radius": 20.0, "herd": 0, "cry": "fauna_babi", "cry_pitch": 0.62
	},
	"beruang_gua": {
		"nama": "Beruang Gua", "hostile": true, "mega": true, "era_max": 1,
		"hp": 320, "speed": 30.0, "chase": 90.0, "dmg": 26, "aggro": 130.0,
		"food_min": 14, "food_max": 20, "radius": 18.0, "herd": 0, "cry": "fauna_harimau", "cry_pitch": 0.6
	},
	"singa_gua": {
		"nama": "Singa Gua", "hostile": true, "mega": true, "era_max": 1,
		"hp": 220, "speed": 40.0, "chase": 116.0, "dmg": 22, "aggro": 150.0,
		"food_min": 10, "food_max": 14, "radius": 14.0, "herd": 0, "cry": "fauna_harimau", "cry_pitch": 0.8
	}
}
## How far the player's followers come running when the player strikes a beast.
const HUNT_CALL_RADIUS: float = 600.0
## Share of a hit's knockback a megafauna feels (they barely budge).
const MEGA_KNOCKBACK: float = 0.15

## Colour tints applied at random so animals of one species look slightly different.
const VARIANT_TINTS: Array[Color] = [
	Color(1.0, 1.0, 1.0, 1.0),
	Color(0.92, 0.88, 0.84, 1.0),
	Color(1.06, 0.96, 0.88, 1.0)
]

## Rolls a species id using [constant SPAWN_WEIGHTS]; used by the world spawner. Returns "kelinci" as a fallback.
static func pick_weighted_species() -> String:
	var total_weight: int = 0
	for w in SPAWN_WEIGHTS.values():
		total_weight += int(w)
	var roll: int = randi() % maxi(1, total_weight)
	var acc: int = 0
	for key in SPAWN_WEIGHTS.keys():
		acc += int(SPAWN_WEIGHTS[key])
		if roll < acc:
			return str(key)
	return "kelinci"

## Picks one of the three harmless species (rabbit, chicken, deer) to replace a predator spawn.
static func _pick_non_hostile_species() -> String:
	var r: float = randf()
	if r < 0.42:
		return "kelinci"
	elif r < 0.80:
		return "ayam"
	return "rusa"

## Applies the predator downgrade roll, loads the species config, builds the sprite, collider, health bar and alert label, and may spawn a herd.
func _ready() -> void:
	# Rare predators: most predator spawns are converted to harmless animals (not for megafauna).
	if not has_meta("spawn_rolled"):
		set_meta("spawn_rolled", true)
		var init_cfg: Dictionary = SPECIES_CONFIG.get(species_id, SPECIES_CONFIG["kelinci"])
		if bool(init_cfg.get("hostile", false)) and not bool(init_cfg.get("mega", false)) \
				and randf() < HOSTILE_DOWNGRADE_CHANCE:
			species_id = _pick_non_hostile_species()

	add_to_group("fauna")
	y_sort_enabled = true
	collision_layer = 2
	collision_mask = 1

	var cfg: Dictionary = SPECIES_CONFIG.get(species_id, SPECIES_CONFIG["kelinci"])
	species_name = cfg["nama"]
	is_hostile = cfg["hostile"]
	max_hp = int(cfg["hp"])
	hp = max_hp
	move_speed = float(cfg["speed"])
	chase_speed = float(cfg["chase"])
	attack_damage = int(cfg["dmg"])
	aggro_range = float(cfg["aggro"])
	# Village livestock (meta "pen_center", "pen_radius"): tame, and stays in its pen.
	if has_meta("pen_center"):
		is_hostile = false
		aggro_range = 28.0
		species_name = "%s Ternak" % species_name.split(" ")[0]
	if is_hostile:
		# Small group so villagers can find beasts without scanning all of "fauna" (story-010).
		add_to_group("fauna_hostile")
		_target_timer = randf_range(0.0, TARGET_SEARCH_INTERVAL)
	food_drop_min = int(cfg["food_min"])
	food_drop_max = int(cfg["food_max"])

	# Per-animal size and tint (herd mates pass them via meta so they look alike).
	var size_var: float = float(get_meta("size_var", randf_range(0.90, 1.15)))
	if bool(cfg.get("mega", false)):
		size_var = 0.92 + (size_var - 0.9) * 0.4   # giants vary little
		add_to_group("megafauna")
	var tint_idx: int = int(get_meta("tint_var", randi() % VARIANT_TINTS.size()))

	# Sprite from PixelArtFactory; offset lifts the feet to the node origin.
	sprite = Sprite2D.new()
	sprite.texture = PixelArtFactory.get_sprite("fauna_%s_1" % species_id)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# HD textures: scale down by their art scale (offsets below are in texels).
	sprite.scale = Vector2(size_var, size_var) / PixelArtFactory.art_scale_of(sprite.texture)
	sprite.modulate = VARIANT_TINTS[tint_idx % VARIANT_TINTS.size()]
	if sprite.texture:
		sprite.offset = Vector2(0, -float(sprite.texture.get_height()) * 0.42)
	add_child(sprite)
	# -> BloodFX.gd: hidden overlay sprite that later shows wounds.
	_wound_ov = BloodFX.attach_overlay(sprite)

	# Collision circle sized by species and individual size.
	var col := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = float(cfg["radius"]) * size_var
	col.shape = circle
	add_child(col)

	# Health bar above the sprite; hidden until the animal is hurt. Giants get a double-width bar.
	var bar_y: float = -float(sprite.texture.get_height()) * sprite.scale.y - 6.0 if sprite.texture else -26.0
	hp_bg = ColorRect.new()
	hp_bg.size = Vector2(28, 4)
	hp_bg.position = Vector2(-14, bar_y)
	if bool(cfg.get("mega", false)):
		hp_bg.scale = Vector2(2.0, 1.0)
		hp_bg.position.x = -28.0
	hp_bg.color = Color(0.1, 0.1, 0.1, 0.85)
	hp_bg.visible = false
	add_child(hp_bg)

	hp_fill = ColorRect.new()
	hp_fill.size = Vector2(26, 2)
	hp_fill.position = Vector2(1, 1)
	hp_fill.color = Color("#ef4444") if is_hostile else Color("#4ade80")
	hp_bg.add_child(hp_fill)

	# Predator alert marker.
	alert_lbl = Label.new()
	alert_lbl.text = "!"
	alert_lbl.position = Vector2(-4, bar_y - 18.0)
	alert_lbl.add_theme_font_size_override("font_size", 14)
	alert_lbl.add_theme_color_override("font_color", Color("#facc15"))
	alert_lbl.visible = false
	add_child(alert_lbl)

	_ai_timer = randf_range(0.5, 2.5)

	# Harmless animals bring herd mates around the spawn point.
	if not is_hostile and not has_meta("is_herd_mate") and not has_meta("pen_center") \
			and int(cfg.get("herd", 1)) > 0:
		_spawn_herd_companions()

## Redraws the wound overlay for the current HP ratio ([member hp] / [member max_hp]).
func _refresh_wounds() -> void:
	# -> BloodFX.gd: builds or updates the overlay texture.
	if _wound_ov:
		BloodFX.refresh_overlay(_wound_ov, sprite, float(hp) / float(max_hp), get_instance_id())

## Spawns 1-2 (up to the species' herd value for giants) copies of this animal nearby, unless the area already holds [constant MAX_LOCAL_FAUNA]; mates carry meta so they do not spawn herds themselves.
func _spawn_herd_companions() -> void:
	var parent := get_parent()
	if not is_instance_valid(parent):
		return

	# Limit local density to protect performance.
	var nearby_count: int = 0
	for other in get_tree().get_nodes_in_group("fauna"):
		if is_instance_valid(other) and other is Node2D:
			if (other as Node2D).global_position.distance_to(global_position) <= 420.0:
				nearby_count += 1
	if nearby_count >= MAX_LOCAL_FAUNA:
		return

	if randf() > 0.80:
		return

	var extra_count: int = 2 if (species_id in ["kelinci", "ayam"] and randf() < 0.65) else 1
	var herd_cfg: Dictionary = SPECIES_CONFIG.get(species_id, {})
	if bool(herd_cfg.get("mega", false)):
		extra_count = randi_range(1, int(herd_cfg.get("herd", 1)))
	var own_script: Script = get_script()
	var packed: PackedScene = load(scene_file_path) as PackedScene if scene_file_path != "" else null

	for i in range(extra_count):
		var mate: Node2D = null
		if packed:
			mate = packed.instantiate() as Node2D
		elif own_script:
			mate = CharacterBody2D.new()
			mate.set_script(own_script)
		if not mate:
			continue

		mate.set("species_id", species_id)
		mate.set_meta("spawn_rolled", true)
		mate.set_meta("is_herd_mate", true)
		mate.set_meta("size_var", randf_range(0.86, 1.12))
		mate.set_meta("tint_var", randi() % VARIANT_TINTS.size())

		var ang: float = randf() * TAU
		var dist_offset: float = randf_range(18.0, 44.0)
		mate.position = position + Vector2(cos(ang), sin(ang)) * dist_offset
		parent.call_deferred("add_child", mate)

## Per-physics-frame AI: hurt flash, then predators chase/bite their target, calm giants wander, prey flees the player, pens hold livestock; then movement, flip and walk animation.
func _physics_process(delta: float) -> void:
	if _is_dying:
		return

	if _attack_cooldown > 0.0:
		_attack_cooldown -= delta

	if _hurt_timer > 0.0:
		_hurt_timer -= delta
		sprite.modulate = Color(1.0, 0.35, 0.35, 1.0)
		if _hurt_timer <= 0.0:
			var tint_idx: int = int(get_meta("tint_var", 0))
			sprite.modulate = VARIANT_TINTS[tint_idx % VARIANT_TINTS.size()]

	if not is_instance_valid(_cached_player):
		_cached_player = get_tree().get_first_node_in_group("player") as Node2D

	# Ambient cries are played elsewhere: AudioManager picks one nearby animal at a time (AudioManager.FAUNA_AMBIENT_INTERVAL). This script only plays event cries: alert, bite, hurt.

	# Velocity decided by this frame's AI branch.
	var desired_vel := Vector2.ZERO
	var show_alert: bool = false

	if is_hostile:
		# Story-010: target = nearest living player/villager in aggro range; a wounded villager only when nothing living is in range.
		var target: Node2D = _choose_hostile_target(delta)
		if target != null:
			var to_target: Vector2 = target.global_position - global_position
			show_alert = true
			if not _was_aggro:
				_was_aggro = true
				_play_alert_cry(0.95, 1.05, 2.0)
			if to_target.length() > attack_range:
				desired_vel = to_target.normalized() * chase_speed
			elif _attack_cooldown <= 0.0:
				_attack_cooldown = 1.25
				_perform_bite_attack(target)
		else:
			if _should_reset_aggro():
				_was_aggro = false
				if str(SPECIES_CONFIG.get(species_id, {}).get("temper", "")) == "defend":
					_calm_down()
			desired_vel = _process_wander(delta)
	# Harmless animal that is still calm (giants ignore people until hurt), else prey that runs away from the player.
	elif _is_calm_giant():
		desired_vel = _process_wander(delta)   # a calm giant ignores people until hurt
	elif is_instance_valid(_cached_player) and not GameManager.is_dead:
		var to_player: Vector2 = _cached_player.global_position - global_position
		var dist: float = to_player.length()
		if dist <= aggro_range:
			if not _was_aggro:
				_was_aggro = true
				_play_alert_cry(1.06, 1.20, 0.0)
			desired_vel = (-to_player.normalized()) * chase_speed
		else:
			if dist > aggro_range * 1.4:
				_was_aggro = false
			desired_vel = _process_wander(delta)
	else:
		desired_vel = _process_wander(delta)

	if alert_lbl:
		alert_lbl.visible = show_alert

	# Livestock: the fence holds them, past the pen's edge they turn back in.
	if has_meta("pen_center"):
		var to_c: Vector2 = (get_meta("pen_center") as Vector2) - global_position
		if to_c.length() > float(get_meta("pen_radius", 20.0)):
			desired_vel = to_c.normalized() * move_speed
			_wander_dir = Vector2.ZERO
	# Apply AI velocity plus decaying knockback.
	velocity = desired_vel + _knockback_vel
	_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, 320.0 * delta)
	move_and_slide()

	# Face the direction of travel and walk-cycle between two frames.
	if absf(velocity.x) > 3.0:
		sprite.flip_h = (velocity.x < 0.0)
	if absf(velocity.x) > 3.0:
		sprite.flip_h = (velocity.x < 0.0)
		_refresh_wounds()
	if velocity.length() > 5.0:
		_anim_timer += delta
		var interval: float = 0.14 if velocity.length() > 65.0 else 0.24
		if _anim_timer >= interval:
			_anim_timer = 0.0
			_anim_frame = 1 - _anim_frame
			sprite.texture = PixelArtFactory.get_sprite("fauna_%s_%d" % [species_id, _anim_frame + 1])
		if absf(velocity.x) > 3.0:
			sprite.flip_h = (velocity.x < 0.0)
			_refresh_wounds()
	elif _anim_frame != 0:
		_anim_frame = 0
		sprite.texture = PixelArtFactory.get_sprite("fauna_%s_1" % species_id)
		if absf(velocity.x) > 3.0:
			sprite.flip_h = (velocity.x < 0.0)
			_refresh_wounds()

## True while the beast is not dying; villagers use it to drop dead targets (story-010).
func is_alive() -> bool:
	return not _is_dying

## Picks this frame's target for a hostile beast. The villager candidate is refreshed on a
## timer (TARGET_SEARCH_INTERVAL, random phase); the player check stays a cheap per-frame
## distance test. Nearest living target wins; a wounded villager is chosen only when no
## living target is in range.
func _choose_hostile_target(delta: float) -> Node2D:
	_target_timer -= delta
	if _target_timer <= 0.0:
		_target_timer = TARGET_SEARCH_INTERVAL * randf_range(1.0 - TARGET_SEARCH_JITTER, 1.0 + TARGET_SEARCH_JITTER)
		_villager_target = _find_villager_target()

	var best: Node2D = null
	var best_dist: float = INF
	if is_instance_valid(_cached_player) and not GameManager.is_dead:
		var pd: float = global_position.distance_to(_cached_player.global_position)
		if pd <= aggro_range:
			best = _cached_player
			best_dist = pd

	if is_instance_valid(_villager_target) and not _villager_target.is_queued_for_deletion() \
			and _villager_target.call("can_be_targeted") == true:
		var vd: float = global_position.distance_to(_villager_target.global_position)
		if vd <= aggro_range:
			if _villager_target.get("is_wounded") == true:
				# a defending giant leaves the fallen alone; predators do not
				if best == null and str(SPECIES_CONFIG.get(species_id, {}).get("temper", "")) != "defend":
					best = _villager_target
			elif vd < best_dist:
				best = _villager_target
	return best

## Scans group "npc" (called only from the timer): nearest healthy villager in aggro range,
## otherwise nearest wounded one, otherwise null.
func _find_villager_target() -> Node2D:
	var best_healthy: Node2D = null
	var best_healthy_dist: float = INF
	var best_wounded: Node2D = null
	var best_wounded_dist: float = INF
	for npc in get_tree().get_nodes_in_group("npc"):
		if not is_instance_valid(npc) or not (npc is Node2D) or npc.is_queued_for_deletion():
			continue
		if not npc.has_method("can_be_targeted") or npc.call("can_be_targeted") != true:
			continue
		var d: float = global_position.distance_to((npc as Node2D).global_position)
		if d > aggro_range:
			continue
		if npc.get("is_wounded") == true:
			if d < best_wounded_dist:
				best_wounded_dist = d
				best_wounded = npc as Node2D
		elif d < best_healthy_dist:
			best_healthy_dist = d
			best_healthy = npc as Node2D
	return best_healthy if best_healthy != null else best_wounded

## True when neither the player nor the cached villager target is within the aggro memory range.
func _should_reset_aggro() -> bool:
	var reset_range: float = aggro_range * AGGRO_RESET_FACTOR
	if is_instance_valid(_cached_player) and not GameManager.is_dead \
			and global_position.distance_to(_cached_player.global_position) <= reset_range:
		return false
	if is_instance_valid(_villager_target) \
			and global_position.distance_to(_villager_target.global_position) <= reset_range:
		return false
	return true

## The cry an animal gives when it notices someone, at most once per ALERT_CRY_GAP_MS.
func _play_alert_cry(pitch_min: float, pitch_max: float, extra_db: float) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_alert_ms < ALERT_CRY_GAP_MS:
		return
	_last_alert_ms = now
	_play_fauna_sfx(pitch_min, pitch_max, extra_db)

## Plays this animal's cry where it stands; AudioManager fades it with distance to the player.
func _play_fauna_sfx(pitch_min: float = 0.92, pitch_max: float = 1.10, extra_db: float = 0.0) -> void:
	var am := get_tree().get_first_node_in_group("audio_manager")
	if am:
		var cfg: Dictionary = SPECIES_CONFIG.get(species_id, {})
		var cry: String = str(cfg.get("cry", "fauna_" + species_id))
		var pm: float = float(cfg.get("cry_pitch", 1.0))
		am.play_sfx_at(cry, global_position, randf_range(pitch_min, pitch_max) * pm, AudioManager.FAUNA_DB + extra_db)


## True for a "defend" giant (mammoth, woolly rhino) that has not been provoked yet.
func _is_calm_giant() -> bool:
	return not is_hostile and str(SPECIES_CONFIG.get(species_id, {}).get("temper", "")) == "defend"


## A provoked giant turns on whoever is near, and so does its herd close by.
func _enrage(call_herd: bool = true) -> void:
	if is_hostile or _is_dying:
		return
	is_hostile = true
	aggro_range = 260.0
	add_to_group("fauna_hostile")
	if hp_fill:
		hp_fill.color = Color("#ef4444")
	_play_alert_cry(0.9, 1.0, 3.0)
	if call_herd:
		for other in get_tree().get_nodes_in_group("megafauna"):
			if other != self and is_instance_valid(other) and other.get("species_id") == species_id \
					and (other as Node2D).global_position.distance_to(global_position) < 320.0:
				other.call("_enrage", false)


## A defending giant with no one standing against it any more settles back to grazing.
func _calm_down() -> void:
	is_hostile = false
	aggro_range = float(SPECIES_CONFIG[species_id]["aggro"])
	remove_from_group("fauna_hostile")
	if hp_fill:
		hp_fill.color = Color("#4ade80")


## The player struck this beast: their followers (and settled villagers) close by join in.
func _call_the_hunt() -> void:
	for f in GameManager.followers():
		if f.global_position.distance_to(global_position) < HUNT_CALL_RADIUS and f.has_method("join_hunt"):
			f.call("join_hunt", self)

## Wander AI: alternates between walking in a random direction for 1.2-2.8 s and standing still for 1.5-3.5 s. Returns the desired velocity.
func _process_wander(delta: float) -> Vector2:
	_ai_timer -= delta
	if _ai_timer <= 0.0:
		if _wander_dir == Vector2.ZERO:
			var ang: float = randf() * TAU
			_wander_dir = Vector2(cos(ang), sin(ang))
			_ai_timer = randf_range(1.2, 2.8)
		else:
			_wander_dir = Vector2.ZERO
			_ai_timer = randf_range(1.5, 3.5)
	return _wander_dir * move_speed

## Predator bite: plays the cry, lunges the sprite briefly toward [param target] and calls its take_damage(damage, attacker position) if it has one.
func _perform_bite_attack(target: Node2D) -> void:
	_play_fauna_sfx(1.02, 1.15, 2.0)
	var lunge_dir: Vector2 = (target.global_position - global_position).normalized()
	var orig_offset: Vector2 = sprite.offset
	var tw := create_tween()
	tw.tween_property(sprite, "offset", orig_offset + lunge_dir * 6.0 * PixelArtFactory.art_scale_of(sprite.texture), 0.08)
	tw.tween_property(sprite, "offset", orig_offset, 0.12)

	if target.has_method("take_damage"):
		target.take_damage(attack_damage, global_position)

## Called by Chief.gd / VillagerNPC.gd when something hits this animal. [param amount] is damage, [param attacker_pos] the global position of the attacker (knockback direction).
## Applies knockback (giants barely move), enrages calm giants, calls the hunt if the player is the attacker, plays a cry, spawns blood via BloodFX.gd, makes prey flee or predators stay aggressive, updates the health bar and kills at 0 HP.
func take_damage(amount: int, attacker_pos: Vector2) -> void:
	if _is_dying:
		return
	hp = maxi(0, hp - amount)
	_hurt_timer = 0.18
	var mega: bool = bool(SPECIES_CONFIG.get(species_id, {}).get("mega", false))
	_knockback_vel = (global_position - attacker_pos).normalized() * 145.0 * (MEGA_KNOCKBACK if mega else 1.0)
	if _is_calm_giant():
		_enrage()
	if is_instance_valid(_cached_player) and attacker_pos.distance_to(_cached_player.global_position) < 48.0:
		_call_the_hunt()
	_play_fauna_sfx(1.12, 1.28, 1.5)
	
	var hit_dir: Vector2 = (global_position - attacker_pos).normalized()
	BloodFX.splatter(get_parent(), global_position + Vector2(0, -8), hit_dir, 1.0)
	if randf() < 0.5:
		BloodFX.decal(get_parent(), global_position + hit_dir * 10.0, 0.6)
	_refresh_wounds()

	if not is_hostile and not mega:
		_wander_dir = (global_position - attacker_pos).normalized()
		_ai_timer = 3.0
	else:
		aggro_range = maxf(aggro_range, 200.0)

	if hp_bg and hp_fill:
		hp_bg.visible = true
		hp_fill.size.x = 26.0 * (float(hp) / float(max_hp))

	if hp <= 0:
		_die_and_drop_food()

## Starts death: stops collisions and UI, spawns blood and meat drops and fades the sprite out before freeing the node.
func _die_and_drop_food() -> void:
	_is_dying = true
	BloodFX.splatter(get_parent(), global_position + Vector2(0, -8), Vector2.UP, 2.2)
	BloodFX.decal(get_parent(), global_position, 1.4)
	collision_layer = 0
	collision_mask = 0
	if hp_bg:
		hp_bg.visible = false
	if alert_lbl:
		alert_lbl.visible = false

	var total_food: int = randi_range(food_drop_min, food_drop_max)
	_spawn_food_drops(total_food)

	var tw := create_tween()
	tw.tween_property(sprite, "modulate:a", 0.0, 0.30)
	tw.tween_callback(queue_free)

## Spawns 1-3 MeatDrop pickups sharing [param total_food] meat, thrown around the corpse; the first also carries hide and bones. Falls back to adding meat straight to the stock if the drop script is unavailable.
func _spawn_food_drops(total_food: int) -> void:
	if total_food <= 0:
		return

	var root_scene: Node = get_tree().current_scene
	if not root_scene:
		# -> GameManager.gd: no scene or script to spawn into, so the meat goes straight to the stock.
		GameManager.add_resource("makanan", total_food)
		return

	# Load MeatDrop.gd at runtime and attach it to a fresh Area2D.
	var meat_path: String = "res://scenes/world/MeatDrop.gd"
	if not ResourceLoader.exists(meat_path):
		GameManager.add_resource("makanan", total_food)
		return

	var meat_script := load(meat_path) as GDScript
	if not meat_script:
		GameManager.add_resource("makanan", total_food)
		return

	# Split the meat evenly over up to 3 drops; the remainder goes to the first ones.
	var drop_count: int = clampi(total_food, 1, 3)
	var base_val: int = total_food / drop_count
	var remainder: int = total_food % drop_count
	var death_pos: Vector2 = global_position

	for i in range(drop_count):
		var val: int = base_val + (1 if i < remainder else 0)
		var angle: float = (TAU / float(drop_count)) * float(i) + randf_range(-0.35, 0.35)
		var spread := Vector2(cos(angle), sin(angle)) * randf_range(14.0, 24.0)

		var drop := Area2D.new()
		drop.set_script(meat_script)
		drop.position = death_pos
		root_scene.add_child(drop)
		drop.setup(death_pos, val, spread)
		if i == 0:
			# The first cut also carries the hide and bones (rules.json inventory).
			var inv: Dictionary = GameManager.inventory_rules()
			drop.set("extra", {"kulit": int(floor(float(total_food) * float(inv["kulit_per_food"]))),
				"tulang": int(floor(float(total_food) * float(inv["tulang_per_food"])))})
