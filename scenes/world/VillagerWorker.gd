extends Node
## Work behaviour added as a child of a villager: finds a resource node (tree, rock, food), walks to it and harvests it on a timer.
##
## Runs as: child Node of a VillagerNPC. Created in code by VillageDiplomacyManager.gd (_spawn_village_citizen, for villagers
##   of villages the player does not lead); no scene file attaches it.
## Uses: VillageDiplomacyManager (village_wants, village_gain, village_center, gather_reach), SurvivalTechSystem (tech unlocks
##   that gate and speed up work), the villager parent (is_wounded, is_fighting, is_on_strike, is_healing, _work_vel).
## Used by: VillageDiplomacyManager.gd (creates and configures it).
## Add here: how a villager picks, reaches and harvests a work target; work speed rules.
## Not here: the villager's own movement, mood and needs (VillagerNPC.gd); what a village stocks (VillageDiplomacyManager.gd).

## Which resource group the worker looks for: "penebang" (wood, group res_kayu), "penambang" (stone, res_batu), "pengumpul" (food, res_makanan), "otomatis" (wood or stone at random).
@export_enum("otomatis", "penebang", "penambang", "pengumpul") var job_role: String = "penebang"
## Walking speed in px/s (only used by the player-village branch; world villages walk via the parent's _work_vel).
@export var move_speed: float = 48.0
## How far (px) from the villager a resource is searched for (player-village branch).
@export var search_radius: float = 450.0
## Distance (px) from the target at which the worker stops and works.
@export var work_range: float = 24.0
## Seconds between two harvest swings (before tech speed-ups).
@export var base_work_interval: float = 1.35
## Damage per swing dealt to the resource node (harvest amount).
@export var base_work_damage: int = 3

## Set by VillageDiplomacyManager for a villager of a world village: it works the
## land round its own village, for its village's stores, and only while that village needs
## more (VillageDiplomacyManager.village_wants). Empty = a worker of the player's village.
var village_id: String = ""

## The villager this node belongs to (its parent); moved and animated by the worker.
var _owner_body: Node2D
## Resource node currently being walked to / harvested; null or depleted triggers a new search.
var _target: Node2D
## Seconds left until the next harvest swing.
var _work_timer: float = 0.0
## Seconds left until a world-village worker re-picks its target (re-picks every 6 s).
var _rethink: float = 0.0

## Caches the parent villager.
func _ready() -> void:
	_owner_body = get_parent() as Node2D

## Every physics frame: skip work when the villager cannot work, else move to and harvest the target.
func _physics_process(delta: float) -> void:
	if not is_instance_valid(_owner_body):
		return

	# Story-010: a wounded villager does not work, and a fighting one stops working.
	if _owner_body.get("is_wounded") == true:
		return
	if _owner_body.has_method("is_fighting") and _owner_body.call("is_fighting") == true:
		return
	# Story-011: a villager on strike (low morale) or tending a wounded villager does not work.
	if _owner_body.has_method("is_on_strike") and _owner_body.call("is_on_strike") == true:
		return
	if _owner_body.has_method("is_healing") and _owner_body.call("is_healing") == true:
		return

	# World villages use their own village-based routine.
	if village_id != "":
		_work_for_village(delta)
		return

	var sys := _get_tech_system()
	# Player-village workers need the tech "pembagian_kerja" (division of labour) -> SurvivalTechSystem.
	if sys != null and not sys.is_tech_unlocked("pembagian_kerja"):
		return

	if not is_instance_valid(_target) or _target.get("is_depleted") == true:
		_target = _find_nearest_resource()
		return

	# Walk toward the target until within work_range.
	var to_target: Vector2 = _target.global_position - _owner_body.global_position
	var dist: float = to_target.length()

	if dist > work_range:
		var dir: Vector2 = to_target.normalized()
		if _owner_body is CharacterBody2D:
			var cb := _owner_body as CharacterBody2D
			cb.velocity = dir * move_speed
			cb.move_and_slide()
		else:
			_owner_body.global_position += dir * move_speed * delta
	# In range: stop and swing on the timer; techs shorten the interval -> SurvivalTechSystem.
	else:
		if _owner_body is CharacterBody2D:
			(_owner_body as CharacterBody2D).velocity = Vector2.ZERO
		_work_timer -= delta
		if _work_timer <= 0.0:
			var speed_mult: float = 1.0
			if sys != null:
				if sys.is_tech_unlocked("asah_batu"):
					speed_mult *= 1.3
				if sys.is_tech_unlocked("ahli_tebang"):
					speed_mult *= 2.0
			_work_timer = base_work_interval / speed_mult
			_perform_work()

## Performs one swing: a small hop animation on the villager and a harvest call on the target.
func _perform_work() -> void:
	if not is_instance_valid(_target):
		return
	# Small hop animation on the villager.
	# Small hop animation on the villager.
	var tw := _owner_body.create_tween()
	tw.tween_property(_owner_body, "position:y", _owner_body.position.y - 3.0, 0.08)
	tw.tween_property(_owner_body, "position:y", _owner_body.position.y, 0.10)

	# Resource nodes expose harvest_by_villager or harvest (scenes/world resource scripts).
	if _target.has_method("harvest_by_villager"):
		_target.harvest_by_villager(base_work_damage)
	elif _target.has_method("harvest"):
		_target.harvest(base_work_damage)

## Finds the nearest non-depleted resource of the group for [member job_role] within [member search_radius]. Returns null when none.
func _find_nearest_resource() -> Node2D:
	var group_name := "res_kayu"
	if job_role == "penambang":
		group_name = "res_batu"
	elif job_role == "pengumpul":
		group_name = "res_makanan"
	elif job_role == "otomatis":
		group_name = "res_kayu" if randf() < 0.7 else "res_batu"

	# Scan the group and keep the closest node.
	var candidates := get_tree().get_nodes_in_group(group_name)
	var best: Node2D = null
	var best_dist: float = search_radius
	for node in candidates:
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		if node.get("is_depleted") == true:
			continue
		var d: float = _owner_body.global_position.distance_to(node.global_position)
		if d < best_dist:
			best_dist = d
			best = node
	return best

## A world village's worker: pick what the village lacks most near home, walk there (the
## villager's own movement carries it: owner._work_vel), and work it for the village.
func _work_for_village(delta: float) -> void:
	# Stand still while the player is close (they may want to talk).
	var body := _owner_body
	if body.get("_is_player_near") == true:
		body.set("_work_vel", Vector2.ZERO)
		return
	_rethink -= delta
	if not is_instance_valid(_target) or _target.get("is_depleted") == true or _rethink <= 0.0:
		# Every 6 s (or when the target is gone) ask the village what it lacks most.
		_rethink = 6.0
		var want: String = VillageDiplomacyManager.village_wants(village_id)
		_target = _nearest_for_village(want) if want != "" else null
		if _target == null:
			body.set("_work_vel", Vector2.ZERO)
			return
	# Walk: the villager's own movement code reads _work_vel (VillagerNPC.gd).
	var to_target: Vector2 = _target.global_position - body.global_position
	if to_target.length() > work_range:
		body.set("_work_vel", to_target.normalized() * move_speed)
		return
	body.set("_work_vel", Vector2.ZERO)
	_work_timer -= delta
	if _work_timer > 0.0:
		return
	# Swing: face the target, play the action pose for 0.35 s, then harvest.
	_work_timer = base_work_interval
	if body.has_method("_face_towards"):
		body.call("_face_towards", _target.global_position)
	body.set("sedang_aksi", true)
	get_tree().create_timer(0.35).timeout.connect(func() -> void:
		if is_instance_valid(body):
			body.set("sedang_aksi", false))
	# The harvest callback credits the village stock -> VillageDiplomacyManager.village_gain.
	if _target.has_method("harvest_for"):
		var vid: String = village_id
		_target.harvest_for(base_work_damage, func(res: String, n: int) -> void:
			VillageDiplomacyManager.village_gain(vid, res, n))


## Nearest non-depleted resource node of group "res_" + [param want] (e.g. "res_kayu") that lies within the village's gather reach of its center. Null when none.
func _nearest_for_village(want: String) -> Node2D:
	# Village center and how far from it workers may roam come from VillageDiplomacyManager.gd.
	var home: Vector2 = VillageDiplomacyManager.village_center(village_id)
	var reach: float = VillageDiplomacyManager.gather_reach()
	var best: Node2D = null
	var best_d: float = INF
	for node in get_tree().get_nodes_in_group("res_" + want):
		if not is_instance_valid(node) or not (node is Node2D) or node.get("is_depleted") == true:
			continue
		var p: Vector2 = (node as Node2D).global_position
		if p.distance_to(home) > reach:
			continue
		var d: float = _owner_body.global_position.distance_to(p)
		if d < best_d:
			best_d = d
			best = node
	return best


## The tech system autoload if registered, else the node in group survival_tech_system. May be null.
func _get_tech_system() -> Node:
	if has_node("/root/SurvivalTechSystem"):
		return get_node("/root/SurvivalTechSystem")
	return get_tree().get_first_node_in_group("survival_tech_system")
