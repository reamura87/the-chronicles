class_name Realizer
extends RefCounted
## Turns a reply into words (design/vision/DIALOGUE_SYSTEM.md 10): picks a sentence
## pattern for the act and reply, fills each {concept} slot with a word chosen by register,
## warmth, the speaker's idiolect and what they said lately, then shapes it by mood
## (hostile: short and sharp; hurt: halting). Text only: it never changes state (10, 3.2).
##
## Step 2: one language, no dialects or taboos yet (6.4, 8.3). The data is the ruleset's
## speech.json: "lexemes" (words as data, 6.1), "grammar" (patterns per "act>reply",
## 10.3) and "settings".
##
## No Node or scene tree here (sim/ boundary).
##
## Runs as: plain data object (RefCounted); one instance is built lazily and cached by Rulesets.speech().
## Uses: Idiolect (the speaker's habits), KeyedRng (sim/core/keyed_rng.gd, keyed random picks).
## Used by: Rulesets.gd (builds and validates it), NPCDialogueUI.gd (realize() for each villager line).
## Add here: new ways to choose or shape words (dialects, taboo words, new mood shaping).
## Not here: which reply is chosen -> response_chooser.gd; the speaker's personal habits -> idiolect.gd;
## the words and patterns themselves -> rulesets/*/speech.json.

## "kin": the speaker roles (ActRegistry.KIN_ROLES, comma-separated) a family word is for,
## "to": the gender of the player it is said to ("male" / "female"), when it matters.
const LEXEME_SCHEMA: Dictionary = {"id": "s", "concept": "s", "surface": "s", "register": "n", "warmth": "n?", "era_min": "i?", "kin": "s?", "to": "s?"}
## Default coefficients; speech.json "settings" overrides any key.
## register_*: shifts of the wanted register (0..1 scale) by relationship and mood; warmth_*: wanted warmth by band;
## w_*: weights of register distance, personal preference, warmth distance and repeat penalty in word scoring;
## temperature: softmax sharpness; optional_*: chance of speaking an optional {slot?}; saying_chance: base chance
## of the speaker's saying; recent_words: how many recently used lexemes are remembered.
const DEFAULTS: Dictionary = {
	"register_neutral": 0.4,
	"register_close": -0.15,
	"register_cold": 0.05,
	"register_hostile": -0.25,
	"register_hurt": 0.1,
	"warmth_warm": 0.5,
	"warmth_cold": -0.3,
	"warmth_hostile": -0.8,
	"w_register": 3.0,
	"w_pref": 0.6,
	"w_warmth": 2.0,
	"w_repeat": 1.5,
	"temperature": 0.15,
	"optional_base": 0.3,
	"optional_verbosity": 0.5,
	"saying_chance": 0.3,
	"recent_words": 6,
}

## Effective settings: DEFAULTS overridden by speech.json "settings".
var settings: Dictionary = {}
## concept -> Array of lexeme dictionaries.
var _by_concept: Dictionary = {}
## Lexeme id -> lexeme Dictionary.
var _by_id: Dictionary = {}
## "act>reply[:band]" -> {"patterns": [{"w", "tpl"}]}.
var _grammar: Dictionary = {}


## Builds the realizer from speech.json data [param d] (already checked by [method validate]).
static func from_data(d: Dictionary) -> Realizer:
	var r := Realizer.new()
	r.settings = DEFAULTS.duplicate()
	for k in d.get("settings", {}):
		r.settings[k] = d["settings"][k]
	for l in d.get("lexemes", []):
		r._by_id[str(l["id"])] = l
		if not r._by_concept.has(str(l["concept"])):
			r._by_concept[str(l["concept"])] = []
		r._by_concept[str(l["concept"])].append(l)
	r._grammar = d.get("grammar", {})
	return r


## Lexeme ids of a concept, for the idiolect generator.
## Used by NPCDialogueUI._idiolect_of with "filler" (fillers) and "interjection" (sayings).
func ids_of(concept: String) -> Array:
	return (_by_concept.get(concept, []) as Array).map(func(l): return str(l["id"]))


## True when there is a pattern for [param act] answered with [param reply].
## [param band] is the relationship band, [param kin] the speaker's family role or "".
func has_grammar(act: String, reply: String, band: String, kin: String = "") -> bool:
	return not _grammar_for(act, reply, band, kin).is_empty()


## The grammar entry for the most specific key that exists (same order as ActRegistry.lines_for); {} if none.
func _grammar_for(act: String, reply: String, band: String, kin: String = "") -> Dictionary:
	var keys: Array = ["%s>%s:%s" % [act, reply, kin]] if kin != "" else []
	keys.append_array(["%s>%s:%s" % [act, reply, band], "%s>%s" % [act, reply], "%s:%s" % [reply, band], reply])
	for k in keys:
		if _grammar.has(k):
			return _grammar[k]
	return {}


## The spoken line for [param reply] to [param act], or "" when no pattern fits.
## mood = {"band": warm/neutral/cold, "hostile": bool, "hurt": bool, "era": int,
## "kin": the speaker's role to the player ("" for none), "to": the player's gender};
## [param recent] is the speaker's recently used lexeme ids, updated in place.
## Side effects: draws from [param rng]; [param idio] is read only.
func realize(act: String, reply: String, mood: Dictionary, idio: Idiolect, rng: KeyedRng, recent: Array) -> String:
	# Wanted register r_star and warmth w_target, from the speaker's formality, relationship and mood.
	var band: String = str(mood.get("band", "neutral"))
	var kin: String = str(mood.get("kin", ""))
	var g: Dictionary = _grammar_for(act, reply, band, kin)
	if g.is_empty():
		return ""
	var s: Dictionary = settings
	var hostile: bool = bool(mood.get("hostile", false))
	var hurt: bool = bool(mood.get("hurt", false))
	var r_star: float = float(s["register_neutral"]) + idio.formality_bias
	r_star += float(s["register_close"]) if band == "warm" or kin != "" else (float(s["register_cold"]) if band == "cold" else 0.0)
	if hostile:
		r_star += float(s["register_hostile"])
	if hurt:
		r_star += float(s["register_hurt"])
	var w_target: float = float(s["warmth_hostile"]) if hostile else (float(s["warmth_warm"]) if band == "warm" else (float(s["warmth_cold"]) if band == "cold" else 0.0))
	# Pick a sentence pattern by weight, then fill its {concept} slots left to right.
	var patterns: Array = g.get("patterns", [])
	var tpl: String = str(patterns[rng.pick_weighted(patterns.map(func(p): return float(p.get("w", 1.0))))]["tpl"])
	# Chance that an optional {slot?} is spoken: verbose people say more, hostile people say none.
	var p_optional: float = 0.0 if hostile else float(s["optional_base"]) + float(s["optional_verbosity"]) * idio.verbosity
	var out: String = ""
	var i: int = 0
	while i < tpl.length():
		var c: String = tpl[i]
		if c != "{":
			out += c
			i += 1
			continue
		var close: int = tpl.find("}", i)
		var slot: String = tpl.substr(i + 1, close - i - 1)
		i = close + 1
		var optional: bool = slot.ends_with("?")
		slot = slot.trim_suffix("?")
		if optional and rng.next_float() >= p_optional:
			continue
		# Choose a lexeme of the slot's concept.
		var word: String = _word(slot, r_star, w_target, idio, rng, recent, int(mood.get("era", 0)), optional, kin, str(mood.get("to", "")))
		out += word
	# Clean up spacing and punctuation, then shape by mood.
	return _finish(out, hostile, hurt)


## Picks the surface form for [param concept]: candidates are filtered (the speaker's fillers or saying, family words
## only for that kin, era limits), scored against the wanted register and warmth, then drawn by softmax.
## Appends the pick to [param recent] and trims it. Returns "" when nothing fits.
func _word(concept: String, r_star: float, w_target: float, idio: Idiolect, rng: KeyedRng, recent: Array, era: int, optional: bool, kin: String = "", to: String = "") -> String:
	var s: Dictionary = settings
	var cands: Array = []
	if concept == "filler":
		for id in idio.fillers:
			if _by_id.has(id):
				cands.append(_by_id[id])
	elif concept == "interjection":
		# a saying is a habit: only its owner says it, and not every time
		if idio.saying != "" and _by_id.has(idio.saying) and not idio.saying in recent and rng.next_float() < float(s["saying_chance"]) * 2.0:
			cands.append(_by_id[idio.saying])
	else:
		# family words ("son", "sis", "Mum") are said only by that kin, and in their place
		var family: Array = []
		for l in _by_concept.get(concept, []):
			if int(l.get("era_min", 0)) > era:
				continue
			if l.has("kin"):
				if kin != "" and kin in str(l["kin"]).split(",") and (str(l.get("to", "")) == "" or str(l["to"]) == to):
					family.append(l)
			else:
				cands.append(l)
		if not family.is_empty():
			cands = family
	if cands.is_empty():
		return ""
	# Score = -register distance + personal preference - warmth distance - repeat penalty.
	var weights: Array = []
	var scores: Array = []
	for l in cands:
		var sc: float = -float(s["w_register"]) * absf(float(l["register"]) - r_star) \
			+ float(s["w_pref"]) * idio.pref(str(l["id"])) \
			- float(s["w_warmth"]) * absf(float(l.get("warmth", 0.0)) - w_target) \
			- (float(s["w_repeat"]) if str(l["id"]) in recent else 0.0)
		scores.append(sc)
	var top: float = scores.max()
	for sc in scores:
		weights.append(exp((float(sc) - top) / maxf(float(s["temperature"]), 0.01)))
	var pick: Dictionary = cands[rng.pick_weighted(weights)]
	recent.append(str(pick["id"]))
	while recent.size() > int(s["recent_words"]):
		recent.pop_front()
	return str(pick["surface"])


## Tidy spacing and punctuation, capitalise, then shape by mood.
static func _finish(text: String, hostile: bool, hurt: bool) -> String:
	var t: String = text
	for i in 4:
		t = t.replace("  ", " ").replace(" ,", ",").replace(" .", ".").replace(" !", "!").replace(" ?", "?").replace(",.", ".").replace(",,", ",").replace("..", ".").replace(".,", ".").replace("?.", "?").replace("!.", "!").replace(":.", ".")
	t = t.strip_edges().lstrip(",. ")
	if t == "":
		return ""
	if hurt:
		t = t.replace(", ", "... ")
		if t.ends_with("."):
			t = t.trim_suffix(".") + "..."
	if hostile and t.ends_with(".") and not t.ends_with("..."):
		t = t.trim_suffix(".") + "!"
	# capitalise each sentence start
	var out: String = ""
	var cap: bool = true
	for ch in t:
		out += ch.to_upper() if cap and ch != " " else ch
		if ch != " ":
			cap = ch in [".", "!", "?"]
	return "“" + out + "”"


## Problems in speech.json data [param d]; empty when usable.
## Called by Rulesets.gd when a ruleset is loaded.
static func validate(d: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	var lex: Variant = d.get("lexemes", null)
	if not lex is Array or (lex as Array).is_empty():
		errs.append("speech.json: lexemes: must be a non-empty list")
		return errs
	var concepts: Dictionary = {}
	var ids: Dictionary = {}
	for i in (lex as Array).size():
		var l: Variant = lex[i]
		var where: String = "speech.json: lexemes[%d]" % i
		if not l is Dictionary:
			errs.append(where + ": must be an object")
			continue
		for f in LEXEME_SCHEMA:
			var t: String = LEXEME_SCHEMA[f]
			if not (l as Dictionary).has(f):
				if not t.ends_with("?"):
					errs.append(where + ": missing \"%s\"" % f)
				continue
			var v: Variant = l[f]
			var ok: bool = (v is String) if t.begins_with("s") else ((v is int) if t.begins_with("i") else (v is int or v is float))
			if not ok:
				errs.append(where + ".%s: wrong type" % f)
		for k in l:
			if not LEXEME_SCHEMA.has(k):
				errs.append(where + ": unknown key \"%s\"" % k)
		if ids.has(l.get("id")):
			errs.append(where + ": id \"%s\" used twice" % l.get("id"))
		ids[l.get("id")] = true
		concepts[str(l.get("concept", ""))] = true
		if float(l.get("register", 0.0)) < 0.0 or float(l.get("register", 0.0)) > 1.0:
			errs.append(where + ".register: 0..1")
	var gr: Variant = d.get("grammar", {})
	if not gr is Dictionary:
		errs.append("speech.json: grammar: must be an object")
		return errs
	for k in gr:
		var where: String = "speech.json: grammar[\"%s\"]" % k
		var pats: Variant = (gr[k] as Dictionary).get("patterns", null) if gr[k] is Dictionary else null
		if not pats is Array or (pats as Array).is_empty():
			errs.append(where + ": needs \"patterns\"")
			continue
		for p in pats:
			if not p is Dictionary or not (p as Dictionary).get("tpl", null) is String:
				errs.append(where + ": each pattern needs \"tpl\"")
				continue
			var tpl: String = p["tpl"]
			var at: int = tpl.find("{")
			while at >= 0:
				var close: int = tpl.find("}", at)
				if close < 0:
					errs.append(where + ": unclosed { in \"%s\"" % tpl)
					break
				var slot: String = tpl.substr(at + 1, close - at - 1).trim_suffix("?")
				if not concepts.has(slot):
					errs.append(where + ": no lexeme has concept \"%s\"" % slot)
				at = tpl.find("{", close)
	var st: Variant = d.get("settings", {})
	if st is Dictionary:
		for k in st:
			if not DEFAULTS.has(k):
				errs.append("speech.json: settings.%s: unknown setting" % k)
	return errs
