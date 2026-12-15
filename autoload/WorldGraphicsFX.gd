extends Node
## Screen and sprite visuals shared by the whole world: sub-pixel anti-aliasing for sprites, real silhouette
## shadows that replace baked oval shadows, a water mirror/FXAA/bloom/vignette post-process, lighting presets
## (toggled with [L]) and flickering point lights on campfires and workshops. Every shader is embedded here as a
## GLSL string and compiled in code; nothing needs a .gdshader file or scene.
##
## Runs as: autoload "WorldGraphicsFx" (project.godot). Watches the tree through node_added, so no scene refers to it.
## Uses: GameManager (is_in_world gate), PixelArtFactory textures (read to strip their baked oval shadows).
## Used by: nobody calls it; it decorates entities (groups player/npc/fauna/building/resource...) as they enter the tree.
## Add here: new global look features (lighting presets, post effects, shadow rules, new light sources).
## Not here: day/night time itself -> TimeManager.gd; menu/UI ambience -> scenes/ui/AmbientBackground.gd;
## the sprites' art -> PixelArtFactory.gd.

# ---- Embedded shaders (GLSL inside strings: edit with care) ----
## Per-sprite shader: smooths pixel-art edges at non-integer zoom (strength uniform aa_strength 0..1).
const SPRITE_AA_SHADER_CODE: String = """
shader_type canvas_item;

uniform float aa_strength : hint_range(0.0, 1.0) = 0.72;

void fragment() {
	vec2 tex_size = vec2(textureSize(TEXTURE, 0));
	vec2 px = UV * tex_size;
	vec2 cell = floor(px - 0.5);
	vec2 f = fract(px - 0.5);
	vec2 fw = max(fwidth(px), vec2(0.0001));
	vec2 smooth_f = clamp((f - 0.5) / fw + 0.5, 0.0, 1.0);
	vec2 mixed_f = mix(f, smooth_f, aa_strength);
	vec2 aa_uv = clamp((cell + 0.5 + mixed_f) / tex_size, vec2(0.0), vec2(1.0));

	vec4 col = texture(TEXTURE, aa_uv);
	COLOR = col * COLOR;
}
"""

## Shader for the shadow sprites: turns a sprite's alpha (softened by 4 neighbours) into a flat tinted shadow colour.
const SILHOUETTE_SHADOW_SHADER_CODE: String = """
shader_type canvas_item;

uniform vec4 shadow_color : source_color = vec4(0.04, 0.07, 0.03, 0.36);

void fragment() {
	vec2 texel = 1.0 / vec2(textureSize(TEXTURE, 0));
	float a_c = texture(TEXTURE, UV).a;
	float a_l = texture(TEXTURE, clamp(UV + vec2(-texel.x * 0.85, 0.0), vec2(0.0), vec2(1.0))).a;
	float a_r = texture(TEXTURE, clamp(UV + vec2( texel.x * 0.85, 0.0), vec2(0.0), vec2(1.0))).a;
	float a_u = texture(TEXTURE, clamp(UV + vec2(0.0, -texel.y * 0.85), vec2(0.0), vec2(1.0))).a;
	float a_d = texture(TEXTURE, clamp(UV + vec2(0.0,  texel.y * 0.85), vec2(0.0), vec2(1.0))).a;

	float soft_alpha = a_c * 0.52 + (a_l + a_r + a_u + a_d) * 0.12;
	COLOR = vec4(shadow_color.rgb, soft_alpha * shadow_color.a);
}
"""

## Full-screen post effect on a ColorRect: world-locked water reflection and shore foam (water = blue-dominant pixels),
## FXAA-style edge smoothing elsewhere, light bloom, ambient tint and a soft vignette.
const WORLD_POST_FX_SHADER_CODE: String = """
shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform float time_sec = 0.0;
uniform vec2 camera_world_pos = vec2(0.0, 0.0);
uniform vec2 viewport_world_size = vec2(640.0, 360.0);
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.78;
uniform float aa_strength : hint_range(0.0, 1.0) = 0.85;
uniform float bloom_strength : hint_range(0.0, 1.0) = 0.14;
uniform vec3 ambient_tint : source_color = vec3(1.0, 0.99, 0.97);

bool is_water_pixel(vec3 c) {
	return (c.b > c.r * 1.32 && c.b > 0.25 && c.b > c.g * 1.04);
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;

	vec3 center_col = texture(SCREEN_TEXTURE, uv).rgb;
	vec3 final_col = center_col;

	if (is_water_pixel(center_col)) {
		vec2 world_pos = camera_world_pos + (uv - vec2(0.5)) * viewport_world_size;

		float ripple_x = sin(world_pos.y * 0.22 + time_sec * 1.15 + sin(world_pos.x * 0.08) * 1.4) * px.x * 1.1;
		float ripple_y = cos(world_pos.x * 0.16 - time_sec * 0.90 + world_pos.y * 0.10) * px.y * 0.5;

		float shore_dist = -1.0;
		float step_uv = px.y * 4.5;
		for (int i = 1; i <= 36; i++) {
			float dy = float(i) * step_uv;
			vec2 check_uv = vec2(uv.x, uv.y - dy);
			if (check_uv.y >= 0.002) {
				vec3 above_col = texture(SCREEN_TEXTURE, check_uv).rgb;
				if (!is_water_pixel(above_col)) {
					shore_dist = dy;
					break;
				}
			}
		}

		vec3 water_sample = texture(SCREEN_TEXTURE, clamp(uv + vec2(ripple_x * 0.4, ripple_y * 0.4), vec2(0.001), vec2(0.999))).rgb;
		vec3 sky_tint = mix(vec3(0.45, 0.72, 0.92), vec3(0.76, 0.90, 0.99), clamp(1.0 - uv.y * 0.85, 0.0, 1.0));
		vec3 refl_col = mix(water_sample, sky_tint, 0.22);
		float refl_alpha = 0.25;

		if (shore_dist > 0.0) {
			vec2 mirror_uv = clamp(
				vec2(uv.x + ripple_x, uv.y - shore_dist * 1.92 + ripple_y),
				vec2(0.002),
				vec2(0.998)
			);
			vec3 mirrored_obj = texture(SCREEN_TEXTURE, mirror_uv).rgb;

			if (!is_water_pixel(mirrored_obj)) {
				float max_range = 36.0 * step_uv;
				float fade = clamp(1.0 - (shore_dist / max_range), 0.0, 1.0);
				fade = smoothstep(0.0, 1.0, fade);

				vec3 tinted_mirror = mix(mirrored_obj * vec3(0.84, 0.92, 1.02), sky_tint, 0.18);
				refl_col = tinted_mirror;
				refl_alpha = mix(0.15, reflection_strength, fade);
			}

			if (shore_dist < px.y * 5.5) {
				float shore_edge = smoothstep(px.y * 5.5, 0.0, shore_dist);
				float foam_wave = 0.5 + 0.5 * sin(world_pos.x * 0.14 + time_sec * 1.2);
				final_col = mix(final_col, vec3(0.90, 0.96, 0.99), shore_edge * (0.22 + 0.14 * foam_wave));
			}
		}

		float glint = pow(max(0.0, sin(world_pos.x * 0.19 + time_sec * 0.8) * cos(world_pos.y * 0.23 - time_sec * 0.6)), 10.0) * 0.18;
		final_col = mix(final_col, refl_col, refl_alpha) + vec3(1.0, 0.98, 0.92) * glint;
	} else {
		vec3 rgbNW = texture(SCREEN_TEXTURE, uv + vec2(-px.x, -px.y)).rgb;
		vec3 rgbNE = texture(SCREEN_TEXTURE, uv + vec2( px.x, -px.y)).rgb;
		vec3 rgbSW = texture(SCREEN_TEXTURE, uv + vec2(-px.x,  px.y)).rgb;
		vec3 rgbSE = texture(SCREEN_TEXTURE, uv + vec2( px.x,  px.y)).rgb;

		float lumaNW = luma(rgbNW);
		float lumaNE = luma(rgbNE);
		float lumaSW = luma(rgbSW);
		float lumaSE = luma(rgbSE);
		float lumaM  = luma(center_col);

		float lumaMin = min(lumaM, min(min(lumaNW, lumaNE), min(lumaSW, lumaSE)));
		float lumaMax = max(lumaM, max(max(lumaNW, lumaNE), max(lumaSW, lumaSE)));
		float contrast = lumaMax - lumaMin;

		if (contrast > 0.045) {
			vec2 dir;
			dir.x = -((lumaNW + lumaNE) - (lumaSW + lumaSE));
			dir.y =  ((lumaNW + lumaSW) - (lumaNE + lumaSE));

			float dirReduce = max((lumaNW + lumaNE + lumaSW + lumaSE) * 0.03125, 0.0078125);
			float rcpDirMin = 1.0 / (min(abs(dir.x), abs(dir.y)) + dirReduce);
			dir = clamp(dir * rcpDirMin, vec2(-3.0), vec2(3.0)) * px;

			vec3 rgbA = 0.5 * (
				texture(SCREEN_TEXTURE, uv + dir * (1.0 / 3.0 - 0.5)).rgb +
				texture(SCREEN_TEXTURE, uv + dir * (2.0 / 3.0 - 0.5)).rgb
			);
			vec3 rgbB = rgbA * 0.5 + 0.25 * (
				texture(SCREEN_TEXTURE, uv + dir * -0.5).rgb +
				texture(SCREEN_TEXTURE, uv + dir *  0.5).rgb
			);

			float lumaB = luma(rgbB);
			vec3 aa_res = (lumaB < lumaMin || lumaB > lumaMax) ? rgbA : rgbB;
			final_col = mix(center_col, aa_res, aa_strength);
		}
	}

	vec3 blur_sum = (
		texture(SCREEN_TEXTURE, uv + vec2( px.x * 2.0, 0.0)).rgb +
		texture(SCREEN_TEXTURE, uv + vec2(-px.x * 2.0, 0.0)).rgb +
		texture(SCREEN_TEXTURE, uv + vec2(0.0,  px.y * 2.0)).rgb +
		texture(SCREEN_TEXTURE, uv + vec2(0.0, -px.y * 2.0)).rgb
	) * 0.25;
	float bright = max(0.0, luma(blur_sum) - 0.86);
	final_col += blur_sum * bright * bloom_strength * 2.2;

	final_col *= ambient_tint;

	vec2 vig_uv = uv * (1.0 - uv.yx);
	float vig = pow(vig_uv.x * vig_uv.y * 16.0, 0.10);
	final_col *= mix(0.90, 1.0, clamp(vig, 0.0, 1.0));

	COLOR = vec4(clamp(final_col, vec3(0.0), vec3(1.0)), 1.0);
}
"""

## Lighting looks cycled with [L]. AUTO_CYCLE slowly blends night and day by itself.
enum LightingPreset { DAYLIGHT, GOLDEN_HOUR, NIGHT_TORCH, AUTO_CYCLE }

## Active LightingPreset (int index).
var current_preset: int = LightingPreset.AUTO_CYCLE
## CanvasLayer (layer 5) holding the post-process rectangle; hidden outside the world.
var _post_layer: CanvasLayer
## Full-screen ColorRect that carries the post-process material.
var _post_rect: ColorRect
## ShaderMaterial of the post effect; gets time, camera and tint uniforms each frame.
var _post_mat: ShaderMaterial
## Shared anti-aliasing material put on sprites that have no material of their own.
var _sprite_aa_mat: ShaderMaterial
## Shared material for all shadow sprites; its colour/alpha follows the lighting preset.
var _shadow_mat: ShaderMaterial
## Radial white-to-transparent texture used by every PointLight2D.
var _light_tex: ImageTexture
## CanvasModulate added to the current scene to tint the whole world by the preset.
var _canvas_modulate: CanvasModulate
## Seconds accumulated while in the world; drives shader time, light flicker and the auto cycle.
var _time_accum: float = 0.0
## PointLight2D nodes created by this script (for flicker animation).
var _active_lights: Array = []
## One Dictionary per shadowed sprite: {entity, main (the sprite), shadow (its shadow sprite), profile, strip_baked}.
var _shadow_entries: Array[Dictionary] = []
## Cache: texture RID id -> lowest row with visible pixels (the sprite's "feet").
var _tex_bottom_row_cache: Dictionary = {}
## Cache: texture RID id -> true when the texture is itself a dark translucent shadow blob.
var _shadow_tex_cache: Dictionary = {}
## Cache: texture RID id -> texture with its baked oval shadow removed.
var _cleaned_tex_cache: Dictionary = {}

## Turns on 4x MSAA, builds the materials, light texture and post layer, then starts decorating nodes (those already in the scene and every new one).
func _ready() -> void:
	get_viewport().msaa_2d = Viewport.MSAA_4X

	_compile_materials()
	_light_tex = _create_radial_light_texture(256)
	_setup_post_fx_layer()

	get_tree().node_added.connect(_on_node_added)
	call_deferred("_scan_existing_scene")

## Creates the three ShaderMaterials from the embedded GLSL strings.
func _compile_materials() -> void:
	var sp_shader := Shader.new()
	sp_shader.code = SPRITE_AA_SHADER_CODE
	_sprite_aa_mat = ShaderMaterial.new()
	_sprite_aa_mat.shader = sp_shader

	var sh_shader := Shader.new()
	sh_shader.code = SILHOUETTE_SHADOW_SHADER_CODE
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = sh_shader

	var post_shader := Shader.new()
	post_shader.code = WORLD_POST_FX_SHADER_CODE
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = post_shader

## Builds a [param sz] x [param sz] white texture whose alpha falls off from the centre (soft light blob). Returns it.
func _create_radial_light_texture(sz: int) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half: float = float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var dx: float = (float(x) + 0.5 - half) / half
			var dy: float = (float(y) + 0.5 - half) / half
			var dist: float = clampf(sqrt(dx * dx + dy * dy), 0.0, 1.0)
			var falloff: float = pow(1.0 - dist, 2.2)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, falloff))
	return ImageTexture.create_from_image(img)

## Adds the full-screen post-process rectangle on a CanvasLayer under this autoload; it ignores the mouse.
func _setup_post_fx_layer() -> void:
	_post_layer = CanvasLayer.new()
	_post_layer.name = "WorldPostFXLayer"
	_post_layer.layer = 5
	add_child(_post_layer)

	_post_rect = ColorRect.new()
	_post_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_rect.material = _post_mat
	_post_layer.add_child(_post_rect)

## [L] cycles the lighting preset (only while in the world) and shows its name as a banner.
func _unhandled_input(event: InputEvent) -> void:
	if not GameManager.is_in_world:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_L:
		current_preset = (current_preset + 1) % 4
		# Player-facing banner texts, one per LightingPreset in order.
		var preset_names: Array[String] = [
			"Lighting [L]: Clear Realistic Day",
			"Lighting [L]: Golden Hour",
			"Lighting [L]: Campfire Night",
			"Lighting [L]: Automatic Day-Night Cycle"
		]
		_show_preset_banner(preset_names[current_preset])

## Each frame in the world: feeds time/camera to the post shader, keeps the ambient modulate, lighting values, shadows and lights up to date.
func _process(delta: float) -> void:
	var in_world: bool = GameManager.is_in_world
	if _post_layer:
		_post_layer.visible = in_world
	if not in_world:
		return

	_time_accum += delta
	if _post_mat:
		_post_mat.set_shader_parameter("time_sec", _time_accum)
		# Camera centre and visible world size let the shader lock reflections to world positions.
		var cam := get_viewport().get_camera_2d()
		if cam:
			_post_mat.set_shader_parameter("camera_world_pos", cam.get_screen_center_position())
			var vp_size: Vector2 = get_viewport().get_visible_rect().size / cam.zoom
			_post_mat.set_shader_parameter("viewport_world_size", vp_size)

	_ensure_world_ambient_modulate()
	_update_lighting_atmosphere()
	_sync_silhouette_shadows()
	_animate_point_lights()

## Creates (or re-creates after a scene change) the CanvasModulate in the current scene.
func _ensure_world_ambient_modulate() -> void:
	var world_root: Node = get_tree().current_scene
	if not world_root:
		return
	if not is_instance_valid(_canvas_modulate) or _canvas_modulate.get_parent() != world_root:
		_canvas_modulate = CanvasModulate.new()
		_canvas_modulate.name = "WorldAmbientLighting"
		_canvas_modulate.color = Color.WHITE
		world_root.add_child(_canvas_modulate)

## How light the day is at TimeManager's hour: 1 full day .. 0 full night (CityPlan.darkness).
func _day_light() -> float:
	return 1.0 - CityPlan.darkness(TimeManager.hour, CityPlan.current())

## Applies the active preset: world tint (CanvasModulate), post-shader tint and shadow opacity.
func _update_lighting_atmosphere() -> void:
	var mod_col := Color(0.99, 0.98, 0.96, 1.0)
	var tint_vec := Vector3(1.0, 0.99, 0.97)
	var shadow_alpha: float = 0.36

	match current_preset:
		LightingPreset.DAYLIGHT:
			mod_col = Color(0.99, 0.98, 0.96, 1.0)
			tint_vec = Vector3(1.0, 0.99, 0.97)
			shadow_alpha = 0.36
		LightingPreset.GOLDEN_HOUR:
			mod_col = Color(0.96, 0.85, 0.70, 1.0)
			tint_vec = Vector3(1.05, 0.95, 0.82)
			shadow_alpha = 0.42
		LightingPreset.NIGHT_TORCH:
			mod_col = Color(0.45, 0.50, 0.70, 1.0)
			tint_vec = Vector3(0.86, 0.91, 1.06)
			shadow_alpha = 0.22
		LightingPreset.AUTO_CYCLE:
			var cycle: float = _day_light()
			mod_col = Color(0.46, 0.51, 0.70, 1.0).lerp(Color(0.99, 0.98, 0.96, 1.0), cycle)
			tint_vec = Vector3(0.87, 0.92, 1.06).lerp(Vector3(1.0, 0.99, 0.97), cycle)
			shadow_alpha = lerpf(0.22, 0.38, cycle)

	if is_instance_valid(_canvas_modulate):
		_canvas_modulate.color = mod_col
	if _post_mat:
		_post_mat.set_shader_parameter("ambient_tint", tint_vec)
	if _shadow_mat:
		_shadow_mat.set_shader_parameter("shadow_color", Color(0.04, 0.07, 0.03, shadow_alpha))

## Flickers the campfire/workshop lights (brighter and bigger at night) and drops freed ones from the list.
func _animate_point_lights() -> void:
	var is_night: bool = current_preset == LightingPreset.NIGHT_TORCH or (current_preset == LightingPreset.AUTO_CYCLE and _day_light() < 0.5)
	var alive_lights: Array = []
	for i in range(_active_lights.size()):
		var raw_light = _active_lights[i]
		if not is_instance_valid(raw_light) or raw_light.is_queued_for_deletion():
			continue
		var light := raw_light as PointLight2D
		if not light:
			continue
		var flicker: float = sin(_time_accum * 9.0 + float(i) * 1.7) * 0.07 + cos(_time_accum * 14.0 + float(i)) * 0.03
		var base_energy: float = 1.40 if is_night else 0.72
		light.energy = maxf(0.1, base_energy + flicker)
		var base_scale: float = 1.50 if is_night else 1.00
		light.texture_scale = base_scale + flicker * 0.22
		alive_lights.append(light)
	_active_lights = alive_lights

## Decorates nodes that existed before this autoload started watching (deferred from _ready).
func _scan_existing_scene() -> void:
	var root: Node = get_tree().current_scene
	if root:
		_apply_recursive(root)

## Runs [method _on_node_added] on [param node] and all its descendants.
func _apply_recursive(node: Node) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	_on_node_added(node)
	for child in node.get_children():
		_apply_recursive(child)

## Tree callback for every new node: queues Node2D nodes for inspection (deferred so they are fully set up).
func _on_node_added(node: Node) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion() or node == _post_layer:
		return

	if node is Node2D:
		call_deferred("_inspect_world_entity", node)

## Name words of resources and buildings (whole words of a node name or building id, see
## [method _has_keyword]): "tree" must not match "street", nor "hut" "shutter".
const RESOURCE_BUILDING_WORDS: Array[String] = [
	"building", "tree", "rock", "stone", "boulder", "bush", "shrub", "berry",
	"tent", "hut", "house", "workshop", "granary", "campfire", "field"
]
## Name words of shadow nodes drawn by older code (see [method _is_legacy_shadow_node]).
const LEGACY_SHADOW_WORDS: Array[String] = ["shadow", "shade", "oval", "circle", "base"]


## The lower-case words of [param text]: it is split at every character that is not a letter
## ("_", spaces, digits, "@") and where a capital follows a small letter, so "BigTree2" gives
## ["big", "tree"] and "stone_house" gives ["stone", "house"].
static func _words_of(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur: String = ""
	var prev_lower: bool = false
	for i in text.length():
		var ch: String = text[i]
		if ch.to_lower() == ch.to_upper():
			if cur != "":
				out.append(cur.to_lower())
			cur = ""
			prev_lower = false
			continue
		var upper: bool = ch != ch.to_lower()
		if upper and prev_lower and cur != "":
			out.append(cur.to_lower())
			cur = ""
		cur += ch
		prev_lower = not upper
	if cur != "":
		out.append(cur.to_lower())
	return out


## True when one of [param words] is a whole word of [param text] (see [method _words_of]).
static func _has_keyword(text: String, words: Array) -> bool:
	for w in _words_of(text):
		if w in words:
			return true
	return false


## Building id and node name of [param n] in one text, for keyword checks.
static func _id_and_name(n: Node) -> String:
	return str(n.get("building_id") if n.get("building_id") != null else "") + " " + str(n.name)


## True when [param n] is a character, creature, resource or building, by group or by name keyword.
func _is_world_entity(n: Node) -> bool:
	for grp in ["player", "npc", "fauna", "gatherable", "building", "buildings", "resource", "tree", "rock", "bush"]:
		if n.is_in_group(grp):
			return true
	if _has_keyword(str(n.name), ["chief", "npc"]):
		return true
	return _has_keyword(str(n.name), RESOURCE_BUILDING_WORDS)

## Like [method _is_world_entity] but only resources and buildings: those whose textures carry a baked oval shadow.
func _is_resource_or_building(n: Node) -> bool:
	for grp in ["gatherable", "building", "buildings", "resource", "tree", "rock", "bush"]:
		if n.is_in_group(grp):
			return true
	return _has_keyword(str(n.name), RESOURCE_BUILDING_WORDS)

## Shadow shape for [param n]: "flat" (fields), "low" (campfires) or "normal".
func _get_entity_shadow_profile(n: Node) -> String:
	var id_str: String = _id_and_name(n)
	if _has_keyword(id_str, ["field", "farm", "garden"]):
		return "flat"
	if _has_keyword(id_str, ["campfire"]):
		return "low"
	return "normal"

## Returns [param tex] without the dark semi-transparent oval pixels in its lower part (cached; the original is untouched).
func _strip_baked_oval_shadow(tex: Texture2D) -> Texture2D:
	if not tex:
		return tex
	var tex_id: int = tex.get_rid().get_id()
	if _cleaned_tex_cache.has(tex_id):
		return _cleaned_tex_cache[tex_id] as Texture2D

	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		_cleaned_tex_cache[tex_id] = tex
		return tex

	var w: int = img.get_width()
	var h: int = img.get_height()
	var start_y: int = int(float(h) * 0.42)
	var modified: bool = false
	var work_img: Image = img.duplicate()

	for y in range(start_y, h):
		for x in range(w):
			var c: Color = work_img.get_pixel(x, y)
			if c.a > 0.01 and c.a < 0.84:
				var max_rgb: float = maxf(c.r, maxf(c.g, c.b))
				if max_rgb < 0.34:
					work_img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
					modified = true

	var out_tex: Texture2D = tex
	if modified:
		out_tex = ImageTexture.create_from_image(work_img)
		var out_id: int = out_tex.get_rid().get_id()
		_cleaned_tex_cache[out_id] = out_tex

	_cleaned_tex_cache[tex_id] = out_tex
	return out_tex

## True when [param tex] is almost entirely dark translucent pixels with nothing solid, i.e. just a shadow blob (cached).
func _is_shadow_texture(tex: Texture2D) -> bool:
	if not tex:
		return false
	var tex_id: int = tex.get_rid().get_id()
	if _shadow_tex_cache.has(tex_id):
		return bool(_shadow_tex_cache[tex_id])

	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		_shadow_tex_cache[tex_id] = false
		return false

	var w: int = img.get_width()
	var h: int = img.get_height()
	var visible_px: int = 0
	var dark_translucent_px: int = 0
	var opaque_bright_px: int = 0

	for y in range(h):
		for x in range(w):
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.03:
				visible_px += 1
				var lum: float = maxf(c.r, maxf(c.g, c.b))
				if c.a <= 0.78 and lum <= 0.28:
					dark_translucent_px += 1
				elif c.a > 0.85 and lum > 0.25:
					opaque_bright_px += 1

	var result: bool = (visible_px > 0) and (opaque_bright_px == 0) and (float(dark_translucent_px) / float(visible_px) >= 0.85)
	_shadow_tex_cache[tex_id] = result
	return result

## True for old shadow nodes ([param n] named shadow/oval/..., any Polygon2D or MeshInstance2D, or a Sprite2D with a shadow texture). Our own RealShadow sprites are excluded.
func _is_legacy_shadow_node(n: Node) -> bool:
	if n.name.begins_with("RealShadow"):
		return false
	if not (n is Node2D):
		return false
	if _has_keyword(str(n.name), LEGACY_SHADOW_WORDS):
		return true
	if n is Polygon2D or n is MeshInstance2D:
		return true
	if n is Sprite2D:
		var sp := n as Sprite2D
		if sp.texture != null and _is_shadow_texture(sp.texture):
			return true
	return false

## Decorates one entity once (marked by meta "_gfx_fx_configured"): light, legacy-shadow removal, AA material and a silhouette shadow per sprite.
func _inspect_world_entity(raw_node) -> void:
	if not is_instance_valid(raw_node) or raw_node.is_queued_for_deletion():
		return
	var entity := raw_node as Node2D
	if not entity or not _is_world_entity(entity):
		return
	if entity.has_meta("_gfx_fx_configured"):
		return
	entity.set_meta("_gfx_fx_configured", true)

	# Warm point light on campfires and workshops (never on the player).
	_check_and_attach_light(entity)

	# Remove separate round/oval shadow nodes the art may carry.
	_remove_legacy_shadows_recursive(entity)

	# Collect every visual Sprite2D of this entity.
	var visual_sprites: Array[Sprite2D] = []
	_collect_entity_sprites(entity, entity, visual_sprites)
	if visual_sprites.is_empty():
		return

	var strip_baked: bool = _is_resource_or_building(entity)
	var profile: String = _get_entity_shadow_profile(entity)

	# Strip baked oval shadows from the textures, add the AA material and a silhouette shadow sprite.
	for sp in visual_sprites:
		if strip_baked and sp.texture != null:
			sp.texture = _strip_baked_oval_shadow(sp.texture)

		if sp.material == null:
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			sp.material = _sprite_aa_mat

		var sh_name: String = "RealShadow_%d" % sp.get_instance_id()
		if entity.has_node(sh_name):
			continue

		var sh := Sprite2D.new()
		sh.name = sh_name
		sh.show_behind_parent = true
		sh.z_index = -1
		sh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sh.material = _shadow_mat
		entity.add_child(sh)
		entity.move_child(sh, 0)

		_shadow_entries.append({
			"entity": entity,
			"main": sp,
			"shadow": sh,
			"profile": profile,
			"strip_baked": strip_baked
		})

	_sync_entity_group_shadows(entity)

## Hides and frees old shadow nodes below [param curr].
func _remove_legacy_shadows_recursive(curr: Node) -> void:
	for child in curr.get_children():
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if _is_legacy_shadow_node(child):
			if child is CanvasItem:
				child.visible = false
			child.queue_free()
		else:
			_remove_legacy_shadows_recursive(child)

## Appends to [param out_list] the visible-art Sprite2D nodes of [param root_entity], skipping shadows and nested entities.
func _collect_entity_sprites(root_entity: Node, curr: Node, out_list: Array[Sprite2D]) -> void:
	for child in curr.get_children():
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if _is_legacy_shadow_node(child) or child.name.begins_with("RealShadow"):
			continue
		if child != root_entity and _is_world_entity(child):
			continue
		if child is Sprite2D:
			out_list.append(child as Sprite2D)
		_collect_entity_sprites(root_entity, child, out_list)

## Row just below the lowest pixel with alpha > 0.25 in [param tex] (cached); the texture height if unreadable.
func _get_texture_bottom_pixel_row(tex: Texture2D) -> int:
	if not tex:
		return 0
	var tex_id: int = tex.get_rid().get_id()
	if _tex_bottom_row_cache.has(tex_id):
		return int(_tex_bottom_row_cache[tex_id])

	var h: int = tex.get_height()
	var w: int = tex.get_width()
	var lowest_row: int = h
	var img: Image = tex.get_image()
	if img != null and not img.is_empty():
		var found: bool = false
		for y in range(h - 1, -1, -1):
			for x in range(w):
				if img.get_pixel(x, y).a > 0.25:
					lowest_row = y + 1
					found = true
					break
			if found:
				break

	_tex_bottom_row_cache[tex_id] = lowest_row
	return lowest_row

## The sprite's "feet" Y in its own local space, before scale, honouring centering, offset and sprite sheets.
func _get_sprite_local_bottom_y(sp: Sprite2D) -> float:
	if not sp.texture:
		return 0.0
	if sp.region_enabled or sp.hframes > 1 or sp.vframes > 1:
		return sp.get_rect().end.y

	var tex_h: float = float(sp.texture.get_height())
	var bottom_row: float = float(_get_texture_bottom_pixel_row(sp.texture))
	if sp.centered:
		return (bottom_row - tex_h * 0.5) + sp.offset.y
	return bottom_row + sp.offset.y

## Places the shadows of one entity on a shared ground line (the lowest sprite foot) so parts of one building share a base.
func _sync_entity_group_shadows(entity: Node2D) -> void:
	var entries_for_entity: Array[Dictionary] = []
	var shared_ground_y: float = -999999.0

	for entry in _shadow_entries:
		var raw_ent = entry.get("entity")
		var raw_main = entry.get("main")
		var raw_sh = entry.get("shadow")
		if raw_ent == entity and is_instance_valid(raw_main) and not raw_main.is_queued_for_deletion() and is_instance_valid(raw_sh) and not raw_sh.is_queued_for_deletion():
			var sp := raw_main as Sprite2D
			if sp and sp.visible and sp.texture != null:
				if bool(entry.get("strip_baked", false)):
					sp.texture = _strip_baked_oval_shadow(sp.texture)
				entries_for_entity.append(entry)
				var sp_y_in_entity: float = sp.position.y if sp.get_parent() == entity else entity.to_local(sp.global_position).y
				var g_y: float = sp_y_in_entity + _get_sprite_local_bottom_y(sp) * sp.scale.y - 1.0
				if g_y > shared_ground_y:
					shared_ground_y = g_y

	for entry in entries_for_entity:
		_update_single_shadow(entity, entry["main"] as Sprite2D, entry["shadow"] as Sprite2D, str(entry["profile"]), shared_ground_y)

## Per-frame: drops entries whose nodes were freed, computes each entity's ground line and updates every shadow sprite.
func _sync_silhouette_shadows() -> void:
	var entity_ground_map: Dictionary = {}
	var alive_entries: Array[Dictionary] = []

	for entry in _shadow_entries:
		var raw_ent = entry.get("entity")
		var raw_main = entry.get("main")
		var raw_sh = entry.get("shadow")

		if not is_instance_valid(raw_ent) or raw_ent.is_queued_for_deletion() or not is_instance_valid(raw_main) or raw_main.is_queued_for_deletion():
			if is_instance_valid(raw_sh) and not raw_sh.is_queued_for_deletion():
				raw_sh.queue_free()
			continue

		if not is_instance_valid(raw_sh) or raw_sh.is_queued_for_deletion():
			continue

		var ent := raw_ent as Node2D
		var sp := raw_main as Sprite2D
		var sh := raw_sh as Sprite2D
		if not ent or not sp or not sh:
			continue

		alive_entries.append(entry)

		if not sp.visible or sp.texture == null:
			sh.visible = false
			continue

		if bool(entry.get("strip_baked", false)):
			sp.texture = _strip_baked_oval_shadow(sp.texture)

		var ent_id: int = ent.get_instance_id()
		var sp_y_in_entity: float = sp.position.y if sp.get_parent() == ent else ent.to_local(sp.global_position).y
		var g_y: float = sp_y_in_entity + _get_sprite_local_bottom_y(sp) * sp.scale.y - 1.0
		if not entity_ground_map.has(ent_id) or g_y > float(entity_ground_map[ent_id]):
			entity_ground_map[ent_id] = g_y

	_shadow_entries = alive_entries

	for entry in _shadow_entries:
		var ent := entry["entity"] as Node2D
		var sp := entry["main"] as Sprite2D
		var sh := entry["shadow"] as Sprite2D
		if not sp.visible or sp.texture == null:
			sh.visible = false
			continue
		var ground_y: float = float(entity_ground_map.get(ent.get_instance_id(), 0.0))
		_update_single_shadow(ent, sp, sh, str(entry["profile"]), ground_y)

## Copies [param main_sp]'s frame to [param sh_sp], then squashes, skews and fades it by the sun of the current preset and the shadow [param profile], anchored at [param shared_ground_y] (entity-local).
func _update_single_shadow(entity: Node2D, main_sp: Sprite2D, sh_sp: Sprite2D, profile: String, shared_ground_y: float) -> void:
	sh_sp.visible = true
	sh_sp.texture = main_sp.texture
	sh_sp.flip_h = main_sp.flip_h
	sh_sp.flip_v = main_sp.flip_v
	sh_sp.hframes = main_sp.hframes
	sh_sp.vframes = main_sp.vframes
	sh_sp.frame = main_sp.frame
	sh_sp.region_enabled = main_sp.region_enabled
	sh_sp.region_rect = main_sp.region_rect
	sh_sp.centered = main_sp.centered
	sh_sp.rotation = main_sp.rotation

	var sp_pos_in_ent: Vector2 = main_sp.position if main_sp.get_parent() == entity else entity.to_local(main_sp.global_position)
	var delta_to_ground: float = (shared_ground_y - sp_pos_in_ent.y) / maxf(0.01, main_sp.scale.y)

	# Sun direction/length: skew leans the shadow, squash flattens it; golden hour gives longer shadows.
	var sun_skew: float = 0.45
	var sun_squash: float = 0.42
	var alpha_mult: float = main_sp.modulate.a

	if current_preset == LightingPreset.GOLDEN_HOUR:
		sun_skew = 0.68
		sun_squash = 0.48
	elif current_preset == LightingPreset.AUTO_CYCLE:
		var cycle: float = _day_light()
		sun_skew = lerpf(0.65, 0.38, cycle)
		sun_squash = lerpf(0.48, 0.40, cycle)

	if profile == "flat":
		sun_skew *= 0.25
		sun_squash = 0.14
		alpha_mult *= 0.50
	elif profile == "low":
		sun_skew *= 0.62
		sun_squash = 0.25
		alpha_mult *= 0.85

	sh_sp.modulate = Color(1.0, 1.0, 1.0, alpha_mult)
	sh_sp.position = Vector2(sp_pos_in_ent.x, shared_ground_y)
	sh_sp.offset = Vector2(main_sp.offset.x, main_sp.offset.y - delta_to_ground)
	sh_sp.skew = sun_skew
	sh_sp.scale = Vector2(main_sp.scale.x, main_sp.scale.y * sun_squash)

## Adds a warm PointLight2D to campfires and workshops (found by id/name); skips the player and nodes that already have one.
func _check_and_attach_light(node: Node2D) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion() or node.has_node("DynamicPointLight"):
		return
	if node.is_in_group("player"):
		return

	var b_id: String = _id_and_name(node)
	if _has_keyword(b_id, ["campfire"]):
		_attach_point_light(node, Color(1.0, 0.64, 0.24, 1.0), 1.25, Vector2(0, -10))
	elif _has_keyword(b_id, ["workshop"]):
		_attach_point_light(node, Color(1.0, 0.55, 0.20, 1.0), 1.45, Vector2(0, -14))

## Adds a PointLight2D named "DynamicPointLight" to [param target] with colour [param light_col], size [param scale_val] and offset [param offset_pos] (px), and registers it for flicker.
func _attach_point_light(target: Node2D, light_col: Color, scale_val: float, offset_pos: Vector2) -> void:
	var light := PointLight2D.new()
	light.name = "DynamicPointLight"
	light.texture = _light_tex
	light.color = light_col
	light.texture_scale = scale_val
	light.energy = 0.72
	light.position = offset_pos
	target.add_child(light)
	_active_lights.append(light)

## Shows [param msg] top-left for ~2 seconds, fading out, then frees its layer.
func _show_preset_banner(msg: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 25
	add_child(layer)

	var lbl := Label.new()
	lbl.text = msg
	lbl.position = Vector2(24, 68)
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color("#fef08a"))
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	lbl.add_theme_constant_override("outline_size", 3)
	layer.add_child(lbl)

	var tw := lbl.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.5)
	tw.tween_callback(layer.queue_free)
