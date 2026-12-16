class_name HairAIRemote
extends Node
## Optional online helper that looks at the painted hair and proposes a HairPlan.
##
## Off unless the player turned it on in user://settings.cfg, section [hair_ai]:
##   enabled = true, api_key = "<their own Anthropic API key>", model = "claude-sonnet-5-5".
## Only then is the painting (a small PNG) sent to api.anthropic.com. The reply is a few numbers
## and a tie style; HairPlan.sanitize clamps them and HairSynth draws the pixels, so the AI never
## writes art or rules (CANON L8, L13). Offline, with no key, or on any error the caller simply
## uses HairPlan.analyze and the game behaves the same.
##
## Runs as: a child Node of the hair painter while it waits for a reply.
## Uses: HairPlan (sanitize), CustomHair (canvas size), HTTPRequest.
## Used by: scenes/ui/hair/hair_paint_editor.gd.
## Add here: another provider, a different prompt.
## Not here: turning a plan into images -> sim/hair/hair_synth.gd.

## Where the options live.
const SETTINGS_PATH: String = "user://settings.cfg"
## API endpoint.
const URL: String = "https://api.anthropic.com/v1/messages"
## Model used when the settings name none.
const DEFAULT_MODEL: String = "claude-sonnet-5-5"
## Seconds to wait for a reply before giving up.
const TIMEOUT: float = 25.0
## What the AI is asked. It must answer with one JSON object.
const PROMPT: String = "This is a hand-painted FRONT view of a game character's hair (64x80 cells; the face area is left empty). " \
	+ "Propose how the unseen back and sides should be built. Answer with ONE JSON object and nothing else: " \
	+ "{\"back_len\": number 26-78 (canvas row where the hair behind the head ends; the chin is row 50, shoulders row 52), " \
	+ "\"curtain\": true if hair hangs behind the neck and shoulders, \"volume\": 0-1, " \
	+ "\"tie\": \"none\" or \"ponytail\" or \"topknot\", \"tie_len\": 4-26, \"parting\": \"none\" or \"center\" or \"side\", \"streaks\": 0-1, \"shade\": 0-0.4, " \
	+ "\"notes\": short Indonesian sentence describing the style}."


## True when the player has switched the online helper on and given a key.
static func is_enabled() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return false
	return bool(cfg.get_value("hair_ai", "enabled", false)) and str(cfg.get_value("hair_ai", "api_key", "")).strip_edges() != ""


## Asks the service about [param front]. Returns a sanitised plan, or an empty Dictionary on any failure.
## Must be awaited; the node has to be inside the tree.
func propose(front: Image, base: Dictionary) -> Dictionary:
	if not is_enabled():
		return {}
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	var key: String = str(cfg.get_value("hair_ai", "api_key", "")).strip_edges()
	var model: String = str(cfg.get_value("hair_ai", "model", DEFAULT_MODEL))
	# the painting on a plain backdrop, enlarged so the cells are easy to see
	var shown := Image.create_empty(CustomHair.W, CustomHair.H, false, Image.FORMAT_RGBA8)
	shown.fill(Color(0.82, 0.82, 0.8, 1.0))
	shown.blend_rect(front, Rect2i(0, 0, CustomHair.W, CustomHair.H), Vector2i.ZERO)
	shown.resize(CustomHair.W * 4, CustomHair.H * 4, Image.INTERPOLATE_NEAREST)
	var body: Dictionary = {"model": model, "max_tokens": 400, "messages": [{"role": "user", "content": [
		{"type": "image", "source": {"type": "base64", "media_type": "image/png", "data": Marshalls.raw_to_base64(shown.save_png_to_buffer())}},
		{"type": "text", "text": PROMPT}]}]}
	var req := HTTPRequest.new()
	req.timeout = TIMEOUT
	add_child(req)
	var err: int = req.request(URL, ["content-type: application/json", "x-api-key: " + key, "anthropic-version: 2023-06-01"], HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		req.queue_free()
		return {}
	var res: Array = await req.request_completed
	req.queue_free()
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS or int(res[1]) != 200:
		return {}
	return parse_reply((res[3] as PackedByteArray).get_string_from_utf8(), base)


## The plan inside a service reply [param text] (the whole JSON body), cleaned against [param base];
## empty when the reply holds no usable JSON object. Public so it can be tested without a network.
static func parse_reply(text: String, base: Dictionary) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	var blocks: Variant = (json.data as Dictionary).get("content", null)
	if not (blocks is Array):
		return {}
	var said: String = ""
	for b in blocks:
		if b is Dictionary and str((b as Dictionary).get("type", "")) == "text":
			said += str((b as Dictionary).get("text", ""))
	var a: int = said.find("{")
	var z: int = said.rfind("}")
	if a < 0 or z <= a:
		return {}
	var inner := JSON.new()
	if inner.parse(said.substr(a, z - a + 1)) != OK or not (inner.data is Dictionary):
		return {}
	return HairPlan.sanitize(inner.data, base)
