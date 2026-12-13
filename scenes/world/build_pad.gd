extends Area2D
## Community build pad (Area2D): the player stands on it and wood/stone/food are deposited from the stock bit by bit until the building appears.
## Buildings locked by tech or era cannot be built and the label shows the requirement instead.
##
## Runs as: attached to an Area2D with optional children PadSprite, BuildingSprite, CostLabel; no scene in the repo references it right now.
## Uses: GameManager (spend_resource, buildings, get_building_lock_reason, occupied_cells, register_building, era_upgraded, resources_changed), PixelArtFactory (fallback sprite).
## Used by: world scenes that place pads (none yet).
## Add here: pad deposit rules, lock display, per-era building art for this pad.
## Not here: the simpler pad without locks -> BuildSlot.gd; buildings spawned at runtime with interaction -> Building.gd.



## Key of the building in PixelArtFactory / GameManager.buildings, e.g. "api_unggun".
@export var building_id: String = "api_unggun"
## Display name shown on the cost label (player-facing, Indonesian).
@export var building_name: String = "Api Unggun"
## Wood needed.
@export var cost_kayu: int = 10
## Stone needed.
@export var cost_batu: int = 5
## Food needed.
@export var cost_makanan: int = 0

# Optional art per era; empty slots inherit the previous era's art in _ready().
@export_group("Evolusi Visual Era (opsional)")
## Building art in the Cave Age (era 0); also the fallback for the others.
@export var sprite_zaman_goa: Texture2D
## Building art in the Neolithic (Young Stone) Age (era 1).
@export var sprite_zaman_batu_muda: Texture2D
## Building art in the Bronze Age (era 2).
@export var sprite_zaman_perunggu: Texture2D
## Building art in the Iron Age (era 3).
@export var sprite_zaman_besi: Texture2D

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
## Text from GameManager.get_building_lock_reason(); empty when the building may be built.
var _lock_reason: String = ""

## Optional pad sprite (null when the scene has none).
@onready var pad_sprite: Sprite2D = get_node_or_null("PadSprite") as Sprite2D
## Optional finished-building sprite.
@onready var building_sprite: Sprite2D = get_node_or_null("BuildingSprite") as Sprite2D
## Optional label showing name and paid/needed amounts or the lock reason.
@onready var cost_label: Label = get_node_or_null("CostLabel") as Label

## Connects area and GameManager signals, hides the building sprite, and fills missing per-era sprites.
func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	# -> GameManager.gd: era changes can unlock buildings; resources changes can lift a tech lock.
	GameManager.era_upgraded.connect(_on_era_changed)
	GameManager.resources_changed.connect(_refresh_lock)

	if building_sprite:
		building_sprite.visible = false
	if cost_label:
		cost_label.add_theme_font_size_override("font_size", 7)
		cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost_label.position = Vector2(-40, -34)
		cost_label.size = Vector2(80, 28)

	# Per-era art: use the chosen sprite, otherwise the building sprite from PixelArtFactory (each later era inherits the previous one).
	# -> PixelArtFactory.gd: sprite for this building id.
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

## Draws the dashed outline of the pad (green when buildable, red when locked) because there is no pad sprite.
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

## Deposits one unit every 0.15 s while the player stands on an unlocked, unfinished pad.
func _process(delta: float) -> void:
	if is_built or not chief_inside or _lock_reason != "":
		return

	build_tick_timer += delta
	if build_tick_timer >= 0.15:   # one unit transferred every 0.15 s
		build_tick_timer = 0.0
		_deposit_resources()

## Re-reads the lock reason from GameManager, redraws the outline if it changed and refreshes the label. Connected to resources_changed.
func _refresh_lock() -> void:
	if is_built:
		return
	var reason: String = ""
	# -> GameManager.gd: only known building ids have tech/era requirements.
	if GameManager.buildings.has(building_id):
		reason = GameManager.get_building_lock_reason(building_id)
	if reason != _lock_reason:
		_lock_reason = reason
		queue_redraw()
	_update_label()

## Moves one unit of the first unpaid cost (wood, then stone, then food) from the stock to the pad.
func _deposit_resources() -> void:
	var transferred: bool = false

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

## When all costs are paid: shows the building, marks the map cell occupied and registers it with GameManager.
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
		# -> GameManager.gd: marks the grid cell as occupied so nothing else is placed here.
		GameManager.occupied_cells[Vector2i(global_position / GameManager.TILE_PX)] = building_id
		# -> GameManager.gd: records the building as owned (unlocks its effects).
		if GameManager.has_method("register_building"):
			GameManager.call("register_building", building_id)
		queue_redraw()

## Rebuilds the label: name plus either the lock reason or the paid/needed amounts.
func _update_label() -> void:
	if cost_label == null:
		return
	var lines: Array[String] = [building_name]
	if _lock_reason != "":
		lines.append("" + _lock_reason)
	else:
		if cost_kayu > 0:
			lines.append("Kayu: %d/%d" % [paid_kayu, cost_kayu])
		if cost_batu > 0:
			lines.append("Batu: %d/%d" % [paid_batu, cost_batu])
		if cost_makanan > 0:
			lines.append("Makan: %d/%d" % [paid_makanan, cost_makanan])
	cost_label.text = "\n".join(lines)

## era_upgraded callback (the signal has no arguments): refresh the lock and the building art.
func _on_era_changed() -> void:
	_refresh_lock()
	if is_built:
		_update_building_visual(GameManager.current_era)

## Sets the building sprite for [param era] (0 = Cave, 1 = Neolithic, 2 = Bronze, 3 = Iron) and bottom-aligns it on the pad.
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

## Marks the pad as occupied when the player (or a node named Chief) enters.
func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") or body.name == "Chief":
		chief_inside = true

## Clears the occupied flag when the player leaves.
func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player") or body.name == "Chief":
		chief_inside = false
