class_name VillageAlmanac
extends Control
## The almanac of one village, opened by clicking its name in the HUD location pill:
## chief and house, people, founding, relation, trade, culture and religion, and the
## chief's family. Esc or the close button shuts it.
##
## Runs as: a full-screen Control created by the static open() and added under the HUD (group "hud_blocker" so
##          other input ignores it); frees itself on close.
## Uses: GameManager (population, era_names, character_age), Rulesets (culture/religion/tenet texts),
##       TimeManager (current year), VillageDiplomacyManager (relation label), NpcInfoCard.gd (culture type names), UIStyle.gd (look).
## Used by: hud.gd (opens it from the location pill).
## Add here: new sections or rows describing a village.
## Not here: the villager info card -> NpcInfoCard.gd; village data and diplomacy -> autoload/VillageDiplomacyManager.gd, WorldPopulation.

## Display names for culture types (shared with the NPC card).
const CULTURE_TYPE_NAMES: Dictionary = NpcInfoCard.CULTURE_TYPE_NAMES
## Display names (player-facing) for each religion form id.
const RELIGION_FORM_NAMES: Dictionary = {"animism": "Animisme", "ancestor_worship": "Pemujaan leluhur",
	"nature_worship": "Pemujaan alam", "totemism": "Totemisme", "shamanism": "Perdukunan",
	"polytheism": "Banyak dewa", "monotheism": "Satu Tuhan", "dualism": "Dualisme",
	"pantheism": "Panteisme", "philosophy": "Filsafat"}
## Display names (player-facing) for village size tiers.
const TIER_NAMES: Dictionary = {"camp": "Perkemahan", "village": "Desa", "town": "Kota kecil", "city": "Kota"}
## Display names (player-facing) for a village's specialty resource ids.
const RESOURCE_NAMES: Dictionary = {"kayu": "Kayu", "makanan": "Makanan", "batu": "Batu"}
## Size of the almanac panel in px.
const PANEL_SIZE: Vector2 = Vector2(560, 520)

## Scrollable column that _section(), _text() and _row() append to.
var _body: VBoxContainer


## Opens the almanac of village record [param v] (VillageDiplomacyManager.villages) over
## [param parent]; returns the panel.
static func open(parent: Node, v: Dictionary) -> VillageAlmanac:
	for old in parent.get_tree().get_nodes_in_group("village_almanac"):
		old.queue_free()
	var a := VillageAlmanac.new()
	parent.add_child(a)
	a._build(v)
	return a


## Builds the whole almanac for village record [param v] (an entry of VillageDiplomacyManager.villages):
## dimmed backdrop, titled panel and a scrolling body of sections. Called by open().
func _build(v: Dictionary) -> void:
	add_to_group("village_almanac")
	add_to_group("hud_blocker")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			queue_free())
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = PANEL_SIZE
	panel.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.GOLD, 0.95, 18.0, 14.0))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)

	# pv = the matching WorldPopulation village (id, biome, tier, chief...); empty when the village has no population record.
	var pv: Dictionary = _pop_village(v)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := UIStyle.make_label("Desa %s" % v["village_name"], 20, UIStyle.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "✕"
	UIStyle.style_button(close, "secondary", 14, true)
	close.pressed.connect(queue_free)
	head.add_child(close)
	var sub: Array[String] = []
	if not pv.is_empty():
		sub.append(str(pv["biome"]))
		sub.append(str(TIER_NAMES.get(str(pv["tier"]), str(pv["tier"]))))
	sub.append(str(GameManager.era_names[clampi(int(v.get("era", 0)), 0, GameManager.era_names.size() - 1)]))
	col.add_child(UIStyle.make_label(" · ".join(sub), 12, UIStyle.MUTED))
	col.add_child(UIStyle.divider())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 4)
	scroll.add_child(_body)

	# Summary section: chief (with house/dynasty), population, founding, relation and specialty.
	var pop: WorldPopulation = GameManager.population
	var chief: Dictionary = pop.character(str(pv.get("chief", ""))) if pop != null and not pv.is_empty() else {}
	_section("Ringkasan")
	if not chief.is_empty():
		var house: String = str(pop.dynasties.get(chief["dynasty"], {}).get("name", "")) if chief["dynasty"] != null else ""
		_row("Kepala desa", "%s (%d tahun)%s" % [chief["name"], GameManager.character_age(str(chief["id"])), " · " + house if house != "" else ""])
	else:
		_row("Kepala desa", str(v.get("chief_name", "—")))
	if not pv.is_empty():
		var family: int = pop.household(str(pv["id"]), 0).size()
		var residents: int = int(pv["people"])
		_row("Penduduk", "%d jiwa (keluarga kepala desa %d, warga %d)" % [family + residents, family, residents])
		_row("Berdiri", "sekitar %d tahun lalu" % (_years_passed() - int(pv["founded"])))
	var rel: int = int(v.get("relation", 0))
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	_row("Hubungan", "%s (%d/100)" % [vdm.get_relation_status_label(rel) if vdm != null else "", rel])
	_row("Hasil khas", str(RESOURCE_NAMES.get(str(v.get("specialty", "")), str(v.get("specialty", "—")))))

	# Culture and religion sections come from Rulesets.
	var culture: Dictionary = Rulesets.culture(str(v.get("culture", "")))
	if not culture.is_empty():
		_section("Budaya — %s" % culture["name"])
		_text(str(culture.get("desc", "")))
		_row("Corak", str(CULTURE_TYPE_NAMES.get(str(culture["type"]), str(culture["type"]))))
		_row("Tanah asal", ", ".join(Rulesets.strings(culture["biomes"])))
	var religion: Dictionary = Rulesets.religion(str(v.get("religion", "")))
	if not religion.is_empty():
		_section("Kepercayaan — %s" % religion["name"])
		_text(str(religion.get("desc", "")))
		_row("Bentuk", str(RELIGION_FORM_NAMES.get(str(religion["form"]), str(religion["form"]))))
		_row("Yang dihormati", str(religion["spirit"]))
		_row("Dewa & arwah", ", ".join(Rulesets.strings(religion["deities"])))
		var tenets: Array[String] = []
		for t in Rulesets.strings(religion["tenets"]):
			tenets.append(str(Rulesets.tenet(t).get("name", t)))
		_row("Ajaran", ", ".join(tenets))

	# The chief's family, then (for the player's home village) the player's own family.
	if not chief.is_empty():
		_section("Keluarga kepala desa")
		_member(chief, "Kepala desa")
		if chief["spouse"] != null:
			_member(pop.character(str(chief["spouse"])), "Pasangan")
		for kid in chief["children"]:
			_member(pop.character(str(kid)), "Anak")
		for pid in [chief["father"], chief["mother"]]:
			if pid != null:
				var p: Dictionary = pop.character(str(pid))
				_member(p, "Ayah" if str(p["gender"]) == "laki" else "Ibu")
	if pop != null and str(pv.get("id", "")) == pop.home_village:
		var family: Array[Dictionary] = pop.player_family()
		if not family.is_empty():
			_section("Keluargamu")
			for c in family:
				_member(c, pop.kin_to_player(str(c["id"])))


## Closes the almanac on Esc.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		queue_free()


## Adds a row for family member [param c] (a population character) under the label [param relation]; skips empty records.
func _member(c: Dictionary, relation: String) -> void:
	if c.is_empty():
		return
	var age: int = GameManager.character_age(str(c["id"]))
	var dead: bool = c["died"] != null
	_row(relation, "%s · %s" % [c["name"],
		("wafat pada usia %d" % age) if dead else ("%d tahun" % age)])


## Adds a gold section heading with some spacing above it.
func _section(title: String) -> void:
	var l := UIStyle.make_label(title, 14, UIStyle.GOLD)
	_body.add_child(Control.new())
	_body.add_child(l)


## Adds a wrapped paragraph [param t] (skipped when empty).
func _text(t: String) -> void:
	if t == "":
		return
	var l := UIStyle.make_label(t, 12, UIStyle.CREAM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(l)


## Adds a 'label: value' row.
func _row(label: String, value: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var k := UIStyle.make_label(label, 12, UIStyle.MUTED)
	k.custom_minimum_size = Vector2(130, 0)
	row.add_child(k)
	var v := UIStyle.make_label(value, 12, UIStyle.CREAM)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(v)
	_body.add_child(row)


## The WorldPopulation record for diplomacy record [param v] (via its "vil" key), or {} if none.
static func _pop_village(v: Dictionary) -> Dictionary:
	var pop: WorldPopulation = GameManager.population
	if pop == null or not v.has("vil"):
		return {}
	return pop.villages.get(str(v["vil"]), {})


## Years since the game's start year (from TimeManager), used for 'founded X years ago'; 0 if TimeManager is missing.
func _years_passed() -> int:
	var tm: Node = get_node_or_null("/root/TimeManager")
	return int(tm.year) - TimeManager.START_YEAR if tm != null else 0
