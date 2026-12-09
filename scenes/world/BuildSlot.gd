extends Area2D

@export var building_id: String = "api_unggun"
@export var building_name: String = "Api Unggun"
@export var cost_kayu: int = 10
@export var cost_batu: int = 5
@export var cost_makanan: int = 0

@export_group("Evolusi Visual Era")
@export var sprite_zaman_goa: Texture2D
@export var sprite_zaman_batu_muda: Texture2D
@export var sprite_zaman_perunggu: Texture2D

var paid_kayu: int = 0
var paid_batu: int = 0
var paid_makanan: int = 0
var is_built: bool = false
var chief_inside: bool = false
var build_tick_timer: float = 0.0

@onready var pad_sprite: Sprite2D = $PadSprite
@onready var building_sprite: Sprite2D = $BuildingSprite
@onready var cost_label: Label = $CostLabel

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	GameManager.era_upgraded.connect(_on_era_upgraded)
	
	pad_sprite.texture = PixelArtFactory.get_sprite("pad")
	building_sprite.visible = false
	
	# Kecilkan ukuran font agar pas dengan skala pixel art
	cost_label.add_theme_font_size_override("font_size", 7)
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_label.position = Vector2(-40, -34)
	cost_label.size = Vector2(80, 28)
	
	if building_id == "api_unggun":
		if not sprite_zaman_goa: sprite_zaman_goa = PixelArtFactory.get_sprite("api_unggun")
	else:
		if not sprite_zaman_goa: sprite_zaman_goa = PixelArtFactory.get_sprite("tenda_purba")
		if not sprite_zaman_batu_muda: sprite_zaman_batu_muda = PixelArtFactory.get_sprite("gubuk_neolitikum")
		if not sprite_zaman_perunggu: sprite_zaman_perunggu = PixelArtFactory.get_sprite("rumah_perunggu")
		
	_update_label()

func _process(delta: float) -> void:
	if is_built or not chief_inside:
		return
		
	build_tick_timer += delta
	if build_tick_timer >= 0.15: # Transfer resource tiap 0.15 detik
		build_tick_timer = 0.0
		_deposit_resources()

func _deposit_resources() -> void:
	var transferred := false
	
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
		pad_sprite.visible = false
		cost_label.visible = false
		building_sprite.visible = true
		_update_building_visual(GameManager.current_era)
		GameManager.register_building(building_id)

func _update_label() -> void:
	var text_lines: Array[String] = [building_name]
	if cost_kayu > 0: text_lines.append("Kayu: %d/%d" % [paid_kayu, cost_kayu])
	if cost_batu > 0: text_lines.append("Batu: %d/%d" % [paid_batu, cost_batu])
	if cost_makanan > 0: text_lines.append("Makan: %d/%d" % [paid_makanan, cost_makanan])
	cost_label.text = "\n".join(text_lines)

func _on_era_upgraded(new_era_index: int, _era_name: String) -> void:
	if is_built:
		_update_building_visual(new_era_index as int)

func _update_building_visual(era: int) -> void:
	match era:
		GameManager.Era.ZAMAN_GOA:
			if sprite_zaman_goa: building_sprite.texture = sprite_zaman_goa
		GameManager.Era.ZAMAN_BATU_MUDA:
			if sprite_zaman_batu_muda: building_sprite.texture = sprite_zaman_batu_muda
		GameManager.Era.ZAMAN_PERUNGGU:
			if sprite_zaman_perunggu: building_sprite.texture = sprite_zaman_perunggu

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") or body.sdsasdsasadsasaaaadname == "Chief":
		chief_inside = true

func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player") or body.name == "Chief":
		chief_inside = false
