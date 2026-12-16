class_name HairPlan
extends RefCounted
## The plan for the parts of a hair style the player did not paint: how long the hair
## is behind the head, how thick, whether it is tied up, how dark the unseen side is.
##
## A plan is a small Dictionary of numbers and names. It comes from one of two places:
## [method analyze] reads it from the painting with plain image maths (always available,
## works offline), or an AI service proposes one (scenes/ui/hair/hair_ai_remote.gd). An AI
## proposal is only a suggestion: [method sanitize] clamps every field and drops everything
## unknown before HairSynth uses it (CANON L8: AI suggests, the code decides).
##
## Runs as: static helper class, never instanced.
## Uses: CustomHair (canvas size and face frame).
## Used by: HairSynth.gd, scenes/ui/hair/hair_paint_editor.gd, scenes/ui/hair/hair_ai_remote.gd.
## Add here: a new plan field (default, range, and how analyze() reads it).
## Not here: how a plan becomes pixels -> HairSynth.gd; the network call -> hair_ai_remote.gd.
##
## Fields: "parting" ("none", "center", "side"), "back_len" (cell row where the hair behind the head ends, 26..78), "curtain" (hair hangs
## behind the neck and shoulders), "volume" (0..1, how far the hair stands off the skull), "tie"
## ("none", "ponytail", "topknot"), "tie_len" (ponytail length in cells, 4..26), "streaks" (0..1,
## strand contrast on the unseen sides), "shade" (0..0.4, how much darker the back is), "notes"
## (text for the player, never used by the generator).

## The tie styles HairSynth can build.
const TIES: Array[String] = ["none", "ponytail", "topknot"]
## The partings HairSynth can draw on the crown of the unseen side.
const PARTINGS: Array[String] = ["none", "center", "side"]
## Alpha above which a painted cell counts as hair.
const SOLID: float = 0.5


## The plan used when nothing is known: medium length, no tie.
static func default_plan() -> Dictionary:
	return {"back_len": 40.0, "curtain": false, "volume": 0.4, "tie": "none", "tie_len": 12.0, "streaks": 0.5,
		"shade": 0.2, "parting": "none", "notes": ""}


## A plan read from the painting [param front] by image maths alone: the lowest hair beside the
## face tells the length, hair past the chin means it hangs behind the shoulders, width above the
## ears tells the volume.
static func analyze(front: Image) -> Dictionary:
	var plan: Dictionary = default_plan()
	var chin_y: float = CustomHair.FACE_CY + CustomHair.FACE_RY
	var band_lo: float = CustomHair.FACE_RX * 0.75
	var band_hi: float = CustomHair.FACE_RX * 1.7
	var side_bottom: int = -1      # lowest hair row beside the face
	var cap_bottom: int = -1       # lowest hair row above the chin line
	var top_y: int = -1
	var upper_ext: float = 0.0     # widest hair above the ears
	for v in range(CustomHair.H):
		for u in range(CustomHair.W):
			if front.get_pixel(u, v).a < SOLID:
				continue
			var ax: float = absf(float(u) + 0.5 - CustomHair.FACE_CX)
			if top_y < 0:
				top_y = v
			if ax >= band_lo and ax <= band_hi:
				side_bottom = v
			if float(v) <= chin_y and ax <= band_hi:
				cap_bottom = v
			if v >= 12 and v <= 34:
				upper_ext = maxf(upper_ext, ax)
	if top_y < 0:
		return plan
	var curtain: bool = side_bottom > int(chin_y) - 2
	plan["curtain"] = curtain
	if curtain:
		plan["back_len"] = clampf(float(side_bottom) + 2.0, 40.0, 78.0)
	elif side_bottom >= 0:
		# hair that stops above the ears is cut a little lower at the back than the front shows;
		# locks that hang beside the face already show where the length ends
		var extra: float = 6.0 if side_bottom < 36 else 2.0
		plan["back_len"] = clampf(float(side_bottom) + extra, 30.0, 48.0)
	else:
		plan["back_len"] = clampf(float(cap_bottom) + 6.0, 30.0, 42.0)
	plan["volume"] = clampf((upper_ext - 12.0) / 10.0, 0.0, 1.0)
	plan["parting"] = _find_parting(front)
	return plan


## "center" or "side" when the fringe of [param front] is split by a gap of skin, else "none".
## Looks along the rows just under the hairline for a short empty run with hair on both sides.
static func _find_parting(front: Image) -> String:
	var top: int = int(CustomHair.FACE_CY - CustomHair.FACE_RY)
	for v in range(top, top + 5):
		var row: Array[bool] = []
		for u in range(CustomHair.W):
			row.append(front.get_pixel(u, v).a >= SOLID)
		for u in range(20, 44):
			if row[u]:
				continue
			var a: int = u
			while a < 44 and not row[a]:
				a += 1
			# an empty run of 1..3 cells with hair at least 3 cells wide on each side
			if a - u <= 3 and u >= 4 and a < CustomHair.W - 4 and row[u - 1] and row[u - 2] and row[u - 3] and row[a] and row[a + 1] and row[a + 2]:
				return "center" if absf(float(u + a) * 0.5 - CustomHair.FACE_CX) <= 2.0 else "side"
	return "none"


## [param raw] (from an AI service or an old save) cleaned into a plan: only known fields,
## numbers clamped, a tie from [constant TIES], notes cut to 140 plain characters. A field
## that is missing or of the wrong kind takes its value from [param base].
static func sanitize(raw: Variant, base: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	if not (raw is Dictionary):
		return out
	var r: Dictionary = raw
	out["back_len"] = _num(r, "back_len", float(out["back_len"]), 26.0, 78.0)
	out["volume"] = _num(r, "volume", float(out["volume"]), 0.0, 1.0)
	out["tie_len"] = _num(r, "tie_len", float(out["tie_len"]), 4.0, 26.0)
	out["streaks"] = _num(r, "streaks", float(out["streaks"]), 0.0, 1.0)
	out["shade"] = _num(r, "shade", float(out["shade"]), 0.0, 0.4)
	if r.get("curtain", null) is bool:
		out["curtain"] = r["curtain"]
	if str(r.get("tie", "")) in TIES:
		out["tie"] = str(r["tie"])
	if str(r.get("parting", "")) in PARTINGS:
		out["parting"] = str(r["parting"])
	if r.get("notes", null) is String:
		var t: String = ""
		for ch in (r["notes"] as String).substr(0, 140):
			if ch.unicode_at(0) >= 32:
				t += ch
		out["notes"] = t
	return out


## Number [param key] of [param d] as a float inside [param lo]..[param hi], or [param fallback].
static func _num(d: Dictionary, key: String, fallback: float, lo: float, hi: float) -> float:
	var v: Variant = d.get(key, null)
	if v is int or v is float:
		var f: float = float(v)
		if not is_nan(f) and not is_inf(f):
			return clampf(f, lo, hi)
	return fallback
