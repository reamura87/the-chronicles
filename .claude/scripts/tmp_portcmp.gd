extends SceneTree
func _init() -> void:
	await process_frame
	var pf: Node = root.get_node("PixelArtFactory")
	var gm: Node = root.get_node("GameManager")
	var comp := CharacterComposer.new()
	var base_m: Dictionary = {"gender": "laki", "kulit": 2, "rambut": 0, "gaya": 1, "wajah": 1, "baju": 0, "wajah_seed": 11}
	var base_f: Dictionary = {"gender": "perempuan", "kulit": 1, "rambut": 1, "gaya": 3, "wajah": 2, "baju": 3, "wajah_seed": 22}
	var jobs: Array = ["", "prajurit", "pedagang", "cendekiawan", "pemahat"]
	var cw := 300
	var ch := 380
	var rows: Array = []
	for era in 7:
		for j in jobs:
			for b in [base_m, base_f]:
				rows.append([era, j, b])
	# one sheet per era: 10 cells (5 jobs x 2 genders), each = sprite + portrait
	for era in 7:
		var sheet := Image.create(10 * cw, ch, false, Image.FORMAT_RGBA8)
		sheet.fill(Color(0.16, 0.18, 0.22))
		var i := 0
		for j in jobs:
			for b in [base_m, base_f]:
				var a: Dictionary = b.duplicate(); if j != "": a["kerja"] = j
				var spr: Image = pf.gambar_npc("bawah", 0, false, era, a).get_image()
				spr.convert(Image.FORMAT_RGBA8)
				spr.resize(spr.get_width() * 2, spr.get_height() * 2, Image.INTERPOLATE_NEAREST)
				sheet.blend_rect(spr, Rect2i(Vector2i.ZERO, spr.get_size()), Vector2i(i * cw + 4, 110))
				var por: Image = comp.render(a, era, "netral", false, pf, 0.75)
				if por != null:
					por.convert(Image.FORMAT_RGBA8)
					sheet.blend_rect(por, Rect2i(Vector2i.ZERO, por.get_size()), Vector2i(i * cw + 90, 20))
				i += 1
		sheet.save_png(OS.get_cmdline_user_args()[0] + "/cmp_era%d.png" % era)
	print("CMP done")
	quit()
