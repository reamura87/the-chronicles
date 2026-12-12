extends Node

signal resources_changed
signal era_upgraded
signal autosave_triggered(message: String)
signal health_changed(current_hp: int, max_hp: int)
signal player_died
signal player_respawned
signal home_tent_changed(has_home: bool, pos: Vector2)
signal villagers_changed
signal npc_interaction_requested(npc_node: Node)
## Emitted when a conversation must end by itself (story-010): the player took damage
## ([param npc_node] = null, ends any conversation) or the villager being talked to was
## attacked / died ([param npc_node] = that villager).
signal conversation_interrupted(npc_node: Node)
## Emitted when a cultural path choice is recorded; [param path] is the resulting get_culture_path().
signal culture_path_changed(path: String)
## Emitted when an heir takes over as chief (story 003); [param cause] is "usia_tua" or "tempur".
signal chief_succeeded(old_name: String, new_name: String, cause: String)
## Story 011: a villager died; [param cause] is "binatang" (killed by a beast while wounded),
## "luka" (left wounded too long) or "pemain" (struck down by the player). Bonds, grief and
## the death talk listen to it.
signal villager_died(npc_id: String, npc_name: String, cause: String)
## The player's job changed: taken, quit, lost, handed in, or the month closed.
signal job_changed
## A line about the player's job for the HUD to show (pay, a missed quota, dismissal).
signal job_notice(message: String)

var villagers_data: Array[Dictionary] = []
## Story 011: bonds between villagers (by npc_id) and recent deaths the others talk about,
## each {"name", "cause", "day"} where day is TimeManager's absolute day count.
var villager_bonds: VillagerBonds = VillagerBonds.new()
## How much each person likes the player, and who holds a grudge (social-ladder.md piece 3).
var affection: PlayerAffection = PlayerAffection.new()
var recent_deaths: Array[Dictionary] = []
var _npc_spawn_counter: int = 0

var max_health: int = 100
var health: int = 100
var is_dead: bool = false

## The chief's line (story 003). Birth date as {"day","month","year"}, the age the chief dies of
## old age (drawn from TimeManager.LIFESPAN_MIN..MAX), how many chiefs have led (1 = the first),
## the heir waiting to take over ({} until one is needed) and how the last chief died.
var chief_birth: Dictionary = {}
var chief_death_age: int = 0
var chief_generation: int = 1
var heir: Dictionary = {}
var last_death_cause: String = ""

var has_home_tent: bool = false
var home_tent_pos: Vector2 = Vector2.ZERO

# Versi generator dunia. Save lama (versi < 2) berasal dari dunia tak terbatas lama:
# era & resource dipertahankan, tetapi dunia dibuat ulang dengan titik awal baru.
const WORLD_GEN_VERSION: int = 2

# Titik awal pemain (acak tiap dunia baru) = lokasi Desa Utama & titik respawn bila belum klaim tenda.
var spawn_pos: Vector2 = Vector2.ZERO
var spawn_pending: bool = true   # true = WorldManager akan memilih titik awal acak
## Everyone who exists in this world (villages, chiefs, families, dynasties); built by the
## world scene once the start is known (WorldEnvironment._build_population).
var population: WorldPopulation = null
## Villagers the player has talked with (npc_id -> true): their culture, religion and
## family show in the NPC card only after that. Saved.
var known_npcs: Dictionary = {}
## The player's job and the skill earned in jobs (design/social-ladder.md §2).
var job: JobBoard = JobBoard.new()
## Fractions of extra yield from job skill, per resource, carried until they make a whole one.
var _skill_yield_carry: Dictionary = {}

const SAVE_DIR: String = "user://saves/"
## Saves are world files (readable JSON, scenes/world/WorldFile.gd). Saves from before
## that are .dat files; they still load, and the next save of that slot writes JSON.
const AUTOSAVE_PATH: String = "user://saves/autosave.json"
const AUTOSAVE_PATH_OLD: String = "user://saves/autosave.dat"
## Start with `godot --path . -- --debug-world` to have the world file written to
## user://debug/<world>/world.json on every save and every DEBUG_WORLD_INTERVAL seconds.
const DEBUG_WORLD_INTERVAL: float = 30.0
const AUTOSAVE_INTERVAL: float = 300.0 # 5 menit (300 detik) waktu bermain aktif

## Era names, upgrade costs and buildings come from the active ruleset (rules.json).
var era_names: Array[String] = _rule_era_names()

# Biaya resource naik zaman. Syarat TEKNOLOGI dicek oleh SurvivalTechSystem.
var era_upgrade_costs: Array[Dictionary] = _rule_era_costs()

# Jalur budaya (story 002): "logam" = jalan baku dengan resource unik, "lokal" = jalan bahan lokal.
const PATH_LOGAM: String = "logam"
const PATH_LOKAL: String = "lokal"

# Biaya alternatif naik zaman tanpa resource unik (jalur lokal). era index -> {cost, slot}.
# "slot" = nama pilihan jalur yang dicatat di path_choices saat zaman dinaikkan.
var era_upgrade_alt_costs: Dictionary = _rule_era_alt_costs()

# Pilihan jalur budaya yang sudah diambil: slot -> "logam" | "lokal". Disimpan di save.
var path_choices: Dictionary = {}

# "req_tech" = teknologi yang membuka bangunan ini ("" = langsung tersedia).
# "kategori" = "rumah" untuk bentuk rumah, "fasilitas" untuk lainnya.
# CATATAN: id baru (rumah_panggung, rumah_batu, lumbung_desa, rumah_joglo,
# rumah_bangsawan, benteng_desa) perlu visual/handler di sistem Build Anda.
var buildings: Dictionary = (Rulesets.rules()["buildings"] as Dictionary).duplicate(true)

# Data Sesi Permainan Aktif
var is_in_world: bool = false
var defer_initial_chunks: bool = false
var is_building_mode: bool = false
var world_name: String = "Nusantara Purba"
var world_seed: int = 20260513
var player_name: String = "Kepala Desa"
var player_appearance: Dictionary = {
	"kulit": 1,
	"rambut": 0,
	"gaya": 2,
	"wajah": 0,
	"baju": 0
}

var current_era: int = 0
var resources: Dictionary = _default_resources()
## id -> true once the player has ever owned any of that unique resource (drives HUD chip visibility).
var unique_seen: Dictionary = {}
var occupied_cells: Dictionary = {}
var saved_player_pos: Vector2 = Vector2.ZERO
var pending_chunks_data: Dictionary = {}
var has_pending_load: bool = false

var playtime_seconds: float = 0.0
var _autosave_timer: float = 0.0
var debug_world: bool = "--debug-world" in OS.get_cmdline_user_args()
var _debug_world_timer: float = 0.0
## Whether this world has been saved since it was started or loaded; a debug world file of
## a session that never saved is removed when the player leaves (prune_debug_worlds).
var _saved_this_session: bool = false
const DEBUG_DIR: String = "user://debug/"

## The game's name, shown in the window title, the main menu and the loading screen.
## application/config/name stays "geminigame": it names the user:// folder, and changing it
## would leave existing saves behind.
const GAME_TITLE: String = "The Chronicles"
## The credit line under the main menu.
const GAME_CREDIT: String = "The Chronicles (Base Game) by : Komang Satria Bagas Bramantara"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	get_window().title = GAME_TITLE
	get_tree().set_auto_accept_quit(false)
	var tm: Node = get_node_or_null("/root/TimeManager")
	if tm != null:
		tm.month_passed.connect(_on_month_passed)
		tm.day_passed.connect(_on_day_passed_villagers)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _can_save_now():
			save_autosave()
		prune_debug_worlds(true)
		get_tree().quit()

func _process(delta: float) -> void:
	if not is_in_world:
		return

	playtime_seconds += delta
	_autosave_timer += delta

	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_autosave_timer = 0.0
		if save_autosave():
			autosave_triggered.emit("Autosave tersimpan (5 menit bermain)")

	if debug_world:
		_debug_world_timer += delta
		if _debug_world_timer >= DEBUG_WORLD_INTERVAL:
			_debug_world_timer = 0.0
			write_debug_world()

func _can_save_now() -> bool:
	if is_in_world:
		return true
	return get_tree().get_first_node_in_group("player") != null

# ---------- AKSES SurvivalTechSystem ----------
func _tech() -> Node:
	var n: Node = get_node_or_null("/root/SurvivalTechSystem")
	if n != null:
		return n
	return get_tree().get_first_node_in_group("survival_tech_system")

# ---------- INISIALISASI DUNIA BARU ----------
func start_new_world(p_name: String, appearance: Dictionary, w_name: String, w_seed: int) -> void:
	player_name = p_name.strip_edges() if p_name.strip_edges() != "" else "Kepala Desa"
	player_appearance = appearance.duplicate(true)
	world_name = w_name.strip_edges() if w_name.strip_edges() != "" else "Nusantara Purba"
	world_seed = w_seed
	villagers_data.clear()
	_npc_spawn_counter = 0

	current_era = 0
	max_health = 100
	health = 100
	is_dead = false
	has_home_tent = false
	home_tent_pos = Vector2.ZERO
	resources = _default_resources()
	unique_seen = {}
	path_choices = {}
	villager_bonds = VillagerBonds.new()
	affection = PlayerAffection.new()
	recent_deaths = []
	occupied_cells = {}
	saved_player_pos = Vector2.ZERO
	spawn_pos = Vector2.ZERO
	spawn_pending = true        # titik awal acak dipilih WorldManager setelah peta dunia dibuat
	population = null
	known_npcs = {}
	job = JobBoard.new()
	_saved_this_session = false
	pending_chunks_data = {}
	has_pending_load = false
	is_building_mode = false
	playtime_seconds = 0.0
	_autosave_timer = 0.0
	is_in_world = true

	var tech: Node = _tech()
	if tech != null:
		tech.reset_state()
	init_chief_line()

# ---------- EKONOMI ----------
func get_resource(res_type: String) -> int:
	return int(resources.get(res_type, 0))

func has_resources(cost: Dictionary) -> bool:
	for k in cost.keys():
		if int(resources.get(k, 0)) < int(cost[k]):
			return false
	return true

## Fresh resource table: the base resources plus every unique resource, all at 0.
func _default_resources() -> Dictionary:
	var d: Dictionary = (Rulesets.rules()["start_resources"] as Dictionary).duplicate()
	for id in UniqueResources.IDS:
		if not d.has(id):
			d[id] = 0
	return d

func _rule_era_names() -> Array[String]:
	var out: Array[String] = []
	for e in Rulesets.rules()["eras"]:
		out.append(str(e["name"]))
	return out

## Upgrade cost out of each era but the last (an era without "upgrade_cost" ends the list).
func _rule_era_costs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in Rulesets.rules()["eras"]:
		if not (e as Dictionary).has("upgrade_cost"):
			break
		out.append(e["upgrade_cost"])
	return out

## era index -> {"cost", "slot"}: the local-road upgrade out of that era.
func _rule_era_alt_costs() -> Dictionary:
	var out: Dictionary = {}
	var eras: Array = Rulesets.rules()["eras"]
	for i in eras.size():
		if (eras[i] as Dictionary).has("alt_upgrade"):
			out[i] = eras[i]["alt_upgrade"]
	return out

## Adds [param amount] of [param res_type]; marks a unique resource as "ever owned" when amount > 0.
func add_resource(res_type: String, amount: int) -> void:
	resources[res_type] = maxi(0, int(resources.get(res_type, 0)) + amount)
	if amount > 0 and UniqueResources.is_unique(res_type):
		unique_seen[res_type] = true
	resources_changed.emit()

func spend_resource(res_type: String, amount: int) -> bool:
	if int(resources.get(res_type, 0)) < amount:
		return false
	resources[res_type] = int(resources[res_type]) - amount
	resources_changed.emit()
	return true

# ---------- BANGUNAN (era + teknologi) ----------
# Mengembalikan "" jika terbuka, selain itu alasan terkunci.
func get_building_lock_reason(b_id: String) -> String:
	if not buildings.has(b_id):
		return "Bangunan tidak dikenal"
	var b: Dictionary = buildings[b_id]
	var need_era: int = int(b.get("era", 0))
	if current_era < need_era:
		return "Butuh %s" % era_names[clampi(need_era, 0, era_names.size() - 1)]
	var req_tech: String = str(b.get("req_tech", ""))
	if req_tech != "":
		var tech: Node = _tech()
		if tech != null and not tech.is_tech_unlocked(req_tech):
			return "Riset: %s" % tech.get_tech_name(req_tech)
	return ""

func is_building_unlocked(b_id: String) -> bool:
	return get_building_lock_reason(b_id) == ""

func can_afford_building(b_id: String) -> bool:
	if not buildings.has(b_id):
		return false
	if not is_building_unlocked(b_id):
		return false
	return has_resources(buildings[b_id].get("cost", {}))

func purchase_building(b_id: String, cell: Vector2i) -> bool:
	if not can_afford_building(b_id):
		return false
	var cost: Dictionary = buildings[b_id].get("cost", {})
	for k in cost.keys():
		resources[k] = int(resources[k]) - int(cost[k])
	occupied_cells[cell] = b_id
	resources_changed.emit()
	return true

# ---------- ERA ----------
## Resource cost to leave the current era by [param path] (PATH_LOGAM standard, PATH_LOKAL
## local road). Returns {} at the top era or when this era has no road of that kind.
func get_era_cost(path: String = PATH_LOGAM) -> Dictionary:
	if current_era >= era_names.size() - 1 or current_era >= era_upgrade_costs.size():
		return {}
	if path == PATH_LOKAL:
		var alt: Dictionary = era_upgrade_alt_costs.get(current_era, {}) as Dictionary
		return alt.get("cost", {}) as Dictionary
	return era_upgrade_costs[current_era]

## True when the resources cover the era-upgrade cost of [param path].
func can_afford_era_cost(path: String = PATH_LOGAM) -> bool:
	var cost: Dictionary = get_era_cost(path)
	if cost.is_empty():
		return false
	return has_resources(cost)

# Syarat teknologi zaman (diisi SurvivalTechSystem). {ok, reason}
func get_era_tech_gate() -> Dictionary:
	var tech: Node = _tech()
	if tech != null and tech.has_method("check_era_techs"):
		return tech.check_era_techs()
	return { "ok": true, "reason": "" }

## True when the era can be upgraded by [param path] (cost affordable and tech gate met).
func can_upgrade_era(path: String = PATH_LOGAM) -> bool:
	if not can_afford_era_cost(path):
		return false
	return bool(get_era_tech_gate().get("ok", true))

## Pays the standard or local-road cost of [param path] and advances the era.
func upgrade_era(path: String = PATH_LOGAM) -> bool:
	if not can_upgrade_era(path):
		return false
	var cost: Dictionary = get_era_cost(path)
	for k in cost.keys():
		resources[k] = int(resources[k]) - int(cost[k])
	current_era += 1
	resources_changed.emit()
	era_upgraded.emit()
	return true

## Records that [param slot] (e.g. "perunggu", "zaman_besi") was reached by [param path]
## (PATH_LOGAM | PATH_LOKAL) and emits culture_path_changed with the overall culture path.
func set_path_choice(slot: String, path: String) -> void:
	if slot == "":
		return
	path_choices[slot] = path
	culture_path_changed.emit(get_culture_path())

## Overall culture: "lokal" if any choice is local, else "logam" if any is metal, else "".
func get_culture_path() -> String:
	var values: Array = path_choices.values()
	if values.has(PATH_LOKAL):
		return PATH_LOKAL
	if values.has(PATH_LOGAM):
		return PATH_LOGAM
	return ""

# Dipakai tombol debug (tanpa biaya & syarat)
func debug_set_era(idx: int) -> void:
	current_era = clampi(idx, 0, era_names.size() - 1)
	resources_changed.emit()
	era_upgraded.emit()

# ---------- SISTEM SAVE & LOAD (MANUAL VS AUTOSAVE TERPISAH) ----------
## The file of manual slot [param slot_idx]: its world file, or its old .dat save while
## the slot has not been saved since.
func get_manual_slot_path(slot_idx: int) -> String:
	return _existing_save("%smanual_%d.json" % [SAVE_DIR, slot_idx], "%smanual_%d.dat" % [SAVE_DIR, slot_idx])

## The autosave file: the world file, or the old .dat autosave while there is no new one.
func autosave_path() -> String:
	return _existing_save(AUTOSAVE_PATH, AUTOSAVE_PATH_OLD)

func _existing_save(json_path: String, old_path: String) -> String:
	if not FileAccess.file_exists(json_path) and FileAccess.file_exists(old_path):
		return old_path
	return json_path

## Writes the current state as a world file to [param path].
## A slot's old .dat save is deleted once its world file is written over it.
func _write_world_file(path: String, label: String, is_auto: bool) -> bool:
	var doc: Dictionary = WorldFile.from_state(_collect_current_state(label, is_auto), population)
	var ok: bool = WorldFile.write(path, doc, false)
	if not ok:
		return false
	_saved_this_session = true
	var old: String = path.get_basename() + ".dat"
	if path.begins_with(SAVE_DIR) and FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
	if debug_world:
		_write_debug_copy(doc)
	return true

## Writes the world as it is now to user://debug/<world>/world.json (debug-world mode);
## the path to open in an editor is printed the first time.
func write_debug_world() -> void:
	if _can_save_now():
		_write_debug_copy(WorldFile.from_state(_collect_current_state("Debug", true), population))

func _write_debug_copy(doc: Dictionary) -> void:
	var path: String = DEBUG_DIR + _debug_folder(world_name) + "/world.json"
	var first: bool = not FileAccess.file_exists(path)
	if WorldFile.write(path, doc, true) and first:
		print("[debug-world] %s" % ProjectSettings.globalize_path(path))


## Folder name under user://debug/ for world [param w_name].
static func _debug_folder(w_name: String) -> String:
	var f: String = w_name.to_lower().validate_filename().replace(" ", "_")
	return f if f != "" else "world"


## Removes debug world files that no save stands behind: the folder of a world with no save
## file left, and the current world's folder when this session never saved. Called at start,
## when the player leaves a world, and after a save is deleted.
func prune_debug_worlds(leaving_world: bool = false) -> void:
	var dir := DirAccess.open(DEBUG_DIR)
	if dir == null:
		return
	var kept: Dictionary = {}
	for path in _all_save_paths():
		kept[_debug_folder(_save_world_name(path))] = true
	if leaving_world and not _saved_this_session:
		kept.erase(_debug_folder(world_name))
	for folder in dir.get_directories():
		if kept.has(folder):
			continue
		var sub: String = DEBUG_DIR + folder
		for f in DirAccess.get_files_at(sub):
			DirAccess.remove_absolute(sub + "/" + f)
		DirAccess.remove_absolute(sub)


## Every save file there is: autosave, manual slots (world file or old .dat), extras.
func _all_save_paths() -> Array[String]:
	var out: Array[String] = []
	for p in [autosave_path(), get_manual_slot_path(1), get_manual_slot_path(2), get_manual_slot_path(3)]:
		if FileAccess.file_exists(p):
			out.append(p)
	out.append_array(get_extra_save_files())
	return out


## The save written most recently (any slot), or "" when there is none. The main menu
## continues from it and paints its backdrop from it.
func latest_save_path() -> String:
	var best: String = ""
	var best_time: int = -1
	for p in _all_save_paths():
		var t: int = FileAccess.get_modified_time(p)
		if t > best_time:
			best_time = t
			best = p
	return best


## The world name stored in the save at [param path], read cheaply: a world file keeps it
## near the top, so only the first few kilobytes are read.
func _save_world_name(path: String) -> String:
	if path.get_extension().to_lower() == "json":
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			return ""
		var head: String = f.get_buffer(4096).get_string_from_utf8()
		f.close()
		var re := RegEx.create_from_string('"world_name"\\s*:\\s*"((?:[^"\\\\]|\\\\.)*)"')
		var m: RegExMatch = re.search(head)
		return str(JSON.parse_string('"%s"' % m.get_string(1))) if m else ""
	return str(read_save_metadata(path).get("world_name", ""))

func _collect_current_state(save_label: String, is_auto: bool) -> Dictionary:
	var p_pos: Vector2 = saved_player_pos
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		# Dunia melingkar: simpan selalu dalam koordinat terbungkus (-16000..15999 tile)
		p_pos = WorldGen.wrap_pos(player.global_position)
		if "kustom_penampilan" in player:
			player_appearance = player.kustom_penampilan.duplicate(true)

	var chunks_snapshot: Dictionary = pending_chunks_data
	var wm := get_tree().get_first_node_in_group("world_manager")
	if wm and wm.has_method("export_chunks_data"):
		chunks_snapshot = wm.export_chunks_data()

	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var timestamp_str: String = "%04d-%02d-%02d %02d:%02d" % [
		dt["year"], dt["month"], dt["day"], dt["hour"], dt["minute"]
	]

	var tech_state: Dictionary = {}
	var tech: Node = _tech()
	if tech != null:
		tech_state = tech.export_state()

	return {
		"world_gen_version": WORLD_GEN_VERSION,
		"spawn_pos": spawn_pos,
		"health": health,
		"max_health": max_health,
		"has_home_tent": has_home_tent,
		"home_tent_pos": WorldGen.wrap_pos(home_tent_pos),
		"save_label": save_label,
		"is_autosave": is_auto,
		"timestamp": timestamp_str,
		"playtime": playtime_seconds,
		"world_name": world_name,
		"world_seed": world_seed,
		"ruleset": {"id": str(Rulesets.info.get("id", "")), "version": str(Rulesets.info.get("version", ""))},
		"player_name": player_name,
		"player_appearance": Rulesets.look_to_ids(player_appearance),
		"player_pos": p_pos,
		"current_era": current_era,
		"resources": resources.duplicate(true),
		"unique_seen": unique_seen.duplicate(true),
		"path_choices": path_choices.duplicate(true),
		"occupied_cells": occupied_cells.duplicate(true),
		"chunks": chunks_snapshot,
		"villagers_data": _looks_in_profiles(serialize_all_active_npcs(), true),
		"npc_spawn_counter": _npc_spawn_counter,
		"tech_state": tech_state,
		"time_state": _time_state(),
		"villager_bonds": villager_bonds.bonds.duplicate(),
		"affection": affection.to_dict(),
		"recent_deaths": recent_deaths.duplicate(true),
		"known_npcs": known_npcs.keys(),
		"job": job.to_dict(),
		"chief_line": {
			"birth": chief_birth.duplicate(),
			"death_age": chief_death_age,
			"generation": chief_generation,
			"heir": _looks_in_profiles([heir], true)[0] if not heir.is_empty() else {},
		},
	}

func save_autosave() -> bool:
	if not _can_save_now():
		return false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	return _write_world_file(AUTOSAVE_PATH, "Autosave", true)

func save_manual(slot_idx: int) -> bool:
	if not _can_save_now():
		return false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var normalized_slot: int = maxi(1, slot_idx)
	return _write_world_file("%smanual_%d.json" % [SAVE_DIR, normalized_slot], "Slot Manual %d" % normalized_slot, false)

func save_game(slot_idx: int = 1) -> bool:
	return save_manual(slot_idx)

## The save at [param path] as one flat dictionary (the shape _collect_current_state
## makes), from a world file or an old .dat save; a world file adds "population".
func read_save_metadata(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	if path.get_extension().to_lower() == "json":
		return WorldFile.to_state(WorldFile.read(path))
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return {}
	var data: Variant = file.get_var()
	file.close()
	if data is Dictionary and not data.is_empty():
		return data

	# Cadangan jika file save disimpan dalam format teks JSON
	var txt: String = FileAccess.get_file_as_string(path)
	if txt.strip_edges() != "":
		var parsed: Variant = JSON.parse_string(txt)
		if parsed is Dictionary and not parsed.is_empty():
			return parsed
	return {}

func get_extra_save_files() -> Array[String]:
	var known_paths: Array[String] = [AUTOSAVE_PATH, AUTOSAVE_PATH_OLD]
	for i in range(1, 4):
		known_paths.append("%smanual_%d.json" % [SAVE_DIR, i])
		known_paths.append("%smanual_%d.dat" % [SAVE_DIR, i])
	var extras: Array[String] = []
	for folder in [SAVE_DIR, "user://"]:
		var dir := DirAccess.open(folder)
		if not dir:
			continue
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir():
				var ext: String = fname.get_extension().to_lower()
				if ext in ["dat", "save", "json"]:
					var full_path: String = folder + fname
					if not known_paths.has(full_path) and not extras.has(full_path):
						if not read_save_metadata(full_path).is_empty():
							extras.append(full_path)
			fname = dir.get_next()
		dir.list_dir_end()
	return extras

func load_from_path(path: String) -> bool:
	var data: Dictionary = read_save_metadata(path)
	if data.is_empty():
		return false
	# The world file holds the population; an old save gets it built from the seed and start.
	population = null
	_saved_this_session = false

	world_name = data.get("world_name", "Nusantara Purba")
	world_seed = int(data.get("world_seed", 20260513))
	player_name = data.get("player_name", "Kepala Desa")
	player_appearance = Rulesets.look_from_ids(data.get("player_appearance", { "kulit": 1, "rambut": 0, "gaya": 2, "wajah": 0, "baju": 0 }))
	current_era = int(data.get("current_era", 0))
	# Merge over defaults so older saves (without unique resources) gain the new keys at 0
	resources = _default_resources()
	var loaded_res: Dictionary = data.get("resources", {})
	for k in loaded_res.keys():
		resources[k] = int(loaded_res[k])
	unique_seen = (data.get("unique_seen", {}) as Dictionary).duplicate(true)
	path_choices = (data.get("path_choices", {}) as Dictionary).duplicate(true)
	playtime_seconds = float(data.get("playtime", 0.0))
	max_health = int(data.get("max_health", 100))
	health = clampi(int(data.get("health", max_health)), 1, max_health)
	is_dead = false
	villagers_data.clear()
	_npc_spawn_counter = int(data.get("npc_spawn_counter", 0))

	var save_ver: int = int(data.get("world_gen_version", 1))
	if save_ver < WORLD_GEN_VERSION:
		# Save dari dunia lama: peta berbeda total. Era, resource, kustomisasi dipertahankan;
		# bangunan/chunk/warga dibuang dan titik awal baru dipilih.
		pending_chunks_data = {}
		occupied_cells = {}
		has_home_tent = false
		home_tent_pos = Vector2.ZERO
		saved_player_pos = Vector2.ZERO
		spawn_pos = Vector2.ZERO
		spawn_pending = true
		_npc_spawn_counter = 0
	else:
		var raw_pos: Variant = data.get("player_pos", Vector2.ZERO)
		saved_player_pos = raw_pos if raw_pos is Vector2 else Vector2.ZERO
		var raw_spawn: Variant = data.get("spawn_pos", Vector2.ZERO)
		spawn_pos = raw_spawn if raw_spawn is Vector2 else Vector2.ZERO
		spawn_pending = false
		occupied_cells = data.get("occupied_cells", {}).duplicate(true)
		pending_chunks_data = data.get("chunks", {}).duplicate(true)
		has_home_tent = bool(data.get("has_home_tent", false))
		var raw_tent: Variant = data.get("home_tent_pos", Vector2.ZERO)
		home_tent_pos = raw_tent if raw_tent is Vector2 else Vector2.ZERO
		for v in _looks_in_profiles(Rulesets.dicts(data.get("villagers_data", [])), false):
			villagers_data.append(v)
		_npc_spawn_counter = int(data.get("npc_spawn_counter", villagers_data.size()))
		if data.get("population") is Dictionary:
			population = WorldPopulation.from_dict(world_seed, data["population"])

	# Progress teknologi (save lama tanpa "tech_state" -> tech zaman sebelumnya dianggap dikuasai)
	var tech: Node = _tech()
	if tech != null:
		var ts: Variant = data.get("tech_state", {})
		tech.import_state(ts if ts is Dictionary else {})

	# Calendar and the chief's line; an older save has neither: default date, a chief of the
	# starting age born that many years before it, and a freshly drawn age of death.
	var tm_load: Node = get_node_or_null("/root/TimeManager")
	if tm_load != null:
		tm_load.import_state(data.get("time_state", {}))
	_import_chief_line(data.get("chief_line", {}))
	# Story 011: an older save has no grown bonds; every pair falls back to the starting rule
	villager_bonds = VillagerBonds.new()
	var raw_bonds: Variant = data.get("villager_bonds", {})
	if raw_bonds is Dictionary:
		villager_bonds.bonds = (raw_bonds as Dictionary).duplicate()
	# An older save has no affection record: everyone starts from the rule, and villagers
	# saved with a relationship keep it (VillagerNPC.setup_from_profile).
	var raw_aff: Variant = data.get("affection", {})
	affection = PlayerAffection.from_dict(raw_aff if raw_aff is Dictionary else {})
	known_npcs = {}
	for id in data.get("known_npcs", []):
		known_npcs[str(id)] = true
	job = JobBoard.from_dict(data.get("job", {}) if data.get("job", {}) is Dictionary else {})
	recent_deaths = []
	for d in data.get("recent_deaths", []):
		if d is Dictionary:
			recent_deaths.append(d)

	has_pending_load = true
	is_building_mode = false
	_autosave_timer = 0.0
	is_in_world = true
	return true

## Deletes the save at [param path]. Deleting a slot's world file also deletes that slot's
## old .dat save, which would otherwise show in the emptied slot again.
## Remembers that the player has talked with villager [param npc_id].
func mark_npc_known(npc_id: String) -> void:
	if npc_id != "":
		known_npcs[npc_id] = true


## Age in years now of world character [param character_id] (WorldPopulation); -1 when
## unknown.
func character_age(character_id: String) -> int:
	if population == null:
		return -1
	var c: Dictionary = population.character(character_id)
	if c.is_empty():
		return -1
	var end: int = int(c["died"]) if c["died"] != null else years_since_start()
	return end - int(c["born"])


## Whole years since the world began (the population's year 0).
func years_since_start() -> int:
	var tm: Node = get_node_or_null("/root/TimeManager")
	return int(tm.year) - TimeManager.START_YEAR if tm != null else 0


func delete_save_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if path.begins_with(SAVE_DIR) and path.get_extension() == "json":
		var old: String = path.get_basename() + ".dat"
		if FileAccess.file_exists(old):
			DirAccess.remove_absolute(old)
	prune_debug_worlds()

func quit_game_with_autosave() -> void:
	if _can_save_now():
		save_autosave()
	prune_debug_worlds(true)
	get_tree().quit()

# ---------- HEALTH, KLAIM TENDA & RESPAWN ----------
func take_player_damage(amount: int) -> void:
	if is_dead or not is_in_world:
		return
	var dmg: int = amount
	var tech: Node = _tech()
	if tech != null and tech.has_method("modify_incoming_damage"):
		dmg = tech.modify_incoming_damage(amount)   # pelindung mengurangi damage
	health = maxi(0, health - dmg)
	if dmg > 0:
		conversation_interrupted.emit(null)
	health_changed.emit(health, max_health)
	if health <= 0:
		chief_dies("tempur")

func heal_player(amount: int) -> void:
	if is_dead:
		return
	health = mini(max_health, health + amount)
	health_changed.emit(health, max_health)

func eat_food_to_heal() -> bool:
	if is_dead or health >= max_health:
		return false
	if int(resources.get("makanan", 0)) < 2:
		return false
	resources["makanan"] = int(resources["makanan"]) - 2
	resources_changed.emit()
	heal_player(25)
	return true

func claim_home_tent(tent_world_pos: Vector2) -> void:
	has_home_tent = true
	home_tent_pos = tent_world_pos
	home_tent_changed.emit(true, home_tent_pos)

func is_claimed_home_tent(tent_world_pos: Vector2) -> bool:
	return has_home_tent and WorldGen.torus_dist_px(home_tent_pos, tent_world_pos) < 18.0

func get_respawn_position() -> Vector2:
	if has_home_tent:
		return home_tent_pos + Vector2(0.0, 26.0)
	return spawn_pos

# ---------- GARIS KETURUNAN KEPALA SUKU (story 003) ----------
func _time() -> Node:
	return get_node_or_null("/root/TimeManager")

func _time_state() -> Dictionary:
	var tm: Node = _time()
	return tm.export_state() if tm != null else {}

## A new world: the calendar restarts and the first chief is a young adult with an age of
## death drawn from the lifespan range.
func init_chief_line() -> void:
	var tm: Node = _time()
	if tm != null:
		tm.reset()
	chief_generation = 1
	heir = {}
	last_death_cause = ""
	chief_birth = tm.birth_date_for_age(TimeManager.CHIEF_START_AGE) if tm != null else {}
	chief_death_age = _draw_death_age()

func _import_chief_line(raw: Variant) -> void:
	var tm: Node = _time()
	var line: Dictionary = raw if raw is Dictionary else {}
	heir = (line.get("heir", {}) as Dictionary).duplicate(true) if line.get("heir", {}) is Dictionary else {}
	if not heir.is_empty():
		heir = _looks_in_profiles([heir], false)[0]
	chief_generation = maxi(int(line.get("generation", 1)), 1)
	last_death_cause = ""
	var birth: Variant = line.get("birth", {})
	if birth is Dictionary and not (birth as Dictionary).is_empty():
		chief_birth = (birth as Dictionary).duplicate()
	else:
		chief_birth = tm.birth_date_for_age(TimeManager.CHIEF_START_AGE) if tm != null else {}
	chief_death_age = int(line.get("death_age", 0))
	if chief_death_age <= 0:
		chief_death_age = _draw_death_age()

## Age of death for the chief now leading: a draw from the lifespan range, repeatable for the
## same world and generation.
func _draw_death_age() -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d" % [world_seed, chief_generation])
	return rng.randi_range(TimeManager.LIFESPAN_MIN, TimeManager.LIFESPAN_MAX)

## The chief's age in full years (0 before the line exists).
func get_chief_age() -> int:
	var tm: Node = _time()
	if tm == null or chief_birth.is_empty():
		return 0
	return tm.age_of(chief_birth)

func _on_month_passed(_month: int, _year: int) -> void:
	if is_in_world and not is_dead:
		_close_job_month()
	if is_in_world and not is_dead and chief_death_age > 0 and get_chief_age() >= chief_death_age:
		chief_dies("usia_tua")


# ---------- PEKERJAAN (design/social-ladder.md §2) ----------
## Takes job [param job_id] from village [param village_id]; false when the village will not
## hire the player (relation below jobs.json settings.min_relation) or a job is held.
func take_job(job_id: String, village_id: String) -> bool:
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	if job.job_id != "" or vdm == null or not vdm.villages.has(village_id):
		return false
	var v: Dictionary = vdm.villages[village_id]
	if int(v.get("relation", 0)) < int(Rulesets.job_settings().get("min_relation", 0)):
		return false
	job.take(job_id, village_id, str(v["village_name"]))
	job_changed.emit()
	return true


## Leaves the job; the village takes it a little ill (settings.relation_quit).
func quit_job() -> void:
	if job.job_id == "":
		return
	var v_id: String = job.village_id
	job.quit()
	_job_relation(v_id, int(Rulesets.job_settings().get("relation_quit", 0)))
	job_changed.emit()


## Hands in what the player owes this month from their stores; returns what was taken.
func deliver_job_quota() -> Dictionary:
	var have: Dictionary = {}
	for r in job.remaining():
		have[r] = get_resource(r)
	var taken: Dictionary = job.deliver(have)
	for r in taken:
		spend_resource(r, int(taken[r]))
	if not taken.is_empty():
		job_changed.emit()
	return taken


## [param amount] of [param res] gathered by [param source] ("pungut" or "buru"), raised by
## the player's job skill. Fractions are carried until they make a whole one.
func skilled_yield(res: String, amount: int, source: String) -> int:
	var extra: float = float(amount) * (job.yield_mult(res, source) - 1.0) + float(_skill_yield_carry.get(res, 0.0))
	var whole: int = int(floor(extra))
	_skill_yield_carry[res] = extra - float(whole)
	return amount + whole


func _close_job_month() -> void:
	var v_id: String = job.village_id
	var r: Dictionary = job.month_end()
	match str(r["outcome"]):
		"none":
			return
		"paid":
			var parts: Array[String] = []
			for res in r["pay"]:
				add_resource(res, int(r["pay"][res]))
				parts.append("%d %s" % [int(r["pay"][res]), res])
			job_notice.emit("Upah %s dari Desa %s: %s" % [r["job"], r["village"], ", ".join(parts)])
		"missed":
			job_notice.emit("Setoran %s untuk Desa %s bulan ini kurang. Sekali lagi, kamu diberhentikan." % [r["job"], r["village"]])
		"dismissed":
			job_notice.emit("Kamu diberhentikan sebagai %s oleh Desa %s." % [r["job"], r["village"]])
	_job_relation(v_id, int(r.get("relation", 0)))
	job_changed.emit()


func _job_relation(village_id: String, delta: int) -> void:
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	if delta != 0 and vdm != null and vdm.villages.has(village_id):
		vdm.modify_village_relation(village_id, delta)

## The chief dies of [param cause] ("usia_tua" or "tempur"); an heir is made if none is waiting.
## play continues after the HUD's succession screen calls continue_as_heir().
func chief_dies(cause: String) -> void:
	if is_dead:
		return
	health = 0
	is_dead = true
	last_death_cause = cause
	ensure_heir()
	health_changed.emit(health, max_health)
	player_died.emit()

## The heir waiting to lead, made at its simplest when there is none: the chief's look with a
## new hair colour and a new name of the same gender, a young adult.
func ensure_heir() -> Dictionary:
	if not heir.is_empty():
		return heir
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("heir:%d:%d" % [world_seed, chief_generation])
	var look: Dictionary = player_appearance.duplicate(true)
	var race: Dictionary = Rulesets.race_of(look)
	look["rambut"] = rng.randi_range(0, (race["hair"] as Array).size() - 1)
	var female: bool = str(look.get("gender", "laki")) == "perempuan"
	var names: Array[String] = race_names(race, female)
	var new_name: String = names[rng.randi_range(0, names.size() - 1)]
	if new_name == player_name:
		new_name = names[(names.find(new_name) + 1) % names.size()]
	heir = {"name": new_name, "appearance": look, "age": TimeManager.HEIR_AGE}
	return heir

## The heir takes over after the chief's death. Resources, techs, era and buildings stay as they
## are (they belong to the village, not the person); the heir gets a name, a look, a birth date
## and an age of death of their own, and appears at the home tent.
func continue_as_heir() -> void:
	var h: Dictionary = ensure_heir()
	var old_name: String = player_name
	player_name = str(h.get("name", player_name))
	player_appearance = (h.get("appearance", player_appearance) as Dictionary).duplicate(true)
	chief_generation += 1
	var tm: Node = _time()
	chief_birth = tm.birth_date_for_age(int(h.get("age", TimeManager.HEIR_AGE))) if tm != null else {}
	chief_death_age = _draw_death_age()
	heir = {}
	# The heir is another person: the job and the skill were the old chief's.
	job = JobBoard.new()
	job_changed.emit()
	respawn_player()
	chief_succeeded.emit(old_name, player_name, last_death_cause)

func respawn_player() -> void:
	health = max_health
	is_dead = false
	health_changed.emit(health, max_health)
	player_respawned.emit()

# ---------- IKATAN, DUKA & MOGOK WARGA (story 011) ----------
## Living villagers in play.
func living_villagers() -> Array:
	var out: Array = []
	for npc in get_tree().get_nodes_in_group("npc"):
		if is_instance_valid(npc) and not npc.is_queued_for_deletion() and npc.get("npc_id") != null:
			out.append(npc)
	return out

## Absolute game day (days since the calendar began).
func game_day() -> int:
	var tm: Node = _time()
	if tm == null:
		return 0
	return (int(tm.year) * TimeManager.MONTHS_PER_YEAR + int(tm.month) - 1) * TimeManager.DAYS_PER_MONTH + int(tm.day) - 1

func _on_day_passed_villagers(_d: int, _m: int, _y: int) -> void:
	if not is_in_world:
		return
	var vs: Array = living_villagers()
	villager_bonds.daily_growth(vs)
	for v in vs:
		if v.has_method("recover_morale_day"):
			v.recover_morale_day()
	var today: int = game_day()
	for i in range(recent_deaths.size() - 1, -1, -1):
		if today - int(recent_deaths[i].get("day", today)) > VillagerBonds.DEATH_TALK_DAYS:
			recent_deaths.remove_at(i)

## A villager died (called by VillagerNPC._die with its saved facts): everyone bonded strongly
## enough grieves, the death is remembered for the village talk, and its bonds are dropped.
func report_villager_death(dead: Dictionary, cause: String) -> void:
	var dead_id: String = str(dead.get("npc_id", ""))
	for v in living_villagers():
		if str(v.get("npc_id")) == dead_id or not v.has_method("grieve"):
			continue
		var bond: int = villager_bonds.get_bond_to_dead(v, dead)
		if bond >= VillagerBonds.GRIEF_BOND_THRESHOLD:
			v.grieve(str(dead.get("npc_name", "")), bond)
	recent_deaths.append({"name": str(dead.get("npc_name", "")), "cause": cause, "day": game_day()})
	if cause == "pemain":
		_affection_after_kill(dead)
	villager_bonds.forget(dead_id)
	villager_died.emit(dead_id, str(dead.get("npc_name", "")), cause)

# ---------- AFFECTION FOR THE PLAYER (social-ladder.md piece 3) ----------

## The village_id of the player's home village in VillageDiplomacyManager; "" when none.
func home_village_id() -> String:
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	if population == null or vdm == null:
		return ""
	for vid in vdm.villages:
		if str((vdm.villages[vid] as Dictionary).get("vil", "")) == population.home_village:
			return str(vid)
	return ""


## What [PlayerAffection] needs to work out where someone starts.
func affection_ctx() -> Dictionary:
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	var family_ids: Array[String] = []
	if population != null:
		for c in population.player_family():
			family_ids.append(str(c["id"]))
	return {
		"cfg": Rulesets.affection(),
		"pop": population,
		"home_village": home_village_id(),
		"village_relation": func(vid: String) -> int:
			if vdm != null and vdm.villages.has(vid):
				return int((vdm.villages[vid] as Dictionary).get("relation", 0))
			return 0,
		"family_bond": func(npc: Node) -> int:
			var best: int = 0
			for v in living_villagers():
				if v != npc and family_ids.has(PlayerAffection.key_of(v)):
					best = maxi(best, villager_bonds.get_bond(npc, v))
			return best,
	}


## How much [param npc] likes the player now (0..100).
func affection_of(npc: Node) -> int:
	return affection.value_for(npc, affection_ctx())


## Living, standing villagers within the witness radius of [param pos], except [param skip].
func _onlookers(pos: Vector2, skip: Node, radius: float) -> Array:
	var out: Array = []
	for v in living_villagers():
		if v == skip or not v is Node2D or v.get("is_wounded") == true:
			continue
		if (v as Node2D).global_position.distance_to(pos) <= radius:
			out.append(v)
	return out


## The player struck [param victim] (once per fight): the victim and the onlookers like the
## player less.
func affection_after_hit(victim: Node) -> void:
	var cfg: Dictionary = Rulesets.affection()
	victim.call("shift_affection", -int(cfg["hit_victim"]))
	for v in _onlookers((victim as Node2D).global_position, victim, float(cfg["witness_radius"])):
		v.call("shift_affection", -int(cfg["hit_witness"]))


## The player killed the villager saved as [param dead]: its kin and friends turn against the
## player in proportion to how close they were and hold a grudge, onlookers turn too, and the
## dead one's village thinks less of the player's.
func _affection_after_kill(dead: Dictionary) -> void:
	var cfg: Dictionary = Rulesets.affection()
	var name_dead: String = str(dead.get("npc_name", ""))
	var dead_char: String = str(dead.get("character_id", dead.get("npc_id", "")))
	var kin: Array[String] = PlayerAffection.kin_of(population, dead_char)
	var pos: Vector2 = dead.get("pos", Vector2.ZERO) if dead.get("pos", null) is Vector2 else Vector2.ZERO
	var touched: Dictionary = {}
	for v in living_villagers():
		if str(v.get("npc_id")) == str(dead.get("npc_id", "")):
			continue
		var k: String = PlayerAffection.key_of(v)
		var bond: int = villager_bonds.get_bond_to_dead(v, dead)
		if kin.has(k):
			bond = maxi(bond, 90)
		var loss: int = 0
		if bond >= int(cfg["close_bond"]):
			loss = int(round(float(bond) * float(cfg["kill_per_bond"])))
			affection.add_grudge(k, name_dead, 0, game_day())
		if (v as Node2D).global_position.distance_to(pos) <= float(cfg["witness_radius"]):
			loss = maxi(loss, int(cfg["kill_witness"]))
		if loss > 0:
			v.call("shift_affection", -loss)
		touched[k] = true
	# Kin who are not in the world now learn of it all the same.
	for k in kin:
		if not touched.has(k) and population.character(k).get("died", null) == null:
			affection.add_grudge(k, name_dead, int(round(90.0 * float(cfg["kill_per_bond"]))), game_day())
	var vid: String = str(dead.get("village_id", ""))
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	if vid != "" and vdm != null and vdm.villages.has(vid):
		vdm.modify_village_relation(vid, -int(cfg["kill_village_relation"]))


## The player healed [param patient]: the patient and those close to them like the player more.
func affection_after_heal(patient: Node) -> void:
	var cfg: Dictionary = Rulesets.affection()
	patient.call("shift_affection", int(cfg["heal_patient"]))
	for v in living_villagers():
		if v != patient and villager_bonds.get_bond(v, patient) >= int(cfg["close_bond"]):
			v.call("shift_affection", int(cfg["heal_close"]))


## A line about the most recent death for the village talk, or "" when nobody died lately.
func death_talk_line() -> String:
	if recent_deaths.is_empty():
		return ""
	var d: Dictionary = recent_deaths[recent_deaths.size() - 1]
	var who: String = str(d.get("name", "seseorang"))
	match str(d.get("cause", "")):
		"binatang":
			return "%s tewas diterkam binatang buas. Akhir-akhir ini banyak binatang buas yang mengancam desa kita." % who
		"pemain":
			return "%s gugur di tangan kita sendiri. Darah di tanah itu belum kering; siapa yang menyaksikannya tak akan melupakannya." % who
	return "%s gugur karena lukanya tak sempat dirawat. Kita harus lebih cepat menolong yang terluka." % who

# ---------- SISTEM POPULASI & NPC PERADABAN ----------
## Given names of [param race] (a races.json entry) for one gender.
static func race_names(race: Dictionary, female: bool) -> Array[String]:
	return Rulesets.strings((race["names"] as Dictionary)["female" if female else "male"])

## A random appearance of [param race] using the global random generator. The draws are,
## in order: skin, hair colour, hair style, outfit (the order saves were made with).
static func random_look(race: Dictionary, gender: String) -> Dictionary:
	var look: Dictionary = {
		"gender": gender,
		"kulit": randi() % (race["skin"] as Array).size(),
		"rambut": randi() % (race["hair"] as Array).size(),
		"gaya": int(race["hair_styles"][randi() % (race["hair_styles"] as Array).size()]["style"]),
		"baju": randi() % (race["outfits"] as Array).size()
	}
	Rulesets.tag_race(look, race)
	return look

func get_recruited_villager_count() -> int:
	var count: int = 0
	for npc in get_tree().get_nodes_in_group("npc"):
		if is_instance_valid(npc) and not npc.is_queued_for_deletion() and npc.get("is_recruited") == true:
			count += 1
	return count

func generate_npc_profile(forced_gender: String = "", origin_type: String = "debug_house") -> Dictionary:
	_npc_spawn_counter += 1
	var gender: String = forced_gender
	if gender == "":
		gender = "perempuan" if (_npc_spawn_counter % 2 == 1) else "laki"

	# A random draw picks the race only when the ruleset has more than one.
	var race: Dictionary = Rulesets.pick_race(randi() if Rulesets.needs_race_tag() else 0)
	var name_pool: Array[String] = race_names(race, gender == "perempuan")
	var chosen_name: String = name_pool[(_npc_spawn_counter + randi()) % name_pool.size()]
	var traits: Array[String] = Rulesets.strings(race["traits"])
	var trait_str: String = traits[randi() % traits.size()]

	return {
		"npc_id": "npc_%d_%d" % [_npc_spawn_counter, randi_range(100, 999)],
		"npc_name": chosen_name,
		"gender": gender,
		"trait_name": trait_str,
		"relationship": randi_range(10, 22),
		"is_recruited": false,
		"origin_type": origin_type,
		"appearance": random_look(race, gender)
	}

## Copies of [param profiles] (dicts with an "appearance") with each appearance in the saved
## id form ([param to_ids] true) or back in the in-memory form (false). See Rulesets.look_to_ids.
static func _looks_in_profiles(profiles: Array, to_ids: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in profiles:
		if not p is Dictionary:
			continue
		var d: Dictionary = (p as Dictionary).duplicate(true)
		if d.get("appearance") is Dictionary:
			d["appearance"] = Rulesets.look_to_ids(d["appearance"]) if to_ids else Rulesets.look_from_ids(d["appearance"])
		out.append(d)
	return out

func serialize_all_active_npcs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for npc in get_tree().get_nodes_in_group("npc"):
		if is_instance_valid(npc) and not npc.is_queued_for_deletion() and npc.has_method("to_save_dict"):
			out.append(npc.to_save_dict())
	return out if not out.is_empty() else villagers_data.duplicate(true)

const TILE_PX: float = 16.0
const MIN_VILLAGE_DIST_M: float = 200.0   # Minimal 200 meter (3.200 px) antar desa
const MAX_VILLAGE_DIST_M: float = 400.0   # Maksimal 400 meter (6.400 px) dari desa tetangga

# Daftar desa yang tersebar rapi. Dunia melingkar: jarak dihitung lewat tepi dunia (torus).
func generate_spaced_villages(total_villages: int, seed_val: int, world_env: Node = null) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + 4040

	var villages: Array[Dictionary] = [
		{
			"name": "Desa Muara Kertajaya",
			"pos": spawn_pos,
			"is_home": true
		}
	]

	var nama_desa: Array[String] = [
		"Desa Wana Lestari", "Desa Bukit Surya", "Desa Lembah Tirta",
		"Desa Rimba Jati", "Desa Karang Agung", "Desa Teluk Permai",
		"Desa Padang Mekar", "Desa Sumber Wening"
	]

	var attempts: int = 0
	while villages.size() < total_villages and attempts < 400:
		attempts += 1

		# Pilih salah satu desa yang sudah ada sebagai titik acuan (anchor)
		var anchor: Vector2 = villages[rng.randi() % villages.size()]["pos"]
		var angle: float = rng.randf() * TAU
		var dist_px: float = rng.randf_range(MIN_VILLAGE_DIST_M, MAX_VILLAGE_DIST_M) * TILE_PX
		var candidate_pos: Vector2 = WorldGen.wrap_pos(anchor + Vector2(cos(angle), sin(angle)) * dist_px)

		# 1. Pastikan jarak ke SEMUA desa lain minimal 200 meter
		var too_close: bool = false
		for v in villages:
			if WorldGen.torus_dist_px(candidate_pos, v["pos"]) < MIN_VILLAGE_DIST_M * TILE_PX:
				too_close = true
				break
		if too_close:
			continue

		# 2. Pastikan lokasi berada di daratan (bukan laut/sungai/tebing)
		if world_env and world_env.has_method("_classify_tile"):
			var tx: int = int(floor(candidate_pos.x / TILE_PX))
			var ty: int = int(floor(candidate_pos.y / TILE_PX))
			var code: int = world_env._classify_tile(tx, ty)
			if not (code in [0, 1, 3]): # Hanya lahan terbuka, berhutan, atau dataran tinggi
				continue

		var v_name: String = nama_desa[(villages.size() - 1) % nama_desa.size()]
		villages.append({
			"name": v_name,
			"pos": candidate_pos.snapped(Vector2(TILE_PX, TILE_PX)),
			"is_home": false
		})

	return villages
