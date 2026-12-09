extends Area2D

# ==============================================================================
# PAD BANGUN GOTONG-ROYONG
# Chief berdiri di pad -> resource disetor sedikit demi sedikit sampai bangunan jadi.
# Perbaikan dari versi lama:
#  - typo "sdsasdsasadsasaaaadname" (membuat script error) dihapus
#  - GameManager.era_upgraded tidak punya argumen -> baca GameManager.current_era
#  - tidak lagi butuh enum Era / register_building / sprite "pad" yang tidak ada
#  - bangunan terkunci teknologi/zaman tidak bisa dibangun; label menampilkan syaratnya
# ==============================================================================

@export var building_id: String = "api_unggun"
@export var building_name: String = "Api Unggun"
@export var cost_kayu: int = 10
@export var cost_batu: int = 5
@export var cost_makanan: int = 0

@export_group("Evolusi Visual Era (opsional)")
@export var sprite_zaman_goa: Texture2D
@export var sprite_zaman_batu_muda: Texture2D
@export var sprite_zaman_perunggu: Texture2D
@export var sprite_zaman_besi: Texture2D

var paid_kayu: int = 0
var paid_batu: int = 0
var paid_makanan: int = 0
var is_built: bool = false
var chief_inside: bool = false
var build_tick_timer: float = 0.0
var _lock_reason: String = ""

@onready var pad_sprite: Sprite2D = get_node_or_null("PadSprite") as Sprite2D
@onready var building_sprite: Sprite2D = get_node_or_null("BuildingSprite") as Sprite2D
@onready var cost_label: Label = get_node_or_null("CostLabel") as Label

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	GameManager.era_upgraded.connect(_on_era_changed)
	GameManager.resources_changed.connect(_refresh_lock)

	if building_sprite:
		building_sprite.visible = false
	if cost_label:
		cost_label.add_theme_font_size_override("font_size", 7)
		cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost_label.position = Vector2(-40, -34)
		cost_label.size = Vector2(80, 28)

	# Visual per zaman: pakai sprite pilihan, jika kosong pakai sprite bangunan dari factory
	var fallback: Texture2D = PixelArtFactory.get_sprite(building_id)
	if sprite_zaman_goa == null:
		sprite_zaman_goa = fallback
	if sprite_zaman_batu_muda == null:
		sprite_zaman_batu_muda = sprite_zaman_goa
	if sprite_zaman_perunggu == null:
		sprite_zaman_perunggu = sprite_zaman_batu_muda
	if sprite_zaman_besi == null:
		sprite_zaman_besi = sprite_zaman_perunggu

	_refresh_lock()
	queue_redraw()

# Pad digambar sendiri (garis putus-putus) karena sprite "pad" tidak tersedia
func _draw() -> void:
	if is_built:
		return
	var col: Color = Color("#86efac") if _lock_reason == "" else Color("#f87171")
	col.a = 0.55
	var r := Rect2(-26, -10, 52, 22)
	var x: float = r.position.x
	while x < r.end.x:
		draw_line(Vector2(x, r.position.y), Vector2(minf(x + 5.0, r.end.x), r.position.y), col, 1.0)
		draw_line(Vector2(x, r.end.y), Vector2(minf(x + 5.0, r.end.x), r.end.y), col, 1.0)
		x += 9.0
	var y: float = r.position.y
	while y < r.end.y:
		draw_line(Vector2(r.position.x, y), Vector2(r.position.x, minf(y + 5.0, r.end.y)), col, 1.0)
		draw_line(Vector2(r.end.x, y), Vector2(r.end.x, minf(y + 5.0, r.end.y)), col, 1.0)
		y += 9.0

func _process(delta: float) -> void:
	if is_built or not chief_inside or _lock_reason != "":
		return

	build_tick_timer += delta
	if build_tick_timer >= 0.15:   # transfer resource tiap 0.15 detik
		build_tick_timer = 0.0
		_deposit_resources()

func _refresh_lock() -> void:
	if is_built:
		return
	var reason: String = ""
	if GameManager.buildings.has(building_id):
		reason = GameManager.get_building_lock_reason(building_id)
	if reason != _lock_reason:
		_lock_reason = reason
		queue_redraw()
	_update_label()

func _deposit_resources() -> void:
	var transferred: bool = false

	if paid_kayu < cost_kayu and GameManager.spend_resource("kayu", 1):
		paid_kayu += 1
		transferred = true
	elif paid_batu < cost_batu and GameManager.spend_resource("batu", 1):
		paid_batu += 1
		transferred = true
	elif paid_makanan < cost_makanan and GameManager.spend_resource("makanan", 1):
		paid_makanan += 1
		transferred = true

	if transferred:
		_update_label()
		_check_completion()

func _check_completion() -> void:
	if paid_kayu >= cost_kayu and paid_batu >= cost_batu and paid_makanan >= cost_makanan:
		is_built = true
		if pad_sprite:
			pad_sprite.visible = false
		if cost_label:
			cost_label.visible = false
		if building_sprite:
			building_sprite.visible = true
		_update_building_visual(GameManager.current_era)
		GameManager.occupied_cells[Vector2i(global_position / GameManager.TILE_PX)] = building_id
		if GameManager.has_method("register_building"):
			GameManager.call("register_building", building_id)
		queue_redraw()

func _update_label() -> void:
	if cost_label == null:
		return
	var lines: Array[String] = [building_name]
	if _lock_reason != "":
		lines.append("🔒 " + _lock_reason)
	else:
		if cost_kayu > 0:
			lines.append("Kayu: %d/%d" % [paid_kayu, cost_kayu])
		if cost_batu > 0:
			lines.append("Batu: %d/%d" % [paid_batu, cost_batu])
		if cost_makanan > 0:
			lines.append("Makan: %d/%d" % [paid_makanan, cost_makanan])
	cost_label.text = "\n".join(lines)

func _on_era_changed() -> void:
	_refresh_lock()
	if is_built:
		_update_building_visual(GameManager.current_era)

func _update_building_visual(era: int) -> void:
	if building_sprite == null:
		return
	var tex: Texture2D = sprite_zaman_goa
	match era:
		1:
			tex = sprite_zaman_batu_muda
		2:
			tex = sprite_zaman_perunggu
		3:
			tex = sprite_zaman_besi
	if tex:
		building_sprite.texture = tex
		building_sprite.offset = Vector2(0, -float(tex.get_height()) * 0.5 + 8.0)

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") or body.name == "Chief":
		chief_inside = true

func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player") or body.name == "Chief":
		chief_inside = false
