class_name UniqueResources
extends RefCounted
## Single data table for the unique (non-renewable-tier) resources: tembaga, besi, emas.
## Every tunable for ore deposits lives in DATA; logic elsewhere reads from here.
## Implements: design/game-brief.md, story-002 (unique resources, thin version).
##
## DATA keys per id:
##   name         display name (HUD, floating text)
##   ore          ResourceNode.resource_type of the deposit in the world
##   biomes       WorldGen biome ids where deposits may spawn
##   chance       spawn chance per 4x4-tile cell inside those biomes
##   hp           deposit hit points (same scale as ResourceNode.HP_BATU)
##   yield_per_hit  ResourceNode.yield_per_hit (total yield = hp * yield_per_hit / 2)
##   min_power    minimum pickaxe power (SurvivalTechSystem tool power)
##   hardness     work-time divisor used by SurvivalTechSystem.check_gather
##   need_msg     message shown when the player's pickaxe is missing or too weak
##
## Runs as: static data table, never instanced.
## Uses: WorldGen (biome constants for where ore spawns).
## Used by: autoload/GameManager.gd (stock keys, names), autoload/survival_tech_system.gd (pickaxe rules per ore), scenes/world/ResourceNode.gd (deposit stats),
##          scenes/world/WorldEnvironment.gd (spawns deposits), autoload/VillageDiplomacyManager.gd (barter), scenes/ui/hud.gd (resource badges).
## Add here: a new unique resource (add its id to IDS and an entry to DATA).
## Not here: ordinary resources (wood, stone, food) -> GameManager.gd / ResourceNode.gd; tool power rules -> autoload/survival_tech_system.gd.

## Ids of the unique resources; also the stock keys in GameManager (tembaga copper, besi iron, emas gold).
const IDS: Array[String] = ["tembaga", "besi", "emas"]

## The table described above, one entry per id. ["trade"] is the barter a village makes for it: it asks give_amt of give_type for get_amt of this good.
const DATA: Dictionary = {
	"tembaga": {
		"name": "Tembaga",
		"ore": "bijih_tembaga",
		"biomes": [WorldGen.BADLANDS, WorldGen.MOUNTAIN],
		"chance": 0.012,
		"hp": 24,
		"yield_per_hit": 1,
		"min_power": 2,
		"hardness": 4.0,
		"need_msg": "Bijih ini butuh beliung yang cukup kuat.",
		"trade": {"give_type": "batu", "give_amt": 14, "get_amt": 3},
	},
	"besi": {
		"name": "Besi",
		"ore": "bijih_besi",
		"biomes": [WorldGen.MOUNTAIN, WorldGen.TAIGA],
		"chance": 0.008,
		"hp": 32,
		"yield_per_hit": 1,
		"min_power": 5,
		"hardness": 8.0,
		"need_msg": "Bijih besi butuh beliung logam (Perunggu ke atas).",
		"trade": {"give_type": "kayu", "give_amt": 18, "get_amt": 3},
	},
	"emas": {
		"name": "Emas",
		"ore": "bijih_emas",
		"biomes": [WorldGen.DESERT, WorldGen.RAINFOREST],
		"chance": 0.004,
		"hp": 16,
		"yield_per_hit": 1,
		"min_power": 2,
		"hardness": 6.0,
		"need_msg": "Bijih ini butuh beliung yang cukup kuat.",
		"trade": {"give_type": "makanan", "give_amt": 20, "get_amt": 2},
	},
}

## Discount on a unique-resource barter price at a friendly village (relation >= 35),
## in units of the good the player gives.
const TRADE_FRIEND_DISCOUNT: int = 2


## The unique resource a neighbour village deals in. Derived from its id so every
## village keeps the same good across sessions, without drawing from the village RNG.
static func good_of_village(village_id: String) -> String:
	return IDS[absi(hash(village_id)) % IDS.size()]


## True when [param id] is a unique resource id ("tembaga", "besi", "emas").
static func is_unique(id: String) -> bool:
	return DATA.has(id)


## Returns the unique resource id mined from ore node type [param node_type], or "" if it is not an ore.
static func id_of_ore(node_type: String) -> String:
	for id in IDS:
		if str(DATA[id]["ore"]) == node_type:
			return id
	return ""


## True when [param node_type] is one of the ore deposit node types.
static func is_ore(node_type: String) -> bool:
	return id_of_ore(node_type) != ""
