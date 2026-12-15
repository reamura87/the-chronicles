extends SceneTree
func _initialize() -> void:
	var strip: Image = Image.create_empty(288 * 4, 360, false, Image.FORMAT_RGBA8)
	var i := 0
	for st in [0, 3, 4, 5]:
		var img: Image = Image.load_from_file("res://production/qa/evidence/npc-attack-gore-2026-12-10/portrait-stage-%d.png" % st)
		strip.blit_rect(img, Rect2i(0, 0, 288, 360), Vector2i(288 * i, 0))
		i += 1
	strip.resize(576, 180, Image.INTERPOLATE_LANCZOS)
	strip.save_png("res://production/qa/evidence/npc-attack-gore-2026-12-10/portrait-stage-strip.png")
	print("ok")
	quit(0)
