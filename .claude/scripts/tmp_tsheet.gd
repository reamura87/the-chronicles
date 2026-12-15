extends SceneTree
func _init() -> void:
	await process_frame
	var out: String = OS.get_cmdline_user_args()[0]
	var paf = root.get_node("PixelArtFactory")
	var tiles: Array = []
	var ms: int = 0
	for v in 12:
		var t0: int = Time.get_ticks_msec()
		tiles.append(CityArt.build_image("rumah_tingkat", v))
		ms = maxi(ms, Time.get_ticks_msec() - t0)
	var pg: Image = paf.get_sprite("rumah_panggung").get_image()
	pg.blend_rect(paf.get_sprite("rumah_panggung_atap").get_image(), Rect2i(Vector2i.ZERO, pg.get_size()), Vector2i.ZERO)
	var tw: int = tiles[0].get_width()
	var th: int = tiles[0].get_height()
	var cols: int = 5
	var sheet := Image.create_empty(tw * cols, th * 3, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#6f8a4a"))
	# stilt house first, bottom-aligned, for scale
	sheet.blend_rect(pg, Rect2i(Vector2i.ZERO, pg.get_size()), Vector2i(0, th - pg.get_height()))
	for i in tiles.size():
		var k: int = i + 1
		sheet.blend_rect(tiles[i], Rect2i(0, 0, tw, th), Vector2i((k % cols) * tw, (k / cols) * th))
	sheet.save_png(out + "/tingkat2.png")
	print("max ms ", ms, " size ", tw, "x", th, " panggung ", pg.get_size())
	quit()
