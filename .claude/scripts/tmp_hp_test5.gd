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
	var moves := 0
	for i in range(200):
		var n := CharacterBody2D.new()
		n.set_script(load("res://scenes/world/VillagerNPC.gd"))
		world.add_child(n)
		n.global_position = Vector2(80 + i, 0)
		n.set("hp", 0)
		n.call("_go_down", Vector2.LEFT)
		if n.get("_down_move"):
			moves += 1
		n.queue_free()
	print("crawl choices %d/200 (%.0f%%)" % [moves, float(moves) / 2.0])
	# cripple threshold
	var c := CharacterBody2D.new()
	c.set_script(load("res://scenes/world/VillagerNPC.gd"))
	world.add_child(c)
	await process_frame
	c.set("hp", 0)
	c.set("is_wounded", true)
	c.set("hp", -30)
	c.call("_maybe_cripple")
	print("at -30 crippled=%s alive=%s" % [c.call("is_crippled"), not c.get("_is_dead")])
	c.set("hp", -100)
	c.take_damage(0, Vector2.ZERO)
	print("hp -100 -> dead? %s hp=%d" % [c.get("_is_dead"), c.hp])
	quit(0)
