# art_snapshot.gd — pasang di scene kosong, jalankan dengan F6
extends Node

const TAG := "before6"   # ganti jadi "after" setelah refaktor

const NAMES := ["wood_0","wood_1","wood_2","wood_3","wood_4","wood_5","food_0","food_1",
	"forest_fern","wildflower","stone","stump","fallen_log","bridge","berry_field",
	"campfire_0","campfire_3","ancient_tent","copper_ore","iron_ore","gold_ore",
	"icon_wood","icon_stone","icon_food","icon_copper","icon_iron","icon_gold","icon_fiber",
	"icon_hide","icon_bone","icon_flint","icon_clay","icon_resin","icon_bag","icon_heart",
	"icon_meat","icon_citizens","icon_relation","meat_drop",
	"fauna_rabbit_1","fauna_rabbit_2","fauna_chicken_1","fauna_deer_2","fauna_boar_1",
	"fauna_wolf_2","fauna_tiger_1","fauna_mammoth_1","fauna_cave_lion_2","fauna_cave_bear_1",
	"fauna_woolly_rhino_2","ancient_house","wooden_hut","stone_house","stilt_house",
	"stilt_house_roof","joglo_house","village_fort","bronze_workshop,","village_granary","village_granary_roof","joglo_house_roof","noble_house",
	"noble_house_roof","village_fort_roof","obsidian_workshop",]

func _h(tex: Texture2D) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(tex.get_image().get_data())
	return ctx.finish().hex_encode()
	
func _humanoid(out: Dictionary) -> void:
	var dirs := ["down", "diag_down", "side", "diag_up", "up"]
	var helds := ["", "axe:stone", "spear:iron", "bow:wood", "sword:bronze", "pickaxe:bronze", "club:wood", "stick"]
	# 1. semua arah x fase x gaya rambut x gender
	for g in ["male", "female"]:
		for hs in range(5):
			for di in range(5):
				var look := {"gender": g, "features": (hs + di) % 6, "skin_index": (hs + di) % 3,
					"hair_index": (hs * 2 + di) % 4, "outfit_index": (hs + di) % 3, "hair_style": hs,
					"face_shape": (hs + di) % 4, "hair_texture": (hs * 3 + di) % 4}
				out["w_%s_hs%d_%s" % [g, hs, dirs[di]]] = _h(PixelArtFactory.draw_player(
					dirs[di], di, di % 2 == 0, (hs + di) % 4, look, helds[(hs + di) % helds.size()]))
	# 2. kelompok wajah x karakter wajah
	for feat in range(6):
		for shape in range(4):
			var look := {"gender": "male", "features": feat, "face_shape": shape, "skin_index": 1,
				"hair_index": 0, "outfit_index": 0, "hair_style": 3}
			out["f_%d_%d" % [feat, shape]] = _h(PixelArtFactory.draw_player("down", 0, false, 1, look))
	# 3. era x job x gender
	for g in ["male", "female"]:
		for era in [0, 1, 2, 3, 5, 7, 8, 9, 10, 11]:
			for job in ["", "soldier", "merchant", "scholar", "sculptor", "student"]:
				var look := {"gender": g, "features": era % 6, "skin_index": era % 3, "hair_index": era % 4,
					"outfit_index": era % 3, "hair_style": era % 5, "face_shape": era % 4, "job": job}
				out["e_%s_%d_%s" % [g, era, job]] = _h(PixelArtFactory.draw_npc("diag_down", 1, false, era, look))
		for era in [0, 3, 7, 9, 11]:
			var lk := {"gender": g, "features": 2, "skin_index": 1, "hair_index": 1, "outfit_index": 1,
				"hair_style": 1, "face_shape": 3}
			out["c_%s_%d" % [g, era]] = _h(PixelArtFactory.draw_player("side", 2, true, era, lk, "axe:iron"))
	# 4. portrait: jalur rig (skala 6, mode detail) dan jalur CharacterComposer
	for expr in ["neutral", "happy", "doubtful", "proud"]:
		for feat in [0, 1, 4, 5]:
			var look := {"gender": "female" if feat % 2 == 1 else "male", "features": feat,
				"face_shape": feat % 4, "skin_index": 1, "hair_index": 0, "outfit_index": 0,
				"hair_style": feat % 5, "hair_texture": feat % 4}
			out["p_%s_%d" % [expr, feat]] = _h(PixelArtFactory._hm_make("down", 0, -1.0, false, 0, look,
				look["gender"] == "female", true, 6, Rect2i(12, 0, 24, 30), "", expr))
			out["pc_%s_%d" % [expr, feat]] = _h(PixelArtFactory.draw_portrait(look, 0, "down", 6, true, expr))

func _palettes(out: Dictionary) -> void:
	for era in [0, 1, 3, 5, 7, 8, 9, 10, 11]:
		for g in ["male", "female"]:
			for job in ["", "soldier", "merchant", "scholar", "sculptor", "student"]:
				var look := {"gender": g, "features": era % 6, "skin_index": era % 3, "hair_index": era % 4,
					"outfit_index": era % 3, "hair_style": era % 5, "face_shape": era % 4, "job": job}
				out["pal_%s_%d_%s" % [g, era, job]] = str(PixelArtFactory.get_appearance_colors(look, era, era % 2 == 0)).md5_text()

func _houses(out: Dictionary) -> void:
	for id in ["stilt_house", "joglo_house", "stone_house"]:
		for v in range(6):
			var got: Array = []
			var cb := func(pair: Array) -> void: got.append(pair)
			var ready_now: Array = PixelArtFactory.house_look(id, v, cb)
			if not ready_now.is_empty():
				got.append(ready_now)
			var tries: int = 0
			while got.is_empty() and tries < 900:
				await get_tree().process_frame
				tries += 1
			var key := "house_%s_%d" % [id, v]
			if got.is_empty():
				out[key] = "TIMEOUT"
				continue
			var pair: Array = got[0]
			out[key] = [_h(pair[0]) if pair[0] != null else "", _h(pair[1]) if pair[1] != null else ""]

func _ready() -> void:
	var out := {}
	for n in NAMES:
		out[n] = _h(PixelArtFactory.get_sprite(n))
	var look := {"gender":"male","features":4,"skin_index":1,"hair_index":0,
		"outfit_index":0,"hair_style":1,"face_shape":0}
	for era in [0, 2, 3, 8, 11]:
		out["chief_%d" % era] = _h(PixelArtFactory.draw_player("down", 0, false, era, look))
		out["npc_%d" % era] = _h(PixelArtFactory.draw_npc("side", 1, false, era, look))
	for t in ["stone_tools","division_of_labor","early_construction","primitive_weapons",
			"stone_sharpening","village_logistics","stilt_architecture","stone_foundations",
			"sharpened_spears","bronze_metallurgy","obsidian_craft","expert_felling",
			"iron_smelting","bronze_weapons","joglo_architecture","iron_forging",
			"iron_weapons","fortification","id_tidak_dikenal"]:
		out["tech_" + t] = _h(PixelArtFactory.get_tech_icon(t))
	for r in ["stone_axe","stone_pickaxe","wooden_stick","wooden_club","stone_spear","wooden_bow",
			"bronze_sword","iron_sword","obsidian_axe","iron_pickaxe","leather_clothes","iron_armor"]:
		out["item_" + r] = _h(PixelArtFactory.get_item_icon(r))
	out["atlas"] = _h(PixelArtFactory.create_environment_atlas())
	_humanoid(out)
	await _houses(out)
	var f := FileAccess.open("user://art_snapshot_%s.json" % TAG, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t"))
	print("snapshot tersimpan: ", f.get_path_absolute())
	get_tree().quit()
