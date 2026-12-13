class_name PlayerAffection
extends RefCounted
## How much each person likes the player (0..100), and who wants revenge on them
## (design/social-ladder.md piece 3).
##
## A value starts from what already ties the person to the player: the player's parents and
## siblings start warm, a neighbour in the home village starts from a modest base (more when
## they are close to the player's family), and someone from another village starts from how
## that village stands with the player's. After that the world answers in kind: a blow costs
## the victim's and the onlookers' affection, a killing costs the dead one's kin and friends
## much more and leaves them a grudge, a healing earns it back.
##
## Values are kept by person (the character id when the person is in the world population,
## else the villager's npc_id), so they survive a village being unloaded and loaded again.
## Only values that moved away from the start are stored; the start is worked out again from
## the rule. All numbers come from rules.json "affection" ([method Rulesets.affection]).
##
## Runs as: RefCounted object owned by GameManager (var affection; saved with to_dict/from_dict).
## Uses: Rulesets.gd (affection settings from rules.json), WorldPopulation (kin of the player, family tree).
## Used by: GameManager.gd (owns it, updates it after blows, kills, healing), VillagerNPC.gd (reads the value),
##   NPCDialogueUI.gd and social_act.gd (social acts and what a person will agree to).
## Add here: affection start rule, grudge/revenge bookkeeping, per-act cooldown records.
## Not here: bonds between villagers (VillagerBonds.gd), the villager's mood (npc_affect.gd), social act definitions (social_act.gd).

## Settings when a ruleset gives none; rules.json "affection" overrides any of them.
## Keys: family_start, home_start/spread/collective, family_friend_bonus, foreign_base/from_village (start values);
## hit_*, kill_*, heal_* (changes after a deed); close_bond, witness_radius (who counts); refuse_below, revenge_below,
## revenge_sight (thresholds, 0..100 and px).
const DEFAULTS: Dictionary = {
	"family_start": 70.0, "home_start": 28.0, "home_spread": 14.0, "home_collective": 0.0, "family_friend_bonus": 8.0,
	"foreign_base": 8.0, "foreign_from_village": 0.4,
	"hit_victim": 15.0, "hit_witness": 6.0,
	"kill_witness": 25.0, "kill_per_bond": 0.8, "kill_village_relation": 20.0,
	"heal_patient": 15.0, "heal_close": 4.0,
	"close_bond": 40.0, "witness_radius": 320.0,
	"refuse_below": 8.0, "revenge_below": 12.0, "revenge_sight": 260.0,
}

## Person key -> affection 0..100, for values that moved.
var values: Dictionary = {}
## Person key -> {"for": name of the one the player killed, "penalty": affection lost while
## the person was not in the world (applied to the start when they appear), "day": game day}.
var grudges: Dictionary = {}
## Person key -> {social act id: game day the player last made it to them}. The same
## kindness counts toward affection only once in a while (social.json "gain_every_days";
## DIALOGUE_SYSTEM.md 8.5), and an insult stays a wrong to apologise for ("wronged_days").
var acts_days: Dictionary = {}


## Game day the player last made [param act] to [param key]; -1 when never.
func act_day(key: String, act: String) -> int:
	return int((acts_days.get(key, {}) as Dictionary).get(act, -1))


## Records that the player made [param act] to [param key] on game day [param day].
func mark_act(key: String, act: String, day: int) -> void:
	if not acts_days.has(key):
		acts_days[key] = {}
	acts_days[key][act] = day


## The key a villager node is kept under.
static func key_of(npc: Node) -> String:
	# Character id when the person is in the world population, else the villager npc_id.
	var info: Variant = npc.get("info")
	if info is Dictionary and str((info as Dictionary).get("character_id", "")) != "":
		return str(info["character_id"])
	return str(npc.get("npc_id"))


## The affection of [param npc]: the stored value, else its start from [param ctx]
## (see [method start_value]).
func value_for(npc: Node, ctx: Dictionary) -> int:
	# Stored value wins; otherwise compute the start and, if a grudge penalty is pending, apply it once.
	var k: String = key_of(npc)
	if values.has(k):
		return int(values[k])
	var v: int = start_value(npc, ctx)
	if grudges.has(k):
		v = clampi(v - int((grudges[k] as Dictionary).get("penalty", 0)), 0, 100)
		(grudges[k] as Dictionary)["penalty"] = 0
		values[k] = v
	return v


## Where [param npc] starts. [param ctx] holds: "cfg" (settings), "pop" (WorldPopulation or
## null), "home_village" (village_id of the player's home village, "" if none),
## "village_relation" (Callable village_id -> int, -100..100), "family_bond" (Callable
## npc -> int, the strongest bond to a family member standing in the world),
## "collectivism" (0..1, how much the era's villagers trust their own; Rulesets.collectivism).
func start_value(npc: Node, ctx: Dictionary) -> int:
	var cfg: Dictionary = ctx["cfg"]
	var k: String = key_of(npc)
	var pop: WorldPopulation = ctx.get("pop")
	# Kin of the player (parents, siblings, ...) start warm.
	if pop != null and pop.kin_to_player(k) != "":
		return clampi(int(cfg["family_start"]), 0, 100)
	# Home village = recruited villagers or those whose village_id meta equals the player's home village.
	var vid: String = str(npc.get_meta("village_id", "")) if npc.has_meta("village_id") else ""
	var home: bool = npc.get("is_recruited") == true or (vid != "" and vid == str(ctx.get("home_village", "")))
	if home:
		var spread: int = absi(hash(k)) % (int(cfg["home_spread"]) + 1)
		# fellow villagers trust more where the era is collective ("collectivism", 0..1)
		var v: int = int(cfg["home_start"]) + spread + int(round(float(cfg.get("home_collective", 0.0)) * float(ctx.get("collectivism", 0.0))))
		var fb: Callable = ctx.get("family_bond", Callable())
		if fb.is_valid() and int(fb.call(npc)) >= int(cfg["close_bond"]):
			v += int(cfg["family_friend_bonus"])
		return clampi(v, 0, 100)
	# Someone from another village: base plus a share of how that village stands with the player (village_relation callable supplied by GameManager).
	var rel: int = 0
	var vr: Callable = ctx.get("village_relation", Callable())
	if vid != "" and vr.is_valid():
		rel = int(vr.call(vid))
	return clampi(int(round(float(cfg["foreign_base"]) + float(rel) * float(cfg["foreign_from_village"]))), 0, 100)


## Stores [param value] for [param key].
func store(key: String, value: int) -> void:
	values[key] = clampi(value, 0, 100)


## True when [param npc] holds a grudge against the player.
func has_grudge(npc: Node) -> bool:
	return grudges.has(key_of(npc))


## Marks [param key] as wanting revenge for [param victim]; [param penalty] is affection to
## take off when they are not in the world now.
func add_grudge(key: String, victim: String, penalty: int, day: int) -> void:
	var g: Dictionary = grudges.get(key, {"for": victim, "penalty": 0, "day": day})
	g["for"] = victim
	g["penalty"] = int(g.get("penalty", 0)) + penalty
	g["day"] = day
	grudges[key] = g


## Whom the player killed that [param npc] wants revenge for; "" when none.
func grudge_for(npc: Node) -> String:
	return str((grudges.get(key_of(npc), {}) as Dictionary).get("for", ""))


## The close kin of character [param id] in [param pop]: parents, spouse, children and
## siblings (ids). Empty when the character is not in the population.
static func kin_of(pop: WorldPopulation, id: String) -> Array[String]:
	var out: Array[String] = []
	if pop == null:
		return out
	var c: Dictionary = pop.character(id)
	if c.is_empty():
		return out
	for f in ["father", "mother", "spouse"]:
		if c[f] != null:
			out.append(str(c[f]))
	for ch in c["children"]:
		out.append(str(ch))
	for parent_key in ["father", "mother"]:
		if c[parent_key] == null:
			continue
		var parent: Dictionary = pop.character(str(c[parent_key]))
		if parent.is_empty():
			continue
		for sib in parent["children"]:
			if str(sib) != id and not out.has(str(sib)):
				out.append(str(sib))
	return out


## Plain-dictionary form for the save file (counterpart of [method from_dict]).
func to_dict() -> Dictionary:
	return {"values": values.duplicate(), "grudges": grudges.duplicate(true), "acts_days": acts_days.duplicate(true)}


## Rebuilds from a save dictionary [param d], clamping values to 0..100; missing parts stay empty.
static func from_dict(d: Dictionary) -> PlayerAffection:
	var a := PlayerAffection.new()
	var v: Variant = d.get("values", {})
	if v is Dictionary:
		for k in v:
			a.values[str(k)] = clampi(int(v[k]), 0, 100)
	var ad: Variant = d.get("acts_days", {})
	if ad is Dictionary:
		for k in ad:
			if ad[k] is Dictionary:
				a.acts_days[str(k)] = {}
				for act in ad[k]:
					a.acts_days[str(k)][str(act)] = int(ad[k][act])
	var g: Variant = d.get("grudges", {})
	if g is Dictionary:
		for k in g:
			if g[k] is Dictionary:
				var gd: Dictionary = g[k]
				a.grudges[str(k)] = {"for": str(gd.get("for", "")), "penalty": int(gd.get("penalty", 0)),
					"day": int(gd.get("day", 0))}
	return a
