extends Node
# Run: godot --headless --path . res://tests/hair_save_test.tscn  (new world with painted hair -> save file -> load again)
func _ready() -> void:
	await get_tree().process_frame
	var fr := Image.create_empty(64, 80, false, Image.FORMAT_RGBA8)
	for v in range(10, 40):
		for u in range(16, 48):
			fr.set_pixel(u, v, Color("#6b4226"))
	var plan: Dictionary = HairPlan.analyze(fr)
	var doc: Dictionary = CustomHair.make(fr, HairSynth.generate(fr, plan, 2), plan, "local", 2)
	var look := {"skin_index": 1, "hair_index": 1, "hair_style": 2, "face_shape": 0, "outfit_index": 0, "custom_hair": doc}
	GameManager.start_new_world("Uji", look, "Dunia Uji", 4242)
	var path: String = "user://saves/hair_test.json"
	DirAccess.make_dir_recursive_absolute("user://saves/")
	var ok_write: bool = GameManager._write_world_file(path, "Uji", false)
	print("write ok: ", ok_write)
	var txt: String = FileAccess.get_file_as_string(path)
	var top: Dictionary = JSON.parse_string(txt)
	print("file bytes: ", txt.length(), " player.look has custom_hair: ", (top["player"]["look"] as Dictionary).has("custom_hair"))
	var in_chars: bool = false
	for id in top["characters"]:
		if (top["characters"][id]["look"] as Dictionary).has("custom_hair"):
			in_chars = true
	print("custom_hair copied into a character entry: ", in_chars)
	GameManager.player_appearance = {}
	var ok_load = GameManager.load_from_path(path)
	print("load result: ", ok_load, " custom id restored: ", CustomHair.of(GameManager.player_appearance).get("id", "") == doc["id"])
	var heir: Dictionary = GameManager.ensure_heir()
	print("heir keeps painted hair: ", CustomHair.of(heir["appearance"] as Dictionary).get("id", "") == doc["id"])
	DirAccess.remove_absolute(path)
	get_tree().quit(0)
