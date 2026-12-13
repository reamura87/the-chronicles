extends CharacterBody2D

const MOVE_SPEED: float = 138.0

# ---------- Integrasi Survival / Tech ----------
# Skala damage senjata ke HP fauna (tangan kosong = 1 x skala). Sesuaikan dengan HP fauna.
const WEAPON_DAMAGE_SCALE: float = 2.0
# Power dasar yang dikirim ke node gatherable (dibagi pengali waktu alat).
const GATHER_BASE_POWER: int = 20
# Jika script tech belum jadi Autoload, chief akan mencoba memuatnya dari salah satu path ini.
const TECH_SYSTEM_PATHS: Array[String] = [
	"res://autoload/survival_tech_system.gd", "res://scripts/survival_tech_system.gd",
	"res://survival_tech_system.gd", "res://systems/survival_tech_system.gd"
]
const TECH_UI_PATHS: Array[String] = [
	"res://ui/survival_tech_ui.gd", "res://autoload/survival_tech_ui.gd",
	"res://scripts/survival_tech_ui.gd", "res://survival_tech_ui.gd"
]
# HP dasar node panen (jika node tidak punya meta "hp") per jenis, sebelum dikali pengali waktu.
const BASE_NODE_HP := {
	"pohon": 3, "pohon_besar": 6, "batu_besar": 3, "batu_keras": 6,
	"berry": 2, "dahan": 1, "kerikil": 1
}

var sprite: Sprite2D
var arah_hadap: String = "bawah"
var fase_langkah: int = 0
var sedang_aksi: bool = false

var _anim_timer: float = 0.0
var _last_tex_key: String = ""
var _attack_cd: float = 0.0
var _invuln_timer: float = 0.0
var _hurt_flash_timer: float = 0.0
var _need_popup_cd: float = 0.0
var _action_used_tool: bool = false   # ayunan terakhir = panen (tampilkan alat), bukan serangan
var _factory_has_held: int = -1
## The ground work the action key does now ("" = the usual swing): TerrainEdits.KINDS,
## chosen with G (WORK_ORDER). Shown by a marker on the tile in front.
var _work_kind: String = ""
var _work_marker: Sprite2D = null
const WORK_ORDER: Array[String] = ["", "parit", "gundukan", "ladang", "bibit"]

static var _chief_tex_cache: Dictionary = {}

func _ready() -> void:
	add_to_group("player")
	y_sort_enabled = true
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 1
	collision_mask = 1

	for sig_name in ["era_upgraded", "era_changed"]:
		if GameManager.has_signal(sig_name):
			GameManager.connect(sig_name, _on_era_changed)

	if GameManager.has_signal("player_respawned"):
		GameManager.player_respawned.connect(_on_player_respawned)
	GameManager.bag_full.connect(_on_bag_full)

	var old_shadow := get_node_or_null("Shadow")
	if old_shadow:
		old_shadow.queue_free()

	sprite = get_node_or_null("Sprite2D") as Sprite2D
	if not sprite:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	# Drawn at PixelArtFactory.SKALA_DUNIA texels per world pixel: scale down, offset in texels.
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE / float(PixelArtFactory.SKALA_DUNIA)
	sprite.offset = Vector2(0, -27) * float(PixelArtFactory.SKALA_DUNIA)
	sprite.flip_h = false

	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if not col:
		col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		var circle := CircleShape2D.new()
		circle.radius = 10.0
		col.shape = circle
		add_child(col)

	var cam := get_node_or_null("Camera2D") as Camera2D
	if not cam:
		cam = Camera2D.new()
		cam.name = "Camera2D"
		cam.zoom = Vector2(2.0, 2.0)
		cam.position_smoothing_enabled = true
		cam.position_smoothing_speed = 8.0
		add_child(cam)
	cam.make_current()

	_update_visual()
	call_deferred("_ensure_tech_nodes")
	call_deferred("_check_tech_version")
	get_tree().create_timer(1.5).timeout.connect(_try_spawn_starter_forage.bind(0))

# ==============================================================================
# SURVIVAL / TECH: akses & pemasangan otomatis
# ==============================================================================
func _tech() -> Node:
	var n: Node = get_node_or_null("/root/SurvivalTechSystem")
	if n != null:
		return n
	return get_tree().get_first_node_in_group("survival_tech_system")

func _find_existing_path(paths: Array[String]) -> String:
	for p in paths:
		if ResourceLoader.exists(p):
			return p
	return ""

# Memastikan sistem tech & UI Crafting/Teknologi ada di dunia.
# Disarankan: daftarkan survival_tech_system.gd sebagai Autoload "SurvivalTechSystem".
func _ensure_tech_nodes() -> void:
	if _tech() == null:
		var sp: String = _find_existing_path(TECH_SYSTEM_PATHS)
		if sp != "":
			var node := Node.new()
			node.name = "SurvivalTechSystem"
			node.set_script(load(sp))
			get_tree().root.add_child(node)
			push_warning("SurvivalTechSystem dibuat otomatis oleh Chief. Lebih baik daftarkan sebagai Autoload.")
		else:
			push_warning("SurvivalTechSystem tidak ditemukan. Daftarkan sebagai Autoload atau sesuaikan TECH_SYSTEM_PATHS.")
			return
	if get_tree().get_first_node_in_group("survival_tech_ui") == null:
		var up: String = _find_existing_path(TECH_UI_PATHS)
		if up != "":
			var ui := CanvasLayer.new()
			ui.name = "SurvivalTechUI"
			ui.set_script(load(up))
			get_tree().current_scene.add_child(ui)
		else:
			push_warning("survival_tech_ui.gd tidak ditemukan. Sesuaikan TECH_UI_PATHS atau tambahkan manual ke scene dunia.")

# Fungsi yang dibutuhkan chief dari SurvivalTechSystem versi terbaru
const REQUIRED_TECH_METHODS: Array[String] = [
	"check_gather", "wear_tool_for", "get_tool_power", "cycle_weapon",
	"get_held_visual_key", "get_attack_damage", "use_weapon"
]

func _check_tech_version() -> void:
	var tech: Node = _tech()
	if tech == null:
		return
	var missing: Array[String] = []
	for m in REQUIRED_TECH_METHODS:
		if not tech.has_method(m):
			missing.append(m)
	if not missing.is_empty():
		push_error("survival_tech_system.gd versi LAMA - fungsi tidak ada: %s. Ganti dengan versi terbaru." % ", ".join(missing))
		_spawn_gather_popup("survival_tech_system.gd versi lama!\nGanti dengan versi terbaru.", global_position, Color("#f87171"), true)

# ---------- Dahan & kerikil awal: agar chief yang lemah bisa membuat alat pertama ----------
# Dicoba beberapa kali sampai chunk dunia termuat. Hanya untuk pemain yang belum punya alat
# dan belum meneliti teknologi apa pun.
func _try_spawn_starter_forage(attempt: int) -> void:
	if not is_inside_tree() or GameManager.is_dead:
		return
	var tech: Node = _tech()
	if tech != null:
		if tech.has_method("has_axe") and (tech.has_axe() or tech.has_pickaxe()):
			return
		if not tech.unlocked_techs.is_empty():
			return
	if GameManager.get_resource("kayu") >= 3 and GameManager.get_resource("batu") >= 2:
		return

	var template: Node = null
	var dahan_near: int = 0
	var kerikil_near: int = 0
	for g in get_tree().get_nodes_in_group("gatherable"):
		if not is_instance_valid(g) or g.is_queued_for_deletion():
			continue
		var rt: Variant = g.get("resource_type")
		if rt == null:
			continue
		if template == null:
			template = g
		if g.global_position.distance_to(global_position) <= 260.0:
			if str(rt) == "dahan":
				dahan_near += 1
			elif str(rt) == "kerikil":
				kerikil_near += 1

	if template == null:
		if attempt < 8:
			get_tree().create_timer(1.0).timeout.connect(_try_spawn_starter_forage.bind(attempt + 1))
		return

	var scr: Script = template.get_script()
	var parent: Node = get_parent()
	if scr == null or parent == null:
		return
	_spawn_forage_ring(parent, scr, "dahan", maxi(0, 6 - dahan_near))
	_spawn_forage_ring(parent, scr, "kerikil", maxi(0, 5 - kerikil_near))

func _spawn_forage_ring(parent: Node, scr: Script, kind: String, count: int) -> void:
	for i in range(count):
		var ang: float = randf() * TAU
		var dist: float = randf_range(46.0, 120.0)
		var item := StaticBody2D.new()
		item.set_script(scr)
		item.set("resource_type", kind)
		item.set_meta("is_spawned_debris", true)
		parent.add_child(item)
		item.global_position = global_position + Vector2(cos(ang), sin(ang)) * dist

func _is_tech_panel_open() -> bool:
	var ui: Node = get_tree().get_first_node_in_group("survival_tech_ui")
	return ui != null and ui.has_method("is_panel_open") and ui.is_panel_open()

# ==============================================================================
func _on_era_changed(_arg1 = null) -> void:
	_last_tex_key = ""
	_update_visual()

var _deposit_timer: float = 0.0
var _bag_full_cd: float = 0.0

## Standing near one of the player's storage places (a campfire, a tent, the granary, or
## the village) puts what they and the followers near carry into the village stock.
func _auto_deposit(delta: float) -> void:
	_bag_full_cd -= delta
	_deposit_timer -= delta
	if _deposit_timer > 0.0:
		return
	_deposit_timer = 0.8
	if GameManager.bag.is_empty() and not _band_carries():
		return
	var spot: Variant = GameManager.storage_near(global_position)
	if spot == null:
		return
	var moved: Dictionary = GameManager.deposit_bags(global_position)
	if moved.is_empty():
		return
	var parts: Array[String] = []
	for k in moved:
		parts.append("%d %s" % [int(moved[k]), GameManager.resource_name(str(k))])
	_spawn_gather_popup("Disimpan: " + ", ".join(parts), global_position + Vector2(0, -46), Color("#86efac"), true)


func _band_carries() -> bool:
	for n in GameManager.followers():
		if not GameManager.npc_bag(n).is_empty():
			return true
	return false


func _on_bag_full(_res_type: String, _lost: int) -> void:
	if _bag_full_cd > 0.0:
		return
	_bag_full_cd = 4.0
	_show_need_popup("Tas penuh! Simpan dulu di api unggun, tenda, atau desamu.")


## Picks the beast nearest [param at] (within 80 px) for the band to attack.
func _order_attack_at(at: Vector2) -> void:
	GameManager.band_target_mode = false
	var best: Node2D = null
	var best_d: float = 80.0
	for f in get_tree().get_nodes_in_group("fauna"):
		if not is_instance_valid(f) or f.is_queued_for_deletion() or not f.has_method("is_alive") or f.call("is_alive") != true:
			continue
		var d: float = (f as Node2D).global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = f
	if best == null:
		_show_need_popup("Tidak ada hewan di situ. Perintah dibatalkan.")
		GameManager.band_changed.emit()
		return
	var n: int = GameManager.order_attack(best)
	_spawn_gather_popup("%d pengikut menyerang!" % n if n > 0 else "Tak ada pengikut yang bisa menyerang.", best.global_position + Vector2(0, -40), Color("#fca5a5"))
	GameManager.band_changed.emit()


func _physics_process(delta: float) -> void:
	if GameManager.is_dead:
		velocity = Vector2.ZERO
		return

	if _attack_cd > 0.0:
		_attack_cd -= delta
	_auto_deposit(delta)
	_update_work_marker()
	if _need_popup_cd > 0.0:
		_need_popup_cd -= delta
	if _invuln_timer > 0.0:
		_invuln_timer -= delta
	if _hurt_flash_timer > 0.0:
		_hurt_flash_timer -= delta
		sprite.modulate = Color(1.0, 0.32, 0.32, 1.0)
	else:
		sprite.modulate = Color.WHITE

	var input_dir := Vector2.ZERO
	if Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A):
		input_dir.x -= 1.0
	if Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D):
		input_dir.x += 1.0
	if Input.is_action_pressed("ui_up") or Input.is_key_pressed(KEY_W):
		input_dir.y -= 1.0
	if Input.is_action_pressed("ui_down") or Input.is_key_pressed(KEY_S):
		input_dir.y += 1.0

	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()

	velocity = input_dir * MOVE_SPEED
	move_and_slide()

	if velocity.length() > 5.0:
		_update_direction(velocity)
		_anim_timer += delta
		if _anim_timer >= 0.16:
			_anim_timer = 0.0
			fase_langkah = (fase_langkah % 4) + 1
			if fase_langkah == 1 or fase_langkah == 3:
				_play_footstep_sfx()
	else:
		fase_langkah = 0

	_update_visual()

func _play_footstep_sfx() -> void:
	var am := get_tree().get_first_node_in_group("audio_manager")
	if not am:
		return
	var on_water: bool = false
	var wm := get_tree().get_first_node_in_group("world_manager")
	if is_instance_valid(wm):
		var tx: int = int(floor(global_position.x / 16.0))
		var ty: int = int(floor(global_position.y / 16.0))
		if "water_cells" in wm and wm.water_cells.has(Vector2i(tx, ty)):
			on_water = true
		elif wm.has_method("_classify_tile"):
			var code: int = int(wm._classify_tile(tx, ty))
			if code in [4, 5, 6, 11, 12, 13]:
				on_water = true
	if on_water:
		am.play_sfx("step_water", randf_range(0.92, 1.10), 2.5)
	else:
		am.play_sfx("step", randf_range(0.90, 1.12), 3.0)

func _update_direction(v: Vector2) -> void:
	if absf(v.x) > absf(v.y) * 1.35:
		arah_hadap = "samping"
		sprite.flip_h = (v.x < 0.0)
	elif v.y < 0.0:
		if absf(v.x) > 12.0:
			arah_hadap = "serong_atas"
			sprite.flip_h = (v.x < 0.0)
		else:
			arah_hadap = "atas"
			sprite.flip_h = false
	else:
		if absf(v.x) > 12.0:
			arah_hadap = "serong_bawah"
			sprite.flip_h = (v.x < 0.0)
		else:
			arah_hadap = "bawah"
			sprite.flip_h = false

# Apakah PixelArtFactory.gambar_pemain sudah diberi parameter ke-6 (item di tangan)?
func _factory_supports_held() -> bool:
	if _factory_has_held < 0:
		_factory_has_held = 0
		for m in PixelArtFactory.get_method_list():
			if m["name"] == "gambar_pemain" and m["args"].size() >= 6:
				_factory_has_held = 1
	return _factory_has_held == 1

# Kunci visual item yang dipegang, mis. "axe:batu", "spear:kayu" ("" = tangan kosong)
func _held_key() -> String:
	var tech: Node = _tech()
	if tech == null or not tech.has_method("get_held_visual_key"):
		return ""
	if sedang_aksi and _action_used_tool:
		return str(tech.get_held_visual_key(tech.equipped_tool))
	var w: String = str(tech.get_held_visual_key(tech.equipped_weapon))
	if w != "":
		return w
	return str(tech.get_held_visual_key(tech.equipped_tool))

func _update_visual() -> void:
	var held: String = _held_key() if _factory_supports_held() else ""
	var key: String = "%s_%d_%s_%d_%d_%s" % [
		arah_hadap,
		fase_langkah,
		str(sedang_aksi),
		GameManager.current_era,
		GameManager.player_appearance.hash(),
		held
	]
	if key == _last_tex_key and sprite.texture != null:
		return
	_last_tex_key = key

	if not _chief_tex_cache.has(key):
		var tex: Texture2D
		if _factory_supports_held():
			tex = PixelArtFactory.call("gambar_pemain", arah_hadap, fase_langkah, sedang_aksi,
				GameManager.current_era, GameManager.player_appearance, held)
		else:
			tex = PixelArtFactory.gambar_pemain(arah_hadap, fase_langkah, sedang_aksi,
				GameManager.current_era, GameManager.player_appearance)
		_chief_tex_cache[key] = tex
	sprite.texture = _chief_tex_cache[key]

func _unhandled_input(event: InputEvent) -> void:
	if GameManager.is_dead or GameManager.is_building_mode:
		return
	if _is_tech_panel_open():
		return   # panel Crafting/Teknologi terbuka: jangan menyerang

	# Picking a target for the band: the next click names it; right click or Esc cancels.
	if GameManager.band_target_mode:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_order_attack_at(get_global_mouse_position())
			else:
				GameManager.band_target_mode = false
				GameManager.band_changed.emit()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			GameManager.band_target_mode = false
			GameManager.band_changed.emit()
			get_viewport().set_input_as_handled()
			return

	var do_action: bool = false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_F]:
			do_action = true
		elif event.keycode == KEY_H:
			GameManager.eat_food_to_heal()
		elif event.keycode == KEY_G:
			_cycle_work()
		elif event.keycode == KEY_Q:
			var tech_q: Node = _tech()
			if tech_q != null and tech_q.has_method("cycle_weapon"):
				tech_q.cycle_weapon()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var click_world: Vector2 = get_global_mouse_position()
		# A click on a villager in talk reach is a talk/heal click (VillagerNPC handles it).
		# Further away the click is a swing toward them, so a distant villager can be struck.
		var npc_at: Node2D = _villager_at(click_world)
		if npc_at != null and npc_at.global_position.distance_to(global_position) <= 95.0:
			return
		var to_click: Vector2 = click_world - global_position
		if to_click.length() > 6.0 and to_click.length() <= 110.0:
			_update_direction(to_click)
			_update_visual()
		do_action = true
	if do_action and _attack_cd <= 0.0:
		if _work_kind != "":
			_work_ground_in_front()
		else:
			_perform_action_in_front()

## G: the next kind of ground work (WORK_ORDER), back to the usual swing after the last.
func _cycle_work() -> void:
	_work_kind = WORK_ORDER[(WORK_ORDER.find(_work_kind) + 1) % WORK_ORDER.size()]
	var own: Variant = Rulesets.rules().get("terrain_edits", {})
	var msg: String = "Kembali ke aksi biasa." if _work_kind == "" else "Mode garap: %s  [G ganti, Spasi kerjakan]" % str(TerrainEdits.def(_work_kind, own).get("label", _work_kind))
	GameManager.job_notice.emit(msg)
	_update_work_marker()

## The world tile centre in front of the player's feet.
func _work_target() -> Vector2:
	var p: Vector2 = global_position + _get_facing_vector() * 14.0
	return Vector2(floor(p.x / 16.0) * 16.0 + 8.0, floor(p.y / 16.0) * 16.0 + 8.0)

func _update_work_marker() -> void:
	if _work_kind == "":
		if _work_marker != null:
			_work_marker.visible = false
		return
	if _work_marker == null:
		_work_marker = Sprite2D.new()
		_work_marker.texture = TerrainEditArt.marker()
		_work_marker.scale = Vector2.ONE / float(TerrainEditArt.ART)
		_work_marker.top_level = true
		_work_marker.z_index = 5
		_work_marker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_work_marker)
	_work_marker.visible = true
	_work_marker.global_position = _work_target()
	_work_marker.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.008)

## Work the tile in front (WorldEnvironment.work_ground): dig, heap, till and sow, plant,
## or harvest a ripe field.
func _work_ground_in_front() -> void:
	_attack_cd = 0.55
	sedang_aksi = true
	_action_used_tool = true
	_update_visual()
	var world: Node = get_tree().get_first_node_in_group("world_manager")
	var target: Vector2 = _work_target()
	if world != null and world.has_method("work_ground"):
		var r: Dictionary = world.work_ground(target, _work_kind, GameManager.current_era)
		if int(r.get("food", 0)) > 0:
			GameManager.pick_up("makanan", int(r["food"]))
		# Digging a ditch turns up clay.
		if r.get("ok", false) and _work_kind == "parit":
			var clay: int = int(GameManager.inventory_rules()["dig_clay"])
			if clay > 0:
				GameManager.pick_up("tanah_liat", clay)
				r["msg"] = str(r.get("msg", "")) + "  +%d Tanah Liat" % clay
		_spawn_gather_popup(str(r.get("msg", "")), target + Vector2(0, -14), Color("#fef08a") if r.get("ok", false) else Color("#fca5a5"))
		var am := get_node_or_null("/root/AudioManager")
		if am and r.get("ok", false):
			am.play_sfx("swing", randf_range(0.8, 0.9), 0.8)
	get_tree().create_timer(0.25).timeout.connect(func() -> void:
		sedang_aksi = false
		_update_visual()
	)

## The villager whose click box holds world point [param p], or null. The NPC click box is
## a 32x54 rect centred 26 px above the villager's feet.
func _villager_at(p: Vector2) -> Node2D:
	for n in get_tree().get_nodes_in_group("npc"):
		if not (n is Node2D) or not is_instance_valid(n):
			continue
		var npc := n as Node2D
		if Rect2(npc.global_position + Vector2(-16, -53), Vector2(32, 54)).has_point(p):
			return npc
	return null


func _get_facing_vector() -> Vector2:
	match arah_hadap:
		"atas":
			return Vector2.UP
		"bawah":
			return Vector2.DOWN
		"samping":
			return Vector2.LEFT if sprite.flip_h else Vector2.RIGHT
		"serong_atas":
			return Vector2(-0.7, -0.7) if sprite.flip_h else Vector2(0.7, -0.7)
		"serong_bawah":
			return Vector2(-0.7, 0.7) if sprite.flip_h else Vector2(0.7, 0.7)
	return Vector2.DOWN

# ==============================================================================
# AKSI: serang fauna (pakai SENJATA) + panen (pakai ALAT, chief lemah tanpa alat)
# ==============================================================================
func _perform_action_in_front() -> void:
	_attack_cd = 0.38
	sedang_aksi = true
	_action_used_tool = false
	_update_visual()

	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.play_sfx("swing", randf_range(0.95, 1.06), 1.0)

	var tech: Node = _tech()
	var dir_vec: Vector2 = _get_facing_vector()

	# ---- Damage senjata (tangan kosong = lemah) ----
	var weapon_damage: int = 20
	var ranged: bool = false
	if tech != null and tech.has_method("get_attack_damage"):
		weapon_damage = maxi(1, int(round(float(tech.get_attack_damage()) * WEAPON_DAMAGE_SCALE)))
		ranged = tech.is_weapon_ranged()
	else:
		var era_powers: Array[int] = [20, 30, 45, 65]   # perilaku lama jika tech system tidak ada
		weapon_damage = era_powers[clampi(GameManager.current_era, 0, era_powers.size() - 1)]

	var reach: float = 64.0 if ranged else 24.0
	var hit_radius: float = 60.0 if ranged else 46.0
	var hit_center: Vector2 = global_position + dir_vec * reach
	if ranged:
		_spawn_arrow_fx(dir_vec)

	var fauna_hits: int = 0
	for f in get_tree().get_nodes_in_group("fauna"):
		if is_instance_valid(f) and not f.is_queued_for_deletion():
			var near_front: bool = f.global_position.distance_to(hit_center) <= hit_radius
			var near_self: bool = (not ranged) and f.global_position.distance_to(global_position) <= 34.0
			if near_front or near_self:
				if f.has_method("take_damage"):
					f.take_damage(weapon_damage, global_position)
					fauna_hits += 1
	var npc_hits: int = _hit_villagers(weapon_damage, hit_center, hit_radius, ranged)
	if (fauna_hits > 0 or npc_hits > 0) and tech != null and tech.has_method("use_weapon"):
		tech.use_weapon()   # senjata aus 1x per ayunan yang mengenai

	# ---- Panen ----
	var gather_center: Vector2 = global_position + dir_vec * 24.0
	var harvested_targets: Array[Node] = []
	for res in get_tree().get_nodes_in_group("gatherable"):
		if not is_instance_valid(res) or res.is_queued_for_deletion():
			continue
		var dist_front: float = res.global_position.distance_to(gather_center)
		var dist_self: float = res.global_position.distance_to(global_position)
		if dist_front <= 52.0 or dist_self <= 38.0:
			harvested_targets.append(res)

	for child in get_children():
		if child is Area2D:
			for body in child.get_overlapping_bodies():
				if is_instance_valid(body) and body.is_in_group("gatherable") and not harvested_targets.has(body):
					harvested_targets.append(body)
			for area in child.get_overlapping_areas():
				if is_instance_valid(area) and area.is_in_group("gatherable") and not harvested_targets.has(area):
					harvested_targets.append(area)

	for target in harvested_targets:
		_harvest_target(target)

	# Ayunan panen -> tampilkan alat di tangan; ayunan serang -> tampilkan senjata
	_action_used_tool = (fauna_hits == 0 and npc_hits == 0 and not harvested_targets.is_empty())
	_update_visual()

	get_tree().create_timer(0.22).timeout.connect(func() -> void:
		sedang_aksi = false
		_update_visual()
	)

## Story-013: one swing hits every villager in front of the player, on the same reach as
## fauna (a thrown weapon reaches too). Returns how many were hit. A villager already
## wounded is finished off by the blow.
func _hit_villagers(damage: int, center: Vector2, radius: float, ranged: bool) -> int:
	var hits: int = 0
	for n in get_tree().get_nodes_in_group("npc"):
		if not (n is Node2D) or not is_instance_valid(n) or n.is_queued_for_deletion():
			continue
		var npc := n as Node2D
		if npc.call("can_be_targeted") != true or not GameManager.may_strike(npc):
			continue
		var near_front: bool = npc.global_position.distance_to(center) <= radius
		var near_self: bool = (not ranged) and npc.global_position.distance_to(global_position) <= 34.0
		if near_front or near_self:
			npc.take_damage(damage, global_position)
			hits += 1
	return hits

# ---------- Klasifikasi jenis node panen ----------
func _has_any(t: String, words: Array) -> bool:
	for w in words:
		if str(w) in t:
			return true
	return false

func _raw_type_of(res: Node) -> String:
	for prop in ["resource_type", "jenis", "type", "item_type", "drop_type"]:
		if res.get(prop) != null and str(res.get(prop)) != "":
			return str(res.get(prop)).to_lower()
		if res.has_meta(prop):
			return str(res.get_meta(prop)).to_lower()
	return res.name.to_lower()

# Bisa dipaksa dari node: set property/meta "gather_kind" =
# berry | dahan | kerikil | pohon | pohon_besar | batu_besar | batu_keras
func _classify_gather_kind(res: Node) -> String:
	if res.get("gather_kind") != null and str(res.get("gather_kind")) != "":
		return str(res.get("gather_kind"))
	if res.has_meta("gather_kind"):
		return str(res.get_meta("gather_kind"))
	var t: String = _raw_type_of(res)
	if _has_any(t, ["berry", "semak", "bush", "makanan", "food"]):
		return "berry"
	if _has_any(t, ["dahan", "ranting", "branch", "stick", "twig"]):
		return "dahan"
	if _has_any(t, ["kerikil", "pebble", "gravel"]):
		return "kerikil"
	if _has_any(t, ["batu", "rock", "stone", "boulder"]):
		return "batu_keras" if _has_any(t, ["keras", "hard", "ore", "bijih", "granit", "granite"]) else "batu_besar"
	if _has_any(t, ["pohon", "tree", "kayu", "wood", "log", "trunk", "batang"]):
		return "pohon_besar" if _has_any(t, ["besar", "large", "big", "giant", "raksasa"]) else "pohon"
	return ""   # tidak dikenal: perilaku lama (tanpa batasan alat)

func _harvest_target(res: Node) -> void:
	var tech: Node = _tech()
	# Node panen milik game (resource_node.gd) mengurus syarat alat, aus alat & hasilnya sendiri.
	if res.has_method("harvest"):
		res.call("harvest", GATHER_BASE_POWER)
		return
	var kind: String = _classify_gather_kind(res)
	var eff_power: int = GATHER_BASE_POWER
	var chk: Dictionary = {}

	if tech != null and kind != "" and tech.has_method("check_gather"):
		chk = tech.check_gather(kind)
		if not chk["ok"]:
			_show_need_popup(str(chk["reason"]))
			return
		eff_power = maxi(1, int(round(float(GATHER_BASE_POWER) / float(chk["time_mult"]))))
		if str(chk["tool_id"]) != "" and tech.has_method("wear_tool_for"):
			tech.wear_tool_for(kind)   # alat aus 1x per ayunan

	_trigger_gatherable(res, eff_power, kind, chk)

func _trigger_gatherable(res: Node, power: int, kind: String, chk: Dictionary) -> void:
	var candidate_methods: Array[String] = [
		"gather", "harvest", "collect", "mine", "chop",
		"hit", "damage", "take_damage", "interact", "use",
		"panen", "tebang", "tambang", "pukul", "ambil", "serang", "on_hit"
	]

	var method_arg_counts: Dictionary = {}
	for m in res.get_method_list():
		method_arg_counts[m["name"]] = m["args"].size()

	for m_name in candidate_methods:
		if method_arg_counts.has(m_name):
			var argc: int = int(method_arg_counts[m_name])
			if argc == 0:
				res.call(m_name)
			elif argc == 1:
				if m_name in ["interact", "use"]:
					res.call(m_name, self)
				else:
					res.call(m_name, power)
			else:
				res.call(m_name, power, global_position)
			return

	_fallback_harvest_node(res, power, kind, chk)

func _fallback_harvest_node(res: Node, power: int, kind: String, chk: Dictionary) -> void:
	var raw_type: String = _raw_type_of(res)

	var res_key: String = "kayu"
	var label_nama: String = "Kayu"
	if chk.has("resource") and str(chk["resource"]) != "":
		res_key = str(chk["resource"])
		label_nama = res_key.capitalize()
	elif "batu" in raw_type or "rock" in raw_type or "stone" in raw_type:
		res_key = "batu"
		label_nama = "Batu"
	elif "berry" in raw_type or "semak" in raw_type or "bush" in raw_type or "makanan" in raw_type or "food" in raw_type:
		res_key = "makanan"
		label_nama = "Makanan"

	var am := get_tree().get_first_node_in_group("audio_manager")
	if am:
		if res_key == "batu":
			am.play_sfx("mine_hit", randf_range(0.93, 1.07), 3.0)
		elif res_key == "makanan":
			am.play_sfx("forage", randf_range(0.95, 1.10), 2.5)
		else:
			am.play_sfx("chop_hit", randf_range(0.92, 1.08), 3.5)

	if res is Node2D:
		var orig_x: float = res.position.x
		var tw := res.create_tween()
		tw.tween_property(res, "position:x", orig_x + 3.0, 0.05)
		tw.tween_property(res, "position:x", orig_x - 3.0, 0.05)
		tw.tween_property(res, "position:x", orig_x, 0.05)

	var pos: Vector2 = res.global_position if res is Node2D else global_position

	if kind == "" or chk.is_empty():
		# Perilaku lama: hasil kecil tiap pukulan
		var gain: int = GameManager.skilled_yield(res_key, maxi(1, int(round(float(power) / 20.0))), "pungut")
		GameManager.pick_up(res_key, gain)
		_spawn_gather_popup("+%d %s" % [gain, label_nama], pos)
		var old_hp: int = int(res.get_meta("hp", 3)) - 1
		if old_hp <= 0:
			res.queue_free()
		else:
			res.set_meta("hp", old_hp)
		return

	# Perilaku baru: jumlah pukulan bergantung kekerasan material vs kekuatan alat;
	# hasil diberikan saat node habis.
	if not res.has_meta("hp"):
		var base_hp: int = int(BASE_NODE_HP.get(kind, 3))
		res.set_meta("hp", maxi(1, int(round(float(base_hp) * float(chk["time_mult"])))))
	var hp: int = int(res.get_meta("hp")) - 1
	if hp <= 0:
		var amount: int = GameManager.skilled_yield(res_key, maxi(1, int(chk["amount"])), "pungut")
		GameManager.pick_up(res_key, amount)
		_spawn_gather_popup("+%d %s" % [amount, label_nama], pos)
		res.queue_free()
	else:
		res.set_meta("hp", hp)

# ---------- Popup & efek ----------
func _show_need_popup(msg: String) -> void:
	if _need_popup_cd > 0.0:
		return
	_need_popup_cd = 1.3
	_spawn_gather_popup(msg, global_position + Vector2(0.0, -4.0), Color("#fbbf24"), true)

func _spawn_gather_popup(txt: String, pos: Vector2, color: Color = Color("#fef08a"), wrap: bool = false) -> void:
	var root: Node = get_tree().current_scene
	if not root:
		return
	var lbl := Label.new()
	lbl.text = txt
	lbl.z_index = 35
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	lbl.add_theme_constant_override("outline_size", 3)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(150.0, 0.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.global_position = pos + Vector2(-75.0, -64.0)
	else:
		lbl.global_position = pos + Vector2(-32.0, -36.0)
	root.add_child(lbl)

	var tw := lbl.create_tween()
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y - 22.0, 0.9 if wrap else 0.75)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.9 if wrap else 0.75)
	tw.tween_callback(lbl.queue_free)

func _spawn_arrow_fx(dir: Vector2) -> void:
	var root: Node = get_tree().current_scene
	if not root:
		return
	var ln := Line2D.new()
	ln.width = 2.0
	ln.default_color = Color("#e8d5b5")
	ln.points = PackedVector2Array([Vector2.ZERO, dir * 9.0])
	ln.z_index = 34
	root.add_child(ln)
	ln.global_position = global_position + Vector2(0.0, -14.0) + dir * 10.0
	var tw := ln.create_tween()
	tw.tween_property(ln, "global_position", ln.global_position + dir * 90.0, 0.18)
	tw.parallel().tween_property(ln, "modulate:a", 0.0, 0.18)
	tw.tween_callback(ln.queue_free)

# ==============================================================================
func take_damage(amount: int, source_pos: Vector2) -> void:
	if GameManager.is_dead or _invuln_timer > 0.0:
		return
	_invuln_timer = 0.65
	_hurt_flash_timer = 0.22
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.play_sfx("hurt", randf_range(0.94, 1.06), 2.5)
	velocity = (global_position - source_pos).normalized() * 170.0
	move_and_slide()
	GameManager.take_player_damage(amount)   # pelindung mengurangi damage di sini

func _on_player_respawned() -> void:
	var target_spawn: Vector2 = GameManager.get_respawn_position()
	global_position = target_spawn
	_invuln_timer = 2.0
	_hurt_flash_timer = 0.0
	sprite.modulate = Color.WHITE
	var wm := get_tree().get_first_node_in_group("world_manager")
	if wm and wm.has_method("_update_chunks_around"):
		wm._update_chunks_around(target_spawn)

# ==============================================================================
# PATCH SCRIPT CHIEF (CharacterBody2D): naik tangga & berdiri di dek bangunan
# Semua potongan ada di LEVEL KELAS (di luar fungsi apa pun), kecuali edit [C].
# ==============================================================================

# [A] Tempel di bagian variabel, tepat di bawah baris:  static var _chief_tex_cache: Dictionary = {}
var elevation: float = 0.0
var _deck_buildings: Array = []

# [B] Tempel di mana saja di level kelas (misalnya di akhir file):
## Dipanggil bangunan ber-tangga. h = tinggi (px) di atas tanah; raised = tampil di atas lapisan dasar bangunan.
func set_elevation(h: float, raised: bool = false) -> void:
	if h <= 0.01:
		elevation = lerpf(elevation, 0.0, 0.5)
		if elevation < 0.3:
			elevation = 0.0
	else:
		elevation = lerpf(elevation, h, 0.4)
		if absf(elevation - h) < 0.3:
			elevation = h
	if sprite:
		sprite.position.y = -elevation
	z_index = 4 if (raised or elevation > 0.5) else 0

## Di atas dek: abaikan tabrakan dengan tubuh bangunan itu, patuhi pagar dek (layer fisika 2).
func enter_deck(b: Node) -> void:
	if not _deck_buildings.has(b):
		_deck_buildings.append(b)
	if b is CollisionObject2D:
		add_collision_exception_with(b)
	collision_mask |= 2

func leave_deck(b: Node) -> void:
	_deck_buildings.erase(b)
	if is_instance_valid(b) and b is CollisionObject2D:
		remove_collision_exception_with(b)
	if _deck_buildings.is_empty():
		collision_mask &= ~2

func reset_elevation() -> void:
	for b in _deck_buildings.duplicate():
		leave_deck(b)
	elevation = 0.0
	if sprite:
		sprite.position.y = 0.0
	z_index = 0

# [C] Di fungsi _on_player_respawned(), tambahkan SATU baris ini sebagai baris pertama isi fungsi:
#	reset_elevation()
