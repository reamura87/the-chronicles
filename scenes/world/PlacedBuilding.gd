extends StaticBody2D

var building_id: String = "api_unggun"
var sprite: Sprite2D

func _ready() -> void:
	add_to_group("buildings")
	
	sprite = Sprite2D.new()
	add_child(sprite)
	
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14, 12)
	col.shape = rect
	col.position = Vector2(0, 2)
	add_child(col)
	
	GameManager.era_upgraded.connect(_on_era_upgraded)
	_update_visual(GameManager.current_era)
	
	# Animasi membesar saat baru diletakkan
	scale = Vector2(0.2, 0.2)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.2).set_trans(Tween.TRANS_BACK)

func _on_era_upgraded(new_era: int, _era_name: String) -> void:
	_update_visual(new_era)

func _update_visual(era: int) -> void:
	var sprite_key := building_id
	# Evolusi visual tenda purba menjadi rumah batu di zaman lebih tinggi
	if building_id == "tenda_purba" and era >= GameManager.Era.ZAMAN_PERUNGGU:
		sprite_key = "rumah_batu"
	sprite.texture = PixelArtFactory.get_sprite(sprite_key)
	sprite.texture = PixelArtFactory.get_sprite(sprite_key)
	if sprite.texture:
		var art: float = PixelArtFactory.art_scale_of(sprite.texture)
		sprite.scale = Vector2.ONE / art
		sprite.offset = Vector2(0, -sprite.texture.get_height() * 0.5 + 6.0 * art)
