class_name HairPaintEditor
extends Control
## The hair painter of the character screen: the player paints the FRONT of their hair on a
## canvas laid over their own bald face, presses "Buat Otomatis" and the other sides are made
## (HairPlan + HairSynth, optionally with an AI proposal), they check it turning on the sprite,
## and "Simpan Gaya Ini" hands the finished style to the caller.
##
## Runs as: a full-screen overlay added by MainMenu.gd; emits [signal saved] or [signal cancelled].
## Uses: CustomHair, HairPlan, HairSynth (the style), HairAIRemote (optional AI plan), CharacterComposer
##       (the bald face behind the canvas), PixelArtFactory (preview sprites), UIStyle.
## Used by: scenes/ui/MainMenu.gd.
## Add here: painting tools, palette, the preview page.
## Not here: how the other sides are made -> sim/hair/*; how the style is drawn in the game -> pa_hm_face.gd.

## The player pressed "Simpan Gaya Ini": [param doc] is the finished style (CustomHair stored form).
signal saved(doc: Dictionary)
## The player closed the painter without saving.
signal cancelled

## Screen pixels per canvas cell.
const ZOOM: int = 5
## Brush diameters in cells.
const BRUSH_SIZES: Array[int] = [1, 2, 3, 5]
## Undo steps kept.
const UNDO_MAX: int = 40
## Colours always offered beside the race's own hair colours.
const EXTRA_COLORS: Array[String] = ["#1f1916", "#3b2418", "#6b4226", "#a0652f", "#d4a437", "#e8d9a8", "#9e331e", "#c9c5be", "#f5f5f5", "#2b4a8a", "#2f7d5b", "#8a3a8a", "#c24d7a"]

## The character the style is for (skin, face, outfit); its own hair is hidden while painting.
var _look: Dictionary = {}
## The painting being made.
var _img: Image
## Undo and redo stacks of whole paintings.
var _undo: Array[Image] = []
var _redo: Array[Image] = []
## "brush", "eraser" or "pick".
var _tool: String = "brush"
## Index into BRUSH_SIZES.
var _size_i: int = 1
## Current paint colour.
var _color: Color = Color("#3b2418")
## Paint the mirror image on the other side of the head as well.
var _mirror: bool = true
## Noise seed of the generator; "Ulangi" raises it.
var _seed: int = 1
## The finished style once generated, or empty.
var _doc: Dictionary = {}
## The painting surface.
var _canvas: PaintCanvas
## Page 1 (painting) and page 2 (preview).
var _page_paint: Control
var _page_preview: Control
## Shows what is happening while the sides are made.
var _status: Label
## Preview: five turned sprites and the portrait.
var _prev_sprites: Array[TextureRect] = []
var _prev_portrait: TextureRect
var _prev_notes: Label
var _btn_gen: Button
var _remote: HairAIRemote


## The painting surface: shows the character's face, the painting over it and the face guide,
## and reports where the mouse paints.
class PaintCanvas extends Control:
	## A stroke wants [param cell] painted; [param erase] for the right button; [param begin] on the first cell of a stroke.
	signal stroke(cell: Vector2i, erase: bool, begin: bool)
	## The bald face behind the painting (ZOOM times the cell grid).
	var backdrop: Texture2D
	## The painting as a texture, refreshed by the editor.
	var art: Texture2D
	## How strongly the face shows through, 0..1.
	var backdrop_alpha: float = 1.0
	## Show the face outline guide.
	var guide: bool = true
	var _down: int = 0

	func _init() -> void:
		custom_minimum_size = Vector2(CustomHair.W * ZOOM, CustomHair.H * ZOOM)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_default_cursor_shape = Control.CURSOR_CROSS

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.78, 0.78, 0.74))
		if backdrop != null:
			draw_texture_rect(backdrop, r, false, Color(1, 1, 1, backdrop_alpha))
		if art != null:
			draw_texture_rect(art, r, false)
		if guide:
			var pts := PackedVector2Array()
			for i in range(49):
				var a: float = TAU * float(i) / 48.0
				pts.append(Vector2(CustomHair.FACE_CX + cos(a) * CustomHair.FACE_RX, CustomHair.FACE_CY + sin(a) * CustomHair.FACE_RY) * float(ZOOM))
			draw_polyline(pts, Color(1, 1, 1, 0.55), 1.0)
			draw_line(Vector2(CustomHair.FACE_CX * ZOOM, 0), Vector2(CustomHair.FACE_CX * ZOOM, size.y), Color(1, 1, 1, 0.2), 1.0)
		draw_rect(r, Color(0.25, 0.18, 0.1), false, 2.0)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev
			if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_down = mb.button_index
					stroke.emit(_cell(mb.position), mb.button_index == MOUSE_BUTTON_RIGHT, true)
				elif _down == mb.button_index:
					_down = 0
		elif ev is InputEventMouseMotion and _down != 0:
			stroke.emit(_cell((ev as InputEventMouseMotion).position), _down == MOUSE_BUTTON_RIGHT, false)

	func _cell(p: Vector2) -> Vector2i:
		return Vector2i(int(floor(p.x / float(ZOOM))), int(floor(p.y / float(ZOOM))))


## Opens the painter for the character [param look] (the hair colour swatches of its race go in
## [param swatches]); [param existing] is a style to start from, or empty for a blank canvas.
func setup(look: Dictionary, swatches: Array[Color], existing: Dictionary) -> void:
	_look = look.duplicate(true)
	_look.erase("custom_hair")
	_img = CustomHair.front_image(existing).duplicate() if not existing.is_empty() else Image.create_empty(CustomHair.W, CustomHair.H, false, Image.FORMAT_RGBA8)
	_build(swatches)
	_canvas.backdrop = _make_backdrop()
	_refresh_art()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _unhandled_key_input(ev: InputEvent) -> void:
	if not visible or not (ev is InputEventKey) or not (ev as InputEventKey).pressed or not (ev as InputEventKey).ctrl_pressed:
		return
	var k: Key = (ev as InputEventKey).keycode
	if k == KEY_Z:
		_do_undo()
		get_viewport().set_input_as_handled()
	elif k == KEY_Y:
		_do_redo()
		get_viewport().set_input_as_handled()


# ==============================================================================
# UI
# ==============================================================================
func _build(swatches: Array[Color]) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.015, 0.01, 0.92)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.EDGE, 0.97, 14.0, 10.0))
	center.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)

	# ---------- page 1: paint ----------
	_page_paint = HBoxContainer.new()
	(_page_paint as HBoxContainer).add_theme_constant_override("separation", 14)
	stack.add_child(_page_paint)
	_canvas = PaintCanvas.new()
	_canvas.stroke.connect(_on_stroke)
	_page_paint.add_child(_canvas)

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(250, 0)
	side.add_theme_constant_override("separation", 6)
	_page_paint.add_child(side)
	side.add_child(UIStyle.section_header("Lukis Rambut", "Lukis bagian DEPAN saja, di atas wajahmu"))
	var tools := HBoxContainer.new()
	side.add_child(tools)
	for t in [["brush", "Kuas"], ["eraser", "Hapus"], ["pick", "Pipet"]]:
		var b := Button.new()
		b.text = t[1]
		b.toggle_mode = true
		b.button_pressed = t[0] == _tool
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIStyle.style_button(b, "secondary", 12, true)
		b.pressed.connect(_set_tool.bind(str(t[0]), tools))
		tools.add_child(b)
	var sizes := HBoxContainer.new()
	side.add_child(sizes)
	sizes.add_child(UIStyle.make_label("Ukuran", 12, UIStyle.MUTED))
	for i in range(BRUSH_SIZES.size()):
		var sb := Button.new()
		sb.text = str(BRUSH_SIZES[i])
		sb.custom_minimum_size = Vector2(34, 26)
		UIStyle.style_button(sb, "secondary", 12, true)
		sb.pressed.connect(func() -> void: _size_i = i)
		sizes.add_child(sb)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 3)
	flow.add_theme_constant_override("v_separation", 3)
	side.add_child(flow)
	var colors: Array[Color] = []
	colors.append_array(swatches)
	for hx in EXTRA_COLORS:
		colors.append(Color(hx))
	for c in colors:
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(24, 24)
		var sbx := UIStyle.box(c, Color("#4a3a2a"), 1, 4)
		sw.add_theme_stylebox_override("normal", sbx)
		sw.add_theme_stylebox_override("hover", sbx)
		sw.add_theme_stylebox_override("pressed", sbx)
		sw.pressed.connect(func() -> void:
			_color = c
			_set_tool("brush", tools))
		flow.add_child(sw)
	var picker := ColorPickerButton.new()
	picker.color = _color
	picker.custom_minimum_size = Vector2(0, 28)
	picker.text = "Warna lain…"
	picker.color_changed.connect(func(c: Color) -> void:
		_color = c
		_set_tool("brush", tools))
	side.add_child(picker)
	var opts := HBoxContainer.new()
	side.add_child(opts)
	var mir := CheckBox.new()
	mir.text = "Cermin"
	mir.button_pressed = _mirror
	mir.toggled.connect(func(on: bool) -> void: _mirror = on)
	opts.add_child(mir)
	var gd := CheckBox.new()
	gd.text = "Garis wajah"
	gd.button_pressed = true
	gd.toggled.connect(func(on: bool) -> void:
		_canvas.guide = on
		_canvas.queue_redraw())
	opts.add_child(gd)
	var fade := HSlider.new()
	fade.min_value = 0.2
	fade.max_value = 1.0
	fade.step = 0.05
	fade.value = 1.0
	fade.tooltip_text = "Kejelasan wajah di belakang lukisan"
	fade.value_changed.connect(func(v: float) -> void:
		_canvas.backdrop_alpha = v
		_canvas.queue_redraw())
	side.add_child(fade)
	var ur := HBoxContainer.new()
	side.add_child(ur)
	for a in [["Urungkan", _do_undo], ["Ulangi", _do_redo], ["Kosongkan", _do_clear]]:
		var ub := Button.new()
		ub.text = a[0]
		ub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIStyle.style_button(ub, "secondary", 11, true)
		ub.pressed.connect(a[1])
		ur.add_child(ub)
	side.add_child(UIStyle.make_label("Klik kiri melukis, klik kanan menghapus. Ctrl+Z / Ctrl+Y.", 10, UIStyle.MUTED))
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(sp)
	_status = UIStyle.make_label("", 11, UIStyle.GOLD)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_status)
	_btn_gen = Button.new()
	_btn_gen.text = "✨ Buat Otomatis (AI)"
	_btn_gen.custom_minimum_size = Vector2(0, 40)
	UIStyle.style_button(_btn_gen, "primary", 14)
	_btn_gen.pressed.connect(_on_generate)
	side.add_child(_btn_gen)
	var cancel := Button.new()
	cancel.text = "Batal"
	UIStyle.style_button(cancel, "secondary", 12, true)
	cancel.pressed.connect(func() -> void:
		cancelled.emit()
		queue_free())
	side.add_child(cancel)

	# ---------- page 2: preview ----------
	_page_preview = VBoxContainer.new()
	_page_preview.visible = false
	(_page_preview as VBoxContainer).add_theme_constant_override("separation", 8)
	stack.add_child(_page_preview)
	_page_preview.add_child(UIStyle.section_header("Pratinjau Rambut", "Sisi lain dibuat otomatis dari lukisan depanmu"))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	_page_preview.add_child(row)
	_prev_portrait = TextureRect.new()
	_prev_portrait.custom_minimum_size = Vector2(144, 180)
	_prev_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	row.add_child(_prev_portrait)
	for i in range(5):
		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(96, 128)
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_prev_sprites.append(tr)
		row.add_child(tr)
	_prev_notes = UIStyle.make_label("", 11, UIStyle.MUTED)
	_prev_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prev_notes.custom_minimum_size = Vector2(700, 0)
	_page_preview.add_child(_prev_notes)
	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 8)
	_page_preview.add_child(brow)
	var back := Button.new()
	back.text = "◀ Kembali Melukis"
	UIStyle.style_button(back, "secondary", 13, true)
	back.pressed.connect(func() -> void:
		_page_preview.visible = false
		_page_paint.visible = true)
	brow.add_child(back)
	var redo := Button.new()
	redo.text = "🎲 Buat Ulang"
	UIStyle.style_button(redo, "secondary", 13, true)
	redo.pressed.connect(func() -> void:
		_seed += 1
		_on_generate())
	brow.add_child(redo)
	var save := Button.new()
	save.text = "💾 Simpan Gaya Ini"
	save.custom_minimum_size = Vector2(180, 38)
	UIStyle.style_button(save, "primary", 14)
	save.pressed.connect(func() -> void:
		saved.emit(_doc)
		queue_free())
	brow.add_child(save)


# ==============================================================================
# PAINTING
# ==============================================================================
## Highlights the tool button [param name] among [param row]'s children and selects it.
func _set_tool(name: String, row: HBoxContainer) -> void:
	_tool = name
	var names: Array[String] = ["brush", "eraser", "pick"]
	for i in range(row.get_child_count()):
		(row.get_child(i) as Button).button_pressed = names[i] == name


## One mouse sample of a stroke.
func _on_stroke(cell: Vector2i, erase: bool, begin: bool) -> void:
	if begin:
		_push_undo()
	var tool: String = "eraser" if erase else _tool
	if tool == "pick":
		if _in(cell) and _img.get_pixelv(cell).a >= 0.5:
			_color = _img.get_pixelv(cell)
		return
	var r: float = float(BRUSH_SIZES[_size_i]) * 0.5
	var ri: int = int(ceil(r))
	var col: Color = Color(0, 0, 0, 0) if tool == "eraser" else Color(_color.r, _color.g, _color.b, 1.0)
	for dy in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			if BRUSH_SIZES[_size_i] > 1 and float(dx * dx + dy * dy) > r * r + 0.25:
				continue
			var c := Vector2i(cell.x + dx, cell.y + dy)
			if _in(c):
				_img.set_pixelv(c, col)
			var m := Vector2i(CustomHair.W - 1 - c.x, c.y)
			if _mirror and _in(m):
				_img.set_pixelv(m, col)
	_refresh_art()


func _in(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < CustomHair.W and c.y < CustomHair.H


func _push_undo() -> void:
	_undo.append(_img.duplicate())
	if _undo.size() > UNDO_MAX:
		_undo.pop_front()
	_redo.clear()


func _do_undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(_img)
	_img = _undo.pop_back()
	_refresh_art()


func _do_redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(_img)
	_img = _redo.pop_back()
	_refresh_art()


func _do_clear() -> void:
	_push_undo()
	_img = Image.create_empty(CustomHair.W, CustomHair.H, false, Image.FORMAT_RGBA8)
	_refresh_art()


func _refresh_art() -> void:
	_canvas.art = ImageTexture.create_from_image(_img)
	_canvas.queue_redraw()


## The character's bald face as a 64x80-cell picture, lined up with the painting canvas the same
## way the final portrait is (CharacterComposer._blit_custom_hair), so what is painted over the
## face here lands on the face in the game.
func _make_backdrop() -> Texture2D:
	var look: Dictionary = _look.duplicate(true)
	look["bald"] = true
	var comp := CharacterComposer.new()
	var shot: Image = comp.render(look, 0, "neutral", true, PixelArtFactory, 1.0)
	var f: Dictionary = comp.head_frame
	var k: float = CustomHair.FACE_RX / float(f["hw"])
	var roll: float = deg_to_rad(float(f["roll"]))
	var pivot: Vector2 = f["pivot"]
	var out := Image.create_empty(CustomHair.W * ZOOM, CustomHair.H * ZOOM, false, Image.FORMAT_RGBA8)
	for py in range(out.get_height()):
		for px in range(out.get_width()):
			var u: float = (float(px) + 0.5) / float(ZOOM)
			var v: float = (float(py) + 0.5) / float(ZOOM)
			var l := Vector2(float(f["cx"]) + (u - CustomHair.FACE_CX) / k, float(f["cy"]) + (v - CustomHair.FACE_CY) / k)
			var d: Vector2 = l - pivot
			var q := Vector2(d.x * cos(roll) - d.y * sin(roll), d.x * sin(roll) + d.y * cos(roll)) + pivot + Vector2(0.0, float(f["dy"]))
			var sx: int = int(q.x)
			var sy: int = int(q.y)
			if sx >= 0 and sy >= 0 and sx < shot.get_width() and sy < shot.get_height():
				out.set_pixel(px, py, shot.get_pixel(sx, sy))
	return ImageTexture.create_from_image(out)


# ==============================================================================
# GENERATE
# ==============================================================================
## Makes the other sides: a plan (from the AI when it is switched on, else from the painting), then the views.
func _on_generate() -> void:
	var any: bool = false
	for v in range(CustomHair.H):
		for u in range(CustomHair.W):
			if _img.get_pixel(u, v).a >= HairPlan.SOLID:
				any = true
	if not any:
		_status.text = "Lukis rambut dulu di atas wajah."
		return
	_btn_gen.disabled = true
	var plan: Dictionary = HairPlan.analyze(_img)
	var by: String = "local"
	if HairAIRemote.is_enabled():
		_status.text = "Meminta AI merancang bagian belakang…"
		if _remote == null:
			_remote = HairAIRemote.new()
			add_child(_remote)
		var proposal: Dictionary = await _remote.propose(_img, plan)
		if not proposal.is_empty():
			plan = proposal
			by = "ai"
	_status.text = "Menyusun sisi samping dan belakang…"
	await get_tree().process_frame
	await get_tree().process_frame
	var views: Dictionary = HairSynth.generate(_img, plan, _seed)
	_doc = CustomHair.make(_img, views, plan, by, _seed)
	_btn_gen.disabled = false
	_status.text = ""
	_show_preview(by, plan)


## Fills page 2 with the portrait and the five turns of the sprite, using the real renderers.
func _show_preview(by: String, plan: Dictionary) -> void:
	var look: Dictionary = _look.duplicate(true)
	look["custom_hair"] = _doc
	_prev_portrait.texture = PixelArtFactory.draw_portrait(look, 0, "down", 6, true, "neutral")
	var dirs: Array[String] = ["down", "diag_down", "side", "diag_up", "up"]
	for i in range(5):
		_prev_sprites[i].texture = PixelArtFactory.draw_player(dirs[i], 0, false, 0, look)
	var who: String = "dirancang AI" if by == "ai" else "disusun otomatis oleh game (tanpa AI daring)"
	var tie: String = "" if str(plan["tie"]) == "none" else ", diikat (%s)" % str(plan["tie"])
	_prev_notes.text = "Sisi belakang %s. Panjang ke baris %d%s%s. %s" % [who, int(plan["back_len"]), ", menjuntai di belakang bahu" if bool(plan["curtain"]) else "", tie, str(plan["notes"])]
	_page_paint.visible = false
	_page_preview.visible = true
