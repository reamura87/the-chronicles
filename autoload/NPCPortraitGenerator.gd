extends Node
## Dialogue / HUD portrait service: builds, caches and pre-builds the painted portrait of a
## villager (story 012, design/game-brief.md Features item 10). The portrait is drawn by
## CharacterComposer (scenes/ui/portrait/) from the same appearance dict, defaults and palette
## as the world sprite (PixelArtFactory.get_appearance_colors, _hm_feature_params / _hm_face_params),
## so gender, skin, hair, outfit and face stay in step with it. First build costs about
## 15-50 ms, then it is cached; a queue builds at most [constant PREBUILD_PER_FRAME] per frame.
##
## Runs as: autoload "NPCPortraitGenerator" (project.godot).
## Uses: CharacterComposer (the painter), PixelArtFactory (palette, face tables, fallback
##       sprite portrait draw_portrait), GameManager (current_era).
## Used by: NPCDialogueUI.gd (dialogue portrait, frame swaps), hud.gd and NpcInfoCard.gd
##          (portrait images), VillagerNPC.gd (request_prebuild when the player comes near).
## Add here: portrait caching, pre-build queue, wound stages, which frames of an expression exist.
## Not here: how the portrait is painted -> scenes/ui/portrait/*.gd (start at
##           character_composer.gd); expression values -> face_expression_model.gd; the
##           villager's appearance data -> PixelArtFactory.gd / VillagerNPC.gd.


## true: the organic painterly portrait; false: PixelArtFactory.draw_portrait (the sprite renderer's own portrait).
const USE_ORGANIC_RENDERER: bool = true
## Raster scale of the organic portrait (1.2 -> 288x360 px: the dialogue frame's height
## from its top down to the dialogue card, so the portrait is drawn at 1:1).
const ORGANIC_RENDER_SCALE: float = 1.2
## Output scale passed to PixelArtFactory.draw_portrait when the organic renderer is off (6 -> 144x180 px).
const PORTRAIT_SCALE: int = 6
## Facing of the portrait: "down" = front, the same view as the sprite's front.
const PORTRAIT_FACING: String = "down"
## Time budget for one first build, in milliseconds. Exceeding it prints a warning.
const PORTRAIT_BUILD_BUDGET_MS: float = 250.0
## Most portraits built from the pre-build queue in one frame.
const PREBUILD_PER_FRAME: int = 1
## Expression pre-built before the dialogue opens.
const PREBUILD_EXPRESSION: String = "neutral"
## Expressions queued (one per frame) when a dialogue opens, so a later change of
## expression does not stall the conversation. "neutral" is built on open already.
const DIALOGUE_PREBUILD_EXPRESSIONS: Array[String] = ["happy", "doubtful", "proud", "in_pain", "pensive", "anxious", "shy", "surprised"]

## Built portraits: cache key (see [method _cache_key]) -> ImageTexture.
var _portrait_cache: Dictionary = {}
## The painter; one shared instance (it keeps no per-portrait state).
var _composer: CharacterComposer = CharacterComposer.new()
## Pending pre-builds: Array of { "npc": Node, "expr": String }.
var _prebuild_queue: Array[Dictionary] = []


## Stops processing until a pre-build is queued.
func _ready() -> void:
	set_process(false)


## Builds queued portraits, at most [constant PREBUILD_PER_FRAME] per frame; stops itself when the queue is empty.
func _process(_delta: float) -> void:
	# build at most PREBUILD_PER_FRAME portraits this frame
	var built: int = 0
	while built < PREBUILD_PER_FRAME and not _prebuild_queue.is_empty():
		var job: Dictionary = _prebuild_queue.pop_front()
		# check before casting: casting a villager freed while queued is an engine error
		var raw: Variant = job.get("npc")
		if not is_instance_valid(raw):
			continue
		var npc: Node = raw as Node
		var expr: String = str(job.get("expr", PREBUILD_EXPRESSION))
		if _portrait_cache.has(_cache_key(_sprite_appearance(npc), _era(), expr, wound_stage(npc))):
			continue
		get_npc_portrait(npc, expr)
		built += 1
	# queue drained: stop processing until the next request
	if _prebuild_queue.is_empty():
		set_process(false)


# ==============================================================================
# APPEARANCE (what the world sprite sees)
# ==============================================================================
## Gender of [param npc] as "male" or "female": the appearance dict's own value wins,
## then NPC properties / meta (gender, sex, is_male); unknown gives "male"
## like the world sprite. Old Indonesian values are still accepted as input aliases.
func _detect_npc_gender(npc: Node, app: Dictionary) -> String:
	var raw_gender: String = ""
	if is_instance_valid(npc):
		for prop in ["gender", "sex"]:
			if npc.get(prop) != null and str(npc.get(prop)).strip_edges() != "":
				raw_gender = str(npc.get(prop)).to_lower()
				break
			if npc.has_meta(prop):
				raw_gender = str(npc.get_meta(prop)).to_lower()
				break
		if raw_gender == "" and npc.get("is_male") != null:
			raw_gender = "male" if bool(npc.get("is_male")) else "female"

	# The appearance's own gender wins: it is what the world sprite draws (PixelArtFactory._hm_is_female).
	for prop in ["gender", "sex"]:
		if app.has(prop) and str(app[prop]).strip_edges() != "":
			raw_gender = str(app[prop]).to_lower()
			break

	# legacy Indonesian aliases (laki, laki-laki, pria, cowok, l / perempuan, wanita, cewek, p) are kept as input
	if raw_gender in ["male", "man", "m", "laki", "laki-laki", "pria", "cowok", "l"]:
		return "male"
	if raw_gender in ["female", "woman", "f", "perempuan", "wanita", "cewek", "p"]:
		return "female"

	# Unknown: the world sprite draws a man (PixelArtFactory._hm_is_female defaults to "male").
	return "male"


## The appearance dict exactly as the NPC's world sprite reads it (npc.appearance), with
## "gender" filled from the NPC when the dict lacks it.
func _sprite_appearance(npc: Node) -> Dictionary:
	# copy of npc.appearance (set by VillagerNPC.gd / PixelArtFactory), never the original
	var app: Dictionary = {}
	if is_instance_valid(npc) and npc.get("appearance") is Dictionary:
		app = (npc.get("appearance") as Dictionary).duplicate(true)
	if not app.has("gender") or str(app["gender"]).strip_edges() == "":
		app["gender"] = _detect_npc_gender(npc, app)
	# Face seed: two villagers with the same look (hair, skin, outfit) still get their own
	# face, eye/lip/face-age type and pose. The world sprite ignores this key.
	if not app.has("face_seed") and is_instance_valid(npc) and npc.get("npc_id") != null:
		app["face_seed"] = hash(str(npc.get("npc_id")))
	return app


## Era drawn by the world sprite (VillagerNPC passes GameManager.current_era). The real era,
## not clamped: job clothes change after era 3 (a late soldier's steel, a late scholar's cap).
func _era() -> int:
	# -> GameManager.gd: current_era
	return maxi(GameManager.current_era, 0)


## Cache key of one portrait: appearance hash, era, expression (with frame), wound stage and renderer.
func _cache_key(app: Dictionary, era: int, expression: String, wounds: int) -> String:
	return "%d|%d|%d|%s|%d|%s" % [Rulesets.stamp, app.hash(), era, expression, wounds, ("organic%.2f" % ORGANIC_RENDER_SCALE) if USE_ORGANIC_RENDERER else str(PORTRAIT_SCALE)]


## Wound stage the NPC's portrait is drawn at. 0 healthy, 1..2 hurt (the further the HP has
## fallen from full), 3 down at zero, 4 heavy gore below zero (deep gashes, torn cheek),
## 5 critical and crippled at CRAWL_HP and under (exposed bone, half the face).
static func wound_stage(npc: Node) -> int:
	if not is_instance_valid(npc):
		return 0
	# -> VillagerNPC.gd: hp / max_hp / CRAWL_HP drive how hurt the face looks
	var hp_v: Variant = npc.get("hp")
	if hp_v == null:
		return 0
	var hp: int = int(hp_v)
	if hp <= 0:
		var crawl: int = int(npc.get("CRAWL_HP")) if npc.get("CRAWL_HP") != null else -30
		if hp <= crawl:
			return 5
		return 3 if hp == 0 else 4
	var mhp: int = int(npc.get("max_hp")) if npc.get("max_hp") != null else int(npc.get("MAX_HP"))
	if mhp <= 0 or hp >= mhp:
		return 0
	return clampi(1 + int((1.0 - float(hp) / float(mhp)) * 2.9), 1, 2)


# ==============================================================================
# PUBLIC API
# ==============================================================================
## Recipe summary of the NPC's appearance, read from the same dict the sprite uses.
## Values absent from the appearance are -1 for features/hair_texture ("sprite default").
func resolve_portrait_recipe(npc: Node) -> Dictionary:
	var app: Dictionary = _sprite_appearance(npc)
	return {
		"gender": "female" if str(app.get("gender", "male")) == "female" else "male",
		"skin_id": int(app.get("skin_index", 1)),
		"hair_id": int(app.get("hair_index", 0)),
		"style_id": int(app.get("hair_style", 0)) % 5,
		"face_id": clampi(int(app.get("face_shape", 0)), 0, 3),
		"outfit_id": int(app.get("outfit_index", 0)),
		"features_id": int(app.get("features", -1)),
		"texture_id": int(app.get("hair_texture", -1)),
		"era_id": _era()
	}


## One-line badge text for a recipe from resolve_portrait_recipe().
func format_recipe_badge(recipe: Dictionary) -> String:
	var class_txt: String = "Male" if str(recipe.get("gender", "male")) == "male" else "Female"
	var features_id: int = int(recipe.get("features_id", -1))
	var texture_id: int = int(recipe.get("texture_id", -1))
	var features_txt: String = "auto" if features_id < 0 else str(features_id + 1)
	var texture_txt: String = "auto" if texture_id < 0 else str(texture_id + 1)
	return "Gender: %s  |  Skin #%d  |  Hair #%d•S%d  |  Face #%d•F%s•T%s  |  Outfit #%d  |  Era %d" % [
		class_txt,
		int(recipe.get("skin_id", 0)) + 1,
		int(recipe.get("hair_id", 0)) + 1, int(recipe.get("style_id", 0)) + 1,
		int(recipe.get("face_id", 0)) + 1, features_txt, texture_txt,
		int(recipe.get("outfit_id", 0)) + 1,
		int(recipe.get("era_id", 0)) + 1
	]


## Separates an expression from its frame variant in names like "happy#m2".
## Frame variants of an expression, written as "expression#variant": "m1" mouth slightly
## open, "m2" mouth open (talking), "b" eyes closed (blink).
const FRAME_SEPARATOR: String = "#"
## Variants that move the mouth (talking frames).
const TALK_VARIANTS: Array[String] = ["m1", "m2"]
## Variant with the eyes closed (blink frame).
const BLINK_VARIANT: String = "b"


## Split "happy#m2" into its expression and variant ("" when there is none).
static func split_frame(expression: String) -> Array[String]:
	var i: int = expression.find(FRAME_SEPARATOR)
	if i < 0:
		return [expression, ""]
	return [expression.substr(0, i), expression.substr(i + 1)]


## Portrait of the NPC. Its current wound stage is always included: reduced hp paints a
## battered face, a wounded villager gets cut, blood-streaked and critical features.
func get_npc_portrait(npc: Node, expression: String = "neutral") -> ImageTexture:
	return get_npc_portrait_wounded(npc, expression, wound_stage(npc))


## Front-facing head-and-shoulders portrait of the NPC with the given expression
## ("neutral", "happy", ...) at wound stage [param wounds] (0..5): the organic painterly
## portrait, or the sprite renderer's PixelArtFactory.draw_portrait when
## USE_ORGANIC_RENDERER is false or the organic raster fails. Cached per (appearance, era,
## expression, wounds, renderer); a first build over PORTRAIT_BUILD_BUDGET_MS warns.
func get_npc_portrait_wounded(npc: Node, expression: String = "neutral", wounds: int = 0) -> ImageTexture:
	# cache hit: return the ready texture
	var app: Dictionary = _sprite_appearance(npc)
	var era: int = _era()
	var key: String = _cache_key(app, era, expression, wounds)
	if _portrait_cache.has(key):
		return _portrait_cache[key] as ImageTexture

	# time the build against PORTRAIT_BUILD_BUDGET_MS
	var t0: int = Time.get_ticks_usec()
	var tex: ImageTexture = null
	var parts: Array[String] = split_frame(expression)
	# -> character_composer.gd: paint the portrait (PixelArtFactory is the palette source)
	if USE_ORGANIC_RENDERER:
		var img: Image = _composer.render(app, era, parts[0], false, PixelArtFactory, ORGANIC_RENDER_SCALE, parts[1], wounds)
		if img != null:
			tex = ImageTexture.create_from_image(img)
	# -> PixelArtFactory.gd draw_portrait: fallback when the organic raster fails
	if tex == null:
		tex = PixelArtFactory.draw_portrait(app, era, PORTRAIT_FACING, PORTRAIT_SCALE, false, parts[0])
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	if ms > PORTRAIT_BUILD_BUDGET_MS:
		push_warning("NPCPortraitGenerator: portrait first build took %.1f ms (budget %.1f ms), expression '%s'." % [ms, PORTRAIT_BUILD_BUDGET_MS, expression])

	_portrait_cache[key] = tex
	return tex


## Queue a portrait build so the dialogue opens without a stall. Call it with
## call_deferred; builds run from _process, at most PREBUILD_PER_FRAME per frame.
## Already-cached or already-queued portraits are skipped.
func request_prebuild(npc: Node, expression: String = PREBUILD_EXPRESSION) -> void:
	if not is_instance_valid(npc):
		return
	# skip when already cached or already queued
	var wounds: int = wound_stage(npc)
	if _portrait_cache.has(_cache_key(_sprite_appearance(npc), _era(), expression, wounds)):
		return
	for job in _prebuild_queue:
		if job.get("npc") == npc and str(job.get("expr", "")) == expression:
			return
	# -> _process builds it later, one per frame
	_prebuild_queue.append({"npc": npc, "expr": expression})
	set_process(true)


## The already-built frame for `expression` ("happy#m1" etc.), or null. Never builds: the
## dialogue uses it to swap frames without a stall.
func get_cached_portrait(npc: Node, expression: String) -> ImageTexture:
	var key: String = _cache_key(_sprite_appearance(npc), _era(), expression, wound_stage(npc))
	if _portrait_cache.has(key):
		return _portrait_cache[key] as ImageTexture
	return null


## Queue the talking and blink frames of one expression, so they are ready before the
## mouth moves or the eyes close. Built one per frame like the other pre-builds.
func request_variant_prebuilds(npc: Node, expression: String) -> void:
	var base: String = split_frame(expression)[0]
	for v in TALK_VARIANTS:
		request_prebuild(npc, base + FRAME_SEPARATOR + v)
	request_prebuild(npc, base + FRAME_SEPARATOR + BLINK_VARIANT)


## Queue the non-neutral dialogue expressions (DIALOGUE_PREBUILD_EXPRESSIONS) for the NPC
## through the pre-build queue, one build per frame. Call it when a dialogue opens.
func request_expression_prebuilds(npc: Node) -> void:
	# -> VillagerNPC.gd face_expression: the shown name applies the culture's display rules
	for expr in DIALOGUE_PREBUILD_EXPRESSIONS:
		# a villager shows each expression through their culture's display rules
		request_prebuild(npc, str(npc.call("face_expression", expr)) if npc.has_method("face_expression") else expr)
