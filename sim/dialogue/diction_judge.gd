class_name DictionJudge
extends RefCounted
## How a listener judges the way something was said (design/vision/DIALOGUE_SYSTEM.md 8.1-8.3,
## 5.3): the speaker's tone (register, warmth, dominance, humour, intensity) against what the
## listener's culture expects from someone of that standing, closeness and audience.
##
## - Register too low for the listener (8.1) threatens their face ("ft_words").
## - Dominance above what the standing allows (8.2) threatens it too ("ft_manner").
## - Register far above what the closeness calls for reads as flattery and takes away from
##   the warmth the act would earn (8.5).
## - A culture's taboos (8.3) offend by severity x the listener's conservatism x how public it
##   was x how distant the speaker is.
##
## The result replaces the act's own face threat and scales the affection it earns; the
## response chooser and affection rules then work as before. Pure functions, no Node.

## Default coefficients; social.json "settings" overrides the k_* and other keys here.
const DEFAULTS: Dictionary = {
	"k_status": 0.4,
	"k_intimacy": 0.25,
	"k_audience": 0.1,
	"audience_floor": 0.6,
	"allowed_dominance": 0.3,
	"allowed_dominance_status": 0.8,
	"k_manner": 0.5,
	"flattery_from": 0.3,
	"flattery_cost": 1.2,
	"warmth_gain": 0.5,
	"intensity_gain": 0.5,
	"taboo_private": 0.6,
	# where the player stands to the listener (+ listener higher), read by the dialogue
	"status_chief": 0.5,
	"status_elder": 0.25,
	"elder_age": 50,
	"status_parent": 0.3,
	"status_elder_sibling": 0.15,
	"status_younger_sibling": -0.15,
	"status_child": -0.4,
	"status_follower": -0.3,
	"intimacy_kin": 0.9,
	"audience_per_onlooker": 0.34,
	"audience_radius": 220.0,
	"affront_from": 0.55,
	"affront_days": 3,
}
## A culture's speech norms when it names none (cultures.json "speech").
const NORM_DEFAULT: Dictionary = {"base_register": 0.4, "deference": 0.8, "conservatism": 0.5, "taboos": []}
## Tone fields (social.json "tones"), each -1..1 except register (0..1).
const TONE_SCHEMA: Dictionary = {"id": "s", "label": "s", "register": "n", "warmth": "n?", "dominance": "n?", "humor": "n?", "intensity": "n?"}
## What a taboo can be bound to: an act id, a tone id, and a situation.
const TABOO_WHEN: Array[String] = ["", "public", "grieving", "elder", "kin"]


## Speech norms of [param culture] (a cultures.json entry), defaults filled in.
static func norm_of(culture: Dictionary) -> Dictionary:
	var out: Dictionary = NORM_DEFAULT.duplicate(true)
	var own: Variant = culture.get("speech", {})
	if own is Dictionary:
		for k in own:
			out[k] = own[k]
	return out


## The register the listener expects (8.1). ctx: "status_gap" (-1..1, + when the listener
## stands above the speaker), "intimacy" (0..1), "audience" (0..1).
static func expected_register(norm: Dictionary, ctx: Dictionary, s: Dictionary) -> float:
	return clampf(float(norm["base_register"])
		+ float(s["k_status"]) * float(ctx.get("status_gap", 0.0))
		+ float(s["k_intimacy"]) * (0.5 - float(ctx.get("intimacy", 0.0)))
		+ float(s["k_audience"]) * (float(ctx.get("audience", 0.0)) - 0.5), 0.0, 1.0)


## The judgment of [param act] (an ActRegistry definition) said in [param tone] (a
## social.json tone). ctx adds "grieving", "elder", "kin" (bools) for taboos. Returns
## "face_threat" (what replaces the act's own), "gain" (multiplier on the affection the act
## earns), "expected", "delta", "ft_words", "ft_manner", "flattery", "taboo" (offense) and
## "taboo_note" (what offended, "" for none).
static func judge(act: Dictionary, act_id: String, tone: Dictionary, ctx: Dictionary, norm: Dictionary, settings: Dictionary = {}) -> Dictionary:
	var s: Dictionary = DEFAULTS.duplicate()
	for k in settings:
		if s.has(k):
			s[k] = settings[k]
	var gap: float = float(ctx.get("status_gap", 0.0))
	var aud: float = clampf(float(ctx.get("audience", 0.0)), 0.0, 1.0)
	var intimacy: float = clampf(float(ctx.get("intimacy", 0.0)), 0.0, 1.0)
	var deference: float = float(norm["deference"])
	var expected: float = expected_register(norm, ctx, s)
	var delta: float = float(tone.get("register", 0.4)) - expected
	var ft_words: float = maxf(0.0, -delta) * (0.5 + 0.5 * maxf(gap, 0.0)) * (0.6 + 0.4 * aud) * deference
	var allowed: float = float(s["allowed_dominance"]) - float(s["allowed_dominance_status"]) * gap
	var ft_manner: float = float(s["k_manner"]) * maxf(0.0, float(tone.get("dominance", 0.0)) - allowed)
	var floor_a: float = float(s["audience_floor"])
	var ft: float = (float(act.get("face_threat", 0.0)) + ft_manner) * (floor_a + (1.0 - floor_a) * aud) * deference + ft_words
	var offense: float = 0.0
	var note: String = ""
	for t in norm.get("taboos", []):
		if not _taboo_applies(t, act_id, str(tone.get("id", "")), ctx):
			continue
		var o: float = float(t.get("severity", 0.5)) * float(norm["conservatism"]) \
			* (1.0 if aud > 0.0 else float(s["taboo_private"])) * (1.0 - intimacy)
		if o > offense:
			offense = o
			note = str(t.get("note", ""))
	ft += offense
	var flattery: float = clampf((delta - float(s["flattery_from"])) * float(s["flattery_cost"]) * (1.0 - intimacy), 0.0, 1.0)
	var intensity: float = float(tone.get("intensity", 0.0))
	var gain: float = maxf(0.0, (1.0 + float(s["warmth_gain"]) * float(tone.get("warmth", 0.0))) * (1.0 - flattery)) * (1.0 + float(s["intensity_gain"]) * intensity)
	ft *= 1.0 + float(s["intensity_gain"]) * maxf(intensity, 0.0)
	return {"face_threat": clampf(ft, 0.0, 1.5), "gain": gain, "expected": expected, "delta": delta,
		"ft_words": ft_words, "ft_manner": ft_manner, "flattery": flattery, "taboo": offense, "taboo_note": note}


static func _taboo_applies(t: Dictionary, act_id: String, tone_id: String, ctx: Dictionary) -> bool:
	if t.has("act") and str(t["act"]) != act_id:
		return false
	if t.has("tone") and str(t["tone"]) != tone_id:
		return false
	match str(t.get("when", "")):
		"public":
			return float(ctx.get("audience", 0.0)) > 0.0
		"grieving", "elder", "kin":
			return bool(ctx.get(str(t["when"]), false))
	return true


## Problems in the tones list [param tones] and the "speech" of each culture in
## [param cultures]; empty when usable.
static func validate(tones: Variant, cultures: Array) -> Array[String]:
	var errs: Array[String] = []
	if tones != null:
		if not tones is Array or (tones as Array).is_empty():
			errs.append("social.json: tones: a non-empty list")
		else:
			for i in (tones as Array).size():
				var t: Variant = tones[i]
				if not t is Dictionary:
					errs.append("social.json: tones[%d]: must be an object" % i)
					continue
				for f in TONE_SCHEMA:
					var opt: bool = str(TONE_SCHEMA[f]).ends_with("?")
					if not (t as Dictionary).has(f):
						if not opt:
							errs.append("social.json: tones[%d]: missing \"%s\"" % [i, f])
					elif (str(TONE_SCHEMA[f]).begins_with("s") and not t[f] is String) or (str(TONE_SCHEMA[f]).begins_with("n") and not (t[f] is int or t[f] is float)):
						errs.append("social.json: tones[%d].%s: wrong type" % [i, f])
	for c in cultures:
		var sp: Variant = (c as Dictionary).get("speech", null)
		if sp == null:
			continue
		var where: String = "cultures.json: %s.speech" % str(c.get("id", "?"))
		if not sp is Dictionary:
			errs.append(where + ": must be an object")
			continue
		for k in sp:
			if not NORM_DEFAULT.has(k):
				errs.append(where + ": unknown key \"%s\"" % k)
			elif k != "taboos" and not (sp[k] is int or sp[k] is float):
				errs.append(where + ".%s: must be a number" % k)
		for t in (sp.get("taboos", []) if sp.get("taboos", []) is Array else []):
			if not t is Dictionary or not (t as Dictionary).has("severity"):
				errs.append(where + ".taboos: each needs a \"severity\"")
			elif str(t.get("when", "")) not in TABOO_WHEN:
				errs.append(where + ".taboos.when: one of %s" % ", ".join(TABOO_WHEN))
	return errs
