extends Node

# ==============================================================================
# VILLAGE DIPLOMACY & PROCEDURAL SETTLEMENT MANAGER (FIXED & GUARANTEED SPAWN)
# - Menjamin minimal 1 desa tetangga muncul dekat area awal (340 - 460 px)
# - Membersihkan semak/pohon liar di alun-alun desa agar tidak gagal spawn
# - Dilengkapi Kompas Penunjuk Arah Desa Terdekat di HUD + pintasan [F8]
# ==============================================================================

signal village_relation_changed(village_id: String, new_relation: int)
signal village_discovered(village_data: Dictionary)

const TILE_PX: float = 16.0
const VILLAGE_REGION_CHUNKS: int = 28                # 28 chunk = 7.168 px (448 meter) per region
const VILLAGE_REGION_MARGIN: int = 6                 # Margin tepi region = 1.536 px (96 meter)
const MIN_DISTANCE_FROM_ORIGIN: float = 4800.0       # Minimal 300 meter dari Desa Utama (0, 0)
const MIN_DISTANCE_BETWEEN_VILLAGES: float = 5600.0  # Minimal 350 meter antar desa tetangga
const VILLAGE_CLEARING_RADIUS: float = 280.0         # Area lapang 17,5 meter tanpa resource di sekitar desa
const SECTOR_SIZE: float = 256.0
## How warmly the player's own parents and siblings start towards the player (0..100).
const PLAYER_FAMILY_RELATION: int = 70

const VILLAGE_PREFIXES: Array[String] = [
	"Lembah", "Tepian", "Bukit", "Muara", "Batu", "Surya", "Tirta", "Cakra", "Bumi", "Telaga"
]
const VILLAGE_SUFFIXES: Array[String] = [
	"Aruna", "Kencana", "Mandala", "Wijaya", "Taruna", "Mahardika", "Nusantara", "Dharma", "Sentosa", "Kertajaya"
]

var villages: Dictionary = {}
var _scanned_sectors: Dictionary = {}
var _scan_timer: float = 0.0
var _initial_village_created: bool = false
var _trade_overlay: CanvasLayer = null
# Where each culture lives in this world; rebuilt when the world seed changes.
var _culture_map: CultureMap = null
var _culture_map_seed: int = 0

# UI Kompas Desa Terdekat
var _compass_layer: CanvasLayer
var _compass_pill: PanelContainer
var _compass_label: Label

func _ready() -> void:
	_build_compass_ui()
	if GameManager.has_signal("era_upgraded"):
		GameManager.era_upgraded.connect(_on_player_era_upgraded)

func reset_villages() -> void:
	villages.clear()
	_culture_map = null
	_scanned_sectors.clear()
	_initial_village_created = false

func _unhandled_input(event: InputEvent) -> void:
	# Pintasan [F8]: Pindah cepat ke desa terdekat untuk pengecekan instan
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		if GameManager.is_in_world:
			_teleport_player_to_nearest_village()
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not GameManager.is_in_world:
		if is_instance_valid(_compass_layer):
			_compass_layer.visible = false
		if not villages.is_empty():
			reset_villages()
		return

	if is_instance_valid(_compass_layer):
		_compass_layer.visible = true

	_scan_timer += delta
	if _scan_timer >= 0.6:
		_scan_timer = 0.0
		_ensure_initial_neighbor_village()
		_scan_sectors_around_player()

	_update_village_compass()

# ==============================================================================
# 1. JAMINAN DESA TETANGGA PERTAMA + PEMINDAIAN SEKTOR SEKITAR PEMAIN
# ==============================================================================
func _ensure_initial_neighbor_village() -> void:
	if _initial_village_created or not villages.is_empty():
		_initial_village_created = true
		return

	var wm := get_tree().get_first_node_in_group("world_manager")
	var candidate_regions: Array[Vector2i] = []
	for ry in range(-2, 3):
		for rx in range(-2, 3):
			if rx == 0 and ry == 0:
				continue
			candidate_regions.append(Vector2i(rx, ry))

	candidate_regions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.length_squared() < b.length_squared()
	)

	var parent_target: Node = get_tree().current_scene if get_tree().current_scene else self
	for reg in candidate_regions:
		var base_cx: int = reg.x * VILLAGE_REGION_CHUNKS
		var base_cy: int = reg.y * VILLAGE_REGION_CHUNKS
		for cy in range(base_cy + VILLAGE_REGION_MARGIN, base_cy + VILLAGE_REGION_CHUNKS - VILLAGE_REGION_MARGIN):
			for cx in range(base_cx + VILLAGE_REGION_MARGIN, base_cx + VILLAGE_REGION_CHUNKS - VILLAGE_REGION_MARGIN):
				var c_coord := Vector2i(cx, cy)
				var origin := Vector2(float(cx) * SECTOR_SIZE, float(cy) * SECTOR_SIZE)
				var v_data: Dictionary = try_generate_village_for_chunk(c_coord, origin, wm)
				if not v_data.is_empty():
					_initial_village_created = true
					spawn_or_sync_village_entities(str(v_data["village_id"]), parent_target)
					return

func _scan_sectors_around_player() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var center_pos: Vector2 = player.global_position if is_instance_valid(player) else Vector2.ZERO
	var wm := get_tree().get_first_node_in_group("world_manager")

	var p_sec := Vector2i(
		int(floor(center_pos.x / SECTOR_SIZE)),
		int(floor(center_pos.y / SECTOR_SIZE))
	)

	# Pindai radius 6x6 chunk di sekitar pemain (1.536 x 1.536 px)
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var sec := Vector2i(p_sec.x + dx, p_sec.y + dy)
			if _scanned_sectors.has(sec):
				continue
			_scanned_sectors[sec] = true

			var origin := Vector2(float(sec.x) * SECTOR_SIZE, float(sec.y) * SECTOR_SIZE)
			var v_data: Dictionary = try_generate_village_for_chunk(sec, origin, wm)
			if not v_data.is_empty():
				var parent_target: Node = get_tree().current_scene if get_tree().current_scene else self
				spawn_or_sync_village_entities(str(v_data["village_id"]), parent_target)

func try_generate_village_for_chunk(chunk_coord: Vector2i, chunk_world_origin: Vector2, world_manager: Node = null) -> Dictionary:
	var rx: int = int(floor(float(chunk_coord.x) / float(VILLAGE_REGION_CHUNKS)))
	var ry: int = int(floor(float(chunk_coord.y) / float(VILLAGE_REGION_CHUNKS)))
	if rx == 0 and ry == 0:
		return {}

	var village_center: Vector2 = Vector2.ZERO
	if is_instance_valid(world_manager) and world_manager.has_method("get_village_center_in_chunk"):
		var v_tile: Vector2i = world_manager.get_village_center_in_chunk(chunk_coord)
		if v_tile.x == 999999:
			return {}
		village_center = Vector2(float(v_tile.x) * TILE_PX, float(v_tile.y) * TILE_PX)
	else:
		var reg_rng := RandomNumberGenerator.new()
		reg_rng.seed = hash(Vector3i(rx, ry, GameManager.world_seed + 555))
		var target_cx: int = rx * VILLAGE_REGION_CHUNKS + reg_rng.randi_range(VILLAGE_REGION_MARGIN, VILLAGE_REGION_CHUNKS - 1 - VILLAGE_REGION_MARGIN)
		var target_cy: int = ry * VILLAGE_REGION_CHUNKS + reg_rng.randi_range(VILLAGE_REGION_MARGIN, VILLAGE_REGION_CHUNKS - 1 - VILLAGE_REGION_MARGIN)
		if chunk_coord != Vector2i(target_cx, target_cy):
			return {}
		village_center = chunk_world_origin + Vector2(128.0, 128.0)

	if village_center.length() < MIN_DISTANCE_FROM_ORIGIN:
		return {}

	var v_id: String = "village_reg_%d_%d" % [rx, ry]
	if villages.has(v_id):
		var existing: Dictionary = villages[v_id]
		if not bool(existing.get("spawned_in_world", false)):
			return existing
		return {}

	for other_id in villages.keys():
		var other_v: Dictionary = villages[other_id]
		if (other_v["center_pos"] as Vector2).distance_to(village_center) < MIN_DISTANCE_BETWEEN_VILLAGES:
			return {}

	if not _is_terrain_walkable_for_village(village_center, world_manager):
		return {}

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(GameManager.world_seed) + "_village_reg_" + str(Vector2i(rx, ry)))
	var v_data: Dictionary = _create_village_record(v_id, village_center, rng)
	villages[v_id] = v_data
	village_discovered.emit(v_data)
	return v_data

func _is_terrain_walkable_for_village(world_pos: Vector2, world_manager: Node) -> bool:
	# Hanya tolak jika pusat alun-alun (96x96) menabrak air dalam atau tebing
	var core_rect := Rect2(world_pos - Vector2(48.0, 48.0), Vector2(96.0, 96.0))
	if is_instance_valid(world_manager) and world_manager.has_method("is_footprint_buildable"):
		var err: String = str(world_manager.is_footprint_buildable(core_rect)).to_lower()
		# Jika gagal hanya karena pohon/batu, tetap izinkan (nanti alun-alun dibersihkan)
		if err != "" and not ("pohon" in err or "batu" in err or "tree" in err or "rock" in err or "semak" in err):
			return false

	if is_instance_valid(world_manager) and world_manager.has_method("get_biome_at"):
		var biome_str: String = str(world_manager.get_biome_at(world_pos)).to_lower()
		if "sungai" in biome_str or "river" in biome_str or "air" in biome_str or "danau" in biome_str or "tebing" in biome_str:
			return false

	return true

## The culture map of the current world (cultures.json hearths spread by the world seed).
func culture_map() -> CultureMap:
	if _culture_map == null or _culture_map_seed != GameManager.world_seed:
		_culture_map = CultureMap.build(GameManager.world_seed)
		_culture_map_seed = GameManager.world_seed
	return _culture_map


## Culture and religion definition ids of the place at [param world_pos]:
## {"culture": id, "religion": id}; ids are "" when the ruleset defines none. [param key]
## makes the religion draw stable for one place (a village id).
func beliefs_at(world_pos: Vector2, key: String, world_manager: Node = null) -> Dictionary:
	if not is_instance_valid(world_manager):
		world_manager = get_tree().get_first_node_in_group("world_manager")
	var biome: String = ""
	if is_instance_valid(world_manager) and world_manager.has_method("get_biome_at"):
		biome = str(world_manager.get_biome_at(world_pos))
	var m: CultureMap = culture_map()
	var cul: String = m.culture_at(world_pos, biome)
	return {"culture": cul, "religion": m.religion_for(cul, key) if cul != "" else ""}


## The village whose ground [param world_pos] stands on (within VILLAGE_CLEARING_RADIUS of
## its centre); empty in the wilds ("Wilayah Bebas").
func village_at(world_pos: Vector2) -> Dictionary:
	for id in villages:
		var v: Dictionary = villages[id]
		if WorldGen.torus_dist_px(v["center_pos"], world_pos) <= VILLAGE_CLEARING_RADIUS:
			return v
	return {}


## "Kaum Ombak Biru · Penghormat Laut Dalam" for village [param v]; "" when it has neither.
func beliefs_label(v: Dictionary) -> String:
	var parts: Array[String] = []
	var c: Dictionary = Rulesets.culture(str(v.get("culture", "")))
	if not c.is_empty():
		parts.append(str(c["name"]))
	var r: Dictionary = Rulesets.religion(str(v.get("religion", "")))
	if not r.is_empty():
		parts.append(str(r["name"]))
	return " · ".join(parts)


func _create_village_record(v_id: String, center_pos: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var pop: WorldPopulation = GameManager.population
	if pop != null:
		var pv: Dictionary = pop.village_at_tile(Vector2i(int(floor(center_pos.x / TILE_PX)), int(floor(center_pos.y / TILE_PX))))
		if not pv.is_empty():
			return _village_record_from_population(v_id, center_pos, pv, rng)
	var beliefs: Dictionary = beliefs_at(center_pos, v_id)
	var culture: Dictionary = Rulesets.culture(str(beliefs["culture"]))
	# Village name from the culture's name parts (two draws, as before cultures existed).
	var prefixes: Array[String] = VILLAGE_PREFIXES
	var suffixes: Array[String] = VILLAGE_SUFFIXES
	if not culture.is_empty():
		prefixes = Rulesets.strings(culture["village_names"]["prefixes"])
		suffixes = Rulesets.strings(culture["village_names"]["suffixes"])
	var pre: String = prefixes[rng.randi() % prefixes.size()]
	var suf: String = suffixes[rng.randi() % suffixes.size()]
	# Lowercase suffixes join the prefix as one word ("Lir" + "andor" = "Lirandor").
	var v_name: String = pre + suf if suf == suf.to_lower() else "%s %s" % [pre, suf]

	var chief_gender: String = "laki" if rng.randi() % 2 == 0 else "perempuan"
	# The village's race: one of its culture's races (any race when the culture names
	# none); a random draw picks it only when the ruleset has more than one race.
	var race_roll: int = rng.randi() if Rulesets.needs_race_tag() else 0
	var culture_races: Array[Dictionary] = Rulesets.culture_races(culture)
	var race: Dictionary = culture_races[posmod(race_roll, culture_races.size())] if not culture_races.is_empty() else Rulesets.pick_race(race_roll)
	var name_pool: Array[String] = _culture_names(culture, race, chief_gender == "perempuan")
	var chief_name: String = name_pool[rng.randi() % name_pool.size()]

	var faces: Array = race["faces"]
	var chief_app: Dictionary = {
		"gender": chief_gender,
		"kulit": rng.randi() % (race["skin"] as Array).size(),
		"rambut": rng.randi() % (race["hair"] as Array).size(),
		"gaya": 4,
		"wajah": int(faces[rng.randi() % faces.size()]["face"]),
		"baju": 2,
		"is_village_chief": true
	}
	Rulesets.tag_race(chief_app, race)

	var specialties: Array[String] = ["kayu", "makanan", "batu"]
	var v_era: int = clampi(GameManager.current_era, 0, 3)

	return {
		"village_id": v_id,
		"village_name": v_name,
		"culture": str(beliefs["culture"]),
		"religion": str(beliefs["religion"]),
		"center_pos": center_pos,
		"era": v_era,
		"relation": rng.randi_range(0, 20),
		"status": "netral",
		"chief_name": chief_name,
		"chief_gender": chief_gender,
		"chief_appearance": chief_app,
		"specialty": specialties[rng.randi() % specialties.size()],
		"unique_good": UniqueResources.good_of_village(v_id),
		"spawned_in_world": false,
		"last_synced_era": -1
	}

## The village record of population village [param pv] (WorldPopulation): its name, culture,
## religion and chief come from the population; relation and trade from [param rng].
func _village_record_from_population(v_id: String, center_pos: Vector2, pv: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var chief: Dictionary = GameManager.population.character(str(pv["chief"]))
	var look: Dictionary = (chief["look"] as Dictionary).duplicate(true)
	look["is_village_chief"] = true
	var specialties: Array[String] = ["kayu", "makanan", "batu"]
	return {
		"village_id": v_id,
		"vil": str(pv["id"]),
		"village_name": str(pv["name"]),
		"culture": str(pv["culture_def"]),
		"religion": str(pv["religion_def"]),
		"center_pos": center_pos,
		"era": clampi(GameManager.current_era, 0, 3),
		"relation": rng.randi_range(0, 20),
		"status": "netral",
		"chief_id": str(chief["id"]),
		"chief_name": str(chief["name"]),
		"chief_gender": str(chief["gender"]),
		"chief_appearance": look,
		"specialty": specialties[rng.randi() % specialties.size()],
		"unique_good": UniqueResources.good_of_village(v_id),
		"spawned_in_world": false,
		"last_synced_era": -1
	}


## How [param c] is related to the chief of their village, for name tags: "Istri Kepala
## Desa", "Anak Kepala Desa", "Ayah Kepala Desa"; "" when they are not.
static func kin_label(c: Dictionary, chief: Dictionary) -> String:
	var female: bool = str(c["gender"]) == "perempuan"
	if c["id"] == chief.get("spouse"):
		return "Istri Kepala Desa" if female else "Suami Kepala Desa"
	if c["id"] in (chief.get("children", []) as Array):
		return "Anak Kepala Desa"
	if c["id"] == chief.get("father") or c["id"] == chief.get("mother"):
		return "Ibu Kepala Desa" if female else "Ayah Kepala Desa"
	return ""


## Personal names for a [param race] person of [param culture]: the culture's names, or the
## race's when the village has no culture.
static func _culture_names(culture: Dictionary, race: Dictionary, female: bool) -> Array[String]:
	if not culture.is_empty():
		return Rulesets.strings((culture["names"] as Dictionary)["female" if female else "male"])
	return GameManager.race_names(race, female)

# ==============================================================================
# 2. SPAWN & UPGRADE OTOMATIS BANGUNAN + WARGA + KEPALA DESA
# ==============================================================================
func spawn_or_sync_village_entities(village_id: String, parent_node: Node) -> void:
	if not villages.has(village_id) or not is_instance_valid(parent_node):
		return

	var v: Dictionary = villages[village_id]
	var center: Vector2 = v["center_pos"]
	var target_era: int = clampi(maxi(int(v["era"]), GameManager.current_era), 0, 3)
	v["era"] = target_era

	# Bersihkan semua resource liar di scene dalam radius 280 px agar desa lapang
	for res in get_tree().get_nodes_in_group("gatherable"):
		if is_instance_valid(res) and res is Node2D:
			if (res as Node2D).global_position.distance_to(center) < VILLAGE_CLEARING_RADIUS:
				res.queue_free()

	# Sinkronkan penghapusan resource & dekorasi di data chunk WorldEnvironment
	var wm := get_tree().get_first_node_in_group("world_manager")
	if is_instance_valid(wm) and "saved_chunks" in wm:
		var chunk_px: float = 256.0
		var c_min_x: int = int(floor((center.x - VILLAGE_CLEARING_RADIUS) / chunk_px))
		var c_max_x: int = int(floor((center.x + VILLAGE_CLEARING_RADIUS) / chunk_px))
		var c_min_y: int = int(floor((center.y - VILLAGE_CLEARING_RADIUS) / chunk_px))
		var c_max_y: int = int(floor((center.y + VILLAGE_CLEARING_RADIUS) / chunk_px))
		for cy in range(c_min_y, c_max_y + 1):
			for cx in range(c_min_x, c_max_x + 1):
				var c_key := Vector2i(cx, cy)
				if not wm.saved_chunks.has(c_key):
					continue
				var c_origin := Vector2(float(cx) * chunk_px, float(cy) * chunk_px)
				var c_dict: Dictionary = wm.saved_chunks[c_key]
				for list_key in ["resources", "decors"]:
					if c_dict.has(list_key):
						var arr: Array = c_dict[list_key]
						for i in range(arr.size() - 1, -1, -1):
							if (c_origin + (arr[i]["pos"] as Vector2)).distance_to(center) < VILLAGE_CLEARING_RADIUS:
								arr.remove_at(i)

	for old_node in get_tree().get_nodes_in_group("village_entity_" + village_id):
		if is_instance_valid(old_node):
			old_node.queue_free()

	_spawn_village_plaza_marker(v, center, parent_node)
	_spawn_village_buildings_for_era(v, center, target_era, parent_node)
	_spawn_village_chief(v, center + Vector2(0.0, 28.0), target_era, parent_node)

	var villager_count: int = 2 + target_era
	for i in range(villager_count):
		var angle: float = (TAU / float(villager_count)) * float(i) + 0.45
		var offset := Vector2(cos(angle) * 72.0, sin(angle) * 54.0 + 20.0)
		_spawn_village_citizen(v, i, center + offset, target_era, parent_node)
	_spawn_player_family(v, center, parent_node)

	v["spawned_in_world"] = true
	v["last_synced_era"] = target_era

func _spawn_village_plaza_marker(v: Dictionary, center: Vector2, parent_node: Node) -> void:
	# Tanah lapang alun-alun desa + papan nama desa besar agar langsung mencolok saat didekati
	var plaza := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in range(20):
		var a: float = (TAU / 20.0) * float(i)
		pts.append(Vector2(cos(a) * 115.0, sin(a) * 85.0))
	plaza.polygon = pts
	plaza.color = Color(0.55, 0.43, 0.28, 0.36)
	plaza.global_position = center
	plaza.z_index = -1
	plaza.add_to_group("village_entity_" + str(v["village_id"]))
	parent_node.add_child(plaza)

	# No sign floats over the village: the HUD location pill names it ("Bioma · Desa X").

func _spawn_village_buildings_for_era(v: Dictionary, center: Vector2, era: int, parent_node: Node) -> void:
	var building_script := load("res://scenes/world/Building.gd") as GDScript
	if not building_script:
		return

	var layout: Array[Dictionary] = [
		{ "id": "api_unggun", "offset": Vector2(0.0, 0.0) }
	]

	if era == 0:
		layout.append({ "id": "tenda_purba", "offset": Vector2(-78.0, -36.0) })
		layout.append({ "id": "tenda_purba", "offset": Vector2(78.0, -36.0) })
	elif era == 1:
		layout.append({ "id": "gubuk_kayu", "offset": Vector2(-84.0, -40.0) })
		layout.append({ "id": "gubuk_kayu", "offset": Vector2(84.0, -40.0) })
		layout.append({ "id": "ladang_berry", "offset": Vector2(-72.0, 56.0) })
	else:
		layout.append({ "id": "gubuk_kayu", "offset": Vector2(-92.0, -44.0) })
		layout.append({ "id": "bengkel_perunggu", "offset": Vector2(92.0, -44.0) })
		layout.append({ "id": "ladang_berry", "offset": Vector2(-76.0, 62.0) })
		layout.append({ "id": "gubuk_kayu", "offset": Vector2(76.0, 62.0) })

	for item in layout:
		var b := StaticBody2D.new()
		b.set_script(building_script)
		b.building_id = str(item["id"])
		b.global_position = center + (item["offset"] as Vector2)
		b.add_to_group("village_entity_" + str(v["village_id"]))
		b.set_meta("owner_village_id", str(v["village_id"]))
		parent_node.add_child(b)

func _spawn_village_chief(v: Dictionary, spawn_pos: Vector2, era: int, parent_node: Node) -> void:
	var npc_script := load("res://scenes/world/VillagerNPC.gd") as GDScript
	if not npc_script:
		return

	var v_id: String = str(v["village_id"])
	var v_name: String = str(v["village_name"])
	var chief_titles: Array[String] = ["Tetua Suku", "Kepala Kampung", "Datuk Perunggu", "Raja Muda"]
	var role_title: String = chief_titles[clampi(era, 0, 3)]

	var profile: Dictionary = {
		"npc_id": "%s_chief" % v_id,
		"character_id": str(v.get("chief_id", "")),
		"npc_name": str(v["chief_name"]),
		"gender": str(v["chief_gender"]),
		"trait_name": "%s • Desa %s" % [role_title, v_name],
		"relationship": int(v["relation"]),
		"is_recruited": false,
		"origin_type": "foreign_village_chief",
		"village_id": v_id,
		"village_name": v_name,
		"culture": str(v.get("culture", "")),
		"religion": str(v.get("religion", "")),
		"is_village_chief": true,
		"appearance": (v["chief_appearance"] as Dictionary).duplicate(true)
	}

	var chief := CharacterBody2D.new()
	chief.set_script(npc_script)
	chief.add_to_group("village_entity_" + v_id)
	chief.add_to_group("village_chiefs")
	chief.set_meta("village_id", v_id)
	chief.set_meta("village_name", v_name)
	chief.set_meta("is_village_chief", true)
	parent_node.add_child(chief)
	if chief.has_method("setup_from_profile"):
		chief.setup_from_profile(profile, spawn_pos)

	chief.scale = Vector2(1.18, 1.18)
	_attach_chief_crown_badge(chief, v_name, role_title)

func _attach_chief_crown_badge(chief_node: Node2D, v_name: String, role_title: String) -> void:
	var crown := Polygon2D.new()
	crown.polygon = PackedVector2Array([
		Vector2(-6, -24), Vector2(-4, -30), Vector2(-1, -26),
		Vector2(0, -32), Vector2(1, -26), Vector2(4, -30), Vector2(6, -24)
	])
	crown.color = Color("#facc15")
	chief_node.add_child(crown)

	# The chief's title is in the NPC card, not over the head.

## The player's living parents and grown brothers and sisters stand in the player's home
## village (social-ladder.md §1), as the characters they are in the population.
func _spawn_player_family(v: Dictionary, center: Vector2, parent_node: Node) -> void:
	var pop: WorldPopulation = GameManager.population
	if pop == null or str(v.get("vil", "")) != pop.home_village:
		return
	var npc_script := load("res://scenes/world/VillagerNPC.gd") as GDScript
	var year: int = GameManager.years_since_start()
	var family: Array[Dictionary] = []
	for c in pop.player_family():
		if c["died"] == null and year - int(c["born"]) >= WorldPopulation.PARENT_AGE_MIN:
			family.append(c)
	for i in family.size():
		var c: Dictionary = family[i]
		var angle: float = PI + (float(i) - float(family.size() - 1) * 0.5) * 0.42
		var profile: Dictionary = {
			"npc_id": str(c["id"]),
			"character_id": str(c["id"]),
			"npc_name": str(c["name"]),
			"gender": str(c["gender"]),
			"trait_name": "%smu • Desa %s" % [pop.kin_to_player(str(c["id"])).split(" ")[0], v["village_name"]],
			"relationship": PLAYER_FAMILY_RELATION,
			"is_recruited": false,
			"origin_type": "foreign_village_citizen",
			"village_id": str(v["village_id"]),
			"village_name": str(v["village_name"]),
			"culture": str(v.get("culture", "")),
			"religion": str(v.get("religion", "")),
			"is_village_chief": false,
			"appearance": (c["look"] as Dictionary).duplicate(true),
		}
		var npc := CharacterBody2D.new()
		npc.set_script(npc_script)
		npc.add_to_group("village_entity_" + str(v["village_id"]))
		npc.set_meta("village_id", str(v["village_id"]))
		npc.set_meta("village_name", str(v["village_name"]))
		parent_node.add_child(npc)
		npc.setup_from_profile(profile, center + Vector2(cos(angle) * 150.0, sin(angle) * 70.0 + 40.0))


func _spawn_village_citizen(v: Dictionary, idx: int, spawn_pos: Vector2, era: int, parent_node: Node) -> void:
	var npc_script := load("res://scenes/world/VillagerNPC.gd") as GDScript
	if not npc_script:
		return

	var v_id: String = str(v["village_id"])
	var v_name: String = str(v["village_name"])
	var gender: String = "perempuan" if (idx % 2 == 0) else "laki"
	# Citizens share their chief's race.
	var race: Dictionary = Rulesets.race_of(v.get("chief_appearance", {}) as Dictionary)
	var pool: Array[String] = _culture_names(Rulesets.culture(str(v.get("culture", ""))), race, gender == "perempuan")
	var base_name: String = pool[(abs(v_id.hash()) + idx * 3) % pool.size()]
	# An ordinary resident does not share the chief's name.
	if base_name == str(v.get("chief_name", "")) and pool.size() > 1:
		base_name = pool[(abs(v_id.hash()) + idx * 3 + 1) % pool.size()]

	var roles_by_era: Array[Array] = [
		["Peramu", "Pemburu"],
		["Petani", "Penebang", "Penjaga"],
		["Pandai Perunggu", "Pedagang", "Prajurit", "Petani"],
		["Pandai Besi", "Ksatria", "Saudagar", "Tabib", "Arsitek"]
	]
	var era_roles: Array = roles_by_era[clampi(era, 0, 3)]
	var role_name: String = str(era_roles[idx % era_roles.size()])
	# The chief's grown family come first, as the characters they are in the population.
	var kin: Dictionary = {}
	if GameManager.population != null and v.has("vil"):
		var house: Array[Dictionary] = GameManager.population.household(str(v["vil"]))
		if idx + 1 < house.size():
			kin = house[idx + 1]
			gender = str(kin["gender"])
			base_name = str(kin["name"])
			role_name = kin_label(kin, house[0])

	var profile: Dictionary = {
		"npc_id": str(kin["id"]) if not kin.is_empty() else "%s_citizen_%d" % [v_id, idx],
		"npc_name": base_name,
		"gender": gender,
		"trait_name": "%s • Desa %s" % [role_name, v_name],
		"relationship": int(v["relation"]),
		"is_recruited": false,
		"origin_type": "foreign_village_citizen",
		"village_id": v_id,
		"village_name": v_name,
		"culture": str(v.get("culture", "")),
		"religion": str(v.get("religion", "")),
		"is_village_chief": false,
		"appearance": {
			"gender": gender,
			"kulit": (idx + era) % (race["skin"] as Array).size(),
			"rambut": (idx * 2 + 1) % (race["hair"] as Array).size(),
			"gaya": idx % 4,
			"baju": clampi(era, 0, 3)
		}
	}
	Rulesets.tag_race(profile["appearance"], race)
	if not kin.is_empty():
		profile["appearance"] = (kin["look"] as Dictionary).duplicate(true)
		profile["character_id"] = str(kin["id"])

	var citizen := CharacterBody2D.new()
	citizen.set_script(npc_script)
	citizen.add_to_group("village_entity_" + v_id)
	citizen.set_meta("village_id", v_id)
	citizen.set_meta("village_name", v_name)
	parent_node.add_child(citizen)
	if citizen.has_method("setup_from_profile"):
		citizen.setup_from_profile(profile, spawn_pos)


func _on_player_era_upgraded() -> void:
	var scene_root: Node = get_tree().current_scene
	if not scene_root:
		return
	for v_id in villages.keys():
		var v: Dictionary = villages[v_id]
		if bool(v.get("spawned_in_world", false)):
			spawn_or_sync_village_entities(v_id, scene_root)

# ==============================================================================
# 3. KOMPAS PENUNJUK ARAH DESA TERDEKAT & TELEPORT DEBUG [F8]
# ==============================================================================
func _build_compass_ui() -> void:
	_compass_layer = CanvasLayer.new()
	_compass_layer.layer = 19
	_compass_layer.visible = false
	add_child(_compass_layer)

	_compass_pill = PanelContainer.new()
	_compass_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_compass_pill.offset_left = -335.0
	_compass_pill.offset_top = 52.0
	_compass_pill.offset_right = -12.0
	_compass_pill.offset_bottom = 82.0
	_compass_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.11, 0.09, 0.07, 0.88)
	st.border_color = Color("#eab308")
	st.set_border_width_all(1)
	st.set_corner_radius_all(6)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	_compass_pill.add_theme_stylebox_override("panel", st)
	_compass_layer.add_child(_compass_pill)

	_compass_label = Label.new()
	_compass_label.text = "🧭 Mencari desa tetangga..."
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_label.add_theme_font_size_override("font_size", 11)
	_compass_label.add_theme_color_override("font_color", Color("#fef08a"))
	_compass_pill.add_child(_compass_label)

func _get_nearest_village(from_pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_dist: float = INF
	for v_id in villages.keys():
		var v: Dictionary = villages[v_id]
		var d: float = from_pos.distance_to(v["center_pos"] as Vector2)
		if d < best_dist:
			best_dist = d
			best = v
	return best

func _update_village_compass() -> void:
	if not is_instance_valid(_compass_label):
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not is_instance_valid(player) or villages.is_empty():
		_compass_label.text = "🧭 Mencari desa tetangga..."
		return

	var nearest: Dictionary = _get_nearest_village(player.global_position)
	if nearest.is_empty():
		return

	var target: Vector2 = nearest["center_pos"]
	var diff: Vector2 = target - player.global_position
	var dist_m: int = int(diff.length() / 16.0)
	var v_name: String = str(nearest["village_name"])

	if diff.length() < 140.0:
		_compass_label.text = "🏘️ Kamu di Desa %s (Temui Kepala Desa!)" % v_name
	else:
		var arrow: String = _direction_to_arrow(diff)
		_compass_label.text = "🧭 Desa %s: %dm %s  [F8: Ke Desa]" % [v_name, dist_m, arrow]

func _direction_to_arrow(vec: Vector2) -> String:
	var deg: float = rad_to_deg(vec.angle())
	if deg >= -22.5 and deg < 22.5:
		return "➡ Timur"
	elif deg >= 22.5 and deg < 67.5:
		return "↘ Tenggara"
	elif deg >= 67.5 and deg < 112.5:
		return "⬇ Selatan"
	elif deg >= 112.5 and deg < 157.5:
		return "↙ Barat Daya"
	elif deg >= 157.5 or deg < -157.5:
		return "⬅ Barat"
	elif deg >= -157.5 and deg < -112.5:
		return "↖ Barat Laut"
	elif deg >= -112.5 and deg < -67.5:
		return "⬆ Utara"
	return "↗ Timur Laut"

func _teleport_player_to_nearest_village() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not is_instance_valid(player):
		return
	_ensure_initial_neighbor_village()
	var nearest: Dictionary = _get_nearest_village(player.global_position)
	if not nearest.is_empty():
		player.global_position = (nearest["center_pos"] as Vector2) + Vector2(0.0, 64.0)

# ==============================================================================
# 4. DIPLOMASI, PERDAGANGAN BARTER & STATUS HUBUNGAN ANTAR DESA
# ==============================================================================
func get_relation_status_label(rel: int) -> String:
	if rel <= -40:
		return "⚔️ Bermusuhan (Siap Perang)"
	elif rel < 0:
		return "😠 Waspada"
	elif rel < 35:
		return "🤝 Netral"
	elif rel < 75:
		return "💰 Mitra Dagang"
	return "🛡️ Sekutu Erat"

func modify_village_relation(village_id: String, delta: int) -> int:
	if not villages.has(village_id):
		return 0
	var v: Dictionary = villages[village_id]
	var new_rel: int = clampi(int(v["relation"]) + delta, -100, 100)
	v["relation"] = new_rel
	v["status"] = "perang" if new_rel <= -40 else ("sekutu" if new_rel >= 75 else ("dagang" if new_rel >= 35 else "netral"))
	village_relation_changed.emit(village_id, new_rel)
	return new_rel

func get_trade_offers(village_id: String) -> Array[Dictionary]:
	if not villages.has(village_id):
		return []
	var v: Dictionary = villages[village_id]
	var spec: String = str(v.get("specialty", "kayu"))
	var era: int = int(v.get("era", 0))
	var discount: int = 1 if int(v["relation"]) >= 35 else 0

	var offers: Array[Dictionary] = [
		{
			"title": "Barter Makanan -> Kayu Desa",
			"give_type": "makanan", "give_amt": maxi(2, 5 - discount),
			"get_type": "kayu", "get_amt": 8 + era * 3
		},
		{
			"title": "Barter Kayu -> Batu Tambang Desa",
			"give_type": "kayu", "give_amt": maxi(3, 6 - discount),
			"get_type": "batu", "get_amt": 6 + era * 3
		},
		{
			"title": "Barter Batu -> Bekal Makanan Desa",
			"give_type": "batu", "give_amt": maxi(2, 4 - discount),
			"get_type": "makanan", "get_amt": 9 + era * 3
		}
	]

	for o in offers:
		if str(o["get_type"]) == spec:
			o["get_amt"] = int(o["get_amt"]) + 4
			o["title"] = "★ [Unggulan] " + str(o["title"])

	# Every village also deals in one unique resource: the trade road to the standard
	# (metal) path for a player whose land lacks it (story 002).
	var good: String = str(v.get("unique_good", UniqueResources.good_of_village(village_id)))
	var trade: Dictionary = UniqueResources.DATA[good]["trade"]
	var give_t: String = str(trade["give_type"])
	offers.append({
		"title": "◆ [Langka] Barter %s -> %s" % [give_t.capitalize(), str(UniqueResources.DATA[good]["name"])],
		"give_type": give_t,
		"give_amt": maxi(1, int(trade["give_amt"]) - discount * UniqueResources.TRADE_FRIEND_DISCOUNT),
		"get_type": good,
		"get_amt": int(trade["get_amt"])
	})
	return offers

func execute_trade(village_id: String, offer: Dictionary) -> Dictionary:
	if not villages.has(village_id):
		return { "ok": false, "msg": "Desa tidak ditemukan." }
	var v: Dictionary = villages[village_id]
	if int(v["relation"]) <= -40:
		return { "ok": false, "msg": "Desa %s sedang bermusuhan dan menolak berdagang!" % v["village_name"] }

	var give_t: String = str(offer["give_type"])
	var give_a: int = int(offer["give_amt"])
	var get_t: String = str(offer["get_type"])
	var get_a: int = int(offer["get_amt"])

	if int(GameManager.resources.get(give_t, 0)) < give_a:
		return { "ok": false, "msg": "Stok %s tidak cukup (butuh %d)." % [give_t.capitalize(), give_a] }

	GameManager.resources[give_t] = int(GameManager.resources[give_t]) - give_a
	GameManager.add_resource(get_t, get_a)
	var new_rel: int = modify_village_relation(village_id, 4)
	return {
		"ok": true,
		"msg": "Perdagangan berhasil dengan Desa %s! (-%d %s, +%d %s | Hubungan: %d)" % [
			v["village_name"], give_a, give_t, get_a, get_t, new_rel
		]
	}

func open_trade_window(village_id: String) -> void:
	if not villages.has(village_id):
		return
	if is_instance_valid(_trade_overlay):
		_trade_overlay.queue_free()

	var v: Dictionary = villages[village_id]
	var layer := CanvasLayer.new()
	layer.layer = 35
	add_child(layer)
	_trade_overlay = layer

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0, 0, 0, 0.65)
	layer.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 320)
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#1c1917")
	st.border_color = Color("#f59e0b")
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 14
	st.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", st)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "⚖️ Pasar Barter — Desa %s (%s)" % [v["village_name"], GameManager.era_names[int(v["era"])]]
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color("#fde047"))
	vbox.add_child(title)

	var rel_lbl := Label.new()
	rel_lbl.text = "Kepala Desa: %s  |  Status: %s (%d/100)" % [
		v["chief_name"], get_relation_status_label(int(v["relation"])), int(v["relation"])
	]
	rel_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(rel_lbl)

	var beliefs_txt: String = beliefs_label(v)
	if beliefs_txt != "":
		var bel_lbl := Label.new()
		bel_lbl.text = "Budaya & Kepercayaan: " + beliefs_txt
		bel_lbl.add_theme_font_size_override("font_size", 12)
		bel_lbl.add_theme_color_override("font_color", Color("#e7d7b0"))
		vbox.add_child(bel_lbl)

	var status_lbl := Label.new()
	status_lbl.text = "Pilih penawaran barter di bawah ini:"
	status_lbl.add_theme_font_size_override("font_size", 12)
	status_lbl.add_theme_color_override("font_color", Color("#86efac"))
	vbox.add_child(status_lbl)

	for offer in get_trade_offers(village_id):
		var btn := Button.new()
		btn.text = "%s  [Tukar %d %s -> Dapat %d %s]" % [
			offer["title"], offer["give_amt"], str(offer["give_type"]).capitalize(),
			offer["get_amt"], str(offer["get_type"]).capitalize()
		]
		btn.custom_minimum_size = Vector2(0, 38)
		btn.pressed.connect(func() -> void:
			var res: Dictionary = execute_trade(village_id, offer)
			status_lbl.text = str(res["msg"])
			rel_lbl.text = "Kepala Desa: %s  |  Status: %s (%d/100)" % [
				v["chief_name"], get_relation_status_label(int(v["relation"])), int(v["relation"])
			]
		)
		vbox.add_child(btn)

	var close_btn := Button.new()
	close_btn.text = "✖ Tutup Pasar Barter"
	close_btn.pressed.connect(func() -> void:
		layer.queue_free()
	)
	vbox.add_child(close_btn)
