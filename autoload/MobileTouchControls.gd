extends CanvasLayer

# ==============================================================================
# MOBILE TOUCH CONTROLS (VIRTUAL JOYSTICK + TOMBOL GABUNGAN [AKSI] & [MAKAN])
# - Terhubung langsung ke GameManager.is_building_mode (otomatis hilang saat Build)
# - Tombol AKSI menggabungkan Tebang/Serang [F] dan Bicara/Interaksi [E]
# - Tekan [F9] di PC untuk simulasi tampilan & kontrol sentuh
# ==============================================================================

const JOY_OUTER_RADIUS: float = 68.0
const JOY_KNOB_RADIUS: float = 28.0
const JOY_DEADZONE: float = 0.16

var _is_mobile_device: bool = false
var _pc_preview_enabled: bool = false

var _root: Control
var _joy_zone: Control
var _joy_visual: Control
var _joy_base_default: Vector2 = Vector2(126.0, -126.0)
var _joy_center: Vector2 = Vector2.ZERO
var _joy_knob_offset: Vector2 = Vector2.ZERO
var _joy_touch_index: int = -1
var _joy_vector: Vector2 = Vector2.ZERO

var _btn_action: PanelContainer
var _btn_eat: PanelContainer
var _eat_stock_lbl: Label

var _held_keys: Dictionary = {}
var _held_actions: Dictionary = {}

func _ready() -> void:
	layer = 22
	process_mode = Node.PROCESS_MODE_ALWAYS

	_is_mobile_device = (
		OS.has_feature("mobile")
		or OS.has_feature("android")
		or OS.has_feature("ios")
		or DisplayServer.is_touchscreen_available()
	)

	_build_touch_ui()
	_update_visibility_state()

func _unhandled_input(event: InputEvent) -> void:
	# Pintasan F9 di PC untuk menampilkan/menyembunyikan simulasi kontrol HP
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		_pc_preview_enabled = not _pc_preview_enabled
		_update_visibility_state()
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	_update_visibility_state()
	if not _root.visible:
		return

	# Perbarui jumlah stok makanan pada tombol Makan [H]
	if is_instance_valid(_eat_stock_lbl):
		var food_count: int = int(GameManager.resources.get("makanan", 0))
		_eat_stock_lbl.text = str(food_count)
		_btn_eat.modulate = Color(1.0, 1.0, 1.0, 1.0) if food_count > 0 else Color(0.65, 0.65, 0.65, 0.78)

func _update_visibility_state() -> void:
	var enabled_platform: bool = _is_mobile_device or _pc_preview_enabled
	var in_world: bool = GameManager.is_in_world
	var build_active: bool = GameManager.is_building_mode
	var dialogue_open: bool = _is_any_modal_open()

	var should_show: bool = enabled_platform and in_world and (not build_active) and (not dialogue_open)
	if _root.visible != should_show:
		_root.visible = should_show
		_joy_zone.mouse_filter = Control.MOUSE_FILTER_STOP if should_show else Control.MOUSE_FILTER_IGNORE
		_btn_action.mouse_filter = Control.MOUSE_FILTER_STOP if should_show else Control.MOUSE_FILTER_IGNORE
		_btn_eat.mouse_filter = Control.MOUSE_FILTER_STOP if should_show else Control.MOUSE_FILTER_IGNORE
		if not should_show:
			_release_all_inputs()

func _is_any_modal_open() -> bool:
	if GameManager.is_dead:
		return true

	# Cek NPCDialogueUI autoload
	var dlg := get_node_or_null("/root/NPCDialogueUI")
	if dlg and dlg.get("_root") is Control and (dlg.get("_root") as Control).visible:
		return true

	# Cek overlay di HUD.gd (dialog NPC, menu save, death overlay)
	for hud in get_tree().get_nodes_in_group("hud"):
		if not is_instance_valid(hud):
			continue
		for overlay_prop in ["npc_dialog_overlay", "save_menu_overlay", "death_overlay"]:
			var ov = hud.get(overlay_prop)
			if ov is Control and (ov as Control).visible:
				return true
	return false

# ==============================================================================
# PEMBANGUNAN ANTARMUKA SENTUH (JOYSTICK KIRI & 2 TOMBOL AKSI KANAN)
# ==============================================================================
func _build_touch_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 1. Area Sentuh Virtual Joystick (Pojok Kiri Bawah Layar)
	_joy_zone = Control.new()
	_joy_zone.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_zone.offset_left = 0
	_joy_zone.offset_top = -300
	_joy_zone.offset_right = 310
	_joy_zone.offset_bottom = 0
	_joy_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	_joy_zone.gui_input.connect(_on_joy_zone_gui_input)
	_root.add_child(_joy_zone)

	_joy_visual = Control.new()
	_joy_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_visual.draw.connect(_draw_joystick)
	_joy_zone.add_child(_joy_visual)
	_joy_zone.resized.connect(_reset_joystick_position)
	call_deferred("_reset_joystick_position")

	# 2. Wadah Tombol Aksi di Pojok Kanan Bawah (Hanya AKSI & MAKAN)
	var right_anchor := Control.new()
	right_anchor.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right_anchor.offset_left = -220
	right_anchor.offset_top = -250
	right_anchor.offset_right = 0
	right_anchor.offset_bottom = 0
	right_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(right_anchor)

	# Tombol Utama Gabungan: Aksi / Tebang [F] + Bicara / Interaksi [E]
	_btn_action = _create_circle_button(
		"⚡", "AKSI", Color("#b45309"), Color("#fde68a"), 92.0,
		func(pressed: bool) -> void:
			_set_virtual_key(KEY_E, pressed)
			_set_virtual_action("interact", pressed)
			_set_virtual_key(KEY_F, pressed)
			_set_virtual_action("attack", pressed)
			_set_virtual_action("action", pressed)
	)
	_btn_action.position = Vector2(96, 134)
	right_anchor.add_child(_btn_action)

	# Tombol Makan Pulihkan Stamina [H] + Lencana Stok
	_btn_eat = _create_circle_button(
		"🍖", "MAKAN", Color("#15803d"), Color("#bbf7d0"), 68.0,
		func(pressed: bool) -> void:
			_set_virtual_key(KEY_H, pressed)
			_set_virtual_action("eat", pressed)
	)
	_btn_eat.position = Vector2(124, 48)
	right_anchor.add_child(_btn_eat)

	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.position = Vector2(44, -4)
	var b_style := StyleBoxFlat.new()
	b_style.bg_color = Color("#1c1917")
	b_style.border_color = Color("#fde047")
	b_style.set_border_width_all(2)
	b_style.set_corner_radius_all(9)
	b_style.content_margin_left = 6
	b_style.content_margin_right = 6
	badge.add_theme_stylebox_override("panel", b_style)
	_btn_eat.add_child(badge)

	_eat_stock_lbl = Label.new()
	_eat_stock_lbl.text = "0"
	_eat_stock_lbl.add_theme_font_size_override("font_size", 11)
	_eat_stock_lbl.add_theme_color_override("font_color", Color("#fef08a"))
	badge.add_child(_eat_stock_lbl)

func _create_circle_button(icon_txt: String, sub_txt: String, bg_col: Color, border_col: Color, diameter: float, on_toggle: Callable) -> PanelContainer:
	var btn := PanelContainer.new()
	btn.custom_minimum_size = Vector2(diameter, diameter)
	btn.size = Vector2(diameter, diameter)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP

	var radius: int = int(diameter * 0.5)
	var st_normal := StyleBoxFlat.new()
	st_normal.bg_color = Color(bg_col.r, bg_col.g, bg_col.b, 0.78)
	st_normal.border_color = Color(border_col.r, border_col.g, border_col.b, 0.85)
	st_normal.set_border_width_all(3)
	st_normal.set_corner_radius_all(radius)
	st_normal.shadow_color = Color(0, 0, 0, 0.45)
	st_normal.shadow_size = 5

	var st_pressed := st_normal.duplicate()
	st_pressed.bg_color = bg_col.lightened(0.22)
	st_pressed.border_color = Color.WHITE
	st_pressed.set_border_width_all(4)

	btn.add_theme_stylebox_override("panel", st_normal)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", -2)
	btn.add_child(vbox)

	var icon_lbl := Label.new()
	icon_lbl.text = icon_txt
	icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_lbl.add_theme_font_size_override("font_size", 26 if diameter >= 85.0 else 20)
	vbox.add_child(icon_lbl)

	var lbl := Label.new()
	lbl.text = sub_txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 11 if diameter >= 85.0 else 10)
	lbl.add_theme_color_override("font_color", Color("#f8fafc"))
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 2)
	vbox.add_child(lbl)

	btn.set_meta("_touch_idx", -99)
	btn.gui_input.connect(func(event: InputEvent) -> void:
		if not _root.visible:
			return
		var cur_idx: int = int(btn.get_meta("_touch_idx"))
		if event is InputEventScreenTouch:
			if event.pressed and cur_idx == -99:
				btn.set_meta("_touch_idx", event.index)
				btn.add_theme_stylebox_override("panel", st_pressed)
				btn.scale = Vector2(0.92, 0.92)
				on_toggle.call(true)
				get_viewport().set_input_as_handled()
			elif not event.pressed and event.index == cur_idx:
				btn.set_meta("_touch_idx", -99)
				btn.add_theme_stylebox_override("panel", st_normal)
				btn.scale = Vector2.ONE
				on_toggle.call(false)
				get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and cur_idx == -99:
				btn.set_meta("_touch_idx", -1)
				btn.add_theme_stylebox_override("panel", st_pressed)
				btn.scale = Vector2(0.92, 0.92)
				on_toggle.call(true)
				get_viewport().set_input_as_handled()
			elif not event.pressed and cur_idx == -1:
				btn.set_meta("_touch_idx", -99)
				btn.add_theme_stylebox_override("panel", st_normal)
				btn.scale = Vector2.ONE
				on_toggle.call(false)
				get_viewport().set_input_as_handled()
	)

	return btn

# ==============================================================================
# LOGIKA VIRTUAL JOYSTICK & SIMULASI INPUT ARAH
# ==============================================================================
func _reset_joystick_position() -> void:
	if not is_instance_valid(_joy_zone):
		return
	_joy_center = Vector2(_joy_base_default.x, _joy_zone.size.y + _joy_base_default.y)
	_joy_knob_offset = Vector2.ZERO
	_joy_visual.queue_redraw()

func _on_joy_zone_gui_input(event: InputEvent) -> void:
	if not _root.visible:
		return

	if event is InputEventScreenTouch:
		if event.pressed and _joy_touch_index == -1:
			_joy_touch_index = event.index
			_joy_center = event.position.clamp(
				Vector2(JOY_OUTER_RADIUS + 16.0, JOY_OUTER_RADIUS + 16.0),
				_joy_zone.size - Vector2(JOY_OUTER_RADIUS + 16.0, JOY_OUTER_RADIUS + 16.0)
			)
			_update_joystick_drag(event.position)
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == _joy_touch_index:
			_joy_touch_index = -1
			_reset_joystick_position()
			_apply_movement_vector(Vector2.ZERO)
			get_viewport().set_input_as_handled()

	elif event is InputEventScreenDrag and event.index == _joy_touch_index:
		_update_joystick_drag(event.position)
		get_viewport().set_input_as_handled()

	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _joy_touch_index == -1:
			_joy_touch_index = -2
			_joy_center = event.position.clamp(
				Vector2(JOY_OUTER_RADIUS + 16.0, JOY_OUTER_RADIUS + 16.0),
				_joy_zone.size - Vector2(JOY_OUTER_RADIUS + 16.0, JOY_OUTER_RADIUS + 16.0)
			)
			_update_joystick_drag(event.position)
			get_viewport().set_input_as_handled()
		elif not event.pressed and _joy_touch_index == -2:
			_joy_touch_index = -1
			_reset_joystick_position()
			_apply_movement_vector(Vector2.ZERO)
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion and _joy_touch_index == -2:
		_update_joystick_drag(event.position)
		get_viewport().set_input_as_handled()

func _update_joystick_drag(touch_pos: Vector2) -> void:
	var delta_vec: Vector2 = touch_pos - _joy_center
	var dist: float = delta_vec.length()
	if dist > JOY_OUTER_RADIUS:
		_joy_knob_offset = delta_vec.normalized() * JOY_OUTER_RADIUS
	else:
		_joy_knob_offset = delta_vec

	var norm_vec: Vector2 = _joy_knob_offset / JOY_OUTER_RADIUS
	if norm_vec.length() < JOY_DEADZONE:
		norm_vec = Vector2.ZERO

	_apply_movement_vector(norm_vec)
	_joy_visual.queue_redraw()

func _draw_joystick() -> void:
	var is_active: bool = (_joy_touch_index != -1)
	var ring_alpha: float = 0.55 if is_active else 0.34
	var knob_alpha: float = 0.88 if is_active else 0.62

	_joy_visual.draw_circle(_joy_center, JOY_OUTER_RADIUS, Color(0.11, 0.09, 0.08, ring_alpha))
	_joy_visual.draw_arc(_joy_center, JOY_OUTER_RADIUS, 0.0, TAU, 48, Color(0.96, 0.87, 0.70, ring_alpha + 0.25), 3.0, true)

	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_joy_visual.draw_circle(_joy_center + dir * (JOY_OUTER_RADIUS - 12.0), 3.0, Color(0.99, 0.94, 0.82, 0.45))

	var knob_pos: Vector2 = _joy_center + _joy_knob_offset
	_joy_visual.draw_circle(knob_pos + Vector2(0, 3), JOY_KNOB_RADIUS, Color(0, 0, 0, 0.35))
	_joy_visual.draw_circle(knob_pos, JOY_KNOB_RADIUS, Color(0.85, 0.66, 0.42, knob_alpha))
	_joy_visual.draw_arc(knob_pos, JOY_KNOB_RADIUS, 0.0, TAU, 36, Color(1.0, 0.96, 0.86, knob_alpha), 2.5, true)

func _apply_movement_vector(vec: Vector2) -> void:
	_joy_vector = vec

	var left_str: float = maxf(0.0, -vec.x)
	var right_str: float = maxf(0.0, vec.x)
	var up_str: float = maxf(0.0, -vec.y)
	var down_str: float = maxf(0.0, vec.y)

	_set_analog_action("ui_left", left_str)
	_set_analog_action("ui_right", right_str)
	_set_analog_action("ui_up", up_str)
	_set_analog_action("ui_down", down_str)

	_set_analog_action("move_left", left_str)
	_set_analog_action("move_right", right_str)
	_set_analog_action("move_up", up_str)
	_set_analog_action("move_down", down_str)

	_set_virtual_key(KEY_A, left_str > 0.25)
	_set_virtual_key(KEY_D, right_str > 0.25)
	_set_virtual_key(KEY_W, up_str > 0.25)
	_set_virtual_key(KEY_S, down_str > 0.25)

func _set_analog_action(action_name: String, strength: float) -> void:
	if not InputMap.has_action(action_name):
		return
	if strength > 0.01:
		Input.action_press(action_name, strength)
		_held_actions[action_name] = true
	elif _held_actions.get(action_name, false):
		Input.action_release(action_name)
		_held_actions[action_name] = false

func _set_virtual_action(action_name: String, pressed: bool) -> void:
	if not InputMap.has_action(action_name):
		return
	if pressed:
		Input.action_press(action_name, 1.0)
		_held_actions[action_name] = true
	else:
		Input.action_release(action_name)
		_held_actions[action_name] = false

func _set_virtual_key(keycode: Key, pressed: bool) -> void:
	var was_pressed: bool = bool(_held_keys.get(keycode, false))
	if was_pressed == pressed:
		return
	_held_keys[keycode] = pressed

	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	ev.echo = false
	Input.parse_input_event(ev)

func _release_all_inputs() -> void:
	_joy_touch_index = -1
	_reset_joystick_position()
	_apply_movement_vector(Vector2.ZERO)

	for k in _held_keys.keys():
		if bool(_held_keys[k]):
			_set_virtual_key(k as Key, false)
	for act in _held_actions.keys():
		if bool(_held_actions[act]):
			_set_virtual_action(str(act), false)
