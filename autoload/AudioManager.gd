extends Node
## Procedural, era-adaptive audio: every sound is synthesised in code at 22050 Hz mono (no audio files needed) and
## cached. Music is a 12-era soundtrack (one track per era, Stone Age to the Contemporary age) plus a menu theme; effects use resonant filters, modal synthesis (wood, stone,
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
## Last era with its own music track (era_0..era_11); later eras keep the last one.
const MUSIC_LAST_ERA: int = 11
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
	"fauna_chicken", "fauna_rabbit", "fauna_deer", "fauna_boar", "fauna_wolf", "fauna_tiger"
]

## Length in seconds of each synthesised sound key; unknown keys default to 0.3.
const SFX_DURATIONS: Dictionary = {
	"era_up": 1.45, "death": 0.95, "fauna_wolf": 0.95, "fauna_tiger": 0.85,
	"chop": 0.95, "respawn": 0.9, "claim_home": 0.9, "fauna_deer": 0.6,
	"fauna_boar": 0.6, "build": 0.5, "fauna_chicken": 0.46, "forage": 0.4,
	"dialogue": 0.4, "fauna_rabbit": 0.34, "chop_hit": 0.34, "mine_hit": 0.34,
	"mine": 0.34, "step_water": 0.3, "hurt": 0.3, "swing": 0.28,
	"step": 0.2, "ui_click": 0.18, "punch": 0.24, "crawl": 0.34
}

## Peak amplitude (0..1) each sound is normalised to: the relative loudness between SFX.
const SFX_PEAKS: Dictionary = {
	"step": 0.30, "step_water": 0.36, "ui_click": 0.32, "swing": 0.34,
	"forage": 0.40, "chop_hit": 0.55, "chop": 0.58, "mine_hit": 0.52,
	"mine": 0.52, "build": 0.52, "hurt": 0.50, "death": 0.55,
	"dialogue": 0.36, "respawn": 0.45, "claim_home": 0.45, "era_up": 0.58,
	"fauna_chicken": 0.30, "fauna_rabbit": 0.26, "fauna_deer": 0.34,
	"punch": 0.62, "crawl": 0.26, "fauna_boar": 0.36, "fauna_wolf": 0.38,
	"fauna_tiger": 0.44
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
## Key of the track playing ("menu", "era_0".."era_6"); "" before the first.
var _current_bgm_key: String = ""
## Music tracks building on worker threads: key -> WorkerThreadPool task id.
var _bgm_tasks: Dictionary = {}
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
	# -> GameManager.gd: current era; every era up to MUSIC_LAST_ERA has its own music.
	var era: int = _music_era()

	if in_world and not _was_in_world:
		_last_era = era
		_prebuild_era_sfx(_sfx_era())
		play_bgm("era_%d" % era)
	elif not in_world and _was_in_world:
		_last_era = -1
		if is_instance_valid(_water_player) and _water_player.playing:
			_water_player.stop()
		play_bgm("menu")
	elif in_world and era != _last_era:
		_last_era = era
		_prebuild_era_sfx(_sfx_era())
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

	# footsteps and swings are played by Chief.gd itself, where the step happens; hit sounds of
	# gatherables are played by ResourceNode._apply_harvest (a second watcher here doubled them).

	_fauna_voice_timer -= delta
	if _fauna_voice_timer <= 0.0:
		_fauna_voice_timer = randf_range(FAUNA_AMBIENT_INTERVAL_MIN, FAUNA_AMBIENT_INTERVAL_MAX)
		_trigger_nearby_fauna_voice(player)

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

## Crossfades (1.15 s) to the music for [param track_key] ("menu", "era_0".."era_6"); does nothing if it is already playing.
func play_bgm(track_key: String) -> void:
	print("[BGM DEBUG] Requested track: ", track_key)
	print("[BGM DEBUG] Current track: ", _current_bgm_key)
	print("[BGM DEBUG] Cached: ", _bgm_cache.has(track_key))

	if _current_bgm_key == track_key:
		print("[BGM DEBUG] Skipped: same track")
		return

	# Lanjutkan kode aslinya...
	_current_bgm_key = track_key
	# the next era's music is built ahead in the background, ready for the era-up
	if track_key.begins_with("era_"):
		var nxt: int = int(track_key.trim_prefix("era_")) + 1
		if nxt <= MUSIC_LAST_ERA:
			_build_bgm_async.call_deferred("era_%d" % nxt)
	var stream: AudioStream = _bgm_cache.get(track_key, null)
	if stream == null:
		stream = _custom_bgm(track_key)
	if stream == null:
		# not built yet: the music playing now goes on until it is ready (_on_bgm_built)
		_build_bgm_async(track_key)
		return
	_crossfade_to(stream)

## Crossfades from the music playing to [param stream].
func _crossfade_to(stream: AudioStream) -> void:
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

	var stream: AudioStream = _get_or_build_sfx(sfx_name, _sfx_era())
	if not stream:
		return
	_sfx_player_play(stream, pitch_scale, db_offset)

## Plays [param stream] on the next player of the effect pool.
func _sfx_player_play(stream: AudioStream, pitch_scale: float, db_offset: float) -> void:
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
	var new_era: int = _music_era()
	if new_era == _last_era:
		return
	_last_era = new_era
	_prebuild_era_sfx(_sfx_era())
	# the fanfare is built for the real era: each age sounds grander than the last
	_play_era_fanfare(int(GameManager.current_era))
	play_bgm("era_%d" % new_era)

## The current era as a music track index (0..MUSIC_LAST_ERA).
func _music_era() -> int:
	return clampi(int(GameManager.current_era) if is_instance_valid(GameManager) else 0, 0, MUSIC_LAST_ERA)

## The current era as an effect sound set (effects have four sets, 0..3).
func _sfx_era() -> int:
	return clampi(int(GameManager.current_era) if is_instance_valid(GameManager) else 0, 0, 3)

## Plays the era-up fanfare of era [param era] (built once per era and cached).
func _play_era_fanfare(era: int) -> void:
	if is_muted or sfx_volume_linear <= 0.001:
		return
	var key: String = "fanfare_e%d" % era
	if not _sfx_cache.has(key):
		var dur: float = float(SFX_DURATIONS["era_up"]) + 0.32 * float(maxi(0, era - 2))
		var buf := PackedFloat32Array()
		buf.resize(int(dur * float(MIX_RATE)))
		_sfx_era_up(buf, era)
		_sfx_cache[key] = _pack_sfx(buf, float(SFX_PEAKS["era_up"]))
	_sfx_player_play(_sfx_cache[key], 1.0, 3.0)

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
	var custom: AudioStream = _custom_bgm(track_key)
	if custom != null:
		return custom
	var stream: AudioStreamWAV = _synthesize_bgm(track_key)
	_bgm_cache[track_key] = stream
	return stream

## Loads (and caches) res://audio/bgm_<key>.ogg|mp3|wav when the game ships one; null otherwise.
func _custom_bgm(track_key: String) -> AudioStream:
	for ext in ["ogg", "mp3", "wav"]:
		var custom_path: String = "res://audio/bgm_%s.%s" % [track_key, ext]
		if ResourceLoader.exists(custom_path):
			var loaded := load(custom_path) as AudioStream
			if loaded:
				_bgm_cache[track_key] = loaded
				return loaded
	return null

## Builds track [param track_key] on a worker thread (a long track takes a second or two to
## synthesise, which would freeze the game); [method _on_bgm_built] caches it and, when it
## is still the track wanted, fades it in. Does nothing when it is cached or already building.
func _build_bgm_async(track_key: String) -> void:
	if _bgm_cache.has(track_key) or _bgm_tasks.has(track_key):
		return
	if _custom_bgm(track_key) != null:
		return
	_bgm_tasks[track_key] = WorkerThreadPool.add_task(func() -> void:
		var built: AudioStreamWAV = _synthesize_bgm(track_key)
		_on_bgm_built.call_deferred(track_key, built), false, "bgm " + track_key)

## Main thread, after a worker built [param track_key]: caches [param stream] and plays it
## when it is the track the game wants now.
func _on_bgm_built(track_key: String, stream: AudioStreamWAV) -> void:
	if _bgm_tasks.has(track_key):
		WorkerThreadPool.wait_for_task_completion(int(_bgm_tasks[track_key]))
		_bgm_tasks.erase(track_key)
	_bgm_cache[track_key] = stream
	if _current_bgm_key == track_key:
		_crossfade_to(stream)

## Waits for music still building when the game closes, so no worker outlives the node.
func _exit_tree() -> void:
	for k in _bgm_tasks:
		WorkerThreadPool.wait_for_task_completion(int(_bgm_tasks[k]))
	_bgm_tasks.clear()

## The synthesised music for [param track_key] (pure: no cache, no scene access, so it can
## run on a worker thread). Unknown keys get the Stone Age theme.
func _synthesize_bgm(track_key: String) -> AudioStreamWAV:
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
		"era_4":
			stream = _synthesize_era4_axial_bgm()
		"era_5":
			stream = _synthesize_era5_classical_bgm()
		"era_6":
			stream = _synthesize_era6_medieval_bgm()
		"era_7":
			stream = _synthesize_era7_renaissance_bgm()
		"era_8":
			stream = _synthesize_era8_industrial_bgm()
		"era_9":
			stream = _synthesize_era9_imperial_bgm()
		"era_10":
			stream = _synthesize_era10_modern_bgm()
		"era_11":
			stream = _synthesize_era11_contemporary_bgm()
		_:
			stream = _synthesize_era0_stone_age_bgm()
	return stream


func _apply_cave_reverb(
	buf: PackedFloat32Array,
	wet: float = 0.38,
	delay_seconds: float = 0.32,
	decay: float = 0.68
) -> void:
	var delay_samples := int(delay_seconds * float(MIX_RATE))
	if delay_samples <= 0:
		return

	var original := buf.duplicate()

	# Multiple reflections create a cave-like echo.
	var delays := [1.0, 1.9, 2.8, 3.8]
	var gains := [0.42, 0.25, 0.14, 0.07]

	for i in range(original.size()):
		for reflection in range(delays.size()):
			var offset := int(
				float(delay_samples) * float(delays[reflection])
			)
			var target := i + offset

			if target < buf.size():
				buf[target] += (
					original[i]
					* wet
					* float(gains[reflection])
					* pow(decay, float(reflection))
				)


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

## Adds one note into [param buf] from [param start_sec] for [param dur_sec] at [param freq] Hz and amplitude [param amp]. [param inst] picks the instrument: bone_flute, wood_marimba, bronze_saron, royal_gong, zither_pluck, tribal_drum, harp, chant, horn, organ, bell, lute, frame_drum, harpsichord, piano, strings, e_piano, bass, pluck, kick, snare, hihat, clank, or a soft pad by default. A note longer than the loop wraps to its start.
func _mix_note(buf: PackedFloat32Array, start_sec: float, dur_sec: float, freq: float, amp: float, inst: String) -> void:
	if freq <= 1.0:
		return
	var start_idx: int = maxi(0, int(start_sec * float(MIX_RATE)))
	var len_idx: int = int(dur_sec * float(MIX_RATE))
	# a note that rings past the end of the loop wraps round to its start, so the loop has no seam
	var end_idx: int = start_idx + mini(len_idx, buf.size())
	var size: int = buf.size()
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
			"zither_pluck":
				var env_k: float = minf(1.0, t * 120.0) * exp(-t * 3.4)
				var ph_k: float = TAU * freq * t
				val = (sin(ph_k) * 0.62 + sin(ph_k * 2.0) * 0.26 + sin(ph_k * 3.0) * 0.12) * env_k
			"harp":
				# bright pluck that rings long: lyres and harps of the Axial age
				var env_h: float = minf(1.0, t * 160.0) * exp(-t * 1.9)
				var ph_h: float = TAU * freq * t
				val = (sin(ph_h) * 0.6 + sin(ph_h * 2.0) * 0.25 * exp(-t * 3.0) + sin(ph_h * 3.0) * 0.12 * exp(-t * 6.0)) * env_h
			"chant":
				# a held voice: soft attack, vibrato, the vowel "a" formants weighted on the harmonics
				var env_c: float = sin(minf(1.0, norm * 5.0) * PI * 0.5) * minf(1.0, (1.0 - norm) * 6.0)
				var ph_c: float = TAU * (freq + sin(TAU * 5.2 * t) * freq * 0.006) * t
				val = (sin(ph_c) * 0.55 + sin(ph_c * 2.0) * 0.35 + sin(ph_c * 3.0) * 0.22 + sin(ph_c * 4.0) * 0.08) * env_c
			"horn":
				# brass: slow swell, rich odd and even harmonics, a little breath in the attack
				var env_o: float = minf(1.0, t * 14.0) * minf(1.0, (1.0 - norm) * 8.0)
				var bright: float = 0.35 + 0.4 * minf(1.0, t * 6.0)
				var ph_o: float = TAU * freq * t
				val = (sin(ph_o) * 0.6 + sin(ph_o * 2.0) * 0.4 * bright + sin(ph_o * 3.0) * 0.28 * bright + sin(ph_o * 4.0) * 0.14 * bright) * env_o
			"organ":
				# pipe organ: steady stops (8', 4', 2 2/3') with a slow tremulant
				var env_r: float = minf(1.0, t * 25.0) * minf(1.0, (1.0 - norm) * 10.0)
				var ph_r: float = TAU * freq * t
				val = (sin(ph_r) * 0.55 + sin(ph_r * 2.0) * 0.3 + sin(ph_r * 3.0) * 0.16 + sin(ph_r * 4.0) * 0.08) * env_r * (1.0 + 0.05 * sin(TAU * 5.5 * t))
			"bell":
				# church bell: inharmonic partials (hum, prime, tierce, fifth, nominal) ringing out
				var ph_l: float = TAU * freq * t
				val = (sin(ph_l * 0.5) * 0.35 * exp(-t * 0.6) + sin(ph_l) * 0.5 * exp(-t * 1.0) + sin(ph_l * 1.19) * 0.3 * exp(-t * 1.4) + sin(ph_l * 1.5) * 0.18 * exp(-t * 1.8) + sin(ph_l * 2.0) * 0.35 * exp(-t * 2.2)) * minf(1.0, t * 300.0)
			"lute":
				var env_u: float = minf(1.0, t * 200.0) * exp(-t * 4.2)
				var ph_u: float = TAU * freq * t
				val = (sin(ph_u) * 0.5 + sin(ph_u * 2.0) * 0.3 + sin(ph_u * 3.0) * 0.18 * exp(-t * 8.0) + sin(ph_u * 5.0) * 0.06 * exp(-t * 14.0)) * env_u
			"frame_drum":
				# a hand drum with a skin buzz: higher and drier than the tribal drum
				var env_f: float = minf(1.0, t * 200.0) * exp(-t * 14.0)
				var f_f: float = freq * (1.0 + 0.4 * exp(-t * 40.0))
				val = (sin(TAU * f_f * t) * 0.8 + sin(TAU * f_f * 2.3 * t) * 0.25 * exp(-t * 30.0)) * env_f
			"harpsichord":
				# plucked by a quill: bright, many harmonics, quick decay
				var env_q: float = minf(1.0, t * 400.0) * exp(-t * 3.0)
				var ph_q: float = TAU * freq * t
				val = (sin(ph_q) * 0.45 + sin(ph_q * 2.0) * 0.32 + sin(ph_q * 3.0) * 0.22 * exp(-t * 4.0) + sin(ph_q * 4.0) * 0.16 * exp(-t * 6.0) + sin(ph_q * 6.0) * 0.08 * exp(-t * 9.0)) * env_q
			"piano":
				# hammered strings: a sharp attack, a slightly detuned pair, a long two-stage decay
				var env_n: float = minf(1.0, t * 300.0) * (0.6 * exp(-t * 3.2) + 0.4 * exp(-t * 0.9))
				var ph_n: float = TAU * freq * t
				var ph_n2: float = TAU * freq * 1.0015 * t
				val = (sin(ph_n) * 0.4 + sin(ph_n2) * 0.3 + sin(ph_n * 2.0) * 0.18 * exp(-t * 2.5) + sin(ph_n * 3.0) * 0.08 * exp(-t * 5.0)) * env_n
			"strings":
				# a bowed section: slow swell, sawtooth-like harmonics, chorus from three detuned voices
				var env_s: float = minf(1.0, norm * 6.0) * minf(1.0, (1.0 - norm) * 5.0)
				var acc_s: float = 0.0
				for dv in [0.997, 1.0, 1.003]:
					var ph_s: float = TAU * freq * dv * (t + 0.004 * sin(TAU * 5.0 * t))
					acc_s += sin(ph_s) * 0.5 + sin(ph_s * 2.0) * 0.25 + sin(ph_s * 3.0) * 0.16 + sin(ph_s * 4.0) * 0.1
				val = acc_s / 3.0 * env_s
			"e_piano":
				# electric piano: a bell-like tine over a soft body, with tremolo
				var env_e: float = minf(1.0, t * 250.0) * exp(-t * 1.6)
				var ph_e: float = TAU * freq * t
				val = (sin(ph_e + 0.8 * sin(ph_e * 2.0) * exp(-t * 6.0)) * 0.7 + sin(ph_e * 4.0) * 0.12 * exp(-t * 9.0)) * env_e * (1.0 + 0.12 * sin(TAU * 4.5 * t))
			"bass":
				# round electric or upright bass: fundamental and a little second harmonic
				var env_a: float = minf(1.0, t * 180.0) * exp(-t * 2.6)
				var ph_a: float = TAU * freq * t
				val = (sin(ph_a) * 0.85 + sin(ph_a * 2.0) * 0.25 * exp(-t * 5.0)) * env_a
			"pluck":
				# a short synth pluck for a pop lead
				var env_k2: float = minf(1.0, t * 300.0) * exp(-t * 7.0)
				var ph_k2: float = TAU * freq * t
				val = (sin(ph_k2) * 0.6 + sin(ph_k2 * 2.0) * 0.3 * exp(-t * 10.0) + sin(ph_k2 * 3.0) * 0.15 * exp(-t * 14.0)) * env_k2
			"kick":
				var env_kk: float = minf(1.0, t * 400.0) * exp(-t * 11.0)
				val = sin(TAU * (freq + 120.0 * exp(-t * 35.0)) * t) * env_kk
			"snare":
				# a tone and a burst of hashed noise
				var nz_s: float = fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0) * 2.0 - 1.0
				val = (sin(TAU * freq * t) * 0.35 * exp(-t * 20.0) + nz_s * 0.55 * exp(-t * 16.0)) * minf(1.0, t * 600.0)
			"hihat":
				var nz_h: float = fposmod(sin(float(i) * 78.233) * 43758.5453, 1.0) * 2.0 - 1.0
				var nz_h2: float = fposmod(sin(float(i - 1) * 78.233) * 43758.5453, 1.0) * 2.0 - 1.0
				val = (nz_h - nz_h2) * 0.35 * exp(-t * 45.0)
			"clank":
				# metal struck in a workshop: inharmonic partials and a noisy edge
				var nz_c: float = fposmod(sin(float(i) * 33.71) * 43758.5453, 1.0) * 2.0 - 1.0
				var ph_x: float = TAU * freq * t
				val = (sin(ph_x) * 0.4 + sin(ph_x * 2.76) * 0.3 + sin(ph_x * 5.4) * 0.2 + nz_c * 0.25 * exp(-t * 40.0)) * exp(-t * 7.0) * minf(1.0, t * 800.0)
			"tribal_drum":
				var env_d: float = minf(1.0, t * 140.0) * exp(-t * 9.5)
				var f_sweep: float = freq * (1.0 + 0.65 * exp(-t * 28.0))
				val = sin(TAU * f_sweep * t) * env_d
			_:
				var env_p: float = sin(norm * PI)
				val = (sin(TAU * freq * t) * 0.75 + sin(TAU * freq * 1.5 * t) * 0.25) * env_p

		buf[i % size] += val * amp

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


## Paleolithic theme: ancient hollow flute, long echoing melodies,
## deep atmospheric drone and distant tribal heartbeat.

func _synthesize_era0_stone_age_bgm() -> AudioStreamWAV:
	print("[DEBUG] NEW PALEOLITHIC MUSIC FUNCTION CALLED")

	var dur: float = 24.0
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))

	# Irregular, soft prehistoric percussion.
	var drums := [
		[0.3, 0.42, 48.0, 0.075],
		[2.7, 0.30, 61.0, 0.045],
		[5.9, 0.48, 45.0, 0.080],
		[7.1, 0.25, 72.0, 0.035],
		[11.8, 0.42, 53.0, 0.065],
		[16.2, 0.34, 66.0, 0.045],
		[19.7, 0.50, 43.0, 0.075],
		[22.8, 0.30, 58.0, 0.035]
	]

	for d in drums:
		_mix_note(buf, float(d[0]), float(d[1]),
			float(d[2]), float(d[3]), "tribal_drum")

	# Evolving low atmospheric tones.
	_mix_note(buf, 0.0, 7.5, 65.41, 0.045, "pad")
	_mix_note(buf, 5.0, 8.0, 73.42, 0.035, "pad")
	_mix_note(buf, 12.0, 6.5, 58.27, 0.040, "pad")
	_mix_note(buf, 17.0, 7.0, 69.30, 0.035, "pad")

	# Free-flowing bone flute melody.
	# Uneven note lengths and pauses create a less predictable phrase.
	var flute_notes: Array[Array] = [
		[1.1, 2.8, 293.66],
		[4.6, 1.7, 261.63],
		[7.0, 3.2, 329.63],
		[11.1, 1.4, 392.00],
		[13.2, 3.5, 349.23],
		[17.5, 2.1, 311.13],
		[20.4, 2.8, 261.63],
		[23.0, 0.7, 293.66]
	]

	for fn in flute_notes:
		_mix_note(
			buf,
			float(fn[0]),
			float(fn[1]),
			float(fn[2]),
			0.115,
			"bone_flute"
		)

	# Natural cave ambience.
	_apply_cave_reverb(buf, 0.46, 0.38, 0.72)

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

	var bamboo: Array[Array] = [
		[0.0, 1.4, 523.25], [1.5, 1.3, 587.33], [3.0, 1.8, 659.25],
		[6.0, 1.4, 587.33], [7.5, 1.3, 523.25], [9.0, 2.4, 440.00]
	]
	for bn in bamboo:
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
			_mix_note(buf, t0, 0.55, bass_pattern[(step / 2) % bass_pattern.size()], 0.15, "zither_pluck")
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

	var zither_arp: Array[float] = [261.63, 329.63, 392.00, 493.88, 523.25, 493.88, 392.00, 329.63]
	for step in range(48):
		var t0: float = float(step) * 0.25
		_mix_note(buf, t0, 0.42, zither_arp[step % zither_arp.size()], 0.11, "zither_pluck")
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

## Axial Age theme (D dorian, unhurried): a sung drone, a harp rolling broken chords and a
## chanted melody answered by the flute: the age of sages and temples.
func _synthesize_era4_axial_bgm() -> AudioStreamWAV:
	var dur: float = 16.0
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))
	# drone on D and A, changing to C and G halfway like a slow breath
	_mix_note(buf, 0.0, 8.0, 73.42, 0.10, "chant")
	_mix_note(buf, 0.0, 8.0, 110.00, 0.07, "chant")
	_mix_note(buf, 8.0, 8.0, 65.41, 0.10, "chant")
	_mix_note(buf, 8.0, 8.0, 98.00, 0.07, "chant")
	var harp_a: Array[float] = [146.83, 220.00, 293.66, 349.23, 440.00, 349.23, 293.66, 220.00]
	var harp_b: Array[float] = [130.81, 196.00, 261.63, 329.63, 392.00, 329.63, 261.63, 196.00]
	for step in range(32):
		var t0: float = float(step) * 0.5
		var arp: Array[float] = harp_a if step < 16 else harp_b
		_mix_note(buf, t0, 1.6, arp[step % arp.size()], 0.09, "harp")
		if step % 8 == 0:
			_mix_note(buf, t0, 0.5, 70.0, 0.12, "frame_drum")
	var chant: Array[Array] = [
		[0.5, 1.5, 293.66], [2.0, 1.0, 329.63], [3.0, 2.5, 349.23], [6.0, 1.5, 329.63],
		[8.5, 1.5, 261.63], [10.0, 1.0, 293.66], [11.0, 2.0, 329.63], [13.5, 2.0, 293.66]
	]
	for c in chant:
		_mix_note(buf, float(c[0]), float(c[1]), float(c[2]), 0.13, "chant")
	var answer: Array[Array] = [[5.0, 0.8, 587.33], [5.6, 1.2, 523.25], [12.8, 0.6, 659.25], [13.2, 0.9, 587.33]]
	for a in answer:
		_mix_note(buf, float(a[0]), float(a[1]), float(a[2]), 0.09, "bone_flute")
	return _pack_pcm16_loop(buf, true)

## Classical theme (G mixolydian march): frame drums in step, a lyre strumming chords and
## a horn call answered by the lyre: legions, forums and roads.
func _synthesize_era5_classical_bgm() -> AudioStreamWAV:
	var dur: float = 14.4
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))
	var beat: float = 0.45
	# march: BOOM . tak tak | BOOM . tak .
	for b in range(32):
		var t0: float = float(b) * beat
		match b % 4:
			0: _mix_note(buf, t0, 0.5, 62.0, 0.24, "tribal_drum")
			2: _mix_note(buf, t0, 0.3, 180.0, 0.12, "frame_drum")
			3:
				if b % 8 == 3:
					_mix_note(buf, t0, 0.3, 180.0, 0.10, "frame_drum")
	var chords: Array[Array] = [[196.00, 246.94, 293.66], [174.61, 220.00, 261.63], [196.00, 246.94, 293.66], [146.83, 220.00, 261.63]]
	for c_idx in range(8):
		var t1: float = float(c_idx) * beat * 4.0
		var ch: Array = chords[c_idx % chords.size()]
		for k in range(ch.size()):
			_mix_note(buf, t1 + float(k) * 0.03, 1.4, float(ch[k]), 0.06, "harp")
		_mix_note(buf, t1, beat * 4.0, float(ch[0]) * 0.5, 0.07, "horn")
	var call: Array[Array] = [
		[0.0, 0.45, 392.00], [0.45, 0.45, 392.00], [0.9, 0.9, 493.88], [1.8, 1.35, 587.33],
		[3.6, 0.45, 523.25], [4.05, 0.45, 493.88], [4.5, 0.9, 440.00], [5.4, 1.35, 392.00],
		[7.2, 0.45, 392.00], [7.65, 0.45, 440.00], [8.1, 0.9, 493.88], [9.0, 1.35, 587.33],
		[10.8, 0.9, 698.46], [11.7, 0.45, 587.33], [12.15, 1.8, 392.00]
	]
	for n in call:
		_mix_note(buf, float(n[0]), float(n[1]), float(n[2]), 0.12, "horn")
	return _pack_pcm16_loop(buf, true)

## Middle Ages theme (A aeolian): a bell tolls, an organ holds the chords, a lute picks
## a dance line over a tabor: abbeys, castles and market towns.
func _synthesize_era6_medieval_bgm() -> AudioStreamWAV:
	var dur: float = 16.0
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))
	_mix_note(buf, 0.0, 6.0, 220.00, 0.16, "bell")
	_mix_note(buf, 8.0, 6.0, 196.00, 0.13, "bell")
	var chords: Array[Array] = [[110.00, 164.81, 220.00], [98.00, 146.83, 196.00], [87.31, 130.81, 174.61], [82.41, 123.47, 164.81]]
	for c_idx in range(4):
		for f in chords[c_idx]:
			_mix_note(buf, float(c_idx) * 4.0, 4.0, float(f), 0.05, "organ")
	var lute: Array[float] = [440.00, 523.25, 587.33, 659.25, 587.33, 523.25, 493.88, 440.00,
		392.00, 493.88, 587.33, 523.25, 493.88, 440.00, 392.00, 349.23]
	for step in range(64):
		var t0: float = float(step) * 0.25
		if step % 2 == 0 or step % 8 == 7:
			_mix_note(buf, t0, 0.5, lute[(step / 2 + (step / 16) * 2) % lute.size()], 0.08, "lute")
		if step % 4 == 0:
			_mix_note(buf, t0, 0.3, 150.0, 0.13, "frame_drum")
		elif step % 8 == 6:
			_mix_note(buf, t0, 0.2, 210.0, 0.08, "frame_drum")
	var tune: Array[Array] = [[2.0, 1.5, 659.25], [3.5, 0.5, 587.33], [4.0, 2.0, 523.25], [10.0, 1.5, 587.33], [11.5, 0.5, 523.25], [12.0, 2.5, 440.00]]
	for n in tune:
		_mix_note(buf, float(n[0]), float(n[1]), float(n[2]), 0.09, "chant")
	return _pack_pcm16_loop(buf, true)

## Multiplies every sample of [param buf] by [param gain] (to level a quiet track with the rest).
func _scale_buf(buf: PackedFloat32Array, gain: float) -> void:
	for i in range(buf.size()):
		buf[i] *= gain


## Renaissance theme (D dorian, a pavane in slow duple time): a harpsichord plays broken
## chords, a recorder carries the tune, a frame drum keeps the dance step.
func _synthesize_era7_renaissance_bgm() -> AudioStreamWAV:
	var dur: float = 16.0
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))
	var chords: Array[Array] = [[146.83, 220.00, 293.66, 349.23], [130.81, 196.00, 261.63, 329.63], [174.61, 220.00, 261.63, 349.23], [146.83, 220.00, 293.66, 349.23],
		[116.54, 174.61, 233.08, 293.66], [130.81, 196.00, 261.63, 329.63], [110.00, 164.81, 220.00, 277.18], [146.83, 220.00, 293.66, 349.23]]
	for c_idx in range(8):
		var ch: Array = chords[c_idx]
		for k in range(8):
			_mix_note(buf, float(c_idx) * 2.0 + float(k) * 0.25, 0.6, float(ch[[0, 2, 1, 3, 2, 1, 3, 2][k]]) * (2.0 if k % 4 == 3 else 1.0), 0.055, "harpsichord")
		_mix_note(buf, float(c_idx) * 2.0, 2.0, float(ch[0]) * 0.5, 0.07, "bass")
		_mix_note(buf, float(c_idx) * 2.0, 0.3, 140.0, 0.1, "frame_drum")
		_mix_note(buf, float(c_idx) * 2.0 + 1.0, 0.3, 190.0, 0.07, "frame_drum")
		_mix_note(buf, float(c_idx) * 2.0 + 1.5, 0.3, 190.0, 0.05, "frame_drum")
	var tune: Array[Array] = [[0.0, 1.0, 587.33], [1.0, 0.5, 659.25], [1.5, 0.5, 698.46], [2.0, 1.5, 659.25], [3.5, 0.5, 587.33],
		[4.0, 1.0, 523.25], [5.0, 1.0, 587.33], [6.0, 2.0, 587.33], [8.0, 1.0, 698.46], [9.0, 0.5, 783.99], [9.5, 0.5, 698.46],
		[10.0, 1.0, 659.25], [11.0, 1.0, 587.33], [12.0, 1.0, 554.37], [13.0, 1.0, 659.25], [14.0, 2.0, 587.33]]
	for n in tune:
		_mix_note(buf, float(n[0]), float(n[1]), float(n[2]), 0.1, "bone_flute")
	_scale_buf(buf, 1.6)
	return _pack_pcm16_loop(buf, true)

## Industrial theme (A minor, 3/4): a parlour piano plays a melancholy waltz over the steady
## clank and hiss of the works; low strings hold the harmony.
func _synthesize_era8_industrial_bgm() -> AudioStreamWAV:
	var dur: float = 14.4
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))
	var beat: float = 0.6
	var chords: Array[Array] = [[110.00, 261.63, 329.63], [87.31, 261.63, 349.23], [98.00, 246.94, 293.66], [82.41, 246.94, 329.63],
		[110.00, 261.63, 329.63], [73.42, 220.00, 349.23], [82.41, 246.94, 293.66], [110.00, 220.00, 329.63]]
	for bar in range(8):
		var t0: float = float(bar) * beat * 3.0
		var ch: Array = chords[bar]
		_mix_note(buf, t0, beat * 1.5, float(ch[0]), 0.1, "piano")
		for b in [1, 2]:
			_mix_note(buf, t0 + beat * float(b), beat * 0.9, float(ch[1]), 0.06, "piano")
			_mix_note(buf, t0 + beat * float(b), beat * 0.9, float(ch[2]), 0.06, "piano")
		_mix_note(buf, t0, beat * 3.0, float(ch[0]) * 2.0, 0.035, "strings")
		# the works: a heavy clank on the bar, a light one after
		_mix_note(buf, t0, 0.4, 180.0, 0.05, "clank")
		_mix_note(buf, t0 + beat * 2.0, 0.3, 320.0, 0.025, "clank")
	var tune: Array[Array] = [[0.0, 1.2, 659.25], [1.2, 0.6, 587.33], [1.8, 1.8, 523.25], [3.6, 1.2, 523.25], [4.8, 0.6, 493.88],
		[5.4, 1.8, 440.00], [7.2, 1.2, 523.25], [8.4, 0.6, 587.33], [9.0, 1.2, 659.25], [10.2, 0.6, 698.46], [10.8, 1.8, 659.25],
		[12.6, 1.8, 493.88]]
	for n in tune:
		_mix_note(buf, float(n[0]), float(n[1]), float(n[2]), 0.09, "piano")
	_scale_buf(buf, 1.8)
	return _pack_pcm16_loop(buf, true)

## Imperial theme (B-flat major, a grand march): strings and brass in fanfare over a
## snare roll and a bass drum, for boulevards, railways and empires.
func _synthesize_era9_imperial_bgm() -> AudioStreamWAV:
	var dur: float = 16.0
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))
	var beat: float = 0.5
	for b in range(32):
		var t0: float = float(b) * beat
		if b % 2 == 0:
			_mix_note(buf, t0, 0.5, 60.0, 0.2, "kick")
		_mix_note(buf, t0 + beat * 0.5, 0.2, 200.0, 0.05, "snare")
		if b % 4 == 3:
			_mix_note(buf, t0 + beat * 0.25, 0.2, 200.0, 0.06, "snare")
			_mix_note(buf, t0 + beat * 0.75, 0.2, 200.0, 0.06, "snare")
	var chords: Array[Array] = [[116.54, 233.08, 293.66, 349.23], [155.56, 233.08, 311.13, 392.00], [174.61, 261.63, 349.23, 440.00], [116.54, 233.08, 293.66, 349.23]]
	for c_idx in range(8):
		var ch: Array = chords[c_idx % 4] if c_idx < 6 else chords[[2, 0][c_idx - 6]]
		for k in range(1, 4):
			_mix_note(buf, float(c_idx) * 2.0, 2.0, float(ch[k]), 0.035, "strings")
		_mix_note(buf, float(c_idx) * 2.0, 1.0, float(ch[0]), 0.08, "bass")
		_mix_note(buf, float(c_idx) * 2.0 + 1.0, 1.0, float(ch[0]) * 1.5, 0.06, "bass")
	var tune: Array[Array] = [[0.0, 0.75, 466.16], [0.75, 0.25, 466.16], [1.0, 1.0, 587.33], [2.0, 1.5, 698.46], [3.5, 0.5, 622.25],
		[4.0, 1.0, 587.33], [5.0, 1.0, 523.25], [6.0, 2.0, 466.16], [8.0, 0.75, 523.25], [8.75, 0.25, 523.25], [9.0, 1.0, 587.33],
		[10.0, 1.5, 698.46], [11.5, 0.5, 783.99], [12.0, 1.0, 698.46], [13.0, 1.0, 523.25], [14.0, 2.0, 466.16]]
	for n in tune:
		_mix_note(buf, float(n[0]), float(n[1]), float(n[2]), 0.1, "horn")
		_mix_note(buf, float(n[0]), float(n[1]), float(n[2]) * 2.0, 0.03, "strings")
	return _pack_pcm16_loop(buf, true)

## Modern theme (F major, swung jazz): a walking bass, electric-piano comping on the
## off-beats, brushed snare and ride, and a muted horn tune: cars, radios and cafes.
func _synthesize_era10_modern_bgm() -> AudioStreamWAV:
	var dur: float = 12.8
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))
	var beat: float = 0.4
	var walk: Array[float] = [87.31, 110.00, 130.81, 146.83, 98.00, 116.54, 146.83, 130.81, 130.81, 164.81, 196.00, 174.61, 87.31, 103.83, 116.54, 123.47]
	var chords: Array[Array] = [[220.00, 261.63, 329.63], [233.08, 293.66, 349.23], [246.94, 311.13, 392.00], [220.00, 261.63, 329.63]]
	for b in range(32):
		var t0: float = float(b) * beat
		_mix_note(buf, t0, beat * 0.95, walk[b % 16], 0.12, "bass")
		_mix_note(buf, t0, 0.25, 8000.0, 0.05, "hihat")
		_mix_note(buf, t0 + beat * 0.66, 0.2, 8000.0, 0.03, "hihat")
		if b % 2 == 1:
			_mix_note(buf, t0, 0.2, 220.0, 0.035, "snare")
		if b % 4 == 1 or (b % 8 == 6):
			var ch: Array = chords[(b / 8) % 4]
			for f in ch:
				_mix_note(buf, t0 + beat * 0.66, 0.6, float(f), 0.04, "e_piano")
	var tune: Array[Array] = [[0.0, 0.4, 523.25], [0.53, 0.27, 587.33], [0.8, 0.8, 659.25], [1.6, 0.8, 523.25], [3.2, 0.4, 698.46],
		[3.73, 0.27, 659.25], [4.0, 1.2, 587.33], [6.4, 0.4, 587.33], [6.93, 0.27, 659.25], [7.2, 0.8, 698.46], [8.0, 0.8, 783.99],
		[9.6, 0.4, 698.46], [10.13, 0.27, 659.25], [10.4, 1.6, 523.25]]
	for n in tune:
		_mix_note(buf, float(n[0]), float(n[1]), float(n[2]), 0.07, "horn")
	return _pack_pcm16_loop(buf, true)

## Contemporary theme (C major, relaxed lo-fi pop): kick, snare and hats, a warm pad and
## electric piano on a I-V-vi-IV loop, and a bright pluck tune: phones, cafes, school days.
func _synthesize_era11_contemporary_bgm() -> AudioStreamWAV:
	var dur: float = 16.0
	var buf := PackedFloat32Array()
	buf.resize(int(dur * float(MIX_RATE)))
	var beat: float = 0.5
	for b in range(32):
		var t0: float = float(b) * beat
		if b % 4 == 0 or b % 8 == 5:
			_mix_note(buf, t0, 0.5, 55.0, 0.2, "kick")
		if b % 4 == 2:
			_mix_note(buf, t0, 0.3, 190.0, 0.07, "snare")
		_mix_note(buf, t0, 0.2, 8000.0, 0.04, "hihat")
		_mix_note(buf, t0 + beat * 0.55, 0.2, 8000.0, 0.025, "hihat")
	var chords: Array[Array] = [[130.81, 261.63, 329.63, 392.00], [98.00, 246.94, 293.66, 392.00], [110.00, 261.63, 329.63, 440.00], [87.31, 261.63, 349.23, 440.00]]
	for c_idx in range(8):
		var ch: Array = chords[c_idx % 4]
		for k in range(1, 4):
			_mix_note(buf, float(c_idx) * 2.0, 2.0, float(ch[k]), 0.03, "pad")
			_mix_note(buf, float(c_idx) * 2.0 + 0.75, 0.8, float(ch[k]), 0.03, "e_piano")
		_mix_note(buf, float(c_idx) * 2.0, 1.2, float(ch[0]) * 0.5, 0.12, "bass")
		_mix_note(buf, float(c_idx) * 2.0 + 1.5, 0.5, float(ch[0]) * 0.5, 0.08, "bass")
	var tune: Array[Array] = [[0.0, 0.5, 659.25], [0.5, 0.5, 783.99], [1.0, 1.0, 659.25], [2.5, 0.5, 587.33], [3.0, 1.0, 587.33],
		[4.0, 0.5, 523.25], [4.5, 0.5, 587.33], [5.0, 1.0, 659.25], [6.0, 1.5, 523.25], [8.0, 0.5, 659.25], [8.5, 0.5, 783.99],
		[9.0, 1.0, 880.00], [10.0, 0.5, 783.99], [10.5, 1.0, 659.25], [12.0, 0.5, 587.33], [12.5, 0.5, 659.25], [13.0, 2.0, 523.25]]
	for n in tune:
		_mix_note(buf, float(n[0]), float(n[1]), float(n[2]), 0.08, "pluck")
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
		"fauna_chicken": _sfx_fauna_chicken(buf, rng)
		"fauna_rabbit": _sfx_fauna_rabbit(buf, rng)
		"fauna_deer": _sfx_fauna_deer(buf, rng)
		"fauna_boar": _sfx_fauna_boar(buf, rng)
		"fauna_wolf": _sfx_fauna_wolf(buf, rng)
		"fauna_tiger": _sfx_fauna_tiger(buf, rng)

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
	var size := buf.size()
	var noise: PackedFloat32Array = _noise_buf(rng, size)

	# 1. Soft water impact: gentle, rounded splash
	var impact := _filter(noise, "bp", 850.0, 0.65)
	_add_env(buf, impact, 0.0, 0.008, 7.0, 0.65)

	# 2. Water displacement: warm, low-frequency movement
	var body := _filter(noise, "lp", 550.0, 0.7)
	_add_env(buf, body, 0.002, 0.025, 18.0, 0.55)

	# 3. Gentle surface splashes
	var surface := _filter(noise, "bp", 2200.0, 0.45)
	_add_env(buf, surface, 0.005, 0.003, 16.0, 0.22)

	# 4. Small droplets, scattered naturally
	var droplet_count := rng.randi_range(3, 6)

	for k in range(droplet_count):
		var delay := rng.randf_range(0.025, 0.19)
		var frequency := rng.randf_range(700.0, 1350.0)
		var decay := rng.randf_range(55.0, 95.0)
		var volume := rng.randf_range(0.12, 0.28)

		_add_bubble(buf, delay, frequency, decay, volume)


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

## Era-up fanfare for [param era] (0..6): drum rolls and four rising chimes, a whole tone
## higher each era. Later eras add more: a held chord (Iron Age), a deep gong and a high
## octave (Axial), a second rising phrase (Classical), slow bell tolls (Middle Ages).
func _sfx_era_up(buf: PackedFloat32Array, era: int) -> void:
	var mul: float = pow(2.0, float(mini(era, 6)) * 2.0 / 12.0)
	var notes: Array[float] = [261.63, 329.63, 392.00, 523.25]
	# one drum stroke per era reached, the last one landing with the top chime
	var hits: int = 1 + mini(era, 4)
	for h in hits:
		_add_drum(buf, float(h) * 0.11, 68.0 + float(h % 2) * 14.0, 8.0, 1.0 - float(h) * 0.08)
	var t0: float = float(hits - 1) * 0.11
	for k in range(notes.size()):
		var dec: float = 2.2 if k == notes.size() - 1 else 4.2
		_add_chime(buf, t0 + float(k) * 0.22, notes[k] * mul, dec, 0.8)
	var top: float = t0 + 0.66
	if era >= 3:
		# the whole chord held under the last chime
		for f in [261.63, 329.63, 392.00]:
			_add_chime(buf, top, f * mul, 1.4, 0.45)
	if era >= 4:
		_add_chime(buf, top, 65.41 * mul, 0.55, 0.9)
		_add_chime(buf, top + 0.22, 1046.5 * mul, 2.6, 0.35)
	if era >= 5:
		var answer: Array[float] = [392.00, 440.00, 523.25, 659.25]
		for k in range(answer.size()):
			_add_chime(buf, top + 0.44 + float(k) * 0.16, answer[k] * mul, 3.0, 0.5)
		_add_drum(buf, top + 0.44, 58.0, 6.0, 0.8)
	if era >= 6:
		for k in 3:
			_add_chime(buf, top + 0.2 + float(k) * 0.55, 196.0 * mul, 0.9, 0.55)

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
func _sfx_fauna_chicken(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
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
func _sfx_fauna_rabbit(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	_add_modes(buf, 0.0, 85.0, [1.0, 1.7], [30.0, 45.0], [1.0, 0.4], 0.8)  # foot thump
	_add_voice(buf, rng, 0.06, 0.13, {
		"f_a": 1800.0, "f_b": 2300.0, "f_c": 1700.0, "breath": 0.05,
		"attack": 0.01, "release": 0.05, "gain": 0.5, "formants": [[2500.0, 6.0, 1.0]]
	})

## Deer: one wavering call.
func _sfx_fauna_deer(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	_add_voice(buf, rng, 0.0, 0.48, {
		"f_a": 300.0, "f_b": 420.0, "f_c": 340.0, "vib_hz": 7.0, "vib_depth": 0.03,
		"jitter": 0.02, "breath": 0.2, "attack": 0.04, "release": 0.15,
		"formants": [[700.0, 6.0, 1.0], [1700.0, 7.0, 0.6], [2600.0, 8.0, 0.3]]
	})

## Pig: two low grunts.
func _sfx_fauna_boar(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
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
func _sfx_fauna_wolf(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	_add_voice(buf, rng, 0.0, 0.95, {
		"f_a": 300.0, "f_b": 560.0, "f_c": 420.0, "vib_hz": 5.5, "vib_depth": 0.012,
		"jitter": 0.01, "breath": 0.12, "attack": 0.15, "release": 0.35,
		"formants": [[600.0, 6.0, 1.0], [1250.0, 7.0, 0.7], [2400.0, 8.0, 0.25]]
	})

## Tiger: a low rumbling growl.
func _sfx_fauna_tiger(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	_add_voice(buf, rng, 0.0, 0.85, {
		"f_a": 95.0, "f_b": 130.0, "f_c": 70.0, "jitter": 0.10, "breath": 0.45,
		"am_hz": 28.0, "am_depth": 0.45, "attack": 0.08, "release": 0.30,
		"formants": [[300.0, 4.0, 1.0], [800.0, 5.0, 0.8], [1600.0, 6.0, 0.3]]
	})
