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
const DATA_PATH: String = "res://data/portrait/expressions.json"

static var _data: Dictionary = {}


## The expression file, loaded once.
static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(f.get_as_text()) if f != null else null
		_data = parsed if parsed is Dictionary else {"expressions": {"netral": {}}, "person": {}, "coupling": {}}
	return _data


## Names of every expression.
static func names() -> Array:
	return (data()["expressions"] as Dictionary).keys()


## Final controls of [param expression] for the person [param person_seed] (unknown
## names give "netral"): one value per control, sided controls as name_l / name_r.
## [param overrides] (control -> value) replace values before coupling (talking frames).
## [param moment] picks one occasion: 0 is the person's usual face; any other number
## re-rolls the occasion's share of each control (1 - moment_style_weight), so the same person
## smiles a little differently each time while their own manner (the style share and
## their favourite side) stays.
static func controls(expression: String, person_seed: int, overrides: Dictionary = {}, moment: int = 0) -> Dictionary:
	var d: Dictionary = data()
	var exprs: Dictionary = d["expressions"]
	var ex: Dictionary = exprs.get(expression, exprs.get("netral", {}))
	var person: Dictionary = d.get("person", {})
	# an occasion leans less on the person's manner than their usual face does
	var style_w: float = float(person.get("style_weight", 0.65)) if moment == 0 else float(person.get("moment_style_weight", 0.3))
	var side_jitter: float = float(person.get("side_jitter", 8.0))
	# a person mirrors one-sided expressions to their own favourite side
	var flip: bool = bool(ex.get("mirror", false)) and KeyedRng.for_keys([person_seed, "side"]).next_float() < 0.5
	var out: Dictionary = {}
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
	for k in overrides:
		out[k] = float(overrides[k])
	return couple(out, d.get("coupling", {}))


## [lo, hi] for control key [param key] (a sided key falls back to its base name).
static func _range(ex: Dictionary, key: String, base: String) -> Array:
	var v: Variant = ex.get(key, ex.get(base, 0.0))
	if v is Array:
		return [float(v[0]), float(v[1])]
	return [float(v), float(v)]


## Tie the parts together like the muscles under them do. Coefficients come from the
## file's "coupling" section; every result is clamped to -100..100.
static func couple(c: Dictionary, k: Dictionary) -> Dictionary:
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
	for key in o:
		o[key] = clampf(float(o[key]), -100.0, 100.0)
	return o


## Problems in expression data [param d]; empty when usable.
static func validate(d: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	var exprs: Variant = d.get("expressions", null)
	if not exprs is Dictionary or not (exprs as Dictionary).has("netral"):
		errs.append("expressions.json: expressions: must be an object with \"netral\"")
		return errs
	for name in exprs:
		var ex: Variant = exprs[name]
		if not ex is Dictionary:
			errs.append("expressions.json: %s: must be an object" % name)
			continue
		for key in ex:
			if key == "mirror" or key == "note":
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
