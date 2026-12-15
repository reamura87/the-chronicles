extends SceneTree
func _initialize() -> void:
	var gm: Node = root.get_node("GameManager")
	var rs: Node = root.get_node("Rulesets")
	var gen: Node = root.get_node("NPCPortraitGenerator")
	var app: Dictionary = gm.random_look(rs.pick_race(0), "laki")
	var fake := CharacterBody2D.new()
	fake.set("appearance", app)
	fake.set("gender", "laki")
	fake.set("hp", 0)
	for stage in [0, 3, 4, 5]:
		var tex: ImageTexture = gen.get_npc_portrait_wounded(fake, "kesakitan" if stage > 0 else "netral", stage)
		if tex:
			tex.get_image().save_png("res://production/qa/evidence/npc-attack-gore-2026-12-10/portrait-stage-%d.png" % stage)
			print("saved %d" % stage)
	quit(0)
