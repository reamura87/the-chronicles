extends SceneTree
func _initialize() -> void:
	var a: Image = Image.load_from_file("res://production/qa/evidence/npc-attack-gore-2026-12-10/portrait-stage-0.png")
	for st in [3, 4, 5]:
		var b: Image = Image.load_from_file("res://production/qa/evidence/npc-attack-gore-2026-12-10/portrait-stage-%d.png" % st)
		var changed := 0
		var red := 0
		for y in range(a.get_height()):
			for x in range(a.get_width()):
				var ca: Color = a.get_pixel(x, y)
				var cb: Color = b.get_pixel(x, y)
				if absf(ca.r-cb.r)+absf(ca.g-cb.g)+absf(ca.b-cb.b) > 0.08:
					changed += 1
				if cb.r > 0.40 and cb.g < 0.33 and cb.b < 0.33:
					red += 1
		print("stage %d changed=%d blood_px=%d" % [st, changed, red])
	quit(0)
