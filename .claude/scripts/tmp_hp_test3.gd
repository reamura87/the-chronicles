extends SceneTree
func _initialize() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var p := CharacterBody2D.new()
	p.set_script(load("res://scenes/player/Chief.gd"))
	world.add_child(p)
	p.global_position = Vector2(0, 0)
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
	npc.call("_pick_crawl_target")
	await process_frame
	var d0: float = npc.global_position.distance_to(p.global_position)
	var hp0: int = npc.hp
	for i in range(120):
		await physics_frame
	if is_instance_valid(npc):
		print("crawl %0.1f -> %0.1f hp %d -> %d" % [d0, npc.global_position.distance_to(p.global_position), hp0, npc.hp])
	else:
		print("npc freed during crawl")
	# plain bleed-out from -95
	var n2 := CharacterBody2D.new()
	n2.set_script(load("res://scenes/world/VillagerNPC.gd"))
	world.add_child(n2)
	n2.global_position = Vector2(60, 0)
	n2.set("hp", -95)
	n2.set("is_wounded", true)
	await physics_frame
	var t := 0.0
	while is_instance_valid(n2) and t < 30.0:
		await physics_frame
		t += 1.0 / 60.0
	print("bleed to death in %0.1fs (freed=%s)" % [t, not is_instance_valid(n2)])
	quit(0)
