class_name EnvironmentFX
extends RefCounted
## Per-chunk environment effects: rounded cliffs on high ground, and small wind-swayed grass tufts and tree sway.
## Cliff rock colour and grass type follow the chunk's biome.
##
## Runs as: static helper class, never instanced (shared textures and materials are static vars).
## Uses: PixelArtFactory (_hash2d for repeatable placement), WorldGen (biome ids, lat_of_tile), shaders/cliff_world.gdshader and shaders/grass_sway.gdshader.
## Used by: scenes/world/WorldEnvironment.gd (builds each chunk's overlay and grass, sways trees, feeds the player position).
## Add here: new per-chunk visual effects, grass or cliff styles per biome (GRASS_RULES, ROCK_STYLE, TUFT_PALETTES).
## Not here: terrain generation -> scenes/world/WorldGen.gd; ground-edit visuals (ditches, fields) -> scenes/world/TerrainEditArt.gd; tile art -> scenes/world/BiomeArt.gd.

## Tiles per chunk side.
const CHUNK_SIZE: int = 16
## Pixels per tile.
const TILE_PX: int = 16

## Shader that draws rounded cliffs and earth banks over a chunk (shaders/cliff_world.gdshader).
const CLIFF_SHADER: Shader = preload("res://shaders/cliff_world.gdshader")
## Shader that sways grass tufts and trees in the wind, and bends grass away from the player (shaders/grass_sway.gdshader).
const GRASS_SHADER: Shader = preload("res://shaders/grass_sway.gdshader")

## Grass colour palettes, indexed by the third value of GRASS_RULES: [base colour, tip colour].
const TUFT_PALETTES: Array = [
	[Color(0.16, 0.33, 0.10), Color(0.58, 0.82, 0.30)],   # 0 green (temperate)
	[Color(0.40, 0.36, 0.12), Color(0.86, 0.78, 0.38)],   # 1 yellowish savanna
	[Color(0.07, 0.27, 0.10), Color(0.30, 0.68, 0.26)],   # 2 dense tropical forest
	[Color(0.32, 0.38, 0.30), Color(0.72, 0.82, 0.74)],   # 3 cold, frosted
	[Color(0.35, 0.25, 0.10), Color(0.74, 0.60, 0.30)]    # 4 dry
]

## Grass rule per WorldGen biome id: [density on open ground, density on forest floor (tiles with a tuft, 0..1), palette index].
const GRASS_RULES: Dictionary = {
	3: [0.10, 0.10, 3],    # tundra
	4: [0.14, 0.14, 3],    # taiga
	5: [0.14, 0.18, 0],    # temperate
	6: [0.16, 0.22, 0],    # grassland (palette 1 at low latitude)
	7: [0.012, 0.0, 4],    # desert
	8: [0.03, 0.0, 4],     # badlands
	9: [0.14, 0.20, 2],    # tropical forest
	10: [0.20, 0.26, 2],   # rainforest
	11: [0.03, 0.03, 3],   # mountains
	12: [0.0, 0.0, 3]      # polar
}
## Global multiplier on grass density; lower it (e.g. 0.6) if the frame rate drops.
const GRASS_DENSITY_MULT: float = 1.0   # lower (e.g. 0.6) if the frame rate drops

## Cliff rock look per WorldGen biome id: [light colour, dark colour, moss amount, snow amount, strata amount] (amounts 0..1, fed to the cliff shader).
const ROCK_STYLE: Dictionary = {
	3: [Vector3(0.62, 0.60, 0.62), Vector3(0.32, 0.30, 0.33), 0.20, 0.70, 0.28],
	4: [Vector3(0.50, 0.45, 0.42), Vector3(0.28, 0.24, 0.24), 0.50, 0.50, 0.28],
	5: [Vector3(0.60, 0.46, 0.30), Vector3(0.33, 0.22, 0.14), 0.80, 0.0, 0.28],
	6: [Vector3(0.68, 0.55, 0.38), Vector3(0.38, 0.28, 0.18), 0.30, 0.0, 0.28],
	7: [Vector3(0.86, 0.70, 0.46), Vector3(0.55, 0.38, 0.22), 0.0, 0.0, 0.34],
	8: [Vector3(0.80, 0.42, 0.26), Vector3(0.45, 0.20, 0.13), 0.0, 0.0, 0.60],
	9: [Vector3(0.55, 0.40, 0.25), Vector3(0.30, 0.19, 0.12), 1.0, 0.0, 0.28],
	10: [Vector3(0.50, 0.38, 0.25), Vector3(0.27, 0.18, 0.12), 1.0, 0.0, 0.28],
	11: [Vector3(0.62, 0.62, 0.66), Vector3(0.30, 0.30, 0.35), 0.25, 0.20, 0.34],
	12: [Vector3(0.78, 0.88, 0.96), Vector3(0.42, 0.55, 0.70), 0.0, 1.0, 0.20]
}

## True once the shared textures and materials have been built (see _ensure_resources).
static var _ready_done: bool = false
## 2x2 white texture the cliff overlay sprite is stretched from; the shader does the real drawing.
static var _white_tex: ImageTexture
## Cached tuft textures, [palette][variant 0..3], built by _ensure_resources().
static var _tufts: Array = []           # [palette][variant] -> ImageTexture
## Shared wind-sway material for grass tufts; update_wind() feeds it the player position.
static var grass_material: ShaderMaterial
## Shared sway material for trees: stronger wind, no push from the player.
static var tree_material: ShaderMaterial


## Builds the shared white texture, tuft textures and materials once; every public function calls it first.
static func _ensure_resources() -> void:
	if _ready_done:
		return
	_ready_done = true

	var w := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	w.fill(Color.WHITE)
	_white_tex = ImageTexture.create_from_image(w)

	for p in range(TUFT_PALETTES.size()):
		var row: Array = []
		for v in range(4):
			row.append(_make_tuft_texture(v, TUFT_PALETTES[p][0], TUFT_PALETTES[p][1]))
		_tufts.append(row)

	grass_material = ShaderMaterial.new()
	grass_material.shader = GRASS_SHADER

	tree_material = ShaderMaterial.new()
	tree_material.shader = GRASS_SHADER
	tree_material.set_shader_parameter("wind_strength", 1.1)
	tree_material.set_shader_parameter("wind_speed", 1.1)
	tree_material.set_shader_parameter("push_strength", 0.0)


## A 16x16 pixel-art grass tuft of [param variant] (0..3, fixes the random blades) fading from [param c_base] at the root to [param c_tip].
static func _make_tuft_texture(variant: int, c_base: Color, c_tip: Color) -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + variant * 131
	# Each blade is a short curved column of pixels, wider at the root.
	var blades: int = 4 + variant % 3
	for _b in range(blades):
		var bx: float = rng.randf_range(3.0, 12.0)
		var h: int = rng.randi_range(7, 14)
		var lean: float = rng.randf_range(-3.0, 3.0)
		for i in range(h):
			var t: float = float(i) / float(h)
			var y: int = 15 - i
			var x: int = int(round(bx + lean * t * t))
			var c: Color = c_base.lerp(c_tip, t)
			var width: int = 2 if t < 0.45 else 1
			for k in range(width):
				var px: int = x + k
				if px >= 0 and px < 16:
					img.set_pixel(px, y, c)
	return ImageTexture.create_from_image(img)


## Tells the grass shader where the player stands so tufts bend away. Called every frame by WorldEnvironment.gd.
static func update_wind(player_pos: Vector2) -> void:
	if grass_material:
		grass_material.set_shader_parameter("player_pos", player_pos)


## Gives [param sprite] the grass sway material.
static func apply_sway(sprite: Sprite2D) -> void:
	_ensure_resources()
	sprite.material = grass_material


## Gives [param sprite] the tree sway material.
static func apply_tree_sway(sprite: Sprite2D) -> void:
	_ensure_resources()
	sprite.material = tree_material


## Draws the cliffs of one chunk: adds a "TerrainOverlay" sprite to [param chunk_node] whose shader rounds the edges of high ground.
## [param elev] is the elevation grid, 18x22 (x -1..16, y -5..17); [param codes] the terrain-code grid, 18x18 (x, y -1..16);
## [param biome_id] picks the rock look from ROCK_STYLE. Called by WorldEnvironment.gd when it builds a chunk.
## [param mounds]: 1 where earth is heaped by hand (same grid as [param elev]); such high
## ground gets a low earth bank instead of a rock cliff.
static func build_terrain_overlay(chunk_node: Node2D, elev: PackedFloat32Array, codes: PackedByteArray, biome_id: int, mounds: PackedByteArray = PackedByteArray()) -> void:
	_ensure_resources()

	# Pack the three grids into small textures the cliff shader reads.
	var elev_img := Image.create_empty(18, 22, false, Image.FORMAT_RH)
	for iy in range(22):
		for ix in range(18):
			elev_img.set_pixel(ix, iy, Color(elev[iy * 18 + ix], 0.0, 0.0, 1.0))

	var mask_img := Image.create_empty(18, 18, false, Image.FORMAT_R8)
	for iy in range(18):
		for ix in range(18):
			mask_img.set_pixel(ix, iy, Color(float(codes[iy * 18 + ix]) / 255.0, 0.0, 0.0, 1.0))

	var mound_img := Image.create_empty(18, 22, false, Image.FORMAT_R8)
	if mounds.size() >= 18 * 22:
		for iy in range(22):
			for ix in range(18):
				mound_img.set_pixel(ix, iy, Color(float(mounds[iy * 18 + ix]), 0.0, 0.0, 1.0))

	# Material: grids as textures, chunk position, and the biome's rock look.
	var mat := ShaderMaterial.new()
	mat.shader = CLIFF_SHADER
	mat.set_shader_parameter("elev_tex", ImageTexture.create_from_image(elev_img))
	mat.set_shader_parameter("mask_tex", ImageTexture.create_from_image(mask_img))
	mat.set_shader_parameter("mound_tex", ImageTexture.create_from_image(mound_img))
	mat.set_shader_parameter("chunk_origin", chunk_node.position)

	if ROCK_STYLE.has(biome_id):
		var rs: Array = ROCK_STYLE[biome_id]
		mat.set_shader_parameter("rock_light", rs[0])
		mat.set_shader_parameter("rock_dark", rs[1])
		mat.set_shader_parameter("moss_amount", float(rs[2]))
		mat.set_shader_parameter("snow_amount", float(rs[3]))
		mat.set_shader_parameter("strata_amount", float(rs[4]))

	# One stretched sprite covering the chunk; the shader draws the cliffs on it, behind everything else.
	var spr := Sprite2D.new()
	spr.name = "TerrainOverlay"
	spr.texture = _white_tex
	spr.centered = false
	spr.position = Vector2(-8.0, -8.0)
	spr.scale = Vector2(128.0, 128.0)
	spr.z_index = -10
	spr.material = mat
	chunk_node.add_child(spr)


## Scatters grass tufts over one chunk in a "GrassLayer" node under [param chunk_node]. [param base_tx], [param base_ty] is the chunk's top-left tile,
## [param codes] and [param biomes] the 18x18 terrain and biome grids, [param world_seed] keeps placement the same on every visit.
## Only tiles with terrain code 0, 1 or 3 get tufts; density comes from GRASS_RULES. Called by WorldEnvironment.gd per chunk.
static func spawn_grass(chunk_node: Node2D, base_tx: int, base_ty: int, codes: PackedByteArray, biomes: PackedByteArray, world_seed: int) -> void:
	_ensure_resources()
	var layer := Node2D.new()
	layer.name = "GrassLayer"
	layer.z_index = -9
	chunk_node.add_child(layer)

	# Visit every tile of the chunk; codes/biomes grids have a 1-tile border, hence the +1.
	for ly in range(CHUNK_SIZE):
		for lx in range(CHUNK_SIZE):
			var idx: int = (ly + 1) * 18 + (lx + 1)
			var code: int = codes[idx]
			if code != 0 and code != 1 and code != 3:
				continue
			var b: int = biomes[idx]
			if not GRASS_RULES.has(b):
				continue
			var rule: Array = GRASS_RULES[b]
			var dens: float = float(rule[0]) if code != 1 else float(rule[1])
			if code == 3:
				dens = float(rule[0]) * 0.4
			dens *= GRASS_DENSITY_MULT
			if dens <= 0.0:
				continue
			# Tile in world coordinates; the hash makes tuft placement the same on every visit.
			var wx: int = base_tx + lx
			var wy: int = base_ty + ly
			var roll: float = PixelArtFactory._hash2d(wx, wy, world_seed + 3100)
			if roll >= dens:
				continue
			var pal: int = int(rule[2])
			if b == 6 and WorldGen.lat_of_tile(wy) < 0.38:
				pal = 1     # tropical savanna is more yellow
			var count: int = 2 if roll < dens * 0.3 else 1
			for k in range(count):
				var jx: float = PixelArtFactory._hash2d(wx * 3 + k, wy, world_seed + 3101)
				var jy: float = PixelArtFactory._hash2d(wx, wy * 3 + k, world_seed + 3102)
				var tv: float = PixelArtFactory._hash2d(wx + k * 7, wy - k * 5, world_seed + 3103)
				var sv: float = PixelArtFactory._hash2d(wx - k * 3, wy + k * 9, world_seed + 3104)
				var s := Sprite2D.new()
				s.texture = _tufts[pal][int(tv * 4.0) % 4]
				s.centered = false
				s.offset = Vector2(-8.0, -15.0)
				s.position = Vector2(
					float(lx * TILE_PX) + (jx - 0.5) * 14.0,
					float(ly * TILE_PX) + (jy - 0.5) * 14.0 + 6.0
				)
				var sc: float = 0.85 + sv * 0.4
				s.scale = Vector2(sc, sc)
				s.flip_h = sv > 0.5
				s.material = grass_material
				layer.add_child(s)
