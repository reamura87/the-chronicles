extends CanvasLayer

const WORLD_SCENE_PATH: String = "res://scenes/world/World.tscn"

# Ubah ke true jika sprite karakter "samping" kamu menghadap ke KIRI
const FLIP_CHAR: bool = false

enum LoadStage {
	INIT_FRAME,
	PREWARM_ATLAS,
	LOAD_WORLD_SCENE,
	INSTANTIATE_WORLD,
	GENERATE_CHUNKS,
	FINALIZE,
	DONE
}

const SURVIVAL_TIPS: Array[String] = [
	"Tips: Dekati Tenda Purba dan tekan [E] untuk mengklaimnya sebagai titik respawn.",
	"Tips: Tekan [H] atau tombol 🍗+25 di sub-header untuk memakan daging dan memulihkan darah.",
	"Tips: Tekan [Spasi], [F], atau Klik Kiri untuk berburu fauna dan melawan predator.",
	"Tips: Waspadai Babi Hutan, Serigala Purba, dan Harimau Gigi Pedang di hutan & dataran tinggi!",
	"Tips: Tekan [B] untuk membuka Build Mode. Bangunan hanya bisa diletakkan di tanah datar yang aman.",
	"Tips: Permainan otomatis tersimpan ke file Autosave setiap 5 menit bermain dan saat keluar game."
]

const STEP_NAMES: Array[String] = ["Tekstur", "Peta", "Ekosistem", "Wilayah", "Siap"]

var _stage: LoadStage = LoadStage.INIT_FRAME
## HD buildings every starting village shows (built during loading, not on first sight).
const PREWARM_BUILDINGS: Array[String] = [
	"tenda_purba", "api_unggun_0", "api_unggun_1", "api_unggun_2", "api_unggun_3", "api_unggun_4", "api_unggun_5"
]
## Next HD nature sprite to build while the world scene loads (one per frame, so no long freeze).
var _prewarm_i: int = 0
var _progress_value: float = 0.0
var _display_progress: float = 0.0
var _anim_timer: float = 0.0
var _anim_step: int = 1
var _tip_timer: float = 0.0
var _tip_idx: int = 0
var _spawned_world: Node = null
var _time: float = 0.0

var ui_root: Control
var char_preview: TextureRect
var char_track: Control
var world_info_lbl: Label
var status_lbl: Label
var percent_lbl: Label
var progress_bar: FancyBar
var tip_lbl: Label

var _step_dots: Array[Label] = []
var _step_names: Array[Label] = []


# Progress bar bergradasi dengan kilau bergerak & kepala api
class FancyBar extends Control:
	var value: float = 0.0   # 0..100
	var t: float = 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var full := Rect2(Vector2.ZERO, size)
		draw_rect(full, Color(0.05, 0.035, 0.025, 0.96))
		var w: float = (size.x - 4.0) * clampf(value / 100.0, 0.0, 1.0)
		var h: float = size.y - 4.0
		if w > 1.0:
			draw_polygon(
				PackedVector2Array([Vector2(2, 2), Vector2(2 + w, 2), Vector2(2 + w, 2 + h), Vector2(2, 2 + h)]),
				PackedColorArray([Color("#9a3a0a"), Color("#fde047"), Color("#fde047"), Color("#9a3a0a")])
			)
			draw_rect(Rect2(2, 2, w, h * 0.35), Color(1, 1, 1, 0.18))
			# kilau yang bergerak
			var sx: float = fmod(t * 140.0, w + 60.0) - 30.0
			var lo: float = maxf(sx, 0.0)
			var hi: float = minf(sx + 18.0, w)
			if hi > lo:
				draw_rect(Rect2(2.0 + lo, 2, hi - lo, h), Color(1, 1, 1, 0.22))
			# kepala api
			var head := Vector2(2.0 + w, size.y * 0.5)
			draw_circle(head, size.y * 1.3, Color(1.0, 0.65, 0.15, 0.18))
			draw_circle(head, size.y * 0.7, Color(1.0, 0.85, 0.4, 0.45))
		# garis penanda tiap 10%
		for i in range(1, 10):
			var x: float = size.x * float(i) / 10.0
			draw_line(Vector2(x, 2), Vector2(x, size.y - 2), Color(0, 0, 0, 0.28), 1.0)
		draw_rect(full, Color("#6b4a2a"), false, 2.0)


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameManager.is_in_world = false
	_tip_idx = randi() % SURVIVAL_TIPS.size()
	_build_loading_ui()

	ui_root.modulate.a = 0.0
	create_tween().tween_property(ui_root, "modulate:a", 1.0, 0.4)


func _build_loading_ui() -> void:
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(ui_root)

	var bg := AmbientBackground.new()
	bg.glow_pos = Vector2(0.5, 1.05)
	bg.glow_strength = 1.4
	ui_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(600, 0)
	card.add_theme_stylebox_override("panel",
		UIStyle.box(Color(0.08, 0.055, 0.04, 0.88), Color("#8a5a2b"), 2, 16, 26.0, 18.0, 24, Color(0, 0, 0, 0.6)))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	card.add_child(vbox)

	# Judul
	var title_lbl := UIStyle.make_label("🔥 " + GameManager.GAME_TITLE.to_upper(), 26, UIStyle.GOLD)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_color_override("font_outline_color", Color("#3b1d05"))
	title_lbl.add_theme_constant_override("outline_size", 6)
	vbox.add_child(title_lbl)

	var sub_lbl := UIStyle.make_label("Memasuki dunia %s..." % Rulesets.info.get("name", "Nusantara Purba"), 13, UIStyle.MUTED)
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub_lbl)

	# Info dunia sebagai pil
	var pills := HFlowContainer.new()
	pills.alignment = FlowContainer.ALIGNMENT_CENTER
	pills.add_theme_constant_override("h_separation", 8)
	vbox.add_child(pills)
	pills.add_child(UIStyle.pill("🌍 %s" % GameManager.world_name, UIStyle.GOLD))
	pills.add_child(UIStyle.pill("👤 %s" % GameManager.player_name, UIStyle.SKY))
	pills.add_child(UIStyle.pill("🌱 Seed %d" % GameManager.world_seed, UIStyle.MOSS))

	vbox.add_child(UIStyle.divider())

	# Jalur: karakter berlari mengikuti progres
	char_track = Control.new()
	char_track.custom_minimum_size = Vector2(0, 90)
	vbox.add_child(char_track)

	char_preview = TextureRect.new()
	char_preview.custom_minimum_size = Vector2(76, 86)
	char_preview.size = Vector2(76, 86)
	char_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	char_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	char_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	char_preview.flip_h = FLIP_CHAR
	char_preview.texture = PixelArtFactory.gambar_pemain(
		"samping", 1, false, GameManager.current_era, GameManager.player_appearance
	)
	char_track.add_child(char_preview)

	# Progress bar
	progress_bar = FancyBar.new()
	progress_bar.custom_minimum_size = Vector2(0, 18)
	vbox.add_child(progress_bar)

	# Status & persentase
	var stat_row := HBoxContainer.new()
	vbox.add_child(stat_row)

	status_lbl = UIStyle.make_label("Menyiapkan layar pemuatan...", 13, UIStyle.CREAM)
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_row.add_child(status_lbl)

	percent_lbl = UIStyle.make_label("0%", 15, UIStyle.GOLD)
	stat_row.add_child(percent_lbl)

	# Penanda tahapan
	var steps_row := HBoxContainer.new()
	steps_row.add_theme_constant_override("separation", 0)
	vbox.add_child(steps_row)
	for i in range(STEP_NAMES.size()):
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		steps_row.add_child(col)

		var dot := UIStyle.make_label("○", 16, UIStyle.DIM)
		dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(dot)
		_step_dots.append(dot)

		var nm := UIStyle.make_label(STEP_NAMES[i], 11, UIStyle.DIM)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(nm)
		_step_names.append(nm)

	# Kotak tips
	var tip_panel := PanelContainer.new()
	tip_panel.add_theme_stylebox_override("panel",
		UIStyle.box(Color(0.05, 0.04, 0.03, 0.9), Color(0.35, 0.27, 0.17, 0.8), 1, 10, 14.0, 10.0))
	vbox.add_child(tip_panel)

	var tip_row := HBoxContainer.new()
	tip_row.add_theme_constant_override("separation", 10)
	tip_panel.add_child(tip_row)
	tip_row.add_child(UIStyle.make_label("💡", 18, UIStyle.GOLD))

	tip_lbl = UIStyle.make_label(SURVIVAL_TIPS[_tip_idx], 12, UIStyle.MOSS)
	tip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	tip_lbl.custom_minimum_size = Vector2(0, 34)
	tip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tip_row.add_child(tip_lbl)


func _current_step() -> int:
	match _stage:
		LoadStage.INIT_FRAME, LoadStage.PREWARM_ATLAS:
			return 0
		LoadStage.LOAD_WORLD_SCENE:
			return 1
		LoadStage.INSTANTIATE_WORLD:
			return 2
		LoadStage.GENERATE_CHUNKS:
			return 3
		_:
			return 4


func _update_steps() -> void:
	var cur: int = _current_step()
	var pulse: float = 0.65 + 0.35 * sin(_time * 6.0)
	for i in range(_step_dots.size()):
		if _stage == LoadStage.DONE or i < cur:
			_step_dots[i].text = "●"
			_step_dots[i].add_theme_color_override("font_color", UIStyle.GOLD)
			_step_names[i].add_theme_color_override("font_color", UIStyle.CREAM)
		elif i == cur:
			_step_dots[i].text = "◉"
			_step_dots[i].add_theme_color_override("font_color", Color(UIStyle.EMBER, pulse))
			_step_names[i].add_theme_color_override("font_color", UIStyle.GOLD)
		else:
			_step_dots[i].text = "○"
			_step_dots[i].add_theme_color_override("font_color", UIStyle.DIM)
			_step_names[i].add_theme_color_override("font_color", UIStyle.DIM)


func _show_next_tip() -> void:
	_tip_idx = (_tip_idx + 1) % SURVIVAL_TIPS.size()
	var tw := create_tween()
	tw.tween_property(tip_lbl, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func() -> void: tip_lbl.text = SURVIVAL_TIPS[_tip_idx])
	tw.tween_property(tip_lbl, "modulate:a", 1.0, 0.25)


func _process(delta: float) -> void:
	_time += delta

	# 1. Animasi karakter berjalan agar pemain tahu game aktif berjalan
	_anim_timer += delta
	if _anim_timer >= 0.16:
		_anim_timer = 0.0
		_anim_step = (_anim_step % 4) + 1
		if char_preview:
			char_preview.texture = PixelArtFactory.gambar_pemain(
				"samping", _anim_step, false, GameManager.current_era, GameManager.player_appearance
			)

	# 2. Ganti tips setiap 3.5 detik (dengan transisi fade)
	_tip_timer += delta
	if _tip_timer >= 3.5:
		_tip_timer = 0.0
		if tip_lbl:
			_show_next_tip()

	# 3. Haluskan gerakan progress bar
	_display_progress = move_toward(_display_progress, _progress_value, 140.0 * delta)
	if progress_bar:
		progress_bar.value = _display_progress
	if percent_lbl:
		percent_lbl.text = "%d%%" % int(round(_display_progress))

	# 4. Karakter berlari sepanjang jalur mengikuti progres
	if char_track and char_preview:
		var travel: float = maxf(0.0, char_track.size.x - char_preview.size.x)
		var bob: float = absf(sin(_time * 12.0)) * 3.0
		char_preview.position = Vector2(
			travel * clampf(_display_progress / 100.0, 0.0, 1.0),
			char_track.size.y - char_preview.size.y - bob
		)

	_update_steps()

	# 5. Eksekusi tahapan pemuatan bertahap per frame
	match _stage:
		LoadStage.INIT_FRAME:
			# Biarkan 1 frame ter-render penuh dulu sebelum membuat atlas tekstur
			status_lbl.text = "Melukis tekstur bioma & alam purba..."
			_progress_value = 10.0
			_stage = LoadStage.PREWARM_ATLAS

		LoadStage.PREWARM_ATLAS:
			BiomeArt.create_atlas()
			_progress_value = 25.0
			status_lbl.text = "Memuat struktur peta dunia & benua..."
			ResourceLoader.load_threaded_request(WORLD_SCENE_PATH)
			_stage = LoadStage.LOAD_WORLD_SCENE

		LoadStage.LOAD_WORLD_SCENE:
			if _prewarm_i < PixelArtFactory.HD_SPRITES.size() + PREWARM_BUILDINGS.size():
				var n: int = PixelArtFactory.HD_SPRITES.size()
				PixelArtFactory.get_sprite(PixelArtFactory.HD_SPRITES[_prewarm_i] if _prewarm_i < n else PREWARM_BUILDINGS[_prewarm_i - n])
				_prewarm_i += 1
				return
			var prog_arr: Array = []
			var st: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(WORLD_SCENE_PATH, prog_arr)
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				var p: float = float(prog_arr[0]) if not prog_arr.is_empty() else 0.5
				_progress_value = 25.0 + p * 25.0
			elif st == ResourceLoader.THREAD_LOAD_LOADED:
				_progress_value = 52.0
				status_lbl.text = "Membangun ekosistem & medan awal..."
				_stage = LoadStage.INSTANTIATE_WORLD
			else:
				# Fallback jika threaded load gagal
				_progress_value = 52.0
				_stage = LoadStage.INSTANTIATE_WORLD

		LoadStage.INSTANTIATE_WORLD:
			var packed := ResourceLoader.load_threaded_get(WORLD_SCENE_PATH) as PackedScene
			if not packed:
				packed = load(WORLD_SCENE_PATH) as PackedScene
			if packed:
				GameManager.defer_initial_chunks = true
				_spawned_world = packed.instantiate()
				var root: Window = get_tree().root
				reparent(root)
				root.add_child(_spawned_world)
				get_tree().current_scene = _spawned_world
			_progress_value = 58.0
			_stage = LoadStage.GENERATE_CHUNKS

		LoadStage.GENERATE_CHUNKS:
			var wm := get_tree().get_first_node_in_group("world_manager")
			if wm and wm.has_method("step_initial_chunk_generation"):
				# Generate 2 chunk per frame agar UI tetap 60 FPS mulus tanpa freeze
				var chunk_ratio: float = wm.step_initial_chunk_generation(2)
				_progress_value = 58.0 + chunk_ratio * 37.0
				var info: Vector2i = wm.get_initial_chunk_counts()
				status_lbl.text = "Membentuk wilayah, hutan & fauna (%d / %d chunk)..." % [info.x, info.y]
				if chunk_ratio >= 1.0:
					_stage = LoadStage.FINALIZE
			else:
				_progress_value = 95.0
				_stage = LoadStage.FINALIZE

		LoadStage.FINALIZE:
			var wm := get_tree().get_first_node_in_group("world_manager")
			if wm and wm.has_method("finalize_initial_world"):
				wm.finalize_initial_world()

			# Pastikan HUD terpasang pada World dan terlihat
			var active_hud: CanvasLayer = null
			for h in get_tree().get_nodes_in_group("hud"):
				if is_instance_valid(h) and not h.is_queued_for_deletion():
					active_hud = h as CanvasLayer
					break
			if not active_hud and is_instance_valid(_spawned_world):
				var hud_scene := load("res://scenes/ui/HUD.tscn") as PackedScene
				if hud_scene:
					active_hud = hud_scene.instantiate() as CanvasLayer
					_spawned_world.add_child(active_hud)
			if active_hud:
				active_hud.visible = true

			GameManager.defer_initial_chunks = false
			GameManager.is_in_world = true
			_progress_value = 100.0
			_display_progress = 100.0
			if progress_bar:
				progress_bar.value = 100.0
			if percent_lbl:
				percent_lbl.text = "100%"
			status_lbl.text = "Dunia siap dijelajahi!"
			_stage = LoadStage.DONE

			var tw := create_tween()
			tw.tween_interval(0.20)
			tw.tween_property(ui_root, "modulate:a", 0.0, 0.35)
			tw.tween_callback(queue_free)
