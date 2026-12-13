class_name NameLanguage
extends RefCounted
## The sound of one culture's language, and the names it makes.
##
## A language is a set of vowels (V) and consonants (K), weighted syllable patterns such as
## "KVKV" or "VKKV", and weighted length buckets. A word is made by picking a length, picking
## a pattern, repeating the pattern until the word is that long, and filling each V with a
## vowel and each K with a consonant. Units may be longer than one letter ("sh", "ou"); a
## length counts units, not letters. Two cultures with different sounds and patterns make
## names that sound like two different languages, and every name of one culture sounds alike.
##
## Spec (rules.json "name_generation", or a culture's "language"):
## {"length_distribution": [{"min": 1, "max": 3, "weight": 25}, ...],
##  "patterns": [{"pattern": "VKVK", "weight": 25}, ...],
##  "vowels": ["a", ...], "consonants": ["b", ...],
##  "end_with": "vowel" | "consonant" | "any",            (optional, default "any")
##  "female_endings": ["a", "i"], "male_endings": ["n"],  (optional)
##  "cluster_first": [...], "cluster_second": [...]}       (optional, see the members)
##
## Runs as: RefCounted data object, one per culture (NameLanguage.from_dict(...) or NameLanguage.invent(...)); never an autoload.
## Uses: RandomNumberGenerator passed in by the caller (so results follow the world seed).
## Used by: sim/world/culture_forge.gd (invents each culture's language), autoload/Rulesets.gd (builds languages for authored
##          cultures, validates rules.json "name_generation").
## Add here: new ways to make words or names from a language (new endings, new pattern rules).
## Not here: which cultures exist and their faiths -> sim/world/culture_forge.gd; what villagers say -> sim/dialogue/.

## A person's name is never shorter than this many units: a one-letter name reads as a typo.
const MIN_PERSON_UNITS: int = 2
## Tries to find a name not already used before giving up and reusing one.
const UNIQUE_TRIES: int = 12

## Vowel units this language uses (V in patterns). A unit may be several letters ("ou").
var vowels: Array[String] = []
## Consonant units (K in patterns); never overlaps [member vowels].
var consonants: Array[String] = []
## [{"pattern": String of V/K, "weight": int}]
var patterns: Array[Dictionary] = []
## [{"min": int, "max": int, "weight": int}]
var lengths: Array[Dictionary] = []
## How a word should end: "vowel", "consonant" or "any".
var end_with: String = "any"
## Endings put on female names (empty = none).
var female_endings: Array[String] = []
## Endings put on male names (empty = none).
var male_endings: Array[String] = []
## Consonants that may stand first in a consonant pair ("nd", "st", "rk").
var cluster_first: Array[String] = ["n", "m", "ng", "s", "l", "r"]
## Consonants that may stand second in a consonant pair, and after any consonant at the start
## of a word ("tr", "kl", "py", "kw").
var cluster_second: Array[String] = ["l", "r", "w", "y"]


## A language from spec [param d] (see the class doc). Call [method validate] first for data
## from a file; missing parts fall back to one vowel or one pattern so a word can always be made.
static func from_dict(d: Dictionary) -> NameLanguage:
	# Read each part of the spec, clamping weights and lengths so bad data cannot break word().
	var l := NameLanguage.new()
	l.vowels = _strs(d.get("vowels", ["a"]))
	l.consonants = _strs(d.get("consonants", ["k"]))
	for p in d.get("patterns", []):
		if p is Dictionary:
			l.patterns.append({"pattern": str(p.get("pattern", "KV")).to_upper(), "weight": maxi(0, int(p.get("weight", 1)))})
	for b in d.get("length_distribution", []):
		if b is Dictionary:
			l.lengths.append({"min": maxi(1, int(b.get("min", 1))), "max": maxi(1, int(b.get("max", 1))), "weight": maxi(0, int(b.get("weight", 1)))})
	# Fallbacks so a word can always be made.
	if l.vowels.is_empty():
		l.vowels = ["a"]
	if l.consonants.is_empty():
		l.consonants = ["k"]
	if l.patterns.is_empty():
		l.patterns = [{"pattern": "KV", "weight": 1}]
	if l.lengths.is_empty():
		l.lengths = [{"min": 4, "max": 6, "weight": 1}]
	l.end_with = str(d.get("end_with", "any"))
	l.female_endings = _strs(d.get("female_endings", []))
	l.male_endings = _strs(d.get("male_endings", []))
	if d.get("cluster_first") is Array:
		l.cluster_first = _strs(d["cluster_first"])
	if d.get("cluster_second") is Array:
		l.cluster_second = _strs(d["cluster_second"])
	return l


## The spec of this language, the shape [method from_dict] reads.
func to_dict() -> Dictionary:
	var d: Dictionary = {"length_distribution": lengths.duplicate(true), "patterns": patterns.duplicate(true),
		"vowels": vowels.duplicate(), "consonants": consonants.duplicate(), "end_with": end_with}
	if not female_endings.is_empty():
		d["female_endings"] = female_endings.duplicate()
	if not male_endings.is_empty():
		d["male_endings"] = male_endings.duplicate()
	return d


## A lowercase word. Its length comes from the length buckets, kept within
## [param min_units]..[param max_units] when those are above 0. The pattern is repeated to that
## length, then kept speakable: at most two consonants or two vowel letters in a row, a
## consonant pair only when one side is soft ([member cluster_first] before, or
## [member cluster_second] after), and no hard pair at the start or end of the word.
func word(rng: RandomNumberGenerator, min_units: int = 0, max_units: int = 0) -> String:
	# Pick the word's length (in units) and the syllable pattern to repeat.
	var bucket: Dictionary = _weighted(lengths, rng)
	var n: int = rng.randi_range(mini(bucket["min"], bucket["max"]), maxi(bucket["min"], bucket["max"]))
	if min_units > 0:
		n = maxi(n, min_units)
	if max_units > 0:
		n = mini(n, max_units)
	var pat: String = str(_weighted(patterns, rng)["pattern"])
	# Build the word unit by unit, following the pattern.
	var units: Array[String] = []
	var kinds: Array[bool] = []   # true = vowel
	var i: int = 0
	while units.size() < n and i < n * 3:
		var want_v: bool = pat[i % pat.length()] == "V"
		i += 1
		var u: String = _next_unit(units, kinds, want_v, rng)
		if u == "":
			continue
		units.append(u)
		kinds.append(want_v)
	# The ending: the language's preferred last sound, and no hard consonant pair at the end.
	var want: int = 1 if end_with == "vowel" else (0 if end_with == "consonant" else -1)
	if want >= 0 and units.size() > 0 and int(kinds[-1]) != want:
		if units.size() > maxi(1, min_units):
			units.pop_back()
			kinds.pop_back()
		else:
			var u: String = _next_unit(units, kinds, want == 1, rng)
			if u != "":
				units.append(u)
				kinds.append(want == 1)
	while units.size() > 2 and not kinds[-1] and not kinds[-2] and not units[-2] in cluster_first:
		units.pop_back()
		kinds.pop_back()
	if units.is_empty():
		units.append(vowels[0])
	return "".join(units)


## One unit of the wanted kind (vowel when [param want_v]) that sounds right after [param units]; "" when none fits
## (a run of two same-kind units is the limit). [param kinds] mirrors [param units]: true = vowel.
func _next_unit(units: Array[String], kinds: Array[bool], want_v: bool, rng: RandomNumberGenerator) -> String:
	# Last unit placed, and how many units of the wanted kind end the word already.
	var prev: String = units[-1] if not units.is_empty() else ""
	var prev_v: bool = kinds[-1] if not kinds.is_empty() else false
	var run: int = 0
	for k in range(kinds.size() - 1, -1, -1):
		if kinds[k] != want_v:
			break
		run += 1
	if want_v:
		if run >= 2 or (run == 1 and prev.length() > 1):
			return ""
		return _pick_unit(vowels, rng, func(u: String) -> bool: return u != prev and (run == 0 or u.length() == 1))
	if run >= 2:
		return ""
	if run == 1:
		var at_start: bool = units.size() == 1
		return _pick_unit(consonants, rng, func(u: String) -> bool:
			if u == prev:
				return false
			if at_start:
				return u in cluster_second or prev == "s"
			return prev in cluster_first or u in cluster_second)
	return _pick_unit(consonants, rng, func(u: String) -> bool: return u != prev or prev_v)


## A unit of [param pool] that passes [param ok]: a few random tries, then a scan; "" if none.
static func _pick_unit(pool: Array[String], rng: RandomNumberGenerator, ok: Callable) -> String:
	for t in 6:
		var u: String = pool[rng.randi() % pool.size()]
		if ok.call(u):
			return u
	var fits: Array[String] = pool.filter(ok)
	return fits[rng.randi() % fits.size()] if not fits.is_empty() else ""


## A capitalised personal name; [param female] picks the gendered endings when the language
## has them.
func person_name(rng: RandomNumberGenerator, female: bool) -> String:
	var w: String = word(rng, MIN_PERSON_UNITS)
	var endings: Array[String] = female_endings if female else male_endings
	if not endings.is_empty():
		var e: String = endings[rng.randi() % endings.size()]
		var ends_vowel: bool = _ends_with_any(w, vowels)
		var e_vowel: bool = e in vowels
		w = (_drop_last_unit(w, vowels) if ends_vowel == e_vowel else w) + e
	return capitalize(w)


## A capitalised name not in [param used]; it is added to [param used].
func unique_name(rng: RandomNumberGenerator, female: bool, used: Array[String]) -> String:
	var nm: String = person_name(rng, female)
	for i in UNIQUE_TRIES:
		if not nm in used:
			break
		nm = person_name(rng, female)
	used.append(nm)
	return nm


## [param w] with its first letter upper-case.
static func capitalize(w: String) -> String:
	return w.substr(0, 1).to_upper() + w.substr(1) if w != "" else w


## A new random language from [param pools] (rules.json "name_generation": its vowels and
## consonants are the core sounds; optional "extra_vowels", "extra_consonants" and
## "pattern_pool" widen what a language may pick). Every draw comes from [param rng].
static func invent(rng: RandomNumberGenerator, pools: Dictionary) -> NameLanguage:
	var core_v: Array[String] = _strs(pools.get("vowels", ["a", "i", "u", "e", "o"]))
	var core_k: Array[String] = _strs(pools.get("consonants", ["k", "t", "n", "m", "r", "s"]))
	var extra_v: Array[String] = _strs(pools.get("extra_vowels", []))
	var extra_k: Array[String] = _strs(pools.get("extra_consonants", []))
	var pat_pool: Array[String] = _strs(pools.get("pattern_pool", []))
	if pat_pool.is_empty():
		for p in pools.get("patterns", []):
			pat_pool.append(str((p as Dictionary).get("pattern", "KV")))
	var l := NameLanguage.new()
	# Vowels: "a" plus 2-4 more of the core, sometimes one unusual vowel.
	var vs: Array[String] = _pick_some(core_v.filter(func(v: String) -> bool: return v != "a"), rng.randi_range(2, 4), rng)
	vs.push_front("a" if "a" in core_v else core_v[0])
	if not extra_v.is_empty() and rng.randf() < 0.45:
		vs.append(extra_v[rng.randi() % extra_v.size()])
	l.vowels = vs
	# Consonants: 6-11 of the core, sometimes one or two unusual ones.
	var ks: Array[String] = _pick_some(core_k, rng.randi_range(6, mini(11, core_k.size())), rng)
	if not extra_k.is_empty():
		for i in rng.randi_range(0, 2):
			var x: String = extra_k[rng.randi() % extra_k.size()]
			if not x in ks:
				ks.append(x)
	# A sound is a vowel or a consonant in one language, never both ("y").
	l.consonants.assign(ks.filter(func(k: String) -> bool: return not k in vs))
	# Patterns: 2-3 from the pool, weights that favour one.
	for p in _pick_some(pat_pool, rng.randi_range(2, mini(3, pat_pool.size())), rng):
		l.patterns.append({"pattern": p, "weight": rng.randi_range(10, 50)})
	# Lengths: the given distribution, shifted toward short, middle or long words.
	var base: Array = pools.get("length_distribution", [{"min": 1, "max": 3, "weight": 25}, {"min": 4, "max": 6, "weight": 50}, {"min": 7, "max": 10, "weight": 25}])
	# -1 favours short words, +1 long words, 0 keeps the given distribution.
	var tilt: int = rng.randi_range(-1, 1)
	for i in base.size():
		var b: Dictionary = base[i]
		var w: int = int(b.get("weight", 1))
		var side: int = i - (base.size() - 1) / 2
		w = maxi(1, w + side * tilt * w / 2) if side != 0 else w
		l.lengths.append({"min": int(b.get("min", 1)), "max": int(b.get("max", 1)), "weight": w})
	var r: float = rng.randf()
	l.end_with = "vowel" if r < 0.4 else ("consonant" if r < 0.55 else "any")
	if rng.randf() < 0.55:
		l.female_endings = _pick_some(l.vowels, rng.randi_range(1, 2), rng)
	if rng.randf() < 0.35:
		l.male_endings = _pick_some(l.consonants, 1, rng)
	return l


## Problems in spec [param d] (see the class doc), each prefixed with [param where].
static func validate(d: Variant, where: String) -> Array[String]:
	var errs: Array[String] = []
	if not d is Dictionary:
		errs.append("%s: must be an object" % where)
		return errs
	for key in ["vowels", "consonants"]:
		var v: Variant = (d as Dictionary).get(key)
		if not v is Array or (v as Array).is_empty() or (v as Array).any(func(x: Variant) -> bool: return not x is String or str(x) == ""):
			errs.append("%s.%s: must be a non-empty list of text" % [where, key])
	var pats: Variant = (d as Dictionary).get("patterns")
	if not pats is Array or (pats as Array).is_empty():
		errs.append("%s.patterns: must be a non-empty list" % where)
	else:
		for p in pats:
			var s: String = str((p as Dictionary).get("pattern", "")) if p is Dictionary else ""
			if s == "" or not s.to_upper().replace("V", "").replace("K", "").is_empty() or not (p as Dictionary).get("weight") is int:
				errs.append("%s.patterns: each needs a \"pattern\" of V and K and a whole-number \"weight\" (got %s)" % [where, JSON.stringify(p)])
	var lens: Variant = (d as Dictionary).get("length_distribution")
	if not lens is Array or (lens as Array).is_empty():
		errs.append("%s.length_distribution: must be a non-empty list" % where)
	else:
		for b in lens:
			if not b is Dictionary or not (b as Dictionary).get("min") is int or not (b as Dictionary).get("max") is int \
					or not (b as Dictionary).get("weight") is int or int(b["min"]) < 1 or int(b["max"]) < int(b["min"]):
				errs.append("%s.length_distribution: each needs whole numbers \"min\" >= 1, \"max\" >= min and \"weight\" (got %s)" % [where, JSON.stringify(b)])
	if not str((d as Dictionary).get("end_with", "any")) in ["vowel", "consonant", "any"]:
		errs.append("%s.end_with: must be vowel, consonant or any" % where)
	return errs


## A weighted random entry of [param list] (each has an int "weight"); the first when all weights are 0.
static func _weighted(list: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var total: int = 0
	for e in list:
		total += int(e["weight"])
	if total <= 0:
		return list[0]
	var roll: int = rng.randi() % total
	for e in list:
		roll -= int(e["weight"])
		if roll < 0:
			return e
	return list[0]


## Up to [param n] distinct random items of [param from], as text.
static func _pick_some(from: Array, n: int, rng: RandomNumberGenerator) -> Array[String]:
	var left: Array = from.duplicate()
	var out: Array[String] = []
	for i in mini(n, left.size()):
		out.append(str(left.pop_at(rng.randi() % left.size())))
	return out


## [param v] as an Array[String], skipping empty entries; [] when it is not an array.
static func _strs(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for x in v:
			if str(x) != "":
				out.append(str(x))
	return out


## True when [param w] ends with any of [param units].
static func _ends_with_any(w: String, units: Array[String]) -> bool:
	for u in units:
		if w.ends_with(u):
			return true
	return false


## [param w] without its final unit from [param units] (the longest match), unless that would empty it.
static func _drop_last_unit(w: String, units: Array[String]) -> String:
	var best: int = 0
	for u in units:
		if w.ends_with(u):
			best = maxi(best, u.length())
	return w.substr(0, w.length() - best) if w.length() > best else w
