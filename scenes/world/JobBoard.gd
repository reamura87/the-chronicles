class_name JobBoard
extends RefCounted
## The player's job (design/social-ladder.md §2): one job at a time, taken from a village's
## chief. Each month the player hands in the job's quota to that village and is paid at
## the month's end; missing it too often gets them dismissed. Months worked in a job make
## the player skilled at it, which raises what they gather of that kind for good.
## Jobs and their numbers are ruleset data (jobs.json). Pure state: GameManager applies
## pay and relation, the dialogue and HUD read it.
##
## Runs as: RefCounted object owned by GameManager (one instance per game; saved with to_dict/from_dict).
## Uses: Rulesets.gd (job definitions and job settings from jobs.json).
## Used by: GameManager.gd (owns it, applies pay/relation), NPCDialogueUI.gd (chief offers the job), hud.gd (shows quota).
## Add here: job state and monthly quota/pay/dismissal/skill rules.
## Not here: job definitions and numbers (data in jobs.json via Rulesets.gd), paying the player (GameManager.gd).

## Id of the held job ("" = none); the key into Rulesets.job().
var job_id: String = ""
## Id of the village whose chief gave the job.
var village_id: String = ""
## Display name of that village.
var village_name: String = ""
## Resource -> amount handed in so far this month.
var delivered: Dictionary = {}
## Recipe id -> number crafted toward this month's craft quota.
var crafted: Dictionary = {}
## Months in a row the quota was missed; reaching misses_to_dismiss gets the player dismissed.
var missed: int = 0
## True until the first month's end: a job taken mid-month is not judged on it.
var first_month: bool = false
## Months worked per job id; kept after quitting.
var months: Dictionary = {}


## The job definition the player holds; empty when none.
func current() -> Dictionary:
	return Rulesets.job(job_id) if job_id != "" else {}


## Jobs a village in [param era] offers.
static func offers(era: int) -> Array[Dictionary]:
	# Every job whose minimum era is not above the village's era.
	var out: Array[Dictionary] = []
	for j in Rulesets.jobs():
		if int(j["era_min"]) <= era:
			out.append(j)
	return out


## Takes job [param id] for village [param v_id] named [param v_name].
func take(id: String, v_id: String, v_name: String) -> void:
	job_id = id
	village_id = v_id
	village_name = v_name
	delivered = {}
	crafted = {}
	missed = 0
	first_month = true


## Leaves the job; returns the id that was held.
func quit() -> String:
	var old: String = job_id
	job_id = ""
	village_id = ""
	village_name = ""
	delivered = {}
	crafted = {}
	missed = 0
	first_month = false
	return old


## What is still owed this month, per resource.
func remaining() -> Dictionary:
	var out: Dictionary = {}
	# For each quota resource, what is still short this month.
	var quota: Dictionary = current().get("quota", {})
	for r in quota:
		var left: int = int(quota[r]) - int(delivered.get(r, 0))
		if left > 0:
			out[r] = left
	return out


## What is still owed this month as crafted items (recipe id -> count).
func remaining_crafts() -> Dictionary:
	var out: Dictionary = {}
	var quota: Dictionary = current().get("craft_quota", {})
	for recipe_id in quota:
		var left: int = int(quota[recipe_id]) - int(crafted.get(recipe_id, 0))
		if left > 0:
			out[recipe_id] = left
	return out


## Records one successfully crafted [param recipe_id] when it is part of the active job.
func record_craft(recipe_id: String) -> bool:
	var left: Dictionary = remaining_crafts()
	if not left.has(recipe_id):
		return false
	crafted[recipe_id] = int(crafted.get(recipe_id, 0)) + 1
	return true


## Durability multiplier earned from completed months in jobs that train this recipe category.
## Skill is retained after leaving a job, matching the gathering-skill behaviour.
func craft_durability_mult(recipe: Dictionary) -> float:
	var category: String = str(recipe.get("category", ""))
	var best_bonus: float = 0.0
	for j in Rulesets.jobs():
		var sk: Dictionary = j.get("skill", {})
		var categories: Array = sk.get("craft_categories", [])
		if categories.has(category):
			var earned: float = float(skill_level(str(j["id"]))) * float(sk.get("durability_bonus_per_level", 0.0))
			best_bonus = maxf(best_bonus, earned)
	return 1.0 + best_bonus


## Hands in what is owed from [param have] (resource -> amount owned); returns what was
## taken, for the caller to spend.
func deliver(have: Dictionary) -> Dictionary:
	var taken: Dictionary = {}
	# Take only what is owed and what the caller has.
	var left: Dictionary = remaining()
	for r in left:
		var n: int = mini(int(left[r]), int(have.get(r, 0)))
		if n > 0:
			taken[r] = n
			delivered[r] = int(delivered.get(r, 0)) + n
	return taken


## Closes the month. Returns {"outcome": "paid" | "missed" | "dismissed" | "new" | "none",
## "pay": {resource: n}, "relation": delta, "job": name, "village": name}.
func month_end() -> Dictionary:
	# Quota complete: paid and skill month earned. First month after taking the job: no judgement. Otherwise a miss, maybe dismissal.
	var j: Dictionary = current()
	if j.is_empty():
		return {"outcome": "none"}
	var s: Dictionary = Rulesets.job_settings()
	var out: Dictionary = {"pay": {}, "relation": 0, "job": str(j["name"]), "village": village_name}
	if remaining().is_empty() and remaining_crafts().is_empty():
		out["outcome"] = "paid"
		out["pay"] = (j["pay"] as Dictionary).duplicate()
		out["relation"] = int(s.get("relation_paid", 0))
		months[job_id] = int(months.get(job_id, 0)) + 1
		missed = 0
	elif first_month:
		out["outcome"] = "new"
	else:
		missed += 1
		out["outcome"] = "missed"
		if missed >= int(s.get("misses_to_dismiss", 2)):
			out["outcome"] = "dismissed"
			out["relation"] = int(s.get("relation_dismissed", 0))
			quit()
	first_month = false
	delivered = {}
	crafted = {}
	return out


## Skill level (0..) in job [param id] from the months worked in it.
func skill_level(id: String) -> int:
	var s: Dictionary = Rulesets.job_settings()
	var names: Array = s.get("skill_levels", [""])
	var per: int = maxi(1, int(s.get("skill_months_per_level", 3)))
	return mini(int(months.get(id, 0)) / per, names.size() - 1)


## "Skilled Woodcutter" for job [param id] at the player's level (the level name goes
## before the job name); the bare name at level 0.
func title(id: String) -> String:
	var j: Dictionary = Rulesets.job(id)
	if j.is_empty():
		return ""
	var lv: int = skill_level(id)
	var names: Array = Rulesets.job_settings().get("skill_levels", [""])
	return (str(names[lv]) + " " if lv > 0 and str(names[lv]) != "" else "") + str(j["name"])


## How much more of [param resource] the player gathers by [param source] ("gather" or
## "hunt"): 1.0 plus the best skill among jobs that work it.
func yield_mult(resource: String, source: String) -> float:
	var best: int = 0
	for j in Rulesets.jobs():
		var sk: Dictionary = j.get("skill", {})
		if str(sk.get("resource", "")) == resource and str(sk.get("source", "")) == source:
			best = maxi(best, skill_level(str(j["id"])))
	return 1.0 + float(best) * float(Rulesets.job_settings().get("skill_bonus_per_level", 0.0))


## Plain-dictionary form for the save file (counterpart of [method from_dict]).
func to_dict() -> Dictionary:
	return {"job": job_id, "village": village_id, "village_name": village_name,
		"delivered": delivered.duplicate(), "crafted": crafted.duplicate(),
		"missed": missed, "first_month": first_month, "months": months.duplicate()}


## Rebuilds a board from a save dictionary [param d]; an unknown job id (removed from jobs.json) is dropped.
static func from_dict(d: Dictionary) -> JobBoard:
	var b := JobBoard.new()
	b.job_id = str(d.get("job", ""))
	if b.job_id != "" and Rulesets.job(b.job_id).is_empty():
		b.job_id = ""
	b.village_id = str(d.get("village", ""))
	b.village_name = str(d.get("village_name", ""))
	for r in (d.get("delivered", {}) as Dictionary):
		b.delivered[str(r)] = int(d["delivered"][r])
	for recipe_id in (d.get("crafted", {}) as Dictionary):
		b.crafted[str(recipe_id)] = int(d["crafted"][recipe_id])
	b.missed = int(d.get("missed", 0))
	b.first_month = bool(d.get("first_month", false))
	for k in (d.get("months", {}) as Dictionary):
		b.months[str(k)] = int(d["months"][k])
	return b
