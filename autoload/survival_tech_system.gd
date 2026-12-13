extends Node

## Survival, crafting, tech tree and era upgrades for the player chief.
##
## Rules in short:
## - The chief is weak: bare-handed he can only pick berries, fallen branches and pebbles.
##   Chopping trees or breaking rock needs a tool.
## - Tools, weapons and armor are crafted; recipes are locked behind technologies.
## - Technologies also unlock new building forms (GameManager.buildings entries carry "req_tech").
## - Upgrading the era needs all of the era's gate techs plus a resource cost (paid via GameManager).
## - The current era itself lives in GameManager.current_era (single source of truth).
##
## Runs as: autoload "SurvivalTechSystem" (project.godot); also in group "survival_tech_system".
## Uses: Rulesets (recipes, techs, eras, gather rules from the active ruleset's rules.json),
##       GameManager (era, resources, buildings, path choices, discounts),
##       UniqueResources (ore nodes -> pickaxe gather rules).
## Used by: scenes/player/Chief.gd (equipped gear, attacks, damage reduction),
##          scenes/world/ResourceNode.gd and VillagerWorker.gd (gather checks and yields),
##          scenes/ui/CraftingTechUI.gd, TechTreeScreen.gd, era_roads_panel.gd, hud.gd (panels),
##          GameManager.gd (damage reduction, save/load).
## Add here: tools/weapons/armor rules, crafting, tech research rules, era-upgrade rules,
##           gather requirements, worker-speed bonuses from techs, save state of the above.
## Not here: the data of recipes/techs/eras (the ruleset json read by Rulesets.gd); stockpile and
##           era storage (GameManager.gd); how a tree/rock node animates (scenes/world/ResourceNode.gd).

## Emitted when the equipped axe/pickaxe changes or wears. [param durability] is what is left,
## [param max_durability] the full value (0 when the tool just broke or was removed).
signal tool_changed(tool_id: String, durability: int, max_durability: int)
## Emitted after a recipe was crafted ([param recipe_id]).
signal item_crafted(recipe_id: String)
## Emitted after a technology was researched ([param tech_id]).
signal tech_researched(tech_id: String)
## Emitted after an era upgrade with the new era index and its display name.
signal era_upgraded(new_era_index: int, era_name: String)
## Short message for the HUD toast line, with the colour to show it in.
signal status_message(text: String, color: Color)
## Emitted whenever anything here changes (gear, techs, durability); UI panels only need to listen to this.
signal state_changed

## Master switch for the debug_* helpers below. Turn off before release; they also only work in debug builds.
const DEBUG_ENABLED := true
## Version tag printed to the Output panel when the game starts (bump on changes to this file).
const VERSION := 5

# ---- Era definitions ----
## Eras of the active ruleset (rules.json "eras"): name, desc, req_techs (era gate techs),
## upgrade_cost, alt_upgrade. Era names and upgrade costs are mirrored in GameManager.
var ERAS: Array[Dictionary] = Rulesets.dicts(Rulesets.rules()["eras"])

# ---- Tech tree ----
## Technologies of the active ruleset (rules.json "techs"): id, name, era, cost, requires,
## optional "satisfies"/"accepts_alt" (local-material alternatives) and "path"/"path_slot".
## The recipes and buildings a tech opens are found from their own "req_tech" fields.
var TECH_TREE: Array[Dictionary] = Rulesets.dicts(Rulesets.rules()["techs"])

# ---- Crafting recipes ----
## Crafting recipes of the active ruleset (rules.json "recipes").
## category: axe | pickaxe | weapon | armor. axe/pickaxe use "power", weapon "damage" (+ "ranged"),
## armor "reduction". material: kayu (wood) | batu (stone) | obsidian | perunggu (bronze) | besi (iron);
## the stone-sharpening (asah_batu) bonus only applies to wood and stone.
var CRAFTING_RECIPES: Array[Dictionary] = Rulesets.dicts(Rulesets.rules()["recipes"])

# ---- Gather rules ----
## Gather rules by node kind ("pohon" tree, "batu" rock, "berry"...), from rules.json "gather".
## Each rule: tool category needed ("" = bare hands), min_power, hardness (work-time divisor:
## smaller is faster), resource, yield, need_msg (shown when the tool is missing).
var BASE_GATHER_RULES: Dictionary = Rulesets.rules()["gather"]

## Base rules plus one pickaxe rule per ore node type, built from UniqueResources.DATA (story-002).
var GATHER_RULES: Dictionary = _build_gather_rules()

## Copies the base gather rules and adds one pickaxe rule per ore node type found in
## UniqueResources.DATA (scenes/world/UniqueResources.gd). Used once to fill GATHER_RULES.
func _build_gather_rules() -> Dictionary:
	# Deep copy so the ruleset data itself is never modified.
	var rules: Dictionary = BASE_GATHER_RULES.duplicate(true)
	# One rule per unique resource: needs a pickaxe of at least min_power.
	for id in UniqueResources.IDS:
		var d: Dictionary = UniqueResources.DATA[id]
		rules[str(d["ore"])] = {
			"tool": "pickaxe",
			"min_power": int(d["min_power"]),
			"hardness": float(d["hardness"]),
			"resource": id,
			"yield": 1,
			"need_msg": str(d["need_msg"]),
		}
	return rules

# ---- State (saved by export_state) ----
## Ids of the researched technologies.
var unlocked_techs: Array[String] = []
## Recipe id of the equipped axe/pickaxe, or "tangan_kosong" (bare hands).
var equipped_tool: String = "tangan_kosong"
## Recipe id of the equipped weapon, or "tangan_kosong" (bare hands).
var equipped_weapon: String = "tangan_kosong"
## Recipe id of the worn armor, or "" for none.
var equipped_armor: String = ""
## Durability left per owned item (axe/pickaxe/weapon/armor recipe id -> uses left). An item
## is owned only while its entry exists; at 0 it is erased (broken).
var tool_durabilities: Dictionary = {}

## Current era index. A pass-through to GameManager.current_era, the single source of truth.
var current_era: int:
	get:
		return GameManager.current_era
	set(value):
		GameManager.current_era = value

## Joins the "survival_tech_system" group (so scenes can find this node) and logs the version.
func _ready() -> void:
	add_to_group("survival_tech_system")
	print("[SurvivalTechSystem] versi %d siap" % VERSION)

## True when the debug_* helpers may run: [constant DEBUG_ENABLED] and a debug build.
func is_debug() -> bool:
	return DEBUG_ENABLED and OS.is_debug_build()

# ---- Era info ----
## Display name of era [param idx]; prefers GameManager.era_names, falls back to the ruleset ERAS.
func get_era_name(idx: int) -> String:
	if idx >= 0 and idx < GameManager.era_names.size():
		return GameManager.era_names[idx]
	return str(ERAS[clampi(idx, 0, ERAS.size() - 1)]["name"])

## Resource cost of the next era upgrade by [param path] ("logam" = standard road,
## "lokal" = local-material road). Returns {} at the top era or when that road does not exist.
func get_era_upgrade_cost(path: String = "logam") -> Dictionary:
	return GameManager.get_era_cost(path)

## True when the current era can also be left by the local-material road (no unique resource).
func has_era_alt_path() -> bool:
	return current_era < ERAS.size() - 1 and GameManager.era_upgrade_alt_costs.has(current_era)

# ---- Item data and strength ----
## The recipe Dictionary with id [param recipe_id], or {} when unknown.
func _find_recipe(recipe_id: String) -> Dictionary:
	for r in CRAFTING_RECIPES:
		if r["id"] == recipe_id:
			return r
	return {}

## The tech Dictionary with id [param tech_id], or {} when unknown.
func _find_tech(tech_id: String) -> Dictionary:
	for t in TECH_TREE:
		if t["id"] == tech_id:
			return t
	return {}

## Display name of tech [param tech_id] (the id itself when unknown).
func get_tech_name(tech_id: String) -> String:
	return str(_find_tech(tech_id).get("name", tech_id))

## True when the stone-sharpening tech (asah_batu) is known and [param recipe] is wood or stone.
func _has_asah_bonus(recipe: Dictionary) -> bool:
	return is_tech_unlocked("asah_batu") and str(recipe.get("material", "")) in ["kayu", "batu"]

## Tool power of [param recipe] (1 for bare hands), +1 with the stone-sharpening bonus.
func _power_of(recipe: Dictionary) -> int:
	if recipe.is_empty():
		return 1
	return int(recipe.get("power", 1)) + (1 if _has_asah_bonus(recipe) else 0)

## Full durability of [param recipe] (x1.35 with the stone-sharpening bonus).
func _max_dur_of(recipe: Dictionary) -> int:
	var d: int = int(recipe.get("max_durability", 1))
	if _has_asah_bonus(recipe):
		d = int(float(d) * 1.35)
	return d

## Comparable strength of [param recipe] by category, used to pick the best owned item.
func _score_of(recipe: Dictionary) -> float:
	match str(recipe.get("category", "")):
		"axe", "pickaxe":
			return float(_power_of(recipe))
		"weapon":
			return float(recipe.get("damage", 0))
		"armor":
			return float(recipe.get("reduction", 0.0)) * 100.0
	return 0.0

## Id of the strongest owned (durability > 0) item of [param category], or "" if none.
func _best_item(category: String) -> String:
	var best_id: String = ""
	var best_score: float = -1.0
	for r in CRAFTING_RECIPES:
		if str(r["category"]) != category:
			continue
		if int(tool_durabilities.get(r["id"], 0)) <= 0:
			continue
		var sc: float = _score_of(r)
		if sc > best_score:
			best_score = sc
			best_id = str(r["id"])
	return best_id

## Display name of [param item_id]; "Tangan Kosong" (bare hands) for none.
func get_item_name(item_id: String) -> String:
	if item_id == "tangan_kosong" or item_id == "":
		return "Tangan Kosong"
	return str(_find_recipe(item_id).get("name", item_id))

## Name plus remaining durability for the HUD, e.g. "Kapak Batu (12)"; "—" for bare hands.
func get_item_label(item_id: String) -> String:
	if item_id == "tangan_kosong" or item_id == "":
		return "—"
	var dur: int = int(tool_durabilities.get(item_id, 0))
	return "%s (%d)" % [get_item_name(item_id), dur]

## One-line stat text of recipe [param r] (power/damage/reduction and durability) for crafting panels.
func get_recipe_stat_text(r: Dictionary) -> String:
	var stat: String = ""
	match str(r["category"]):
		"axe", "pickaxe":
			stat = "Kekuatan %d" % _power_of(r)
		"weapon":
			stat = "Damage %d%s" % [int(r.get("damage", 0)), " (jarak jauh)" if r.get("ranged", false) == true else ""]
		"armor":
			stat = "Kurangi damage %d%%" % int(float(r.get("reduction", 0.0)) * 100.0)
	return "%s • Awet %d" % [stat, _max_dur_of(r)]

## Sprite key for the chief renderer: "<kind>:<material>" (e.g. "axe:batu"), or "" for bare hands and armor.
## [param item_id] is the held recipe id; the kind comes from the id prefix (kapak, beliung, tombak...).
func get_held_visual_key(item_id: String) -> String:
	if item_id == "" or item_id == "tangan_kosong":
		return ""
	var r: Dictionary = _find_recipe(item_id)
	if r.is_empty() or str(r["category"]) == "armor":
		return ""
	# Map id prefix -> sprite kind; the last matching prefix wins.
	var kind: String = ""
	for pair in [["kapak", "axe"], ["beliung", "pickaxe"], ["tombak", "spear"], ["gada", "club"], ["pedang", "sword"], ["busur", "bow"], ["tongkat", "stick"]]:
		if item_id.begins_with(str(pair[0])):
			kind = str(pair[1])
	if kind == "":
		return ""
	return "%s:%s" % [kind, str(r.get("material", "kayu"))]

# ---- Tools (kept for older callers) ----
## Recipe Dictionary of the equipped axe/pickaxe ({} for bare hands).
func get_equipped_recipe() -> Dictionary:
	return _find_recipe(equipped_tool)

## Display name of the equipped axe/pickaxe.
func get_equipped_name() -> String:
	return get_item_name(equipped_tool)

## True when the player owns any working axe.
func has_axe() -> bool:
	return _best_item("axe") != ""

## True when the player owns any working pickaxe.
func has_pickaxe() -> bool:
	return _best_item("pickaxe") != ""

## Power of the equipped tool when [param category] is "" (1 = bare hands), otherwise of the best
## owned tool of that category ("axe" or "pickaxe").
func get_tool_power(category: String = "") -> int:
	if category == "":
		return _power_of(get_equipped_recipe())
	var tid: String = _best_item(category)
	return _power_of(_find_recipe(tid)) if tid != "" else 1

## Wears the equipped tool by [param wear] uses (no-op for bare hands).
func use_equipped_tool(wear: int = 1) -> void:
	if equipped_tool != "tangan_kosong":
		_wear_item(equipped_tool, wear)

## Equips axe/pickaxe [param tool_id], or goes back to bare hands with "tangan_kosong". Emits tool_changed and state_changed.
func equip_tool(tool_id: String) -> void:
	if tool_id == "tangan_kosong":
		equipped_tool = "tangan_kosong"
		tool_changed.emit("tangan_kosong", 0, 0)
		state_changed.emit()
	else:
		equip_item(tool_id)

## True when [param item_id] is the equipped tool, weapon or armor.
func is_equipped(item_id: String) -> bool:
	return item_id == equipped_tool or item_id == equipped_weapon or item_id == equipped_armor

## Wears the best tool for gather kind [param kind] by [param wear] and equips it, without giving any yield.
func wear_tool_for(kind: String, wear: int = 1) -> void:
	var rule: Dictionary = GATHER_RULES.get(kind, {})
	if rule.is_empty() or str(rule["tool"]) == "":
		return
	var tid: String = _best_item(str(rule["tool"]))
	if tid != "":
		equipped_tool = tid
		_wear_item(tid, wear)

## Switches weapon: bare hands -> each owned weapon -> bare hands (Q key). Shows a status message.
func cycle_weapon() -> void:
	var owned: Array[String] = ["tangan_kosong"]
	for r in CRAFTING_RECIPES:
		if str(r["category"]) == "weapon" and int(tool_durabilities.get(r["id"], 0)) > 0:
			owned.append(str(r["id"]))
	var i: int = owned.find(equipped_weapon)
	equipped_weapon = owned[(i + 1) % owned.size()]
	status_message.emit("Senjata: %s" % get_item_name(equipped_weapon), Color("#93c5fd"))
	state_changed.emit()

## Equips owned item [param item_id] into its slot (tool, weapon or armor); ignored when not owned.
func equip_item(item_id: String) -> void:
	var r: Dictionary = _find_recipe(item_id)
	if r.is_empty() or int(tool_durabilities.get(item_id, 0)) <= 0:
		return
	match str(r["category"]):
		"axe", "pickaxe":
			equipped_tool = item_id
			tool_changed.emit(item_id, int(tool_durabilities[item_id]), _max_dur_of(r))
		"weapon":
			equipped_weapon = item_id
		"armor":
			equipped_armor = item_id
	state_changed.emit()

## Reduces durability of [param item_id] by [param wear]. At 0 the item breaks: it is erased,
## the slot falls back to the next best item or bare hands, and a message is shown.
func _wear_item(item_id: String, wear: int = 1) -> void:
	if not tool_durabilities.has(item_id):
		return
	var r: Dictionary = _find_recipe(item_id)
	var cat: String = str(r.get("category", ""))
	var cur: int = int(tool_durabilities[item_id]) - wear
	# Broken: remove it and re-equip the best replacement in every slot that used it.
	if cur <= 0:
		tool_durabilities.erase(item_id)
		var broken_name: String = str(r.get("name", item_id))
		if equipped_tool == item_id:
			equipped_tool = _best_item("axe") if cat == "axe" else (_best_item("pickaxe") if cat == "pickaxe" else "")
			if equipped_tool == "":
				equipped_tool = "tangan_kosong"
		if equipped_weapon == item_id:
			var w: String = _best_item("weapon")
			equipped_weapon = w if w != "" else "tangan_kosong"
		if equipped_armor == item_id:
			equipped_armor = _best_item("armor")
		status_message.emit("%s hancur! Buat lagi di Mode Crafting [C]." % broken_name, Color("#f87171"))
		if cat == "axe" or cat == "pickaxe":
			tool_changed.emit(equipped_tool, int(tool_durabilities.get(equipped_tool, 0)), 0)
	else:
		tool_durabilities[item_id] = cur
		if cat == "axe" or cat == "pickaxe":
			tool_changed.emit(item_id, cur, _max_dur_of(r))
	state_changed.emit()

# ---- Gathering (called by tree / rock / berry scripts) ----
## Checks whether the player can gather node kind [param kind] now, with no side effects.
## Returns {ok, reason, time_mult, resource, amount, tool_id}: [code]time_mult[/code] scales the
## work duration (hardness / tool power, clamped 0.25..8), [code]amount[/code] is the yield
## (base + power / 4). Typical use (ResourceNode.gd, VillagerWorker.gd):
## [codeblock]
## var chk = tech.check_gather("pohon")
## if not chk.ok: show chk.reason; return
## # work time = base time * chk.time_mult
## var n = tech.complete_gather("pohon")   # wears the tool, returns the yield
## GameManager.add_resource("kayu", n)     # or complete_gather(kind, true)
## [/codeblock]
func check_gather(kind: String) -> Dictionary:
	var rule: Dictionary = GATHER_RULES.get(kind, {})
	if rule.is_empty():
		return {"ok": true, "reason": "", "time_mult": 1.0, "resource": "", "amount": 0, "tool_id": ""}
	var cat: String = str(rule["tool"])
	var res_name: String = str(rule["resource"])
	var base_yield: int = int(rule["yield"])
	if cat == "":
		return {"ok": true, "reason": "", "time_mult": 1.0, "resource": res_name, "amount": base_yield, "tool_id": ""}
	var tid: String = _best_item(cat)
	if tid == "":
		return {"ok": false, "reason": str(rule["need_msg"]), "time_mult": 1.0, "resource": res_name, "amount": 0, "tool_id": ""}
	var power: int = _power_of(_find_recipe(tid))
	var need: int = int(rule["min_power"])
	if power < need:
		return {"ok": false, "reason": "%s belum cukup kuat (kekuatan %d, butuh %d)." % [get_item_name(tid), power, need],
			"time_mult": 1.0, "resource": res_name, "amount": 0, "tool_id": tid}
	var mult: float = clampf(float(rule["hardness"]) / float(power), 0.25, 8.0)
	return {"ok": true, "reason": "", "time_mult": mult, "resource": res_name,
		"amount": base_yield + floori(float(power) / 4.0), "tool_id": tid}

## Finishes a gather of [param kind]: wears the tool by 1 and returns the yield (0 when not allowed,
## with a message). With [param auto_add] the resource is also added to the stockpile (GameManager).
func complete_gather(kind: String, auto_add: bool = false) -> int:
	var chk: Dictionary = check_gather(kind)
	if not chk["ok"]:
		status_message.emit(str(chk["reason"]), Color("#fbbf24"))
		return 0
	var amount: int = int(chk["amount"])
	var tid: String = str(chk["tool_id"])
	if tid != "":
		equipped_tool = tid
		_wear_item(tid, 1)
	if auto_add and str(chk["resource"]) != "":
		GameManager.add_resource(str(chk["resource"]), amount)
	return amount

# ---- Villagers (NPC workers) ----
## True once the division-of-labour tech is known: villagers may chop trees.
func villagers_can_chop() -> bool:
	return is_tech_unlocked("pembagian_kerja")

## True once the division-of-labour tech is known: villagers may mine rock.
func villagers_can_mine() -> bool:
	return is_tech_unlocked("pembagian_kerja")

## Villager work-speed multiplier (1.0 = normal): stone sharpening x1.3, expert felling x2 on trees.
## [param kind] is the node kind being worked.
func get_villager_work_speed(kind: String = "") -> float:
	var s: float = 1.0
	if is_tech_unlocked("asah_batu"):
		s *= 1.3
	if is_tech_unlocked("ahli_tebang") and kind in ["pohon", "pohon_besar"]:
		s *= 2.0
	return s

## Extra items per villager gather (1 with the village-logistics tech, else 0).
func get_villager_yield_bonus() -> int:
	return 1 if is_tech_unlocked("logistik_desa") else 0

# ---- Combat ----
## Recipe Dictionary of the equipped weapon ({} for bare hands).
func get_weapon_recipe() -> Dictionary:
	return _find_recipe(equipped_weapon)

## Damage of one attack with the equipped weapon (1 bare-handed).
func get_attack_damage() -> int:
	var r: Dictionary = get_weapon_recipe()
	return int(r.get("damage", 1)) if not r.is_empty() else 1

## True when the equipped weapon is ranged (bow).
func is_weapon_ranged() -> bool:
	return get_weapon_recipe().get("ranged", false) == true

## Display name of the equipped weapon.
func get_weapon_name() -> String:
	return get_item_name(equipped_weapon)

## Wears the weapon by [param wear]; call once per attack that hits an enemy.
func use_weapon(wear: int = 1) -> void:
	if equipped_weapon != "tangan_kosong":
		_wear_item(equipped_weapon, wear)

## Fraction (0..1) of damage the worn armor absorbs.
func get_damage_reduction() -> float:
	var r: Dictionary = _find_recipe(equipped_armor)
	return float(r.get("reduction", 0.0)) if not r.is_empty() else 0.0

## Applies armor to an incoming hit of [param amount] and wears the armor by 1. Returns the reduced
## damage (at least 1). Called by GameManager.take_player_damage.
func modify_incoming_damage(amount: int) -> int:
	if equipped_armor == "":
		return amount
	var red: float = get_damage_reduction()
	_wear_item(equipped_armor, 1)
	return maxi(1, int(round(float(amount) * (1.0 - red))))

# ---- Crafting ----
## {ok, reason}: whether recipe [param recipe_id] can be crafted now (era, tech and materials checked).
func can_craft(recipe_id: String) -> Dictionary:
	var recipe: Dictionary = _find_recipe(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "reason": "Resep tidak ditemukan"}
	if current_era < int(recipe["req_era"]):
		return {"ok": false, "reason": "Butuh %s" % get_era_name(int(recipe["req_era"]))}
	var req_tech: String = recipe["req_tech"]
	if req_tech != "" and not is_tech_unlocked(req_tech):
		return {"ok": false, "reason": "Riset teknologi dulu [T]"}
	if not _has_costs(recipe["cost"]):
		return {"ok": false, "reason": "Bahan kurang"}
	return {"ok": true, "reason": "Siap dibuat"}

## Crafts and equips recipe [param recipe_id]: pays the cost (GameManager), gives full durability,
## emits item_crafted. Returns false with a message when it cannot be crafted.
func craft_item(recipe_id: String) -> bool:
	var check: Dictionary = can_craft(recipe_id)
	if not check["ok"]:
		status_message.emit(str(check["reason"]), Color("#fbbf24"))
		return false
	var recipe: Dictionary = _find_recipe(recipe_id)
	_pay_costs(recipe["cost"])
	tool_durabilities[recipe_id] = _max_dur_of(recipe)
	equip_item(recipe_id)
	item_crafted.emit(recipe_id)
	status_message.emit("Berhasil membuat & memakai %s!" % recipe["name"], Color("#4ade80"))
	state_changed.emit()
	return true

# ---- Technology ----
## True when tech [param tech_id] has been researched.
func is_tech_unlocked(tech_id: String) -> bool:
	return unlocked_techs.has(tech_id)

## What tech [param tech_id] opens: {recipes: [names], buildings: [names]} (buildings come from GameManager.buildings).
func get_tech_unlocks(tech_id: String) -> Dictionary:
	var recipes: Array[String] = []
	for r in CRAFTING_RECIPES:
		if str(r["req_tech"]) == tech_id:
			recipes.append(str(r["name"]))
	var buildings: Array[String] = []
	for b_id in GameManager.buildings.keys():
		var b: Dictionary = GameManager.buildings[b_id]
		if str(b.get("req_tech", "")) == tech_id:
			buildings.append(str(b.get("nama", b_id)))
	return {"recipes": recipes, "buildings": buildings}

## Human-readable "Resep: ... • Bangunan: ..." text of what [param tech_id] opens ("" if nothing).
func get_tech_unlock_text(tech_id: String) -> String:
	var u: Dictionary = get_tech_unlocks(tech_id)
	var parts: Array[String] = []
	if not (u["recipes"] as Array).is_empty():
		parts.append("Resep: " + ", ".join(u["recipes"]))
	if not (u["buildings"] as Array).is_empty():
		parts.append("Bangunan: " + ", ".join(u["buildings"]))
	return " • ".join(parts)

## Ids of techs whose "satisfies" names [param req_id] (the local-material alternatives to it).
func get_alternatives_for(req_id: String) -> Array[String]:
	var out: Array[String] = []
	for t in TECH_TREE:
		if str(t.get("satisfies", "")) == req_id:
			out.append(str(t["id"]))
	return out

## True when prerequisite [param req_id] of [param tech] is met: [param req_id] is researched,
## or [param tech] has "accepts_alt": true and a researched tech "satisfies" [param req_id].
func is_requirement_met(tech: Dictionary, req_id: String) -> bool:
	if is_tech_unlocked(req_id):
		return true
	if not bool(tech.get("accepts_alt", false)):
		return false
	for alt_id in get_alternatives_for(req_id):
		if is_tech_unlocked(alt_id):
			return true
	return false

## True when era gate [param tech_id] is met: researched, or any researched tech "satisfies" it.
func is_gate_met(tech_id: String) -> bool:
	if is_tech_unlocked(tech_id):
		return true
	for alt_id in get_alternatives_for(tech_id):
		if is_tech_unlocked(alt_id):
			return true
	return false

## Display name of prerequisite [param req_id] of [param tech]; lists accepted alternatives
## as "Metalurgi Perunggu / Kerajinan Batu Hitam" when [param tech] has "accepts_alt".
func get_requirement_name(tech: Dictionary, req_id: String) -> String:
	var names: Array[String] = [get_tech_name(req_id)]
	if bool(tech.get("accepts_alt", false)):
		for alt_id in get_alternatives_for(req_id):
			names.append(get_tech_name(alt_id))
	return " / ".join(names)

## Display name of era gate [param tech_id] with every alternative that also satisfies it.
func _gate_name(tech_id: String) -> String:
	var names: Array[String] = [get_tech_name(tech_id)]
	for alt_id in get_alternatives_for(tech_id):
		names.append(get_tech_name(alt_id))
	return " / ".join(names)

## "Butuh: ..." text listing the prerequisites of [param tech] ("" if none).
func get_tech_requires_text(tech: Dictionary) -> String:
	var names: Array[String] = []
	for rid in tech.get("requires", []):
		var done: bool = is_requirement_met(tech, str(rid))
		names.append("%s%s" % ["" if done else "", get_requirement_name(tech, str(rid))])
	return "Butuh: " + ", ".join(names) if not names.is_empty() else ""

## {ok, reason}: whether tech [param tech_id] can be researched now (not known, era reached,
## prerequisites met, cost affordable).
func can_research(tech_id: String) -> Dictionary:
	if is_tech_unlocked(tech_id):
		return {"ok": false, "reason": "Sudah diteliti"}
	var tech: Dictionary = _find_tech(tech_id)
	if tech.is_empty():
		return {"ok": false, "reason": "Teknologi tidak ada"}
	if current_era < int(tech["era"]):
		return {"ok": false, "reason": "Zaman belum tercapai"}
	for rid in tech.get("requires", []):
		if not is_requirement_met(tech, str(rid)):
			return {"ok": false, "reason": "Butuh: %s" % get_requirement_name(tech, str(rid))}
	if not _has_costs(tech_cost(tech)):
		return {"ok": false, "reason": "Sumber daya kurang"}
	return {"ok": true, "reason": "Bisa diteliti"}


## What researching [param tech] costs now: its cost less the player's scholars' discount.
func tech_cost(tech: Dictionary) -> Dictionary:
	return GameManager.discounted(tech["cost"])

## Researches [param tech_id]: pays the discounted cost, records its cultural path choice if it has one,
## emits tech_researched and a status message. Returns false when not allowed.
func research_tech(tech_id: String) -> bool:
	var check: Dictionary = can_research(tech_id)
	if not check["ok"]:
		status_message.emit(str(check["reason"]), Color("#fbbf24"))
		return false
	var tech: Dictionary = _find_tech(tech_id)
	_pay_costs(tech_cost(tech))
	unlocked_techs.append(tech_id)
	if tech.has("path"):
		GameManager.set_path_choice(str(tech.get("path_slot", "")), str(tech["path"]))
	tech_researched.emit(tech_id)
	var unlock_txt: String = get_tech_unlock_text(tech_id)
	var msg: String = "Teknologi terbuka: %s!" % tech["name"]
	if unlock_txt != "":
		msg += "  Membuka → " + unlock_txt
	status_message.emit(msg, Color("#38bdf8"))
	state_changed.emit()
	return true

# ---- Era upgrade ----
## {ok, reason}: whether every gate tech of the current era is met (and a higher era exists).
func check_era_techs() -> Dictionary:
	if current_era >= ERAS.size() - 1:
		return {"ok": false, "reason": "Sudah mencapai zaman tertinggi"}
	for req_t in ERAS[current_era]["req_techs"]:
		if not is_gate_met(str(req_t)):
			return {"ok": false, "reason": "Belum riset: %s" % _gate_name(str(req_t))}
	return {"ok": true, "reason": ""}

## {ok, reason}: can the era be upgraded by [param path] ("logam" standard, "lokal" local road)?
func can_upgrade_era(path: String = "logam") -> Dictionary:
	var techs: Dictionary = check_era_techs()
	if not techs["ok"]:
		return techs
	if path == GameManager.PATH_LOKAL and not has_era_alt_path():
		return {"ok": false, "reason": "Tidak ada jalur lokal untuk zaman ini"}
	if not _has_costs(get_era_upgrade_cost(path)):
		return {"ok": false, "reason": "Sumber daya upgrade zaman kurang"}
	return {"ok": true, "reason": "Siap naik zaman!"}

## What an era upgrade by [param path] still needs, one entry per research gate (with the
## accepted alternatives named) and per resource (have/need): {"ok": bool, "text": String,
## "kind": "riset" | "sumber"}.
## The tech panel lists these so a locked road says exactly what is missing.
func get_era_upgrade_checklist(path: String = "logam") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if current_era >= ERAS.size() - 1:
		return out
	for req_t in ERAS[current_era]["req_techs"]:
		out.append({"ok": is_gate_met(str(req_t)), "text": _gate_name(str(req_t)), "kind": "riset"})
	var cost: Dictionary = get_era_upgrade_cost(path)
	for k in cost.keys():
		var have: int = GameManager.get_resource(str(k))
		var need: int = int(cost[k])
		out.append({"ok": have >= need, "text": "%s %d/%d" % [str(k).capitalize(), have, need], "kind": "sumber"})
	return out

## Upgrades the era by [param path]; when the era has two roads, records the road taken
## as a cultural path choice (GameManager.set_path_choice).
func upgrade_era(path: String = "logam") -> bool:
	var check: Dictionary = can_upgrade_era(path)
	if not check["ok"]:
		status_message.emit(str(check["reason"]), Color("#fbbf24"))
		return false
	var alt: Dictionary = GameManager.era_upgrade_alt_costs.get(current_era, {})
	if not GameManager.upgrade_era(path):
		status_message.emit("Upgrade zaman gagal.", Color("#f87171"))
		return false
	if not alt.is_empty():
		GameManager.set_path_choice(str(alt.get("slot", "")), path)
	_announce_new_era()
	return true

## Emits era_upgraded, a toast message and state_changed after the era has advanced.
func _announce_new_era() -> void:
	var new_name: String = get_era_name(current_era)
	era_upgraded.emit(current_era, new_name)
	status_message.emit("SELAMAT! Peradaban naik ke %s!" % new_name, Color("#facc15"))
	state_changed.emit()

# ---- Debug helpers (debug builds only) ----
## Debug: researches every tech up to the current era for free.
func debug_unlock_all_techs() -> void:
	if not is_debug():
		return
	var n: int = 0
	for t in TECH_TREE:
		if int(t["era"]) <= current_era and not is_tech_unlocked(str(t["id"])):
			unlocked_techs.append(str(t["id"]))
			n += 1
	status_message.emit("[DEBUG] %d teknologi dibuka (hingga %s)." % [n, get_era_name(current_era)], Color("#f87171"))
	state_changed.emit()

## Debug: unlocks the current era's techs and jumps to the next era without paying.
func debug_force_upgrade_era() -> void:
	if not is_debug():
		return
	if current_era >= ERAS.size() - 1:
		status_message.emit("[DEBUG] Sudah di zaman tertinggi.", Color("#f87171"))
		return
	# Keep consistent: this era's techs are unlocked too.
	for t in TECH_TREE:   # jaga konsistensi: tech zaman ini ikut terbuka
		if int(t["era"]) <= current_era and not is_tech_unlocked(str(t["id"])):
			unlocked_techs.append(str(t["id"]))
	GameManager.debug_set_era(current_era + 1)
	_announce_new_era()

## Debug: adds [param amount] wood, stone and food to the stockpile.
func debug_grant_resources(amount: int = 100) -> void:
	if not is_debug():
		return
	for res_name in ["kayu", "batu", "makanan"]:
		GameManager.add_resource(res_name, amount)
	status_message.emit("[DEBUG] +%d kayu, batu, makanan." % amount, Color("#f87171"))
	state_changed.emit()

## Debug: gives and equips every craftable item allowed by the current era and techs.
func debug_give_all_gear() -> void:
	if not is_debug():
		return
	for r in CRAFTING_RECIPES:
		var tech_ok: bool = str(r["req_tech"]) == "" or is_tech_unlocked(str(r["req_tech"]))
		if tech_ok and int(r["req_era"]) <= current_era:
			tool_durabilities[str(r["id"])] = _max_dur_of(r)
	for cat in ["axe", "pickaxe", "weapon", "armor"]:
		var best: String = _best_item(cat)
		if best != "":
			equip_item(best)
	status_message.emit("[DEBUG] Semua alat/senjata yang terbuka diberikan.", Color("#f87171"))
	state_changed.emit()

## Debug: clears techs and gear and returns to era 0.
func debug_reset_progress() -> void:
	if not is_debug():
		return
	reset_state()
	GameManager.debug_set_era(0)
	status_message.emit("[DEBUG] Progress teknologi & zaman direset.", Color("#f87171"))
	state_changed.emit()

# ---- Save / load ----
## State for the save file: techs, equipped items and durabilities. Called by GameManager.gd when saving.
func export_state() -> Dictionary:
	return {
		"unlocked_techs": unlocked_techs.duplicate(),
		"equipped_tool": equipped_tool,
		"equipped_weapon": equipped_weapon,
		"equipped_armor": equipped_armor,
		"durabilities": tool_durabilities.duplicate()
	}

## Clears techs, gear and durabilities (new game / before loading).
func reset_state() -> void:
	unlocked_techs.clear()
	tool_durabilities.clear()
	equipped_tool = "tangan_kosong"
	equipped_weapon = "tangan_kosong"
	equipped_armor = ""
	state_changed.emit()

## Restores the state written by [method export_state] from [param d]. An empty [param d] (older save)
## grants all techs of earlier eras. Unknown or broken items are dropped.
func import_state(d: Dictionary) -> void:
	reset_state()
	if d.is_empty():
		# Old save without tech data: assume the techs of earlier eras are known.
		for t in TECH_TREE:
			if int(t["era"]) < current_era:
				unlocked_techs.append(str(t["id"]))
	else:
		for t in d.get("unlocked_techs", []):
			if not unlocked_techs.has(str(t)):
				unlocked_techs.append(str(t))
		var dur: Variant = d.get("durabilities", {})
		if dur is Dictionary:
			for k in dur.keys():
				if int(dur[k]) > 0 and not _find_recipe(str(k)).is_empty():
					tool_durabilities[str(k)] = int(dur[k])
		var et: String = str(d.get("equipped_tool", "tangan_kosong"))
		var ew: String = str(d.get("equipped_weapon", "tangan_kosong"))
		var ea: String = str(d.get("equipped_armor", ""))
		equipped_tool = et if tool_durabilities.has(et) else "tangan_kosong"
		equipped_weapon = ew if tool_durabilities.has(ew) else "tangan_kosong"
		equipped_armor = ea if tool_durabilities.has(ea) else ""
	state_changed.emit()

# ---- GameManager helpers ----
## Stockpile amount of resource [param res_name] (GameManager).
func get_resource_amount(res_name: String) -> int:
	return GameManager.get_resource(res_name)

## True when the stockpile covers every entry of [param cost_dict] (GameManager.has_resources).
func _has_costs(cost_dict: Dictionary) -> bool:
	return GameManager.has_resources(cost_dict)

## Spends every entry of [param cost_dict] from the stockpile (GameManager.spend_resource).
func _pay_costs(cost_dict: Dictionary) -> void:
	for k in cost_dict.keys():
		GameManager.spend_resource(str(k), int(cost_dict[k]))
