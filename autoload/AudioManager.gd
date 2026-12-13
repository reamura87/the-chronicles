extends Node
## Procedural, era-adaptive audio: every sound is synthesised in code at 22050 Hz mono (no audio files needed) and
## cached. Music is a 4-era soundtrack plus a menu theme; effects use resonant filters, modal synthesis (wood, stone,
## metal) and formant voices for animals. Files in res://audio/ win over synthesis: bgm_<key>.ogg|mp3|wav, amb_water.*
## and sfx_<name>_e<era>.wav|ogg. [M] mutes everything.
##
## Runs as: autoload "AudioManager" (project.godot), also in group "audio_manager" so scenes find it without the global name.
## Uses: GameManager (current_era, resources, is_dead and the signals era_upgraded, resources_changed, player_died,
## player_respawned, home_tent_changed, npc_interaction_requested), the world_manager node (water tiles), groups
## "player", "gatherable" and "fauna".
## Used by: Chief.gd (play_sfx via group), Fauna.gd (cries via group), GameSettings.gd and display_setting.gd (volume, mute).
## Add here: new sound effects (add the key to SFX_DURATIONS and SFX_PEAKS and PREBUILD_KEYS, write _sfx_<name> and
## add a match arm in _synthesize_era_sfx), new music, volume or mute rules, new automatic sounds.
## Not here: when a sound is requested by gameplay -> the calling script (e.g. Chief.gd); the settings sliders ->
## scenes/ui/GameSettings.gd.

## Sample rate of every synthesised sound, in Hz.
const MIX_RATE: int = 22050
## Number of AudioStreamPlayers used round-robin for effects (max simultaneous SFX).
const SFX_POOL_SIZE: int = 12

## Minimum gap between two plays of the same sound, in real milliseconds.
const SFX_MIN_GAP_MS: int = 70
## Animal cries: the same species at most once per this gap (alert, bite, hurt and ambient alike).
const FAUNA_SPECIES_GAP_MS: int = 600
## Animal cries: any two cries, whatever the species, at least this far apart.
const FAUNA_ANY_GAP_MS: int = 250
## Seconds between ambient cries. One nearby animal is picked each time, not one per animal.
const FAUNA_AMBIENT_INTERVAL_MIN: float = 9.0
const FAUNA_AMBIENT_INTERVAL_MAX: float = 18.0
## Sounds placed in the world (animals, villagers at work) are heard at full volume up to
## HEAR_NEAR world pixels from the player, then fade smoothly (quadratic in amplitude) to
## silence at HEAR_FAR. The camera zoom is 2, so HEAR_FAR is a little past the screen edge.
const HEAR_NEAR: float = 70.0
const HEAR_FAR: float = 600.0
## Placed sounds quieter than this are not played at all.
const HEAR_MIN_DB: float = -36.0
## Animal cries sit this far under the other sounds in the mix.
const FAUNA_DB: float = -5.0
## Animal voices are low-passed at this frequency, so cries are soft rather than shrill.
const FAUNA_LOWPASS_HZ: float = 2600.0

## Sound keys built ahead of time for the current era (one per physics frame) so first plays do not hitch.
const PREBUILD_KEYS: Array[String] = [
	"chop_hit", "chop", "mine_hit", "mine", "forage", "build",
	"swing", "step", "step_water", "ui_click", "era_up", "dialogue", "hurt",
	"death", "respawn", "claim_home", "punch", "crawl",
	"fauna_ayam", "fauna_kelinci", "fauna_rusa", "fauna_babi", "fauna_serigala", "fauna_harimau"
]

## Length in seconds of each synthesised sound key; unknown keys default to 0.3.
const SFX_DURATIONS: Dictionary = {
	"era_up": 1.45, "death": 0.95, "fauna_serigala": 0.95, "fauna_harimau": 0.85,
	"chop": 0.95, "respawn": 0.9, "claim_home": 0.9, "fauna_rusa": 0.6,
	"fauna_babi": 0.6, "build": 0.5, "fauna_ayam": 0.46, "forage": 0.4,
	"dialogue": 0.4, "fauna_kelinci": 0.34, "chop_hit": 0.34, "mine_hit": 0.34,
	"mine": 0.34, "step_water": 0.3, "hurt": 0.3, "swing": 0.28,
	"step": 0.2, "ui_click": 0.18, "punch": 0.24, "crawl": 0.34
}

## Peak amplitude (0..1) each sound is normalised to: the relative loudness between SFX.
const SFX_PEAKS: Dictionary = {
	"step": 0.30, "step_water": 0.36, "ui_click": 0.32, "swing": 0.34,
	"forage": 0.40, "chop_hit": 0.55, "chop": 0.58, "mine_hit": 0.52,
	"mine": 0.52, "build": 0.52, "hurt": 0.50, "death": 0.55,
	"dialogue": 0.36, "respawn": 0.45, "claim_home": 0.45, "era_up": 0.58,
	"fauna_ayam": 0.30, "fauna_kelinci": 0.26, "fauna_rusa": 0.34,
	"punch": 0.62, "crawl": 0.26, "fauna_babi": 0.36, "fauna_serigala": 0.38,
	"fauna_harimau": 0.44
}

# ---- Volume state (set from GameSettings.gd through the setters below) ----
## Music volume, 0..1.
var bgm_volume_linear: float = 0.28
## Effects volume, 0..1.
var sfx_volume_linear: float = 1.0
## True while all audio is muted ([M] or toggle_mute).
var is_muted: bool = false

# ---- Music crossfade ----
## One of two music players; they swap on every track change to crossfade.
var _bgm_player_a: AudioStreamPlayer
## The other music player.
var _bgm_player_b: AudioStreamPlayer
## True when player A is the one currently carrying the music.
var _active_bgm_is_a: bool = true
## Key of the track playing ("menu", "era_0".."era_3"); "" before the first.
var _current_bgm_key: String = ""
## Running crossfade tween, killed when a new track starts.
var _bgm_fade_tween: Tween

# ---- Water ambience near rivers, lakes and waterfalls ----
## Player of the looping water sound; its volume follows the distance to water.
var _water_player: AudioStreamPlayer
## Volume (dB) the water loop is fading toward; -80 = silent.
var _water_target_db: float = -80.0
## Seconds since the last scan for nearby water (scans run every 0.25 s).
var _water_scan_timer: float = 0.0

# ---- Effects ----
## Effect players used round-robin.
var _sfx_pool: Array[AudioStreamPlayer] = []
## Index of the next pool player to use.
var _sfx_cursor: int = 0
## Sound key -> time (ms) it last played; used to drop repeats inside SFX_MIN_GAP_MS.
var _sfx_last_play_ms: Dictionary = {}
## Time (ms) of the last animal cry of any species (FAUNA_ANY_GAP_MS).
var _fauna_last_play_ms: int = -1000000

# ---- Caches ----
## Track key -> built or loaded music stream.
var _bgm_cache: Dictionary = {}
## "<name>_e<era>" -> built or loaded effect stream.
var _sfx_cache: Dictionary = {}
## Pending [sound key, era] pairs to build, one per physics frame.
var _prebuild_queue: Array = []

# ---- World tracking (to detect entering / leaving the world and era changes) ----
## Whether a player node existed last frame.
var _was_in_world: bool = false
## Era (0..3) the music and prebuilt sounds were last set for; -1 outside the world.
var _last_era: int = -1

## Player position last frame (px), for footstep distance.
var _last_player_pos: Vector2 = Vector2.ZERO
## False until _last_player_pos holds a valid sample.
var _has_last_player_pos: bool = false
## Distance walked since the last footstep (px); a step plays at 36 px.
var _step_dist_accum: float = 0.0
## Whether the player was mid-action last frame (to play the swing once per action).
var _was_acting: bool = false

## Resource node instance id -> last seen hp; a drop means it was hit, so its hit sound plays.
var _tracked_res_hp: Dictionary = {}
## Copy of GameManager.resources at the last resources_changed signal.
var _prev_resources: Dictionary = { "kayu": 0, "makanan": 0, "batu": 0 }
## Set on an era upgrade so the next resources_changed signal is skipped.
var _ignore_next_res_signal: bool = false
## Seconds until the next ambient animal cry.
var _fauna_voice_timer: float = 1.2

## Names the node and joins group "audio_manager" before any other script runs.
func _enter_tree() -> void:
	name = "AudioManager"
	add_to_group("audio_manager")

## Builds the players, hooks game signals and every UI button, prebuilds era-0 sounds and starts the menu music.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_audio_players()
	_connect_game_signals()
	get_tree().node_added.connect(_on_node_added)
	_hook_existing_buttons(get_tree().root)

	_prebuild_era_sfx(0)
	_init_water_ambience()
	play_bgm("menu")

## Creates the two music players, the water player and the SFX pool as children (all on the Master bus).
func _setup_audio_players() -> void:
	_bgm_player_a = AudioStreamPlayer.new()
	_bgm_player_a.name = "BGMPlayerA"
	_bgm_player_a.bus = &"Master"
	_bgm_player_a.volume_db = linear_to_db(bgm_volume_linear)
	add_child(_bgm_player_a)

	_bgm_player_b = AudioStreamPlayer.new()
	_bgm_player_b.name = "BGMPlayerB"
	_bgm_player_b.bus = &"Master"
	_bgm_player_b.volume_db = -80.0
	add_child(_bgm_player_b)

	_water_player = AudioStreamPlayer.new()
	_water_player.name = "WaterAmbiencePlayer"
	_water_player.bus = &"Master"
	_water_player.volume_db = -80.0
	add_child(_water_player)

	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SFXPlayer_%d" % i
		p.bus = &"Master"
		p.volume_db = linear_to_db(sfx_volume_linear)
		add_child(p)
		_sfx_pool.append(p)

## Loads res://audio/amb_water.* if present, otherwise synthesises the water loop.
func _init_water_ambience() -> void:
	var stream: AudioStream = null
	for ext in ["ogg", "mp3", "wav"]:
		var custom_path: String = "res://audio/amb_water.%s" % ext
		if ResourceLoader.exists(custom_path):
			stream = load(custom_path) as AudioStream
			break
	if not stream:
		stream = _synthesize_water_ambient_loop()
	_water_player.stream = stream

## -> GameManager.gd: connects era, resource, death, respawn, home and NPC-talk signals to sounds (each checked with has_signal).
func _connect_game_signals() -> void:
	if not is_instance_valid(GameManager):
		return
	for sig_name in ["era_upgraded", "era_changed"]:
		if GameManager.has_signal(sig_name):
			GameManager.connect(sig_name, _on_era_upgraded)
	if GameManager.has_signal("resources_changed"):
		GameManager.resources_changed.connect(_on_resources_changed)
	if GameManager.has_signal("player_died"):
		GameManager.player_died.connect(func() -> void: play_sfx("death", 1.0, 3.0))
	if GameManager.has_signal("player_respawned"):
		GameManager.player_respawned.connect(func() -> void: play_sfx("respawn", 1.0, 2.0))
	if GameManager.has_signal("home_tent_changed"):
		GameManager.home_tent_changed.connect(func(has_home: bool, _pos: Vector2) -> void:
			if has_home:
				play_sfx("claim_home", 1.0, 2.0)
		)
	if GameManager.has_signal("npc_interaction_requested"):
		GameManager.npc_interaction_requested.connect(func(_npc: Node) -> void:
			play_sfx("dialogue", 1.0, 2.0)
		)

## [M] toggles mute, unless a text field has focus.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is LineEdit or focus_owner is TextEdit:
			return
		if event.keycode == KEY_M:
			toggle_mute()

## Each physics frame: advances the sound prebuild queue, detects entering/leaving the world and era changes (switching music), then, while alive in the world, updates water ambience, footsteps, resource-hit sounds and ambient animal cries.
func _physics_process(delta: float) -> void:
	_process_prebuild_queue()

	var player := get_tree().get_first_node_in_group("player") as Node2D
	var in_world: bool = is_instance_valid(player)
	# -> GameManager.gd: current era, clamped to the four sound sets.
	var era: int = clampi(int(GameManager.current_era) if is_instance_valid(GameManager) else 0, 0, 3)

	if in_world and not _was_in_world:
		_last_era = era
		_has_last_player_pos = false
		_step_dist_accum = 0.0
		_tracked_res_hp.clear()
		if is_instance_valid(GameManager):
			_prev_resources = GameManager.resources.duplicate(true)
		_prebuild_era_sfx(era)
		play_bgm("era_%d" % era)
	elif not in_world and _was_in_world:
		_last_era = -1
		_has_last_player_pos = false
		_tracked_res_hp.clear()
		if is_instance_valid(_water_player) and _water_player.playing:
			_water_player.stop()
		play_bgm("menu")
	elif in_world and era != _last_era:
		_last_era = era
		_prebuild_era_sfx(era)
		play_bgm("era_%d" % era)

	_was_in_world = in_world

	if not in_world:
		return

	# world_manager node: tile data for water detection.
	var wm := get_tree().get_first_node_in_group("world_manager")

	_water_scan_timer += delta
	if _water_scan_timer >= 0.25:
		_water_scan_timer = 0.0
		_update_water_ambience_target(player, wm)
	_smooth_water_ambience_volume(delta)

	if is_instance_valid(GameManager) and bool(GameManager.is_dead):
		return

	_monitor_player_physics(player, wm)
	_monitor_nearby_resources(player)

	_fauna_voice_timer -= delta
	if _fauna_voice_timer <= 0.0:
		_fauna_voice_timer = randf_range(FAUNA_AMBIENT_INTERVAL_MIN, FAUNA_AMBIENT_INTERVAL_MAX)
		_trigger_nearby_fauna_voice(player)

## Plays the swing sound when the player starts an action (Chief.gd "sedang_aksi") and a footstep (land or water) every 36 px walked.
func _monitor_player_physics(player: Node2D, wm: Node) -> void:
	var acting: bool = bool(player.get("sedang_aksi")) if "sedang_aksi" in player else false
	if acting and not _was_acting:
		play_sfx("swing", randf_range(0.95, 1.06), 3.0)
	_was_acting = acting

	var cur_pos: Vector2 = player.global_position
	if not _has_last_player_pos:
		_last_player_pos = cur_pos
		_has_last_player_pos = true
		return

	var step_delta: float = cur_pos.distance_to(_last_player_pos)
	_last_player_pos = cur_pos

	if step_delta > 0.35 and step_delta < 60.0:
		_step_dist_accum += step_delta
		if _step_dist_accum >= 36.0:
			_step_dist_accum = 0.0
			# Water check: tile in wm.water_cells, or a water code from wm._classify_tile (4-6, 11-13) -> world_manager script.
			var on_water: bool = false
			if is_instance_valid(wm):
				var tx: int = int(floor(cur_pos.x / 16.0))
				var ty: int = int(floor(cur_pos.y / 16.0))
				if "water_cells" in wm and wm.water_cells.has(Vector2i(tx, ty)):
					on_water = true
				elif wm.has_method("_classify_tile"):
					var c_code: int = int(wm._classify_tile(tx, ty))
					if c_code in [4, 5, 6, 11, 12, 13]:
						on_water = true
			if on_water:
				play_sfx("step_water", randf_range(0.92, 1.10), 3.5)
			else:
				play_sfx("step", randf_range(0.90, 1.12), 4.0)
	elif step_delta <= 0.1:
		_step_dist_accum = 24.0

## Watches gatherable nodes within 135 px of [param player]; when one loses hp, plays the matching hit sound at its position (stone, food or wood; the felling sound when hp reaches 0).
func _monitor_nearby_resources(player: Node2D) -> void:
	var p_pos: Vector2 = player.global_position
	var seen: Dictionary = {}

	for res in get_tree().get_nodes_in_group("gatherable"):
		if not is_instance_valid(res) or res.is_queued_for_deletion() or not (res is Node2D):
			continue
		var r_node := res as Node2D
		if r_node.global_position.distance_to(p_pos) > 135.0:
			continue

		var oid: int = r_node.get_instance_id()
		seen[oid] = true

		var cur_hp: int = -1
		if "current_hp" in r_node:
			cur_hp = int(r_node.get("current_hp"))
		elif r_node.has_meta("hp"):
			cur_hp = int(r_node.get_meta("hp"))

		if cur_hp >= 0:
			if _tracked_res_hp.has(oid) and cur_hp < int(_tracked_res_hp[oid]):
				var r_type: String = str(r_node.get("resource_type")) if "resource_type" in r_node else "kayu"
				var r_pos: Vector2 = r_node.global_position
				if r_type == "batu":
					play_sfx_at("mine_hit", r_pos, randf_range(0.93, 1.07), 4.0)
				elif r_type == "makanan":
					play_sfx_at("forage", r_pos, randf_range(0.95, 1.10), 3.5)
				else:
					if cur_hp <= 0:
						play_sfx_at("chop", r_pos, randf_range(0.94, 1.06), 4.5)
					else:
						play_sfx_at("chop_hit", r_pos, randf_range(0.92, 1.08), 4.5)
			_tracked_res_hp[oid] = cur_hp

	for old_id in _tracked_res_hp.keys():
		if not seen.has(old_id):
			_tracked_res_hp.erase(old_id)

## Keeps [member _prev_resources] in sync with GameManager; it makes no sound itself (harvest sounds are played where the node stands).
func _on_resources_changed() -> void:
	if not is_instance_valid(GameManager):
		return
	var cur: Dictionary = GameManager.resources
	var d_kayu: int = int(cur.get("kayu", 0)) - int(_prev_resources.get("kayu", 0))
	var d_makanan: int = int(cur.get("makanan", 0)) - int(_prev_resources.get("makanan", 0))
	var d_batu: int = int(cur.get("batu", 0)) - int(_prev_resources.get("batu", 0))
	_prev_resources = cur.duplicate(true)

	if _ignore_next_res_signal:
		_ignore_next_res_signal = false
		return

	# No sound here: the harvested node plays its own sound where it stands (play_sfx_at).
	# Playing one per stockpile gain made villagers' work far away sound like it was next
	# to the player.
	if d_kayu > 0 or d_batu > 0 or d_makanan > 0:
		return

## Picks one animal within HEAR_FAR of [param player] (group "fauna", property species_id) and plays its cry at its position.
func _trigger_nearby_fauna_voice(player: Node2D) -> void:
	var p_pos: Vector2 = player.global_position
	var nearby: Array[Dictionary] = []

	for f in get_tree().get_nodes_in_group("fauna"):
		if not is_instance_valid(f) or f.is_queued_for_deletion() or not (f is Node2D):
			continue
		var f_node := f as Node2D
		var d: float = f_node.global_position.distance_to(p_pos)
		if d < HEAR_FAR and "species_id" in f_node:
			nearby.append({ "species": str(f_node.get("species_id")).to_lower(), "pos": f_node.global_position })

	if nearby.is_empty():
		return

	var chosen: Dictionary = nearby[randi() % nearby.size()]
	play_sfx_at("fauna_" + str(chosen["species"]), chosen["pos"], randf_range(0.92, 1.10), FAUNA_DB)

## Every 0.25 s: scans a 12-tile radius for water and sets the target volume by the nearest water tile, louder near waterfalls; silent when muted.
func _update_water_ambience_target(player: Node2D, wm: Node) -> void:
	if is_muted or sfx_volume_linear <= 0.001 or not is_instance_valid(wm):
		_water_target_db = -80.0
		return

	var has_water_dict: bool = ("water_cells" in wm)
	var has_classifier: bool = wm.has_method("_classify_tile")
	if not has_water_dict and not has_classifier:
		_water_target_db = -80.0
		return

	var p_pos: Vector2 = player.global_position
	var p_tx: int = int(floor(p_pos.x / 16.0))
	var p_ty: int = int(floor(p_pos.y / 16.0))

	var min_dist_sq: int = 999999
	var near_waterfall: bool = false
	var scan_r: int = 12

	for dy in range(-scan_r, scan_r + 1):
		for dx in range(-scan_r, scan_r + 1):
			var d2: int = dx * dx + dy * dy
			if d2 >= min_dist_sq or d2 > scan_r * scan_r:
				continue
			var cell := Vector2i(p_tx + dx, p_ty + dy)
			var is_w: bool = false
			if has_water_dict and wm.water_cells.has(cell):
				is_w = true
			elif has_classifier:
				var c_code: int = int(wm._classify_tile(cell.x, cell.y))
				if c_code in [4, 5, 6, 11, 12, 13]:
					is_w = true

			if is_w:
				min_dist_sq = d2
				if has_classifier:
					var code: int = int(wm._classify_tile(cell.x, cell.y))
					if code in [11, 12]:
						near_waterfall = true

	if min_dist_sq <= scan_r * scan_r:
		var dist_tiles: float = sqrt(float(min_dist_sq))
		var proximity: float = clampf(1.0 - (dist_tiles / float(scan_r)), 0.0, 1.0)
		var boost: float = 0.08 if near_waterfall else 0.0
		var gain: float = clampf((proximity * 0.16 + boost) * sfx_volume_linear, 0.001, 0.22)
		_water_target_db = linear_to_db(gain)
	else:
		_water_target_db = -80.0

## Fades the water loop toward its target volume and starts/stops playback as needed.
func _smooth_water_ambience_volume(delta: float) -> void:
	if not is_instance_valid(_water_player):
		return
	if _water_target_db > -65.0:
		if not _water_player.playing:
			_water_player.volume_db = -55.0
			_water_player.play()
		_water_player.volume_db = lerpf(_water_player.volume_db, _water_target_db, clampf(delta * 4.0, 0.0, 1.0))
	else:
		if _water_player.playing:
			_water_player.volume_db = lerpf(_water_player.volume_db, -80.0, clampf(delta * 3.0, 0.0, 1.0))
			if _water_player.volume_db <= -70.0:
				_water_player.stop()

# ---- Public controls: music, sound effects, volume ----
## Sets music volume to [param linear_val] (0..1); called by GameSettings.gd.
func set_bgm_volume(linear_val: float) -> void:
	bgm_volume_linear = clampf(linear_val, 0.0, 1.0)
	_apply_volume_levels()

## Sets effects volume to [param linear_val] (0..1); called by GameSettings.gd.
func set_sfx_volume(linear_val: float) -> void:
	sfx_volume_linear = clampf(linear_val, 0.0, 1.0)
	_apply_volume_levels()

## Flips is_muted and reapplies volumes.
func toggle_mute() -> void:
	is_muted = not is_muted
	_apply_volume_levels()

## Pushes the current volume and mute state to the music and effect players; stops the water loop when muted.
func _apply_volume_levels() -> void:
	var target_bgm_db: float = -80.0 if (is_muted or bgm_volume_linear <= 0.001) else linear_to_db(bgm_volume_linear)
	var target_sfx_db: float = -80.0 if (is_muted or sfx_volume_linear <= 0.001) else linear_to_db(sfx_volume_linear)

	var active_p: AudioStreamPlayer = _bgm_player_a if _active_bgm_is_a else _bgm_player_b
	if is_instance_valid(active_p):
		active_p.volume_db = target_bgm_db

	if is_muted and is_instance_valid(_water_player) and _water_player.playing:
		_water_player.stop()

	for p in _sfx_pool:
		if is_instance_valid(p):
			p.volume_db = target_sfx_db

## Crossfades (1.15 s) to the music for [param track_key] ("menu", "era_0".."era_3"); does nothing if it is already playing.
func play_bgm(track_key: String) -> void:
	if _current_bgm_key == track_key:
		return
	_current_bgm_key = track_key

	var stream: AudioStream = _get_or_build_bgm(track_key)
	if not stream:
		return

	var incoming: AudioStreamPlayer = _bgm_player_b if _active_bgm_is_a else _bgm_player_a
	var outgoing: AudioStreamPlayer = _bgm_player_a if _active_bgm_is_a else _bgm_player_b
	_active_bgm_is_a = not _active_bgm_is_a

	incoming.stream = stream
	incoming.volume_db = -45.0
	incoming.play()

	var target_db: float = -80.0 if (is_muted or bgm_volume_linear <= 0.001) else linear_to_db(bgm_volume_linear)
	if is_instance_valid(_bgm_fade_tween):
		_bgm_fade_tween.kill()

	_bgm_fade_tween = create_tween().set_parallel(true)
	_bgm_fade_tween.tween_property(incoming, "volume_db", target_db, 1.15).set_trans(Tween.TRANS_SINE)
	if outgoing.playing:
		_bgm_fade_tween.tween_property(outgoing, "volume_db", -50.0, 1.15).set_trans(Tween.TRANS_SINE)
		_bgm_fade_tween.chain().tween_callback(outgoing.stop)

## Plays effect [param sfx_name] for the current era at [param pitch_scale] with [param db_offset] added to the volume.
## Skips when muted, when the same sound played less than SFX_MIN_GAP_MS ago, or when an animal cry is too close to another.
## Used for sounds made by the player; use [method play_sfx_at] for sounds located in the world.
func play_sfx(sfx_name: String, pitch_scale: float = 1.0, db_offset: float = 0.0) -> void:
	if is_muted or sfx_volume_linear <= 0.001:
		return

	var now_ms: int = Time.get_ticks_msec()
	var is_fauna: bool = sfx_name.begins_with("fauna_")
	var min_gap_ms: int = FAUNA_SPECIES_GAP_MS if is_fauna else SFX_MIN_GAP_MS
	if is_fauna and (now_ms - _fauna_last_play_ms) < FAUNA_ANY_GAP_MS:
		return
	if _sfx_last_play_ms.has(sfx_name) and (now_ms - int(_sfx_last_play_ms[sfx_name])) < min_gap_ms:
		return
	_sfx_last_play_ms[sfx_name] = now_ms
	if is_fauna:
		_fauna_last_play_ms = now_ms

	var era: int = clampi(int(GameManager.current_era) if is_instance_valid(GameManager) else 0, 0, 3)
	var stream: AudioStream = _get_or_build_sfx(sfx_name, era)
	if not stream:
		return

	var player: AudioStreamPlayer = _sfx_pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % SFX_POOL_SIZE
	player.stop()
	player.stream = stream
	player.pitch_scale = pitch_scale
	player.volume_db = linear_to_db(sfx_volume_linear) + db_offset
	player.play()

## Gain in dB for a sound [param dist] world pixels from the listener: 0 dB up to [param near],
## then the amplitude falls as (1 - t)^2 to silence at [param far] (-80 dB at and past it).
static func distance_db(dist: float, near: float = HEAR_NEAR, far: float = HEAR_FAR) -> float:
	if dist >= far:
		return -80.0
	var t: float = clampf((dist - near) / maxf(1.0, far - near), 0.0, 1.0)
	var g: float = (1.0 - t) * (1.0 - t)
	return maxf(-80.0, linear_to_db(g))

## Plays [param sfx_name] as if it came from [param world_pos]: quieter the further it is from
## the player, not at all past HEAR_FAR. Sounds made by the player use [method play_sfx].
func play_sfx_at(sfx_name: String, world_pos: Vector2, pitch_scale: float = 1.0, db_offset: float = 0.0) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not is_instance_valid(player):
		return
	var falloff: float = distance_db(world_pos.distance_to(player.global_position))
	if falloff <= HEAR_MIN_DB:
		return
	play_sfx(sfx_name, pitch_scale, falloff + db_offset)

## Era change: prebuilds the new era's sounds, plays the era-up jingle and switches music.
func _on_era_upgraded(_arg1 = null) -> void:
	var new_era: int = clampi(int(GameManager.current_era), 0, 3)
	if new_era == _last_era:
		return
	_ignore_next_res_signal = true
	_last_era = new_era
	_prebuild_era_sfx(new_era)
	play_sfx("era_up", 1.0, 3.0)
	play_bgm("era_%d" % new_era)

## Hooks the click sound onto every BaseButton that enters the tree.
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var btn := node as BaseButton
		if not btn.pressed.is_connected(_on_any_ui_button_pressed):
			btn.pressed.connect(_on_any_ui_button_pressed)

## Hooks buttons that already exist below [param root] (run once at startup).
func _hook_existing_buttons(root: Node) -> void:
	if not is_instance_valid(root):
		return
	if root is BaseButton:
		_on_node_added(root)
	for child in root.get_children():
		_hook_existing_buttons(child)

## Plays the UI click for any hooked button.
func _on_any_ui_button_pressed() -> void:
	play_sfx("ui_click", randf_range(0.97, 1.04), 0.0)

# ---- Music and water-ambience generators (synthesised, 22050 Hz mono) ----
## Returns the music stream for [param track_key]: a custom file from res://audio/ if present, otherwise a synthesised track (cached).
func _get_or_build_bgm(track_key: String) -> AudioStream:
	if _bgm_cache.has(track_key):
		return _bgm_cache[track_key]

	for ext in ["ogg", "mp3", "wav"]:
		var custom_path: String = "res://audio/bgm_%s.%s" % [track_key, ext]
		if ResourceLoader.exists(custom_path):
			var loaded := load(custom_path) as AudioStream
			if loaded:
				_bgm_cache[track_key] = loaded
				return loaded

	var stream: AudioStreamWAV
	match track_key:
		"menu":
			stream = _synthesize_menu_bgm()
		"era_0":
			stream = _synthesize_era0_stone_age_bgm()
		"era_1":
			stream = _synthesize_era1_neolithic_bgm()
		"era_2":
			stream = _synthesize_era2_bronze_age_bgm()
		"era_3":
			stream = _synthesize_era3_iron_kingdom_bgm()
		_:
			stream = _synthesize_era0_stone_age_bgm()

	_bgm_cache[track_key] = stream
	return stream

## Packs float [param samples] into a mono 16-bit AudioStreamWAV, lightly low-passed, looping when [param loop]. Used for music and water ambience; effects use [method _pack_sfx].
func _pack_pcm16_loop(samples: PackedFloat32Array, loop: bool = true) -> AudioStreamWAV:
	var filtered := PackedFloat32Array()
	filtered.resize(samples.size())
	var prev: float = 0.0
	for i in range(samples.size()):
		prev = lerpf(prev, samples[i], 0.85)
		filtered[i] = clampf(prev, -0.98, 0.98)

	var bytes := PackedByteArray()
	bytes.resize(filtered.size() * 2)
	for i in range(filtered.size()):
		var s16: int = clampi(int(filtered[i] * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, s16)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = filtered.size()
	else:
		wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav

## 4 s looping water sound: band-filtered noise with slow swells plus small bubbles (fixed seed).
func _synthesize_water_ambient_loop() -> AudioStreamWAV:
	var dur: float = 4.0
	var count: int = int(dur * float(MIX_RATE))
	var buf := PackedFloat32Array()
	buf.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260513

	var inv_sr: float = 1.0 / float(MIX_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0

	for i in range(count):
		var t: float = float(i) * inv_sr
		var white: float = rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, white, 0.12)
		lp2 = lerpf(lp2, lp1, 0.06)
		var band: float = lp1 - lp2

		var wave1: float = 0.72 + 0.28 * sin(TAU * 0.5 * t)
		var wave2: float = 0.78 + 0.22 * sin(TAU * 1.25 * t + 1.1)
		var flow: float = band * 1.20 * wave1 * wave2 + lp2 * 0.24

		var bubble_phase: float = fposmod(t * 5.0, 1.0)
		var bubble_idx: int = int(t * 5.0)
		var b_freq: float = 720.0 + float((bubble_idx * 173) % 980) + bubble_phase * 460.0
		var bubble: float = sin(TAU * b_freq * bubble_phase * 0.15) * exp(-bubble_phase * 14.0) * 0.10

		buf[i] = flow + bubble

	return _pack_pcm16_loop(buf, true)

## Adds one note into [param buf] from [param start_sec] for [param dur_sec] at [param freq] Hz and amplitude [param amp]. [param inst] picks the instrument: bone_flute, wood_marimba, bronze_saron, royal_gong, kecapi_pluck, tribal_drum, or a soft pad by default.
func _mix_note(buf: PackedFloat32Array, start_sec: float, dur_sec: float, freq: float, amp: float, inst: String) -> void:
	if freq <= 1.0:
		return
	var start_idx: int = maxi(0, int(start_sec * float(MIX_RATE)))
	var len_idx: int = int(dur_sec * float(MIX_RATE))
	var end_idx: int = mini(buf.size(), start_idx + len_idx)
	var inv_sr: float = 1.0 / float(MIX_RATE)

	for i in range(start_idx, end_idx):
		var t: float = float(i - start_idx) * inv_sr
		var norm: float = float(i - start_idx) / maxf(1.0, float(len_idx))
		var val: float = 0.0

		match inst:
			"bone_flute":
				var env: float = sin(minf(1.0, norm * 4.5) * PI * 0.5) * pow(1.0 - norm, 0.65)
				var vib: float = sin(TAU * 4.8 * t) * 2.2
				var ph: float = TAU * (freq + vib) * t
				val = (sin(ph) * 0.72 + sin(ph * 2.0) * 0.16 + sin(ph * 3.0) * 0.06) * env
			"wood_marimba":
				var env_m: float = minf(1.0, t * 90.0) * exp(-t * 5.2)
				var ph_m: float = TAU * freq * t
				val = (sin(ph_m) * 0.78 + sin(ph_m * 4.0) * 0.22 * exp(-t * 16.0)) * env_m
			"bronze_saron":
				var env_b: float = minf(1.0, t * 110.0) * exp(-t * 2.3)
				var ph_b: float = TAU * freq * t
				val = (sin(ph_b) * 0.65 + sin(ph_b * 2.0) * 0.22 + sin(ph_b * 2.756) * 0.14 * exp(-t * 4.5)) * env_b
			"royal_gong":
				var env_g: float = sin(minf(1.0, t * 6.0) * PI * 0.5) * exp(-t * 0.75)
				var beat: float = 1.0 + 0.16 * sin(TAU * 2.4 * t)
				var ph_g: float = TAU * freq * t
				val = (sin(ph_g) * 0.75 + sin(ph_g * 2.0) * 0.20) * env_g * beat
			"kecapi_pluck":
				var env_k: float = minf(1.0, t * 120.0) * exp(-t * 3.4)
				var ph_k: float = TAU * freq * t
				val = (sin(ph_k) * 0.62 + sin(ph_k * 2.0) * 0.26 + sin(ph_k * 3.0) * 0.12) * env_k
			"tribal_drum":
				var env_d: float = minf(1.0, t * 140.0) * exp(-t * 9.5)
				var f_sweep: float = freq * (1.0 + 0.65 * exp(-t * 28.0))
				val = sin(TAU * f_sweep * t) * env_d
			_:
				var env_p: float = sin(norm * PI)
				val = (sin(TAU * freq * t) * 0.75 + sin(TAU * freq * 1.5 * t) * 0.25) * env_p

		buf[i] += val * amp

## 12.8 s menu theme: slow pad chords with a bone-flute melody.
func _synthesize_menu_bgm() -> AudioStreamWAV:
	var dur: float = 12.8
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))

	var chords: Array[Array] = [
		[146.83, 220.00, 293.66],
		[164.81, 246.94, 329.63],
		[185.00, 220.00, 369.99],
		[146.83, 220.00, 329.63]
	]
	for c_idx in range(4):
		var t0: float = float(c_idx) * 3.2
		for f in chords[c_idx]:
			_mix_note(buf, t0, 3.2, float(f), 0.10, "pad")

	var melody: Array[Array] = [
		[0.0, 1.2, 440.00], [1.6, 1.2, 493.88], [3.2, 1.4, 587.33], [4.8, 1.2, 493.88],
		[6.4, 1.2, 440.00], [8.0, 1.2, 369.99], [9.6, 1.6, 329.63], [11.2, 1.4, 293.66]
	]
	for n in melody:
		_mix_note(buf, float(n[0]), float(n[1]), float(n[2]), 0.15, "bone_flute")

	return _pack_pcm16_loop(buf, true)

## Stone Age theme: tribal drum pattern, low drone and bone flute.
func _synthesize_era0_stone_age_bgm() -> AudioStreamWAV:
	var dur: float = 12.8
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))

	for beat in range(16):
		var t0: float = float(beat) * 0.8
		var m: int = beat % 4
		if m == 0:
			_mix_note(buf, t0, 0.45, 62.0, 0.25, "tribal_drum")
		elif m == 2:
			_mix_note(buf, t0, 0.35, 78.0, 0.18, "tribal_drum")
		elif m == 3 and (beat % 8 == 7):
			_mix_note(buf, t0 + 0.4, 0.25, 86.0, 0.14, "tribal_drum")

	_mix_note(buf, 0.0, 6.4, 73.42, 0.08, "pad")
	_mix_note(buf, 6.4, 6.4, 65.41, 0.08, "pad")

	var flute_notes: Array[Array] = [
		[0.4, 1.4, 293.66], [2.4, 1.2, 349.23], [4.0, 1.8, 392.00],
		[6.4, 1.4, 440.00], [8.4, 1.2, 392.00], [10.0, 2.2, 293.66]
	]
	for fn in flute_notes:
		_mix_note(buf, float(fn[0]), float(fn[1]), float(fn[2]), 0.16, "bone_flute")

	return _pack_pcm16_loop(buf, true)

## Neolithic theme: wood-marimba ostinato, soft drum and a bamboo-flute melody.
func _synthesize_era1_neolithic_bgm() -> AudioStreamWAV:
	var dur: float = 12.0
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))

	var ostinato: Array[float] = [261.63, 329.63, 392.00, 329.63, 293.66, 392.00, 440.00, 392.00]
	for step in range(32):
		var t0: float = float(step) * 0.375
		var freq: float = ostinato[step % ostinato.size()]
		_mix_note(buf, t0, 0.36, freq, 0.14, "wood_marimba")
		if step % 4 == 0:
			_mix_note(buf, t0, 0.35, 82.0, 0.20, "tribal_drum")

	var bambu: Array[Array] = [
		[0.0, 1.4, 523.25], [1.5, 1.3, 587.33], [3.0, 1.8, 659.25],
		[6.0, 1.4, 587.33], [7.5, 1.3, 523.25], [9.0, 2.4, 440.00]
	]
	for bn in bambu:
		_mix_note(buf, float(bn[0]), float(bn[1]), float(bn[2]), 0.14, "bone_flute")

	return _pack_pcm16_loop(buf, true)

## Bronze Age theme: plucked bass line, drums and a bronze-saron melody.
func _synthesize_era2_bronze_age_bgm() -> AudioStreamWAV:
	var dur: float = 12.0
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))

	var bass_pattern: Array[float] = [146.83, 146.83, 174.61, 196.00, 220.00, 196.00, 174.61, 146.83]
	for step in range(32):
		var t0: float = float(step) * 0.375
		if step % 2 == 0:
			_mix_note(buf, t0, 0.55, bass_pattern[(step / 2) % bass_pattern.size()], 0.15, "kecapi_pluck")
		if step % 4 == 0:
			_mix_note(buf, t0, 0.40, 68.0, 0.22, "tribal_drum")
		elif step % 4 == 2:
			_mix_note(buf, t0, 0.28, 105.0, 0.14, "tribal_drum")

	var bronze_melody: Array[Array] = [
		[0.0, 0.75, 293.66], [0.75, 0.75, 329.63], [1.5, 1.1, 349.23], [2.625, 0.75, 440.00],
		[3.375, 1.4, 392.00], [5.25, 0.75, 349.23], [6.0, 0.75, 440.00], [6.75, 0.75, 493.88],
		[7.5, 1.1, 523.25], [8.625, 0.75, 440.00], [9.375, 2.2, 293.66]
	]
	for bm in bronze_melody:
		_mix_note(buf, float(bm[0]), float(bm[1]), float(bm[2]), 0.16, "bronze_saron")

	return _pack_pcm16_loop(buf, true)

## Iron Kingdom theme: royal gongs, a plucked arpeggio, drums and a saron melody.
func _synthesize_era3_iron_kingdom_bgm() -> AudioStreamWAV:
	var dur: float = 12.0
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))

	_mix_note(buf, 0.0, 5.8, 65.41, 0.22, "royal_gong")
	_mix_note(buf, 6.0, 5.8, 73.42, 0.22, "royal_gong")

	var siter_arp: Array[float] = [261.63, 329.63, 392.00, 493.88, 523.25, 493.88, 392.00, 329.63]
	for step in range(48):
		var t0: float = float(step) * 0.25
		_mix_note(buf, t0, 0.42, siter_arp[step % siter_arp.size()], 0.11, "kecapi_pluck")
		if step % 4 == 0:
			_mix_note(buf, t0, 0.35, 74.0, 0.20, "tribal_drum")
		elif step % 4 == 3:
			_mix_note(buf, t0, 0.22, 118.0, 0.12, "tribal_drum")

	var royal_melody: Array[Array] = [
		[0.0, 1.0, 523.25], [1.0, 0.5, 587.33], [1.5, 1.5, 659.25], [3.0, 1.0, 783.99],
		[4.0, 1.75, 659.25], [6.0, 1.0, 587.33], [7.0, 0.5, 659.25], [7.5, 1.5, 783.99],
		[9.0, 1.0, 880.00], [10.0, 1.8, 523.25]
	]
	for rm in royal_melody:
		_mix_note(buf, float(rm[0]), float(rm[1]), float(rm[2]), 0.17, "bronze_saron")

	return _pack_pcm16_loop(buf, true)

# ---- SFX cache and pre-build queue (one sound built per physics frame to avoid hitches) ----
## Queues every PREBUILD_KEYS sound of [param era] that is not cached yet (replaces the old queue).
func _prebuild_era_sfx(era: int) -> void:
	_prebuild_queue.clear()
	for sfx_key in PREBUILD_KEYS:
		if not _sfx_cache.has("%s_e%d" % [sfx_key, era]):
			_prebuild_queue.append([sfx_key, era])

## Builds one queued sound per call (called each physics frame).
func _process_prebuild_queue() -> void:
	if _prebuild_queue.is_empty():
		return
	var item: Array = _prebuild_queue.pop_front()
	_get_or_build_sfx(str(item[0]), int(item[1]))

## Returns the stream for [param sfx_name] in [param era]: res://audio/sfx_<name>_e<era>.wav|ogg if present, otherwise synthesised (cached).
func _get_or_build_sfx(sfx_name: String, era: int) -> AudioStream:
	var cache_key: String = "%s_e%d" % [sfx_name, era]
	if _sfx_cache.has(cache_key):
		return _sfx_cache[cache_key]

	for ext in ["wav", "ogg"]:
		var custom_path: String = "res://audio/sfx_%s.%s" % [cache_key, ext]
		if ResourceLoader.exists(custom_path):
			var loaded := load(custom_path) as AudioStream
			if loaded:
				_sfx_cache[cache_key] = loaded
				return loaded

	var stream: AudioStreamWAV = _synthesize_era_sfx(sfx_name, era)
	_sfx_cache[cache_key] = stream
	return stream

## Synthesises [param sfx_name] for [param era_in] (clamped 0..3) into a buffer with a deterministic seed, by dispatching to the _sfx_* functions. Animal sounds are low-passed at FAUNA_LOWPASS_HZ.
func _synthesize_era_sfx(sfx_name: String, era_in: int) -> AudioStreamWAV:
	var era: int = clampi(era_in, 0, 3)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(sfx_name + "_" + str(era))

	var dur: float = float(SFX_DURATIONS.get(sfx_name, 0.3))
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))

	match sfx_name:
		"chop_hit": _sfx_chop_hit(buf, rng, era)
		"chop": _sfx_chop(buf, rng, era)
		"mine_hit", "mine": _sfx_mine_hit(buf, rng, era)
		"forage": _sfx_forage(buf, rng, era)
		"build": _sfx_build(buf, rng, era)
		"swing": _sfx_swing(buf, rng, era)
		"step": _sfx_step(buf, rng, era)
		"step_water": _sfx_step_water(buf, rng)
		"hurt": _sfx_hurt(buf, rng)
		"ui_click": _sfx_ui_click(buf, rng, era)
		"era_up": _sfx_era_up(buf, era)
		"dialogue": _sfx_dialogue(buf, era)
		"claim_home", "respawn": _sfx_claim_home(buf)
		"death": _sfx_death(buf, rng)
		"punch": _sfx_punch(buf, rng)
		"crawl": _sfx_crawl(buf, rng)
		"fauna_ayam": _sfx_fauna_ayam(buf, rng)
		"fauna_kelinci": _sfx_fauna_kelinci(buf, rng)
		"fauna_rusa": _sfx_fauna_rusa(buf, rng)
		"fauna_babi": _sfx_fauna_babi(buf, rng)
		"fauna_serigala": _sfx_fauna_serigala(buf, rng)
		"fauna_harimau": _sfx_fauna_harimau(buf, rng)

	if sfx_name.begins_with("fauna_"):
		buf = _filter(buf, "lp", FAUNA_LOWPASS_HZ, 0.7)
	return _pack_sfx(buf, float(SFX_PEAKS.get(sfx_name, 0.5)))

## Normalises [param samples] to [param peak], declicks the start, fades the end, adds 0.12 s of silence and returns a non-looping 16-bit mono stream.
func _pack_sfx(samples: PackedFloat32Array, peak: float) -> AudioStreamWAV:
	var n: int = samples.size()
	var max_v: float = 0.0001
	for i in range(n):
		max_v = maxf(max_v, absf(samples[i]))
	var gain: float = peak / max_v
	var fade: int = int(0.012 * float(MIX_RATE))
	var pad: int = int(0.12 * float(MIX_RATE))

	var bytes := PackedByteArray()
	bytes.resize((n + pad) * 2)
	for i in range(n):
		var s: float = samples[i] * gain
		if i < 24:
			s *= float(i) / 24.0
		var rem: int = n - 1 - i
		if rem < fade:
			s *= float(rem) / float(fade)
		bytes.encode_s16(i * 2, clampi(int(s * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav

# ---- DSP helpers: filters, envelopes, modal synthesis, formant voice ----
## A buffer of [param count] white-noise samples (-1..1) from [param rng].
func _noise_buf(rng: RandomNumberGenerator, count: int) -> PackedFloat32Array:
	var n := PackedFloat32Array()
	n.resize(count)
	for i in range(count):
		n[i] = rng.randf_range(-1.0, 1.0)
	return n

## RBJ biquad filter of [param src]; [param mode] is "lp" (low-pass), "hp" (high-pass) or anything else for band-pass, at [param freq] Hz with quality [param q]. Returns a new buffer.
func _filter(src: PackedFloat32Array, mode: String, freq: float, q: float) -> PackedFloat32Array:
	var w0: float = TAU * clampf(freq, 20.0, float(MIX_RATE) * 0.45) / float(MIX_RATE)
	var cw: float = cos(w0)
	var alpha: float = sin(w0) / (2.0 * maxf(q, 0.05))
	var b0: float = 0.0
	var b1: float = 0.0
	var b2: float = 0.0
	match mode:
		"lp":
			b0 = (1.0 - cw) * 0.5
			b1 = 1.0 - cw
			b2 = b0
		"hp":
			b0 = (1.0 + cw) * 0.5
			b1 = -(1.0 + cw)
			b2 = b0
		_:
			b0 = alpha
			b1 = 0.0
			b2 = -alpha
	var a0: float = 1.0 + alpha
	var a1: float = -2.0 * cw
	var a2: float = 1.0 - alpha
	b0 /= a0
	b1 /= a0
	b2 /= a0
	a1 /= a0
	a2 /= a0

	var out := PackedFloat32Array()
	out.resize(src.size())
	var x1: float = 0.0
	var x2: float = 0.0
	var y1: float = 0.0
	var y2: float = 0.0
	for i in range(src.size()):
		var x0: float = src[i]
		var y0: float = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x0
		y2 = y1
		y1 = y0
		out[i] = y0
	return out

## Mixes [param src] (same length as [param buf]) into [param buf] from [param start] seconds with a linear attack ([param attack] s), exponential decay ([param decay] per s) and [param gain].
func _add_env(buf: PackedFloat32Array, src: PackedFloat32Array, start: float, attack: float, decay: float, gain: float) -> void:
	var s0: int = maxi(0, int(start * float(MIX_RATE)))
	var n: int = mini(buf.size() - s0, int(7.0 / decay * float(MIX_RATE)))
	var inv_sr: float = 1.0 / float(MIX_RATE)
	for i in range(n):
		var t: float = float(i) * inv_sr
		buf[s0 + i] += src[s0 + i] * minf(1.0, t / maxf(attack, 0.0001)) * exp(-t * decay) * gain

## Modal synthesis: adds damped sine partials at [param f0] x each of [param ratios] (inharmonic, for wood, stone, metal, bells), with per-partial [param decays] and [param amps].
func _add_modes(buf: PackedFloat32Array, start: float, f0: float, ratios: Array, decays: Array, amps: Array, gain: float) -> void:
	var s0: int = maxi(0, int(start * float(MIX_RATE)))
	var inv_sr: float = 1.0 / float(MIX_RATE)
	for m in range(ratios.size()):
		var f: float = f0 * float(ratios[m])
		if f >= float(MIX_RATE) * 0.46:
			continue
		var dec: float = float(decays[m])
		var a: float = float(amps[m]) * gain
		var n: int = mini(buf.size() - s0, int(7.0 / dec * float(MIX_RATE)))
		for i in range(n):
			var t: float = float(i) * inv_sr
			buf[s0 + i] += sin(TAU * f * t) * minf(1.0, t / 0.0008) * exp(-t * dec) * a

## Adds a drum hit: a sine at [param f] Hz whose pitch drops quickly, decaying at [param decay].
func _add_drum(buf: PackedFloat32Array, start: float, f: float, decay: float, gain: float) -> void:
	var s0: int = maxi(0, int(start * float(MIX_RATE)))
	var n: int = mini(buf.size() - s0, int(7.0 / decay * float(MIX_RATE)))
	var inv_sr: float = 1.0 / float(MIX_RATE)
	var phase: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_sr
		phase += f * (1.0 + 0.7 * exp(-t * 35.0)) * inv_sr
		buf[s0 + i] += sin(TAU * phase) * minf(1.0, t / 0.002) * exp(-t * decay) * gain

## Adds a water bubble: a sine at [param f0] Hz whose pitch rises fast.
func _add_bubble(buf: PackedFloat32Array, start: float, f0: float, decay: float, gain: float) -> void:
	var s0: int = maxi(0, int(start * float(MIX_RATE)))
	var n: int = mini(buf.size() - s0, int(0.14 * float(MIX_RATE)))
	var inv_sr: float = 1.0 / float(MIX_RATE)
	for i in range(n):
		var t: float = float(i) * inv_sr
		buf[s0 + i] += sin(TAU * f0 * (t + 18.0 * t * t)) * minf(1.0, t / 0.002) * exp(-t * decay) * gain

## Adds leaf/twig rustling: randomly gated [param noise_f] (pre-filtered noise) over [param dur] s at [param grain_rate] grains per second.
func _add_rustle(buf: PackedFloat32Array, noise_f: PackedFloat32Array, rng: RandomNumberGenerator, start: float, dur: float, gain: float, grain_rate: float = 70.0) -> void:
	var s0: int = maxi(0, int(start * float(MIX_RATE)))
	var n: int = mini(buf.size() - s0, int(dur * float(MIX_RATE)))
	if n <= 0:
		return
	var hold: int = maxi(1, int(float(MIX_RATE) / grain_rate))
	var gate: float = 0.0
	var target: float = 0.0
	for i in range(n):
		if i % hold == 0:
			target = pow(rng.randf(), 2.0)
		gate = lerpf(gate, target, 0.18)
		var norm: float = float(i) / float(n)
		buf[s0 + i] += noise_f[s0 + i] * gate * sin(norm * PI) * gain

## Adds a pitched voice (animal or human): a glottal-like pulse gliding f_a -> f_b -> f_c, with vibrato, jitter, breath noise and amplitude modulation, shaped by band-pass formants.
## [param p] keys: f_a, f_b, f_c (Hz), vib_hz, vib_depth, jitter, breath, am_hz, am_depth, attack, release (s), gain, formants = [[freq, q, gain], ...].
func _add_voice(buf: PackedFloat32Array, rng: RandomNumberGenerator, start: float, dur: float, p: Dictionary) -> void:
	var s0: int = maxi(0, int(start * float(MIX_RATE)))
	var n: int = mini(int(dur * float(MIX_RATE)), buf.size() - s0)
	if n <= 16:
		return
	var f_a: float = float(p.get("f_a", 200.0))
	var f_b: float = float(p.get("f_b", f_a))
	var f_c: float = float(p.get("f_c", f_b))
	var vib_hz: float = float(p.get("vib_hz", 0.0))
	var vib_depth: float = float(p.get("vib_depth", 0.0))
	var jitter: float = float(p.get("jitter", 0.0))
	var breath: float = float(p.get("breath", 0.1))
	var am_hz: float = float(p.get("am_hz", 0.0))
	var am_depth: float = float(p.get("am_depth", 0.0))
	var attack: float = maxf(0.002, float(p.get("attack", 0.02)))
	var release: float = maxf(0.002, float(p.get("release", 0.05)))
	var gain: float = float(p.get("gain", 1.0))
	var formants: Array = p.get("formants", [[800.0, 5.0, 1.0]])

	var inv_sr: float = 1.0 / float(MIX_RATE)
	var src := PackedFloat32Array()
	src.resize(n)
	var phase: float = 0.0
	var jit: float = 1.0
	for i in range(n):
		var t: float = float(i) * inv_sr
		var norm: float = float(i) / float(n)
		var f: float = lerpf(f_a, f_b, norm * 2.0) if norm < 0.5 else lerpf(f_b, f_c, (norm - 0.5) * 2.0)
		f *= 1.0 + vib_depth * sin(TAU * vib_hz * t)
		phase += f * jit * inv_sr
		if phase >= 1.0:
			phase -= 1.0
			jit = 1.0 + jitter * rng.randf_range(-1.0, 1.0)
		var pulse: float = sin(PI * phase / 0.55) if phase < 0.55 else 0.0
		var amp: float = minf(1.0, t / attack) * minf(1.0, (dur - t) / release)
		if am_depth > 0.0:
			amp *= 1.0 - am_depth + am_depth * (0.5 + 0.5 * sin(TAU * am_hz * t))
		src[i] = (pulse + breath * rng.randf_range(-1.0, 1.0)) * amp

	var mix := PackedFloat32Array()
	mix.resize(n)
	for fm in formants:
		var filt: PackedFloat32Array = _filter(src, "bp", float(fm[0]), float(fm[1]))
		var g: float = float(fm[2])
		for i in range(n):
			mix[i] += filt[i] * g
	for i in range(n):
		buf[s0 + i] += mix[i] * gain

# ---- SFX: tools, footsteps, environment ----
## Axe on wood: resonant wooden knock, sharp crack and, in eras 2-3, a metal ring. [param era] 0..3 raises the pitch.
func _add_wood_hit(buf: PackedFloat32Array, noise: PackedFloat32Array, start: float, era: int, gain: float) -> void:
	var f0: float = [185.0, 205.0, 225.0, 245.0][era]
	_add_modes(buf, start, f0, [1.0, 1.59, 2.14, 2.92], [24.0, 32.0, 44.0, 60.0], [1.0, 0.55, 0.35, 0.2], gain)
	_add_env(buf, _filter(noise, "lp", 800.0, 0.7), start, 0.001, 40.0, 0.8 * gain)
	var crack_f: float = [1700.0, 2000.0, 2500.0, 3000.0][era]
	_add_env(buf, _filter(noise, "bp", crack_f, 0.9), start, 0.0005, 85.0, 0.9 * gain)
	if era == 2:
		_add_modes(buf, start, 1250.0, [1.0, 2.76, 5.4], [26.0, 40.0, 60.0], [0.5, 0.3, 0.15], 0.5 * gain)
	elif era == 3:
		_add_modes(buf, start, 1750.0, [1.0, 2.76, 5.4], [18.0, 30.0, 48.0], [0.6, 0.35, 0.18], 0.6 * gain)

## Axe hitting a tree: wood hit plus a few wood splinters.
func _sfx_chop_hit(buf: PackedFloat32Array, rng: RandomNumberGenerator, era: int) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	_add_wood_hit(buf, noise, 0.0, era, 1.0)
	# small wood splinters
	var splinter: PackedFloat32Array = _filter(noise, "bp", 3800.0, 1.4)
	for k in range(3):
		_add_env(buf, splinter, rng.randf_range(0.03, 0.14), 0.0003, 160.0, rng.randf_range(0.10, 0.22))

## Tree felled: last blow, fibre cracks, rustling leaves, then a thump.
func _sfx_chop(buf: PackedFloat32Array, rng: RandomNumberGenerator, era: int) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	_add_wood_hit(buf, noise, 0.0, era, 1.0)
	var crackle: PackedFloat32Array = _filter(noise, "bp", 1800.0, 0.9)
	for k in range(16):
		_add_env(buf, crackle, 0.06 + float(k) * 0.014 + rng.randf_range(0.0, 0.01), 0.0004, 120.0, rng.randf_range(0.2, 0.7))
	_add_modes(buf, 0.10, 110.0 + float(era) * 8.0, [1.0, 1.5], [9.0, 12.0], [0.5, 0.3], 0.5)  # creak of the trunk
	_add_rustle(buf, _filter(noise, "bp", 3300.0, 0.6), rng, 0.14, 0.55, 0.9, 80.0)
	_add_modes(buf, 0.62, 62.0, [1.0, 1.8], [10.0, 16.0], [1.0, 0.4], 1.0)
	_add_env(buf, _filter(noise, "lp", 280.0, 0.7), 0.62, 0.004, 12.0, 1.1)

## Pick or axe on stone: sharp tink, base impact and flying chips; bronze/iron ring in later eras.
func _sfx_mine_hit(buf: PackedFloat32Array, rng: RandomNumberGenerator, era: int) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	var f0: float = [520.0, 640.0, 820.0, 900.0][era]
	_add_modes(buf, 0.0, f0, [1.0, 2.76, 5.4], [38.0, 60.0, 95.0], [1.0, 0.55, 0.3], 0.8)
	_add_modes(buf, 0.0, 150.0, [1.0, 1.9], [45.0, 70.0], [1.0, 0.4], 0.6)
	_add_env(buf, _filter(noise, "hp", 2500.0, 0.7), 0.0, 0.0004, 90.0, 0.9)
	if era >= 2:
		var ring: float = 2100.0 if era == 2 else 2700.0
		_add_modes(buf, 0.0, ring, [1.0, 2.32, 4.1], [16.0, 26.0, 40.0], [0.6, 0.3, 0.15], 0.7)
	var debris: PackedFloat32Array = _filter(noise, "bp", 4200.0, 1.2)
	for k in range(4):
		_add_env(buf, debris, rng.randf_range(0.05, 0.24), 0.0003, 140.0, rng.randf_range(0.10, 0.25))

## Picking fruit or grass: grainy rustle and a small twig snap.
func _sfx_forage(buf: PackedFloat32Array, rng: RandomNumberGenerator, era: int) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	var leaf_f: float = [3000.0, 3300.0, 3600.0, 3900.0][era]
	_add_rustle(buf, _filter(noise, "bp", leaf_f, 0.6), rng, 0.0, 0.32, 1.0, 90.0)
	_add_env(buf, _filter(noise, "bp", 2200.0, 1.0), 0.09, 0.0004, 90.0, 0.9)
	_add_modes(buf, 0.09, 900.0, [1.0, 1.7], [80.0, 110.0], [0.5, 0.25], 0.5)

## Building: two hammer knocks (nails in later eras).
func _sfx_build(buf: PackedFloat32Array, rng: RandomNumberGenerator, era: int) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	_add_wood_hit(buf, noise, 0.0, era, 0.9)
	_add_wood_hit(buf, noise, 0.21, era, 0.75)
	if era >= 2:
		_add_modes(buf, 0.21, 2300.0, [1.0, 2.5], [30.0, 45.0], [0.4, 0.2], 0.5)  # nails

## Tool swing: a whoosh from noise through a sweeping resonant filter.
func _sfx_swing(buf: PackedFloat32Array, rng: RandomNumberGenerator, era: int) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	var pitch_mul: float = [0.8, 0.9, 1.05, 1.2][era]
	var n: int = buf.size()
	var low: float = 0.0
	var band: float = 0.0
	for i in range(n):
		var norm: float = float(i) / float(n)
		var shape: float = sin(PI * pow(norm, 0.75))
		var fc: float = (260.0 + 1250.0 * shape) * pitch_mul
		var f: float = 2.0 * sin(PI * fc / float(MIX_RATE))
		low += f * band
		var high: float = noise[i] - low - 0.45 * band
		band += f * high
		buf[i] = band * pow(shape, 1.5)

## Footstep: heel and toe; the surface sound changes with era.
func _sfx_step(buf: PackedFloat32Array, rng: RandomNumberGenerator, era: int) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	var thump_f: float = [95.0, 105.0, 118.0, 135.0][era]
	var grit_f: float = [1800.0, 2200.0, 2800.0, 3400.0][era]
	var grit_g: float = [0.55, 0.60, 0.85, 0.65][era]
	var body: PackedFloat32Array = _filter(noise, "lp", 650.0, 0.7)
	var grit: PackedFloat32Array = _filter(noise, "bp", grit_f, 0.8)
	_add_modes(buf, 0.0, thump_f, [1.0, 1.7], [40.0, 60.0], [1.0, 0.4], 0.8)
	_add_env(buf, body, 0.0, 0.002, 38.0, 0.6)
	_add_env(buf, grit, 0.0, 0.002, 55.0, grit_g)
	_add_modes(buf, 0.085, thump_f * 1.25, [1.0], [50.0], [1.0], 0.4)
	_add_env(buf, body, 0.085, 0.003, 45.0, 0.3)
	_add_env(buf, grit, 0.085, 0.003, 65.0, grit_g * 0.5)
	if era == 3:
		_add_modes(buf, 0.0, 1500.0, [1.0, 2.4], [90.0, 130.0], [1.0, 0.5], 0.25)

## Stepping in water: splash plus drips and bubbles.
func _sfx_step_water(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	_add_env(buf, _filter(noise, "bp", 1500.0, 0.5), 0.0, 0.004, 11.0, 0.9)
	_add_env(buf, _filter(noise, "hp", 4500.0, 0.7), 0.0, 0.002, 30.0, 0.4)
	_add_env(buf, _filter(noise, "lp", 400.0, 0.7), 0.0, 0.003, 25.0, 0.5)
	for k in range(4):
		_add_bubble(buf, 0.02 + rng.randf_range(0.0, 0.16), rng.randf_range(600.0, 1500.0), rng.randf_range(45.0, 70.0), rng.randf_range(0.25, 0.5))

## Button click: wooden tap in eras 0-1, bronze ting in eras 2-3.
func _sfx_ui_click(buf: PackedFloat32Array, rng: RandomNumberGenerator, era: int) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	if era < 2:
		_add_modes(buf, 0.0, [900.0, 1050.0][era], [1.0, 2.3], [90.0, 130.0], [1.0, 0.35], 0.8)  # wooden tap
		_add_env(buf, _filter(noise, "bp", 3000.0, 1.0), 0.0, 0.0003, 200.0, 0.4)
	else:
		_add_modes(buf, 0.0, [1500.0, 2000.0][era - 2], [1.0, 2.76, 5.4], [26.0, 40.0, 60.0], [1.0, 0.4, 0.2], 0.8)  # bronze ting
		_add_env(buf, _filter(noise, "hp", 4000.0, 0.7), 0.0, 0.0003, 220.0, 0.25)

# ---- SFX: chimes and character voices ----
## Adds a bell chime at [param f] Hz (inharmonic partials).
func _add_chime(buf: PackedFloat32Array, start: float, f: float, decay: float, gain: float) -> void:
	_add_modes(buf, start, f, [1.0, 2.0, 2.76, 5.4], [decay, decay * 1.5, decay * 2.0, decay * 3.5], [1.0, 0.35, 0.28, 0.12], gain)

## Era-up jingle: drum and four rising chimes.
func _sfx_era_up(buf: PackedFloat32Array, era: int) -> void:
	var mul: float = 1.0 if era < 2 else 1.122
	var notes: Array[float] = [261.63, 329.63, 392.00, 523.25]
	_add_drum(buf, 0.0, 68.0, 8.0, 1.0)
	for k in range(notes.size()):
		var dec: float = 2.2 if k == notes.size() - 1 else 4.2
		_add_chime(buf, float(k) * 0.22, notes[k] * mul, dec, 0.8)

## Two soft notes played when a conversation opens; pitch rises with era.
func _sfx_dialogue(buf: PackedFloat32Array, era: int) -> void:
	var scales: Array = [[293.66, 349.23], [392.00, 440.00], [440.00, 523.25], [523.25, 659.25]]
	var pair: Array = scales[era]
	_add_modes(buf, 0.0, float(pair[0]), [1.0, 4.0], [14.0, 40.0], [1.0, 0.3], 0.8)
	_add_modes(buf, 0.14, float(pair[1]), [1.0, 4.0], [14.0, 40.0], [1.0, 0.3], 0.8)

## Three rising chimes; also used for respawn.
func _sfx_claim_home(buf: PackedFloat32Array) -> void:
	var notes: Array[float] = [329.63, 392.00, 523.25]
	for k in range(notes.size()):
		_add_chime(buf, float(k) * 0.18, notes[k], 3.6, 0.8)

## Short pained grunt (formant voice).
func _sfx_hurt(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	_add_voice(buf, rng, 0.0, 0.26, {
		"f_a": 250.0, "f_b": 300.0, "f_c": 170.0, "jitter": 0.04, "breath": 0.25,
		"attack": 0.01, "release": 0.10,
		"formants": [[700.0, 5.0, 1.0], [1150.0, 6.0, 0.7], [2500.0, 8.0, 0.2]]
	})

## Falling groan followed by a body thump.
func _sfx_death(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	_add_voice(buf, rng, 0.0, 0.7, {
		"f_a": 260.0, "f_b": 180.0, "f_c": 90.0, "jitter": 0.06, "breath": 0.4,
		"attack": 0.02, "release": 0.3,
		"formants": [[650.0, 5.0, 1.0], [1100.0, 6.0, 0.6], [2400.0, 8.0, 0.2]]
	})
	_add_modes(buf, 0.52, 58.0, [1.0, 1.8], [9.0, 14.0], [1.0, 0.4], 0.9)
	_add_env(buf, _filter(noise, "lp", 300.0, 0.7), 0.52, 0.004, 10.0, 0.9)

## Fist on body: flesh impact, mid burst, skin scrape and a short groan.
func _sfx_punch(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	# flesh impact: low modes with fast decay
	_add_modes(buf, 0.0, 92.0, [1.0, 1.7, 2.6], [26.0, 34.0, 46.0], [1.0, 0.6, 0.3], 1.0)
	# mid burst: the "thud"
	_add_env(buf, _filter(noise, "bp", 780.0, 1.1), 0.0, 0.0008, 62.0, 1.0)
	# skin scrape
	_add_env(buf, _filter(noise, "bp", 2300.0, 0.8), 0.012, 0.0004, 90.0, 0.6)
	# short groan afterwards
	_add_voice(buf, rng, 0.05, 0.19, {
		"f_a": 240.0, "f_b": 190.0, "f_c": 150.0, "jitter": 0.05, "breath": 0.3,
		"attack": 0.012, "release": 0.09,
		"formants": [[720.0, 5.0, 1.0], [1180.0, 6.0, 0.6], [2500.0, 8.0, 0.18]]
	})

## Dragging a body on the ground: pulsing hiss, gravel and heavy breathing.
func _sfx_crawl(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var noise: PackedFloat32Array = _noise_buf(rng, buf.size())
	var drag: PackedFloat32Array = _filter(noise, "bp", 620.0, 0.55)
	# two drags: amplitude rises and falls
	var n: int = buf.size()
	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = maxf(0.0, sin(PI * t / 0.17))
		buf[i] += drag[i] * env * 0.9
	# small gravel
	var grit: PackedFloat32Array = _filter(noise, "bp", 3200.0, 1.2)
	for k in range(7):
		_add_env(buf, grit, rng.randf_range(0.01, 0.30), 0.0004, 110.0, rng.randf_range(0.2, 0.5))
	# heavy breathing
	_add_voice(buf, rng, 0.0, 0.3, {
		"f_a": 300.0, "f_b": 230.0, "f_c": 180.0, "jitter": 0.05, "breath": 0.55,
		"attack": 0.05, "release": 0.14, "gain": 0.5,
		"formants": [[640.0, 4.0, 1.0], [1500.0, 5.0, 0.5]]
	})

# ---- SFX: animal cries (formant voices; species ids match Fauna.gd species_id) ----
## Chicken: three clucks and a longer call.
func _sfx_fauna_ayam(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var fm: Array = [[900.0, 5.0, 1.0], [2300.0, 6.0, 0.7]]
	var starts: Array[float] = [0.0, 0.10, 0.20]
	for s in starts:
		_add_voice(buf, rng, s, 0.07, {
			"f_a": 560.0, "f_b": 480.0, "f_c": 380.0, "jitter": 0.05, "breath": 0.12,
			"attack": 0.008, "release": 0.03, "gain": 0.9, "formants": fm
		})
	_add_voice(buf, rng, 0.30, 0.14, {
		"f_a": 420.0, "f_b": 640.0, "f_c": 450.0, "jitter": 0.05, "breath": 0.15,
		"attack": 0.015, "release": 0.06, "gain": 1.0, "formants": fm
	})

## Rabbit: a foot thump and a tiny squeak.
func _sfx_fauna_kelinci(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	_add_modes(buf, 0.0, 85.0, [1.0, 1.7], [30.0, 45.0], [1.0, 0.4], 0.8)  # foot thump
	_add_voice(buf, rng, 0.06, 0.13, {
		"f_a": 1800.0, "f_b": 2300.0, "f_c": 1700.0, "breath": 0.05,
		"attack": 0.01, "release": 0.05, "gain": 0.5, "formants": [[2500.0, 6.0, 1.0]]
	})

## Deer: one wavering call.
func _sfx_fauna_rusa(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	_add_voice(buf, rng, 0.0, 0.48, {
		"f_a": 300.0, "f_b": 420.0, "f_c": 340.0, "vib_hz": 7.0, "vib_depth": 0.03,
		"jitter": 0.02, "breath": 0.2, "attack": 0.04, "release": 0.15,
		"formants": [[700.0, 6.0, 1.0], [1700.0, 7.0, 0.6], [2600.0, 8.0, 0.3]]
	})

## Pig: two low grunts.
func _sfx_fauna_babi(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var fm: Array = [[450.0, 4.0, 1.0], [1100.0, 5.0, 0.7], [2200.0, 6.0, 0.3]]
	_add_voice(buf, rng, 0.0, 0.20, {
		"f_a": 130.0, "f_b": 95.0, "f_c": 85.0, "jitter": 0.08, "breath": 0.35,
		"attack": 0.015, "release": 0.07, "formants": fm
	})
	_add_voice(buf, rng, 0.27, 0.22, {
		"f_a": 150.0, "f_b": 100.0, "f_c": 90.0, "jitter": 0.08, "breath": 0.35,
		"attack": 0.015, "release": 0.08, "formants": fm
	})

## Wolf: a long rising howl.
func _sfx_fauna_serigala(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	_add_voice(buf, rng, 0.0, 0.95, {
		"f_a": 300.0, "f_b": 560.0, "f_c": 420.0, "vib_hz": 5.5, "vib_depth": 0.012,
		"jitter": 0.01, "breath": 0.12, "attack": 0.15, "release": 0.35,
		"formants": [[600.0, 6.0, 1.0], [1250.0, 7.0, 0.7], [2400.0, 8.0, 0.25]]
	})

## Tiger: a low rumbling growl.
func _sfx_fauna_harimau(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	_add_voice(buf, rng, 0.0, 0.85, {
		"f_a": 95.0, "f_b": 130.0, "f_c": 70.0, "jitter": 0.10, "breath": 0.45,
		"am_hz": 28.0, "am_depth": 0.45, "attack": 0.08, "release": 0.30,
		"formants": [[300.0, 4.0, 1.0], [800.0, 5.0, 0.8], [1600.0, 6.0, 0.3]]
	})
