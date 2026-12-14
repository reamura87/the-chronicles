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
##  "culture_label": "Tribe", "faith_labels": {"<form>": "Path", ...}, "faith_label": "Teaching",
##  "shared_faith": "<religion id kept as a second faith of every culture>", "shared_weight": int,
##  "names_per_gender": int, "village_parts": int}
##
## Runs as: static helper class, never instanced.
## Uses: NameLanguage (name_language.gd: invents each people's language and names), RandomNumberGenerator seeded from the world seed.
## Used by: autoload/Rulesets.gd (calls forge() when a world is created and keeps the result in memory).
## Add here: new things a generated culture or faith gets (extra name lists, new faith fields).
## Not here: how names sound -> sim/world/name_language.gd; where cultures lie on the map -> scenes/world/CultureMap.gd.

## Fallback config; rules.json "world_cultures" overrides keys. count_*: how many cultures a world gets, hearths_*: starting
## villages per culture, *_label: prefix of culture/faith names (player-facing), names_per_gender: personal names generated per gender,
## village_parts: prefixes and suffixes generated for village names.
const DEFAULTS: Dictionary = {
	"count_min": 8, "count_max": 12, "hearths_min": 2, "hearths_max": 3,
	"culture_label": "Tribe", "faith_label": "Teaching", "faith_labels": {},
	"shared_faith": "", "shared_weight": 1, "names_per_gender": 24, "village_parts": 8,
}


## {"cultures": [...], "religions": [...]}: the world's cultures and the faiths they hold
## (the authored [param base_religions] first, then one new faith per culture). [param pools]
## is rules.json "name_generation"; [param cfg] is "world_cultures".
static func forge(world_seed: int, base_cultures: Array[Dictionary], base_religions: Array[Dictionary],
		pools: Dictionary, cfg: Dictionary) -> Dictionary:
	# Config with defaults filled in.
	var c: Dictionary = DEFAULTS.duplicate(true)
	c.merge(cfg, true)
	# Seeded from the world seed only: same seed, same peoples. (hash() here is fine, nothing is saved.)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("culture_forge:%d" % world_seed)
	# Index of the authored faiths by id, so each template's main faith can be copied.
	var rel_by_id: Dictionary = {}
	for r in base_religions:
		rel_by_id[str(r["id"])] = r
	# Result faiths start as copies of the authored ones; new culture faiths are appended below.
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
	# Words already taken, so no two cultures or faiths share a name.
	var used_words: Array[String] = []
	# One new culture per template in order: language, names, villages, own faith.
	for i in order.size():
		var tpl: Dictionary = order[i]
		# -> name_language.gd: invents the sound and spelling rules of this people.
		var lang: NameLanguage = NameLanguage.invent(rng, pools)
		var word: String = _fresh_word(lang, rng, used_words, 3, 6)
		var cul: Dictionary = tpl.duplicate(true)
		cul["id"] = "cul_%02d" % (i + 1)
		cul["name"] = "%s %s" % [str(c["culture_label"]), NameLanguage.capitalize(word)]
		cul["language"] = lang.to_dict()
		cul["hearths"] = rng.randi_range(int(c["hearths_min"]), maxi(int(c["hearths_min"]), int(c["hearths_max"])))
		# Personal names already used in this culture (shared with the faith's gods).
		var used_names: Array[String] = []
		var male: Array[String] = []
		var female: Array[String] = []
		for k in int(c["names_per_gender"]):
			male.append(lang.unique_name(rng, false, used_names))
			female.append(lang.unique_name(rng, true, used_names))
		cul["names"] = {"male": male, "female": female}
		# Village name parts: prefixes get capitalised, suffixes stay lower case.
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
		faith["id"] = "fth_%02d" % (i + 1)
		var labels: Dictionary = c["faith_labels"]
		var label: String = str(labels.get(str(faith["form"]), c["faith_label"]))
		faith["name"] = "%s %s" % [label, NameLanguage.capitalize(_fresh_word(lang, rng, used_words, 3, 6))]
		faith["spirit"] = NameLanguage.capitalize(_fresh_word(lang, rng, used_words, 3, 7))
		var gods: Array[String] = []
		for k in maxi(1, (faith.get("deities", []) as Array).size()):
			gods.append(lang.unique_name(rng, k % 2 == 1, used_names))
		faith["deities"] = gods
		religions.append(faith)
		# Religions the culture holds, with weights: its own faith heavily, plus the shared faith if configured.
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


## Id of the faith with the highest weight in the template [param tpl] ("" when it has none).
static func _main_faith(tpl: Dictionary) -> String:
	var best: String = ""
	var best_w: int = -1
	for e in tpl.get("religions", []):
		if int(e.get("weight", 0)) > best_w:
			best_w = int(e.get("weight", 0))
			best = str(e.get("id", ""))
	return best


## A new word from [param lang] of [param lo]..[param hi] syllables that is not in [param used]; adds it to [param used].
## After NameLanguage.UNIQUE_TRIES attempts it accepts the last word even if taken.
static func _fresh_word(lang: NameLanguage, rng: RandomNumberGenerator, used: Array[String], lo: int, hi: int) -> String:
	var w: String = lang.word(rng, lo, hi)
	for k in NameLanguage.UNIQUE_TRIES:
		if not w in used and not NameLanguage.capitalize(w) in used:
			break
		w = lang.word(rng, lo, hi)
	used.append(w)
	return w
