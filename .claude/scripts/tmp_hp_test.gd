extends SceneTree
var npc: CharacterBody2D
var player: CharacterBody2D

func _initialize() -> void:
	var world := Node2D.new()
	root.add_child(world)
	player = CharacterBody2D.new()
	player.set_script(load("res://scenes/player/Chief.gd"))
	world.add_child(player)
	player.global_position = Vector2(0, 0)
	await process_frame
	await process_frame
	npc = CharacterBody2D.new()
	npc.set_script(load("res://scenes/world/VillagerNPC.gd"))
	world.add_child(npc)
	npc.global_position = Vector2(26, 0)
	npc.set("home_anchor_pos", Vector2(400, 0))
	await process_frame
	await process_frame
	root.get_node("GameManager").is_in_world = true
	var gen: Node = root.get_node("NPCPortraitGenerator")
	print("start hp=%d stage=%d bar_max=%d" % [npc.hp, gen.wound_stage(npc), npc.MAX_HP])
	# 100 -> 0 in hits, then into negatives
	for i in range(5):
		npc.take_damage(25, player.global_position)
		await physics_frame
		print("hp=%d down=%s crippled=%s move=%s stage=%d" % [npc.hp, npc.is_wounded, npc.call("is_crippled"), npc.get("_down_move"), gen.wound_stage(npc)])
	print("status=%s" % npc.call("status_text"))
	quit(0)
