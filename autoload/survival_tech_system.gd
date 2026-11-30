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
# Nama asli diambil dari GameManager.era_names; biaya naik zaman dari
# GameManager.era_upgrade_costs. Di sini hanya syarat teknologi.
const ERAS: Array[Dictionary] = [
	{
		"name": "Zaman Batu Tua",
		"desc": "Bertahan hidup dengan memungut dahan jatuh dan kerikil. Chief masih lemah.",
		"req_techs": ["perkakas_batu", "pembagian_kerja", "konstruksi_awal"]
	},
	{
		"name": "Zaman Batu Muda",
		"desc": "Perkakas batu terasah, pembagian tugas teratur, dan rumah yang lebih layak.",
		"req_techs": ["asah_batu", "logistik_desa"]
	},
	{
		"name": "Zaman Perunggu",
		"desc": "Pengolahan logam perunggu untuk menaklukkan hutan lebat.",
		"req_techs": ["metalurgi_perunggu", "ahli_tebang", "peleburan_besi"]
	},
	{
		"name": "Zaman Besi",
		"desc": "Peradaban maju dengan perkakas dan senjata besi terkuat.",
		"req_techs": []
	}
]

# ==================== POHON TEKNOLOGI ====================
# requires = tech lain yang harus selesai dulu.
# Resep & bangunan yang dibuka dihitung otomatis dari field "req_tech" mereka.
const TECH_TREE: Array[Dictionary] = [
	# ---------- Era 0: Zaman Batu Tua ----------
	{"id": "perkakas_batu", "era": 0, "name": "Perkakas Batu Dasar",
		"desc": "Mengikat batu pada kayu: kapak & beliung pertama.",
		"cost": {"kayu": 2, "batu": 1}, "requires": []},
	{"id": "pembagian_kerja", "era": 0, "name": "Pembagian Tugas Warga",
		"desc": "Warga dapat menebang pohon dan menambang batu.",
		"cost": {"kayu": 6, "makanan": 5}, "requires": []},
	{"id": "konstruksi_awal", "era": 0, "name": "Konstruksi Kayu Awal",
		"desc": "Pengetahuan dasar membangun tempat tinggal dari kayu.",
		"cost": {"kayu": 10, "batu": 6}, "requires": []},
	{"id": "senjata_primitif", "era": 0, "name": "Senjata & Pelindung Primitif",
		"desc": "Tombak kayu, gada batu, dan pakaian kulit untuk melawan hewan buas.",
		"cost": {"kayu": 5, "batu": 3, "makanan": 3}, "requires": ["perkakas_batu"]},

	# ---------- Era 1: Zaman Batu Muda ----------
	{"id": "asah_batu", "era": 1, "name": "Teknik Asah Batu",
		"desc": "Alat batu/kayu +1 kekuatan & +35% awet. Kerja warga +30%.",
		"cost": {"kayu": 25, "batu": 25}, "requires": ["perkakas_batu"]},
	{"id": "logistik_desa", "era": 1, "name": "Logistik & Gudang Desa",
		"desc": "Hasil kerja warga +1 per tebangan/tambangan.",
		"cost": {"kayu": 35, "makanan": 25}, "requires": ["pembagian_kerja"]},
	{"id": "arsitektur_panggung", "era": 1, "name": "Arsitektur Rumah Panggung",
		"desc": "Rumah di atas tiang kayu: aman dari banjir dan hewan.",
		"cost": {"kayu": 30, "batu": 15}, "requires": ["konstruksi_awal"]},
	{"id": "pondasi_batu", "era": 1, "name": "Pondasi & Dinding Batu",
		"desc": "Menyusun batu menjadi dinding rumah yang kokoh.",
		"cost": {"kayu": 20, "batu": 40}, "requires": ["asah_batu", "konstruksi_awal"]},
	{"id": "tombak_asah", "era": 1, "name": "Mata Tombak Terasah",
		"desc": "Senjata batu terasah dan busur kayu untuk berburu.",
		"cost": {"kayu": 15, "batu": 30}, "requires": ["asah_batu", "senjata_primitif"]},

	# ---------- Era 2: Zaman Perunggu ----------
	{"id": "metalurgi_perunggu", "era": 2, "name": "Metalurgi Perunggu",
		"desc": "Melebur tembaga & timah: perkakas logam pertama.",
		"cost": {"kayu": 60, "batu": 60, "tembaga": 12}, "requires": ["asah_batu"],
		"path": "logam", "path_slot": "perunggu"},
	# Jalur lokal (story 002): tanpa tembaga tetap mencapai tingkat yang sama.
	# "satisfies" = tech ini dihitung memenuhi syarat zaman / prasyarat "accepts_alt".
	{"id": "kerajinan_obsidian", "era": 2, "name": "Kerajinan Batu Hitam",
		"desc": "Mengasah obsidian dan tulang menjadi perkakas tajam tanpa logam. Jalur budaya lokal.",
		"cost": {"kayu": 70, "batu": 90, "makanan": 30}, "requires": ["asah_batu"],
		"satisfies": "metalurgi_perunggu", "path": "lokal", "path_slot": "perunggu"},
	{"id": "ahli_tebang", "era": 2, "name": "Regu Penebang Ahli",
		"desc": "Warga menebang pohon 2x lebih cepat.",
		"cost": {"kayu": 80, "makanan": 50}, "requires": ["logistik_desa"]},
	{"id": "peleburan_besi", "era": 2, "name": "Peleburan Bijih Besi",
		"desc": "Tungku bersuhu tinggi: gerbang menuju Zaman Besi.",
		"cost": {"kayu": 90, "batu": 80, "makanan": 40}, "requires": ["metalurgi_perunggu"],
		"accepts_alt": true},
	{"id": "senjata_perunggu", "era": 2, "name": "Senjata & Baju Perunggu",
		"desc": "Pedang, tombak, dan baju perunggu.",
		"cost": {"kayu": 55, "batu": 50}, "requires": ["metalurgi_perunggu", "tombak_asah"]},
	{"id": "arsitektur_joglo", "era": 2, "name": "Arsitektur Rumah Joglo",
		"desc": "Rumah besar beratap tinggi dengan tiang utama (soko guru).",
		"cost": {"kayu": 90, "batu": 50}, "requires": ["arsitektur_panggung"]},

	# ---------- Era 3: Zaman Besi ----------
	{"id": "tempa_besi", "era": 3, "name": "Tempa Besi",
		"desc": "Menempa kapak & beliung besi yang nyaris tak mudah patah.",
		"cost": {"kayu": 140, "batu": 120}, "requires": ["peleburan_besi"]},
	{"id": "senjata_besi", "era": 3, "name": "Senjata & Baju Besi",
		"desc": "Pedang dan baju besi untuk menghadapi ancaman terbesar.",
		"cost": {"kayu": 130, "batu": 110, "makanan": 60}, "requires": ["tempa_besi", "senjata_perunggu"]},
	{"id": "arsitektur_benteng", "era": 3, "name": "Arsitektur Benteng & Rumah Bangsawan",
		"desc": "Dinding tebal, menara, dan rumah kepala suku yang megah.",
		"cost": {"kayu": 160, "batu": 180}, "requires": ["pondasi_batu", "tempa_besi"]}
]

# ==================== RESEP CRAFTING ====================
# category: axe | pickaxe | weapon | armor
# axe/pickaxe -> "power" | weapon -> "damage" (+ "ranged") | armor -> "reduction"
# material: kayu | batu | obsidian | perunggu | besi  (bonus Asah Batu hanya kayu/batu)
const CRAFTING_RECIPES: Array[Dictionary] = [
	# ----- Perkakas -----
	{"id": "kapak_batu", "name": "Kapak Batu", "category": "axe", "material": "batu",
		"power": 2, "max_durability": 35, "req_tech": "perkakas_batu", "req_era": 0,
		"cost": {"kayu": 3, "batu": 2},
		"desc": "Menebang pohon (lambat). Pohon besar butuh waktu lama."},
	{"id": "beliung_batu", "name": "Beliung Batu", "category": "pickaxe", "material": "batu",
		"power": 2, "max_durability": 35, "req_tech": "perkakas_batu", "req_era": 0,
		"cost": {"kayu": 3, "batu": 3},
		"desc": "Memecah bongkahan batu besar."},
	{"id": "kapak_perunggu", "name": "Kapak Perunggu", "category": "axe", "material": "perunggu",
		"power": 5, "max_durability": 85, "req_tech": "metalurgi_perunggu", "req_era": 2,
		"cost": {"kayu": 12, "batu": 10},
		"desc": "Kapak logam: menebang jauh lebih cepat."},
	{"id": "beliung_perunggu", "name": "Beliung Perunggu", "category": "pickaxe", "material": "perunggu",
		"power": 5, "max_durability": 85, "req_tech": "metalurgi_perunggu", "req_era": 2,
		"cost": {"kayu": 10, "batu": 14},
		"desc": "Bisa memecah batu keras yang tak tertembus beliung batu."},
	{"id": "kapak_obsidian", "name": "Kapak Obsidian", "category": "axe", "material": "obsidian",
		"power": 4, "max_durability": 60, "req_tech": "kerajinan_obsidian", "req_era": 2,
		"cost": {"kayu": 8, "batu": 12},
		"desc": "Kapak batu hitam bertangkai tulang: tajam, tanpa logam."},
	{"id": "beliung_obsidian", "name": "Beliung Obsidian", "category": "pickaxe", "material": "obsidian",
		"power": 4, "max_durability": 60, "req_tech": "kerajinan_obsidian", "req_era": 2,
		"cost": {"kayu": 8, "batu": 14},
		"desc": "Beliung batu hitam: lebih kuat dari batu biasa, tapi bijih besi masih terlalu keras."},
	{"id": "kapak_besi", "name": "Kapak Besi", "category": "axe", "material": "besi",
		"power": 8, "max_durability": 140, "req_tech": "tempa_besi", "req_era": 3,
		"cost": {"kayu": 18, "batu": 20},
		"desc": "Kapak terbaik. Pohon raksasa pun tumbang cepat."},
	{"id": "beliung_besi", "name": "Beliung Besi", "category": "pickaxe", "material": "besi",
		"power": 8, "max_durability": 140, "req_tech": "tempa_besi", "req_era": 3,
		"cost": {"kayu": 16, "batu": 24},
		"desc": "Beliung terbaik untuk batu terkeras."},

	# ----- Senjata -----
	{"id": "tongkat_kayu", "name": "Tongkat Kayu", "category": "weapon", "material": "kayu",
		"damage": 3, "max_durability": 25, "req_tech": "", "req_era": 0,
		"cost": {"kayu": 2},
		"desc": "Lebih baik daripada tangan kosong. Hanya cukup untuk hewan kecil."},
	{"id": "tombak_kayu", "name": "Tombak Kayu", "category": "weapon", "material": "kayu",
		"damage": 7, "max_durability": 30, "req_tech": "senjata_primitif", "req_era": 0,
		"cost": {"kayu": 4, "batu": 1},
		"desc": "Ujung kayu yang dikeraskan dengan api."},
	{"id": "gada_batu", "name": "Gada Batu", "category": "weapon", "material": "batu",
		"damage": 10, "max_durability": 28, "req_tech": "senjata_primitif", "req_era": 0,
		"cost": {"kayu": 3, "batu": 4},
		"desc": "Berat dan menghancurkan, tapi cepat aus."},
	{"id": "tombak_batu", "name": "Tombak Batu", "category": "weapon", "material": "batu",
		"damage": 15, "max_durability": 45, "req_tech": "tombak_asah", "req_era": 1,
		"cost": {"kayu": 6, "batu": 8},
		"desc": "Mata tombak batu terasah, tajam dan seimbang."},
	{"id": "busur_kayu", "name": "Busur Kayu", "category": "weapon", "material": "kayu", "ranged": true,
		"damage": 12, "max_durability": 40, "req_tech": "tombak_asah", "req_era": 1,
		"cost": {"kayu": 10, "batu": 2},
		"desc": "Senjata jarak jauh untuk berburu dari kejauhan."},
	{"id": "tombak_perunggu", "name": "Tombak Perunggu", "category": "weapon", "material": "perunggu",
		"damage": 22, "max_durability": 65, "req_tech": "senjata_perunggu", "req_era": 2,
		"cost": {"kayu": 7, "batu": 12},
		"desc": "Mata tombak logam yang menembus kulit tebal."},
	{"id": "pedang_perunggu", "name": "Pedang Perunggu", "category": "weapon", "material": "perunggu",
		"damage": 26, "max_durability": 70, "req_tech": "senjata_perunggu", "req_era": 2,
		"cost": {"kayu": 8, "batu": 18},
		"desc": "Pedang cor perunggu, simbol kekuatan."},
	{"id": "pedang_besi", "name": "Pedang Besi", "category": "weapon", "material": "besi",
		"damage": 42, "max_durability": 130, "req_tech": "senjata_besi", "req_era": 3,
		"cost": {"kayu": 14, "batu": 32},
		"desc": "Senjata terkuat. Tajam, awet, dan mematikan."},

	# ----- Pelindung -----
	{"id": "pakaian_kulit", "name": "Pakaian Kulit Hewan", "category": "armor", "material": "kulit",
		"reduction": 0.15, "max_durability": 40, "req_tech": "senjata_primitif", "req_era": 0,
		"cost": {"kayu": 4, "makanan": 6},
		"desc": "Mengurangi damage 15%. Aus saat terkena serangan."},
	{"id": "baju_perunggu", "name": "Baju Perunggu", "category": "armor", "material": "perunggu",
		"reduction": 0.30, "max_durability": 80, "req_tech": "senjata_perunggu", "req_era": 2,
		"cost": {"kayu": 10, "batu": 20, "makanan": 10},
		"desc": "Lempeng perunggu di dada dan bahu."},
	{"id": "baju_besi", "name": "Baju Besi", "category": "armor", "material": "besi",
		"reduction": 0.45, "max_durability": 140, "req_tech": "senjata_besi", "req_era": 3,
		"cost": {"kayu": 14, "batu": 36, "makanan": 12},
		"desc": "Perlindungan terbaik zamannya."}
]

# ==================== ATURAN PANEN ====================
# Chief lemah: tanpa alat hanya "berry", "dahan", "kerikil".
# hardness / kekuatan alat = pengali waktu kerja (lebih kecil = lebih cepat).
const BASE_GATHER_RULES := {
	"berry": {"tool": "", "resource": "makanan", "yield": 2},
	"dahan": {"tool": "", "resource": "kayu", "yield": 1},
	"kerikil": {"tool": "", "resource": "batu", "yield": 1},
	"pohon": {"tool": "axe", "min_power": 1, "hardness": 3.0, "resource": "kayu", "yield": 3,
		"need_msg": "Tanganmu terlalu lemah menebang pohon. Buat Kapak dulu [C]."},
	"pohon_besar": {"tool": "axe", "min_power": 2, "hardness": 8.0, "resource": "kayu", "yield": 6,
		"need_msg": "Pohon sebesar ini butuh kapak. Buat Kapak dulu [C]."},
	"batu_besar": {"tool": "pickaxe", "min_power": 1, "hardness": 3.0, "resource": "batu", "yield": 3,
		"need_msg": "Batu besar tak bisa dipecah dengan tangan kosong. Buat Beliung dulu [C]."},
	"batu_keras": {"tool": "pickaxe", "min_power": 5, "hardness": 8.0, "resource": "batu", "yield": 6,
		"need_msg": "Batu keras butuh beliung logam (Perunggu ke atas)."}
}

## Base rules plus one pickaxe rule per ore node type, built from UniqueResources.DATA (story-002).
var GATHER_RULES: Dictionary = _build_gather_rules()

static func _build_gather_rules() -> Dictionary:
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
		names.append("%s%s" % ["✔ " if done else "", get_requirement_name(tech, str(rid))])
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
	if not _has_costs(tech["cost"]):
		return {"ok": false, "reason": "Sumber daya kurang"}
	return {"ok": true, "reason": "Bisa diteliti"}

func research_tech(tech_id: String) -> bool:
	var check: Dictionary = can_research(tech_id)
	if not check["ok"]:
		status_message.emit(str(check["reason"]), Color("#fbbf24"))
		return false
	var tech: Dictionary = _find_tech(tech_id)
	_pay_costs(tech["cost"])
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
