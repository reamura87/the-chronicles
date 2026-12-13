extends CanvasLayer
## The loading screen shown between the main menu and the game world. Each frame it does one step of
## loading: builds the texture atlas, pre-builds HD sprites, loads World.tscn on a thread, instances it,
## generates the first map chunks a couple per frame, then finalizes (HUD, flags) and fades out.
## The card shows the world info, a running character, a progress bar, step dots and rotating tips.
##
## Runs as: scene scenes/ui/LoadingScreen.tscn (a CanvasLayer at layer 100); it moves itself to the
##          tree root and frees itself when the world is ready.
## Uses: GameManager (world_name, player_name, world_seed, is_in_world, defer_initial_chunks, era, appearance),
##       Rulesets (world name), PixelArtFactory (character frames, HD sprites), BiomeArt (terrain atlas),
##       world manager node in group "world_manager" (step_initial_chunk_generation, finalize_initial_world),
##       UIStyle.gd and AmbientBackground.gd (look).
## Used by: MainMenu.gd and hud.gd (change to this scene when the player starts or loads a game).
## Add here: new loading steps, tips, or loading-screen visuals.
## Not here: the main menu -> MainMenu.gd; world generation itself -> scenes/world (WorldManager) and WorldGen.

## The game world scene that gets loaded and instanced.
const WORLD_SCENE_PATH: String = "res://scenes/world/World.tscn"

## Set to true if the side-view character sprite faces LEFT instead of right.
const FLIP_CHAR: bool = false

## Loading steps, run in order by _process(); DONE means the screen is fading out.
enum LoadStage {
	INIT_FRAME,
	PREWARM_ATLAS,
	LOAD_WORLD_SCENE,
	INSTANTIATE_WORLD,
	GENERATE_CHUNKS,
	FINALIZE,
	DONE
}

## Player-facing tips shown one at a time under the progress bar.
const SURVIVAL_TIPS: Array[String] = [
	"Tips: Dekati Tenda Purba dan tekan [E] untuk mengklaimnya sebagai titik respawn.",
	"Tips: Tekan [H] atau tombol Makan di sub-header untuk memakan daging dan memulihkan darah.",
	"Tips: Tekan [Spasi], [F], atau Klik Kiri untuk berburu fauna dan melawan predator.",
	"Tips: Waspadai Babi Hutan, Serigala Purba, dan Harimau Gigi Pedang di hutan & dataran tinggi!",
	"Tips: Tekan [B] untuk membuka Build Mode. Bangunan hanya bisa diletakkan di tanah datar yang aman.",
	"Tips: Permainan otomatis tersimpan ke file Autosave setiap 5 menit bermain dan saat keluar game."
]

## Labels of the five step dots (see [method _current_step]).
const STEP_NAMES: Array[String] = ["Tekstur", "Peta", "Ekosistem", "Wilayah", "Siap"]

## Current loading step.
var _stage: LoadStage = LoadStage.INIT_FRAME
## HD buildings every starting village shows (built during loading, not on first sight).
const PREWARM_BUILDINGS: Array[String] = [
	"tenda_purba", "api_unggun_0", "api_unggun_1", "api_unggun_2", "api_unggun_3", "api_unggun_4", "api_unggun_5"
]
## Next HD nature sprite to build while the world scene loads (one per frame, so no long freeze).
var _prewarm_i: int = 0
## Target progress 0..100 set by the loading steps.
var _progress_value: float = 0.0
## Progress 0..100 actually shown; eases toward [member _progress_value].
var _display_progress: float = 0.0
## Seconds since the running character last changed frame.
var _anim_timer: float = 0.0
## Current frame (1..4) of the running character.
var _anim_step: int = 1
## Seconds since the tip last changed.
var _tip_timer: float = 0.0
## Index into [constant SURVIVAL_TIPS] of the tip on screen.
var _tip_idx: int = 0
## The world instance created in the INSTANTIATE_WORLD step.
var _spawned_world: Node = null
## Total seconds on this screen, drives the bobbing and the pulsing step dot.
var _time: float = 0.0

## Root of the loading UI; fades in at start and out at the end.
var ui_root: Control
## The running character image.
var char_preview: TextureRect
## Strip the character runs along; its width maps to 0..100% progress.
var char_track: Control
## Unused label slot (the world info is shown as pills instead).
var world_info_lbl: Label
## Text of what is being loaded right now.
var status_lbl: Label
## Progress percentage text.
var percent_lbl: Label
## The custom progress bar.
var progress_bar: FancyBar
## The tip text label.
var tip_lbl: Label

## One dot label per step, filled in as steps finish.
var _step_dots: Array[Label] = []
## One name label per step, under the dots.
var _step_names: Array[Label] = []


## Gradient progress bar with a moving shine and a glowing flame head, drawn in code.
class FancyBar extends Control:
	## Fill amount, 0..100.
	var value: float = 0.0   # 0..100
	## Animation clock in seconds for the moving shine.
	var t: float = 0.0

	## Advances the shine clock and redraws.
	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	## Draws the frame, gradient fill, shine, flame head and 10% tick marks.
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
			# Moving shine band.
			var sx: float = fmod(t * 140.0, w + 60.0) - 30.0
			var lo: float = maxf(sx, 0.0)
			var hi: float = minf(sx + 18.0, w)
			if hi > lo:
				draw_rect(Rect2(2.0 + lo, 2, hi - lo, h), Color(1, 1, 1, 0.22))
			# Glowing flame head at the end of the fill.
			var head := Vector2(2.0 + w, size.y * 0.5)
			draw_circle(head, size.y * 1.3, Color(1.0, 0.65, 0.15, 0.18))
			draw_circle(head, size.y * 0.7, Color(1.0, 0.85, 0.4, 0.45))
		# Tick marks every 10%.
		for i in range(1, 10):
			var x: float = size.x * float(i) / 10.0
			draw_line(Vector2(x, 2), Vector2(x, size.y - 2), Color(0, 0, 0, 0.28), 1.0)
		draw_rect(full, Color("#6b4a2a"), false, 2.0)


## Puts the screen on top (layer 100), marks the game as not in-world yet, picks a random first tip, builds the UI and fades it in.
func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameManager.is_in_world = false
	_tip_idx = randi() % SURVIVAL_TIPS.size()
	_build_loading_ui()

	ui_root.modulate.a = 0.0
	create_tween().tween_property(ui_root, "modulate:a", 1.0, 0.4)


## Creates the whole loading card: ambient backdrop, title, world info pills, running-character track, progress bar, status line, step dots and tip box.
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

	# Title and subtitle.
	var title_lbl := UIStyle.make_label("" + GameManager.GAME_TITLE.to_upper(), 26, UIStyle.GOLD)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_color_override("font_outline_color", Color("#3b1d05"))
	title_lbl.add_theme_constant_override("outline_size", 6)
	vbox.add_child(title_lbl)

	var sub_lbl := UIStyle.make_label("Memasuki dunia %s..." % Rulesets.info.get("name", "Nusantara Purba"), 13, UIStyle.MUTED)
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub_lbl)

	# World info shown as pills: world name, player name, seed.
	var pills := HFlowContainer.new()
	pills.alignment = FlowContainer.ALIGNMENT_CENTER
	pills.add_theme_constant_override("h_separation", 8)
	vbox.add_child(pills)
	pills.add_child(UIStyle.pill("%s" % GameManager.world_name, UIStyle.GOLD))
	pills.add_child(UIStyle.pill("%s" % GameManager.player_name, UIStyle.SKY))
	pills.add_child(UIStyle.pill("Seed %d" % GameManager.world_seed, UIStyle.MOSS))

	vbox.add_child(UIStyle.divider())

	# Track where the character runs along with the progress.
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

	# Progress bar.
	progress_bar = FancyBar.new()
	progress_bar.custom_minimum_size = Vector2(0, 18)
	vbox.add_child(progress_bar)

	# Status text and percentage.
	var stat_row := HBoxContainer.new()
	vbox.add_child(stat_row)

	status_lbl = UIStyle.make_label("Menyiapkan layar pemuatan...", 13, UIStyle.CREAM)
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_row.add_child(status_lbl)

	percent_lbl = UIStyle.make_label("0%", 15, UIStyle.GOLD)
	stat_row.add_child(percent_lbl)

	# Step markers (dot + name per step).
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

	# Tip box.
	var tip_panel := PanelContainer.new()
	tip_panel.add_theme_stylebox_override("panel",
		UIStyle.box(Color(0.05, 0.04, 0.03, 0.9), Color(0.35, 0.27, 0.17, 0.8), 1, 10, 14.0, 10.0))
	vbox.add_child(tip_panel)

	var tip_row := HBoxContainer.new()
	tip_row.add_theme_constant_override("separation", 10)
	tip_panel.add_child(tip_row)

	tip_lbl = UIStyle.make_label(SURVIVAL_TIPS[_tip_idx], 12, UIStyle.MOSS)
	tip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	tip_lbl.custom_minimum_size = Vector2(0, 34)
	tip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tip_row.add_child(tip_lbl)


## Maps the loading stage to the index (0..4) of the step dot that is active.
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


## Colours each step dot: finished = filled gold, current = pulsing ember, upcoming = dim.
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


## Fades the tip out, swaps in the next one, and fades it back in.
func _show_next_tip() -> void:
	_tip_idx = (_tip_idx + 1) % SURVIVAL_TIPS.size()
	var tw := create_tween()
	tw.tween_property(tip_lbl, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func() -> void: tip_lbl.text = SURVIVAL_TIPS[_tip_idx])
	tw.tween_property(tip_lbl, "modulate:a", 1.0, 0.25)


## Every frame: animates the character, tips, progress bar and step dots, then performs one loading step (match on [member _stage]).
## Steps: INIT_FRAME (let one frame render) -> PREWARM_ATLAS (BiomeArt atlas, start threaded load of World.tscn)
## -> LOAD_WORLD_SCENE (pre-build HD sprites one per frame, poll the thread) -> INSTANTIATE_WORLD (add world to the root)
## -> GENERATE_CHUNKS (2 chunks per frame) -> FINALIZE (make sure a HUD exists, enable play, fade out).
func _process(delta: float) -> void:
	_time += delta

	# 1. Running-character animation, so the player sees the game is alive.
	_anim_timer += delta
	if _anim_timer >= 0.16:
		_anim_timer = 0.0
		_anim_step = (_anim_step % 4) + 1
		if char_preview:
			char_preview.texture = PixelArtFactory.gambar_pemain(
				"samping", _anim_step, false, GameManager.current_era, GameManager.player_appearance
			)

	# 2. Change tip every 3.5 seconds with a fade.
	_tip_timer += delta
	if _tip_timer >= 3.5:
		_tip_timer = 0.0
		if tip_lbl:
			_show_next_tip()

	# 3. Ease the progress bar toward its target.
	_display_progress = move_toward(_display_progress, _progress_value, 140.0 * delta)
	if progress_bar:
		progress_bar.value = _display_progress
	if percent_lbl:
		percent_lbl.text = "%d%%" % int(round(_display_progress))

	# 4. Move the character along the track to match progress, with a small bob.
	if char_track and char_preview:
		var travel: float = maxf(0.0, char_track.size.x - char_preview.size.x)
		var bob: float = absf(sin(_time * 12.0)) * 3.0
		char_preview.position = Vector2(
			travel * clampf(_display_progress / 100.0, 0.0, 1.0),
			char_track.size.y - char_preview.size.y - bob
		)

	_update_steps()

	# 5. Run one loading step per frame.
	match _stage:
		LoadStage.INIT_FRAME:
			# Let one frame render fully before building the texture atlas.
			status_lbl.text = "Melukis tekstur bioma & alam purba..."
			_progress_value = 10.0
			_stage = LoadStage.PREWARM_ATLAS

		LoadStage.PREWARM_ATLAS:
			# -> BiomeArt: builds the terrain texture atlas.
			BiomeArt.create_atlas()
			_progress_value = 25.0
			status_lbl.text = "Memuat struktur peta dunia & benua..."
			ResourceLoader.load_threaded_request(WORLD_SCENE_PATH)
			_stage = LoadStage.LOAD_WORLD_SCENE

		LoadStage.LOAD_WORLD_SCENE:
			# Pre-build one HD sprite per frame (PixelArtFactory caches it) so there is no freeze on first sight.
			if _prewarm_i < PixelArtFactory.HD_SPRITES.size() + PREWARM_BUILDINGS.size():
				var n: int = PixelArtFactory.HD_SPRITES.size()
				PixelArtFactory.get_sprite(PixelArtFactory.HD_SPRITES[_prewarm_i] if _prewarm_i < n else PREWARM_BUILDINGS[_prewarm_i - n])
				_prewarm_i += 1
				return
			# Poll the threaded load; progress maps to 25..50%.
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
				# Threaded load failed: carry on, INSTANTIATE_WORLD will load it synchronously.
				_progress_value = 52.0
				_stage = LoadStage.INSTANTIATE_WORLD

		LoadStage.INSTANTIATE_WORLD:
			# Instance the world, move this layer to the root so it survives the scene change, and make the world the current scene.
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
			# -> world manager (group "world_manager"): generates a few of the starting map chunks per call.
			var wm := get_tree().get_first_node_in_group("world_manager")
			if wm and wm.has_method("step_initial_chunk_generation"):
				# 2 chunks per frame keeps the UI smooth.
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
			# -> world manager: final world setup after all chunks exist.
			var wm := get_tree().get_first_node_in_group("world_manager")
			if wm and wm.has_method("finalize_initial_world"):
				wm.finalize_initial_world()

			# Make sure a HUD is attached to the world and visible.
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

			# Loading is over: let the game run, then fade this screen out and free it.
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
