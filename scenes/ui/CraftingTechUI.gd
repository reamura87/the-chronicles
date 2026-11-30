extends CanvasLayer

# ==============================================================================
# UI CRAFTING & TECHNOLOGY
#  [C] Crafting  : tab Perkakas | Senjata | Pelindung | Bangunan
#  [T] Teknologi : layar pohon teknologi (TechTreeScreen), tombol Upgrade Zaman, tombol DEBUG
#  [F8] debug buka semua tech   [F9] debug naik zaman (hanya build debug)
# Layout dirancang untuk viewport 960x540.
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

var _craft_panel: PanelContainer
var _tech_panel: PanelContainer
var _craft_lists: Dictionary = {}
var _tech_tree: TechTreeScreen
var _tech_header: Label
var _era_label: Label
var _gear_label: Label
var _toast_label: Label
var _toast_tween: Tween
var _upgrade_era_btn: Button
var _upgrade_era_alt_btn: Button   # naik zaman lewat jalur lokal (tanpa resource unik)
var _era_info: RichTextLabel       # daftar syarat jalur standar (riset + sumber daya, punya/butuh)
var _era_info_alt: RichTextLabel   # daftar syarat jalur lokal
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

	# ---------- Panel Crafting ----------
	_craft_panel = PanelContainer.new()
	_craft_panel.custom_minimum_size = Vector2(560, 350)
	_craft_panel.add_theme_stylebox_override("panel", _style(C_PANEL, C_CRAFT, 10, 3))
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

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c_vbox.add_child(tabs)
	for pair in [["tools", "🪓 Perkakas"], ["weapons", "⚔ Senjata"], ["armor", "🛡 Pelindung"], ["buildings", "🏠 Bangunan"]]:
		var vb: VBoxContainer = _make_scroll()
		var sc: ScrollContainer = vb.get_meta("scroll")
		sc.name = str(pair[1])
		tabs.add_child(sc)
		_craft_lists[str(pair[0])] = vb

	var c_hint := Label.new()
	c_hint.text = "[C] tutup  •  Chief lemah: tanpa alat hanya bisa memetik berry, memungut dahan & kerikil."
	c_hint.add_theme_font_size_override("font_size", 11)
	c_hint.modulate = Color(1, 1, 1, 0.65)
	c_vbox.add_child(c_hint)

	# ---------- Panel Teknologi (layar pohon teknologi) ----------
	_tech_panel = PanelContainer.new()
	_tech_panel.add_theme_stylebox_override("panel", _style(C_PANEL, C_TECH, 10, 3))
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

	var t_title := Label.new()
	t_title.text = "🔬  TEKNOLOGI & ZAMAN   —   [T] / [Esc] tutup"
	t_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_title.add_theme_font_size_override("font_size", 14)
	t_title.add_theme_color_override("font_color", C_TECH)
	t_vbox.add_child(t_title)

	_tech_header = Label.new()
	_tech_header.clip_text = true
	_tech_header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_tech_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tech_header.add_theme_font_size_override("font_size", 11)
	_tech_header.modulate = Color(1, 1, 1, 0.8)
	t_vbox.add_child(_tech_header)

	_tech_tree = TechTreeScreen.new()
	_tech_tree.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	t_vbox.add_child(_tech_tree)

	# Dua tombol naik zaman sebaris supaya panel tidak bertambah tinggi.
	var era_row := HBoxContainer.new()
	era_row.add_theme_constant_override("separation", 6)
	t_vbox.add_child(era_row)

	_upgrade_era_btn = Button.new()
	_upgrade_era_btn.custom_minimum_size = Vector2(0, 28)
	_upgrade_era_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upgrade_era_btn.clip_text = true
	_upgrade_era_btn.pressed.connect(func() -> void:
		var s := _get_sys()
		if s != null:
			s.upgrade_era()
	)
	era_row.add_child(_upgrade_era_btn)

	_upgrade_era_alt_btn = Button.new()
	_upgrade_era_alt_btn.custom_minimum_size = Vector2(0, 28)
	_upgrade_era_alt_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upgrade_era_alt_btn.clip_text = true
	_upgrade_era_alt_btn.visible = false
	_upgrade_era_alt_btn.pressed.connect(func() -> void:
		var s := _get_sys()
		if s != null:
			s.upgrade_era("lokal")
	)
	era_row.add_child(_upgrade_era_alt_btn)

	# Syarat tiap jalan, satu baris per riset dan per sumber daya: jalan yang terkunci
	# menyebut persis apa yang kurang (teks tombol saja terpotong).
	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 6)
	t_vbox.add_child(info_row)
	_era_info = _make_era_info()
	info_row.add_child(_era_info)
	_era_info_alt = _make_era_info()
	info_row.add_child(_era_info_alt)

	_debug_box = HFlowContainer.new()
	_debug_box.add_theme_constant_override("h_separation", 6)
	_debug_box.add_theme_constant_override("v_separation", 4)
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
func _row(info_text: String, buttons: Array, dim: bool = false) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(C_ROW_LOCK if dim else C_ROW, C_LINE, 6, 1))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	pc.add_child(h)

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

func _refresh_craft(sys: Node) -> void:
	_fill_craft_tab(sys, "tools", ["axe", "pickaxe"], "Alat dipilih otomatis (yang terkuat) saat menebang/menambang. Kekuatan lebih tinggi = kerja lebih cepat & bisa material lebih keras.")
	_fill_craft_tab(sys, "weapons", ["weapon"], "Tangan kosong hanya 1 damage. Senjata aus tiap serangan mengenai musuh.")
	_fill_craft_tab(sys, "armor", ["armor"], "Pelindung mengurangi damage yang diterima, tapi aus tiap terkena serangan.")
	_fill_buildings_tab(sys)

func _fill_craft_tab(sys: Node, key: String, cats: Array, hint: String) -> void:
	var box: VBoxContainer = _craft_lists[key]
	_clear(box)
	box.add_child(_hint_label(hint))
	var shown: int = 0
	for r in sys.CRAFTING_RECIPES:
		if not (str(r["category"]) in cats):
			continue
		if int(r["req_era"]) > sys.current_era:
			continue   # belum "ditemukan"
		shown += 1
		var id: String = str(r["id"])
		var stat: String = sys.get_recipe_stat_text(r)
		var req_tech: String = str(r["req_tech"])
		if req_tech != "" and not sys.is_tech_unlocked(req_tech):
			box.add_child(_row("🔒 %s\n%s\nButuh riset: %s [T]" % [r["name"], stat, sys.get_tech_name(req_tech)],
				[{"text": "Terkunci", "disabled": true}], true))
			continue
		var dur: int = int(sys.tool_durabilities.get(id, 0))
		var info: String = "%s  (%s)\n%s%s\n%s" % [r["name"], _format_cost(r["cost"]), stat, ("  •  Dimiliki: %d" % dur) if dur > 0 else "", r["desc"]]
		var btns: Array = []
		var chk: Dictionary = sys.can_craft(id)
		if dur > 0:
			var eq: bool = sys.is_equipped(id)
			btns.append({"text": "Terpakai ✓" if eq else "Pakai", "disabled": eq, "cb": func() -> void: sys.equip_item(id)})
			btns.append({"text": "Buat Ulang", "disabled": not chk["ok"], "cb": func() -> void: sys.craft_item(id)})
		else:
			btns.append({"text": "Buat" if chk["ok"] else str(chk["reason"]), "disabled": not chk["ok"], "cb": func() -> void: sys.craft_item(id)})
		box.add_child(_row(info, btns))
	if shown == 0:
		box.add_child(_hint_label("Belum ada resep di kategori ini. Naiklah zaman untuk menemukan yang baru."))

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
	_tech_header.modulate = Color(1, 1, 1, 0.8)
	var era_idx: int = sys.current_era
	_tech_header.text = "Zaman saat ini: %s — %s   (★ = syarat naik zaman)" % [sys.get_era_name(era_idx), str(sys.ERAS[era_idx]["desc"])]
	_tech_tree.visible = true
	_tech_tree.setup(sys)
	_tech_tree.refresh()

	# Tombol upgrade zaman
	_upgrade_era_alt_btn.visible = false
	_era_info.visible = false
	_era_info_alt.visible = false
	if era_idx >= sys.ERAS.size() - 1:
		_upgrade_era_btn.text = "Zaman Tertinggi Tercapai (%s)" % sys.get_era_name(era_idx)
		_upgrade_era_btn.disabled = true
		_upgrade_era_btn.tooltip_text = _upgrade_era_btn.text
	else:
		var next_name: String = sys.get_era_name(era_idx + 1)
		var two_roads: bool = sys.has_era_alt_path()
		var up: Dictionary = sys.can_upgrade_era()
		_upgrade_era_btn.disabled = not up["ok"]
		# Short button texts (a long text is clipped): the full list of what is met and what
		# is missing sits under the buttons and in the tooltip.
		var std_title: String = "Jalur Logam" if two_roads else "Naik zaman"
		if up["ok"]:
			_upgrade_era_btn.text = "⬆ %s ke %s" % [std_title, next_name.to_upper()]
		else:
			_upgrade_era_btn.text = "🔒 %s ke %s" % [std_title, next_name]
		var std_lines: Array[Dictionary] = sys.get_era_upgrade_checklist()
		_era_info.text = _road_info_bbcode(std_lines)
		_era_info.visible = true
		_upgrade_era_btn.tooltip_text = _road_info_plain("%s ke %s" % [std_title, next_name], std_lines)
		# Jalur lokal: biaya tanpa resource unik (hanya bila zaman ini punya dua jalan)
		if two_roads:
			var alt_up: Dictionary = sys.can_upgrade_era("lokal")
			_upgrade_era_alt_btn.visible = true
			_upgrade_era_alt_btn.disabled = not alt_up["ok"]
			if alt_up["ok"]:
				_upgrade_era_alt_btn.text = "⬆ Jalur Lokal ke %s" % next_name.to_upper()
			else:
				_upgrade_era_alt_btn.text = "🔒 Jalur Lokal ke %s" % next_name
			var alt_lines: Array[Dictionary] = sys.get_era_upgrade_checklist("lokal")
			_era_info_alt.text = _road_info_bbcode(alt_lines)
			_era_info_alt.visible = true
			_upgrade_era_alt_btn.tooltip_text = _road_info_plain("Jalur Lokal ke %s" % next_name, alt_lines)
	_debug_box.visible = sys.is_debug()

# ==============================================================================
# UTIL
# ==============================================================================
func _make_era_info() -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("normal_font_size", 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	return l

## Two compact lines for one road: the researches and the resources, each item marked ✔ (met,
## green) or ✘ (missing, red). The button names the road, so there is no title.
func _road_info_bbcode(lines: Array[Dictionary]) -> String:
	var groups: Dictionary = {"riset": [], "sumber": []}
	for l in lines:
		var ok: bool = bool(l["ok"])
		(groups[str(l["kind"])] as Array).append("[color=%s]%s %s[/color]" % ["#86efac" if ok else "#fca5a5", "✔" if ok else "✘", str(l["text"])])
	var out: Array[String] = []
	if not (groups["riset"] as Array).is_empty():
		out.append("Riset: " + "  ·  ".join(PackedStringArray(groups["riset"])))
	if not (groups["sumber"] as Array).is_empty():
		out.append("Sumber daya: " + "  ·  ".join(PackedStringArray(groups["sumber"])))
	return "
".join(PackedStringArray(out))

func _road_info_plain(title: String, lines: Array[Dictionary]) -> String:
	var s: String = title
	for l in lines:
		s += "
%s %s%s" % ["✔" if bool(l["ok"]) else "✘", "Riset: " if str(l["kind"]) == "riset" else "", str(l["text"])]
	return s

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
	for key in _craft_lists.keys():
		var box: VBoxContainer = _craft_lists[key]
		_clear(box)
		box.add_child(_hint_label("⚠ " + msg))
	_upgrade_era_btn.text = "Sistem teknologi belum siap"
	_upgrade_era_btn.disabled = true
	_upgrade_era_alt_btn.visible = false
	_era_info.visible = false
	_era_info_alt.visible = false
	_debug_box.visible = false
