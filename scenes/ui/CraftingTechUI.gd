extends CanvasLayer

# ==============================================================================
# UI CRAFTING & TECHNOLOGY   (versi ringkas)
#  [C] Crafting  : tab Perkakas | Senjata | Pelindung | Bangunan  (hanya tab terbuka yang dibangun)
#  [T] Teknologi : pohon teknologi (TechTreeScreen) + panel naik zaman ringkas (EraRoadsPanel)
#  [F8] debug buka semua tech   [F9] debug naik zaman (hanya build debug; tombol 🐞 melipat panel debug)
# Layout dirancang untuk viewport 960x540.
#
# Perubahan efisiensi:
#  - Header satu baris (judul + zaman + legenda) menggantikan dua baris.
#  - Dua panel "Jalur Logam/Lokal" + dua tombol + dua daftar syarat diganti satu EraRoadsPanel
#    (~60 px, dulu ~170 px; syarat riset tidak lagi ditulis dua kali).
#  - Tombol debug dilipat di balik 🐞 (tertutup secara default).
#  - Tab crafting hanya dibangun ulang untuk tab yang sedang terbuka.
#  - Tooltip bawaan dikecilkan (font 11, latar gelap) lewat theme pada panel; sebelumnya
#    memakai ukuran font bawaan sehingga menutupi pohon teknologi.
# ==============================================================================

const C_PANEL := Color("#1a1f2b")
const C_ROW := Color("#242b3a")
const C_ROW_LOCK := Color("#1b1e27")
const C_LINE := Color("#3b4358")
const C_CRAFT := Color("#fbbf24")
const C_TECH := Color("#38bdf8")
const C_DEBUG := Color("#f87171")
## Canvas layer while no panel is open (below the HUD, layer 20).
const LAYER_IDLE: int = 15
## Canvas layer while a panel is open: above the HUD (20) and the village compass (19),
## so HUD bars do not cover the tech tree headers or the crafting list.
const LAYER_PANEL_OPEN: int = 21
const TECH_PANEL_TOP: float = 6.0   # jarak panel pohon teknologi dari tepi atas viewport
const CRAFT_TAB_KEYS: Array[String] = ["tools", "weapons", "armor", "buildings"]

var _craft_panel: PanelContainer
var _craft_tabs: TabContainer
var _tech_panel: PanelContainer
var _craft_lists: Dictionary = {}
var _tech_tree: TechTreeScreen
var _roads_panel: EraRoadsPanel
var _tech_header: Label
var _era_label: Label
var _gear_label: Label
var _toast_label: Label
var _toast_tween: Tween
var _debug_toggle: Button
var _debug_open: bool = false
var _debug_box: HFlowContainer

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

func _on_resources_changed() -> void:
	if _craft_panel.visible or _tech_panel.visible:
		_refresh_all()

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

func is_panel_open() -> bool:
	return _craft_panel.visible or _tech_panel.visible

func toggle_craft_mode() -> void:
	_craft_panel.visible = not _craft_panel.visible
	if _craft_panel.visible:
		_tech_panel.visible = false
	_sync_layer()
	_refresh_all()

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

## Tooltip bawaan Godot memakai font besar; theme ini mengecilkannya untuk semua kontrol di bawah panel.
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

func _center(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
	c.offset_top += 14.0
	c.offset_bottom += 14.0

func _outlined_label(color: Color, size: int = 13) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_font_size_override("font_size", size)
	return l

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

func _build_ui() -> void:
	# ---------- Bilah bawah ----------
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

	# ---------- Panel Crafting ----------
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
	c_title.text = "⚒  CRAFTING PERKAKAS & SENJATA"
	c_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_title.add_theme_color_override("font_color", C_CRAFT)
	c_vbox.add_child(c_title)

	_craft_tabs = TabContainer.new()
	_craft_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c_vbox.add_child(_craft_tabs)
	for pair in [["tools", "🪓 Perkakas"], ["weapons", "⚔ Senjata"], ["armor", "🛡 Pelindung"], ["buildings", "🏠 Bangunan"]]:
		var vb: VBoxContainer = _make_scroll()
		var sc: ScrollContainer = vb.get_meta("scroll")
		sc.name = str(pair[1])
		_craft_tabs.add_child(sc)
		_craft_lists[str(pair[0])] = vb
	# Dihubungkan setelah semua tab ada; tab baru dibangun saat dibuka
	_craft_tabs.tab_changed.connect(func(_i: int) -> void:
		if _craft_panel.visible:
			_refresh_all()
	)

	var c_hint := Label.new()
	c_hint.text = "[C] tutup  •  Chief lemah: tanpa alat hanya bisa memetik berry, memungut dahan & kerikil."
	c_hint.add_theme_font_size_override("font_size", 11)
	c_hint.modulate = Color(1, 1, 1, 0.65)
	c_vbox.add_child(c_hint)

	# ---------- Panel Teknologi ----------
	_tech_panel = PanelContainer.new()
	_tech_panel.add_theme_stylebox_override("panel", _style(C_PANEL, C_TECH, 10, 3))
	_tech_panel.theme = tooltip_theme
	_tech_panel.visible = false
	# Menempel di atas layar (pohon cukup tinggi); bilah bawah tetap terlihat.
	_tech_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_tech_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tech_panel.grow_vertical = Control.GROW_DIRECTION_END
	_tech_panel.offset_top = TECH_PANEL_TOP
	_tech_panel.offset_bottom = TECH_PANEL_TOP
	add_child(_tech_panel)

	var t_vbox := VBoxContainer.new()
	t_vbox.add_theme_constant_override("separation", 4)
	_tech_panel.add_child(t_vbox)

	# Satu baris: judul + zaman + legenda; tombol 🐞 di ujung kanan (hanya build debug)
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
	_debug_toggle.text = "🐞"
	_debug_toggle.toggle_mode = true
	_debug_toggle.custom_minimum_size = Vector2(28, 22)
	_debug_toggle.add_theme_font_size_override("font_size", 11)
	_debug_toggle.visible = false
	_debug_toggle.toggled.connect(func(on: bool) -> void:
		_debug_open = on
		_debug_box.visible = on
	)
	title_row.add_child(_debug_toggle)

	_tech_tree = TechTreeScreen.new()
	_tech_tree.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	t_vbox.add_child(_tech_tree)

	# Panel naik zaman ringkas: syarat riset sekali, dua jalur sebagai kartu bersisian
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
	var debug_defs: Array = [
		["🐞 Buka Semua Tech [F8]", "debug_unlock_all_techs"],
		["🐞 Naik Zaman Gratis [F9]", "debug_force_upgrade_era"],
		["🐞 +100 Resource", "debug_grant_resources"],
		["🐞 Beri Semua Alat", "debug_give_all_gear"],
		["🐞 Reset Progress", "debug_reset_progress"]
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

	# Toast di atas semua panel supaya alasan "tidak bisa diteliti" tetap terbaca.
	move_child(_toast_label, get_child_count() - 1)

# ==============================================================================
# ROW HELPER
# ==============================================================================
# buttons: Array of {text, disabled, cb (Callable, opsional)}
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

func _clear(box: Control) -> void:
	for ch in box.get_children():
		box.remove_child(ch)
		ch.queue_free()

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
func _refresh_all() -> void:
	var problem: String = _diagnose()
	if problem != "":
		_show_problem(problem)
		return
	var sys := _get_sys()
	_era_label.text = "[%s]" % sys.get_era_name(sys.current_era)
	_gear_label.text = "⛏ %s  ⚔ %s  🛡 %s" % [sys.get_item_label(sys.equipped_tool), sys.get_item_label(sys.equipped_weapon), sys.get_item_label(sys.equipped_armor)]
	if _craft_panel.visible:
		_refresh_craft(sys)
	if _tech_panel.visible:
		_refresh_tech(sys)

# Hanya tab yang sedang terbuka yang dibangun ulang.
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

func _fill_craft_tab(sys: Node, key: String, cats: Array, hint: String) -> void:
	var box: VBoxContainer = _craft_lists[key]
	_clear(box)
	box.add_child(_hint_label(hint))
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
		box.add_child(_row("🔒 %s\n%s" % [r["name"], stat],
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
		var status: String = ("🔒 " + reason) if locked else "✅ Terbuka"
		var kind: String = "Rumah" if str(b.get("kategori", "")) == "rumah" else "Fasilitas"
		box.add_child(_row("%s %s  (%s)\n%s • %s" % ["🏠" if kind == "Rumah" else "🏗", b.get("nama", b_id), _format_cost(b.get("cost", {})), kind, status], [], locked))

func _refresh_tech(sys: Node) -> void:
	_tech_header.modulate = Color.WHITE
	_tech_header.text = "🔬 TEKNOLOGI — %s     ★ syarat naik zaman     [T]/[Esc] tutup" % sys.get_era_name(sys.current_era)
	_tech_tree.visible = true
	_tech_tree.setup(sys)
	_tech_tree.refresh()

	_roads_panel.visible = true
	_roads_panel.setup(sys)
	_roads_panel.refresh()

	var dbg: bool = sys.is_debug()
	_debug_toggle.visible = dbg
	_debug_box.visible = dbg and _debug_open

# ==============================================================================
# UTIL
# ==============================================================================
func _format_cost(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k in cost.keys():
		parts.append("%d %s" % [int(cost[k]), str(k).capitalize()])
	return ", ".join(parts)

func _show_toast(msg: String, col: Color) -> void:
	_toast_label.text = msg
	_toast_label.modulate = col
	_toast_label.visible = true
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = _toast_label.create_tween()
	_toast_tween.tween_interval(3.2)
	_toast_tween.tween_callback(func() -> void: _toast_label.visible = false)

var _sys_cache: Node = null

const SYSTEM_SCRIPT_PATHS: Array[String] = [
	"res://autoload/survival_tech_system.gd", "res://scripts/survival_tech_system.gd",
	"res://systems/survival_tech_system.gd", "res://survival_tech_system.gd"
]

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

# Jika SurvivalTechSystem belum terdaftar sebagai Autoload, buat otomatis dari file skripnya
# (dicari di folder yang sama dengan UI ini, lalu path umum). Tetap disarankan memakai Autoload.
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

# Mengembalikan "" jika semua siap, selain itu penjelasan masalahnya (ditampilkan di panel).
func _diagnose() -> String:
	if not GameManager.has_method("has_resources") or not GameManager.has_method("get_building_lock_reason"):
		return "game_manager.gd masih versi LAMA. Ganti dengan game_manager.gd terbaru (butuh has_resources, spend_resource, get_building_lock_reason)."
	var sys: Node = _get_sys()
	if sys == null:
		return "SurvivalTechSystem tidak ditemukan. Daftarkan survival_tech_system.gd di Project > Project Settings > Globals (Autoload) dengan nama SurvivalTechSystem."
	if not sys.has_method("get_era_name") or not sys.has_signal("state_changed"):
		return "survival_tech_system.gd masih versi LAMA. Ganti dengan survival_tech_system.gd terbaru, lalu jalankan ulang game."
	return ""

func _show_problem(msg: String) -> void:
	var col := Color("#f87171")
	_tech_header.text = "⚠ " + msg
	_tech_header.modulate = col
	_tech_tree.visible = false
	_roads_panel.visible = false
	for key in _craft_lists.keys():
		var box: VBoxContainer = _craft_lists[key]
		_clear(box)
		box.add_child(_hint_label("⚠ " + msg))
	_debug_toggle.visible = false
	_debug_box.visible = false
