extends Area2D
## A construction pad (Area2D): the player stands on it and wood/stone/food are deposited from the stock bit by bit until the building appears.
##
## Runs as: root of BuildSlot.tscn (children PadSprite, BuildingSprite, CostLabel).
## Uses: GameManager (spend_resource, register_building, current_era, Era, era_upgraded), PixelArtFactory (sprites).
## Used by: placed in world scenes; nothing else calls into it.
## Add here: pad cost/deposit behaviour and per-era building art for this simple pad.
## Not here: tech/era locks and the dashed-outline pad -> build_pad.gd; runtime-spawned buildings with interaction -> Building.gd.


## Key of the building in PixelArtFactory / GameManager, e.g. "api_unggun".
@export var building_id: String = "api_unggun"
## Display name shown on the cost label (player-facing, Indonesian).
@export var building_name: String = "Api Unggun"
## Wood needed.
@export var cost_kayu: int = 10
## Stone needed.
@export var cost_batu: int = 5
## Food needed.
@export var cost_makanan: int = 0

# Optional art per era; empty slots are filled from PixelArtFactory in _ready().
@export_group("Evolusi Visual Era")
## Building art in the Cave Age.
@export var sprite_zaman_goa: Texture2D
## Building art in the Neolithic (Young Stone) Age.
@export var sprite_zaman_batu_muda: Texture2D
## Building art in the Bronze Age.
@export var sprite_zaman_perunggu: Texture2D

## Wood deposited so far.
var paid_kayu: int = 0
## Stone deposited so far.
var paid_batu: int = 0
## Food deposited so far.
var paid_makanan: int = 0
## True once every cost is paid and the building is shown.
var is_built: bool = false
## True while the player body is inside the pad area.
var chief_inside: bool = false
## Seconds since the last one-unit deposit.
var build_tick_timer: float = 0.0

## Dirt pad sprite, hidden when built.
@onready var pad_sprite: Sprite2D = $PadSprite
## Finished-building sprite, hidden until built.
@onready var building_sprite: Sprite2D = $BuildingSprite
## Label above the pad listing name and paid/needed amounts.
@onready var cost_label: Label = $CostLabel

## Connects the area and era signals, sets pad art and fills missing per-era sprites.
func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	# -> GameManager.gd: era_upgraded fires on every era change.
	GameManager.era_upgraded.connect(_on_era_upgraded)
	
	# -> PixelArtFactory.gd: pad sprite.
	pad_sprite.texture = PixelArtFactory.get_sprite("pad")
	building_sprite.visible = false
	
	# Small font so the label fits the pixel-art scale.
	cost_label.add_theme_font_size_override("font_size", 7)
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_label.position = Vector2(-40, -34)
	cost_label.size = Vector2(80, 28)
	
	# Fall back to factory sprites when no art was assigned in the editor.
	if building_id == "api_unggun":
		if not sprite_zaman_goa: sprite_zaman_goa = PixelArtFactory.get_sprite("api_unggun")
	else:
		if not sprite_zaman_goa: sprite_zaman_goa = PixelArtFactory.get_sprite("tenda_purba")
		if not sprite_zaman_batu_muda: sprite_zaman_batu_muda = PixelArtFactory.get_sprite("gubuk_neolitikum")
		if not sprite_zaman_perunggu: sprite_zaman_perunggu = PixelArtFactory.get_sprite("rumah_perunggu")
		
	_update_label()

## While the player stands on the pad, deposits one unit every 0.15 s until built.
func _process(delta: float) -> void:
	if is_built or not chief_inside:
		return
		
	build_tick_timer += delta
	if build_tick_timer >= 0.15: # one unit is transferred every 0.15 s
		build_tick_timer = 0.0
		_deposit_resources()

## Moves one unit of the first unpaid cost (wood, then stone, then food) from the stock to the pad.
func _deposit_resources() -> void:
	var transferred := false
	
	# -> GameManager.gd: spend_resource takes 1 unit from stock and returns false when there is none.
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

## When all costs are paid: shows the building and registers it with GameManager.
func _check_completion() -> void:
	if paid_kayu >= cost_kayu and paid_batu >= cost_batu and paid_makanan >= cost_makanan:
		is_built = true
		pad_sprite.visible = false
		cost_label.visible = false
		building_sprite.visible = true
		_update_building_visual(GameManager.current_era)
		# -> GameManager.gd: records the building as owned (unlocks its effects).
		GameManager.register_building(building_id)

## Refreshes the label text with paid/needed amounts.
func _update_label() -> void:
	var text_lines: Array[String] = [building_name]
	if cost_kayu > 0: text_lines.append("Kayu: %d/%d" % [paid_kayu, cost_kayu])
	if cost_batu > 0: text_lines.append("Batu: %d/%d" % [paid_batu, cost_batu])
	if cost_makanan > 0: text_lines.append("Makan: %d/%d" % [paid_makanan, cost_makanan])
	cost_label.text = "\n".join(text_lines)

## Era-changed callback: re-skins the building if it is already built. (GameManager.era_upgraded declares no arguments, so this two-parameter callback does not match it.)
func _on_era_upgraded(new_era_index: int, _era_name: String) -> void:
	if is_built:
		_update_building_visual(new_era_index as int)

## Sets the building sprite for [param era] (a GameManager.Era value) if that era has art.
func _update_building_visual(era: int) -> void:
	match era:
		GameManager.Era.ZAMAN_GOA:
			if sprite_zaman_goa: building_sprite.texture = sprite_zaman_goa
		GameManager.Era.ZAMAN_BATU_MUDA:
			if sprite_zaman_batu_muda: building_sprite.texture = sprite_zaman_batu_muda
		GameManager.Era.ZAMAN_PERUNGGU:
			if sprite_zaman_perunggu: building_sprite.texture = sprite_zaman_perunggu

## Marks the pad as occupied when the player enters it. The name check after "or" contains a typo ("sdsasdsasadsasaaaadname") that errors for non-player bodies; see build_pad.gd for the fixed version.
func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") or body.sdsasdsasadsasaaaadname == "Chief":
		chief_inside = true

## Clears the occupied flag when the player leaves.
func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player") or body.name == "Chief":
		chief_inside = false
