extends SceneTree
# Run: godot --headless --path . -s res://tests/hair_regress.gd   (needs the autoloads, so work happens after a frame)
var fails: int = 0

func check(name: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  "), name)
	if not cond:
		fails += 1

func _painting() -> Image:
	var img := Image.create_empty(64, 80, false, Image.FORMAT_RGBA8)
	for v in range(10, 62):
		for u in range(16, 48):
			var x: float = float(u) + 0.5 - 32.0
			var y: float = float(v) + 0.5
			var cap: bool = (x / 15.0) * (x / 15.0) + ((y - 24.0) / 15.0) * ((y - 24.0) / 15.0) < 1.0 and y < 26.0
			var lock: bool = absf(x) > 11.0 and y > 22.0
			if cap or lock:
				img.set_pixel(u, v, Color("#6b4226"))
	return img

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var fr: Image = _painting()
	var plan: Dictionary = HairPlan.analyze(fr)
	# --- determinism and format
	var a: Dictionary = HairSynth.generate(fr, plan, 5)
	var b: Dictionary = HairSynth.generate(fr, plan, 5)
	var c: Dictionary = HairSynth.generate(fr, plan, 6)
	var same: bool = true
	var diff: bool = false
	for k in a:
		if (a[k] as Image).get_data() != (b[k] as Image).get_data():
			same = false
		if (a[k] as Image).get_data() != (c[k] as Image).get_data():
			diff = true
	check("same painting + plan + seed gives identical views", same)
	check("another seed changes the unseen sides", diff)
	check("five views of 64x80", a.size() == 5 and (a["side"] as Image).get_size() == Vector2i(64, 80))
	check("front view is the painting", (a["front"] as Image).get_pixel(20, 30).a == fr.get_pixel(20, 30).a)
	# --- stored form
	var doc: Dictionary = CustomHair.make(fr, a, plan, "local", 5)
	check("stored style is valid", CustomHair.is_valid(doc))
	var back: Variant = WorldFile.decode(JSON.parse_string(JSON.stringify(WorldFile.encode(doc))))
	check("style survives the world file encoding", back is Dictionary and CustomHair.is_valid(back) and (back as Dictionary)["id"] == doc["id"])
	var bad: Dictionary = doc.duplicate(true)
	bad["front"] = "not a png"
	check("damaged style is refused", not CustomHair.is_valid(bad))
	check("clean_look drops a damaged style", not CustomHair.clean_look({"custom_hair": bad, "skin_index": 1}).has("custom_hair"))
	check("a huge text is refused", CustomHair.decode_png("A".repeat(CustomHair.MAX_B64 + 1)) == null)
	var lost: Dictionary = doc.duplicate(true)
	lost["views"] = {}
	check("missing views are rebuilt", CustomHair.is_valid(HairSynth.ensure_views(lost)) and CustomHair.view_image(HairSynth.ensure_views(lost), "side") != null)
	# --- plan from outside is clamped
	var hostile: Dictionary = HairPlan.sanitize({"back_len": 1e9, "volume": -5, "tie": "rm -rf", "tie_len": "x", "notes": "hi\n\u0001there", "evil": 1, "shade": NAN}, HairPlan.default_plan())
	check("hostile plan clamped", float(hostile["back_len"]) == 78.0 and float(hostile["volume"]) == 0.0 and hostile["tie"] == "none" and float(hostile["tie_len"]) == 12.0 and not hostile.has("evil") and float(hostile["shade"]) == 0.2)
	check("control characters removed from notes", not (hostile["notes"] as String).contains("\n"))
	var reply: String = JSON.stringify({"content": [{"type": "text", "text": "Ini: {\"back_len\": 55, \"curtain\": true, \"tie\": \"ponytail\", \"notes\": \"Rambut panjang\"} selesai"}]})
	var parsed: Dictionary = HairAIRemote.parse_reply(reply, HairPlan.default_plan())
	check("AI reply parsed and sanitised", float(parsed.get("back_len", 0)) == 55.0 and parsed.get("tie") == "ponytail")
	check("garbage reply gives no plan", HairAIRemote.parse_reply("nope", HairPlan.default_plan()).is_empty())
	# --- rendering
	var pa: Node = root.get_node("PixelArtFactory")
	var base := {"skin_index": 1, "hair_index": 1, "hair_style": 2, "face_shape": 0, "outfit_index": 0}
	var old_tex: ImageTexture = pa.draw_player("down", 0, false, 0, base)
	var painted: Dictionary = base.duplicate(true)
	painted["custom_hair"] = doc
	var new_tex: ImageTexture = pa.draw_player("down", 0, false, 0, painted)
	check("old look (no painted hair) still renders", old_tex != null)
	check("painted hair changes the sprite", old_tex.get_image().get_data() != new_tex.get_image().get_data())
	var broken: Dictionary = base.duplicate(true)
	broken["custom_hair"] = bad
	check("damaged style falls back to the built-in hair", pa.draw_player("down", 0, false, 0, broken).get_image().get_data() == old_tex.get_image().get_data())
	var p_old: Image = pa.draw_portrait(base, 0, "down", 6, true, "neutral").get_image()
	var p_new: Image = pa.draw_portrait(painted, 0, "down", 6, true, "neutral").get_image()
	check("painted hair changes the portrait", p_old.get_data() != p_new.get_data())
	# --- world file round trip through the real look <-> id conversion
	var rs: Node = root.get_node("Rulesets")
	var ids: Dictionary = rs.look_to_ids(painted)
	var restored: Dictionary = CustomHair.clean_look(rs.look_from_ids(WorldFile.decode(JSON.parse_string(JSON.stringify(WorldFile.encode(ids))))))
	check("painted hair survives look -> world file -> look", CustomHair.of(restored).get("id", "") == doc["id"])
	# --- parting, library, accessory
	var split := Image.create_empty(64, 80, false, Image.FORMAT_RGBA8)
	for v in range(14, 30):
		for u in range(17, 47):
			if v >= 19 and v < 24 and (u == 31 or u == 32):
				continue
			split.set_pixel(u, v, Color("#222222"))
	check("a split fringe is read as a centre parting", HairPlan.analyze(split)["parting"] == "center")
	check("a solid fringe has no parting", HairPlan.analyze(fr)["parting"] == "none")
	var pd: Dictionary = HairSynth.generate(split, {"parting": "center"}, 1)
	var pn: Dictionary = HairSynth.generate(split, {"parting": "none"}, 1)
	check("a parting changes the back view", (pd["back"] as Image).get_data() != (pn["back"] as Image).get_data())
	check("library name is made safe", HairLibrary.clean_name("../../x y/z.json") == "x yzjson" and HairLibrary.clean_name("///") == "")
	check("library saves a style", HairLibrary.save("uji rambut", doc) and "uji rambut" in HairLibrary.names())
	check("library gives the style back", HairLibrary.load_style("uji rambut").get("id", "") == doc["id"])
	check("library refuses an invalid style", not HairLibrary.save("rusak", bad))
	check("library removes a style", HairLibrary.remove("uji rambut") and HairLibrary.load_style("uji rambut").is_empty())
	var knot_plan: Dictionary = HairPlan.analyze(fr)
	knot_plan["tie"] = "topknot"
	var knot_views: Dictionary = HairSynth.generate(fr, knot_plan, 1)
	var knot_doc: Dictionary = CustomHair.make(fr, knot_views, knot_plan, "manual", 1)
	check("a topknot is added to the front view", (knot_views["front"] as Image).get_data() != fr.get_data() and (CustomHair.view_image(knot_doc, "front") as Image).get_data() == (knot_views["front"] as Image).get_data())
	check("without a topknot the front view stays the painting", CustomHair.view_image(doc, "front").get_data() == CustomHair.front_image(doc).get_data())
	var comp := CharacterComposer.new()
	var acc: Image = comp.render_accessory(painted, 0, "neutral", true, pa, 0.6)
	var any_alpha: bool = false
	for yy in range(0, acc.get_height(), 3):
		for xx in range(0, acc.get_width(), 3):
			if acc.get_pixel(xx, yy).a > 0.1:
				any_alpha = true
	check("accessory layer has a feather on a clear canvas", any_alpha and acc.get_pixel(2, 2).a == 0.0)
	var with_acc: Image = pa.draw_portrait(painted, 0, "down", 6, true, "neutral").get_image()
	var no_acc: Image = pa.draw_portrait(painted, 0, "down", 6, false, "neutral").get_image()
	check("the chief's feather is drawn over painted hair", with_acc.get_data() != no_acc.get_data())
	print(fails, " failure(s)")
	quit(1 if fails > 0 else 0)
