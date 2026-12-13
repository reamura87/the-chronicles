class_name NpcAffect
extends RefCounted
## An NPC's affect (NPC_SYSTEM.md 5.1): three continuous axes instead of an exact emotion
## label. valence -1..1 (bad..good), arousal 0..1 (calm..stirred), dominance 0..1 (no
## control..in control). It is the sum of a base, the person's own temperament and the
## weighted conditions they are in (data/npc/affect.json), so the same blow or the same
## kindness moves two people differently. The face is drawn from it through the culture's
## display rules (FaceExpressionModel.shown_name); a label, when one is needed, is only
## derived from it (FaceExpressionModel.nearest).
##
## Pure math: no Node.
##
## Runs as: static helper class (RefCounted), never instanced.
## Uses: KeyedRng (per-person deterministic temperament), data/npc/affect.json (coefficients).
## Used by: VillagerNPC.gd (computes the current affect from conditions), Rulesets.gd (validates the file).
## Add here: new affect math (axes, terms, display-rule defaults) that stays pure and node-free.
## Not here: the face drawing (FaceExpressionModel), the villager state that supplies the conditions (VillagerNPC.gd).

## Path of the affect coefficients file (base, temperament, terms, display_default).
const DATA_PATH: String = "res://data/npc/affect.json"

## Cache of the parsed affect file; filled on first [method data] call.
static var _data: Dictionary = {}


## The affect file, loaded once.
static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(f.get_as_text()) if f != null else null
		_data = parsed if parsed is Dictionary else {"base": [0.0, 0.2, 0.5], "terms": {}}
	return _data


## [valence, arousal, dominance] for conditions [param cond] (term name -> amount, 0..1;
## "bond" -1..1) of the person [param person_key], with the coefficients [param d]
## (defaults to the file).
static func from_conditions(cond: Dictionary, person_key: String, d: Dictionary = {}) -> Array:
	# Fall back to the file coefficients when the caller gave none.
	if d.is_empty():
		d = data()
	# Start from the base, then add this person's fixed temperament offset (deterministic per person_key).
	var base: Array = d.get("base", [0.0, 0.2, 0.5])
	var t: Dictionary = d.get("temperament", {})
	var out: Array = [float(base[0]), float(base[1]), float(base[2])]
	# One stable random offset in -1..1 per axis, scaled by the temperament strength.
	var axes: Array = ["valence", "arousal", "dominance"]
	for i in range(3):
		var r: float = KeyedRng.for_keys([person_key, "temperament", axes[i]]).next_float() * 2.0 - 1.0
		out[i] += r * float(t.get(axes[i], 0.0))
	# Add each present condition: its VAD vector times its amount.
	var terms: Dictionary = d.get("terms", {})
	for k in cond:
		var term: Variant = terms.get(k, null)
		if not term is Dictionary:
			continue
		var v: Array = (term as Dictionary).get("vad", [0.0, 0.0, 0.0])
		var amt: float = float(cond[k])
		for i in range(3):
			out[i] += float(v[i]) * amt
	# Clamp valence to -1..1 and arousal/dominance to 0..1.
	return [clampf(out[0], -1.0, 1.0), clampf(out[1], 0.0, 1.0), clampf(out[2], 0.0, 1.0)]


## The culture's display rules (its "display" object), filled from the file's default.
static func display_rules(culture: Dictionary) -> Dictionary:
	# Start from the default display rules, then override with the culture's own values.
	var out: Dictionary = (data().get("display_default", {}) as Dictionary).duplicate()
	out.erase("note")
	var own: Variant = culture.get("display", null)
	if own is Dictionary:
		for k in own:
			out[k] = float(own[k])
	return out


## Problems in affect data [param d]; empty when usable.
static func validate(d: Dictionary) -> Array[String]:
	# Check the three structural requirements: base triple, terms object, each term's vad triple.
	var errs: Array[String] = []
	var base: Variant = d.get("base", null)
	if not base is Array or (base as Array).size() != 3:
		errs.append("affect.json: base: [valence, arousal, dominance]")
	var terms: Variant = d.get("terms", null)
	if not terms is Dictionary:
		errs.append("affect.json: terms: must be an object")
		return errs
	for k in terms:
		var v: Variant = (terms[k] as Dictionary).get("vad", null) if terms[k] is Dictionary else null
		if not v is Array or (v as Array).size() != 3:
			errs.append("affect.json: terms.%s.vad: [dv, da, dd]" % k)
	return errs
