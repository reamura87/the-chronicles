class_name BloodFX
extends RefCounted
# ==============================================================================
# BloodFX - efek luka & darah untuk Chief dan fauna (non-destruktif)
#
# Tidak mengubah PixelArtFactory. Luka digambar sebagai overlay Sprite2D (anak dari
# sprite utama) yang dibuat dari tekstur asli, jadi selalu pas dengan bentuk tubuh.
#
# Pasang: simpan sebagai res://scripts/BloodFX.gd (atau folder mana pun).
# class_name membuatnya bisa dipanggil langsung: BloodFX.splatter(...)
#
# BELUM DIUJI di proyek Anda. Jalankan lalu laporkan error/hasilnya.
# ==============================================================================

# 0 = mati (tanpa darah), 1 = sedang, 2 = penuh
static var gore_level: int = 2

const MAX_DECALS: int = 60
const DECAL_SORT_BIAS: float = 4.0
const BLOOD_COLORS: Array[Color] = [Color("#7f1d1d"), Color("#b91c1c"), Color("#ef4444")]

static var _wound_cache: Dictionary = {}
static var _decal_tex: Array[ImageTexture] = []

# ---------- PERCIKAN DARAH (partikel) ----------
# world = node induk makhluk (pakai get_parent()), pos = posisi GLOBAL
static func splatter(world: Node, pos: Vector2, dir: Vector2, power: float = 1.0) -> void:
	if gore_level <= 0 or not is_instance_valid(world):
		return
	var p := CPUParticles2D.new()
	p.position = _to_local(world, pos)
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(4, int(float(4 + 5 * gore_level) * power))
	p.lifetime = 0.5
	p.direction = dir.normalized() if dir != Vector2.ZERO else Vector2.UP
	p.spread = 60.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 35.0 * power
	p.initial_velocity_max = 115.0 * power
	p.damping_min = 110.0
	p.damping_max = 220.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.0
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	grad.colors = PackedColorArray([BLOOD_COLORS[2], BLOOD_COLORS[1], Color(0.4, 0.05, 0.05, 0.0)])
	p.color_ramp = grad
	p.z_index = 20
	world.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)

## A pool that spreads under a body: dark, flat, and long-lived (wounded and dead villagers).
static func pool(world: Node, pos: Vector2, size: float = 1.0) -> void:
	if gore_level <= 0 or not is_instance_valid(world):
		return
	var s := Sprite2D.new()
	s.texture = _get_pool_tex(randi() % 3)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.position = _to_local(world, pos) - Vector2(0.0, 1.0)
	s.scale = Vector2(size, size)
	s.z_index = -1
	world.add_child(s)
	var tw: Tween = s.create_tween()
	tw.tween_property(s, "scale", s.scale * 1.35, 2.5)
	tw.tween_interval(70.0)
	tw.tween_property(s, "modulate:a", 0.0, 20.0)
	tw.tween_callback(s.queue_free)

static var _pool_tex: Array[ImageTexture] = []

static func _get_pool_tex(i: int) -> ImageTexture:
	if _pool_tex.is_empty():
		for v in range(3):
			var img: Image = Image.create_empty(44, 30, false, Image.FORMAT_RGBA8)
			var rng := RandomNumberGenerator.new()
			rng.seed = 4200 + v
			for b in range(9):
				var cx: float = rng.randf_range(14.0, 30.0)
				var cy: float = rng.randf_range(10.0, 20.0)
				var rx: float = rng.randf_range(4.0, 10.0)
				var ry: float = rng.randf_range(2.5, 5.0)
				for y in range(30):
					for x in range(44):
						var dx: float = (float(x) + 0.5 - cx) / rx
						var dy: float = (float(y) + 0.5 - cy) / ry
						if dx * dx + dy * dy <= 1.0:
							img.set_pixel(x, y, BLOOD_COLORS[0])
			_pool_tex.append(ImageTexture.create_from_image(img))
	return _pool_tex[i % _pool_tex.size()]

## Burst of meat chunks on a killing blow (explicit gore): ragged pieces thrown out, then
## left lying as small stains.
static func gore_burst(world: Node, pos: Vector2, power: float = 1.0) -> void:
	if gore_level <= 0 or not is_instance_valid(world):
		return
	splatter(world, pos, Vector2.UP, power * 2.0)
	splatter(world, pos, Vector2.LEFT, power)
	splatter(world, pos, Vector2.RIGHT, power)
	for i in range(int(5 + 4 * gore_level * power)):
		var ch := Sprite2D.new()
		ch.texture = _get_chunk_tex(randi() % 4)
		ch.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ch.position = _to_local(world, pos)
		var ang: float = randf() * TAU
		var dist: float = randf_range(14.0, 46.0) * power
		var land: Vector2 = ch.position + Vector2(cos(ang), sin(ang) * 0.6) * dist
		ch.z_index = 3
		world.add_child(ch)
		var tw: Tween = ch.create_tween()
		tw.tween_property(ch, "position", land + Vector2(0.0, -randf_range(6.0, 16.0)), 0.16)
		tw.tween_property(ch, "position", land, 0.2).set_ease(Tween.EASE_IN)
		tw.tween_interval(randf_range(30.0, 55.0))
		tw.tween_property(ch, "modulate:a", 0.0, 12.0)
		tw.tween_callback(ch.queue_free)

static var _chunk_tex: Array[ImageTexture] = []

static func _get_chunk_tex(i: int) -> ImageTexture:
	if _chunk_tex.is_empty():
		for v in range(4):
			var img: Image = Image.create_empty(7, 6, false, Image.FORMAT_RGBA8)
			var rng := RandomNumberGenerator.new()
			rng.seed = 7300 + v
			for y in range(6):
				for x in range(7):
					var dx: float = (float(x) - 3.0) / 3.0
					var dy: float = (float(y) - 2.5) / 2.5
					if dx * dx + dy * dy <= 1.0 - rng.randf() * 0.25:
						img.set_pixel(x, y, BLOOD_COLORS[0] if rng.randf() < 0.55 else Color("#c2564a"))
			_chunk_tex.append(ImageTexture.create_from_image(img))
	return _chunk_tex[i % _chunk_tex.size()]

static func _to_local(world: Node, gpos: Vector2) -> Vector2:
	if world is Node2D:
		return (world as Node2D).to_local(gpos)
	return gpos

# world = node induk makhluk (pakai get_parent(), agar ikut y-sort chunk), pos = posisi GLOBAL
static func decal(world: Node, pos: Vector2, size: float = 1.0) -> void:
	if gore_level <= 0 or not is_instance_valid(world):
		return
	pos = _to_local(world, pos)
	var existing: Array[Node] = world.get_tree().get_nodes_in_group("blood_decal")
	if existing.size() >= MAX_DECALS and is_instance_valid(existing[0]):
		existing[0].queue_free()
	var s := Sprite2D.new()
	s.texture = _get_decal_tex(randi() % 4)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# posisi node sedikit "di belakang" supaya y-sort menggambarnya di bawah makhluk
	s.position = pos - Vector2(0.0, DECAL_SORT_BIAS)
	s.offset = Vector2(0.0, DECAL_SORT_BIAS)
	s.scale = Vector2(size, size)
	s.flip_h = randf() < 0.5
	s.modulate = Color(1, 1, 1, 0.88)
	s.add_to_group("blood_decal")
	world.add_child(s)
	var tw: Tween = s.create_tween()
	tw.tween_interval(45.0)
	tw.tween_property(s, "modulate:a", 0.0, 15.0)
	tw.tween_callback(s.queue_free)

static func _get_decal_tex(i: int) -> ImageTexture:
	if _decal_tex.is_empty():
		for v in range(4):
			var img: Image = Image.create_empty(28, 18, false, Image.FORMAT_RGBA8)
			var rng := RandomNumberGenerator.new()
			rng.seed = 1000 + v
			var blobs: int = 5 + rng.randi() % 4
			for b in range(blobs):
				var cx: float = rng.randf_range(8.0, 20.0)
				var cy: float = rng.randf_range(5.0, 13.0)
				var rx: float = rng.randf_range(2.0, 6.0)
				var ry: float = rng.randf_range(1.5, 4.0)
				for y in range(18):
					for x in range(28):
						var dx: float = (float(x) + 0.5 - cx) / rx
						var dy: float = (float(y) + 0.5 - cy) / ry
						var d2: float = dx * dx + dy * dy
						if d2 <= 1.0:
							img.set_pixel(x, y, BLOOD_COLORS[0] if d2 > 0.55 else BLOOD_COLORS[1])
			_decal_tex.append(ImageTexture.create_from_image(img))
	return _decal_tex[i % _decal_tex.size()]

# ---------- OVERLAY LUKA PADA SPRITE ----------
static func stage_from_ratio(r: float) -> int:
	if r > 0.75:
		return 0
	if r > 0.50:
		return 1
	if r > 0.25:
		return 2
	return 3

# Panggil sekali setelah sprite utama dibuat & ditambahkan.
static func attach_overlay(sprite: Sprite2D) -> Sprite2D:
	var ov := Sprite2D.new()
	ov.name = "WoundOverlay"
	ov.texture_filter = sprite.texture_filter
	ov.visible = false
	sprite.add_child(ov)
	return ov

# Panggil setiap kali tekstur sprite berganti ATAU HP berubah.
# seed_id: angka tetap per makhluk (mis. get_instance_id()) agar posisi luka konsisten.
static func refresh_overlay(ov: Sprite2D, sprite: Sprite2D, hp_ratio: float, seed_id: int) -> void:
	if not is_instance_valid(ov) or not is_instance_valid(sprite):
		return
	var stage: int = stage_from_ratio(hp_ratio)
	var tex: Texture2D = wound_texture(sprite.texture, stage, seed_id)
	ov.texture = tex
	ov.offset = sprite.offset
	ov.flip_h = sprite.flip_h
	ov.visible = tex != null

## Sets the overlay to a fixed wound stage (1 = light .. 3 = critical), for callers that
## derive the stage from damage taken rather than an HP ratio.
static func apply_wound_stage(ov: Sprite2D, sprite: Sprite2D, stage: int, seed_id: int) -> void:
	if not is_instance_valid(ov) or not is_instance_valid(sprite):
		return
	var tex: Texture2D = wound_texture(sprite.texture, clampi(stage, 0, 3), seed_id)
	ov.texture = tex
	ov.offset = sprite.offset
	ov.flip_h = sprite.flip_h
	ov.visible = tex != null

static func wound_texture(src: Texture2D, stage: int, seed_id: int) -> Texture2D:
	if src == null or stage <= 0 or gore_level <= 0:
		return null
	var key: String = "%d_%d_%d_%d" % [src.get_instance_id(), stage, seed_id, gore_level]
	if _wound_cache.has(key):
		return _wound_cache[key]
	var base: Image = src.get_image()
	if base == null:
		return null
	if base.get_format() != Image.FORMAT_RGBA8:
		base.convert(Image.FORMAT_RGBA8)
	var tex: ImageTexture = _build_wounds(base, stage, seed_id)
	_wound_cache[key] = tex
	return tex

static func _build_wounds(base: Image, stage: int, seed_id: int) -> ImageTexture:
	var w: int = base.get_width()
	var h: int = base.get_height()
	var solid: Array[Vector2i] = []
	for y in range(h):
		for x in range(w):
			if base.get_pixel(x, y).a > 0.9:
				solid.append(Vector2i(x, y))
	if solid.size() < 12:
		return null

	var ov: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var big: bool = solid.size() > 700
	var count: int = stage * (2 if big else 1) + (1 if big else 0)
	if gore_level == 1:
		count = maxi(1, count / 2)

	for i in range(count):
		# posisi tiap luka ditentukan seed + indeks -> luka lama tidak pindah saat luka baru muncul
		var rng := RandomNumberGenerator.new()
		rng.seed = absi(seed_id) * 31 + i * 7919 + 17
		var tx: float = rng.randf_range(0.25, 0.75) * float(w)
		var ty: float = rng.randf_range(0.20, 0.80) * float(h)
		var best: Vector2i = solid[0]
		var bd: float = INF
		for p in solid:
			var d: float = (Vector2(p) - Vector2(tx, ty)).length_squared()
			if d < bd:
				bd = d
				best = p
		_stamp(ov, base, best, big, i, stage)

	return ImageTexture.create_from_image(ov)

static func _put(ov: Image, base: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= ov.get_width() or y >= ov.get_height():
		return
	if base.get_pixel(x, y).a > 0.9:
		ov.set_pixel(x, y, c)

static func _stamp(ov: Image, base: Image, c: Vector2i, big: bool, i: int, stage: int) -> void:
	var dark: Color = BLOOD_COLORS[0]
	var mid: Color = BLOOD_COLORS[1]
	var hi: Color = BLOOD_COLORS[2]
	if big:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				_put(ov, base, c.x + dx, c.y + dy, dark)
		_put(ov, base, c.x, c.y, mid)
		_put(ov, base, c.x - 1, c.y - 1, hi)
	else:
		_put(ov, base, c.x, c.y, mid)
		_put(ov, base, c.x + 1, c.y, dark)
		_put(ov, base, c.x, c.y + 1, dark)
	# luka parah: darah menetes ke bawah
	if stage >= 2:
		var drip: int = 2 + (i % 3)
		for k in range(1, drip + 1):
			_put(ov, base, c.x, c.y + (2 if big else 1) + k, dark if k == drip else mid)
	# luka kritis: goresan diagonal panjang (hanya sprite besar)
	if stage >= 3 and big:
		for k in range(-3, 4):
			_put(ov, base, c.x + k, c.y + k, mid)
			_put(ov, base, c.x + k + 1, c.y + k, dark)
