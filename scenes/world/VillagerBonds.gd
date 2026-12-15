class_name VillagerBonds
extends RefCounted
## Bonds between villagers, morale, grief and the strike rule (story 011).
##
## Every pair of villagers of the same village has a bond (0..100). It starts from a simple
## rule (same village, plus a little for a shared trait, plus a stable per-pair spread) and
## grows while the two stay close. Only grown bonds are stored, keyed by the two npc_ids
## (never object references), and each villager keeps at most MAX_STORED_BONDS of them.
## Growth runs once per game day (TimeManager.day_passed), not every frame.
##
## Morale (0..100) lives on each villager. A death drops the morale of everyone whose bond to
## the dead villager is at least GRIEF_BOND_THRESHOLD, by the bond times MORALE_DROP_PER_BOND.
## Below GRIEF_MORALE a villager grieves ("Grieving"); below STRIKE_MORALE it stops working
## ("On strike") until morale recovers, MORALE_RECOVERY_PER_DAY each game day.
##
## Runs as: RefCounted object owned by GameManager (one instance holding the saved bond table).
## Uses: reads villager properties by name (npc_id, trait_name, is_recruited, home_anchor_pos).
## Used by: GameManager.gd (owns it, saves it, calls daily_growth/forget), VillagerNPC.gd (morale, grief, strike).
## Add here: bond, morale, grief and strike rules and their tuning constants.
## Not here: how a villager reacts to the player (PlayerAffection.gd), mood and face (npc_affect.gd, VillagerNPC.gd).

## Morale a villager has when nothing troubles them, and the most it recovers to.
const BASE_MORALE: float = 70.0
## Morale recovered each game day (1 day = TimeManager.SECONDS_PER_DAY real seconds).
const MORALE_RECOVERY_PER_DAY: float = 1.0
## Below this morale a villager is shown as grieving.
const GRIEF_MORALE: float = 50.0
## Below this morale a villager stops working (strike).
const STRIKE_MORALE: float = 25.0
## A bond at least this strong makes a villager grieve a death.
const GRIEF_BOND_THRESHOLD: int = 40
## Morale lost per point of bond when a bonded villager dies.
const MORALE_DROP_PER_BOND: float = 1.0
## Starting bond for two villagers of the same village (0..100).
const BOND_START: int = 20
## Extra starting bond per pair, 0..this, picked by a stable hash of the pair.
const BOND_START_SPREAD: int = 20
## Starting bonus when the two villagers share a trait_name.
const BOND_SAME_TRAIT: int = 10
## Two villagers belong to the same village when their home anchors are this close (px).
const SAME_VILLAGE_DIST: float = 700.0
## Villagers closer than this at the daily check grow their bond by BOND_GROWTH_PER_DAY.
const BOND_GROW_RADIUS: float = 140.0
## Bond points gained per game day by a close pair.
const BOND_GROWTH_PER_DAY: int = 1
## Grown bonds kept per villager (the weakest are dropped beyond this).
const MAX_STORED_BONDS: int = 12
## How many game days the others keep talking about a death.
const DEATH_TALK_DAYS: int = 30

## Grown bonds only: "idA|idB" (ids sorted, see [method pair_key]) -> 0..100. Written by [method daily_growth], pruned by [method _trim] and [method forget].
var bonds: Dictionary = {}


## Order-independent key for the pair [param a], [param b] (npc_ids): the two ids sorted and joined by "|".
static func pair_key(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)


## True when the two villagers live in the same village.
static func same_village(a: Node, b: Node) -> bool:
	# Recruited villagers all count as one village; otherwise compare home anchors.
	if a.get("is_recruited") == true and b.get("is_recruited") == true:
		return true
	var ha: Variant = a.get("home_anchor_pos")
	var hb: Variant = b.get("home_anchor_pos")
	if not (ha is Vector2 and hb is Vector2):
		return false
	return (ha as Vector2).distance_to(hb as Vector2) <= SAME_VILLAGE_DIST


## The starting bond of a pair: the simple rule every pair gets without player input.
static func start_bond(a: Node, b: Node) -> int:
	# Per-pair spread is a stable hash of the pair key, so it never changes between sessions.
	if not same_village(a, b):
		return 0
	var spread: int = absi(hash(pair_key(str(a.get("npc_id")), str(b.get("npc_id"))))) % (BOND_START_SPREAD + 1)
	var bonus: int = BOND_SAME_TRAIT if str(a.get("trait_name")) == str(b.get("trait_name")) else 0
	return clampi(BOND_START + spread + bonus, 0, 100)


## Bond between two villagers: the grown value if stored, else the starting rule.
func get_bond(a: Node, b: Node) -> int:
	var key: String = pair_key(str(a.get("npc_id")), str(b.get("npc_id")))
	if bonds.has(key):
		return int(bonds[key])
	return start_bond(a, b)


## Bond to a villager that is no longer in play (by id), using the stored value or the rule
## with the dead villager's saved facts.
func get_bond_to_dead(a: Node, dead: Dictionary) -> int:
	# Stored (grown) bond wins; otherwise rebuild the starting rule from the saved facts.
	var key: String = pair_key(str(a.get("npc_id")), str(dead.get("npc_id", "")))
	if bonds.has(key):
		return int(bonds[key])
	var same: bool = (a.get("is_recruited") == true and bool(dead.get("is_recruited", false)))
	var ha: Variant = a.get("home_anchor_pos")
	var hd: Variant = dead.get("home_anchor_pos", null)
	if not same and ha is Vector2 and hd is Vector2:
		same = (ha as Vector2).distance_to(hd as Vector2) <= SAME_VILLAGE_DIST
	if not same:
		return 0
	var spread: int = absi(hash(key)) % (BOND_START_SPREAD + 1)
	var bonus: int = BOND_SAME_TRAIT if str(a.get("trait_name")) == str(dead.get("trait_name", "")) else 0
	return clampi(BOND_START + spread + bonus, 0, 100)


## Daily growth: villagers of the same village standing close grow their bond. Called once
## per game day; villagers are few, so one pass over the pairs per day is cheap.
func daily_growth(villagers: Array) -> void:
	for i in range(villagers.size()):
		# Only villagers of one village standing within BOND_GROW_RADIUS grow; the bond is capped at 100.
		var a: Node2D = villagers[i]
		for j in range(i + 1, villagers.size()):
			var b: Node2D = villagers[j]
			if a.global_position.distance_to(b.global_position) > BOND_GROW_RADIUS or not same_village(a, b):
				continue
			var key: String = pair_key(str(a.get("npc_id")), str(b.get("npc_id")))
			bonds[key] = mini(get_bond(a, b) + BOND_GROWTH_PER_DAY, 100)
	_trim()


## Keep at most MAX_STORED_BONDS grown bonds per villager, dropping the weakest.
func _trim() -> void:
	# Group the stored keys by villager id, then keep each villager's strongest MAX_STORED_BONDS.
	var per: Dictionary = {}
	for key in bonds.keys():
		for id in str(key).split("|"):
			if not per.has(id):
				per[id] = []
			(per[id] as Array).append(key)
	for id in per.keys():
		var keys: Array = per[id]
		if keys.size() <= MAX_STORED_BONDS:
			continue
		keys.sort_custom(func(x, y) -> bool: return int(bonds.get(x, 0)) > int(bonds.get(y, 0)))
		for k in keys.slice(MAX_STORED_BONDS):
			bonds.erase(k)


## Drop every stored bond that names [param npc_id] (the villager has died).
func forget(npc_id: String) -> void:
	for key in bonds.keys():
		if str(key).split("|").has(npc_id):
			bonds.erase(key)
