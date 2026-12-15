extends Node
## Procedural neighbouring villages of the world: finds where they stand, builds their record (name, culture, chief, relation),
## spawns their buildings, chief, citizens and the player's family, lets them grow by themselves, and runs barter trade and relations.
## Also shows a compass pill with the nearest village (HUD) and the [F8] shortcut that teleports the player to it.
##
## Runs as: autoload "VillageDiplomacyManager" (project.godot).
## Uses: GameManager (era, seed, population, stock, time), WorldManager node in group "world_manager" (terrain, village stores,
##   ground work, building footprints), VillageGrowth (growth rules), Rulesets (cultures, rules.json), UniqueResources (rare goods),
##   WorldPopulation (named people), CultureMap, Fertility, CityArt/PixelArtFactory (art and footprints), VillagerNPC.gd,
##   VillagerWorker.gd, Building.gd, Fauna.gd (spawned in code).
## Used by: GameManager.gd, NPCDialogueUI.gd (trade, relation), hud.gd, VillageAlmanac.gd, UniqueResources.gd, WorldEnvironment.gd,
##   village_growth.gd, VillagerWorker.gd (village_wants, village_gain).
## Add here: anything about other villages as places (where they are, how they grow, what they trade, how they feel about the player).
## Not here: one villager's behaviour (VillagerNPC.gd), the rules and numbers of growth (sim/world/village_growth.gd), terrain (WorldEnvironment.gd).

## Emitted when a village's relation with the player changes ([param new_relation] -100..100). Listened to by the HUD and dialogue UI.
signal village_relation_changed(village_id: String, new_relation: int)
## Emitted once when a new village record is created ([param village_data] is the record, see [method _create_village_record]).
signal village_discovered(village_data: Dictionary)

## Size of one terrain tile in px.
const TILE_PX: float = 16.0
## Region size in chunks (28 chunks = 7168 px); each region holds at most one village.
const VILLAGE_REGION_CHUNKS: int = 28
## Chunks kept free at a region's edge (6 chunks = 1536 px) so villages do not sit on region borders.
const VILLAGE_REGION_MARGIN: int = 6
## Minimum distance (px) from the main village at (0, 0).
const MIN_DISTANCE_FROM_ORIGIN: float = 4800.0
## Minimum distance (px) between two neighbour villages.
const MIN_DISTANCE_BETWEEN_VILLAGES: float = 5600.0
## Radius (px) around a village centre kept free of wild trees, rocks and decor.
const VILLAGE_CLEARING_RADIUS: float = 280.0
## Side (px) of one scan sector = one chunk.
const SECTOR_SIZE: float = 256.0
## How warmly the player's own parents and siblings start towards the player (0..100).
const PLAYER_FAMILY_RELATION: int = 70

## Fallback first parts of village names, used when the village has no culture.
const VILLAGE_PREFIXES: Array[String] = [
	"Green", "Stone", "Oak", "Ash", "River", "Sun", "Red", "High", "Elm", "Clear"
]
## Fallback last parts of village names, used when the village has no culture. Lowercase,
## so they join the prefix as one word ("Green" + "vale" = "Greenvale").
const VILLAGE_SUFFIXES: Array[String] = [
	"vale", "ford", "brook", "field", "haven", "hill", "mere", "wick", "stead", "moor"
]

## village_id -> village record (see [method _create_village_record]): village_id, village_name, culture, religion, center_pos, era, relation, status, chief_*, specialty, unique_good, spawned_in_world, last_synced_era. Cleared by [method reset_villages].
var villages: Dictionary = {}
## Sectors (Vector2i) already scanned for a village; each is scanned once.
var _scanned_sectors: Dictionary = {}
## Seconds since the last scan/growth tick (ticks every 0.6 s).
var _scan_timer: float = 0.0
## True once the first neighbour village near the start has been guaranteed.
var _initial_village_created: bool = false
## The open barter window, or null.
var _trade_overlay: CanvasLayer = null
## Where each culture lives in this world; rebuilt when the world seed changes.
var _culture_map: CultureMap = null
## World seed the cached culture map was built for.
var _culture_map_seed: int = 0

# ---- Compass UI (nearest village) ----
## Layer holding the compass pill.
var _compass_layer: CanvasLayer
## Panel behind the compass text.
var _compass_pill: PanelContainer
## Text showing the nearest village, its distance and direction.
var _compass_label: Label

## Builds the compass UI and reacts to the player's era upgrades.
func _ready() -> void:
	_build_compass_ui()
	if GameManager.has_signal("era_upgraded"):
		GameManager.era_upgraded.connect(_on_player_era_upgraded)

## Forgets every village and scan (called when the player leaves the world or starts a new one).
func reset_villages() -> void:
	villages.clear()
	_culture_map = null
	_scanned_sectors.clear()
	_initial_village_created = false
	_road_jobs.clear()

## [F8]: teleports the player next to the nearest village (shortcut for checking villages).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		if GameManager.is_in_world:
			_teleport_player_to_nearest_village()
			get_viewport().set_input_as_handled()

## Every frame while in the world: ticks the scan/growth timer (0.6 s) and refreshes the compass; outside the world it hides the compass and drops the villages.
func _process(delta: float) -> void:
	if not GameManager.is_in_world:
		if is_instance_valid(_compass_layer):
			_compass_layer.visible = false
		if not villages.is_empty():
			reset_villages()
		return

	if is_instance_valid(_compass_layer):
		_compass_layer.visible = true

	_lay_pending_roads()
	_scan_timer += delta
	if _scan_timer >= 0.6:
		_scan_timer = 0.0
		_ensure_initial_neighbor_village()
		_scan_sectors_around_player()
		_grow_villages()

	_update_village_compass()

# ==============================================================================
# 1. Guaranteed first neighbour village and scanning sectors around the player
# ==============================================================================
## Makes sure one neighbour village exists near the start: tries the regions around the origin nearest first and spawns the first village that can be generated. Runs once.
func _ensure_initial_neighbor_village() -> void:
	if _initial_village_created or not villages.is_empty():
		_initial_village_created = true
		return

	# World manager node (WorldEnvironment.gd): terrain queries and village stores.
	var wm := get_tree().get_first_node_in_group("world_manager")
	var candidate_regions: Array[Vector2i] = []
	for ry in range(-2, 3):
		for rx in range(-2, 3):
			if rx == 0 and ry == 0:
				continue
			candidate_regions.append(Vector2i(rx, ry))

	# Nearest regions first.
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

## Scans the sectors within 3 chunks of the player, once each, and spawns the villages found.
func _scan_sectors_around_player() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var center_pos: Vector2 = player.global_position if is_instance_valid(player) else Vector2.ZERO
	var wm := get_tree().get_first_node_in_group("world_manager")

	var p_sec := Vector2i(
		int(floor(center_pos.x / SECTOR_SIZE)),
		int(floor(center_pos.y / SECTOR_SIZE))
	)

	# Each unscanned sector may start a village (at most one per region).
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

## Creates the village record for the region of [param chunk_coord] if this chunk is where its village stands and the site is valid (not the origin region, far enough from the origin and other villages, walkable ground). Returns the record, or {} when none (or already spawned). Emits [signal village_discovered].
func try_generate_village_for_chunk(chunk_coord: Vector2i, chunk_world_origin: Vector2, world_manager: Node = null) -> Dictionary:
	var rx: int = int(floor(float(chunk_coord.x) / float(VILLAGE_REGION_CHUNKS)))
	var ry: int = int(floor(float(chunk_coord.y) / float(VILLAGE_REGION_CHUNKS)))
	if rx == 0 and ry == 0:
		return {}

	# Village site: the world manager picks it per chunk; otherwise a seeded random chunk in the region.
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

	# One village per region: reuse an unspawned record, refuse a second.
	var v_id: String = "village_reg_%d_%d" % [rx, ry]
	if villages.has(v_id):
		var existing: Dictionary = villages[v_id]
		if not bool(existing.get("spawned_in_world", false)):
			return existing
		return {}

	# Keep away from other villages.
	for other_id in villages.keys():
		var other_v: Dictionary = villages[other_id]
		if (other_v["center_pos"] as Vector2).distance_to(village_center) < MIN_DISTANCE_BETWEEN_VILLAGES:
			return {}

	if not _is_terrain_walkable_for_village(village_center, world_manager):
		return {}

	# Seeded by world seed and region so a village is always the same.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(GameManager.world_seed) + "_village_reg_" + str(Vector2i(rx, ry)))
	var v_data: Dictionary = _create_village_record(v_id, village_center, rng)
	villages[v_id] = v_data
	village_discovered.emit(v_data)
	return v_data

## True when the village centre square (96x96 px) is not on deep water or cliffs; trees and rocks do not count (the plaza is cleared later).
func _is_terrain_walkable_for_village(world_pos: Vector2, world_manager: Node) -> bool:
	# Only refuse deep water or cliffs under the plaza core.
	var core_rect := Rect2(world_pos - Vector2(48.0, 48.0), Vector2(96.0, 96.0))
	if is_instance_valid(world_manager) and world_manager.has_method("is_footprint_buildable"):
		var err: String = str(world_manager.is_footprint_buildable(core_rect)).to_lower()
		# A failure caused only by trees/rocks is fine: the plaza is cleared later.
		if err != "" and not ("tree" in err or "rock" in err or "bush" in err):
			return false

	if is_instance_valid(world_manager) and world_manager.has_method("get_biome_at"):
		var biome_str: String = str(world_manager.get_biome_at(world_pos)).to_lower()
		# Biome names are English words (WorldGen.BIOME_NAMES, WorldEnvironment._get_biome_name_at):
		# "water" covers "Shallow Water" and "Waterfall"; "cliff" covers "Cliff · ...".
		if "river" in biome_str or "water" in biome_str or "lake" in biome_str or "cliff" in biome_str:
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
## its centre); empty in the wilds ("Free Land").
func village_at(world_pos: Vector2) -> Dictionary:
	for id in villages:
		var v: Dictionary = villages[id]
		if WorldGen.torus_dist_px(v["center_pos"], world_pos) <= VILLAGE_CLEARING_RADIUS:
			return v
	return {}


## "Blue Wave Folk · Reverence of the Deep Sea" for village [param v]; "" when it has neither.
func beliefs_label(v: Dictionary) -> String:
	var parts: Array[String] = []
	var c: Dictionary = Rulesets.culture(str(v.get("culture", "")))
	if not c.is_empty():
		parts.append(str(c["name"]))
	var r: Dictionary = Rulesets.religion(str(v.get("religion", "")))
	if not r.is_empty():
		parts.append(str(r["name"]))
	return " · ".join(parts)


## Builds a new village record at [param center_pos] with id [param v_id]: from the world population when it has a village there (named people), else from [param rng] (name, culture, race, chief). The record lives in [member villages].
func _create_village_record(v_id: String, center_pos: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var pop: WorldPopulation = GameManager.population
	if pop != null:
		var pv: Dictionary = pop.village_at_tile(Vector2i(int(floor(center_pos.x / TILE_PX)), int(floor(center_pos.y / TILE_PX))))
		if not pv.is_empty():
			return _village_record_from_population(v_id, center_pos, pv, rng)
	# Culture and religion of the place -> beliefs_at (CultureMap).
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

	# Chief: gender, race, name and look are all drawn from [param rng].
	var chief_gender: String = "male" if rng.randi() % 2 == 0 else "female"
	# The village's race: one of its culture's races (any race when the culture names
	# none); a random draw picks it only when the ruleset has more than one race.
	var race_roll: int = rng.randi() if Rulesets.needs_race_tag() else 0
	var culture_races: Array[Dictionary] = Rulesets.culture_races(culture)
	var race: Dictionary = culture_races[posmod(race_roll, culture_races.size())] if not culture_races.is_empty() else Rulesets.pick_race(race_roll)
	var name_pool: Array[String] = _culture_names(culture, race, chief_gender == "female")
	var chief_name: String = name_pool[rng.randi() % name_pool.size()]

	var faces: Array = race["faces"]
	var chief_app: Dictionary = {
		"gender": chief_gender,
		"skin_index": rng.randi() % (race["skin"] as Array).size(),
		"hair_index": rng.randi() % (race["hair"] as Array).size(),
		"hair_style": 4,
		"face_shape": int(faces[rng.randi() % faces.size()]["face"]),
		"outfit_index": 2,
		"is_village_chief": true
	}
	Rulesets.tag_race(chief_app, race)

	# The trade good the village is known for.
	var specialties: Array[String] = ["wood", "food", "stone"]
	var v_era: int = clampi(GameManager.current_era, 0, max_era())

	return {
		"village_id": v_id,
		"village_name": v_name,
		"culture": str(beliefs["culture"]),
		"religion": str(beliefs["religion"]),
		"center_pos": center_pos,
		"era": v_era,
		"relation": rng.randi_range(0, 20),
		"status": "neutral",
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
	var specialties: Array[String] = ["wood", "food", "stone"]
	return {
		"village_id": v_id,
		"vil": str(pv["id"]),
		"village_name": str(pv["name"]),
		"culture": str(pv["culture_def"]),
		"religion": str(pv["religion_def"]),
		"center_pos": center_pos,
		"era": clampi(GameManager.current_era, 0, max_era()),
		"relation": rng.randi_range(0, 20),
		"status": "neutral",
		"chief_id": str(chief["id"]),
		"chief_name": str(chief["name"]),
		"chief_gender": str(chief["gender"]),
		"chief_appearance": look,
		"specialty": specialties[rng.randi() % specialties.size()],
		"unique_good": UniqueResources.good_of_village(v_id),
		"spawned_in_world": false,
		"last_synced_era": -1
	}


## Player-facing title of settlement [param v_name] at [param era]: "X Village", "X Town"
## from the town era (VillageGrowth.is_town), "X City" from the city era (CityPlan.is_city).
static func place_title(v_name: String, era: int) -> String:
	if CityPlan.is_city(era, CityPlan.current()):
		return "%s City" % v_name
	if VillageGrowth.is_town(era, VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))):
		return "%s Town" % v_name
	return "%s Village" % v_name


## How [param c] is related to the chief of their village, for name tags: "Chief's
## Wife", "Chief's Daughter", "Chief's Father"; "" when they are not.
static func kin_label(c: Dictionary, chief: Dictionary) -> String:
	var female: bool = str(c["gender"]) == "female"
	if c["id"] == chief.get("spouse"):
		return "Chief's Wife" if female else "Chief's Husband"
	if c["id"] in (chief.get("children", []) as Array):
		return "Chief's Daughter" if female else "Chief's Son"
	if c["id"] == chief.get("father") or c["id"] == chief.get("mother"):
		return "Chief's Mother" if female else "Chief's Father"
	return ""


## Personal names for a [param race] person of [param culture]: the culture's names, or the
## race's when the village has no culture.
static func _culture_names(culture: Dictionary, race: Dictionary, female: bool) -> Array[String]:
	if not culture.is_empty():
		return Rulesets.strings((culture["names"] as Dictionary)["female" if female else "male"])
	return GameManager.race_names(race, female)

# ==============================================================================
# 2. Spawning and upgrading the buildings, citizens and chief of a village
# ==============================================================================
## Spawns (or respawns after an era change) everything of village [param village_id] under [param parent_node]: clears wild resources, plaza, buildings for the era, chief, citizens and the player's family. Sets spawned_in_world and last_synced_era. Called by the scanners here and when the era upgrades.
func spawn_or_sync_village_entities(village_id: String, parent_node: Node) -> void:
	if not villages.has(village_id) or not is_instance_valid(parent_node):
		return

	var v: Dictionary = villages[village_id]
	var center: Vector2 = v["center_pos"]
	var target_era: int = clampi(maxi(int(v["era"]), GameManager.current_era), 0, max_era())
	v["era"] = target_era

	# Remove wild resources inside the clearing radius so the village has open ground.
	for res in get_tree().get_nodes_in_group("gatherable"):
		if is_instance_valid(res) and res is Node2D:
			if (res as Node2D).global_position.distance_to(center) < VILLAGE_CLEARING_RADIUS:
				res.queue_free()

	# Also remove them from the saved chunk data of the world manager, so they do not come back when the chunk reloads.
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

	# Drop what an earlier sync spawned, then spawn it again at the current era.
	for old_node in get_tree().get_nodes_in_group("village_entity_" + village_id):
		if is_instance_valid(old_node):
			old_node.queue_free()

	_spawn_village_plaza_marker(v, center, parent_node)
	_spawn_village_buildings_for_era(v, center, target_era, parent_node)
	_spawn_village_chief(v, center + Vector2(0.0, 28.0), target_era, parent_node)

	# Citizens: 2 plus one per era, spread on an ellipse round the plaza.
	var villager_count: int = 2 + target_era
	for i in range(villager_count):
		var angle: float = (TAU / float(villager_count)) * float(i) + 0.45
		var offset := Vector2(cos(angle) * 72.0, sin(angle) * 54.0 + 20.0)
		_spawn_village_citizen(v, i, center + offset, target_era, parent_node)
	_spawn_player_family(v, center, parent_node)

	v["spawned_in_world"] = true
	v["last_synced_era"] = target_era

## Draws the village plaza on the ground (an earthen ellipse, or a paved stone plaza for a town).
func _spawn_village_plaza_marker(v: Dictionary, center: Vector2, parent_node: Node) -> void:
	# Earthen plaza ellipse.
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
	var gs: Dictionary = VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))
	if VillageGrowth.is_town(maxi(int(v["era"]), GameManager.current_era), gs):
		# a town's plaza is laid in stone
		var paved := Sprite2D.new()
		paved.texture = CityArt.plaza(abs(str(v["village_id"]).hash()) % 4)
		paved.scale = Vector2.ONE / float(CityArt.ART)
		paved.global_position = center + Vector2(0.0, 6.0)
		paved.z_index = -1
		paved.add_to_group("village_entity_" + str(v["village_id"]))
		parent_node.add_child(paved)
		plaza.queue_free()
		return
	parent_node.add_child(plaza)

	# No sign floats over the village: the HUD location pill names it ("Biome · X Village").

## Spawns the village buildings: a campfire plus the houses of its era (a town: civic buildings and houses), plus what the village built itself (VillageGrowth, stored in the world manager). Skips spots where a building already stands.
func _spawn_village_buildings_for_era(v: Dictionary, center: Vector2, era: int, parent_node: Node) -> void:
	# Building.gd is attached to a StaticBody2D for each building.
	var building_script := load("res://scenes/world/Building.gd") as GDScript
	if not building_script:
		return

	var gs: Dictionary = VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))
	var layout: Array[Dictionary] = []
	var wm: Node = get_tree().get_first_node_in_group("world_manager")
	var grid_on: bool = is_instance_valid(wm) and wm.has_method("village_store") and _grid_mode(v, era, gs)
	if grid_on:
		# a street grid: the plaza holds the fire or the statue (and the smithy); every house and
		# hall stands on a lot of its block, kept in the village's store (_grid_seed)
		layout.append_array(_grid_plaza_layout(v, era, gs))
		if VillageGrowth.is_town(era, gs) and not bool(v.get("town_cleared", false)) and wm.has_method("clear_area"):
			wm.clear_area(center, float(gs.get("town_clear_radius", 420.0)))
			v["town_cleared"] = true
		_grid_seed(v, wm.village_store(center), gs, wm, era)
	elif VillageGrowth.is_town(era, gs):
		# a town: its civic buildings round a paved plaza, houses of its era behind them
		layout.append_array(VillageGrowth.town_layout(era, gs))
		var town_house: String = VillageGrowth.house_for(era, gs)
		layout.append({ "id": town_house, "offset": Vector2(-118.0, -92.0) })
		layout.append({ "id": town_house, "offset": Vector2(118.0, -92.0) })
		# the town takes its ground: no tree or rock is left standing in its streets
		if not bool(v.get("town_cleared", false)):
			var town_wm: Node = get_tree().get_first_node_in_group("world_manager")
			if town_wm != null and town_wm.has_method("clear_area"):
				town_wm.clear_area(center, float(gs.get("town_clear_radius", 420.0)))
				v["town_cleared"] = true
	else:
		layout.append({ "id": "campfire", "offset": Vector2(0.0, 0.0) })

	if grid_on or VillageGrowth.is_town(era, gs):
		pass
	elif era == 0:
		layout.append({ "id": "ancient_tent", "offset": Vector2(-78.0, -36.0) })
		layout.append({ "id": "ancient_tent", "offset": Vector2(78.0, -36.0) })
	elif era == 1:
		layout.append({ "id": "wooden_hut", "offset": Vector2(-84.0, -40.0) })
		layout.append({ "id": "wooden_hut", "offset": Vector2(84.0, -40.0) })
		layout.append({ "id": "berry_field", "offset": Vector2(-72.0, 56.0) })
	else:
		# From the bronze age the village farms the land itself (fields dug into the ground,
		# VillageGrowth), so no berry patch stands by the houses.
		layout.append({ "id": "wooden_hut", "offset": Vector2(-92.0, -44.0) })
		layout.append({ "id": "bronze_workshop", "offset": Vector2(92.0, -44.0) })
		layout.append({ "id": "wooden_hut", "offset": Vector2(-76.0, 62.0) })
		layout.append({ "id": "wooden_hut", "offset": Vector2(76.0, 62.0) })
	# What the village has built for itself since (VillageGrowth, saved by the world manager).
	if is_instance_valid(wm) and wm.has_method("village_store") and not _player_leads(v):
		var g: Dictionary = wm.village_store(center)
		for b in g.get("built", []):
			layout.append({ "id": str(b["id"]), "offset": (b["pos"] as Vector2) - center })
		if bool(g.get("pen_done", false)):
			_spawn_pen_animals(v, g, parent_node)

	# Anything the player has built here already stands: the village builds round it.
	var others: Array[Rect2] = []
	if is_instance_valid(wm):
		others = wm.building_footprints(center, 300.0)
	for item in layout:
		var at: Vector2 = center + (item["offset"] as Vector2)
		var fp: Rect2 = footprint(str(item["id"]))
		var blocked: bool = false
		for o in others:
			if o.intersects(Rect2(at + fp.position, fp.size)):
				blocked = true
		if blocked:
			continue
		var b := StaticBody2D.new()
		b.set_script(building_script)
		b.building_id = str(item["id"])
		b.global_position = center + (item["offset"] as Vector2)
		b.add_to_group("village_entity_" + str(v["village_id"]))
		b.set_meta("owner_village_id", str(v["village_id"]))
		parent_node.add_child(b)

## Spawns the village chief as a VillagerNPC (profile from the village record), a bit larger, with a crown badge.
func _spawn_village_chief(v: Dictionary, spawn_pos: Vector2, era: int, parent_node: Node) -> void:
	var npc_script := load("res://scenes/world/VillagerNPC.gd") as GDScript
	if not npc_script:
		return

	var v_id: String = str(v["village_id"])
	var v_name: String = str(v["village_name"])
	var chief_titles: Array = Rulesets.rules().get("chief_titles", ["Tribal Elder", "Village Headman", "Bronze Lord", "Petty King"])
	var role_title: String = str(chief_titles[clampi(era, 0, chief_titles.size() - 1)])

	# Profile read by VillagerNPC.setup_from_profile.
	var profile: Dictionary = {
		"npc_id": "%s_chief" % v_id,
		"character_id": str(v.get("chief_id", "")),
		"npc_name": str(v["chief_name"]),
		"gender": str(v["chief_gender"]),
		"trait_name": "%s • %s" % [role_title, place_title(v_name, era)],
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

## Adds a small gold crown polygon above the chief.
func _attach_chief_crown_badge(chief_node: Node2D, v_name: String, role_title: String) -> void:
	var crown := Polygon2D.new()
	crown.polygon = PackedVector2Array([
		Vector2(-6, -24), Vector2(-4, -30), Vector2(-1, -26),
		Vector2(0, -32), Vector2(1, -26), Vector2(4, -30), Vector2(6, -24)
	])
	crown.color = Color("#facc15")
	chief_node.add_child(crown)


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
		# a scenario may bring the player's younger brothers and sisters too (rules.json "start")
		var min_age: int = int((Rulesets.rules().get("start", {}) as Dictionary).get("family_min_age", WorldPopulation.ADULT_AGE)) if Rulesets.rules().get("start") is Dictionary else WorldPopulation.ADULT_AGE
		if c["died"] == null and year - int(c["born"]) >= min_age:
			family.append(c)
	for i in family.size():
		var c: Dictionary = family[i]
		var angle: float = PI + (float(i) - float(family.size() - 1) * 0.5) * 0.42
		var profile: Dictionary = {
			"npc_id": str(c["id"]),
			"character_id": str(c["id"]),
			"npc_name": str(c["name"]),
			"gender": str(c["gender"]),
			"trait_name": "Your %s • %s" % [pop.kin_to_player(str(c["id"])).to_lower(), place_title(str(v["village_name"]), int(v["era"]))],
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
		if GameManager.is_follower_id(str(profile["npc_id"])):
			continue   # walks with the player now
		var npc := CharacterBody2D.new()
		npc.set_script(npc_script)
		npc.add_to_group("village_entity_" + str(v["village_id"]))
		npc.set_meta("village_id", str(v["village_id"]))
		npc.set_meta("village_name", str(v["village_name"]))
		parent_node.add_child(npc)
		npc.setup_from_profile(profile, center + Vector2(cos(angle) * 150.0, sin(angle) * 70.0 + 40.0))


## Spawns citizen number [param idx] of village [param v] as a VillagerNPC at [param spawn_pos]: name, role and look from the village's culture and race (or the chief's kin from the population); a worker (VillagerWorker.gd) is added when the player does not lead the village.
func _spawn_village_citizen(v: Dictionary, idx: int, spawn_pos: Vector2, era: int, parent_node: Node) -> void:
	var npc_script := load("res://scenes/world/VillagerNPC.gd") as GDScript
	if not npc_script:
		return

	var v_id: String = str(v["village_id"])
	var v_name: String = str(v["village_name"])
	var gender: String = "female" if (idx % 2 == 0) else "male"
	# Citizens share their chief's race.
	var race: Dictionary = Rulesets.race_of(v.get("chief_appearance", {}) as Dictionary)
	var pool: Array[String] = _culture_names(Rulesets.culture(str(v.get("culture", ""))), race, gender == "female")
	var base_name: String = pool[(abs(v_id.hash()) + idx * 3) % pool.size()]
	# An ordinary resident does not share the chief's name.
	if base_name == str(v.get("chief_name", "")) and pool.size() > 1:
		base_name = pool[(abs(v_id.hash()) + idx * 3 + 1) % pool.size()]

	# Role (shown in the NPC card) and, from the jobs era, the job look.
	var roles_by_era: Array = Rulesets.rules().get("roles_by_era", [["Forager", "Hunter"]])
	var era_roles: Array = roles_by_era[clampi(era, 0, roles_by_era.size() - 1)]
	var role_name: String = str(era_roles[idx % era_roles.size()])
	# From the jobs era a role shows in what one wears (soldier, merchant, scholar, sculptor).
	var job: String = ""
	if era >= int(Rulesets.rules().get("jobs_era", 99)):
		job = str((Rulesets.rules().get("role_jobs", {}) as Dictionary).get(role_name, ""))
	# The chief's grown family come first, as the characters they are in the population.
	var kin: Dictionary = {}
	if GameManager.population != null and v.has("vil"):
		var house: Array[Dictionary] = GameManager.population.household(str(v["vil"]))
		if idx + 1 < house.size():
			kin = house[idx + 1]
			gender = str(kin["gender"])
			base_name = str(kin["name"])
			role_name = kin_label(kin, house[0])

	# Profile read by VillagerNPC.setup_from_profile.
	var profile: Dictionary = {
		"npc_id": str(kin["id"]) if not kin.is_empty() else "%s_citizen_%d" % [v_id, idx],
		"npc_name": base_name,
		"gender": gender,
		"trait_name": "%s • %s" % [role_name, place_title(v_name, era)],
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
			"skin_index": (idx + era) % (race["skin"] as Array).size(),
			"hair_index": (idx * 2 + 1) % (race["hair"] as Array).size(),
			"hair_style": idx % 4,
			"outfit_index": clampi(era, 0, 3)
		}
	}
	if job != "":
		profile["appearance"]["job"] = job
	Rulesets.tag_race(profile["appearance"], race)
	if not kin.is_empty():
		profile["appearance"] = (kin["look"] as Dictionary).duplicate(true)
		profile["character_id"] = str(kin["id"])

	if GameManager.is_follower_id(str(profile["npc_id"])):
		return   # this one left with the player
	var citizen := CharacterBody2D.new()
	citizen.set_script(npc_script)
	citizen.add_to_group("village_entity_" + v_id)
	citizen.set_meta("village_id", v_id)
	citizen.set_meta("village_name", v_name)
	parent_node.add_child(citizen)
	if citizen.has_method("setup_from_profile"):
		citizen.setup_from_profile(profile, spawn_pos)
	# Villagers of a village the player does not lead work its land on their own (VillagerWorker.gd).
	if not _player_leads(v):
		var worker_script := load("res://scenes/world/VillagerWorker.gd") as GDScript
		if worker_script != null:
			var w: Node = worker_script.new()
			w.set("village_id", v_id)
			w.set("job_role", ["woodcutter", "gatherer", "miner"][idx % 3])
			w.set("move_speed", 40.0)
			citizen.add_child(w)


## Respawns every already spawned village at the player's new era.
func _on_player_era_upgraded() -> void:
	var scene_root: Node = get_tree().current_scene
	if not scene_root:
		return
	for v_id in villages.keys():
		var v: Dictionary = villages[v_id]
		if bool(v.get("spawned_in_world", false)):
			spawn_or_sync_village_entities(v_id, scene_root)

# ==============================================================================
# 3. Compass to the nearest village and the [F8] teleport
# ==============================================================================
## Builds the compass pill (top right of the screen) on its own canvas layer.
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
	_compass_label.text = "Looking for a neighbouring village..."
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_label.add_theme_font_size_override("font_size", 11)
	_compass_label.add_theme_color_override("font_color", Color("#fef08a"))
	_compass_pill.add_child(_compass_label)

## The village record closest to [param from_pos]; {} when there is none.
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

## Refreshes the compass text: distance in metres (16 px = 1 m) and direction to the nearest village, or a hint when standing in it.
func _update_village_compass() -> void:
	if not is_instance_valid(_compass_label):
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not is_instance_valid(player) or villages.is_empty():
		_compass_label.text = "Looking for a neighbouring village..."
		return

	var nearest: Dictionary = _get_nearest_village(player.global_position)
	if nearest.is_empty():
		return

	var target: Vector2 = nearest["center_pos"]
	var diff: Vector2 = target - player.global_position
	var dist_m: int = int(diff.length() / 16.0)
	var v_name: String = str(nearest["village_name"])

	if diff.length() < 140.0:
		_compass_label.text = "You are in %s (go meet the chief!)" % place_title(v_name, int(nearest["era"]))
	else:
		var arrow: String = _direction_to_arrow(diff)
		_compass_label.text = "%s: %dm %s  [F8: Go there]" % [place_title(v_name, int(nearest["era"])), dist_m, arrow]

## Compass word (East/Southeast/South/...) for the direction of [param vec].
func _direction_to_arrow(vec: Vector2) -> String:
	var deg: float = rad_to_deg(vec.angle())
	if deg >= -22.5 and deg < 22.5:
		return "East"
	elif deg >= 22.5 and deg < 67.5:
		return "↘ Southeast"
	elif deg >= 67.5 and deg < 112.5:
		return "South"
	elif deg >= 112.5 and deg < 157.5:
		return "↙ Southwest"
	elif deg >= 157.5 or deg < -157.5:
		return "West"
	elif deg >= -157.5 and deg < -112.5:
		return "↖ Northwest"
	elif deg >= -112.5 and deg < -67.5:
		return "North"
	return "↗ Northeast"

## Moves the player 64 px below the nearest village centre (the [F8] shortcut).
func _teleport_player_to_nearest_village() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not is_instance_valid(player):
		return
	_ensure_initial_neighbor_village()
	var nearest: Dictionary = _get_nearest_village(player.global_position)
	if not nearest.is_empty():
		player.global_position = (nearest["center_pos"] as Vector2) + Vector2(0.0, 64.0)

# ==============================================================================
# 4. Diplomacy, barter trade and relations between villages
# ==============================================================================
## Player-facing label for a relation value [param rel] (-100..100): hostile, wary, neutral, trade partner, close ally.
func get_relation_status_label(rel: int) -> String:
	if rel <= -40:
		return "Hostile (Ready for War)"
	elif rel < 0:
		return "Wary"
	elif rel < 35:
		return "Neutral"
	elif rel < 75:
		return "Trade Partner"
	return "Close Ally"

## Adds [param delta] to the village's relation (clamped to -100..100), updates its status word and emits [signal village_relation_changed]. Returns the new relation (0 when the village is unknown).
func modify_village_relation(village_id: String, delta: int) -> int:
	if not villages.has(village_id):
		return 0
	var v: Dictionary = villages[village_id]
	var new_rel: int = clampi(int(v["relation"]) + delta, -100, 100)
	v["relation"] = new_rel
	v["status"] = "war" if new_rel <= -40 else ("ally" if new_rel >= 75 else ("trading" if new_rel >= 35 else "neutral"))
	village_relation_changed.emit(village_id, new_rel)
	return new_rel

## The barter offers [param village_id] makes: three basic swaps (cheaper when the relation is 35 or more, better for the village's specialty) and one rare good from UniqueResources.gd.
func get_trade_offers(village_id: String) -> Array[Dictionary]:
	if not villages.has(village_id):
		return []
	var v: Dictionary = villages[village_id]
	var spec: String = str(v.get("specialty", "wood"))
	var era: int = int(v.get("era", 0))
	var discount: int = 1 if int(v["relation"]) >= 35 else 0

	var offers: Array[Dictionary] = [
		{
			"title": "Barter Food -> Village Wood",
			"give_type": "food", "give_amt": maxi(2, 5 - discount),
			"get_type": "wood", "get_amt": 8 + era * 3
		},
		{
			"title": "Barter Wood -> Village Quarry Stone",
			"give_type": "wood", "give_amt": maxi(3, 6 - discount),
			"get_type": "stone", "get_amt": 6 + era * 3
		},
		{
			"title": "Barter Stone -> Village Food Supplies",
			"give_type": "stone", "give_amt": maxi(2, 4 - discount),
			"get_type": "food", "get_amt": 9 + era * 3
		}
	]

	# The village specialty is the "featured" offer with a better yield.
	for o in offers:
		if str(o["get_type"]) == spec:
			o["get_amt"] = int(o["get_amt"]) + 4
			o["title"] = "★ [Featured] " + str(o["title"])

	# Every village also deals in one unique resource: the trade road to the standard
	# (metal) path for a player whose land lacks it (story 002).
	var good: String = str(v.get("unique_good", UniqueResources.good_of_village(village_id)))
	var trade: Dictionary = UniqueResources.DATA[good]["trade"]
	var give_t: String = str(trade["give_type"])
	offers.append({
		"title": "◆ [Rare] Barter %s -> %s" % [give_t.capitalize(), str(UniqueResources.DATA[good]["name"])],
		"give_type": give_t,
		"give_amt": maxi(1, int(trade["give_amt"]) - discount * UniqueResources.TRADE_FRIEND_DISCOUNT),
		"get_type": good,
		"get_amt": int(trade["get_amt"])
	})
	return offers

## Carries out [param offer]: pays from the player's stock and adds the goods (GameManager), raises the relation by 4. Returns {"ok": bool, "msg": text}; refused when the village is hostile or the stock is short.
func execute_trade(village_id: String, offer: Dictionary) -> Dictionary:
	if not villages.has(village_id):
		return { "ok": false, "msg": "Village not found." }
	var v: Dictionary = villages[village_id]
	if int(v["relation"]) <= -40:
		return { "ok": false, "msg": "%s is hostile and refuses to trade!" % place_title(str(v["village_name"]), int(v["era"])) }

	var give_t: String = str(offer["give_type"])
	var give_a: int = int(offer["give_amt"])
	var get_t: String = str(offer["get_type"])
	var get_a: int = int(offer["get_amt"])

	if GameManager.get_resource(give_t) < give_a:
		return { "ok": false, "msg": "Not enough %s (need %d)." % [give_t.capitalize(), give_a] }

	# -> GameManager.gd: pay from the stock, then add what was bought.
	GameManager.spend_resource(give_t, give_a)
	GameManager.add_resource(get_t, get_a)
	var new_rel: int = modify_village_relation(village_id, 4)
	return {
		"ok": true,
		"msg": "Trade with %s done! (-%d %s, +%d %s | Relation: %d)" % [
			place_title(str(v["village_name"]), int(v["era"])), give_a, give_t, get_a, get_t, new_rel
		]
	}

## Opens the barter window for [param village_id]: a full-screen overlay with the village info and one button per offer. Built in code.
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
	title.text = "Barter Market — %s (%s)" % [place_title(str(v["village_name"]), int(v["era"])), GameManager.era_names[int(v["era"])]]
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color("#fde047"))
	vbox.add_child(title)

	var rel_lbl := Label.new()
	rel_lbl.text = "Chief: %s  |  Status: %s (%d/100)" % [
		v["chief_name"], get_relation_status_label(int(v["relation"])), int(v["relation"])
	]
	rel_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(rel_lbl)

	var beliefs_txt: String = beliefs_label(v)
	if beliefs_txt != "":
		var bel_lbl := Label.new()
		bel_lbl.text = "Culture & Faith: " + beliefs_txt
		bel_lbl.add_theme_font_size_override("font_size", 12)
		bel_lbl.add_theme_color_override("font_color", Color("#e7d7b0"))
		vbox.add_child(bel_lbl)

	var status_lbl := Label.new()
	status_lbl.text = "Pick a barter offer below:"
	status_lbl.add_theme_font_size_override("font_size", 12)
	status_lbl.add_theme_color_override("font_color", Color("#86efac"))
	vbox.add_child(status_lbl)

	for offer in get_trade_offers(village_id):
		var btn := Button.new()
		btn.text = "%s  [Give %d %s -> Get %d %s]" % [
			offer["title"], offer["give_amt"], str(offer["give_type"]).capitalize(),
			offer["get_amt"], str(offer["get_type"]).capitalize()
		]
		btn.custom_minimum_size = Vector2(0, 38)
		btn.pressed.connect(func() -> void:
			var res: Dictionary = execute_trade(village_id, offer)
			status_lbl.text = str(res["msg"])
			rel_lbl.text = "Chief: %s  |  Status: %s (%d/100)" % [
				v["chief_name"], get_relation_status_label(int(v["relation"])), int(v["relation"])
			]
		)
		vbox.add_child(btn)

	var close_btn := Button.new()
	close_btn.text = "Close Barter Market"
	close_btn.pressed.connect(func() -> void:
		layer.queue_free()
	)
	vbox.add_child(close_btn)


# ==============================================================================
# 5. Villages that grow by themselves: fields, ditch, road, pen, houses (VillageGrowth)
# ==============================================================================
## Fixed-layout houses a village of each era already has (_spawn_village_buildings_for_era).
const LAYOUT_HOUSES: Array[int] = [2, 2, 3, 3]
## Grid road tiles a village lays per frame while catching up (_lay_pending_roads).
const ROAD_TILES_PER_FRAME: int = 220
## The eight directions around a tile (E, SE, S, SW, W, NW, N, NE).
const DIRS8: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]


## Where village [param village_id] stands; the origin when it is unknown.
func village_center(village_id: String) -> Vector2:
	return (villages.get(village_id, {}) as Dictionary).get("center_pos", Vector2.ZERO)


## How far from home a village's people go to fell, pick and break stone.
func gather_reach() -> float:
	return float(VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))["gather_reach"])


## What village [param village_id] most needs its people to gather ("wood", "stone",
## "food"): the store furthest below its "gather_cap"; "" when every store is full, so
## the land round a village is not stripped bare.
func village_wants(village_id: String) -> String:
	var wm: Node = get_tree().get_first_node_in_group("world_manager")
	if not villages.has(village_id) or not is_instance_valid(wm):
		return ""
	var s: Dictionary = VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))
	# -> WorldEnvironment.gd (world_manager): village_store returns the saved record of this village (stock, people, built, fields...).
	var stock: Dictionary = wm.village_store(village_center(village_id)).get("stock", {})
	# Need = how far each store is below its gather cap (0..1); the biggest gap wins.
	var caps: Dictionary = s["gather_cap"]
	var best: String = ""
	var best_gap: float = 0.0
	for k in caps:
		var gap: float = 1.0 - float(stock.get(k, 0)) / maxf(1.0, float(caps[k]))
		if gap > best_gap:
			best_gap = gap
			best = str(k)
	return best


## Village [param village_id]'s stores gain [param n] of [param res].
func village_gain(village_id: String, res: String, n: int) -> void:
	var wm: Node = get_tree().get_first_node_in_group("world_manager")
	if not villages.has(village_id) or not is_instance_valid(wm):
		return
	# -> WorldEnvironment.gd (world_manager): the village's saved store record; credited here by VillagerWorker harvests.
	var g: Dictionary = wm.village_store(village_center(village_id))
	if not g.has("stock"):
		g["stock"] = {}
	# Anything that is not wood or stone counts as food.
	var key: String = res if res in ["wood", "stone"] else "food"
	g["stock"][key] = int((g["stock"] as Dictionary).get(key, 0)) + n


## True when the player is the chief of village record [param v]: such a village is the
## player's to build, and never grows on its own.
func _player_leads(v: Dictionary) -> bool:
	var pop: WorldPopulation = GameManager.population
	if pop == null or not v.has("vil") or pop.player_character == "":
		return false
	return str((pop.villages.get(str(v["vil"]), {}) as Dictionary).get("chief", "")) == pop.player_character


## Every village in the world works for itself every rules.json "village_growth".every_days.
func _grow_villages() -> void:
	var wm: Node = get_tree().get_first_node_in_group("world_manager")
	if not is_instance_valid(wm) or not wm.has_method("village_store"):
		return
	var s: Dictionary = VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))
	# -> GameManager.gd: current game day, to know how many growth steps are due.
	var day: int = GameManager.game_day()
	for v_id in villages:
		var v: Dictionary = villages[v_id]
		# Only villages that are spawned and not led by the player grow on their own.
		if not bool(v.get("spawned_in_world", false)) or _player_leads(v):
			continue
		# First visit: the village record in the world store starts with its stock, people and empty lists.
		var g: Dictionary = wm.village_store(v["center_pos"])
		if not g.has("stock"):
			_init_store(v, g, s)
			continue
		# Catch up on missed steps, at most 3 per tick.
		var every: int = maxi(1, int(s["every_days"]))
		var steps: int = (day - int(g["last"])) / every
		if steps <= 0:
			continue
		# Remember the day of the last step; after a long absence skip ahead instead of replaying everything.
		g["last"] = day if steps > 3 else int(g["last"]) + steps * every
		for i in mini(steps, 3):
			grow_step(v, g, s, wm)
		# -> WorldEnvironment.gd: redraw the ground tiles the village changed this tick.
		wm.flush_ground_refresh()


## A village's store record when it is first seen: today's day, its start stock and people,
## nothing built and no fields yet.
func _init_store(v: Dictionary, g: Dictionary, s: Dictionary) -> void:
	g["last"] = GameManager.game_day()
	g["stock"] = (s["start_stock"] as Dictionary).duplicate()
	g["people"] = VillageGrowth.people(int(v["era"]), s)
	g["built"] = []
	g["fields"] = []


## One step of village [param v]'s own work ([param g] its saved record): gather, harvest,
## grow in number, then take up the projects VillageGrowth.choose names.
func grow_step(v: Dictionary, g: Dictionary, s: Dictionary, wm: Node) -> Array[String]:
	var era: int = int(v["era"])
	var center: Vector2 = v["center_pos"]
	var stock: Dictionary = g["stock"]
	# -> Fertility.gd (sim): farming settings from rules.json "agriculture".
	var ag: Dictionary = Fertility.settings(Rulesets.rules().get("agriculture", {}))
	# First step: survey the land (best farmland side, pasture) -> _survey_land.
	if not g.has("best_dir"):
		_survey_land(v, g, s, wm)
	# Livelihood (farming, herding, ...) from Fertility.gd and the era; income -> VillageGrowth.income.
	var liv: String = Fertility.livelihood(era, float(g["best_fert"]), float(g["pasture"]), ag)
	g["livelihood"] = liv
	var n: int = int(g.get("people", VillageGrowth.people(era, s)))
	# -> village_growth.gd: income per step from livelihood and number of people.
	var inc: Dictionary = VillageGrowth.income(liv, n, s)
	for k in inc:
		stock[k] = int(stock.get(k, 0)) + int(inc[k])
	# Each field yields food through the world manager's ground work.
	for t in g.get("fields", []):
		# -> WorldEnvironment.gd: work_ground tends the field tile and reports the food it yields.
		var r: Dictionary = wm.work_ground(_tile_center(t), "field", era, false, false)
		stock["food"] = int(stock.get("food", 0)) + int(r.get("food", 0))
	# Population grows by 1 when food allows, up to what its houses hold.
	var cap: int = VillageGrowth.max_houses(era, s) * int(s["people_per_house"])
	var grid_on: bool = _grid_mode(v, era, s)
	if grid_on:
		# a street grid: its roads are the village's road work (_grow_grid_roads)
		_grid_start(v, g, s)
		g["road_done"] = _grid_roads_done(g)
	elif VillageGrowth.is_town(era, s) and not bool(g.get("town_roads", false)):
		# A town lays streets out in all four directions from its plaza.
		_plan_town_roads(v, g, s)
	if int(stock.get("food", 0)) >= n * 4 and n < cap:
		stock["food"] = int(stock["food"]) - n * 2
		n += 1
		g["people"] = n
	# State handed to VillageGrowth.choose (sim/world/village_growth.gd), which names the projects to take up this step.
	var bdefs: Dictionary = Rulesets.rules().get("buildings", {})
	var house: String = VillageGrowth.house_for(era, s)
	var st: Dictionary = {
		"era": era, "people": n, "livelihood": liv, "farming_known": era >= int(ag["era_min"]),
		"fields": (g["fields"] as Array).size(), "water_near": not bool(g.get("no_water", false)),
		"ditch_done": bool(g.get("ditch_done", false)), "road_done": bool(g.get("road_done", false)),
		"pen_done": bool(g.get("pen_done", false)), "fields_full": bool(g.get("fields_full", false)),
		"no_room": int(g.get("no_room_until", -1)) >= int(g.get("last", 0)),
		"houses": (0 if grid_on else LAYOUT_HOUSES[clampi(era, 0, LAYOUT_HOUSES.size() - 1)]) + _built_count(g, "house"),
		"granary": _built_count(g, "granary") > 0, "stock": stock,
		# -> village_growth.gd: village_cost turns fibre, resin, clay and coin into the wood,
		# stone and food a village keeps (else no village could ever afford its houses)
		"house_cost": VillageGrowth.village_cost((bdefs.get(house, {}) as Dictionary).get("cost", {})),
		"granary_cost": VillageGrowth.village_cost((bdefs.get(str(s["granary"]), {}) as Dictionary).get("cost", {})),
	}
	var built_ids: Array = []
	for b in g.get("built", []):
		built_ids.append(str(b["id"]))
	# Civic buildings of a town count as already built when VillageGrowth chooses the next
	# civic building (on a grid only the plaza's: the rest stand on lots, in "built").
	for item in (_grid_plaza_layout(v, era, s) if grid_on else VillageGrowth.town_layout(era, s)):
		built_ids.append(str(item["id"]))
	var civic: String = VillageGrowth.next_civic(era, built_ids, s) if VillageGrowth.is_town(era, s) else ""
	st["civic_next"] = civic
	st["civic_cost"] = (s["civic_cost"] as Dictionary).get(civic, {})
	# Carry out the chosen projects. A city fills its lots district by district instead of
	# raising houses and civic halls one by one (CityPlan).
	var c: Dictionary = CityPlan.current()
	var city: bool = grid_on and CityPlan.is_city(era, c)
	var did: Array[String] = VillageGrowth.choose(st, s)
	if city:
		did.erase("house")
		did.erase("civic")
	for p in did:
		# One handler per project name that VillageGrowth.choose returned.
		match p:
			"fields": _grow_fields(v, g, s, wm)
			"ditch": _grow_ditch(v, g, s, wm)
			"road": _grow_grid_roads(v, g, s, wm, int(s["grid_road_per_step"])) if grid_on else _grow_road(v, g, s, wm)
			"pen": _grow_pen(v, g, s, wm)
			"house": _grow_building(v, g, house, st["house_cost"], s)
			"granary": _grow_building(v, g, str(s["granary"]), st["granary_cost"], s)
			"civic": _grow_building(v, g, civic, st["civic_cost"], s)
	if city:
		_city_streets(v, g, s, c, wm)
		if _city_grow(v, g, s, c, wm, house):
			did.append("city")
		if _city_renew(v, g, s, c, house):
			did.append("renew")
		return did
	# A town rebuilds one old house a step in the style of its era once it can pay for it.
	if VillageGrowth.is_town(era, s) and _renew_house(v, g, house, st["house_cost"], s):
		did.append("renew")
	return did


# ---- City (CityPlan): districts, lots, sidewalks, the railway ----
## The block of grid [param gr] that world px [param p] lies in (plaza block 0, 0).
func _block_of(gr: Dictionary, p: Vector2) -> Vector2i:
	var t: Vector2i = _tile_of(p)
	var o: Vector2i = gr["o"]
	return Vector2i(int(floor(float(t.x - o.x) / float(gr["px"]))), int(floor(float(t.y - o.y) / float(gr["py"]))))


## The cost a village pays for building [param id] (rules "buildings", as village stock).
func _city_cost(id: String) -> Dictionary:
	var bdefs: Dictionary = Rulesets.rules().get("buildings", {})
	return VillageGrowth.village_cost((bdefs.get(id, {}) as Dictionary).get("cost", {}))


## What the next lot of block [param b] of a city of [param era] gets: its district's
## building for the number of buildings ([param g] "built") already in it.
func _city_next_in(g: Dictionary, gr: Dictionary, b: Vector2i, era: int, house: String, c: Dictionary) -> String:
	var n: int = 0
	for e in g.get("built", []):
		if _block_of(gr, e["pos"]) == b:
			n += 1
	return CityPlan.lot_building(CityPlan.district(b, era, c), n, era, house, c)


## Ground a new building must stay clear of round village [param v]: every building near,
## the village's own, and the plaza's.
func _grid_taken(v: Dictionary, g: Dictionary, s: Dictionary, wm: Node) -> Array[Rect2]:
	var center: Vector2 = v["center_pos"]
	var taken: Array[Rect2] = wm.building_footprints(center, 1600.0)
	for b in g.get("built", []):
		var bf: Rect2 = footprint(str(b["id"]))
		taken.append(Rect2((b["pos"] as Vector2) + bf.position, bf.size))
	for p in _grid_plaza_layout(v, int(v["era"]), s):
		var pf: Rect2 = footprint(str(p["id"]))
		taken.append(Rect2(center + (p["offset"] as Vector2) + pf.position, pf.size))
	return taken


## The next city building of village [param v] and where it goes: the first open block
## with a free lot gets what its district builds next; when all are full the next block
## out is opened (one per call). {"id", "at"}, or {} when there is no room.
func _city_place(v: Dictionary, g: Dictionary, s: Dictionary, c: Dictionary, wm: Node, house: String) -> Dictionary:
	var era: int = int(v["era"])
	var gr: Dictionary = VillageGrowth.grid(_tile_of(v["center_pos"]), s)
	var taken: Array[Rect2] = _grid_taken(v, g, s, wm)
	var plaza: Rect2 = _grid_plaza_px(v, s)
	var order: Array[Vector2i] = VillageGrowth.block_order(gr, s)
	var tries: Array = (g["grid_open"] as Array).duplicate()
	for _pass in 2:
		for blk in tries:
			var id: String = _city_next_in(g, gr, blk, era, house, c)
			var fp: Rect2 = footprint(id)
			var at: Vector2 = _grid_fit(g, gr, blk, fp, int(ceil(fp.size.x / TILE_PX)), taken, plaza, s, wm)
			if at != Vector2.INF:
				return {"id": id, "at": at}
		if int(g["grid_next"]) >= order.size():
			return {}
		var nb: Vector2i = order[int(g["grid_next"])]
		g["grid_next"] = int(g["grid_next"]) + 1
		(g["grid_open"] as Array).append(nb)
		_grid_queue_roads(g, gr, nb)
		_grid_clear_block(g, gr, nb, wm)
		tries = [nb]
	return {}


## Raises one city building of village [param v] on its next lot when the city has room
## ("max_buildings") and its stock pays for it. True when one was raised.
func _city_grow(v: Dictionary, g: Dictionary, s: Dictionary, c: Dictionary, wm: Node, house: String) -> bool:
	if (g.get("built", []) as Array).size() >= int(c["max_buildings"]):
		return false
	if int(g.get("no_room_until", -1)) >= int(g.get("last", 0)):
		return false
	var pick: Dictionary = _city_place(v, g, s, c, wm, house)
	if pick.is_empty():
		g["no_room_until"] = int(g.get("last", 0)) + 90
		return false
	var cost: Dictionary = _city_cost(str(pick["id"]))
	if not VillageGrowth.can_afford(g["stock"], cost):
		return false
	_grid_raise(v, g, str(pick["id"]), pick["at"], s, wm)
	VillageGrowth.pay(g["stock"], cost)
	_spawn_grown_building(v, str(pick["id"]), pick["at"])
	return true


## Rebuilds one building of a city that its district now wants otherwise (a house of an
## older era, a house in the shopping streets, a shop of an older look): only houses and
## district buildings standing on the same footprint as what replaces them, so lots and
## streets keep. Paid from the stock. True when one was.
func _city_renew(v: Dictionary, g: Dictionary, s: Dictionary, c: Dictionary, house: String) -> bool:
	var era: int = int(v["era"])
	var gr: Dictionary = VillageGrowth.grid(_tile_of(v["center_pos"]), s)
	var house_ids: Array = (s["houses"] as Dictionary).values()
	var per_block: Dictionary = {}
	for b in g.get("built", []):
		var old: String = str(b["id"])
		var blk: Vector2i = _block_of(gr, b["pos"])
		var lot: int = int(per_block.get(blk, 0))
		per_block[blk] = lot + 1
		if not (old in house_ids or old in CityPlan.DISTRICT_IDS):
			continue
		var want: String = CityPlan.lot_building(CityPlan.district(blk, era, c), lot, era, house, c)
		if want == old or CityArt.FOOT.get(old, Rect2()) != CityArt.FOOT.get(want, Rect2(0, 0, -1, -1)):
			continue
		var cost: Dictionary = _city_cost(want)
		if not VillageGrowth.can_afford(g["stock"], cost):
			return false
		var pos: Vector2 = b["pos"]
		for n in get_tree().get_nodes_in_group("village_entity_" + str(v["village_id"])):
			if str(n.get("building_id")) == old and (n as Node2D).global_position.distance_to(pos) < 1.0:
				n.queue_free()
		b["id"] = want
		VillageGrowth.pay(g["stock"], cost)
		_spawn_grown_building(v, want, pos)
		return true
	return false


## The streets of a city as its era asks: from "sidewalk_era" every road of the grid is laid
## again once, its verges paved as sidewalks and its lanes tagged for markings; from
## "rail_era" the railway is laid along the north edge.
func _city_streets(v: Dictionary, g: Dictionary, s: Dictionary, c: Dictionary, wm: Node) -> void:
	var era: int = int(v["era"])
	var gr: Dictionary = VillageGrowth.grid(_tile_of(v["center_pos"]), s)
	if era >= int(c["sidewalk_era"]) and int(g.get("grid_walk", 0)) < 1:
		g["grid_walk"] = 1
		for b in [Vector2i.ZERO] + (g.get("grid_open", []) as Array):
			_grid_queue_roads(g, gr, b)
		_road_jobs[str(v["village_id"])] = true
	if era >= int(c["rail_era"]) and not bool(g.get("rail_done", false)):
		g["rail_done"] = true
		var items: Array = []
		var dry: Array[Vector2i] = []
		for row in CityPlan.rail_tiles(gr, s):
			var t: Vector2i = row[0]
			if wm.natural_code(t.x, t.y) in TerrainEdits.WATER_CODES:
				continue
			var have: Dictionary = wm.edit_at_tile(t.x, t.y)
			var k: String = str(have.get("k", ""))
			if k == "field":
				_grid_take_field(g, t, wm)
			elif k != "" and k != "road" and k != "sidewalk":
				continue
			dry.append(t)
			items.append([t, {"k": "rail", "tr": int(row[1]), "x": k == "road", "d": GameManager.game_day()}])
		_add_stock(g["stock"], _clear_tiles(wm, dry))
		wm.lay_edits(items)


## Rebuilds one house of village [param v] ([param g] its store record) that is of an
## older era than [param house], the house of its era, when the stock pays [param cost]:
## only a house standing on the same footprint, so the lot and the streets round it keep.
## The old building is taken down and the new one raised on its spot. True when one was.
func _renew_house(v: Dictionary, g: Dictionary, house: String, cost: Dictionary, s: Dictionary) -> bool:
	if not CityArt.FOOT.has(house) or not VillageGrowth.can_afford(g["stock"], cost):
		return false
	var house_ids: Array = (s["houses"] as Dictionary).values()
	for b in g.get("built", []):
		var old: String = str(b["id"])
		if old == house or not old in house_ids or CityArt.FOOT.get(old, Rect2()) != CityArt.FOOT[house]:
			continue
		var pos: Vector2 = b["pos"]
		for n in get_tree().get_nodes_in_group("village_entity_" + str(v["village_id"])):
			if str(n.get("building_id")) == old and (n as Node2D).global_position.distance_to(pos) < 1.0:
				n.queue_free()
		b["id"] = house
		VillageGrowth.pay(g["stock"], cost)
		_spawn_grown_building(v, house, pos)
		return true
	return false


## Number of houses ("house") or granaries ("granary") among the buildings this village has built itself ([param g] its store record).
func _built_count(g: Dictionary, kind: String) -> int:
	var c: int = 0
	var granary: String = str(VillageGrowth.DEFAULTS["granary"])
	var s: Dictionary = VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))
	var house_ids: Array = (s["houses"] as Dictionary).values()
	for b in g.get("built", []):
		var id: String = str(b["id"])
		if (kind == "granary" and id == granary) or (kind == "house" and id in house_ids):
			c += 1
	return c


## The last era index of the active ruleset.
func max_era() -> int:
	return maxi(0, GameManager.era_names.size() - 1)


## A town's streets: four arms out from the plaza edge (rules "town_road_len" tiles in all),
## laid by _grow_road a stretch at a time after the village's first road.
func _plan_town_roads(v: Dictionary, g: Dictionary, s: Dictionary) -> void:
	var ct: Vector2i = _tile_of(v["center_pos"])
	# Four arms (E, W, S, N) start 9 tiles from the centre, just outside the plaza.
	var arm: int = maxi(2, int(s["town_road_len"]) / 4)
	var path: Array[Vector2i] = []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for i in arm:
			path.append(ct + d * (9 + i))
	# Keep tiles of an earlier road, then restart the road cursor so _grow_road lays the whole path.
	for t in g.get("road_path", []):
		if not t in path:
			path.append(t)
	g["road_path"] = path
	g["road_cursor"] = 0
	g["road_done"] = false
	g["town_roads"] = true


## World px position -> tile coordinates.
func _tile_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / TILE_PX)), int(floor(p.y / TILE_PX)))


## Tile coordinates -> world px position of the tile centre.
func _tile_center(t: Vector2i) -> Vector2:
	return Vector2((float(t.x) + 0.5) * TILE_PX, (float(t.y) + 0.5) * TILE_PX)


## Adds the goods in [param got] (what clearing a tile gave) to [param stock]: trees/bush as wood, rocks and ores as stone, the rest as food.
func _add_stock(stock: Dictionary, got: Dictionary) -> void:
	for k in got:
		var key: String = "wood" if str(k) in ["tree", "wood", "bush"] else ("stone" if str(k) in ["stone", "copper", "tin"] else "food")
		stock[key] = int(stock.get(key, 0)) + int(got[k])


## Where the village's best farmland lies: the most fertile of eight sides at the field
## ring ("best_dir", "best_fert"), and how good the grazing is at home ("pasture"). A
## village with good land on one side farms even when its houses stand on dry ground.
func _survey_land(v: Dictionary, g: Dictionary, s: Dictionary, wm: Node) -> void:
	var ct: Vector2i = _tile_of(v["center_pos"])
	# Probe the eight directions at the middle of the field ring and keep the most fertile workable side.
	var ring: Array = s["field_ring"]
	var mid: float = (float(ring[0]) + float(ring[1])) * 0.5
	var best: Vector2i = DIRS8[0]
	var best_f: float = -1.0
	for d in DIRS8:
		var at: Vector2i = ct + Vector2i(Vector2(d).normalized() * mid)
		if not wm.natural_code(at.x, at.y) in TerrainEdits.WORKABLE_CODES:
			continue
		# -> WorldEnvironment.gd: fertility_at gives the soil fertility and pasture at a position.
		var ff: float = float(wm.fertility_at(_tile_center(at))["fertility"])
		if ff > best_f:
			best_f = ff
			best = d
	g["best_dir"] = best
	g["best_fert"] = maxf(best_f, 0.0)
	g["pasture"] = float(wm.fertility_at(v["center_pos"])["pasture"])


## Fields spread along the land on the most fertile side of the village (VillageGrowth.
## plan_fields), a few each step; each takes one food as seed from the village's stores.
func _grow_fields(v: Dictionary, g: Dictionary, s: Dictionary, wm: Node) -> void:
	var ct: Vector2i = _tile_of(v["center_pos"])
	# First call: plan field tiles on the best side, close to water (VillageGrowth.plan_fields).
	if not g.has("field_plan"):
		# on a street grid the fields lie beyond the blocks the grid keeps for itself
		var fs: Dictionary = s
		var keep_out := Rect2i()
		if bool(g.get("grid_on", false)):
			keep_out = VillageGrowth.reserve_rect(VillageGrowth.grid(ct, s), s)
			var near: int = mini(keep_out.size.x, keep_out.size.y) / 2 + 1
			fs = s.duplicate()
			fs["field_ring"] = [near, near + int(s["field_ring"][1]) - int(s["field_ring"][0]) + 4]
		var reach: int = int(fs["field_ring"][1]) + 8
		# Distance-to-water map around the village, used to prefer wet ground.
		var water: Dictionary = _water_steps(ct, reach + 10, wm)
		var ok := func(t: Vector2i) -> bool:
			return not keep_out.has_point(t) and wm.natural_code(t.x, t.y) in TerrainEdits.WORKABLE_CODES and wm.edit_at_tile(t.x, t.y).is_empty()
		# -> village_growth.gd: plan_fields orders the field tiles from the plan settings.
		g["field_plan"] = VillageGrowth.plan_fields(ct, g["best_dir"], int(s["field_plan"]), ok, water, hash(str(v["village_id"])), fs)
		g["field_cursor"] = 0
	# Lay out a few fields per step, clearing trees round each (their wood goes to the stock); each field costs 1 food as seed.
	var plan: Array = g["field_plan"]
	var stock: Dictionary = g["stock"]
	var placed: int = 0
	# Place a few fields per step while the village has food for seed.
	while placed < int(s["fields_per_step"]) and int(stock.get("food", 0)) >= 1:
		if int(g["field_cursor"]) >= plan.size():
			g["fields_full"] = true
			break
		var t: Vector2i = plan[int(g["field_cursor"])]
		g["field_cursor"] = int(g["field_cursor"]) + 1
		# the land is cleared first, two tiles around so no crown shades it: its trees give
		# the village wood
		if wm.edit_at_tile(t.x, t.y).is_empty() and wm.natural_code(t.x, t.y) in TerrainEdits.WORKABLE_CODES:
			for cy in range(-2, 3):
				for cx in range(-2, 3):
					_add_stock(stock, wm.clear_tile(t.x + cx, t.y + cy))
		# -> WorldEnvironment.gd: work_ground digs the field tile; "ok" says whether it worked.
		var r: Dictionary = wm.work_ground(_tile_center(t), "field", int(v["era"]), false, false)
		if bool(r["ok"]):
			stock["food"] = int(stock["food"]) - 1
			(g["fields"] as Array).append(t)
			placed += 1


## Steps from fresh water (rivers, falls, wet ditches) to each tile within [param r] of
## [param c]: a breadth-first spread out of the water.
func _water_steps(c: Vector2i, r: int, wm: Node) -> Dictionary:
	var dist: Dictionary = {}
	var queue: Array[Vector2i] = []
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var t := c + Vector2i(x, y)
			if wm.natural_code(t.x, t.y) in [6, 11, 12, 13] or bool(wm.edit_at_tile(t.x, t.y).get("w", false)):
				dist[t] = 0
				queue.append(t)
	# Breadth-first spread from the water tiles, up to 30 steps and radius r.
	var head: int = 0
	while head < queue.size():
		var t2: Vector2i = queue[head]
		head += 1
		if int(dist[t2]) >= 30:
			continue
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t2 + o
			if not dist.has(n) and absi(n.x - c.x) <= r and absi(n.y - c.y) <= r:
				dist[n] = int(dist[t2]) + 1
				queue.append(n)
	return dist


## A ditch from the nearest river to the fields, dug from the water end so it fills as it goes.
func _grow_ditch(v: Dictionary, g: Dictionary, s: Dictionary, wm: Node) -> void:
	# A ditch needs fields to serve.
	var fields: Array = g["fields"]
	if fields.is_empty():
		return
	# First call: find the nearest water to the middle field, then a path from the water to the closest field.
	if not g.has("ditch_path"):
		var fc: Vector2i = fields[fields.size() / 2]
		var reach: int = int(s["ditch_reach"])
		var water := Vector2i(999999, 0)
		var best_d: float = INF
		for dy in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var t := fc + Vector2i(dx, dy)
				if wm.natural_code(t.x, t.y) in [6, 11, 12, 13] and Vector2(dx, dy).length() < best_d:
					best_d = Vector2(dx, dy).length()
					water = t
		if water.x == 999999:
			g["no_water"] = true
			g["ditch_done"] = true
			return
		var near: Vector2i = fields[0]
		for ft in fields:
			if Vector2((ft as Vector2i) - water).length() < Vector2(near - water).length():
				near = ft
		# -> village_growth.gd: l_path gives an L-shaped tile path; dug from the water end so the ditch fills as it goes.
		var path: Array[Vector2i] = VillageGrowth.l_path(near, water)
		path.remove_at(0)
		path.reverse()
		g["ditch_path"] = path
		g["ditch_cursor"] = 0
	# Dig a few ditch tiles per step; felled trees give wood.
	var dpath: Array = g["ditch_path"]
	var dug: int = 0
	while dug < int(s["ditch_per_step"]) and int(g["ditch_cursor"]) < dpath.size():
		var t2: Vector2i = dpath[int(g["ditch_cursor"])]
		g["ditch_cursor"] = int(g["ditch_cursor"]) + 1
		if not wm.edit_at_tile(t2.x, t2.y).is_empty():
			continue
		_add_stock(g["stock"], wm.clear_tile(t2.x, t2.y))
		if bool(wm.work_ground(_tile_center(t2), "ditch", int(v["era"]), false, false)["ok"]):
			dug += 1
	if int(g["ditch_cursor"]) >= dpath.size():
		g["ditch_done"] = true


## A road out of the village toward its nearest neighbour (or the player's home), trees on
## the way felled for their wood; it stops at water.
func _grow_road(v: Dictionary, g: Dictionary, s: Dictionary, wm: Node) -> void:
	var center: Vector2 = v["center_pos"]
	var ct: Vector2i = _tile_of(center)
	# First call: head toward the nearest other village (or the start position) along the longer axis.
	if not g.has("road_path"):
		var target: Vector2 = GameManager.spawn_pos
		var best: float = INF
		for o_id in villages:
			var oc: Vector2 = villages[o_id]["center_pos"]
			if o_id != v["village_id"] and oc.distance_to(center) < best:
				best = oc.distance_to(center)
				target = oc
		var d: Vector2 = target - center
		var dir := Vector2i(signi(int(d.x)), 0) if absf(d.x) >= absf(d.y) else Vector2i(0, signi(int(d.y)))
		if dir == Vector2i.ZERO:
			dir = Vector2i(1, 0)
		var path: Array[Vector2i] = []
		for i in int(s["road_len"]):
			path.append(ct + dir * (7 + i))
		g["road_path"] = path
		g["road_cursor"] = 0
	# Lay a few road tiles per step; the road stops at water and trees on its way are felled for wood.
	var rpath: Array = g["road_path"]
	var laid: int = 0
	while laid < int(s["road_per_step"]) and int(g["road_cursor"]) < rpath.size():
		var t: Vector2i = rpath[int(g["road_cursor"])]
		g["road_cursor"] = int(g["road_cursor"]) + 1
		if wm.natural_code(t.x, t.y) in TerrainEdits.WATER_CODES:
			g["road_cursor"] = rpath.size()
			break
		if not wm.edit_at_tile(t.x, t.y).is_empty():
			continue
		for cy in range(-1, 2):
			_add_stock(g["stock"], wm.clear_tile(t.x, t.y + cy))
		if bool(wm.work_ground(_tile_center(t), "road", int(v["era"]), false, false)["ok"]):
			laid += 1
	if int(g["road_cursor"]) >= rpath.size():
		g["road_done"] = true


## A fenced pen on open ground beside the village, and animals kept in it.
func _grow_pen(v: Dictionary, g: Dictionary, s: Dictionary, wm: Node) -> void:
	var ct: Vector2i = _tile_of(v["center_pos"])
	# Try each side of the village for a free pen site (no building, workable ground, nothing already worked).
	var size := Vector2i(int(s["pen_size"][0]), int(s["pen_size"][1]))
	var ring: int = int(s["pen_ring"])
	# on a street grid the pen stands just outside the blocks the grid keeps
	var keep_out := Rect2i()
	if bool(g.get("grid_on", false)):
		keep_out = VillageGrowth.reserve_rect(VillageGrowth.grid(ct, s), s)
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var origin: Vector2i = ct + d * ring - size / 2
		if keep_out.has_area():
			var reach: int = (keep_out.size.x if d.x != 0 else keep_out.size.y) / 2 + 3
			origin = ct + d * (reach + (size.x if d.x != 0 else size.y) / 2) - size / 2
		var ok: bool = true
		var pen_rect := Rect2(Vector2(origin) * TILE_PX, Vector2(size) * TILE_PX).grow(16)
		for fp in wm.building_footprints(pen_rect.get_center(), 200.0):
			if fp.intersects(pen_rect):
				ok = false
		for y in size.y:
			for x in size.x:
				var t := origin + Vector2i(x, y)
				if not wm.natural_code(t.x, t.y) in TerrainEdits.WORKABLE_CODES or not wm.edit_at_tile(t.x, t.y).is_empty():
					ok = false
		if not ok:
			continue
		var stock: Dictionary = g["stock"]
		# Clear the pen ground, then fence it: each fence tile costs 2 wood from the stock.
		# the pen ground and a margin round it are cleared of trees and rocks
		for y in range(-2, size.y + 2):
			for x in range(-2, size.x + 2):
				_add_stock(stock, wm.clear_tile(origin.x + x, origin.y + y))
		for t in VillageGrowth.pen_tiles(origin, s):
			if bool(wm.work_ground(_tile_center(t), "fence", int(v["era"]), false, false)["ok"]):
				stock["wood"] = int(stock.get("wood", 0)) - 2
		# Remember the pen and spawn its animals now.
		g["pen_origin"] = origin
		g["pen_done"] = true
		var parent: Node = get_tree().current_scene
		if parent != null:
			_spawn_pen_animals(v, g, parent)
		return


## Spawns the penned animals (pigs and chickens, Fauna.gd) of village [param v] inside its pen, bound to it by the meta pen_center / pen_radius.
func _spawn_pen_animals(v: Dictionary, g: Dictionary, parent_node: Node) -> void:
	var s: Dictionary = VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))
	var size := Vector2(float(s["pen_size"][0]), float(s["pen_size"][1])) * TILE_PX
	var c: Vector2 = Vector2(g["pen_origin"] as Vector2i) * TILE_PX + size * 0.5
	# Fauna.gd is built in code; the pen_center/pen_radius meta keeps each animal inside the pen.
	var fauna_script := load("res://scenes/world/Fauna.gd") as GDScript
	var kinds: Array[String] = ["boar", "chicken", "boar", "chicken"]
	for i in int(s["pen_animals"]):
		var a := CharacterBody2D.new()
		a.set_script(fauna_script)
		a.species_id = kinds[i % kinds.size()]
		a.set_meta("spawn_rolled", true)
		a.set_meta("pen_center", c)
		a.set_meta("pen_radius", minf(size.x, size.y) * 0.5 - 10.0)
		a.global_position = c + Vector2(float(i - 1) * 12.0, float(i % 2) * 6.0)
		a.add_to_group("village_entity_" + str(v["village_id"]))
		parent_node.add_child(a)


## The ground [param id] covers, around its anchor (its front middle): a planned building's
## footprint and the stair in front of it, else a cottage-sized box.
func footprint(id: String) -> Rect2:
	if CityArt.FOOT.has(id):
		return CityArt.FOOT[id]
	# -> PixelArtFactory.gd: building plan with its foot rectangles and the stair in front.
	var plan: Dictionary = PixelArtFactory.get_building_plan(id)
	if plan.is_empty():
		return Rect2(-56, -96, 112, 104) if id != "campfire" else Rect2(-30, -30, 60, 40)
	var r: Rect2 = plan["foot"][0]
	for f in plan["foot"]:
		r = r.merge(f)
	if plan.has("stair"):
		r = r.merge(Rect2(-float(plan["stair"]["half_w"]), r.end.y, float(plan["stair"]["half_w"]) * 2.0, float(plan["stair"]["run"])))
	return r



## Villages whose grid roads are being laid a stretch per frame: village id -> true.
var _road_jobs: Dictionary = {}

## Lays ROAD_TILES_PER_FRAME queued grid tiles of one village waiting in [member _road_jobs]
## and redraws the ground they changed.
func _lay_pending_roads() -> void:
	if _road_jobs.is_empty():
		return
	var v_id: String = str(_road_jobs.keys()[0])
	var wm: Node = get_tree().get_first_node_in_group("world_manager")
	if not villages.has(v_id) or not is_instance_valid(wm):
		_road_jobs.erase(v_id)
		return
	var v: Dictionary = villages[v_id]
	var g: Dictionary = wm.village_store(v["center_pos"])
	var s: Dictionary = VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))
	if not g.has("grid_road") or _grid_roads_done(g):
		_road_jobs.erase(v_id)
		return
	_grow_grid_roads(v, g, s, wm, ROAD_TILES_PER_FRAME)
	wm.flush_ground_refresh()


## Spawns building [param id] the village just raised at [param pos]: Building.gd on a
## StaticBody2D, tagged with its village.
func _spawn_grown_building(v: Dictionary, id: String, pos: Vector2) -> void:
	var parent: Node = get_tree().current_scene
	var building_script := load("res://scenes/world/Building.gd") as GDScript
	if parent == null or building_script == null:
		return
	var b := StaticBody2D.new()
	b.set_script(building_script)
	b.building_id = id
	b.global_position = pos
	b.add_to_group("village_entity_" + str(v["village_id"]))
	b.set_meta("owner_village_id", str(v["village_id"]))
	parent.add_child(b)


# ---- Street grid (VillageGrowth.grid): blocks, roads 5 tiles wide, houses on lots ----
## True when village [param v] of [param era] is laid out as a street grid: from rules
## "grid_era", and never a village the player leads (the player lays out their own).
func _grid_mode(v: Dictionary, era: int, s: Dictionary) -> bool:
	return VillageGrowth.is_grid(era, s) and not _player_leads(v)


## The plaza of a grid village: the fire (and the smithy from the bronze age), or in a town
## the buildings of its town layout that stand inside the plaza block (the statue).
## [{"id", "offset"}] round the centre.
func _grid_plaza_layout(v: Dictionary, era: int, s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not VillageGrowth.is_town(era, s):
		out.append({"id": "campfire", "offset": Vector2.ZERO})
		out.append({"id": "bronze_workshop", "offset": Vector2(170.0, 96.0)})
		return out
	var plaza: Rect2 = _grid_plaza_px(v, s)
	for item in VillageGrowth.town_layout(era, s):
		var fp: Rect2 = footprint(str(item["id"]))
		if plaza.encloses(Rect2((v["center_pos"] as Vector2) + (item["offset"] as Vector2) + fp.position, fp.size)):
			out.append(item)
	return out


## The plaza block of village [param v] in world px.
func _grid_plaza_px(v: Dictionary, s: Dictionary) -> Rect2:
	var r: Rect2i = VillageGrowth.block_rect(VillageGrowth.grid(_tile_of(v["center_pos"]), s), Vector2i.ZERO)
	return Rect2(Vector2(r.position) * TILE_PX, Vector2(r.size) * TILE_PX)


## First time a village works as a street grid: its plaza gets the roads round it, and the
## fields are planned anew beyond the blocks (the old ones inside are built over in time).
func _grid_start(v: Dictionary, g: Dictionary, s: Dictionary) -> void:
	if bool(g.get("grid_on", false)):
		return
	g["grid_on"] = true
	g["grid_open"] = []
	g["grid_next"] = 0
	g["grid_road"] = []
	g["grid_verge"] = []
	g["grid_road_i"] = 0
	g["grid_verge_i"] = 0
	_grid_queue_roads(g, VillageGrowth.grid(_tile_of(v["center_pos"]), s), Vector2i.ZERO)
	g.erase("field_plan")
	g["fields_full"] = false
	g["road_done"] = false
	g["grid_ver"] = GRID_VERSION


## Queues the road and verge tiles that serve block [param b] of grid [param gr].
func _grid_queue_roads(g: Dictionary, gr: Dictionary, b: Vector2i) -> void:
	var r: Dictionary = VillageGrowth.block_roads(gr, b, b.y <= 0)
	(g["grid_road"] as Array).append_array(r["road"])
	(g["grid_verge"] as Array).append_array(r["verge"])


## True when every queued road and verge tile of the grid has been laid.
func _grid_roads_done(g: Dictionary) -> bool:
	return int(g.get("grid_road_i", 0)) >= (g.get("grid_road", []) as Array).size() \
			and int(g.get("grid_verge_i", 0)) >= (g.get("grid_verge", []) as Array).size()


## Version of the grid's road layout; older saved grids have their roads queued again (2:
## full crossroads and river bridges).
const GRID_VERSION: int = 2

## Terrain codes a village road bridges (deep and shallow river); the sea and lakes are not.
const BRIDGE_CODES: Array[int] = [6, 13]

## Lays up to [param budget] queued grid tiles: road tiles are paved ("road"), verge tiles
## only cleared. Trees on them are felled for the village's wood; one of the village's own
## fields in the way is given up (the town grows over its farmland); a road tile on a river
## becomes a plank bridge (WorldEnvironment.build_bridge); other water, and ground the
## player has worked, are left as they are.
func _grow_grid_roads(v: Dictionary, g: Dictionary, s: Dictionary, wm: Node, budget: int) -> void:
	var era: int = int(v["era"])
	# take this step's tiles off the queues, roads before verges
	var road: Array[Vector2i] = []
	var verge: Array[Vector2i] = []
	while road.size() + verge.size() < budget and not _grid_roads_done(g):
		if int(g["grid_road_i"]) < (g["grid_road"] as Array).size():
			road.append(g["grid_road"][int(g["grid_road_i"])])
			g["grid_road_i"] = int(g["grid_road_i"]) + 1
		else:
			verge.append(g["grid_verge"][int(g["grid_verge_i"])])
			g["grid_verge_i"] = int(g["grid_verge_i"]) + 1
	var dry: Array[Vector2i] = []
	for t in road + verge:
		if not wm.natural_code(t.x, t.y) in TerrainEdits.WATER_CODES:
			_grid_take_field(g, t, wm)
			dry.append(t)
	_add_stock(g["stock"], _clear_tiles(wm, dry))
	var gr: Dictionary = VillageGrowth.grid(_tile_of(v["center_pos"]), s)
	var bridge: Array[Vector2i] = []
	var axes: Array[int] = []
	var c: Dictionary = CityPlan.current()
	var walks: bool = era >= int(c["sidewalk_era"]) and CityPlan.is_city(era, c)
	var tags: Array = []
	for t in road:
		var code: int = wm.natural_code(t.x, t.y)
		var have: Dictionary = wm.edit_at_tile(t.x, t.y)
		if not have.is_empty():
			# a road of an older era: tagged with its lane for the markings of the city
			if walks and str(have.get("k", "")) == "road" and not have.has("ln"):
				var e: Dictionary = have.duplicate()
				_lane_tag(gr, t, e)
				tags.append([t, e])
			continue
		if not code in TerrainEdits.WATER_CODES:
			wm.work_ground(_tile_center(t), "road", era, false, false)
			if walks:
				var e2: Dictionary = wm.edit_at_tile(t.x, t.y).duplicate()
				_lane_tag(gr, t, e2)
				tags.append([t, e2])
		elif code in BRIDGE_CODES:
			# a road reaching a river goes on over it on a plank bridge
			bridge.append(t)
			axes.append(VillageGrowth.lane_axis(gr, t))
	if not bridge.is_empty() and wm.has_method("build_bridge"):
		wm.build_bridge(bridge, axes)
	if walks:
		# the verges of a city's roads are paved as sidewalks (not over other ground work)
		for t in verge:
			if wm.edit_at_tile(t.x, t.y).is_empty() and not wm.natural_code(t.x, t.y) in TerrainEdits.WATER_CODES:
				tags.append([t, {"k": "sidewalk", "d": GameManager.game_day()}])
	if not tags.is_empty():
		wm.lay_edits(tags)
	g["road_done"] = _grid_roads_done(g)
	if bool(g["road_done"]):
		# all laid: the queues are emptied so the save does not carry thousands of done tiles
		g["grid_road"] = []
		g["grid_verge"] = []
		g["grid_road_i"] = 0
		g["grid_verge_i"] = 0


## Tags road edit [param e] on tile [param t] of grid [param gr] with the road through it:
## "ax" (bit 1 north-south, bit 2 east-west, 3 a crossroads) and "ln", its lane across the
## road (0 the west or north one), so a city paints its centre line and zebra crossings.
func _lane_tag(gr: Dictionary, t: Vector2i, e: Dictionary) -> void:
	var ax: int = VillageGrowth.lane_axis(gr, t)
	var rw: int = int(gr["rw"])
	var edge: int = (rw - int(gr["lanes"])) / 2
	var o: Vector2i = gr["o"]
	e["ax"] = ax
	if ax == 1:
		e["ln"] = posmod(t.x - o.x, int(gr["px"])) - edge
	elif ax == 2:
		e["ln"] = posmod(t.y - o.y, int(gr["py"])) - edge
	else:
		e["ln"] = -1


## Clears the trees, rocks and bushes on [param tiles] in one pass where the world manager
## can (clear_tiles), tile by tile where it cannot; returns what they gave.
func _clear_tiles(wm: Node, tiles: Array[Vector2i]) -> Dictionary:
	if wm.has_method("clear_tiles"):
		return wm.clear_tiles(tiles)
	var got: Dictionary = {}
	for t in tiles:
		var one: Dictionary = wm.clear_tile(t.x, t.y)
		for k in one:
			got[k] = int(got.get(k, 0)) + int(one[k])
	return got


## Clears every tree, rock and bush inside block [param b] and its roads: the village has
## taken that ground for its houses and gardens. Trees stand "grid_clear_south" tiles back
## from the road in front of it too, since a tall crown south of the road would hide the
## houses' fronts. The wood and stone go to the village's stock.
func _grid_clear_block(g: Dictionary, gr: Dictionary, b: Vector2i, wm: Node) -> void:
	var s: Dictionary = VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))
	var rw: int = int(gr["rw"])
	var r0: Rect2i = VillageGrowth.block_rect(gr, b)
	var r := Rect2i(r0.position - Vector2i(rw, 0), r0.size + Vector2i(rw * 2, rw + int(s["grid_clear_south"])))
	var tiles: Array[Vector2i] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			tiles.append(Vector2i(x, y))
	_add_stock(g["stock"], _clear_tiles(wm, tiles))


## When tile [param t] is one of the village's own fields, the field is given up so the grid
## can build there.
func _grid_take_field(g: Dictionary, t: Vector2i, wm: Node) -> void:
	var fields: Array = g.get("fields", [])
	var i: int = fields.find(t)
	if i < 0 or not wm.has_method("unwork_tile"):
		return
	wm.unwork_tile(t.x, t.y, false)
	fields.remove_at(i)


## The world px anchor of the first free lot where building [param id] fits: the open
## blocks first, then the next blocks out (their roads queued as they open). Vector2.INF
## when every block out to "grid_rings" is full.
func _grid_place(v: Dictionary, g: Dictionary, id: String, s: Dictionary, wm: Node) -> Vector2:
	var center: Vector2 = v["center_pos"]
	var gr: Dictionary = VillageGrowth.grid(_tile_of(center), s)
	var fp: Rect2 = footprint(id)
	var w_tiles: int = int(ceil(fp.size.x / TILE_PX))
	# ground already taken: every building standing or saved near, and the village's own
	var taken: Array[Rect2] = _grid_taken(v, g, s, wm)
	var plaza: Rect2 = _grid_plaza_px(v, s)
	var order: Array[Vector2i] = VillageGrowth.block_order(gr, s)
	var tries: Array = (g["grid_open"] as Array).duplicate()
	while true:
		for blk in tries:
			var at: Vector2 = _grid_fit(g, gr, blk, fp, w_tiles, taken, plaza, s, wm)
			if at != Vector2.INF:
				return at
		# all open blocks are full: open the next one out (at most one per call)
		if int(g["grid_next"]) >= order.size():
			return Vector2.INF
		var nb: Vector2i = order[int(g["grid_next"])]
		g["grid_next"] = int(g["grid_next"]) + 1
		(g["grid_open"] as Array).append(nb)
		_grid_queue_roads(g, gr, nb)
		_grid_clear_block(g, gr, nb, wm)
		tries = [nb]
	return Vector2.INF


## The anchor of the westmost lot of block [param blk] where a building of footprint
## [param fp] stands clear of [param taken] (with a lot gap), on workable ground that is
## free or one of the village's own fields; Vector2.INF when it does not fit.
func _grid_fit(g: Dictionary, gr: Dictionary, blk: Vector2i, fp: Rect2, w_tiles: int, taken: Array[Rect2], plaza: Rect2, s: Dictionary, wm: Node) -> Vector2:
	var gap_px: float = float(s["grid_lot_gap"]) * TILE_PX - 2.0
	var fields: Array = g.get("fields", [])
	for col in VillageGrowth.lot_columns(gr, blk, w_tiles, s):
		var at: Vector2 = VillageGrowth.lot_anchor(gr, blk, col, fp, TILE_PX)
		if at == Vector2.INF:
			return at
		var rect := Rect2(at + fp.position, fp.size)
		var clear: bool = not rect.intersects(plaza)
		for q in taken:
			if clear and q.grow(gap_px).intersects(rect):
				clear = false
		if not clear:
			continue
		var a0: Vector2i = _tile_of(rect.position)
		var a1: Vector2i = _tile_of(rect.end - Vector2.ONE)
		for ty in range(a0.y, a1.y + 1):
			for tx in range(a0.x, a1.x + 1):
				if not clear:
					break
				if not wm.natural_code(tx, ty) in TerrainEdits.WORKABLE_CODES:
					clear = false
				elif not wm.edit_at_tile(tx, ty).is_empty() and not fields.has(Vector2i(tx, ty)):
					clear = false
		if clear:
			return at
	return Vector2.INF


## Readies the lot of building [param id] at [param at]: the village's fields on it given up,
## its trees felled for wood; then records the building in the village's store.
func _grid_raise(v: Dictionary, g: Dictionary, id: String, at: Vector2, s: Dictionary, wm: Node) -> void:
	var fp: Rect2 = footprint(id)
	var a0: Vector2i = _tile_of(at + fp.position)
	var a1: Vector2i = _tile_of(at + fp.end - Vector2.ONE)
	var tiles: Array[Vector2i] = []
	for ty in range(a0.y, a1.y + 1):
		for tx in range(a0.x, a1.x + 1):
			_grid_take_field(g, Vector2i(tx, ty), wm)
			tiles.append(Vector2i(tx, ty))
	_add_stock(g["stock"], _clear_tiles(wm, tiles))
	(g["built"] as Array).append({"id": id, "pos": at})


## A grid village as it stands when first seen at its era: its plaza roads laid, and at
## least "grid_seed_houses" houses of its era and the halls of its town layout on lots
## (free: they stood before the player came). Run on every spawn; adds only what is missing.
func _grid_seed(v: Dictionary, g: Dictionary, s: Dictionary, wm: Node, era: int) -> void:
	if not g.has("stock"):
		_init_store(v, g, s)
	_grid_start(v, g, s)
	if int(g.get("grid_ver", 1)) < GRID_VERSION:
		# a grid laid before crossroads and bridges: its roads are queued again, so the
		# missing crossings and bridges are laid (tiles already paved are skipped)
		g["grid_ver"] = GRID_VERSION
		var gr0: Dictionary = VillageGrowth.grid(_tile_of(v["center_pos"]), s)
		for b in [Vector2i.ZERO] + (g.get("grid_open", []) as Array):
			_grid_queue_roads(g, gr0, b)
	if not bool(g.get("grid_plaza_clear", false)):
		_grid_clear_block(g, VillageGrowth.grid(_tile_of(v["center_pos"]), s), Vector2i.ZERO, wm)
		g["grid_plaza_clear"] = true
	var want: Array[String] = []
	var house: String = VillageGrowth.house_for(era, s)
	for i in maxi(0, int(s["grid_seed_houses"]) - _built_count(g, "house")):
		want.append(house)
	if VillageGrowth.is_town(era, s):
		var have: Dictionary = {}
		for b in g.get("built", []):
			have[str(b["id"])] = int(have.get(str(b["id"]), 0)) + 1
		var plaza_ids: Array = _grid_plaza_layout(v, era, s).map(func(p: Dictionary) -> String: return str(p["id"]))
		for item in VillageGrowth.town_layout(era, s):
			var id: String = str(item["id"])
			if id in plaza_ids:
				continue
			if int(have.get(id, 0)) > 0:
				have[id] = int(have[id]) - 1
			else:
				want.append(id)
	for id in want:
		var at: Vector2 = _grid_place(v, g, id, s, wm)
		if at == Vector2.INF:
			break
		_grid_raise(v, g, id, at, s, wm)
	# a city has its districts' buildings already when the player first sees it
	var c: Dictionary = CityPlan.current()
	if CityPlan.is_city(era, c):
		_city_streets(v, g, s, c, wm)
		var n_city: int = 0
		for b in g.get("built", []):
			if str(b["id"]) in CityPlan.DISTRICT_IDS:
				n_city += 1
		for i in maxi(0, int(c["seed_buildings"]) - n_city):
			if (g["built"] as Array).size() >= int(c["max_buildings"]):
				break
			var pick: Dictionary = _city_place(v, g, s, c, wm, house)
			if pick.is_empty():
				break
			_grid_raise(v, g, str(pick["id"]), pick["at"], s, wm)
	# the roads of the blocks it stands on are there when the player first comes: laid over
	# the next frames (_lay_pending_roads) so the era change does not freeze the game
	if not _grid_roads_done(g):
		_road_jobs[str(v["village_id"])] = true


## A house or granary on a free spot around the plaza, paid from the village's stores:
## clear of every standing building, the plaza, and the village's fields, ditch, road and
## pen, on open ground. Trees on the spot are felled for its wood.
func _grow_building(v: Dictionary, g: Dictionary, id: String, cost: Dictionary, s: Dictionary) -> void:
	var center: Vector2 = v["center_pos"]
	var wmg: Node = get_tree().get_first_node_in_group("world_manager")
	if bool(g.get("grid_on", false)) and is_instance_valid(wmg):
		# on a street grid: the next free lot along the roads, opening a new block when all are full
		var at: Vector2 = _grid_place(v, g, id, s, wmg)
		if at == Vector2.INF:
			g["no_room_until"] = int(g.get("last", 0)) + 90
			return
		_grid_raise(v, g, id, at, s, wmg)
		VillageGrowth.pay(g["stock"], cost)
		_spawn_grown_building(v, id, at)
		return
	var ring: Array = s["house_ring"]
	# World manager (WorldEnvironment.gd): footprints of every standing building.
	var wm0: Node = get_tree().get_first_node_in_group("world_manager")
	# the plaza, and every building around: the village's own and anything the player built
	# Ground already taken: the plaza, every building near, and tiles the village works (fields, ditch, road, pen).
	var taken: Array[Rect2] = [Rect2(center + Vector2(-70, -50), Vector2(140, 110))]
	if is_instance_valid(wm0):
		taken.append_array(wm0.building_footprints(center, 420.0))
	var worked: Array[Vector2] = []
	for key in ["fields", "ditch_path", "road_path"]:
		for t in g.get(key, []):
			worked.append(_tile_center(t))
	if g.has("pen_origin"):
		var ps := Vector2(float(s["pen_size"][0]), float(s["pen_size"][1])) * TILE_PX
		var po: Vector2 = Vector2(g["pen_origin"] as Vector2i) * TILE_PX
		for y in range(0, int(ps.y) + 1, 16):
			for x in range(0, int(ps.x) + 1, 16):
				worked.append(po + Vector2(x, y))
	var wm: Node = get_tree().get_first_node_in_group("world_manager")
	# Footprint of the new building with a 14 px margin.
	var mine: Rect2 = footprint(id).grow(14)
	# Candidate spots round the plaza, scored so the sides come first and behind the houses last.
	# spots round the plaza, the sides first and behind the houses last, nearest first
	var spots: Array[Vector2] = []
	for k in 96:
		var a: float = float(k % 16) * TAU / 16.0 + float(k / 16) * 0.11
		var r: float = (float(ring[0]) + float(k / 16) * 2.0) * TILE_PX
		spots.append(Vector2(cos(a) * r, sin(a) * r * 0.8))
	spots.sort_custom(func(p: Vector2, q: Vector2) -> bool:
		return (p.length() + maxf(-p.y, 0.0) * 0.8) < (q.length() + maxf(-q.y, 0.0) * 0.8))
	# First spot that is clear of buildings and workable ground wins: clear it, pay from the stock and place the building.
	for spot in spots:
		var pos: Vector2 = center + spot
		var rect := Rect2(pos + mine.position, mine.size)
		var free: bool = true
		for q in taken:
			if q.intersects(rect):
				free = false
				break
		if free:
			for q in worked:
				if rect.has_point(q):
					free = false
					break
		if free and is_instance_valid(wm):
			var a0: Vector2i = _tile_of(rect.position)
			var a1: Vector2i = _tile_of(rect.end)
			for ty in range(a0.y, a1.y + 1):
				for tx in range(a0.x, a1.x + 1):
					if not wm.natural_code(tx, ty) in TerrainEdits.WORKABLE_CODES or not wm.edit_at_tile(tx, ty).is_empty():
						free = false
		if not free:
			continue
		if is_instance_valid(wm):
			var b0: Vector2i = _tile_of(rect.position)
			var b1: Vector2i = _tile_of(rect.end)
			for ty in range(b0.y, b1.y + 1):
				for tx in range(b0.x, b1.x + 1):
					_add_stock(g["stock"], wm.clear_tile(tx, ty))
		# -> village_growth.gd: takes the building cost out of the village stock.
		VillageGrowth.pay(g["stock"], cost)
		# Record it so it is rebuilt when the village is spawned again (see _spawn_village_buildings_for_era).
		(g["built"] as Array).append({"id": id, "pos": pos})
		_spawn_grown_building(v, id, pos)
		return
	# No spot left: look again in a while.
	# no spot left: look again in a while
	g["no_room_until"] = int(g.get("last", 0)) + 90
