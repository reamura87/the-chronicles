class_name ResponseChooser
extends RefCounted
## How a villager answers a social act (design/vision/DIALOGUE_SYSTEM.md 3.3 steps 4-6,
## NPC_SYSTEM.md 6.1): drives from the act's claims and the villager's state, a utility
## per allowed response from its stance, then a softmax pick with a keyed RNG.
##
## Step 1 of the dialogue rebuild: the villager's state is what the game has now
## (affection, a grudge, hurt, boldness), standing in for the continuous affect of
## NPC_SYSTEM.md 5.1. Every coefficient comes from social.json "settings".
##
## Pure functions, no Node (sim/ boundary).

## Default coefficients; social.json "settings" overrides any of them.
const DEFAULTS: Dictionary = {
	"temperature": 0.25,
	"face_cost": 12.0,
	"face_tolerance": 0.15,
	"gain_every_days": 30,
	"wronged_days": 60,
	"warm_base": 0.3,
	"band_warm": 0.5,
	"band_cold": 0.25,
	"warm_grudge": 0.8,
	"cold_base": 0.45,
	"cold_grudge": 0.3,
	"hostile_grudge": 0.6,
	"hostile_power": 0.3,
	"avoid_hurt": 0.5,
	"avoid_intimacy": 0.6,
	"face_cost_liking": 0.5,
	"kin_warm": 0.5,
	"kin_intimacy": 1.0,
}


## Settings with defaults filled in.
static func settings_of(reg: ActRegistry) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate()
	for k in reg.settings:
		out[k] = reg.settings[k]
	return out


## Relationship band for lines and faces: "warm", "neutral" or "cold".
static func band(liking: float, s: Dictionary) -> String:
	if liking >= float(s["band_warm"]):
		return "warm"
	if liking < float(s["band_cold"]):
		return "cold"
	return "neutral"


## Drives (0..1+) of a responder in [param state] facing [param act]:
## state = {"liking": 0..1, "grudge": 0/1, "hurt": 0/1, "bold": 0..1, "kin": 0/1}.
## Family lean warm and do not shy from closeness.
static func drives(act: Dictionary, state: Dictionary, s: Dictionary) -> Dictionary:
	var l: float = clampf(float(state.get("liking", 0.3)), 0.0, 1.0)
	var g: float = float(state.get("grudge", 0.0))
	var kin: float = float(state.get("kin", 0.0))
	var ft: float = float(act.get("face_threat", 0.0))
	var hostile: float = ft * (1.0 - l) + float(s["hostile_grudge"]) * g + float(s["hostile_power"]) * float(act.get("power", 0.0)) * (1.0 - l)
	return {
		"warm": (float(s["warm_base"]) + l + float(s["kin_warm"]) * kin) * (1.0 - float(s["warm_grudge"]) * g),
		"cold": float(s["cold_base"]) * (1.0 - l) + float(s["cold_grudge"]) * g,
		"hostile": hostile,
		"avoid": float(s["avoid_hurt"]) * float(state.get("hurt", 0.0)) + float(s["avoid_intimacy"]) * float(act.get("intimacy", 0.0)) * (1.0 - l) * (1.0 - float(s["kin_intimacy"]) * kin),
		"dominance": hostile * float(state.get("bold", 0.5)),
	}


## The response to [param act_id]: {"id", "p": {response: probability}, "drives"}.
## [param exclude] removes responses (a request whose outcome the game already decided).
## "id" is "" when the act is unregistered or nothing is left to pick.
## [param judged] (DictionJudge.judge) replaces the act's face threat with the one the
## listener read from how it was said.
static func choose(reg: ActRegistry, act_id: String, state: Dictionary, rng: KeyedRng, exclude: Array = [], judged: Dictionary = {}) -> Dictionary:
	var act: Dictionary = reg.def(act_id)
	if act.is_empty():
		return {"id": "", "p": {}, "drives": {}}
	if judged.has("face_threat"):
		act = act.duplicate()
		act["face_threat"] = float(judged["face_threat"])
	var s: Dictionary = settings_of(reg)
	var dr: Dictionary = drives(act, state, s)
	var ids: Array[String] = []
	var utils: Array[float] = []
	for r in act.get("responses", []):
		if r in exclude or not reg.has(str(r)):
			continue
		var stance: Dictionary = reg.def(str(r)).get("stance", {})
		var u: float = 0.0
		for k in stance:
			u += float(stance[k]) * float(dr.get(k, 0.0))
		ids.append(str(r))
		utils.append(u)
	if ids.is_empty():
		return {"id": "", "p": {}, "drives": dr}
	var t: float = maxf(float(s["temperature"]), 0.01)
	var top: float = utils.max()
	var weights: Array = []
	var total: float = 0.0
	for u in utils:
		var w: float = exp((u - top) / t)
		weights.append(w)
		total += w
	var p: Dictionary = {}
	for i in ids.size():
		p[ids[i]] = weights[i] / total
	var pick: int = rng.pick_weighted(weights)
	return {"id": ids[pick], "p": p, "drives": dr}


## Affection change for the player after [param act_id] is answered with [param response]:
## the act's warmth taken up by the reply (skipped when [param gain_allowed] is false, so
## the same kindness counts once per "gain_every_days"), minus the face it threatened
## beyond what everyday talk carries ("face_tolerance").
## [param judged] (DictionJudge.judge) sets the face threat and scales the gain by the tone.
static func affection_delta(reg: ActRegistry, act_id: String, response: String, liking: float, gain_allowed: bool, judged: Dictionary = {}) -> int:
	var s: Dictionary = settings_of(reg)
	var act: Dictionary = reg.def(act_id).duplicate()
	if judged.has("face_threat"):
		act["face_threat"] = float(judged["face_threat"])
	var gain: float = float(act.get("affection", 0.0)) * float(reg.def(response).get("uptake", 1.0)) * float(judged.get("gain", 1.0))
	if gain > 0.0 and not gain_allowed:
		gain = 0.0
	var cost: float = maxf(float(act.get("face_threat", 0.0)) - float(s["face_tolerance"]), 0.0) * float(s["face_cost"]) * (1.0 - float(s["face_cost_liking"]) * clampf(liking, 0.0, 1.0))
	return int(round(gain - cost))
