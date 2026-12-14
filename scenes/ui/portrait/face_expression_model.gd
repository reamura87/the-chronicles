class_name FaceExpressionModel
extends RefCounted
## Expressions as part-by-part facial controls (after FACS action units and the
## per-side face controls of modern face rigs): every control is a number on -100..100,
## and an expression is a RANGE for each control (data/portrait/expressions.json).
## Each person lands somewhere of their own inside every range, so two villagers show
## disgust differently (one lifts the brows, one lowers them) while the controls that make
## disgust readable (nose wrinkle, raised upper lip) stay in a narrow band.
##
## Then the parts are tied together the way facial muscles are ([method couple]): a big
## smile lifts the cheeks and narrows the eyes, a wrinkled nose lifts the lip and lowers
## the brows, lowered brows press the lids. The renderer turns the final numbers into
## positions measured in the face's own proportions, so the same numbers move a narrow
## eye, a wide mouth or a high brow of any people by their own amount.
##
## Pure math: no Node, no drawing.
##
## Runs as: static helper class (RefCounted), never instanced.
## Uses: KeyedRng (per-person deterministic random numbers), data/portrait/expressions.json
##       (the expression ranges, loaded once into [member _data]).
## Used by: face_renderer.gd (turns controls into face geometry), NPCDialogueUI.gd,
##          Rulesets.gd (validate), VillagerNPC.gd / npc_affect.gd (shown_name for display).
## Add here: new expression controls, muscle coupling rules, display-rule maths.
## Not here: drawing the face -> face_renderer.gd; the expression numbers themselves ->
##           data/portrait/expressions.json.

## Every control and its meaning at -100 / +100.
const CONTROLS: Dictionary = {
	"brow_inner": "inner brow down / up",
	"brow_outer": "outer brow down / up",
	"brow_squeeze": "0 / brows drawn together and down (frown lines)",
	"lid": "eye closed / wide open (0 = rest)",
	"cheek": "lower lid dropped / cheek pushed up under the eye",
	"gaze_x": "looking to the face's right / left",
	"gaze_y": "looking up / down",
	"pupil": "pupil small / large",
	"nose_wrinkle": "0 / nose wrinkled",
	"lip_raise": "0 / upper lip lifted",
	"corner": "mouth corner down / up",
	"open": "lips pressed shut / jaw dropped",
	"width": "mouth puckered narrow / stretched wide",
	"press": "0 / lips pressed thin",
	"teeth": "0 / teeth shown",
	"flush": "0 / flushed red",
	"pallor": "0 / blood drained",
	"tears": "0 / tears",
	"bags": "0 / tired shadows under the eyes",
}
## Controls a face has twice, once per side ("_l" the face's left, "_r" its right).
const SIDED: Array[String] = ["brow_inner", "brow_outer", "lid", "cheek", "corner"]
## Path of the expression data file.
const DATA_PATH: String = "res://data/portrait/expressions.json"


## Cached parsed content of [constant DATA_PATH]; filled by [method data] on first use.
static var _data: Dictionary = {}


## The expression file, loaded once.
static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(f.get_as_text()) if f != null else null
		_data = parsed if parsed is Dictionary else {"expressions": {"neutral": {}}, "person": {}, "coupling": {}}
	return _data


## Names of every expression.
static func names() -> Array:
	return (data()["expressions"] as Dictionary).keys()


## Final controls of [param expression] for the person [param person_seed] (unknown
## names give "neutral"): one value per control, sided controls as name_l / name_r.
## [param overrides] (control -> value) replace values before coupling (talking frames).
## [param moment] picks one occasion: 0 is the person's usual face; any other number
## re-rolls the occasion's share of each control (1 - moment_style_weight), so the same person
## smiles a little differently each time while their own manner (the style share and
## their favourite side) stays.
## A name made by [method shown_name] ("~...") is a face shown through a culture's display
## rules, from an affect state or from a named expression.
static func controls(expression: String, person_seed: int, overrides: Dictionary = {}, moment: int = 0) -> Dictionary:
	# pick the raw numbers: culture-filtered ("~...") or a plain named expression
	var out: Dictionary
	if expression.begins_with(SHOWN_PREFIX):
		out = _shown(expression, person_seed)
	else:
		out = _raw(expression, person_seed, moment)
	# overrides (talking frames) replace values before coupling
	for k in overrides:
		out[k] = float(overrides[k])
	# muscle coupling reads the coefficients from the "coupling" section of expressions.json
	return couple(out, data().get("coupling", {}))


## Controls before muscle coupling.
static func _raw(expression: String, person_seed: int, moment: int) -> Dictionary:
	# expression ranges and person parameters from data/portrait/expressions.json
	var d: Dictionary = data()
	var exprs: Dictionary = d["expressions"]
	var ex: Dictionary = exprs.get(expression, exprs.get("neutral", {}))
	var person: Dictionary = d.get("person", {})
	# an occasion leans less on the person's manner than their usual face does
	var style_w: float = float(person.get("style_weight", 0.65)) if moment == 0 else float(person.get("moment_style_weight", 0.3))
	var side_jitter: float = float(person.get("side_jitter", 8.0))
	# a person mirrors one-sided expressions to their own favourite side
	var flip: bool = bool(ex.get("mirror", false)) and favourite_side(person_seed) < 0.0
	var out: Dictionary = {}
	# -> KeyedRng: deterministic random numbers keyed by person and control
	for c in CONTROLS:
		var style: float = KeyedRng.for_keys([person_seed, "style", c]).next_float()
		var own_keys: Array = [person_seed, "expr", expression, c]
		var asym_keys: Array = [person_seed, "asym", expression, c]
		if moment != 0:
			own_keys.append(moment)
			asym_keys.append(moment)
		var own: float = KeyedRng.for_keys(own_keys).next_float()
		var u: float = style_w * style + (1.0 - style_w) * own
		if c in SIDED:
			var jr := KeyedRng.for_keys(asym_keys)
			for s in ["_l", "_r"]:
				var key: String = c + (("_r" if s == "_l" else "_l") if flip else s)
				var rg: Array = _range(ex, key, c)
				var v: float = lerpf(rg[0], rg[1], u) + (jr.next_float() - 0.5) * side_jitter
				out[c + s] = clampf(v, minf(rg[0], rg[1]) - side_jitter * 0.5, maxf(rg[0], rg[1]) + side_jitter * 0.5)
		else:
			var rg: Array = _range(ex, c, c)
			var v: float = lerpf(rg[0], rg[1], u)
			if flip and c == "gaze_x":
				v = -v
			out[c] = v
	return out


## The side a person leans one-sided expressions to (and lets masked feeling leak on):
## +1 the face's left, -1 its right.
static func favourite_side(person_seed: int) -> float:
	return 1.0 if KeyedRng.for_keys([person_seed, "side"]).next_float() >= 0.5 else -1.0


# ------------------------------------------------------------------------------
# AFFECT AND DISPLAY RULES
# ------------------------------------------------------------------------------
## Marks an expression name built by [method shown_name].
const SHOWN_PREFIX: String = "~"
## The expression the body's pain draws over the face.
const PAIN_EXPRESSION: String = "in_pain"


## [valence, arousal, dominance] anchor of a named expression (neutral's when it has none).
static func anchor(expression: String) -> Array:
	var exprs: Dictionary = data()["expressions"]
	var ex: Dictionary = exprs.get(expression, exprs.get("neutral", {}))
	var v: Variant = ex.get("vad", [0.0, 0.2, 0.5])
	return [float(v[0]), float(v[1]), float(v[2])]


## Named expressions nearest the affect state, with their mixing weights (summing to 1),
## nearest first: [[name, weight], ...]. Only the "mix" nearest take part, so a face is
## between two neighbours, never a blur of all twenty.
static func nearest(valence: float, arousal: float, dominance: float) -> Array:
	var bl: Dictionary = data().get("affect_blend", {})
	var aw: Array = bl.get("axis_weight", [1.0, 0.8, 0.6])
	var width: float = float(bl.get("width", 0.18))
	var mix: int = int(bl.get("mix", 2))
	# squared distance of every named expression anchor to the given affect state
	var scored: Array = []
	for name in names():
		var a: Array = anchor(name)
		var dist2: float = pow((valence - a[0]) * float(aw[0]), 2.0) + pow((arousal - a[1]) * float(aw[1]), 2.0) + pow((dominance - a[2]) * float(aw[2]), 2.0)
		scored.append([name, dist2])
	scored.sort_custom(func(x: Array, y: Array) -> bool: return float(x[1]) < float(y[1]))
	var out: Array = []
	var total: float = 0.0
	for i in range(mini(mix, scored.size())):
		# relative to the nearest, so a state far from every anchor still mixes its two
		var w: float = exp(-(float(scored[i][1]) - float(scored[0][1])) / (width * width))
		out.append([scored[i][0], w])
		total += w
	# normalise so the mixing weights sum to 1
	for o in out:
		o[1] = float(o[1]) / total
	return out


## The name of a face shown through display rules, for the portrait cache and renderer.
## [param base] is a named expression, or "" to take the face from [param vad]
## ([valence, arousal, dominance]). [param display]: the culture's "expressiveness" (how
## far a feeling shows), "mask_negative" (how much of a bad feeling is held back in front
## of the player) and "leak" (how much of what is held back still slips out on one side).
## [param pain] 0..1 is the body's own signal, laid over whatever is felt (pain is not an
## emotion and is hard to hide). Values are rounded so nearby states share one portrait.
static func shown_name(base: String, vad: Array, display: Dictionary, moment: int, pain: float = 0.0) -> String:
	var b: String = base
	if b == "":
		b = "%d,%d,%d" % [roundi(float(vad[0]) * 10.0), roundi(float(vad[1]) * 10.0), roundi(float(vad[2]) * 10.0)]
	return "%s%s|%d|%d|%d|%d|%d" % [SHOWN_PREFIX, b, roundi(float(display.get("expressiveness", 1.0)) * 20.0), roundi(float(display.get("mask_negative", 0.0)) * 20.0), roundi(float(display.get("leak", 0.0)) * 20.0), moment, roundi(clampf(pain, 0.0, 1.0) * 5.0)]


## Uncoupled controls of a [method shown_name] face: the face that is felt (an affect mix
## or a named expression), scaled from the person's neutral face by the culture's
## expressiveness; a bad feeling is held back by mask_negative, and part of what is held
## back leaks out on the person's favourite side only, an uneven, half-hidden face.
static func _shown(spec: String, person_seed: int) -> Dictionary:
	# the "~" name encodes: base|expressiveness|mask|leak|moment|pain (see shown_name)
	var parts: PackedStringArray = spec.substr(SHOWN_PREFIX.length()).split("|")
	var base: String = parts[0]
	var expressive: float = float(parts[1]) / 20.0 if parts.size() > 1 else 1.0
	var mask: float = float(parts[2]) / 20.0 if parts.size() > 2 else 0.0
	var leak: float = float(parts[3]) / 20.0 if parts.size() > 3 else 0.0
	var moment: int = int(parts[4]) if parts.size() > 4 else 0
	var pain: float = float(parts[5]) / 5.0 if parts.size() > 5 else 0.0
	var felt: Dictionary
	var valence: float
	var arousal: float
	# affect mix: blend the nearest named expressions by weight
	if base.contains(","):
		var v: PackedStringArray = base.split(",")
		valence = float(v[0]) / 10.0
		arousal = float(v[1]) / 10.0
		felt = {}
		for pair in nearest(valence, float(v[1]) / 10.0, float(v[2]) / 10.0):
			var c: Dictionary = _raw(str(pair[0]), person_seed, moment)
			for k in c:
				felt[k] = float(felt.get(k, 0.0)) + float(c[k]) * float(pair[1])
	else:
		felt = _raw(base, person_seed, moment)
		valence = float(anchor(base)[0])
		arousal = float(anchor(base)[1])
	# body pain pulls the face toward the pain expression
	if pain > 0.0:
		var hurt: Dictionary = _raw(PAIN_EXPRESSION, person_seed, moment)
		for k in felt:
			felt[k] = lerpf(float(felt[k]), float(hurt[k]), pain)
		valence = minf(valence, 0.0) - pain
	var rest: Dictionary = _raw("neutral", person_seed, moment)
	# a strong feeling breaks through: the mask weakens as arousal rises past a point
	var bl: Dictionary = data().get("affect_blend", {})
	var breaks: float = clampf((arousal - float(bl.get("mask_break_from", 0.5))) * float(bl.get("mask_break", 1.2)), 0.0, float(bl.get("mask_break_max", 0.6)))
	var held: float = mask * (1.0 - breaks) if valence < 0.0 else 0.0
	var seen: float = expressive * (1.0 - held)
	var leaked: float = expressive * held * leak
	var side_key: String = "_l" if favourite_side(person_seed) > 0.0 else "_r"
	# scale each control from the neutral face by what is shown, plus the leak on the favourite side
	var out: Dictionary = {}
	for k in felt:
		var amt: float = seen
		if str(k).ends_with(side_key) and str(k).trim_suffix(side_key) in SIDED:
			amt += leaked
		out[k] = clampf(float(rest[k]) + (float(felt[k]) - float(rest[k])) * amt, -100.0, 100.0)
	return out


## [lo, hi] for control key [param key] (a sided key falls back to its base name).
static func _range(ex: Dictionary, key: String, base: String) -> Array:
	var v: Variant = ex.get(key, ex.get(base, 0.0))
	if v is Array:
		return [float(v[0]), float(v[1])]
	return [float(v), float(v)]


## Tie the parts together like the muscles under them do. Coefficients come from the
## file's "coupling" section; every result is clamped to -100..100.
static func couple(c: Dictionary, k: Dictionary) -> Dictionary:
	# coupling: copy, then tie parts together like muscles
	var o: Dictionary = c.duplicate()
	var kv := func(name: String, dflt: float) -> float: return float(k.get(name, dflt))
	var wr: float = maxf(float(o["nose_wrinkle"]), 0.0)
	var sq: float = maxf(float(o["brow_squeeze"]), 0.0)
	o["lip_raise"] = float(o["lip_raise"]) + wr * kv.call("wrinkle_to_lip", 0.45)
	for s in ["_l", "_r"]:
		# a real smile lifts the cheek and narrows the eye above it
		var smile: float = maxf(float(o["corner" + s]) - kv.call("smile_cheek_from", 30.0), 0.0)
		o["cheek" + s] = float(o["cheek" + s]) + smile * kv.call("smile_to_cheek", 0.6) + wr * kv.call("wrinkle_to_cheek", 0.4)
		o["lid" + s] = float(o["lid" + s]) - smile * kv.call("smile_to_lid", 0.3) - wr * kv.call("wrinkle_to_lid", 0.2) - sq * kv.call("squeeze_to_lid", 0.15)
		# the nose wrinkler drags the inner brow down with it
		o["brow_inner" + s] = float(o["brow_inner" + s]) - wr * kv.call("wrinkle_to_brow", 0.3)
	# a wide-dropped jaw pulls the corners down a little unless they smile
	var op: float = maxf(float(o["open"]), 0.0)
	for s in ["_l", "_r"]:
		if float(o["corner" + s]) < 20.0:
			o["corner" + s] = float(o["corner" + s]) - maxf(op - 50.0, 0.0) * kv.call("jaw_to_corner", 0.2)
	# teeth show when the lips part far enough: by a lifted lip, a wide grin, or the jaw
	var bare: float = maxf(float(o["lip_raise"]) - 30.0, 0.0) * 1.2 + maxf((float(o["corner_l"]) + float(o["corner_r"])) * 0.5 - 50.0, 0.0) * 1.5
	if op > kv.call("teeth_open_from", 25.0):
		o["teeth"] = maxf(float(o["teeth"]), minf(bare + op * 0.5, 100.0))
	else:
		# nearly shut: only what a lifted lip or a grin bares
		o["teeth"] = maxf(minf(float(o["teeth"]), op * 3.0), minf(bare, 100.0))
	# clamp every result to -100..100
	for key in o:
		o[key] = clampf(float(o[key]), -100.0, 100.0)
	return o


## Problems in expression data [param d]; empty when usable.
static func validate(d: Dictionary) -> Array[String]:
	# checks used by Rulesets.gd when data is loaded
	var errs: Array[String] = []
	var exprs: Variant = d.get("expressions", null)
	if not exprs is Dictionary or not (exprs as Dictionary).has("neutral"):
		errs.append("expressions.json: expressions: must be an object with \"neutral\"")
		return errs
	for name in exprs:
		var ex: Variant = exprs[name]
		if not ex is Dictionary:
			errs.append("expressions.json: %s: must be an object" % name)
			continue
		for key in ex:
			if key == "mirror" or key == "note":
				continue
			if key == "vad":
				var a: Variant = ex[key]
				if not a is Array or (a as Array).size() != 3 or float(a[0]) < -1.0 or float(a[0]) > 1.0 or float(a[1]) < 0.0 or float(a[1]) > 1.0 or float(a[2]) < 0.0 or float(a[2]) > 1.0:
					errs.append("expressions.json: %s.vad: [valence -1..1, arousal 0..1, dominance 0..1]" % name)
				continue
			var base: String = key.trim_suffix("_l").trim_suffix("_r") if key.ends_with("_l") or key.ends_with("_r") else key
			if not CONTROLS.has(base) or (base != key and not base in SIDED):
				errs.append("expressions.json: %s.%s: unknown control" % [name, key])
				continue
			var v: Variant = ex[key]
			var vals: Array = v if v is Array else [v]
			if v is Array and (v as Array).size() != 2:
				errs.append("expressions.json: %s.%s: a range is [low, high]" % [name, key])
			for x in vals:
				if not (x is int or x is float) or float(x) < -100.0 or float(x) > 100.0:
					errs.append("expressions.json: %s.%s: values are numbers in -100..100" % [name, key])
	return errs
