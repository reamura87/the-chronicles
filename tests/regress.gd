extends SceneTree
# Run: godot --headless --path . -s res://tests/regress.gd   (needs autoloads, so work happens in _process)
var frame := 0
var fails := 0
var sfx_log: Array = []
var rn: Node2D

func check(name: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  "), name)
	if not cond: fails += 1

func _process(_d: float) -> bool:
	frame += 1
	if frame == 1:
		test_worldfile()
		setup_hit()
	elif frame == 8:
		rn._apply_harvest(1, "wood")
	elif frame == 30:
		print(fails, " failure(s)")
		quit(1 if fails > 0 else 0)
	return false

func test_worldfile() -> void:
	# NaN / INF no longer poison the file
	for v in [NAN, INF, -INF]:
		var txt := JSON.stringify(WorldFile.encode({"x": v, "y": 1, "z": 2.5}))
		var parsed = JSON.parse_string(txt)
		check("json parses with %s" % str(v), parsed != null)
		if parsed != null:
			var back = WorldFile.decode(parsed)
			var x: float = back["x"]
			var same: bool = (is_nan(x) if is_nan(v) else x == v)
			check("%s round-trips" % str(v), same and back["y"] == 1 and back["z"] == 2.5)
	# existing behaviour unchanged
	var s := {"s1": "@hello", "s2": "@@x", "s3": "@5", "v": Vector2(1.5, 2), "k": {Vector2i(3, 4): "x"}, "f": 100.0, "i": 100}
	var b = WorldFile.decode(JSON.parse_string(JSON.stringify(WorldFile.encode(s))))
	check("strings with @ unchanged", b["s1"] == "@hello" and b["s2"] == "@@x" and b["s3"] == "@5")
	check("Vector2 + Vector2i keys unchanged", b["v"] == Vector2(1.5, 2) and b["k"].has(Vector2i(3, 4)))
	check("whole float stays float, int stays int", typeof(b["f"]) == TYPE_FLOAT and typeof(b["i"]) == TYPE_INT)
	# atomic write
	var dir := "user://regress_test/"
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir + "slot.json"
	var doc1 := {"format": 1, "game": {"a": 1}}
	var doc2 := {"format": 1, "game": {"a": 2, "nan": NAN}}
	check("first write ok", WorldFile.write(path, WorldFile.encode(doc1)))
	check("overwrite ok", WorldFile.write(path, WorldFile.encode(doc2)))
	check("no .tmp left behind", not FileAccess.file_exists(path + ".tmp"))
	var rd := WorldFile.read(path)
	check("file with NaN reads back", not rd.is_empty() and int(WorldFile.decode(rd)["game"]["a"]) == 2)
	# failed write must not destroy the previous save: make the temp path unwritable (a directory)
	DirAccess.make_dir_recursive_absolute(path + ".tmp")
	var ok := WorldFile.write(path, WorldFile.encode({"format": 1, "game": {"a": 3}}))
	check("write reports failure when it cannot write", not ok)
	check("previous save survives a failed write", int(WorldFile.decode(WorldFile.read(path))["game"]["a"]) == 2)
	DirAccess.remove_absolute(path + ".tmp")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)

func setup_hit() -> void:
	var player := Node2D.new()
	player.add_to_group("player")
	root.add_child(player)
	rn = load("res://scenes/world/ResourceNode.gd").new()
	rn.resource_type = "wood"
	rn.position = Vector2(40, 0)
	root.add_child(rn)
	# count sounds the audio manager is asked to play (wrap via signal-free probe: poll the sfx player pool)
	var am := root.get_node("AudioManager")
	am.set_meta("probe", true)
