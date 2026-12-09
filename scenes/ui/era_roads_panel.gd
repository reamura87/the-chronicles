class_name EraRoadsPanel
extends PanelContainer

# ==============================================================================
# PANEL "NAIK ZAMAN" RINGKAS
# ------------------------------------------------------------------------------
# Pengganti dua panel besar "Jalur Logam ke ..." dan "Jalur Lokal ke ...".
#
# Mengapa lebih efisien:
#  - Syarat riset hanya ditampilkan SEKALI (dulu diulang di kedua jalur). Bila semua
#    sudah terpenuhi cukup satu chip "✔ Riset 3/3"; bila belum, hanya yang KURANG tampil.
#  - Tiap jalur = satu kartu: judul, chip biaya beserta ikon (hijau = cukup, merah = kurang),
#    dan satu tombol. Tinggi total ~60 px (dulu ~170 px).
#  - Tanpa tooltip bawaan Godot (itulah kotak teks raksasa yang menutupi pohon teknologi):
#    semua informasi sudah terlihat langsung di kartu.
#  - Tidak membangun ulang UI saat tersembunyi atau saat data tidak berubah.
#
# PAKAI (di skrip layar teknologi Anda, tempat panel jalur dibuat):
#     var roads := EraRoadsPanel.new()
#     roads.setup(sys)                                  # sys = SurvivalTechSystem
#     roads.upgrade_requested.connect(func(path: String) -> void: sys.upgrade_era(path))
#     parent_container.add_child(roads)
#   Tidak perlu memanggil refresh(): panel mendengar SurvivalTechSystem.state_changed,
#   GameManager.resources_changed dan GameManager.era_upgraded sendiri.
# ==============================================================================

signal upgrade_requested(path: String)

const ROAD_DEFS: Array[Dictionary] = [
	{"id": "logam", "icon": "🔩", "name": "Jalur Logam"},
	{"id": "lokal", "icon": "🪨", "name": "Jalur Lokal"}
]
const BASIC_RESOURCES: Array[String] = ["kayu", "makanan", "batu"]
const C_OK: Color = Color("#4ade80")
const C_BAD: Color = Color("#f87171")
const C_MUTED: Color = Color("#9ca3af")
const C_CARD_BG: Color = Color(0.10, 0.12, 0.17, 0.95)
const C_CARD_EDGE: Color = Color("#3b4358")

var _sys: Node = null
var _body: VBoxContainer = null
var _sig: String = ""
var _dirty: bool = true

func _init() -> void:
	add_theme_stylebox_override("panel", UIStyle.box(Color(0.07, 0.09, 0.13, 0.92), C_CARD_EDGE, 1, 8, 8.0, 6.0))
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 5)
	add_child(_body)
	visibility_changed.connect(_on_visibility_changed)

## Menghubungkan panel ke SurvivalTechSystem. Aman dipanggil berulang dengan sistem yang sama.
func setup(sys: Node) -> void:
	if sys == null or sys == _sys:
		return
	_sys = sys
	sys.state_changed.connect(refresh)
	GameManager.resources_changed.connect(refresh)
	GameManager.era_upgraded.connect(refresh)
	_dirty = true
	refresh()

## Membangun ulang hanya bila terlihat DAN datanya berubah.
func refresh() -> void:
	if _sys == null:
		return
	if not is_visible_in_tree():
		_dirty = true
		return
	var sig: String = _signature()
	if sig == _sig and not _dirty:
		return
	_sig = sig
	_dirty = false
	_rebuild()

func _on_visibility_changed() -> void:
	if is_visible_in_tree() and _dirty:
		refresh()

# Ringkasan keadaan: berubah hanya bila gerbang riset / jumlah resource yang relevan berubah.
func _signature() -> String:
	var era: int = int(_sys.current_era)
	var parts: Array[String] = [str(era)]
	if era >= _sys.ERAS.size() - 1:
		return parts[0]
	for id in _sys.ERAS[era]["req_techs"]:
		parts.append("1" if _sys.is_gate_met(str(id)) else "0")
	for def in ROAD_DEFS:
		var p: String = str(def["id"])
		if p == "lokal" and not _sys.has_era_alt_path():
			continue
		var cost: Dictionary = _sys.get_era_upgrade_cost(p)
		for k in cost.keys():
			parts.append("%s%d/%d" % [str(k), GameManager.get_resource(str(k)), int(cost[k])])
	return "|".join(PackedStringArray(parts))

func _rebuild() -> void:
	for ch in _body.get_children():
		_body.remove_child(ch)
		ch.queue_free()
	var era: int = int(_sys.current_era)
	if era >= _sys.ERAS.size() - 1:
		_body.add_child(UIStyle.make_label("👑 Zaman tertinggi tercapai", 12, UIStyle.GOLD))
		return

	_body.add_child(_build_header(era))

	var roads := HBoxContainer.new()
	roads.add_theme_constant_override("separation", 6)
	_body.add_child(roads)
	for def in ROAD_DEFS:
		var p: String = str(def["id"])
		if p == "lokal" and not _sys.has_era_alt_path():
			continue
		roads.add_child(_build_road_card(p, str(def["icon"]), str(def["name"])))

# Satu baris: "⬆ Menuju <zaman>" + status riset (hanya yang kurang yang dirinci).
func _build_header(era: int) -> Control:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 3)
	row.add_child(UIStyle.make_label("⬆ Menuju %s" % _sys.get_era_name(era + 1), 12, UIStyle.GOLD))
	var gates: Array = _sys.ERAS[era]["req_techs"]
	var missing: Array[String] = []
	for id in gates:
		if not _sys.is_gate_met(str(id)):
			missing.append(_gate_label(str(id)))
	if missing.is_empty():
		row.add_child(UIStyle.pill("✔ Riset %d/%d" % [gates.size(), gates.size()], C_OK, 11))
	else:
		row.add_child(UIStyle.make_label("Riset belum:", 11, C_MUTED))
		for m in missing:
			row.add_child(UIStyle.pill("✗ " + m, C_BAD, 11))
	return row

# Nama gerbang beserta alternatifnya, mis. "Metalurgi Perunggu / Kerajinan Batu Hitam".
func _gate_label(tech_id: String) -> String:
	var names: Array[String] = [_sys.get_tech_name(tech_id)]
	for alt_id in _sys.get_alternatives_for(tech_id):
		names.append(_sys.get_tech_name(alt_id))
	return " / ".join(PackedStringArray(names))

func _build_road_card(path: String, icon: String, title: String) -> Control:
	var chk: Dictionary = _sys.can_upgrade_era(path)
	var ok: bool = bool(chk["ok"])

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UIStyle.box(C_CARD_BG, UIStyle.GOLD if ok else C_CARD_EDGE, 2 if ok else 1, 7, 8.0, 5.0))

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	card.add_child(h)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	h.add_child(col)
	col.add_child(UIStyle.make_label("%s %s" % [icon, title], 12, UIStyle.CREAM))

	var costs := HFlowContainer.new()
	costs.add_theme_constant_override("h_separation", 10)
	costs.add_theme_constant_override("v_separation", 2)
	col.add_child(costs)
	var cost: Dictionary = _sys.get_era_upgrade_cost(path)
	for k in cost.keys():
		costs.add_child(_res_chip(str(k), GameManager.get_resource(str(k)), int(cost[k])))

	var btn := Button.new()
	btn.text = "⬆ Naik"
	btn.disabled = not ok
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UIStyle.style_button(btn, "primary" if ok else "secondary", 12, true)
	btn.pressed.connect(func() -> void: upgrade_requested.emit(path))
	h.add_child(btn)
	return card

# Ikon + angka "punya/butuh" (hijau cukup, merah kurang). Resource unik juga diberi nama.
func _res_chip(res_id: String, have: int, need: int) -> Control:
	var ok: bool = have >= need
	var chip := HBoxContainer.new()
	chip.add_theme_constant_override("separation", 3)

	var ic := TextureRect.new()
	ic.texture = PixelArtFactory.get_sprite("icon_%s" % res_id)
	ic.custom_minimum_size = Vector2(14, 14)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(ic)

	var txt: String = "%d/%d" % [have, need]
	if not BASIC_RESOURCES.has(res_id):
		txt = "%s %s" % [res_id.capitalize(), txt]
	chip.add_child(UIStyle.make_label(txt, 11, C_OK if ok else C_BAD))
	return chip
