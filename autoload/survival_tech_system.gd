extends Node

# ==============================================================================
# SURVIVAL, CRAFTING & TECH SYSTEM  (autoload: SurvivalTechSystem)
# ------------------------------------------------------------------------------
# - Chief itu LEMAH: dengan tangan kosong hanya bisa memetik berry, memungut
#   dahan jatuh & kerikil. Menebang pohon / memecah batu WAJIB pakai alat.
# - Alat/senjata/pelindung dibuat lewat crafting, terkunci oleh TEKNOLOGI.
# - Teknologi juga membuka BENTUK RUMAH / BANGUNAN baru (GameManager.buildings
#   punya field "req_tech").
# - Naik zaman butuh: semua tech syarat zaman + biaya resource (GameManager).
# - Era disimpan di GameManager.current_era (satu sumber kebenaran).
# ==============================================================================

signal tool_changed(tool_id: String, durability: int, max_durability: int)
signal item_crafted(recipe_id: String)
signal tech_researched(tech_id: String)
signal era_upgraded(new_era_index: int, era_name: String)
signal status_message(text: String, color: Color)
signal state_changed   # apa pun yang berubah (UI cukup dengar ini)

# Matikan sebelum rilis. Tombol debug hanya muncul di build debug.
const DEBUG_ENABLED := true
const VERSION := 5   # naikkan tiap perubahan; tampil di panel Output saat game mulai

# ==================== DEFINISI ZAMAN ====================
## Eras of the active ruleset (rules.json "eras"): name, desc, req_techs (era gate techs),
## upgrade_cost, alt_upgrade. Era names and upgrade costs are mirrored in GameManager.
var ERAS: Array[Dictionary] = Rulesets.dicts(Rulesets.rules()["eras"])

# ==================== POHON TEKNOLOGI ====================
# requires = tech lain yang harus selesai dulu.
# Resep & bangunan yang dibuka dihitung otomatis dari field "req_tech" mereka.
var TECH_TREE: Array[Dictionary] = Rulesets.dicts(Rulesets.rules()["techs"])

# ==================== RESEP CRAFTING ====================
# category: axe | pickaxe | weapon | armor
# axe/pickaxe -> "power" | weapon -> "damage" (+ "ranged") | armor -> "reduction"
# material: kayu | batu | obsidian | perunggu | besi  (bonus Asah Batu hanya kayu/batu)
var CRAFTING_RECIPES: Array[Dictionary] = Rulesets.dicts(Rulesets.rules()["recipes"])

# ==================== ATURAN PANEN ====================
# Chief lemah: tanpa alat hanya "berry", "dahan", "kerikil".
# hardness / kekuatan alat = pengali waktu kerja (lebih kecil = lebih cepat).
var BASE_GATHER_RULES: Dictionary = Rulesets.rules()["gather"]

## Base rules plus one pickaxe rule per ore node type, built from UniqueResources.DATA (story-002).
var GATHER_RULES: Dictionary = _build_gather_rules()

func _build_gather_rules() -> Dictionary:
	var rules: Dictionary = BASE_GATHER_RULES.duplicate(true)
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

# ==================== STATE ====================
var unlocked_techs: Array[String] = []
var equipped_tool: String = "tangan_kosong"
var equipped_weapon: String = "tangan_kosong"
var equipped_armor: String = ""
var tool_durabilities: Dictionary = {}   # id item (alat/senjata/pelindung) -> durability

# Era disimpan di GameManager (satu sumber kebenaran)
var current_era: int:
	get:
		return GameManager.current_era
	set(value):
		GameManager.current_era = value

func _ready() -> void:
	add_to_group("survival_tech_system")
	print("[SurvivalTechSystem] versi %d siap" % VERSION)

func is_debug() -> bool:
	return DEBUG_ENABLED and OS.is_debug_build()

# ==================== INFO ZAMAN ====================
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

# ==================== ITEM: DATA & KEKUATAN ====================
func _find_recipe(recipe_id: String) -> Dictionary:
	for r in CRAFTING_RECIPES:
		if r["id"] == recipe_id:
			return r
	return {}

func _find_tech(tech_id: String) -> Dictionary:
	for t in TECH_TREE:
		if t["id"] == tech_id:
			return t
	return {}

func get_tech_name(tech_id: String) -> String:
	return str(_find_tech(tech_id).get("name", tech_id))

func _has_asah_bonus(recipe: Dictionary) -> bool:
	return is_tech_unlocked("asah_batu") and str(recipe.get("material", "")) in ["kayu", "batu"]

func _power_of(recipe: Dictionary) -> int:
	if recipe.is_empty():
		return 1
	return int(recipe.get("power", 1)) + (1 if _has_asah_bonus(recipe) else 0)

func _max_dur_of(recipe: Dictionary) -> int:
	var d: int = int(recipe.get("max_durability", 1))
	if _has_asah_bonus(recipe):
		d = int(float(d) * 1.35)
	return d

func _score_of(recipe: Dictionary) -> float:
	match str(recipe.get("category", "")):
		"axe", "pickaxe":
			return float(_power_of(recipe))
		"weapon":
			return float(recipe.get("damage", 0))
		"armor":
			return float(recipe.get("reduction", 0.0)) * 100.0
	return 0.0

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

func get_item_name(item_id: String) -> String:
	if item_id == "tangan_kosong" or item_id == "":
		return "Tangan Kosong"
	return str(_find_recipe(item_id).get("name", item_id))

func get_item_label(item_id: String) -> String:
	if item_id == "tangan_kosong" or item_id == "":
		return "—"
	var dur: int = int(tool_durabilities.get(item_id, 0))
	return "%s (%d)" % [get_item_name(item_id), dur]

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

# Kunci visual untuk renderer sprite chief: "<jenis>:<material>" atau "" (tangan kosong / pelindung)
func get_held_visual_key(item_id: String) -> String:
	if item_id == "" or item_id == "tangan_kosong":
		return ""
	var r: Dictionary = _find_recipe(item_id)
	if r.is_empty() or str(r["category"]) == "armor":
		return ""
	var kind: String = ""
	for pair in [["kapak", "axe"], ["beliung", "pickaxe"], ["tombak", "spear"], ["gada", "club"], ["pedang", "sword"], ["busur", "bow"], ["tongkat", "stick"]]:
		if item_id.begins_with(str(pair[0])):
			kind = str(pair[1])
	if kind == "":
		return ""
	return "%s:%s" % [kind, str(r.get("material", "kayu"))]

# ==================== ALAT (kompatibel dengan kode lama) ====================
func get_equipped_recipe() -> Dictionary:
	return _find_recipe(equipped_tool)

func get_equipped_name() -> String:
	return get_item_name(equipped_tool)

func has_axe() -> bool:
	return _best_item("axe") != ""

func has_pickaxe() -> bool:
	return _best_item("pickaxe") != ""

# category kosong -> kekuatan alat yang sedang dipakai (1 = tangan kosong)
func get_tool_power(category: String = "") -> int:
	if category == "":
		return _power_of(get_equipped_recipe())
	var tid: String = _best_item(category)
	return _power_of(_find_recipe(tid)) if tid != "" else 1

func use_equipped_tool(wear: int = 1) -> void:
	if equipped_tool != "tangan_kosong":
		_wear_item(equipped_tool, wear)

func equip_tool(tool_id: String) -> void:
	if tool_id == "tangan_kosong":
		equipped_tool = "tangan_kosong"
		tool_changed.emit("tangan_kosong", 0, 0)
		state_changed.emit()
	else:
		equip_item(tool_id)

func is_equipped(item_id: String) -> bool:
	return item_id == equipped_tool or item_id == equipped_weapon or item_id == equipped_armor

# Kurangi durability alat yang dipakai untuk jenis panen ini (tanpa memberi hasil)
func wear_tool_for(kind: String, wear: int = 1) -> void:
	var rule: Dictionary = GATHER_RULES.get(kind, {})
	if rule.is_empty() or str(rule["tool"]) == "":
		return
	var tid: String = _best_item(str(rule["tool"]))
	if tid != "":
		equipped_tool = tid
		_wear_item(tid, wear)

# Ganti senjata: tangan kosong -> senjata yang dimiliki -> ... (tombol Q)
func cycle_weapon() -> void:
	var owned: Array[String] = ["tangan_kosong"]
	for r in CRAFTING_RECIPES:
		if str(r["category"]) == "weapon" and int(tool_durabilities.get(r["id"], 0)) > 0:
			owned.append(str(r["id"]))
	var i: int = owned.find(equipped_weapon)
	equipped_weapon = owned[(i + 1) % owned.size()]
	status_message.emit("Senjata: %s" % get_item_name(equipped_weapon), Color("#93c5fd"))
	state_changed.emit()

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

func _wear_item(item_id: String, wear: int = 1) -> void:
	if not tool_durabilities.has(item_id):
		return
	var r: Dictionary = _find_recipe(item_id)
	var cat: String = str(r.get("category", ""))
	var cur: int = int(tool_durabilities[item_id]) - wear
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

# ==================== PANEN (dipanggil script pohon / batu / berry) ====================
# Pola pakai:
#   var chk = tech.check_gather("pohon")          # tanpa efek samping
#   if not chk.ok: tampilkan chk.reason; return
#   ... durasi kerja = durasi_dasar * chk.time_mult ...
#   var jumlah = tech.complete_gather("pohon")    # kurangi durability, kembalikan hasil
#   GameManager.add_resource("kayu", jumlah)      # atau complete_gather(kind, true)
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

# ==================== WARGA (NPC pekerja) ====================
func villagers_can_chop() -> bool:
	return is_tech_unlocked("pembagian_kerja")

func villagers_can_mine() -> bool:
	return is_tech_unlocked("pembagian_kerja")

# Pengali kecepatan kerja warga (1.0 = normal)
func get_villager_work_speed(kind: String = "") -> float:
	var s: float = 1.0
	if is_tech_unlocked("asah_batu"):
		s *= 1.3
	if is_tech_unlocked("ahli_tebang") and kind in ["pohon", "pohon_besar"]:
		s *= 2.0
	return s

func get_villager_yield_bonus() -> int:
	return 1 if is_tech_unlocked("logistik_desa") else 0

# ==================== PERTEMPURAN ====================
func get_weapon_recipe() -> Dictionary:
	return _find_recipe(equipped_weapon)

func get_attack_damage() -> int:
	var r: Dictionary = get_weapon_recipe()
	return int(r.get("damage", 1)) if not r.is_empty() else 1

func is_weapon_ranged() -> bool:
	return get_weapon_recipe().get("ranged", false) == true

func get_weapon_name() -> String:
	return get_item_name(equipped_weapon)

# Panggil sekali tiap serangan mengenai musuh
func use_weapon(wear: int = 1) -> void:
	if equipped_weapon != "tangan_kosong":
		_wear_item(equipped_weapon, wear)

func get_damage_reduction() -> float:
	var r: Dictionary = _find_recipe(equipped_armor)
	return float(r.get("reduction", 0.0)) if not r.is_empty() else 0.0

# Dipanggil GameManager.take_player_damage
func modify_incoming_damage(amount: int) -> int:
	if equipped_armor == "":
		return amount
	var red: float = get_damage_reduction()
	_wear_item(equipped_armor, 1)
	return maxi(1, int(round(float(amount) * (1.0 - red))))

# ==================== CRAFTING ====================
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

# ==================== TEKNOLOGI ====================
func is_tech_unlocked(tech_id: String) -> bool:
	return unlocked_techs.has(tech_id)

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

# Nama gerbang zaman beserta semua alternatif yang memenuhinya.
func _gate_name(tech_id: String) -> String:
	var names: Array[String] = [get_tech_name(tech_id)]
	for alt_id in get_alternatives_for(tech_id):
		names.append(get_tech_name(alt_id))
	return " / ".join(names)

func get_tech_requires_text(tech: Dictionary) -> String:
	var names: Array[String] = []
	for rid in tech.get("requires", []):
		var done: bool = is_requirement_met(tech, str(rid))
		names.append("%s%s" % ["" if done else "", get_requirement_name(tech, str(rid))])
	return "Butuh: " + ", ".join(names) if not names.is_empty() else ""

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

# ==================== UPGRADE ZAMAN ====================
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

func _announce_new_era() -> void:
	var new_name: String = get_era_name(current_era)
	era_upgraded.emit(current_era, new_name)
	status_message.emit("SELAMAT! Peradaban naik ke %s!" % new_name, Color("#facc15"))
	state_changed.emit()

# ==================== DEBUG ====================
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

func debug_force_upgrade_era() -> void:
	if not is_debug():
		return
	if current_era >= ERAS.size() - 1:
		status_message.emit("[DEBUG] Sudah di zaman tertinggi.", Color("#f87171"))
		return
	for t in TECH_TREE:   # jaga konsistensi: tech zaman ini ikut terbuka
		if int(t["era"]) <= current_era and not is_tech_unlocked(str(t["id"])):
			unlocked_techs.append(str(t["id"]))
	GameManager.debug_set_era(current_era + 1)
	_announce_new_era()

func debug_grant_resources(amount: int = 100) -> void:
	if not is_debug():
		return
	for res_name in ["kayu", "batu", "makanan"]:
		GameManager.add_resource(res_name, amount)
	status_message.emit("[DEBUG] +%d kayu, batu, makanan." % amount, Color("#f87171"))
	state_changed.emit()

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

func debug_reset_progress() -> void:
	if not is_debug():
		return
	reset_state()
	GameManager.debug_set_era(0)
	status_message.emit("[DEBUG] Progress teknologi & zaman direset.", Color("#f87171"))
	state_changed.emit()

# ==================== SAVE / LOAD ====================
func export_state() -> Dictionary:
	return {
		"unlocked_techs": unlocked_techs.duplicate(),
		"equipped_tool": equipped_tool,
		"equipped_weapon": equipped_weapon,
		"equipped_armor": equipped_armor,
		"durabilities": tool_durabilities.duplicate()
	}

func reset_state() -> void:
	unlocked_techs.clear()
	tool_durabilities.clear()
	equipped_tool = "tangan_kosong"
	equipped_weapon = "tangan_kosong"
	equipped_armor = ""
	state_changed.emit()

func import_state(d: Dictionary) -> void:
	reset_state()
	if d.is_empty():
		# Save lama tanpa data tech: anggap tech zaman sebelumnya sudah dikuasai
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

# ==================== HELPER GAMEMANAGER ====================
func get_resource_amount(res_name: String) -> int:
	return GameManager.get_resource(res_name)

func _has_costs(cost_dict: Dictionary) -> bool:
	return GameManager.has_resources(cost_dict)

func _pay_costs(cost_dict: Dictionary) -> void:
	for k in cost_dict.keys():
		GameManager.spend_resource(str(k), int(cost_dict[k]))
