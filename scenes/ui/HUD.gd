extends CanvasLayer
## The in-game HUD: top-left bar (era, resources, bag), top-right action buttons (era upgrade, build, band, found village,
## menu), second row (health with eat button, location / coordinates, date), job pill, nearby-villager card, toasts, and the
## pop-up panels (build cards with drag-and-drop placement, save/load menu, death screen, band and bag panel [R], market).
## The whole HUD is restyled when the era changes (ERA_THEMES).
##
## Runs as: root script (a CanvasLayer, layer 20, group "hud") of scenes/ui/HUD.tscn; added to the world scene by
##          LoadingScreen.gd / WorldEnvironment.gd. Only one HUD lives at a time.
## Uses: GameManager (resources, era, health, buildings, band, market, saves), SurvivalTechSystem (era upgrade, tech changes),
##       VillageDiplomacyManager (village at a position), TimeManager (date), NPCPortraitGenerator, PixelArtFactory (icons, sprites),
##       UIStyle.gd, NpcInfoCard.gd, VillageAlmanac.gd, the world manager (group "world_manager": can this footprint be built on).
## Used by: WorldEnvironment.gd (set_coord_text), Building.gd and NPCDialogueUI.gd (open_market), MobileTouchControls.gd
##          (reads the overlays), NPCDialogueUI.gd (npc_dialog_overlay), CraftingTechUI.gd sits beside it in HUD.tscn.
## Add here: new HUD chips, buttons, pop-up panels, or build-mode placement rules shown to the player.
## Not here: crafting / tech windows -> CraftingTechUI.gd; the villager conversation window -> autoload/NPCDialogueUI.gd;
##           game rules (costs, recruiting, trading) -> autoload/GameManager.gd.

## Size in px of one build-grid cell (buildings snap to it).
const GRID_SIZE: float = 32.0

## HUD themes per era (index = GameManager.current_era; eras past the list use the last theme). Early eras are warm and
## rounded (earth, fire), later ones cooler and sharper. Keys: glyph (unused), accent, bg, edge, text colours and corner radius.
# Tema HUD per zaman (indeks = GameManager.current_era; zaman di luar daftar memakai tema terakhir).
const ERA_THEMES: Array[Dictionary] = [
	{ "glyph": "", "accent": Color("#f59e0b"), "bg": Color(0.10, 0.075, 0.05), "edge": Color("#6b4a2a"), "text": Color("#fff3d6"), "radius": 9 },
	{ "glyph": "", "accent": Color("#d98a4a"), "bg": Color(0.11, 0.08, 0.06), "edge": Color("#8a5a35"), "text": Color("#fde7cf"), "radius": 6 },
	{ "glyph": "", "accent": Color("#7dd3fc"), "bg": Color(0.07, 0.09, 0.12), "edge": Color("#475569"), "text": Color("#e2f1fb"), "radius": 4 },
	{ "glyph": "", "accent": Color("#c4b5fd"), "bg": Color(0.09, 0.07, 0.12), "edge": Color("#6d5aa8"), "text": Color("#efeaff"), "radius": 3 },
	{ "glyph": "", "accent": Color("#f87171"), "bg": Color(0.12, 0.07, 0.07), "edge": Color("#8b3a3a"), "text": Color("#ffe4e4"), "radius": 2 },
	{ "glyph": "", "accent": Color("#34d399"), "bg": Color(0.06, 0.10, 0.09), "edge": Color("#2f7a63"), "text": Color("#dcfce7"), "radius": 2 }
]
## Colour of dim secondary text.
const DIM_TEXT: Color = Color("#8a7c68")

## Alias of left_cluster (the top-left bar).
var top_bar: PanelContainer
## Top-left bar: era name, resource chips, population, bag.
var left_cluster: PanelContainer
## Top-right bar of action buttons.
var right_cluster: PanelContainer
## Column at the top centre that stacks toast messages.
var toast_box: VBoxContainer
## Current era name in the top bar.
var era_label: Label
## Wood count label.
var kayu_label: Label
## Food count label.
var makanan_label: Label
## Stone count label.
var batu_label: Label
## 'Zaman' button: advance to the next era (explains why when it cannot).
var upgrade_btn: Button
## 'Bangun' / 'Tutup' button that toggles build mode [B].
var build_toggle_btn: Button
## "Dirikan Desa": shown while the player's band still wanders (GameManager.settled false).
var found_btn: Button
## The open 'found a village' dialog, if any.
var _found_dialog: Control
## Bottom panel with the building cards (shown in build mode).
var build_panel: PanelContainer
## Row inside build_panel that holds one card per building.
var cards_container: HBoxContainer
## Full-screen control that draws the build grid and the placement highlight.
var grid_overlay: Control
## Translucent preview of the building being dragged (green = valid, red = invalid).
var ghost_sprite: Sprite2D
## Pill holding the health bar.
var hp_pill: PanelContainer
## Health bar (0..max_health).
var hp_bar: ProgressBar
## Fill style of the health bar (turns orange below 30%).
var hp_fill: StyleBoxFlat
## 'current/max' text over the health bar.
var hp_label: Label
## 'Makan' button: eat food to heal (GameManager.eat_food_to_heal).
var heal_btn: Button
## Full-screen death / succession screen, built on first death.
var death_overlay: ColorRect
## Death screen: who carries on and where.
var death_desc_lbl: Label
## Death screen: title (killed or died of old age).
var death_title_lbl: Label
## Pill holding the date.
var date_panel: PanelContainer
## Date and the chief's age (from TimeManager).
var date_label: Label
## The player's job: "🛠️ Penebang · 12/20 kayu", tooltip with the village and pay.
var job_panel: PanelContainer
## Job pill text (job name and quota progress).
var job_label: Label
## Second row under the top bar: health, location, date.
var sub_header_row: HBoxContainer
## Pill holding the location / coordinates; F3 toggles the detail.
var coord_panel: PanelContainer
## Detailed coordinates text (shown with F3).
var coord_label: Label
## Location pill: "<biome> · <village>" where the village name is a button opening its
## almanac (VillageAlmanac), or "Wilayah Bebas" outside any village. F3 shows the
## coordinates and the rest instead.
var _loc_row: HBoxContainer
## Biome name in the location pill.
var _loc_biome: Label
## Village-name button in the location pill (opens the almanac).
var _loc_village: Button
## 'Wilayah Bebas' label shown outside any village.
var _loc_wild: Label
## VillageDiplomacyManager id of the village the player stands in ('' = none).
var _loc_village_id: String = ""
## Info card of the nearby villager (NpcInfoCard.gd).
var npc_card: NpcInfoCard
## Number of recruited villagers.
var warga_label: Label
## Full-screen overlay of the older built-in villager interaction panel (_build_npc_dialog_ui); also cleared by NPCDialogueUI.
var npc_dialog_overlay: ColorRect
## Villager the built-in interaction panel is about.
var active_npc: Node = null
## Portrait image in the built-in interaction panel.
var npc_portrait: TextureRect
## Villager name and sex.
var npc_title_lbl: Label
## Villager trait and status.
var npc_sub_lbl: Label
## Relationship bar (0..100).
var npc_rel_bar: ProgressBar
## Relationship number and title.
var npc_rel_lbl: Label
## Recruit chance / status line.
var npc_chance_lbl: Label
## What the villager says.
var npc_speech_lbl: Label
## Recruit button.
var npc_recruit_btn: Button

## Id of the building being dragged from a card ('' = not dragging).
var dragging_building_id: String = ""
## Grid cell under the pointer while dragging.
var current_grid_cell: Vector2i = Vector2i.ZERO
## Whether the building can be placed at current_grid_cell.
var is_valid_placement: bool = false
## Player-facing reason placement is invalid (drawn above the highlight).
var invalid_reason: String = ""
## Last pointer position (screen px) during a drag.
var _last_drag_screen_pos: Vector2 = Vector2.ZERO

## Last shown wood count (-1 = nothing shown yet); used to detect changes and flash increases.
var _cached_kayu: int = -1
## Last shown food count.
var _cached_makanan: int = -1
## Last shown stone count.
var _cached_batu: int = -1
## Unique resource chips (story-002): id -> value Label. A chip shows only once the player has ever owned the resource.
var unique_labels: Dictionary = {}
## Village-stock chips of the other materials (serat, kulit, ...): id -> Label; a chip shows
## once the village holds some.
var stock_labels: Dictionary = {}
## The player's bag chip ("12/40") and the band panel (R).
var bag_label: Label
## 'Rombongan' button: opens the band and bag panel [R].
var band_btn: Button
## The open band and bag panel (null/invalid when closed).
var _band_panel: Control
## The market panel and the market (or merchant) it trades with.
var _market_panel: Control
## The market building or merchant villager the panel trades with.
var _market_node: Node
## The three base resources that have their own fixed chips.
const BASE_STOCK: Array[String] = ["kayu", "makanan", "batu"]
## id -> last shown count, or -1 while the chip is hidden (never owned); drives change detection.
var _cached_unique: Dictionary = {}
## Era index last used for the theme and labels.
var _cached_era: int = -1

## The in-game save/load menu overlay (built on first open).
var save_menu_overlay: ColorRect
## Column of save slot rows in that menu.
var save_slots_box: VBoxContainer

## The active era theme dictionary (an entry of ERA_THEMES).
var _th: Dictionary = {}
## Registered panels {node, a, px, py, r, sh} that are restyled when the theme changes.
var _styled_panels: Array[Dictionary] = []
## Registered buttons {btn, fill} that are restyled when the theme changes.
var _styled_buttons: Array[Dictionary] = []
## Last full coordinates text received from set_coord_text().
var _coord_full: String = ""
## True while the F3 detailed coordinates are shown instead of the location pill.
var _coord_detail: bool = false
## Pulls X, Y and the biome out of the coordinates text.
var _coord_re := RegEx.new()
## True once connected to SurvivalTechSystem.state_changed.
var _tech_connected: bool = false


## Quits if another HUD exists, then builds the layout, connects GameManager / TimeManager signals (resources, era, health,
## death, date, home tent, conversations) and fills the building cards and values.
func _ready() -> void:
	# Only one HUD at a time: quit if another live one (not already being freed) exists.
	for existing_hud in get_tree().get_nodes_in_group("hud"):
		if existing_hud != self and is_instance_valid(existing_hud) and not existing_hud.is_queued_for_deletion():
			queue_free()
			return
	# -> GameManager: refresh when the villager list changes.
	if GameManager.has_signal("villagers_changed"):
		GameManager.villagers_changed.connect(_refresh_ui)

	layer = 20
	visible = true
	add_to_group("hud")
	_coord_re.compile("X:\\s*(-?\\d+),\\s*Y:\\s*(-?\\d+).*?Bioma:\\s*([^\\n]+)")
	_th = _theme_for_era(int(GameManager.current_era))
	_setup_hud_nodes()

	# -> GameManager: refresh on any of these resource/era signals (the names that exist are connected).
	for sig_name in ["resources_changed", "resource_changed", "resources_updated", "resource_updated", "inventory_changed", "era_upgraded", "era_changed"]:
		if GameManager.has_signal(sig_name):
			GameManager.connect(sig_name, _refresh_ui)

	# -> GameManager: autosave notice becomes a toast.
	if GameManager.has_signal("autosave_triggered"):
		GameManager.autosave_triggered.connect(_show_toast_notification)

	# -> GameManager: health, interrupted conversation and death.
	if GameManager.has_signal("health_changed"):
		GameManager.health_changed.connect(_on_health_changed)
	if GameManager.has_signal("conversation_interrupted"):
		GameManager.conversation_interrupted.connect(_on_conversation_interrupted)
	if GameManager.has_signal("player_died"):
		GameManager.player_died.connect(_on_player_died)
	# Date and the chief's age follow the one game clock (TimeManager), once per game day
	var tm: Node = get_node_or_null("/root/TimeManager")
	if tm != null:
		tm.day_passed.connect(func(_d: int, _m: int, _y: int) -> void: _refresh_date())
	GameManager.chief_succeeded.connect(func(_o: String, _n: String, _c: String) -> void: _refresh_date())
	_refresh_date()
	if GameManager.has_signal("home_tent_changed"):
		GameManager.home_tent_changed.connect(func(_h: bool, _p: Vector2) -> void:
			_show_toast_notification("Tenda diklaim sebagai Tempat Tinggal!")
		)

	_rebuild_building_cards()
	_refresh_ui()


# ============================== ERA THEME ==============================
## The ERA_THEMES entry for era [param era] (clamped to the list).
func _theme_for_era(era: int) -> Dictionary:
	return ERA_THEMES[clampi(era, 0, ERA_THEMES.size() - 1)]


## A panel StyleBox in the active theme: [param alpha] background opacity, [param px] / [param py] padding, [param radius_add] extra corner radius, [param shadow] size. -> UIStyle.box
func _make_box(alpha: float, px: float, py: float, radius_add: int = 0, shadow: int = 0) -> StyleBoxFlat:
	var bg: Color = _th["bg"]
	var edge: Color = _th["edge"]
	return UIStyle.box(Color(bg.r, bg.g, bg.b, alpha), Color(edge.r, edge.g, edge.b, 0.8), 1,
		int(_th["radius"]) + radius_add, px, py, shadow, Color(0, 0, 0, 0.35))


## Styles [param p] and remembers it so _restyle_all() can restyle it when the era changes.
func _reg_panel(p: PanelContainer, alpha: float, px: float, py: float, radius_add: int = 0, shadow: int = 0) -> void:
	var entry: Dictionary = { "node": p, "a": alpha, "px": px, "py": py, "r": radius_add, "sh": shadow }
	_styled_panels.append(entry)
	p.add_theme_stylebox_override("panel", _make_box(alpha, px, py, radius_add, shadow))


## Styles [param b] in the theme ([param fill] = accent-filled primary look) and remembers it for restyling.
func _reg_btn(b: Button, fill: bool = false) -> void:
	_styled_buttons.append({ "btn": b, "fill": fill })
	_apply_btn_style(b, fill)


## Applies the themed button styles and colours to [param btn].
func _apply_btn_style(btn: Button, fill: bool) -> void:
	var bg: Color = _th["bg"]
	var accent: Color = _th["accent"]
	var edge: Color = _th["edge"]
	var txt: Color = _th["text"]
	var r: int = int(_th["radius"])
	var n_bg: Color = Color(accent.r * 0.45, accent.g * 0.45, accent.b * 0.45, 0.92) if fill \
		else Color(bg.r + 0.06, bg.g + 0.06, bg.b + 0.06, 0.88)
	var n_edge: Color = accent if fill else edge
	btn.add_theme_stylebox_override("normal", UIStyle.box(n_bg, n_edge, 1, r, 8.0, 3.0))
	btn.add_theme_stylebox_override("hover", UIStyle.box(n_bg.lightened(0.15), accent, 1, r, 8.0, 3.0))
	btn.add_theme_stylebox_override("pressed", UIStyle.box(n_bg.darkened(0.25), accent, 1, r, 8.0, 3.0))
	btn.add_theme_stylebox_override("focus", UIStyle.box(Color(0, 0, 0, 0), accent, 1, r))
	btn.add_theme_stylebox_override("disabled", UIStyle.box(Color(bg.r, bg.g, bg.b, 0.55), Color(edge.r, edge.g, edge.b, 0.4), 1, r, 8.0, 3.0))
	btn.add_theme_color_override("font_color", txt)
	btn.add_theme_color_override("font_hover_color", accent.lightened(0.35))
	btn.add_theme_color_override("font_pressed_color", accent)
	btn.add_theme_color_override("font_focus_color", txt)
	btn.add_theme_color_override("font_disabled_color", DIM_TEXT)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


## Re-applies the theme to every registered panel and button (called when the era changes).
func _restyle_all() -> void:
	for e in _styled_panels:
		if is_instance_valid(e["node"]):
			(e["node"] as PanelContainer).add_theme_stylebox_override("panel",
				_make_box(float(e["a"]), float(e["px"]), float(e["py"]), int(e["r"]), int(e["sh"])))
	for e in _styled_buttons:
		if is_instance_valid(e["btn"]):
			_apply_btn_style(e["btn"] as Button, bool(e["fill"]))
	if era_label:
		era_label.add_theme_color_override("font_color", _th["accent"])
	if GameManager.is_building_mode:
		_rebuild_building_cards()


## A Label with [param txt], [param size], [param col] and a soft shadow.
func _make_label(txt: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


## A thin vertical separator in the theme edge colour.
func _vline() -> ColorRect:
	var v := ColorRect.new()
	var edge: Color = _th["edge"]
	v.color = Color(edge.r, edge.g, edge.b, 0.7)
	v.custom_minimum_size = Vector2(1, 16)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return v


# ============================== HUD LAYOUT ==============================
## Creates (or reuses) every persistent HUD part, in seven steps: grid overlay, ghost sprite, top-left cluster, top-right buttons, second row (health, location, date, job), toasts, build panel.
func _setup_hud_nodes() -> void:
	# 1. Grid overlay for build mode
	grid_overlay = get_node_or_null("GridOverlay") as Control
	if not grid_overlay:
		grid_overlay = Control.new()
		grid_overlay.name = "GridOverlay"
		grid_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		grid_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(grid_overlay)
	grid_overlay.visible = false
	if not grid_overlay.draw.is_connected(_on_draw_grid):
		grid_overlay.draw.connect(_on_draw_grid)

	# 2. Ghost sprite previewing the building being dragged
	ghost_sprite = get_node_or_null("GhostSprite") as Sprite2D
	if not ghost_sprite:
		ghost_sprite = Sprite2D.new()
		ghost_sprite.name = "GhostSprite"
		ghost_sprite.z_index = 5
		add_child(ghost_sprite)
	ghost_sprite.visible = false

	# 3. Top-left cluster: era, resources, bag (small and translucent, the screen centre stays clear)
	left_cluster = get_node_or_null("TopBar") as PanelContainer
	if not left_cluster:
		left_cluster = PanelContainer.new()
		left_cluster.name = "TopBar"
		add_child(left_cluster)
	top_bar = left_cluster
	for child in left_cluster.get_children():
		child.queue_free()
	left_cluster.mouse_filter = Control.MOUSE_FILTER_STOP
	left_cluster.add_to_group("hud_blocker")
	left_cluster.anchor_left = 0.0
	left_cluster.anchor_right = 0.0
	left_cluster.anchor_top = 0.0
	left_cluster.anchor_bottom = 0.0
	left_cluster.offset_left = 8.0
	left_cluster.offset_right = 8.0
	left_cluster.offset_top = 8.0
	left_cluster.offset_bottom = 8.0
	_reg_panel(left_cluster, 0.78, 10.0, 5.0, 0, 6)

	var l_row := HBoxContainer.new()
	l_row.add_theme_constant_override("separation", 10)
	left_cluster.add_child(l_row)

	era_label = _make_label("", 12, _th["accent"])
	l_row.add_child(era_label)
	l_row.add_child(_vline())

	var res_group := HBoxContainer.new()
	res_group.add_theme_constant_override("separation", 10)
	l_row.add_child(res_group)
	kayu_label = _buat_badge_resource(res_group, "icon_kayu", "Jumlah Kayu")
	makanan_label = _buat_badge_resource(res_group, "icon_makanan", "Jumlah Makanan")
	batu_label = _buat_badge_resource(res_group, "icon_batu", "Jumlah Batu")
	for uid in UniqueResources.IDS:
		var u_lbl: Label = _buat_badge_resource(res_group, "icon_" + uid, "Jumlah " + str(UniqueResources.DATA[uid]["name"]))
		unique_labels[uid] = u_lbl
		_cached_unique[uid] = -1
		(u_lbl.get_parent() as Control).visible = false   # shown by _refresh_ui once unique_seen has the id
	for rid in GameManager.resource_ids():
		if rid in BASE_STOCK or UniqueResources.IDS.has(rid):
			continue
		var s_lbl: Label = _buat_badge_resource(res_group, "icon_" + rid, "Stok desa: " + GameManager.resource_name(rid))
		stock_labels[rid] = s_lbl
		(s_lbl.get_parent() as Control).visible = false
	warga_label = _buat_badge_resource(res_group, "icon_warga", "Populasi Warga Desa")
	l_row.add_child(_vline())
	bag_label = _buat_badge_resource(l_row, "icon_tas", "Isi tasmu (klik atau [R] untuk melihat)")
	(bag_label.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_STOP
	(bag_label.get_parent() as Control).gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_toggle_band_panel())

	# 4. Top-right cluster: action buttons
	if is_instance_valid(right_cluster):
		right_cluster.queue_free()
	right_cluster = PanelContainer.new()
	right_cluster.name = "TopActions"
	right_cluster.mouse_filter = Control.MOUSE_FILTER_STOP
	right_cluster.add_to_group("hud_blocker")
	add_child(right_cluster)
	right_cluster.anchor_left = 1.0
	right_cluster.anchor_right = 1.0
	right_cluster.anchor_top = 0.0
	right_cluster.anchor_bottom = 0.0
	right_cluster.offset_left = -8.0
	right_cluster.offset_right = -8.0
	right_cluster.offset_top = 8.0
	right_cluster.offset_bottom = 8.0
	right_cluster.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_reg_panel(right_cluster, 0.78, 6.0, 4.0, 0, 6)

	var r_row := HBoxContainer.new()
	r_row.add_theme_constant_override("separation", 6)
	right_cluster.add_child(r_row)

	upgrade_btn = Button.new()
	upgrade_btn.text = "Zaman"
	upgrade_btn.tooltip_text = "Naik ke zaman berikutnya (butuh resource)"
	upgrade_btn.custom_minimum_size = Vector2(0, 28)
	upgrade_btn.add_theme_font_size_override("font_size", 12)
	upgrade_btn.pressed.connect(_on_upgrade_pressed)
	_reg_btn(upgrade_btn, true)
	r_row.add_child(upgrade_btn)

	build_toggle_btn = Button.new()
	build_toggle_btn.text = "Bangun"
	build_toggle_btn.tooltip_text = "Mode bangun [B]"
	build_toggle_btn.custom_minimum_size = Vector2(0, 28)
	build_toggle_btn.add_theme_font_size_override("font_size", 12)
	build_toggle_btn.pressed.connect(_on_toggle_build_mode)
	_reg_btn(build_toggle_btn)
	r_row.add_child(build_toggle_btn)

	band_btn = Button.new()
	band_btn.text = "Rombongan"
	band_btn.tooltip_text = "Perintah untuk pengikut, isi tas, friendly fire [R]"
	band_btn.custom_minimum_size = Vector2(0, 28)
	band_btn.add_theme_font_size_override("font_size", 12)
	band_btn.pressed.connect(_toggle_band_panel)
	_reg_btn(band_btn)
	r_row.add_child(band_btn)

	found_btn = Button.new()
	found_btn.text = "Dirikan Desa"
	found_btn.tooltip_text = "Menetap di sini: butuh pengikut yang cukup dan rumah untuk masing-masing"
	found_btn.custom_minimum_size = Vector2(0, 28)
	found_btn.add_theme_font_size_override("font_size", 12)
	found_btn.pressed.connect(_on_found_pressed)
	found_btn.visible = not GameManager.settled
	_reg_btn(found_btn)
	r_row.add_child(found_btn)
	GameManager.settlement_founded.connect(func(_p: Vector2, _n: String) -> void: found_btn.visible = false)

	var menu_btn := Button.new()
	menu_btn.text = "Menu"
	menu_btn.tooltip_text = "Simpan / Muat / Keluar"
	menu_btn.custom_minimum_size = Vector2(0, 28)
	menu_btn.add_theme_font_size_override("font_size", 12)
	menu_btn.pressed.connect(_toggle_save_menu)
	_reg_btn(menu_btn)
	r_row.add_child(menu_btn)

	# 5. Second row: health, location/coordinates, date
	if is_instance_valid(sub_header_row):
		sub_header_row.queue_free()
	sub_header_row = HBoxContainer.new()
	sub_header_row.position = Vector2(8, 50)
	sub_header_row.add_theme_constant_override("separation", 6)
	sub_header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sub_header_row)

	hp_pill = PanelContainer.new()
	hp_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	hp_pill.add_to_group("hud_blocker")
	_reg_panel(hp_pill, 0.78, 8.0, 4.0)
	sub_header_row.add_child(hp_pill)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 6)
	hp_pill.add_child(hp_row)

	var heart_ic := TextureRect.new()
	heart_ic.texture = PixelArtFactory.get_sprite("icon_hati")
	heart_ic.custom_minimum_size = Vector2(16, 16)
	heart_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	heart_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	heart_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	heart_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp_row.add_child(heart_ic)

	var hp_holder := Control.new()
	hp_holder.custom_minimum_size = Vector2(104, 16)
	hp_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp_row.add_child(hp_holder)

	hp_bar = ProgressBar.new()
	hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_bar.max_value = GameManager.max_health
	hp_bar.value = GameManager.health
	hp_bar.show_percentage = false
	hp_bar.add_theme_stylebox_override("background", UIStyle.box(Color(0.05, 0.03, 0.03, 0.9), Color(0.32, 0.12, 0.12, 0.9), 1, 4))
	hp_fill = UIStyle.box(Color("#ef4444"), Color(0, 0, 0, 0), 0, 3)
	hp_bar.add_theme_stylebox_override("fill", hp_fill)
	hp_holder.add_child(hp_bar)

	hp_label = _make_label("%d/%d" % [GameManager.health, GameManager.max_health], 10, Color("#fff5f5"))
	hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_holder.add_child(hp_label)

	heal_btn = Button.new()
	heal_btn.text = "Makan"
	heal_btn.custom_minimum_size = Vector2(26, 20)
	heal_btn.add_theme_font_size_override("font_size", 11)
	heal_btn.tooltip_text = "Makan 2 Makanan untuk memulihkan +25 HP [H]"
	heal_btn.pressed.connect(func() -> void: GameManager.eat_food_to_heal())
	_reg_btn(heal_btn)
	hp_row.add_child(heal_btn)

	coord_panel = PanelContainer.new()
	coord_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	coord_panel.add_to_group("hud_blocker")
	coord_panel.tooltip_text = "Tekan [F3] untuk detail posisi"
	_reg_panel(coord_panel, 0.55, 8.0, 4.0)
	sub_header_row.add_child(coord_panel)

	date_panel = PanelContainer.new()
	date_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reg_panel(date_panel, 0.55, 8.0, 4.0)
	sub_header_row.add_child(date_panel)
	date_label = _make_label("", 11, Color("#f5eedc"))
	date_panel.add_child(date_label)

	# The job pill sits on its own line under the sub-header, which is full at 1280 px.
	if is_instance_valid(job_panel):
		job_panel.queue_free()
	job_panel = PanelContainer.new()
	_reg_panel(job_panel, 0.55, 8.0, 4.0)
	job_panel.position = Vector2(8, 88)
	add_child(job_panel)
	job_label = _make_label("", 11, Color("#f5eedc"))
	job_panel.add_child(job_label)
	if not GameManager.job_changed.is_connected(_refresh_job):
		GameManager.job_changed.connect(_refresh_job)
		GameManager.job_notice.connect(_show_toast_notification)
	_refresh_job()

	var coord_box := HBoxContainer.new()
	coord_panel.add_child(coord_box)
	coord_label = _make_label("", 11, Color("#f5eedc"))
	coord_box.add_child(coord_label)
	_loc_row = HBoxContainer.new()
	_loc_row.add_theme_constant_override("separation", 4)
	coord_box.add_child(_loc_row)
	_loc_biome = _make_label("", 11, Color("#f5eedc"))
	_loc_row.add_child(_loc_biome)
	_loc_row.add_child(_make_label("·", 11, Color("#b8a58c")))
	_loc_village = Button.new()
	_loc_village.flat = true
	_loc_village.focus_mode = Control.FOCUS_NONE
	_loc_village.add_theme_font_size_override("font_size", 11)
	_loc_village.add_theme_color_override("font_color", Color("#fde047"))
	_loc_village.add_theme_color_override("font_hover_color", Color("#fff7c2"))
	_loc_village.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_loc_village.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	_loc_village.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	_loc_village.tooltip_text = "Klik untuk membuka almanak desa"
	_loc_village.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_loc_village.pressed.connect(_open_village_almanac)
	_loc_row.add_child(_loc_village)
	_loc_wild = _make_label("Wilayah Bebas", 11, Color("#b8a58c"))
	_loc_row.add_child(_loc_wild)
	coord_panel.tooltip_text = "Tekan [F3] untuk koordinat"
	npc_card = NpcInfoCard.new()
	add_child(npc_card)
	# A village can appear while the player stands still (it spawns a moment after the
	# chunk loads), so the pill looks again twice a second.
	var loc_timer := Timer.new()
	loc_timer.wait_time = 0.5
	loc_timer.autostart = true
	loc_timer.timeout.connect(func() -> void:
		if _loc_row and not _coord_detail:
			_refresh_location_village())
	add_child(loc_timer)
	set_coord_text("Pos: X: 0, Y: 0 | Chunk: [0, 0] | Bioma: Padang Rumput\nTokoh: %s | Status: Diam | Seed: %d" % [
		GameManager.player_name, GameManager.world_seed
	])

	# 6. Toast notifications, top centre, stacked
	if is_instance_valid(toast_box):
		toast_box.queue_free()
	toast_box = VBoxContainer.new()
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.add_theme_constant_override("separation", 4)
	add_child(toast_box)
	toast_box.anchor_left = 0.5
	toast_box.anchor_right = 0.5
	toast_box.offset_left = -170.0
	toast_box.offset_right = 170.0
	toast_box.offset_top = 52.0

	# 7. Build panel (floats at the bottom, not edge to edge)
	build_panel = get_node_or_null("BuildPanel") as PanelContainer
	if not build_panel:
		build_panel = PanelContainer.new()
		build_panel.name = "BuildPanel"
		add_child(build_panel)
	for child in build_panel.get_children():
		child.queue_free()

	build_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	build_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	build_panel.offset_left = 10.0
	build_panel.offset_right = -10.0
	build_panel.offset_top = -104.0
	build_panel.offset_bottom = -8.0
	_reg_panel(build_panel, 0.86, 10.0, 8.0, 2, 8)

	var b_vbox := VBoxContainer.new()
	b_vbox.add_theme_constant_override("separation", 4)
	build_panel.add_child(b_vbox)
	b_vbox.add_child(_make_label("Bangunan — seret kartu ke peta · [B] tutup · [Esc]/klik kanan batal", 10, DIM_TEXT))

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	b_vbox.add_child(scroll)

	cards_container = HBoxContainer.new()
	cards_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_container.add_theme_constant_override("separation", 8)
	scroll.add_child(cards_container)

	build_panel.visible = GameManager.is_building_mode


## Adds an icon + number chip with a tooltip to [param parent]; [param icon_key] is a PixelArtFactory sprite. Returns the number Label.
func _buat_badge_resource(parent: Control, icon_key: String, tooltip: String) -> Label:
	var chip := HBoxContainer.new()
	chip.tooltip_text = tooltip
	chip.mouse_filter = Control.MOUSE_FILTER_PASS
	chip.add_theme_constant_override("separation", 4)
	parent.add_child(chip)

	var icon_rect := TextureRect.new()
	icon_rect.texture = PixelArtFactory.get_sprite(icon_key)
	icon_rect.custom_minimum_size = Vector2(18, 18)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(icon_rect)

	var val_lbl := _make_label("0", 14, _th["text"])
	val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(val_lbl)
	return val_lbl


# ============================== COORDINATES / LOCATION ==============================
## Receives the position text from WorldEnvironment.gd; shows the full text with F3 or just the biome and village otherwise.
func set_coord_text(txt: String) -> void:
	_coord_full = txt
	if not coord_label:
		return
	coord_label.visible = _coord_detail
	if _loc_row:
		_loc_row.visible = not _coord_detail
	if _coord_detail:
		coord_label.text = txt
		return
	var m: RegExMatch = _coord_re.search(txt)
	if _loc_biome:
		_loc_biome.text = m.get_string(3).strip_edges() if m else ""
		_refresh_location_village()


## Names the village the player stands in, or "Wilayah Bebas".
func _refresh_location_village() -> void:
	var v: Dictionary = {}
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	if player != null and vdm != null:
		v = vdm.village_at(player.global_position)
	_loc_village_id = str(v.get("village_id", ""))
	if v.is_empty() and GameManager.settled and player != null \
			and player.global_position.distance_to(GameManager.settlement_pos) < float(GameManager.settlement_rules()["house_reach"]):
		v = {"village_name": "%s (desamu)" % GameManager.settlement_name}
	_loc_village.visible = not v.is_empty()
	_loc_wild.visible = v.is_empty()
	if not v.is_empty():
		_loc_village.text = "Desa %s" % v["village_name"]


## Opens the almanac (VillageAlmanac.gd) of the village the player stands in.
func _open_village_almanac() -> void:
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	if vdm == null or not vdm.villages.has(_loc_village_id):
		return
	VillageAlmanac.open(self, vdm.villages[_loc_village_id])


## F3: switches between the location pill and the detailed coordinates.
func _toggle_coord_detail() -> void:
	_coord_detail = not _coord_detail
	set_coord_text(_coord_full)


# ============================== BUILD MODE ==============================
## Toggles build mode ([B] / 'Bangun'): shows the build panel and grid, or cancels any drag.
func _on_toggle_build_mode() -> void:
	GameManager.is_building_mode = not GameManager.is_building_mode
	build_panel.visible = GameManager.is_building_mode
	grid_overlay.visible = GameManager.is_building_mode
	if build_toggle_btn:
		build_toggle_btn.text = "Tutup" if GameManager.is_building_mode else "Bangun"
	if GameManager.is_building_mode:
		_rebuild_building_cards()
		grid_overlay.queue_redraw()
	else:
		_cancel_drag()


## Refreshes the HUD when a resource count or the era changed, and keeps the build grid redrawing in build mode.
func _process(_delta: float) -> void:
	if not _tech_connected: _connect_tech()
	var k_now: int = int(GameManager.resources.get("kayu", 0))
	var m_now: int = int(GameManager.resources.get("makanan", 0))
	var b_now: int = int(GameManager.resources.get("batu", 0))
	var era_now: int = int(GameManager.current_era)

	if k_now != _cached_kayu or m_now != _cached_makanan or b_now != _cached_batu or era_now != _cached_era or _unique_changed():
		_refresh_ui()

	if GameManager.is_building_mode and grid_overlay.visible:
		grid_overlay.queue_redraw()


## Keys: [B] build mode, [F3] coordinates, [R] band panel, Esc closes the market / band panel or cancels a drag; and the drag-and-drop of a building card (mouse or touch).
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_B:
			_on_toggle_build_mode()
			return
		elif event.keycode == KEY_F3:
			_toggle_coord_detail()
			return
		elif event.keycode == KEY_R and not _typing():
			_toggle_band_panel()
			return
		elif event.keycode == KEY_ESCAPE and is_instance_valid(_market_panel):
			_market_panel.queue_free()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_ESCAPE and is_instance_valid(_band_panel):
			_band_panel.queue_free()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_ESCAPE and dragging_building_id != "":
			_cancel_drag()
			return

	if not GameManager.is_building_mode or dragging_building_id == "":
		return

	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		_update_drag_preview(event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_cancel_drag()
		elif event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_update_drag_preview(event.position)
			_finish_drop()
	elif event is InputEventScreenTouch and not event.pressed:
		_update_drag_preview(event.position)
		_finish_drop()


## True when [param screen_pos] is over any HUD part or pop-up (so a drag there is not a placement).
func _is_screen_pos_over_hud(screen_pos: Vector2) -> bool:
	if save_menu_overlay and save_menu_overlay.visible:
		return true
	if npc_dialog_overlay and npc_dialog_overlay.visible:
		return true
	if top_bar and top_bar.visible and top_bar.get_global_rect().has_point(screen_pos):
		return true
	if build_panel and build_panel.visible and build_panel.get_global_rect().has_point(screen_pos):
		return true
	for blocker in get_tree().get_nodes_in_group("hud_blocker"):
		if blocker is Control and blocker.visible and blocker.get_global_rect().has_point(screen_pos):
			return true
	return false


## Converts a screen position to world coordinates through the canvas transform.
func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_pos


## Converts a world position to screen coordinates.
func _world_to_screen(world_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * world_pos




## Grid cells covered by building [param b_id] when its anchor (bottom-centre) cell is [param anchor_cell].
func _get_footprint_cells(anchor_cell: Vector2i, b_id: String) -> Array[Vector2i]:
	var fp: Vector2i = _get_building_footprint(b_id)
	var start_x: int = anchor_cell.x - (fp.x / 2)
	var start_y: int = anchor_cell.y - (fp.y - 1)
	var cells: Array[Vector2i] = []
	for dy in range(fp.y):
		for dx in range(fp.x):
			cells.append(Vector2i(start_x + dx, start_y + dy))
	return cells


## World rectangle covered by building [param b_id] at [param anchor_cell].
func _get_footprint_world_rect(anchor_cell: Vector2i, b_id: String) -> Rect2:
	var fp: Vector2i = _get_building_footprint(b_id)
	var start_x: int = anchor_cell.x - (fp.x / 2)
	var start_y: int = anchor_cell.y - (fp.y - 1)
	return Rect2(
		Vector2(float(start_x) * GRID_SIZE, float(start_y) * GRID_SIZE),
		Vector2(float(fp.x) * GRID_SIZE, float(fp.y) * GRID_SIZE)
	)


## A card was pressed: refuses (toast) if locked or unaffordable, else starts dragging [param b_id] with a ghost sprite.
func _start_building_drag(b_id: String, start_screen_pos: Vector2) -> void:
	var lock_msg: String = GameManager.get_building_lock_reason(b_id)
	if lock_msg != "":
		_show_toast_notification("%s — buka teknologinya dengan [T]" % lock_msg)
		return
	if not GameManager.can_afford_building(b_id):
		_show_toast_notification("Resource belum cukup untuk bangunan ini.")
		return
	dragging_building_id = b_id
	ghost_sprite.texture = PixelArtFactory.get_sprite(b_id)
	if ghost_sprite.texture:
		var th: float = float(ghost_sprite.texture.get_height())
		var bottom_pad: float = 16.0 if b_id == "tenda_purba" else 8.0
		ghost_sprite.offset = Vector2(0, -th * 0.5 + bottom_pad * PixelArtFactory.art_scale_of(ghost_sprite.texture))
	ghost_sprite.visible = true
	_update_drag_preview(start_screen_pos)


## Moves the ghost and highlight to the cell under [param screen_pos] and recolours it by validity.
func _update_drag_preview(screen_pos: Vector2) -> void:
	_last_drag_screen_pos = screen_pos
	var over_hud: bool = _is_screen_pos_over_hud(screen_pos)

	var world_pos: Vector2 = _screen_to_world(screen_pos)
	current_grid_cell = Vector2i(
		int(floor(world_pos.x / GRID_SIZE)),
		int(floor(world_pos.y / GRID_SIZE))
	)
	var w_rect: Rect2 = _get_footprint_world_rect(current_grid_cell, dragging_building_id)
	var anchor_world := Vector2(w_rect.get_center().x, w_rect.end.y - GRID_SIZE * 0.35)

	ghost_sprite.scale = get_viewport().get_canvas_transform().get_scale() / PixelArtFactory.art_scale_of(ghost_sprite.texture)
	ghost_sprite.position = _world_to_screen(anchor_world)

	if over_hud:
		is_valid_placement = false
		invalid_reason = "Geser ke area peta (di luar HUD)"
		# Hide the ghost while the pointer is over a HUD panel so it does not draw over the UI
		ghost_sprite.visible = false
	else:
		ghost_sprite.visible = true
		is_valid_placement = _check_grid_valid(current_grid_cell, anchor_world)
		ghost_sprite.modulate = Color(0.45, 1.0, 0.55, 0.80) if is_valid_placement else Color(1.0, 0.35, 0.35, 0.80)


## True if the dragged building may be placed at [param cell]; otherwise sets invalid_reason. Checks HUD overlap, lock and cost, other buildings, terrain, the player and trees/rocks.
func _check_grid_valid(cell: Vector2i, _world_pos: Vector2) -> bool:
	invalid_reason = ""
	if _is_screen_pos_over_hud(_last_drag_screen_pos):
		invalid_reason = "Geser ke area peta (di luar HUD)"
		return false

	var lock_msg: String = GameManager.get_building_lock_reason(dragging_building_id)
	if lock_msg != "":
		invalid_reason = "Terkunci: " + lock_msg
		return false
	if not GameManager.can_afford_building(dragging_building_id):
		invalid_reason = "Resource tidak cukup!"
		return false

	var fp_cells: Array[Vector2i] = _get_footprint_cells(cell, dragging_building_id)
	var w_rect: Rect2 = _get_footprint_world_rect(cell, dragging_building_id)

	# 1. Overlap with other buildings
	for c in fp_cells:
		if GameManager.occupied_cells.has(c):
			invalid_reason = "Area sudah ada bangunan!"
			return false

	# 2. Terrain constraints (water, cliffs, waterfalls), asked from the world manager
	var wm := get_tree().get_first_node_in_group("world_manager")
	if wm and wm.has_method("is_footprint_buildable"):
		var terrain_err: String = wm.is_footprint_buildable(w_rect.grow(-2.0))
		if terrain_err != "":
			invalid_reason = terrain_err
			return false

	# 3. Overlap with the player
	var player_rect: Rect2 = w_rect.grow(10.0)
	for player in get_tree().get_nodes_in_group("player"):
		if player_rect.has_point(player.global_position):
			invalid_reason = "Terhalang Kepala Desa!"
			return false

	# 4. Overlap with trees, rocks and bushes
	var res_rect: Rect2 = w_rect.grow(14.0)
	for res in get_tree().get_nodes_in_group("gatherable"):
		if res_rect.has_point(res.global_position):
			invalid_reason = "Terhalang pohon / batu!"
			return false

	return true


## Pointer released: if valid, buys the building (GameManager.purchase_building), marks its cells occupied and spawns it; then ends the drag.
func _finish_drop() -> void:
	# Refuse if dropped over the HUD or on an invalid spot
	if not _is_screen_pos_over_hud(_last_drag_screen_pos) and is_valid_placement and dragging_building_id != "":
		var w_rect: Rect2 = _get_footprint_world_rect(current_grid_cell, dragging_building_id)
		var anchor_world := Vector2(w_rect.get_center().x, w_rect.end.y - GRID_SIZE * 0.35)
		var fp_cells: Array[Vector2i] = _get_footprint_cells(current_grid_cell, dragging_building_id)

		if GameManager.purchase_building(dragging_building_id, current_grid_cell):
			for c in fp_cells:
				GameManager.occupied_cells[c] = dragging_building_id
			_spawn_placed_building(dragging_building_id, anchor_world)
			_refresh_ui()

	_cancel_drag()


## Creates the Building.gd node for [param b_id] at [param world_pos] inside its map chunk (or the scene root), registers it with the
## world manager, and for houses brings villager candidates to the door.
func _spawn_placed_building(b_id: String, world_pos: Vector2) -> void:
	var building_script := load("res://scenes/world/Building.gd") as GDScript
	var new_building := StaticBody2D.new()
	new_building.set_script(building_script)
	new_building.building_id = b_id

	var wm := get_tree().get_first_node_in_group("world_manager")
	var c_coord := Vector2i(
		int(floor(world_pos.x / 256.0)),
		int(floor(world_pos.y / 256.0))
	)

	if wm and wm.active_chunks.has(c_coord):
		new_building.position = world_pos - wm.active_chunks[c_coord].position
		wm.active_chunks[c_coord].add_child(new_building)
	else:
		new_building.global_position = world_pos
		get_tree().current_scene.add_child(new_building)

	if wm and wm.has_method("register_building"):
		wm.register_building(b_id, world_pos, current_grid_cell)

	# A new house brings villager candidates to its door.
	if _is_house(b_id):
		_debug_spawn_house_npcs(world_pos)


## Spawns villager candidates in front of the new house at [param house_pos]: one woman and one man when no villager exists yet,
## otherwise one of random sex. Each is built from GameManager.generate_npc_profile and the player can talk to them with [E]. Shows a toast.
func _debug_spawn_house_npcs(house_pos: Vector2) -> void:
	var root_scene: Node = get_tree().current_scene
	var npc_script := load("res://scenes/world/VillagerNPC.gd") as GDScript
	if not root_scene or not npc_script:
		return

	var existing_npcs: int = get_tree().get_nodes_in_group("npc").size()
	var genders_to_spawn: Array[String] = []
	if existing_npcs == 0:
		genders_to_spawn = ["perempuan", "laki"]
	else:
		genders_to_spawn = [""]

	for idx in range(genders_to_spawn.size()):
		var profile: Dictionary = GameManager.generate_npc_profile(genders_to_spawn[idx], "debug_house")
		var spawn_offset := Vector2(-22.0 + float(idx) * 44.0, 28.0)
		var spawn_pos: Vector2 = house_pos + spawn_offset

		var npc := CharacterBody2D.new()
		npc.set_script(npc_script)
		npc.setup_from_profile(profile, spawn_pos)
		root_scene.add_child(npc)
		npc.setup_from_profile(profile, spawn_pos)

	_show_toast_notification("Kandidat warga baru muncul di depan rumah! Tekan [E] untuk interaksi.")


## Ends the drag and hides the ghost.
func _cancel_drag() -> void:
	dragging_building_id = ""
	ghost_sprite.visible = false
	is_valid_placement = false
	invalid_reason = ""


## Draws the build grid over the visible world, and (while dragging) the footprint highlight and the reason it is invalid.
func _on_draw_grid() -> void:
	var grid_color := Color(1.0, 1.0, 1.0, 0.12)
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var top_left_w: Vector2 = _screen_to_world(Vector2.ZERO)
	var bot_right_w: Vector2 = _screen_to_world(vp_size)

	var start_x: int = int(floor(top_left_w.x / GRID_SIZE)) * int(GRID_SIZE)
	var end_x: int = int(ceil(bot_right_w.x / GRID_SIZE)) * int(GRID_SIZE)
	var start_y: int = int(floor(top_left_w.y / GRID_SIZE)) * int(GRID_SIZE)
	var end_y: int = int(ceil(bot_right_w.y / GRID_SIZE)) * int(GRID_SIZE)

	for wx in range(start_x, end_x + 1, int(GRID_SIZE)):
		var sx: float = _world_to_screen(Vector2(float(wx), 0.0)).x
		grid_overlay.draw_line(Vector2(sx, 0.0), Vector2(sx, vp_size.y), grid_color, 1.0)
	for wy in range(start_y, end_y + 1, int(GRID_SIZE)):
		var sy: float = _world_to_screen(Vector2(0.0, float(wy))).y
		grid_overlay.draw_line(Vector2(0.0, sy), Vector2(vp_size.x, sy), grid_color, 1.0)

	# Do not draw the highlight box behind the HUD while the pointer is over it
	if dragging_building_id != "" and not _is_screen_pos_over_hud(_last_drag_screen_pos):
		var w_rect: Rect2 = _get_footprint_world_rect(current_grid_cell, dragging_building_id)
		var s_tl: Vector2 = _world_to_screen(w_rect.position)
		var s_br: Vector2 = _world_to_screen(w_rect.end)
		var s_rect := Rect2(s_tl, s_br - s_tl)

		var fill_col := Color(0.20, 0.95, 0.40, 0.28) if is_valid_placement else Color(0.95, 0.20, 0.20, 0.34)
		var border_col := Color(0.35, 1.0, 0.55, 0.90) if is_valid_placement else Color(1.0, 0.35, 0.35, 0.95)
		grid_overlay.draw_rect(s_rect, fill_col, true)
		grid_overlay.draw_rect(s_rect, border_col, false, 2.0)

		if not is_valid_placement and invalid_reason != "":
			var font: Font = ThemeDB.fallback_font
			grid_overlay.draw_string(font, s_tl + Vector2(0, -8), invalid_reason, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#fca5a5"))


# ============================== BUILDING CARDS ==============================
## Colours each cost number on [param card] green when the player has enough, red when short.
func _update_cost_colors(card: Control) -> void:
	var arr: Array = card.get_meta("cost_lbls", [])
	for e in arr:
		var lbl: Label = e["lbl"]
		if not is_instance_valid(lbl):
			continue
		var have: int = GameManager.get_resource(str(e["key"]))
		lbl.add_theme_color_override("font_color", Color("#86efac") if have >= int(e["need"]) else Color("#fca5a5"))


## Card look: bright when [param affordable], faded when not.
func _apply_card_style(card: PanelContainer, affordable: bool) -> void:
	var bg: Color = _th["bg"]
	var accent: Color = _th["accent"]
	var edge: Color = _th["edge"]
	card.add_theme_stylebox_override("panel", UIStyle.box(
		Color(bg.r + 0.06, bg.g + 0.05, bg.b + 0.04, 0.95 if affordable else 0.8),
		accent if affordable else Color(edge.r, edge.g, edge.b, 0.5), 1, int(_th["radius"]), 8.0, 6.0))


## A building card was pressed (mouse or touch): starts the drag for [param b_id].
func _on_card_gui_input(event: InputEvent, card: PanelContainer, b_id: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		card.accept_event()
		_start_building_drag(b_id, event.global_position)
	elif event is InputEventScreenTouch and event.pressed:
		card.accept_event()
		_start_building_drag(b_id, event.position)


## True when any unique resource count or its "ever owned" flag differs from what the HUD last showed.
func _unique_changed() -> bool:
	for uid in unique_labels.keys():
		var seen: bool = GameManager.unique_seen.has(uid)
		var shown: int = int(GameManager.resources.get(uid, 0)) if seen else -1
		if shown != int(_cached_unique.get(uid, -1)):
			return true
	return false


## Updates every number on the HUD (resources, population, bag, era name) from GameManager, flashes increases, restyles on era change,
## refreshes open band / market panels, the upgrade button and the building cards. Signal arguments are ignored.
func _refresh_ui(_arg1 = null, _arg2 = null) -> void:
	var k_now: int = int(GameManager.resources.get("kayu", 0))
	var m_now: int = int(GameManager.resources.get("makanan", 0))
	var b_now: int = int(GameManager.resources.get("batu", 0))
	var era_now: int = int(GameManager.current_era)

	# Switch the HUD theme automatically when the era changes
	if era_now != _cached_era:
		_th = _theme_for_era(era_now)
		_restyle_all()

	if era_label:
		era_label.text = GameManager.era_names[era_now]

	if warga_label:
		warga_label.text = str(GameManager.get_recruited_villager_count())

	if kayu_label:
		kayu_label.text = str(k_now)
		if _cached_kayu >= 0 and k_now > _cached_kayu:
			_flash_label(kayu_label)
	if makanan_label:
		makanan_label.text = str(m_now)
		if _cached_makanan >= 0 and m_now > _cached_makanan:
			_flash_label(makanan_label)
	if batu_label:
		batu_label.text = str(b_now)
		if _cached_batu >= 0 and b_now > _cached_batu:
			_flash_label(batu_label)

	for uid in unique_labels.keys():
		var u_lbl: Label = unique_labels[uid]
		if not is_instance_valid(u_lbl):
			continue
		var seen: bool = GameManager.unique_seen.has(uid)
		var u_now: int = int(GameManager.resources.get(uid, 0))
		(u_lbl.get_parent() as Control).visible = seen
		u_lbl.text = str(u_now)
		var u_prev: int = int(_cached_unique.get(uid, -1))
		if u_prev >= 0 and u_now > u_prev:
			_flash_label(u_lbl)
		_cached_unique[uid] = u_now if seen else -1

	for rid in stock_labels.keys():
		var st_lbl: Label = stock_labels[rid]
		if not is_instance_valid(st_lbl):
			continue
		var amt: int = int(GameManager.resources.get(rid, 0))
		(st_lbl.get_parent() as Control).visible = amt > 0
		st_lbl.text = str(amt)
	if bag_label:
		var load_now: int = GameManager.load_of(GameManager.bag)
		var cap: int = GameManager.bag_capacity()
		bag_label.text = "%d/%d" % [load_now, cap]
		bag_label.add_theme_color_override("font_color", Color("#fca5a5") if load_now >= cap else _th["text"])
	if is_instance_valid(_band_panel):
		_fill_band_panel()
	if is_instance_valid(_market_panel):
		_fill_market_panel()

	_cached_kayu = k_now
	_cached_makanan = m_now
	_cached_batu = b_now
	_cached_era = era_now

	if upgrade_btn:
		_update_upgrade_button(era_now)

	if GameManager.is_building_mode and cards_container:
		for child in cards_container.get_children():
			if child is PanelContainer and child.has_meta("b_id"):
				var bid: String = child.get_meta("b_id")
				var ok: bool = GameManager.can_afford_building(bid)
				child.modulate = Color.WHITE if ok else Color(0.6, 0.6, 0.6, 0.85)
				child.mouse_default_cursor_shape = Control.CURSOR_DRAG if ok else Control.CURSOR_FORBIDDEN
				_apply_card_style(child, ok)
				_update_cost_colors(child)


## Briefly turns [param lbl] green to show the value rose.
func _flash_label(lbl: Label) -> void:
	lbl.add_theme_color_override("font_color", Color("#86efac"))
	var tw := create_tween()
	tw.tween_interval(0.22)
	tw.tween_callback(func() -> void:
		if is_instance_valid(lbl):
			lbl.add_theme_color_override("font_color", _th["text"])
	)





## Shows [param msg] as a toast at the top centre for about 3 seconds.
func _show_toast_notification(msg: String) -> void:
	if not toast_box:
		return
	var toast := PanelContainer.new()
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var accent: Color = _th["accent"]
	toast.add_theme_stylebox_override("panel", UIStyle.box(
		Color(0.06, 0.07, 0.06, 0.9), Color(accent.r, accent.g, accent.b, 0.8), 1, int(_th["radius"]), 12.0, 6.0))
	toast_box.add_child(toast)

	var lbl := _make_label("" + msg, 12, Color("#f4f1e6"))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	lbl.custom_minimum_size = Vector2(300, 0)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.add_child(lbl)

	toast.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(toast, "modulate:a", 1.0, 0.18)
	tw.tween_interval(3.0)
	tw.tween_property(toast, "modulate:a", 0.0, 0.5)
	tw.tween_callback(toast.queue_free)


# ============================== SAVE MENU ==============================
## Opens or closes the in-game save/load menu (built on first use).
func _toggle_save_menu() -> void:
	if not save_menu_overlay:
		_build_in_game_save_menu()
	save_menu_overlay.visible = not save_menu_overlay.visible
	if save_menu_overlay.visible:
		_refresh_in_game_save_slots()


## Builds the save/load overlay: title, close button, slot list, and 'Autosave & main menu' / 'Autosave & quit' buttons.
func _build_in_game_save_menu() -> void:
	save_menu_overlay = ColorRect.new()
	save_menu_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	save_menu_overlay.color = Color(0, 0, 0, 0.6)
	add_child(save_menu_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	save_menu_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 0)
	_reg_panel(panel, 0.97, 18.0, 14.0, 4, 16)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var top_row := HBoxContainer.new()
	vbox.add_child(top_row)
	var title := _make_label("Simpan & Muat — %s" % GameManager.world_name, 15, _th["accent"])
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	top_row.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(32, 28)
	close_btn.pressed.connect(func() -> void: save_menu_overlay.visible = false)
	_reg_btn(close_btn)
	top_row.add_child(close_btn)

	save_slots_box = VBoxContainer.new()
	save_slots_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	save_slots_box.add_theme_constant_override("separation", 6)
	vbox.add_child(save_slots_box)

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 8)
	vbox.add_child(bottom_row)

	var to_menu_btn := Button.new()
	to_menu_btn.text = "Autosave & Menu Utama"
	to_menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	to_menu_btn.custom_minimum_size = Vector2(0, 34)
	to_menu_btn.pressed.connect(func() -> void:
		GameManager.save_autosave()
		GameManager.prune_debug_worlds(true)
		GameManager.is_in_world = false
		get_tree().change_scene_to_file("res://scenes/ui/MainMenu.tscn")
	)
	_reg_btn(to_menu_btn)
	bottom_row.add_child(to_menu_btn)

	var quit_btn := Button.new()
	quit_btn.text = "Autosave & Keluar"
	quit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit_btn.custom_minimum_size = Vector2(0, 34)
	quit_btn.pressed.connect(func() -> void:
		GameManager.quit_game_with_autosave()
	)
	_reg_btn(quit_btn)
	bottom_row.add_child(quit_btn)


## Rebuilds the slot rows: the autosave and manual slots 1-3.
func _refresh_in_game_save_slots() -> void:
	for c in save_slots_box.get_children():
		c.queue_free()

	_add_in_game_slot_row("Autosave (tiap 5 menit & saat keluar)", GameManager.autosave_path(), -1)
	for i in range(1, 4):
		_add_in_game_slot_row("Slot Manual %d" % i, GameManager.get_manual_slot_path(i), i)


## One row for the save at [param path]: description, a Save button for manual slots ([param manual_slot_idx] > 0; -1 = autosave) and a Load button when it has data.
func _add_in_game_slot_row(label_txt: String, path: String, manual_slot_idx: int) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_box(0.9, 10.0, 6.0, 0))
	save_slots_box.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var meta: Dictionary = GameManager.read_save_metadata(path)
	var desc := _make_label("", 12, _th["text"])
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc.clip_text = true
	if meta.is_empty():
		desc.text = "%s\n[Kosong]" % label_txt
		desc.add_theme_color_override("font_color", DIM_TEXT)
	else:
		desc.text = "%s\n%s · Seed %d · %s" % [
			label_txt,
			meta.get("world_name", "Dunia"),
			int(meta.get("world_seed", 0)),
			meta.get("timestamp", "-")
		]
	row.add_child(desc)

	if manual_slot_idx > 0:
		var save_btn := Button.new()
		save_btn.text = "Simpan"
		save_btn.add_theme_font_size_override("font_size", 12)
		save_btn.pressed.connect(func() -> void:
			if GameManager.save_manual(manual_slot_idx):
				_refresh_in_game_save_slots()
				_show_toast_notification("Tersimpan ke Slot Manual %d" % manual_slot_idx)
		)
		_apply_btn_style(save_btn, true)
		row.add_child(save_btn)

	if not meta.is_empty():
		var load_btn := Button.new()
		load_btn.text = "Muat"
		load_btn.add_theme_font_size_override("font_size", 12)
		load_btn.pressed.connect(func() -> void:
			if GameManager.load_from_path(path):
				get_tree().change_scene_to_file("res://scenes/ui/LoadingScreen.tscn")
		)
		_apply_btn_style(load_btn, false)
		row.add_child(load_btn)


# ============================== HEALTH & DEATH ==============================
## GameManager.health_changed: updates the health bar, text and colour.
func _on_health_changed(cur_hp: int, max_hp: int) -> void:
	if hp_bar:
		hp_bar.max_value = max_hp
		hp_bar.value = cur_hp
	if hp_label:
		hp_label.text = "%d/%d" % [cur_hp, max_hp]
	if hp_fill:
		var low: bool = float(cur_hp) / float(maxi(max_hp, 1)) < 0.3
		hp_fill.bg_color = Color("#f97316") if low else Color("#ef4444")


## The job pill: hidden without a job; the month's quota progress with one.
func _refresh_job() -> void:
	if job_panel == null:
		return
	var jb: JobBoard = GameManager.job
	var j: Dictionary = jb.current()
	job_panel.visible = not j.is_empty()
	if j.is_empty():
		return
	var prog: Array[String] = []
	for r in j["quota"]:
		prog.append("%d/%d %s" % [int(jb.delivered.get(r, 0)), int(j["quota"][r]), r])
	job_label.text = "%s · %s" % [jb.title(jb.job_id), ", ".join(prog)]
	var pay: Array[String] = []
	for r in j["pay"]:
		pay.append("%d %s" % [int(j["pay"][r]), r])
	job_panel.tooltip_text = "Bekerja untuk Desa %s. Setor ke kepala desanya sebelum bulan berganti; upah %s." % [jb.village_name, ", ".join(pay)]


## Date (from TimeManager) and the chief's age; kept short so it clears the toast area.
func _refresh_date() -> void:
	if date_label == null:
		return
	var tm: Node = get_node_or_null("/root/TimeManager")
	if tm == null:
		return
	date_label.text = "%s · usia %d" % [tm.get_date_text(), GameManager.get_chief_age()]


## Builds (once) and shows the death screen: who the heir is and where they continue; the button calls GameManager.continue_as_heir().
func _on_player_died() -> void:
	if not death_overlay:
		death_overlay = ColorRect.new()
		death_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		death_overlay.color = Color(0.25, 0.02, 0.02, 0.72)
		add_child(death_overlay)

		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		death_overlay.add_child(center)

		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(400, 0)
		panel.add_theme_stylebox_override("panel", UIStyle.box(Color(0.14, 0.08, 0.08, 0.97), Color("#ef4444"), 2, 10, 20.0, 18.0, 16))
		center.add_child(panel)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 12)
		panel.add_child(vbox)

		death_title_lbl = _make_label("", 20, Color("#fca5a5"))
		death_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(death_title_lbl)

		death_desc_lbl = _make_label("", 13, Color("#f4e9e9"))
		death_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		death_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		vbox.add_child(death_desc_lbl)

		var respawn_btn := Button.new()
		respawn_btn.text = "Lanjutkan sebagai Pewaris"
		respawn_btn.custom_minimum_size = Vector2(0, 40)
		respawn_btn.pressed.connect(func() -> void:
			death_overlay.visible = false
			GameManager.continue_as_heir()
		)
		_reg_btn(respawn_btn, true)
		vbox.add_child(respawn_btn)

	# One screen for both ways a chief dies; the heir carries on with the village as it is
	var next_chief: Dictionary = GameManager.ensure_heir()
	var old_age: bool = GameManager.last_death_cause == "usia_tua"
	if old_age:
		death_title_lbl.text = "%s WAFAT KARENA USIA TUA" % GameManager.player_name.to_upper()
	else:
		death_title_lbl.text = "%s TEWAS!" % GameManager.player_name.to_upper()
	var where: String = "di Tenda Tempat Tinggal yang telah diklaim" if GameManager.has_home_tent else "di Titik Awal desa"
	var lead_in: String = ("Pada usia %d tahun, garis kepemimpinan berpindah.\n" % GameManager.get_chief_age()) if old_age else ("Garis kepemimpinan berpindah ke pewaris.\n")
	death_desc_lbl.text = "%s%s (usia %d) melanjutkan sebagai kepala desa %s.\nSumber daya, teknologi, zaman, dan bangunan desa diwarisi." % [
		lead_in, str(next_chief.get("name", "Pewaris")), int(next_chief.get("age", 20)), where]
	death_overlay.visible = true


# ============================== NPC INTERACTION PANEL ==============================
## Story-010: closes the HUD-side conversation when the player was hurt (npc_node null)
## or when the villager in conversation was attacked or died.
func _on_conversation_interrupted(npc_node: Node) -> void:
	if npc_node == null or npc_node == active_npc:
		if npc_dialog_overlay:
			npc_dialog_overlay.visible = false
		active_npc = null


## Opens the built-in interaction panel for [param npc_node].
func _open_npc_interaction(npc_node: Node) -> void:
	if not is_instance_valid(npc_node):
		return
	active_npc = npc_node
	if not npc_dialog_overlay:
		_build_npc_dialog_ui()
	_refresh_npc_dialog()
	npc_dialog_overlay.visible = true


## Builds the built-in interaction panel: profile header, speech box and buttons (chat, gifts, recruit).
func _build_npc_dialog_ui() -> void:
	npc_dialog_overlay = ColorRect.new()
	npc_dialog_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	npc_dialog_overlay.color = Color(0, 0, 0, 0.55)
	add_child(npc_dialog_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	npc_dialog_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(470, 0)
	_reg_panel(panel, 0.97, 18.0, 14.0, 4, 16)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	# Profile header: portrait, name, trait, relationship
	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 12)
	vbox.add_child(head_row)

	var portrait_box := PanelContainer.new()
	portrait_box.custom_minimum_size = Vector2(64, 74)
	portrait_box.add_theme_stylebox_override("panel", UIStyle.box(Color(0.16, 0.2, 0.13, 0.9), _th["accent"], 1, int(_th["radius"])))
	head_row.add_child(portrait_box)

	npc_portrait = TextureRect.new()
	npc_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	npc_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	npc_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_box.add_child(npc_portrait)

	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 4)
	head_row.add_child(info_col)

	npc_title_lbl = _make_label("", 16, _th["accent"])
	npc_title_lbl.clip_text = true
	info_col.add_child(npc_title_lbl)

	npc_sub_lbl = _make_label("", 12, Color("#d6cfc2"))
	npc_sub_lbl.clip_text = true
	info_col.add_child(npc_sub_lbl)

	var rel_row := HBoxContainer.new()
	rel_row.add_theme_constant_override("separation", 6)
	info_col.add_child(rel_row)

	var rel_ic := TextureRect.new()
	rel_ic.texture = PixelArtFactory.get_sprite("icon_relasi")
	rel_ic.custom_minimum_size = Vector2(16, 16)
	rel_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rel_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rel_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rel_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rel_row.add_child(rel_ic)

	npc_rel_bar = ProgressBar.new()
	npc_rel_bar.custom_minimum_size = Vector2(120, 14)
	npc_rel_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	npc_rel_bar.max_value = 100
	npc_rel_bar.show_percentage = false
	npc_rel_bar.add_theme_stylebox_override("background", UIStyle.box(Color(0.06, 0.04, 0.05, 0.9), Color(0.3, 0.15, 0.22, 0.9), 1, 4))
	npc_rel_bar.add_theme_stylebox_override("fill", UIStyle.box(Color("#ec4899"), Color(0, 0, 0, 0), 0, 3))
	rel_row.add_child(npc_rel_bar)

	npc_rel_lbl = _make_label("", 12, _th["text"])
	rel_row.add_child(npc_rel_lbl)

	npc_chance_lbl = _make_label("", 12, Color("#86efac"))
	npc_chance_lbl.clip_text = true
	info_col.add_child(npc_chance_lbl)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(30, 30)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close_btn.pressed.connect(func() -> void:
		npc_dialog_overlay.visible = false
		active_npc = null
	)
	_reg_btn(close_btn)
	head_row.add_child(close_btn)

	# Speech box
	var speech_panel := PanelContainer.new()
	speech_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	speech_panel.add_theme_stylebox_override("panel", UIStyle.box(Color(0.05, 0.04, 0.03, 0.9), Color(0.4, 0.3, 0.18, 0.7), 1, int(_th["radius"]), 12.0, 10.0))
	vbox.add_child(speech_panel)

	npc_speech_lbl = _make_label("", 13, Color("#fef3c7"))
	npc_speech_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	npc_speech_lbl.custom_minimum_size = Vector2(0, 48)
	speech_panel.add_child(npc_speech_lbl)

	# Action buttons
	var act_grid := GridContainer.new()
	act_grid.columns = 2
	act_grid.add_theme_constant_override("h_separation", 8)
	act_grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(act_grid)

	var chat_btn := Button.new()
	chat_btn.text = "Mengobrol (+Rel)"
	chat_btn.custom_minimum_size = Vector2(0, 34)
	chat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_btn.pressed.connect(func() -> void:
		if is_instance_valid(active_npc):
			var reply: String = active_npc.interact_chat()
			_refresh_npc_dialog(reply)
	)
	_reg_btn(chat_btn)
	act_grid.add_child(chat_btn)

	var gift_food_btn := Button.new()
	gift_food_btn.text = "Beri 3 Makanan (+18)"
	gift_food_btn.custom_minimum_size = Vector2(0, 34)
	gift_food_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gift_food_btn.pressed.connect(func() -> void:
		if is_instance_valid(active_npc):
			var res: Dictionary = active_npc.interact_gift("makanan", 3)
			_refresh_npc_dialog(res["msg"])
			_refresh_ui()
	)
	_reg_btn(gift_food_btn)
	act_grid.add_child(gift_food_btn)

	var gift_wood_btn := Button.new()
	gift_wood_btn.text = "Beri 3 Kayu (+15)"
	gift_wood_btn.custom_minimum_size = Vector2(0, 34)
	gift_wood_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gift_wood_btn.pressed.connect(func() -> void:
		if is_instance_valid(active_npc):
			var res: Dictionary = active_npc.interact_gift("kayu", 3)
			_refresh_npc_dialog(res["msg"])
			_refresh_ui()
	)
	_reg_btn(gift_wood_btn)
	act_grid.add_child(gift_wood_btn)

	npc_recruit_btn = Button.new()
	npc_recruit_btn.custom_minimum_size = Vector2(0, 34)
	npc_recruit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	npc_recruit_btn.pressed.connect(func() -> void:
		if is_instance_valid(active_npc):
			var res: Dictionary = active_npc.attempt_recruit()
			_refresh_npc_dialog(res["msg"])
			_refresh_ui()
	)
	_reg_btn(npc_recruit_btn, true)
	act_grid.add_child(npc_recruit_btn)


## Refills the interaction panel from [member active_npc]; [param custom_speech] replaces the default greeting.
func _refresh_npc_dialog(custom_speech: String = "") -> void:
	if not is_instance_valid(active_npc):
		return
	var is_fem: bool = (active_npc.gender == "perempuan")
	var gender_txt: String = "Perempuan" if is_fem else "Laki-laki"
	var status_txt: String = ("Warga Desa" if GameManager.settled else "Pengikut") if active_npc.is_recruited else "Kandidat Warga"

	var gen: Node = get_node_or_null("/root/NPCPortraitGenerator")
	if gen != null:
		npc_portrait.texture = gen.get_npc_portrait(active_npc)
	else:
		npc_portrait.texture = PixelArtFactory.gambar_npc(
			"bawah", 0, false, GameManager.current_era, active_npc.appearance
		)
	npc_title_lbl.text = "%s (%s)" % [active_npc.npc_name, gender_txt]
	npc_sub_lbl.text = "Sifat: %s  |  Status: %s" % [active_npc.trait_name, status_txt]
	npc_rel_bar.value = active_npc.relationship
	npc_rel_lbl.text = "%d/100 (%s)" % [active_npc.relationship, active_npc.get_relationship_title()]

	var chance: int = active_npc.get_recruit_chance_percent()
	if active_npc.is_recruited:
		npc_chance_lbl.text = "Sudah menetap di desamu & membantu mengumpulkan resource." if GameManager.settled \
			else "Berjalan bersamamu & ikut mengumpulkan resource."
		npc_recruit_btn.text = "Sudah Warga Desa" if GameManager.settled else "Sudah Pengikut"
		npc_recruit_btn.disabled = true
	else:
		npc_chance_lbl.text = "Peluang diajak ke desa: %d%%" % chance
		npc_recruit_btn.text = "Ajak ke Desa (%d%%)" % chance
		npc_recruit_btn.disabled = false

	if custom_speech != "":
		npc_speech_lbl.text = custom_speech
	else:
		npc_speech_lbl.text = "%s: \"Halo Kepala Desa! Ada yang bisa kita bicarakan?\"" % active_npc.npc_name

## Footprint in grid cells (width, height) per building id; unlisted buildings use 2x2.
const FOOTPRINTS := {
	"tenda_purba": Vector2i(4, 2),
	"api_unggun": Vector2i(1, 1),
	"ladang_berry": Vector2i(2, 1),
	"rumah_purba": Vector2i(2, 2),
	"gubuk_kayu": Vector2i(2, 2),
	"rumah_panggung": Vector2i(2, 2),
	"rumah_batu": Vector2i(2, 2),
	"lumbung_desa": Vector2i(2, 2),
	"bengkel_perunggu": Vector2i(2, 2),
	"bengkel_batu_hitam": Vector2i(2, 2),
	"rumah_joglo": Vector2i(3, 2),
	"rumah_bangsawan": Vector2i(3, 2),
	"benteng_desa": Vector2i(4, 2)
}

## Footprint (cells) of building [param b_id].
func _get_building_footprint(b_id: String) -> Vector2i:
	return FOOTPRINTS.get(b_id, Vector2i(2, 2))


## Rebuilds the build panel: one card per building up to the current era, sorted by era, houses first, then name. Locked cards show the reason; affordable ones can be dragged.
func _rebuild_building_cards() -> void:
	if not cards_container:
		return
	for child in cards_container.get_children():
		child.queue_free()

	# -> GameManager.buildings: id -> {nama, era, kategori, cost...}
	var catalog: Dictionary = GameManager.buildings
	var ids: Array = catalog.keys()
	# Order: era, then houses first, then name
	ids.sort_custom(func(a, b) -> bool:
		var ia: Dictionary = catalog[a]
		var ib: Dictionary = catalog[b]
		var ea: int = int(ia.get("era", 0))
		var eb: int = int(ib.get("era", 0))
		if ea != eb:
			return ea < eb
		var ha: int = 0 if str(ia.get("kategori", "")) == "rumah" else 1
		var hb: int = 0 if str(ib.get("kategori", "")) == "rumah" else 1
		if ha != hb:
			return ha < hb
		return str(ia.get("nama", a)) < str(ib.get("nama", b))
	)

	for b_id in ids:
		var info: Dictionary = catalog[b_id]
		if int(info.get("era", 0)) > GameManager.current_era:
			continue

		var lock_reason: String = GameManager.get_building_lock_reason(b_id)
		var locked: bool = lock_reason != ""
		var affordable: bool = GameManager.can_afford_building(b_id)
		var is_home: bool = str(info.get("kategori", "")) == "rumah"

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(158, 58)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_DRAG if affordable else Control.CURSOR_FORBIDDEN
		if locked:
			if lock_reason.begins_with("Perlu"):
				card.tooltip_text = "Terkunci — %s\nBangunan besar butuh banyak tangan (rombonganmu %d orang): ajak lebih banyak pengikut, atau dirikan desa." % [lock_reason, GameManager.band_size()]
			else:
				card.tooltip_text = "Terkunci — %s\nBuka panel Teknologi dengan [T]" % lock_reason
		else:
			card.tooltip_text = "%s • %s" % [("Rumah" if is_home else "Fasilitas"), str(info.get("nama", ""))]
		card.set_meta("b_id", b_id)
		card.modulate = Color.WHITE if affordable else Color(0.6, 0.6, 0.6, 0.85)
		_apply_card_style(card, affordable)
		card.gui_input.connect(_on_card_gui_input.bind(card, b_id))
		cards_container.add_child(card)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(hb)

		var icon := TextureRect.new()
		icon.texture = PixelArtFactory.get_sprite(b_id)
		icon.custom_minimum_size = Vector2(38, 38)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if locked:
			icon.modulate = Color(0.35, 0.35, 0.4, 1.0)   # dark silhouette = not 'discovered' yet
		hb.add_child(icon)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 2)
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(vbox)

		var nama_lbl := _make_label(str(info.get("nama", str(b_id).capitalize())), 12, _th["text"])
		nama_lbl.clip_text = true
		nama_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(nama_lbl)

		var cost_lbls: Array[Dictionary] = []
		if locked:
			var lock_lbl := _make_label("" + lock_reason, 10, Color("#fca5a5"))
			lock_lbl.clip_text = true
			lock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(lock_lbl)
		else:
			var cost_row := HBoxContainer.new()
			cost_row.add_theme_constant_override("separation", 6)
			cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(cost_row)
			var cost: Dictionary = info.get("cost", {})
			for k in cost.keys():
				var ic := TextureRect.new()
				ic.texture = PixelArtFactory.get_sprite("icon_%s" % str(k))
				ic.custom_minimum_size = Vector2(12, 12)
				ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				cost_row.add_child(ic)
				var c_lbl := _make_label(str(int(cost[k])), 11, _th["text"])
				c_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				cost_row.add_child(c_lbl)
				cost_lbls.append({ "lbl": c_lbl, "key": str(k), "need": int(cost[k]) })
		card.set_meta("cost_lbls", cost_lbls)
		_update_cost_colors(card)


## 'Zaman' button: upgrades the era through SurvivalTechSystem when possible; otherwise toasts why and opens the Technology window.
func _on_upgrade_pressed() -> void:
	var sys: Node = get_node_or_null("/root/SurvivalTechSystem")
	if GameManager.can_upgrade_era():
		# Through SurvivalTechSystem so the road taken is recorded as the culture path
		# and the new era is announced; this button always takes the standard (metal) road.
		var upgraded: bool = sys.upgrade_era() if sys != null else GameManager.upgrade_era()
		if upgraded:
			_refresh_ui()
		return
	# Requirements not met: explain and open the Technology panel
	var gate: Dictionary = GameManager.get_era_tech_gate()
	if not bool(gate.get("ok", true)):
		_show_toast_notification("Naik zaman terkunci — %s" % str(gate.get("reason", "")))
	elif sys != null and sys.has_era_alt_path():
		_show_toast_notification("Resource naik zaman belum cukup. Jalur lokal tersedia di panel Teknologi [T].")
	else:
		_show_toast_notification("Resource untuk naik zaman belum cukup.")
	var ui: Node = get_tree().get_first_node_in_group("survival_tech_ui")
	if ui != null and ui.has_method("toggle_tech_mode") and not ui.is_panel_open():
		ui.toggle_tech_mode()

## Sets the upgrade button's fade and tooltip (cost, or why it is locked) for era [param era_now].
func _update_upgrade_button(era_now: int) -> void:
	if not upgrade_btn:
		return
	upgrade_btn.disabled = false   # always clickable: when locked the button explains why
	if era_now >= GameManager.era_names.size() - 1:
		upgrade_btn.modulate = Color(1, 1, 1, 0.5)
		upgrade_btn.tooltip_text = "Sudah di zaman tertinggi"
		return
	var can_up: bool = GameManager.can_upgrade_era()
	upgrade_btn.modulate = Color.WHITE if can_up else Color(1, 1, 1, 0.6)
	var gate: Dictionary = GameManager.get_era_tech_gate()
	var cost: Dictionary = GameManager.era_upgrade_costs[era_now]
	var parts: Array[String] = []
	for k in cost.keys():
		parts.append("%d %s" % [int(cost[k]), str(k).capitalize()])
	var cost_txt: String = ", ".join(parts)
	if not bool(gate.get("ok", true)):
		upgrade_btn.tooltip_text = "Terkunci — %s\nBiaya: %s\nBuka panel Teknologi dengan [T]" % [str(gate.get("reason", "")), cost_txt]
	else:
		upgrade_btn.tooltip_text = "Naik ke %s\nBiaya: %s" % [GameManager.era_names[era_now + 1], cost_txt]

## Checks the founding rules where the player stands; when they hold, asks for a name.
func _on_found_pressed() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	var r: Dictionary = GameManager.can_found_village(player.global_position)
	if not bool(r["ok"]):
		_show_toast_notification(str(r["msg"]))
		return
	_open_found_dialog(player.global_position)


## Dialog asking for the new village's name (random, or in the player's own people's language) with Cancel / Found buttons; Found calls GameManager.found_village().
func _open_found_dialog(at: Vector2) -> void:
	if is_instance_valid(_found_dialog):
		_found_dialog.queue_free()
	var s: Dictionary = GameManager.settlement_rules()
	var first: Array = s.get("name_first", ["Tanah"])
	var second: Array = s.get("name_second", ["Baru"])
	# A full-screen layer keeps the dialog in the middle at any window size and blocks clicks
	# on the world behind it while it is open.
	_found_dialog = CenterContainer.new()
	_found_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_found_dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	_reg_panel(panel, 0.92, 14.0, 12.0, 2, 10)
	panel.custom_minimum_size = Vector2(380, 0)
	_found_dialog.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(_make_label("Dirikan Desa", 16, Color("#facc15")))
	var f: Array[Node2D] = GameManager.followers()
	box.add_child(_make_label("%d pengikut akan menetap di rumah yang kamu bangun di sini.\nBeri nama desamu:" % f.size(), 12, Color("#e7e5e4")))
	var name_edit := LineEdit.new()
	name_edit.text = "%s %s" % [str(first[randi() % first.size()]), str(second[randi() % second.size()])]
	# A world with generated peoples names the village in the player's own people's words.
	var pop: WorldPopulation = GameManager.population
	if pop != null:
		var home_c: Dictionary = Rulesets.culture(str(pop.villages.get(pop.home_village, {}).get("culture_def", "")))
		if home_c.get("language") is Dictionary:
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			name_edit.text = WorldPopulation.village_name(home_c, rng)
	name_edit.max_length = 28
	box.add_child(name_edit)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var cancel := Button.new()
	cancel.text = "Batal"
	_reg_btn(cancel)
	cancel.pressed.connect(func() -> void: _found_dialog.queue_free())
	row.add_child(cancel)
	var ok := Button.new()
	ok.text = "Dirikan"
	_reg_btn(ok, true)
	ok.pressed.connect(func() -> void:
		var r: Dictionary = GameManager.found_village(at, name_edit.text)
		_show_toast_notification(str(r["msg"]))
		if bool(r["ok"]):
			_found_dialog.queue_free())
	row.add_child(ok)
	add_child(_found_dialog)
	name_edit.grab_focus()


## True if building [param b_id] is a house (home tent or category 'rumah').
func _is_house(b_id: String) -> bool:
	return b_id == "tenda_purba" or str(GameManager.buildings.get(b_id, {}).get("kategori", "")) == "rumah"

## Connects to SurvivalTechSystem.state_changed once it exists.
func _connect_tech() -> void:
	var tech: Node = get_node_or_null("/root/SurvivalTechSystem")
	if tech == null:
		tech = get_tree().get_first_node_in_group("survival_tech_system")
	if tech != null:
		if not tech.state_changed.is_connected(_on_tech_changed):
			tech.state_changed.connect(_on_tech_changed)
		_tech_connected = true

## A tech was researched: rebuilds the building cards and refreshes the HUD.
func _on_tech_changed() -> void:
	if GameManager.is_building_mode:
		_rebuild_building_cards()
	_refresh_ui()


# ============================== BAND & BAG (R) ==============================
## True while a text field has the keyboard (R then types a letter, not open the panel).
func _typing() -> bool:
	var f: Control = get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit


## Opens or closes the player's own panel: their bag, their followers, and the orders.
func _toggle_band_panel() -> void:
	if is_instance_valid(_band_panel):
		_band_panel.queue_free()
		return
	_band_panel = CenterContainer.new()
	_band_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_band_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_band_panel.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			_band_panel.queue_free())
	add_child(_band_panel)
	if not GameManager.band_changed.is_connected(_on_band_changed):
		GameManager.band_changed.connect(_on_band_changed)
	if not GameManager.villagers_changed.is_connected(_on_band_changed):
		GameManager.villagers_changed.connect(_on_band_changed)
	_fill_band_panel()


## The band or villager list changed: refills the band panel if open.
func _on_band_changed() -> void:
	if is_instance_valid(_band_panel):
		_fill_band_panel()


## Fills the band panel: the bag, each follower (state, house, carried load) and the order buttons (follow, wait, attack target, stand down, friendly fire).
func _fill_band_panel() -> void:
	for c in _band_panel.get_children():
		c.queue_free()
	var panel := PanelContainer.new()
	_reg_panel(panel, 0.94, 16.0, 14.0, 2, 10)
	panel.custom_minimum_size = Vector2(460, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_band_panel.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := _make_label("%s · Rombongan" % GameManager.player_name, 16, Color("#facc15"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "Tutup [R]"
	_reg_btn(close)
	close.pressed.connect(func() -> void: _band_panel.queue_free())
	head.add_child(close)

	# --- Bag ---
	box.add_child(_make_label("Tasmu  %d/%d" % [GameManager.load_of(GameManager.bag), GameManager.bag_capacity()], 13, Color("#e7e5e4")))
	box.add_child(_bag_grid(GameManager.bag, "Kosong. Hasil memungut, menebang, dan berburu masuk ke sini."))
	var hint := _make_label("Isi tas tersimpan sendiri ke stok desa saat kamu berdiri di dekat api unggun, tenda, lumbung, atau desamu. Bahan dibayar dari stok desa dulu, lalu dari tas.", 10, Color("#a8a29e"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	box.add_child(HSeparator.new())

	# --- Followers ---
	var folk: Array[Node2D] = GameManager.followers()
	box.add_child(_make_label("Pengikut  %d   ·   rombongan %d orang" % [folk.size(), GameManager.band_size()], 13, Color("#e7e5e4")))
	if folk.is_empty():
		box.add_child(_make_label("Belum ada. Ajak orang bergabung lewat percakapan [E].", 11, Color("#a8a29e")))
	for n in folk:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		var nm := _make_label(str(n.get("npc_name")), 12, Color("#fde68a"))
		nm.custom_minimum_size = Vector2(110, 0)
		row.add_child(nm)
		var state: String = "Terluka" if n.get("is_wounded") == true else ("Mengikuti" if n.call("is_following") == true else ("Menunggu" if GameManager.band_order(n) == "wait" else "Di desa"))
		var st := _make_label(state, 11, Color("#d6d3d1"))
		st.custom_minimum_size = Vector2(70, 0)
		row.add_child(st)
		var home := _make_label("Punya rumah" if GameManager.house_of(n) != null else "Belum punya rumah", 11, Color("#86efac") if GameManager.house_of(n) != null else Color("#fca5a5"))
		home.custom_minimum_size = Vector2(110, 0)
		row.add_child(home)
		row.add_child(_make_label("Bawaan %d/%d" % [GameManager.load_of(GameManager.npc_bag(n)), int(GameManager.inventory_rules()["npc_bag_capacity"])], 11, Color("#d6d3d1")))
	box.add_child(HSeparator.new())

	# --- Orders ---
	box.add_child(_make_label("Perintah", 13, Color("#e7e5e4")))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	var has_folk: bool = not folk.is_empty()
	_band_button(grid, "Ikuti Aku", has_folk, func() -> void:
		GameManager.order_band("follow" if GameManager.settled else "")
		_show_toast_notification("Pengikut mengikutimu."))
	_band_button(grid, "Tunggu di Sini", has_folk, func() -> void:
		GameManager.order_band("wait")
		_show_toast_notification("Pengikut menunggu di tempat mereka berdiri."))
	_band_button(grid, "Serang Sasaran…", has_folk, func() -> void:
		GameManager.band_target_mode = true
		_band_panel.queue_free()
		_show_toast_notification("Klik hewan yang harus diserang pengikut. Klik kanan atau Esc untuk batal."))
	_band_button(grid, "Hentikan Serangan", has_folk, func() -> void:
		GameManager.order_stand_down()
		_show_toast_notification("Pengikut berhenti bertarung."))
	_band_button(grid, "Friendly Fire: %s" % ("NYALA" if GameManager.friendly_fire else "MATI"), true, func() -> void:
		GameManager.friendly_fire = not GameManager.friendly_fire
		_show_toast_notification("Friendly fire %s: %s" % ["nyala" if GameManager.friendly_fire else "mati",
			"ayunanmu bisa melukai pengikut dan wargamu." if GameManager.friendly_fire else "ayunanmu tidak mengenai pengikut dan wargamu."])
		_fill_band_panel())


## Adds a themed button [param text] to [param parent], calling [param on_press].
func _band_button(parent: Control, text: String, enabled: bool, on_press: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(210, 30)
	b.add_theme_font_size_override("font_size", 12)
	_reg_btn(b)
	b.pressed.connect(on_press)
	parent.add_child(b)


## Icon-and-count cells for [param items] (resource -> amount); [param empty_text] when none.
func _bag_grid(items: Dictionary, empty_text: String) -> Control:
	if items.is_empty():
		return _make_label(empty_text, 11, Color("#a8a29e"))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	for rid in GameManager.resource_ids():
		if int(items.get(rid, 0)) <= 0:
			continue
		var lbl: Label = _buat_badge_resource(flow, "icon_" + rid, GameManager.resource_name(rid))
		lbl.text = "%d %s" % [int(items[rid]), GameManager.resource_name(rid)]
	return flow


# ============================== MARKET ==============================
## Opens the market panel for [param market] (a "pasar" building, or a merchant villager).
func open_market(market: Node) -> void:
	if is_instance_valid(_market_panel):
		_market_panel.queue_free()
	_market_node = market
	_market_panel = CenterContainer.new()
	_market_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_market_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_market_panel)
	_fill_market_panel()


## Fills the market panel: coin count, rules note, and one row per tradeable good with sell / buy buttons at the current prices (GameManager.market_*).
func _fill_market_panel() -> void:
	for c in _market_panel.get_children():
		c.queue_free()
	var panel := PanelContainer.new()
	_reg_panel(panel, 0.95, 16.0, 14.0, 2, 10)
	panel.custom_minimum_size = Vector2(520, 0)
	_market_panel.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var vid: String = GameManager._market_village(_market_node)
	var where: String = "Pasar Desa %s" % str((VillageDiplomacyManager.villages.get(vid, {}) as Dictionary).get("village_name", "")) if vid != "" else "Pasar"
	var title := _make_label(where, 16, Color("#facc15"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var coin_lbl: Label = _buat_badge_resource(head, "icon_koin", "Koinmu")
	coin_lbl.text = "%d koin" % GameManager.get_resource("koin")
	var close := Button.new()
	close.text = "Tutup [Esc]"
	_reg_btn(close)
	close.pressed.connect(func() -> void: _market_panel.queue_free())
	head.add_child(close)
	var lot: int = int(GameManager.market_rules().get("lot", 10))
	var note: String = "Jual dan beli per %d. Barang diambil dari stok desa, lalu dari tas." % lot
	var mb: float = GameManager.merchant_bonus()
	if mb > 0.0:
		note += "  Pedagangmu menawar %d%% lebih baik." % int(round(mb * 100.0))
	var hint := _make_label(note, 10, Color("#a8a29e"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	box.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	for h in ["Barang", "Punya", "", "", ""]:
		grid.add_child(_make_label(h, 11, Color("#a8a29e")))
	var spec: String = str((VillageDiplomacyManager.villages.get(vid, {}) as Dictionary).get("specialty", "")) if vid != "" else ""
	for rid in GameManager.market_goods():
		var nm: Label = _buat_badge_resource(grid, "icon_" + rid, GameManager.resource_name(rid))
		nm.text = GameManager.resource_name(rid)
		nm.custom_minimum_size = Vector2(110, 0)
		grid.add_child(_make_label(str(GameManager.get_resource(rid)), 12, Color("#e7e5e4")))
		var sell_p: int = GameManager.market_price(rid, true, _market_node)
		var buy_p: int = GameManager.market_price(rid, false, _market_node)
		_market_button(grid, "Jual %d → +%d koin" % [lot, sell_p], GameManager.get_resource(rid) >= lot, rid, true)
		_market_button(grid, "Beli %d ← %d koin" % [lot, buy_p], GameManager.get_resource("koin") >= buy_p, rid, false)
		grid.add_child(_make_label("Khas desa ini: lebih murah" if rid == spec else "", 10, Color("#86efac")))


## A sell/buy button for good [param rid]; pressing it trades one lot via GameManager.market_trade() and toasts the result.
func _market_button(parent: Control, text: String, enabled: bool, rid: String, selling: bool) -> void:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(150, 24)
	b.add_theme_font_size_override("font_size", 11)
	_reg_btn(b)
	b.pressed.connect(func() -> void:
		var r: Dictionary = GameManager.market_trade(rid, selling, _market_node)
		_show_toast_notification(str(r["msg"]))
		_fill_market_panel())
	parent.add_child(b)
