extends CanvasLayer
## On-screen touch controls: a virtual joystick (left) and two round buttons, ACTION and EAT (right).
## They feed the normal input system by injecting fake key presses and pressing InputMap actions, so
## Chief.gd and the HUD need no touch-specific code. Hidden on desktop unless [F9] toggles a preview.
##
## Runs as: autoload "MobileTouchControls" (project.godot), a CanvasLayer drawn above the HUD (layer 22).
## Uses: GameManager (is_in_world, is_building_mode, is_dead, get_resource("makanan") for the stock badge),
## NPCDialogueUI (autoload, hides the controls while its panel is open), hud.gd overlays (group "hud").
## Used by: nobody calls it (Chief.gd just reads the injected ui_* actions and WASD keys); Chief.gd reads the injected ui_* actions and WASD keys; it reacts to touch events and to GameManager state every frame.
## Add here: more touch buttons, a different joystick behaviour, rules for when the controls hide.
## Not here: the real key bindings -> project.godot InputMap; movement itself -> scenes/player/Chief.gd;
## desktop HUD buttons -> scenes/ui/hud.gd.

# ---- Joystick geometry ----
## Radius of the joystick ring, in px (zone-local).
const JOY_OUTER_RADIUS: float = 68.0
## Radius of the draggable knob, in px.
const JOY_KNOB_RADIUS: float = 28.0
## Knob displacement (0..1 of the ring) below which the input counts as zero.
const JOY_DEADZONE: float = 0.16

# ---- State ----
## True on mobile or touchscreen devices (set in _ready).
var _is_mobile_device: bool = false
## True while the [F9] desktop preview is on.
var _pc_preview_enabled: bool = false

# ---- Nodes built in code by _build_touch_ui ----
## Full-screen container of all touch controls; its visibility is the on/off switch.
var _root: Control
## Touch-sensitive area at the bottom-left that receives the joystick events.
var _joy_zone: Control
## Child Control that draws the ring and knob (see _draw_joystick).
var _joy_visual: Control
## Resting ring centre as (x from left, y offset from the zone's bottom), in px.
var _joy_base_default: Vector2 = Vector2(126.0, -126.0)
## Current ring centre in zone-local px; follows the first touch while dragging.
var _joy_center: Vector2 = Vector2.ZERO
## Knob displacement from the ring centre, in px, limited to JOY_OUTER_RADIUS.
var _joy_knob_offset: Vector2 = Vector2.ZERO
## Touch finger index that owns the joystick; -1 = none, -2 = driven by the mouse.
var _joy_touch_index: int = -1
## Last movement vector sent out, each axis -1..1 (zero inside the deadzone).
var _joy_vector: Vector2 = Vector2.ZERO

## Big ACTION button (acts as [E] and [F]).
var _btn_action: PanelContainer
## EAT button (acts as [H]); dimmed when there is no food.
var _btn_eat: PanelContainer
## Badge label on the EAT button showing the food stock.
var _eat_stock_lbl: Label

## Keycode -> true while we hold that fake key down (so it can be released later).
var _held_keys: Dictionary = {}
## InputMap action name -> true while we hold it pressed.
var _held_actions: Dictionary = {}

## Detects touch hardware, builds the controls and sets their first visibility.
func _ready() -> void:
	# Above the HUD; keep working while the game is paused.
	layer = 22
	process_mode = Node.PROCESS_MODE_ALWAYS

	# Mobile export features or any touchscreen turn the controls on.
	_is_mobile_device = (
		OS.has_feature("mobile")
		or OS.has_feature("android")
		or OS.has_feature("ios")
		or DisplayServer.is_touchscreen_available()
	)

	_build_touch_ui()
	_update_visibility_state()

## Handles the [F9] desktop shortcut that shows or hides the touch-control preview.
func _unhandled_input(event: InputEvent) -> void:
	# [F9] on desktop toggles the touch-control preview.
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		_pc_preview_enabled = not _pc_preview_enabled
		_update_visibility_state()
		get_viewport().set_input_as_handled()

## Each frame: re-evaluates visibility and, when shown, refreshes the food count on the EAT button.
func _process(_delta: float) -> void:
	_update_visibility_state()
	if not _root.visible:
		return

	# Refresh the food count on the EAT button.
	# -> GameManager.gd: current food stock ("makanan").
	if is_instance_valid(_eat_stock_lbl):
		var food_count: int = GameManager.get_resource("makanan")
		_eat_stock_lbl.text = str(food_count)
		_btn_eat.modulate = Color(1.0, 1.0, 1.0, 1.0) if food_count > 0 else Color(0.65, 0.65, 0.65, 0.78)

## Shows the controls only on a touch platform (or preview), inside the world, outside build mode and
## with no dialogue, overlay or death screen open. Releases every held input when they hide.
func _update_visibility_state() -> void:
	# -> GameManager.gd: world / build / death flags.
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

## True while something covers the world: the death screen, the NPC dialogue or a HUD overlay.
func _is_any_modal_open() -> bool:
	if GameManager.is_dead:
		return true

	# -> NPCDialogueUI.gd: its root panel is visible while a conversation is open.
	var dlg := get_node_or_null("/root/NPCDialogueUI")
	if dlg and dlg.get("_root") is Control and (dlg.get("_root") as Control).visible:
		return true

	# -> hud.gd (group "hud"): its dialog, save-menu and death overlays.
	for hud in get_tree().get_nodes_in_group("hud"):
		if not is_instance_valid(hud):
			continue
		for overlay_prop in ["npc_dialog_overlay", "save_menu_overlay", "death_overlay"]:
			var ov = hud.get(overlay_prop)
			if ov is Control and (ov as Control).visible:
				return true
	return false

## Builds every control node in code (no scene file): joystick zone, ACTION and EAT buttons, stock badge.
func _build_touch_ui() -> void:
	# ---- Layout: joystick left, buttons right ----
	# Root container; ignores the mouse itself so only its children take touches.
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Joystick touch zone, bottom-left of the screen.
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

	# Anchor for the two buttons, bottom-right of the screen.
	var right_anchor := Control.new()
	right_anchor.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right_anchor.offset_left = -220
	right_anchor.offset_top = -250
	right_anchor.offset_right = 0
	right_anchor.offset_bottom = 0
	right_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(right_anchor)

	# ACTION button: presses both [E] (talk / interact) and [F] (chop / attack), plus the matching actions.
	_btn_action = _create_circle_button(
		"", "AKSI", Color("#b45309"), Color("#fde68a"), 92.0,
		func(pressed: bool) -> void:
			_set_virtual_key(KEY_E, pressed)
			_set_virtual_action("interact", pressed)
			_set_virtual_key(KEY_F, pressed)
			_set_virtual_action("attack", pressed)
			_set_virtual_action("action", pressed)
	)
	_btn_action.position = Vector2(96, 134)
	right_anchor.add_child(_btn_action)

	# EAT button: [H] restores stamina.
	_btn_eat = _create_circle_button(
		"", "MAKAN", Color("#15803d"), Color("#bbf7d0"), 68.0,
		func(pressed: bool) -> void:
			_set_virtual_key(KEY_H, pressed)
			_set_virtual_action("eat", pressed)
	)
	_btn_eat.position = Vector2(124, 48)
	right_anchor.add_child(_btn_eat)

	# Food-stock badge on the EAT button.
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

## Builds a round touch button of [param diameter] px with a big [param icon_txt] and a small [param sub_txt],
## coloured by [param bg_col] / [param border_col]. [param on_toggle] is called with true on press and false on release.
## Handles both real touches and the mouse (for the desktop preview). Returns the button.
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

	# Meta "_touch_idx": finger index holding the button, -1 = mouse, -99 = not pressed.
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

## Puts the ring back at its resting spot and the knob at its centre; called on resize and on release.
func _reset_joystick_position() -> void:
	if not is_instance_valid(_joy_zone):
		return
	_joy_center = Vector2(_joy_base_default.x, _joy_zone.size.y + _joy_base_default.y)
	_joy_knob_offset = Vector2.ZERO
	_joy_visual.queue_redraw()

## Joystick input: a touch (or the left mouse button) starts a drag, drag events move the knob, release resets it.
## The ring centre is placed where the finger first lands, kept inside the zone.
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

## Moves the knob toward [param touch_pos] (zone-local), limits it to the ring, applies the deadzone and sends the vector out.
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

## Draw callback of _joy_visual: ring, direction dots and knob; brighter while touched.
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

## Turns the joystick vector [param vec] (-1..1 per axis) into analog presses of ui_* and move_* actions,
## plus WASD fake keys past a 0.25 threshold, so both action-based and key-based code see the movement.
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

## Presses [param action_name] with [param strength] (0..1), or releases it if we held it and strength is ~0.
func _set_analog_action(action_name: String, strength: float) -> void:
	if not InputMap.has_action(action_name):
		return
	if strength > 0.01:
		Input.action_press(action_name, strength)
		_held_actions[action_name] = true
	elif _held_actions.get(action_name, false):
		Input.action_release(action_name)
		_held_actions[action_name] = false

## Fully presses or releases [param action_name]; ignored if the action is not in the InputMap.
func _set_virtual_action(action_name: String, pressed: bool) -> void:
	if not InputMap.has_action(action_name):
		return
	if pressed:
		Input.action_press(action_name, 1.0)
		_held_actions[action_name] = true
	else:
		Input.action_release(action_name)
		_held_actions[action_name] = false

## Sends a fake key event for [param keycode] to the engine, only when its state changes.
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

## Resets the joystick and releases every fake key and action we still hold (used when the controls hide).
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
