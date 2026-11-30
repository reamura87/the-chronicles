extends Node

@export_enum("otomatis", "penebang", "penambang", "pengumpul") var job_role: String = "penebang"
@export var move_speed: float = 48.0
@export var search_radius: float = 450.0
@export var work_range: float = 24.0
@export var base_work_interval: float = 1.35
@export var base_work_damage: int = 3

var _owner_body: Node2D
var _target: Node2D
var _work_timer: float = 0.0

func _ready() -> void:
	_owner_body = get_parent() as Node2D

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

	var sys := _get_tech_system()
	# Jika tugas adalah menebang pohon besar/batu, warga butuh tech 'pembagian_kerja'
	if sys != null and not sys.is_tech_unlocked("pembagian_kerja"):
		return

	if not is_instance_valid(_target) or _target.get("is_depleted") == true:
		_target = _find_nearest_resource()
		return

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

func _perform_work() -> void:
	if not is_instance_valid(_target):
		return
	# Animasi ayunan kecil pada warga
	var tw := _owner_body.create_tween()
	tw.tween_property(_owner_body, "position:y", _owner_body.position.y - 3.0, 0.08)
	tw.tween_property(_owner_body, "position:y", _owner_body.position.y, 0.10)

	if _target.has_method("harvest_by_villager"):
		_target.harvest_by_villager(base_work_damage)
	elif _target.has_method("harvest"):
		_target.harvest(base_work_damage)

func _find_nearest_resource() -> Node2D:
	var group_name := "res_kayu"
	if job_role == "penambang":
		group_name = "res_batu"
	elif job_role == "pengumpul":
		group_name = "res_makanan"
	elif job_role == "otomatis":
		group_name = "res_kayu" if randf() < 0.7 else "res_batu"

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

func _get_tech_system() -> Node:
	if has_node("/root/SurvivalTechSystem"):
		return get_node("/root/SurvivalTechSystem")
	return get_tree().get_first_node_in_group("survival_tech_system")
