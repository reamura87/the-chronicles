extends Node2D

## The world manager: owns the endless, wrapping (torus) map. It loads and unloads 16x16-tile
## chunks around the player, classifies every tile (water, cliff, land...), builds the ground
## TileMaps, colliders, resources, buildings and fauna of each chunk, keeps the saved per-chunk
## data, and applies "ground work" edits (ditches, fields, heaps, roads).
##
## World model: tile coordinates run -16000..15999 on X and Y; crossing an edge appears on the
## opposite side. Y is latitude (Y=0 equator, |Y| near 16000 = poles). Continent, biome and
## elevation layout come from WorldGen (macro + fractal coasts); only ground detail is made here.
## The player is never teleported at the seam: chunk nodes are keyed by their "unwrapped"
## coordinate (smooth walking), while saved data uses canonical (wrapped) coordinates.
##
## Runs as: node "WorldEnvironment" in scenes/world/World.tscn (script scenes/world/WorldEnvironment.gd),
##          member of group "world_manager"; a second copy frees itself.
## Uses: GameManager (seed, spawn, saved chunks, era, game day, stock), WorldGen (terrain, biomes, wrapping),
##       WorldPopulation (initial people), BiomeArt / PixelArtFactory (atlas, sprites), EnvironmentFX (wind, grass,
##       cliff overlay), TerrainEdits / TerrainEditArt (ground work rules and art), Fertility (soil values),
##       Rulesets (rules.json), VillageDiplomacyManager (village list, footprints), UniqueResources (ore data),
##       ResourceNode.tscn / Building.gd / Fauna.gd / VillagerNPC.gd (spawned into chunks).
## Used by: LoadingScreen.gd (initial chunks), GameManager.gd (save/load, register_building), Chief.gd (work_ground,
##       water checks), hud.gd (is_footprint_buildable, register_building), ResourceNode.gd (record_resource_harvested),
##       VillageDiplomacyManager.gd and village_growth.gd (village sites, clearing, fields), AudioManager.gd (water_cells),
##       CultureMap.gd (get_biome_at).
## Add here: terrain classification, per-chunk generation (resources, decor, fauna per biome), chunk streaming,
##       saved chunk data, ground-work edits and anything that must be tied to a world tile.
## Not here: continents, elevation and biome maps -> WorldGen; ground tile art -> BiomeArt; grass, cliff shading, wind
##       -> EnvironmentFX; edit rules and costs -> TerrainEdits; village life and growth -> VillageDiplomacyManager / VillageGrowth.


## Tiles per chunk side.
const CHUNK_SIZE: int = 16       # 16x16 tile per chunk (256x256 px)
## Pixels per tile.
const TILE_PX: int = 16
## Chunks loaded around the player on each side (3 -> 7x7 chunks, covers the whole screen).
const LOAD_RADIUS: int = 3       # 7x7 chunks
## Chunks farther than this from the player (per axis) are unloaded.
const UNLOAD_RADIUS: int = 4
## Radius (px) around the home village where no wild resources or fauna spawn (the player's start).
const HOME_VILLAGE_CLEAR_RADIUS: float = 320.0         # clearing at the home village (player start)
## Radius (px) around each neighbour village where no wild resources or fauna spawn.
const NEIGHBOR_VILLAGE_CLEAR_RADIUS: float = 280.0     # clearing at each neighbour village
## A village region is this many chunks wide (2000 chunks / 25 = 80 regions per axis); each holds at most one neighbour village.
const VILLAGE_REGION_CHUNKS: int = 25                  # 2000 chunks / 25 = 80 regions per axis
## Chunks kept free at the edge of a region when placing its village (so villages do not sit on a region seam).
const VILLAGE_REGION_MARGIN: int = 6
## Minimum distance (px) of a neighbour village from the home village (300 m).
const MIN_DISTANCE_FROM_HOME_PX: float = 4800.0        # at least 300 m from the home village

## World width/height in tiles.
const WORLD_TILES: int = 32000
## Half the world in tiles; added to tile coordinates to get 0..WORLD_TILES indexes.
const WORLD_HALF: int = 16000
## Width of the elevation grid computed per chunk: tile x from -1 to 16 (one tile border).
const EX_W: int = 18             # elevation grid: x -1..16
## Height of the elevation grid computed per chunk: tile y from -5 to 17 (extra rows above, for cliff faces).
const EX_H: int = 23             # elevation grid: y -5..17
## Elevation a heaped-earth tile is raised to: just above the 0.44 cliff line.
const MOUND_ELEV: float = 0.47   # heaped earth: just above the 0.44 cliff line
## Wave number of the ford (shallow river) noise along X.
const FORD_KX: float = TAU * 331.0 / 32000.0   # periodic exactly over the world width, so it wraps
## Wave number of the ford (shallow river) noise along Y.
const FORD_KY: float = TAU * 277.0 / 32000.0

# Ground ids. A higher number draws over a lower one (the number is the draw priority).
## No ground (open sea / unset).
const G_NONE: int = 0
## Sand of beaches.
const G_BEACH: int = 1
## Desert sand.
const G_DESERT: int = 2
## Badlands clay.
const G_BADLANDS: int = 3
## Grass meadow (the default land).
const G_MEADOW: int = 4
## Bare rock (mountains, dry upland).
const G_ROCK: int = 5
## Snow (poles, high mountains).
const G_SNOW: int = 6
## Tundra moss.
const G_TUNDRA: int = 7
## Taiga floor.
const G_TAIGA: int = 8
## Temperate forest floor.
const G_FOREST: int = 9
## Tropical jungle floor.
const G_JUNGLE: int = 10
## Rainforest floor.
const G_RAIN: int = 11
## Atlas row of each ground id in the ground atlas (see BiomeArt.create_atlas).
const GROUND_ROW: Dictionary = { 1: 5, 2: 14, 3: 15, 4: 6, 5: 21, 6: 20, 7: 19, 8: 18, 9: 7, 10: 16, 11: 17 }

## Seed of this world (from GameManager.world_seed); drives all noise and per-chunk RNG.
var world_seed: int = 20260513
## Terrain generator (WorldGen) for [member world_seed]: elevation, biome, coast. Set in _setup_noises.
var gen: WorldGen
## Noise that decides where rivers run.
var noise_river := FastNoiseLite.new()
## Noise that decides where a cliff has a stair ramp.
var noise_ramp := FastNoiseLite.new()
## Noise that decides which river tiles are shallow fords (walkable).
var noise_ford := FastNoiseLite.new()
## Noise that patches the base ground (meadow vs forest floor and similar).
var noise_patch := FastNoiseLite.new()

## Chunks still to generate during the loading screen, nearest to the player first.
var _initial_chunks_pending: Array[Vector2i] = []
## Size of that list when it was built; used for the progress ratio.
var _initial_chunks_total: int = 0

## TileSet of the ground atlas, built by _setup_tileset.
var tile_set: TileSet
## Texels per world pixel of the ground atlas (see _setup_tileset).
var _tile_art: int = 1
## Loaded chunk nodes, keyed by unwrapped chunk coordinate.
var active_chunks: Dictionary = {}   # Vector2i (unwrapped) -> Node2D
## Saved data of every chunk visited or changed, keyed by canonical (wrapped) chunk coordinate: resources, decors, buildings, edits, growth.
var saved_chunks: Dictionary = {}    # Vector2i (canonical) -> Dictionary
## Tiles (unwrapped) of loaded chunks that are water; read by Chief.gd and AudioManager.gd.
var water_cells: Dictionary = {}     # Vector2i -> true
## Cache of terrain code per unwrapped tile (see _classify_tile for the codes); cleared when it grows large.
var _code_cache: Dictionary = {}     # unwrapped tile -> terrain code
## Cache of village center per village region (region key -> {chunk, tile}, or {} when the region has none).
var _village_cache: Dictionary = {}

## Unwrapped chunk the player stood in last frame; a change triggers chunk streaming.
var last_player_chunk := Vector2i(999999, 999999)

## Chunks waiting to be loaded one per frame (outer ring around the player).
var _chunk_load_queue: Array[Vector2i] = []
## Last tile X sent to the HUD text (to update it only when it changes).
var _last_hud_tx: int = 999999
## Last tile Y sent to the HUD text.
var _last_hud_ty: int = 999999
## Status word ("Diam", "Berjalan", "Mengumpulkan") at the last HUD text update.
var _last_hud_status: String = ""


## Sets the node up when the world scene loads: keeps only one world manager, loads the saved
## chunks from GameManager, builds noise, spawn point, people and tileset, makes sure a HUD
## exists, then loads the first chunks (immediately, or queued for the loading screen).
func _ready() -> void:
	# Only one world manager may exist; a duplicate removes itself.
	for existing_wm in get_tree().get_nodes_in_group("world_manager"):
		if is_instance_valid(existing_wm) and not existing_wm.is_queued_for_deletion():
			queue_free()
			return

	add_to_group("world_manager")
	# a new era can change how worked ground looks (roads laid in stone): redraw it
	GameManager.era_upgraded.connect(func() -> void:
		for c in active_chunks.keys():
			_build_edit_layer(active_chunks[c], saved_chunks.get(_canon_chunk(c), {}), c))
	# Y-sorting so tall things (trees, buildings, people) draw in front of / behind each other correctly
	y_sort_enabled = true
	GameManager.is_in_world = true

	# The node that holds the world scene (our parent) also sorts by Y
	var world_root: Node = get_parent() if (get_parent() and get_parent() != get_tree().root) else self
	if world_root is Node2D:
		(world_root as Node2D).y_sort_enabled = true
	# the street life and the lights of a city (CityTraffic.gd)
	world_root.add_child.call_deferred(CityTraffic.new())
	# the student scenario's school day (StudentLife.gd; idle in other scenarios)
	add_child(StudentLife.new())

	# Old hand-placed TileMaps in the scene are removed; chunks draw the ground now
	_disable_legacy_tilemaps(world_root)

	# Seed and saved chunks come from GameManager (new game or loaded save)
	world_seed = GameManager.world_seed
	if GameManager.has_pending_load:
		saved_chunks = GameManager.pending_chunks_data.duplicate(true)
		GameManager.has_pending_load = false
	else:
		saved_chunks = {}

	# World setup order matters: noise first (WorldGen), spawn point, people, tileset
	_setup_noises()
	_ensure_spawn()
	_build_population()
	_setup_tileset()
	_setup_coordinate_hud()

	# Add the HUD if the scene does not already have one
	var has_active_hud: bool = false
	for h in get_tree().get_nodes_in_group("hud"):
		if is_instance_valid(h) and not h.is_queued_for_deletion():
			has_active_hud = true
			break

	if not has_active_hud and not world_root.find_child("HUD", true, false):
		var hud_scene := load("res://scenes/ui/HUD.tscn") as PackedScene
		if hud_scene:
			var hud_inst := hud_scene.instantiate()
			world_root.add_child(hud_inst)

	# First chunks: queue them for the loading screen, or build the ones around the player now
	var start_pos: Vector2 = GameManager.saved_player_pos
	if GameManager.defer_initial_chunks:
		_prepare_initial_chunk_queue(start_pos)
	else:
		_update_chunks_around(start_pos)
		call_deferred("_apply_loaded_player_position")


## Frees every TileMap in the scene tree under [param root] and disables stray cameras: the
## ground is drawn by this script's chunks now, not by tile maps placed in the scene.
func _disable_legacy_tilemaps(root: Node) -> void:
	if not root:
		return
	for child in root.get_children():
		if child == self:
			continue
		if child.is_class("TileMapLayer") or child.is_class("TileMap"):
			child.queue_free()
			continue
		if child is Camera2D and not child.get_parent().is_in_group("player"):
			child.enabled = false
		_disable_legacy_tilemaps(child)


## Puts the player at the saved position and loads chunks there; on a new game (no saved
## position) moves the player to the spawn point if the ground under them is not walkable.
func _apply_loaded_player_position() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not player:
		return
	if GameManager.saved_player_pos != Vector2.ZERO:
		player.global_position = GameManager.saved_player_pos
		_update_chunks_around(player.global_position)
	else:
		_ensure_player_safe_spawn()


## Builds the list of chunks around [param world_pos] for the loading screen, nearest first,
## and stores its size for the progress ratio. Called from _ready when GameManager.defer_initial_chunks is set.
func _prepare_initial_chunk_queue(world_pos: Vector2) -> void:
	var center_cx: int = int(floor(world_pos.x / float(CHUNK_SIZE * TILE_PX)))
	var center_cy: int = int(floor(world_pos.y / float(CHUNK_SIZE * TILE_PX)))
	_initial_chunks_pending.clear()

	for dy in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			_initial_chunks_pending.append(Vector2i(center_cx + dx, center_cy + dy))

	_initial_chunks_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = absi(a.x - center_cx) + absi(a.y - center_cy)
		var db: int = absi(b.x - center_cx) + absi(b.y - center_cy)
		return da < db
	)
	_initial_chunks_total = _initial_chunks_pending.size()


## Generates up to [param batch_size] queued chunks; returns progress 0..1.
## Called by LoadingScreen.gd every frame while the world loads.
func step_initial_chunk_generation(batch_size: int = 2) -> float:
	if _initial_chunks_total <= 0:
		return 1.0
	var count: int = mini(batch_size, _initial_chunks_pending.size())
	for _i in range(count):
		var c_coord: Vector2i = _initial_chunks_pending.pop_front()
		if not active_chunks.has(c_coord):
			_load_or_generate_chunk(c_coord)
	var done: int = _initial_chunks_total - _initial_chunks_pending.size()
	return clampf(float(done) / float(_initial_chunks_total), 0.0, 1.0)


## Returns Vector2i(chunks done, total chunks) for the loading screen text.
func get_initial_chunk_counts() -> Vector2i:
	var done: int = maxi(0, _initial_chunks_total - _initial_chunks_pending.size())
	return Vector2i(done, maxi(1, _initial_chunks_total))


## Last loading step, called by LoadingScreen.gd: places the player, and rebuilds saved
## villagers (from GameManager.villagers_data) when none exist in the scene yet.
func finalize_initial_world() -> void:
	_apply_loaded_player_position()
	if not GameManager.villagers_data.is_empty() and get_tree().get_nodes_in_group("npc").is_empty():
		var npc_script := load("res://scenes/world/VillagerNPC.gd") as GDScript
		var world_root: Node = get_parent() if (get_parent() and get_parent() != get_tree().root) else get_tree().current_scene
		if npc_script and world_root:
			for v_dict in GameManager.villagers_data:
				var npc := CharacterBody2D.new()
				npc.set_script(npc_script)
				var pos: Vector2 = v_dict.get("pos", Vector2.ZERO)
				npc.position = pos
				world_root.add_child(npc)
				npc.setup_from_profile(v_dict, pos)
			GameManager.villagers_changed.emit()


## If the player starts on water or a cliff tile, moves them to GameManager.spawn_pos.
func _ensure_player_safe_spawn() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not player:
		return
	var tx: int = int(floor(player.global_position.x / float(TILE_PX)))
	var ty: int = int(floor(player.global_position.y / float(TILE_PX)))
	var code: int = _classify_tile(tx, ty)
	# terrain codes that are not walkable: sea, deep river, cliff, waterfall (see _classify_tile)
	if code in [4, 5, 6, 7, 8, 9, 11, 12]:
		player.global_position = GameManager.spawn_pos
		_update_chunks_around(GameManager.spawn_pos)


## Deep copy of every saved chunk, for GameManager.gd when it writes a save file.
func export_chunks_data() -> Dictionary:
	return saved_chunks.duplicate(true)


# ============================== WRAPPED COORDINATES ==============================
## Wraps unwrapped chunk coordinate [param c] to its canonical (saved) form.
func _canon_chunk(c: Vector2i) -> Vector2i:
	return Vector2i(WorldGen.wrap_chunk(c.x), WorldGen.wrap_chunk(c.y))


# ============================== NOISE SETUP ==============================
## Builds a smooth simplex noise: seed [param s], frequency [param freq], [param octaves] layers, fractal [param gain].
func _mk_noise(s: int, freq: float, octaves: int, gain: float = 0.5) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = s
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_gain = gain
	return n


## Rebuilds the ground-detail noises and the WorldGen for the current seed; clears terrain caches.
func _setup_noises() -> void:
	# Elevation, coast, islands and biomes live in WorldGen; only ground-detail noise is made here.
	noise_river = _mk_noise(world_seed + 7331, 0.0028, 2)
	noise_ramp = _mk_noise(world_seed + 9001, 0.045, 1)
	noise_ford = _mk_noise(world_seed + 9101, 0.016, 1)
	noise_patch = _mk_noise(world_seed + 5151, 0.012, 2)
	gen = WorldGen.get_for_seed(world_seed)
	_village_cache.clear()
	_code_cache.clear()


# ============================== RANDOM START POINT ==============================
## On a new game, picks a random start tile (up to 60 tries) whose surroundings are open land,
## and stores it in GameManager.spawn_pos / saved_player_pos. Skips when a spawn already exists.
func _ensure_spawn() -> void:
	if not GameManager.spawn_pending:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# WorldGen.pick_spawn_candidate gives a tile; _spawn_tile_ok checks it is on open land
	var chosen := Vector2i.ZERO
	for _a in range(60):
		var t: Vector2i = gen.pick_spawn_candidate(rng)
		if _spawn_tile_ok(t):
			chosen = t
			break
	GameManager.spawn_pos = Vector2(float(chosen.x * TILE_PX) + 8.0, float(chosen.y * TILE_PX) + 8.0)
	GameManager.saved_player_pos = GameManager.spawn_pos
	GameManager.spawn_pending = false


## Builds everyone who exists from the start (WorldPopulation) for the home village and every
## neighbour village site of the map, once per world; a loaded world builds the same people
## again from its seed. Stored in GameManager.population.
func _build_population() -> void:
	var pop: WorldPopulation = GameManager.population
	if pop != null and pop.world_seed == world_seed:
		return
	# Collect every neighbour village site: one candidate per village region
	var sites: Array[Dictionary] = []
	var regions: int = int(ceil(float(WORLD_TILES / CHUNK_SIZE) / float(VILLAGE_REGION_CHUNKS)))
	var home_region: Vector2i = _region_of_chunk(_home_chunk())
	for ry in regions:
		for rx in regions:
			var rkey := Vector2i(rx, ry)
			if rkey == home_region:
				continue
			if not _village_cache.has(rkey):
				_village_cache[rkey] = _compute_village_center(rkey)
			var info: Dictionary = _village_cache[rkey]
			if info.is_empty():
				continue
			var t: Vector2i = info["tile"]
			sites.append({"region": rkey, "tile": t, "pos": Vector2(float(t.x * TILE_PX), float(t.y * TILE_PX)),
				"biome": _get_biome_name_at(t.x, t.y)})
	# -> WorldPopulation.gd: builds the people from the seed and the list of village sites
	var home_t := Vector2i(int(floor(GameManager.spawn_pos.x / float(TILE_PX))), int(floor(GameManager.spawn_pos.y / float(TILE_PX))))
	var t0: int = Time.get_ticks_msec()
	GameManager.population = WorldPopulation.build(world_seed, sites,
		{"tile": home_t, "pos": GameManager.spawn_pos, "biome": _get_biome_name_at(home_t.x, home_t.y)},
		{"name": GameManager.player_name, "look": GameManager.player_appearance, "age": GameManager.get_chief_age()})
	print("[WorldPopulation] %s in %d ms" % [str(GameManager.population.stats()), Time.get_ticks_msec() - t0])


## The village region (grid cell) that holds chunk [param cc].
func _region_of_chunk(cc: Vector2i) -> Vector2i:
	return Vector2i(int(floor(float(cc.x + 1000) / float(VILLAGE_REGION_CHUNKS))),
		int(floor(float(cc.y + 1000) / float(VILLAGE_REGION_CHUNKS))))


## True when [param t] and four tiles 12 away from it are all open land, forest or high ground
## (not water or cliff): a safe start tile.
func _spawn_tile_ok(t: Vector2i) -> bool:
	var probes: Array[Vector2i] = [Vector2i(0, 0), Vector2i(12, 0), Vector2i(-12, 0), Vector2i(0, 12), Vector2i(0, -12)]
	for p in probes:
		var code: int = _classify_tile(t.x + p.x, t.y + p.y)
		if not (code in [0, 1, 3]):
			return false
	return true


# ============================== TILESET ==============================
## Builds the TileSet from the ground atlas (BiomeArt.create_atlas): creates the tiles that
## exist in the atlas and sets up the water animation frames. Sets [member tile_set] and [member _tile_art].
func _setup_tileset() -> void:
	# The atlas has _tile_art texels per world pixel: tiles are that much bigger in the
	# tile set, and the ground layers are scaled down by it (cells stay TILE_PX in the world).
	var atlas_tex: Texture2D = BiomeArt.create_atlas()
	_tile_art = int(PixelArtFactory.art_scale_of(atlas_tex))
	var t_tex: int = TILE_PX * _tile_art
	tile_set = TileSet.new()
	tile_set.tile_size = Vector2i(t_tex, t_tex)
	var atlas_src := TileSetAtlasSource.new()
	atlas_src.texture = atlas_tex
	atlas_src.texture_region_size = Vector2i(t_tex, t_tex)

	for row in range(14):
		for col in range(20):
			if row == 0 and col in [1, 2, 3]:
				continue
			if row in [2, 3, 4] and col >= 1 and col <= 15:
				continue
			if row in [9, 10, 11] and col >= 1 and col <= 15:
				continue
			if row == 13 and col in [9, 10, 11, 13, 14, 15]:
				continue
			atlas_src.create_tile(Vector2i(col, row))
	# new biome grounds (rows 14..21): shapes for masks 1..15 plus 4 variants
	for row in range(14, 22):
		for col in range(1, 20):
			atlas_src.create_tile(Vector2i(col, row))

	# Animated tiles: sea (0,0) and river rows (masks on row 1 and row 8), waterfall (8,13) and foam (12,13)
	atlas_src.set_tile_animation_columns(Vector2i(0, 0), 4)
	atlas_src.set_tile_animation_frames_count(Vector2i(0, 0), 4)
	atlas_src.set_tile_animation_speed(Vector2i(0, 0), 5.5)

	for mask in range(1, 16):
		atlas_src.set_tile_animation_columns(Vector2i(mask, 1), 1)
		atlas_src.set_tile_animation_frames_count(Vector2i(mask, 1), 4)
		atlas_src.set_tile_animation_speed(Vector2i(mask, 1), 5.5)

	for mask in range(1, 16):
		atlas_src.set_tile_animation_columns(Vector2i(mask, 8), 1)
		atlas_src.set_tile_animation_frames_count(Vector2i(mask, 8), 4)
		atlas_src.set_tile_animation_speed(Vector2i(mask, 8), 5.5)

	atlas_src.set_tile_animation_columns(Vector2i(8, 13), 4)
	atlas_src.set_tile_animation_frames_count(Vector2i(8, 13), 4)
	atlas_src.set_tile_animation_speed(Vector2i(8, 13), 6.5)

	atlas_src.set_tile_animation_columns(Vector2i(12, 13), 4)
	atlas_src.set_tile_animation_frames_count(Vector2i(12, 13), 4)
	atlas_src.set_tile_animation_speed(Vector2i(12, 13), 6.5)

	tile_set.add_source(atlas_src, 0)


## Removes a leftover coordinate HUD layer node if the scene has one; the HUD draws the text now.
func _setup_coordinate_hud() -> void:
	var old_layer := get_node_or_null("CoordHUDLayer")
	if old_layer:
		old_layer.queue_free()


# ============================== PER-FRAME LOOP ==============================
## Each frame: loads one queued chunk, ticks the daily ground-work redraw, and follows the
## player: wind (EnvironmentFX), chunk streaming when the player enters a new chunk, and the
## coordinate text for the HUD (hud.gd set_coord_text).
func _process(_delta: float) -> void:
	if GameManager.defer_initial_chunks:
		return

	# Load one nearest chunk per frame (terrain generation is heavy; still fast enough for walking)
	var loaded_this_frame: int = 0
	while not _chunk_load_queue.is_empty() and loaded_this_frame < 1:
		var next_c: Vector2i = _chunk_load_queue.pop_front()
		if not active_chunks.has(next_c):
			_load_or_generate_chunk(next_c)
			loaded_this_frame += 1

	# crops grow / saplings mature as days pass
	_tick_edits_daily()
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		var pos: Vector2 = player.global_position
		# -> EnvironmentFX.gd: sets the wind direction and strength for the area around the player
		EnvironmentFX.update_wind(pos)
		# Player tile and chunk (unwrapped)
		var tx: int = int(floor(pos.x / float(TILE_PX)))
		var ty: int = int(floor(pos.y / float(TILE_PX)))
		var cx: int = int(floor(float(tx) / float(CHUNK_SIZE)))
		var cy: int = int(floor(float(ty) / float(CHUNK_SIZE)))
		var p_chunk := Vector2i(cx, cy)

		if p_chunk != last_player_chunk:
			last_player_chunk = p_chunk
			_update_chunks_around(pos)

		# Status word for the HUD text (player-facing strings)
		var status_str: String = "Diam"
		if "sedang_aksi" in player and player.sedang_aksi:
			status_str = "Mengumpulkan"
		elif "velocity" in player and player.velocity.length() > 1.0:
			status_str = "Berjalan"

		# Rebuild the HUD text only when the tile or status changed
		if tx != _last_hud_tx or ty != _last_hud_ty or status_str != _last_hud_status:
			_last_hud_tx = tx
			_last_hud_ty = ty
			_last_hud_status = status_str
			var bioma_nama: String = _get_biome_name_at(tx, ty)
			# The coordinates shown are always wrapped: -16000..15999
			var wtx: int = WorldGen.wrap_tile(tx)
			var wty: int = WorldGen.wrap_tile(ty)
			var hud_text: String = "Pos: X: %d, Y: %d  |  Chunk: [%d, %d]  |  Bioma: %s\nTokoh: %s  |  Status: %s  |  Seed: %d" % [
				wtx, wty, WorldGen.wrap_chunk(cx), WorldGen.wrap_chunk(cy), bioma_nama,
				GameManager.player_name, status_str, world_seed
			]
			# -> hud.gd: set_coord_text shows the text
			var hud_node := get_tree().get_first_node_in_group("hud")
			if hud_node and hud_node.has_method("set_coord_text"):
				hud_node.set_coord_text(hud_text)


## True when the river tile ([param cx_i], [param cy_i]) is a shallow ford the player can wade (code 13), false when deep (code 6).
func _is_shallow_river(cx_i: int, cy_i: int) -> bool:
	var ford: float = sin(float(cx_i) * FORD_KX + float(cy_i) * FORD_KY) + WorldGen.pn(noise_ford, float(cx_i), float(cy_i))
	return ford > -0.35


## True when the cliff at tile ([param cx_i], [param cy_i]) has a stair ramp instead of a wall (code 10).
func _is_ramp(cx_i: int, cy_i: int) -> bool:
	return WorldGen.pn(noise_ramp, float(cx_i), float(cy_i)) > 0.48


## Land biome (WorldGen.TEMPERATE etc.) at canonical tile ([param cx_i], [param cy_i]); computed from latitude, moisture and mountains.
func _biome_tile(cx_i: int, cy_i: int) -> int:
	return gen.biome_at_tile(float(cx_i), float(cy_i))


## Base land for biome [param b]: returns (ground id | terrain code << 8). [param pt] is the ground-patch noise
## (-1..1) that mixes open ground with forest floor, [param lat] is latitude 0..1 (0 equator, 1 pole).
## Code 1 = forest, 3 = rock/high ground, 0 = open (see _classify_tile).
func _base_land(b: int, pt: float, lat: float) -> int:
	if b == WorldGen.TEMPERATE:
		return G_MEADOW if pt > 0.0 else (G_FOREST | (1 << 8))
	if b == WorldGen.GRASSLAND:
		return (G_FOREST | (1 << 8)) if pt < -0.72 else G_MEADOW
	if b == WorldGen.TROPICAL:
		return G_MEADOW if pt > 0.12 else (G_JUNGLE | (1 << 8))
	if b == WorldGen.RAINFOREST:
		return G_MEADOW if pt > 0.42 else (G_RAIN | (1 << 8))
	if b == WorldGen.TAIGA:
		return G_TUNDRA if pt > 0.15 else (G_TAIGA | (1 << 8))
	if b == WorldGen.TUNDRA:
		return G_SNOW if pt > 0.35 else G_TUNDRA
	if b == WorldGen.POLAR:
		return G_SNOW
	if b == WorldGen.DESERT:
		return (G_ROCK | (3 << 8)) if pt < -0.62 else G_DESERT
	if b == WorldGen.BADLANDS:
		return G_BADLANDS
	if b == WorldGen.MOUNTAIN:
		return (G_SNOW | (3 << 8)) if lat >= 0.55 else (G_ROCK | (3 << 8))
	return G_MEADOW


## Computes the terrain data of chunk [param c_coord] (unwrapped key), with a one-tile border: returns a
## Dictionary with PackedByteArrays "code", "ground", "biome" (18x18, index (y+1)*18+(x+1)), the elevation
## grid "elev" (EX_W x EX_H floats), "mound" (1 where earth is heaped), and canonical "base_tx", "base_ty".
## Also fills [member _code_cache] for every tile it classifies.
func _chunk_fields(c_coord: Vector2i) -> Dictionary:
	if _code_cache.size() > 80000:
		_code_cache.clear()
	var base_tx: int = c_coord.x * CHUNK_SIZE
	var base_ty: int = c_coord.y * CHUNK_SIZE
	var n_e: int = EX_W * EX_H
	# Per-tile grids over x -1..16, y -5..17 (extra rows above for cliff faces)
	var elev := PackedFloat32Array()
	elev.resize(n_e)
	var river := PackedByteArray()
	river.resize(n_e)
	var biome_g := PackedByteArray()
	biome_g.resize(n_e)
	var mound := PackedByteArray()   # 1 where earth is heaped (grid as elev)
	mound.resize(n_e)

	# --- 1. elevation + biome + rivers on the grid x -1..16, y -5..17 ---
	for iy in range(EX_H):
		var cy_f: float = float(posmod(base_ty + iy - 5 + WORLD_HALF, WORLD_TILES))
		for ix in range(EX_W):
			var cx_f: float = float(posmod(base_tx + ix - 1 + WORLD_HALF, WORLD_TILES))
			var e: float = gen.elevation(cx_f, cy_f)     # also fills gen.s_* (moisture, shore distance) for this tile
			var idx: int = iy * EX_W + ix
			elev[idx] = e
			if e >= -0.17:
				biome_g[idx] = gen.biome_here(cx_f, cy_f)
			# rivers: only well inland and wet enough, away from the coast
			if e >= 0.03 and e < 0.42 and gen.s_sd_eff >= 480.0 and gen.s_mois >= 0.30:
				var rn: float = absf(WorldGen.pn(noise_river, cx_f, cy_f))
				if rn < 0.026 + 0.022 * gen.s_mois:
					river[idx] = 1

	# --- 1b. heaped earth (terrain edit "gundukan") stands as high ground: its tile rises
	# above the cliff line, so the land around it gets a real cliff face and collider ---
	if not _edit_chunks.is_empty():
		var near_edit: bool = false
		for oy in range(-1, 2):
			for ox in range(-1, 2):
				if _edit_chunks.has(_canon_chunk(c_coord + Vector2i(ox, oy))):
					near_edit = true
		if near_edit:
			for iy in range(EX_H):
				for ix in range(EX_W):
					if str(edit_at_tile(base_tx + ix - 1, base_ty + iy - 5).get("k", "")) == "gundukan":
						elev[iy * EX_W + ix] = maxf(elev[iy * EX_W + ix], MOUND_ELEV)
						mound[iy * EX_W + ix] = 1

	# --- 2. classify each tile on the grid x,y -1..16 (terrain code, ground, biome) ---
	var codes := PackedByteArray()
	codes.resize(324)
	var grounds := PackedByteArray()
	grounds.resize(324)
	var biomes := PackedByteArray()
	biomes.resize(324)

	for y in range(-1, 17):
		var iy: int = y + 5
		var cy_i: int = posmod(base_ty + y + WORLD_HALF, WORLD_TILES)
		var lat: float = absf(float(cy_i - WORLD_HALF)) / float(WORLD_HALF)
		for x in range(-1, 17):
			var ix: int = x + 1
			var idx: int = iy * EX_W + ix
			var cidx: int = (y + 1) * 18 + (x + 1)
			var cx_i: int = posmod(base_tx + x + WORLD_HALF, WORLD_TILES)
			var e: float = elev[idx]
			var code: int = 0
			var ground: int = G_NONE
			var b_id: int = 0

			# Sea by depth, else land: cliffs and rivers follow from the elevation of this tile and the ones above/below
			if e < -0.32:
				code = 4
			elif e < -0.17:
				code = 5
			else:
				b_id = biome_g[idx]
				var pt: float = WorldGen.pn(noise_patch, float(cx_i), float(cy_i))
				var base: int = _base_land(b_id, pt, lat)
				var b_ground: int = base & 255
				var b_code: int = base >> 8
				var rv: bool = river[idx] == 1
				var riv_code: int = 13 if (rv and _is_shallow_river(cx_i, cy_i)) else 6
				var n1: float = elev[idx - EX_W]
				var n2: float = elev[idx - 2 * EX_W]
				var n3: float = elev[idx - 3 * EX_W]
				var n4: float = elev[idx - 4 * EX_W]

				# on the high plateau (>= 0.44): its lower edge is the cliff lip (7) or a ramp (10)
				if e >= 0.44:
					var s1: float = elev[idx + EX_W]
					if s1 < 0.44:
						if rv:
							code = riv_code
						else:
							code = 10 if _is_ramp(cx_i, cy_i) else 7
					else:
						code = riv_code if rv else b_code
				# below a plateau: cliff face rows (8 top, 9 lower), waterfall where a river drops (11, 12)
				elif n1 >= 0.44:
					if river[idx - EX_W] == 1:
						code = 11
					elif mound[idx - EX_W] == 1:
						code = 8   # a heap's earth bank is one tile high
					else:
						code = 10 if _is_ramp(cx_i, cy_i) else 8
				elif n2 >= 0.44 and mound[idx - 2 * EX_W] == 0:
					if river[idx - 2 * EX_W] == 1:
						code = 11
					else:
						code = 10 if _is_ramp(cx_i, cy_i) else 9
				elif n3 >= 0.44 and mound[idx - 3 * EX_W] == 0:
					if river[idx - 3 * EX_W] == 1:
						code = 11
					else:
						code = 10 if _is_ramp(cx_i, cy_i) else 9
				elif n4 >= 0.44 and river[idx - 4 * EX_W] == 1:
					code = 12
				# flat land: river, shallow shore (beach, code 2) or the biome's base terrain
				elif rv:
					code = riv_code
				elif e < -0.09:
					code = 2
				else:
					code = b_code

				ground = b_ground
				if code == 2:
					ground = G_SNOW if b_id == WorldGen.POLAR else G_BEACH

			# Store the results; the code also goes into the cache for _classify_tile
			codes[cidx] = code
			grounds[cidx] = ground
			biomes[cidx] = b_id
			_code_cache[Vector2i(base_tx + x, base_ty + y)] = code

	return {
		"code": codes,
		"ground": grounds,
		"biome": biomes,
		"elev": elev,
		"mound": mound,
		"base_tx": WorldGen.wrap_tile(base_tx),
		"base_ty": WorldGen.wrap_tile(base_ty)
	}


## Terrain code of tile ([param wx], [param wy]) (unwrapped): 0 open land, 1 forest, 2 beach, 3 high ground/rock,
## 4 deep sea, 5 shallow sea, 6 deep river, 7 cliff lip, 8 cliff top, 9 cliff bottom, 10 stone stairs,
## 11 waterfall, 12 waterfall foam, 13 shallow river (walkable). Generates the chunk's fields when not cached.
func _classify_tile(wx: int, wy: int) -> int:
	var key := Vector2i(wx, wy)
	if _code_cache.has(key):
		return int(_code_cache[key])
	_chunk_fields(Vector2i(int(floor(float(wx) / 16.0)), int(floor(float(wy) / 16.0))))
	return int(_code_cache.get(key, 4))


## Display name of the biome at tile ([param tx], [param ty]) (shown in the HUD text; Indonesian, player-facing).
func _get_biome_name_at(tx: int, ty: int) -> String:
	var code: int = _classify_tile(tx, ty)
	match code:
		4:
			return WorldGen.BIOME_NAMES[gen.ocean_biome_at(float(WorldGen.wrap_tile(tx) + WORLD_HALF), float(WorldGen.wrap_tile(ty) + WORLD_HALF))]
		5:
			return "Perairan Dangkal"
		2:
			return "Pesisir Pantai"
		6:
			return "Sungai Dalam"
		13:
			return "Sungai Dangkal (Dapat Diseberangi)"
		11, 12:
			return "Air Terjun"
	var cx_i: int = posmod(tx + WORLD_HALF, WORLD_TILES)
	var cy_i: int = posmod(ty + WORLD_HALF, WORLD_TILES)
	var name_b: String = WorldGen.BIOME_NAMES[_biome_tile(cx_i, cy_i)]
	if code in [7, 8, 9, 10]:
		return "Tebing · " + name_b
	return name_b


## Biome name at pixel position [param world_pos]; used by VillageDiplomacyManager.gd and CultureMap.gd.
func get_biome_at(world_pos: Vector2) -> String:
	var tx: int = int(floor(world_pos.x / float(TILE_PX)))
	var ty: int = int(floor(world_pos.y / float(TILE_PX)))
	return _get_biome_name_at(tx, ty)


# ============================== LOAD / UNLOAD / SAVE CHUNK ==============================
## Streams chunks for a player at [param world_pos]: loads the 3x3 around the player now, queues the
## rest of the LOAD_RADIUS square (nearest first, one per frame in _process), unloads those beyond UNLOAD_RADIUS.
func _update_chunks_around(world_pos: Vector2) -> void:
	var center_cx: int = int(floor(world_pos.x / float(CHUNK_SIZE * TILE_PX)))
	var center_cy: int = int(floor(world_pos.y / float(CHUNK_SIZE * TILE_PX)))

	var immediate_all: bool = active_chunks.is_empty()
	var outer_candidates: Array[Vector2i] = []

	for dy in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var c_coord := Vector2i(center_cx + dx, center_cy + dy)
			if active_chunks.has(c_coord):
				continue
			# Load the 3x3 chunks around the player at once so the ground under their feet is never empty
			if immediate_all or (absi(dx) <= 1 and absi(dy) <= 1):
				_load_or_generate_chunk(c_coord)
			elif not _chunk_load_queue.has(c_coord):
				outer_candidates.append(c_coord)

	if not outer_candidates.is_empty():
		outer_candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var da: int = absi(a.x - center_cx) + absi(a.y - center_cy)
			var db: int = absi(b.x - center_cx) + absi(b.y - center_cy)
			return da < db
		)
		_chunk_load_queue.append_array(outer_candidates)

	# Unload chunks that are too far away
	var to_unload: Array[Vector2i] = []
	for c_coord in active_chunks.keys():
		if abs(c_coord.x - center_cx) > UNLOAD_RADIUS or abs(c_coord.y - center_cy) > UNLOAD_RADIUS:
			to_unload.append(c_coord)

	for c_coord in to_unload:
		_unload_chunk(c_coord)


## How fertile the ground at [param world_pos] is (Fertility): the distance to fresh water
## (rivers) and to the sea within rules.json "agriculture".scan_tiles, the climate's
## moisture and the biome. Returns {"fertility", "pasture", "fresh", "sea", "moisture",
## "biome"}; a distance is -1 when no such water is in range.
func fertility_at(world_pos: Vector2) -> Dictionary:
	var s: Dictionary = Fertility.settings(Rulesets.rules().get("agriculture", {}))
	var tx: int = int(floor(world_pos.x / float(TILE_PX)))
	var ty: int = int(floor(world_pos.y / float(TILE_PX)))
	var scan: int = int(s["scan_tiles"])
	var fresh: float = -1.0
	var sea: float = -1.0
	for dy in range(-scan, scan + 1):
		for dx in range(-scan, scan + 1):
			var d: float = sqrt(float(dx * dx + dy * dy))
			if d > float(scan):
				continue
			var code: int = _classify_tile(tx + dx, ty + dy)
			if (code in [6, 11, 12, 13] or _wet_tiles.has(_canon_tile(tx + dx, ty + dy))) and (fresh < 0.0 or d < fresh):
				fresh = d
			elif code in [4, 5] and (sea < 0.0 or d < sea):
				sea = d
	gen.elevation(float(posmod(tx + WORLD_HALF, WORLD_TILES)), float(posmod(ty + WORLD_HALF, WORLD_TILES)))
	var moisture: float = gen.s_mois
	var biome: String = _get_biome_name_at(tx, ty)
	return {
		"fertility": Fertility.fertility(fresh, sea, moisture, biome, s),
		"pasture": Fertility.pasture(fresh, sea, moisture, biome, s),
		"fresh": fresh, "sea": sea, "moisture": moisture, "biome": biome,
	}


# ---------- TERRAIN CONSTRAINTS FOR BUILDINGS ----------
## Returns "" when the world rectangle [param world_rect] can be built on, else a player-facing
## reason (water, cliff). Called by hud.gd (placing buildings) and VillageDiplomacyManager.gd (village sites).
func is_footprint_buildable(world_rect: Rect2) -> String:
	var min_tx: int = int(floor(world_rect.position.x / float(TILE_PX)))
	var max_tx: int = int(floor((world_rect.end.x - 0.1) / float(TILE_PX)))
	var min_ty: int = int(floor(world_rect.position.y / float(TILE_PX)))
	var max_ty: int = int(floor((world_rect.end.y - 0.1) / float(TILE_PX)))

	for ty in range(min_ty, max_ty + 1):
		for tx in range(min_tx, max_tx + 1):
			var code: int = _classify_tile(tx, ty)
			if code in [4, 5, 6, 11, 12, 13]:
				return "Tidak bisa membangun di atas air!"
			if code in [7, 8, 9, 10]:
				return "Tidak bisa membangun di tebing!"
	return ""


## Builds the node tree of chunk [param c_coord] (unwrapped) and adds it to the world: ground
## TileMap layers, cliff/waterfall map, merged colliders, terrain overlay and grass (EnvironmentFX),
## decor sprites, edit layer, resource nodes, building nodes and fauna. The saved data is generated
## on first visit (_generate_chunk_data) and kept in [member saved_chunks].
func _load_or_generate_chunk(c_coord: Vector2i) -> void:
	var cc: Vector2i = _canon_chunk(c_coord)
	# Terrain fields of this chunk (codes, grounds, biomes, elevation)
	var f: Dictionary = _chunk_fields(c_coord)
	var codes: PackedByteArray = f["code"]
	var grounds: PackedByteArray = f["ground"]
	var biomes: PackedByteArray = f["biome"]
	var elev: PackedFloat32Array = f["elev"]

	# First visit: generate the chunk's resources/decor deterministically from the seed and save them
	if not saved_chunks.has(cc):
		saved_chunks[cc] = _generate_chunk_data(cc, f)

	var data: Dictionary = saved_chunks[cc]
	# Saplings that have grown become tree resources in the saved data
	_mature_saplings(cc, data, f)
	# The chunk node is placed at the chunk's pixel position; children use local coordinates
	var chunk_node := Node2D.new()
	chunk_node.name = "Chunk_%d_%d" % [c_coord.x, c_coord.y]
	chunk_node.position = Vector2(c_coord.x * CHUNK_SIZE * TILE_PX, c_coord.y * CHUNK_SIZE * TILE_PX)
	chunk_node.y_sort_enabled = true
	add_child(chunk_node)

	# Ground TileMap: shifted half a tile and scaled down by the atlas art scale
	var tmap := TileMap.new()
	tmap.name = "GroundTiles"
	tmap.tile_set = tile_set
	tmap.position = Vector2(-8.0, -8.0)
	tmap.scale = Vector2.ONE / float(_tile_art)
	chunk_node.add_child(tmap)

	# Dynamic layers: 0 sea, 1 shallow water, then one layer per ground kind present, then deep and shallow river
	var present: Dictionary = {}
	for i in range(324):
		var g: int = grounds[i]
		if g > 0:
			present[g] = true
	var g_list: Array = present.keys()
	g_list.sort()
	var layer_of: Dictionary = {}
	var next_layer: int = 2
	for g in g_list:
		layer_of[int(g)] = next_layer
		next_layer += 1
	var l_riv_d: int = next_layer
	var l_riv_s: int = next_layer + 1
	var n_layers: int = next_layer + 2
	for l_idx in range(n_layers):
		if l_idx > 0:
			tmap.add_layer(-1)
		tmap.set_layer_z_index(l_idx, -30 + l_idx)
	tmap.set_layer_modulate(l_riv_d, Color(0.72, 0.84, 0.96, 1.0))
	tmap.set_layer_modulate(l_riv_s, Color(1.06, 1.12, 1.06, 1.0))

	# Cliff/waterfall TileMap (above the ground layers)
	var cliff_map := TileMap.new()
	cliff_map.name = "CliffWaterfallTiles"
	cliff_map.tile_set = tile_set
	cliff_map.scale = Vector2.ONE / float(_tile_art)
	cliff_map.z_index = -11
	chunk_node.add_child(cliff_map)


	# One static body holds the merged colliders of water, cliff and waterfall tiles
	var col_body := StaticBody2D.new()
	col_body.name = "TerrainCollision"
	chunk_node.add_child(col_body)

	# World tile of the chunk origin (unwrapped for positions, canonical for hashes)
	var base_wx: int = c_coord.x * CHUNK_SIZE
	var base_wy: int = c_coord.y * CHUNK_SIZE
	var can_wx: int = int(f["base_tx"])
	var can_wy: int = int(f["base_ty"])

	# Bridged water tiles (edit "jembatan") are walked on, not swum or blocked
	var bridged: Dictionary = {}
	var ed0: Dictionary = data.get("edits", {})
	for lt in ed0:
		if str((ed0[lt] as Dictionary).get("k", "")) == "jembatan":
			bridged[lt] = true

	# Walk every tile of the chunk: set ground tiles and collect solid runs for colliders
	for ly in range(CHUNK_SIZE):
		var solid_run_start: int = -1
		for lx in range(CHUNK_SIZE):
			var wx: int = base_wx + lx
			var wy: int = base_wy + ly
			var cell := Vector2i(lx, ly)
			var world_cell := Vector2i(wx, wy)
			# Indexes into the 18x18 code grids: the four corners around this tile (dual-grid: a tile cell draws from its 4 corners)
			var i_tl: int = ly * 18 + lx          # (lx-1, ly-1)
			var i_tr: int = i_tl + 1              # (lx,   ly-1)
			var i_bl: int = i_tl + 18             # (lx-1, ly)
			var i_br: int = i_tl + 19             # (lx,   ly)
			var code: int = codes[i_br]
			# Per-tile variant 0..3 from a stable hash, so full ground tiles vary without randomness
			var h_var: int = int(PixelArtFactory._hash2d(can_wx + lx, can_wy + ly, world_seed) * 4.0) % 4

			# Layer 0: sea; layer 1: shallow-water edge where any corner is not deep sea
			tmap.set_cell(0, cell, 0, Vector2i(0, 0))

			var m_sh: int = 0
			if codes[i_tl] != 4: m_sh |= 1
			if codes[i_tr] != 4: m_sh |= 2
			if codes[i_bl] != 4: m_sh |= 4
			if codes[i_br] != 4: m_sh |= 8
			if m_sh > 0:
				tmap.set_cell(1, cell, 0, Vector2i(m_sh, 1))

			# One ground layer per kind: bit mask of the corners at this ground or higher; full tiles use a random variant column
			for g2 in g_list:
				var gid: int = int(g2)
				var m: int = 0
				if grounds[i_tl] >= gid: m |= 1
				if grounds[i_tr] >= gid: m |= 2
				if grounds[i_bl] >= gid: m |= 4
				if grounds[i_br] >= gid: m |= 8
				if m > 0:
					var row: int = int(GROUND_ROW[gid])
					tmap.set_cell(int(layer_of[gid]), cell, 0, Vector2i(16 + h_var, row) if m == 15 else Vector2i(m, row))

			# Deep river (6, 12) and shallow river (13) layers
			var m_dr: int = 0
			if codes[i_tl] == 6 or codes[i_tl] == 12: m_dr |= 1
			if codes[i_tr] == 6 or codes[i_tr] == 12: m_dr |= 2
			if codes[i_bl] == 6 or codes[i_bl] == 12: m_dr |= 4
			if codes[i_br] == 6 or codes[i_br] == 12: m_dr |= 8
			if m_dr > 0:
				tmap.set_cell(l_riv_d, cell, 0, Vector2i(m_dr, 8))

			var m_sr: int = 0
			if codes[i_tl] == 13: m_sr |= 1
			if codes[i_tr] == 13: m_sr |= 2
			if codes[i_bl] == 13: m_sr |= 4
			if codes[i_br] == 13: m_sr |= 8
			if m_sr > 0:
				tmap.set_cell(l_riv_s, cell, 0, Vector2i(m_sr, 8))

			# Solid = blocks walking; water = recorded in water_cells for Chief.gd / AudioManager.gd
			var is_solid: bool = false
			var is_water: bool = false
			match code:
				4, 5, 6:
					is_solid = true; is_water = true
				13:
					is_solid = false; is_water = true
				7:
					is_solid = true
				8, 9:
					is_solid = true   # cliff face is drawn by a shader; here only the collider
				10:
					cliff_map.set_cell(0, cell, 0, Vector2i(6, 13))
				11:
					cliff_map.set_cell(0, cell, 0, Vector2i(8, 13))
					is_solid = true; is_water = true
				12:
					cliff_map.set_cell(0, cell, 0, Vector2i(12, 13))
					is_solid = true; is_water = true

			# Water tiles are indexed for walking/sound checks; solid tiles become collider runs (a bridge opens the way)
			if bridged.has(cell):
				is_solid = false
				is_water = false
			if is_water:
				water_cells[world_cell] = true

			var block_now: bool = is_solid
			if block_now and solid_run_start == -1:
				solid_run_start = lx
			elif not block_now and solid_run_start != -1:
				_add_merged_collider(col_body, solid_run_start, lx - 1, ly)
				solid_run_start = -1

		# close the last run of the row
		if solid_run_start != -1:
			_add_merged_collider(col_body, solid_run_start, CHUNK_SIZE - 1, ly)

	# Keep the animation lists and tile maps on the node for _animate_active_water
	chunk_node.set_meta("tmap", tmap)
	chunk_node.set_meta("cliff_map", cliff_map)

	# The chunk's central biome decides the cliff rock colour
	var center_biome: int = biomes[9 * 18 + 9]
	# -> EnvironmentFX.gd: draws the terrain overlay (cliff shading, mounds) over this chunk
	EnvironmentFX.build_terrain_overlay(chunk_node, elev, codes, center_biome, f["mound"])
	# -> EnvironmentFX.gd: scatters grass blades, skipping tiles that ground work has changed
	EnvironmentFX.spawn_grass(chunk_node, can_wx, can_wy, _codes_without_edited(codes, data), biomes, world_seed)

	# Decor sprites (flowers, ferns, logs...) saved with the chunk
	var worked: Dictionary = data.get("edits", {})
	for dec in data["decors"]:
		# a worked tile has been cleared of wild plants
		if not worked.is_empty() and worked.has(Vector2i(int(floor((dec["pos"] as Vector2).x / float(TILE_PX))), int(floor((dec["pos"] as Vector2).y / float(TILE_PX))))):
			continue
		var spr := Sprite2D.new()
		spr.texture = BiomeArt.sprite(dec["kind"])
		spr.position = dec["pos"]
		var art: float = PixelArtFactory.art_scale_of(spr.texture)
		spr.offset = Vector2(0, -10) * art
		spr.scale = dec["scale"] / art
		if dec["kind"] in ["bunga_liar", "pakis_hutan", "semak_kering", "semak_tundra"]:
			EnvironmentFX.apply_sway(spr)
		chunk_node.add_child(spr)

	# -> _build_edit_layer: draws ditches, fields, roads and fences on top of the ground
	_build_edit_layer(chunk_node, data, c_coord)

	# Resource nodes (trees, rocks, berries, ore) from the saved list; ResourceNode.gd reads these meta values
	var res_scene := load("res://scenes/world/ResourceNode.tscn") as PackedScene
	if res_scene:
		for r_data in data["resources"]:
			var res_node := res_scene.instantiate()
			res_node.resource_type = r_data["type"]
			res_node.position = r_data["pos"]
			res_node.set_meta("chunk_coord", c_coord)
			res_node.set_meta("resource_uid", r_data["uid"])
			res_node.set_meta("preset_variant", r_data["variant"])
			res_node.set_meta("preset_scale", r_data["scale"])
			chunk_node.add_child(res_node)

	# Buildings the player placed; each is a StaticBody2D running Building.gd with the saved id and meta
	var b_script := load("res://scenes/world/Building.gd") as GDScript
	for b_data in data["buildings"]:
		var b_node := StaticBody2D.new()
		if b_script:
			b_node.set_script(b_script)
			b_node.building_id = b_data["id"]
		for mk in (b_data.get("meta", {}) as Dictionary):
			b_node.set_meta(mk, b_data["meta"][mk])
		b_node.position = b_data["pos"]
		chunk_node.add_child(b_node)

	# The chunk is live from here
	active_chunks[c_coord] = chunk_node

	# Wild animals for this chunk
	_spawn_fauna(chunk_node, cc, f)


## Spawns up to three wild animals in chunk [param cc] (Fauna.gd nodes, added to [param chunk_node]);
## the species depends on biome and terrain ([method _pick_species]). [param f] is the chunk's terrain data
## from _chunk_fields. Positions are hashed from the seed, so a chunk always gets the same candidates.
func _spawn_fauna(chunk_node: Node2D, cc: Vector2i, f: Dictionary) -> void:
	var fauna_script := load("res://scenes/world/Fauna.gd") as GDScript
	if not fauna_script:
		return
	var codes: PackedByteArray = f["code"]
	var biomes: PackedByteArray = f["biome"]
	var elev: PackedFloat32Array = f["elev"]
	var base_wx: int = cc.x * CHUNK_SIZE
	var base_wy: int = cc.y * CHUNK_SIZE
	var home_px: Vector2 = GameManager.spawn_pos

	for i in range(3):
		var rx: int = int(PixelArtFactory._hash2d(cc.x * 13 + i, cc.y * 7, world_seed + 901) * 14.0) + 1
		var ry: int = int(PixelArtFactory._hash2d(cc.x * 19, cc.y * 11 + i, world_seed + 902) * 14.0) + 1
		var wx: int = base_wx + rx
		var wy: int = base_wy + ry
		var f_world_pos := Vector2(float(wx * TILE_PX) + 8.0, float(wy * TILE_PX) + 8.0)

		# Keep wild fauna out of the home village and neighbour village clearings
		if WorldGen.torus_dist_px(f_world_pos, home_px) < HOME_VILLAGE_CLEAR_RADIUS:
			continue
		var near_neighbor_village: bool = false
		for oy in range(-2, 3):
			for ox in range(-2, 3):
				var v_tile: Vector2i = get_village_center_in_chunk(Vector2i(cc.x + ox, cc.y + oy))
				if v_tile.x != 999999:
					var v_pos := Vector2(float(v_tile.x * TILE_PX), float(v_tile.y * TILE_PX))
					if WorldGen.torus_dist_px(f_world_pos, v_pos) < NEIGHBOR_VILLAGE_CLEAR_RADIUS:
						near_neighbor_village = true
						break
			if near_neighbor_village:
				break
		if near_neighbor_village:
			continue
		# no wild animals in the streets of a city
		if CityTraffic.city_at(f_world_pos) != "":
			continue

		# Terrain under the chosen tile (18x18 grid index) and its elevation, then pick a species by a hash roll
		var idx: int = (ry + 1) * 18 + (rx + 1)
		var t_code: int = codes[idx]
		var b_id: int = biomes[idx]
		var e: float = elev[(ry + 5) * EX_W + (rx + 1)]
		var roll: float = PixelArtFactory._hash2d(wx, wy, world_seed + 903)
		var chosen_species: String = _pick_species(b_id, t_code, roll, e)

		# -> Fauna.gd: the script reads species_id and the size/tint meta in its _ready
		if chosen_species != "":
			var f_node := CharacterBody2D.new()
			f_node.set_script(fauna_script)
			f_node.species_id = chosen_species
			f_node.position = Vector2(rx * TILE_PX + 8.0, ry * TILE_PX + 8.0)
			f_node.set_meta("size_var", 0.90 + PixelArtFactory._hash2d(wx, wy, 41) * 0.25)
			f_node.set_meta("tint_var", int(PixelArtFactory._hash2d(wx, wy, 42) * 3.0))
			chunk_node.add_child(f_node)


## Megafauna (Fauna.SPECIES_CONFIG "mega") per biome, spawned only while the era is at most MEGAFAUNA_ERA_MAX.
const MEGAFAUNA_BY_BIOME: Dictionary = {
	WorldGen.TUNDRA: ["mamut", "badak_berbulu", "mamut"],
	WorldGen.TAIGA: ["beruang_gua", "mamut", "badak_berbulu"],
	WorldGen.GRASSLAND: ["mamut", "singa_gua", "badak_berbulu"],
	WorldGen.TEMPERATE: ["beruang_gua", "singa_gua", "mamut"],
}
## Last era index in which ice-age giants still spawn.
const MEGAFAUNA_ERA_MAX: int = 1
## Share of fauna spawn rolls that bring a giant in those biomes.
const MEGAFAUNA_CHANCE: float = 0.06

## Picks a species id for a fauna spawn in biome [param b] on terrain [param code] with hash [param roll] (0..1)
## and elevation [param e]; "" when nothing spawns. Chance bands per biome are stacked: the first one that
## contains the roll wins. Megafauna take the top slice of the roll in the stone ages.
func _pick_species(b: int, code: int, roll: float, e: float) -> String:
	if code == 2:
		return "ayam" if (roll < 0.45 and b != WorldGen.POLAR) else ""
	# ice-age giants roam the cold and open lands in the stone ages
	if GameManager.current_era <= MEGAFAUNA_ERA_MAX and roll >= 1.0 - MEGAFAUNA_CHANCE and (code == 0 or code == 1):
		var pool: Array = MEGAFAUNA_BY_BIOME.get(b, [])
		if not pool.is_empty():
			var sub: float = (roll - (1.0 - MEGAFAUNA_CHANCE)) / MEGAFAUNA_CHANCE
			return str(pool[mini(int(sub * float(pool.size())), pool.size() - 1)])
	if code != 0 and code != 1 and code != 3:
		return ""
	if b == WorldGen.TEMPERATE:
		if code == 1:
			if roll < 0.15: return "kelinci"
			if roll < 0.30: return "rusa"
			if roll < 0.40: return "babi"
			if roll < 0.52: return "serigala"
		else:
			if roll < 0.25: return "kelinci"
			if roll < 0.40: return "rusa"
	elif b == WorldGen.GRASSLAND:
		if roll < 0.25: return "kelinci"
		if roll < 0.50: return "rusa"
		if roll < 0.58: return "serigala"
	elif b == WorldGen.TROPICAL:
		if roll < 0.20: return "babi"
		if roll < 0.30 and e > 0.06: return "harimau"
		if roll < 0.45: return "ayam"
	elif b == WorldGen.RAINFOREST:
		if roll < 0.20: return "babi"
		if roll < 0.32 and e > 0.06: return "harimau"
		if roll < 0.45: return "ayam"
	elif b == WorldGen.TAIGA:
		if roll < 0.30: return "serigala"
		if roll < 0.50: return "rusa"
		if roll < 0.62: return "kelinci"
	elif b == WorldGen.TUNDRA:
		if roll < 0.25: return "serigala"
		if roll < 0.40: return "rusa"
		if roll < 0.55: return "kelinci"
	elif b == WorldGen.POLAR:
		if roll < 0.10: return "serigala"
	elif b == WorldGen.DESERT:
		if roll < 0.10: return "kelinci"
		if roll < 0.18: return "serigala"
	elif b == WorldGen.BADLANDS:
		if roll < 0.20: return "serigala"
		if roll < 0.30: return "kelinci"
	elif b == WorldGen.MOUNTAIN:
		if roll < 0.20: return "serigala"
		if roll < 0.30: return "babi"
		if roll < 0.42: return "rusa"
	return ""


## Adds one merged collider (a row of tiles from [param x1] to [param x2] on row [param ly]) to [param col_body]; merging keeps the shape count low.
func _add_merged_collider(col_body: StaticBody2D, x1: int, x2: int, ly: int) -> void:
	var count: int = x2 - x1 + 1
	var cshape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(float(count * TILE_PX) - 2.0, float(TILE_PX) - 2.0)
	cshape.shape = rect
	cshape.position = Vector2(float(x1 * TILE_PX) + float(count * TILE_PX) * 0.5, float(ly * TILE_PX) + 8.0)
	col_body.add_child(cshape)


## Removes chunk [param c_coord] (unwrapped) from the world and clears its tiles from water_cells; its saved data stays.
func _unload_chunk(c_coord: Vector2i) -> void:
	if not active_chunks.has(c_coord):
		return
	var base_wx: int = c_coord.x * CHUNK_SIZE
	var base_wy: int = c_coord.y * CHUNK_SIZE
	for ly in range(CHUNK_SIZE):
		for lx in range(CHUNK_SIZE):
			water_cells.erase(Vector2i(base_wx + lx, base_wy + ly))

	var chunk_node: Node2D = active_chunks[c_coord]
	chunk_node.queue_free()
	active_chunks.erase(c_coord)


# ============================== DETERMINISTIC CHUNK CONTENT (per biome) ==============================
## Appends a resource record to [param resources] for chunk [param cc]: uid is "cx,cy_index" (used to find it again on harvest), [param rtype] the resource type, [param variant] the art variant, [param sc] the sprite scale.
func _add_resource(resources: Array[Dictionary], cc: Vector2i, rtype: String, pos: Vector2, variant: int, sc: Vector2) -> void:
	resources.append({
		"uid": "%d,%d_%d" % [cc.x, cc.y, resources.size()],
		"type": rtype,
		"pos": pos,
		"variant": variant,
		"scale": sc
	})


## Picks a random int from [param arr] with [param rng].
func _pick_int(arr: Array[int], rng: RandomNumberGenerator) -> int:
	return arr[rng.randi() % arr.size()]


## Picks a random string from [param arr] with [param rng].
func _pick_str(arr: Array[String], rng: RandomNumberGenerator) -> String:
	return arr[rng.randi() % arr.size()]


## Creates the saved data of a chunk on first visit: {"resources", "decors", "buildings"} as arrays of dictionaries.
## Deterministic per (chunk, world seed). Runs a biome pass over a 2-tile grid (_populate), then adds ground
## forage and ore deposits. [param f] is the chunk's terrain data from _chunk_fields.
func _generate_chunk_data(cc: Vector2i, f: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(cc.x, cc.y, world_seed))

	var codes: PackedByteArray = f["code"]
	var biomes: PackedByteArray = f["biome"]

	# resources: trees, rocks, berries (nodes); decors: plain sprites; placed_local: positions already used (spacing)
	var resources: Array[Dictionary] = []
	var decors: Array[Dictionary] = []
	var placed_local: Array[Vector2] = []

	var home_px: Vector2 = GameManager.spawn_pos
	# Zones where nothing may spawn: home village plaza and neighbour villages
	var village_clear_zones: Array[Dictionary] = _village_clear_zones(cc, home_px)

	var base_wx: int = cc.x * CHUNK_SIZE
	var base_wy: int = cc.y * CHUNK_SIZE

	# One candidate per 2x2 tiles
	for gy in range(0, CHUNK_SIZE, 2):
		for gx in range(0, CHUNK_SIZE, 2):
			var idx: int = (gy + 1) * 18 + (gx + 1)
			var code: int = codes[idx]
			var b_id: int = biomes[idx]

			if code in [4, 5, 6, 7, 8, 9, 10, 11, 12, 13]:
				continue

			var local_pos := Vector2(
				float(gx * TILE_PX) + rng.randf_range(4.0, 28.0),
				float(gy * TILE_PX) + rng.randf_range(4.0, 28.0)
			)
			var world_pos := Vector2(base_wx * TILE_PX, base_wy * TILE_PX) + local_pos

			# Skip the plaza south of the home village and every village clearing
			var d_home: Vector2 = WorldGen.torus_delta_px(home_px, world_pos)
			var in_village_clearing: bool = (absf(d_home.x) < 160.0 and d_home.y > 0.0 and d_home.y < 280.0)
			if not in_village_clearing:
				for zone in village_clear_zones:
					if WorldGen.torus_dist_px(world_pos, zone["pos"] as Vector2) < float(zone["radius"]):
						in_village_clearing = true
						break
			if in_village_clearing:
				continue

			# Keep a minimum spacing from things already placed
			var too_close: bool = false
			for p in placed_local:
				if p.distance_to(local_pos) < 54.0:
					too_close = true
					break
			if too_close:
				continue

			# Biome-specific content
			var roll: float = rng.randf()
			var lat: float = WorldGen.lat_of_tile(base_wy + gy)
			_populate(cc, b_id, code, roll, lat, rng, local_pos, resources, decors, placed_local)

	# Ground forage (hand-gathered kayu/batu) and ore deposits come after the biome pass so the uids of existing resources stay stable in older saves.
	_add_ground_forage(cc, codes, biomes, home_px, resources, placed_local)
	_add_ore_deposits(cc, codes, biomes, home_px, resources, placed_local)

	return {
		"resources": resources,
		"decors": decors,
		"buildings": []
	}


## Village clearing zones around chunk [param cc]: the home village, neighbour villages found by the region grid, and villages known to VillageDiplomacyManager.
## Returns {pos, radius} dictionaries; nothing wild spawns inside them.
func _village_clear_zones(cc: Vector2i, home_px: Vector2) -> Array[Dictionary]:
	var zones: Array[Dictionary] = [
		{ "pos": home_px, "radius": HOME_VILLAGE_CLEAR_RADIUS }
	]
	# Neighbour villages in the 5x5 chunks around [param cc]
	for oy in range(-2, 3):
		for ox in range(-2, 3):
			var v_tile: Vector2i = get_village_center_in_chunk(Vector2i(cc.x + ox, cc.y + oy))
			if v_tile.x != 999999:
				zones.append({
					"pos": Vector2(float(v_tile.x * TILE_PX), float(v_tile.y * TILE_PX)),
					"radius": NEIGHBOR_VILLAGE_CLEAR_RADIUS
				})
	# -> VillageDiplomacyManager.gd: villages founded in play (stored by center_pos)
	if is_instance_valid(VillageDiplomacyManager):
		for v_id in VillageDiplomacyManager.villages.keys():
			var v_pos: Vector2 = VillageDiplomacyManager.villages[v_id]["center_pos"]
			zones.append({
				"pos": v_pos,
				"radius": NEIGHBOR_VILLAGE_CLEAR_RADIUS
			})
	return zones


## True when [param world_pos] lies in the home plaza or any clearing zone in [param zones].
func _is_in_village_clearing(world_pos: Vector2, home_px: Vector2, zones: Array[Dictionary]) -> bool:
	var d_home: Vector2 = WorldGen.torus_delta_px(home_px, world_pos)
	if absf(d_home.x) < 160.0 and d_home.y > 0.0 and d_home.y < 280.0:
		return true
	for zone in zones:
		if WorldGen.torus_dist_px(world_pos, zone["pos"] as Vector2) < float(zone["radius"]):
			return true
	return false


# ============================== ORE (COPPER / IRON / GOLD) ==============================
## Minimum distance (px) of an ore deposit from any other placed resource.
const ORE_MIN_SPACING: float = 30.0   # px from any other placed resource

## Adds ore deposits (UniqueResources) to the chunk's [param resources], deterministically per chunk with its own RNG stream.
## Biomes and chance per 4x4-tile cell come from UniqueResources.DATA; [param placed] is the list of used positions.
func _add_ore_deposits(cc: Vector2i, codes: PackedByteArray, biomes: PackedByteArray, home_px: Vector2,
		resources: Array[Dictionary], placed: Array[Vector2]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector4i(cc.x, cc.y, world_seed, 9173))
	var base_px := Vector2(float(cc.x * CHUNK_SIZE) * TILE_PX, float(cc.y * CHUNK_SIZE) * TILE_PX)
	var zones: Array[Dictionary] = _village_clear_zones(cc, home_px)

	for gy in range(0, CHUNK_SIZE, 4):
		for gx in range(0, CHUNK_SIZE, 4):
			# Fixed number of RNG draws per cell keeps the stream stable
			var local_pos := Vector2(
				float(gx * TILE_PX) + rng.randf_range(6.0, 58.0),
				float(gy * TILE_PX) + rng.randf_range(6.0, 58.0))
			var roll: float = rng.randf()
			var s: float = rng.randf_range(0.9, 1.1)
			var tx: int = clampi(int(local_pos.x / TILE_PX), 0, CHUNK_SIZE - 1)
			var ty: int = clampi(int(local_pos.y / TILE_PX), 0, CHUNK_SIZE - 1)
			var idx: int = (ty + 1) * 18 + (tx + 1)
			var code: int = codes[idx]
			if code in [4, 5, 6, 7, 8, 9, 10, 11, 12, 13]:
				continue   # water / cliff / non-walkable

			# Pick the ore whose chance band contains the roll (bands are stacked in IDS order)
			var b_id: int = biomes[idx]
			var ore_type: String = ""
			var band_start: float = 0.0
			for id in UniqueResources.IDS:
				var d: Dictionary = UniqueResources.DATA[id]
				if not (d["biomes"] as Array).has(b_id):
					continue
				var chance: float = float(d["chance"])
				if roll >= band_start and roll < band_start + chance:
					ore_type = str(d["ore"])
					break
				band_start += chance
			if ore_type == "":
				continue

			if _is_in_village_clearing(base_px + local_pos, home_px, zones):
				continue
			var too_close: bool = false
			for p in placed:
				if p.distance_to(local_pos) < ORE_MIN_SPACING:
					too_close = true
					break
			if too_close:
				continue

			placed.append(local_pos)
			_add_resource(resources, cc, ore_type, local_pos, 0, Vector2(s, s))


# ============================== GROUND FORAGE (STICKS & PEBBLES) ==============================
# Hand-gatherable forage (no tool needed) is the only way to get the first wood and stone before an axe exists.
# Without it, biomes that spawn no rocks (tropical, rainforest, dense forest) could leave the home village with no stone at all.
## Chance per 4x4-tile cell of a pebble (kerikil), any land biome.
const FORAGE_KERIKIL_CHANCE: float = 0.05      # per 4x4-tile cell, any land biome
## Chance per 4x4-tile cell of a stick (dahan) on forest tiles (code 1).
const FORAGE_DAHAN_CHANCE: float = 0.06        # per 4x4-tile cell, forest tiles (code 1)
## Chance per 4x4-tile cell of a stick on open land.
const FORAGE_DAHAN_OPEN_CHANCE: float = 0.02   # per 4x4-tile cell, open land
## Radius (px) around the home village that gets extra starter forage.
const FORAGE_STARTER_RADIUS: float = 640.0     # px around the home village
## Inner radius (px) kept clear so the village plaza itself has none.
const FORAGE_STARTER_MIN_DIST: float = 140.0   # keep the village plaza itself clear
## Chance per cell inside the starter ring (about 15 pebbles + 15 sticks; the first tools need 8 wood + 6 stone).
const FORAGE_STARTER_CHANCE: float = 0.22      # per cell inside the starter ring (~15 kerikil + ~15 dahan;
											   # first tools need 8 kayu + 6 batu)
## Minimum distance (px) between forage items and other resources.
const FORAGE_MIN_SPACING: float = 22.0

## Adds hand-gatherable "dahan" and "kerikil" to a chunk, deterministically per chunk.
## Uses its own RNG stream so the biome pass is unchanged.
func _add_ground_forage(cc: Vector2i, codes: PackedByteArray, biomes: PackedByteArray, home_px: Vector2,
		resources: Array[Dictionary], placed: Array[Vector2]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector4i(cc.x, cc.y, world_seed, 7331))
	var base_px := Vector2(float(cc.x * CHUNK_SIZE) * TILE_PX, float(cc.y * CHUNK_SIZE) * TILE_PX)

	for gy in range(0, CHUNK_SIZE, 4):
		for gx in range(0, CHUNK_SIZE, 4):
			var local_pos := Vector2(
				float(gx * TILE_PX) + rng.randf_range(6.0, 58.0),
				float(gy * TILE_PX) + rng.randf_range(6.0, 58.0))
			var roll: float = rng.randf()
			var pick_kerikil: bool = rng.randf() < 0.5
			# Cell terrain: skip water, cliffs and other non-walkable codes
			var tx: int = clampi(int(local_pos.x / TILE_PX), 0, CHUNK_SIZE - 1)
			var ty: int = clampi(int(local_pos.y / TILE_PX), 0, CHUNK_SIZE - 1)
			var idx: int = (ty + 1) * 18 + (tx + 1)
			var code: int = codes[idx]
			if code in [4, 5, 6, 7, 8, 9, 10, 11, 12, 13]:
				continue   # water / cliff / non-walkable

			var too_close: bool = false
			for p in placed:
				if p.distance_to(local_pos) < FORAGE_MIN_SPACING:
					too_close = true
					break
			if too_close:
				continue

			# Starter ring around home gets dense forage; elsewhere the normal low chances apply
			var d_home: float = WorldGen.torus_dist_px(base_px + local_pos, home_px)
			var rtype: String = ""
			if d_home < FORAGE_STARTER_RADIUS:
				if d_home >= FORAGE_STARTER_MIN_DIST and roll < FORAGE_STARTER_CHANCE:
					rtype = "kerikil" if pick_kerikil else "dahan"
			elif roll < FORAGE_KERIKIL_CHANCE:
				rtype = "kerikil"
			elif roll < FORAGE_KERIKIL_CHANCE + (FORAGE_DAHAN_CHANCE if code == 1 else FORAGE_DAHAN_OPEN_CHANCE):
				rtype = "dahan"
			if rtype == "":
				continue

			placed.append(local_pos)
			var s: float = rng.randf_range(0.9, 1.1)
			_add_resource(resources, cc, rtype, local_pos, 0, Vector2(s, s))


## Share of the usual trees, bushes, rocks and flowers that open land (code 0) keeps.
const OPEN_LAND_FILL: float = 0.35

## Fills one spot at [param pos] with biome [param b] vegetation or resources by chance [param roll] (0..1, lower = rarer item first).
## Adds to [param resources] (trees "kayu", berries "makanan", rocks "batu") and [param decors] (plain sprites) and records [param pos]
## in [param placed]. Tree variants: 0 oak, 1 pine, 2 banyan, 3 birch, 4 fern/palm, 5 willow. [param lat] is latitude 0..1.
func _populate(cc: Vector2i, b: int, code: int, roll: float, lat: float, rng: RandomNumberGenerator,
		pos: Vector2, resources: Array[Dictionary], decors: Array[Dictionary], placed: Array[Vector2]) -> void:
	var tree_sc := Vector2(rng.randf_range(0.90, 1.15), rng.randf_range(0.86, 1.24))
	var small_sc := Vector2(rng.randf_range(0.92, 1.12), rng.randf_range(0.88, 1.16))
	var rock_sc := Vector2(rng.randf_range(0.9, 1.15), rng.randf_range(0.9, 1.15))
	var berry_var: int = rng.randi() % 2
	var dsc: float = rng.randf_range(0.85, 1.25)
	# open land stays open: every chance below is scaled down there (wide clear plains)
	if code == 0:
		roll /= OPEN_LAND_FILL

	if code == 2:
		# beach: palms in the tropics
		if (b == WorldGen.TROPICAL or b == WorldGen.RAINFOREST) and roll < 0.10:
			placed.append(pos)
			_add_resource(resources, cc, "kayu", pos, 4, tree_sc)
		return

	# Per biome: forest tiles (code 1) hold trees, berries and ferns; open tiles hold a few trees, berries, rocks and flowers
	if b == WorldGen.TEMPERATE:
		if code == 1:
			if roll < 0.58:
				placed.append(pos)
				var tv: Array[int] = [0, 3, 5, 0, 3]
				_add_resource(resources, cc, "kayu", pos, _pick_int(tv, rng), tree_sc)
			elif roll < 0.72:
				placed.append(pos)
				_add_resource(resources, cc, "makanan", pos, berry_var, Vector2(small_sc.x, small_sc.x))
			elif roll < 0.88:
				var dk: Array[String] = ["pakis_hutan", "pakis_hutan", "kayu_tumbang", "tunggul"]
				decors.append({ "kind": _pick_str(dk, rng), "pos": pos, "scale": Vector2(dsc, dsc) })
		else:
			if roll < 0.10:
				placed.append(pos)
				var tv2: Array[int] = [0, 3]
				_add_resource(resources, cc, "kayu", pos, _pick_int(tv2, rng), small_sc)
			elif roll < 0.18:
				placed.append(pos)
				_add_resource(resources, cc, "makanan", pos, berry_var, Vector2.ONE)
			elif roll < 0.23:
				placed.append(pos)
				_add_resource(resources, cc, "batu", pos, 0, rock_sc)
			elif roll < 0.45:
				decors.append({ "kind": "bunga_liar", "pos": pos, "scale": Vector2.ONE })

	# Grassland: mostly open, scattered trees
	elif b == WorldGen.GRASSLAND:
		if code == 1:
			if roll < 0.50:
				placed.append(pos)
				var tv3: Array[int] = [0, 3]
				_add_resource(resources, cc, "kayu", pos, _pick_int(tv3, rng), tree_sc)
			elif roll < 0.62:
				placed.append(pos)
				_add_resource(resources, cc, "makanan", pos, berry_var, Vector2.ONE)
			elif roll < 0.75:
				decors.append({ "kind": "pakis_hutan", "pos": pos, "scale": Vector2(dsc, dsc) })
		else:
			if roll < 0.04:
				placed.append(pos)
				_add_resource(resources, cc, "kayu", pos, 0, small_sc)
			elif roll < 0.11:
				placed.append(pos)
				_add_resource(resources, cc, "makanan", pos, berry_var, Vector2.ONE)
			elif roll < 0.15:
				placed.append(pos)
				_add_resource(resources, cc, "batu", pos, 0, rock_sc)
			elif roll < 0.40:
				decors.append({ "kind": "bunga_liar", "pos": pos, "scale": Vector2.ONE })

	# Tropical: fern/palm/banyan trees, berries, flowers
	elif b == WorldGen.TROPICAL:
		if code == 1:
			if roll < 0.52:
				placed.append(pos)
				var tv4: Array[int] = [2, 4, 5, 4]
				_add_resource(resources, cc, "kayu", pos, _pick_int(tv4, rng), tree_sc)
			elif roll < 0.70:
				placed.append(pos)
				_add_resource(resources, cc, "makanan", pos, 1, Vector2(small_sc.x, small_sc.x))
			elif roll < 0.86:
				var dk2: Array[String] = ["pakis_hutan", "pakis_hutan", "kayu_tumbang"]
				decors.append({ "kind": _pick_str(dk2, rng), "pos": pos, "scale": Vector2(dsc, dsc) })
		else:
			if roll < 0.06:
				placed.append(pos)
				_add_resource(resources, cc, "kayu", pos, 2, small_sc)
			elif roll < 0.14:
				placed.append(pos)
				_add_resource(resources, cc, "makanan", pos, 1, Vector2.ONE)
			elif roll < 0.34:
				decors.append({ "kind": "bunga_liar", "pos": pos, "scale": Vector2.ONE })

	# Rainforest: dense trees
	elif b == WorldGen.RAINFOREST:
		if code == 1:
			if roll < 0.72:
				placed.append(pos)
				var tv5: Array[int] = [2, 4, 5, 2, 4]
				_add_resource(resources, cc, "kayu", pos, _pick_int(tv5, rng), tree_sc)
			elif roll < 0.86:
				placed.append(pos)
				_add_resource(resources, cc, "makanan", pos, 1, Vector2(small_sc.x, small_sc.x))
			elif roll < 0.97:
				decors.append({ "kind": "pakis_hutan", "pos": pos, "scale": Vector2(dsc, dsc) })
		else:
			if roll < 0.20:
				placed.append(pos)
				var tv6: Array[int] = [4, 2]
				_add_resource(resources, cc, "kayu", pos, _pick_int(tv6, rng), small_sc)
			elif roll < 0.30:
				placed.append(pos)
				_add_resource(resources, cc, "makanan", pos, 1, Vector2.ONE)
			elif roll < 0.50:
				decors.append({ "kind": "bunga_liar", "pos": pos, "scale": Vector2.ONE })

	# Taiga: pines, rocks, hardy bushes
	elif b == WorldGen.TAIGA:
		if code == 1:
			if roll < 0.60:
				placed.append(pos)
				_add_resource(resources, cc, "kayu", pos, 1, tree_sc)
			elif roll < 0.66:
				placed.append(pos)
				_add_resource(resources, cc, "batu", pos, 0, rock_sc)
			elif roll < 0.72:
				placed.append(pos)
				_add_resource(resources, cc, "makanan", pos, 0, Vector2(small_sc.x, small_sc.x))
			elif roll < 0.80:
				var dk3: Array[String] = ["kayu_tumbang", "tunggul"]
				decors.append({ "kind": _pick_str(dk3, rng), "pos": pos, "scale": Vector2(dsc, dsc) })
		else:
			if roll < 0.08:
				placed.append(pos)
				_add_resource(resources, cc, "kayu", pos, 1, small_sc)
			elif roll < 0.16:
				placed.append(pos)
				_add_resource(resources, cc, "batu", pos, 0, rock_sc)
			elif roll < 0.26:
				decors.append({ "kind": "semak_tundra", "pos": pos, "scale": Vector2(dsc, dsc) })

	# Tundra: rocks and low shrubs, almost no trees
	elif b == WorldGen.TUNDRA:
		if roll < 0.015:
			placed.append(pos)
			_add_resource(resources, cc, "kayu", pos, 1, Vector2(0.75, 0.75))
		elif roll < 0.12:
			placed.append(pos)
			_add_resource(resources, cc, "batu", pos, 0, rock_sc)
		elif roll < 0.30:
			decors.append({ "kind": "semak_tundra", "pos": pos, "scale": Vector2(dsc, dsc) })

	# Polar: only a few rocks
	elif b == WorldGen.POLAR:
		if roll < 0.04:
			placed.append(pos)
			_add_resource(resources, cc, "batu", pos, 0, rock_sc)

	# Desert: rocks, cactus, dry shrubs
	elif b == WorldGen.DESERT:
		if roll < 0.05:
			placed.append(pos)
			_add_resource(resources, cc, "batu", pos, 0, rock_sc)
		elif roll < 0.15:
			decors.append({ "kind": "kaktus", "pos": pos, "scale": Vector2(dsc, dsc) })
		elif roll < 0.32:
			decors.append({ "kind": "semak_kering", "pos": pos, "scale": Vector2(dsc, dsc) })

	# Badlands: rocks and dry shrubs
	elif b == WorldGen.BADLANDS:
		if roll < 0.14:
			placed.append(pos)
			_add_resource(resources, cc, "batu", pos, 0, rock_sc)
		elif roll < 0.24:
			decors.append({ "kind": "semak_kering", "pos": pos, "scale": Vector2(dsc, dsc) })

	# Mountain: rocks, and pines at lower latitudes
	elif b == WorldGen.MOUNTAIN:
		if roll < 0.30:
			placed.append(pos)
			_add_resource(resources, cc, "batu", pos, 0, Vector2(rng.randf_range(0.95, 1.25), rng.randf_range(0.95, 1.25)))
		elif roll < 0.42 and lat >= 0.35:
			placed.append(pos)
			_add_resource(resources, cc, "kayu", pos, 1, small_sc)


## Removes harvested resource [param resource_uid] from chunk [param c_coord]'s saved data so it does not come back. Called by ResourceNode.gd after harvest.
func record_resource_harvested(c_coord: Vector2i, resource_uid: String) -> void:
	var cc: Vector2i = _canon_chunk(c_coord)
	if not saved_chunks.has(cc):
		return
	var res_list: Array = saved_chunks[cc]["resources"]
	for i in range(res_list.size() - 1, -1, -1):
		if res_list[i]["uid"] == resource_uid:
			res_list.remove_at(i)
			break


## Saves a building the player put up, in chunk data and on disk. [param building_id] is the Building.gd id, [param cell] the grid cell;
## [param meta] (e.g. a statue's "variant") is set on the node again when its chunk loads.
## Called by hud.gd (placing) and GameManager.gd (statues).
func register_building(building_id: String, world_pos: Vector2, cell: Vector2i, meta: Dictionary = {}) -> void:
	# Chunk of the position (unwrapped) and its canonical key; the building is stored relative to the chunk
	var c_unw := Vector2i(
		int(floor(world_pos.x / float(CHUNK_SIZE * TILE_PX))),
		int(floor(world_pos.y / float(CHUNK_SIZE * TILE_PX)))
	)
	var cc: Vector2i = _canon_chunk(c_unw)
	# generate the chunk data first if this chunk has never been visited
	if not saved_chunks.has(cc):
		saved_chunks[cc] = _generate_chunk_data(cc, _chunk_fields(c_unw))
	var local_pos: Vector2 = world_pos - Vector2(c_unw.x * CHUNK_SIZE * TILE_PX, c_unw.y * CHUNK_SIZE * TILE_PX)
	# saved with the chunk; Building nodes are created from this list in _load_or_generate_chunk
	saved_chunks[cc]["buildings"].append({
		"id": building_id,
		"pos": local_pos,
		"cell": cell,
		"meta": meta
	})


# ============================== NEIGHBOUR VILLAGES ==============================
## Canonical chunk that holds the home village (the spawn point).
func _home_chunk() -> Vector2i:
	var t := Vector2i(int(floor(GameManager.spawn_pos.x / float(TILE_PX))), int(floor(GameManager.spawn_pos.y / float(TILE_PX))))
	return _canon_chunk(Vector2i(int(floor(float(t.x) / float(CHUNK_SIZE))), int(floor(float(t.y) / float(CHUNK_SIZE)))))


## True when tile ([param tx], [param ty]) suits a village: inland, a friendly biome (temperate, grassland, tropical, taiga), gentle elevation.
func _village_ok(tx: int, ty: int) -> bool:
	var cx_f: float = float(posmod(tx + WORLD_HALF, WORLD_TILES))
	var cy_f: float = float(posmod(ty + WORLD_HALF, WORLD_TILES))
	var e: float = gen.elevation(cx_f, cy_f)
	if gen.s_sd_eff < 1000.0:
		return false
	var b: int = gen.biome_here(cx_f, cy_f)
	if b != WorldGen.TEMPERATE and b != WorldGen.GRASSLAND and b != WorldGen.TROPICAL and b != WorldGen.TAIGA:
		return false
	return e >= 0.05 and e <= 0.38


## Picks the village center for region [param rkey]: tries up to 8 chunks (seeded by the region), keeps the first one far enough from home with
## good ground at its center and 4 tiles to each side. Returns {"chunk", "tile"} or {} when the region has none.
func _compute_village_center(rkey: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(rkey.x, rkey.y, world_seed + 555))
	var home_px: Vector2 = GameManager.spawn_pos
	# Up to 8 tries inside the region, away from its edges (VILLAGE_REGION_MARGIN)
	for _attempt in range(8):
		var target_cx: int = rkey.x * VILLAGE_REGION_CHUNKS - 1000 + rng.randi_range(VILLAGE_REGION_MARGIN, VILLAGE_REGION_CHUNKS - 1 - VILLAGE_REGION_MARGIN)
		var target_cy: int = rkey.y * VILLAGE_REGION_CHUNKS - 1000 + rng.randi_range(VILLAGE_REGION_MARGIN, VILLAGE_REGION_CHUNKS - 1 - VILLAGE_REGION_MARGIN)
		var center_tx: int = target_cx * CHUNK_SIZE + 8
		var center_ty: int = target_cy * CHUNK_SIZE + 8
		var world_center := Vector2(float(center_tx * TILE_PX), float(center_ty * TILE_PX))
		# too close to the home village
		if WorldGen.torus_dist_px(world_center, home_px) < MIN_DISTANCE_FROM_HOME_PX:
			continue
		# the center and 4 tiles to each side must be good village ground
		if not _village_ok(center_tx, center_ty):
			continue
		if not _village_ok(center_tx - 4, center_ty):
			continue
		if not _village_ok(center_tx + 4, center_ty):
			continue
		return { "chunk": Vector2i(target_cx, target_cy), "tile": Vector2i(center_tx, center_ty) }
	return {}


## Center tile (canonical) of the neighbour or home village in chunk [param c_coord], or Vector2i(999999, 999999) when it holds none.
## Each region holds at most one village; the home village's region holds only the home village.
## Used by VillageDiplomacyManager.gd and the clearing logic here.
func get_village_center_in_chunk(c_coord: Vector2i) -> Vector2i:
	# Region (grid cell) of the chunk and of the home chunk
	var none := Vector2i(999999, 999999)
	var cc: Vector2i = _canon_chunk(c_coord)
	var rkey := Vector2i(
		int(floor(float(cc.x + 1000) / float(VILLAGE_REGION_CHUNKS))),
		int(floor(float(cc.y + 1000) / float(VILLAGE_REGION_CHUNKS)))
	)
	var hc: Vector2i = _home_chunk()
	var home_region := Vector2i(
		int(floor(float(hc.x + 1000) / float(VILLAGE_REGION_CHUNKS))),
		int(floor(float(hc.y + 1000) / float(VILLAGE_REGION_CHUNKS)))
	)
	# The region of the home village only holds the home village
	if rkey == home_region:
		if cc == hc:
			return Vector2i(int(floor(GameManager.spawn_pos.x / float(TILE_PX))), int(floor(GameManager.spawn_pos.y / float(TILE_PX))))
		return none

	# Compute lazily and cache; the answer is the same for a given seed
	if not _village_cache.has(rkey):
		_village_cache[rkey] = _compute_village_center(rkey)
	var info: Dictionary = _village_cache[rkey]
	if info.is_empty():
		return none
	if cc == (info["chunk"] as Vector2i):
		return info["tile"] as Vector2i
	return none


# ============================== GROUND WORK (TerrainEdits) ==============================
## Ditch tiles that hold water, by canonical tile -> true: fresh water to the crops around
## them (fertility_at). They keep their ground code (walkable, drawn by TerrainEditArt);
## rebuilt from the saved edits on load.
var _wet_tiles: Dictionary = {}
## Canonical chunks that hold edits.
var _edit_chunks: Dictionary = {}
## Last game day on which crops and saplings were checked (see _tick_edits_daily).
var _edit_day: int = -1


## The canonical chunk and local tile of world tile ([param tx], [param ty]).
func _edit_slot(tx: int, ty: int) -> Array:
	var c := Vector2i(int(floor(float(tx) / float(CHUNK_SIZE))), int(floor(float(ty) / float(CHUNK_SIZE))))
	return [_canon_chunk(c), Vector2i(posmod(tx, CHUNK_SIZE), posmod(ty, CHUNK_SIZE))]


## Canonical tile (chunk * CHUNK_SIZE + local tile) of world tile ([param tx], [param ty]); the key of [member _wet_tiles].
func _canon_tile(tx: int, ty: int) -> Vector2i:
	var s: Array = _edit_slot(tx, ty)
	return (s[0] as Vector2i) * CHUNK_SIZE + (s[1] as Vector2i)


## The edit on world tile ([param tx], [param ty]); {} when the ground is untouched.
func edit_at_tile(tx: int, ty: int) -> Dictionary:
	var s: Array = _edit_slot(tx, ty)
	if not saved_chunks.has(s[0]):
		return {}
	return ((saved_chunks[s[0]] as Dictionary).get("edits", {}) as Dictionary).get(s[1], {})


## Stores edit [param e] on tile ([param tx], [param ty]) (an empty dictionary removes it), generating the chunk data first if needed. Updates the edit and wet-ditch indexes; does not redraw.
func _set_edit(tx: int, ty: int, e: Dictionary) -> void:
	var s: Array = _edit_slot(tx, ty)
	var cc: Vector2i = s[0]
	if not saved_chunks.has(cc):
		var c_unw := Vector2i(int(floor(float(tx) / float(CHUNK_SIZE))), int(floor(float(ty) / float(CHUNK_SIZE))))
		saved_chunks[cc] = _generate_chunk_data(cc, _chunk_fields(c_unw))
	var data: Dictionary = saved_chunks[cc]
	if not data.has("edits"):
		data["edits"] = {}
	if e.is_empty():
		(data["edits"] as Dictionary).erase(s[1])
	else:
		data["edits"][s[1]] = e
	if (data["edits"] as Dictionary).is_empty():
		_edit_chunks.erase(cc)
	else:
		_edit_chunks[cc] = true
	var key: Vector2i = cc * CHUNK_SIZE + (s[1] as Vector2i)
	if str(e.get("k", "")) == "parit" and bool(e.get("w", false)):
		_wet_tiles[key] = true
	else:
		_wet_tiles.erase(key)


## Lays plank bridges on water tiles [param tiles] (edit "jembatan", [param axes] the road
## through each: bit 1 north-south, bit 2 east-west, as VillageGrowth.lane_axis). A bridged
## tile has no water collider and is not water to walk on; the loaded chunks that hold
## them are rebuilt at once so the way is open.
func build_bridge(tiles: Array[Vector2i], axes: Array[int]) -> void:
	if tiles.is_empty():
		return
	var day: int = GameManager.game_day()
	var chunks: Dictionary = {}
	for i in tiles.size():
		var t: Vector2i = tiles[i]
		_set_edit(t.x, t.y, {"k": "jembatan", "ax": axes[i], "d": day})
		for o in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var tt: Vector2i = t + o
			chunks[Vector2i(int(floor(float(tt.x) / float(CHUNK_SIZE))), int(floor(float(tt.y) / float(CHUNK_SIZE))))] = true
	for c in chunks:
		if active_chunks.has(c):
			_unload_chunk(c)
			_load_or_generate_chunk(c)


## Lays many ground edits at once: [param items] [[tile, edit], ...] (a city's sidewalks,
## tagged road lanes, its railway). The redraw waits for flush_ground_refresh().
func lay_edits(items: Array) -> void:
	var tiles: Array[Vector2i] = []
	for it in items:
		var tt: Vector2i = it[0]
		_set_edit(tt.x, tt.y, it[1])
		tiles.append(tt)
	_refresh_or_queue(tiles, false, false)


## Terrain code of a tile as nature made it (edits never change it).
func natural_code(tx: int, ty: int) -> int:
	return _classify_tile(tx, ty)


## Do [param kind] (TerrainEdits.KINDS) on the tile at [param world_pos] for someone of
## era [param era]; [param pays] takes the seed from the player's stores. A ripe field
## worked again is harvested and sown anew. With [param refresh] false the redraw waits for
## flush_ground_refresh() (a village working many tiles at once).
## Returns {"ok": bool, "msg": text, "food": int}.
func work_ground(world_pos: Vector2, kind: String, era: int, pays: bool = true, refresh: bool = true) -> Dictionary:
	# rules.json "terrain_edits" overrides TerrainEdits defaults
	var own: Variant = Rulesets.rules().get("terrain_edits", {})
	var tx: int = int(floor(world_pos.x / float(TILE_PX)))
	var ty: int = int(floor(world_pos.y / float(TILE_PX)))
	var have: Dictionary = edit_at_tile(tx, ty)
	var day: int = GameManager.game_day()
	var d: Dictionary = TerrainEdits.def(kind, own)
	# a ripe field worked again is harvested and sown anew
	if kind == "ladang" and str(have.get("k", "")) == "ladang":
		if TerrainEdits.crop_stage(have, day, d) < TerrainEdits.STAGES.size() - 1:
			return {"ok": false, "msg": "Tanamannya belum masak.", "food": 0}
		var food: int = TerrainEdits.crop_yield(have, d)
		var again: Dictionary = have.duplicate()
		again["d"] = day
		# sown anew: the soil is judged again, so a ditch dug since then counts
		again["f"] = float(fertility_at(world_pos)["fertility"])
		_set_edit(tx, ty, again)
		_refresh_or_queue([Vector2i(tx, ty)], false, refresh)
		return {"ok": true, "msg": "Panen! +%d makanan" % food, "food": food}
	# refusal checks: terrain under the tile, wild plants/buildings in the way, heap safety
	# a heap's own tile reads as raised ground; underneath it is the land it was heaped on
	var under: int = 0 if str(have.get("k", "")) == "gundukan" else natural_code(tx, ty)
	if under in [7, 8, 9]:
		# a slope thrown down by a heap above is still the old ground: it can be heaped too
		for oy in range(1, 5):
			if str(edit_at_tile(tx, ty - oy).get("k", "")) == "gundukan":
				under = 0
	var why: String = TerrainEdits.refusal(kind, under, have, era, own)
	if why == "" and have.is_empty() and _tile_occupied(tx, ty):
		why = "Ada pohon, batu atau bangunan di sini. Singkirkan dulu."
	if why == "" and kind == "gundukan" and have.is_empty():
		why = _mound_blocked(tx, ty)
	if why != "":
		return {"ok": false, "msg": why, "food": 0}
	var seed: Dictionary = d.get("seed", {})
	# the seed costs resources: -> GameManager.gd has_resources / spend_resource check and pay them
	if pays and not seed.is_empty():
		if not GameManager.has_resources(seed):
			return {"ok": false, "msg": "Butuh benih: %s." % ", ".join(seed.keys().map(func(k): return "%d %s" % [int(seed[k]), k])), "food": 0}
		for k in seed:
			GameManager.spend_resource(str(k), int(seed[k]))
	# fertility is recorded on the field when it is first sown
	var fert: float = float(fertility_at(world_pos)["fertility"]) if kind == "ladang" else 0.0
	# -> TerrainEdits.gd: apply() returns the new edit dictionary for this kind of work
	var e: Dictionary = TerrainEdits.apply(kind, have, day, fert)
	_set_edit(tx, ty, e)
	# tiles to redraw: this one, plus ditches whose water changed
	var changed: Array[Vector2i] = [Vector2i(tx, ty)]
	if kind == "parit" or str(have.get("k", "")) == "parit":
		changed.append_array(_rewet_around(tx, ty))
	if kind == "gundukan" or str(have.get("k", "")) == "gundukan":
		# the ground itself rose or fell: the land and its cliff face below are drawn anew
		_code_cache.clear()
		for oy in range(-1, 3):
			for ox in range(-1, 2):
				_refresh_or_queue([Vector2i(tx + ox, ty + oy)], true, false)
		if refresh:
			flush_ground_refresh()
		return {"ok": true, "msg": str(d.get("label", kind)), "food": 0}
	_refresh_or_queue(changed, have.is_empty(), refresh)
	return {"ok": true, "msg": str(d.get("label", kind)), "food": 0}


## Chunks (unwrapped) whose ground work waits for flush_ground_refresh; value true when the chunk must be reloaded, not just redrawn.
var _pending_refresh: Dictionary = {}

## Redraws tiles now ([param now] true) or queues their chunks for flush_ground_refresh ([param reload] says a full chunk reload is needed).
func _refresh_or_queue(tiles: Array[Vector2i], reload: bool, now: bool) -> void:
	if now:
		_refresh_edited_tiles(tiles, reload)
		return
	for t in tiles:
		var c := Vector2i(int(floor(float(t.x) / float(CHUNK_SIZE))), int(floor(float(t.y) / float(CHUNK_SIZE))))
		_pending_refresh[c] = bool(_pending_refresh.get(c, false)) or reload


## Redraw the loaded chunks that queued ground work changed: one reload each.
func flush_ground_refresh() -> void:
	for c in _pending_refresh:
		if not active_chunks.has(c):
			continue
		if bool(_pending_refresh[c]):
			_unload_chunk(c)
			_load_or_generate_chunk(c)
		else:
			_build_edit_layer(active_chunks[c], saved_chunks.get(_canon_chunk(c), {}), c)
	_pending_refresh.clear()


## Undoes the ground work on world tile ([param tx], [param ty]) so it is open ground again
## (a village building its streets over its own fields). With [param refresh] false the
## redraw waits for flush_ground_refresh().
func unwork_tile(tx: int, ty: int, refresh: bool = true) -> void:
	var have: Dictionary = edit_at_tile(tx, ty)
	if have.is_empty():
		return
	_set_edit(tx, ty, {})
	var changed: Array[Vector2i] = [Vector2i(tx, ty)]
	if str(have.get("k", "")) == "parit":
		changed.append_array(_rewet_around(tx, ty))
	_refresh_or_queue(changed, true, refresh)


## Clears the trees, rocks and bushes standing on world tile ([param tx], [param ty]) for
## ground work, and returns what they gave (resource type -> count).
func clear_tile(tx: int, ty: int) -> Dictionary:
	var c := Vector2i(int(floor(float(tx) / float(CHUNK_SIZE))), int(floor(float(ty) / float(CHUNK_SIZE))))
	var cc: Vector2i = _canon_chunk(c)
	# make sure the chunk's saved data exists, then find the resources inside the tile's rectangle
	if not saved_chunks.has(cc):
		saved_chunks[cc] = _generate_chunk_data(cc, _chunk_fields(c))
	var origin := Vector2(c.x * CHUNK_SIZE * TILE_PX, c.y * CHUNK_SIZE * TILE_PX)
	var rect := Rect2(Vector2(tx * TILE_PX - 4, ty * TILE_PX - 4), Vector2(TILE_PX + 8, TILE_PX + 8))
	var got: Dictionary = {}
	var gone: Dictionary = {}
	var res_list: Array = saved_chunks[cc]["resources"]
	for i in range(res_list.size() - 1, -1, -1):
		if rect.has_point(origin + (res_list[i]["pos"] as Vector2)):
			var t: String = str(res_list[i]["type"])
			got[t] = int(got.get(t, 0)) + 1
			gone[str(res_list[i]["uid"])] = true
			res_list.remove_at(i)
	if not gone.is_empty():
		# free the matching live nodes (group "gatherable", see ResourceNode.gd)
		for n in get_tree().get_nodes_in_group("gatherable"):
			if is_instance_valid(n) and gone.has(str(n.get_meta("resource_uid", ""))):
				n.queue_free()
	return got


## [method clear_tile] for many tiles at once (a village laying a street or a lot): one
## pass over each chunk's saved resources and one over the live nodes. Returns what they
## gave (resource type -> count).
func clear_tiles(tiles: Array) -> Dictionary:
	var want: Dictionary = {}
	var chunks: Dictionary = {}
	for t in tiles:
		want[t] = true
		# a resource up to 4 px over the edge of a tile counts as on it (as clear_tile)
		for o in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
			var n: Vector2i = (t as Vector2i) + o
			chunks[Vector2i(int(floor(float(n.x) / float(CHUNK_SIZE))), int(floor(float(n.y) / float(CHUNK_SIZE))))] = true
	var got: Dictionary = {}
	var gone: Dictionary = {}
	for c in chunks:
		var cc: Vector2i = _canon_chunk(c)
		if not saved_chunks.has(cc):
			saved_chunks[cc] = _generate_chunk_data(cc, _chunk_fields(c))
		var origin := Vector2(c.x * CHUNK_SIZE * TILE_PX, c.y * CHUNK_SIZE * TILE_PX)
		var res_list: Array = saved_chunks[cc]["resources"]
		for i in range(res_list.size() - 1, -1, -1):
			var p: Vector2 = origin + (res_list[i]["pos"] as Vector2)
			var hit: bool = false
			for o2 in [Vector2(-4, -4), Vector2(4, -4), Vector2(-4, 4), Vector2(4, 4)]:
				var q: Vector2 = p + o2
				if want.has(Vector2i(int(floor(q.x / float(TILE_PX))), int(floor(q.y / float(TILE_PX))))):
					hit = true
					break
			if hit:
				var kind: String = str(res_list[i]["type"])
				got[kind] = int(got.get(kind, 0)) + 1
				gone[str(res_list[i]["uid"])] = true
				res_list.remove_at(i)
	if not gone.is_empty():
		for n2 in get_tree().get_nodes_in_group("gatherable"):
			if is_instance_valid(n2) and gone.has(str(n2.get_meta("resource_uid", ""))):
				n2.queue_free()
	return got


## Clears trees, rocks and bushes within [param radius] of [param center] (a village grown
## into a town needs room for its plaza and halls). Returns how many were taken.
func clear_area(center: Vector2, radius: float) -> int:
	# chunks within the radius; each chunk's saved resources are tested by distance to [param center]
	var span: int = int(ceil(radius / float(CHUNK_SIZE * TILE_PX))) + 1
	var c0 := Vector2i(int(floor(center.x / float(CHUNK_SIZE * TILE_PX))), int(floor(center.y / float(CHUNK_SIZE * TILE_PX))))
	var gone: Dictionary = {}
	for cy in range(c0.y - span, c0.y + span + 1):
		for cx in range(c0.x - span, c0.x + span + 1):
			var c := Vector2i(cx, cy)
			var cc: Vector2i = _canon_chunk(c)
			if not saved_chunks.has(cc):
				saved_chunks[cc] = _generate_chunk_data(cc, _chunk_fields(c))
			var origin := Vector2(c.x * CHUNK_SIZE * TILE_PX, c.y * CHUNK_SIZE * TILE_PX)
			var res_list: Array = saved_chunks[cc]["resources"]
			for i in range(res_list.size() - 1, -1, -1):
				if (origin + (res_list[i]["pos"] as Vector2)).distance_to(center) < radius:
					gone[str(res_list[i]["uid"])] = true
					res_list.remove_at(i)
	if not gone.is_empty():
		for n in get_tree().get_nodes_in_group("gatherable"):
			if is_instance_valid(n) and gone.has(str(n.get_meta("resource_uid", ""))):
				n.queue_free()
	return gone.size()


## The ground every building near [param at] (within [param radius]) covers: standing
## buildings, the player's saved ones in chunks not loaded, and village buildings.
func building_footprints(at: Vector2, radius: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	# loaded buildings (group "buildings")
	for n in get_tree().get_nodes_in_group("buildings"):
		if n is Node2D and is_instance_valid(n) and not n.is_queued_for_deletion() and "building_id" in n \
				and (n as Node2D).global_position.distance_to(at) < radius + 300.0:
			# -> VillageDiplomacyManager.gd: footprint(building_id) gives the building's blocked rectangle
			var fp: Rect2 = VillageDiplomacyManager.footprint(str(n.building_id))
			out.append(Rect2((n as Node2D).global_position + fp.position, fp.size))
	# buildings saved in chunks that are not loaded
	var span: int = int(ceil((radius + 300.0) / float(CHUNK_SIZE * TILE_PX)))
	var c0 := Vector2i(int(floor(at.x / float(CHUNK_SIZE * TILE_PX))), int(floor(at.y / float(CHUNK_SIZE * TILE_PX))))
	for cy in range(c0.y - span, c0.y + span + 1):
		for cx in range(c0.x - span, c0.x + span + 1):
			var c := Vector2i(cx, cy)
			if active_chunks.has(c):
				continue
			var data: Dictionary = saved_chunks.get(_canon_chunk(c), {})
			var origin := Vector2(c.x * CHUNK_SIZE * TILE_PX, c.y * CHUNK_SIZE * TILE_PX)
			for b in data.get("buildings", []):
				var fp2: Rect2 = VillageDiplomacyManager.footprint(str(b["id"]))
				out.append(Rect2(origin + (b["pos"] as Vector2) + fp2.position, fp2.size))
	return out


## A village's own saved record (its stores, what it has built), kept with the chunk at
## [param world_pos] so it is saved with the world. Created empty on first use.
func village_store(world_pos: Vector2) -> Dictionary:
	var c := Vector2i(int(floor(world_pos.x / float(CHUNK_SIZE * TILE_PX))), int(floor(world_pos.y / float(CHUNK_SIZE * TILE_PX))))
	var cc: Vector2i = _canon_chunk(c)
	if not saved_chunks.has(cc):
		saved_chunks[cc] = _generate_chunk_data(cc, _chunk_fields(c))
	if not saved_chunks[cc].has("growth"):
		saved_chunks[cc]["growth"] = {}
	return saved_chunks[cc]["growth"]


## A copy of chunk [param codes] where worked tiles are not open ground, so no wild grass
## is drawn growing out of a ditch or a field.
func _codes_without_edited(codes: PackedByteArray, data: Dictionary) -> PackedByteArray:
	var ed: Dictionary = data.get("edits", {})
	if ed.is_empty():
		return codes
	var out: PackedByteArray = codes.duplicate()
	for lt in ed:
		if str((ed[lt] as Dictionary).get("k", "")) != "gundukan":   # grass grows on a heap
			out[((lt as Vector2i).y + 1) * 18 + (lt as Vector2i).x + 1] = 99
	return out


## Why earth cannot be heaped on tile ([param tx], [param ty]); "" when it can. The heap
## and the earth bank it throws over the tile below are solid: nobody may stand there, no
## building, and it must not slide into water.
func _mound_blocked(tx: int, ty: int) -> String:
	var face := Rect2(Vector2(tx * TILE_PX, ty * TILE_PX), Vector2(TILE_PX, TILE_PX * 2))
	for oy in range(1, 2):
		if natural_code(tx, ty + oy) in TerrainEdits.WATER_CODES:
			return "Timbunan akan longsor ke air di bawahnya."
	# nobody (player, villagers, animals) may stand where the heap's bank will fall
	for g in ["player", "npc", "fauna"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node2D and face.grow(4).has_point((n as Node2D).global_position):
				return "Mundur dulu: lereng timbunan akan menutup tempat berdiri." if g == "player" else "Ada yang berdiri di bawah timbunan."
	# a building at the foot of the heap blocks it
	for fp in building_footprints(face.get_center(), 200.0):
		if fp.intersects(face):
			return "Lereng timbunan akan menimpa bangunan."
	return ""


## True when a tree, rock, bush or building stands on world tile ([param tx], [param ty]):
## standing nodes where the chunk is loaded, the chunk's saved resources where it is not.
func _tile_occupied(tx: int, ty: int) -> bool:
	var rect := Rect2(Vector2(tx * TILE_PX - 4, ty * TILE_PX - 4), Vector2(TILE_PX + 8, TILE_PX + 8))
	for fp in building_footprints(rect.get_center(), 400.0):
		if fp.intersects(rect):
			return true
	var c := Vector2i(int(floor(float(tx) / float(CHUNK_SIZE))), int(floor(float(ty) / float(CHUNK_SIZE))))
	if active_chunks.has(c):
		for n in get_tree().get_nodes_in_group("gatherable"):
			if n is Node2D and is_instance_valid(n) and not n.is_queued_for_deletion() and rect.has_point((n as Node2D).global_position):
				return true
		return false
	var data: Dictionary = saved_chunks.get(_canon_chunk(c), {})
	var origin := Vector2(c.x * CHUNK_SIZE * TILE_PX, c.y * CHUNK_SIZE * TILE_PX)
	for r in data.get("resources", []):
		if rect.has_point(origin + (r["pos"] as Vector2)):
			return true
	return false


## Work out again which ditches connected to ([param tx], [param ty]) hold water; returns
## the tiles whose water changed.
func _rewet_around(tx: int, ty: int) -> Array[Vector2i]:
	var ditches: Dictionary = {}
	var queue: Array[Vector2i] = []
	# flood fill over connected ditch tiles (capped at 4096)
	for t in [Vector2i(tx, ty), Vector2i(tx + 1, ty), Vector2i(tx - 1, ty), Vector2i(tx, ty + 1), Vector2i(tx, ty - 1)]:
		if str(edit_at_tile(t.x, t.y).get("k", "")) == "parit" and not ditches.has(t):
			ditches[t] = true
			queue.append(t)
	while not queue.is_empty() and ditches.size() < 4096:
		var t: Vector2i = queue.pop_back()
		for n in [t + Vector2i.LEFT, t + Vector2i.RIGHT, t + Vector2i.UP, t + Vector2i.DOWN]:
			if not ditches.has(n) and str(edit_at_tile(n.x, n.y).get("k", "")) == "parit":
				ditches[n] = true
				queue.append(n)
	# -> TerrainEdits.gd: wet_ditches decides which ditches connect to water
	var wet: Dictionary = TerrainEdits.wet_ditches(ditches, func(t: Vector2i) -> bool:
		return natural_code(t.x, t.y) in TerrainEdits.WATER_CODES)
	var changed: Array[Vector2i] = []
	# update the water flag of the ditches whose wetness changed
	for t in ditches:
		var e: Dictionary = edit_at_tile(t.x, t.y).duplicate()
		if bool(e.get("w", false)) != wet.has(t):
			e["w"] = wet.has(t)
			_set_edit(t.x, t.y, e)
			changed.append(t)
	return changed


## Redraw the edits of the loaded chunks that hold or border [param tiles]. With
## [param reload] the chunk of the first tile is loaded again (its wild grass goes).
func _refresh_edited_tiles(tiles: Array[Vector2i], reload: bool = false) -> void:
	# chunks that hold or border the changed tiles
	var chunks: Dictionary = {}
	for t in tiles:
		for o in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var tt: Vector2i = t + o
			chunks[Vector2i(int(floor(float(tt.x) / float(CHUNK_SIZE))), int(floor(float(tt.y) / float(CHUNK_SIZE))))] = true
	var own_chunk := Vector2i(int(floor(float(tiles[0].x) / float(CHUNK_SIZE))), int(floor(float(tiles[0].y) / float(CHUNK_SIZE))))
	for c in chunks:
		if not active_chunks.has(c):
			continue
		if reload and c == own_chunk:
			_unload_chunk(c)
			_load_or_generate_chunk(c)
		else:
			_build_edit_layer(active_chunks[c], saved_chunks.get(_canon_chunk(c), {}), c)


## Saplings old enough become trees (rules.json "terrain_edits".bibit.grow_days): the edit
## goes and a tree resource takes its place in chunk [param cc]'s saved data.
func _mature_saplings(cc: Vector2i, data: Dictionary, f: Dictionary) -> void:
	var ed: Dictionary = data.get("edits", {})
	if ed.is_empty():
		return
	var d: Dictionary = TerrainEdits.def("bibit", Rulesets.rules().get("terrain_edits", {}))
	var day: int = GameManager.game_day()
	var biomes: PackedByteArray = f["biome"]
	# a sapling that is old enough (TerrainEdits.sapling_grown) leaves a tree resource in the chunk data
	for lt in ed.keys():
		var e: Dictionary = ed[lt]
		if str(e.get("k", "")) != "bibit" or not TerrainEdits.sapling_grown(e, day, d):
			continue
		var b: int = biomes[((lt as Vector2i).y + 1) * 18 + (lt as Vector2i).x + 1]
		# tree variant by biome: 2 banyan (tropics), 1 pine (cold), 0 oak
		var variant: int = 2 if b in [WorldGen.TROPICAL, WorldGen.RAINFOREST] else (1 if b in [WorldGen.TAIGA, WorldGen.TUNDRA] else 0)
		(data["resources"] as Array).append({
			"uid": "tanam_%d_%d_%d_%d" % [cc.x, cc.y, (lt as Vector2i).x * 100 + (lt as Vector2i).y, int(e.get("d", 0))],
			"type": "kayu",
			"pos": Vector2(float((lt as Vector2i).x * TILE_PX) + 8.0, float((lt as Vector2i).y * TILE_PX) + 12.0),
			"variant": variant,
			"scale": Vector2(0.95, 1.0),
		})
		ed.erase(lt)
	if ed.is_empty():
		_edit_chunks.erase(cc)


## Draw the edits of chunk data [param data] on [param chunk_node]: ground marks under
## everything (ditches, mounds, tilled soil), crops and saplings y-sorted with the rest.
func _build_edit_layer(chunk_node: Node2D, data: Dictionary, c_coord: Vector2i) -> void:
	# remove the old layer, then rebuild it from the saved edits
	var old: Node = chunk_node.get_node_or_null("EditLayer")
	if old != null:
		chunk_node.remove_child(old)
		old.queue_free()
	var ed: Dictionary = data.get("edits", {})
	if ed.is_empty():
		return
	# one Node2D layer holds every ground mark and plant of this chunk, y-sorted with the rest of the world
	var layer := Node2D.new()
	layer.name = "EditLayer"
	layer.y_sort_enabled = true
	chunk_node.add_child(layer)
	var own: Variant = Rulesets.rules().get("terrain_edits", {})
	var day: int = GameManager.game_day()
	var base_wx: int = c_coord.x * CHUNK_SIZE
	var base_wy: int = c_coord.y * CHUNK_SIZE
	var city: Dictionary = CityPlan.current()
	for lt in ed:
		var e: Dictionary = ed[lt]
		var kind: String = str(e.get("k", ""))
		var tx: int = base_wx + (lt as Vector2i).x
		var ty: int = base_wy + (lt as Vector2i).y
		# mask: bit 0 N, 1 E, 2 S, 3 W set when the neighbour tile has the same work, so lines and blocks join
		var mask: int = 0
		for i in 4:
			var n: Vector2i = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][i]
			var nk: String = str(edit_at_tile(tx + n.x, ty + n.y).get("k", ""))
			# mounds stay separate heaps: joined they read as a log
			# a ditch runs on into water and into the field it waters
			# a road runs on onto its bridge and the bridge onto the road
			if (nk == kind and kind != "gundukan") or (kind == "parit" and (nk == "ladang" or natural_code(tx + n.x, ty + n.y) in TerrainEdits.WATER_CODES)) \
					or (kind == "jalan" and nk == "jembatan") or (kind == "jembatan" and nk == "jalan"):
				mask |= 1 << i
		# ditches and roads that meet in a block fill it: the corner between two joined
		# sides is dug too when the diagonal tile is the same work (NE=16 SE=32 SW=64 NW=128)
		if kind == "parit" or kind == "jalan":
			for q in 4:
				var a: int = 1 << q
				var b: int = 1 << ((q + 1) % 4)
				var dg: Vector2i = [Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)][q]
				if (mask & a) and (mask & b) and str(edit_at_tile(tx + dg.x, ty + dg.y).get("k", "")) == kind:
					mask |= 16 << q
		# stable variant 0..3 for the art, and the tile center in chunk-local pixels
		var seed: int = int(PixelArtFactory._hash2d(tx, ty, world_seed + 77) * 4.0)
		var centre := Vector2(float((lt as Vector2i).x * TILE_PX) + 8.0, float((lt as Vector2i).y * TILE_PX) + 8.0)
		if kind == "gundukan":
			continue   # the heap is the land itself now: drawn by the terrain and its cliff
		# a city's streets: asphalt lanes, sidewalks with kerbs and lamps, the railway
		if kind == "trotoar" or kind == "rel" or (kind == "jalan" and e.has("ln") and GameManager.current_era >= int(city["asphalt_era"])):
			_draw_street_tile(layer, e, kind, tx, ty, mask, seed, centre, city)
			continue
		# ground mark art; -> TerrainEditArt.gd builds the texture for kind, join mask, wetness and variant
		var ground := Sprite2D.new()
		var paint_kind: String = kind
		# from the stone-road era every road is laid in stone
		if kind == "jalan" and GameManager.current_era >= int(VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))["stone_road_era"]):
			paint_kind = "jalan_batu"
		# a bridge's planks lie across its road: "ax" bit 1 a north-south road, bit 2 east-west
		elif kind == "jembatan":
			paint_kind = "jembatan_h" if int(e.get("ax", 1)) == 2 else "jembatan_v"
		ground.texture = TerrainEditArt.ground(paint_kind, mask, bool(e.get("w", false)), seed)
		ground.scale = Vector2.ONE / float(TerrainEditArt.ART)
		ground.position = centre
		ground.z_index = -9
		ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		layer.add_child(ground)
		# plant sprite: crop stage, sapling or fence post
		var stage: int = -1
		if kind == "ladang":
			stage = TerrainEdits.crop_stage(e, day, TerrainEdits.def("ladang", own))
		elif kind == "bibit":
			stage = 0
		elif kind == "pagar":
			stage = mask
		if stage >= 0:
			var plant := Sprite2D.new()
			plant.texture = TerrainEditArt.plant(kind, stage, seed)
			plant.centered = false
			plant.scale = Vector2.ONE / float(TerrainEditArt.ART)
			plant.offset = Vector2(-plant.texture.get_width() * 0.5, -plant.texture.get_height())
			plant.position = centre + Vector2(0, 8)
			plant.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			layer.add_child(plant)


## Draws one city street tile of edit [param e] ([param kind] "jalan" in the asphalt era,
## "trotoar" or "rel") at [param centre] in [param layer]: an asphalt lane with its
## markings (a zebra crossing where the lane meets a crossroads), a sidewalk with a kerb
## on its road sides and a street lamp every "lamp_every" tiles, or a railway track.
func _draw_street_tile(layer: Node2D, e: Dictionary, kind: String, tx: int, ty: int, mask: int, seed: int, centre: Vector2, city: Dictionary) -> void:
	var tex: Texture2D
	var road_kinds: Array[String] = ["jalan", "jembatan", "rel"]
	if kind == "jalan":
		var ax: int = int(e.get("ax", 3))
		var zebra: bool = false
		if ax == 1 or ax == 2:
			var along: Array = [Vector2i(0, -1), Vector2i(0, 1)] if ax == 1 else [Vector2i(-1, 0), Vector2i(1, 0)]
			for d in along:
				if int(edit_at_tile(tx + d.x, ty + d.y).get("ax", 0)) == 3:
					zebra = true
		tex = TerrainEditArt.street("aspal", 0, ax, int(e.get("ln", -1)), zebra, seed)
	elif kind == "trotoar":
		var road: int = 0
		for i in 4:
			var n: Vector2i = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][i]
			if str(edit_at_tile(tx + n.x, ty + n.y).get("k", "")) in road_kinds:
				road |= 1 << i
		tex = TerrainEditArt.street("trotoar", road, 0, 0, false, seed)
		# a lamp on the kerb, every few tiles along the street
		var every: int = maxi(2, int(city["lamp_every"]))
		if road != 0 and posmod(tx + ty, every) == 0 and GameManager.current_era >= int(city["sidewalk_era"]):
			_street_lamp(layer, centre, road, city)
	else:
		tex = TerrainEditArt.street("rel", mask, 0, 1 if bool(e.get("x", false)) else 0, false, seed)
	var ground := Sprite2D.new()
	ground.texture = tex
	ground.scale = Vector2.ONE / float(TerrainEditArt.ART)
	ground.position = centre
	ground.z_index = -9
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layer.add_child(ground)


## A street lamp standing at the road edge of a sidewalk tile ([param road] the sides where
## the road is): gas before "electric_era", electric after; its lit glass and a soft glow
## are shown after dark (group "city_glow", turned on and off by CityTraffic.gd).
func _street_lamp(layer: Node2D, centre: Vector2, road: int, city: Dictionary) -> void:
	var style: int = 1 if GameManager.current_era >= int(city["electric_era"]) else 0
	var off := Vector2.ZERO
	if road & 1: off.y = -6.0
	if road & 4: off.y = 6.0
	if road & 8: off.x = -6.0
	if road & 2: off.x = 6.0
	var lamp := Sprite2D.new()
	lamp.texture = TerrainEditArt.lamp(style, false)
	lamp.centered = false
	lamp.scale = Vector2.ONE / float(TerrainEditArt.ART)
	lamp.offset = Vector2(-12.0, -96.0)
	lamp.flip_h = bool(road & 8)
	lamp.position = centre + off
	lamp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layer.add_child(lamp)
	var lit := Sprite2D.new()
	lit.texture = TerrainEditArt.lamp(style, true)
	lit.centered = false
	lit.offset = lamp.offset
	lit.flip_h = lamp.flip_h
	lit.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	lit.visible = false
	lit.add_to_group("city_glow")
	lamp.add_child(lit)
	var halo := Sprite2D.new()
	halo.texture = _glow_tex()
	# in the lamp's texels (its foot at 0, 0): the electric head out on its arm, the gas lantern on top
	halo.position = Vector2((7.0 if style == 1 else 0.0) * (-1.0 if lamp.flip_h else 1.0), -85.0 if style == 1 else -74.0)
	halo.scale = Vector2(2.4, 2.4)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	halo.material = mat
	halo.visible = false
	halo.add_to_group("city_glow")
	lamp.add_child(halo)


## A soft round glow (additive), shared by street lamps and lit windows.
static var _glow: ImageTexture = null
static func _glow_tex() -> ImageTexture:
	if _glow == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var d: float = Vector2(x - 31.5, y - 31.5).length() / 32.0
				var a: float = clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1.0, 0.82, 0.5, a * a * 0.55))
		_glow = ImageTexture.create_from_image(img)
	return _glow


## As days pass, the edits of loaded chunks are redrawn so crops grow; a chunk where a
## sapling has become a tree is loaded again so the tree stands there.
func _tick_edits_daily() -> void:
	var day: int = GameManager.game_day()
	if day == _edit_day:
		return
	_edit_day = day
	if _edit_chunks.is_empty() or posmod(day, 5) != 0:
		return
	var sap: Dictionary = TerrainEdits.def("bibit", Rulesets.rules().get("terrain_edits", {}))
	for c in active_chunks.keys():
		var cc: Vector2i = _canon_chunk(c)
		if not _edit_chunks.has(cc):
			continue
		var data: Dictionary = saved_chunks[cc]
		var grown: bool = false
		for e in (data.get("edits", {}) as Dictionary).values():
			if str(e.get("k", "")) == "bibit" and TerrainEdits.sapling_grown(e, day, sap):
				grown = true
				break
		if grown:
			_unload_chunk(c)
			_load_or_generate_chunk(c)
		else:
			_build_edit_layer(active_chunks[c], data, c)
