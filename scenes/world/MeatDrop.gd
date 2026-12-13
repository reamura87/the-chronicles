extends Area2D

var food_amount: int = 1
## Other parts of the kill carried with this cut: resource -> amount (Fauna sets it).
var extra: Dictionary = {}
var _spawn_origin: Vector2 = Vector2.ZERO
var _landing_pos: Vector2 = Vector2.ZERO
var _hop_timer: float = 0.0
var _hop_duration: float = 0.25
var _bob_time: float = 0.0
var _is_collecting: bool = false
var _collected_done: bool = false
var _sprite: Sprite2D

func setup(world_pos: Vector2, amount: int, spread_offset: Vector2) -> void:
	food_amount = maxi(1, amount)
	_spawn_origin = world_pos
	_landing_pos = world_pos + spread_offset
	global_position = world_pos

func _ready() -> void:
	add_to_group("collectible_drop")
	z_index = 4
	input_pickable = true

	var shadow := Sprite2D.new()
	var sh_img := Image.create(12, 6, false, Image.FORMAT_RGBA8)
	sh_img.fill(Color(0, 0, 0, 0.35))
	shadow.texture = ImageTexture.create_from_image(sh_img)
	shadow.position = Vector2(0, 5)
	add_child(shadow)

	_sprite = Sprite2D.new()
	_sprite.texture = PixelArtFactory.get_sprite("drop_daging")
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2.ONE / PixelArtFactory.art_scale_of(_sprite.texture)
	add_child(_sprite)

	var col := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 24.0
	col.shape = circle
	add_child(col)

	input_event.connect(_on_area_input_event)

func _on_area_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if _collected_done or _is_collecting:
		return
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		_is_collecting = true

func _unhandled_input(event: InputEvent) -> void:
	if _collected_done or _is_collecting:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_E, KEY_SPACE, KEY_F]:
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if is_instance_valid(player) and global_position.distance_to(player.global_position) <= 68.0:
			_is_collecting = true

func _process(delta: float) -> void:
	if _collected_done:
		return

	# 1. Terpental jatuh ke tanah
	if _hop_timer < _hop_duration:
		_hop_timer += delta
		var t: float = clampf(_hop_timer / _hop_duration, 0.0, 1.0)
		global_position = _spawn_origin.lerp(_landing_pos, t)
		if _sprite:
			_sprite.position.y = -sin(t * PI) * 14.0
		return

	var player := get_tree().get_first_node_in_group("player") as Node2D

	# 2. Terbang masuk ke Kepala Desa
	if _is_collecting:
		if not is_instance_valid(player):
			_finish_collect()
			return
		var target_pos: Vector2 = player.global_position + Vector2(0.0, -14.0)
		global_position = global_position.move_toward(target_pos, 340.0 * delta)
		if global_position.distance_to(target_pos) <= 14.0:
			_finish_collect()
		return

	# 3. Melayang ringan & otomatis terambil saat Kepala Desa mendekat
	_bob_time += delta * 4.5
	if _sprite:
		_sprite.position.y = -2.0 + sin(_bob_time) * 2.0

	if is_instance_valid(player) and not GameManager.is_dead:
		if global_position.distance_to(player.global_position) <= 56.0:
			_is_collecting = true

func _finish_collect() -> void:
	if _collected_done:
		return
	_collected_done = true
	# A hunter's skill brings home more meat (design/social-ladder.md §2).
	food_amount = GameManager.skilled_yield("makanan", food_amount, "buru")
	var kept: int = GameManager.pick_up("makanan", food_amount)
	var parts: Array[String] = ["+%d Makanan" % kept]
	for k in extra:
		if int(extra[k]) > 0:
			parts.append("+%d %s" % [GameManager.pick_up(str(k), int(extra[k])), GameManager.resource_name(str(k))])
	_spawn_pickup_popup("  ".join(parts))
	queue_free()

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
