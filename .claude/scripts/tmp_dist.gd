extends SceneTree
func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	CityArt.warm_up()
	var ids: Array = CityPlan.DISTRICT_IDS
	for st in 3:
		var sheet := Image.create_empty(464 * 5, 680 * 2, false, Image.FORMAT_RGBA8)
		sheet.fill(Color("#6f8a4a"))
		for i in ids.size():
			var im: Image = CityArt.build_image(ids[i], 1 + 4 * st)
			sheet.blend_rect(im, Rect2i(0, 0, 464, 680), Vector2i((i % 5) * 464, (i / 5) * 680))
		sheet.resize(464 * 5 / 2, 680, Image.INTERPOLATE_NEAREST)
		sheet.save_png(out + "/dist%d.png" % st)
	var lit: Image = CityArt.night_lights(CityArt.build_image("apartemen", 5))
	lit.save_png(out + "/lights.png")
	print("ok")
	quit()
