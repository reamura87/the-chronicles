extends Node

## Global game state and rules hub: the player's session data (name, world, era, health, chief line,
## band, settlement), the village stock and personal bag, buildings and eras, saving/loading, jobs,
## markets, houses, statues, villages and affection helpers.
##
## Runs as: autoload "GameManager" (project.godot), after Rulesets and TimeManager.
## Uses: Rulesets (content data), TimeManager (calendar, ages; connected in _ready),
##       SurvivalTechSystem (tech gates, damage reduction, reset), WorldFile (save format),
##       WorldPopulation, JobBoard, VillagerBonds, PlayerAffection (state objects kept here),
##       UniqueResources (unique resource ids).
## Used by: almost every scene script: HUD and menus (resources, saves), Chief.gd (health, bag),
##          NPC/village scripts (jobs, houses, markets, affection), the world scenes (spawn, chunks).
## Add here: new global player/session state, economy rules (stock, bag, costs), save/load fields,
##           and rules queried from many places (markets, jobs, houses, villages).
## Not here: content data (ruleset json via Rulesets.gd); tech/crafting (survival_tech_system.gd);
##           the calendar (TimeManager.gd); how a villager walks or talks (scenes/world NPC scripts,
##           NPCDialogueUI.gd); drawing anything.

## Emitted when the village stock or the bag changed (HUD refreshes its resource chips).
signal resources_changed
## The player's band settled down: [param pos] is the village centre, [param name] its name.
signal settlement_founded(pos: Vector2, name: String)
## Emitted after the era index changed (upgrade or debug jump).
signal era_upgraded
## Emitted after the timed autosave succeeded; [param message] is shown to the player.
signal autosave_triggered(message: String)
## Emitted when the player's health changes.
signal health_changed(current_hp: int, max_hp: int)
## Emitted when the player's health reaches 0 (the chief fell).
signal player_died
## Emitted after the player was brought back at the respawn position.
signal player_respawned
## Emitted when the player claims or loses a home tent; [param pos] is its world position (px).
signal home_tent_changed(has_home: bool, pos: Vector2)
## Emitted when the set of villagers or their data changed (recruited, born, died).
signal villagers_changed
## Emitted when the player asks to talk to [param npc_node] (NPCDialogueUI opens the conversation).
signal npc_interaction_requested(npc_node: Node)
## Emitted when a conversation must end by itself (story-010): the player took damage
## ([param npc_node] = null, ends any conversation) or the villager being talked to was
## attacked / died ([param npc_node] = that villager).
signal conversation_interrupted(npc_node: Node)
## Emitted when a cultural path choice is recorded; [param path] is the resulting get_culture_path().
signal culture_path_changed(path: String)
## Emitted when an heir takes over as chief (story 003); [param cause] is "old_age" or "combat".
signal chief_succeeded(old_name: String, new_name: String, cause: String)
## Story 011: a villager died; [param cause] is "animal" (killed by a beast while wounded),
## "wounds" (left wounded too long) or "player" (struck down by the player). Bonds, grief and
## the death talk listen to it.
signal villager_died(npc_id: String, npc_name: String, cause: String)
## The player's job changed: taken, quit, lost, handed in, or the month closed.
signal job_changed
## A line about the player's job for the HUD to show (pay, a missed quota, dismissal).
signal job_notice(message: String)

## Saved profile of every villager (appearance, name, job, bag...) as Dictionaries; the live NPC nodes read and write these.
var villagers_data: Array[Dictionary] = []
## Story 011: bonds between villagers (by npc_id) and recent deaths the others talk about,
## each {"name", "cause", "day"} where day is TimeManager's absolute day count.
var villager_bonds: VillagerBonds = VillagerBonds.new()
## How much each person likes the player, and who holds a grudge (social-ladder.md piece 3).
var affection: PlayerAffection = PlayerAffection.new()
## Recent villager deaths the others talk about, each {"name", "cause", "day"} (see villager_bonds above).
var recent_deaths: Array[Dictionary] = []
## Counter used to give each newly generated villager a unique id.
var _npc_spawn_counter: int = 0

## The player's maximum health.
var max_health: int = 100
## The player's current health, 0..max_health.
var health: int = 100
## True while the chief is dead (TimeManager stops the calendar, the death screen shows).
var is_dead: bool = false

## The chief's line (story 003). Birth date as {"day","month","year"}, the age the chief dies of
## old age (drawn from TimeManager.LIFESPAN_MIN..MAX), how many chiefs have led (1 = the first),
## the heir waiting to take over ({} until one is needed) and how the last chief died.
## Birth date of the current chief as {"day","month","year"} (TimeManager.age_of turns it into an age).
var chief_birth: Dictionary = {}
## Age (years) at which the current chief dies of old age.
var chief_death_age: int = 0
## Number of chiefs so far (1 = the first).
var chief_generation: int = 1
## The heir waiting to take over ({} until needed); see ensure_heir().
var heir: Dictionary = {}
## How the last chief died ("old_age", or "combat" for fighting).
var last_death_cause: String = ""

## True when the player has claimed a home tent (it becomes the respawn point).
var has_home_tent: bool = false
## World position (px) of the claimed home tent.
var home_tent_pos: Vector2 = Vector2.ZERO

## The player starts as the leader of a wandering band: recruited people follow them. Once
## they find good land they may found a village there (found_village), and the band settles.
var settled: bool = false
## World position (px) of the village centre once settled.
var settlement_pos: Vector2 = Vector2.ZERO
## Name of the player's village once settled.
var settlement_name: String = ""

## Defaults of rules.json "settlement": followers needed to found a village, reach of houses (px),
## band follow speed (px/s), follow gap (px) and catch-up distance (px).
const SETTLEMENT_DEFAULTS: Dictionary = {"min_followers": 4, "house_reach": 520.0,
	"follow_speed": 152.0, "follow_gap": 46.0, "catch_up": 1100.0}

## World generator version stored in saves. Saves older than 2 came from the old endless world:
## era and resources are kept, but the world is rebuilt with a new start point.
const WORLD_GEN_VERSION: int = 3

## Where the player starts (random per new world) = the main village and the respawn point until a home tent is claimed.
var spawn_pos: Vector2 = Vector2.ZERO
## True until WorldManager picks the random start point after the world map is built.
var spawn_pending: bool = true
## Everyone who exists in this world (villages, chiefs, families, dynasties); built by the
## world scene once the start is known (WorldEnvironment._build_population).
var population: WorldPopulation = null
## Villagers the player has talked with (npc_id -> true): their culture, religion and
## family show in the NPC card only after that. Saved.
var known_npcs: Dictionary = {}
## The player's job and the skill earned in jobs (design/social-ladder.md §2).
var job: JobBoard = JobBoard.new()
## The student's life when the scenario starts the player at school (rules.json "start" with
## "role": "student"): {"role", "title", "school_days", "attended", "skipped", "day_key",
## "letters": [npc keys], "setup": bool}; {} in every other scenario. Saved.
var student: Dictionary = {}
## Fondness between the player and the people they court (sim/social/romance.gd): npc key ->
## {"feeling": 0..100, "partner": bool, "last": {kind: hour stamp}, "dates": int}. Saved.
var romance: Dictionary = {}
## Fractions of extra yield from job skill, per resource, carried until they make a whole one.
var _skill_yield_carry: Dictionary = {}

## Folder of save files.
const SAVE_DIR: String = "user://saves/"
## Saves are world files (readable JSON, scenes/world/WorldFile.gd). Saves from before
## that are .dat files; they still load, and the next save of that slot writes JSON.
const AUTOSAVE_PATH: String = "user://saves/autosave.json"
## Path of the old-format (.dat) autosave; still loaded while no JSON autosave exists.
const AUTOSAVE_PATH_OLD: String = "user://saves/autosave.dat"
## Start with `godot --path . -- --debug-world` to have the world file written to
## user://debug/<world>/world.json on every save and every DEBUG_WORLD_INTERVAL seconds.
const DEBUG_WORLD_INTERVAL: float = 30.0
## Seconds of active play between autosaves (5 minutes).
const AUTOSAVE_INTERVAL: float = 300.0

## Era names, upgrade costs and buildings come from the active ruleset (rules.json).
var era_names: Array[String] = _rule_era_names()

## Resource cost to leave each era (index = current era), from rules.json. The tech gate is checked by SurvivalTechSystem.
var era_upgrade_costs: Array[Dictionary] = _rule_era_costs()

## Cultural path id (story 002): the standard road to the next era (needs a unique resource).
const PATH_METAL: String = "metal"
## Cultural path id: the local-material road to the next era (no unique resource).
const PATH_LOCAL: String = "local"

## Cost of the local-road era upgrade: era index -> {cost, slot}. [code]slot[/code] is the name under which the
## road taken is recorded in [member path_choices] when the era is raised.
var era_upgrade_alt_costs: Dictionary = _rule_era_alt_costs()

## Cultural path choices taken so far: slot -> PATH_METAL | PATH_LOCAL. Saved.
var path_choices: Dictionary = {}

## Building definitions from rules.json "buildings": id -> {name, era, category, req_tech, cost, ...}.
## "req_tech" is the tech that unlocks it ("" = available at once); "category" is "house" (house form) or
## "facility". A new id needs a visual and a handler in the build system (scenes/world build scripts).
var buildings: Dictionary = (Rulesets.rules()["buildings"] as Dictionary).duplicate(true)

# ---- Active play session ----
## True while a world is loaded and being played (false in menus). TimeManager only runs when true.
var is_in_world: bool = false
## True while the world scene should delay building the first terrain chunks (loading screen).
var defer_initial_chunks: bool = false
## True while the player is placing a building.
var is_building_mode: bool = false
## Name of the current world (also names its save and debug folder).
var world_name: String = "Ancient World"
## Seed of the current world; the map, peoples and chief lifespans derive from it.
var world_seed: int = 20260513
## Name of the player's chief.
var player_name: String = "Village Chief"
## Look of the chief in the in-memory form (positions in the race lists: skin_index skin, hair_index hair,
## hair_style hair style, face_shape face, outfit_index outfit). Saved as ids via Rulesets.look_to_ids.
var player_appearance: Dictionary = {
	"skin_index": 1,
	"hair_index": 0,
	"hair_style": 2,
	"face_shape": 0,
	"outfit_index": 0
}

## Index of the current era (0 = first). SurvivalTechSystem.current_era reads and writes this.
var current_era: int = 0
## The village stock: resource id -> amount. The player's own carried goods are in [member bag].
var resources: Dictionary = _default_resources()
## id -> true once the player has ever owned any of that unique resource (drives HUD chip visibility).
var unique_seen: Dictionary = {}
## Grid cells taken by player buildings: cell -> building id. Saved.
var occupied_cells: Dictionary = {}
## Player position (px) read from a save, or to be saved; applied by the world scene on load.
var saved_player_pos: Vector2 = Vector2.ZERO
## Saved terrain chunk data waiting for the world manager to rebuild the world from.
var pending_chunks_data: Dictionary = {}
## True right after load_from_path(): the world scene must apply the loaded state.
var has_pending_load: bool = false

## Seconds of active play in this world (saved).
var playtime_seconds: float = 0.0
## Seconds since the last autosave.
var _autosave_timer: float = 0.0
## True when started with the user argument --debug-world (writes readable world files to user://debug).
var debug_world: bool = "--debug-world" in OS.get_cmdline_user_args()
## Seconds since the last debug world file was written.
var _debug_world_timer: float = 0.0
## Whether this world has been saved since it was started or loaded; a debug world file of
## a session that never saved is removed when the player leaves (prune_debug_worlds).
var _saved_this_session: bool = false
## Folder of the debug world files.
const DEBUG_DIR: String = "user://debug/"

## The game's name, shown in the window title, the main menu and the loading screen.
## application/config/name stays "geminigame": it names the user:// folder, and changing it
## would leave existing saves behind.
const GAME_TITLE: String = "The Chronicles"
## The credit line under the main menu.
const GAME_CREDIT: String = "The Chronicles (Base Game) by : Komang Satria Bagas Bramantara"


## Creates the save folder, sets the window title and listens to the calendar (month closes the job
## month and checks the chief's old age; day updates villagers).
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	get_window().title = GAME_TITLE
	get_tree().set_auto_accept_quit(false)
	var tm: Node = get_node_or_null("/root/TimeManager")
	if tm != null:
		tm.month_passed.connect(_on_month_passed)
		tm.day_passed.connect(_on_day_passed_villagers)
	# SurvivalTechSystem is declared after GameManager in project.godot's autoload order.
	# Defer the lookup so its node exists before we connect its crafting signal.
	call_deferred("_connect_crafting_signal")


## Connects the crafting event after all autoloads have entered the scene tree.
func _connect_crafting_signal() -> void:
	var tech: Node = _tech()
	if tech != null and tech.has_signal("item_crafted"):
		var callback := Callable(self, "_on_item_crafted")
		if not tech.is_connected("item_crafted", callback):
			tech.connect("item_crafted", callback)

## On a window close request: autosave when possible, tidy debug files, then quit (auto-quit is off).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _can_save_now():
			save_autosave()
		prune_debug_worlds(true)
		get_tree().quit()

## Counts play time while in a world and fires the timed autosave and the debug world dump.
func _process(delta: float) -> void:
	if not is_in_world:
		return

	playtime_seconds += delta
	_autosave_timer += delta

	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_autosave_timer = 0.0
		if save_autosave():
			autosave_triggered.emit("Autosaved (5 minutes of play)")

	if debug_world:
		_debug_world_timer += delta
		if _debug_world_timer >= DEBUG_WORLD_INTERVAL:
			_debug_world_timer = 0.0
			write_debug_world()

## True when a save makes sense: a world is loaded, or a player node exists.
func _can_save_now() -> bool:
	if is_in_world:
		return true
	return get_tree().get_first_node_in_group("player") != null

# ---------- Access to SurvivalTechSystem ----------
## The SurvivalTechSystem autoload (or the node in its group); null if missing. Looked up by name so
## this script does not depend on load order.
func _tech() -> Node:
	var n: Node = get_node_or_null("/root/SurvivalTechSystem")
	if n != null:
		return n
	return get_tree().get_first_node_in_group("survival_tech_system")

# ---------- New world setup ----------
## Resets all session state for a brand new world and marks the game as in-world.
## [param p_name] chief name, [param appearance] chief look, [param w_name] world name (default from the
## ruleset), [param w_seed] world seed. Calls Rulesets.prepare_world (peoples), SurvivalTechSystem.reset_state
## and init_chief_line. Called by the new-world menu.
func start_new_world(p_name: String, appearance: Dictionary, w_name: String, w_seed: int) -> void:
	player_name = p_name.strip_edges() if p_name.strip_edges() != "" else "Village Chief"
	player_appearance = appearance.duplicate(true)
	world_name = w_name.strip_edges() if w_name.strip_edges() != "" else str(Rulesets.info.get("name", "Ancient World"))
	world_seed = w_seed
	Rulesets.prepare_world(world_seed)
	villagers_data.clear()
	_npc_spawn_counter = 0

	current_era = 0
	max_health = 100
	health = 100
	is_dead = false
	has_home_tent = false
	home_tent_pos = Vector2.ZERO
	settled = false
	settlement_pos = Vector2.ZERO
	settlement_name = ""
	resources = _default_resources()
	bag = {}
	friendly_fire = true
	band_target_mode = false
	unique_seen = {}
	path_choices = {}
	villager_bonds = VillagerBonds.new()
	affection = PlayerAffection.new()
	recent_deaths = []
	occupied_cells = {}
	saved_player_pos = Vector2.ZERO
	spawn_pos = Vector2.ZERO
	spawn_pending = true        # the world manager picks a random start once the map exists
	population = null
	known_npcs = {}
	job = JobBoard.new()
	_saved_this_session = false
	pending_chunks_data = {}
	has_pending_load = false
	is_building_mode = false
	playtime_seconds = 0.0
	_autosave_timer = 0.0
	is_in_world = true

	var tech: Node = _tech()
	if tech != null:
		tech.reset_state()
	init_chief_line()
	romance = {}
	student = {}
	_apply_start_rules()


## A scenario that starts elsewhere than the Stone Age (rules.json "start"): its era and the
## techs before it, the player's age, pocket money and, for "student", the student's life.
func _apply_start_rules() -> void:
	var st: Dictionary = Rulesets.rules().get("start", {}) if Rulesets.rules().get("start") is Dictionary else {}
	if st.is_empty():
		return
	current_era = clampi(int(st.get("era", 0)), 0, maxi(era_names.size() - 1, 0))
	var tech: Node = _tech()
	if tech != null:
		for t in tech.TECH_TREE:
			if int(t["era"]) < current_era and not tech.unlocked_techs.has(str(t["id"])):
				tech.unlocked_techs.append(str(t["id"]))
	var tm: Node = _time()
	if tm != null and st.has("age"):
		chief_birth = tm.birth_date_for_age(int(st["age"]))
		chief_death_age = maxi(chief_death_age, int(st["age"]) + 40)
	if st.has("coins"):
		resources["coin"] = int(resources.get("coin", 0)) + int(st["coins"])
	if str(st.get("role", "")) == "student":
		student = {"role": "student", "title": str(st.get("title", "Student")), "school_days": 0,
			"attended": 0, "skipped": 0, "day_key": -1, "today": false, "letters": [], "setup": false}


## True when the player is a student (the "Student in the Modern City" scenario).
func is_student() -> bool:
	return str(student.get("role", "")) == "student"

# ---------- Economy ----------
## What the player can use of [param res_type]: the village stock plus their own bag.
func get_resource(res_type: String) -> int:
	return int(resources.get(res_type, 0)) + int(bag.get(res_type, 0))

## True when stock plus bag cover every resource of [param cost] (resource id -> amount).
func has_resources(cost: Dictionary) -> bool:
	for k in cost.keys():
		if get_resource(str(k)) < int(cost[k]):
			return false
	return true

## Pays [param cost] from the village stock first, then from the bag. False (and nothing
## taken) when the two together are short.
func pay(cost: Dictionary) -> bool:
	if not has_resources(cost):
		return false
	for k in cost.keys():
		_take(str(k), int(cost[k]))
	resources_changed.emit()
	return true

## Removes [param amount] of [param res_type]: from the village stock first, then the bag.
func _take(res_type: String, amount: int) -> void:
	var from_stock: int = mini(amount, int(resources.get(res_type, 0)))
	resources[res_type] = int(resources.get(res_type, 0)) - from_stock
	if amount > from_stock:
		bag[res_type] = int(bag.get(res_type, 0)) - (amount - from_stock)
		if int(bag[res_type]) <= 0:
			bag.erase(res_type)

## Fresh resource table: the base resources plus every unique resource, all at 0.
func _default_resources() -> Dictionary:
	var d: Dictionary = (Rulesets.rules()["start_resources"] as Dictionary).duplicate()
	for id in UniqueResources.IDS:
		if not d.has(id):
			d[id] = 0
	return d

## Era display names from rules.json "eras".
func _rule_era_names() -> Array[String]:
	var out: Array[String] = []
	for e in Rulesets.rules()["eras"]:
		out.append(str(e["name"]))
	return out

## Upgrade cost out of each era but the last (an era without "upgrade_cost" ends the list).
func _rule_era_costs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in Rulesets.rules()["eras"]:
		if not (e as Dictionary).has("upgrade_cost"):
			break
		out.append(e["upgrade_cost"])
	return out

## era index -> {"cost", "slot"}: the local-road upgrade out of that era.
func _rule_era_alt_costs() -> Dictionary:
	var out: Dictionary = {}
	var eras: Array = Rulesets.rules()["eras"]
	for i in eras.size():
		if (eras[i] as Dictionary).has("alt_upgrade"):
			out[i] = eras[i]["alt_upgrade"]
	return out

## Adds [param amount] of [param res_type]; marks a unique resource as "ever owned" when amount > 0.
func add_resource(res_type: String, amount: int) -> void:
	resources[res_type] = maxi(0, int(resources.get(res_type, 0)) + amount)
	if amount > 0 and UniqueResources.is_unique(res_type):
		unique_seen[res_type] = true
	resources_changed.emit()

## Pays a single resource: [param amount] of [param res_type] (see [method pay]). False when short.
func spend_resource(res_type: String, amount: int) -> bool:
	return pay({res_type: amount})


# ---------- Personal bag and village stock ----------
# [member resources] is the village stock (the band's camp before a village stands); [member bag]
# is what the player carries. Gathering fills the bag; standing near one of the player's
# storage buildings (rules.json inventory.storage_buildings) or the village puts it in stock.
# Costs are paid from both (pay). Followers carry what does not fit in the player's bag.

## What the player carries: resource -> amount.
var bag: Dictionary = {}
## False: the player's swings pass over their own followers and villagers.
var friendly_fire: bool = true
## True while the player picks a beast for the band to attack (next click).
var band_target_mode: bool = false
## Emitted when an order is given to the band (wait/follow).
signal band_changed

## Defaults of rules.json "inventory": bag sizes, deposit/porter reach (px), storage building ids and
## the by-product rates of hunting.
const INVENTORY_DEFAULTS: Dictionary = {"bag_capacity": 40, "npc_bag_capacity": 25, "deposit_reach": 180.0,
	"storage_buildings": ["campfire", "ancient_tent", "village_granary"], "dig_clay": 1,
	"hide_per_food": 0.2, "bone_per_food": 0.15, "porter_reach": 320.0}

## rules.json "inventory" over INVENTORY_DEFAULTS.
func inventory_rules() -> Dictionary:
	var d: Dictionary = INVENTORY_DEFAULTS.duplicate(true)
	d.merge(Rulesets.rules().get("inventory", {}), true)
	return d

## Resource display name from rules.json "resources" (or the unique-resource table).
func resource_name(res_type: String) -> String:
	for r in Rulesets.rules().get("resources", []):
		if str(r.get("id", "")) == res_type:
			return str(r.get("name", res_type))
	if UniqueResources.DATA.has(res_type):
		return str(UniqueResources.DATA[res_type]["name"])
	return res_type.capitalize()

## Every resource id the game knows, in display order.
func resource_ids() -> Array[String]:
	var out: Array[String] = []
	for r in Rulesets.rules().get("resources", []):
		out.append(str(r.get("id", "")))
	for k in resources.keys():
		if not str(k) in out:
			out.append(str(k))
	return out

## Total number of items in a bag-like dictionary [param b] (resource -> amount).
static func load_of(b: Dictionary) -> int:
	var n: int = 0
	for k in b:
		n += int(b[k])
	return n

## Maximum items the player's bag holds (rules.json inventory.bag_capacity).
func bag_capacity() -> int:
	return int(inventory_rules()["bag_capacity"])

## Puts [param amount] of [param res_type] the player gathered into their bag; what does not
## fit goes to the bags of followers walking near, and the rest is left behind. Returns how
## much the player's band kept.
func pick_up(res_type: String, amount: int) -> int:
	if amount <= 0:
		return 0
	if UniqueResources.is_unique(res_type):
		unique_seen[res_type] = true
	var room: int = maxi(0, bag_capacity() - load_of(bag))
	var into_bag: int = mini(room, amount)
	if into_bag > 0:
		bag[res_type] = int(bag.get(res_type, 0)) + into_bag
	var left: int = amount - into_bag
	if left > 0:
		left -= _give_to_porters(res_type, left)
	resources_changed.emit()
	if left > 0:
		bag_full.emit(res_type, left)
	return amount - left

## Emitted when gathered goods did not fit anywhere: [param lost] items of [param res_type] were left behind.
signal bag_full(res_type: String, lost: int)

## Hands up to [param amount] of [param res_type] to followers near the player that have bag room.
## Returns how many were taken.
func _give_to_porters(res_type: String, amount: int) -> int:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return 0
	var reach: float = float(inventory_rules()["porter_reach"])
	var cap: int = int(inventory_rules()["npc_bag_capacity"])
	var given: int = 0
	for n in followers():
		if given >= amount or n.get("is_wounded") == true or n.global_position.distance_to(player.global_position) > reach:
			continue
		var nb: Dictionary = npc_bag(n)
		var put: int = mini(amount - given, maxi(0, cap - load_of(nb)))
		if put > 0:
			nb[res_type] = int(nb.get(res_type, 0)) + put
			given += put
	return given

## The bag of villager [param npc] (kept in its info, so it is saved with it).
func npc_bag(npc: Node) -> Dictionary:
	var info: Dictionary = npc.get("info")
	if not info.get("bag") is Dictionary:
		info["bag"] = {}
	return info["bag"]

## A storage place of the player's within reach of [param at]: one of their storage
## buildings, or their village. Null when there is none.
func storage_near(at: Vector2) -> Variant:
	var inv: Dictionary = inventory_rules()
	var reach: float = float(inv["deposit_reach"])
	if settled and at.distance_to(settlement_pos) <= float(settlement_rules()["house_reach"]):
		return settlement_pos
	var kinds: Array = inv["storage_buildings"]
	for b in get_tree().get_nodes_in_group("buildings"):
		if not is_instance_valid(b) or not (b is Node2D) or not str(b.get("building_id")) in kinds or _village_owned(b):
			continue
		if (b as Node2D).global_position.distance_to(at) <= reach:
			return (b as Node2D).global_position
	return null

## Moves the player's bag, and the bags of followers near, into the village stock. Returns
## what was stored (resource -> amount).
func deposit_bags(at: Vector2) -> Dictionary:
	var moved: Dictionary = {}
	for k in bag:
		moved[k] = int(moved.get(k, 0)) + int(bag[k])
	bag.clear()
	var reach: float = float(inventory_rules()["porter_reach"])
	for n in followers():
		if n.global_position.distance_to(at) > reach * 1.5:
			continue
		var nb: Dictionary = npc_bag(n)
		for k in nb:
			moved[k] = int(moved.get(k, 0)) + int(nb[k])
		nb.clear()
	for k in moved:
		resources[k] = int(resources.get(k, 0)) + int(moved[k])
	if not moved.is_empty():
		resources_changed.emit()
	return moved


# ---------- Band orders ----------
## Order of follower [param npc]: "" (follow while the band wanders, stay home once
## settled), "wait" (stay where told) or "follow" (follow even from the village).
func band_order(npc: Node) -> String:
	return str((npc.get("info") as Dictionary).get("band_order", ""))

## Gives every follower the order [param order] ("", "wait" or "follow"); a waiting one
## stays where it stands now.
func order_band(order: String) -> void:
	for n in followers():
		var info: Dictionary = n.get("info")
		info["band_order"] = order
		if order == "wait":
			info["wait_pos"] = n.global_position
		if n.has_method("apply_band_order"):
			n.apply_band_order()
	band_changed.emit()

## Sends every able follower within reach at [param beast]. Returns how many went.
func order_attack(beast: Node2D) -> int:
	var count: int = 0
	for n in followers():
		if n.get("is_wounded") == true or n.global_position.distance_to(beast.global_position) > 1100.0:
			continue
		if n.has_method("join_hunt"):
			n.join_hunt(beast)
			count += 1
	return count

## Calls every follower back from a fight.
func order_stand_down() -> void:
	for n in followers():
		if n.has_method("stand_down"):
			n.stand_down()

## Whether a swing of the player's may hurt [param npc]: always with friendly fire on; with
## it off, never their own followers and villagers.
func may_strike(npc: Node) -> bool:
	return friendly_fire or npc.get("is_recruited") != true

## The number of people in the player's band or village, the player included.
func band_size() -> int:
	return 1 + followers().size()

# ---------- Buildings (era + technology) ----------
## Why building [param b_id] cannot be built now (era, technology, village or people missing), or "" when it is open.
func get_building_lock_reason(b_id: String) -> String:
	if not buildings.has(b_id):
		return "Unknown building"
	var b: Dictionary = buildings[b_id]
	var need_era: int = int(b.get("era", 0))
	if current_era < need_era:
		return "Needs %s" % era_names[clampi(need_era, 0, era_names.size() - 1)]
	var req_tech: String = str(b.get("req_tech", ""))
	if req_tech != "":
		var tech: Node = _tech()
		if tech != null and not tech.is_tech_unlocked(req_tech):
			return "Research: %s" % tech.get_tech_name(req_tech)
	# Big buildings take many hands: a lone wanderer raises only a fire and small shelters.
	if bool(b.get("needs_village", false)) and not settled:
		return "Needs a village"
	var need_people: int = int(b.get("min_people", 1))
	if band_size() < need_people:
		return "Needs %d people" % need_people
	return ""

## True when [method get_building_lock_reason] has nothing to report.
func is_building_unlocked(b_id: String) -> bool:
	return get_building_lock_reason(b_id) == ""

## True when building [param b_id] is unlocked and the stock plus bag pay its cost.
func can_afford_building(b_id: String) -> bool:
	if not buildings.has(b_id):
		return false
	if not is_building_unlocked(b_id):
		return false
	return has_resources(buildings[b_id].get("cost", {}))

## Pays the cost of [param b_id] and marks grid [param cell] as occupied by it. False when not allowed.
## The building node itself is spawned by the build scripts.
func purchase_building(b_id: String, cell: Vector2i) -> bool:
	if not can_afford_building(b_id):
		return false
	pay(buildings[b_id].get("cost", {}))
	occupied_cells[cell] = b_id
	return true

# ---------- ERA ----------
## Resource cost to leave the current era by [param path] (PATH_METAL standard, PATH_LOCAL
## local road). Returns {} at the top era or when this era has no road of that kind.
func get_era_cost(path: String = PATH_METAL) -> Dictionary:
	if current_era >= era_names.size() - 1 or current_era >= era_upgrade_costs.size():
		return {}
	if path == PATH_LOCAL:
		var alt: Dictionary = era_upgrade_alt_costs.get(current_era, {}) as Dictionary
		return alt.get("cost", {}) as Dictionary
	return era_upgrade_costs[current_era]

## True when the resources cover the era-upgrade cost of [param path].
func can_afford_era_cost(path: String = PATH_METAL) -> bool:
	var cost: Dictionary = get_era_cost(path)
	if cost.is_empty():
		return false
	return has_resources(cost)

## {ok, reason}: whether the tech gate of the next era is met (asks SurvivalTechSystem.check_era_techs).
func get_era_tech_gate() -> Dictionary:
	var tech: Node = _tech()
	if tech != null and tech.has_method("check_era_techs"):
		return tech.check_era_techs()
	return { "ok": true, "reason": "" }

## True when the era can be upgraded by [param path] (cost affordable and tech gate met).
func can_upgrade_era(path: String = PATH_METAL) -> bool:
	if not can_afford_era_cost(path):
		return false
	return bool(get_era_tech_gate().get("ok", true))

## Pays the standard or local-road cost of [param path] and advances the era.
func upgrade_era(path: String = PATH_METAL) -> bool:
	if not can_upgrade_era(path):
		return false
	pay(get_era_cost(path))
	current_era += 1
	resources_changed.emit()
	era_upgraded.emit()
	return true

## Records that [param slot] (an era's alt_upgrade "slot" or a tech's "path_slot") was reached by [param path]
## (PATH_METAL | PATH_LOCAL) and emits culture_path_changed with the overall culture path.
func set_path_choice(slot: String, path: String) -> void:
	if slot == "":
		return
	path_choices[slot] = path
	culture_path_changed.emit(get_culture_path())

## Overall culture: "local" if any choice is local, else "metal" if any is metal, else "".
func get_culture_path() -> String:
	var values: Array = path_choices.values()
	if values.has(PATH_LOCAL):
		return PATH_LOCAL
	if values.has(PATH_METAL):
		return PATH_METAL
	return ""

## Debug: jumps to era [param idx] without cost or requirements (used by SurvivalTechSystem debug helpers).
func debug_set_era(idx: int) -> void:
	current_era = clampi(idx, 0, era_names.size() - 1)
	resources_changed.emit()
	era_upgraded.emit()

# ---------- Save and load (manual slots and autosave kept apart) ----------
## The file of manual slot [param slot_idx]: its world file, or its old .dat save while
## the slot has not been saved since.
func get_manual_slot_path(slot_idx: int) -> String:
	return _existing_save("%smanual_%d.json" % [SAVE_DIR, slot_idx], "%smanual_%d.dat" % [SAVE_DIR, slot_idx])

## The autosave file: the world file, or the old .dat autosave while there is no new one.
func autosave_path() -> String:
	return _existing_save(AUTOSAVE_PATH, AUTOSAVE_PATH_OLD)

## [param json_path] unless only the old-format [param old_path] exists, then that.
func _existing_save(json_path: String, old_path: String) -> String:
	if not FileAccess.file_exists(json_path) and FileAccess.file_exists(old_path):
		return old_path
	return json_path

## Writes the current state as a world file to [param path].
## A slot's old .dat save is deleted once its world file is written over it.
func _write_world_file(path: String, label: String, is_auto: bool) -> bool:
	var doc: Dictionary = WorldFile.from_state(_collect_current_state(label, is_auto), population)
	var ok: bool = WorldFile.write(path, doc, false)
	if not ok:
		return false
	_saved_this_session = true
	var old: String = path.get_basename() + ".dat"
	if path.begins_with(SAVE_DIR) and FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
	if debug_world:
		_write_debug_copy(doc)
	return true

## Writes the world as it is now to user://debug/<world>/world.json (debug-world mode);
## the path to open in an editor is printed the first time.
func write_debug_world() -> void:
	if _can_save_now():
		_write_debug_copy(WorldFile.from_state(_collect_current_state("Debug", true), population))

func _write_debug_copy(doc: Dictionary) -> void:
	var path: String = DEBUG_DIR + _debug_folder(world_name) + "/world.json"
	var first: bool = not FileAccess.file_exists(path)
	if WorldFile.write(path, doc, true) and first:
		print("[debug-world] %s" % ProjectSettings.globalize_path(path))


## Folder name under user://debug/ for world [param w_name].
static func _debug_folder(w_name: String) -> String:
	var f: String = w_name.to_lower().validate_filename().replace(" ", "_")
	return f if f != "" else "world"


## Removes debug world files that no save stands behind: the folder of a world with no save
## file left, and the current world's folder when this session never saved. Called at start,
## when the player leaves a world, and after a save is deleted.
func prune_debug_worlds(leaving_world: bool = false) -> void:
	var dir := DirAccess.open(DEBUG_DIR)
	if dir == null:
		return
	var kept: Dictionary = {}
	for path in _all_save_paths():
		kept[_debug_folder(_save_world_name(path))] = true
	if leaving_world and not _saved_this_session:
		kept.erase(_debug_folder(world_name))
	for folder in dir.get_directories():
		if kept.has(folder):
			continue
		var sub: String = DEBUG_DIR + folder
		for f in DirAccess.get_files_at(sub):
			DirAccess.remove_absolute(sub + "/" + f)
		DirAccess.remove_absolute(sub)


## Every save file there is: autosave, manual slots (world file or old .dat), extras.
func _all_save_paths() -> Array[String]:
	var out: Array[String] = []
	for p in [autosave_path(), get_manual_slot_path(1), get_manual_slot_path(2), get_manual_slot_path(3)]:
		if FileAccess.file_exists(p):
			out.append(p)
	out.append_array(get_extra_save_files())
	return out


## The save written most recently (any slot), or "" when there is none. The main menu
## continues from it and paints its backdrop from it.
func latest_save_path() -> String:
	var best: String = ""
	var best_time: int = -1
	for p in _all_save_paths():
		var t: int = FileAccess.get_modified_time(p)
		if t > best_time:
			best_time = t
			best = p
	return best


## The world name stored in the save at [param path], read cheaply: a world file keeps it
## near the top, so only the first few kilobytes are read.
func _save_world_name(path: String) -> String:
	if path.get_extension().to_lower() == "json":
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			return ""
		var head: String = f.get_buffer(4096).get_string_from_utf8()
		f.close()
		var re := RegEx.create_from_string('"world_name"\\s*:\\s*"((?:[^"\\\\]|\\\\.)*)"')
		var m: RegExMatch = re.search(head)
		return str(JSON.parse_string('"%s"' % m.get_string(1))) if m else ""
	return str(read_save_metadata(path).get("world_name", ""))

## Gathers everything to save into one flat Dictionary (WorldFile.from_state turns it into the
## world file). [param save_label] is the name shown in the slot list, [param is_auto] marks autosaves.
## Reads the live player, world manager chunks, SurvivalTechSystem and TimeManager.
func _collect_current_state(save_label: String, is_auto: bool) -> Dictionary:
	var p_pos: Vector2 = saved_player_pos
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		# The world wraps around: always save positions in wrapped coordinates (-16000..15999 tiles).
		p_pos = WorldGen.wrap_pos(player.global_position)
		if "custom_appearance" in player:
			player_appearance = player.custom_appearance.duplicate(true)

	var chunks_snapshot: Dictionary = pending_chunks_data
	var wm := get_tree().get_first_node_in_group("world_manager")
	if wm and wm.has_method("export_chunks_data"):
		chunks_snapshot = wm.export_chunks_data()

	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var timestamp_str: String = "%04d-%02d-%02d %02d:%02d" % [
		dt["year"], dt["month"], dt["day"], dt["hour"], dt["minute"]
	]

	var tech_state: Dictionary = {}
	var tech: Node = _tech()
	if tech != null:
		tech_state = tech.export_state()

	return {
		"world_gen_version": WORLD_GEN_VERSION,
		"spawn_pos": spawn_pos,
		"health": health,
		"max_health": max_health,
		"has_home_tent": has_home_tent,
		"home_tent_pos": WorldGen.wrap_pos(home_tent_pos),
		"settled": settled,
		"settlement_pos": WorldGen.wrap_pos(settlement_pos),
		"settlement_name": settlement_name,
		"save_label": save_label,
		"is_autosave": is_auto,
		"timestamp": timestamp_str,
		"playtime": playtime_seconds,
		"world_name": world_name,
		"world_seed": world_seed,
		"ruleset": {"id": str(Rulesets.info.get("id", "")), "version": str(Rulesets.info.get("version", ""))},
		"player_name": player_name,
		"player_appearance": Rulesets.look_to_ids(player_appearance),
		"player_pos": p_pos,
		"current_era": current_era,
		"resources": resources.duplicate(true),
		"bag": bag.duplicate(true),
		"friendly_fire": friendly_fire,
		"unique_seen": unique_seen.duplicate(true),
		"path_choices": path_choices.duplicate(true),
		"occupied_cells": occupied_cells.duplicate(true),
		"chunks": chunks_snapshot,
		"villagers_data": _looks_in_profiles(serialize_all_active_npcs(), true),
		"npc_spawn_counter": _npc_spawn_counter,
		"tech_state": tech_state,
		"time_state": _time_state(),
		"villager_bonds": villager_bonds.bonds.duplicate(),
		"affection": affection.to_dict(),
		"recent_deaths": recent_deaths.duplicate(true),
		"known_npcs": known_npcs.keys(),
		"job": job.to_dict(),
		"student": student.duplicate(true),
		"romance": romance.duplicate(true),
		"chief_line": {
			"birth": chief_birth.duplicate(),
			"death_age": chief_death_age,
			"generation": chief_generation,
			"heir": _looks_in_profiles([heir], true)[0] if not heir.is_empty() else {},
		},
	}

## Writes the autosave. False when nothing can be saved now.
func save_autosave() -> bool:
	if not _can_save_now():
		return false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	return _write_world_file(AUTOSAVE_PATH, "Autosave", true)

## Writes manual slot [param slot_idx] (1-based). False when nothing can be saved now.
func save_manual(slot_idx: int) -> bool:
	if not _can_save_now():
		return false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var normalized_slot: int = maxi(1, slot_idx)
	return _write_world_file("%smanual_%d.json" % [SAVE_DIR, normalized_slot], "Manual Slot %d" % normalized_slot, false)

## The save at [param path] as one flat dictionary (the shape _collect_current_state
## makes), from a world file or an old .dat save; a world file adds "population".
func read_save_metadata(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	if path.get_extension().to_lower() == "json":
		return WorldFile.to_state(WorldFile.read(path))
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return {}
	var data: Variant = file.get_var()
	file.close()
	if data is Dictionary and not data.is_empty():
		return data

	# Fallback: the file may be a JSON text save.
	var txt: String = FileAccess.get_file_as_string(path)
	if txt.strip_edges() != "":
		var parsed: Variant = JSON.parse_string(txt)
		if parsed is Dictionary and not parsed.is_empty():
			return parsed
	return {}

## Save files in the save folder or user:// that are not the autosave or a standard slot (imported or renamed saves).
func get_extra_save_files() -> Array[String]:
	var known_paths: Array[String] = [AUTOSAVE_PATH, AUTOSAVE_PATH_OLD]
	for i in range(1, 4):
		known_paths.append("%smanual_%d.json" % [SAVE_DIR, i])
		known_paths.append("%smanual_%d.dat" % [SAVE_DIR, i])
	var extras: Array[String] = []
	for folder in [SAVE_DIR, "user://"]:
		var dir := DirAccess.open(folder)
		if not dir:
			continue
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir():
				var ext: String = fname.get_extension().to_lower()
				if ext in ["dat", "save", "json"]:
					var full_path: String = folder + fname
					if not known_paths.has(full_path) and not extras.has(full_path):
						if not read_save_metadata(full_path).is_empty():
							extras.append(full_path)
			fname = dir.get_next()
		dir.list_dir_end()
	return extras

## Loads the save at [param path] into the session state (era, stock, bag, villagers, tech, calendar, chief line,
## bonds, affection, job...) and sets has_pending_load so the world scene applies it. Returns false when the
## file is missing or empty. Saves from an older world generator keep era/resources but drop the map.
## A save whose ruleset is not installed (e.g. an old "dunia_purba" save) or whose data does not
## match its ruleset is refused before anything changes: the session, the active ruleset and the
## file stay as they were, [member last_load_error] says why, [signal load_failed] is emitted and a
## notice is shown to the player.
func load_from_path(path: String) -> bool:
	last_load_error = ""
	var data: Dictionary = read_save_metadata(path)
	if data.is_empty():
		return _refuse_load("This save could not be read: the file is missing, empty or damaged.")
	# The world was made under its own ruleset; its peoples follow from that ruleset and the seed.
	var raw_rs: Variant = data.get("ruleset", null)
	var saved_rs: String = str((raw_rs as Dictionary).get("id", "")) if raw_rs is Dictionary else ""
	if saved_rs == "":
		return _refuse_load("This save was made by an older version of the game and can no longer be loaded. Please start a new world.")
	if not Rulesets.list_rulesets().has(saved_rs):
		return _refuse_load("This save uses the scenario \"%s\", which is not installed. Saves from older versions of the game cannot be loaded. Please start a new world." % saved_rs)
	var prev_rs: String = str(Rulesets.info.get("id", ""))
	if saved_rs != prev_rs and not Rulesets.activate(saved_rs):
		return _refuse_load("The scenario \"%s\" of this save could not be loaded:\n%s" % [saved_rs, "\n".join(Rulesets.errors)])
	var mismatch: String = _save_mismatch(data)
	if mismatch != "":
		# Put the ruleset of the session that is still running back, with its world's peoples.
		if saved_rs != prev_rs and prev_rs != "":
			Rulesets.activate(prev_rs)
			if is_in_world:
				Rulesets.prepare_world(world_seed)
		return _refuse_load("This save does not match the scenario \"%s\" (%s). It may come from an older version of the game. Please start a new world." % [saved_rs, mismatch])

	# The world file holds the population; an old save gets it built from the seed and start.
	population = null
	_saved_this_session = false

	world_name = data.get("world_name", "Ancient World")
	world_seed = int(data.get("world_seed", 20260513))
	Rulesets.prepare_world(world_seed)
	player_name = data.get("player_name", "Village Chief")
	player_appearance = CustomHair.clean_look(Rulesets.look_from_ids(data.get("player_appearance", { "skin_index": 1, "hair_index": 0, "hair_style": 2, "face_shape": 0, "outfit_index": 0 })))
	current_era = int(data.get("current_era", 0))
	# Merge over defaults so older saves (without unique resources) gain the new keys at 0
	resources = _default_resources()
	var loaded_res: Dictionary = data.get("resources", {})
	for k in loaded_res.keys():
		resources[k] = int(loaded_res[k])
	bag = {}
	for k in (data.get("bag", {}) as Dictionary):
		bag[str(k)] = int(data["bag"][k])
	friendly_fire = bool(data.get("friendly_fire", true))
	unique_seen = (data.get("unique_seen", {}) as Dictionary).duplicate(true)
	path_choices = (data.get("path_choices", {}) as Dictionary).duplicate(true)
	playtime_seconds = float(data.get("playtime", 0.0))
	max_health = int(data.get("max_health", 100))
	health = clampi(int(data.get("health", max_health)), 1, max_health)
	is_dead = false
	villagers_data.clear()
	_npc_spawn_counter = int(data.get("npc_spawn_counter", 0))

	var save_ver: int = int(data.get("world_gen_version", 1))
	if save_ver < WORLD_GEN_VERSION:
		# Save from an old world generator: the map is totally different. Era, resources and look are kept;
		# buildings, chunks and villagers are dropped and a new start point is chosen.
		pending_chunks_data = {}
		occupied_cells = {}
		has_home_tent = false
		home_tent_pos = Vector2.ZERO
		saved_player_pos = Vector2.ZERO
		spawn_pos = Vector2.ZERO
		spawn_pending = true
		_npc_spawn_counter = 0
	else:
		var raw_pos: Variant = data.get("player_pos", Vector2.ZERO)
		saved_player_pos = raw_pos if raw_pos is Vector2 else Vector2.ZERO
		var raw_spawn: Variant = data.get("spawn_pos", Vector2.ZERO)
		spawn_pos = raw_spawn if raw_spawn is Vector2 else Vector2.ZERO
		spawn_pending = false
		occupied_cells = data.get("occupied_cells", {}).duplicate(true)
		pending_chunks_data = data.get("chunks", {}).duplicate(true)
		has_home_tent = bool(data.get("has_home_tent", false))
		var raw_tent: Variant = data.get("home_tent_pos", Vector2.ZERO)
		home_tent_pos = raw_tent if raw_tent is Vector2 else Vector2.ZERO
		settled = bool(data.get("settled", false))
		var raw_set: Variant = data.get("settlement_pos", Vector2.ZERO)
		settlement_pos = raw_set if raw_set is Vector2 else Vector2.ZERO
		settlement_name = str(data.get("settlement_name", ""))
		for v in _looks_in_profiles(Rulesets.dicts(data.get("villagers_data", [])), false):
			villagers_data.append(v)
		_npc_spawn_counter = int(data.get("npc_spawn_counter", villagers_data.size()))
		if data.get("population") is Dictionary:
			population = WorldPopulation.from_dict(world_seed, data["population"])

	# Tech progress (an old save without "tech_state" counts the techs of earlier eras as known).
	var tech: Node = _tech()
	if tech != null:
		var ts: Variant = data.get("tech_state", {})
		tech.import_state(ts if ts is Dictionary else {})

	# Calendar and the chief's line; an older save has neither: default date, a chief of the
	# starting age born that many years before it, and a freshly drawn age of death.
	var tm_load: Node = get_node_or_null("/root/TimeManager")
	if tm_load != null:
		tm_load.import_state(data.get("time_state", {}))
	_import_chief_line(data.get("chief_line", {}))
	# Story 011: an older save has no grown bonds; every pair falls back to the starting rule
	villager_bonds = VillagerBonds.new()
	var raw_bonds: Variant = data.get("villager_bonds", {})
	if raw_bonds is Dictionary:
		villager_bonds.bonds = (raw_bonds as Dictionary).duplicate()
	# An older save has no affection record: everyone starts from the rule, and villagers
	# saved with a relationship keep it (VillagerNPC.setup_from_profile).
	var raw_aff: Variant = data.get("affection", {})
	affection = PlayerAffection.from_dict(raw_aff if raw_aff is Dictionary else {})
	known_npcs = {}
	for id in data.get("known_npcs", []):
		known_npcs[str(id)] = true
	job = JobBoard.from_dict(data.get("job", {}) if data.get("job", {}) is Dictionary else {})
	student = (data.get("student", {}) as Dictionary).duplicate(true) if data.get("student", {}) is Dictionary else {}
	romance = (data.get("romance", {}) as Dictionary).duplicate(true) if data.get("romance", {}) is Dictionary else {}
	recent_deaths = []
	for d in data.get("recent_deaths", []):
		if d is Dictionary:
			recent_deaths.append(d)

	has_pending_load = true
	is_building_mode = false
	_autosave_timer = 0.0
	is_in_world = true
	return true


## Why the last [method load_from_path] refused its save, in words for the player; "" after a
## load that worked.
var last_load_error: String = ""
## Emitted when [method load_from_path] refuses a save; [param message] is shown to the player.
signal load_failed(message: String)


## Records [param message] as the reason a save was refused, tells the player, and returns false
## (so a caller can write [code]return _refuse_load(...)[/code]). Nothing is written to disk.
func _refuse_load(message: String) -> bool:
	last_load_error = message
	push_warning("[GameManager] save not loaded: " + message)
	load_failed.emit(message)
	_show_load_notice(message)
	return false


## Shows [param message] in a small dialog over whatever screen is open (main menu or HUD).
func _show_load_notice(message: String) -> void:
	if not is_inside_tree():
		return
	var dlg := AcceptDialog.new()
	dlg.title = "Cannot load this save"
	dlg.dialog_text = message
	dlg.dialog_autowrap = true
	dlg.min_size = Vector2i(420, 0)
	dlg.process_mode = Node.PROCESS_MODE_ALWAYS
	dlg.confirmed.connect(dlg.queue_free)
	dlg.canceled.connect(dlg.queue_free)
	get_tree().root.add_child(dlg)
	dlg.popup_centered()


## What in save [param data] the active ruleset does not know, in a few words; "" when the save
## fits it. Checks only what loading would otherwise trip over: the resource ids of the stock and
## the bag, the era index, building ids, researched techs, cultural path choices and the chief's
## look. Old saves made before the ids were renamed fail here.
func _save_mismatch(data: Dictionary) -> String:
	var rules: Dictionary = Rulesets.rules()
	var known_res: Dictionary = {}
	for k in (rules.get("start_resources", {}) as Dictionary):
		known_res[str(k)] = true
	for r in Rulesets.dicts(rules.get("resources", [])):
		known_res[str(r.get("id", ""))] = true
	for id in UniqueResources.IDS:
		known_res[str(id)] = true
	for key in ["resources", "bag"]:
		var store: Variant = data.get(key, {})
		if not store is Dictionary:
			return "its %s are not a list of amounts" % key
		for k in store:
			if not known_res.has(str(k)):
				return "unknown resource \"%s\"" % str(k)
	var era_count: int = (rules.get("eras", []) as Array).size()
	var era: Variant = data.get("current_era", 0)
	if not (era is int or era is float) or int(era) < 0 or int(era) >= era_count:
		return "unknown era %s" % str(era)
	var cells: Variant = data.get("occupied_cells", {})
	if not cells is Dictionary:
		return "its building grid is damaged"
	var known_buildings: Dictionary = rules.get("buildings", {})
	for c in cells:
		if not known_buildings.has(str(cells[c])):
			return "unknown building \"%s\"" % str(cells[c])
	var ts: Variant = data.get("tech_state", {})
	if not ts is Dictionary:
		return "its technology record is damaged"
	var known_techs: Dictionary = {}
	for t in Rulesets.dicts(rules.get("techs", [])):
		known_techs[str(t.get("id", ""))] = true
	var unlocked: Variant = (ts as Dictionary).get("unlocked_techs", [])
	if not unlocked is Array:
		return "its technology record is damaged"
	for t in unlocked:
		if not known_techs.has(str(t)):
			return "unknown technology \"%s\"" % str(t)
	var paths: Variant = data.get("path_choices", {})
	if not paths is Dictionary:
		return "its cultural path record is damaged"
	for slot in paths:
		if not str(paths[slot]) in [PATH_METAL, PATH_LOCAL]:
			return "unknown cultural path \"%s\"" % str(paths[slot])
	var look: Variant = data.get("player_appearance", null)
	if look != null:
		if not look is Dictionary or not Rulesets.is_id_look(look):
			return "the chief's look is in an old format"
		var race_id: String = str((look as Dictionary).get("race", ""))
		if race_id != "" and str(Rulesets.race(race_id).get("id", "")) != race_id:
			return "unknown race \"%s\"" % race_id
	if not data.get("villagers_data", []) is Array:
		return "its villager list is damaged"
	return ""

## Remembers that the player has talked with villager [param npc_id].
func mark_npc_known(npc_id: String) -> void:
	if npc_id != "":
		known_npcs[npc_id] = true


## Age in years now of world character [param character_id] (WorldPopulation); -1 when
## unknown.
func character_age(character_id: String) -> int:
	if population == null:
		return -1
	var c: Dictionary = population.character(character_id)
	if c.is_empty():
		return -1
	var end: int = int(c["died"]) if c["died"] != null else years_since_start()
	return end - int(c["born"])


## Whole years since the world began (the population's year 0).
func years_since_start() -> int:
	var tm: Node = get_node_or_null("/root/TimeManager")
	return int(tm.year) - TimeManager.START_YEAR if tm != null else 0


## Deletes the save at [param path]. Deleting a slot's world file also deletes that slot's
## old .dat save, which would otherwise show in the emptied slot again.
func delete_save_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if path.begins_with(SAVE_DIR) and path.get_extension() == "json":
		var old: String = path.get_basename() + ".dat"
		if FileAccess.file_exists(old):
			DirAccess.remove_absolute(old)
	prune_debug_worlds()

## Autosaves if possible, tidies debug files and quits the game.
func quit_game_with_autosave() -> void:
	if _can_save_now():
		save_autosave()
	prune_debug_worlds(true)
	get_tree().quit()

# ---------- Health, home tent and respawn ----------
## Hurts the player by [param amount]: armor reduces it (SurvivalTechSystem), an active conversation ends,
## and at 0 health the chief dies (chief_dies("combat")).
func take_player_damage(amount: int) -> void:
	if is_dead or not is_in_world:
		return
	var dmg: int = amount
	var tech: Node = _tech()
	if tech != null and tech.has_method("modify_incoming_damage"):
		dmg = tech.modify_incoming_damage(amount)
	health = maxi(0, health - dmg)
	if dmg > 0:
		conversation_interrupted.emit(null)
	health_changed.emit(health, max_health)
	if health <= 0:
		chief_dies("combat")

## Restores [param amount] health, capped at max_health.
func heal_player(amount: int) -> void:
	if is_dead:
		return
	health = mini(max_health, health + amount)
	health_changed.emit(health, max_health)

## Eats 2 food (bag first, then village stock) to heal 25. False when full health, dead or too little food.
func eat_food_to_heal() -> bool:
	if is_dead or health >= max_health:
		return false
	# The player eats from their own bag first, then from the village stock.
	if get_resource("food") < 2:
		return false
	var from_bag: int = mini(2, int(bag.get("food", 0)))
	bag["food"] = int(bag.get("food", 0)) - from_bag
	if int(bag["food"]) <= 0:
		bag.erase("food")
	resources["food"] = int(resources.get("food", 0)) - (2 - from_bag)
	resources_changed.emit()
	heal_player(25)
	return true

## Makes the tent at [param tent_world_pos] the respawn point.
func claim_home_tent(tent_world_pos: Vector2) -> void:
	has_home_tent = true
	home_tent_pos = tent_world_pos
	home_tent_changed.emit(true, home_tent_pos)

## True when [param tent_world_pos] is the tent already claimed (within 18 px, world wrap aware).
func is_claimed_home_tent(tent_world_pos: Vector2) -> bool:
	return has_home_tent and WorldGen.torus_dist_px(home_tent_pos, tent_world_pos) < 18.0

## Where the player returns after death: beside the home tent, else the start point.
func get_respawn_position() -> Vector2:
	if has_home_tent:
		return home_tent_pos + Vector2(0.0, 26.0)
	return spawn_pos

# ---------- The chief's line (story 003) ----------
## The TimeManager autoload, or null.
func _time() -> Node:
	return get_node_or_null("/root/TimeManager")

## Calendar state for the save file ({} when there is no clock).
func _time_state() -> Dictionary:
	var tm: Node = _time()
	return tm.export_state() if tm != null else {}

## A new world: the calendar restarts and the first chief is a young adult with an age of
## death drawn from the lifespan range.
func init_chief_line() -> void:
	var tm: Node = _time()
	if tm != null:
		tm.reset()
	chief_generation = 1
	heir = {}
	last_death_cause = ""
	chief_birth = tm.birth_date_for_age(TimeManager.CHIEF_START_AGE) if tm != null else {}
	chief_death_age = _draw_death_age()

## Restores birth, generation, heir and age of death from a save's "chief_line" [param raw]; missing parts get defaults.
func _import_chief_line(raw: Variant) -> void:
	var tm: Node = _time()
	var line: Dictionary = raw if raw is Dictionary else {}
	heir = (line.get("heir", {}) as Dictionary).duplicate(true) if line.get("heir", {}) is Dictionary else {}
	if not heir.is_empty():
		heir = _looks_in_profiles([heir], false)[0]
	chief_generation = maxi(int(line.get("generation", 1)), 1)
	last_death_cause = ""
	var birth: Variant = line.get("birth", {})
	if birth is Dictionary and not (birth as Dictionary).is_empty():
		chief_birth = (birth as Dictionary).duplicate()
	else:
		chief_birth = tm.birth_date_for_age(TimeManager.CHIEF_START_AGE) if tm != null else {}
	chief_death_age = int(line.get("death_age", 0))
	if chief_death_age <= 0:
		chief_death_age = _draw_death_age()

## Age of death for the chief now leading: a draw from the lifespan range, repeatable for the
## same world and generation.
func _draw_death_age() -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d" % [world_seed, chief_generation])
	return rng.randi_range(TimeManager.LIFESPAN_MIN, TimeManager.LIFESPAN_MAX)

## The chief's age in full years (0 before the line exists).
func get_chief_age() -> int:
	var tm: Node = _time()
	if tm == null or chief_birth.is_empty():
		return 0
	return tm.age_of(chief_birth)

## Month tick from TimeManager: closes the job month, and kills the chief of old age at the drawn age.
func _on_month_passed(_month: int, _year: int) -> void:
	if is_in_world and not is_dead:
		_close_job_month()
	if is_in_world and not is_dead and chief_death_age > 0 and get_chief_age() >= chief_death_age:
		chief_dies("old_age")


# ---------- Jobs (design/social-ladder.md section 2) ----------
## Takes job [param job_id] from village [param village_id]; false when the village will not
## hire the player (relation below jobs.json settings.min_relation) or a job is held.
func take_job(job_id: String, village_id: String) -> bool:
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	if job.job_id != "" or vdm == null or not vdm.villages.has(village_id):
		return false
	var v: Dictionary = vdm.villages[village_id]
	if int(v.get("relation", 0)) < int(Rulesets.job_settings().get("min_relation", 0)):
		return false
	job.take(job_id, village_id, str(v["village_name"]))
	job_changed.emit()
	return true


## Leaves the job; the village takes it a little ill (settings.relation_quit).
func quit_job() -> void:
	if job.job_id == "":
		return
	var v_id: String = job.village_id
	job.quit()
	_job_relation(v_id, int(Rulesets.job_settings().get("relation_quit", 0)))
	job_changed.emit()


## Hands in what the player owes this month from their stores; returns what was taken.
func deliver_job_quota() -> Dictionary:
	var have: Dictionary = {}
	for r in job.remaining():
		have[r] = get_resource(r)
	var taken: Dictionary = job.deliver(have)
	for r in taken:
		spend_resource(r, int(taken[r]))
	if not taken.is_empty():
		job_changed.emit()
	return taken


## Called after SurvivalTechSystem successfully crafts an item; records craft-based job progress.
func _on_item_crafted(recipe_id: String) -> void:
	if job != null and job.record_craft(recipe_id):
		job_changed.emit()


## [param amount] of [param res] gathered by [param source] ("gather" or "hunt"), raised by
## the player's job skill. Fractions are carried until they make a whole one.
func skilled_yield(res: String, amount: int, source: String) -> int:
	var extra: float = float(amount) * (job.yield_mult(res, source) - 1.0) + float(_skill_yield_carry.get(res, 0.0))
	var whole: int = int(floor(extra))
	_skill_yield_carry[res] = extra - float(whole)
	return amount + whole


## Month end for the player's job (called from the month tick): pays the wage, or records a missed quota /
## dismissal, shows a job_notice, and changes the home village's opinion of the player.
func _close_job_month() -> void:
	var v_id: String = job.village_id
	var r: Dictionary = job.month_end()
	match str(r["outcome"]):
		"none":
			return
		"paid":
			var parts: Array[String] = []
			for res in r["pay"]:
				add_resource(res, int(r["pay"][res]))
				parts.append("%d %s" % [int(r["pay"][res]), res])
			job_notice.emit("Wages as %s from %s village: %s" % [r["job"], r["village"], ", ".join(parts)])
		"missed":
			job_notice.emit("You missed this month's target as %s for %s village. Miss it again and you will be dismissed." % [r["job"], r["village"]])
		"dismissed":
			job_notice.emit("%s village has dismissed you as %s." % [r["village"], r["job"]])
	_job_relation(v_id, int(r.get("relation", 0)))
	job_changed.emit()


## Changes the relation of village [param village_id] (VillageDiplomacyManager) by [param delta].
func _job_relation(village_id: String, delta: int) -> void:
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	if delta != 0 and vdm != null and vdm.villages.has(village_id):
		vdm.modify_village_relation(village_id, delta)

## The chief dies of [param cause] ("old_age" or "combat"); an heir is made if none is waiting.
## play continues after the HUD's succession screen calls continue_as_heir().
func chief_dies(cause: String) -> void:
	if is_dead:
		return
	health = 0
	is_dead = true
	last_death_cause = cause
	ensure_heir()
	health_changed.emit(health, max_health)
	player_died.emit()

## The heir waiting to lead, made at its simplest when there is none: the chief's look with a
## new hair colour and a new name of the same gender, a young adult.
func ensure_heir() -> Dictionary:
	if not heir.is_empty():
		return heir
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("heir:%d:%d" % [world_seed, chief_generation])
	var look: Dictionary = player_appearance.duplicate(true)
	var race: Dictionary = Rulesets.race_of(look)
	look["hair_index"] = rng.randi_range(0, (race["hair"] as Array).size() - 1)
	look.erase("custom_hair")   # the heir's hair is their own: a painted style belongs to the chief who made it
	var female: bool = str(look.get("gender", "male")) == "female"
	var names: Array[String] = race_names(race, female)
	var new_name: String = names[rng.randi_range(0, names.size() - 1)]
	if new_name == player_name:
		new_name = names[(names.find(new_name) + 1) % names.size()]
	heir = {"name": new_name, "appearance": look, "age": TimeManager.HEIR_AGE}
	return heir

## The heir takes over after the chief's death. Resources, techs, era and buildings stay as they
## are (they belong to the village, not the person); the heir gets a name, a look, a birth date
## and an age of death of their own, and appears at the home tent.
func continue_as_heir() -> void:
	var h: Dictionary = ensure_heir()
	var old_name: String = player_name
	player_name = str(h.get("name", player_name))
	player_appearance = (h.get("appearance", player_appearance) as Dictionary).duplicate(true)
	chief_generation += 1
	var tm: Node = _time()
	chief_birth = tm.birth_date_for_age(int(h.get("age", TimeManager.HEIR_AGE))) if tm != null else {}
	chief_death_age = _draw_death_age()
	heir = {}
	# The heir is another person: the job and the skill were the old chief's.
	job = JobBoard.new()
	job_changed.emit()
	respawn_player()
	chief_succeeded.emit(old_name, player_name, last_death_cause)

## Brings the player back to life at full health (the world scene moves them to get_respawn_position).
func respawn_player() -> void:
	health = max_health
	is_dead = false
	health_changed.emit(health, max_health)
	player_respawned.emit()

# ---------- Bonds, grief and strikes of villagers (story 011) ----------
## Living villagers in play.
func living_villagers() -> Array:
	var out: Array = []
	for npc in get_tree().get_nodes_in_group("npc"):
		if is_instance_valid(npc) and not npc.is_queued_for_deletion() and npc.get("npc_id") != null:
			out.append(npc)
	return out

## Absolute game day (days since the calendar began).
func game_day() -> int:
	var tm: Node = _time()
	if tm == null:
		return 0
	return (int(tm.year) * TimeManager.MONTHS_PER_YEAR + int(tm.month) - 1) * TimeManager.DAYS_PER_MONTH + int(tm.day) - 1

## Day tick from TimeManager: grows villager bonds, lets villagers recover morale and forgets old deaths.
func _on_day_passed_villagers(_d: int, _m: int, _y: int) -> void:
	if not is_in_world:
		return
	var vs: Array = living_villagers()
	villager_bonds.daily_growth(vs)
	for v in vs:
		if v.has_method("recover_morale_day"):
			v.recover_morale_day()
	var today: int = game_day()
	for i in range(recent_deaths.size() - 1, -1, -1):
		if today - int(recent_deaths[i].get("day", today)) > VillagerBonds.DEATH_TALK_DAYS:
			recent_deaths.remove_at(i)

## A villager died (called by VillagerNPC._die with its saved facts): everyone bonded strongly
## enough grieves, the death is remembered for the village talk, and its bonds are dropped.
func report_villager_death(dead: Dictionary, cause: String) -> void:
	var dead_id: String = str(dead.get("npc_id", ""))
	for v in living_villagers():
		if str(v.get("npc_id")) == dead_id or not v.has_method("grieve"):
			continue
		var bond: int = villager_bonds.get_bond_to_dead(v, dead)
		if bond >= VillagerBonds.GRIEF_BOND_THRESHOLD:
			v.grieve(str(dead.get("npc_name", "")), bond)
	recent_deaths.append({"name": str(dead.get("npc_name", "")), "cause": cause, "day": game_day()})
	if cause == "player":
		_affection_after_kill(dead)
	villager_bonds.forget(dead_id)
	villager_died.emit(dead_id, str(dead.get("npc_name", "")), cause)

# ---------- AFFECTION FOR THE PLAYER (social-ladder.md piece 3) ----------

## The village_id of the player's home village in VillageDiplomacyManager; "" when none.
func home_village_id() -> String:
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	if population == null or vdm == null:
		return ""
	for vid in vdm.villages:
		if str((vdm.villages[vid] as Dictionary).get("vil", "")) == population.home_village:
			return str(vid)
	return ""


## What [PlayerAffection] needs to work out where someone starts.
func affection_ctx() -> Dictionary:
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	var family_ids: Array[String] = []
	if population != null:
		for c in population.player_family():
			family_ids.append(str(c["id"]))
	return {
		"cfg": Rulesets.affection(),
		"pop": population,
		"collectivism": Rulesets.collectivism(current_era),
		"home_village": home_village_id(),
		"village_relation": func(vid: String) -> int:
			if vdm != null and vdm.villages.has(vid):
				return int((vdm.villages[vid] as Dictionary).get("relation", 0))
			return 0,
		"family_bond": func(npc: Node) -> int:
			var best: int = 0
			for v in living_villagers():
				if v != npc and family_ids.has(PlayerAffection.key_of(v)):
					best = maxi(best, villager_bonds.get_bond(npc, v))
			return best,
	}


## How much [param npc] likes the player now (0..100).
func affection_of(npc: Node) -> int:
	return affection.value_for(npc, affection_ctx())


## Living, standing villagers within the witness radius of [param pos], except [param skip].
func _onlookers(pos: Vector2, skip: Node, radius: float) -> Array:
	var out: Array = []
	for v in living_villagers():
		if v == skip or not v is Node2D or v.get("is_wounded") == true:
			continue
		if (v as Node2D).global_position.distance_to(pos) <= radius:
			out.append(v)
	return out


## The player struck [param victim] (once per fight): the victim and the onlookers like the
## player less.
func affection_after_hit(victim: Node) -> void:
	var cfg: Dictionary = Rulesets.affection()
	victim.call("shift_affection", -int(cfg["hit_victim"]))
	for v in _onlookers((victim as Node2D).global_position, victim, float(cfg["witness_radius"])):
		v.call("shift_affection", -int(cfg["hit_witness"]))


## The player killed the villager saved as [param dead]: its kin and friends turn against the
## player in proportion to how close they were and hold a grudge, onlookers turn too, and the
## dead one's village thinks less of the player's.
func _affection_after_kill(dead: Dictionary) -> void:
	var cfg: Dictionary = Rulesets.affection()
	var name_dead: String = str(dead.get("npc_name", ""))
	var dead_char: String = str(dead.get("character_id", dead.get("npc_id", "")))
	var kin: Array[String] = PlayerAffection.kin_of(population, dead_char)
	var pos: Vector2 = dead.get("pos", Vector2.ZERO) if dead.get("pos", null) is Vector2 else Vector2.ZERO
	var touched: Dictionary = {}
	for v in living_villagers():
		if str(v.get("npc_id")) == str(dead.get("npc_id", "")):
			continue
		var k: String = PlayerAffection.key_of(v)
		var bond: int = villager_bonds.get_bond_to_dead(v, dead)
		if kin.has(k):
			bond = maxi(bond, 90)
		var loss: int = 0
		if bond >= int(cfg["close_bond"]):
			loss = int(round(float(bond) * float(cfg["kill_per_bond"])))
			affection.add_grudge(k, name_dead, 0, game_day())
		if (v as Node2D).global_position.distance_to(pos) <= float(cfg["witness_radius"]):
			loss = maxi(loss, int(cfg["kill_witness"]))
		if loss > 0:
			v.call("shift_affection", -loss)
		touched[k] = true
	# Kin who are not in the world now learn of it all the same.
	for k in kin:
		if not touched.has(k) and population.character(k).get("died", null) == null:
			affection.add_grudge(k, name_dead, int(round(90.0 * float(cfg["kill_per_bond"]))), game_day())
	var vid: String = str(dead.get("village_id", ""))
	var vdm: Node = get_node_or_null("/root/VillageDiplomacyManager")
	if vid != "" and vdm != null and vdm.villages.has(vid):
		vdm.modify_village_relation(vid, -int(cfg["kill_village_relation"]))


## The player healed [param patient]: the patient and those close to them like the player more.
func affection_after_heal(patient: Node) -> void:
	var cfg: Dictionary = Rulesets.affection()
	patient.call("shift_affection", int(cfg["heal_patient"]))
	for v in living_villagers():
		if v != patient and villager_bonds.get_bond(v, patient) >= int(cfg["close_bond"]):
			v.call("shift_affection", int(cfg["heal_close"]))


## A line about the most recent death for the village talk, or "" when nobody died lately.
func death_talk_line() -> String:
	if recent_deaths.is_empty():
		return ""
	var d: Dictionary = recent_deaths[recent_deaths.size() - 1]
	var who: String = str(d.get("name", "someone"))
	match str(d.get("cause", "")):
		"animal":
			return "%s was mauled to death by a wild beast. Lately many wild beasts have been threatening our village." % who
		"player":
			return "%s fell at our own hands. The blood on that ground is not dry yet; no one who saw it will forget it." % who
	return "%s died because their wounds were not tended in time. We must be quicker to help the wounded." % who

# ---------- Population and NPC helpers ----------
## Given names of [param race] (a races.json entry) for one gender.
static func race_names(race: Dictionary, female: bool) -> Array[String]:
	return Rulesets.strings((race["names"] as Dictionary)["female" if female else "male"])

## A random appearance of [param race] using the global random generator. The draws are,
## in order: skin, hair colour, hair style, outfit (the order saves were made with).
static func random_look(race: Dictionary, gender: String) -> Dictionary:
	var look: Dictionary = {
		"gender": gender,
		"skin_index": randi() % (race["skin"] as Array).size(),
		"hair_index": randi() % (race["hair"] as Array).size(),
		"hair_style": int(race["hair_styles"][randi() % (race["hair_styles"] as Array).size()]["style"]),
		"outfit_index": randi() % (race["outfits"] as Array).size()
	}
	Rulesets.tag_race(look, race)
	return look

## Settlement rules (rules.json "settlement") over SETTLEMENT_DEFAULTS.
func settlement_rules() -> Dictionary:
	var s: Dictionary = SETTLEMENT_DEFAULTS.duplicate()
	s.merge(Rulesets.rules().get("settlement", {}), true)
	return s


## The people who joined the player (living, not queued for deletion).
func followers() -> Array[Node2D]:
	var out: Array[Node2D] = []
	for npc in get_tree().get_nodes_in_group("npc"):
		if is_instance_valid(npc) and not npc.is_queued_for_deletion() and npc.get("is_recruited") == true \
				and npc.get("_is_dead") != true:
			out.append(npc)
	return out


## True when a recruited person with id [param npc_id] is alive in the world (their old
## village must not spawn them a second time).
func is_follower_id(npc_id: String) -> bool:
	for f in followers():
		if str(f.get("npc_id")) == npc_id:
			return true
	return false


## Houses the player built within the settlement reach of [param at] (not a village's own).
func player_houses_near(at: Vector2) -> Array[Node2D]:
	var reach: float = float(settlement_rules()["house_reach"])
	var out: Array[Node2D] = []
	for b in get_tree().get_nodes_in_group("buildings"):
		if not is_instance_valid(b) or b.is_queued_for_deletion() or not (b is Node2D):
			continue
		var bid: String = str(b.get("building_id"))
		if bid != "ancient_tent" and str(buildings.get(bid, {}).get("category", "")) != "house":
			continue
		if _village_owned(b) or (b as Node2D).global_position.distance_to(at) > reach:
			continue
		out.append(b)
	return out


# ============================== MARKET, JOBS, STATUES (town eras) ==============================
## rules.json "market": lot size, base values in coins, rates.
func market_rules() -> Dictionary:
	return Rulesets.rules().get("market", {})


## The market ("market") within the market's reach of [param at], or null.
func market_near(at: Vector2) -> Node2D:
	var reach: float = float(market_rules().get("reach", 240.0))
	var best: Node2D = null
	for b in get_tree().get_nodes_in_group("buildings"):
		if b is Node2D and is_instance_valid(b) and str(b.get("building_id")) == "market":
			var d: float = (b as Node2D).global_position.distance_to(at)
			if d <= reach and (best == null or d < best.global_position.distance_to(at)):
				best = b
	return best


## Resources a market deals in (those with a coin value).
func market_goods() -> Array[String]:
	var out: Array[String] = []
	var vals: Dictionary = market_rules().get("values", {})
	for rid in resource_ids():
		if vals.has(rid):
			out.append(rid)
	return out


## How much better the player's merchants make every deal (0 .. bonus x max).
func merchant_bonus() -> float:
	var m: Dictionary = market_rules()
	var n: int = mini(people_with_job("merchant").size(), int(m.get("merchant_bonus_max", 3)))
	return float(n) * float(m.get("merchant_bonus", 0.05))


## The village whose market [param market] is ("" for the player's own).
func _market_village(market: Node) -> String:
	if market == null:
		return ""
	return str(market.get_meta("owner_village_id", market.get_meta("village_id", "")))


## Coins one lot of [param res] fetches (selling) or costs (buying) at [param market]. A
## village market sells its own specialty cheaper.
func market_price(res: String, selling: bool, market: Node) -> int:
	var m: Dictionary = market_rules()
	var value: float = float((m.get("values", {}) as Dictionary).get(res, 0)) * float(m.get("lot", 10))
	if selling:
		return maxi(1, int(floor(value * (float(m.get("sell_rate", 0.7)) + merchant_bonus()))))
	var rate: float = float(m.get("buy_rate", 1.3)) - merchant_bonus()
	var vid: String = _market_village(market)
	if vid != "" and str((VillageDiplomacyManager.villages.get(vid, {}) as Dictionary).get("specialty", "")) == res:
		rate *= 1.0 - float(m.get("specialty_discount", 0.25))
	return maxi(1, int(ceil(value * rate)))


## Sells (or buys) one lot of [param res] at [param market]. Goods come from the village stock
## first, then the bag (pay); bought goods and coins go to the village stock. {ok, msg}.
func market_trade(res: String, selling: bool, market: Node) -> Dictionary:
	var lot: int = int(market_rules().get("lot", 10))
	var price: int = market_price(res, selling, market)
	if selling:
		if get_resource(res) < lot:
			return {"ok": false, "msg": "Not enough %s: need %d." % [resource_name(res), lot]}
		pay({res: lot})
		add_resource("coin", price)
		return {"ok": true, "msg": "Sold %d %s: +%d coins." % [lot, resource_name(res), price]}
	if get_resource("coin") < price:
		return {"ok": false, "msg": "Not enough coins: need %d." % price}
	pay({"coin": price})
	add_resource(res, lot)
	return {"ok": true, "msg": "Bought %d %s: -%d coins." % [lot, resource_name(res), price]}


## rules.json "jobs": id -> {name, desc, buildings?, tech?, ...}.
func jobs() -> Dictionary:
	return Rulesets.rules().get("jobs", {})


## The job [param npc] works ("" none): shown in what they wear.
func job_of(npc: Node) -> String:
	var app: Variant = npc.get("appearance")
	return str((app as Dictionary).get("job", "")) if app is Dictionary else ""


## The player's people (recruited, alive) who work [param job].
func people_with_job(job: String) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for n in followers():
		if job_of(n) == job:
			out.append(n)
	return out


## True when the player owns a standing building with an id in [param ids].
func owns_building(ids: Array) -> bool:
	for b in get_tree().get_nodes_in_group("buildings"):
		if is_instance_valid(b) and str(b.get("building_id")) in ids and not _village_owned(b):
			return true
	return false


## Whether the player can give out [param job] now: {ok, msg}.
func job_check(job: String) -> Dictionary:
	var jd: Dictionary = jobs().get(job, {})
	if jd.is_empty():
		return {"ok": false, "msg": "Unknown job."}
	var era_min: int = int(Rulesets.rules().get("jobs_era", 0))
	if current_era < era_min:
		return {"ok": false, "msg": "Not available before the %s." % era_names[clampi(era_min, 0, era_names.size() - 1)]}
	var need: Array = jd.get("buildings", [])
	if not need.is_empty() and not owns_building(need):
		var names: Array[String] = []
		for id in need:
			names.append(str((buildings.get(str(id), {}) as Dictionary).get("name", id)))
		return {"ok": false, "msg": "Needs a %s of your own." % " or ".join(names)}
	var tech_id: String = str(jd.get("tech", ""))
	var tech: Node = _tech()
	if tech_id != "" and tech != null and not tech.is_tech_unlocked(tech_id):
		return {"ok": false, "msg": "Needs the %s research." % tech_id.capitalize()}
	return {"ok": true, "msg": ""}


## Gives [param npc] [param job] ("" takes it away); their clothes change to show it. {ok, msg}.
func assign_job(npc: Node, job: String) -> Dictionary:
	var app: Dictionary = npc.get("appearance")
	var name_s: String = str(npc.get("npc_name"))
	if job == "":
		app.erase("job")
		npc.set("_last_tex_key", "")
		band_changed.emit()
		return {"ok": true, "msg": "%s goes back to their usual work." % name_s}
	var chk: Dictionary = job_check(job)
	if not chk["ok"]:
		return chk
	app["job"] = job
	npc.set("_last_tex_key", "")
	band_changed.emit()
	return {"ok": true, "msg": "%s is now a %s." % [name_s, str((jobs()[job] as Dictionary).get("name", job))]}


## How hard [param npc] hits, as a multiple of a villager's blow (soldiers hit harder).
func job_damage_mult(npc: Node) -> float:
	return float((jobs().get(job_of(npc), {}) as Dictionary).get("damage_mult", 1.0))


## The share of a blow [param npc] takes (soldiers are tougher: hp_bonus on top of 100).
func job_toughness(npc: Node) -> float:
	var bonus: float = float((jobs().get(job_of(npc), {}) as Dictionary).get("hp_bonus", 0))
	return 100.0 / (100.0 + bonus)


## The share taken off research costs by the player's scholars (needs an academy or
## university of the player's own).
func research_discount() -> float:
	var jd: Dictionary = jobs().get("scholar", {})
	if jd.is_empty() or not owns_building(jd.get("buildings", [])):
		return 0.0
	return minf(float(jd.get("discount_max", 0.4)), float(people_with_job("scholar").size()) * float(jd.get("research_discount", 0.08)))


## [param cost] with the scholars' discount applied.
func discounted(cost: Dictionary) -> Dictionary:
	var d: float = research_discount()
	if d <= 0.0:
		return cost
	var out: Dictionary = {}
	for k in cost:
		out[k] = maxi(1, int(round(float(cost[k]) * (1.0 - d))))
	return out


## Subjects a sculptor can carve: id -> [label, statue pose].
const STATUE_SUBJECTS: Dictionary = {
	"leader": ["Statue of Yourself", 0],
	"warrior": ["Warrior Statue", 1],
	"ancestor": ["Ancestor Statue", 2],
}


## Sculptor [param npc] carves a statue of [param subject] (STATUE_SUBJECTS) beside them,
## paid in stone from the village stock and the bag. {ok, msg}.
func carve_statue(npc: Node2D, subject: String) -> Dictionary:
	if job_of(npc) != "sculptor":
		return {"ok": false, "msg": "%s is not a sculptor." % str(npc.get("npc_name"))}
	var cost: Dictionary = (jobs().get("sculptor", {}) as Dictionary).get("statue_cost", {"stone": 80})
	if not has_resources(cost):
		return {"ok": false, "msg": "Not enough stone: need %d." % int(cost.get("stone", 0))}
	var wm: Node = get_tree().get_first_node_in_group("world_manager")
	var foot: Rect2 = CityArt.FOOT["statue"]
	var spot: Variant = null
	for k in 24:
		var a: float = float(k) * 0.9
		var p: Vector2 = npc.global_position + Vector2(cos(a), sin(a) * 0.7) * (60.0 + float(k) * 8.0)
		# room above too: a statue stands tall, and must not hide behind another
		var rect := Rect2(p + foot.position, foot.size).grow_individual(14, 80, 14, 14)
		var free: bool = true
		if wm != null:
			for o in wm.building_footprints(p, 120.0):
				if o.intersects(rect):
					free = false
					break
		if free:
			spot = p
			break
	if spot == null:
		return {"ok": false, "msg": "There is no open ground for a statue near %s." % str(npc.get("npc_name"))}
	pay(cost)
	var pose: int = int((STATUE_SUBJECTS.get(subject, ["", 0]) as Array)[1])
	var variant: int = pose + (3 if current_era >= 5 else 0)
	var b := StaticBody2D.new()
	b.set_script(load("res://scenes/world/Building.gd"))
	b.building_id = "statue"
	b.set_meta("variant", variant)
	b.global_position = spot
	get_tree().current_scene.add_child(b)
	if wm != null and wm.has_method("register_building"):
		wm.register_building("statue", spot, Vector2i(int(spot.x / 16.0), int(spot.y / 16.0)), {"variant": variant})
	var label: String = str((STATUE_SUBJECTS.get(subject, ["Statue"]) as Array)[0])
	return {"ok": true, "msg": "%s has finished carving the %s." % [str(npc.get("npc_name")), label.to_lower()]}


## True when [param b] is a building of an NPC village (in a village_entity_* group), not the player's.
func _village_owned(b: Node) -> bool:
	for gname in b.get_groups():
		if str(gname).begins_with("village_entity_"):
			return true
	return false


## The house position follower [param npc] was given; null when it has none.
func house_of(npc: Node) -> Variant:
	var hp: Variant = (npc.get("info") as Dictionary).get("house_pos", null)
	return hp if hp is Vector2 else null


## The follower living in [param house]; null when it is free.
func house_owner(house: Node2D) -> Node:
	for n in followers():
		var hp: Variant = house_of(n)
		if hp is Vector2 and (hp as Vector2).distance_to(house.global_position) < 8.0:
			return n
	return null


## The player's houses within reach of [param at] that nobody lives in, nearest first.
func free_houses_near(at: Vector2) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for h in player_houses_near(at):
		if house_owner(h) == null:
			out.append(h)
	out.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.distance_to(at) < b.global_position.distance_to(at))
	return out


## Gives follower [param npc] the free house of the player's nearest to the player:
## {ok, msg}. In a village they move in at once; a wandering band's follower moves in when
## the village is founded there.
func assign_house(npc: Node) -> Dictionary:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var at: Vector2 = player.global_position if player != null else (npc as Node2D).global_position
	var free: Array[Node2D] = free_houses_near(at)
	var nm: String = str(npc.get("npc_name"))
	if free.is_empty():
		return {"ok": false, "msg": "There is no empty house near you. Build an Ancient Tent, an Ancient House or a Wooden Hut first [B]."}
	var house: Node2D = free[0]
	var info: Dictionary = npc.get("info")
	info["house_pos"] = house.global_position
	var bname: String = str(buildings.get(str(house.get("building_id")), {}).get("name", "house"))
	var msg: String
	if settled or band_order(npc) == "wait":
		npc.set("home_anchor_pos", house.global_position + Vector2(0.0, 40.0))
		if band_order(npc) == "wait":
			info["wait_pos"] = house.global_position + Vector2(0.0, 40.0)
		msg = "%s now lives in that %s." % [nm, bname]
	else:
		msg = "%s has been given that %s. They will move in when a village is founded here." % [nm, bname]
	villagers_changed.emit()
	return {"ok": true, "msg": msg}


## Takes follower [param npc]'s house back.
func release_house(npc: Node) -> void:
	(npc.get("info") as Dictionary).erase("house_pos")
	villagers_changed.emit()


## Followers whose house stands within reach of [param at].
func _housed_near(at: Vector2) -> int:
	var reach: float = float(settlement_rules()["house_reach"])
	var n: int = 0
	for f in followers():
		var hp: Variant = house_of(f)
		if hp is Vector2 and (hp as Vector2).distance_to(at) <= reach:
			n += 1
	return n


## Whether the band may found a village at [param at]: {ok, msg, followers, houses, need}.
## It takes [code]min_followers[/code] followers, and a house built here for each of them.
func can_found_village(at: Vector2) -> Dictionary:
	var need: int = int(settlement_rules()["min_followers"])
	var nf: int = followers().size()
	var nh: int = _housed_near(at) + free_houses_near(at).size()
	var r := {"ok": false, "msg": "", "followers": nf, "houses": nh, "need": need}
	if settled:
		r["msg"] = "You have already settled in %s village." % settlement_name
	elif nf < need:
		r["msg"] = "Founding a village takes %d followers (you have %d). Invite people to join you first." % [need, nf]
	elif nh < nf:
		r["msg"] = "Every follower needs a house here: %d houses for %d followers. Build %d more near you." % [nh, nf, nf - nh]
	else:
		r["ok"] = true
		r["msg"] = "This land is ready: %d followers, %d houses." % [nf, nh]
	return r


## The band settles at [param at] as village [param village_name]: every follower moves
## into one of the houses built there and stops following. Returns can_found_village's
## answer (unchanged when it is not ok).
func found_village(at: Vector2, village_name: String) -> Dictionary:
	var r: Dictionary = can_found_village(at)
	if not bool(r["ok"]):
		return r
	# Each follower moves into the house they were given here, the rest into the free ones.
	var reach: float = float(settlement_rules()["house_reach"])
	var free: Array[Node2D] = free_houses_near(at)
	var folk: Array[Node2D] = followers()
	var centre := Vector2.ZERO
	for f in folk:
		var hp: Variant = house_of(f)
		if not (hp is Vector2 and (hp as Vector2).distance_to(at) <= reach) and not free.is_empty():
			hp = free.pop_front().global_position
			(f.get("info") as Dictionary)["house_pos"] = hp
		if hp is Vector2:
			f.set("home_anchor_pos", (hp as Vector2) + Vector2(0.0, 40.0))
			centre += hp
		(f.get("info") as Dictionary)["band_order"] = ""
	centre /= float(maxi(1, folk.size()))
	settled = true
	settlement_pos = centre
	settlement_name = village_name.strip_edges() if village_name.strip_edges() != "" else "New Village"
	settlement_founded.emit(settlement_pos, settlement_name)
	villagers_changed.emit()
	r["msg"] = "%s village is founded! %d families now live in their own houses." % [settlement_name, folk.size()]
	return r


## Number of living villagers that have joined the player.
func get_recruited_villager_count() -> int:
	var count: int = 0
	for npc in get_tree().get_nodes_in_group("npc"):
		if is_instance_valid(npc) and not npc.is_queued_for_deletion() and npc.get("is_recruited") == true:
			count += 1
	return count

## A new random villager profile Dictionary (id, name, gender, trait, relationship, look) for a
## villager born at [param origin_type]; [param forced_gender] is "male", "female" or "" to alternate.
func generate_npc_profile(forced_gender: String = "", origin_type: String = "debug_house") -> Dictionary:
	_npc_spawn_counter += 1
	var gender: String = forced_gender
	if gender == "":
		gender = "female" if (_npc_spawn_counter % 2 == 1) else "male"

	# A random draw picks the race only when the ruleset has more than one.
	var race: Dictionary = Rulesets.pick_race(randi() if Rulesets.needs_race_tag() else 0)
	var name_pool: Array[String] = race_names(race, gender == "female")
	var chosen_name: String = name_pool[(_npc_spawn_counter + randi()) % name_pool.size()]
	var traits: Array[String] = Rulesets.strings(race["traits"])
	var trait_str: String = traits[randi() % traits.size()]

	return {
		"npc_id": "npc_%d_%d" % [_npc_spawn_counter, randi_range(100, 999)],
		"npc_name": chosen_name,
		"gender": gender,
		"trait_name": trait_str,
		"relationship": randi_range(10, 22),
		"is_recruited": false,
		"origin_type": origin_type,
		"appearance": random_look(race, gender)
	}

## Copies of [param profiles] (dicts with an "appearance") with each appearance in the saved
## id form ([param to_ids] true) or back in the in-memory form (false). See Rulesets.look_to_ids.
static func _looks_in_profiles(profiles: Array, to_ids: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in profiles:
		if not p is Dictionary:
			continue
		var d: Dictionary = (p as Dictionary).duplicate(true)
		if d.get("appearance") is Dictionary:
			d["appearance"] = Rulesets.look_to_ids(d["appearance"]) if to_ids else Rulesets.look_from_ids(d["appearance"])
		out.append(d)
	return out

## Save data of every living villager node (to_save_dict), or the last known villagers_data when none are loaded.
func serialize_all_active_npcs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for npc in get_tree().get_nodes_in_group("npc"):
		if is_instance_valid(npc) and not npc.is_queued_for_deletion() and npc.has_method("to_save_dict"):
			out.append(npc.to_save_dict())
	return out if not out.is_empty() else villagers_data.duplicate(true)

## Size of one terrain tile in px.
const TILE_PX: float = 16.0
