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
	var n := CharacterBody2D.new()
	n.set_script(load("res://scenes/world/VillagerNPC.gd"))
	world.add_child(n)
	await process_frame
	n.set("hp", -95)
	n.set("is_wounded", true)
	n.take_damage(10, p.global_position)
	print("hit at -95 -> dead=%s hp=%d" % [n.get("_is_dead"), n.hp])
	# portrait stages 4 and 5 render
	var gen: Node = root.get_node("NPCPortraitGenerator")
	var app: Dictionary = root.get_node("GameManager").random_look(root.get_node("Rulesets").pick_race(0), "laki")
	for stage in [4, 5]:
		var tex: ImageTexture = gen.get_npc_portrait_wounded(n, "kesakitan", stage)
		print("stage %d tex=%s size=%s" % [stage, tex != null, tex.get_size() if tex else "-"])
	quit(0)
