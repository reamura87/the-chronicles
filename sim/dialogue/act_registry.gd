class_name ActRegistry
extends RefCounted
## The closed registry of social acts (design/vision/DIALOGUE_SYSTEM.md 4.3-4.5): what each
## act claims (face threat, intimacy, power), which responses it allows, how a responder
## leans when picking it (stance), and the lines that realise it. Built from the ruleset's
## social.json; an act that is not registered does not exist ("NoAct", no effect).
##
## No Node or scene tree here (sim/ boundary, DIALOGUE_SYSTEM.md 14.1).
##
## Runs as: plain data object (RefCounted); one instance is built lazily and cached by Rulesets.social().
## Uses: ResponseChooser / DictionJudge (their DEFAULTS name the valid "settings" keys in validation).
## Used by: Rulesets.gd (builds and validates it), NPCDialogueUI.gd (menus, labels, lines, faces),
## response_chooser.gd and realizer.gd (read definitions and lines).
## Add here: new fields on an act, new lookup helpers over social.json, new validation rules for it.
## Not here: the content of acts -> rulesets/*/social.json; picking a reply -> response_chooser.gd;
## judging the tone -> diction_judge.gd.

## When a player act is offered: always; on the first turn only; only when the player has
## wronged the villager; only to someone not yet in the player's village.
const WHEN: Array[String] = ["always", "first_turn", "wronged", "not_recruited"]
## What a player act opens after the reply, besides the reply itself.
const OPENS: Array[String] = ["", "topics", "gift", "recruit"]
## Drives a responder's stance weighs (ResponseChooser.drives).
const STANCE_KEYS: Array[String] = ["warm", "cold", "hostile", "avoid", "dominance"]
## Relationship bands a line or face may be written for.
const BANDS: Array[String] = ["warm", "neutral", "cold"]
## What the speaker is to the player, for acts and lines meant for family ("kin"): the
## villager is the player's parent, elder or younger sibling, spouse or child.
const KIN_ROLES: Array[String] = ["parent", "elder_sibling", "younger_sibling", "spouse", "child"]
## Field types, in the Rulesets schema notation.
const ACT_SCHEMA: Dictionary = {"id": "s", "group": "s", "player": "b", "when": "s?", "opens": "s?",
	"ends": "b?", "face_threat": "n", "intimacy": "n", "power": "n", "affection": "n?",
	"responses": "S?", "stance": "o", "uptake": "n?", "face": "?", "kin": "S?"}

## The "settings" object of social.json: coefficient overrides for ResponseChooser and DictionJudge.
var settings: Dictionary = {}
## Player-facing menu text per act id (social.json "labels"); "id@role" keys give family wordings.
var labels: Dictionary = {}
## Tones the player can speak in (DictionJudge.TONE_SCHEMA), in menu order; the first is
## the everyday one.
var tones: Array = []
## Spoken line choices keyed "act>response[:band|:kin]" or "response[:band]" (social.json "lines");
## each value is a list of choices, each choice a list of text pages.
var lines: Dictionary = {}
## Act id -> act definition Dictionary (social.json "acts").
var _acts: Dictionary = {}
## Act ids in file order, so menus keep the author's ordering.
var _order: Array[String] = []


## Registry from the social.json data (already validated by [method validate]).
static func from_data(d: Dictionary) -> ActRegistry:
	var r := ActRegistry.new()
	r.settings = d.get("settings", {})
	r.labels = d.get("labels", {})
	r.lines = d.get("lines", {})
	r.tones = d.get("tones", [])
	for a in d.get("acts", []):
		r._acts[str(a["id"])] = a
		r._order.append(str(a["id"]))
	return r


## Whether act [param id] is registered.
func has(id: String) -> bool:
	return _acts.has(id)


## The act's definition; {} when it is not registered.
func def(id: String) -> Dictionary:
	return _acts.get(id, {})


## Ids of the acts the player can make, in file order.
func player_acts() -> Array[String]:
	var out: Array[String] = []
	for id in _order:
		if bool(_acts[id].get("player", false)):
			out.append(id)
	return out


## [param kin] (KIN_ROLES, "" for anyone else) picks a family wording when there is one:
## "id@<role>", then "id@kin".
## Returns the player-facing menu text for act [param id] (the id itself when no label exists).
func label(id: String, kin: String = "") -> String:
	if kin != "":
		for k in ["%s@%s" % [id, kin], "%s@kin" % id]:
			if labels.has(k):
				return str(labels[k])
	return str(labels.get(id, id))


## Whether a player act is meant for a speaker who is [param kin] to the player: an act
## with "kin" is offered only to those roles; others to anyone.
func offered_to(id: String, kin: String) -> bool:
	var only: Variant = def(id).get("kin", null)
	return not only is Array or (only as Array).has(kin)


## The line choices for [param response] to [param act] in relationship [param band]: the
## most specific key that exists of "act>response:kin" (when the speaker is [param kin] to
## the player), "act>response:band", "act>response", "response:band", "response". [] when
## none.
func lines_for(act: String, response: String, band: String, kin: String = "") -> Array:
	var keys: Array = ["%s>%s:%s" % [act, response, kin]] if kin != "" else []
	keys.append_array(["%s>%s:%s" % [act, response, band], "%s>%s" % [act, response], "%s:%s" % [response, band], response])
	for k in keys:
		if lines.has(k):
			return lines[k]
	return []


## Face for a response in a band: the act's "face" is one expression or band -> expression.
## Returns an expression name the portrait can draw (default "neutral"); FaceRenderer maps it to a face.
func face_for(response: String, band: String) -> String:
	var f: Variant = def(response).get("face", "neutral")
	if f is Dictionary:
		return str((f as Dictionary).get(band, (f as Dictionary).get("neutral", "neutral")))
	return str(f)


## Problems in social.json data [param d]; [param expressions] are the face names the
## portrait can draw. Empty when usable.
## Called by Rulesets.gd when a ruleset is loaded.
static func validate(d: Dictionary, expressions: Array) -> Array[String]:
	var errs: Array[String] = []
	var acts: Variant = d.get("acts", null)
	if not acts is Array or (acts as Array).is_empty():
		errs.append("social.json: acts: must be a non-empty list")
		return errs
	var st: Variant = d.get("settings", {})
	if not st is Dictionary:
		errs.append("social.json: settings: must be an object")
	else:
		for k in st:
			if not ResponseChooser.DEFAULTS.has(k) and not DictionJudge.DEFAULTS.has(k):
				errs.append("social.json: settings.%s: unknown setting" % k)
			elif not (st[k] is int or st[k] is float):
				errs.append("social.json: settings.%s: must be a number" % k)
	var ids: Dictionary = {}
	for i in (acts as Array).size():
		# Pass 1: every act is an object with a unique id.
		var a: Variant = acts[i]
		var where: String = "social.json: acts[%d]" % i
		if not a is Dictionary or not (a as Dictionary).get("id", null) is String:
			errs.append(where + ": needs an \"id\"")
			continue
		if ids.has(a["id"]):
			errs.append(where + ": id \"%s\" used twice" % a["id"])
		ids[a["id"]] = a
	var lines: Dictionary = d.get("lines", {}) if d.get("lines", {}) is Dictionary else {}
	var labels: Dictionary = d.get("labels", {}) if d.get("labels", {}) is Dictionary else {}
	# Pass 2: per-act checks (field types, enums, faces, player-act requirements).
	for id in ids:
		var a: Dictionary = ids[id]
		var where: String = "social.json: acts[\"%s\"]" % id
		for field in ACT_SCHEMA:
			var t: String = ACT_SCHEMA[field]
			if not a.has(field):
				if not t.ends_with("?"):
					errs.append(where + ": missing \"%s\"" % field)
				continue
			var v: Variant = a[field]
			var ok: bool = true
			match t.trim_suffix("?"):
				"s": ok = v is String
				"b": ok = v is bool
				"n": ok = v is int or v is float
				"o": ok = v is Dictionary
				"S":
					ok = v is Array
					for s in (v if v is Array else []):
						ok = ok and s is String
			if not ok:
				errs.append(where + ".%s: wrong type" % field)
		for k in a:
			if not ACT_SCHEMA.has(k):
				errs.append(where + ": unknown key \"%s\"" % k)
		if str(a.get("when", "always")) not in WHEN:
			errs.append(where + ".when: one of %s" % ", ".join(WHEN))
		for role in (a.get("kin", []) if a.get("kin", []) is Array else []):
			if str(role) not in KIN_ROLES:
				errs.append(where + ".kin: one of %s" % ", ".join(KIN_ROLES))
		if str(a.get("opens", "")) not in OPENS:
			errs.append(where + ".opens: one of %s" % ", ".join(OPENS))
		for k in (a.get("stance", {}) as Dictionary if a.get("stance", {}) is Dictionary else {}):
			if str(k) not in STANCE_KEYS:
				errs.append(where + ".stance: unknown drive \"%s\"" % k)
		var face: Variant = a.get("face", "neutral")
		var faces: Array = (face as Dictionary).values() if face is Dictionary else [face]
		for f in faces:
			if not str(f) in expressions:
				errs.append(where + ".face: no expression \"%s\"" % f)
		if face is Dictionary:
			for b in face:
				if str(b) not in BANDS:
					errs.append(where + ".face: unknown band \"%s\"" % b)
		if bool(a.get("player", false)):
			if not labels.has(id):
				errs.append(where + ": player act needs a label in \"labels\"")
			var resp: Variant = a.get("responses", [])
			if not resp is Array or (resp as Array).is_empty():
				errs.append(where + ".responses: a player act needs at least one")
			for r in (resp if resp is Array else []):
				if not ids.has(r):
					errs.append(where + ".responses: \"%s\" is not a registered act" % r)
				elif not _has_line(lines, str(id), str(r)):
					errs.append("social.json: lines: nothing for \"%s>%s\"" % [id, r])
	# Pass 3: every line entry is a non-empty list of choices, each a list of strings.
	for k in lines:
		var v: Variant = lines[k]
		var ok: bool = v is Array and not (v as Array).is_empty()
		for choice in (v if v is Array else []):
			ok = ok and choice is Array and not (choice as Array).is_empty()
			for s in (choice if choice is Array else []):
				ok = ok and s is String
		if not ok:
			errs.append("social.json: lines[\"%s\"]: a list of choices, each a list of text pages" % k)
	return errs


## Whether any line key could answer [param act] with [param response] (any band).
static func _has_line(lines: Dictionary, act: String, response: String) -> bool:
	for k in ["%s>%s" % [act, response], response]:
		if lines.has(k):
			return true
	for b in BANDS:
		if lines.has("%s>%s:%s" % [act, response, b]) or lines.has("%s:%s" % [response, b]):
			return true
	return false
