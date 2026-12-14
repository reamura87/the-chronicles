class_name EraRoadsPanel
extends PanelContainer
## Compact "advance to the next era" panel: the research gates are listed once (only what is still
## missing), and each road (Metal, Local) is one card with its resource-cost chips (green = enough,
## red = short) and an advance button. It rebuilds only while visible and only when its data changed.
##
## Runs as: a PanelContainer created with EraRoadsPanel.new() by CraftingTechUI.gd and added under the tech panel.
## Uses: SurvivalTechSystem autoload (passed in via setup(): eras, gates, upgrade costs, can_upgrade_era),
##       GameManager (resources_changed, era_upgraded, get_resource), PixelArtFactory (resource icons), UIStyle.gd (look).
## Used by: CraftingTechUI.gd (setup + refresh when the tech panel opens; handles upgrade_requested).
## Add here: more info or roads on the era-upgrade card layout.
## Not here: the era upgrade rules and costs -> autoload/survival_tech_system.gd; the tech tree -> TechTreeScreen.gd.
##
## Usage:
##   var roads := EraRoadsPanel.new()
##   roads.setup(sys)   # sys = SurvivalTechSystem
##   roads.upgrade_requested.connect(func(path: String) -> void: sys.upgrade_era(path))
##   parent_container.add_child(roads)
## refresh() need not be called: the panel listens to SurvivalTechSystem.state_changed,
## GameManager.resources_changed and GameManager.era_upgraded itself.

## Emitted when the player presses 'Advance' on a road card. [param path] is the road id ("metal" or "local").
signal upgrade_requested(path: String)

## The two upgrade roads shown as cards: id passed to SurvivalTechSystem, an icon (unused, empty) and the player-facing name.
const ROAD_DEFS: Array[Dictionary] = [
	{"id": "metal", "icon": "", "name": "Metal Road"},
	{"id": "local", "icon": "", "name": "Local Road"}
]
## Common resources whose chips show only the numbers; any other resource also gets its name.
const BASIC_RESOURCES: Array[String] = ["wood", "food", "stone"]
## Colour for requirements that are met.
const C_OK: Color = Color("#4ade80")
## Colour for requirements that are not met.
const C_BAD: Color = Color("#f87171")
## Colour for secondary text.
const C_MUTED: Color = Color("#9ca3af")
## Road card background.
const C_CARD_BG: Color = Color(0.10, 0.12, 0.17, 0.95)
## Road card and panel border.
const C_CARD_EDGE: Color = Color("#3b4358")

## The SurvivalTechSystem this panel reads from; set by setup().
var _sys: Node = null
## Column that holds the header and the road cards, rebuilt by _rebuild().
var _body: VBoxContainer = null
## Last data signature built, to skip rebuilds when nothing changed.
var _sig: String = ""
## True when data changed (or the panel was hidden) since the last build.
var _dirty: bool = true

## Sets the panel look and creates the empty body column; rebuilds lazily when it becomes visible.
func _init() -> void:
	add_theme_stylebox_override("panel", UIStyle.box(Color(0.07, 0.09, 0.13, 0.92), C_CARD_EDGE, 1, 8, 8.0, 6.0))
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 5)
	add_child(_body)
	visibility_changed.connect(_on_visibility_changed)

## Connects the panel to [param sys] (SurvivalTechSystem) and the GameManager signals that change what it shows.
## Safe to call repeatedly with the same system.
func setup(sys: Node) -> void:
	if sys == null or sys == _sys:
		return
	_sys = sys
	sys.state_changed.connect(refresh)
	GameManager.resources_changed.connect(refresh)
	GameManager.era_upgraded.connect(refresh)
	_dirty = true
	refresh()

## Rebuilds the cards, but only when the panel is visible and its data changed (otherwise just marks it dirty).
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

## Rebuilds when the panel becomes visible after data changed while it was hidden.
func _on_visibility_changed() -> void:
	if is_visible_in_tree() and _dirty:
		refresh()

## A string summarising everything the panel shows (era, which research gates are met, resources held
## against each road's cost). It differs between two calls only if the display would differ.
func _signature() -> String:
	var era: int = int(_sys.current_era)
	var parts: Array[String] = [str(era)]
	if era >= _sys.ERAS.size() - 1:
		return parts[0]
	for id in _sys.ERAS[era]["req_techs"]:
		parts.append("1" if _sys.is_gate_met(str(id)) else "0")
	for def in ROAD_DEFS:
		var p: String = str(def["id"])
		if p == "local" and not _sys.has_era_alt_path():
			continue
		var cost: Dictionary = _sys.get_era_upgrade_cost(p)
		for k in cost.keys():
			parts.append("%s%d/%d" % [str(k), GameManager.get_resource(str(k)), int(cost[k])])
	return "|".join(PackedStringArray(parts))

## Clears and rebuilds the header and one card per available road. 'Local' only appears when the era has an alternative path.
func _rebuild() -> void:
	for ch in _body.get_children():
		_body.remove_child(ch)
		ch.queue_free()
	# Already at the last era: nothing to upgrade to.
	var era: int = int(_sys.current_era)
	if era >= _sys.ERAS.size() - 1:
		_body.add_child(UIStyle.make_label("Highest era reached", 12, UIStyle.GOLD))
		return

	# Header (target era + research status), then the road cards side by side.
	_body.add_child(_build_header(era))

	var roads := HBoxContainer.new()
	roads.add_theme_constant_override("separation", 6)
	_body.add_child(roads)
	for def in ROAD_DEFS:
		var p: String = str(def["id"])
		if p == "local" and not _sys.has_era_alt_path():
			continue
		roads.add_child(_build_road_card(p, str(def["icon"]), str(def["name"])))

## The header row: 'Towards <next era>' plus a research status (a green all-done pill, or a red pill per missing gate) for era [param era].
func _build_header(era: int) -> Control:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 3)
	row.add_child(UIStyle.make_label("Towards %s" % _sys.get_era_name(era + 1), 12, UIStyle.GOLD))
	var gates: Array = _sys.ERAS[era]["req_techs"]
	var missing: Array[String] = []
	for id in gates:
		if not _sys.is_gate_met(str(id)):
			missing.append(_gate_label(str(id)))
	if missing.is_empty():
		row.add_child(UIStyle.pill("Research %d/%d" % [gates.size(), gates.size()], C_OK, 11))
	else:
		row.add_child(UIStyle.make_label("Research missing:", 11, C_MUTED))
		for m in missing:
			row.add_child(UIStyle.pill("✗ " + m, C_BAD, 11))
	return row

## Display name of research gate [param tech_id] with its alternatives, e.g. "Bronze Metallurgy / Obsidian Craft".
func _gate_label(tech_id: String) -> String:
	var names: Array[String] = [_sys.get_tech_name(tech_id)]
	for alt_id in _sys.get_alternatives_for(tech_id):
		names.append(_sys.get_tech_name(alt_id))
	return " / ".join(PackedStringArray(names))

## One road card: [param title], its cost chips, and an advance button that emits upgrade_requested([param path]).
## The border turns gold and the button primary when SurvivalTechSystem.can_upgrade_era() says it is possible.
## [param icon] is currently unused.
func _build_road_card(path: String, icon: String, title: String) -> Control:
	# -> SurvivalTechSystem: can this road be taken now? (ok flag plus reasons)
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
	col.add_child(UIStyle.make_label(title, 12, UIStyle.CREAM))

	var costs := HFlowContainer.new()
	costs.add_theme_constant_override("h_separation", 10)
	costs.add_theme_constant_override("v_separation", 2)
	col.add_child(costs)
	# One chip per resource in this road's upgrade cost.
	var cost: Dictionary = _sys.get_era_upgrade_cost(path)
	for k in cost.keys():
		costs.add_child(_res_chip(str(k), GameManager.get_resource(str(k)), int(cost[k])))

	var btn := Button.new()
	btn.text = "Advance"
	btn.disabled = not ok
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UIStyle.style_button(btn, "primary" if ok else "secondary", 12, true)
	btn.pressed.connect(func() -> void: upgrade_requested.emit(path))
	h.add_child(btn)
	return card

## A chip with the icon of [param res_id] and 'have/need' in green (enough) or red (short). Uncommon resources also show their name.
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

	# Text shows 'have/need'.
	var txt: String = "%d/%d" % [have, need]
	if not BASIC_RESOURCES.has(res_id):
		txt = "%s %s" % [res_id.capitalize(), txt]
	chip.add_child(UIStyle.make_label(txt, 11, C_OK if ok else C_BAD))
	return chip
