extends Area2D
## A piece of meat dropped by a dead animal: it hops out, bobs on the ground and flies to the player when picked up, adding food (and any extra parts of the kill) to the stock.
##
## Runs as: MeatDrop.tscn root (Area2D), or created with this script by Fauna.gd (res://scenes/world/MeatDrop.gd) and placed with [method setup].
## Uses: GameManager (pick_up, skilled_yield, resource_name, is_dead), PixelArtFactory ("drop_daging" sprite).
## Used by: Fauna.gd (spawns it when an animal dies).
## Add here: pickup behaviour/visuals of meat drops (auto-collect range, fly-in speed, popup text).
## Not here: what the animal drops and how much -> Fauna.gd; generic resource gathering -> ResourceNode.gd.


## Meat ("makanan") granted on pickup, before the hunter skill bonus. Set by [method setup].
var food_amount: int = 1
## Other parts of the kill carried with this cut: resource -> amount (Fauna sets it).
var extra: Dictionary = {}
## World position where the drop started its hop (the corpse).
var _spawn_origin: Vector2 = Vector2.ZERO
## World position where the drop lands after the hop.
var _landing_pos: Vector2 = Vector2.ZERO
## Seconds elapsed in the landing hop.
var _hop_timer: float = 0.0
## Length of the landing hop in seconds.
var _hop_duration: float = 0.25
## Phase of the idle up/down bobbing (radians).
var _bob_time: float = 0.0
## True once pickup has started: the drop is flying toward the player.
var _is_collecting: bool = false
## True after the stock was credited; guards against double pickup while queue_free is pending.
var _collected_done: bool = false
## Meat sprite (children: shadow, sprite, collider are all built in _ready()).
var _sprite: Sprite2D

## Positions the drop before it enters the tree. [param world_pos] is the corpse position, [param amount] the meat count (min 1), [param spread_offset] how far it is thrown from the corpse.
func setup(world_pos: Vector2, amount: int, spread_offset: Vector2) -> void:
	food_amount = maxi(1, amount)
	_spawn_origin = world_pos
	_landing_pos = world_pos + spread_offset
	global_position = world_pos

## Builds the shadow, meat sprite and pickup collider, and hooks click/touch pickup.
func _ready() -> void:
	# Group so other code can find all pickups on the ground.
	add_to_group("collectible_drop")
	z_index = 4
	input_pickable = true

	# Flat dark ellipse-like shadow under the meat.
	var shadow := Sprite2D.new()
	var sh_img := Image.create(12, 6, false, Image.FORMAT_RGBA8)
	sh_img.fill(Color(0, 0, 0, 0.35))
	shadow.texture = ImageTexture.create_from_image(sh_img)
	shadow.position = Vector2(0, 5)
	add_child(shadow)

	# Meat sprite, scaled back to world size (art is drawn at a higher resolution).
	_sprite = Sprite2D.new()
	_sprite.texture = PixelArtFactory.get_sprite("drop_daging")
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2.ONE / PixelArtFactory.art_scale_of(_sprite.texture)
	add_child(_sprite)

	# Collision circle (px) used only for click/touch picking.
	var col := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 24.0
	col.shape = circle
	add_child(col)

	# Mouse click or screen tap on the drop starts collecting it.
	input_event.connect(_on_area_input_event)

## Starts collection when the drop is clicked or tapped.
func _on_area_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if _collected_done or _is_collecting:
		return
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		_is_collecting = true

## Keyboard pickup: E, Space or F collects the drop when the player is within 68 px.
func _unhandled_input(event: InputEvent) -> void:
	if _collected_done or _is_collecting:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_E, KEY_SPACE, KEY_F]:
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if is_instance_valid(player) and global_position.distance_to(player.global_position) <= 68.0:
			_is_collecting = true

## Per-frame state: hop, then fly-in when collecting, otherwise bob and auto-pickup near the player.
func _process(delta: float) -> void:
	if _collected_done:
		return

	# 1. Thrown arc: slide from the corpse to the landing point with a sine height.
	if _hop_timer < _hop_duration:
		_hop_timer += delta
		var t: float = clampf(_hop_timer / _hop_duration, 0.0, 1.0)
		global_position = _spawn_origin.lerp(_landing_pos, t)
		if _sprite:
			_sprite.position.y = -sin(t * PI) * 14.0
		return

	var player := get_tree().get_first_node_in_group("player") as Node2D

	# 2. Fly to the player's chest, then credit the stock.
	if _is_collecting:
		if not is_instance_valid(player):
			_finish_collect()
			return
		var target_pos: Vector2 = player.global_position + Vector2(0.0, -14.0)
		global_position = global_position.move_toward(target_pos, 340.0 * delta)
		if global_position.distance_to(target_pos) <= 14.0:
			_finish_collect()
		return

	# 3. Idle bobbing; the player walking within 56 px starts collection automatically.
	_bob_time += delta * 4.5
	if _sprite:
		_sprite.position.y = -2.0 + sin(_bob_time) * 2.0

	if is_instance_valid(player) and not GameManager.is_dead:
		if global_position.distance_to(player.global_position) <= 56.0:
			_is_collecting = true

## Credits the meat and extra parts to the stock, shows a popup and frees the drop.
func _finish_collect() -> void:
	if _collected_done:
		return
	_collected_done = true
	# A hunter's skill brings home more meat (design/social-ladder.md section 2).
	# -> GameManager.gd: applies the "buru" skill bonus to the meat amount.
	food_amount = GameManager.skilled_yield("makanan", food_amount, "buru")
	# -> GameManager.gd: adds to stock (bag/village); returns how much was actually kept.
	var kept: int = GameManager.pick_up("makanan", food_amount)
	# One popup line per resource gained.
	var parts: Array[String] = ["+%d Makanan" % kept]
	for k in extra:
		if int(extra[k]) > 0:
			parts.append("+%d %s" % [GameManager.pick_up(str(k), int(extra[k])), GameManager.resource_name(str(k))])
	_spawn_pickup_popup("  ".join(parts))
	queue_free()

## Floating green label at the drop position that rises and fades over 0.75 s. [param text_msg] is the text.
func _spawn_pickup_popup(text_msg: String) -> void:
	var root: Node = get_tree().current_scene
	if not root:
		return
	var lbl := Label.new()
	lbl.text = text_msg
	lbl.global_position = global_position + Vector2(-34.0, -28.0)
	lbl.z_index = 30
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color("#86efac"))
	lbl.add_theme_color_override("font_outline_color", Color("#052e16"))
	lbl.add_theme_constant_override("outline_size", 3)
	root.add_child(lbl)

	var tw := lbl.create_tween()
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y - 24.0, 0.75)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.75)
	tw.tween_callback(lbl.queue_free)
