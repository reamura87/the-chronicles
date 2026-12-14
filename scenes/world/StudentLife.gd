class_name StudentLife
extends Node
## The student's life in the "Pelajar di Kota Modern" scenario (GameManager.is_student()):
## the home city grown at the start and the player put at their family's door, the classmates
## who go to the city's school, the school day (present or skipped, with pocket money or the
## parents' frown), love letters from a classmate who likes the player, and a line on screen
## saying what time of the school day it is.
##
## Runs as: one node added by WorldEnvironment._ready when the player is a student.
## Uses: GameManager (student, romance, population, resources), VillageDiplomacyManager (the
##       home city, grow_step), CityPlan (school hours), Romance (letters), rules.json "start",
##       "school" and "romcom", WorldPopulation (looks), VillagerNPC.
## Used by: WorldEnvironment.gd (adds it), NPCDialogueUI.gd (classmate_key, romcom lines).
## Add here: a new part of the school day. Not here: the romance rules -> sim/social/romance.gd;
##           the menu -> NPCDialogueUI.gd "romansa".

## Id prefix of the classmates (their npc_id is "kelas_<n>").
const CLASSMATE_PREFIX: String = "kelas_"
## Days of the school week; the last one is Sunday, a day off.
const WEEK: int = 7

var _tick: float = 0.0
var _last_hour: float = -1.0
var _label: Label = null
var _school: Node2D = null


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_label = UIStyle.make_label("", 12, UIStyle.CREAM)
	_label.position = Vector2(14, 112)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_label)


func _process(delta: float) -> void:
	if not GameManager.is_student() or not GameManager.is_in_world:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 1.0
	var v: Dictionary = _home()
	if v.is_empty() or not bool(v.get("spawned_in_world", false)):
		return
	if not bool(GameManager.student.get("setup", false)):
		_setup(v)
		return
	_ensure_classmates(v)
	_day(v)
	_show_line()


# ------------------------------------------------------------------ start

## The home city's record in VillageDiplomacyManager; {} until it exists.
func _home() -> Dictionary:
	var vid: String = GameManager.home_village_id()
	return VillageDiplomacyManager.villages.get(vid, {}) if vid != "" else {}


## Once per world: the home city grows into a full city of its era, and the player is put
## at the door of the family's house, the family round it.
func _setup(v: Dictionary) -> void:
	var wm: Node = get_tree().get_first_node_in_group("world_manager")
	if wm == null:
		return
	var st: Dictionary = Rulesets.rules().get("start", {})
	var s: Dictionary = VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))
	var g: Dictionary = wm.village_store(v["center_pos"])
	if not g.has("stock"):
		return
	for k in ["kayu", "batu", "besi", "koin", "makanan"]:
		g["stock"][k] = int(g["stock"].get(k, 0)) + 20000
	for i in int(st.get("grow_steps", 14)):
		VillageDiplomacyManager.grow_step(v, g, s, wm)
	wm.flush_ground_refresh()
	# the wild animals of the old village ground leave the new city
	for a in get_tree().get_nodes_in_group("fauna"):
		if a is Node2D and not a.has_meta("pen_center") and CityTraffic.city_at((a as Node2D).global_position) == str(v["village_id"]):
			a.queue_free()
	GameManager.student["setup"] = true
	var home: Vector2 = _home_house(g, v["center_pos"])
	GameManager.student["home"] = [home.x, home.y]
	var p: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	if p != null:
		p.global_position = home
	TimeManager.hour = 6.5
	GameManager.job_notice.emit("Pagi pertama di kota. Sekolah mulai pukul 07.00 — jangan telat!")


## The fronts of the houses of the city round [param v] (where classmates live).
func _houses(v: Dictionary) -> Array:
	var wm: Node = get_tree().get_first_node_in_group("world_manager")
	var out: Array = []
	if wm == null:
		return out
	for b in (wm.village_store(v["center_pos"]) as Dictionary).get("built", []):
		var id: String = str(b["id"])
		if CityArt.ERA_HOUSES.has(id) or id.begins_with("rumah") or id == "apartemen":
			out.append((b["pos"] as Vector2) + Vector2(0, 26))
	return out


## The front of the family's house: the house nearest the plaza (a lot of a house id).
func _home_house(g: Dictionary, center: Vector2) -> Vector2:
	var best: Vector2 = center + Vector2(0, 60)
	var best_d: float = INF
	for b in g.get("built", []):
		var id: String = str(b["id"])
		if not (CityArt.ERA_HOUSES.has(id) or id.begins_with("rumah")):
			continue
		var pos: Vector2 = b["pos"]
		if pos.distance_to(center) < best_d:
			best_d = pos.distance_to(center)
			best = pos + Vector2(0, 26)
	return best


# ------------------------------------------------------------------ classmates

## The class: "classmates" teenagers of the home city, the same ones in every session
## (drawn from the world seed), at school by day; any missing one is added.
func _ensure_classmates(v: Dictionary) -> void:
	var sc: Dictionary = Rulesets.rules().get("school", {})
	var n: int = int(sc.get("classmates", 10))
	var have: Dictionary = {}
	for npc in get_tree().get_nodes_in_group("npc"):
		var id: String = str(npc.get("npc_id"))
		if id.begins_with(CLASSMATE_PREFIX):
			have[id] = true
			if not npc.has_meta("pelajar"):
				npc.set_meta("pelajar", true)
				npc.set_meta("home_village", str(v["village_id"]))
	var school: Node2D = school_building(get_tree(), v["center_pos"])
	# the sidewalk in front of the school
	var at: Vector2 = school.global_position + Vector2(0, 14) if school != null else (v["center_pos"] as Vector2) + Vector2(0, 80)
	var parent: Node = get_tree().current_scene
	for i in n:
		var id: String = CLASSMATE_PREFIX + str(i)
		if have.has(id):
			continue
		var prof: Dictionary = classmate_profile(i, v, sc)
		var npc := CharacterBody2D.new()
		npc.set_script(load("res://scenes/world/VillagerNPC.gd"))
		# no "village_id" meta: a classmate is the player's own townsfolk, not a foreign visitor
		npc.set_meta("pelajar", true)
		npc.set_meta("home_village", str(v["village_id"]))
		var homes: Array = _houses(v)
		if not homes.is_empty():
			prof["home_anchor_pos"] = homes[posmod(hash(id), homes.size())]
		var pos: Vector2 = at + Vector2(float(i % 5) * 30.0 - 60.0, float(i / 5) * 12.0)
		prof["pos"] = pos   # with "relationship": a classmate starts as an acquaintance, not a stranger
		npc.position = pos
		parent.add_child(npc)
		npc.setup_from_profile(prof, pos)


## Classmate number [param i] of the home city [param v]: name, gender, age (between the
## school's "age_min" and "age_max") and look, drawn from the world seed.
static func classmate_profile(i: int, v: Dictionary, sc: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|kelas|%d" % [GameManager.world_seed, i])
	var female: bool = i % 2 == 0
	var gender: String = "perempuan" if female else "laki"
	var age: int = rng.randi_range(int(sc.get("age_min", 15)), int(sc.get("age_max", 17)))
	var race: Dictionary = Rulesets.race_of(v.get("chief_appearance", {}) as Dictionary)
	var culture: Dictionary = Rulesets.culture(str(v.get("culture", "")))
	var names: Array[String] = VillageDiplomacyManager._culture_names(culture, race, female)
	var nm: String = names[rng.randi() % names.size()] if not names.is_empty() else "Teman %d" % (i + 1)
	var look: Dictionary = {
		"gender": gender,
		"kulit": rng.randi() % (race["skin"] as Array).size(),
		"rambut": rng.randi() % (race["hair"] as Array).size(),
		"gaya": int(race["hair_styles"][rng.randi() % (race["hair_styles"] as Array).size()]["style"]),
		"baju": rng.randi() % (race["outfits"] as Array).size(),
	}
	Rulesets.tag_race(look, race)
	return {
		"npc_id": CLASSMATE_PREFIX + str(i),
		"npc_name": nm,
		"gender": gender,
		"trait_name": "Teman Sekelas • %s" % str(sc.get("class_name", "Kelas")),
		"relationship": 25,
		"is_recruited": false,
		# no "village_id": a classmate is the player's own townsfolk (a personal relationship),
		# not a visitor whose village relation stands for them
		"origin_type": "classmate",
		"village_name": str(v["village_name"]),
		"culture": str(v.get("culture", "")),
		"religion": str(v.get("religion", "")),
		"is_village_chief": false,
		"age": age,
		"appearance": look,
	}


## The school of the city round [param near]: the nearest "sekolah" building; null when the
## city has none.
static func school_building(tree: SceneTree, near: Vector2) -> Node2D:
	var best: Node2D = null
	var best_d: float = 2400.0
	for b in tree.get_nodes_in_group("buildings"):
		if str(b.get("building_id")) == "sekolah" and (b as Node2D).global_position.distance_to(near) < best_d:
			best_d = (b as Node2D).global_position.distance_to(near)
			best = b
	return best


# ------------------------------------------------------------------ the school day

## The school day by the hour: present when the player is at school in class hours (pocket
## money), skipped when the day ends without it (the parents are let down); at the turn of
## the day, letters from classmates who have fallen for the player.
func _day(v: Dictionary) -> void:
	var h: float = TimeManager.hour
	var st: Dictionary = GameManager.student
	if _last_hour >= 0.0 and h < _last_hour - 12.0:
		_end_of_day()
	_last_hour = h
	if _is_sunday():
		return
	var hr: Dictionary = CityPlan.current()["hours"]
	var p: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	_school = school_building(get_tree(), v["center_pos"])
	if p == null or _school == null or bool(st.get("today", false)):
		return
	var sc: Dictionary = Rulesets.rules().get("school", {})
	if h >= float(hr["school_in"]) and h < float(hr["school_out"]) and p.global_position.distance_to(_school.global_position) < float(sc.get("near", 150.0)):
		st["today"] = true
		st["attended"] = int(st.get("attended", 0)) + 1
		var pay: int = int(sc.get("allowance", 15))
		GameManager.resources["koin"] = int(GameManager.resources.get("koin", 0)) + pay
		GameManager.resources_changed.emit()
		GameManager.job_notice.emit("Hadir di kelas. Uang saku hari ini: %d koin." % pay)


## The turn of the day: a skipped school day is counted and the parents hear of it; then
## the classmates who have fallen for the player may leave a letter.
func _end_of_day() -> void:
	var st: Dictionary = GameManager.student
	var out_h: float = float(CityPlan.current()["hours"]["school_out"])
	# only a day whose school hours went by unattended counts as skipped (not a clock set back)
	if not _is_sunday() and not bool(st.get("today", false)) and _last_hour >= out_h:
		st["skipped"] = int(st.get("skipped", 0)) + 1
		var loss: int = int((Rulesets.rules().get("school", {}) as Dictionary).get("skip_parent_rel", -3))
		var fam: Array = []
		if GameManager.population != null:
			for c in GameManager.population.player_family():
				fam.append(str(c["id"]))
		for npc in get_tree().get_nodes_in_group("npc"):
			if str((npc.get("info") as Dictionary).get("character_id", "")) in fam and GameManager.population.kin_role(str((npc.get("info") as Dictionary).get("character_id", ""))) == "parent":
				npc.call("change_relationship", loss)
		GameManager.job_notice.emit("Kamu bolos sekolah hari ini. Orang tuamu kecewa.")
	st["today"] = false
	st["school_days"] = int(st.get("school_days", 0)) + 1
	_letters()


## A classmate whose fondness reached "letter_from" and who is not yet the player's
## sweetheart leaves a letter, once.
func _letters() -> void:
	var s: Dictionary = Romance.settings(Rulesets.rules().get("romcom", {}))
	var sent: Array = GameManager.student.get("letters", [])
	for key in GameManager.romance:
		var r: Dictionary = GameManager.romance[key]
		if int(r.get("rasa", 0)) < int(s["letter_from"]) or bool(r.get("pacar", false)) or key in sent:
			continue
		sent.append(key)
		GameManager.student["letters"] = sent
		r["letter"] = true
		var lines: Array = (s["lines"] as Dictionary).get("surat", [])
		var text: String = str((lines[0] as Array)[0]) if not lines.is_empty() else "Ada surat di lacimu."
		GameManager.job_notice.emit(text.replace("{nama}", str(r.get("nama", "seseorang"))))
		return


## True on the school week's day off.
func _is_sunday() -> bool:
	return posmod(int(GameManager.student.get("school_days", 0)), WEEK) == WEEK - 1


## The line on screen: who the player is and what the hour asks of them.
func _show_line() -> void:
	var st: Dictionary = GameManager.student
	var sc: Dictionary = Rulesets.rules().get("school", {})
	var hr: Dictionary = CityPlan.current()["hours"]
	var h: float = TimeManager.hour
	var now: String
	if _is_sunday():
		now = "Hari Minggu — libur"
	elif bool(st.get("today", false)):
		now = "Sudah hadir di kelas ✓" if h < float(hr["school_out"]) else "Pulang sekolah — waktu bebas"
	elif h < float(hr["school_in"]):
		now = "Berangkat sekolah sebelum %02d.00" % int(hr["school_in"])
	elif h < float(hr["school_out"]):
		now = "Jam pelajaran! Pergi ke sekolah" if _school != null else "Jam pelajaran"
	else:
		now = "Pulang sekolah — waktu bebas"
	_label.text = "%s · %s   |   %s" % [str(st.get("title", "Pelajar")), str(sc.get("class_name", "")), now]
