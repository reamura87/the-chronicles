extends StaticBody2D
## A finished building placed in the world as a solid sprite with a small collider; it pops in with a scale tween and swaps its art when the era changes.
##
## Runs as: spawned from code with set_script / new (no .tscn references it); [member building_id] must be set by the spawner before it enters the tree.
## Uses: GameManager (current_era, era_upgraded signal), PixelArtFactory (building sprite texture and art scale).
## Used by: nothing in the repo references it right now (placement code uses Building.gd instead).
## Add here: visuals/collision of a purely decorative placed building.
## Not here: build progress, costs and interaction -> Building.gd or BuildSlot.gd; construction pads -> build_pad.gd.

## Key into PixelArtFactory.get_sprite() and GameManager.buildings, e.g. "api_unggun" or "tenda_purba".
var building_id: String = "api_unggun"
## Sprite2D created in _ready() that shows the building art.
var sprite: Sprite2D

## Builds the sprite and collider, joins the "buildings" group, listens for era changes and plays the pop-in tween.
func _ready() -> void:
	# Group lookup used by other systems to find all buildings.
	add_to_group("buildings")
	
	# Visual child (art is set in _update_visual).
	sprite = Sprite2D.new()
	add_child(sprite)
	
	# Small blocking collider (px) so units cannot walk through the building.
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14, 12)
	col.shape = rect
	col.position = Vector2(0, 2)
	add_child(col)
	
	# -> GameManager.gd: era_upgraded fires when the band reaches a new era.
	GameManager.era_upgraded.connect(_on_era_upgraded)
	_update_visual(GameManager.current_era)
	
	# Pop-in animation: grows from 20% to full size in 0.2 s.
	scale = Vector2(0.2, 0.2)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.2).set_trans(Tween.TRANS_BACK)

## Signal callback: re-skins the building for the new era. [param new_era] is a GameManager.Era value; the name is unused. (GameManager.era_upgraded declares no arguments, so this two-parameter callback does not match it.)
func _on_era_upgraded(new_era: int, _era_name: String) -> void:
	_update_visual(new_era)

## Picks and sizes the sprite for [param era]. A tent upgrades to a stone house from the Bronze Age on.
func _update_visual(era: int) -> void:
	var sprite_key := building_id
	# Visual evolution: the primitive tent becomes a stone house in later eras.
	if building_id == "tenda_purba" and era >= GameManager.Era.ZAMAN_PERUNGGU:
		sprite_key = "rumah_batu"
	sprite.texture = PixelArtFactory.get_sprite(sprite_key)
	sprite.texture = PixelArtFactory.get_sprite(sprite_key)
	# -> PixelArtFactory.gd: sprites are drawn at higher resolution; art_scale_of shrinks them back to world size.
	if sprite.texture:
		var art: float = PixelArtFactory.art_scale_of(sprite.texture)
		sprite.scale = Vector2.ONE / art
		sprite.offset = Vector2(0, -sprite.texture.get_height() * 0.5 + 6.0 * art)
