extends StaticBody2D

@export var building_id: String = "tenda_purba"

var sprite: Sprite2D
var collision: CollisionShape2D
var anim_frames: Array[Texture2D] = []
var anim_index: int = 0
var anim_timer: float = 0.0
var xray_mat: ShaderMaterial
var claim_prompt_lbl: Label
var home_badge_lbl: Label
var _is_player_near_tent: bool = false

# Ukuran collision (px) bangunan yang dibuka teknologi. Id yang tidak tercantum memakai 40x22.
const BUILDING_SHAPES := {
	"rumah_purba": Vector2(40, 20),
	"gubuk_kayu": Vector2(40, 22),
	"rumah_panggung": Vector2(46, 20),
	"rumah_batu": Vector2(52, 24),
	"lumbung_desa": Vector2(56, 24),
	"bengkel_perunggu": Vector2(40, 22),
	"bengkel_batu_hitam": Vector2(40, 22),
	"rumah_joglo": Vector2(84, 28),
	"rumah_bangsawan": Vector2(72, 28),
	"benteng_desa": Vector2(92, 30)
}

const BUILDING_XRAY_SHADER := """
shader_type canvas_item;

uniform vec2 tex_size = vec2(176.0, 144.0);
uniform vec2 hole_center_px = vec2(-999.0, -999.0);
uniform float hole_radius = 44.0;
uniform float active = 0.0;

void fragment() {
	vec4 tex_col = texture(TEXTURE, UV);
	if (active > 0.5 && tex_col.a > 0.05) {
		vec2 px_pos = UV * tex_size;
		vec2 diff = (px_pos - hole_center_px) * vec2(1.0, 0.82);
		float dist = length(diff);
		float mask = smoothstep(hole_radius * 0.55, hole_radius, dist);
		float dither = mod(floor(px_pos.x) + floor(px_pos.y), 2.0) * 0.08;
		tex_col.a *= clamp(mix(0.24, 1.0, mask) + (1.0 - mask) * dither, 0.22, 1.0);
	}
	COLOR = tex_col;
}
"""
var _cached_player: Node2D

func _ready() -> void:
	add_to_group("buildings")

	sprite = get_node_or_null("Sprite2D")
	if not sprite:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	if sprite and sprite.texture == null:
		sprite.texture = PixelArtFactory.get_sprite("tenda_purba")
	# Tint hangat hanya untuk tenda; bangunan lain memakai warna aslinya
	if building_id == "tenda_purba":
		sprite.modulate = Color(0.92, 0.85, 0.72, 1.0)

	if building_id == "tenda_purba":
		home_badge_lbl = Label.new()
		home_badge_lbl.text = "🏠 Tempat Tinggal"
		home_badge_lbl.position = Vector2(-52, -138)
		home_badge_lbl.add_theme_font_size_override("font_size", 11)
		home_badge_lbl.add_theme_color_override("font_color", Color("#fde047"))
		home_badge_lbl.visible = GameManager.is_claimed_home_tent(global_position)
		add_child(home_badge_lbl)

		claim_prompt_lbl = Label.new()
		claim_prompt_lbl.text = "[E] Klaim Tempat Tinggal"
		claim_prompt_lbl.position = Vector2(-68, -154)
		claim_prompt_lbl.add_theme_font_size_override("font_size", 11)
		claim_prompt_lbl.add_theme_color_override("font_color", Color("#86efac"))
		claim_prompt_lbl.visible = false
		add_child(claim_prompt_lbl)

		if GameManager.has_signal("home_tent_changed"):
			GameManager.home_tent_changed.connect(_on_home_tent_changed)

	collision = get_node_or_null("CollisionShape2D")
	if not collision:
		collision = CollisionShape2D.new()
		collision.name = "CollisionShape2D"
		add_child(collision)

	_setup_building_visuals()

func _setup_building_visuals() -> void:
	var shape := RectangleShape2D.new()

	if building_id == "api_unggun":
		anim_frames = PixelArtFactory.get_campfire_frames()
		sprite.texture = anim_frames[0]
		sprite.offset = Vector2(0, -18)
		shape.size = Vector2(36, 18)
		collision.position = Vector2(0, -2)
		collision.shape = shape
		set_process(true)
	else:
		sprite.texture = PixelArtFactory.get_sprite(building_id)
		if sprite.texture:
			var th: float = float(sprite.texture.get_height())
			var bottom_pad: float = 16.0 if building_id == "tenda_purba" else 8.0
			sprite.offset = Vector2(0, -th * 0.5 + bottom_pad)

		if building_id == "tenda_purba":
			shape.size = Vector2(116, 36)
			collision.position = Vector2(0, -14)
			_attach_xray_shader()
			set_process(true)
		elif building_id == "ladang_berry":
			shape.size = Vector2(42, 24)
			collision.disabled = true
			z_index = -2
			set_process(false)
		else:
			var sz: Vector2 = BUILDING_SHAPES.get(building_id, Vector2(40, 22))
			shape.size = sz
			collision.position = Vector2(0, -sz.y * 0.3)
			# Bangunan besar: x-ray agar Chief tetap terlihat saat berjalan di belakangnya
			if sprite.texture and sprite.texture.get_height() >= 64:
				_attach_xray_shader()
				set_process(true)
			else:
				set_process(false)

		collision.shape = shape

func _attach_xray_shader() -> void:
	if not sprite.texture:
		return
	var shader := Shader.new()
	shader.code = BUILDING_XRAY_SHADER
	xray_mat = ShaderMaterial.new()
	xray_mat.shader = shader
	xray_mat.set_shader_parameter("tex_size", Vector2(sprite.texture.get_size()))
	sprite.material = xray_mat

func _process(delta: float) -> void:
	# 1. Animasi 6-frame untuk Api Unggun
	if building_id == "api_unggun" and anim_frames.size() > 0:
		anim_timer += delta
		if anim_timer >= 0.11:
			anim_timer = 0.0
			anim_index = (anim_index + 1) % anim_frames.size()
			sprite.texture = anim_frames[anim_index]
		return

	if not is_instance_valid(_cached_player):
		_cached_player = get_tree().get_first_node_in_group("player") as Node2D

	# 2. Lingkaran transparansi jika Chief berjalan di belakang bangunan besar
	if xray_mat and sprite.texture and is_instance_valid(_cached_player):
		var tex_size := Vector2(sprite.texture.get_size())
		var dy: float = global_position.y - _cached_player.global_position.y
		var dx: float = absf(global_position.x - _cached_player.global_position.x)

		if dy > 6.0 and dy < tex_size.y and dx < tex_size.x * 0.52:
			var local_player: Vector2 = sprite.to_local(_cached_player.global_position + Vector2(0, -34))
			var hole_px: Vector2 = local_player - sprite.offset + tex_size * 0.5
			xray_mat.set_shader_parameter("active", 1.0)
			xray_mat.set_shader_parameter("hole_center_px", hole_px)
		else:
			xray_mat.set_shader_parameter("active", 0.0)

	# 3. Klaim tenda sebagai tempat tinggal
	if building_id == "tenda_purba" and is_instance_valid(_cached_player):
		var dist_tent: float = global_position.distance_to(_cached_player.global_position)
		var is_claimed: bool = GameManager.is_claimed_home_tent(global_position)
		_is_player_near_tent = (dist_tent <= 68.0)
		if home_badge_lbl:
			home_badge_lbl.visible = is_claimed
		if claim_prompt_lbl:
			claim_prompt_lbl.visible = (_is_player_near_tent and not is_claimed)

func _unhandled_input(event: InputEvent) -> void:
	if building_id != "tenda_purba" or not _is_player_near_tent:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		if not GameManager.is_claimed_home_tent(global_position):
			GameManager.claim_home_tent(global_position)
			get_viewport().set_input_as_handled()

func _on_home_tent_changed(_has_home: bool, _pos: Vector2) -> void:
	if is_instance_valid(home_badge_lbl):
		home_badge_lbl.visible = GameManager.is_claimed_home_tent(global_position)
