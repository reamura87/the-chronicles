extends CharacterBody2D

## Warga / NPC desa (rumah sendiri dan desa tetangga).
## Story-010 (design/game-brief.md, Features item 8): HP, luka, gugur, dan melawan hewan buas.

## Story-010 tunables (this project has no data/config.json).
const MAX_HP: int = 40
const ATTACK_DAMAGE: int = 8
const ATTACK_COOLDOWN: float = 1.1
const SIGHT_RADIUS: float = 150.0
const LEASH_DISTANCE: float = 260.0
const WOUND_DEATH_TIME: float = 45.0
const SEARCH_INTERVAL: float = 0.5
const SEARCH_JITTER: float = 0.2
const FIGHT_SPEED: float = 70.0
const MELEE_RANGE: float = 30.0
## A chased beast is dropped when farther than SIGHT_RADIUS * this factor.
const LOSE_TARGET_FACTOR: float = 1.6
const HURT_FLASH_TIME: float = 0.18
const DEATH_FADE_TIME: float = 0.35

## Wounded look: sprite lying down (rotated), darkened tint, lowered labels.
const WOUNDED_ROTATION_DEG: float = 80.0
const WOUNDED_SPRITE_POS: Vector2 = Vector2(0, -8)
const HEALTHY_SPRITE_OFFSET: Vector2 = Vector2(0, -27)
const WOUNDED_TINT: Color = Color(0.55, 0.5, 0.5, 1.0)
const HURT_TINT: Color = Color(1.0, 0.35, 0.35, 1.0)
const NAME_Y_HEALTHY: float = -68.0
const NAME_Y_WOUNDED: float = -42.0
const BAR_Y_HEALTHY: float = -50.0
const BAR_Y_WOUNDED: float = -22.0
const BAR_WIDTH: float = 28.0
const BAR_HEIGHT: float = 4.0
const HP_BAR_COLOR: Color = Color("#ef4444")
const WOUND_BAR_COLOR: Color = Color("#f59e0b")
const DAMAGE_TEXT_COLOR: Color = Color("#f87171")
const WOUND_TEXT_COLOR: Color = Color("#fb923c")
const DEATH_TEXT_COLOR: Color = Color("#fca5a5")
const WOUNDED_NAME_COLOR: Color = Color("#f87171")
## Story 011: healing. Food a heal costs (from the player's stock for the player and for
## villagers of the player's village; neighbour villagers heal from their own stores), HP it
## restores, how far a healthy villager looks for someone to heal, how close it must stand,
## how long the care takes, and how close the player must stand.
const HEAL_FOOD_COST: int = 3
const HEAL_HP: int = 20
const HEAL_SEEK_RADIUS: float = 220.0
const HEAL_REACH: float = 24.0
const HEAL_TIME: float = 3.0
const HEAL_PLAYER_REACH: float = 66.0
const HEAL_WALK_SPEED: float = 60.0
const HEAL_TEXT_COLOR: Color = Color("#86efac")
const GRIEF_NAME_COLOR: Color = Color("#a5b4fc")
const STRIKE_NAME_COLOR: Color = Color("#94a3b8")

var npc_id: String = ""
var npc_name: String = "Raka"
var gender: String = "laki" # "laki" atau "perempuan"
var trait_name: String = "Pekerja Keras"
var relationship: int = 15  # 0 - 100
var is_recruited: bool = false
var origin_type: String = "debug_house"
var home_anchor_pos: Vector2 = Vector2.ZERO
var appearance: Dictionary = {}
## Who this person is beyond the basics, shown in the NPC card (scenes/ui/NpcInfoCard.gd):
## character_id (WorldPopulation), culture and religion (definition ids), village_id,
## village_name, is_village_chief. Saved with the villager.
var info: Dictionary = {}
const INFO_KEYS: Array[String] = ["character_id", "culture", "religion", "village_id", "village_name", "is_village_chief"]

var sprite: Sprite2D
var name_lbl: Label
var interact_lbl: Label

var arah_hadap: String = "bawah"
var fase_langkah: int = 0
var sedang_aksi: bool = false
var _anim_timer: float = 0.0
var _ai_timer: float = 0.0
var _wander_dir: Vector2 = Vector2.ZERO
var _work_timer: float = 18.0
var _chat_cooldown: float = 0.0
var _last_tex_key: String = ""
var _is_player_near: bool = false

## Story-010 state. hp 0 + is_wounded = lying wounded; _is_dead = already removed from play.
var hp: int = MAX_HP
var is_wounded: bool = false
var wound_time_left: float = 0.0
var hp_bg: ColorRect
var hp_fill: ColorRect
var _is_dead: bool = false
var _fight_target: Node2D = null
var _search_timer: float = 0.0
var _attack_cd: float = 0.0
var _hurt_timer: float = 0.0
## Story 011: morale (see VillagerBonds), whom this villager grieves, and healing state.
var morale: float = VillagerBonds.BASE_MORALE
var grieving_for: String = ""
var _heal_patient: Node2D = null
var _heal_progress: float = 0.0
var _healer_claim: Node = null
var _cause_of_harm: String = ""

static var _npc_tex_cache: Dictionary = {}

func setup_from_profile(profile: Dictionary, spawn_pos: Vector2) -> void:
	npc_id = str(profile.get("npc_id", "npc_%d" % randi()))
	npc_name = str(profile.get("npc_name", "Warga"))
	gender = str(profile.get("gender", "laki"))
	trait_name = str(profile.get("trait_name", "Pekerja Keras"))
	relationship = clampi(int(profile.get("relationship", 15)), 0, 100)
	is_recruited = bool(profile.get("is_recruited", false))
	origin_type = str(profile.get("origin_type", "debug_house"))
	appearance = profile.get("appearance", { "gender": gender }).duplicate(true)
	appearance["gender"] = gender
	home_anchor_pos = profile.get("home_anchor_pos", spawn_pos)
	info = {}
	for k in INFO_KEYS:
		if profile.has(k):
			info[k] = profile[k]
	global_position = spawn_pos
	# Profiles saved before story-010 lack these keys -> healthy villager at full HP.
	is_wounded = bool(profile.get("is_wounded", false))
	if is_wounded:
		hp = 0
		wound_time_left = clampf(float(profile.get("wound_time_left", WOUND_DEATH_TIME)), 0.0, WOUND_DEATH_TIME)
	else:
		hp = clampi(int(profile.get("hp", MAX_HP)), 1, MAX_HP)
		wound_time_left = 0.0
	# Story 011 keys; older profiles start untroubled
	morale = clampf(float(profile.get("morale", VillagerBonds.BASE_MORALE)), 0.0, 100.0)
	grieving_for = str(profile.get("grieving_for", ""))
	_apply_wound_visuals()

func to_save_dict() -> Dictionary:
	return {
		"npc_id": npc_id,
		"npc_name": npc_name,
		"gender": gender,
		"trait_name": trait_name,
		"relationship": relationship,
		"is_recruited": is_recruited,
		"origin_type": origin_type,
		"home_anchor_pos": home_anchor_pos,
		"pos": global_position,
		"appearance": appearance.duplicate(true),
		"hp": hp,
		"is_wounded": is_wounded,
		"wound_time_left": wound_time_left,
		"morale": morale,
		"grieving_for": grieving_for
	}.merged(info)

func _ready() -> void:
	add_to_group("npc")
	y_sort_enabled = true
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 4
	collision_mask = 1
	input_pickable = true

	if home_anchor_pos == Vector2.ZERO:
		home_anchor_pos = global_position

	for sig_name in ["era_upgraded", "era_changed"]:
		if GameManager.has_signal(sig_name):
			GameManager.connect(sig_name, _on_era_changed)

	sprite = Sprite2D.new()
	sprite.name = "Sprite2D"
	# Drawn at PixelArtFactory.SKALA_DUNIA texels per world pixel: scale down, offset in texels.
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE / float(PixelArtFactory.SKALA_DUNIA)
	sprite.offset = Vector2(0, -27) * float(PixelArtFactory.SKALA_DUNIA)
	add_child(sprite)

	var col := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	col.shape = circle
	add_child(col)

	# Area klik interaksi langsung pada NPC
	var click_area := Area2D.new()
	click_area.input_pickable = true
	var click_col := CollisionShape2D.new()
	var click_rect := RectangleShape2D.new()
	click_rect.size = Vector2(32, 54)
	click_col.shape = click_rect
	click_col.position = Vector2(0, -26)
	click_area.add_child(click_col)
	click_area.input_event.connect(_on_npc_clicked)
	add_child(click_area)

	# No name or prompt floats over the villager: the NPC card on the right of the HUD
	# shows them while the player is near (scenes/ui/NpcInfoCard.gd).

	# Bar HP kecil (muncul bila warga terluka); saat luka dipakai sebagai sisa waktu luka.
	hp_bg = ColorRect.new()
	hp_bg.size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	hp_bg.position = Vector2(-BAR_WIDTH * 0.5, BAR_Y_HEALTHY)
	hp_bg.color = Color(0.1, 0.1, 0.1, 0.85)
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bg.visible = false
	# This node y-sorts its children; at BAR_Y_HEALTHY the bar sorts before the sprite and
	# hides behind the villager's head. Draw it above the sprite.
	hp_bg.z_index = 1
	add_child(hp_bg)
	hp_fill = ColorRect.new()
	hp_fill.size = Vector2(BAR_WIDTH - 2.0, BAR_HEIGHT - 2.0)
	hp_fill.position = Vector2(1, 1)
	hp_fill.color = HP_BAR_COLOR
	hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bg.add_child(hp_fill)

	_refresh_nameplate()
	_update_visual()
	_apply_wound_visuals()
	_ai_timer = randf_range(0.8, 2.4)
	_search_timer = randf_range(0.0, SEARCH_INTERVAL)

func _on_era_changed(_arg1 = null) -> void:
	_last_tex_key = ""
	_update_visual()
	_spawn_floating_text("✨ Pakaian Zaman Baru!", Color("#fde047"))

## Whether the player stands close enough to talk ([E]).
func is_player_near() -> bool:
	return _is_player_near and not _is_dead


## What [E] does with this villager now, for the NPC card.
func interact_hint() -> String:
	return "[E] Rawat (%d Makanan)" % HEAL_FOOD_COST if is_wounded else "[E] Bicara"


## The villager's state in a few words for the NPC card: "Terluka", "Mogok", "Berduka",
## "Warga" (recruited); "" when none applies.
func status_text() -> String:
	if is_wounded:
		return "Terluka"
	if is_on_strike():
		return "Mogok"
	if is_grieving():
		return "Berduka"
	if is_recruited:
		return "Warga desamu"
	return ""


func _refresh_nameplate() -> void:
	if not name_lbl:
		return
	var g_icon: String = "♀" if gender == "perempuan" else "♂"
	if is_wounded:
		name_lbl.text = "%s %s (Terluka)" % [g_icon, npc_name]
		name_lbl.add_theme_color_override("font_color", WOUNDED_NAME_COLOR)
	elif is_on_strike():
		name_lbl.text = "%s %s (Mogok)" % [g_icon, npc_name]
		name_lbl.add_theme_color_override("font_color", STRIKE_NAME_COLOR)
	elif is_grieving():
		name_lbl.text = "%s %s (Berduka)" % [g_icon, npc_name]
		name_lbl.add_theme_color_override("font_color", GRIEF_NAME_COLOR)
	elif is_recruited:
		name_lbl.text = "%s %s (Warga)" % [g_icon, npc_name]
		name_lbl.add_theme_color_override("font_color", Color("#86efac"))
	else:
		name_lbl.text = "%s %s [Rel:%d]" % [g_icon, npc_name, relationship]
		name_lbl.add_theme_color_override("font_color", Color("#fef3c7"))

func _on_npc_clicked(_vp: Node, event: InputEvent, _shape: int) -> void:
	if GameManager.is_building_mode or GameManager.is_dead or _is_dead:
		return
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if is_wounded:
			if is_instance_valid(player) and global_position.distance_to(player.global_position) <= HEAL_PLAYER_REACH:
				heal_by_player()
			return
		if is_instance_valid(player) and global_position.distance_to(player.global_position) <= 95.0:
			_face_towards(player.global_position)
			GameManager.npc_interaction_requested.emit(self)

func _unhandled_input(event: InputEvent) -> void:
	if not _is_player_near or GameManager.is_building_mode or GameManager.is_dead or _is_dead:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if is_instance_valid(player):
			var nearest_npc: Node2D = self
			var best_dist: float = global_position.distance_to(player.global_position)
			# The nearest villager answers [E]: a wounded one is cared for, a healthy one talks
			for other in get_tree().get_nodes_in_group("npc"):
				if is_instance_valid(other) and other is Node2D and other.get("_is_player_near") == true:
					var d: float = other.global_position.distance_to(player.global_position)
					if d < best_dist:
						best_dist = d
						nearest_npc = other
			if nearest_npc == self:
				if is_wounded:
					heal_by_player()
				else:
					_face_towards(player.global_position)
					GameManager.npc_interaction_requested.emit(self)
				get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if _is_dead:
		return
	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _hurt_timer > 0.0:
		_hurt_timer -= delta
		if _hurt_timer <= 0.0 and sprite:
			sprite.modulate = WOUNDED_TINT if is_wounded else Color.WHITE
	if is_wounded:
		_process_wounded(delta)
		return

	if _chat_cooldown > 0.0:
		_chat_cooldown -= delta

	var player := get_tree().get_first_node_in_group("player") as Node2D
	var separation_vel := Vector2.ZERO

	if is_instance_valid(player) and not GameManager.is_dead:
		var to_player: Vector2 = player.global_position - global_position
		var dist: float = to_player.length()
		var was_near: bool = _is_player_near
		_is_player_near = (dist <= 66.0)
		if _is_player_near and not was_near:
			_request_portrait_prebuild()
		if interact_lbl:
			interact_lbl.visible = _is_player_near
		if _is_player_near:
			_face_towards(player.global_position)
		if dist < 26.0 and dist > 0.1:
			separation_vel = (-to_player.normalized()) * 65.0
	else:
		_is_player_near = false
		if interact_lbl:
			interact_lbl.visible = false

	_update_fight_target(delta)
	if is_instance_valid(_fight_target):
		_release_patient()
		velocity = _process_fight() + separation_vel
	elif _update_healing(delta):
		velocity = _heal_velocity() + separation_vel
	elif _is_player_near or sedang_aksi:
		velocity = separation_vel
	else:
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			if _wander_dir == Vector2.ZERO:
				var offset_from_home: Vector2 = home_anchor_pos - global_position
				if offset_from_home.length() > 95.0:
					_wander_dir = offset_from_home.normalized()
				else:
					var ang: float = randf() * TAU
					_wander_dir = Vector2(cos(ang), sin(ang))
				_ai_timer = randf_range(1.2, 2.4)
			else:
				_wander_dir = Vector2.ZERO
				_ai_timer = randf_range(1.8, 3.8)
		velocity = _wander_dir * 36.0 + separation_vel

	move_and_slide()

	if velocity.length() > 4.0:
		_update_direction_from_vec(velocity)
		_anim_timer += delta
		if _anim_timer >= 0.20:
			_anim_timer = 0.0
			fase_langkah = (fase_langkah % 4) + 1
	else:
		fase_langkah = 0

	_update_visual()

	if is_recruited and GameManager.is_in_world and not is_on_strike() and not is_healing():
		_work_timer -= delta
		if _work_timer <= 0.0:
			_work_timer = randf_range(22.0, 32.0)
			_perform_village_contribution()

## True while this villager is chasing or fighting a beast (VillagerWorker pauses meanwhile).
## Story 012: ask the portrait generator to pre-build this villager's dialogue portrait
## (deferred, queued one per frame) so opening the conversation does not stall.
func _request_portrait_prebuild() -> void:
	var gen: Node = get_node_or_null("/root/NPCPortraitGenerator")
	if gen != null and gen.has_method("request_prebuild"):
		gen.call_deferred("request_prebuild", self)

func is_fighting() -> bool:
	return is_instance_valid(_fight_target)

## False once the villager has died; beasts use it to skip dying targets.
func can_be_targeted() -> bool:
	return not _is_dead

## Damages the villager (same signature as Fauna's bite call). HP 0 -> wounded; any hit
## while wounded -> dies. Also ends a conversation with this villager.
func take_damage(amount: int, source_pos: Vector2) -> void:
	if _is_dead or amount <= 0:
		return
	GameManager.conversation_interrupted.emit(self)
	var hit_dir: Vector2 = (global_position - source_pos).normalized()
	BloodFX.splatter(get_parent(), global_position + Vector2(0, -8), hit_dir, 1.0)
	if is_wounded:
		_cause_of_harm = "binatang"
		_die()
		return
	hp = maxi(0, hp - amount)
	_spawn_floating_text("-%d" % amount, DAMAGE_TEXT_COLOR)
	_hurt_timer = HURT_FLASH_TIME
	if sprite:
		sprite.modulate = HURT_TINT
	if hp <= 0:
		_become_wounded()
	else:
		_update_hp_bar()

func _become_wounded() -> void:
	is_wounded = true
	hp = 0
	wound_time_left = WOUND_DEATH_TIME
	_fight_target = null
	_wander_dir = Vector2.ZERO
	velocity = Vector2.ZERO
	_hurt_timer = 0.0
	_apply_wound_visuals()
	_spawn_floating_text("Terluka!", WOUND_TEXT_COLOR)

func _process_wounded(delta: float) -> void:
	velocity = Vector2.ZERO
	var player := get_tree().get_first_node_in_group("player") as Node2D
	_is_player_near = is_instance_valid(player) and not GameManager.is_dead and global_position.distance_to(player.global_position) <= HEAL_PLAYER_REACH
	if interact_lbl:
		interact_lbl.visible = _is_player_near
		interact_lbl.text = "[E] Rawat (%d Makanan)" % HEAL_FOOD_COST
	wound_time_left -= delta
	if wound_time_left <= 0.0:
		_cause_of_harm = "luka"
		_die()
		return
	_update_hp_bar()

## Removes the villager: leaves group "npc", is dropped from GameManager.villagers_data (so the
## save fallback cannot revive it), population signal fires, "gugur" text shows.
func _die() -> void:
	if _is_dead:
		return
	_is_dead = true
	_fight_target = null
	_release_patient()
	remove_from_group("npc")
	# Story 011: the others grieve, remember the death for the village talk, drop its bonds
	GameManager.report_villager_death(to_save_dict(), _cause_of_harm if _cause_of_harm != "" else "luka")
	if npc_id != "":
		for i in range(GameManager.villagers_data.size() - 1, -1, -1):
			if str(GameManager.villagers_data[i].get("npc_id", "")) == npc_id:
				GameManager.villagers_data.remove_at(i)
	GameManager.conversation_interrupted.emit(self)
	GameManager.villagers_changed.emit()
	BloodFX.splatter(get_parent(), global_position + Vector2(0, -8), Vector2.UP, 2.2)
	_spawn_floating_text("%s gugur" % npc_name, DEATH_TEXT_COLOR)
	collision_layer = 0
	collision_mask = 0
	velocity = Vector2.ZERO
	if hp_bg:
		hp_bg.visible = false
	if name_lbl:
		name_lbl.visible = false
	if interact_lbl:
		interact_lbl.visible = false
	if sprite:
		var tw := create_tween()
		tw.tween_property(sprite, "modulate:a", 0.0, DEATH_FADE_TIME)
		tw.tween_callback(queue_free)
	else:
		queue_free()

## Applies the wounded look (lying sprite, dark tint, lowered labels) or restores the healthy
## look. Safe to call before _ready (no-op until the sprite exists).
func _apply_wound_visuals() -> void:
	if sprite == null:
		return
	if is_wounded:
		sprite.offset = Vector2.ZERO
		sprite.position = WOUNDED_SPRITE_POS
		sprite.rotation_degrees = WOUNDED_ROTATION_DEG
		sprite.modulate = WOUNDED_TINT
		sprite.flip_h = false
		arah_hadap = "bawah"
		fase_langkah = 0
		sedang_aksi = false
		_is_player_near = false
		_fight_target = null
	else:
		sprite.offset = HEALTHY_SPRITE_OFFSET * float(PixelArtFactory.SKALA_DUNIA)
		sprite.position = Vector2.ZERO
		sprite.rotation_degrees = 0.0
		sprite.modulate = Color.WHITE
	_last_tex_key = ""
	_refresh_nameplate()
	_update_hp_bar()
	_update_visual()

## Small HP bar: shown for damaged villagers; while wounded it shows the remaining wound time.
func _update_hp_bar() -> void:
	if hp_bg == null or hp_fill == null:
		return
	var inner_w: float = BAR_WIDTH - 2.0
	if is_wounded:
		hp_bg.visible = true
		hp_bg.position.y = BAR_Y_WOUNDED
		hp_fill.color = WOUND_BAR_COLOR
		hp_fill.size.x = inner_w * clampf(wound_time_left / WOUND_DEATH_TIME, 0.0, 1.0)
	else:
		hp_bg.visible = hp < MAX_HP
		hp_bg.position.y = BAR_Y_HEALTHY
		hp_fill.color = HP_BAR_COLOR
		hp_fill.size.x = inner_w * clampf(float(hp) / float(MAX_HP), 0.0, 1.0)

## Timer-driven beast search (random phase): never scans the group every frame. Drops the
## target when it is dying, too far, or the villager is beyond the leash from home.
func _update_fight_target(delta: float) -> void:
	_search_timer -= delta
	if _fight_target != null:
		if not _is_valid_beast(_fight_target) \
				or global_position.distance_to(home_anchor_pos) > LEASH_DISTANCE \
				or global_position.distance_to(_fight_target.global_position) > SIGHT_RADIUS * LOSE_TARGET_FACTOR:
			_fight_target = null
	if _search_timer <= 0.0:
		_search_timer = SEARCH_INTERVAL * randf_range(1.0 - SEARCH_JITTER, 1.0 + SEARCH_JITTER)
		var found: Node2D = _find_nearest_beast()
		if found != null:
			_fight_target = found

func _is_valid_beast(beast: Variant) -> bool:
	# Variant param: a freed beast must not be coerced into a typed argument.
	return is_instance_valid(beast) and not beast.is_queued_for_deletion() \
			and beast.has_method("is_alive") and beast.call("is_alive") == true

## Nearest living hostile beast within SIGHT_RADIUS of the villager and within the leash of home.
func _find_nearest_beast() -> Node2D:
	if global_position.distance_to(home_anchor_pos) > LEASH_DISTANCE:
		return null
	var best: Node2D = null
	var best_dist: float = SIGHT_RADIUS
	for node in get_tree().get_nodes_in_group("fauna_hostile"):
		if not (node is Node2D) or not _is_valid_beast(node):
			continue
		var beast := node as Node2D
		if beast.global_position.distance_to(home_anchor_pos) > LEASH_DISTANCE:
			continue
		var d: float = global_position.distance_to(beast.global_position)
		if d <= best_dist:
			best_dist = d
			best = beast
	return best

## Moves toward the target beast and strikes it on cooldown; returns the fight velocity.
func _process_fight() -> Vector2:
	var to_beast: Vector2 = _fight_target.global_position - global_position
	_update_direction_from_vec(to_beast)
	if to_beast.length() > MELEE_RANGE:
		return to_beast.normalized() * FIGHT_SPEED
	if _attack_cd <= 0.0:
		_attack_cd = ATTACK_COOLDOWN
		_fight_target.call("take_damage", ATTACK_DAMAGE, global_position)
	return Vector2.ZERO

# ==============================================================================
# STORY 011: HEALING, MORALE, GRIEF, STRIKE
# ==============================================================================
## True while the villager works on healing someone (walking over or tending).
func is_healing() -> bool:
	return is_instance_valid(_heal_patient)

## Grieving: morale is below VillagerBonds.GRIEF_MORALE after a death.
func is_grieving() -> bool:
	return grieving_for != "" and morale < VillagerBonds.GRIEF_MORALE

## On strike: morale is below VillagerBonds.STRIKE_MORALE; works on neither job path.
func is_on_strike() -> bool:
	return morale < VillagerBonds.STRIKE_MORALE

## A villager this one was bonded to died: morale drops by the bond's strength.
func grieve(dead_name: String, bond: int) -> void:
	if _is_dead:
		return
	grieving_for = dead_name
	morale = maxf(0.0, morale - float(bond) * VillagerBonds.MORALE_DROP_PER_BOND)
	_spawn_floating_text("Berduka atas %s" % dead_name, GRIEF_NAME_COLOR)
	_refresh_nameplate()

## Once per game day: morale recovers toward its base; grief ends once morale is back up.
func recover_morale_day() -> void:
	var was_strike: bool = is_on_strike()
	var was_grief: bool = is_grieving()
	morale = minf(VillagerBonds.BASE_MORALE, morale + VillagerBonds.MORALE_RECOVERY_PER_DAY)
	if grieving_for != "" and morale >= VillagerBonds.GRIEF_MORALE:
		grieving_for = ""
	if was_strike != is_on_strike() or was_grief != is_grieving():
		_refresh_nameplate()

## The player tends this wounded villager: costs food, ends the wound, restores HP.
func heal_by_player() -> bool:
	if not is_wounded or _is_dead:
		return false
	if not GameManager.spend_resource("makanan", HEAL_FOOD_COST):
		_spawn_floating_text("Butuh %d Makanan" % HEAL_FOOD_COST, WOUND_TEXT_COLOR)
		return false
	_recover(HEAL_HP)
	return true

## Brought back from wounded with [param amount] HP.
func _recover(amount: int) -> void:
	is_wounded = false
	wound_time_left = 0.0
	hp = clampi(amount, 1, MAX_HP)
	_healer_claim = null
	_apply_wound_visuals()
	_spawn_floating_text("Dirawat +%d HP" % amount, HEAL_TEXT_COLOR)

## True when this villager belongs to the player's village (pays from the player's food)
## and the player cannot afford a heal.
func _cannot_afford_heal() -> bool:
	return is_recruited and GameManager.get_resource("makanan") < HEAL_FOOD_COST

## Healer AI, on the beast-search timer phase: pick the nearest wounded villager of the same
## village nobody else is tending, walk over, tend for HEAL_TIME, then heal. Returns true
## while busy healing.
func _update_healing(delta: float) -> bool:
	if not is_instance_valid(_heal_patient):
		_heal_patient = null
		if _search_timer > SEARCH_INTERVAL - delta and not _cannot_afford_heal():
			_heal_patient = _find_patient()
			if _heal_patient != null:
				_heal_patient.set("_healer_claim", self)
				_heal_progress = 0.0
		if _heal_patient == null:
			return false
	if _heal_patient.get("is_wounded") != true or _heal_patient.get("_is_dead") == true:
		_release_patient()
		return false
	if global_position.distance_to(_heal_patient.global_position) <= HEAL_REACH:
		_heal_progress += delta
		sedang_aksi = true
		_face_towards(_heal_patient.global_position)
		if _heal_progress >= HEAL_TIME:
			if is_recruited and not GameManager.spend_resource("makanan", HEAL_FOOD_COST):
				_release_patient()
				return false
			var patient: Node2D = _heal_patient
			_release_patient()
			patient.call("_recover", HEAL_HP)
			_spawn_floating_text("Merawat %s" % str(patient.get("npc_name")), HEAL_TEXT_COLOR)
			return false
	return true

func _heal_velocity() -> Vector2:
	if not is_instance_valid(_heal_patient):
		return Vector2.ZERO
	var to_p: Vector2 = _heal_patient.global_position - global_position
	if to_p.length() <= HEAL_REACH:
		return Vector2.ZERO
	return to_p.normalized() * HEAL_WALK_SPEED

func _release_patient() -> void:
	if is_instance_valid(_heal_patient) and _heal_patient.get("_healer_claim") == self:
		_heal_patient.set("_healer_claim", null)
	_heal_patient = null
	_heal_progress = 0.0
	sedang_aksi = false

func _find_patient() -> Node2D:
	var best: Node2D = null
	var best_d: float = HEAL_SEEK_RADIUS
	for other in get_tree().get_nodes_in_group("npc"):
		if other == self or not is_instance_valid(other) or other.get("is_wounded") != true:
			continue
		var claim: Variant = other.get("_healer_claim")
		if is_instance_valid(claim) and claim != self:
			continue
		if not VillagerBonds.same_village(self, other):
			continue
		var d: float = global_position.distance_to((other as Node2D).global_position)
		if d < best_d:
			best_d = d
			best = other
	return best

func _perform_village_contribution() -> void:
	sedang_aksi = true
	_update_visual()
	var res_type: String = "makanan" if (gender == "perempuan" or trait_name == "Pemburu Ulung") else "kayu"
	GameManager.add_resource(res_type, 1)
	_spawn_floating_text("+1 %s (%s)" % [res_type.capitalize(), npc_name], Color("#86efac"))
	get_tree().create_timer(0.65).timeout.connect(func() -> void:
		if is_instance_valid(self):
			sedang_aksi = false
			_update_visual()
	)

func _face_towards(target_pos: Vector2) -> void:
	var diff: Vector2 = target_pos - global_position
	if diff.length() > 1.0:
		_update_direction_from_vec(diff)
		_update_visual()

func _update_direction_from_vec(v: Vector2) -> void:
	if absf(v.x) > absf(v.y) * 1.35:
		arah_hadap = "samping"
		sprite.flip_h = (v.x < 0.0)
	elif v.y < 0.0:
		if absf(v.x) > 12.0:
			arah_hadap = "serong_atas"
			sprite.flip_h = (v.x < 0.0)
		else:
			arah_hadap = "atas"
			sprite.flip_h = false
	else:
		if absf(v.x) > 12.0:
			arah_hadap = "serong_bawah"
			sprite.flip_h = (v.x < 0.0)
		else:
			arah_hadap = "bawah"
			sprite.flip_h = false

func _update_visual() -> void:
	var key: String = "%s_%s_%d_%s_%d_%d" % [
		gender, arah_hadap, fase_langkah, str(sedang_aksi), GameManager.current_era, appearance.hash()
	]
	if key == _last_tex_key and sprite.texture != null:
		return
	_last_tex_key = key

	if not _npc_tex_cache.has(key):
		_npc_tex_cache[key] = PixelArtFactory.gambar_npc(
			arah_hadap,
			fase_langkah,
			sedang_aksi,
			GameManager.current_era,
			appearance
		)
	sprite.texture = _npc_tex_cache[key]

func get_relationship_title() -> String:
	if relationship >= 90: return "Kepercayaan Penuh"
	if relationship >= 70: return "Sahabat Erat"
	if relationship >= 45: return "Teman Baik"
	if relationship >= 20: return "Kenalan"
	return "Orang Asing"

func get_recruit_chance_percent() -> int:
	return clampi(15 + int(round(float(relationship) * 0.85)), 15, 100)

func change_relationship(delta_rel: int) -> void:
	relationship = clampi(relationship + delta_rel, 0, 100)
	_refresh_nameplate()
	if delta_rel > 0:
		_spawn_floating_text("+%d Relationship" % delta_rel, Color("#f472b6"))

func interact_chat() -> String:
	if _chat_cooldown > 0.0:
		change_relationship(2)
		return "%s: \"Senang mengobrol lagi denganmu, Kepala Desa!\"" % npc_name

	_chat_cooldown = 5.0
	var gain: int = randi_range(9, 14)
	if trait_name == "Ramah & Ceria":
		gain += 4
	change_relationship(gain)

	var lines_female: Array[String] = [
		"%s: \"Tanah di sekitar sini subur sekali. Desa ini pasti akan berkembang pesat!\"",
		"%s: \"Terima kasih sudah menyapaku, Chief. Aku suka melihat warga saling membantu.\"",
		"%s: \"Jika kita bekerja sama mengumpulkan makanan, tak ada yang akan kelaparan.\""
	]
	var lines_male: Array[String] = [
		"%s: \"Kayu dan batu di wilayah ini sangat kokoh untuk membangun peradaban baru!\"",
		"%s: \"Aku melihat jejak binatang buas di hutan, tapi kepemimpinanmu membuatku tenang.\"",
		"%s: \"Senang bisa berbincang langsung dengan Kepala Desa!\""
	]
	var pool: Array[String] = lines_female if gender == "perempuan" else lines_male
	return pool[randi() % pool.size()] % npc_name

func interact_gift(res_key: String, cost: int = 3) -> Dictionary:
	if int(GameManager.resources.get(res_key, 0)) < cost:
		return { "ok": false, "msg": "Stok %s tidak cukup (butuh %d)." % [res_key.capitalize(), cost] }

	GameManager.resources[res_key] = int(GameManager.resources[res_key]) - cost
	GameManager.resources_changed.emit()

	var gain: int = 18 if res_key == "makanan" else 15
	change_relationship(gain)
	var item_label: String = "bekal makanan hangat" if res_key == "makanan" else "tumpukan kayu pilihan"
	return {
		"ok": true,
		"msg": "%s menerima %s dengan gembira! (+%d Relationship)" % [npc_name, item_label, gain]
	}

func attempt_recruit() -> Dictionary:
	if is_recruited:
		return { "success": true, "msg": "%s sudah menjadi bagian dari warga desamu!" % npc_name }

	var chance: int = get_recruit_chance_percent()
	var roll: int = randi_range(1, 100)
	if roll <= chance:
		is_recruited = true
		relationship = maxi(relationship, 60)
		_refresh_nameplate()
		_spawn_floating_text("🎉 Bergabung ke Desa!", Color("#facc15"))
		GameManager.villagers_changed.emit()
		return {
			"success": true,
			"msg": "Berhasil! %s resmi bergabung sebagai warga desa dan siap membantu membangun peradaban!" % npc_name
		}
	else:
		change_relationship(3)
		return {
			"success": false,
			"msg": "%s: \"Aku masih ragu untuk menetap di sini (Peluang %d%%). Mari lebih akrab dulu!\" (+3 Rel)" % [npc_name, chance]
		}

func _spawn_floating_text(txt: String, col: Color) -> void:
	var root: Node = get_tree().current_scene
	if not root:
		return
	var lbl := Label.new()
	lbl.text = txt
	lbl.global_position = global_position + Vector2(-48, -80)
	lbl.z_index = 35
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	lbl.add_theme_constant_override("outline_size", 3)
	root.add_child(lbl)

	var tw := lbl.create_tween()
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y - 22.0, 0.95)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.95)
	tw.tween_callback(lbl.queue_free)
