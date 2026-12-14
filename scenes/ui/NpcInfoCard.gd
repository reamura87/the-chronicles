class_name NpcInfoCard
extends PanelContainer
## The card on the right of the HUD that introduces the villager the player stands next to:
## portrait, name, sex and age, their state, and what [E] does. Culture, religion, home
## village, house and family show only once the player has talked with them
## (GameManager.known_npcs). Nothing about a villager floats over their head.
##
## Runs as: a PanelContainer created with NpcInfoCard.new() and added to the HUD by hud.gd.
## Uses: GameManager (known_npcs, population, house_of, npc_bag, character_age), Rulesets (culture/religion names),
##       NPCPortraitGenerator autoload (portrait textures), VillagerNPC.gd (info, status_text, interact_hint, face_expression),
##       UIStyle.gd (look).
## Used by: hud.gd (creates it); NPCDialogueUI.gd and VillageAlmanac.gd (call npc_age() and CULTURE_TYPE_NAMES).
## Add here: new facts shown about the nearby villager, or changes to when facts are revealed.
## Not here: the dialogue window itself -> autoload/NPCDialogueUI.gd; the villager's data and behaviour -> scenes/world/VillagerNPC.gd.

## How often (seconds) the card looks for the nearest villager.
const REFRESH_INTERVAL: float = 0.15
## Age shown for a villager who is not a world character: a stable 18 + (0..AGE_SPREAD-1).
## Lowest age of the stable pseudo-age (see [constant AGE_SPREAD]).
const UNKNOWN_AGE_MIN: int = 18
## Width of the pseudo-age range in years.
const AGE_SPREAD: int = 38
## Card width in px.
const CARD_WIDTH: float = 250.0
## Portrait display size in px (width, height).
const PORTRAIT_SIZE: Vector2 = Vector2(64, 80)

## Display names (player-facing, Indonesian) for each culture type id; also used by VillageAlmanac.gd.
const CULTURE_TYPE_NAMES: Dictionary = {"generic": "Umum", "naval": "Bahari", "lake": "Danau",
	"river": "Sungai", "highland": "Dataran tinggi", "hunting": "Pemburu", "nomadic": "Pengembara"}

## The villager the card currently describes (null = card hidden).
var _npc: Node = null
## Whether the card was last filled in the 'known' (talked-to or family) form, so it refills when that changes.
var _known_shown: bool = false
## The romance record shown on the card (its hash), so the card refills when it changes.
var _rom_shown: int = 0
## Seconds left until the next nearest-villager search.
var _timer: float = 0.0
## Portrait image.
var _portrait: TextureRect
## The villager the portrait shows, so a new villager never borrows the last face.
var _portrait_of: Node = null
## Villager name label.
var _name: Label
## Sex and age line.
var _basics: Label
## Current activity / village-chief line, refreshed each search.
var _state: Label
## Holds the fact rows (role, culture, religion, family...), rebuilt by _fill().
var _details: VBoxContainer
## Interaction hint line (what [E] does), taken from the villager.
var _hint: Label


## Builds the card layout (portrait and name block on top, divider, detail rows, hint) and keeps it hidden and
## mouse-transparent, docked to the right edge of the screen.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.EDGE, 0.86, 12.0, 10.0))
	custom_minimum_size = Vector2(CARD_WIDTH, 0)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BOTH
	visible = false

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = PORTRAIT_SIZE
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(_portrait)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_theme_constant_override("separation", 2)
	top.add_child(who)
	_name = UIStyle.make_label("", 16, UIStyle.GOLD)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	who.add_child(_name)
	_basics = UIStyle.make_label("", 12, UIStyle.CREAM)
	who.add_child(_basics)
	_state = UIStyle.make_label("", 12, UIStyle.MUTED)
	_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	who.add_child(_state)
	col.add_child(UIStyle.divider())
	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 3)
	col.add_child(_details)
	_hint = UIStyle.make_label("", 12, UIStyle.GOLD)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_hint)


## Every REFRESH_INTERVAL seconds finds the nearest talkable villager, refills the card when the villager or
## their 'known' state changed, and shows or hides the card.
func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = REFRESH_INTERVAL
	# Nearest villager within talking range, if any.
	var npc: Node = _nearest_npc()
	if npc == null:
		_npc = null
		visible = false
		return
	# Known = the player has talked to them (GameManager.known_npcs) or they are the player's family.
	var known: bool = GameManager.known_npcs.has(str(npc.get("npc_id"))) or _is_family(npc)
	var rom_h: int = (GameManager.romance.get(PlayerAffection.key_of(npc), {}) as Dictionary).hash()
	if npc != _npc or known != _known_shown or rom_h != _rom_shown:
		_npc = npc
		_known_shown = known
		_rom_shown = rom_h
		_fill(npc, known)
	_state.text = _state_line(npc)
	_hint.text = str(npc.call("interact_hint")) if npc.has_method("interact_hint") else "[E] Bicara"
	# the portrait follows the wounds, so a hit taken while the card is open shows at once
	_update_portrait(npc)
	visible = true


## The villager the player can talk to now; the closest when several are.
func _nearest_npc() -> Node:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or GameManager.is_dead:
		return null
	var best: Node = null
	var best_d: float = INF
	for n in get_tree().get_nodes_in_group("npc"):
		if not (n is Node2D) or not n.has_method("is_player_near") or not n.call("is_player_near"):
			continue
		var d: float = (n as Node2D).global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


## Rebuilds the detail rows for [param npc]. Unknown villagers only show their role and a hint to talk to them;
## when [param known] is true it adds culture, religion, home village, family, relationship, house and carried items.
func _fill(npc: Node, known: bool) -> void:
	var info: Dictionary = npc.get("info") if npc.get("info") is Dictionary else {}
	var female: bool = str(npc.get("gender")) == "perempuan"
	_name.text = str(npc.get("npc_name"))
	_basics.text = "%s · %d tahun" % ["Perempuan" if female else "Laki-laki", npc_age(npc)]
	_update_portrait(npc)
	for c in _details.get_children():
		c.queue_free()
	_add_row("Peran", str(npc.get("trait_name")).split(" • ")[0])
	var rom: Dictionary = GameManager.romance.get(PlayerAffection.key_of(npc), {})
	if not rom.is_empty():
		var s: Dictionary = Romance.settings(Rulesets.rules().get("romcom", {}))
		_add_row("Perasaan", "Pacarmu ♥" if bool(rom.get("pacar", false)) else "%s ♥ %d" % [Romance.band(int(rom.get("rasa", 0)), s), int(rom.get("rasa", 0))])
	if not known:
		var l := UIStyle.make_label("Ajak bicara untuk mengenal budaya, kepercayaan, dan keluarganya.", 11, UIStyle.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_details.add_child(l)
		return
	var culture: Dictionary = Rulesets.culture(str(info.get("culture", _home_def("culture_def"))))
	var religion: Dictionary = Rulesets.religion(str(info.get("religion", _home_def("religion_def"))))
	_add_row("Budaya", str(culture.get("name", "—")))
	_add_row("Kepercayaan", str(religion.get("name", "—")))
	_add_row("Asal", "Desa %s" % info["village_name"] if info.has("village_name") else "Desamu")
	# The villager's world-population record (WorldPopulation via GameManager.population), if they have one.
	var ch: Dictionary = GameManager.population.character(str(info.get("character_id", ""))) if GameManager.population != null else {}
	if not ch.is_empty():
		var pop: WorldPopulation = GameManager.population
		if ch["dynasty"] != null:
			_add_row("Wangsa", str(pop.dynasties.get(ch["dynasty"], {}).get("name", "—")))
		if ch["spouse"] != null:
			_add_row("Pasangan", _person(str(ch["spouse"])))
		var parents: Array[String] = []
		for pid in [ch["father"], ch["mother"]]:
			if pid != null:
				parents.append(_person(str(pid)))
		if not parents.is_empty():
			_add_row("Orang tua", ", ".join(parents))
		if not (ch["children"] as Array).is_empty():
			_add_row("Anak", "%d orang" % (ch["children"] as Array).size())
	# Relationship score 0..100 and its title word from the villager script.
	var rel: int = int(npc.get("relationship"))
	var title: String = str(npc.call("get_relationship_title")) if npc.has_method("get_relationship_title") else ""
	_add_row("Hubungan", "%d/100 · %s" % [rel, title] if title != "" else "%d/100" % rel)
	# Only recruited villagers show their house and what they carry (GameManager.house_of / npc_bag).
	if npc.get("is_recruited") == true:
		_add_row("Rumah", "Punya" if GameManager.house_of(npc) != null else "Belum (Bicara → Beri Rumah)")
		var nb: Dictionary = GameManager.npc_bag(npc)
		var parts: Array[String] = []
		for k in nb:
			parts.append("%d %s" % [int(nb[k]), GameManager.resource_name(str(k))])
		_add_row("Bawaan", ", ".join(parts) if not parts.is_empty() else "Kosong")


## The NPC's portrait at its current wound stage (a hurt villager looks beaten).
func _update_portrait(npc: Node) -> void:
	var gen: Node = get_node_or_null("/root/NPCPortraitGenerator")
	if gen == null:
		_portrait.texture = null
		return
	# the face follows the villager's mood; a face not built yet is queued and the card keeps
	# the last one (or the neutral face) until it is ready, so a mood change never stalls a frame
	var expr: String = str(npc.call("face_expression")) if npc.has_method("face_expression") else "netral"
	var tex: ImageTexture = gen.get_cached_portrait(npc, expr)
	if tex == null:
		gen.request_prebuild(npc, expr)
		if _portrait.texture == null or npc != _portrait_of:
			_portrait.texture = gen.get_npc_portrait(npc)
	else:
		_portrait.texture = tex
	_portrait_of = npc


## The status text under the name: the villager's own status_text(), prefixed with 'Kepala desa' for a village chief.
func _state_line(npc: Node) -> String:
	var s: String = str(npc.call("status_text")) if npc.has_method("status_text") else ""
	var info: Dictionary = npc.get("info") if npc.get("info") is Dictionary else {}
	if bool(info.get("is_village_chief", false)):
		s = "Kepala desa" + (" · " + s if s != "" else "")
	return s


## Appends one 'label: value' row to the details list.
func _add_row(label: String, value: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var k := UIStyle.make_label(label, 11, UIStyle.MUTED)
	k.custom_minimum_size = Vector2(78, 0)
	row.add_child(k)
	var v := UIStyle.make_label(value, 11, UIStyle.CREAM)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(v)
	_details.add_child(row)


## Whether villager [param npc] is the player's parent, brother or sister: known from birth.
static func _is_family(npc: Node) -> bool:
	var info: Dictionary = npc.get("info") if npc.get("info") is Dictionary else {}
	var pop: WorldPopulation = GameManager.population
	return pop != null and pop.kin_to_player(str(info.get("character_id", ""))) != ""


## "Lintang" or "Belukar (alm.)" for world character [param id].
static func _person(id: String) -> String:
	var c: Dictionary = GameManager.population.character(id)
	if c.is_empty():
		return "—"
	return str(c["name"]) + (" (alm.)" if c["died"] != null else "")


## The player's home village's culture or religion definition id ([param key]).
static func _home_def(key: String) -> String:
	var pop: WorldPopulation = GameManager.population
	if pop == null:
		return ""
	return str(pop.villages.get(pop.home_village, {}).get(key, ""))


## Age of villager [param npc] in years: a world character's real age, else a stable age
## drawn from their id.
static func npc_age(npc: Node) -> int:
	var info: Dictionary = npc.get("info") if npc.get("info") is Dictionary else {}
	if info.has("age"):
		return int(info["age"])   # a classmate (StudentLife.gd) has a set age
	var age: int = GameManager.character_age(str(info.get("character_id", "")))
	if age >= 0:
		return age
	return UNKNOWN_AGE_MIN + posmod(str(npc.get("npc_id")).hash(), AGE_SPREAD)
