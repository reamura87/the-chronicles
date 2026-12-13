class_name CultureForge
extends RefCounted
## Makes a world's own cultures and faiths from its seed (rules.json "world_cultures").
##
## The ruleset's authored cultures are templates: each new culture copies one (its type,
## biomes, temper, speech and taboos) and gets a language of its own (NameLanguage.invent).
## From that language come its name, its people's names, its village names, and the name,
## spirit and gods of its own faith, which copies the template's main faith. Different worlds
## therefore have different peoples, and each people's words sound alike.
##
## Everything follows from the seed: nothing here is saved.
##
## Config: {"count_min": int, "count_max": int, "hearths_min": int, "hearths_max": int,
##  "culture_label": "Suku", "faith_labels": {"<form>": "Jalan", ...}, "faith_label": "Ajaran",
##  "shared_faith": "<religion id kept as a second faith of every culture>", "shared_weight": int,
##  "names_per_gender": int, "village_parts": int}

const DEFAULTS: Dictionary = {
	"count_min": 8, "count_max": 12, "hearths_min": 2, "hearths_max": 3,
	"culture_label": "Suku", "faith_label": "Ajaran", "faith_labels": {},
	"shared_faith": "", "shared_weight": 1, "names_per_gender": 24, "village_parts": 8,
}


## {"cultures": [...], "religions": [...]}: the world's cultures and the faiths they hold
## (the authored [param base_religions] first, then one new faith per culture). [param pools]
## is rules.json "name_generation"; [param cfg] is "world_cultures".
static func forge(world_seed: int, base_cultures: Array[Dictionary], base_religions: Array[Dictionary],
		pools: Dictionary, cfg: Dictionary) -> Dictionary:
	var c: Dictionary = DEFAULTS.duplicate(true)
	c.merge(cfg, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("culture_forge:%d" % world_seed)
	var rel_by_id: Dictionary = {}
	for r in base_religions:
		rel_by_id[str(r["id"])] = r
	var religions: Array[Dictionary] = []
	for r in base_religions:
		religions.append(r.duplicate(true))
	var cultures: Array[Dictionary] = []
	var count: int = rng.randi_range(int(c["count_min"]), maxi(int(c["count_min"]), int(c["count_max"])))
	# Every template is used once before any is used twice, so every kind of land has a people.
	var order: Array[Dictionary] = []
	while order.size() < count:
		var round_: Array[Dictionary] = base_cultures.duplicate()
		while not round_.is_empty() and order.size() < count:
			order.append(round_.pop_at(rng.randi() % round_.size()))
	var used_words: Array[String] = []
	for i in order.size():
		var tpl: Dictionary = order[i]
		var lang: NameLanguage = NameLanguage.invent(rng, pools)
		var word: String = _fresh_word(lang, rng, used_words, 3, 6)
		var cul: Dictionary = tpl.duplicate(true)
		cul["id"] = "bud_%02d" % (i + 1)
		cul["name"] = "%s %s" % [str(c["culture_label"]), NameLanguage.capitalize(word)]
		cul["language"] = lang.to_dict()
		cul["hearths"] = rng.randi_range(int(c["hearths_min"]), maxi(int(c["hearths_min"]), int(c["hearths_max"])))
		var used_names: Array[String] = []
		var male: Array[String] = []
		var female: Array[String] = []
		for k in int(c["names_per_gender"]):
			male.append(lang.unique_name(rng, false, used_names))
			female.append(lang.unique_name(rng, true, used_names))
		cul["names"] = {"male": male, "female": female}
		var pre: Array[String] = []
		var suf: Array[String] = []
		for k in int(c["village_parts"]):
			_fresh_word(lang, rng, pre, 2, 4)
			_fresh_word(lang, rng, suf, 2, 3)
		pre.assign(pre.map(func(w: String) -> String: return NameLanguage.capitalize(w)))
		cul["village_names"] = {"prefixes": pre, "suffixes": suf}
		# Its own faith, shaped like the template's main faith, named in its own words.
		var main_id: String = _main_faith(tpl)
		var faith: Dictionary = (rel_by_id.get(main_id, base_religions[0]) as Dictionary).duplicate(true)
		faith["id"] = "agm_%02d" % (i + 1)
		var labels: Dictionary = c["faith_labels"]
		var label: String = str(labels.get(str(faith["form"]), c["faith_label"]))
		faith["name"] = "%s %s" % [label, NameLanguage.capitalize(_fresh_word(lang, rng, used_words, 3, 6))]
		faith["spirit"] = NameLanguage.capitalize(_fresh_word(lang, rng, used_words, 3, 7))
		var gods: Array[String] = []
		for k in maxi(1, (faith.get("deities", []) as Array).size()):
			gods.append(lang.unique_name(rng, k % 2 == 1, used_names))
		faith["deities"] = gods
		religions.append(faith)
		var holds: Array = [{"id": faith["id"], "weight": 4}]
		var shared: String = str(c["shared_faith"])
		if shared != "" and rel_by_id.has(shared):
			holds.append({"id": shared, "weight": int(c["shared_weight"])})
		cul["religions"] = holds
		cultures.append(cul)
	return {"cultures": cultures, "religions": religions}


## A few personal names of every culture in [param cultures], for people the game makes without
## a village (heirs, wanderers): {"male": [...], "female": [...]}.
static func mixed_names(cultures: Array[Dictionary], per_culture: int = 4) -> Dictionary:
	var out: Dictionary = {"male": [], "female": []}
	for cul in cultures:
		for g in ["male", "female"]:
			var pool: Array = (cul["names"] as Dictionary)[g]
			for k in mini(per_culture, pool.size()):
				(out[g] as Array).append(str(pool[k]))
	return out


static func _main_faith(tpl: Dictionary) -> String:
	var best: String = ""
	var best_w: int = -1
	for e in tpl.get("religions", []):
		if int(e.get("weight", 0)) > best_w:
			best_w = int(e.get("weight", 0))
			best = str(e.get("id", ""))
	return best


static func _fresh_word(lang: NameLanguage, rng: RandomNumberGenerator, used: Array[String], lo: int, hi: int) -> String:
	var w: String = lang.word(rng, lo, hi)
	for k in NameLanguage.UNIQUE_TRIES:
		if not w in used and not NameLanguage.capitalize(w) in used:
			break
		w = lang.word(rng, lo, hi)
	used.append(w)
	return w
