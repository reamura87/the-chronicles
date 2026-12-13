class_name EnvironmentFX
extends RefCounted
# Efek lingkungan per chunk: tebing tinggi membulat, bayangan awan, rumput bergoyang.
# Versi bioma: warna batuan tebing dan jenis rumput menyesuaikan bioma chunk.
# Butuh Godot 4.1+ (static var).

const CHUNK_SIZE: int = 16
const TILE_PX: int = 16

const CLIFF_SHADER: Shader = preload("res://shaders/cliff_world.gdshader")
const GRASS_SHADER: Shader = preload("res://shaders/grass_sway.gdshader")

# Palet rumput: [warna pangkal, warna ujung]
const TUFT_PALETTES: Array = [
	[Color(0.16, 0.33, 0.10), Color(0.58, 0.82, 0.30)],   # 0 hijau (beriklim)
	[Color(0.40, 0.36, 0.12), Color(0.86, 0.78, 0.38)],   # 1 sabana kekuningan
	[Color(0.07, 0.27, 0.10), Color(0.30, 0.68, 0.26)],   # 2 hutan tropis lebat
	[Color(0.32, 0.38, 0.30), Color(0.72, 0.82, 0.74)],   # 3 dingin berfrost
	[Color(0.35, 0.25, 0.10), Color(0.74, 0.60, 0.30)]    # 4 kering
]

# Aturan rumput per ID bioma WorldGen: [kepadatan tanah terbuka, kepadatan tanah berhutan, palet]
const GRASS_RULES: Dictionary = {
	3: [0.10, 0.10, 3],    # tundra
	4: [0.14, 0.14, 3],    # taiga
	5: [0.14, 0.18, 0],    # beriklim sedang
	6: [0.16, 0.22, 0],    # padang rumput (palet 1 jika lintang rendah)
	7: [0.012, 0.0, 4],    # gurun
	8: [0.03, 0.0, 4],     # badlands
	9: [0.14, 0.20, 2],    # hutan tropis
	10: [0.20, 0.26, 2],   # hutan hujan
	11: [0.03, 0.03, 3],   # pegunungan
	12: [0.0, 0.0, 3]      # kutub
}
const GRASS_DENSITY_MULT: float = 1.0   # turunkan (mis. 0.6) jika FPS turun

# Warna batuan tebing per bioma: [terang, gelap, lumut, salju, strata]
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

static var _ready_done: bool = false
static var _white_tex: ImageTexture
static var _tufts: Array = []           # [palet][variasi] -> ImageTexture
static var grass_material: ShaderMaterial
static var tree_material: ShaderMaterial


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


static func _make_tuft_texture(variant: int, c_base: Color, c_tip: Color) -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + variant * 131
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


static func update_wind(player_pos: Vector2) -> void:
	if grass_material:
		grass_material.set_shader_parameter("player_pos", player_pos)


static func apply_sway(sprite: Sprite2D) -> void:
	_ensure_resources()
	sprite.material = grass_material


static func apply_tree_sway(sprite: Sprite2D) -> void:
	_ensure_resources()
	sprite.material = tree_material


# Overlay per chunk. elev = grid 18x23 (x -1..16, y -5..17), codes = grid 18x18 (x,y -1..16).
## [param mounds]: 1 where earth is heaped by hand (same grid as [param elev]); such high
## ground gets a low earth bank instead of a rock cliff.
static func build_terrain_overlay(chunk_node: Node2D, elev: PackedFloat32Array, codes: PackedByteArray, biome_id: int, mounds: PackedByteArray = PackedByteArray()) -> void:
	_ensure_resources()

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

	var spr := Sprite2D.new()
	spr.name = "TerrainOverlay"
	spr.texture = _white_tex
	spr.centered = false
	spr.position = Vector2(-8.0, -8.0)
	spr.scale = Vector2(128.0, 128.0)
	spr.z_index = -10
	spr.material = mat
	chunk_node.add_child(spr)


# Rumput kecil bergoyang, deterministik. base_tx/base_ty = tile kanonik pojok chunk.
static func spawn_grass(chunk_node: Node2D, base_tx: int, base_ty: int, codes: PackedByteArray, biomes: PackedByteArray, world_seed: int) -> void:
	_ensure_resources()
	var layer := Node2D.new()
	layer.name = "GrassLayer"
	layer.z_index = -9
	chunk_node.add_child(layer)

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
			var wx: int = base_tx + lx
			var wy: int = base_ty + ly
			var roll: float = PixelArtFactory._hash2d(wx, wy, world_seed + 3100)
			if roll >= dens:
				continue
			var pal: int = int(rule[2])
			if b == 6 and WorldGen.lat_of_tile(wy) < 0.38:
				pal = 1     # sabana tropis lebih kekuningan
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
