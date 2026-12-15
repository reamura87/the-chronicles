extends SceneTree
func _initialize() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var p := CharacterBody2D.new()
	p.set_script(load("res://scenes/player/Chief.gd"))
	world.add_child(p)
	await process_frame
	await process_frame
	root.get_node("GameManager").is_in_world = true
	var npc := CharacterBody2D.new()
	npc.set_script(load("res://scenes/world/VillagerNPC.gd"))
	world.add_child(npc)
	npc.global_position = Vector2(200, 0)
	npc.set("_down_move", true)
	npc.set("hp", -5)
	npc.set("is_wounded", true)
	npc.set("wound_time_left", 45.0)
	npc.call("_pick_crawl_target")
	await process_frame
	var d0: float = npc.global_position.distance_to(p.global_position)
	var hp0: int = npc.hp
	for i in range(180):
		await physics_frame
	print("crawl %0.1f -> %0.1f, hp %d -> %d, crippled=%s, alive=%s" % [d0, npc.global_position.distance_to(p.global_position), hp0, npc.hp, npc.call("is_crippled"), is_instance_valid(npc)])
	# heal from negative
	root.get_node("GameManager").resources["makanan"] = 20
	var before: int = npc.hp
	npc.call("heal_by_player")
	print("heal -%d -> hp=%d down=%s crippled=%s" % [abs(before), npc.hp, npc.is_wounded, npc.call("is_crippled")])
	quit(0)
