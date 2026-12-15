extends PixelArtBuildings
## PixelArtFactory (autoload): pintu masuk semua gambar prosedural game (tanpa file gambar).
## File ini hanya memetakan NAMA sprite ke fungsi penggambarnya dan menyimpan cache;
## desain sprite ada di file terpisah di folder ini (satu rantai pewarisan):
##
##   pa_core.gd        primitif gambar, shading, outline, bayangan
##   pa_flora.gd       pohon, semak, pakis, bunga, batu, tunggul, log
##   pa_fauna.gd       hewan biasa dan megafauna
##   pa_terrain.gd     atlas tile medan
##   pa_props.gd       api unggun, tenda, jembatan, ladang, bijih, ikon HUD
##   pa_icons.gd       ikon tech tree dan ikon resep
##   pa_hm_rig.gd      rig humanoid (tubuh, pose, IK, primitif berbayang)
##   pa_hm_face.gd     wajah, rambut, ras
##   pa_hm_clothes.gd  palet, pakaian per era, pekerjaan, item di tangan
##   pa_humanoid.gd    draw_player / draw_npc / draw_portrait dan render akhir
##   pa_buildings.gd   semua bangunan, BUILDING_PLAN, house_look per lot
##
## Menambah sprite baru: tulis fungsi _make_* di file yang sesuai, lalu tambah satu baris
## di _get_sprite_legacy (atau di _build_sprite untuk bangunan) dan, bila perlu, namanya di
## HD_SPRITES / HD_BUILDINGS agar digambar pada ART_SCALE.
##
## Runs as: autoload "PixelArtFactory" (project.godot); a plain Node, no scene.
## Uses: Rulesets (autoload; race palettes), CityArt (scenes/world/CityArt.gd; city-era
##   buildings and the coin icon), CharacterComposer (scenes/ui/portrait/character_composer.gd).
## Used by: Chief.gd, VillagerNPC.gd (draw_player / draw_npc), Building.gd (get_sprite,
##   get_building_plan, house_look), ResourceNode.gd, Fauna.gd, MeatDrop.gd, BloodFX.gd,
##   EnvironmentFX.gd, WorldEnvironment.gd, BiomeArt.gd (get_sprite, create_environment_atlas),
##   hud.gd, MainMenu.gd, LoadingScreen.gd, era_roads_panel.gd, TechTreeScreen.gd,
##   CraftingTechUI.gd, NPCPortraitGenerator.gd, face_renderer.gd, character_composer.gd.

# ---------------------------------------------------------------- Sprite lookup by name
## Main entry point of this autoload for world art: returns the cached texture for [param
## sprite_name] (building, resource, fauna, icon...). Names listed in HD_SPRITES / HD_BUILDINGS are
## drawn at ART_SCALE through _draw_hd. Called by most scenes (Building.gd, ResourceNode.gd,
## Fauna.gd, HUD, ...).
func get_sprite(sprite_name: String) -> ImageTexture:
	if _cache.has(sprite_name):
		return _cache[sprite_name]
	if sprite_name == "wood" or sprite_name == "food":
		_cache[sprite_name] = get_sprite(sprite_name + "_0")   # same drawing, build once
		return _cache[sprite_name]
	# Names in HD_SPRITES / HD_BUILDINGS are drawn at ART_SCALE, the rest at world density
	var tex: ImageTexture = null
	if sprite_name in HD_SPRITES or sprite_name in HD_BUILDINGS:
		tex = _draw_hd(func() -> ImageTexture: return _build_sprite(sprite_name))
	else:
		tex = _build_sprite(sprite_name)
	_cache[sprite_name] = tex
	return tex

## Draws a sprite that get_sprite has not cached: first the village building drawers, then the
## CityArt autoload (city buildings), then _get_sprite_legacy.
func _build_sprite(sprite_name: String) -> ImageTexture:
	var tex: ImageTexture = null
	match sprite_name:
		"meat_drop": tex = _make_icon_meat()   # world drop; "icon_meat" stays the UI size
		"ancient_house": tex = _make_ancient_house()
		"wooden_hut": tex = _make_wooden_hut()
		"stone_house": tex = _make_stone_house()
		"bronze_workshop": tex = _make_bronze_workshop()
		"obsidian_workshop": tex = _make_obsidian_workshop()
		"stilt_house": tex = _make_stilt_house(0)
		"stilt_house_roof": tex = _make_stilt_house(1)
		"village_granary": tex = _make_village_granary(0)
		"village_granary_roof": tex = _make_village_granary(1)
		"joglo_house": tex = _make_joglo_house(0)
		"joglo_house_roof": tex = _make_joglo_house(1)
		"noble_house": tex = _make_noble_house(0)
		"noble_house_roof": tex = _make_noble_house(1)
		"village_fort": tex = _make_village_fort(0)
		"village_fort_roof": tex = _make_village_fort(1)
		"icon_coin": tex = CityArt.coin_icon()
	# -> CityArt.gd: city-era buildings
	if tex == null and sprite_name in CityArt.IDS:
		tex = CityArt.building(sprite_name, 0)
	if tex == null:
		# Everything else (trees, resources, fauna, icons, simple buildings)
		tex = _get_sprite_legacy(sprite_name)
	return tex

## Sprites drawn at ART_SCALE (the rest stay at world density until their turn).
const HD_SPRITES: Array[String] = [
	"wood", "wood_0", "wood_1", "wood_2", "wood_3", "wood_4", "wood_5",
	"food", "food_0", "food_1", "stone", "stump", "fallen_log",
	"forest_fern", "wildflower", "copper_ore", "iron_ore", "gold_ore",
	"fauna_mammoth_1", "fauna_mammoth_2", "fauna_cave_lion_1", "fauna_cave_lion_2",
	"fauna_cave_bear_1", "fauna_cave_bear_2", "fauna_woolly_rhino_1", "fauna_woolly_rhino_2"
]
## Buildings drawn at ART_SCALE (bodies, roof layers and campfire frames).
const HD_BUILDINGS: Array[String] = [
	"ancient_tent", "campfire", "campfire_0", "campfire_1", "campfire_2", "campfire_3",
	"campfire_4", "campfire_5", "berry_field", "bridge",
	"ancient_house", "wooden_hut", "stone_house", "bronze_workshop", "obsidian_workshop",
	"stilt_house", "stilt_house_roof", "village_granary", "village_granary_roof",
	"joglo_house", "joglo_house_roof", "noble_house", "noble_house_roof",
	"village_fort", "village_fort_roof",
	"fauna_rabbit_1", "fauna_rabbit_2", "fauna_chicken_1", "fauna_chicken_2", "fauna_deer_1", "fauna_deer_2",
	"fauna_boar_1", "fauna_boar_2", "fauna_wolf_1", "fauna_wolf_2", "fauna_tiger_1", "fauna_tiger_2",
	"meat_drop",
	"icon_citizens", "icon_relation", "icon_wood", "icon_stone", "icon_food", "icon_copper",
	"icon_iron", "icon_gold", "icon_heart", "icon_meat"
]

## Returns the 6 campfire animation frames (sprites "campfire_0".."campfire_5"), each 72x68. Used
## by the campfire building scene.
func get_campfire_frames() -> Array[Texture2D]:
	var frames: Array[Texture2D] = []
	for i in range(6):
		frames.append(get_sprite("campfire_%d" % i))
	return frames

## Name → drawer for world sprites that _build_sprite does not handle itself (trees, resources,
## fauna, HUD icons, campfire, tent, bridge, berry field). Cached by name.
## Menambah sprite baru: tulis fungsi _make_* di file pa_*.gd yang sesuai, lalu tambah satu baris di sini.
func _get_sprite_legacy(sprite_name: String) -> ImageTexture:
	if _cache.has(sprite_name):
		return _cache[sprite_name]

	var tex: ImageTexture
	match sprite_name:
		# --- flora (pa_flora.gd) ---
		"wood", "wood_0": tex = _make_tree_oak()
		"wood_1": tex = _make_tree_pine()
		"wood_2": tex = _make_tree_banyan()
		"wood_3": tex = _make_tree_birch()
		"wood_4": tex = _make_tree_ancient_fern()
		"wood_5": tex = _make_tree_willow()
		"food", "food_0": tex = _make_berry_bush(0)
		"food_1": tex = _make_berry_bush(1)
		"forest_fern": tex = _make_forest_fern()
		"wildflower": tex = _make_wildflower()
		"stone": tex = _make_boulder()
		"stump": tex = _make_stump()
		"fallen_log": tex = _make_fallen_log()

		# --- fauna (pa_fauna.gd) ---
		"fauna_rabbit_1": tex = _make_fauna_rabbit(0)
		"fauna_rabbit_2": tex = _make_fauna_rabbit(1)
		"fauna_chicken_1": tex = _make_fauna_chicken(0)
		"fauna_chicken_2": tex = _make_fauna_chicken(1)
		"fauna_deer_1": tex = _make_fauna_deer(0)
		"fauna_deer_2": tex = _make_fauna_deer(1)
		"fauna_boar_1": tex = _make_fauna_boar(0)
		"fauna_boar_2": tex = _make_fauna_boar(1)
		"fauna_wolf_1": tex = _make_fauna_wolf(0)
		"fauna_wolf_2": tex = _make_fauna_wolf(1)
		"fauna_mammoth_1": tex = _make_fauna_mammoth(0)
		"fauna_mammoth_2": tex = _make_fauna_mammoth(1)
		"fauna_cave_lion_1": tex = _make_fauna_cave_lion(0)
		"fauna_cave_lion_2": tex = _make_fauna_cave_lion(1)
		"fauna_cave_bear_1": tex = _make_fauna_cave_bear(0)
		"fauna_cave_bear_2": tex = _make_fauna_cave_bear(1)
		"fauna_woolly_rhino_1": tex = _make_fauna_woolly_rhino(0)
		"fauna_woolly_rhino_2": tex = _make_fauna_woolly_rhino(1)
		"fauna_tiger_1": tex = _make_fauna_tiger(0)
		"fauna_tiger_2": tex = _make_fauna_tiger(1)

		# --- props, ikon HUD, bijih (pa_props.gd) ---
		"icon_citizens": tex = _make_icon_citizens()
		"icon_relation": tex = _make_icon_relation()
		"icon_wood": tex = _make_icon_wood()
		"icon_stone": tex = _make_icon_stone()
		"icon_food": tex = _make_icon_food()
		"icon_copper":   # orange copper nugget with green patina
			tex = _make_icon_nugget(Color("#6e300f"), Color("#c0651f"), Color("#e8923f"), Color("#ffd08a"), Color("#3fbf8a"))
		"icon_iron":   # dark grey rusty iron ingot
			tex = _make_icon_log(Color("#9aa6b4"), Color("#566170"), Color("#2f3742"), Color("#dfe7f0"), Color("#a0462a"))
		"icon_gold":   # shiny gold ingot
			tex = _make_icon_log(Color("#ffe27a"), Color("#e0a912"), Color("#9a6a08"), Color("#fff8c8"), Color("#fff1a0"))
		"icon_fiber": tex = _make_icon_fiber()
		"icon_hide": tex = _make_icon_hide()
		"icon_bone": tex = _make_icon_bone()
		"icon_flint": tex = _make_icon_flint()
		"icon_clay": tex = _make_icon_clay()
		"icon_resin": tex = _make_icon_resin()
		"icon_bag": tex = _make_icon_bag()
		"icon_heart": tex = _make_icon_heart()
		"icon_meat": tex = _make_icon_meat()
		"copper_ore":   # mossy rock with orange-green copper veins (40x32)
			tex = _make_ore([Color("#d9772b"), Color("#8a3f14"), Color("#f4b25c")], Color("#3fbf8a"), Color("#9af0c8"))
		"iron_ore":   # mossy rock with rust-red iron veins (40x32)
			tex = _make_ore([Color("#8f3b26"), Color("#4a190f"), Color("#c2603f")], Color("#6b2a1c"), Color("#d98a6a"))
		"gold_ore":   # mossy rock with bright yellow gold glints (40x32)
			tex = _make_ore([Color("#f5c518"), Color("#a8780a"), Color("#fff3a0")], Color("#ffe14d"), Color("#ffffff"))
		"bridge": tex = _make_bridge()
		"berry_field": tex = _make_berry_field()
		"campfire", "campfire_0": tex = _make_campfire_frame(0)
		"campfire_1": tex = _make_campfire_frame(1)
		"campfire_2": tex = _make_campfire_frame(2)
		"campfire_3": tex = _make_campfire_frame(3)
		"campfire_4": tex = _make_campfire_frame(4)
		"campfire_5": tex = _make_campfire_frame(5)
		"ancient_tent": tex = _make_ancient_tent()
		_:
			var k := _make_canvas(16, 16)
			tex = ImageTexture.create_from_image(k["img"])

	_cache[sprite_name] = tex
	return tex
