extends Node2D

# ============================================================================
# DUNIA BERBATAS & MELINGKAR (torus)
#  - Koordinat tile: -16000 .. 15999 pada X dan Y. Melewati tepi = muncul di sisi seberang.
#  - Y = lintang: Y=0 khatulistiwa (tropis), |Y| mendekati 16000 = kutub.
#  - Tata letak benua/bioma/elevasi dibuat WorldGen (makro + pantai fraktal), detail tanah dibuat di sini.
#  - Posisi fisik pemain tidak pernah di-teleport: chunk diberi kunci "tak terbungkus"
#    (agar mulus), sedangkan isi/penyimpanannya memakai koordinat kanonik (terbungkus).
# ============================================================================

const CHUNK_SIZE: int = 16       # 16x16 tile per chunk (256x256 px)
const TILE_PX: int = 16
const LOAD_RADIUS: int = 3       # 7x7 chunk menutup seluruh layar
const UNLOAD_RADIUS: int = 4
const SAVE_PATH: String = "user://infinite_world.dat"
const SAVE_VERSION: int = 6
const HOME_VILLAGE_CLEAR_RADIUS: float = 320.0         # area lapang di Desa Utama (titik awal pemain)
const NEIGHBOR_VILLAGE_CLEAR_RADIUS: float = 280.0     # area lapang di tiap Desa Tetangga
const VILLAGE_REGION_CHUNKS: int = 25                  # 2000 chunk / 25 = 80 region per sumbu
const VILLAGE_REGION_MARGIN: int = 6
const MIN_DISTANCE_FROM_HOME_PX: float = 4800.0        # minimal 300 meter dari Desa Utama
const MIN_DISTANCE_BETWEEN_VILLAGES_PX: float = 5600.0

const WORLD_TILES: int = 32000
const WORLD_HALF: int = 16000
const EX_W: int = 18             # grid elevasi: x -1..16
const EX_H: int = 23             # grid elevasi: y -5..17
const FORD_KX: float = TAU * 331.0 / 32000.0   # periodik tepat terhadap lebar dunia
const FORD_KY: float = TAU * 277.0 / 32000.0

# ID tanah (urutan angka = prioritas gambar; semakin besar menimpa yang kecil)
const G_NONE: int = 0
const G_BEACH: int = 1
const G_DESERT: int = 2
const G_BADLANDS: int = 3
const G_MEADOW: int = 4
const G_ROCK: int = 5
const G_SNOW: int = 6
const G_TUNDRA: int = 7
const G_TAIGA: int = 8
const G_FOREST: int = 9
const G_JUNGLE: int = 10
const G_RAIN: int = 11
# baris atlas untuk tiap tanah (lihat BiomeArt)
const GROUND_ROW: Dictionary = { 1: 5, 2: 14, 3: 15, 4: 6, 5: 21, 6: 20, 7: 19, 8: 18, 9: 7, 10: 16, 11: 17 }

var world_seed: int = 20260513
var gen: WorldGen
var noise_river := FastNoiseLite.new()
var noise_ramp := FastNoiseLite.new()
var noise_ford := FastNoiseLite.new()
var noise_patch := FastNoiseLite.new()

var _initial_chunks_pending: Array[Vector2i] = []
var _initial_chunks_total: int = 0

var tile_set: TileSet
## Texels per world pixel of the ground atlas (see _setup_tileset).
var _tile_art: int = 1
var active_chunks: Dictionary = {}   # Vector2i (tak terbungkus) -> Node2D
var saved_chunks: Dictionary = {}    # Vector2i (kanonik) -> Dictionary
var water_cells: Dictionary = {}     # Vector2i -> true
var bridge_cells: Dictionary = {}
var _code_cache: Dictionary = {}     # tile tak terbungkus -> kode medan
var _village_cache: Dictionary = {}

var water_anim_frame: int = 0
var water_anim_timer: float = 0.0
var autosave_timer: float = 0.0
var last_player_chunk := Vector2i(999999, 999999)

var coord_label: Label
var _chunk_load_queue: Array[Vector2i] = []
var _last_hud_tx: int = 999999
var _last_hud_ty: int = 999999
var _last_hud_moving: bool = false


func _ready() -> void:
	for existing_wm in get_tree().get_nodes_in_group("world_manager"):
		if is_instance_valid(existing_wm) and not existing_wm.is_queued_for_deletion():
			queue_free()
			return

	add_to_group("world_manager")
	y_sort_enabled = true
	GameManager.is_in_world = true

	var world_root: Node = get_parent() if (get_parent() and get_parent() != get_tree().root) else self
	if world_root is Node2D:
		(world_root as Node2D).y_sort_enabled = true

	_disable_legacy_tilemaps(world_root)

	world_seed = GameManager.world_seed
	if GameManager.has_pending_load:
		saved_chunks = GameManager.pending_chunks_data.duplicate(true)
		GameManager.has_pending_load = false
	else:
		saved_chunks = {}

	_setup_noises()
	_ensure_spawn()
	_build_population()
	_setup_tileset()
	_setup_coordinate_hud()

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

	var start_pos: Vector2 = GameManager.saved_player_pos
	if GameManager.defer_initial_chunks:
		_prepare_initial_chunk_queue(start_pos)
	else:
		_update_chunks_around(start_pos)
		call_deferred("_apply_loaded_player_position")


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


func _apply_loaded_player_position() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not player:
		return
	if GameManager.saved_player_pos != Vector2.ZERO:
		player.global_position = GameManager.saved_player_pos
		_update_chunks_around(player.global_position)
	else:
		_ensure_player_safe_spawn()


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


func get_initial_chunk_counts() -> Vector2i:
	var done: int = maxi(0, _initial_chunks_total - _initial_chunks_pending.size())
	return Vector2i(done, maxi(1, _initial_chunks_total))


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


func _ensure_player_safe_spawn() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not player:
		return
	var tx: int = int(floor(player.global_position.x / float(TILE_PX)))
	var ty: int = int(floor(player.global_position.y / float(TILE_PX)))
	var code: int = _classify_tile(tx, ty)
	if code in [4, 5, 6, 7, 8, 9, 11, 12]:
		player.global_position = GameManager.spawn_pos
		_update_chunks_around(GameManager.spawn_pos)


func _exit_tree() -> void:
	pass


func get_spawn_pos() -> Vector2:
	return GameManager.spawn_pos


func export_chunks_data() -> Dictionary:
	return saved_chunks.duplicate(true)


func import_chunks_data(new_chunks: Dictionary, new_seed: int) -> void:
	world_seed = new_seed
	_setup_noises()
	for c_coord in active_chunks.keys():
		active_chunks[c_coord].queue_free()
	active_chunks.clear()
	water_cells.clear()
	_code_cache.clear()
	_village_cache.clear()
	_chunk_load_queue.clear()
	saved_chunks = new_chunks.duplicate(true)

	var player := get_tree().get_first_node_in_group("player") as Node2D
	var target_pos: Vector2 = GameManager.saved_player_pos
	if player:
		player.global_position = target_pos
	_update_chunks_around(target_pos)


# ============================== KOORDINAT MELINGKAR ==============================
func _canon_chunk(c: Vector2i) -> Vector2i:
	return Vector2i(WorldGen.wrap_chunk(c.x), WorldGen.wrap_chunk(c.y))


# ============================== SETUP NOISE ==============================
func _mk_noise(s: int, freq: float, octaves: int, gain: float = 0.5) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = s
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_gain = gain
	return n


func _setup_noises() -> void:
	# Elevasi, pantai, pulau, dan bioma ada di WorldGen; di sini hanya noise detail tanah.
	noise_river = _mk_noise(world_seed + 7331, 0.0028, 2)
	noise_ramp = _mk_noise(world_seed + 9001, 0.045, 1)
	noise_ford = _mk_noise(world_seed + 9101, 0.016, 1)
	noise_patch = _mk_noise(world_seed + 5151, 0.012, 2)
	gen = WorldGen.get_for_seed(world_seed)
	_village_cache.clear()
	_code_cache.clear()


# ============================== TITIK AWAL ACAK ==============================
func _ensure_spawn() -> void:
	if not GameManager.spawn_pending:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var chosen := Vector2i.ZERO
	for _a in range(60):
		var t: Vector2i = gen.pick_spawn_candidate(rng)
		if _spawn_tile_ok(t):
			chosen = t
			break
	GameManager.spawn_pos = Vector2(float(chosen.x * TILE_PX) + 8.0, float(chosen.y * TILE_PX) + 8.0)
	GameManager.saved_player_pos = GameManager.spawn_pos
	GameManager.spawn_pending = false


## Everyone who exists from the start (WorldPopulation), from every village site of the
## map. Built once per world; a loaded world builds the same people from its seed.
func _build_population() -> void:
	var pop: WorldPopulation = GameManager.population
	if pop != null and pop.world_seed == world_seed:
		return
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
	var home_t := Vector2i(int(floor(GameManager.spawn_pos.x / float(TILE_PX))), int(floor(GameManager.spawn_pos.y / float(TILE_PX))))
	var t0: int = Time.get_ticks_msec()
	GameManager.population = WorldPopulation.build(world_seed, sites,
		{"tile": home_t, "pos": GameManager.spawn_pos, "biome": _get_biome_name_at(home_t.x, home_t.y)},
		{"name": GameManager.player_name, "look": GameManager.player_appearance, "age": GameManager.get_chief_age()})
	print("[WorldPopulation] %s in %d ms" % [str(GameManager.population.stats()), Time.get_ticks_msec() - t0])


func _region_of_chunk(cc: Vector2i) -> Vector2i:
	return Vector2i(int(floor(float(cc.x + 1000) / float(VILLAGE_REGION_CHUNKS))),
		int(floor(float(cc.y + 1000) / float(VILLAGE_REGION_CHUNKS))))


func _spawn_tile_ok(t: Vector2i) -> bool:
	var probes: Array[Vector2i] = [Vector2i(0, 0), Vector2i(12, 0), Vector2i(-12, 0), Vector2i(0, 12), Vector2i(0, -12)]
	for p in probes:
		var code: int = _classify_tile(t.x + p.x, t.y + p.y)
		if not (code in [0, 1, 3]):
			return false
	return true


# ============================== TILESET ==============================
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
	# tanah bioma baru (baris 14..21): bentuk mask 1..15 + 4 variasi
	for row in range(14, 22):
		for col in range(1, 20):
			atlas_src.create_tile(Vector2i(col, row))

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


func _calc_dual_mask(wx: int, wy: int, pred: Callable) -> int:
	var m: int = 0
	if pred.call(wx - 1, wy - 1): m |= 1
	if pred.call(wx,     wy - 1): m |= 2
	if pred.call(wx - 1, wy    ): m |= 4
	if pred.call(wx,     wy    ): m |= 8
	return m


func _setup_coordinate_hud() -> void:
	var old_layer := get_node_or_null("CoordHUDLayer")
	if old_layer:
		old_layer.queue_free()


# ============================== LOOP ==============================
func _process(_delta: float) -> void:
	if GameManager.defer_initial_chunks:
		return

	# Muat 1 chunk terdekat per frame (generasi terrain lebih berat; tetap cukup cepat untuk berjalan kaki)
	var loaded_this_frame: int = 0
	while not _chunk_load_queue.is_empty() and loaded_this_frame < 1:
		var next_c: Vector2i = _chunk_load_queue.pop_front()
		if not active_chunks.has(next_c):
			_load_or_generate_chunk(next_c)
			loaded_this_frame += 1

	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		var pos: Vector2 = player.global_position
		EnvironmentFX.update_wind(pos)
		var tx: int = int(floor(pos.x / float(TILE_PX)))
		var ty: int = int(floor(pos.y / float(TILE_PX)))
		var cx: int = int(floor(float(tx) / float(CHUNK_SIZE)))
		var cy: int = int(floor(float(ty) / float(CHUNK_SIZE)))
		var p_chunk := Vector2i(cx, cy)

		if p_chunk != last_player_chunk:
			last_player_chunk = p_chunk
			_update_chunks_around(pos)

		var status_str: String = "Diam"
		if "sedang_aksi" in player and player.sedang_aksi:
			status_str = "Mengumpulkan"
		elif "velocity" in player and player.velocity.length() > 1.0:
			status_str = "Berjalan"

		if tx != _last_hud_tx or ty != _last_hud_ty or status_str != str(_last_hud_moving):
			_last_hud_tx = tx
			_last_hud_ty = ty
			_last_hud_moving = (status_str != "Diam")
			var bioma_nama: String = _get_biome_name_at(tx, ty)
			# Koordinat yang ditampilkan selalu terbungkus: -16000..15999
			var wtx: int = WorldGen.wrap_tile(tx)
			var wty: int = WorldGen.wrap_tile(ty)
			var hud_text: String = "Pos: X: %d, Y: %d  |  Chunk: [%d, %d]  |  Bioma: %s\nTokoh: %s  |  Status: %s  |  Seed: %d" % [
				wtx, wty, WorldGen.wrap_chunk(cx), WorldGen.wrap_chunk(cy), bioma_nama,
				GameManager.player_name, status_str, world_seed
			]
			var hud_node := get_tree().get_first_node_in_group("hud")
			if hud_node and hud_node.has_method("set_coord_text"):
				hud_node.set_coord_text(hud_text)


# ============================== ELEVASI & MEDAN ==============================
# Elevasi pada tile (tak terbungkus). Dipertahankan untuk skrip lain.
func _eval_elevation(wx: int, wy: int) -> float:
	var cx_f: float = float(posmod(wx + WORLD_HALF, WORLD_TILES))
	var cy_f: float = float(posmod(wy + WORLD_HALF, WORLD_TILES))
	return gen.elevation(cx_f, cy_f)


func _is_shallow_river(cx_i: int, cy_i: int) -> bool:
	var ford: float = sin(float(cx_i) * FORD_KX + float(cy_i) * FORD_KY) + WorldGen.pn(noise_ford, float(cx_i), float(cy_i))
	return ford > -0.35


func _is_ramp(cx_i: int, cy_i: int) -> bool:
	return WorldGen.pn(noise_ramp, float(cx_i), float(cy_i)) > 0.48


# Bioma darat pada tile kanonik (dihitung kontinu dari lintang, kelembapan, pegunungan).
func _biome_tile(cx_i: int, cy_i: int) -> int:
	return gen.biome_at_tile(float(cx_i), float(cy_i))


# Mengembalikan (tanah | kode << 8) untuk tile darat biasa pada bioma tertentu.
func _base_land(b: int, pt: float, lat: float) -> int:
	if b == WorldGen.TEMPERATE:
		return G_MEADOW if pt > 0.45 else (G_FOREST | (1 << 8))
	if b == WorldGen.GRASSLAND:
		return (G_FOREST | (1 << 8)) if pt < -0.55 else G_MEADOW
	if b == WorldGen.TROPICAL:
		return G_MEADOW if pt > 0.50 else (G_JUNGLE | (1 << 8))
	if b == WorldGen.RAINFOREST:
		return G_MEADOW if pt > 0.72 else (G_RAIN | (1 << 8))
	if b == WorldGen.TAIGA:
		return G_TUNDRA if pt > 0.45 else (G_TAIGA | (1 << 8))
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


# Menghitung seluruh data medan sebuah chunk (+ pinggiran). Kunci chunk = tak terbungkus.
func _chunk_fields(c_coord: Vector2i) -> Dictionary:
	if _code_cache.size() > 80000:
		_code_cache.clear()
	var base_tx: int = c_coord.x * CHUNK_SIZE
	var base_ty: int = c_coord.y * CHUNK_SIZE
	var n_e: int = EX_W * EX_H
	var elev := PackedFloat32Array()
	elev.resize(n_e)
	var river := PackedByteArray()
	river.resize(n_e)
	var biome_g := PackedByteArray()
	biome_g.resize(n_e)

	# --- 1. elevasi + bioma + sungai pada grid x -1..16, y -5..17 ---
	for iy in range(EX_H):
		var cy_f: float = float(posmod(base_ty + iy - 5 + WORLD_HALF, WORLD_TILES))
		for ix in range(EX_W):
			var cx_f: float = float(posmod(base_tx + ix - 1 + WORLD_HALF, WORLD_TILES))
			var e: float = gen.elevation(cx_f, cy_f)     # juga mengisi gen.s_* untuk tile ini
			var idx: int = iy * EX_W + ix
			elev[idx] = e
			if e >= -0.17:
				biome_g[idx] = gen.biome_here(cx_f, cy_f)
			# sungai: hanya di daratan dalam yang cukup lembap, jauh dari pantai
			if e >= 0.03 and e < 0.42 and gen.s_sd_eff >= 480.0 and gen.s_mois >= 0.30:
				var rn: float = absf(WorldGen.pn(noise_river, cx_f, cy_f))
				if rn < 0.026 + 0.022 * gen.s_mois:
					river[idx] = 1

	# --- 2. klasifikasi tile pada grid x,y -1..16 ---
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

				if e >= 0.44:
					var s1: float = elev[idx + EX_W]
					if s1 < 0.44:
						if rv:
							code = riv_code
						else:
							code = 10 if _is_ramp(cx_i, cy_i) else 7
					else:
						code = riv_code if rv else b_code
				elif n1 >= 0.44:
					if river[idx - EX_W] == 1:
						code = 11
					else:
						code = 10 if _is_ramp(cx_i, cy_i) else 8
				elif n2 >= 0.44:
					if river[idx - 2 * EX_W] == 1:
						code = 11
					else:
						code = 10 if _is_ramp(cx_i, cy_i) else 9
				elif n3 >= 0.44:
					if river[idx - 3 * EX_W] == 1:
						code = 11
					else:
						code = 10 if _is_ramp(cx_i, cy_i) else 9
				elif n4 >= 0.44 and river[idx - 4 * EX_W] == 1:
					code = 12
				elif rv:
					code = riv_code
				elif e < -0.09:
					code = 2
				else:
					code = b_code

				ground = b_ground
				if code == 2:
					ground = G_SNOW if b_id == WorldGen.POLAR else G_BEACH

			codes[cidx] = code
			grounds[cidx] = ground
			biomes[cidx] = b_id
			_code_cache[Vector2i(base_tx + x, base_ty + y)] = code

	return {
		"code": codes,
		"ground": grounds,
		"biome": biomes,
		"elev": elev,
		"base_tx": WorldGen.wrap_tile(base_tx),
		"base_ty": WorldGen.wrap_tile(base_ty)
	}


# Kode medan:
# 0=lahan terbuka, 1=berhutan, 2=pantai, 3=dataran tinggi/batuan, 4=laut_dalam, 5=laut_dangkal,
# 6=sungai_dalam, 7=bibir_tebing, 8=tebing_atas, 9=tebing_bawah, 10=tangga_batu,
# 11=air_terjun, 12=buih_air_terjun, 13=sungai_dangkal_walkable
func _classify_tile(wx: int, wy: int) -> int:
	var key := Vector2i(wx, wy)
	if _code_cache.has(key):
		return int(_code_cache[key])
	_chunk_fields(Vector2i(int(floor(float(wx) / 16.0)), int(floor(float(wy) / 16.0))))
	return int(_code_cache.get(key, 4))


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


func get_biome_at(world_pos: Vector2) -> String:
	var tx: int = int(floor(world_pos.x / float(TILE_PX)))
	var ty: int = int(floor(world_pos.y / float(TILE_PX)))
	return _get_biome_name_at(tx, ty)


# ============================== LOAD / UNLOAD / SAVE CHUNK ==============================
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
			# Muat langsung 3x3 chunk di sekitar pemain agar tanah di bawah kaki tidak pernah kosong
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

	var to_unload: Array[Vector2i] = []
	for c_coord in active_chunks.keys():
		if abs(c_coord.x - center_cx) > UNLOAD_RADIUS or abs(c_coord.y - center_cy) > UNLOAD_RADIUS:
			to_unload.append(c_coord)

	for c_coord in to_unload:
		_unload_chunk(c_coord)


# ---------- VALIDASI CONSTRAINT MEDAN UNTUK BANGUNAN ----------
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


func _load_or_generate_chunk(c_coord: Vector2i) -> void:
	var cc: Vector2i = _canon_chunk(c_coord)
	var f: Dictionary = _chunk_fields(c_coord)
	var codes: PackedByteArray = f["code"]
	var grounds: PackedByteArray = f["ground"]
	var biomes: PackedByteArray = f["biome"]
	var elev: PackedFloat32Array = f["elev"]

	if not saved_chunks.has(cc):
		saved_chunks[cc] = _generate_chunk_data(cc, f)

	var data: Dictionary = saved_chunks[cc]
	var chunk_node := Node2D.new()
	chunk_node.name = "Chunk_%d_%d" % [c_coord.x, c_coord.y]
	chunk_node.position = Vector2(c_coord.x * CHUNK_SIZE * TILE_PX, c_coord.y * CHUNK_SIZE * TILE_PX)
	chunk_node.y_sort_enabled = true
	add_child(chunk_node)

	var tmap := TileMap.new()
	tmap.name = "GroundTiles"
	tmap.tile_set = tile_set
	tmap.position = Vector2(-8.0, -8.0)
	tmap.scale = Vector2.ONE / float(_tile_art)
	chunk_node.add_child(tmap)

	# Layer dinamis: 0 laut, 1 perairan dangkal, lalu 1 layer per jenis tanah yang ada, lalu sungai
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

	var cliff_map := TileMap.new()
	cliff_map.name = "CliffWaterfallTiles"
	cliff_map.tile_set = tile_set
	cliff_map.scale = Vector2.ONE / float(_tile_art)
	cliff_map.z_index = -11
	chunk_node.add_child(cliff_map)

	var anim_cells: Array[Dictionary] = []
	var cliff_anim_cells: Array[Dictionary] = []

	var col_body := StaticBody2D.new()
	col_body.name = "TerrainCollision"
	chunk_node.add_child(col_body)

	var base_wx: int = c_coord.x * CHUNK_SIZE
	var base_wy: int = c_coord.y * CHUNK_SIZE
	var can_wx: int = int(f["base_tx"])
	var can_wy: int = int(f["base_ty"])

	for ly in range(CHUNK_SIZE):
		var solid_run_start: int = -1
		for lx in range(CHUNK_SIZE):
			var wx: int = base_wx + lx
			var wy: int = base_wy + ly
			var cell := Vector2i(lx, ly)
			var world_cell := Vector2i(wx, wy)
			var i_tl: int = ly * 18 + lx          # (lx-1, ly-1)
			var i_tr: int = i_tl + 1              # (lx,   ly-1)
			var i_bl: int = i_tl + 18             # (lx-1, ly)
			var i_br: int = i_tl + 19             # (lx,   ly)
			var code: int = codes[i_br]
			var h_var: int = int(PixelArtFactory._hash2d(can_wx + lx, can_wy + ly, world_seed) * 4.0) % 4

			tmap.set_cell(0, cell, 0, Vector2i(0, 0))

			var m_sh: int = 0
			if codes[i_tl] != 4: m_sh |= 1
			if codes[i_tr] != 4: m_sh |= 2
			if codes[i_bl] != 4: m_sh |= 4
			if codes[i_br] != 4: m_sh |= 8
			if m_sh > 0:
				tmap.set_cell(1, cell, 0, Vector2i(m_sh, 1))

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
					is_solid = true   # muka tebing digambar shader; di sini hanya collider
				10:
					cliff_map.set_cell(0, cell, 0, Vector2i(6, 13))
				11:
					cliff_map.set_cell(0, cell, 0, Vector2i(8, 13))
					is_solid = true; is_water = true
				12:
					cliff_map.set_cell(0, cell, 0, Vector2i(12, 13))
					is_solid = true; is_water = true

			if is_water:
				water_cells[world_cell] = true

			var block_now: bool = is_solid and not bridge_cells.has(world_cell)
			if block_now and solid_run_start == -1:
				solid_run_start = lx
			elif not block_now and solid_run_start != -1:
				_add_merged_collider(col_body, solid_run_start, lx - 1, ly)
				solid_run_start = -1

		if solid_run_start != -1:
			_add_merged_collider(col_body, solid_run_start, CHUNK_SIZE - 1, ly)

	chunk_node.set_meta("anim_cells", anim_cells)
	chunk_node.set_meta("cliff_anim_cells", cliff_anim_cells)
	chunk_node.set_meta("tmap", tmap)
	chunk_node.set_meta("cliff_map", cliff_map)

	# Bioma dominan chunk -> warna batuan tebing
	var center_biome: int = biomes[9 * 18 + 9]
	EnvironmentFX.build_terrain_overlay(chunk_node, elev, codes, center_biome)
	EnvironmentFX.spawn_grass(chunk_node, can_wx, can_wy, codes, biomes, world_seed)

	for dec in data["decors"]:
		var spr := Sprite2D.new()
		spr.texture = BiomeArt.sprite(dec["kind"])
		spr.position = dec["pos"]
		var art: float = PixelArtFactory.art_scale_of(spr.texture)
		spr.offset = Vector2(0, -10) * art
		spr.scale = dec["scale"] / art
		if dec["kind"] in ["bunga_liar", "pakis_hutan", "semak_kering", "semak_tundra"]:
			EnvironmentFX.apply_sway(spr)
		chunk_node.add_child(spr)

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

	var b_script := load("res://scenes/world/Building.gd") as GDScript
	for b_data in data["buildings"]:
		var b_node := StaticBody2D.new()
		if b_script:
			b_node.set_script(b_script)
			b_node.building_id = b_data["id"]
		b_node.position = b_data["pos"]
		chunk_node.add_child(b_node)

	active_chunks[c_coord] = chunk_node

	_spawn_fauna(chunk_node, cc, f)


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

		# Cegah fauna liar muncul di area lapang Desa Utama maupun Desa Tetangga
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

		var idx: int = (ry + 1) * 18 + (rx + 1)
		var t_code: int = codes[idx]
		var b_id: int = biomes[idx]
		var e: float = elev[(ry + 5) * EX_W + (rx + 1)]
		var roll: float = PixelArtFactory._hash2d(wx, wy, world_seed + 903)
		var chosen_species: String = _pick_species(b_id, t_code, roll, e)

		if chosen_species != "":
			var f_node := CharacterBody2D.new()
			f_node.set_script(fauna_script)
			f_node.species_id = chosen_species
			f_node.position = Vector2(rx * TILE_PX + 8.0, ry * TILE_PX + 8.0)
			f_node.set_meta("size_var", 0.90 + PixelArtFactory._hash2d(wx, wy, 41) * 0.25)
			f_node.set_meta("tint_var", int(PixelArtFactory._hash2d(wx, wy, 42) * 3.0))
			chunk_node.add_child(f_node)


# Fauna sesuai bioma (hanya spesies yang sudah ada).
func _pick_species(b: int, code: int, roll: float, e: float) -> String:
	if code == 2:
		return "ayam" if (roll < 0.45 and b != WorldGen.POLAR) else ""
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


func _add_merged_collider(col_body: StaticBody2D, x1: int, x2: int, ly: int) -> void:
	var count: int = x2 - x1 + 1
	var cshape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(float(count * TILE_PX) - 2.0, float(TILE_PX) - 2.0)
	cshape.shape = rect
	cshape.position = Vector2(float(x1 * TILE_PX) + float(count * TILE_PX) * 0.5, float(ly * TILE_PX) + 8.0)
	col_body.add_child(cshape)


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


# ============================== ISI CHUNK DETERMINISTIK (per bioma) ==============================
func _add_resource(resources: Array[Dictionary], cc: Vector2i, rtype: String, pos: Vector2, variant: int, sc: Vector2) -> void:
	resources.append({
		"uid": "%d,%d_%d" % [cc.x, cc.y, resources.size()],
		"type": rtype,
		"pos": pos,
		"variant": variant,
		"scale": sc
	})


func _pick_int(arr: Array[int], rng: RandomNumberGenerator) -> int:
	return arr[rng.randi() % arr.size()]


func _pick_str(arr: Array[String], rng: RandomNumberGenerator) -> String:
	return arr[rng.randi() % arr.size()]


func _generate_chunk_data(cc: Vector2i, f: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(cc.x, cc.y, world_seed))

	var codes: PackedByteArray = f["code"]
	var biomes: PackedByteArray = f["biome"]

	var resources: Array[Dictionary] = []
	var decors: Array[Dictionary] = []
	var placed_local: Array[Vector2] = []

	var home_px: Vector2 = GameManager.spawn_pos
	var village_clear_zones: Array[Dictionary] = _village_clear_zones(cc, home_px)

	var base_wx: int = cc.x * CHUNK_SIZE
	var base_wy: int = cc.y * CHUNK_SIZE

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

			# Lewati pelataran selatan Desa Utama & zona lapang desa mana pun
			var d_home: Vector2 = WorldGen.torus_delta_px(home_px, world_pos)
			var in_village_clearing: bool = (absf(d_home.x) < 160.0 and d_home.y > 0.0 and d_home.y < 280.0)
			if not in_village_clearing:
				for zone in village_clear_zones:
					if WorldGen.torus_dist_px(world_pos, zone["pos"] as Vector2) < float(zone["radius"]):
						in_village_clearing = true
						break
			if in_village_clearing:
				continue

			var too_close: bool = false
			for p in placed_local:
				if p.distance_to(local_pos) < 54.0:
					too_close = true
					break
			if too_close:
				continue

			var roll: float = rng.randf()
			var lat: float = WorldGen.lat_of_tile(base_wy + gy)
			_populate(cc, b_id, code, roll, lat, rng, local_pos, resources, decors, placed_local)

	# Appended AFTER the biome pass so the uids of existing resources ("cx,cy_<index>")
	# stay stable for saves made before ground forage existed.
	_add_ground_forage(cc, codes, biomes, home_px, resources, placed_local)
	# Ore deposits (story-002) come last for the same reason: existing uids stay stable.
	_add_ore_deposits(cc, codes, biomes, home_px, resources, placed_local)

	return {
		"resources": resources,
		"decors": decors,
		"buildings": []
	}


## Village clearing zones (Desa Utama + Desa Tetangga) around chunk [param cc]: {pos, radius} dictionaries.
func _village_clear_zones(cc: Vector2i, home_px: Vector2) -> Array[Dictionary]:
	var zones: Array[Dictionary] = [
		{ "pos": home_px, "radius": HOME_VILLAGE_CLEAR_RADIUS }
	]
	for oy in range(-2, 3):
		for ox in range(-2, 3):
			var v_tile: Vector2i = get_village_center_in_chunk(Vector2i(cc.x + ox, cc.y + oy))
			if v_tile.x != 999999:
				zones.append({
					"pos": Vector2(float(v_tile.x * TILE_PX), float(v_tile.y * TILE_PX)),
					"radius": NEIGHBOR_VILLAGE_CLEAR_RADIUS
				})
	if is_instance_valid(VillageDiplomacyManager):
		for v_id in VillageDiplomacyManager.villages.keys():
			var v_pos: Vector2 = VillageDiplomacyManager.villages[v_id]["center_pos"]
			zones.append({
				"pos": v_pos,
				"radius": NEIGHBOR_VILLAGE_CLEAR_RADIUS
			})
	return zones


## True when world position [param world_pos] lies in the home plaza or any village clearing zone.
func _is_in_village_clearing(world_pos: Vector2, home_px: Vector2, zones: Array[Dictionary]) -> bool:
	var d_home: Vector2 = WorldGen.torus_delta_px(home_px, world_pos)
	if absf(d_home.x) < 160.0 and d_home.y > 0.0 and d_home.y < 280.0:
		return true
	for zone in zones:
		if WorldGen.torus_dist_px(world_pos, zone["pos"] as Vector2) < float(zone["radius"]):
			return true
	return false


# ============================== BIJIH (TEMBAGA / BESI / EMAS) ==============================
const ORE_MIN_SPACING: float = 30.0   # px from any other placed resource

## Adds ore deposits (UniqueResources) to a chunk, deterministically per chunk, own RNG stream.
## Biomes and chance per 4x4-tile cell come from UniqueResources.DATA.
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


# ============================== DAHAN & KERIKIL DI TANAH ==============================
# Hand-gatherable forage (no tool needed) is the only way to get the first kayu & batu
# before a Kapak/Beliung exists. Previously kerikil only appeared around big rocks, and
# TROPICAL / RAINFOREST / dense TEMPERATE forest spawn no rocks at all -> a world whose
# home village landed there could never obtain batu (soft-lock). Ground forage fixes that.
const FORAGE_KERIKIL_CHANCE: float = 0.05      # per 4x4-tile cell, any land biome
const FORAGE_DAHAN_CHANCE: float = 0.06        # per 4x4-tile cell, forest tiles (code 1)
const FORAGE_DAHAN_OPEN_CHANCE: float = 0.02   # per 4x4-tile cell, open land
const FORAGE_STARTER_RADIUS: float = 640.0     # px around the home village
const FORAGE_STARTER_MIN_DIST: float = 140.0   # keep the village plaza itself clear
const FORAGE_STARTER_CHANCE: float = 0.22      # per cell inside the starter ring (~15 kerikil + ~15 dahan;
											   # first tools need 8 kayu + 6 batu)
const FORAGE_MIN_SPACING: float = 22.0

## Adds hand-gatherable "dahan" and "kerikil" to a chunk, deterministically per chunk.
## Uses its own RNG stream so the biome pass above is unchanged.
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


# Vegetasi & sumber daya menurut bioma. Varian pohon: 0 oak, 1 pinus, 2 beringin, 3 birch, 4 pakis/palem, 5 dedalu.
func _populate(cc: Vector2i, b: int, code: int, roll: float, lat: float, rng: RandomNumberGenerator,
		pos: Vector2, resources: Array[Dictionary], decors: Array[Dictionary], placed: Array[Vector2]) -> void:
	var tree_sc := Vector2(rng.randf_range(0.90, 1.15), rng.randf_range(0.86, 1.24))
	var small_sc := Vector2(rng.randf_range(0.92, 1.12), rng.randf_range(0.88, 1.16))
	var rock_sc := Vector2(rng.randf_range(0.9, 1.15), rng.randf_range(0.9, 1.15))
	var berry_var: int = rng.randi() % 2
	var dsc: float = rng.randf_range(0.85, 1.25)

	if code == 2:
		# pantai: palem di daerah tropis
		if (b == WorldGen.TROPICAL or b == WorldGen.RAINFOREST) and roll < 0.10:
			placed.append(pos)
			_add_resource(resources, cc, "kayu", pos, 4, tree_sc)
		return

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

	elif b == WorldGen.TUNDRA:
		if roll < 0.015:
			placed.append(pos)
			_add_resource(resources, cc, "kayu", pos, 1, Vector2(0.75, 0.75))
		elif roll < 0.12:
			placed.append(pos)
			_add_resource(resources, cc, "batu", pos, 0, rock_sc)
		elif roll < 0.30:
			decors.append({ "kind": "semak_tundra", "pos": pos, "scale": Vector2(dsc, dsc) })

	elif b == WorldGen.POLAR:
		if roll < 0.04:
			placed.append(pos)
			_add_resource(resources, cc, "batu", pos, 0, rock_sc)

	elif b == WorldGen.DESERT:
		if roll < 0.05:
			placed.append(pos)
			_add_resource(resources, cc, "batu", pos, 0, rock_sc)
		elif roll < 0.15:
			decors.append({ "kind": "kaktus", "pos": pos, "scale": Vector2(dsc, dsc) })
		elif roll < 0.32:
			decors.append({ "kind": "semak_kering", "pos": pos, "scale": Vector2(dsc, dsc) })

	elif b == WorldGen.BADLANDS:
		if roll < 0.14:
			placed.append(pos)
			_add_resource(resources, cc, "batu", pos, 0, rock_sc)
		elif roll < 0.24:
			decors.append({ "kind": "semak_kering", "pos": pos, "scale": Vector2(dsc, dsc) })

	elif b == WorldGen.MOUNTAIN:
		if roll < 0.30:
			placed.append(pos)
			_add_resource(resources, cc, "batu", pos, 0, Vector2(rng.randf_range(0.95, 1.25), rng.randf_range(0.95, 1.25)))
		elif roll < 0.42 and lat >= 0.35:
			placed.append(pos)
			_add_resource(resources, cc, "kayu", pos, 1, small_sc)


func _animate_active_water() -> void:
	for chunk_node in active_chunks.values():
		var tmap: TileMap = chunk_node.get_meta("tmap")
		var anim_cells: Array = chunk_node.get_meta("anim_cells")
		for item in anim_cells:
			if item["animated_row"]:
				tmap.set_cell(item["layer"], item["pos"], 0, Vector2i(item["col"] + water_anim_frame, item["row"]))
			else:
				tmap.set_cell(item["layer"], item["pos"], 0, Vector2i(item["col"], item["row"] + water_anim_frame))

		var cliff_map: TileMap = chunk_node.get_meta("cliff_map")
		var cliff_anim_cells: Array = chunk_node.get_meta("cliff_anim_cells")
		for c_item in cliff_anim_cells:
			cliff_map.set_cell(0, c_item["pos"], 0, Vector2i(c_item["base_col"] + water_anim_frame, 13))


func record_resource_harvested(c_coord: Vector2i, resource_uid: String) -> void:
	var cc: Vector2i = _canon_chunk(c_coord)
	if not saved_chunks.has(cc):
		return
	var res_list: Array = saved_chunks[cc]["resources"]
	for i in range(res_list.size() - 1, -1, -1):
		if res_list[i]["uid"] == resource_uid:
			res_list.remove_at(i)
			break


func register_building(building_id: String, world_pos: Vector2, cell: Vector2i) -> void:
	var c_unw := Vector2i(
		int(floor(world_pos.x / float(CHUNK_SIZE * TILE_PX))),
		int(floor(world_pos.y / float(CHUNK_SIZE * TILE_PX)))
	)
	var cc: Vector2i = _canon_chunk(c_unw)
	if not saved_chunks.has(cc):
		saved_chunks[cc] = _generate_chunk_data(cc, _chunk_fields(c_unw))
	var local_pos: Vector2 = world_pos - Vector2(c_unw.x * CHUNK_SIZE * TILE_PX, c_unw.y * CHUNK_SIZE * TILE_PX)
	saved_chunks[cc]["buildings"].append({
		"id": building_id,
		"pos": local_pos,
		"cell": cell
	})
	_save_world_to_disk()


func _save_world_to_disk() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_var({
			"version": SAVE_VERSION,
			"seed": world_seed,
			"chunks": saved_chunks
		})


func _load_world_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file:
		var data: Variant = file.get_var()
		if data is Dictionary and data.get("version", 1) == SAVE_VERSION:
			world_seed = data.get("seed", world_seed)
			saved_chunks = data.get("chunks", {})
		else:
			saved_chunks = {}


# ============================== DESA TETANGGA ==============================
func _home_chunk() -> Vector2i:
	var t := Vector2i(int(floor(GameManager.spawn_pos.x / float(TILE_PX))), int(floor(GameManager.spawn_pos.y / float(TILE_PX))))
	return _canon_chunk(Vector2i(int(floor(float(t.x) / float(CHUNK_SIZE))), int(floor(float(t.y) / float(CHUNK_SIZE)))))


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


func _compute_village_center(rkey: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(rkey.x, rkey.y, world_seed + 555))
	var home_px: Vector2 = GameManager.spawn_pos
	for _attempt in range(8):
		var target_cx: int = rkey.x * VILLAGE_REGION_CHUNKS - 1000 + rng.randi_range(VILLAGE_REGION_MARGIN, VILLAGE_REGION_CHUNKS - 1 - VILLAGE_REGION_MARGIN)
		var target_cy: int = rkey.y * VILLAGE_REGION_CHUNKS - 1000 + rng.randi_range(VILLAGE_REGION_MARGIN, VILLAGE_REGION_CHUNKS - 1 - VILLAGE_REGION_MARGIN)
		var center_tx: int = target_cx * CHUNK_SIZE + 8
		var center_ty: int = target_cy * CHUNK_SIZE + 8
		var world_center := Vector2(float(center_tx * TILE_PX), float(center_ty * TILE_PX))
		if WorldGen.torus_dist_px(world_center, home_px) < MIN_DISTANCE_FROM_HOME_PX:
			continue
		if not _village_ok(center_tx, center_ty):
			continue
		if not _village_ok(center_tx - 4, center_ty):
			continue
		if not _village_ok(center_tx + 4, center_ty):
			continue
		return { "chunk": Vector2i(target_cx, target_cy), "tile": Vector2i(center_tx, center_ty) }
	return {}


# Tile pusat desa di region ini (kanonik), atau Vector2i(999999, 999999) jika chunk ini bukan chunk desa.
func get_village_center_in_chunk(c_coord: Vector2i) -> Vector2i:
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
	# Region tempat Desa Utama berada hanya berisi Desa Utama
	if rkey == home_region:
		if cc == hc:
			return Vector2i(int(floor(GameManager.spawn_pos.x / float(TILE_PX))), int(floor(GameManager.spawn_pos.y / float(TILE_PX))))
		return none

	if not _village_cache.has(rkey):
		_village_cache[rkey] = _compute_village_center(rkey)
	var info: Dictionary = _village_cache[rkey]
	if info.is_empty():
		return none
	if cc == (info["chunk"] as Vector2i):
		return info["tile"] as Vector2i
	return none
