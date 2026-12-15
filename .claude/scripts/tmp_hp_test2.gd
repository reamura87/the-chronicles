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
	# a far villager that must crawl toward the player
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
	for i in range(120):
		await physics_frame
	var d1: float = npc.global_position.distance_to(p.global_position)
	print("crawl distance %0.1f -> %0.1f hp=%d" % [d0, d1, npc.hp])
	# bleed out to death
	var t := 0.0
	while npc.get("_is_dead") != true and t < 200.0:
		await physics_frame
		t += 1.0 / 60.0
	print("dead=%s hp=%d after %0.1fs" % [npc.get("_is_dead"), npc.hp, t])
	quit(0)
