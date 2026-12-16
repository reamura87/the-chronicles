extends Node
# Run: godot --headless --path . res://tests/hair_editor_test.tscn   (a scene, so the autoloads exist when scripts compile)
var fails: int = 0
var saved_doc: Dictionary = {}

func check(name: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  "), name)
	if not cond:
		fails += 1

func _ready() -> void:
	await get_tree().process_frame
	var base := {"skin_index": 1, "hair_index": 1, "hair_style": 2, "face_shape": 0, "outfit_index": 0}
	var ed := HairPaintEditor.new()
	add_child(ed)
	var sw: Array[Color] = [Color("#1f1916")]
	ed.setup(base, sw, {})
	ed.saved.connect(func(d: Dictionary) -> void: saved_doc = d)
	for i in range(12, 52):
		ed._on_stroke(Vector2i(i, 20), false, i == 12)
	for i in range(20, 60):
		ed._on_stroke(Vector2i(14, i), false, i == 20)
	check("mirror painted the other side", ed._img.get_pixel(64 - 1 - 14, 40).a == 1.0)
	ed._on_stroke(Vector2i(14, 40), true, true)
	check("right button erases", ed._img.get_pixel(14, 40).a == 0.0)
	ed._do_undo()
	check("undo brings the cells back", ed._img.get_pixel(14, 40).a == 1.0)
	await ed._on_generate()
	check("painter produces a valid style", CustomHair.is_valid(ed._doc) and ed._doc["by"] == "local")
	check("preview page is shown", ed._page_preview.visible and not ed._page_paint.visible)
	check("preview sprites are filled", ed._prev_sprites[2].texture != null and ed._prev_portrait.texture != null)
	check("controls show the plan", ed._c_tie.selected == 0 and ed._c_part.selected == 0)
	ed._c_tie.selected = 1
	ed._on_plan_edit()
	check("editing the plan marks it manual", ed._by == "manual" and ed._plan["tie"] == "ponytail")
	ed._regen_timer.stop()
	ed._rebuild()
	check("rebuilt style keeps the edit", ed._doc["plan"]["tie"] == "ponytail" and ed._doc["by"] == "manual")
	ed._lib_name.text = "uji editor"
	ed._on_lib_save()
	check("style goes onto the shelf", HairLibrary.load_style("uji editor").get("id", "") == ed._doc["id"])
	ed._refresh_library()
	ed._lib_pick.select(ed._lib_pick.item_count - 1)
	ed._on_lib_open()
	check("opening from the shelf shows the preview", ed._page_preview.visible)
	HairLibrary.remove("uji editor")
	var shot: Image = ed._prev_portrait.texture.get_image()
	shot.save_png("/tmp/shots/editor_portrait.png")
	ed._doc = ed._doc
	ed.saved.emit(ed._doc)
	check("saved style is handed over", CustomHair.is_valid(saved_doc))
	# the whole menu with the new buttons
	var menu: Control = load("res://scenes/ui/MainMenu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu.selected_appearance["custom_hair"] = saved_doc
	menu._update_character_preview()
	check("menu shows a painted style", menu.style_value_lbl.text == "Lukisan sendiri")
	menu._cycle_option("hair_style", 1)
	check("picking a built-in style drops the painted one", not menu.selected_appearance.has("custom_hair"))
	menu.selected_appearance["custom_hair"] = saved_doc
	menu._randomize_appearance()
	check("random look drops the painted style", not menu.selected_appearance.has("custom_hair"))
	print(fails, " failure(s)")
	get_tree().quit(1 if fails > 0 else 0)
