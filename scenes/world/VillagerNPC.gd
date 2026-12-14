extends CharacterBody2D
## One village NPC (a villager of the player's village or of a neighbouring one): wanders, works, talks, gets hurt, fights, grieves and dies.
##
## Covers Story-010 (HP, wounds, death, fighting beasts; design/game-brief.md Features item 8), Story-011 (morale, grief, strike,
## healing), Story-013 (the player can attack any villager: knockback, wound stages on sprite and portrait, retaliation, fleeing)
## and Story-014 (HP runs 100 down to -100; below 0 the villager is down and may crawl, at or below CRAWL_HP it is crippled;
## it bleeds to death unless healed; a blow on a downed body is DOWN_HIT_SCALE times as effective).
##
## Runs as: scene root script of the villager (CharacterBody2D built in code). Spawned by VillageDiplomacyManager.gd (world villages)
##   and GameManager.gd (the player's village); configured with [method setup_from_profile].
## Uses: GameManager (stock, affection, time, signals, save lists), VillagerBonds (morale, grief), PlayerAffection (liking of the
##   player, via GameManager.affection), NpcAffect and FaceExpressionModel (mood and face), VillagerWorker (child node that works),
##   NPCPortraitGenerator (portrait), BloodFX (wound visuals), PixelArtFactory (sprite), Rulesets (culture, affection rules).
## Used by: GameManager.gd, VillageDiplomacyManager.gd, NPCDialogueUI.gd, hud.gd, Chief.gd, Fauna (beasts bite via take_damage).
## Add here: anything one villager does or shows by itself (movement, combat, wounds, mood, face, drawing, recruiting).
## Not here: village-wide rules and stock (VillageDiplomacyManager.gd), bond/morale numbers (VillagerBonds.gd), liking of the
##   player (PlayerAffection.gd), the conversation UI (NPCDialogueUI.gd), the work routine (VillagerWorker.gd).

# ---- Health, combat and wound tunables (Story-010; this project has no data/config.json) ----
## Maximum HP of a healthy villager.
const MAX_HP: int = 100
## The lowest bar value: at this HP the villager dies.
const MIN_HP: int = -100
## At or below this HP the villager is crippled (limbless) instead of only crawling.
const CRAWL_HP: int = -30
## HP a villager takes off a beast per strike.
const ATTACK_DAMAGE: int = 8
## Seconds between two strikes of a fighting villager.
const ATTACK_COOLDOWN: float = 1.1
## Radius (px) in which a villager notices a hostile beast.
const SIGHT_RADIUS: float = 150.0
## Distance (px) from its leash anchor (home, or the player for a follower) beyond which it stops chasing.
const LEASH_DISTANCE: float = 260.0
## Seconds a downed villager has before the wound clock kills it (bleeding also drains HP).
const WOUND_DEATH_TIME: float = 45.0
## Chance a downed villager crawls for help instead of wailing where it lies.
const DOWN_MOVE_CHANCE: float = 0.5
## Multiplier on damage dealt to an already downed body.
const DOWN_HIT_SCALE: float = 1.5
## Crawling speed (px/s) of a downed villager.
const CRAWL_SPEED: float = 26.0
## Dragging speed (px/s) of a crippled villager.
const CRIPPLE_SPEED: float = 14.0
## Radius (px) in which a downed villager looks for a living person to crawl to.
const CRAWL_SEEK_RADIUS: float = 420.0
## Average seconds between wails of a downed villager.
const WAIL_INTERVAL: float = 4.5
## Seconds between crawling sounds.
const CRAWL_SFX_INTERVAL: float = 0.9
## Bleeding while down, HP per second (worse while still whole). The bar drains to MIN_HP.
const HP_DRAIN_PER_SEC: float = 1.1
## Seconds between searches for a beast or a patient.
const SEARCH_INTERVAL: float = 0.5
## Random spread (fraction of the interval) so villagers do not all search on the same frame.
const SEARCH_JITTER: float = 0.2
## Speed (px/s) while closing in on a beast or the player.
const FIGHT_SPEED: float = 70.0
## Distance (px) at which a strike on a beast lands.
const MELEE_RANGE: float = 30.0
## A chased beast is dropped when farther than SIGHT_RADIUS * this factor.
const LOSE_TARGET_FACTOR: float = 1.6
## Seconds the sprite flashes red after a hit.
const HURT_FLASH_TIME: float = 0.18
## Seconds the sprite fades out on death.
const DEATH_FADE_TIME: float = 0.35

## ---- Wounded look: sprite lying down (rotated), darkened tint, lowered labels. A crippled
## villager is darker still and leaves a smear behind. ----
## Sprite rotation (degrees) when lying wounded.
const WOUNDED_ROTATION_DEG: float = 80.0
## Sprite offset (px) when lying wounded.
const WOUNDED_SPRITE_POS: Vector2 = Vector2(0, -8)
## Sprite offset (texels at SKALA_DUNIA, y up) when standing.
const HEALTHY_SPRITE_OFFSET: Vector2 = Vector2(0, -27)
## Sprite colour when wounded.
const WOUNDED_TINT: Color = Color(0.55, 0.5, 0.5, 1.0)
## Sprite colour when crippled (darker).
const CRIPPLED_TINT: Color = Color(0.42, 0.36, 0.36, 1.0)
## Sprite offset (px) when crippled.
const CRIPPLED_SPRITE_POS: Vector2 = Vector2(0, -3)
## Sprite colour flashed on a hit.
const HURT_TINT: Color = Color(1.0, 0.35, 0.35, 1.0)
## HP bar y (px) when standing.
const BAR_Y_HEALTHY: float = -50.0
## HP bar y (px) when lying wounded.
const BAR_Y_WOUNDED: float = -22.0
## HP bar width (px).
const BAR_WIDTH: float = 28.0
## HP bar height (px).
const BAR_HEIGHT: float = 4.0
## HP bar fill colour.
const HP_BAR_COLOR: Color = Color("#ef4444")
## Bar fill colour while the villager is down (shows bleeding toward MIN_HP).
const WOUND_BAR_COLOR: Color = Color("#f59e0b")
## Floating damage text colour.
const DAMAGE_TEXT_COLOR: Color = Color("#f87171")
## Floating wound text colour.
const WOUND_TEXT_COLOR: Color = Color("#fb923c")
## Floating death text colour.
const DEATH_TEXT_COLOR: Color = Color("#fca5a5")
## Name label colour while wounded.
const WOUNDED_NAME_COLOR: Color = Color("#f87171")
# ---- Healing (Story 011) ----
## Food a heal costs: taken from the player's stock for the player and for villagers of the
## player's village; neighbour villages heal from their own stores.
const HEAL_FOOD_COST: int = 3
## HP restored by one heal.
const HEAL_HP: int = 20
## Radius (px) in which a healthy villager looks for someone to heal.
const HEAL_SEEK_RADIUS: float = 220.0
## Distance (px) a healer must stand from the patient.
const HEAL_REACH: float = 24.0
## Seconds the care takes.
const HEAL_TIME: float = 3.0
## Distance (px) the player must stand to heal a villager.
const HEAL_PLAYER_REACH: float = 66.0
## Walking speed (px/s) of a villager on its way to heal.
const HEAL_WALK_SPEED: float = 60.0
## Floating heal text colour.
const HEAL_TEXT_COLOR: Color = Color("#86efac")
## Name label colour while grieving.
const GRIEF_NAME_COLOR: Color = Color("#a5b4fc")
## Name label colour while on strike.
const STRIKE_NAME_COLOR: Color = Color("#94a3b8")

# ---- Fighting the player (Story-013) ----
## Extra blood scale on a blow dealt by the player.
const PLAYER_HIT_BLEED: float = 1.0
## Knockback a hit gives (velocity, decays each frame).
const HIT_KNOCKBACK: float = 120.0
## Speed (px/s) the knockback loses per second.
const HIT_KNOCKBACK_DECAY: float = 420.0
## How close (px) the player must stand for a hurt villager to turn on them.
const RETALIATE_RANGE: float = 110.0
## Seconds a retaliation lasts without a new blow before the villager calms down.
const RETALIATE_COOLDOWN: float = 5.0
## Damage dealt back to the player per strike (unarmed, by an ordinary villager).
const PLAYER_DAMAGE: int = 6
## Distance (px) at which a villager's punch reaches the player.
const PLAYER_RANGE: float = 26.0
## A hit this hard (or one that wounds) is a killing-style blow: a gore burst instead of a spray.
const GORE_HIT: int = 12
## Floating text colour for blows landed on the player.
const BLOOD_TEXT_COLOR: Color = Color("#f87171")

## Stable id of this villager (also the key of its bonds); set in [method setup_from_profile].
var npc_id: String = ""
## Display name.
var npc_name: String = "Raka"
## "laki" (male) or "perempuan" (female); picks sprite and portrait.
var gender: String = "laki" # "laki" atau "perempuan"
## Personality trait name; a shared trait raises the starting bond (VillagerBonds.gd) and shapes chat.
var trait_name: String = "Pekerja Keras"
## Affection for the player, 0..100. Once the villager is set up every change is kept in
## GameManager.affection under this person, so it outlives the node (PlayerAffection).
var relationship: int = 15:
	set(value):
		relationship = clampi(value, 0, 100)
		if _affection_live:
			GameManager.affection.store(PlayerAffection.key_of(self), relationship)
## True once set up: from then on [member relationship] changes are written to GameManager.affection.
var _affection_live: bool = false
## Seconds until the next look around for the one this villager wants revenge on.
var _revenge_check: float = 0.0
## True while this villager is after the player for revenge: it chases farther than a
## villager who only hits back.
var _avenging: bool = false
## True once the player recruited this villager (follower or village member).
var is_recruited: bool = false
## Kind of building this villager came from (e.g. "debug_house"); kept for save and spawn.
var origin_type: String = "debug_house"
## World position (px) of the villager's home: it wanders around it and flees back to it.
var home_anchor_pos: Vector2 = Vector2.ZERO
## Look of the villager (sprite parts, "gender", face); also feeds the portrait generator.
var appearance: Dictionary = {}
## Who this person is beyond the basics, shown in the NPC card (scenes/ui/NpcInfoCard.gd):
## character_id (WorldPopulation), culture and religion (definition ids), village_id,
## village_name, is_village_chief. Saved with the villager.
var info: Dictionary = {}
## The profile keys copied into [member info].
const INFO_KEYS: Array[String] = ["character_id", "culture", "religion", "village_id", "village_name", "is_village_chief", "age"]

## Body sprite (built in code).
var sprite: Sprite2D
## Name label (built in code; may be hidden, the NPC card shows the name).
var name_lbl: Label
## "Press E" prompt label.
var interact_lbl: Label

## Facing: "bawah" (down), "atas" (up), "samping" (side), "serong_atas", "serong_bawah" (diagonals).
var arah_hadap: String = "bawah"
## Walk-cycle frame, 0 = standing, 1..4 = steps.
var fase_langkah: int = 0
## True while an action pose (working, healing) is shown; the sprite uses its action frame.
var sedang_aksi: bool = false
## Where this villager's work (VillagerWorker of a world village) wants it to walk;
## zero when it is not on its way to work.
var _work_vel: Vector2 = Vector2.ZERO
## Seconds since the last walk-frame change.
var _anim_timer: float = 0.0
## Seconds until the next wander decision.
var _ai_timer: float = 0.0
## Current wander direction (unit vector, or zero when pausing).
var _wander_dir: Vector2 = Vector2.ZERO
## Where the daily routine sends this villager (_routine_target) and until when (ms).
var _routine_pos: Vector2 = Vector2.ZERO
var _routine_until: int = 0
## Seconds until the next village contribution (recruited villagers only).
var _work_timer: float = 18.0
## Seconds before the next chat counts as new (see [method interact_chat]).
var _chat_cooldown: float = 0.0
## Key of the texture currently shown, so it is only rebuilt when something changed.
var _last_tex_key: String = ""
## True while the player is within talking distance (about 66 px).
var _is_player_near: bool = false

# ---- Health and wounds (Story-010) ----
## Current HP, MIN_HP..MAX_HP. At or below 0 the villager is down; at MIN_HP it dies.
var hp: int = MAX_HP
## True while down (lying wounded, crawling or still). Read by VillagerWorker and the healers.
var is_wounded: bool = false
## Seconds left before the wound kills a downed villager.
var wound_time_left: float = 0.0
## HP bar background rectangle (built in code).
var hp_bg: ColorRect
## HP bar fill rectangle.
var hp_fill: ColorRect
## True once dead and being removed from play.
var _is_dead: bool = false
## The beast being fought, or null.
var _fight_target: Node2D = null
## True while running down a beast the player struck (join_hunt): a longer leash.
var _hunting: bool = false
## Leash distance (px) while hunting a beast the player struck.
const HUNT_LEASH: float = 620.0
## Seconds until the next beast/patient search.
var _search_timer: float = 0.0
## Seconds until the next strike is allowed.
var _attack_cd: float = 0.0
## Seconds left of the red hit flash.
var _hurt_timer: float = 0.0
# ---- Morale and healing (Story 011) ----
## Morale 0..100 (thresholds in VillagerBonds.gd); below STRIKE_MORALE the villager stops working.
var morale: float = VillagerBonds.BASE_MORALE
## Name of the dead villager this one grieves ("" = none).
var grieving_for: String = ""
## The downed villager this one is walking to or tending, or null.
var _heal_patient: Node2D = null
## Seconds of care given so far (HEAL_TIME needed).
var _heal_progress: float = 0.0
## The healer that has claimed this downed villager, so two do not tend the same one.
var _healer_claim: Node = null
## What last hurt this villager ("pemain", "binatang", "luka"); passed on with the death report.
var _cause_of_harm: String = ""

## Textures built for villagers, shared by all of them (key built in [method _update_visual]).
static var _npc_tex_cache: Dictionary = {}
## The player this villager is fighting (null = peaceful), and the seconds left of that fight without a new blow.
var _player_fight: Node2D = null
var _player_fight_timer: float = 0.0
## Knockback velocity (px/s), fades by HIT_KNOCKBACK_DECAY.
var _knockback_vel: Vector2 = Vector2.ZERO
## True once the "membalas!" text has been shown for the current fight.
var _hurt_reported: bool = false
## True while badly hurt and running home instead of fighting.
var _fleeing: bool = false
## Blood overlay sprite on the body (see [method _refresh_wound_overlay]).
var _wound_ov: Sprite2D = null

# ---- Down state (Story-014) ----
## True when this downed villager drags itself toward someone (else it lies still and only wails).
var _down_move: bool = false
## The person a downed villager crawls toward.
var _crawl_target: Node2D = null
## True when down at or below CRAWL_HP (legs lost): slower, darker.
var _crippled: bool = false
## Seconds until the next wail.
var _wail_timer: float = 0.0
## Seconds until the next blood smear on the ground while crawling.
var _smear_timer: float = 0.0
## Fractional HP of bleeding not yet taken off [member hp].
var _bleed_accum: float = 0.0
## Seconds until the next crawl sound.
var _crawl_sfx_timer: float = 0.0

## Configures this villager from a profile dictionary (npc_id, npc_name, gender, trait_name, relationship, is_recruited,
## origin_type, appearance, home_anchor_pos, hp, is_wounded, morale, grieving_for and the INFO_KEYS) when it is spawned or loaded.
## [param spawn_pos] becomes its position (and its home when the profile has none). Called by VillageDiplomacyManager.gd and
## GameManager.gd right after instancing, before the node enters the tree.
func setup_from_profile(profile: Dictionary, spawn_pos: Vector2) -> void:
	# Basic identity and look from the profile.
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
	# Affection lives in GameManager.affection (PlayerAffection.gd), not on the node.
	# Affection lives in GameManager.affection. A villager saved before it existed keeps the
	# relationship it was saved with; everyone else starts from the rule.
	var aff_key: String = PlayerAffection.key_of(self)
	if profile.has("pos") and profile.has("relationship") and not GameManager.affection.values.has(aff_key):
		GameManager.affection.store(aff_key, relationship)
	relationship = GameManager.affection_of(self)
	_affection_live = true
	global_position = spawn_pos
	# Restore HP and wound state. Older saves used a 1..40 bar: map it onto the 100-point bar; a body saved
	# Saved before story-014 hp was a 1..40 bar. Map it onto the 100-point bar; a body saved
	# down is kept down at 0.
	var saved_hp: int = int(profile.get("hp", MAX_HP))
	var down: bool = bool(profile.get("is_wounded", false))
	if down or (profile.has("hp") and saved_hp <= 0):
		is_wounded = true
		hp = clampi(saved_hp, MIN_HP, 0)
		wound_time_left = clampf(float(profile.get("wound_time_left", WOUND_DEATH_TIME)), 0.0, WOUND_DEATH_TIME)
	elif profile.has("hp") and saved_hp <= 40:
		hp = clampi(saved_hp * 5 / 2, 1, MAX_HP)
		wound_time_left = 0.0
	else:
		hp = clampi(saved_hp, 1, MAX_HP)
		wound_time_left = 0.0
	# Morale and grief (Story 011); older profiles start untroubled.
	# Story 011 keys; older profiles start untroubled
	morale = clampf(float(profile.get("morale", VillagerBonds.BASE_MORALE)), 0.0, 100.0)
	grieving_for = str(profile.get("grieving_for", ""))
	# Down state (Story-014); a saved body without these stays flat.
	# Story-014 down keys; a saved body without them stays flat
	_down_move = bool(profile.get("down_move", false))
	_crippled = is_wounded and hp <= CRAWL_HP
	_wail_timer = randf_range(0.6, WAIL_INTERVAL)
	_apply_wound_visuals()

## The profile dictionary written to the save file and read back by [method setup_from_profile]; the [member info] keys are merged in.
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
		"down_move": _down_move,
		"morale": morale,
		"grieving_for": grieving_for
	}.merged(info)

## Builds the body (group, collision, sprite, click area, HP bar) and starts the timers. Registers the villager in group "npc".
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
	_wound_ov = BloodFX.attach_overlay(sprite)

	# Collision body (radius 10 px) on layer 4, mask 1.
	var col := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	col.shape = circle
	add_child(col)

	# Click area: a left click or tap on the villager reaches [method _on_npc_clicked].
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

	# Small HP bar (shown when hurt); while down it shows how far the villager has bled toward MIN_HP.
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
	_wail_timer = randf_range(0.6, WAIL_INTERVAL)
	if is_wounded:
		_pick_crawl_target()

## Rebuilds the sprite when the era changes (new clothes) and announces it. Connected to GameManager era signals in [method _ready].
func _on_era_changed(_arg1 = null) -> void:
	_last_tex_key = ""
	_update_visual()
	_spawn_floating_text("Pakaian Zaman Baru!", Color("#fde047"))

## True when the player stands close enough to talk ([E]) and the villager is alive. Read by the HUD and the NPC card.
func is_player_near() -> bool:
	return _is_player_near and not _is_dead


## What [E] does with this villager now, for the NPC card.
func interact_hint() -> String:
	if is_wounded:
		return "[E] Rawat (%d Makanan)" % HEAL_FOOD_COST
	if is_fighting_player():
		return "[Spasi] Serang · menimpamu"
	if refuses_player():
		return "Tidak mau bicara denganmu"
	return "[E] Bicara"


## Mood word for this villager now (a portrait expression name in data/portrait/expressions.json); same as [method mood_label_by_rule].
## A display label derived from state, never a decision input (design/vision/NPC_SYSTEM.md 1.2 and 11.4).
func mood_expression() -> String:
	return mood_label_by_rule()


## This villager's affect now, [valence, arousal, dominance] (NpcAffect), from what they
## are going through. A label is never an input: mood_expression() is derived from it.
func affect() -> Array:
	# Conditions (term name -> amount) fed to NpcAffect; each maps to a coefficient row in data/npc/affect.json.
	var max_hp: float = float(MAX_HP)
	var cond: Dictionary = {
		"bond": (float(relationship) - 50.0) / 50.0,
		"hurt": clampf(1.0 - float(hp) / max_hp, 0.0, 1.0),
		"crippled": 1.0 if _crippled else 0.0,
		"fighting": 1.0 if is_fighting_player() else 0.0,
		"avenging": 1.0 if _avenging else 0.0,
		"fleeing": 1.0 if _fleeing else 0.0,
		"grudge": 1.0 if GameManager.affection.has_grudge(self) else 0.0,
		"refuses": 1.0 if refuses_player() else 0.0,
		"grieving": 1.0 if is_grieving() else 0.0,
		"dismay": clampf(1.0 - morale / 100.0, 0.0, 1.0),
		"strike": 1.0 if is_on_strike() else 0.0,
		"affronted": 1.0 if int(get_meta("affronted_until", -1)) >= GameManager.game_day() else 0.0,
	}
	# -> npc_affect.gd: sums base + temperament + weighted conditions into valence/arousal/dominance.
	return NpcAffect.from_conditions(cond, _person_key())


## The face to draw now (a portrait expression name): the affect, or [param felt] (a
## named expression the moment calls for, e.g. a reaction in dialogue), shown through the
## display rules of this villager's culture. A bad feeling is held back less in front of
## someone they are close to. The occasion changes with the day, so the same mood is
## never quite the same face.
func face_expression(felt: String = "") -> String:
	# -> Rulesets.gd: culture display rules decide how much of a feeling shows; FaceExpressionModel picks the face.
	var culture: Dictionary = Rulesets.culture(str(info.get("culture", _home_culture())))
	var disp: Dictionary = NpcAffect.display_rules(culture)
	disp["mask_negative"] = float(disp.get("mask_negative", 0.0)) * (1.0 - clampf((float(relationship) - 50.0) / 50.0, 0.0, 1.0))
	var cycle: int = maxi(int((FaceExpressionModel.data().get("person", {}) as Dictionary).get("moment_cycle", 5)), 1)
	var moment: int = posmod(GameManager.game_day(), cycle) + 1
	return FaceExpressionModel.shown_name(felt, affect() if felt == "" else [], disp, moment, pain())


## How much the body hurts, 0..1 (drawn over the face whatever is felt): lost HP, worst
## when down or crippled.
func pain() -> float:
	if _crippled or is_wounded:
		return 1.0
	return clampf((1.0 - float(hp) / float(MAX_HP)) * PAIN_PER_HP_LOST, 0.0, 1.0)


## Pain per share of HP lost (pain()): half the HP gone hurts at 0.9.
## Pain per share of HP lost, see [method pain].
const PAIN_PER_HP_LOST: float = 1.8


## Stable key of this person for temperament (the population id when known).
## Stable key of this person for the temperament random offset (the population id when known).
func _person_key() -> String:
	return str(info.get("character_id", "%s|%d" % [name, appearance.hash()]))


## The player's home village's culture id (villagers without their own culture info).
## The player's home village culture id, used for villagers without their own culture info.
static func _home_culture() -> String:
	var pop: WorldPopulation = GameManager.population
	if pop == null:
		return ""
	return str(pop.villages.get(pop.home_village, {}).get("culture_def", ""))


## The mood as a word, for choosing what is said (greetings, the response chooser): the
## first condition that applies names it, so a "berduka" greeting always has someone to
## grieve and a "sinis" one a grudge. Faces do not use it: they come from affect()
## (face_expression).
func mood_label_by_rule() -> String:
	if _crippled or is_wounded:
		return "kesakitan"
	if is_fighting_player():
		return "murka" if _avenging else "marah"
	if _fleeing:
		return "takut"
	if hp * 2 <= MAX_HP:
		return "kesakitan"
	if refuses_player():
		return "jijik"
	if GameManager.affection.has_grudge(self):
		return "sinis"
	if hp < MAX_HP:
		return "kesakitan"
	if is_grieving():
		return "berduka"
	if is_on_strike():
		return "lelah"
	if relationship < SUSPICIOUS_BELOW:
		return "curiga"
	return "senang" if relationship >= FRIENDLY_FROM else "netral"


## Affection under which a villager eyes the player with suspicion, and from which they
## smile at them (mood_expression).
## Affection below which a villager eyes the player with suspicion (see [method mood_label_by_rule]).
const SUSPICIOUS_BELOW: int = 20
## Affection from which a villager smiles at the player.
const FRIENDLY_FROM: int = 50


## The villager's state in a few words for the NPC card: "Terluka", "Mogok", "Berduka",
## "Warga" (recruited); "" when none applies.
func status_text() -> String:
	if _crippled:
		return "Cacat, merangkak (HP %d)" % hp
	if is_wounded:
		return "Merangkak terluka (HP %d)" % hp
	if is_fighting_player() and _avenging:
		return "Menuntut balas atas %s" % GameManager.affection.grudge_for(self)
	if is_fighting_player():
		return "Memukulmu balik (HP %d)" % hp
	if GameManager.affection.has_grudge(self):
		return "Mendendam atas %s" % GameManager.affection.grudge_for(self)
	if hp < MAX_HP:
		return "Terluka (HP %d)" % hp
	if is_on_strike():
		return "Mogok"
	if is_grieving():
		return "Berduka"
	if is_recruited:
		return "Warga desamu" if GameManager.settled else "Pengikutmu"
	return ""


## Updates the name label text and colour from the current state (down, hurt, strike, grief, recruited, other).
func _refresh_nameplate() -> void:
	if not name_lbl:
		return
	if _crippled:
		name_lbl.text = "%s (Cacat)" % [npc_name]
		name_lbl.add_theme_color_override("font_color", WOUNDED_NAME_COLOR)
	elif is_wounded:
		name_lbl.text = "%s (Terluka %d)" % [npc_name, hp]
		name_lbl.add_theme_color_override("font_color", WOUNDED_NAME_COLOR)
	elif hp < MAX_HP:
		name_lbl.text = "%s (HP %d)" % [npc_name, hp]
		name_lbl.add_theme_color_override("font_color", BLOOD_TEXT_COLOR)
	elif is_on_strike():
		name_lbl.text = "%s (Mogok)" % [npc_name]
		name_lbl.add_theme_color_override("font_color", STRIKE_NAME_COLOR)
	elif is_grieving():
		name_lbl.text = "%s (Berduka)" % [npc_name]
		name_lbl.add_theme_color_override("font_color", GRIEF_NAME_COLOR)
	elif is_recruited:
		name_lbl.text = "%s (%s)" % [npc_name, "Warga" if GameManager.settled else "Pengikut"]
		name_lbl.add_theme_color_override("font_color", Color("#86efac"))
	else:
		name_lbl.text = "%s [Rel:%d]" % [npc_name, relationship]
		name_lbl.add_theme_color_override("font_color", Color("#fef3c7"))

## Click or tap on the villager: heals a downed one if the player is close, else asks GameManager to open the conversation (npc_interaction_requested -> NPCDialogueUI.gd).
func _on_npc_clicked(_vp: Node, event: InputEvent, _shape: int) -> void:
	if GameManager.is_building_mode or GameManager.is_dead or _is_dead:
		return
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		var player := get_tree().get_first_node_in_group("player") as Node2D
		# A hurt villager is mid-fight: clicking it out of reach closes in instead of talking.
		if is_fighting_player() and is_instance_valid(player):
			return
		if is_wounded:
			if is_instance_valid(player) and global_position.distance_to(player.global_position) <= HEAL_PLAYER_REACH:
				heal_by_player()
			return
		if is_instance_valid(player) and global_position.distance_to(player.global_position) <= 95.0:
			_face_towards(player.global_position)
			GameManager.npc_interaction_requested.emit(self)

## The [E] key: the nearest villager in reach of the player answers, by healing (if down) or by opening a conversation.
func _unhandled_input(event: InputEvent) -> void:
	if not _is_player_near or GameManager.is_building_mode or GameManager.is_dead or _is_dead:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if is_instance_valid(player):
			var nearest_npc: Node2D = self
			var best_dist: float = global_position.distance_to(player.global_position)
			# Only the nearest villager in reach answers [E] (a downed one is tended, a healthy one talks).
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

## Story-013: whether this villager is fighting the player right now.
func is_fighting_player() -> bool:
	return is_instance_valid(_player_fight) and not is_wounded and not _is_dead

## Per-frame brain: timers, knockback, downed behaviour, detecting the player, then picks the velocity by priority
## (fight the player, fight a beast, heal, stand for the player, follow the band, walk to work, wander), moves, animates,
## and makes village contributions.
func _physics_process(delta: float) -> void:
	if _is_dead:
		return
	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _hurt_timer > 0.0:
		_hurt_timer -= delta
		if _hurt_timer <= 0.0 and sprite:
			sprite.modulate = (CRIPPLED_TINT if _crippled else WOUNDED_TINT) if is_wounded else Color.WHITE
	# Knockback fades out.
	if _knockback_vel.length() > 0.5:
		_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, HIT_KNOCKBACK_DECAY * delta)
	else:
		_knockback_vel = Vector2.ZERO
	if _player_fight_timer > 0.0:
		_player_fight_timer -= delta
		if _player_fight_timer <= 0.0:
			_player_fight = null
	# A downed villager only bleeds, wails and crawls (handled in _process_wounded).
	if is_wounded:
		_process_wounded(delta)
		move_and_slide()   # a crawling body still travels, on its own crawl velocity
		return

	if _chat_cooldown > 0.0:
		_chat_cooldown -= delta

	var player := get_tree().get_first_node_in_group("player") as Node2D
	# Player proximity: face them, request the portrait, and push gently away when standing too close.
	var separation_vel := Vector2.ZERO

	if is_instance_valid(player) and not GameManager.is_dead:
		_check_revenge(delta, player)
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

	# Velocity by priority: fight > heal > stand for the player > follow > work > wander.
	_update_fight_target(delta)
	if is_fighting_player():
		_release_patient()
		velocity = _process_player_fight() + _knockback_vel
	elif is_instance_valid(_fight_target):
		_release_patient()
		velocity = _process_fight() + _knockback_vel
	elif _update_healing(delta):
		velocity = _heal_velocity() + separation_vel + _knockback_vel
	elif _is_player_near or sedang_aksi:
		velocity = separation_vel + _knockback_vel
	elif is_following():
		velocity = _follow_velocity(delta) + separation_vel + _knockback_vel
	elif _work_vel != Vector2.ZERO:
		velocity = _work_vel + separation_vel + _knockback_vel
	else:
		# Wander: alternate between walking (toward home when far, else a random direction) and pausing.
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			if _wander_dir == Vector2.ZERO:
				var offset_from_home: Vector2 = _routine_target() - global_position
				if offset_from_home.length() > 95.0:
					_wander_dir = offset_from_home.normalized()
				else:
					var ang: float = randf() * TAU
					_wander_dir = Vector2(cos(ang), sin(ang))
				_ai_timer = randf_range(1.2, 2.4)
			else:
				_wander_dir = Vector2.ZERO
				_ai_timer = randf_range(1.8, 3.8)
		velocity = _wander_dir * 36.0 + separation_vel + _knockback_vel

	move_and_slide()

	# Walk animation: step frame every 0.2 s while moving.
	if velocity.length() > 4.0:
		_update_direction_from_vec(velocity)
		_anim_timer += delta
		if _anim_timer >= 0.20:
			_anim_timer = 0.0
			fase_langkah = (fase_langkah % 4) + 1
	else:
		fase_langkah = 0

	_update_visual()

	# Recruited villagers add a resource to the village stock every 22-32 s.
	if is_recruited and GameManager.is_in_world and not is_on_strike() and not is_healing():
		_work_timer -= delta
		if _work_timer <= 0.0:
			_work_timer = randf_range(22.0, 32.0)
			_perform_village_contribution()

## Story 012: asks NPCPortraitGenerator.gd to pre-build this villager's dialogue portrait (deferred, queued one per frame)
## so opening the conversation does not stall.
func _request_portrait_prebuild() -> void:
	var gen: Node = get_node_or_null("/root/NPCPortraitGenerator")
	if gen != null and gen.has_method("request_prebuild"):
		gen.call_deferred("request_prebuild", self)
		gen.call_deferred("request_prebuild", self, face_expression())

## True while this villager is chasing or fighting a beast (VillagerWorker pauses meanwhile).
func is_fighting() -> bool:
	return is_instance_valid(_fight_target)

## False once the villager has died; beasts use it to skip dying targets.
## False once the villager has died; beasts use it to skip dying targets.
func can_be_targeted() -> bool:
	return not _is_dead

## Damages the villager (same signature as Fauna's bite call). Also ends any conversation.
## HP crosses 0 -> it goes down (crawling, or crippled below CRAWL_HP); at MIN_HP it dies.
## A hit while already down takes 1.5x, so a downed body can be finished off.
##
## Story-013, when [param source_pos] is the player: the villager turns on them and fights
## back (never while down), a hard blow throws a gore burst, and `_cause_of_harm` becomes
## "pemain" so the others talk about a death by the player's hand.
func take_damage(amount: int, source_pos: Vector2) -> void:
	if _is_dead or amount <= 0:
		return
	# -> GameManager.gd: tells NPCDialogueUI.gd to close any conversation with this villager.
	GameManager.conversation_interrupted.emit(self)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	# A hit whose source position is the player's own counts as a player blow.
	var by_player: bool = is_instance_valid(player) and source_pos.distance_to(player.global_position) < 4.0
	# A soldier's armour takes part of every blow (GameManager.job_toughness).
	# a soldier's armour takes part of every blow
	amount = maxi(1, int(round(float(amount) * GameManager.job_toughness(self))))
	var dealt: int = amount if hp > 0 else int(round(float(amount) * DOWN_HIT_SCALE))
	var hit_dir: Vector2 = (global_position - source_pos).normalized()
	var hit_center: Vector2 = global_position + Vector2(0, -8)
	if by_player:
		# Player blows push the body away and play the hit sound.
		_play_hit_sfx(hit_center)
		_knockback_vel = hit_dir * HIT_KNOCKBACK
	if is_wounded:
		# a downed body only sprays: it has no strength left to lunge
		BloodFX.splatter(get_parent(), hit_center, hit_dir, 1.4)
		BloodFX.gore_burst(get_parent(), hit_center, 1.5)
		_smear_here()
	elif dealt >= GORE_HIT:
		BloodFX.gore_burst(get_parent(), hit_center, 1.3 if by_player else 1.0)
	else:
		BloodFX.splatter(get_parent(), hit_center, hit_dir, PLAYER_HIT_BLEED if by_player else 1.0)
	# Blood effects: a downed body only sprays; hard blows gore; others splatter -> BloodFX.
	var was_down: bool = is_wounded
	# Apply damage and flash.
	hp = maxi(MIN_HP, hp - dealt)
	_spawn_floating_text("-%d" % dealt, DAMAGE_TEXT_COLOR)
	_hurt_timer = HURT_FLASH_TIME
	if sprite:
		sprite.modulate = HURT_TINT
	if by_player:
		_cause_of_harm = "pemain"
		# The first blow of a fight costs the victim's and the onlookers' affection.
		if _player_fight != player and not was_down:
			# -> GameManager.gd: lowers this villager's (and witnesses') affection for the player (PlayerAffection.gd).
			GameManager.affection_after_hit(self)
	# HP thresholds: dead at MIN_HP; down at 0 (or crippled when already down).
	if hp <= MIN_HP:
		_cause_of_harm = _cause_of_harm if _cause_of_harm != "" else "binatang"
		_die()
		return
	if hp <= 0:
		if not was_down:
			# Crossing 0 from above: drop to the ground; already down: maybe lose the legs.
			_go_down(hit_dir)
		else:
			_maybe_cripple()
			_update_hp_bar()
			_refresh_wound_overlay()
		return
	if by_player:
		# Still standing: a player blow starts or continues the fight back.
		_engage_player(player)
	_update_hp_bar()
	_refresh_wound_overlay()

## Punch / gore burst sound where the blow landed (played only if near the player).
func _play_hit_sfx(pos: Vector2) -> void:
	var am := get_tree().get_first_node_in_group("audio_manager")
	if am:
		# -> audio_manager (group): positional punch and hurt sounds.
		am.play_sfx_at("punch", pos, randf_range(0.9, 1.12), 3.0)
		am.play_sfx_at("hurt", pos, randf_range(0.92, 1.1), 1.0)

## A dark smear under a body that is being dragged along.
func _smear_here() -> void:
	if randf() < 0.6:
		BloodFX.decal(get_parent(), global_position + Vector2(randf_range(-4.0, 4.0), 2.0), 0.55)

## Turns on the player after a hit: the fight replaces any conversation or beast chase. A
## villager left badly hurt (half HP) backs away home and only strikes what comes close.
func _engage_player(player: Node2D) -> void:
	if _player_fight != player:
		_fight_target = null
		_release_patient()
	if not is_instance_valid(_player_fight):
		_hurt_reported = false
	# Start fighting the player; a villager at half HP or less flees home instead of closing in.
	_player_fight = player
	_player_fight_timer = RETALIATE_COOLDOWN
	_fleeing = hp * 2 <= MAX_HP
	_face_towards(player.global_position)
	if not _hurt_reported:
		_hurt_reported = true
		_spawn_floating_text("%s membalas!" % npc_name, DAMAGE_TEXT_COLOR)

## Blood on the body for its current HP ratio (nothing at full health, nothing while the
## lying-down wound look takes over).
func _refresh_wound_overlay() -> void:
	if _wound_ov == null or sprite == null:
		return
	if is_wounded:
		# maximum gore on the body once it is down, worse still when crippled
		# -> BloodFX: draws the wound overlay on the sprite (stage 3 when down, else by HP ratio).
		BloodFX.apply_wound_stage(_wound_ov, sprite, 3, get_instance_id())
	else:
		BloodFX.refresh_overlay(_wound_ov, sprite, float(hp) / float(MAX_HP), get_instance_id())

## Story-013 fight AI: close in and punch back, or run for home when badly hurt. Breaks off
## when the player walks away, dies or is far past home; returns the fight velocity.
func _process_player_fight() -> Vector2:
	if not is_instance_valid(_player_fight) or GameManager.is_dead:
		_end_player_fight("")
		return Vector2.ZERO
	# Break off when the player is out of reach, or the villager is far past home.
	var to_p: Vector2 = _player_fight.global_position - global_position
	# -> Rulesets.gd: "revenge_sight" from rules.json affection; an avenging villager pursues farther.
	var reach: float = float(Rulesets.affection()["revenge_sight"]) * 1.5 if _avenging else RETALIATE_RANGE
	if to_p.length() > reach or global_position.distance_to(home_anchor_pos) > LEASH_DISTANCE * 1.8:
		_end_player_fight("%s melepas" % npc_name)
		return Vector2.ZERO
	# Punch when close enough and off cooldown; the player takes the blow in its own take_damage (Chief.gd).
	var in_reach: bool = to_p.length() <= PLAYER_RANGE
	if in_reach and _attack_cd <= 0.0:
		_attack_cd = ATTACK_COOLDOWN
		_update_direction_from_vec(to_p)
		# -> Chief.gd: take_damage on the player.
		_player_fight.call("take_damage", PLAYER_DAMAGE, global_position)
		_spawn_floating_text("Memukul!", BLOOD_TEXT_COLOR)
		return Vector2.ZERO
	# A badly hurt villager backs away toward home instead of closing in.
	if _fleeing and to_p.length() < PLAYER_RANGE * 1.6:
		var home_vec: Vector2 = home_anchor_pos - global_position
		if home_vec.length() > 20.0:
			_update_direction_from_vec(home_vec)
			return home_vec.normalized() * FIGHT_SPEED * 0.8
		return Vector2.ZERO
	_update_direction_from_vec(to_p)
	if not in_reach:
		return to_p.normalized() * FIGHT_SPEED * 0.85
	return Vector2.ZERO

## Ends the fight with the player and clears the revenge and flee flags; shows [param line] as floating text when it is not empty.
func _end_player_fight(line: String) -> void:
	_avenging = false
	_player_fight = null
	_player_fight_timer = 0.0
	_fleeing = false
	_hurt_reported = false
	if line != "":
		_spawn_floating_text(line, BLOOD_TEXT_COLOR)

## HP crossed 0: the villager drops, bleeding out. Half the time it drags itself toward the
## nearest living person instead of staying flat. Calls _die if it is already below MIN_HP.
func _go_down(hit_dir: Vector2) -> void:
	is_wounded = true
	hp = clampi(hp, MIN_HP, 0)
	# Fall: reset movement and fight state, set the bleed-out clock, and decide whether to crawl.
	wound_time_left = WOUND_DEATH_TIME
	_fight_target = null
	_player_fight = null
	_wander_dir = Vector2.ZERO
	velocity = Vector2.ZERO
	_knockback_vel = hit_dir * HIT_KNOCKBACK * 0.5
	_hurt_timer = 0.0
	_crawl_target = null
	_down_move = randf() < DOWN_MOVE_CHANCE
	_pick_crawl_target()
	# the body bleeds out where it lies: a spreading pool and a heavy burst
	# -> BloodFX: blood pool and gore burst where the body fell.
	BloodFX.pool(get_parent(), global_position, 1.0)
	BloodFX.gore_burst(get_parent(), global_position + Vector2(0, -8), 1.0)
	_apply_wound_visuals()
	# it goes down with a cry
	var am := get_tree().get_first_node_in_group("audio_manager")
	if am:
		am.play_sfx_at("hurt", global_position, randf_range(0.7, 0.82), 3.0)
	_spawn_floating_text("Terluka! %s" % ("Merangkak..." if _down_move else "Terdiam..."), WOUND_TEXT_COLOR)
	_update_hp_bar()

## The nearest living person (player or another villager) to crawl to, or null.
func _pick_crawl_target() -> void:
	var best: Node2D = null
	# The player counts as a candidate first; any standing villager nearer replaces it.
	var best_d: float = CRAWL_SEEK_RADIUS
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if is_instance_valid(player) and not GameManager.is_dead:
		best = player
		best_d = global_position.distance_to(player.global_position)
	for other in get_tree().get_nodes_in_group("npc"):
		if other == self or not is_instance_valid(other) or other.get("is_wounded") == true:
			continue
		var d: float = global_position.distance_to((other as Node2D).global_position)
		if d < best_d:
			best_d = d
			best = other as Node2D
	_crawl_target = best

## Crossed CRAWL_HP while down: loses the legs, blood gushes, it keeps breathing.
func _maybe_cripple() -> void:
	if _crippled or hp > CRAWL_HP:
		return
	_crippled = true
	BloodFX.gore_burst(get_parent(), global_position, 1.6)
	BloodFX.pool(get_parent(), global_position, 1.5)
	_spawn_floating_text("%s cacat! Masih bernapas." % npc_name, WOUND_TEXT_COLOR)
	_apply_wound_visuals()

## Each frame while down: drain the wound clock (bleeding out), wail, and either crawl for
## a living person or lie still.
func _process_wounded(delta: float) -> void:
	velocity = Vector2.ZERO
	var player := get_tree().get_first_node_in_group("player") as Node2D
	_is_player_near = is_instance_valid(player) and not GameManager.is_dead and global_position.distance_to(player.global_position) <= HEAL_PLAYER_REACH
	if interact_lbl:
		interact_lbl.visible = _is_player_near
		interact_lbl.text = "[E] Rawat (%d Makanan)" % HEAL_FOOD_COST
	if hp <= CRAWL_HP:
		_maybe_cripple()
	# bleeding: a fractional accumulator so the bar falls at HP_DRAIN_PER_SEC, not a point
	# per frame; faster while still whole
	# Bleeding: a fractional accumulator so HP falls at HP_DRAIN_PER_SEC, faster while not yet crippled.
	_bleed_accum += HP_DRAIN_PER_SEC * delta * (1.5 if not _crippled else 1.0)
	if _bleed_accum >= 1.0:
		var whole: int = int(_bleed_accum)
		_bleed_accum -= float(whole)
		hp = maxi(MIN_HP, hp - whole)
	wound_time_left -= delta
	# Dead when HP reaches MIN_HP or the wound clock runs out.
	if hp <= MIN_HP or wound_time_left <= 0.0:
		_cause_of_harm = _cause_of_harm if _cause_of_harm != "" else "luka"
		_die()
		return
	# Cries for help; crawl toward someone only when this villager chose to crawl.
	_wail(delta)
	if _down_move:
		_crawl(delta)
	_update_hp_bar()

## Wailing: a short cry every WAIL_INTERVAL, and a drag sound while dragging itself.
func _wail(delta: float) -> void:
	_wail_timer -= delta
	if _wail_timer > 0.0:
		return
	_wail_timer = WAIL_INTERVAL * randf_range(0.7, 1.3)
	var am := get_tree().get_first_node_in_group("audio_manager")
	if am:
		am.play_sfx_at("hurt", global_position, randf_range(0.72, 0.86), -2.0)
	_spawn_floating_text("Aduh..." if not _crippled else "Tolong...", WOUND_TEXT_COLOR)

## Dragging itself (crawl, or a slower crippled drag) toward the nearest living person.
func _crawl(delta: float) -> void:
	if not is_instance_valid(_crawl_target) or (_crawl_target.get("is_wounded") == true and _crawl_target != self):
		_crawl_target = null
		_pick_crawl_target()
	if not is_instance_valid(_crawl_target):
		return
	var to_t: Vector2 = _crawl_target.global_position - global_position
	if to_t.length() < 18.0:
		return
	velocity = to_t.normalized() * (CRIPPLE_SPEED if _crippled else CRAWL_SPEED)
	_update_direction_from_vec(to_t)
	_smear_timer -= delta
	if _smear_timer <= 0.0:
		_smear_timer = 0.35
		_smear_here()
	_crawl_sfx_timer -= delta
	if _crawl_sfx_timer <= 0.0:
		_crawl_sfx_timer = CRAWL_SFX_INTERVAL
		var am := get_tree().get_first_node_in_group("audio_manager")
		if am:
			am.play_sfx_at("crawl", global_position, randf_range(0.85, 1.1), -3.0)

## Removes the villager: leaves group "npc", is dropped from GameManager.villagers_data (so the
## save fallback cannot revive it), population signal fires, "gugur" text shows.
func _die() -> void:
	if _is_dead:
		return
	_is_dead = true
	hp = MIN_HP
	_fight_target = null
	_crawl_target = null
	_release_patient()
	# Leave the "npc" group so nobody targets or counts this villager any more.
	remove_from_group("npc")
	var am := get_tree().get_first_node_in_group("audio_manager")
	if am:
		am.play_sfx_at("death", global_position, randf_range(0.9, 1.05), 2.0)
	# -> GameManager.gd: report_villager_death makes bonded villagers grieve and records the death for village talk.
	# Story 011: the others grieve, remember the death for the village talk, drop its bonds
	GameManager.report_villager_death(to_save_dict(), _cause_of_harm if _cause_of_harm != "" else "luka")
	# Drop this villager from the saved list so a save fallback cannot revive it.
	if npc_id != "":
		for i in range(GameManager.villagers_data.size() - 1, -1, -1):
			if str(GameManager.villagers_data[i].get("npc_id", "")) == npc_id:
				GameManager.villagers_data.remove_at(i)
	GameManager.conversation_interrupted.emit(self)
	# -> GameManager.gd: villagers_changed lets the HUD and population counters refresh.
	GameManager.villagers_changed.emit()
	BloodFX.pool(get_parent(), global_position, 1.4)
	BloodFX.gore_burst(get_parent(), global_position + Vector2(0, -8), 1.6)
	_spawn_floating_text("%s gugur" % npc_name, DEATH_TEXT_COLOR)
	_player_fight = null
	_fleeing = false
	# Disable collision, hide labels and fade the sprite out before freeing the node.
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
		sprite.position = CRIPPLED_SPRITE_POS if _crippled else WOUNDED_SPRITE_POS
		sprite.rotation_degrees = WOUNDED_ROTATION_DEG if not _crippled else 96.0
		sprite.modulate = CRIPPLED_TINT if _crippled else WOUNDED_TINT
		sprite.flip_h = false
		arah_hadap = "bawah"
		fase_langkah = 0
		sedang_aksi = false
		_is_player_near = false
		_fight_target = null
		_player_fight = null
		_fleeing = false
		_hurt_reported = false
	else:
		sprite.offset = HEALTHY_SPRITE_OFFSET * float(PixelArtFactory.SKALA_DUNIA)
		sprite.position = Vector2.ZERO
		sprite.rotation_degrees = 0.0
		sprite.modulate = Color.WHITE
	_knockback_vel = Vector2.ZERO
	_last_tex_key = ""
	_refresh_nameplate()
	_update_hp_bar()
	_update_visual()
	_refresh_wound_overlay()

## Small HP bar: shown for damaged villagers; while wounded it shows the remaining wound time.
func _update_hp_bar() -> void:
	if hp_bg == null or hp_fill == null:
		return
	var inner_w: float = BAR_WIDTH - 2.0
	if is_wounded:
		# the bar now shows how far it has bled toward MIN_HP
		hp_bg.visible = true
		hp_bg.position.y = BAR_Y_WOUNDED
		hp_fill.color = WOUND_BAR_COLOR
		hp_fill.size.x = inner_w * clampf(float(hp - MIN_HP) / float(-MIN_HP), 0.0, 1.0)
	else:
		hp_bg.visible = hp < MAX_HP
		hp_bg.position.y = BAR_Y_HEALTHY
		hp_fill.color = HP_BAR_COLOR
		hp_fill.size.x = inner_w * clampf(float(hp) / float(MAX_HP), 0.0, 1.0)

## Where this villager's fighting leash is tied: the player for a follower on the road, home otherwise.
func _leash_anchor() -> Vector2:
	if is_following():
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if is_instance_valid(player):
			return player.global_position
	return home_anchor_pos


## Joins the player's hunt of [param beast]: runs at it and fights until it dies or flees
## far (HUNT_LEASH). Called by Fauna when the player strikes a beast nearby.
func join_hunt(beast: Node2D) -> void:
	if is_wounded or _is_dead or not _is_valid_beast(beast):
		return
	_fight_target = beast
	_hunting = true


## Timer-driven beast search (random phase): never scans the group every frame. Drops the
## target when it is dying, too far, or the villager is beyond the leash from home.
func _update_fight_target(delta: float) -> void:
	_search_timer -= delta
	if _fight_target != null:
		# Drop the beast when it is invalid, too far from the leash anchor, or too far from the villager.
		var leash: float = HUNT_LEASH if _hunting else LEASH_DISTANCE
		var lose: float = HUNT_LEASH if _hunting else SIGHT_RADIUS * LOSE_TARGET_FACTOR
		if not _is_valid_beast(_fight_target) \
				or global_position.distance_to(_leash_anchor()) > leash \
				or global_position.distance_to(_fight_target.global_position) > lose:
			_fight_target = null
	if _fight_target == null:
		_hunting = false
	if _search_timer <= 0.0:
		_search_timer = SEARCH_INTERVAL * randf_range(1.0 - SEARCH_JITTER, 1.0 + SEARCH_JITTER)
		# Periodic search for the nearest hostile beast.
		var found: Node2D = _find_nearest_beast()
		if found != null:
			_fight_target = found

## True when [param beast] is a living, not-freed hostile that answers is_alive() (Fauna scripts).
func _is_valid_beast(beast: Variant) -> bool:
	# Variant param: a freed beast must not be coerced into a typed argument.
	return is_instance_valid(beast) and not beast.is_queued_for_deletion() \
			and beast.has_method("is_alive") and beast.call("is_alive") == true

## Nearest living hostile beast within SIGHT_RADIUS of the villager and within the leash of home.
func _find_nearest_beast() -> Node2D:
	if _hunting and _is_valid_beast(_fight_target):
		return _fight_target   # stay on the hunted beast
	# Beasts in group "fauna_hostile" (Fauna.gd) within sight and within the leash of the anchor.
	var anchor: Vector2 = _leash_anchor()
	if global_position.distance_to(anchor) > LEASH_DISTANCE:
		return null
	var best: Node2D = null
	var best_dist: float = SIGHT_RADIUS
	for node in get_tree().get_nodes_in_group("fauna_hostile"):
		if not (node is Node2D) or not _is_valid_beast(node):
			continue
		var beast := node as Node2D
		if beast.global_position.distance_to(anchor) > LEASH_DISTANCE:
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
		# -> Fauna.gd: take_damage on the beast; GameManager.job_damage_mult scales the blow for fighters.
		_fight_target.call("take_damage", int(round(float(ATTACK_DAMAGE) * GameManager.job_damage_mult(self))), global_position)
	return Vector2.ZERO

# ---- Healing, morale, grief and strike (Story 011) ----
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
	# -> GameManager.gd: the player pays the food from the village stock.
	if not GameManager.spend_resource("makanan", HEAL_FOOD_COST):
		_spawn_floating_text("Butuh %d Makanan" % HEAL_FOOD_COST, WOUND_TEXT_COLOR)
		return false
	# Heal now, then raise affection.
	_recover(HEAL_HP)
	GameManager.affection_after_heal(self)
	return true

## Brought back to its feet with [param amount] HP; a crippled body heals whole again.
func _recover(amount: int) -> void:
	is_wounded = false
	wound_time_left = 0.0
	hp = clampi(maxi(amount, 1), 1, MAX_HP)
	_crippled = false
	_crawl_target = null
	_down_move = false
	_healer_claim = null
	_apply_wound_visuals()
	_spawn_floating_text("Dirawat +%d HP" % maxi(amount, 1), HEAL_TEXT_COLOR)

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
		# Look for a patient once per search tick, unless the village cannot pay the food.
		if _search_timer > SEARCH_INTERVAL - delta and not _cannot_afford_heal():
			_heal_patient = _find_patient()
			if _heal_patient != null:
				_heal_patient.set("_healer_claim", self)
				_heal_progress = 0.0
		if _heal_patient == null:
			return false
	# Patient got healed or died meanwhile: let go.
	if _heal_patient.get("is_wounded") != true or _heal_patient.get("_is_dead") == true:
		_release_patient()
		return false
	# Walk over (see _heal_velocity); once in reach, tend for HEAL_TIME and then heal.
	if global_position.distance_to(_heal_patient.global_position) <= HEAL_REACH:
		_heal_progress += delta
		sedang_aksi = true
		_face_towards(_heal_patient.global_position)
		if _heal_progress >= HEAL_TIME:
			# Villagers of the player's village pay the food from the player's stock -> GameManager.spend_resource.
			if is_recruited and not GameManager.spend_resource("makanan", HEAL_FOOD_COST):
				_release_patient()
				return false
			var patient: Node2D = _heal_patient
			_release_patient()
			patient.call("_recover", HEAL_HP)
			_spawn_floating_text("Merawat %s" % str(patient.get("npc_name")), HEAL_TEXT_COLOR)
			return false
	return true

## Walking velocity toward the patient; zero once in reach.
func _heal_velocity() -> Vector2:
	if not is_instance_valid(_heal_patient):
		return Vector2.ZERO
	var to_p: Vector2 = _heal_patient.global_position - global_position
	if to_p.length() <= HEAL_REACH:
		return Vector2.ZERO
	return to_p.normalized() * HEAL_WALK_SPEED

## Gives up the current patient (clears the claim on them) and ends the care pose.
func _release_patient() -> void:
	if is_instance_valid(_heal_patient) and _heal_patient.get("_healer_claim") == self:
		_heal_patient.set("_healer_claim", null)
	_heal_patient = null
	_heal_progress = 0.0
	sedang_aksi = false

## Nearest downed villager of the same village within HEAL_SEEK_RADIUS that no other healer has claimed; null when none.
func _find_patient() -> Node2D:
	var best: Node2D = null
	var best_d: float = HEAL_SEEK_RADIUS
	for other in get_tree().get_nodes_in_group("npc"):
		if other == self or not is_instance_valid(other) or other.get("is_wounded") != true:
			continue
		# Skip patients another healer already tends, and those of other villages (VillagerBonds.same_village).
		var claim: Variant = other.get("_healer_claim")
		if is_instance_valid(claim) and claim != self:
			continue
		# -> VillagerBonds.gd: same-village test.
		if not VillagerBonds.same_village(self, other):
			continue
		var d: float = global_position.distance_to((other as Node2D).global_position)
		if d < best_d:
			best_d = d
			best = other
	return best

## Recruited villagers' periodic work: adds 1 food (women, "Pemburu Ulung") or wood to the village stock via GameManager.add_resource, with a short action pose and floating text.
func _perform_village_contribution() -> void:
	sedang_aksi = true
	_update_visual()
	# Women and "Pemburu Ulung" bring food; the rest wood.
	var res_type: String = "makanan" if (gender == "perempuan" or trait_name == "Pemburu Ulung") else "kayu"
	# -> GameManager.gd: adds 1 to the village stock.
	GameManager.add_resource(res_type, 1)
	_spawn_floating_text("+1 %s (%s)" % [res_type.capitalize(), npc_name], Color("#86efac"))
	# Drop the action pose after 0.65 s.
	get_tree().create_timer(0.65).timeout.connect(func() -> void:
		if is_instance_valid(self):
			sedang_aksi = false
			_update_visual()
	)

## Turns the villager (and its sprite) toward [param target_pos] if it is farther than 1 px.
func _face_towards(target_pos: Vector2) -> void:
	var diff: Vector2 = target_pos - global_position
	if diff.length() > 1.0:
		_update_direction_from_vec(diff)
		_update_visual()

## Where this villager keeps to now: its home, or in a city where its day takes it
## (CityTraffic.routine_anchor), looked up again every 15 s.
func _routine_target() -> Vector2:
	var now: int = Time.get_ticks_msec()
	if now >= _routine_until:
		_routine_until = now + 15000
		var v: Dictionary = VillageDiplomacyManager.villages.get(str(get_meta("village_id", get_meta("home_village", ""))), {})
		_routine_pos = home_anchor_pos if v.is_empty() else CityTraffic.routine_anchor(get_tree(), int(v.get("era", 0)), home_anchor_pos, hash(npc_id), has_meta("pelajar"))
	return _routine_pos


## Sets [member arah_hadap] and the sprite flip from the direction vector [param v] (side, diagonal or straight up/down).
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

## Picks the sprite texture for facing, step, action pose, era and look; builds it with PixelArtFactory only when the cache has no entry.
func _update_visual() -> void:
	# Cache key: anything that changes the picture is part of it.
	var key: String = "%d_%s_%s_%d_%s_%d_%d" % [
		Rulesets.stamp, gender, arah_hadap, fase_langkah, str(sedang_aksi), GameManager.current_era, appearance.hash()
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
	_refresh_wound_overlay()

## Title for the NPC card, from [member relationship] (0..100); "Membencimu" below the refuse_below rule.
func get_relationship_title() -> String:
	if relationship >= 90: return "Kepercayaan Penuh"
	if relationship >= 70: return "Sahabat Erat"
	if relationship >= 45: return "Teman Baik"
	if relationship >= 20: return "Kenalan"
	if relationship < int(Rulesets.affection()["refuse_below"]): return "Membencimu"
	return "Orang Asing"

## Recruit chance in percent: 15 + 0.85 * relationship, 15..100.
func get_recruit_chance_percent() -> int:
	return clampi(15 + int(round(float(relationship) * 0.85)), 15, 100)

## Adds [param delta_rel] to the relationship (clamped), refreshes the label and shows "+n Hubungan" when positive. Used for chat, gifts and failed recruits.
func change_relationship(delta_rel: int) -> void:
	relationship = clampi(relationship + delta_rel, 0, 100)
	_refresh_nameplate()
	if delta_rel > 0:
		_spawn_floating_text("+%d Hubungan" % delta_rel, Color("#f472b6"))

## Affection moved by what the player did (PlayerAffection): shown over the head both ways.
func shift_affection(delta_rel: int) -> void:
	if delta_rel == 0 or _is_dead:
		return
	relationship += delta_rel
	_refresh_nameplate()
	# A moment later, so it does not sit on top of the hit or "membalas!" text.
	var line: String = "%+d Hubungan" % delta_rel
	var col: Color = Color("#f472b6") if delta_rel > 0 else DAMAGE_TEXT_COLOR
	get_tree().create_timer(0.45).timeout.connect(func() -> void:
		if is_instance_valid(self) and not _is_dead:
			_spawn_floating_text(line, col))

## True when this villager will not talk with the player (affection under refuse_below).
func refuses_player() -> bool:
	return relationship < int(Rulesets.affection()["refuse_below"])

## Revenge: a villager with a grudge whose affection is low goes for the player on sight.
func _check_revenge(delta: float, player: Node2D) -> void:
	_revenge_check -= delta
	if _revenge_check > 0.0:
		return
	_revenge_check = 0.5
	if is_wounded or is_fighting_player() or not GameManager.affection.has_grudge(self):
		return
	var cfg: Dictionary = Rulesets.affection()
	if relationship >= int(cfg["revenge_below"]):
		return
	if global_position.distance_to(player.global_position) > float(cfg["revenge_sight"]):
		return
	var shout: bool = not _avenging
	_avenging = true
	_engage_player(player)
	if shout:
		_spawn_floating_text("Pembunuh %s!" % GameManager.affection.grudge_for(self), DAMAGE_TEXT_COLOR)

## One chat: raises the relationship (more when the trait is "Ramah & Ceria"; less after a recent chat) and returns a random line for the villager's gender. Called by NPCDialogueUI.gd.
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

## Gives [param cost] of [param res_key] ("makanan" or kayu) from the player's stock for a relationship gain. Returns {"ok": bool, "msg": text}. Called by NPCDialogueUI.gd.
func interact_gift(res_key: String, cost: int = 3) -> Dictionary:
	if GameManager.get_resource(res_key) < cost:
		return { "ok": false, "msg": "Stok %s tidak cukup (butuh %d)." % [res_key.capitalize(), cost] }

	GameManager.spend_resource(res_key, cost)
	GameManager.resources_changed.emit()

	var gain: int = 18 if res_key == "makanan" else 15
	change_relationship(gain)
	var item_label: String = "bekal makanan hangat" if res_key == "makanan" else "tumpukan kayu pilihan"
	return {
		"ok": true,
		"msg": "%s menerima %s dengan gembira! (+%d Hubungan)" % [npc_name, item_label, gain]
	}

## True while this person walks with the player's wandering band (recruited, no village yet).
func is_following() -> bool:
	if not is_recruited or is_wounded or _is_dead:
		return false
	var order: String = str(info.get("band_order", ""))
	return order == "follow" or (order == "" and not GameManager.settled)


## Takes up the band order in info ("wait": stay at wait_pos; "" or "follow": back to the
## house, or to where it stood, once not following). Called by GameManager.order_band.
func apply_band_order() -> void:
	var order: String = str(info.get("band_order", ""))
	if order == "wait" and info.get("wait_pos") is Vector2:
		home_anchor_pos = info["wait_pos"]
	elif info.get("house_pos") is Vector2 and GameManager.settled:
		home_anchor_pos = (info["house_pos"] as Vector2) + Vector2(0.0, 40.0)
	elif order != "wait":
		home_anchor_pos = global_position


## Leaves any fight it is in (the player called the band back).
func stand_down() -> void:
	_fight_target = null
	_hunting = false


## Walks after the player, each follower to its own place in a loose ring behind them; one
## left far behind (the player travelled) catches up at once.
func _follow_velocity(_delta: float) -> Vector2:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not is_instance_valid(player):
		return Vector2.ZERO
	var s: Dictionary = GameManager.settlement_rules()
	var folk: Array[Node2D] = GameManager.followers()
	var slot: int = maxi(0, folk.find(self))
	var gap: float = float(s["follow_gap"])
	var ang: float = PI * 0.5 + (float(slot % 6) - 2.5) * 0.55
	var spot: Vector2 = player.global_position + Vector2.from_angle(ang) * (gap + 22.0 * float(slot / 6))
	var to_spot: Vector2 = spot - global_position
	if to_spot.length() > float(s["catch_up"]):
		global_position = spot
		return Vector2.ZERO
	if to_spot.length() < 14.0:
		return Vector2.ZERO
	var speed: float = float(s["follow_speed"]) * (1.0 if to_spot.length() > 90.0 else 0.6)
	return to_spot.normalized() * speed


## Leaves the village this person was born to and walks with the player: out of that
## village's entities (its respawn no longer frees or duplicates them), off its work.
func _join_band() -> void:
	for gname in get_groups():
		if str(gname).begins_with("village_entity_"):
			remove_from_group(gname)
	for c in get_children():
		if c.get("village_id") != null and str(c.get("village_id")) != "":
			c.queue_free()   # the old village's worker
	var scene_root: Node = get_tree().current_scene
	if scene_root != null and get_parent() != scene_root:
		reparent(scene_root)   # chunks unload; the band goes on


## Tries to recruit this villager: chiefs refuse; otherwise a roll against [method get_recruit_chance_percent]. On success becomes a follower or village member and emits GameManager.villagers_changed. Returns {"success": bool, "msg": text}.
func attempt_recruit() -> Dictionary:
	if is_recruited:
		return { "success": true, "msg": "%s sudah bersamamu!" % npc_name }
	if bool(info.get("is_village_chief", false)):
		return { "success": false, "msg": "%s: \"Aku kepala desa ini. Aku tidak bisa meninggalkan orang-orangku.\"" % npc_name }

	# Roll 1..100 against the recruit chance.
	var chance: int = get_recruit_chance_percent()
	var roll: int = randi_range(1, 100)
	if roll <= chance:
		is_recruited = true
		relationship = maxi(relationship, 60)
		# Recruited: leaves its birth village and joins the player's band.
		_join_band()
		_refresh_nameplate()
		var joined: String = "Bergabung ke Desa!" if GameManager.settled else "Menjadi Pengikut!"
		_spawn_floating_text(joined, Color("#facc15"))
		GameManager.villagers_changed.emit()
		# Message depends on whether the player has settled in a village.
		var msg: String = ("Berhasil! %s pindah ke Desa %s dan siap membantu." % [npc_name, GameManager.settlement_name]) \
			if GameManager.settled else \
			("Berhasil! %s kini menjadi pengikutmu dan akan berjalan bersamamu ke mana pun." % npc_name)
		return {"success": true, "msg": msg}
	else:
		change_relationship(3)
		return {
			"success": false,
			"msg": "%s: \"Aku masih ragu untuk menetap di sini (Peluang %d%%). Mari lebih akrab dulu!\" (+3 Rel)" % [npc_name, chance]
		}

## Shows [param txt] in colour [param col] above the villager; it rises 22 px and fades out in under a second, then frees itself.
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
