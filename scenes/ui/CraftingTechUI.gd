extends CanvasLayer
## The crafting and technology windows plus the bottom bar with their buttons.
## [C] opens the crafting panel (tabs Tools / Weapons / Armor / Buildings; only the open tab is built).
## [T] opens the technology panel (TechTreeScreen + the compact era-advance EraRoadsPanel).
## [F8] / [F9] debug shortcuts unlock all techs / force an era upgrade (debug builds only; a Debug button
## folds the debug button row). Layout is designed for a 960x540 viewport.
##
## Runs as: node (CanvasLayer) in scenes/ui/HUD.tscn; in group "survival_tech_ui" (Chief.gd looks for it).
## Uses: SurvivalTechSystem autoload (recipes, techs, eras, equipping, crafting), GameManager (resources, buildings),
##       TechTreeScreen.gd (tree), EraRoadsPanel (era_roads_panel.gd), PixelArtFactory (item icons).
## Used by: HUD.tscn (instanced), Chief.gd (opens/queries it); keyboard input [C] / [T] / Esc is handled here.
## Add here: new tabs or rows in the crafting window, new buttons in the tech window, new debug shortcuts.
## Not here: recipe/tech/era data and rules -> autoload/survival_tech_system.gd; the tech tree drawing -> TechTreeScreen.gd.

## Panel background colour.
const C_PANEL := Color("#1a1f2b")
## Recipe/building row background.
const C_ROW := Color("#242b3a")
## Row background for locked entries.
const C_ROW_LOCK := Color("#1b1e27")
## Row border colour.
const C_LINE := Color("#3b4358")
## Accent colour of the crafting window.
const C_CRAFT := Color("#fbbf24")
## Accent colour of the technology window.
const C_TECH := Color("#38bdf8")
## Text colour of the debug buttons.
const C_DEBUG := Color("#f87171")
## Canvas layer while no panel is open (below the HUD, layer 20).
const LAYER_IDLE: int = 15
## Canvas layer while a panel is open: above the HUD (20) and the village compass (19),
## so HUD bars do not cover the tech tree headers or the crafting list.
const LAYER_PANEL_OPEN: int = 21
## Gap in px between the tech panel and the top edge of the viewport.
const TECH_PANEL_TOP: float = 6.0   # gap between the tech panel and the top of the viewport
## Pixels the tree scrolls per mouse-wheel notch or arrow-key press.
const TECH_SCROLL_STEP: int = 90
## Pixels the pointer must move with the button held before a press on the tree becomes a drag.
const TECH_DRAG_START: float = 8.0
## Space kept free around the tech window on each side of the screen (px).
const TECH_SCREEN_MARGIN: float = 24.0
## Crafting categories in tab order (matches the tabs built in _build_ui()).
const CRAFT_TAB_KEYS: Array[String] = ["tools", "weapons", "armor", "buildings"]

## The crafting window.
var _craft_panel: PanelContainer
## Tab container inside the crafting window.
var _craft_tabs: TabContainer
## The technology window.
var _tech_panel: PanelContainer
## Category key (see [constant CRAFT_TAB_KEYS]) -> the VBoxContainer holding that tab's rows.
var _craft_lists: Dictionary = {}
## The tech tree drawing/interaction widget.
var _tech_tree: TechTreeScreen
## Scroll area around the tech tree: the tree is wider than the screen once there are many eras.
var _tech_scroll: ScrollContainer
## Where the left button went down on the tree (for drag-to-pan); x < 0 when not pressed.
var _tech_drag_from: Vector2 = Vector2(-1.0, -1.0)
## Scroll position when the drag started.
var _tech_drag_scroll: Vector2i = Vector2i.ZERO
## True once the pointer moved past TECH_DRAG_START while pressed: the release is not a click.
var _tech_dragging: bool = false
## The compact era-advance panel under the tree.
var _roads_panel: EraRoadsPanel
## One-line title of the tech window; also shows setup problems in red.
var _tech_header: Label
## Current era name on the bottom bar.
var _era_label: Label
## Equipped tool / weapon / armor on the bottom bar.
var _gear_label: Label
## Short message strip (e.g. why something cannot be researched).
var _toast_label: Label
## Timer tween that hides the toast after a few seconds.
var _toast_tween: Tween
## Button that folds/unfolds the debug row (visible in debug builds only).
var _debug_toggle: Button
## True while the debug row is unfolded.
var _debug_open: bool = false
## Row of debug buttons.
var _debug_box: HFlowContainer

## Builds the UI, connects to SurvivalTechSystem and GameManager so it refreshes when state or resources change.
func _ready() -> void:
	layer = LAYER_IDLE
	add_to_group("survival_tech_ui")
	_build_ui()
	var sys := _get_sys()
	if sys != null and sys.has_signal("state_changed"):
		sys.state_changed.connect(_refresh_all)
		sys.status_message.connect(_show_toast)
	GameManager.resources_changed.connect(_on_resources_changed)
	_refresh_all()

## Refreshes the open panel when the player's resources change.
func _on_resources_changed() -> void:
	if _craft_panel.visible or _tech_panel.visible:
		_refresh_all()

## Sizes the tree's scroll area to the tree, but never wider or taller than the screen allows
## (the header and the era panel under it keep their room). Called when the tech window
## refreshes and when the window is resized.
func _fit_tech_scroll() -> void:
	if _tech_scroll == null or _tech_tree == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var tree: Vector2 = _tech_tree.custom_minimum_size
	var bar: float = 12.0   # room for a scrollbar
	var below: float = _roads_panel.get_combined_minimum_size().y + 70.0   # header, era panel, padding
	var w: float = minf(tree.x, vp.x - TECH_SCREEN_MARGIN * 2.0)
	var h: float = minf(tree.y + (bar if tree.x > w else 0.0), vp.y - TECH_PANEL_TOP - below)
	_tech_scroll.custom_minimum_size = Vector2(maxf(w, 200.0), maxf(h, 160.0))

## Scrolls the tech tree by ([param dx], [param dy]) px.
func _scroll_tech(dx: int, dy: int) -> void:
	_tech_scroll.scroll_horizontal += dx
	_tech_scroll.scroll_vertical += dy

## Scrolling the tech tree, ahead of the tree's own nodes (they stop mouse events, so a plain
## ScrollContainer never sees the wheel over them): wheel = left/right (Shift+wheel = up/down),
## touchpad pan, dragging with the left button, and the arrow / Home / End keys.
func _input(event: InputEvent) -> void:
	if _tech_panel == null or not _tech_panel.visible or _tech_scroll == null:
		return
	var over: bool = _tech_scroll.get_global_rect().has_point(get_viewport().get_mouse_position())
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if over and mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			var dir_sign: int = -1 if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT] else 1
			var step: int = int(float(TECH_SCROLL_STEP) * maxf(mb.factor, 1.0)) * dir_sign
			if mb.shift_pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				_scroll_tech(0, step)
			else:
				_scroll_tech(step, 0)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and over:
				_tech_drag_from = mb.position
				_tech_drag_scroll = Vector2i(_tech_scroll.scroll_horizontal, _tech_scroll.scroll_vertical)
				_tech_dragging = false
			elif not mb.pressed:
				# a drag ends without clicking the node it stopped on
				if _tech_dragging:
					get_viewport().set_input_as_handled()
				_tech_drag_from = Vector2(-1.0, -1.0)
				_tech_dragging = false
	elif event is InputEventMouseMotion and _tech_drag_from.x >= 0.0:
		var moved: Vector2 = (event as InputEventMouseMotion).position - _tech_drag_from
		if not _tech_dragging and moved.length() >= TECH_DRAG_START:
			_tech_dragging = true
		if _tech_dragging:
			_tech_scroll.scroll_horizontal = _tech_drag_scroll.x - int(moved.x)
			_tech_scroll.scroll_vertical = _tech_drag_scroll.y - int(moved.y)
			get_viewport().set_input_as_handled()
	elif event is InputEventPanGesture and over:
		var pan: Vector2 = (event as InputEventPanGesture).delta
		_scroll_tech(int(pan.x * 40.0), int(pan.y * 40.0))
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed:
		match (event as InputEventKey).keycode:
			KEY_LEFT:
				_scroll_tech(-TECH_SCROLL_STEP, 0)
			KEY_RIGHT:
				_scroll_tech(TECH_SCROLL_STEP, 0)
			KEY_HOME:
				_tech_scroll.scroll_horizontal = 0
			KEY_END:
				_tech_scroll.scroll_horizontal = int(_tech_tree.custom_minimum_size.x)
			_:
				return
		get_viewport().set_input_as_handled()

## Keyboard shortcuts: [C] crafting, [T] technology, Esc closes both, F8/F9 debug (only when SurvivalTechSystem.is_debug()).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var sys := _get_sys()
		match event.keycode:
			KEY_C:
				toggle_craft_mode()
			KEY_T:
				toggle_tech_mode()
			KEY_ESCAPE:
				if _craft_panel.visible or _tech_panel.visible:
					_craft_panel.visible = false
					_tech_panel.visible = false
					_sync_layer()
			KEY_F8:
				if sys != null and sys.has_method("is_debug") and sys.is_debug():
					sys.debug_unlock_all_techs()
			KEY_F9:
				if sys != null and sys.has_method("is_debug") and sys.is_debug():
					sys.debug_force_upgrade_era()

## True while the crafting or tech window is showing (others use this to block world input).
func is_panel_open() -> bool:
	return _craft_panel.visible or _tech_panel.visible

## Opens or closes the crafting window (closing the tech window if it opens).
func toggle_craft_mode() -> void:
	_craft_panel.visible = not _craft_panel.visible
	if _craft_panel.visible:
		_tech_panel.visible = false
	_sync_layer()
	_refresh_all()

## Opens or closes the technology window (closing the crafting window if it opens).
func toggle_tech_mode() -> void:
	_tech_panel.visible = not _tech_panel.visible
	if _tech_panel.visible:
		_craft_panel.visible = false
	_sync_layer()
	_refresh_all()

## Draws the open panel above the HUD; drops back below it when every panel is closed.
func _sync_layer() -> void:
	layer = LAYER_PANEL_OPEN if is_panel_open() else LAYER_IDLE

# ==============================================================================
# BUILD
# ==============================================================================
## A rounded panel StyleBoxFlat with [param bg] fill, [param border] outline of [param bw] px and corner [param radius].
func _style(bg: Color, border: Color, radius: int = 8, bw: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

## Theme that shrinks Godot's default tooltip (small font, dark box); applied to the panels so tooltips do not cover the tree.
func _compact_tooltip_theme() -> Theme:
	var th := Theme.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.13, 0.97)
	sb.border_color = Color("#5b6478")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	th.set_stylebox("panel", "TooltipPanel", sb)
	th.set_font_size("font_size", "TooltipLabel", 11)
	th.set_color("font_color", "TooltipLabel", Color("#e5e7eb"))
	return th

## Centres [param c] on screen, 14 px below the middle so the top bar stays visible.
func _center(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
	c.offset_top += 14.0
	c.offset_bottom += 14.0

## A Label with a black outline in [param color] and [param size]; used for the bottom bar text.
func _outlined_label(color: Color, size: int = 13) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_font_size_override("font_size", size)
	return l

## Makes a vertical scroll area; returns the inner VBoxContainer (the ScrollContainer itself is stored in its "scroll" meta).
func _make_scroll() -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	sc.add_child(vb)
	vb.set_meta("scroll", sc)
	return vb

## Creates every control: bottom bar, toast, crafting window (tabs) and technology window (tree, era panel, debug row).
func _build_ui() -> void:
	# ---------- Bottom bar ----------
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 16
	bar.offset_right = -16
	bar.offset_top = -54
	bar.offset_bottom = -26
	bar.add_theme_constant_override("separation", 8)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)

	var btn_craft := Button.new()
	btn_craft.text = " [C] Crafting "
	btn_craft.pressed.connect(toggle_craft_mode)
	bar.add_child(btn_craft)

	var btn_tech := Button.new()
	btn_tech.text = " [T] Teknologi "
	btn_tech.pressed.connect(toggle_tech_mode)
	bar.add_child(btn_tech)

	_era_label = _outlined_label(Color("#facc15"))
	bar.add_child(_era_label)

	_gear_label = _outlined_label(Color("#93c5fd"), 12)
	bar.add_child(_gear_label)

	# ---------- Toast ----------
	_toast_label = _outlined_label(Color.WHITE, 14)
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -270
	_toast_label.offset_right = 270
	_toast_label.offset_top = 56
	_toast_label.offset_bottom = 100
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.visible = false
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var toast_bg := StyleBoxFlat.new()
	toast_bg.bg_color = Color(0.05, 0.07, 0.10, 0.88)
	toast_bg.set_corner_radius_all(6)
	toast_bg.content_margin_left = 10
	toast_bg.content_margin_right = 10
	toast_bg.content_margin_top = 4
	toast_bg.content_margin_bottom = 4
	_toast_label.add_theme_stylebox_override("normal", toast_bg)
	add_child(_toast_label)

	var tooltip_theme: Theme = _compact_tooltip_theme()

	# ---------- Crafting panel ----------
	_craft_panel = PanelContainer.new()
	_craft_panel.custom_minimum_size = Vector2(560, 350)
	_craft_panel.add_theme_stylebox_override("panel", _style(C_PANEL, C_CRAFT, 10, 3))
	_craft_panel.theme = tooltip_theme
	_craft_panel.visible = false
	_center(_craft_panel)
	add_child(_craft_panel)

	var c_vbox := VBoxContainer.new()
	c_vbox.add_theme_constant_override("separation", 6)
	_craft_panel.add_child(c_vbox)

	var c_title := Label.new()
	c_title.text = "CRAFTING PERKAKAS & SENJATA"
	c_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_title.add_theme_color_override("font_color", C_CRAFT)
	c_vbox.add_child(c_title)

	_craft_tabs = TabContainer.new()
	_craft_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c_vbox.add_child(_craft_tabs)
	for pair in [["tools", "Perkakas"], ["weapons", "Senjata"], ["armor", "Pelindung"], ["buildings", "Bangunan"]]:
		var vb: VBoxContainer = _make_scroll()
		var sc: ScrollContainer = vb.get_meta("scroll")
		sc.name = str(pair[1])
		_craft_tabs.add_child(sc)
		_craft_lists[str(pair[0])] = vb
	# Connected after all tabs exist; a tab is built when it is opened.
	_craft_tabs.tab_changed.connect(func(_i: int) -> void:
		if _craft_panel.visible:
			_refresh_all()
	)

	var c_hint := Label.new()
	c_hint.text = "[C] tutup  •  Chief lemah: tanpa alat hanya bisa memetik berry, memungut dahan & kerikil."
	c_hint.add_theme_font_size_override("font_size", 11)
	c_hint.modulate = Color(1, 1, 1, 0.65)
	c_vbox.add_child(c_hint)

	# ---------- Technology panel ----------
	_tech_panel = PanelContainer.new()
	_tech_panel.add_theme_stylebox_override("panel", _style(C_PANEL, C_TECH, 10, 3))
	_tech_panel.theme = tooltip_theme
	_tech_panel.visible = false
	# Docked to the top of the screen (the tree is tall); the bottom bar stays visible.
	_tech_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_tech_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tech_panel.grow_vertical = Control.GROW_DIRECTION_END
	_tech_panel.offset_top = TECH_PANEL_TOP
	_tech_panel.offset_bottom = TECH_PANEL_TOP
	add_child(_tech_panel)

	var t_vbox := VBoxContainer.new()
	t_vbox.add_theme_constant_override("separation", 4)
	_tech_panel.add_child(t_vbox)

	# One row: title + era + legend; the Debug button sits at the right end (debug builds only).
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	t_vbox.add_child(title_row)

	_tech_header = Label.new()
	_tech_header.clip_text = true
	_tech_header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_tech_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tech_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tech_header.add_theme_font_size_override("font_size", 13)
	_tech_header.add_theme_color_override("font_color", C_TECH)
	title_row.add_child(_tech_header)

	_debug_toggle = Button.new()
	_debug_toggle.text = "Debug"
	_debug_toggle.toggle_mode = true
	_debug_toggle.custom_minimum_size = Vector2(28, 22)
	_debug_toggle.add_theme_font_size_override("font_size", 11)
	_debug_toggle.visible = false
	_debug_toggle.toggled.connect(func(on: bool) -> void:
		_debug_open = on
		_debug_box.visible = on
	)
	title_row.add_child(_debug_toggle)

	# The tree sits in a scroll area no wider than the screen; _fit_tech_scroll() sizes it and
	# _input() turns the wheel, drag and arrow keys into scrolling.
	_tech_scroll = ScrollContainer.new()
	_tech_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_tech_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_tech_scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	t_vbox.add_child(_tech_scroll)
	_tech_tree = TechTreeScreen.new()
	_tech_scroll.add_child(_tech_tree)
	get_viewport().size_changed.connect(_fit_tech_scroll)

	# Compact era-advance panel: research gates once, the two roads as side-by-side cards. Presses go to SurvivalTechSystem.upgrade_era().
	_roads_panel = EraRoadsPanel.new()
	_roads_panel.upgrade_requested.connect(func(path: String) -> void:
		var s := _get_sys()
		if s != null:
			s.upgrade_era(path)
	)
	t_vbox.add_child(_roads_panel)

	_debug_box = HFlowContainer.new()
	_debug_box.add_theme_constant_override("h_separation", 6)
	_debug_box.add_theme_constant_override("v_separation", 4)
	_debug_box.visible = false
	t_vbox.add_child(_debug_box)
	# [button text, SurvivalTechSystem method it calls]
	var debug_defs: Array = [
		["Buka Semua Tech [F8]", "debug_unlock_all_techs"],
		["Naik Zaman Gratis [F9]", "debug_force_upgrade_era"],
		["+100 Resource", "debug_grant_resources"],
		["Beri Semua Alat", "debug_give_all_gear"],
		["Reset Progress", "debug_reset_progress"]
	]
	for d in debug_defs:
		var b := Button.new()
		b.text = str(d[0])
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_color_override("font_color", C_DEBUG)
		var method_name: String = str(d[1])
		b.pressed.connect(func() -> void:
			var s := _get_sys()
			if s != null:
				if method_name == "debug_grant_resources":
					s.call(method_name, 100)
				else:
					s.call(method_name)
		)
		_debug_box.add_child(b)

	# Keep the toast above every panel so the reason a tech cannot be researched stays readable.
	move_child(_toast_label, get_child_count() - 1)

# ==============================================================================
# ROW HELPER
# ==============================================================================
## Builds one list row: optional [param icon], [param info_text], and a column of buttons.
## [param buttons] is an Array of {text, disabled, cb (Callable, optional)}. [param dim] greys the row (locked);
## [param tip] is the hover tooltip with the full details. Returns the row.
func _row(info_text: String, buttons: Array, dim: bool = false, icon: Texture2D = null, tip: String = "") -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(C_ROW_LOCK if dim else C_ROW, C_LINE, 6, 1))
	# Hover the row: the full details (cost, stats, durability, description, requirement)
	if tip != "":
		pc.tooltip_text = tip
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	pc.add_child(h)

	if icon != null:
		var logo := TextureRect.new()
		logo.texture = icon
		logo.custom_minimum_size = Vector2(36, 36)
		logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if dim:
			logo.modulate = Color(1, 1, 1, 0.45)
		h.add_child(logo)

	var info := Label.new()
	info.text = info_text
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(340, 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_font_size_override("font_size", 12)
	if dim:
		info.modulate = Color(1, 1, 1, 0.6)
	h.add_child(info)

	if not buttons.is_empty():
		var bv := VBoxContainer.new()
		bv.add_theme_constant_override("separation", 3)
		bv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(bv)
		for spec in buttons:
			var b := Button.new()
			b.text = str(spec.get("text", ""))
			b.disabled = spec.get("disabled", false) == true
			b.custom_minimum_size = Vector2(132, 26)
			b.clip_text = true
			b.add_theme_font_size_override("font_size", 12)
			if spec.has("cb"):
				b.pressed.connect(spec["cb"])
			bv.add_child(b)
	return pc

## A divider between eras: the era's name between two lines.
func _era_header(era_idx: int) -> Control:
	var sys := _get_sys()
	var name_txt: String = sys.get_era_name(era_idx) if sys != null else "Zaman %d" % (era_idx + 1)
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	wrap.add_child(row)
	var l := Label.new()
	l.text = "— %s —" % name_txt
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color("#e7c77a"))
	row.add_child(l)
	var rule := HSeparator.new()
	rule.add_theme_constant_override("separation", 4)
	wrap.add_child(rule)
	return wrap

## Removes and frees every child of [param box].
func _clear(box: Control) -> void:
	for ch in box.get_children():
		box.remove_child(ch)
		ch.queue_free()

## A small, faded wrapped label with [param txt], used for tab hints and empty messages.
func _hint_label(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(500, 0)
	l.add_theme_font_size_override("font_size", 11)
	l.modulate = Color(1, 1, 1, 0.65)
	return l

# ==============================================================================
# REFRESH
# ==============================================================================
## Updates the bottom bar and rebuilds whichever window is open; shows a setup problem instead if _diagnose() finds one.
func _refresh_all() -> void:
	var problem: String = _diagnose()
	if problem != "":
		_show_problem(problem)
		return
	var sys := _get_sys()
	_era_label.text = "[%s]" % sys.get_era_name(sys.current_era)
	_gear_label.text = "Alat: %s   Senjata: %s   Pelindung: %s" % [sys.get_item_label(sys.equipped_tool), sys.get_item_label(sys.equipped_weapon), sys.get_item_label(sys.equipped_armor)]
	if _craft_panel.visible:
		_refresh_craft(sys)
	if _tech_panel.visible:
		_refresh_tech(sys)

## Rebuilds only the crafting tab that is currently open (see [constant CRAFT_TAB_KEYS]).
func _refresh_craft(sys: Node) -> void:
	match CRAFT_TAB_KEYS[clampi(_craft_tabs.current_tab, 0, CRAFT_TAB_KEYS.size() - 1)]:
		"tools":
			_fill_craft_tab(sys, "tools", ["axe", "pickaxe"], "Alat dipilih otomatis (yang terkuat) saat menebang/menambang. Kekuatan lebih tinggi = kerja lebih cepat & bisa material lebih keras.")
		"weapons":
			_fill_craft_tab(sys, "weapons", ["weapon"], "Tangan kosong hanya 1 damage. Senjata aus tiap serangan mengenai musuh.")
		"armor":
			_fill_craft_tab(sys, "armor", ["armor"], "Pelindung mengurangi damage yang diterima, tapi aus tiap terkena serangan.")
		"buildings":
			_fill_buildings_tab(sys)

## Fills the [param key] tab with recipes of the categories [param cats], grouped per era up to the current one, under the hint [param hint].
func _fill_craft_tab(sys: Node, key: String, cats: Array, hint: String) -> void:
	var box: VBoxContainer = _craft_lists[key]
	_clear(box)
	box.add_child(_hint_label(hint))
	# Count of recipes shown, to display a message when there are none.
	var shown: int = 0
	# Recipes grouped by the era they belong to, a divider per era
	for era in range(int(sys.current_era) + 1):
		var group: Array = []
		for r in sys.CRAFTING_RECIPES:
			if str(r["category"]) in cats and int(r["req_era"]) == era:
				group.append(r)
		if group.is_empty():
			continue
		box.add_child(_era_header(era))
		for r in group:
			shown += 1
			_add_recipe_row(box, sys, r)
	if shown == 0:
		box.add_child(_hint_label("Belum ada resep di kategori ini. Naiklah zaman untuk menemukan yang baru."))

## One recipe: logo, name and cost, and on hover the full details.
func _add_recipe_row(box: VBoxContainer, sys: Node, r: Dictionary) -> void:
	var id: String = str(r["id"])
	var stat: String = sys.get_recipe_stat_text(r)
	var req_tech: String = str(r["req_tech"])
	var icon: Texture2D = PixelArtFactory.get_item_icon(id)
	var cost_txt: String = _format_cost(r["cost"])
	if req_tech != "" and not sys.is_tech_unlocked(req_tech):
		var locked_tip: String = "%s\n%s\nBiaya: %s\nButuh riset: %s [T]" % [r["name"], stat, cost_txt, sys.get_tech_name(req_tech)]
		box.add_child(_row("%s\n%s" % [r["name"], stat],
			[{"text": "Terkunci", "disabled": true}], true, icon, locked_tip))
		return
	var dur: int = int(sys.tool_durabilities.get(id, 0))
	var owned_txt: String = ("  •  Dimiliki: %d" % dur) if dur > 0 else ""
	var info: String = "%s  (%s)\n%s%s" % [r["name"], cost_txt, stat, owned_txt]
	var tip: String = "%s\n%s\nBiaya: %s%s\n\n%s" % [r["name"], stat, cost_txt, ("\nDimiliki: %d" % dur) if dur > 0 else "", r["desc"]]
	var btns: Array = []
	var chk: Dictionary = sys.can_craft(id)
	if dur > 0:
		var eq: bool = sys.is_equipped(id)
		btns.append({"text": "Terpakai ✓" if eq else "Pakai", "disabled": eq, "cb": func() -> void: sys.equip_item(id)})
		btns.append({"text": "Buat Ulang", "disabled": not chk["ok"], "cb": func() -> void: sys.craft_item(id)})
	else:
		btns.append({"text": "Buat" if chk["ok"] else str(chk["reason"]), "disabled": not chk["ok"], "cb": func() -> void: sys.craft_item(id)})
	box.add_child(_row(info, btns, false, icon, tip))

## Fills the buildings tab with every building up to the current era, sorted by era then id, showing cost, kind and lock status (GameManager.buildings).
func _fill_buildings_tab(sys: Node) -> void:
	var box: VBoxContainer = _craft_lists["buildings"]
	_clear(box)
	box.add_child(_hint_label("Riset teknologi [T] untuk membuka bentuk rumah & bangunan baru. Bangun lewat Mode Build."))
	var ids: Array = GameManager.buildings.keys()
	ids.sort_custom(func(a, b) -> bool:
		var ea: int = int(GameManager.buildings[a].get("era", 0))
		var eb: int = int(GameManager.buildings[b].get("era", 0))
		return ea < eb if ea != eb else str(a) < str(b)
	)
	for b_id in ids:
		var b: Dictionary = GameManager.buildings[b_id]
		if int(b.get("era", 0)) > sys.current_era:
			continue
		var reason: String = GameManager.get_building_lock_reason(str(b_id))
		var locked: bool = reason != ""
		var status: String = ("" + reason) if locked else "Terbuka"
		var kind: String = "Rumah" if str(b.get("kategori", "")) == "rumah" else "Fasilitas"
		box.add_child(_row("%s  (%s)\n%s • %s" % [b.get("nama", b_id), _format_cost(b.get("cost", {})), kind, status], [], locked))

## Rebuilds the technology window: header text, tree and era panel, and shows the debug row in debug builds.
func _refresh_tech(sys: Node) -> void:
	_tech_header.modulate = Color.WHITE
	_tech_header.text = "TEKNOLOGI — %s     ★ syarat naik zaman     [T]/[Esc] tutup" % sys.get_era_name(sys.current_era)
	_tech_tree.visible = true
	_tech_tree.setup(sys)
	_tech_tree.refresh()

	_roads_panel.visible = true
	_roads_panel.setup(sys)
	_roads_panel.refresh()
	_fit_tech_scroll()

	var dbg: bool = sys.is_debug()
	_debug_toggle.visible = dbg
	_debug_box.visible = dbg and _debug_open

# ==============================================================================
# UTIL
# ==============================================================================
## Formats a cost dictionary {resource: amount} as '10 Kayu, 5 Batu'.
func _format_cost(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k in cost.keys():
		parts.append("%d %s" % [int(cost[k]), str(k).capitalize()])
	return ", ".join(parts)

## Shows [param msg] in colour [param col] for about 3 seconds (a new message restarts the timer).
func _show_toast(msg: String, col: Color) -> void:
	_toast_label.text = msg
	_toast_label.modulate = col
	_toast_label.visible = true
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = _toast_label.create_tween()
	_toast_tween.tween_interval(3.2)
	_toast_tween.tween_callback(func() -> void: _toast_label.visible = false)

## Cached SurvivalTechSystem node, found by _get_sys().
var _sys_cache: Node = null

## Fallback script locations used by _spawn_system() when SurvivalTechSystem is not registered as an autoload.
const SYSTEM_SCRIPT_PATHS: Array[String] = [
	"res://autoload/survival_tech_system.gd", "res://scripts/survival_tech_system.gd",
	"res://systems/survival_tech_system.gd", "res://survival_tech_system.gd"
]

## The SurvivalTechSystem node: the autoload, else a node in group "survival_tech_system", else one created by _spawn_system(). Cached.
func _get_sys() -> Node:
	if is_instance_valid(_sys_cache):
		return _sys_cache
	var n: Node = get_node_or_null("/root/SurvivalTechSystem")
	if n == null:
		n = get_tree().get_first_node_in_group("survival_tech_system")
	if n == null:
		n = _spawn_system()
	_sys_cache = n
	return n

## Last resort when the autoload is missing: creates a SurvivalTechSystem node from its script (same folder first, then SYSTEM_SCRIPT_PATHS) and warns.
## Returns null if no script is found.
func _spawn_system() -> Node:
	var candidates: Array[String] = []
	var my_script: Script = get_script()
	if my_script != null and my_script.resource_path != "":
		candidates.append(my_script.resource_path.get_base_dir() + "/survival_tech_system.gd")
	candidates.append_array(SYSTEM_SCRIPT_PATHS)
	for path in candidates:
		if ResourceLoader.exists(path):
			var node := Node.new()
			node.name = "SurvivalTechSystem"
			node.set_script(load(path))
			get_tree().root.add_child.call_deferred(node)
			push_warning("SurvivalTechSystem dibuat otomatis dari %s. Disarankan didaftarkan sebagai Autoload." % path)
			return node
	return null

## Checks that GameManager and SurvivalTechSystem have the functions this UI needs. Returns "" when all is fine, else the player-facing problem text.
func _diagnose() -> String:
	if not GameManager.has_method("has_resources") or not GameManager.has_method("get_building_lock_reason"):
		return "game_manager.gd masih versi LAMA. Ganti dengan game_manager.gd terbaru (butuh has_resources, spend_resource, get_building_lock_reason)."
	var sys: Node = _get_sys()
	if sys == null:
		return "SurvivalTechSystem tidak ditemukan. Daftarkan survival_tech_system.gd di Project > Project Settings > Globals (Autoload) dengan nama SurvivalTechSystem."
	if not sys.has_method("get_era_name") or not sys.has_signal("state_changed"):
		return "survival_tech_system.gd masih versi LAMA. Ganti dengan survival_tech_system.gd terbaru, lalu jalankan ulang game."
	return ""

## Shows [param msg] in red in the tech header and in every crafting tab, hiding the tree, era panel and debug row.
func _show_problem(msg: String) -> void:
	var col := Color("#f87171")
	_tech_header.text = "" + msg
	_tech_header.modulate = col
	_tech_tree.visible = false
	_roads_panel.visible = false
	for key in _craft_lists.keys():
		var box: VBoxContainer = _craft_lists[key]
		_clear(box)
		box.add_child(_hint_label("" + msg))
	_debug_toggle.visible = false
	_debug_box.visible = false
