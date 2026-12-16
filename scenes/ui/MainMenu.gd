extends Control
## The main menu scene: the title screen (Continue / New Game / Load Game / Settings / Quit) and, behind New Game
## and Load Game, the world-creation page (character appearance, scenario, world name, seed, world map preview)
## and the save-slot list. Starting or loading a game switches to the loading scene.
##
## Runs as: root script of scenes/ui/MainMenu.tscn (the game's main scene).
## Uses: GameManager (start_new_world, load_from_path, saves, era names), Rulesets (scenarios and races),
##       PixelArtFactory (character preview), WorldGen (seed map preview, on a worker thread),
##       GameSettings.gd (audio/window options), TitleScene.gd (backdrop), AmbientBackground.gd, UIStyle.gd (look).
## Used by: nothing calls it; it is the entry scene, and it hands over to LoadingScreen.tscn.
## Add here: new options on the world-creation page, new title-menu entries, save-slot list changes.
## Not here: settings storage -> GameSettings.gd; the backdrop picture -> TitleScene.gd / TitleArt.gd; world generation -> WorldGen.

## The scene started when a game begins or is loaded (it loads the world).
const WORLD_SCENE_PATH: String = "res://scenes/ui/LoadingScreen.tscn"

## Appearance options (skin, hair, styles, faces, outfits) come from the races of the
## active ruleset (races.json). "hair_style" and "face_shape" in an appearance are recipe ids; the menu
## walks the race's list of them, so _pick holds the position in that list.
const OPTION_LISTS: Dictionary = {"skin_index": "skin", "hair_index": "hair", "hair_style": "hair_styles", "face_shape": "faces", "outfit_index": "outfits"}
## Appearance keys whose stored value is a recipe id (not a list index) -> the field of the list entry that holds it.
const RECIPE_KEYS: Dictionary = {"hair_style": "style", "face_shape": "face"}

## Facing directions the character preview cycles through (PixelArtFactory direction names).
const PREVIEW_DIRS: Array[String] = ["down", "diag_down", "side", "diag_up", "up"]
## Player-facing names for PREVIEW_DIRS, same order.
const DIR_LABELS: Array[String] = ["Front", "Front Diagonal", "Side", "Back Diagonal", "Back"]

## The appearance being built: skin_index (skin colour), hair_index (hair colour), hair_style (hair style recipe id), face_shape (face recipe id), outfit_index (outfit); passed to GameManager.start_new_world().
var selected_appearance: Dictionary = {
	"skin_index": 1,
	"hair_index": 0,
	"hair_style": 2,
	"face_shape": 0,
	"outfit_index": 0
}
## Index of the picked race in Rulesets.races().
var race_idx: int = 0
## For hair_style and face_shape: position in the race's option list of the chosen recipe (selected_appearance holds the recipe id).
var _pick: Dictionary = {"hair_style": 2, "face_shape": 0}
## Shows the picked race name (only built when the ruleset has several races).
var race_value_lbl: Label
## Row holding the skin colour swatches.
var skin_row: HBoxContainer
## Row holding the hair colour swatches.
var hair_row: HBoxContainer
## Index into PREVIEW_DIRS of the facing shown in the preview.
var preview_dir_idx: int = 1
## Walk-animation frame (0..4) of the preview.
var preview_step: int = 0
## Seconds since the preview frame last advanced.
var preview_timer: float = 0.0

## Input: the player character's name.
var player_name_edit: LineEdit
## Input: the world's name.
var world_name_edit: LineEdit
## Input: world seed (a number or any word, hashed).
var seed_edit: LineEdit
## Custom control that draws the character preview.
var preview_stage: PreviewStage
## Shows the generated world map for the current seed.
var seed_map_preview: TextureRect
## Shows the picked hair style name.
var style_value_lbl: Label
## Shows the picked face name.
var face_value_lbl: Label
## Shows the picked outfit name.
var outfit_value_lbl: Label
## Shows the preview's facing name.
var dir_lbl: Label
## Name shown under the preview (follows the name input).
var name_tag: Label

## The skin colour swatch buttons.
var skin_buttons: Array[Button] = []
## The hair colour swatch buttons.
var hair_buttons: Array[Button] = []
## Says whether the hair is a built-in style or one the player painted.
var hair_custom_lbl: Label
## The open hair painter, or null.
var _hair_painter: HairPaintEditor

## Tab button: New World.
var tab_btn_new: Button
## Tab button: Load Game.
var tab_btn_load: Button
## The New World page.
var tab_new_world: Control
## The Load Game page.
var tab_load_game: Control
## Column that holds one card per save slot.
var load_list_container: VBoxContainer
## The big 'start adventure' button (pulses).
var start_btn: Button
## Scenario (ruleset) picker on the world page, and the header line that names it.
var scenario_value_lbl: Label
var scenario_desc_lbl: Label
var scenario_header_lbl: Label
## Ruleset ids the picker cycles through; the worldwide one first.
var _scenario_ids: Array[String] = []
## The scenario a new world starts in when the player does not pick another.
const DEFAULT_SCENARIO: String = "ancient_world"

## The title screen layer (backdrop, menu, credit).
var front: Control
## The world-creation / load-game layer (hidden until New Game or Load Game).
var creation: Control
## The painted backdrop of the title screen.
var title_scene: TitleScene
## The title menu buttons column.
var menu_box: VBoxContainer
## The settings panel (replaces the title menu when open).
var settings_panel: PanelContainer
## Path of the most recent save ('' if none); what Continue loads.
var _latest_save: String = ""

## Worker thread generating the seed map preview (world generation is slow, ~1 s).
var _map_thread: Thread
## True while the map thread runs.
var _map_busy: bool = false
## Seed the preview should show.
var _map_seed: int = 0
## Seconds until a new map job starts (waits for typing to stop); negative = nothing pending.
var _map_debounce: float = -1.0


## Draws the character preview at an integer scale (sharp pixels) with a warm glow behind it and an elliptical shadow ring at the feet.
class PreviewStage extends Control:
	## Animation clock in seconds (glow pulse).
	var t: float = 0.0
	## Current character frame.
	var tex: Texture2D
	## Lowest used pixel row of the sprite, so the shadow sits at the feet.
	var feet_px: int = 0

	## Sets the character frame [param new_tex] and measures where its feet are.
	func set_character(new_tex: Texture2D) -> void:
		tex = new_tex
		if tex:
			var img: Image = tex.get_image()
			if img:
				var r: Rect2i = img.get_used_rect()
				if r.size.y > 0:
					feet_px = maxi(feet_px, r.end.y)
		queue_redraw()

	## Advances the clock and redraws.
	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	## Draws glow, shadow ring and the character (integer scale, centred, feet on the floor line).
	func _draw() -> void:
		var floor_pad: float = 20.0
		var tsz := Vector2(32.0, 40.0)
		if tex:
			tsz = tex.get_size()
		var feet: float = float(feet_px) if feet_px > 0 else tsz.y
		var avail := Vector2(size.x - 12.0, size.y - floor_pad - 6.0)
		var s: int = maxi(1, int(floor(minf(avail.x / tsz.x, avail.y / tsz.y))))
		var floor_y: float = size.y - floor_pad + 4.0
		var pos := Vector2((size.x - tsz.x * float(s)) * 0.5, floor_y - feet * float(s))

		# Warm light behind the character.
		var gc := Vector2(size.x * 0.5, floor_y - tsz.y * float(s) * 0.45)
		for i in range(7):
			draw_circle(gc, size.x * (0.14 + float(i) * 0.06),
				Color(1.0, 0.62, 0.2, 0.035 * (1.0 + 0.15 * sin(t * 2.0))))

		# Elliptical shadow and ring on the floor.
		draw_set_transform(Vector2(size.x * 0.5, floor_y), 0.0, Vector2(1.0, 0.28))
		draw_circle(Vector2.ZERO, size.x * 0.30, Color(0, 0, 0, 0.5))
		draw_arc(Vector2.ZERO, size.x * 0.33, 0.0, TAU, 48, Color(0.98, 0.75, 0.25, 0.55), 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if tex:
			draw_texture_rect(tex, Rect2(pos, tsz * float(s)), false)


## Prunes leftover debug worlds, applies saved settings, builds the title screen and creation pages, and fades in.
func _ready() -> void:
	GameManager.prune_debug_worlds()
	GameManager.is_in_world = false
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	get_viewport().size_changed.connect(_on_viewport_resized)

	# -> GameSettings.gd: put the saved volume / window options into effect.
	GameSettings.apply(GameSettings.read())
	# Two layers: the title screen (front) and the hidden creation page.
	_build_front()
	creation = Control.new()
	creation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	creation.visible = false
	add_child(creation)
	_build_ui()
	_refresh_swatch_borders()
	_update_character_preview()
	_update_seed_map_preview()
	_refresh_load_slots()
	_switch_tab(0, false)

	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.6)

	# Gentle pulse on the start button.
	if start_btn:
		var pulse := create_tween().set_loops()
		pulse.tween_property(start_btn, "modulate", Color(1.15, 1.08, 0.92), 0.9).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(start_btn, "modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE)


## Keeps the menu filling the window when it is resized.
func _on_viewport_resized() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size


## Starts the debounced seed-map job when due and advances the preview's walk frame every 0.25 s.
func _process(delta: float) -> void:
	if _map_debounce >= 0.0:
		_map_debounce -= delta
		if _map_debounce < 0.0:
			if _map_busy:
				_map_debounce = 0.1      # previous map still computing, retry shortly
			else:
				_start_map_thread()
	preview_timer += delta
	if preview_timer >= 0.25:
		preview_timer = 0.0
		preview_step = (preview_step % 4) + 1
		_update_character_preview()


# ============================== TITLE SCREEN ==============================
## The first screen: the last save's life painted behind a plain menu, and the credit.
func _build_front() -> void:
	front = Control.new()
	front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(front)
	title_scene = TitleScene.new()
	front.add_child(title_scene)

	menu_box = VBoxContainer.new()
	menu_box.alignment = BoxContainer.ALIGNMENT_CENTER
	menu_box.add_theme_constant_override("separation", 6)
	_place_right(menu_box)
	front.add_child(menu_box)

	settings_panel = _build_settings()
	_place_right(settings_panel)
	settings_panel.visible = false
	front.add_child(settings_panel)

	var credit := UIStyle.make_label(GameManager.GAME_CREDIT, 13, Color(1, 1, 1, 0.82))
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credit.anchor_left = 0.0
	credit.anchor_right = 1.0
	credit.anchor_top = 1.0
	credit.anchor_bottom = 1.0
	credit.offset_top = -36
	credit.offset_bottom = -12
	front.add_child(credit)
	_refresh_front()


## Anchors [param c] in the middle of the right side of the screen.
func _place_right(c: Control) -> void:
	c.anchor_left = 0.6
	c.anchor_right = 0.94
	c.anchor_top = 0.5
	c.anchor_bottom = 0.5
	c.offset_top = -170
	c.offset_bottom = 170


## Repaints the backdrop from the latest save and rebuilds the menu (Continue needs a save).
func _refresh_front() -> void:
	_latest_save = GameManager.latest_save_path()
	var meta: Dictionary = GameManager.read_save_metadata(_latest_save) if _latest_save != "" else {}
	title_scene.show_scene(TitleScene.describe(meta))
	for c in menu_box.get_children():
		c.queue_free()
	var cont := _menu_button("Continue", _on_continue_pressed, not meta.is_empty())
	menu_box.add_child(cont)
	if not meta.is_empty():
		var era_idx: int = clampi(int(meta.get("current_era", 0)), 0, GameManager.era_names.size() - 1)
		var note := UIStyle.make_label("%s · %s" % [str(meta.get("world_name", "World")), GameManager.era_names[era_idx]], 12, Color(1, 1, 1, 0.7))
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		menu_box.add_child(note)
	var new_btn := _menu_button("New Game", _show_creation.bind(0))
	menu_box.add_child(new_btn)
	menu_box.add_child(_menu_button("Load Game", _show_creation.bind(1)))
	menu_box.add_child(_menu_button("Settings", _toggle_settings))
	menu_box.add_child(_menu_button("Quit", func() -> void: get_tree().quit()))
	(new_btn if cont.disabled else cont).call_deferred("grab_focus")


## A menu entry: plain capital words that turn gold under the pointer or keyboard focus.
func _menu_button(text: String, on_press: Callable, enabled: bool = true) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.disabled = not enabled
	b.add_theme_font_size_override("font_size", 24)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.94))
	b.add_theme_color_override("font_hover_color", UIStyle.GOLD)
	b.add_theme_color_override("font_focus_color", UIStyle.GOLD)
	b.add_theme_color_override("font_pressed_color", UIStyle.AMBER)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.32))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	b.add_theme_constant_override("outline_size", 4)
	b.pressed.connect(on_press)
	return b


## Esc steps back: from settings or a page to the title menu.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if creation.visible:
			_show_front()
		elif settings_panel.visible:
			_toggle_settings()
		else:
			return
		get_viewport().set_input_as_handled()


## Continue: loads the latest save (GameManager.load_from_path) and goes to the loading scene.
func _on_continue_pressed() -> void:
	if _latest_save != "" and GameManager.load_from_path(_latest_save):
		get_tree().change_scene_to_file(WORLD_SCENE_PATH)


## Opens world creation (tab 0) or the save list (tab 1).
func _show_creation(tab: int) -> void:
	settings_panel.visible = false
	menu_box.visible = true
	front.visible = false
	creation.visible = true
	if tab == 1:
		_refresh_load_slots()
	_switch_tab(tab)


## Back to the title screen from the creation page.
func _show_front() -> void:
	creation.visible = false
	front.visible = true
	_refresh_front()


## Shows or hides the settings panel (swapping with the title menu).
func _toggle_settings() -> void:
	settings_panel.visible = not settings_panel.visible
	menu_box.visible = not settings_panel.visible


## Music and sound volume, mute and full screen, saved as they change (GameSettings).
func _build_settings() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.box(Color(0.05, 0.04, 0.03, 0.78), Color(1, 1, 1, 0.18), 1, 10, 22.0, 18.0))
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var head := UIStyle.make_label("SETTINGS", 22, Color.WHITE)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	var cur: Dictionary = GameSettings.read()
	for row in [["Music", "music"], ["Sound effects", "sfx"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var l := UIStyle.make_label(row[0], 15, UIStyle.CREAM)
		l.custom_minimum_size = Vector2(110, 0)
		h.add_child(l)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = float(cur[row[1]])
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var key: String = row[1]
		sl.value_changed.connect(func(v: float) -> void: _set_setting(key, v))
		h.add_child(sl)
		box.add_child(h)
	for row in [["Mute sound", "muted"], ["Full screen", "fullscreen"]]:
		var cb := CheckBox.new()
		cb.text = row[0]
		cb.button_pressed = bool(cur[row[1]])
		cb.add_theme_font_size_override("font_size", 15)
		var key: String = row[1]
		cb.toggled.connect(func(on: bool) -> void: _set_setting(key, on))
		box.add_child(cb)
	var back := _menu_button("Back", _toggle_settings)
	back.add_theme_font_size_override("font_size", 18)
	box.add_child(back)
	return panel


## Writes one setting ([param key], [param value]) through GameSettings.gd; called as sliders and checkboxes change.
func _set_setting(key: String, value: Variant) -> void:
	var cur: Dictionary = GameSettings.read()
	cur[key] = value
	GameSettings.write(cur)


# ============================== BUILD UI ==============================
## Builds the creation page: ambient background, scrolling margin, header, the two tabs and a footer line.
func _build_ui() -> void:
	var bg := AmbientBackground.new()
	bg.glow_pos = Vector2(0.5, 1.08)
	creation.add_child(bg)

	# Vertical scroll as a safety net: a very small window scrolls instead of clipping.
	var outer := ScrollContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	creation.add_child(outer)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 8)
	outer.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 10)
	margin.add_child(root_vbox)

	root_vbox.add_child(_build_header())

	tab_new_world = _build_new_world_tab()
	root_vbox.add_child(tab_new_world)

	tab_load_game = _build_load_tab()
	root_vbox.add_child(tab_load_game)

	var footer := UIStyle.make_label("The same seed always makes the same world.", 10, UIStyle.DIM)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.clip_text = true
	root_vbox.add_child(footer)


## Header row: back button, scenario name, and the New World / Load Game tab buttons.
func _build_header() -> Control:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)

	var btn_back := Button.new()
	btn_back.text = "Back"
	btn_back.custom_minimum_size = Vector2(96, 38)
	UIStyle.style_button(btn_back, "secondary", 13, true)
	btn_back.pressed.connect(_show_front)
	header.add_child(btn_back)

	var scenario := UIStyle.make_label("Scenario: %s" % Rulesets.info.get("name", "Ancient World"), 12, UIStyle.MUTED)
	scenario_header_lbl = scenario
	scenario.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scenario.clip_text = true
	header.add_child(scenario)

	var tabs_panel := PanelContainer.new()
	tabs_panel.add_theme_stylebox_override("panel", UIStyle.box(Color(0.07, 0.05, 0.035, 0.85), UIStyle.EDGE, 2, 12, 4.0, 4.0))
	header.add_child(tabs_panel)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	tabs_panel.add_child(tabs)

	tab_btn_new = Button.new()
	tab_btn_new.text = "New World"
	tab_btn_new.custom_minimum_size = Vector2(124, 32)
	tab_btn_new.pressed.connect(_switch_tab.bind(0))
	tabs.add_child(tab_btn_new)

	tab_btn_load = Button.new()
	tab_btn_load.text = "Load Game"
	tab_btn_load.custom_minimum_size = Vector2(124, 32)
	tab_btn_load.pressed.connect(_on_tab_load_pressed)
	tabs.add_child(tab_btn_load)

	return header


## The New World page: left the character panel (preview, rotate buttons, name, race, colours, hair, face, outfit), right the world panel (scenario, world name, seed, map preview, start button).
func _build_new_world_tab() -> Control:
	var tab := HBoxContainer.new()
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_theme_constant_override("separation", 12)

	# ---------- LEFT PANEL: CHARACTER ----------
	var char_panel := PanelContainer.new()
	char_panel.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.EDGE, 0.86, 14.0, 12.0))
	char_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	char_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	char_panel.size_flags_stretch_ratio = 1.5
	tab.add_child(char_panel)

	var char_root := VBoxContainer.new()
	char_root.add_theme_constant_override("separation", 8)
	char_panel.add_child(char_root)
	char_root.add_child(UIStyle.section_header("① Customise the Chief", "Choose how the tribe's leader looks"))

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	char_root.add_child(cols)

	# Preview column.
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(160, 0)
	left.add_theme_constant_override("separation", 4)
	cols.add_child(left)

	preview_stage = PreviewStage.new()
	preview_stage.custom_minimum_size = Vector2(160, 130)
	preview_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_stage.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	left.add_child(preview_stage)

	name_tag = UIStyle.make_label("Chief", 14, UIStyle.CREAM)
	name_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_tag.clip_text = true
	left.add_child(name_tag)

	var rot_row := HBoxContainer.new()
	rot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rot_row.add_theme_constant_override("separation", 4)
	left.add_child(rot_row)

	var btn_rot_l := Button.new()
	btn_rot_l.text = "◀"
	btn_rot_l.custom_minimum_size = Vector2(34, 28)
	UIStyle.style_button(btn_rot_l, "secondary", 12, true)
	btn_rot_l.pressed.connect(_rotate_preview.bind(-1))
	rot_row.add_child(btn_rot_l)

	dir_lbl = UIStyle.make_label("", 11, UIStyle.MUTED)
	dir_lbl.custom_minimum_size = Vector2(84, 0)
	dir_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dir_lbl.clip_text = true
	rot_row.add_child(dir_lbl)

	var btn_rot_r := Button.new()
	btn_rot_r.text = "▶"
	btn_rot_r.custom_minimum_size = Vector2(34, 28)
	UIStyle.style_button(btn_rot_r, "secondary", 12, true)
	btn_rot_r.pressed.connect(_rotate_preview.bind(1))
	rot_row.add_child(btn_rot_r)

	# Form column.
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(scroll)

	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 8)
	scroll.add_child(form)

	var name_row := _form_row(form, "Name")
	player_name_edit = LineEdit.new()
	player_name_edit.text = "Chief"
	player_name_edit.max_length = 24
	player_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_line_edit(player_name_edit, 13)
	player_name_edit.text_changed.connect(func(t: String) -> void:
		name_tag.text = t if t.strip_edges() != "" else "Chief"
	)
	name_row.add_child(player_name_edit)

	if Rulesets.races().size() > 1:
		race_value_lbl = _add_cycle_selector(form, "Race", "race")
	skin_row = _form_row(form, "Skin Colour")
	hair_row = _form_row(form, "Hair Colour")
	_apply_race()

	style_value_lbl = _add_cycle_selector(form, "Hair Style", "hair_style")
	var paint_row := _form_row(form, "Custom Hair")
	var btn_paint := Button.new()
	btn_paint.text = "🖌 Lukis Rambut Sendiri"
	btn_paint.tooltip_text = "Lukis bagian depan rambut; sisi belakang dan samping dibuat otomatis"
	btn_paint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_paint.custom_minimum_size = Vector2(0, 30)
	UIStyle.style_button(btn_paint, "secondary", 12, true)
	btn_paint.pressed.connect(_open_hair_painter)
	paint_row.add_child(btn_paint)
	var btn_unpaint := Button.new()
	btn_unpaint.text = "✕"
	btn_unpaint.tooltip_text = "Pakai gaya rambut bawaan lagi"
	btn_unpaint.custom_minimum_size = Vector2(30, 30)
	UIStyle.style_button(btn_unpaint, "secondary", 12, true)
	btn_unpaint.pressed.connect(_clear_custom_hair)
	paint_row.add_child(btn_unpaint)
	hair_custom_lbl = UIStyle.make_label("", 10, UIStyle.MUTED)
	form.add_child(hair_custom_lbl)
	face_value_lbl = _add_cycle_selector(form, "Face", "face_shape")
	outfit_value_lbl = _add_cycle_selector(form, "Outfit", "outfit_index")

	var btn_rand := Button.new()
	btn_rand.text = "Random Look"
	btn_rand.custom_minimum_size = Vector2(0, 32)
	UIStyle.style_button(btn_rand, "secondary", 13, true)
	btn_rand.pressed.connect(_randomize_appearance)
	form.add_child(btn_rand)

	# ---------- RIGHT PANEL: WORLD ----------
	var world_panel := PanelContainer.new()
	world_panel.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.EDGE, 0.86, 14.0, 12.0))
	world_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	world_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(world_panel)

	var world_vbox := VBoxContainer.new()
	world_vbox.add_theme_constant_override("separation", 8)
	world_panel.add_child(world_vbox)
	world_vbox.add_child(UIStyle.section_header("② World Creation", "Every seed gives birth to a different continent"))

	scenario_value_lbl = _add_cycle_selector(world_vbox, "Scenario", "scenario")
	scenario_desc_lbl = UIStyle.make_label("", 10, UIStyle.MUTED)
	scenario_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scenario_desc_lbl.custom_minimum_size = Vector2(0, 28)
	world_vbox.add_child(scenario_desc_lbl)

	var wname_row := _form_row(world_vbox, "World Name")
	world_name_edit = LineEdit.new()
	world_name_edit.text = str(Rulesets.info.get("name", "Ancient World"))
	world_name_edit.max_length = 32
	world_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_line_edit(world_name_edit, 13)
	wname_row.add_child(world_name_edit)

	var seed_row := _form_row(world_vbox, "World Seed")
	seed_edit = LineEdit.new()
	seed_edit.text = str(randi_range(100000, 99999999))
	seed_edit.placeholder_text = "Number / word..."
	seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_line_edit(seed_edit, 13)
	seed_edit.text_changed.connect(func(_t: String) -> void: _update_seed_map_preview())
	seed_row.add_child(seed_edit)

	var btn_rand_seed := Button.new()
	btn_rand_seed.text = "Random"
	btn_rand_seed.tooltip_text = "Random seed"
	btn_rand_seed.custom_minimum_size = Vector2(36, 32)
	UIStyle.style_button(btn_rand_seed, "secondary", 13, true)
	btn_rand_seed.pressed.connect(func() -> void:
		seed_edit.text = str(randi_range(100000, 99999999))
		_update_seed_map_preview()
	)
	seed_row.add_child(btn_rand_seed)

	var map_frame := PanelContainer.new()
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_frame.add_theme_stylebox_override("panel", UIStyle.box(Color(0.04, 0.03, 0.02, 0.9), Color("#5a3f26"), 2, 10, 8.0, 6.0))
	world_vbox.add_child(map_frame)

	var map_vbox := VBoxContainer.new()
	map_vbox.add_theme_constant_override("separation", 4)
	map_frame.add_child(map_vbox)

	var cap := UIStyle.make_label("World Map 32,000×32,000 · wraps at the edges · random starting point", 10, UIStyle.MUTED)
	cap.clip_text = true
	map_vbox.add_child(cap)

	seed_map_preview = TextureRect.new()
	seed_map_preview.custom_minimum_size = Vector2(0, 70)
	seed_map_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_map_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	seed_map_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seed_map_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	seed_map_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_vbox.add_child(seed_map_preview)

	var legend := HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", 10)
	legend.add_theme_constant_override("v_separation", 2)
	map_vbox.add_child(legend)
	for b in range(WorldGen.BIOME_COUNT):
		var sw := ColorRect.new()
		sw.color = WorldGen.map_color(b)
		sw.custom_minimum_size = Vector2(15, 11)
		sw.tooltip_text = WorldGen.BIOME_NAMES[b]
		sw.mouse_filter = Control.MOUSE_FILTER_STOP
		legend.add_child(sw)

	# Scenarios = rulesets found on disk; the default (ancient world) is listed first.
	var found: Dictionary = Rulesets.list_rulesets()
	_scenario_ids.assign(found.keys())
	_scenario_ids.sort()
	if DEFAULT_SCENARIO in _scenario_ids:
		_scenario_ids.erase(DEFAULT_SCENARIO)
		_scenario_ids.push_front(DEFAULT_SCENARIO)
	_apply_scenario(_scenario_ids[0] if not _scenario_ids.is_empty() else str(Rulesets.info.get("id", "")))

	start_btn = Button.new()
	start_btn.text = "▶  START THE ADVENTURE"
	start_btn.custom_minimum_size = Vector2(0, 46)
	UIStyle.style_button(start_btn, "primary", 16)
	start_btn.pressed.connect(_on_start_new_world_pressed)
	world_vbox.add_child(start_btn)

	return tab


## The Load Game page: a scrolling list that _refresh_load_slots() fills with save cards.
func _build_load_tab() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.EDGE, 0.86, 14.0, 12.0))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	panel.add_child(outer)
	outer.add_child(UIStyle.section_header("Choose a Save", "The autosave is kept apart from manual saves"))

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	load_list_container = VBoxContainer.new()
	load_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_list_container.add_theme_constant_override("separation", 8)
	scroll.add_child(load_list_container)
	return panel


# ============================== FORM PARTS ==============================
## Adds a labelled row to [param parent] (label [param label_txt]) and returns it so the caller can add the input to it.
func _form_row(parent: Control, label_txt: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var lbl := UIStyle.make_label(label_txt, 12, UIStyle.MUTED)
	lbl.custom_minimum_size = Vector2(84, 0)
	lbl.clip_text = true
	row.add_child(lbl)
	return row


## Makes ruleset [param id] the active scenario and shows it; a world name still equal to the
## old scenario's name follows the new one. A ruleset that fails to load keeps the old one.
func _apply_scenario(id: String) -> void:
	var old_name: String = str(Rulesets.info.get("name", ""))
	if id != str(Rulesets.info.get("id", "")) and not Rulesets.activate(id):
		push_warning("Scenario %s not loaded: %s" % [id, "; ".join(Rulesets.errors)])
	var nm: String = str(Rulesets.info.get("name", id))
	if scenario_value_lbl != null:
		scenario_value_lbl.text = nm
	if scenario_desc_lbl != null:
		scenario_desc_lbl.text = str(Rulesets.info.get("description", ""))
	if scenario_header_lbl != null:
		scenario_header_lbl.text = "Scenario: %s" % nm
	if world_name_edit != null and (world_name_edit.text == old_name or world_name_edit.text.strip_edges() == ""):
		world_name_edit.text = nm
	if not Rulesets.races().is_empty():
		race_idx = clampi(race_idx, 0, Rulesets.races().size() - 1)
	if skin_row != null and hair_row != null:
		_apply_race()
		_update_character_preview()


## The race picked in the menu (a races.json entry).
func _race() -> Dictionary:
	return Rulesets.races()[race_idx]


## The race's option list behind appearance key [param key] ("skin_index", "hair_style", ...).
func _options(key: String) -> Array:
	return _race()[OPTION_LISTS[key]]


## Position in the race's list of the option [param key] now selected.
func _option_idx(key: String) -> int:
	return int(_pick[key]) if RECIPE_KEYS.has(key) else int(selected_appearance[key])


## Selects option [param idx] of [param key]: an index for colours and outfits, the recipe
## id of the listed entry for hair styles and faces.
func _set_option(key: String, idx: int) -> void:
	var opts: Array = _options(key)
	idx = posmod(idx, opts.size())
	if RECIPE_KEYS.has(key):
		_pick[key] = idx
		selected_appearance[key] = int(opts[idx][RECIPE_KEYS[key]])
	else:
		selected_appearance[key] = idx


## Fits the selection to the picked race: keeps each choice the race also offers, rebuilds
## the colour swatches, and names the race in the appearance when there are several.
func _apply_race() -> void:
	var r: Dictionary = _race()
	for key in OPTION_LISTS:
		if RECIPE_KEYS.has(key):
			var want: int = int(selected_appearance[key])
			var found: int = 0
			var opts: Array = _options(key)
			for i in opts.size():
				if int(opts[i][RECIPE_KEYS[key]]) == want:
					found = i
			_set_option(key, found)
		else:
			_set_option(key, mini(int(selected_appearance[key]), _options(key).size() - 1))
	selected_appearance.erase("race_id")
	Rulesets.tag_race(selected_appearance, r)
	if race_value_lbl:
		race_value_lbl.text = str(r["name"])
	for row in [skin_row, hair_row]:
		if row == null:
			continue
		for child in row.get_children():
			if child is Button:
				child.queue_free()
	skin_buttons.clear()
	hair_buttons.clear()
	if skin_row:
		_build_swatches(skin_row, _options("skin_index"), "skin_index", skin_buttons)
		_build_swatches(hair_row, _options("hair_index"), "hair_index", hair_buttons)
		_refresh_swatch_borders()


## Fills [param row] with one colour button per entry of [param options]; pressing one sets selected_appearance[[param key]]. The buttons are also stored in [param store].
func _build_swatches(row: HBoxContainer, options: Array, key: String, store: Array[Button]) -> void:
	row.add_theme_constant_override("separation", 8)
	for i in range(options.size()):
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(28, 28)
		sw.tooltip_text = str(options[i]["name"])
		sw.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		sw.pressed.connect(func() -> void:
			selected_appearance[key] = i
			_refresh_swatch_borders()
			_update_character_preview()
		)
		row.add_child(sw)
		store.append(sw)


## Adds a 'previous / value / next' row for option [param key] ("race", "scenario", "hair_style", "face_shape", "outfit_index"); returns the value label the caller updates.
func _add_cycle_selector(parent: Control, label_txt: String, key: String) -> Label:
	var row := _form_row(parent, label_txt)

	var b_prev := Button.new()
	b_prev.text = "◀"
	b_prev.custom_minimum_size = Vector2(30, 30)
	UIStyle.style_button(b_prev, "secondary", 12, true)
	b_prev.pressed.connect(_cycle_option.bind(key, -1))
	row.add_child(b_prev)

	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill.add_theme_stylebox_override("panel", UIStyle.box(Color("#1a120c"), Color("#4a3320"), 1, 8, 6.0, 5.0))
	row.add_child(pill)

	var val_lbl := UIStyle.make_label("", 12, UIStyle.CREAM)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.clip_text = true
	val_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	val_lbl.custom_minimum_size = Vector2(70, 0)
	pill.add_child(val_lbl)

	var b_next := Button.new()
	b_next.text = "▶"
	b_next.custom_minimum_size = Vector2(30, 30)
	UIStyle.style_button(b_next, "secondary", 12, true)
	b_next.pressed.connect(_cycle_option.bind(key, 1))
	row.add_child(b_next)

	return val_lbl


## Steps option [param key] by [param step] (+1 / -1): the scenario, the race, or an appearance option, then refreshes the preview.
func _cycle_option(key: String, step: int) -> void:
	if key == "scenario":
		if _scenario_ids.size() > 1:
			var at: int = maxi(0, _scenario_ids.find(str(Rulesets.info.get("id", ""))))
			_apply_scenario(_scenario_ids[posmod(at + step, _scenario_ids.size())])
		return
	if key == "race":
		race_idx = posmod(race_idx + step, Rulesets.races().size())
		_apply_race()
	else:
		if key == "hair_style":
			selected_appearance.erase("custom_hair")   # picking a built-in style replaces a painted one
		_set_option(key, _option_idx(key) + step)
	_update_character_preview()


## Turns the preview by [param step] facings.
func _rotate_preview(step: int) -> void:
	preview_dir_idx = (preview_dir_idx + PREVIEW_DIRS.size() + step) % PREVIEW_DIRS.size()
	_update_character_preview()


## Picks a random option for every appearance key.
func _randomize_appearance() -> void:
	selected_appearance.erase("custom_hair")
	for key in ["skin_index", "hair_index", "hair_style", "face_shape", "outfit_index"]:
		_set_option(key, randi() % _options(key).size())
	_refresh_swatch_borders()
	_update_character_preview()


## Highlights the selected skin and hair colour swatches.
func _refresh_swatch_borders() -> void:
	_style_swatch_set(skin_buttons, _options("skin_index"), int(selected_appearance["skin_index"]))
	_style_swatch_set(hair_buttons, _options("hair_index"), int(selected_appearance["hair_index"]))


## Paints each button in [param btns] with its colour from [param options]; the one at [param active_idx] gets a gold border and glow.
func _style_swatch_set(btns: Array[Button], options: Array, active_idx: int) -> void:
	for i in range(btns.size()):
		var active: bool = (active_idx == i)
		var sb := UIStyle.box(Color(str(options[i]["hex"])),
			UIStyle.GOLD if active else Color("#4a3a2a"), 3 if active else 1, 14, -1.0, -1.0,
			8 if active else 0, Color(0.98, 0.75, 0.15, 0.45))
		btns[i].add_theme_stylebox_override("normal", sb)
		btns[i].add_theme_stylebox_override("hover", sb)
		btns[i].add_theme_stylebox_override("pressed", sb)
		btns[i].add_theme_stylebox_override("focus", sb)


# ============================== TABS ==============================
## Load Game tab: refreshes the slot list, then shows it.
func _on_tab_load_pressed() -> void:
	_refresh_load_slots()
	_switch_tab(1)


## Shows tab [param idx] (0 = new world, 1 = load) and styles the tab buttons; fades the page in when [param animate].
func _switch_tab(idx: int, animate: bool = true) -> void:
	tab_new_world.visible = (idx == 0)
	tab_load_game.visible = (idx == 1)
	UIStyle.style_button(tab_btn_new, "tab_active" if idx == 0 else "tab", 13, true)
	UIStyle.style_button(tab_btn_load, "tab_active" if idx == 1 else "tab", 13, true)
	if animate:
		var target: Control = tab_new_world if idx == 0 else tab_load_game
		target.modulate.a = 0.0
		create_tween().tween_property(target, "modulate:a", 1.0, 0.25)


# ============================== PREVIEWS ==============================
## Redraws the character preview (PixelArtFactory.draw_player) from selected_appearance and updates the value labels.
func _update_character_preview() -> void:
	var dir_str: String = PREVIEW_DIRS[preview_dir_idx]
	if preview_stage:
		preview_stage.set_character(PixelArtFactory.draw_player(
			dir_str,
			preview_step,
			false,
			0,
			selected_appearance
		))
	if dir_lbl:
		dir_lbl.text = DIR_LABELS[preview_dir_idx]
	var painted: bool = not CustomHair.of(selected_appearance).is_empty()
	if style_value_lbl:
		style_value_lbl.text = "Lukisan sendiri" if painted else str(_options("hair_style")[_option_idx("hair_style")]["name"])
	if hair_custom_lbl:
		hair_custom_lbl.text = "Rambut lukisanmu dipakai (tersimpan di berkas dunia)." if painted else ""
	if face_value_lbl:
		face_value_lbl.text = str(_options("face_shape")[_option_idx("face_shape")]["name"])
	if outfit_value_lbl:
		outfit_value_lbl.text = str(_options("outfit_index")[_option_idx("outfit_index")]["name"])


## Opens the hair painter over the menu for the look being built.
func _open_hair_painter() -> void:
	if _hair_painter != null:
		return
	var swatches: Array[Color] = []
	for e in _options("hair_index"):
		swatches.append(Color(str(e["hex"])))
	_hair_painter = HairPaintEditor.new()
	add_child(_hair_painter)
	_hair_painter.setup(selected_appearance, swatches, CustomHair.of(selected_appearance))
	_hair_painter.saved.connect(_on_hair_saved)
	_hair_painter.tree_exited.connect(func() -> void: _hair_painter = null)


## The painter finished: the painted style becomes part of the appearance (and so of the world file).
func _on_hair_saved(doc: Dictionary) -> void:
	selected_appearance["custom_hair"] = doc
	_update_character_preview()


## Goes back to the built-in hair style.
func _clear_custom_hair() -> void:
	selected_appearance.erase("custom_hair")
	_update_character_preview()


## The world seed from the seed box: a number as is, other text hashed, empty = random.
func _parse_seed_input() -> int:
	var raw: String = seed_edit.text.strip_edges()
	if raw == "":
		return randi_range(100000, 99999999)
	if raw.is_valid_int():
		return int(raw)
	return abs(raw.hash())


## Called when the seed changes: remembers the seed and waits for typing to stop before generating the map.
func _update_seed_map_preview() -> void:
	if not seed_map_preview:
		return
	_map_seed = _parse_seed_input()
	_map_debounce = 0.45   # wait until the user stops typing


## Starts the worker thread that generates the map preview for _map_seed.
func _start_map_thread() -> void:
	_map_busy = true
	var s: int = _map_seed
	_map_thread = Thread.new()
	_map_thread.start(_map_worker.bind(s))


## Worker thread body: generates the preview image for seed [param s] (WorldGen) and hands it to the main thread.
func _map_worker(s: int) -> void:
	var g: WorldGen = WorldGen.get_for_seed(s)
	var img: Image = g.make_preview_image()
	call_deferred("_on_map_ready", img, s)


## Main thread: joins the worker and shows the map, or regenerates if the seed changed meanwhile.
func _on_map_ready(img: Image, s: int) -> void:
	if _map_thread:
		_map_thread.wait_to_finish()
		_map_thread = null
	_map_busy = false
	if s != _map_seed:
		_map_debounce = 0.05   # seed changed while computing -> compute again
		return
	if seed_map_preview:
		seed_map_preview.texture = ImageTexture.create_from_image(img)


## Joins the map thread so it does not outlive the menu.
func _exit_tree() -> void:
	if _map_thread:
		_map_thread.wait_to_finish()
		_map_thread = null


## Start button: reads names and seed (defaults if empty), calls GameManager.start_new_world(), then goes to the loading scene.
func _on_start_new_world_pressed() -> void:
	var p_name: String = player_name_edit.text.strip_edges()
	if p_name == "":
		p_name = "Chief"
	var w_name: String = world_name_edit.text.strip_edges()
	if w_name == "":
		w_name = "New World"
	var w_seed: int = _parse_seed_input()
	GameManager.start_new_world(
		p_name,
		selected_appearance,
		w_name,
		w_seed
	)
	get_tree().change_scene_to_file(WORLD_SCENE_PATH)


# ============================== SAVE SLOTS ==============================
## Rebuilds the save list: the autosave, manual slots 1-3, then any other save files found (GameManager paths).
func _refresh_load_slots() -> void:
	if not load_list_container:
		return
	for child in load_list_container.get_children():
		child.queue_free()

	_add_save_slot_card(
		"AUTOSAVE  ·  every 5 minutes & on quit",
		GameManager.autosave_path(),
		Color("#facc15")
	)

	for i in range(1, 4):
		_add_save_slot_card(
			"MANUAL SAVE — SLOT %d" % i,
			GameManager.get_manual_slot_path(i),
			Color("#4ade80")
		)

	for extra_path in GameManager.get_extra_save_files():
		_add_save_slot_card(
			"SAVED GAME (%s)" % extra_path.get_file(),
			extra_path,
			Color("#38bdf8")
		)


## Adds one card for the save at [param file_path] titled [param title_text] with accent [param badge_color].
## A filled slot shows world, player, era, play time, date, seed and resources, with Load and a two-click Delete; an empty slot says so.
func _add_save_slot_card(title_text: String, file_path: String, badge_color: Color) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel",
		UIStyle.box(Color(0.15, 0.11, 0.08, 0.95), Color(badge_color.r, badge_color.g, badge_color.b, 0.45), 1, 10, 12.0, 8.0, 6))
	load_list_container.add_child(card)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	card.add_child(hbox)

	var stripe := ColorRect.new()
	stripe.color = badge_color
	stripe.custom_minimum_size = Vector2(4, 0)
	hbox.add_child(stripe)

	# -> GameManager: reads only the save's summary data, not the whole save.
	var meta: Dictionary = GameManager.read_save_metadata(file_path)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(info_vbox)

	var head := UIStyle.make_label(title_text, 11, badge_color)
	head.clip_text = true
	info_vbox.add_child(head)

	if meta.is_empty():
		info_vbox.add_child(UIStyle.make_label("— Empty (nothing saved yet) —", 12, UIStyle.DIM))
		return

	var mins: int = int(float(meta.get("playtime", 0.0)) / 60.0)
	var era_idx: int = clampi(int(meta.get("current_era", 0)), 0, GameManager.era_names.size() - 1)
	var res: Dictionary = meta.get("resources", {})

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	info_vbox.add_child(name_row)
	var wn := UIStyle.make_label(str(meta.get("world_name", "World")), 16, UIStyle.CREAM)
	wn.clip_text = true
	name_row.add_child(wn)
	var by := UIStyle.make_label("by %s" % str(meta.get("player_name", "Chief")), 11, UIStyle.MUTED)
	by.clip_text = true
	name_row.add_child(by)

	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 5)
	chips.add_theme_constant_override("v_separation", 3)
	info_vbox.add_child(chips)
	chips.add_child(UIStyle.pill(GameManager.era_names[era_idx], UIStyle.GOLD, 11))
	chips.add_child(UIStyle.pill("%d min" % mins, UIStyle.SKY, 11))
	chips.add_child(UIStyle.pill("%s" % str(meta.get("timestamp", "-")), UIStyle.MUTED, 11))
	chips.add_child(UIStyle.pill("%d" % int(meta.get("world_seed", 0)), UIStyle.MOSS, 11))
	chips.add_child(UIStyle.pill("%d" % int(res.get("wood", 0)), UIStyle.AMBER, 11))
	chips.add_child(UIStyle.pill("%d" % int(res.get("food", 0)), UIStyle.EMBER, 11))
	chips.add_child(UIStyle.pill("%d" % int(res.get("stone", 0)), Color("#9ca3af"), 11))

	var btn_load := Button.new()
	btn_load.text = "▶ Load"
	btn_load.custom_minimum_size = Vector2(80, 36)
	btn_load.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UIStyle.style_button(btn_load, "primary", 13, true)
	btn_load.pressed.connect(func() -> void:
		if GameManager.load_from_path(file_path):
			get_tree().change_scene_to_file(WORLD_SCENE_PATH)
	)
	hbox.add_child(btn_load)

	var btn_del := Button.new()
	btn_del.text = "Delete"
	btn_del.custom_minimum_size = Vector2(52, 36)
	btn_del.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UIStyle.style_button(btn_del, "danger", 13, true)
	btn_del.pressed.connect(func() -> void:
		# First click asks for confirmation ('Sure?'); a second click within 2 s deletes the file (GameManager.delete_save_file).
		if btn_del.get_meta("armed", false):
			GameManager.delete_save_file(file_path)
			_refresh_load_slots()
		else:
			btn_del.set_meta("armed", true)
			btn_del.text = "Sure?"
			get_tree().create_timer(2.0).timeout.connect(func() -> void:
				if is_instance_valid(btn_del):
					btn_del.set_meta("armed", false)
					btn_del.text = "Delete"
			)
	)
	hbox.add_child(btn_del)
