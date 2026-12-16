extends CanvasLayer
## Developer console: the backtick key (`) opens a one-line text box. Commands:
##   debug-fly                          switches the chief's debug flight on or off. While flying, an overlay shows the
##                                      tile coordinates, chunk, biome and speed so biomes and coastlines can be checked.
##   NPC id=91023 get affection = 100   sets how much that person likes the player (0..100). The id is a character id
##                                      ("chr_091023" or just 91023) or a villager npc_id.
##
## Runs as: child node "DebugConsole" of the player (Chief.gd creates it in _ready, so it exists only in the world).
## Uses: Chief.gd (toggle_debug_fly, is_debug_fly, debug_fly_speed), GameManager.gd (affection, living_villagers, population),
##       PlayerAffection.gd (key_of, store), VillagerNPC.gd (relationship), the world manager (group "world_manager",
##       get_biome_at), WorldGen.gd (wrap_tile, wrap_chunk, lat_of_tile), UIStyle.gd (palette).
## Used by: Chief.gd (is_open stops the movement keys from moving the chief while a command is typed).
## Add here: new console commands (see _run_command), more rows in the fly overlay.
## Not here: the flying itself -> Chief.gd; how a biome is decided -> WorldGen.gd / WorldEnvironment.gd.

## Key that opens and closes the command box (the key left of 1).
const TOGGLE_KEY: Key = KEY_QUOTELEFT
## Command that toggles the debug flight.
const CMD_FLY: String = "debug-fly"
## Pattern of the affection command (matched on the lower-cased line): "npc id=<id> get affection = <number>".
const AFFECTION_PATTERN: String = "^npc\\s+id\\s*=\\s*(\\S+)\\s+get\\s+affection\\s*=\\s*(-?\\d+)$"
## Seconds between refreshes of the overlay text (the biome lookup does not need to run every frame).
const OVERLAY_REFRESH: float = 0.1
## Seconds a feedback message stays on screen.
const TOAST_SECONDS: float = 3.5
## Tile size in px (same as WorldEnvironment.TILE_PX).
const TILE_PX: float = 16.0
## Tiles per chunk side (same as WorldEnvironment.CHUNK_SIZE).
const CHUNK_TILES: int = 16
## Canvas layer: above the HUD (20) and the dialogue (30), below the loading screen (100).
const CANVAS_LAYER: int = 90
## Font size of the console and overlay text (matches the HUD).
const FONT_SIZE: int = 11

## True while the command box is open; Chief.gd then ignores WASD / arrows (the letters are being typed).
var is_open: bool = false

## The chief this console belongs to (set by [method setup]).
var _player: Node2D = null
var _affection_re: RegEx = RegEx.create_from_string(AFFECTION_PATTERN)
var _input_panel: PanelContainer
var _line: LineEdit
var _overlay_panel: PanelContainer
var _overlay_label: Label
var _toast: Label
var _toast_timer: float = 0.0
var _refresh_timer: float = 0.0


## Gives the console its chief; called by Chief.gd right after the node is added.
func setup(player: Node2D) -> void:
	_player = player


## Builds the command box, the overlay and the message label.
func _ready() -> void:
	layer = CANVAS_LAYER
	_build_ui()


## Closes the box when the chief leaves the tree, so the movement keys are never left blocked.
func _exit_tree() -> void:
	is_open = false


# ============================== INPUT ==============================
## The backtick opens or closes the command box; Esc closes it; a click outside the box closes it.
func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		if key.keycode == TOGGLE_KEY or key.physical_keycode == TOGGLE_KEY:
			if is_open:
				_close()
				get_viewport().set_input_as_handled()
			elif _can_open():
				_open()
				get_viewport().set_input_as_handled()
		elif key.keycode == KEY_ESCAPE and is_open:
			_close()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and is_open:
		var mb := event as InputEventMouseButton
		if mb.pressed and not _input_panel.get_global_rect().has_point(mb.position):
			_close()


## True when the box may open: in the world, alive, not paused, and no other text field is being typed in.
func _can_open() -> bool:
	if _player == null or not GameManager.is_in_world or GameManager.is_dead or get_tree().paused:
		return false
	var focus: Control = get_viewport().gui_get_focus_owner()
	return not (focus is LineEdit or focus is TextEdit)


## Shows the box and gives it the keyboard.
func _open() -> void:
	is_open = true
	_input_panel.visible = true
	_line.clear()
	# Deferred: the key press that opened the box must not reach the text field.
	_line.call_deferred("grab_focus")


## Hides the box and hands the keyboard back to the game.
func _close() -> void:
	if not is_open:
		return
	is_open = false
	_input_panel.visible = false
	_line.release_focus()


## Enter in the text box: runs the command, then closes the box.
func _on_text_submitted(text: String) -> void:
	_run_command(text)
	_close()


## Runs one command. Player-facing messages are in Indonesian.
func _run_command(raw: String) -> void:
	var cmd: String = raw.strip_edges().to_lower()
	match cmd:
		"":
			return
		CMD_FLY:
			_show_toast(str(_player.call("toggle_debug_fly")))
		_:
			var m: RegExMatch = _affection_re.search(cmd)
			if m != null:
				_show_toast(_set_affection(m.get_string(1), int(m.get_string(2))))
			else:
				_show_toast("Perintah tidak dikenal: %s" % cmd)


## Sets the affection of the person named by [param id_text] to [param value] (clamped to 0..100) and returns a message.
## A person standing in the world is changed through the villager node; one that is not loaded (but exists in the
## world population) gets the value stored, and it applies when they appear.
func _set_affection(id_text: String, value: int) -> String:
	var v: int = clampi(value, 0, 100)
	var wanted: Array[String] = [id_text]
	if id_text.is_valid_int():
		wanted.append("chr_%06d" % int(id_text))
	for npc in GameManager.living_villagers():
		var node: Node = npc as Node
		if node != null and (wanted.has(PlayerAffection.key_of(node)) or wanted.has(str(node.get("npc_id")))):
			node.set("relationship", v)
			node.call("_refresh_nameplate")
			return "Afeksi %s = %d" % [str(node.get("npc_name")), v]
	if GameManager.population != null:
		for key in wanted:
			if not GameManager.population.character(key).is_empty():
				GameManager.affection.store(key, v)
				return "Afeksi %s = %d (belum dimuat di dunia, nilai disimpan)" % [key, v]
	return "NPC dengan id %s tidak ditemukan" % id_text


# ============================== PER-FRAME ==============================
## Fades the message and, while the chief flies, refreshes the overlay.
func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast.visible = false
	var flying: bool = _player != null and bool(_player.call("is_debug_fly"))
	_overlay_panel.visible = flying
	if not flying:
		return
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = OVERLAY_REFRESH
	_overlay_label.text = _overlay_text()


## Text of the fly overlay: tile coordinates (wrapped to -16000..15999 like the HUD), chunk, biome, latitude, speed.
func _overlay_text() -> String:
	var pos: Vector2 = _player.global_position
	var tx: int = int(floor(pos.x / TILE_PX))
	var ty: int = int(floor(pos.y / TILE_PX))
	var cx: int = int(floor(float(tx) / float(CHUNK_TILES)))
	var cy: int = int(floor(float(ty) / float(CHUNK_TILES)))
	var biome: String = "?"
	var wm: Node = get_tree().get_first_node_in_group("world_manager")
	if is_instance_valid(wm) and wm.has_method("get_biome_at"):
		biome = str(wm.call("get_biome_at", pos))
	var tiles_per_s: int = int(float(_player.call("debug_fly_speed")) / TILE_PX)
	return "DEBUG-FLY AKTIF\nTile   X: %d   Y: %d\nChunk  [%d, %d]\nBioma  %s\nLintang  %.3f  (0 = ekuator, 1 = kutub)\nKecepatan  %d tile/dtk\n[Shift] sangat cepat  [Ctrl] pelan  [`] perintah" % [
		WorldGen.wrap_tile(tx), WorldGen.wrap_tile(ty), WorldGen.wrap_chunk(cx), WorldGen.wrap_chunk(cy),
		biome, WorldGen.lat_of_tile(ty), tiles_per_s
	]


## Shows [param msg] for TOAST_SECONDS under the top bar.
func _show_toast(msg: String) -> void:
	_toast.text = msg
	_toast.visible = true
	_toast_timer = TOAST_SECONDS


# ============================== UI ==============================
## A dark, slightly transparent box style with a thin brown edge.
func _box_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.05, 0.04, 0.82)
	sb.border_color = UIStyle.EDGE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	return sb


## Creates a label in the console's font size and [param color].
func _make_label(color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", FONT_SIZE)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Builds the three pieces of UI: command box (bottom centre), fly overlay (right edge), message (top centre).
func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Command box.
	_input_panel = PanelContainer.new()
	_input_panel.add_theme_stylebox_override("panel", _box_style())
	_input_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_input_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_input_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_input_panel.offset_left = -170.0
	_input_panel.offset_right = 170.0
	_input_panel.offset_top = -50.0
	_input_panel.offset_bottom = -50.0
	_input_panel.visible = false
	root.add_child(_input_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	_input_panel.add_child(box)
	var hint := _make_label(UIStyle.MUTED)
	hint.text = "Perintah debug  (Enter = jalankan, Esc atau ` = tutup)"
	box.add_child(hint)
	_line = LineEdit.new()
	_line.placeholder_text = CMD_FLY
	_line.add_theme_font_size_override("font_size", FONT_SIZE + 2)
	_line.text_submitted.connect(_on_text_submitted)
	# Focus lost by any other route (a click elsewhere) also closes the box.
	_line.focus_exited.connect(_close)
	box.add_child(_line)

	# Fly overlay: auto-sized, anchored to the right edge and growing leftwards.
	_overlay_panel = PanelContainer.new()
	_overlay_panel.add_theme_stylebox_override("panel", _box_style())
	_overlay_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_overlay_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_overlay_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_overlay_panel.offset_left = -8.0
	_overlay_panel.offset_right = -8.0
	_overlay_panel.visible = false
	root.add_child(_overlay_panel)
	_overlay_label = _make_label(UIStyle.CREAM)
	_overlay_panel.add_child(_overlay_label)

	# Message.
	_toast = _make_label(UIStyle.GOLD)
	_toast.add_theme_stylebox_override("normal", _box_style())
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 112.0
	_toast.visible = false
	root.add_child(_toast)
