class_name CityArt
extends RefCounted
## Pixel art of the town eras (Axial, Classical, Medieval): market, statue, academy,
## town house, barracks, university, half-timbered house, and the paved plaza. Painted
## texel by texel at ART texels per world pixel, lit from the upper left (shadows fall
## down-right), with hue-shifted material ramps, and cached by id and variant.
##
## Every building texture's bottom edge sits a little below its anchor (Building._fit_art
## from_bottom); its ground line is GROUND_PAD world pixels above the bottom.
##
## Runs as: static helper class, never instanced.
## Uses: Image / ImageTexture / FastNoiseLite only (no game scripts).
## Used by: Building.gd (building and statue textures, ground line via GROUND_PAD and CityArt
##          sizes via FOOT / SHAPE), VillageDiplomacyManager.gd (plaza texture, FOOT),
##          GameManager.gd (FOOT["statue"]), PixelArtFactory.gd (coin icon, building ids).
## Add here: a new town building or prop (add its id to IDS, FOOT and SHAPE, a recipe function
##           and a match arm in [method building]), new material ramps, new drawing helpers.
## Not here: the buildings of the early eras and village houses -> PixelArtFactory.gd;
##           placing buildings in the world -> Building.gd / the world scenes; the title
##           backdrop -> scenes/ui/TitleArt.gd.

## Texels per world pixel.
const ART: int = 2
## Bump when the art changes.
const VERSION: int = 2
## World pixels between a building's ground line and the bottom of its texture.
const GROUND_PAD: int = 8
## 4x4 Bayer matrix (0..15) for ordered dithering between tones.
const BAYER: Array[float] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
## Direction the light comes from (upper left, a little in front); shadows fall down and right.
const LIGHT := Vector3(-0.55, -0.62, 0.56)

# Material ramps, dark to light: darks toward purple/blue, lights toward warm yellow.
## Material ramp: grey stone.
const STONE: Array[Color] = [Color("#2f2838"), Color("#4b4252"), Color("#6c6270"), Color("#8f8589"), Color("#b3a99f"), Color("#d6ccbb"), Color("#eee5d2")]
## Material ramp: dark granite.
const GRANITE: Array[Color] = [Color("#272431"), Color("#3e3a49"), Color("#585461"), Color("#757181"), Color("#97929d"), Color("#bdb6b9")]
## Material ramp: pale marble.
const MARBLE: Array[Color] = [Color("#4f4a63"), Color("#7d7891"), Color("#a7a3b5"), Color("#cdcad3"), Color("#e9e6e6"), Color("#fbf8ef")]
## Material ramp: terracotta roof tile.
const TERRA: Array[Color] = [Color("#371521"), Color("#622327"), Color("#93362b"), Color("#c25430"), Color("#e07a42"), Color("#f4a865")]
## Material ramp: teal glazed tile.
const TEAL: Array[Color] = [Color("#10243a"), Color("#173f55"), Color("#226478"), Color("#318c98"), Color("#55b4b0"), Color("#9ddccb")]
## Material ramp: wood.
const WOOD: Array[Color] = [Color("#22141c"), Color("#3f2725"), Color("#613d2e"), Color("#87583a"), Color("#ad7c4c"), Color("#d2a466")]
## Material ramp: plaster walls.
const PLASTER: Array[Color] = [Color("#5f5468"), Color("#8f8189"), Color("#b9aba3"), Color("#dbcdb9"), Color("#f2e7d0"), Color("#fff8e4")]
## Material ramp: red cloth.
const CLOTH_RED: Array[Color] = [Color("#3e0f22"), Color("#6f1a2b"), Color("#a32a32"), Color("#cf4a3c"), Color("#ec7b56"), Color("#fbb07c")]
## Material ramp: cream cloth.
const CLOTH_CREAM: Array[Color] = [Color("#6c5a4e"), Color("#a3907a"), Color("#cfbd9c"), Color("#ecdfbf"), Color("#fdf5df")]
## Material ramp: blue cloth.
const CLOTH_BLUE: Array[Color] = [Color("#121d45"), Color("#1c3472"), Color("#2a55a2"), Color("#4380c8"), Color("#79b2e2"), Color("#b8e0f2")]
## Material ramp: green cloth.
const CLOTH_GREEN: Array[Color] = [Color("#12302a"), Color("#1c4c35"), Color("#2c6e40"), Color("#4a9450"), Color("#7dbd68"), Color("#bfe28f")]
## Material ramp: gold.
const GOLD: Array[Color] = [Color("#4a2c12"), Color("#82541a"), Color("#b8851f"), Color("#e0b53a"), Color("#f7e07a"), Color("#fffbd0")]
## Material ramp: weathered bronze.
const BRONZE: Array[Color] = [Color("#16302e"), Color("#22504a"), Color("#33756a"), Color("#4f9a86"), Color("#7fc0a4"), Color("#c4e8cf")]
## Material ramp: iron.
const IRON: Array[Color] = [Color("#1d1e28"), Color("#363a48"), Color("#555d6e"), Color("#7f8a9b"), Color("#b4bfcd"), Color("#e6edf3")]
## Material ramp: foliage.
const LEAF: Array[Color] = [Color("#142a22"), Color("#1f4228"), Color("#2f5f2e"), Color("#4a8236"), Color("#73a845"), Color("#a8cf62")]
## Material ramp: window glass.
const GLASS: Array[Color] = [Color("#141a33"), Color("#1d2b4d"), Color("#2c4570"), Color("#4a6e9a"), Color("#8fb4cf")]
## Material ramp: lit windows and fire glow.
const GLOW: Array[Color] = [Color("#5a2a16"), Color("#a3541c"), Color("#e09a34"), Color("#f7cf63"), Color("#fff2b0")]
## Colour of cast and contact shadows (translucent).
const SHADOW := Color(0.09, 0.06, 0.15, 0.34)
## Dark outline colour mixed into edges.
const INK := Color("#1a1024")

## World-pixel footprint of each building around its anchor (front middle, on the ground).
const FOOT: Dictionary = {
	"market": Rect2(-104, -46, 208, 50),
	"statue": Rect2(-26, -22, 52, 26),
	"academy": Rect2(-116, -74, 232, 78),
	"town_house": Rect2(-82, -72, 164, 76),
	"barracks": Rect2(-108, -62, 216, 66),
	"university": Rect2(-140, -96, 280, 100),
	"multistory_house": Rect2(-112, -150, 224, 154),
	"renaissance_house": Rect2(-112, -150, 224, 154),
	"industrial_house": Rect2(-112, -150, 224, 154),
	"imperial_house": Rect2(-112, -150, 224, 154),
	"modern_house": Rect2(-112, -150, 224, 154),
	"contemporary_house": Rect2(-112, -150, 224, 154),
	"shop": Rect2(-112, -150, 224, 154),
	"cafe": Rect2(-112, -150, 224, 154),
	"office": Rect2(-112, -150, 224, 154),
	"apartment": Rect2(-112, -150, 224, 154),
	"factory": Rect2(-112, -150, 224, 154),
	"warehouse": Rect2(-112, -150, 224, 154),
	"school": Rect2(-112, -150, 224, 154),
	"park": Rect2(-112, -150, 224, 154),
	"station": Rect2(-112, -150, 224, 154),
}
## Collision box (world px) of each building, centred a little above the anchor.
const SHAPE: Dictionary = {
	"market": Vector2(196, 30),
	"statue": Vector2(40, 18),
	"academy": Vector2(222, 46),
	"town_house": Vector2(154, 44),
	"barracks": Vector2(204, 40),
	"university": Vector2(264, 58),
	"multistory_house": Vector2(196, 110),
	"renaissance_house": Vector2(196, 110),
	"industrial_house": Vector2(196, 110),
	"imperial_house": Vector2(196, 110),
	"modern_house": Vector2(196, 110),
	"contemporary_house": Vector2(196, 110),
	"shop": Vector2(196, 110),
	"cafe": Vector2(196, 110),
	"office": Vector2(196, 110),
	"apartment": Vector2(196, 110),
	"factory": Vector2(200, 110),
	"warehouse": Vector2(196, 110),
	"school": Vector2(200, 110),
	"park": Vector2(8, 8),
	"station": Vector2(200, 110),
}
## Ids painted here.
const IDS: Array[String] = ["market", "statue", "academy", "town_house", "barracks", "university", "multistory_house",
	"renaissance_house", "industrial_house", "imperial_house", "modern_house", "contemporary_house",
	"shop", "cafe", "office", "apartment", "factory", "warehouse", "school", "park", "station"]
## Statue variants: pose (0 orator, 1 warrior, 2 bearer) x material (marble, bronze).
const STATUE_VARIANTS: int = 6
## Town houses whose look is assembled per lot from [method house_params].
const HOUSE_IDS: Array[String] = ["town_house", "multistory_house", "renaissance_house", "industrial_house", "imperial_house",
	"modern_house", "contemporary_house", "shop", "cafe", "office", "apartment", "factory", "warehouse", "school", "park", "station"]
## The deep town houses of the later eras and the era each belongs to (drawn by [method _era_house]).
const ERA_HOUSES: Dictionary = {
	"renaissance_house": 7, "industrial_house": 8, "imperial_house": 9, "modern_house": 10, "contemporary_house": 11,
}
## Distinct looks per town house id; a lot's variant wraps round this many.
const HOUSE_VARIANTS: int = 12
## Ochre plaster.
const OCHRE: Array[Color] = [Color("#5e3f2e"), Color("#8f6238"), Color("#c08f48"), Color("#dcb366"), Color("#efd393"), Color("#fbecc0")]
## Rose plaster.
const ROSE: Array[Color] = [Color("#5a3446"), Color("#8c5260"), Color("#bb7a7a"), Color("#d9a296"), Color("#efc9b4"), Color("#fbe7d6")]
## Lime-washed plaster.
const LIME: Array[Color] = [Color("#4d5566"), Color("#7f8894"), Color("#b0b6b8"), Color("#d6d8d0"), Color("#eeeee4"), Color("#fdfdf6")]
## Brown roof tile.
const TILE_BROWN: Array[Color] = [Color("#2a1418"), Color("#4c2421"), Color("#723a2a"), Color("#985636"), Color("#bb7a4a"), Color("#d9a266")]
## Blue-grey roof slate.
const SLATE: Array[Color] = [Color("#141827"), Color("#252b3d"), Color("#3a4257"), Color("#566076"), Color("#7d879b"), Color("#aab3c2")]
## Straw thatch.
const THATCH: Array[Color] = [Color("#3a2a1a"), Color("#5e4526"), Color("#86662f"), Color("#a98a3f"), Color("#c9ac55"), Color("#e6cf7c")]
## Dark oak beams.
const WOOD_DARK: Array[Color] = [Color("#140c14"), Color("#2a1a1c"), Color("#432a26"), Color("#5f3d30"), Color("#80573f"), Color("#a3784f")]
## Material ramp: red brick.
const BRICK: Array[Color] = [Color("#2a1220"), Color("#4e1c24"), Color("#7a2e2c"), Color("#a3473a"), Color("#c76a4c"), Color("#e39a72")]
## Material ramp: a flat roof's gravel and zinc.
const ROOF_FLAT: Array[Color] = [Color("#262633"), Color("#3c3d4c"), Color("#5a5b68"), Color("#7d7c84"), Color("#a3a0a2"), Color("#cbc6bf")]
## Material ramp: cedar cladding.
const CEDAR: Array[Color] = [Color("#2e1612"), Color("#542a1c"), Color("#7e4426"), Color("#a86434"), Color("#cc8a4c"), Color("#e8b678")]
## Material ramp: solar cells.
const SOLAR: Array[Color] = [Color("#0a0f2a"), Color("#142050"), Color("#1f3478"), Color("#35569e"), Color("#6f93cc")]

## Built textures by key (version, id, variant); filled on first request.
static var _cache: Dictionary = {}
## Shared simplex noise (seed 9137) used by [method _nz]; created on first use.
static var _noise: FastNoiseLite = null


## The texture of town building [param id] (one of IDS); [param variant] picks a statue's
## subject or a town house's look (HOUSE_IDS), and is ignored by the other buildings.
static func building(id: String, variant: int = 0) -> ImageTexture:
	# cached by version, id and variant (wrapped, so a lot number maps onto a few textures)
	if id == "statue":
		variant = posmod(variant, STATUE_VARIANTS)
	elif id in HOUSE_IDS:
		variant = posmod(variant, HOUSE_VARIANTS)
	else:
		variant = 0
	var key: String = "b%d|%s|%d" % [VERSION, id, variant]
	if not _cache.has(key):
		_cache[key] = _tex(build_image(id, variant))
	return _cache[key]


## The image of town building [param id] as [param variant], uncached. Pure (reads only
## constants and the shared noise), so it may run on a worker thread once [method warm_up]
## has run on the main thread.
static func build_image(id: String, variant: int) -> Image:
	# -> one recipe function per building id (below); unknown ids give a tiny blank canvas
	match id:
		"market": return _market()
		"statue": return _statue(posmod(variant, STATUE_VARIANTS))
		"academy": return _academy()
		"town_house": return _town_house(posmod(variant, HOUSE_VARIANTS))
		"barracks": return _barracks()
		"university": return _university()
		"multistory_house": return _multistory_house(posmod(variant, HOUSE_VARIANTS))
	if ERA_HOUSES.has(id):
		return _era_house(id, posmod(variant, HOUSE_VARIANTS))
	if id in CityPlan.DISTRICT_IDS:
		return CityDistrictArt.build(id, posmod(variant, HOUSE_VARIANTS))
	return _canvas(8, 8)


## The night lights of a building image [param img] (from [method build_image]): its window
## glass glowing warm where a lamp is on inside (most windows, picked per pane by a hash),
## everything else clear. Shown over the building after dark (Building.gd).
static func night_lights(img: Image) -> Image:
	var lit := Image.create_empty(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	# a pixel is window glass when it is nearer a GLASS tone than any tone of the other cool
	# materials (the light passes tint every colour a little, so exact matches are rare)
	var others: Array = [IRON, GRANITE, SLATE, TEAL, CLOTH_BLUE, ROOF_FLAT]
	var seen: Dictionary = {}
	for y in img.get_height():
		for x in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a < 0.9:
				continue
			var key: int = c.to_rgba32()
			if not seen.has(key):
				var best: float = 9.0
				var gi: int = -1
				for i in GLASS.size():
					var d: float = _cdist(c, GLASS[i])
					if d < best:
						best = d
						gi = i
				var other: float = 9.0
				for ramp in others:
					for o in ramp:
						other = minf(other, _cdist(c, o))
				seen[key] = gi if best < 0.02 and best < other else -1
			var g: int = int(seen[key])
			var cell: int = (x / 36) * 73 + (y / 50) * 151
			if g < 0 or _hash(cell) > 0.72:
				continue
			# rooms differ: warm lamps or cool tube light, brighter or dimmer, the glass's
			# own shading kept faintly
			var tone: Color = GLOW[clampi(2 + g / 2, 2, GLOW.size() - 1)]
			if _hash(cell + 7) < 0.3:
				tone = Color("#dfe9ee").lerp(Color("#aebfd0"), 0.5 - float(g) * 0.12)
			tone.a = 0.62 + 0.3 * _hash(cell + 13)
			lit.set_pixel(x, y, tone)
	return lit


## Squared RGB distance between [param a] and [param b].
static func _cdist(a: Color, b: Color) -> float:
	return (a.r - b.r) * (a.r - b.r) + (a.g - b.g) * (a.g - b.g) + (a.b - b.b) * (a.b - b.b)


## Wraps an image from [method build_image] as a texture sized for Building.gd.
static func texture_of(img: Image) -> ImageTexture:
	return _tex(img)


## Puts a texture painted elsewhere (a worker thread) into the cache. Main thread only.
static func store(id: String, variant: int, tex: ImageTexture) -> void:
	_cache["b%d|%s|%d" % [VERSION, id, posmod(variant, HOUSE_VARIANTS if id in HOUSE_IDS else 1)]] = tex


## Creates the shared noise on the main thread, before any recipe runs on a worker.
static func warm_up() -> void:
	_nz(0.0, 0.0)


## A town plaza laid in stone setts: an oval of rings round a rosette, kerbed, 260x196 world
## pixels; [param variant] 0..3 shifts the stone and the wear.
static func plaza(variant: int) -> ImageTexture:
	# cached by version and variant
	var key: String = "plaza%d|%d" % [VERSION, variant]
	if not _cache.has(key):
		_cache[key] = _tex(_plaza(variant))
	return _cache[key]


## A coin stack icon (16x16 world px) for the HUD.
static func coin_icon() -> ImageTexture:
	# cached by version
	var key: String = "coin%d" % VERSION
	if not _cache.has(key):
		var img := _canvas(16, 16)
		# three stacked gold coins, then the front coin face and an outline
		for i in 3:
			var cy: int = 24 - i * 5
			_disc(img, 13.0 + float(i % 2), float(cy), 9.0, 4.0, GOLD, 0.25)
			for x in range(5, 23):
				_put(img, x, cy + 1, GOLD[1] if x > 18 else GOLD[2])
		_disc(img, 20.0, 12.0, 8.0, 8.0, GOLD, 0.5)
		_disc(img, 20.0, 12.0, 4.6, 4.6, GOLD, 0.35)
		_rect(img, 19, 10, 3, 4, GOLD[1])
		_put(img, 17, 8, GOLD[5])
		_outline(img)
		_cache[key] = _tex(img)
	return _cache[key]


## How town house [param id] (one of HOUSE_IDS) looks as [param variant]: width, storeys,
## materials, door, roof and the small things round it, picked by a generator seeded from
## the id and variant so the same lot always gets the same house. Read by the recipes and
## by [method shape_of].
static func house_params(id: String, variant: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%s#%d" % [id, posmod(variant, HOUSE_VARIANTS)])
	var p: Dictionary = {}
	p["wall"] = r.randi() % 4      # plaster: cream, ochre, rose, lime
	p["roof"] = r.randi() % 3      # terracotta tile, brown tile, slate
	p["chimney"] = r.randi() % 3   # none, left, right
	p["props"] = r.randi() & 0xffff
	p["boxes"] = r.randf() < 0.6
	p["cloth"] = r.randi() % 3     # red, blue, green
	if id == "town_house":
		p["inset"] = [0, 14, 28][r.randi() % 3]
		p["floors"] = 1 if r.randf() < 0.3 else 2
		p["door"] = r.randi() % 3      # middle, left, right
		p["shutter"] = r.randi() % 4   # green, blue, red, none (plain wood)
		p["balcony"] = r.randf() < 0.5
		p["base"] = r.randi() % 3      # stone, granite, plaster on a plinth
		p["awning"] = r.randf() < 0.3
		p["roof_h"] = [70, 84, 96][r.randi() % 3]
		p["ridge_in"] = [30, 42, 58][r.randi() % 3]
	else:
		p["roof"] = r.randi() % 4      # adds thatch
		p["form"] = r.randi() % 2      # 0 front gable running back, 1 side gable with dormers
		p["annex"] = 0 if r.randf() < 0.55 else 1 + r.randi() % 2   # lean-to: none, west, east
		p["width"] = [360, 380, 400][r.randi() % 3]   # texels, lean-to included
		p["floors"] = 1 if r.randf() < 0.3 else 2
		p["shop"] = r.randf() < 0.55
		p["goods"] = r.randi() % 3     # bread, pots, cloth
		p["brace"] = r.randi() % 3     # diagonal braces, crosses, posts and rail
		p["step"] = [28, 34, 40][r.randi() % 3]
		p["dark_wood"] = r.randf() < 0.4
		p["dormer"] = r.randf() < 0.7
		p["jetty"] = [6, 8][r.randi() % 2]
		p["roof_d"] = [150, 170, 190][r.randi() % 3]
	return p


## Collision box (world px) of building [param id] as [param variant]: SHAPE, narrowed for a
## town house to its own wall width.
static func shape_of(id: String, variant: int) -> Vector2:
	var sz: Vector2 = SHAPE.get(id, Vector2(40, 22))
	if id == "town_house":
		sz.x -= float(int(house_params(id, variant)["inset"]) * 2 / ART)
	elif id == "multistory_house":
		sz.x = float(int(house_params(id, variant)["width"]) / ART - 6)
	elif ERA_HOUSES.has(id):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s#%d" % [id, posmod(variant, HOUSE_VARIANTS)])
		sz.x = float([360, 380, 400][rng.randi() % 3] / ART - 6)
	return sz


## Plaster ramp [param i]: cream, ochre, rose, lime.
static func _wall_ramp(i: int) -> Array[Color]:
	match i:
		1: return OCHRE
		2: return ROSE
		3: return LIME
	return PLASTER


## Roof ramp [param i]: terracotta, brown tile, slate, thatch.
static func _roof_ramp(i: int) -> Array[Color]:
	match i:
		1: return TILE_BROWN
		2: return SLATE
		3: return THATCH
	return TERRA


## Shutter ramp [param i]: green, blue, red, plain wood.
static func _shutter_ramp(i: int) -> Array[Color]:
	match i:
		1: return CLOTH_BLUE
		2: return CLOTH_RED
		3: return WOOD
	return CLOTH_GREEN


## Cloth ramp [param i]: red, blue, green.
static func _cloth_ramp(i: int) -> Array[Color]:
	match i:
		1: return CLOTH_BLUE
		2: return CLOTH_GREEN
	return CLOTH_RED


## A roof texel in [param mat]: slate rows when [param slate], tile rows otherwise.
static func _roof_texel(x: int, y: int, y_top: int, base: float, mat: Array[Color], slate: bool) -> Color:
	if slate:
		return _slate_shade(x, y, y_top, base, mat)
	return _tile_shade(x, y, y_top, base, mat)


## Centres of windows of half width [param half] along a wall from [param x0] to [param x1],
## stepping out both ways from the door at [param dcx]: the first [param first] from it,
## then every [param step].
static func _slots(dcx: int, x0: int, x1: int, first: int, step: int, half: int) -> Array[int]:
	var out: Array[int] = []
	var c: int = dcx - first
	while c - half >= x0 + 8:
		out.append(c)
		c -= step
	c = dcx + first
	while c + half <= x1 - 8:
		out.append(c)
		c += step
	return out


## A stone chimney: [param mode] 0 none, 1 at [param lx], 2 at [param rx]; it rises from
## just under [param ridge].
static func _chimney(img: Image, mode: int, lx: int, rx: int, ridge: int, seed: int) -> void:
	if mode == 0:
		return
	var x: int = lx if mode == 1 else rx
	_ashlar(img, x, ridge - 30, 18, 46, STONE, 9, 6, 0.5, seed)
	_rect(img, x - 3, ridge - 34, 24, 5, STONE[2])
	_rect(img, x - 3, ridge - 34, 24, 1, STONE[5])


## The small things round a house front on ground line [param g], picked by the bits of
## [param bits]: at each corner a barrel, shrub, potted olive, amphora, crate or sacks;
## by the door [param dcx] a shrub or an amphora.
static func _house_props(img: Image, bits: int, x0: int, x1: int, dcx: int, g: int) -> void:
	for k in 2:
		var x: int = x0 - 10 if k == 0 else x1 + 10
		match (bits >> (k * 3)) & 7:
			1: _barrel(img, x, g + 2)
			2: _shrub(img, x, g - 2, 9)
			3: _olive_pot(img, x, g)
			4: _amphora(img, x, g)
			5: _crate(img, x - 12, g - 18, 24, 18)
			6:
				_sack(img, x - 5, g, 0)
				_sack(img, x + 7, g + 1, 1)
	for k in 2:
		var x2: int = dcx - 40 if k == 0 else dcx + 40
		if x2 < x0 + 24 or x2 > x1 - 24:
			continue
		match (bits >> (6 + k * 2)) & 3:
			1: _shrub(img, x2, g - 2, 8)
			2: _amphora(img, x2, g)


## The wares in a shop window of width [param sw] from [param sx], standing on [param base_y]:
## [param goods] 0 loaves, 1 pots, 2 bolts of cloth.
static func _shop_wares(img: Image, goods: int, sx: int, base_y: int, sw: int, cloth: Array[Color]) -> void:
	var n: int = maxi(2, (sw - 10) / 14)
	for i in n:
		var cx: int = sx + 10 + i * (sw - 20) / maxi(n - 1, 1)
		match goods:
			0: _disc(img, float(cx), float(base_y - 6), 5.0, 3.5, GOLD, 0.45)
			1:
				_disc(img, float(cx), float(base_y - 8), 5.0, 7.0, TERRA, 0.5)
				_rect(img, cx - 2, base_y - 16, 4, 2, TERRA[1])
			_: _cloth_bolt(img, cx - 4, base_y - 18, cloth if i % 2 == 0 else CLOTH_CREAM)


## The emblem on a shop sign at ([param cx], [param cy]) for [param goods].
static func _sign_emblem(img: Image, goods: int, cx: int, cy: int, cloth: Array[Color]) -> void:
	match goods:
		0: _disc(img, float(cx), float(cy), 7.0, 5.0, GOLD, 0.55)
		1:
			_disc(img, float(cx), float(cy + 1), 5.0, 6.0, TERRA, 0.55)
			_rect(img, cx - 2, cy - 7, 4, 2, TERRA[1])
		_: _rect_shaded(img, cx - 6, cy - 6, 12, 12, cloth, 0.6, 0.03)


# ============================================================ building recipes
# Coordinates below are texels (world px x ART). G = ground line.

## A market: three stalls under striped awnings (produce, pottery, cloth), with crates,
## sacks and barrels round them.
static func _market() -> Image:
	# canvas size in world px (times ART texels); g is the ground line
	var img := _canvas(216, 140)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	_ground_shadow(img, w / 2 + 6, g + 2, 206, 22)
	# a worn earthen floor under the stalls
	_ellipse_fill(img, float(w / 2), float(g - 30), 204.0, 44.0, func(x: int, y: int) -> Color:
		var t: float = 0.42 + 0.18 * _nz(x * 0.7, y * 0.7) - 0.1 * float(y - (g - 74)) / 88.0
		return _ramp(WOOD, t + 0.22, x, y))
	var stalls: Array = [[24, CLOTH_RED, 0], [160, CLOTH_BLUE, 1], [296, CLOTH_GREEN, 2]]
	for st in stalls:
		_stall(img, int(st[0]), g, st[1], int(st[2]))
	# sacks, crates and barrels between and round the stalls
	_sack(img, 140, g - 6, 0)
	_sack(img, 150, g + 2, 1)
	_crate(img, 274, g - 22, 24, 20)
	_crate(img, 280, g - 4, 22, 18)
	_barrel(img, 12, g - 4)
	_barrel(img, 412, g - 2)
	_amphora(img, 428, g - 30)
	_outline(img)
	return img


## Draws one market stall at [param x0] on ground line [param g]: posts, awning in [param cloth], and goods type [param goods] (0 produce, 1 pottery, 2 cloth).
static func _stall(img: Image, x0: int, g: int, cloth: Array[Color], goods: int) -> void:
	# stall width in texels
	var sw: int = 116
	# back posts and a back cloth in shade
	for px in [x0 + 6, x0 + sw - 12]:
		_post(img, px, g - 118, g - 26, 6)
	_rect_shaded(img, x0 + 12, g - 104, sw - 24, 44, WOOD, 0.22, 0.06)
	# goods on the back shelf
	for i in 6:
		var gx: int = x0 + 20 + i * 15
		match goods:
			0: _basket(img, gx, g - 68, [CLOTH_RED, LEAF, GOLD][i % 3])
			1: _amphora(img, gx + 4, g - 66)
			2: _cloth_bolt(img, gx, g - 82, [CLOTH_RED, CLOTH_BLUE, GOLD, CLOTH_GREEN, CLOTH_CREAM, CLOTH_RED][i])
	# the counter: planks, lit top edge
	_planks(img, x0, g - 46, sw, 42, false, x0)
	_rect(img, x0 - 2, g - 50, sw + 4, 6, WOOD[4])
	_rect(img, x0 - 2, g - 50, sw + 4, 1, WOOD[5])
	_rect(img, x0 - 2, g - 45, sw + 4, 1, WOOD[1])
	_rect(img, x0, g - 4, sw, 4, WOOD[0])
	# goods on the counter
	for i in 5:
		var cx: int = x0 + 12 + i * 21
		match goods:
			0: _produce_pile(img, cx, g - 52, i)
			1: _bowl(img, cx + 4, g - 52, i)
			2: _folded_cloth(img, cx, g - 52, [CLOTH_BLUE, CLOTH_CREAM, CLOTH_RED, GOLD, CLOTH_GREEN][i])
	# front posts
	for px in [x0 - 2, x0 + sw - 4]:
		_post(img, px, g - 112, g - 2, 6)
	# the awning: slopes down toward the viewer, striped, with a scalloped hem
	_awning(img, x0 - 10, g - 140, sw + 20, 40, cloth)
	# a hanging lantern
	_rect(img, x0 + sw / 2, g - 100, 1, 8, IRON[1])
	_disc(img, float(x0 + sw / 2), float(g - 88), 3.5, 4.5, GLOW, 0.6)


## A statue on a stepped plinth. Pose: 0 an orator with raised hand, 1 a warrior with spear
## and shield, 2 a robed bearer holding a bowl; variants 3..5 are the same cast in bronze.
static func _statue(variant: int) -> Image:
	var img := _canvas(64, 116)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	var cx: int = w / 2
	_ground_shadow(img, cx + 8, g + 2, 56, 12)
	# plinth: base slab, die with a bronze plaque, and a cap
	_ashlar(img, cx - 48, g - 18, 96, 18, GRANITE, 24, 9, 0.45, 3)
	_rect(img, cx - 48, g - 18, 96, 2, GRANITE[5])
	_ashlar(img, cx - 36, g - 70, 72, 52, GRANITE, 18, 13, 0.5, 4)
	_rect_shaded(img, cx - 20, g - 56, 40, 22, BRONZE, 0.42, 0.04)
	for i in 4:
		_rect(img, cx - 15 + (i % 2) * 2, g - 51 + i * 5, 26 - (i % 2) * 6, 1, BRONZE[1])
	_rect(img, cx - 42, g - 78, 84, 8, GRANITE[4])
	_rect(img, cx - 42, g - 78, 84, 2, GRANITE[5])
	_rect(img, cx - 42, g - 71, 84, 1, GRANITE[1])
	# small shrubs at the foot
	_shrub(img, cx - 52, g - 4, 10)
	_shrub(img, cx + 50, g - 2, 9)
	var mat: Array[Color] = BRONZE if variant >= 3 else MARBLE
	_figure(img, cx, g - 78, variant % 3, mat)
	_outline(img)
	return img


## A school of philosophers: a colonnade on three steps under a pediment with a carved
## frieze, terracotta roof behind, a dark hall with scrolls beyond the columns.
static func _academy() -> Image:
	var img := _canvas(240, 182)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	_ground_shadow(img, w / 2 + 10, g + 2, 236, 22)
	var x0: int = 24
	var x1: int = w - 24
	# roof planes seen from above, behind the pediment
	var apex: Vector2 = Vector2(w / 2, g - 290)
	_quad(img, Vector2(x0 - 6, g - 206), apex, apex + Vector2(0, -42), Vector2(x0 - 6, g - 248), func(x: int, y: int, u: float, v: float) -> Color:
		return _tile_shade(x, y, g - 290, 0.62 - 0.1 * u))
	_quad(img, apex, Vector2(x1 + 6, g - 206), Vector2(x1 + 6, g - 248), apex + Vector2(0, -42), func(x: int, y: int, u: float, v: float) -> Color:
		return _tile_shade(x, y, g - 290, 0.44 - 0.08 * u))
	# the hall wall behind the colonnade, in the portico's shade
	_ashlar(img, x0 + 10, g - 176, x1 - x0 - 20, 152, STONE, 30, 12, 0.3, 7)
	_gradient_dark(img, x0 + 10, g - 176, x1 - x0 - 20, 40, 0.35)
	# doorway with scroll shelves inside
	var dx: int = w / 2 - 26
	_rect(img, dx - 4, g - 124, 60, 100, STONE[5])
	_rect(img, dx, g - 120, 52, 96, INK)
	for sy in [g - 104, g - 80, g - 56]:
		_rect(img, dx + 4, sy, 44, 3, WOOD[2])
		for i in 7:
			_disc(img, float(dx + 8 + i * 6), float(sy - 4), 2.6, 3.2, CLOTH_CREAM, 0.45)
	# niches with busts either side
	for nx in [x0 + 86, x1 - 86]:
		_rect(img, nx - 14, g - 140, 28, 56, STONE[0])
		_disc(img, float(nx), float(g - 140), 14.0, 10.0, [STONE[0], STONE[0]] as Array[Color], 0.0, true)
		_bust(img, nx, g - 92)
	# steps
	for i in 3:
		var sy2: int = g - 8 - i * 8
		_rect_shaded(img, x0 - 12 + i * 8, sy2, x1 - x0 + 24 - i * 16, 8, MARBLE, 0.55 - 0.05 * i, 0.04)
		_rect(img, x0 - 12 + i * 8, sy2, x1 - x0 + 24 - i * 16, 1, MARBLE[5])
		_rect(img, x0 - 12 + i * 8, sy2 + 7, x1 - x0 + 24 - i * 16, 1, MARBLE[1])
	# columns
	var cols: int = 7
	for i in cols:
		var ccx: int = x0 + 8 + int(float(i) * float(x1 - x0 - 16) / float(cols - 1))
		_column(img, ccx, g - 184, g - 24, 22, MARBLE)
	# entablature: architrave, triglyph frieze, cornice
	_rect_shaded(img, x0 - 8, g - 204, x1 - x0 + 16, 20, MARBLE, 0.62, 0.04)
	_rect(img, x0 - 8, g - 186, x1 - x0 + 16, 2, MARBLE[1])
	_rect_shaded(img, x0 - 8, g - 222, x1 - x0 + 16, 18, MARBLE, 0.55, 0.04)
	var tx: int = x0 - 4
	while tx < x1:
		_rect(img, tx, g - 220, 10, 14, MARBLE[2])
		_rect(img, tx + 3, g - 220, 1, 14, MARBLE[0])
		_rect(img, tx + 6, g - 220, 1, 14, MARBLE[0])
		tx += 26
	_rect(img, x0 - 14, g - 230, x1 - x0 + 28, 8, MARBLE[5])
	_rect(img, x0 - 14, g - 223, x1 - x0 + 28, 1, MARBLE[1])
	# pediment: recessed tympanum with a carved procession, raking cornices
	var lt := Vector2(x0 - 14, g - 230)
	var rt := Vector2(x1 + 14, g - 230)
	_tri(img, lt, apex + Vector2(0, 4), rt, func(x: int, y: int) -> Color:
		return _ramp(MARBLE, 0.36 + 0.1 * _nz(x, y), x, y))
	for i in 9:
		var fx: int = w / 2 - 128 + i * 32
		var depth: float = 1.0 - absf(float(fx - w / 2)) / 150.0
		_relief_figure(img, fx, g - 236, int(8.0 + 28.0 * depth))
	_rake(img, lt, apex, MARBLE, true)
	_rake(img, apex, rt, MARBLE, false)
	# acroteria
	_disc(img, apex.x, apex.y - 6, 7.0, 7.0, GOLD, 0.55)
	_disc(img, lt.x + 6, lt.y - 6, 5.0, 5.0, GOLD, 0.5)
	_disc(img, rt.x - 6, rt.y - 6, 5.0, 5.0, GOLD, 0.45)
	# a brazier on the steps and potted olives at the ends
	_brazier(img, x0 + 40, g - 26)
	_olive_pot(img, x0 - 18, g)
	_olive_pot(img, x1 + 18, g)
	_outline(img)
	return img


## A Classical town house assembled from [method house_params]: one or two storeys, a
## stone, granite or plastered ground floor, plaster in one of four colours, shutters,
## an arched door in the middle or to one side, a hipped roof of tile or slate, and its
## own chimney, balcony, flower boxes and things by the door.
static func _town_house(variant: int) -> Image:
	var p: Dictionary = house_params("town_house", variant)
	var img := _canvas(176, 182)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	var x0: int = 30 + int(p["inset"])
	var x1: int = w - 30 - int(p["inset"])
	var bw: int = x1 - x0
	var two: bool = int(p["floors"]) == 2
	var wall: Array[Color] = _wall_ramp(int(p["wall"]))
	var roof: Array[Color] = _roof_ramp(int(p["roof"]))
	var shut: Array[Color] = _shutter_ramp(int(p["shutter"]))
	var has_shut: bool = int(p["shutter"]) != 3
	var top: int = g - (184 if two else 122)
	var dcx: int = [x0 + bw / 2, x0 + 46, x1 - 46][int(p["door"])]
	_ground_shadow(img, w / 2 + 10, g + 2, bw / 2 + 22, 20)
	# walls: the ground floor (stone, granite or plaster on a stone plinth), then the upper floor
	var gf_top: int = g - 98 if two else top
	match int(p["base"]):
		0: _ashlar(img, x0, gf_top, bw, g - gf_top, STONE, 26, 12, 0.5, 11 + variant)
		1: _ashlar(img, x0, gf_top, bw, g - gf_top, GRANITE, 22, 10, 0.56, 17 + variant)
		_:
			_plaster(img, x0, gf_top, bw, g - gf_top, wall, 5 + variant)
			_ashlar(img, x0, g - 22, bw, 22, STONE, 18, 11, 0.5, 3 + variant)
	if two:
		_plaster(img, x0, top, bw, 86, wall, 12 + variant)
		for qy in range(top, g - 98, 12):
			var long: bool = ((qy - top) / 12) % 2 == 0
			_rect_shaded(img, x0, qy, 18 if long else 12, 11, STONE, 0.62, 0.03)
			_rect_shaded(img, x1 - (18 if long else 12), qy, 18 if long else 12, 11, STONE, 0.48, 0.03)
		# string course between the floors
		_rect_shaded(img, x0 - 6, g - 104, bw + 12, 8, STONE, 0.66, 0.03)
		_rect(img, x0 - 6, g - 104, bw + 12, 1, STONE[6])
		_rect(img, x0 - 6, g - 97, bw + 12, 1, STONE[1])
	elif int(p["base"]) == 2:
		# corner stones up a single plastered storey
		for qy in range(top, g - 22, 12):
			var long1: bool = ((qy - top) / 12) % 2 == 0
			_rect_shaded(img, x0, qy, 16 if long1 else 10, 11, STONE, 0.62, 0.03)
			_rect_shaded(img, x1 - (16 if long1 else 10), qy, 16 if long1 else 10, 11, STONE, 0.48, 0.03)
	# the arched door with two steps
	_arch_door(img, dcx, g, 36, 70)
	_rect_shaded(img, dcx - 30, g - 4, 60, 6, STONE, 0.6, 0.03)
	_rect(img, dcx - 30, g - 4, 60, 1, STONE[6])
	# ground floor windows either side of the door (iron grilles on stone, shutters on plaster)
	var gw: int = 34 if two else 30
	var gh: int = 38 if two else 44
	var gy: int = g - 78 if two else g - 86
	var plaster_gf: bool = int(p["base"]) == 2 or not two
	var gstep: int = 62 if not (plaster_gf and has_shut) else 74
	var gwins: Array[int] = _slots(dcx, x0, x1, gstep, gstep, gw / 2 + (gw / 2 + 4 if plaster_gf and has_shut else 6))
	var awn_done: bool = not bool(p["awning"])
	for cx in gwins:
		var wx: int = cx - gw / 2
		_window(img, wx, gy, gw, gh, plaster_gf and has_shut, shut)
		if not plaster_gf:
			for gx in range(wx + 6, wx + gw - 2, 7):
				_rect(img, gx, gy + 2, 1, gh - 4, IRON[1])
		if not awn_done and two:
			_awning(img, wx - 8, g - 96, gw + 16, 16, _cloth_ramp(int(p["props"]) % 3))
			awn_done = true
		elif bool(p["boxes"]) and not two:
			_flower_box(img, wx - 4, gy + gh + 4, gw + 8)
	if two:
		# upper floor: shuttered windows with flower boxes, a balcony over the door
		var uwins: Array[int] = _slots(dcx, x0, x1, 74, 74, 34)
		uwins.push_front(dcx)
		for cx in uwins:
			var tall: bool = cx == dcx and bool(p["balcony"])
			var ww: int = 32 if tall else 28
			var wh: int = 48 if tall else 40
			_window(img, cx - ww / 2, g - 124 - wh + (0 if tall else -2), ww, wh, has_shut, shut)
			if tall:
				_balcony(img, cx - 26, g - 124, 52)
			elif bool(p["boxes"]):
				_flower_box(img, cx - ww / 2 - 4, g - 124, ww + 8)
		_wall_lamp(img, dcx + 30, g - 86)
	# hipped roof
	var eave: int = top
	var ridge: int = eave - int(p["roof_h"])
	var ri: int = mini(int(p["ridge_in"]), bw / 2 - 24)
	var slate: bool = int(p["roof"]) == 2
	_trap(img, ridge, eave, x0 + ri, x1 - ri, x0 - 16, x1 + 16, func(x: int, y: int, u: float, v: float) -> Color:
		return _roof_texel(x, y, ridge, 0.62 - 0.16 * u + 0.04 * v, roof, slate))
	# hips: the left one in sun, the right in shade
	_hip_edge(img, Vector2(x0 + ri, ridge), Vector2(x0 - 16, eave), roof, true)
	_hip_edge(img, Vector2(x1 - ri, ridge), Vector2(x1 + 16, eave), roof, false)
	_rect(img, x0 + ri - 2, ridge - 3, bw - 2 * ri + 4, 5, roof[1])
	_rect(img, x0 + ri - 2, ridge - 3, bw - 2 * ri + 4, 1, roof[5])
	_rect(img, x0 - 16, eave, bw + 32, 3, roof[0])
	_gradient_dark(img, x0, eave + 3, bw, 10, 0.4)
	_chimney(img, int(p["chimney"]), x0 + ri + 8, x1 - ri - 26, ridge, 13 + variant)
	_house_props(img, int(p["props"]), x0, x1, dcx, g)
	_outline(img)
	return img


## Barracks: a long stone hall under a terracotta roof, a banded gate between banners,
## shields along the wall, a spear rack and a straw training dummy.
static func _barracks() -> Image:
	var img := _canvas(224, 158)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	_ground_shadow(img, w / 2 + 10, g + 2, 218, 20)
	var x0: int = 36
	var x1: int = w - 36
	_ashlar(img, x0, g - 116, x1 - x0, 116, GRANITE, 28, 13, 0.52, 21)
	# a darker plinth course
	_ashlar(img, x0 - 4, g - 22, x1 - x0 + 8, 22, GRANITE, 32, 11, 0.32, 22)
	# roof
	var eave: int = g - 116
	var ridge: int = g - 204
	_trap(img, ridge, eave, x0 + 20, x1 - 20, x0 - 14, x1 + 14, func(x: int, y: int, u: float, v: float) -> Color:
		return _tile_shade(x, y, ridge, 0.6 - 0.14 * u))
	_rect(img, x0 + 18, ridge - 3, x1 - x0 - 36, 5, TERRA[1])
	_rect(img, x0 + 18, ridge - 3, x1 - x0 - 36, 1, TERRA[5])
	_hip_edge(img, Vector2(x0 + 20, ridge), Vector2(x0 - 14, eave), TERRA, true)
	_hip_edge(img, Vector2(x1 - 20, ridge), Vector2(x1 + 14, eave), TERRA, false)
	_rect(img, x0 - 14, eave, x1 - x0 + 28, 3, TERRA[0])
	_gradient_dark(img, x0, eave + 3, x1 - x0, 10, 0.4)
	# gate
	var gcx: int = w / 2
	_rect_shaded(img, gcx - 34, g - 96, 68, 96, GRANITE, 0.66, 0.03)
	_disc(img, float(gcx), float(g - 96), 34.0, 22.0, GRANITE, 0.66, true)
	_planks(img, gcx - 26, g - 82, 52, 82, true, 23)
	_disc(img, float(gcx), float(g - 82), 26.0, 16.0, WOOD, 0.4, true)
	for by in [g - 66, g - 30]:
		_rect_shaded(img, gcx - 26, by, 52, 4, IRON, 0.45, 0.02)
		for bx in range(gcx - 22, gcx + 24, 9):
			_put(img, bx, by + 1, IRON[5])
	_rect(img, gcx, g - 92, 1, 92, WOOD[0])
	_disc(img, float(gcx - 6), float(g - 44), 2.5, 2.5, IRON, 0.6)
	_disc(img, float(gcx + 6), float(g - 44), 2.5, 2.5, IRON, 0.6)
	# arrow slits and round shields along the wall
	for i in 4:
		var sx: int = [x0 + 26, x0 + 92, x1 - 92, x1 - 26][i]
		_rect(img, sx - 2, g - 100, 5, 26, INK)
		_rect(img, sx - 3, g - 102, 7, 2, GRANITE[5])
		_shield(img, sx, g - 52, [CLOTH_RED, CLOTH_BLUE, CLOTH_RED, CLOTH_BLUE][i])
	# banners either side of the gate
	for bx2 in [gcx - 52, gcx + 46]:
		_banner(img, bx2, g - 112, CLOTH_RED)
	# a spear rack on the left, a training dummy on the right
	_spear_rack(img, x0 - 30, g + 2)
	_dummy(img, x1 + 24, g + 2)
	_crate(img, x1 - 4, g - 14, 22, 18)
	_outline(img)
	return img


## A university: a pale stone hall with a tall pointed window over its portal, a clock tower
## under a teal spire, two wings with arched windows and teal roofs, corner turrets.
static func _university() -> Image:
	var img := _canvas(288, 264)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	var cx: int = w / 2
	_ground_shadow(img, cx + 12, g + 2, 284, 24)
	# wings
	for side in [-1, 1]:
		var wx0: int = 24 if side < 0 else cx + 100
		var wx1: int = cx - 100 if side < 0 else w - 24
		var weave: int = g - 200
		var wridge: int = g - 268
		_trap(img, wridge, weave, wx0 + 22, wx1 - 22, wx0 - 10, wx1 + 10, func(x: int, y: int, u: float, v: float) -> Color:
			return _slate_shade(x, y, wridge, 0.62 - 0.18 * u))
		_hip_edge(img, Vector2(wx0 + 22, wridge), Vector2(wx0 - 10, weave), TEAL, true)
		_hip_edge(img, Vector2(wx1 - 22, wridge), Vector2(wx1 + 10, weave), TEAL, false)
		_rect(img, wx0 + 20, wridge - 3, wx1 - wx0 - 40, 5, TEAL[1])
		_rect(img, wx0 + 20, wridge - 3, wx1 - wx0 - 40, 1, TEAL[5])
		_ashlar(img, wx0, weave, wx1 - wx0, g - weave, STONE, 24, 12, 0.6 if side < 0 else 0.5, 31 + side)
		_rect(img, wx0 - 10, weave, wx1 - wx0 + 20, 3, TEAL[0])
		_gradient_dark(img, wx0, weave + 3, wx1 - wx0, 10, 0.38)
		for row in 2:
			for i in 3:
				var ax: int = wx0 + 18 + i * ((wx1 - wx0 - 36) / 3) + 4
				_arched_window(img, ax, weave + 22 + row * 84, 22, 50, GLASS)
		_rect_shaded(img, wx0 - 4, g - 112, wx1 - wx0 + 8, 6, STONE, 0.7, 0.02)
	# corner turrets
	for tcx in [22, w - 22]:
		_turret(img, tcx, g, 30, 196)
	# central hall
	var hx0: int = cx - 104
	var hx1: int = cx + 104
	var heave: int = g - 262
	var hridge: int = g - 318
	_trap(img, hridge, heave, hx0 + 20, hx1 - 20, hx0 - 10, hx1 + 10, func(x: int, y: int, u: float, v: float) -> Color:
		return _slate_shade(x, y, hridge, 0.6 - 0.16 * u))
	_ashlar(img, hx0, heave, hx1 - hx0, g - heave, STONE, 26, 13, 0.62, 41)
	_rect(img, hx0 - 10, heave, hx1 - hx0 + 20, 3, TEAL[0])
	_gradient_dark(img, hx0, heave + 3, hx1 - hx0, 10, 0.36)
	# buttresses
	for bx in [hx0, hx0 + 52, hx1 - 64, hx1 - 12]:
		_rect_shaded(img, bx, heave + 20, 12, g - heave - 20, STONE, 0.72, 0.03)
		_rect(img, bx, heave + 20, 12, 2, STONE[6])
	# great pointed window
	_gothic_window(img, cx, heave + 30, 64, 128)
	# portal with stairs
	_rect_shaded(img, cx - 40, g - 92, 80, 92, STONE, 0.74, 0.03)
	_pointed_arch(img, cx, g - 92, 40, 30, STONE, 0.74)
	_rect(img, cx - 28, g - 84, 56, 84, INK)
	_pointed_arch(img, cx, g - 84, 28, 22, [INK, INK, INK, INK] as Array[Color], 0.5)
	_planks(img, cx - 24, g - 70, 48, 70, true, 43)
	_rect(img, cx, g - 70, 1, 70, WOOD[0])
	for i in 3:
		var sy: int = g - 6 + i * 4 - 8
		_rect_shaded(img, cx - 52 - i * 6, sy + 8, 104 + i * 12, 5, STONE, 0.68, 0.02)
		_rect(img, cx - 52 - i * 6, sy + 8, 104 + i * 12, 1, STONE[6])
	for bnx in [cx - 66, cx + 58]:
		_banner(img, bnx, g - 150, CLOTH_BLUE)
	# clock tower and spire
	var tx0: int = cx - 40
	var tx1: int = cx + 40
	var ttop: int = g - 406
	_ashlar(img, tx0, ttop, tx1 - tx0, heave - ttop + 40, STONE, 20, 12, 0.66, 47)
	_rect_shaded(img, tx0 - 6, ttop, tx1 - tx0 + 12, 8, STONE, 0.74, 0.02)
	_rect(img, tx0 - 6, ttop, tx1 - tx0 + 12, 1, STONE[6])
	_clock(img, cx, ttop + 46, 26)
	_arched_window(img, cx - 9, ttop + 82, 18, 30, GLASS)
	_spire(img, cx, ttop, 58, 124)
	_outline(img)
	return img


## A Medieval town house assembled from [method house_params], as deep as it is wide: a
## stone ground floor (a shop with wares, awning and sign, or a home), one or two jettied
## timber-frame floors, and a big roof that runs back over the house: either a front gable
## whose two slopes go back from the street (the lit west slope and the shaded east one),
## or a side gable whose front slope climbs back to a ridge, with dormers. Some have a
## lean-to on one side. Lit from the upper left: eaves and jetties throw shadows on the
## walls, windows sit in deep reveals, and the house casts its shadow east on the ground.
static func _multistory_house(variant: int) -> Image:
	var p: Dictionary = house_params("multistory_house", variant)
	var img := _canvas(232, 340)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	var wall: Array[Color] = _wall_ramp(int(p["wall"]))
	var wood: Array[Color] = WOOD_DARK if bool(p["dark_wood"]) else WOOD
	var roof: Array[Color] = _roof_ramp(int(p["roof"]))
	var roof_kind: int = int(p["roof"])          # 0/1 tile, 2 slate, 3 thatch
	var cloth: Array[Color] = _cloth_ramp(int(p["cloth"]))
	var shop: bool = bool(p["shop"])
	var annex: int = int(p["annex"])             # 0 none, 1 west, 2 east
	var aw: int = 92 if annex != 0 else 0
	var wt: int = int(p["width"])
	var left: int = (w - wt) / 2 - 4
	var x0: int = left + (aw if annex == 1 else 0)
	var x1: int = x0 + wt - aw
	var bw: int = x1 - x0
	var floors: int = int(p["floors"])
	var jet: int = int(p["jetty"])
	var depth: int = int(p["roof_d"]) + (40 if floors == 1 else 0)
	var door_right: bool = int(p["props"]) % 2 == 0
	# cast shadow on the ground east of the house and a contact shadow along its front
	_cast_shadow(img, maxi(x1 + jet * floors, left + wt) - 6, g, 34, depth + 60)
	_ground_shadow(img, left + wt / 2 + 8, g + 2, wt / 2 + 14, 12)
	# the lean-to: one storey of planks under a shed roof running back to the house wall
	if annex != 0:
		var ax0: int = left if annex == 1 else x1
		_lean_to(img, ax0, g, aw, 86, depth, annex == 1, wood, roof, roof_kind, variant)
	# ground floor in stone
	_ashlar(img, x0, g - 96, bw, 96, STONE if int(p["wall"]) != 3 else GRANITE, 24, 12, 0.5, 51 + variant)
	_quoins(img, x0, x1, g - 96, g)
	if shop:
		var dx: int = x1 - 36 if door_right else x0 + 36
		var sx: int = x0 + 16 if door_right else x0 + 72
		var sw: int = bw - 88
		_reveal_window(img, sx, g - 76, sw, 44, wood, false)
		_shop_wares(img, int(p["goods"]), sx, g - 32, sw, cloth)
		_rect_shaded(img, sx - 4, g - 32, sw + 8, 5, wood, 0.6, 0.02)
		_plank_door(img, dx, g, 34, 70, wood)
		_awning(img, sx - 8, g - 100, sw + 16, 22, cloth)
	else:
		_plank_door(img, x0 + bw / 2, g, 36, 72, wood)
		for wx in [x0 + 20, x1 - 20 - 36]:
			_reveal_window(img, wx, g - 78, 36, 40, wood, true)
			if bool(p["boxes"]):
				_flower_box(img, wx - 4, g - 34, 44)
	# jettied timber floors, each standing out over the street with its joist ends and the
	# shadow it throws on the wall below
	var fb: int = g - 96
	var jut: int = 0
	for f in floors:
		var below_l: int = x0 - jut
		var below_r: int = x1 + jut
		jut += jet
		var ft: int = fb - 84
		var fl: int = x0 - jut
		var fr: int = x1 + jut
		_timber_floor(img, fl, ft, fr - fl, fb - 6 - ft, 61 + f * 2 + variant, wall, wood, int(p["step"]), int(p["brace"]))
		_rect_shaded(img, fl - 2, fb - 7, fr - fl + 4, 7, wood, 0.42, 0.02)
		_rect(img, fl - 2, fb - 7, fr - fl + 4, 1, wood[4])
		for jx in range(fl + 4, fr - 4, 14):
			_rect(img, jx, fb - 1, 5, 4, wood[2])
			_rect(img, jx, fb - 1, 2, 4, wood[3])
		_gradient_dark(img, below_l, fb + 3, below_r - below_l, 10, 0.45)
		var n: int = 3 if fr - fl >= 300 else 2
		for i in n:
			var cx: int = fl + (fr - fl) * (2 * i + 1) / (2 * n)
			_reveal_window(img, cx - 17, ft + 20, 34, 40, wood, false)
			if bool(p["boxes"]) and f == 0:
				_flower_box(img, cx - 21, ft + 62, 42)
		_wall_light(img, fl, ft, fr - fl, fb - ft)
		fb = ft
	_wall_light(img, x0, g - 96, bw, 96)
	var top_l: int = x0 - jut
	var top_r: int = x1 + jut
	if int(p["form"]) == 0:
		_front_gable_roof(img, top_l, top_r, fb, depth, wall, wood, roof, roof_kind, variant, int(p["chimney"]))
	else:
		_side_gable_roof(img, top_l, top_r, fb, depth, wall, wood, roof, roof_kind, variant, int(p["chimney"]), bool(p["dormer"]))
	# hanging sign over the street for a shop
	if shop:
		var sgx: int = x0 - 34 if door_right else x1 + 4
		var sgy: int = g - 128
		_rect(img, sgx, sgy, 32, 3, IRON[1])
		_rect(img, sgx + 4, sgy + 3, 1, 7, IRON[1])
		_rect(img, sgx + 24, sgy + 3, 1, 7, IRON[1])
		_rect_shaded(img, sgx, sgy + 10, 28, 22, wood, 0.55, 0.04)
		_sign_emblem(img, int(p["goods"]), sgx + 14, sgy + 21, cloth)
	_house_props(img, int(p["props"]) >> 1, left + 12, left + wt - 12, x0 + bw / 2 if not shop else (x1 - 36 if door_right else x0 + 36), g)
	_outline(img)
	return img


# ============================================================ houses of the later eras

## A town house of the Renaissance (7) to the Contemporary age (11), assembled per lot from
## [param variant]: as deep as the Medieval house, lit from the upper left, casting its
## shadow east. Renaissance: plastered palazzo, rusticated ground floor, pedimented windows,
## a tiled hip roof. Industrial: brick terrace, sash windows, a shopfront or a fanlit door,
## a slate roof with chimney stacks. Imperial: stone town house, balconies, a mansard roof
## with dormers. Modern: rendered concrete, ribbon windows, a flat roof with a water tank.
## Contemporary: white render and cedar cladding, floor-to-ceiling glass, a flat roof with
## solar panels and air-conditioning units.
static func _era_house(id: String, variant: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s#%d" % [id, variant])
	var img := _canvas(232, 340)
	var w: int = img.get_width()
	var g: int = img.get_height() - GROUND_PAD * ART
	var wt: int = [360, 380, 400][rng.randi() % 3]
	var x0: int = (w - wt) / 2 - 4
	var x1: int = x0 + wt
	var cxh: int = (x0 + x1) / 2
	var era: int = int(ERA_HOUSES[id])
	var floors: int = 2
	var fh: int = 78
	match era:
		7, 8:
			floors = 2 + rng.randi() % 2
		9:
			floors = 3
		10:
			floors = 2
		_:
			floors = 2 + rng.randi() % 2
	var top: int = g - fh * floors - 8
	var depth: int = [150, 166, 180][rng.randi() % 3]
	_cast_shadow(img, x1 - 6, g, 36, depth + fh * floors / 2)
	_ground_shadow(img, cxh + 8, g + 2, wt / 2 + 14, 12)
	var n: int = 4 if wt >= 380 else 3
	var slots: Array[int] = []
	for i in n:
		slots.append(x0 + wt * (2 * i + 1) / (2 * n))
	match era:
		7:
			var wall: Array[Color] = [OCHRE, ROSE, PLASTER, LIME][rng.randi() % 4]
			_ashlar(img, x0, g - 86, wt, 86, STONE, 30, 14, 0.58, 71 + variant)
			_plaster(img, x0, top, wt, g - 86 - top, wall, variant)
			_quoins(img, x0, x1, top, g)
			var door_i: int = n / 2
			for f in range(floors):
				var fy: int = g - 86 - f * fh
				_rect_shaded(img, x0 - 4, fy - 6, wt + 8, 7, STONE, 0.72, 0.02)
				_rect(img, x0 - 4, fy - 6, wt + 8, 1, STONE[6])
				_gradient_dark(img, x0, fy + 1, wt, 5, 0.35)
				if f == floors - 1:
					continue
				for i in n:
					var wx: int = slots[i] - 15
					var wy: int = fy - fh + 18
					_reveal_window(img, wx, wy, 30, 46, WOOD, false)
					if (i + f) % 2 == 0:
						_tri(img, Vector2(wx - 8, wy - 6), Vector2(wx + 15, wy - 20), Vector2(wx + 38, wy - 6), func(x: int, y: int) -> Color:
							return _ramp(STONE, 0.8 - 0.25 * float(x - wx) / 46.0, x, y))
						_rect(img, wx - 8, wy - 6, 46, 2, STONE[1])
					else:
						_rect_shaded(img, wx - 6, wy - 10, 42, 6, STONE, 0.76, 0.02)
						_rect(img, wx - 6, wy - 4, 42, 1, STONE[1])
			for i in n:
				if i == door_i:
					_arch_door(img, slots[i], g, 42, 76)
				else:
					_arched_window(img, slots[i] - 14, g - 74, 28, 50, GLASS)
			_wall_light(img, x0, top, wt, g - top)
			# cornice with dentils
			_rect_shaded(img, x0 - 8, top - 4, wt + 16, 12, STONE, 0.74, 0.02)
			for dx in range(x0 - 6, x1 + 6, 6):
				_rect(img, dx, top + 6, 3, 3, STONE[2])
			_gradient_dark(img, x0, top + 8, wt, 8, 0.45)
			_side_gable_roof(img, x0 - 4, x1 + 4, top - 4, depth, wall, WOOD, TERRA, rng.randi() % 2, variant, 1 + rng.randi() % 2, false)
		8:
			_ashlar(img, x0, top, wt, g - top, BRICK, 14, 7, 0.55, 83 + variant)
			var shop: bool = rng.randf() < 0.5
			var paint: Array[Color] = [CLOTH_GREEN, CLOTH_RED, CLOTH_BLUE, WOOD_DARK][rng.randi() % 4]
			for f in range(1, floors):
				var fy2: int = g - f * fh
				_rect_shaded(img, x0, fy2 - 3, wt, 4, STONE, 0.7, 0.02)
				for i in n:
					var sx: int = slots[i] - 14
					var sy: int = fy2 - fh + 16
					_rect_shaded(img, sx - 4, sy - 8, 36, 7, STONE, 0.78, 0.02)
					_window(img, sx, sy, 28, 48, false, WOOD)
					_rect(img, sx, sy + 22, 28, 3, Color("#e8e2d2"))
			if shop:
				_rect_shaded(img, x0 + 8, g - 74, wt - 16, 74, paint, 0.5, 0.03)
				_rect_shaded(img, x0 + 4, g - 92, wt - 8, 18, paint, 0.42, 0.02)
				_rect(img, x0 + 4, g - 92, wt - 8, 2, paint[4])
				for k in range(6):
					_rect(img, cxh - 60 + k * 22, g - 86, 14, 6, GOLD[3])
				var gx0: int = x0 + 18
				var gw: int = wt - 90
				for yy in range(g - 66, g - 14):
					for xx in range(gx0, gx0 + gw):
						var tg: float = 0.3 + 0.3 * float(g - 14 - yy) / 52.0
						if posmod(xx - gx0 - (yy - g) / 2, 48) < 7:
							tg += 0.35
						if (xx - gx0) % 40 == 0:
							tg = 0.05
						_put(img, xx, yy, _ramp(GLASS, tg, xx, yy))
				_shop_wares(img, rng.randi() % 3, gx0 + 6, g - 18, gw - 12, CLOTH_CREAM)
				_plank_door(img, x1 - 40, g, 32, 66, paint)
				_awning(img, gx0 - 6, g - 76, gw + 12, 18, [CLOTH_RED, CLOTH_GREEN, CLOTH_BLUE][rng.randi() % 3])
			else:
				for i in n:
					if i == n / 2:
						_disc(img, float(slots[i]), float(g - 78), 20.0, 14.0, GLASS, 0.5, true)
						_rect_shaded(img, slots[i] - 22, g - 80, 44, 4, STONE, 0.78, 0.02)
						_plank_door(img, slots[i], g - 8, 34, 64, paint)
						_rect_shaded(img, slots[i] - 26, g - 8, 52, 4, STONE, 0.72, 0.02)
						_rect_shaded(img, slots[i] - 30, g - 4, 60, 4, STONE, 0.6, 0.02)
					else:
						_rect_shaded(img, slots[i] - 18, g - 74, 36, 7, STONE, 0.78, 0.02)
						_window(img, slots[i] - 14, g - 66, 28, 46, false, WOOD)
			# a drainpipe down one side
			_rect(img, x1 - 10, top, 4, g - top, IRON[1])
			_rect(img, x1 - 10, top, 1, g - top, IRON[3])
			_wall_light(img, x0, top, wt, g - top)
			_rect_shaded(img, x0 - 6, top - 6, wt + 12, 8, STONE, 0.7, 0.02)
			_gradient_dark(img, x0, top + 2, wt, 8, 0.4)
			_side_gable_roof(img, x0 - 4, x1 + 4, top - 6, depth, PLASTER, WOOD, SLATE, 2, variant, 0, rng.randf() < 0.5)
			_chimney_stack(img, x0 + 18, top - depth + 30, 26, 50, 21 + variant)
			_chimney_stack(img, x1 - 44, top - depth + 30, 26, 50, 22 + variant)
			for k in range(3):
				_rect_shaded(img, x0 + 21 + k * 7, top - depth - 28, 5, 8, TERRA, 0.6, 0.02)
				_rect_shaded(img, x1 - 41 + k * 7, top - depth - 28, 5, 8, TERRA, 0.6, 0.02)
		9:
			var stone2: Array[Color] = [LIME, PLASTER, OCHRE, MARBLE][rng.randi() % 4]
			_ashlar(img, x0, g - 90, wt, 90, stone2, 40, 15, 0.56, 91 + variant)
			_ashlar(img, x0, top, wt, g - 90 - top, stone2, 48, 18, 0.64, 92 + variant)
			for f in range(1, floors):
				var fy3: int = g - 90 - (f - 1) * fh
				_rect_shaded(img, x0 - 4, fy3 - 6, wt + 8, 7, stone2, 0.78, 0.02)
				_rect(img, x0 - 4, fy3 - 6, wt + 8, 1, stone2[5])
				for i in n:
					var wx3: int = slots[i] - 15
					var wy3: int = fy3 - fh + 10
					_reveal_window(img, wx3, wy3, 30, 56, WOOD_DARK, false)
					_rect_shaded(img, wx3 - 7, wy3 - 12, 44, 7, stone2, 0.82, 0.02)
					_rect(img, wx3 - 7, wy3 - 5, 44, 1, stone2[1])
					_rect_shaded(img, wx3 - 6, wy3 - 6, 4, 6, stone2, 0.7, 0.02)
					_rect_shaded(img, wx3 + 32, wy3 - 6, 4, 6, stone2, 0.6, 0.02)
					if f == 1:
						_balcony(img, wx3 - 8, wy3 + 66, 46)
			for i in n:
				if i == n / 2:
					_rect_shaded(img, slots[i] - 30, g - 84, 8, 84, stone2, 0.8, 0.02)
					_rect_shaded(img, slots[i] + 22, g - 84, 8, 84, stone2, 0.6, 0.02)
					_disc(img, float(slots[i]), float(g - 66), 21.0, 14.0, GLASS, 0.5, true)
					_plank_door(img, slots[i] - 11, g, 22, 64, WOOD_DARK)
					_plank_door(img, slots[i] + 11, g, 22, 64, WOOD_DARK)
					_rect_shaded(img, slots[i] - 34, g - 4, 68, 4, stone2, 0.7, 0.02)
				else:
					_reveal_window(img, slots[i] - 15, g - 76, 30, 52, WOOD_DARK, false)
			_wall_light(img, x0, top, wt, g - top)
			_rect_shaded(img, x0 - 10, top - 8, wt + 20, 14, stone2, 0.8, 0.02)
			for dx in range(x0 - 8, x1 + 8, 14):
				_rect_shaded(img, dx, top + 6, 5, 6, stone2, 0.7, 0.02)
			_gradient_dark(img, x0, top + 12, wt, 8, 0.45)
			_mansard(img, x0 - 6, x1 + 6, top - 8, depth, n, slots, variant)
			_wall_lamp(img, x0 + 10, g - 110)
		10:
			var wall4: Array[Color] = [LIME, PLASTER, ROSE, OCHRE][rng.randi() % 4]
			_plaster(img, x0, top, wt, g - top, wall4, variant)
			var garage: bool = rng.randf() < 0.5
			for f in range(floors):
				var fy4: int = g - f * fh
				# a concrete floor slab standing out, its shadow on the wall below
				_rect_shaded(img, x0 - 6, fy4 - fh - 2, wt + 12, 8, GRANITE, 0.72, 0.02)
				_rect(img, x0 - 6, fy4 - fh - 2, wt + 12, 1, GRANITE[5])
				_gradient_dark(img, x0, fy4 - fh + 6, wt, 8, 0.4)
				if f == 0:
					if garage:
						_roll_door(img, x0 + 14, g, 120, 64)
						_glass_band(img, x0 + 150, g - 62, wt - 220, 36, IRON, 30)
						_plank_door(img, x1 - 40, g, 30, 64, [WOOD, WOOD_DARK][rng.randi() % 2])
					else:
						_glass_band(img, x0 + 16, g - 62, wt / 2 - 30, 36, IRON, 30)
						_plank_door(img, cxh + 30, g, 30, 64, [WOOD, WOOD_DARK][rng.randi() % 2])
						_glass_band(img, cxh + 60, g - 62, x1 - cxh - 76, 36, IRON, 30)
					# canopy over the door
					_rect_shaded(img, cxh + 6, g - 76, 80 if not garage else 70, 6, GRANITE, 0.7, 0.02)
				else:
					_glass_band(img, x0 + 20, fy4 - fh + 20, wt - 40, 38, IRON, 32)
					if rng.randf() < 0.5:
						_rect_shaded(img, x0 + 30, fy4 - 10, 100, 6, GRANITE, 0.7, 0.02)
						for bx in range(x0 + 32, x0 + 128, 5):
							_rect(img, bx, fy4 - 26, 1, 16, IRON[2])
						_rect(img, x0 + 30, fy4 - 28, 100, 2, IRON[3])
			_wall_light(img, x0, top, wt, g - top)
			_flat_roof(img, x0 - 6, x1 + 6, top + 2, depth, GRANITE, ROOF_FLAT, variant)
			_water_tank(img, x1 - 70, top - depth / 2, variant)
			# the stair head-house with its door, and a TV aerial on it
			var sx0: int = x0 + 30 + rng.randi() % 60
			var sy0: int = top - depth + 78
			for yy in range(sy0 - 44, sy0 + 4):
				for k in 10:
					_shade_px(img, sx0 + 70 + k, yy + k / 2, 0.34)
			_plaster(img, sx0, sy0 - 46, 70, 50, wall4, variant + 7)
			_rect_shaded(img, sx0 - 3, sy0 - 50, 76, 6, GRANITE, 0.72, 0.02)
			_plank_door(img, sx0 + 46, sy0 + 4, 18, 36, WOOD)
			_rect(img, sx0 + 14, sy0 - 96, 2, 48, IRON[2])
			for k in 4:
				_rect(img, sx0 + 4 + k * 2, sy0 - 92 + k * 8, 22 - k * 4, 2, IRON[3])
		_:
			var right_w: int = wt * 2 / 5
			_plaster(img, x0, top, wt - right_w, g - top, LIME, variant)
			_cladding(img, x1 - right_w, top, right_w, g - top, variant)
			var frame_m: Array[Color] = [GRANITE, IRON][rng.randi() % 2]
			for f in range(floors):
				var fy5: int = g - f * fh
				if f == 0:
					_glass_band(img, x0 + 16, g - 70, wt - right_w - 32, 70, frame_m, 44)
					_glass_band(img, x1 - right_w + 24, g - 66, 34, 66, frame_m, 34)
				else:
					_glass_band(img, x0 + 16, fy5 - fh + 10, wt - right_w - 32, fh - 14, frame_m, 44)
					# a glass balustrade on the slab
					for yy in range(fy5 - 22, fy5):
						for xx in range(x0 + 12, x1 - right_w - 12):
							if _in(img, xx, yy):
								img.set_pixel(xx, yy, img.get_pixel(xx, yy).lerp(Color("#cfe6ef"), 0.28))
					_rect(img, x0 + 12, fy5 - 23, wt - right_w - 24, 2, IRON[4])
					_glass_band(img, x1 - right_w + 30, fy5 - fh + 16, right_w - 60, 40, frame_m, 40)
				_rect_shaded(img, x0 - 4, fy5 - 4, wt + 8, 6, LIME, 0.82, 0.02)
				_gradient_dark(img, x0, fy5 + 2, wt, 6, 0.3)
			_wall_light(img, x0, top, wt, g - top)
			_flat_roof(img, x0 - 4, x1 + 4, top + 2, depth, LIME, ROOF_FLAT, variant)
			_solar_panels(img, x0 + 14, top - depth + 18, wt - 120, depth - 50)
			_ac_unit(img, x1 - 70, top - 40)
			_ac_unit(img, x1 - 70, top - 74)
			for k in range(3):
				_olive_pot(img, x0 + 8 + k * 16, g - 4)
	_house_props(img, rng.randi() % 8, x0 + 12, x1 - 12, cxh, g)
	_outline(img)
	return img


## A mansard roof from [param xl] to [param xr] standing on the cornice at [param eave]: a steep
## slate slope that curves in as it rises, with a dormer over each window slot, then the
## nearly flat zinc top running back to [param depth], seamed and lit from the upper left.
static func _mansard(img: Image, xl: int, xr: int, eave: int, depth: int, n: int, slots: Array[int], seed: int) -> void:
	var mh: int = 76
	for y in range(eave - mh, eave):
		var k: float = float(eave - y) / float(mh)
		var inset: int = int(pow(k, 1.6) * 18.0)
		for x in range(xl + inset, xr - inset):
			_put(img, x, y, _roof_course(x, y, float(eave - y), float(x), 0.4 + 0.18 * k - 0.08 * float(x - xl) / float(xr - xl), SLATE, 2))
	var tl: int = xl + 18
	var tr: int = xr - 18
	for y in range(eave - depth, eave - mh):
		for x in range(tl, tr):
			var seam: bool = (x - tl) % 16 == 0
			var t: float = 0.62 - 0.1 * float(x - tl) / float(tr - tl) + 0.03 * _nz(float(x) * 0.5, float(y) * 0.5)
			if seam:
				t = 0.36
			elif (x - tl) % 16 == 1:
				t += 0.1
			_put(img, x, y, _ramp(ROOF_FLAT, t, x, y))
	_rect(img, tl, eave - mh - 2, tr - tl, 3, ROOF_FLAT[5])
	_rect(img, xl, eave - 2, xr - xl, 3, SLATE[0])
	for i in n:
		_mansard_dormer(img, slots[i], eave - 18)
	_chimney_stack(img, tl + 20, eave - depth + 34, 24, 46, 31 + seed)
	_chimney_stack(img, tr - 44, eave - depth + 34, 24, 46, 32 + seed)


## A dormer on a mansard slope: a stone surround with a segmental head, a window in it, and
## the shadow it throws east on the slates.
static func _mansard_dormer(img: Image, cx: int, base_y: int) -> void:
	for yy in range(base_y - 50, base_y):
		for k in 9:
			_shade_px(img, cx + 20 + k, yy, 0.4 - 0.04 * float(k))
	_rect_shaded(img, cx - 19, base_y - 44, 38, 46, LIME, 0.74, 0.02)
	_disc(img, float(cx), float(base_y - 44), 19.0, 9.0, LIME, 0.8, true)
	_reveal_window(img, cx - 11, base_y - 38, 22, 32, WOOD_DARK, false)
	_rect(img, cx - 20, base_y + 1, 40, 2, SLATE[0])


## A flat roof seen from above: a parapet along the front (lit top edge), side parapets running
## [param depth] back (the west one in sun, the east one in shade), the gravel or membrane
## [param roof] between them, and the parapets' shadows falling east and south on it.
static func _flat_roof(img: Image, xl: int, xr: int, eave: int, depth: int, wall: Array[Color], roof: Array[Color], seed: int) -> void:
	var back: int = eave - depth
	for y in range(back, eave):
		for x in range(xl, xr):
			var t: float = 0.6 + 0.06 * _nz(float(x) * 1.3 + seed, float(y) * 1.3) + 0.04 * (_hash(x * 131 + y * 17) - 0.5) - 0.06 * float(x - xl) / float(xr - xl)
			_put(img, x, y, _ramp(roof, t, x, y))
	# shadows of the west and back parapets on the roof
	for y in range(back, eave):
		for k in 8:
			_shade_px(img, xl + 8 + k, y, 0.36 - 0.04 * float(k))
	for x in range(xl, xr):
		for k in 8:
			_shade_px(img, x, back + 8 + k, 0.3 - 0.035 * float(k))
	_rect_shaded(img, xl, back, 8, depth, wall, 0.82, 0.02)
	_rect_shaded(img, xr - 8, back, 8, depth, wall, 0.5, 0.02)
	_rect_shaded(img, xl, back, xr - xl, 8, wall, 0.7, 0.02)
	_rect_shaded(img, xl, eave - 10, xr - xl, 12, wall, 0.74, 0.02)
	_rect(img, xl, eave - 10, xr - xl, 2, wall[5])
	_rect(img, xl, back, 2, depth, wall[5])


## A ribbon of glass [param w] x [param h]: sky-lit panes with diagonal reflections, mullions
## every [param step] texels in [param frame], a frame top and bottom and the head's shadow.
static func _glass_band(img: Image, x: int, y: int, w: int, h: int, frame: Array[Color], step: int) -> void:
	for yy in h:
		for xx in w:
			var t: float = 0.3 + 0.38 * (1.0 - float(yy) / float(h)) - 0.1 * float(xx) / float(w)
			if posmod(xx - yy / 2, 56) < 8 or posmod(xx - yy / 2, 56) == 11:
				t += 0.3
			_put(img, x + xx, y + yy, _ramp(GLASS, t, x + xx, y + yy))
	for mx in range(0, w, step):
		_rect(img, x + mx, y, 3, h, frame[2])
		_rect(img, x + mx, y, 1, h, frame[4])
	_rect(img, x + w - 3, y, 3, h, frame[2])
	_rect(img, x - 2, y - 3, w + 4, 3, frame[3])
	_rect(img, x - 2, y + h, w + 4, 3, frame[1])
	_gradient_dark(img, x, y, w, 6, 0.4)


## A rolled steel garage door [param w] x [param h] on ground line [param g]: horizontal ribs,
## lit at the top of each, darker toward the east.
static func _roll_door(img: Image, x: int, g: int, w: int, h: int) -> void:
	_rect_shaded(img, x - 4, g - h - 6, w + 8, 6, GRANITE, 0.66, 0.02)
	for yy in h:
		for xx in w:
			var rib: int = yy % 6
			var t: float = 0.62 - 0.12 * float(xx) / float(w) + (0.12 if rib == 0 else (-0.2 if rib == 5 else 0.0))
			_put(img, x + xx, g - h + yy, _ramp(IRON, t, x + xx, g - h + yy))
	_gradient_dark(img, x, g - h, w, 10, 0.45)


## Vertical cedar boards [param w] x [param h], each a slightly different warm tone, lit from the west.
static func _cladding(img: Image, x0: int, y0: int, w: int, h: int, seed: int) -> void:
	for x in w:
		var board: int = x / 9
		var bt: float = 0.56 + 0.14 * (_hash(board * 41 + seed) - 0.5)
		for y in h:
			var t: float = bt + 0.04 * _nz(float(x0 + x) * 0.3, float(y0 + y) * 2.5) - 0.1 * float(x) / float(w)
			if x % 9 == 8:
				t -= 0.3
			elif x % 9 == 0:
				t += 0.08
			_put(img, x0 + x, y0 + y, _ramp(CEDAR, t, x0 + x, y0 + y))


## Rows of solar panels on a flat roof: dark blue cells in a silver frame, each tilted to the
## sun so its top edge catches the light and its foot throws a shadow.
static func _solar_panels(img: Image, x0: int, y0: int, w: int, h: int) -> void:
	var rows: int = maxi(1, h / 40)
	for r in rows:
		var py: int = y0 + r * 40
		for px in range(x0, x0 + w - 40, 46):
			for yy in 28:
				for xx in 40:
					var t: float = 0.45 + 0.2 * (1.0 - float(yy) / 28.0)
					if xx % 10 == 0 or yy % 9 == 0:
						t = 0.2
					if posmod(xx - yy, 30) < 3:
						t += 0.3
					_put(img, px + xx, py + yy, _ramp(SOLAR, t, px + xx, py + yy))
			_rect(img, px, py, 40, 2, IRON[5])
			_rect(img, px, py + 28, 40, 2, IRON[1])
			for k in 6:
				_shade_px(img, px + 40 + k, py + 4 + k, 0.35)
				for xx in 40:
					_shade_px(img, px + xx + 3, py + 30 + k, 0.3 - 0.04 * float(k))


## An air-conditioning unit standing on a roof: a pale box, a round fan grille and its shadow.
static func _ac_unit(img: Image, x: int, y: int) -> void:
	for yy in range(y + 4, y + 28):
		for k in 6:
			_shade_px(img, x + 44 + k, yy, 0.35)
	_rect_shaded(img, x, y, 44, 26, LIME, 0.72, 0.02)
	_rect(img, x, y, 44, 2, LIME[5])
	_disc(img, float(x + 28), float(y + 13), 9.0, 9.0, IRON, 0.35)
	for k in range(-7, 8, 3):
		_rect(img, x + 21, y + 13 + k, 14, 1, IRON[1])
	_rect(img, x, y + 26, 44, 2, GRANITE[1])


## A round water tank on legs on a flat roof, lit on the west, with its shadow.
static func _water_tank(img: Image, x: int, y: int, seed: int) -> void:
	for k in 10:
		for yy in range(y + 6, y + 48):
			_shade_px(img, x + 42 + k, yy + k / 2, 0.32)
	for lx in [x + 6, x + 30]:
		_rect(img, lx, y + 30, 4, 18, IRON[1])
	for yy in range(y, y + 32):
		for xx in range(x, x + 40):
			var u: float = float(xx - x) / 40.0
			var t: float = 0.75 - 0.5 * u + 0.15 * sin(u * PI) - (0.15 if (yy - y) % 10 == 0 else 0.0)
			_put(img, xx, yy, _ramp([CLOTH_BLUE, LIME, ROSE][posmod(seed, 3)], t, xx, yy))
	_disc(img, float(x + 20), float(y), 20.0, 6.0, LIME, 0.7)


## Light on a wall of [param w] x [param h] at ([param x0], [param y0]): darker toward the
## east (the sun is in the west) and at the foot where it meets the ground.
static func _wall_light(img: Image, x0: int, y0: int, w: int, h: int) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			if not _in(img, x, y):
				continue
			var c: Color = img.get_pixel(x, y)
			if c.a < 0.9:
				continue
			var k: float = 0.16 * float(x - x0) / float(maxi(w, 1))
			if y > y0 + h - 8:
				k += 0.05 * float(y - (y0 + h - 8))
			if k > 0.0:
				img.set_pixel(x, y, c.darkened(k))


## Corner stones up both ends of a stone wall, the west ones in sun.
static func _quoins(img: Image, x0: int, x1: int, y0: int, y1: int) -> void:
	for qy in range(y0, y1, 12):
		var long: bool = ((qy - y0) / 12) % 2 == 0
		var qw: int = 18 if long else 12
		_rect_shaded(img, x0, qy, qw, 11, STONE, 0.7, 0.03)
		_rect(img, x0, qy, qw, 1, STONE[6])
		_rect_shaded(img, x1 - qw, qy, qw, 11, STONE, 0.46, 0.03)


## A window of [param w] x [param h] set deep in the wall: a stone or wooden reveal whose
## top and west inner faces are in shadow, leaded panes catching the sky, a lit sill, and
## shutters when [param shutters].
static func _reveal_window(img: Image, x: int, y: int, w: int, h: int, wood: Array[Color], shutters: bool) -> void:
	_rect_shaded(img, x - 3, y - 3, w + 6, h + 6, wood, 0.32, 0.02)
	for yy in h:
		for xx in w:
			var diamond: bool = posmod(xx + yy, 7) == 0 or posmod(xx - yy, 7) == 0
			var t: float = 0.42 + 0.3 * (1.0 - float(yy) / float(h)) - 0.18 * float(xx) / float(w)
			if absf(float(xx - yy) * 0.7 - float(w) * 0.15) < 2.5:
				t += 0.3
			if diamond:
				t = 0.08
			_put(img, x + xx, y + yy, _ramp(GLASS, t, x + xx, y + yy))
	# the reveal's shadow on the top and west inner faces
	_gradient_dark(img, x, y, w, 5, 0.5)
	for yy in h:
		for k in 4:
			var c: Color = img.get_pixel(x + k, y + yy) if _in(img, x + k, y + yy) else Color(0, 0, 0, 0)
			if c.a > 0.5:
				img.set_pixel(x + k, y + yy, c.darkened(0.4 - 0.1 * float(k)))
	_rect(img, x + w / 2 - 1, y, 3, h, wood[1])
	_rect(img, x + w / 2 - 1, y, 1, h, wood[3])
	# a lit stone sill with its shadow under it
	_rect_shaded(img, x - 5, y + h, w + 10, 4, STONE, 0.78, 0.02)
	_rect(img, x - 5, y + h, w + 10, 1, STONE[6])
	_gradient_dark(img, x - 3, y + h + 4, w + 6, 4, 0.35)
	if shutters:
		for sd in [-1, 1]:
			var sx: int = x - w / 2 - 4 if sd < 0 else x + w + 4
			for yy in h:
				for xx in w / 2:
					var t2: float = (0.66 if sd < 0 else 0.42) - 0.14 * float(xx) / float(w / 2) - (0.28 if yy % 7 == 6 else 0.0)
					_put(img, sx + xx, y + yy, _ramp(wood, t2, sx + xx, y + yy))


## A plank door of [param w] x [param h] on ground line [param g], centred on [param cx],
## under a stone lintel, set back in a shadowed reveal, with iron straps and a ring.
static func _plank_door(img: Image, cx: int, g: int, w: int, h: int, wood: Array[Color]) -> void:
	var x: int = cx - w / 2
	_rect_shaded(img, x - 6, g - h - 8, w + 12, 8, STONE, 0.72, 0.03)
	_rect(img, x - 6, g - h - 8, w + 12, 1, STONE[6])
	_rect_shaded(img, x - 6, g - h, 6, h, STONE, 0.7, 0.02)
	_rect_shaded(img, x + w, g - h, 6, h, STONE, 0.44, 0.02)
	_planks(img, x, g - h, w, h, true, cx)
	_gradient_dark(img, x, g - h, w, 8, 0.55)
	for yy in [g - h + 14, g - 18]:
		_rect(img, x + 2, yy, w - 4, 3, IRON[1])
		_rect(img, x + 2, yy, w - 4, 1, IRON[3])
	_disc(img, float(x + w - 8), float(g - h / 2), 2.5, 2.5, IRON, 0.6)
	_rect_shaded(img, x - 4, g - 3, w + 8, 4, STONE, 0.62, 0.03)


## The house's shadow on the ground: a band [param sw] wide east of [param x] running back
## [param d] texels from ground line [param g], its front corner cut by the sun's angle.
static func _cast_shadow(img: Image, x: int, g: int, sw: int, d: int) -> void:
	for y in range(g - d, g + 2):
		# full width near the ground, thinning toward the back as the sun's angle cuts it
		var keep: int = sw - int(float(g + 2 - y) * float(sw) / float(d + 2) * 0.6)
		for xx in range(maxi(keep, 4)):
			if _dith(x + xx, y) < 0.55:
				_put(img, x + xx, y, SHADOW)


## A roof texel: [param kind] 0/1 tile, 2 slate, 3 thatch, in ramp [param mat]. [param cu] is
## the distance up the slope from the eave in texels, [param al] the distance along the
## courses, [param base] the slope's tone (lit or shaded).
static func _roof_course(x: int, y: int, cu: float, al: float, base: float, mat: Array[Color], kind: int) -> Color:
	var t: float = base
	if kind == 3:
		# thatch: thick courses with ragged, shadowed lower edges and combed strands
		var ch: float = 13.0
		var c_i: int = int(floor(cu / ch))
		var fy: float = fposmod(cu, ch) + 3.0 * _nz(al * 0.7, float(c_i) * 5.0)
		t += 0.1 * _nz(al * 1.6, cu * 0.25) + 0.06 * sin(al * 1.9 + float(c_i))
		if fy < 2.5:
			t -= 0.3
		elif fy < 5.0:
			t -= 0.12
		elif fy > ch - 2.0:
			t += 0.08
		return _ramp(mat, t, x, y)
	var row_h: float = 7.0 if kind != 2 else 6.0
	var tile_w: float = 9.0 if kind != 2 else 8.0
	var r_i: int = int(floor(cu / row_h))
	var ry: float = fposmod(cu, row_h)
	var ao: float = al + float(r_i % 2) * tile_w * 0.5
	var tx: float = fposmod(ao, tile_w) / tile_w
	var cell: int = int(floor(ao / tile_w)) * 31 + r_i * 7
	if kind == 2:
		t += 0.12 * (_hash(cell) - 0.5)
		if ry < 1.0 or tx < 0.1:
			t -= 0.28
	else:
		# round tiles: lit on their west flank, a dark lap line where each row ends
		t += 0.2 * (1.0 - absf(tx - 0.35) * 1.8) - 0.1 + 0.1 * (_hash(cell) - 0.5)
		if ry < 1.6:
			t -= 0.3
		elif ry > row_h - 1.2:
			t += 0.08
	return _ramp(mat, t + 0.04 * _nz(x * 0.8, y * 0.8), x, y)


## A front-gable roof over a top floor from [param xl] to [param xr] ending at [param eave]:
## the gable wall in timber and plaster facing the street, its bargeboards, and the two
## slopes running [param depth] texels back, the west one in sun and the east one in shade,
## the ridge cap between them, and a chimney ([param chim] 0 none, 1 west, 2 east).
static func _front_gable_roof(img: Image, xl: int, xr: int, eave: int, depth: int, wall: Array[Color], wood: Array[Color], mat: Array[Color], kind: int, variant: int, chim: int) -> void:
	var cx: int = (xl + xr) / 2
	var gh: int = int(float(xr - xl) * 0.36)
	var ov: int = 12
	var a := Vector2(cx, eave - gh)
	var l := Vector2(xl - ov, eave + 8)
	var r := Vector2(xr + ov, eave + 8)
	var up := Vector2(0, -depth)
	# the gable wall: plaster with a collar beam, a king post and a small window
	_tri(img, Vector2(xl, eave), a + Vector2(0, 6), Vector2(xr, eave), func(x: int, y: int) -> Color:
		var t: float = 0.58 + 0.06 * _nz(x * 0.4, y * 0.4) - 0.14 * float(x - xl) / float(xr - xl)
		return _ramp(wall, t, x, y))
	_rect_shaded(img, xl + 10, eave - gh / 2, xr - xl - 20, 5, wood, 0.5, 0.02)
	_rect_shaded(img, cx - 2, eave - gh + 10, 5, gh - 10, wood, 0.5, 0.02)
	_reveal_window(img, cx - 30, eave - gh / 2 + 10, 22, 26, wood, false)
	_reveal_window(img, cx + 8, eave - gh / 2 + 10, 22, 26, wood, false)
	# the two slopes, drawn back from the gable's edges
	var span: float = a.x - l.x
	_quad(img, l, a, a + up, l + up, func(x: int, y: int, _u: float, _v: float) -> Color:
		var u: float = clampf((float(x) - l.x) / span, 0.0, 1.0)
		var yf: float = lerpf(l.y, a.y, u)
		return _roof_course(x, y, float(x) - l.x, yf - float(y), 0.66 - 0.06 * u, mat, kind))
	_quad(img, a, r, r + up, a + up, func(x: int, y: int, _u: float, _v: float) -> Color:
		var u: float = clampf((r.x - float(x)) / span, 0.0, 1.0)
		var yf: float = lerpf(r.y, a.y, u)
		return _roof_course(x, y, r.x - float(x), yf - float(y), 0.34 + 0.04 * u, mat, kind))
	# the eave edges down both sides, the ridge cap and the back edge
	_rect(img, int(l.x), int(l.y + up.y), 3, depth, mat[0])
	_rect(img, int(r.x) - 2, int(r.y + up.y), 3, depth, mat[0])
	for y in range(int(a.y + up.y), int(a.y)):
		for k in 7:
			_put(img, cx - 3 + k, y, _ramp(mat, 0.7 - 0.08 * float(k) - (0.2 if (y - int(a.y)) % 9 == 0 else 0.0), cx - 3 + k, y))
	# bargeboards along the front, lit on the west, with their shadow on the gable wall
	for i in int(span) + 1:
		var px: float = l.x + float(i)
		var py: float = lerpf(l.y, a.y, float(i) / span)
		for k in 6:
			_put(img, int(px), int(py) + k - 2, _ramp(wood, 0.72 - 0.08 * float(k), int(px), int(py) + k))
		for k in 8:
			_shade_px(img, int(px), int(py) + 4 + k, 0.4 - 0.05 * float(k))
		var qx: float = r.x - float(i)
		for k in 6:
			_put(img, int(qx), int(py) + k - 2, _ramp(wood, 0.48 - 0.08 * float(k), int(qx), int(py) + k))
		for k in 8:
			_shade_px(img, int(qx), int(py) + 4 + k, 0.4 - 0.05 * float(k))
	_disc(img, float(cx), a.y - 2.0, 5.0, 5.0, wood, 0.6)
	if chim != 0:
		var chx: int = int(lerpf(l.x, a.x, 0.62)) if chim == 1 else int(lerpf(r.x, a.x, 0.62)) - 20
		_chimney_stack(img, chx, int(lerpf(eave, a.y, 0.62)) - depth / 2, 20, 44, 13 + variant)


## A side-gable roof over a top floor from [param xl] to [param xr] ending at [param eave]:
## its front slope climbs [param depth] texels back to the ridge, lighter as it turns to the
## sky; the gable ends show their bargeboards; dormers and a chimney stand on it.
static func _side_gable_roof(img: Image, xl: int, xr: int, eave: int, depth: int, wall: Array[Color], wood: Array[Color], mat: Array[Color], kind: int, variant: int, chim: int, dormers: bool) -> void:
	var ov: int = 12
	var ridge: int = eave - depth
	var e: int = eave + 8
	for y in range(ridge, e):
		for x in range(xl - ov, xr + ov):
			var cu: float = float(e - y)
			var t: float = 0.5 + 0.16 * cu / float(depth) - 0.1 * float(x - xl) / float(xr - xl)
			_put(img, x, y, _roof_course(x, y, cu, float(x), t, mat, kind))
	# a sliver of the back slope over the ridge, and the ridge cap
	_rect_shaded(img, xl - ov + 4, ridge - 8, xr - xl + 2 * ov - 8, 8, mat, 0.3, 0.04)
	for x in range(xl - ov + 2, xr + ov - 2):
		for k in 6:
			_put(img, x, ridge - 3 + k, _ramp(mat, 0.74 - 0.09 * float(k) - (0.18 if x % 11 == 0 else 0.0), x, ridge - 3 + k))
	# gable-end bargeboards: the west one in sun, the east one in shade
	for y in range(ridge - 6, e + 2):
		for k in 5:
			_put(img, xl - ov + k, y, _ramp(wood, 0.74 - 0.08 * float(k), xl - ov + k, y))
			_put(img, xr + ov - 5 + k, y, _ramp(wood, 0.46 - 0.07 * float(k), xr + ov - 5 + k, y))
	# the drip edge and its shadow on the wall
	_rect(img, xl - ov, e - 2, xr - xl + 2 * ov, 3, mat[0])
	_gradient_dark(img, xl, e + 1, xr - xl, 12, 0.5)
	if dormers:
		var n: int = 2 if xr - xl > 330 else 1
		for i in n:
			var dcx: int = xl + (xr - xl) * (2 * i + 1) / (2 * n)
			_roof_dormer(img, dcx, e - depth / 3, 44, 40, wall, wood, mat, kind)
	if chim != 0:
		var chx: int = xl + 30 if chim == 1 else xr - 50
		_chimney_stack(img, chx, ridge + 10, 20, 46, 17 + variant)


## A dormer standing on a roof slope at ([param cx], foot [param y]): a plastered cheek, a
## window in its reveal, a little gable roof of the same covering, and its shadow east on
## the slope.
static func _roof_dormer(img: Image, cx: int, y: int, w: int, h: int, wall: Array[Color], wood: Array[Color], mat: Array[Color], kind: int) -> void:
	for yy in range(y - h + 14, y + 2):
		for k in 10:
			_shade_px(img, cx + w / 2 + k, yy, 0.42 - 0.04 * float(k))
	_rect_shaded(img, cx - w / 2, y - h + 14, w, h - 14, wall, 0.6, 0.03)
	_reveal_window(img, cx - w / 2 + 9, y - h + 20, w - 18, h - 26, wood, false)
	var apex := Vector2(cx, y - h - 6)
	_tri(img, Vector2(cx - w / 2 - 6, y - h + 16), apex, Vector2(cx + 1, y - h + 16), func(x: int, yy: int) -> Color:
		return _roof_course(x, yy, float(cx - x), float(yy), 0.66, mat, kind))
	_tri(img, Vector2(cx, y - h + 16), apex, Vector2(cx + w / 2 + 6, y - h + 16), func(x: int, yy: int) -> Color:
		return _roof_course(x, yy, float(x - cx), float(yy), 0.36, mat, kind))
	_rect(img, cx - w / 2 - 6, y - h + 15, w + 12, 2, mat[0])


## A brick chimney stack [param w] x [param h] standing up from ([param x], [param y]): lit
## west face, shaded east side, a capped top, and its shadow on the roof.
static func _chimney_stack(img: Image, x: int, y: int, w: int, h: int, seed: int) -> void:
	for yy in range(y - h + 8, y + 8):
		for k in 9:
			_shade_px(img, x + w + k, yy + k / 2, 0.38)
	_ashlar(img, x, y - h, w, h, STONE, 9, 6, 0.62, seed)
	_rect_shaded(img, x + w - 5, y - h, 5, h, STONE, 0.3, 0.02)
	_rect_shaded(img, x - 3, y - h - 5, w + 6, 6, STONE, 0.5, 0.02)
	_rect(img, x - 3, y - h - 5, w + 6, 1, STONE[6])
	_rect(img, x + 3, y - h - 3, w - 6, 2, INK)


## A lean-to of planks [param w] wide and [param h] tall on ground line [param g] from
## [param x0], its shed roof running [param depth] texels back up to the house; [param west]
## puts it on the house's west side. A woodpile or barrel stands by its door.
static func _lean_to(img: Image, x0: int, g: int, w: int, h: int, depth: int, west: bool, wood: Array[Color], mat: Array[Color], kind: int, variant: int) -> void:
	_planks(img, x0, g - h, w, h, true, x0 + variant)
	_gradient_dark(img, x0, g - h, w, 10, 0.5)
	_wall_light(img, x0, g - h, w, h)
	_rect(img, x0 + w / 2 - 14, g - 54, 28, 54, wood[0])
	_planks(img, x0 + w / 2 - 12, g - 52, 24, 52, true, variant + 3)
	_rect(img, x0 + w / 2 - 12, g - 40, 24, 2, IRON[1])
	var rd: int = depth / 2 + 20
	for y in range(g - h - rd, g - h + 6):
		for x in range(x0 - (4 if west else 0), x0 + w + (0 if west else 4)):
			var cu: float = float(g - h + 6 - y)
			_put(img, x, y, _roof_course(x, y, cu, float(x), 0.5 + 0.12 * cu / float(rd), mat, kind))
	_rect(img, x0 - (4 if west else 0), g - h + 4, w + 4, 2, mat[0])
	_gradient_dark(img, x0, g - h + 6, w, 8, 0.45)


## Darkens the texel at ([param x], [param y]) by [param a] (0..1) if anything is there,
## else lays a dithered shadow.
static func _shade_px(img: Image, x: int, y: int, a: float) -> void:
	if not _in(img, x, y) or a <= 0.0:
		return
	var c: Color = img.get_pixel(x, y)
	if c.a < 0.5:
		if _dith(x, y) < a * 1.6:
			img.set_pixel(x, y, SHADOW)
		return
	img.set_pixel(x, y, c.darkened(a))


## The plaza: setts in rings round a rosette, a kerb of long dressed stones, worn paths.
static func _plaza(variant: int) -> Image:
	var img := _canvas(260, 196)
	var w: float = float(img.get_width())
	var h: float = float(img.get_height())
	var cxp: float = w * 0.5
	var cyp: float = h * 0.5
	var rx: float = w * 0.5 - 2.0
	var ry: float = h * 0.5 - 2.0
	var warm: float = [0.0, 0.05, -0.04, 0.02][variant % 4]
	for y in img.get_height():
		for x in img.get_width():
			var dx: float = (float(x) - cxp) / rx
			var dy: float = (float(y) - cyp) / ry
			var r: float = sqrt(dx * dx + dy * dy)
			var ragged: float = 0.012 * _nz(x * 1.3 + variant * 50.0, y * 1.3)
			if r > 1.0 + ragged:
				continue
			var c: Color
			if r > 0.93:
				# kerb: long stones round the edge
				var ang: float = atan2(dy, dx)
				var seg: float = fposmod(ang * 18.0, 1.0)
				var t: float = 0.58 + warm - 0.25 * (dy) * 0.5 - (0.3 if seg < 0.06 else 0.0) - (0.18 if r > 0.985 else 0.0)
				c = _ramp(STONE, t + 0.06 * _nz(x * 3.0, y * 3.0), x, y)
			elif r < 0.12:
				# rosette of wedge stones
				var ang2: float = atan2(dy, dx)
				var wedge: float = fposmod(ang2 * 8.0 / TAU, 1.0)
				var t2: float = 0.6 + warm - (0.32 if wedge < 0.12 or absf(r - 0.06) < 0.008 else 0.0) - dx * 0.08 - dy * 0.08
				c = _ramp(MARBLE if int(ang2 * 8.0 / TAU + 8.0) % 2 == 0 else STONE, t2, x, y)
			else:
				# setts laid in straight courses, each a little different, lit on its top
				# and left edges; a ring of pale stone halfway out
				var row_h: int = 7
				var row: int = y / row_h
				var sy_: int = y % row_h
				var sw: int = 11 + int(_hash(row * 53 + variant) * 4.0)
				var xo: int = x + int(_hash(row * 17 + variant) * float(sw))
				var col: int = xo / sw
				var sx_: int = xo % sw
				var cell: int = col * 131 + row * 977 + variant
				var ring_band: bool = absf(r - 0.56) < 0.035
				var mat: Array[Color] = MARBLE if ring_band else STONE
				var t3: float = 0.5 + warm + 0.16 * (_hash(cell) - 0.5) - (0.06 if ring_band else 0.0)
				if sy_ == row_h - 1 or sx_ == sw - 1:
					t3 = 0.14 + warm * 0.5
					mat = STONE
				else:
					if sy_ == 0:
						t3 += 0.12
					elif sy_ == row_h - 2:
						t3 -= 0.08
					if sx_ == 0:
						t3 += 0.06
					elif sx_ == sw - 2:
						t3 -= 0.06
				# feet wear the paths across the plaza smoother and lighter
				var path: float = maxf(0.0, 1.0 - minf(absf(dx), absf(dy)) * 5.0)
				t3 += 0.05 * path
				c = _ramp(mat, t3 + 0.05 * _nz(x * 2.0 + variant * 9.0, y * 2.0), x, y)
				if (sy_ == row_h - 1 or sx_ == sw - 1) and _nz(x * 0.4 + variant * 30.0, y * 0.4) > 0.42:
					c = _ramp(LEAF, 0.4 + 0.2 * _nz(x, y), x, y)
			_put(img, x, y, c)
	return img


# ============================================================ statue figure

## Draws a statue figure of [param pose] (0 orator, 1 warrior, 2 bearer) in material [param mat], centred on [param cx] with its feet at y = [param top].
static func _figure(img: Image, cx: int, top: int, pose: int, mat: Array[Color]) -> void:
	var feet: float = float(top)
	var hip: float = feet - 50.0
	var sh: float = feet - 86.0
	var head_y: float = feet - 100.0
	# cloak / robe body: a cone from the shoulders to the hem, folds down it
	var hem_hw: float = 17.0 if pose != 1 else 13.0
	var hem_y: float = feet - 2.0 if pose != 1 else feet - 26.0
	for y in range(int(sh), int(hem_y)):
		var k: float = (float(y) - sh) / (hem_y - sh)
		var hw: float = lerpf(11.0, hem_hw, k)
		for x in range(int(float(cx) - hw), int(float(cx) + hw) + 1):
			var u: float = (float(x) - float(cx)) / hw
			var nz: float = sqrt(maxf(0.0, 1.0 - u * u))
			var fold: float = 0.12 * sin(float(x) * 0.9 + k * 2.0) * k
			var t: float = 0.5 + 0.42 * (-u * 0.55 + nz * 0.3) + fold - 0.12 * k
			_put(img, x, y, _ramp(mat, t, x, y))
	if pose == 1:
		# bare legs under a short tunic
		for sd in [-1.0, 1.0]:
			_limb(img, Vector2(cx + sd * 6.0, hem_y - 2.0), Vector2(cx + sd * 7.0, feet - 2.0), 4.0, 3.2, mat)
	# torso and belt
	_ball(img, float(cx), sh + 10.0, 12.0, 12.0, mat, 0.08)
	_rect(img, cx - 12, int(hip) - 6, 24, 3, mat[1])
	# head
	_ball(img, float(cx), head_y, 7.0, 8.0, mat, 0.12)
	match pose:
		0:
			# orator: right arm raised, left holding a scroll at the hip
			_limb(img, Vector2(cx - 11, sh + 2.0), Vector2(cx - 20, sh - 14.0), 3.8, 3.0, mat)
			_limb(img, Vector2(cx - 20, sh - 14.0), Vector2(cx - 22, sh - 30.0), 3.0, 2.6, mat)
			_ball(img, float(cx - 22), sh - 33.0, 3.4, 3.4, mat, 0.1)
			_limb(img, Vector2(cx + 11, sh + 2.0), Vector2(cx + 14, sh + 22.0), 3.8, 3.2, mat)
			_limb(img, Vector2(cx + 14, sh + 22.0), Vector2(cx + 8, sh + 36.0), 3.2, 2.8, mat)
			_limb(img, Vector2(cx + 4, sh + 36.0), Vector2(cx + 14, sh + 34.0), 2.6, 2.6, mat)
			# hair curls
			_ball(img, float(cx), head_y - 5.0, 7.0, 4.0, mat, -0.05)
		1:
			# warrior: crested helmet, spear upright, round shield on the left arm
			_ball(img, float(cx), head_y - 3.0, 8.0, 6.5, mat, 0.0)
			for i in 12:
				_ball(img, float(cx - 6 + i), head_y - 10.0 - sin(float(i) / 11.0 * PI) * 5.0, 2.2, 2.2, mat, -0.1)
			_limb(img, Vector2(cx - 11, sh + 2.0), Vector2(cx - 18, sh + 18.0), 3.8, 3.2, mat)
			_limb(img, Vector2(cx - 18, sh + 18.0), Vector2(cx - 18, sh + 4.0), 3.2, 2.8, mat)
			_limb(img, Vector2(cx - 18, sh - 40.0), Vector2(cx - 18, feet - 4.0), 1.6, 1.6, mat)
			_ball(img, float(cx - 18), sh - 44.0, 2.6, 5.0, mat, 0.2)
			_ball(img, float(cx + 14), sh + 22.0, 13.0, 15.0, mat, 0.0)
			_ball(img, float(cx + 14), sh + 22.0, 4.0, 4.0, mat, 0.2)
		2:
			# bearer: veiled head, both hands holding a bowl forward
			_ball(img, float(cx), head_y - 1.0, 9.0, 9.0, mat, -0.02)
			_ball(img, float(cx), head_y + 1.0, 6.0, 6.5, mat, 0.14)
			for sd in [-1.0, 1.0]:
				_limb(img, Vector2(cx + sd * 11.0, sh + 2.0), Vector2(cx + sd * 12.0, sh + 22.0), 3.8, 3.2, mat)
				_limb(img, Vector2(cx + sd * 12.0, sh + 22.0), Vector2(cx + sd * 5.0, sh + 26.0), 3.2, 2.8, mat)
			_ball(img, float(cx), sh + 25.0, 10.0, 5.0, mat, 0.18)
			_rect(img, cx - 9, int(sh) + 22, 18, 2, mat[mini(5, mat.size() - 1)])


# ============================================================ props

## Draws a wooden post of width [param pw] from [param y0] to [param y1] at [param x].
static func _post(img: Image, x: int, y0: int, y1: int, pw: int) -> void:
	for y in range(y0, y1):
		for i in pw:
			var t: float = 0.66 - float(i) / float(pw) * 0.5 + 0.06 * _nz(x * 3.0, y * 0.4)
			_put(img, x + i, y, _ramp(WOOD, t, x + i, y))


## Fills a rectangle with wooden planks (vertical or horizontal), varied by [param seed].
static func _planks(img: Image, x0: int, y0: int, w: int, h: int, vertical: bool, seed: int) -> void:
	for y in h:
		for x in w:
			var along: int = x if not vertical else y
			var across: int = y if not vertical else x
			var board: int = across / 7
			var fa: int = across % 7
			var t: float = 0.48 + 0.14 * (_hash(board * 17 + seed) - 0.5) + 0.08 * _nz(float(along) * 0.15 + board * 13.0, float(across) * 1.7)
			if fa == 6:
				t = 0.12
			elif fa == 0:
				t += 0.12
			t -= 0.12 * float(y) / float(maxi(h, 1))
			_put(img, x0 + x, y0 + y, _ramp(WOOD, t, x0 + x, y0 + y))


## Draws a striped awning of [param cloth] over a stall.
static func _awning(img: Image, x0: int, y0: int, w: int, h: int, cloth: Array[Color]) -> void:
	var stripe: int = 12
	for y in h + 6:
		var k: float = float(y) / float(h)
		for x in w:
			var scal: float = 4.0 * absf(sin(float(x) / float(stripe) * PI))
			if y >= h and float(y - h) > scal:
				continue
			var band: bool = (x / stripe) % 2 == 0
			var ramp: Array[Color] = cloth if band else CLOTH_CREAM
			var t: float = 0.7 - 0.38 * k + 0.08 * _nz(x * 0.6, y * 0.6) - 0.06 * float(x) / float(w)
			if y >= h - 1:
				t -= 0.2
			_put(img, x0 + x, y0 + y, _ramp(ramp, t, x0 + x, y0 + y))
	_rect(img, x0, y0, w, 2, cloth[1])


## Draws a basket of fruit in colours [param fruit].
static func _basket(img: Image, x: int, y: int, fruit: Array[Color]) -> void:
	_disc(img, float(x + 6), float(y + 2), 7.0, 4.0, WOOD, 0.55)
	for i in 5:
		_disc(img, float(x + 2 + i * 2), float(y - 2 - (i % 2) * 2), 2.6, 2.6, fruit, 0.55)
	for i in 6:
		_put(img, x + i * 2, y + 3, WOOD[2])


## Draws a pile of produce; [param i] picks the kind.
static func _produce_pile(img: Image, x: int, y: int, i: int) -> void:
	var ramps: Array = [CLOTH_RED, LEAF, GOLD, CLOTH_RED, LEAF]
	var r: Array[Color] = ramps[i % ramps.size()]
	for j in 6:
		_disc(img, float(x + 2 + (j % 3) * 4), float(y - (j / 3) * 4), 2.8, 2.6, r, 0.55)


## Draws a clay amphora.
static func _amphora(img: Image, x: int, y: int) -> void:
	_disc(img, float(x), float(y), 5.0, 8.0, TERRA, 0.5)
	_rect(img, x - 2, y - 12, 4, 5, TERRA[3])
	_rect(img, x - 3, y - 13, 6, 2, TERRA[4])
	_rect(img, x - 4, y - 3, 8, 1, TERRA[1])
	_put(img, x - 6, y - 9, TERRA[2])
	_put(img, x + 5, y - 9, TERRA[1])


## Draws a bowl; [param i] picks the colour.
static func _bowl(img: Image, x: int, y: int, i: int) -> void:
	var r: Array[Color] = [TERRA, CLOTH_BLUE, TERRA, CLOTH_CREAM, TERRA][i % 5]
	_disc(img, float(x), float(y), 7.0, 4.0, r, 0.5)
	_disc(img, float(x), float(y - 2), 5.0, 1.6, r, 0.15)


## Draws a rolled bolt of cloth in ramp [param r].
static func _cloth_bolt(img: Image, x: int, y: int, r: Array[Color]) -> void:
	for yy in 18:
		for xx in 9:
			var t: float = 0.7 - float(xx) / 9.0 * 0.45 - (0.2 if yy % 6 == 5 else 0.0)
			_put(img, x + xx, y + yy, _ramp(r, t, x + xx, y + yy))


## Draws a folded stack of cloth in ramp [param r].
static func _folded_cloth(img: Image, x: int, y: int, r: Array[Color]) -> void:
	for k in 3:
		_rect(img, x, y - k * 3, 16, 3, r[2 + (k % 2)])
		_rect(img, x, y - k * 3, 16, 1, r[mini(4, r.size() - 1)])


## Draws a sack; [param i] varies its shape.
static func _sack(img: Image, x: int, y: int, i: int) -> void:
	_disc(img, float(x), float(y - 8), 8.0, 10.0, CLOTH_CREAM, 0.45 + 0.05 * i)
	_rect(img, x - 3, y - 20, 6, 3, CLOTH_CREAM[1])
	_disc(img, float(x), float(y - 21), 4.0, 2.0, GOLD, 0.6)


## Draws a wooden crate of size [param w] x [param h].
static func _crate(img: Image, x: int, y: int, w: int, h: int) -> void:
	_planks(img, x, y, w, h, false, x + y)
	_rect(img, x, y, w, 2, WOOD[5])
	_rect(img, x, y, 2, h, WOOD[4])
	_rect(img, x + w - 2, y, 2, h, WOOD[1])
	for i in h:
		_put(img, x + int(float(i) / float(h) * float(w)), y + i, WOOD[1])


## Draws a barrel.
static func _barrel(img: Image, x: int, y: int) -> void:
	for yy in 22:
		var k: float = float(yy) / 21.0
		var hw: float = 9.0 + 2.0 * sin(k * PI)
		for xx in range(int(-hw), int(hw) + 1):
			var u: float = float(xx) / hw
			var t: float = 0.55 - 0.4 * u + 0.05 * _nz(x + xx, y + yy)
			var r: Array[Color] = IRON if (yy == 3 or yy == 4 or yy == 17 or yy == 18) else WOOD
			_put(img, x + xx, y - 22 + yy, _ramp(r, t, x + xx, y + yy))
	_disc(img, float(x), float(y - 22), 9.0, 3.0, WOOD, 0.35)


## Draws a shrub of radius [param r].
static func _shrub(img: Image, x: int, y: int, r: int) -> void:
	_disc(img, float(x), float(y + 1), float(r) * 0.8, 3.0, TERRA, 0.4)
	for i in 7:
		var a: float = float(i) / 7.0 * TAU
		_ball(img, float(x) + cos(a) * float(r) * 0.55, float(y - r) + sin(a) * float(r) * 0.4, float(r) * 0.55, float(r) * 0.5, LEAF, 0.05)
	_ball(img, float(x - 2), float(y - r - 3), float(r) * 0.55, float(r) * 0.5, LEAF, 0.16)


## Draws an olive tree in a pot.
static func _olive_pot(img: Image, x: int, y: int) -> void:
	_rect_shaded(img, x - 8, y - 14, 16, 14, TERRA, 0.55, 0.03)
	_rect(img, x - 9, y - 16, 18, 3, TERRA[4])
	_rect(img, x - 1, y - 40, 3, 26, WOOD[2])
	for i in 8:
		var a: float = float(i) / 8.0 * TAU
		_ball(img, float(x) + cos(a) * 8.0, float(y - 46) + sin(a) * 6.0, 6.0, 5.0, LEAF, 0.0)
	_ball(img, float(x - 3), float(y - 50), 5.0, 4.0, LEAF, 0.18)


## Draws a fire brazier.
static func _brazier(img: Image, x: int, y: int) -> void:
	for sd in [-1, 1]:
		_limb(img, Vector2(x, y - 18), Vector2(x + sd * 7, y), 1.2, 1.2, BRONZE)
	_disc(img, float(x), float(y - 20), 9.0, 4.0, BRONZE, 0.45)
	_disc(img, float(x), float(y - 26), 5.0, 6.0, GLOW, 0.7)
	_disc(img, float(x), float(y - 29), 2.5, 3.5, GLOW, 0.95)


## Draws a small stone bust.
static func _bust(img: Image, x: int, y: int) -> void:
	_rect_shaded(img, x - 6, y, 12, 14, MARBLE, 0.5, 0.02)
	_ball(img, float(x), float(y - 6), 9.0, 6.0, MARBLE, 0.05)
	_ball(img, float(x), float(y - 18), 6.0, 7.0, MARBLE, 0.12)


## Draws a carved relief figure of height [param h] on a wall.
static func _relief_figure(img: Image, x: int, y: int, h: int) -> void:
	if h < 10:
		return
	var top: float = float(y) - float(h)
	_ball(img, float(x), top + 3.0, 2.6, 3.0, MARBLE, 0.2)
	for yy in range(int(top) + 6, y - 1):
		var k: float = (float(yy) - top) / float(h)
		var hw: int = int(2.0 + 3.0 * k)
		for xx in range(-hw, hw + 1):
			_put(img, x + xx, yy, MARBLE[4] if xx < 0 else MARBLE[3])


## Draws a sloped roof edge from [param a] to [param b] in [param mat]; [param lit] picks the lit or the shaded side.
static func _rake(img: Image, a: Vector2, b: Vector2, mat: Array[Color], lit: bool) -> void:
	var n: int = int(a.distance_to(b))
	for i in n:
		var p: Vector2 = a.lerp(b, float(i) / float(n))
		for k in 7:
			var t: float = (0.82 if lit else 0.55) - float(k) * 0.06
			if k == 6:
				t = 0.15
			_put(img, int(p.x), int(p.y) + k - 4, _ramp(mat, t, int(p.x), int(p.y) + k))


## Draws a shaded column of width [param cw] from [param y0] to [param y1].
static func _column(img: Image, cx: int, y0: int, y1: int, cw: int, mat: Array[Color]) -> void:
	var hw: int = cw / 2
	for y in range(y0 + 10, y1 - 6):
		var taper: float = 1.0 - 0.08 * float(y - y0) / float(y1 - y0)
		for x in range(-hw, hw + 1):
			var u: float = float(x) / (float(hw) * taper)
			if absf(u) > 1.0:
				continue
			var nz: float = sqrt(1.0 - u * u)
			var flute: float = 0.12 * cos(float(x) * 1.5)
			var t: float = 0.35 + 0.42 * (-u * 0.6 + nz * 0.5) + flute
			_put(img, cx + x, y, _ramp(mat, t, cx + x, y))
	# capital with volutes, base with torus
	_rect_shaded(img, cx - hw - 6, y0, cw + 12, 6, mat, 0.72, 0.03)
	_rect_shaded(img, cx - hw - 3, y0 + 6, cw + 6, 4, mat, 0.6, 0.03)
	_ball(img, float(cx - hw - 4), float(y0 + 7), 3.5, 3.5, mat, 0.05)
	_ball(img, float(cx + hw + 4), float(y0 + 7), 3.5, 3.5, mat, -0.05)
	_rect_shaded(img, cx - hw - 3, y1 - 6, cw + 6, 3, mat, 0.6, 0.03)
	_rect_shaded(img, cx - hw - 5, y1 - 3, cw + 10, 3, mat, 0.66, 0.03)


## Draws a glazed window with a stone surround, a wooden cross and sill; [param shutters] adds shutters coloured by [param frame].
static func _window(img: Image, x: int, y: int, w: int, h: int, shutters: bool, frame: Array[Color]) -> void:
	_rect(img, x - 2, y - 2, w + 4, h + 4, STONE[5])
	_rect(img, x - 2, y + h + 2, w + 4, 3, STONE[4])
	_rect(img, x - 2, y + h + 4, w + 4, 1, STONE[1])
	for yy in h:
		for xx in w:
			var t: float = 0.25 + 0.4 * float(yy) / float(h) * 0.0 + 0.5 * (1.0 - float(yy) / float(h)) * 0.4
			if absf(float(xx - yy) * 0.8 - float(w) * 0.2) < 2.0:
				t += 0.35
			_put(img, x + xx, y + yy, _ramp(GLASS, t, x + xx, y + yy))
	_rect(img, x + w / 2 - 1, y, 2, h, WOOD[1])
	_rect(img, x, y + h / 2 - 1, w, 2, WOOD[1])
	_rect(img, x, y, w, 2, WOOD[2])
	if shutters:
		for sd in [-1, 1]:
			var sx: int = x - w / 2 - 2 if sd < 0 else x + w + 2
			for yy in h:
				for xx in w / 2:
					var t2: float = 0.55 - 0.18 * float(xx) / float(w / 2) - (0.3 if yy % 6 == 5 else 0.0)
					_put(img, sx + xx, y + yy, _ramp(frame, t2, sx + xx, y + yy))


## Draws an arched window with [param glass].
static func _arched_window(img: Image, x: int, y: int, w: int, h: int, glass: Array[Color]) -> void:
	_disc(img, float(x + w / 2), float(y + w / 2), float(w / 2 + 3), float(w / 2 + 3), STONE, 0.78, true)
	_rect(img, x - 3, y + w / 2, w + 6, h - w / 2 + 3, STONE[5])
	_disc(img, float(x + w / 2), float(y + w / 2), float(w / 2), float(w / 2), glass, 0.3, true)
	for yy in range(w / 2, h):
		for xx in w:
			var t: float = 0.3 + 0.25 * (1.0 - float(yy) / float(h))
			if xx == w / 2 or yy % 12 == 0:
				t = 0.05
			_put(img, x + xx, y + yy, _ramp(glass, t, x + xx, y + yy))
	_rect(img, x - 3, y + h, w + 6, 3, STONE[4])


## Draws a gothic pointed window.
static func _gothic_window(img: Image, cx: int, y: int, w: int, h: int) -> void:
	_pointed_arch(img, cx, y + w / 2 + 6, w / 2 + 6, w / 2 + 14, STONE, 0.82)
	_rect_shaded(img, cx - w / 2 - 6, y + w / 2 + 6, w + 12, h - w / 2 - 6, STONE, 0.82, 0.02)
	var top: int = y + w / 2 + 10
	_pointed_arch(img, cx, top, w / 2, w / 2 + 10, GLASS, 0.35)
	for yy in range(top, y + h):
		for xx in range(-w / 2, w / 2):
			var t: float = 0.3 + 0.35 * float((xx * 7 + yy * 3) % 11) / 11.0
			if xx == 0 or xx == -w / 4 or xx == w / 4 or (yy - top) % 18 == 0:
				t = 0.82
				_put(img, cx + xx, yy, _ramp(STONE, t, cx + xx, yy))
				continue
			var gr: Array[Color] = CLOTH_RED if ((xx + 64) / 8 + yy / 18) % 5 == 0 else GLASS
			_put(img, cx + xx, yy, _ramp(gr, t, cx + xx, yy))
	_disc(img, float(cx), float(top - 6), 9.0, 9.0, STONE, 0.8)
	_disc(img, float(cx), float(top - 6), 6.0, 6.0, GOLD, 0.6)


## Draws a pointed arch of half width [param hw] and height [param rise]; [param t0] sets the base tone.
static func _pointed_arch(img: Image, cx: int, base_y: int, hw: int, rise: int, mat: Array[Color], t0: float) -> void:
	for yy in range(base_y - rise, base_y):
		var k: float = float(base_y - yy) / float(rise)
		var half: float = float(hw) * sqrt(maxf(0.0, 1.0 - k * k)) * (1.0 - 0.25 * k)
		for xx in range(int(-half), int(half) + 1):
			_put(img, cx + xx, yy, _ramp(mat, t0 - 0.2 * float(xx) / maxf(half, 1.0) * 0.5, cx + xx, yy))


## Draws an arched door on ground line [param g].
static func _arch_door(img: Image, cx: int, g: int, w: int, h: int) -> void:
	var hw: int = w / 2
	# voussoirs
	for i in 9:
		var a: float = PI + float(i) / 8.0 * PI
		var p: Vector2 = Vector2(cx, g - h + hw) + Vector2(cos(a), sin(a)) * float(hw + 5)
		_rect_shaded(img, int(p.x) - 3, int(p.y) - 3, 7, 7, STONE, 0.72 - 0.04 * float(i), 0.02)
	_rect_shaded(img, cx - hw - 6, g - h + hw, 6, h - hw, STONE, 0.72, 0.02)
	_rect_shaded(img, cx + hw, g - h + hw, 6, h - hw, STONE, 0.6, 0.02)
	_disc(img, float(cx), float(g - h + hw), float(hw), float(hw), WOOD, 0.35, true)
	_planks(img, cx - hw, g - h + hw, w, h - hw, true, cx)
	_rect(img, cx - hw, g - h + hw, w, 2, WOOD[1])
	_disc(img, float(cx + hw - 6), float(g - h / 2), 2.0, 2.0, GOLD, 0.6)


## Draws a window flower box.
static func _flower_box(img: Image, x: int, y: int, w: int) -> void:
	_rect_shaded(img, x, y, w, 6, WOOD, 0.5, 0.03)
	for i in w / 3:
		var fx: int = x + 1 + i * 3
		_ball(img, float(fx), float(y - 2), 2.6, 2.2, LEAF, 0.05)
		if _hash(fx * 7 + y) > 0.45:
			var col: Array[Color] = [CLOTH_RED, GOLD, CLOTH_RED][i % 3]
			_put(img, fx, y - 4, col[4])
			_put(img, fx + 1, y - 4, col[3])
			_put(img, fx, y - 3, col[2])


## Draws a balcony: a stone slab with an iron railing standing on it.
static func _balcony(img: Image, x: int, y: int, w: int) -> void:
	_rect_shaded(img, x, y, w, 5, STONE, 0.66, 0.03)
	_rect(img, x, y, w, 1, STONE[6])
	for bx in range(x + 2, x + w - 1, 6):
		_rect(img, bx, y - 16, 2, 16, IRON[2])
	_rect(img, x, y - 18, w, 2, IRON[3])
	_rect(img, x, y + 5, w, 2, STONE[1])


## Draws a lit wall lamp.
static func _wall_lamp(img: Image, x: int, y: int) -> void:
	_rect(img, x, y, 6, 2, IRON[1])
	_rect(img, x + 4, y, 2, 6, IRON[1])
	_disc(img, float(x + 5), float(y + 10), 4.0, 5.0, GLOW, 0.65)


## Draws a round shield in [param cloth] colours with a gold boss; the rim is bronze for blue cloth, gold otherwise.
static func _shield(img: Image, x: int, y: int, cloth: Array[Color]) -> void:
	_disc(img, float(x), float(y), 11.0, 11.0, BRONZE if cloth == CLOTH_BLUE else GOLD, 0.5)
	_disc(img, float(x), float(y), 9.0, 9.0, cloth, 0.5)
	_disc(img, float(x), float(y), 3.0, 3.0, GOLD, 0.65)


## Draws a hanging swallow-tail banner in [param cloth] colours under a gold rod, with a gold emblem.
static func _banner(img: Image, x: int, y: int, cloth: Array[Color]) -> void:
	_rect(img, x - 2, y - 4, 16, 3, GOLD[2])
	for yy in 54:
		for xx in 12:
			var cut: bool = yy > 46 and absf(float(xx) - 5.5) < float(yy - 46)
			if cut:
				continue
			var t: float = 0.62 - 0.3 * float(xx) / 12.0 + 0.08 * sin(float(yy) * 0.3)
			_put(img, x + xx, y + yy, _ramp(cloth, t, x + xx, y + yy))
	_disc(img, float(x + 6), float(y + 20), 4.0, 4.0, GOLD, 0.6)


## Draws a rack of spears.
static func _spear_rack(img: Image, x: int, y: int) -> void:
	_post(img, x - 10, y - 46, y, 4)
	_post(img, x + 12, y - 46, y, 4)
	_rect(img, x - 12, y - 30, 30, 3, WOOD[3])
	for i in 5:
		var sx: int = x - 6 + i * 4
		_rect(img, sx, y - 60, 1, 58, WOOD[3])
		_rect(img, sx - 1, y - 66, 3, 6, IRON[4])
		_put(img, sx, y - 67, IRON[5])


## Draws a training dummy: a post with a crossbar, a straw-coloured body and a cloth head.
static func _dummy(img: Image, x: int, y: int) -> void:
	_post(img, x - 2, y - 52, y, 4)
	_rect(img, x - 14, y - 40, 28, 3, WOOD[3])
	_disc(img, float(x), float(y - 34), 9.0, 12.0, GOLD, 0.48)
	for i in 6:
		_rect(img, x - 7, y - 42 + i * 4, 14, 1, GOLD[1])
	_ball(img, float(x), float(y - 52), 6.0, 6.0, CLOTH_CREAM, 0.1)


## Draws a round stone turret (block courses, one arched window) of width [param w] and height [param h] on ground line [param g], topped by a teal cone roof.
static func _turret(img: Image, cx: int, g: int, w: int, h: int) -> void:
	var hw: int = w / 2
	for y in range(g - h, g):
		for x in range(-hw, hw + 1):
			var u: float = float(x) / float(hw)
			var row: int = (y - (g - h)) / 12
			var joint: bool = (y - (g - h)) % 12 == 11 or posmod(x + (row % 2) * 5, 10) == 9
			var t: float = 0.32 + 0.4 * (-u * 0.6 + sqrt(maxf(0.0, 1.0 - u * u)) * 0.5)
			if joint:
				t -= 0.25
			_put(img, cx + x, y, _ramp(STONE, t, cx + x, y))
	_arched_window(img, cx - 5, g - h + 30, 10, 24, GLASS)
	_cone(img, cx, g - h, hw + 5, 56, TEAL)


## Draws a four-sided teal spire seen corner on (lit left face, shaded right face) with a gold finial.
static func _spire(img: Image, cx: int, base_y: int, hw: int, h: int) -> void:
	# a four-sided spire seen corner on: the lit left face and the shaded right face
	for yy in range(base_y - h, base_y):
		var k: float = float(base_y - yy) / float(h)
		var half: float = float(hw) * (1.0 - k)
		for xx in range(int(-half), int(half) + 1):
			var left: bool = xx < 0
			var row: int = (base_y - yy) / 6
			var scale: float = 0.1 if (base_y - yy) % 6 == 0 else 0.0
			var t: float = (0.7 if left else 0.38) - scale - 0.1 * absf(float(xx)) / maxf(half, 1.0) + 0.06 * float(row % 2)
			_put(img, cx + xx, yy, _ramp(TEAL, t, cx + xx, yy))
	_rect(img, cx - hw - 2, base_y - 2, hw * 2 + 4, 4, TEAL[0])
	_rect(img, cx, base_y - h - 18, 2, 18, GOLD[3])
	_disc(img, float(cx + 1), float(base_y - h - 10), 3.0, 3.0, GOLD, 0.7)


## Draws a shaded cone roof in [param mat] with a gold tip.
static func _cone(img: Image, cx: int, base_y: int, hw: int, h: int, mat: Array[Color]) -> void:
	for yy in range(base_y - h, base_y + 3):
		var k: float = clampf(float(base_y - yy) / float(h), 0.0, 1.0)
		var half: float = float(hw) * (1.0 - k)
		for xx in range(int(-half), int(half) + 1):
			var u: float = float(xx) / maxf(half, 1.0)
			var t: float = 0.36 + 0.4 * (-u * 0.6 + sqrt(maxf(0.0, 1.0 - u * u)) * 0.5) - (0.12 if (base_y - yy) % 6 == 0 else 0.0)
			_put(img, cx + xx, yy, _ramp(mat, t, cx + xx, yy))
	_rect(img, cx, base_y - h - 10, 1, 10, GOLD[3])


## Draws a clock face of radius [param r].
static func _clock(img: Image, cx: int, cy: int, r: int) -> void:
	_disc(img, float(cx), float(cy), float(r + 4), float(r + 4), GOLD, 0.55)
	_disc(img, float(cx), float(cy), float(r), float(r), CLOTH_CREAM, 0.7)
	for i in 12:
		var a: float = float(i) / 12.0 * TAU
		var p: Vector2 = Vector2(cx, cy) + Vector2(cos(a), sin(a)) * float(r - 4)
		_rect(img, int(p.x) - 1, int(p.y) - 1, 2, 2, INK)
	_limb(img, Vector2(cx, cy), Vector2(cx + 2, cy - r + 8), 1.0, 0.8, IRON)
	_limb(img, Vector2(cx, cy), Vector2(cx + r - 10, cy + 4), 1.2, 0.9, IRON)
	_disc(img, float(cx), float(cy), 2.0, 2.0, GOLD, 0.7)


## Draws a dormer window in a roof of [param roof] tiles, walled in [param wall].
static func _dormer(img: Image, cx: int, y: int, w: int, h: int, roof: Array[Color] = TERRA, wall: Array[Color] = PLASTER) -> void:
	_rect_shaded(img, cx - w / 2, y - h, w, h, wall, 0.6, 0.03)
	_window(img, cx - w / 2 + 8, y - h + 8, w - 16, h - 14, false, WOOD)
	_tri(img, Vector2(cx - w / 2 - 6, y - h + 2), Vector2(cx, y - h - 22), Vector2(cx + w / 2 + 6, y - h + 2), func(x: int, yy: int) -> Color:
		return _tile_shade(x, yy, y - h - 22, 0.66 if x < cx else 0.44, roof))


## Draws a half-timbered wall section: [param wall] plaster between [param wood] beams,
## posts every [param step] texels, braced per [param brace] (0 diagonal braces in every
## other bay, 1 crossed braces in every other bay, 2 posts with a middle rail), varied by
## [param seed].
static func _timber_floor(img: Image, x0: int, y0: int, w: int, h: int, seed: int, wall: Array[Color] = PLASTER, wood: Array[Color] = WOOD, step: int = 34, brace: int = 0) -> void:
	_plaster(img, x0, y0, w, h, wall, seed)
	var beam := func(ax: int, ay: int, bx: int, by: int) -> void:
		var n: int = maxi(absi(bx - ax), absi(by - ay))
		for i in n + 1:
			var px: int = ax + int(float(bx - ax) * float(i) / float(maxi(n, 1)))
			var py: int = ay + int(float(by - ay) * float(i) / float(maxi(n, 1)))
			for k in 4:
				_put(img, px + k, py, _ramp(wood, 0.55 - float(k) * 0.12, px + k, py))
	# sill, head and posts
	for x in range(x0, x0 + w):
		for k in 5:
			_put(img, x, y0 + k, _ramp(wood, 0.6 - float(k) * 0.1, x, y0 + k))
			_put(img, x, y0 + h - 5 + k, _ramp(wood, 0.5 - float(k) * 0.08, x, y0 + h - 5 + k))
	if brace == 2:
		for x in range(x0, x0 + w):
			for k in 3:
				_put(img, x, y0 + h / 2 + k, _ramp(wood, 0.55 - float(k) * 0.12, x, y0 + h / 2 + k))
	var px2: int = x0
	while px2 < x0 + w - 2:
		beam.call(px2, y0, px2, y0 + h - 1)
		if px2 + step < x0 + w and ((px2 - x0) / step) % 2 == 0:
			if brace == 0:
				beam.call(px2 + 2, y0 + h - 6, px2 + step - 2, y0 + 6)
			elif brace == 1:
				beam.call(px2 + 2, y0 + h - 6, px2 + step - 2, y0 + 6)
				beam.call(px2 + 2, y0 + 6, px2 + step - 2, y0 + h - 6)
		px2 += step
	beam.call(x0 + w - 4, y0, x0 + w - 4, y0 + h - 1)


## Draws the edge of a hip roof from [param a] to [param b]; [param lit] picks lit or shaded.
static func _hip_edge(img: Image, a: Vector2, b: Vector2, mat: Array[Color], lit: bool) -> void:
	var n: int = int(a.distance_to(b))
	for i in n:
		var p: Vector2 = a.lerp(b, float(i) / float(n))
		for k in 4:
			_put(img, int(p.x) + k - 2, int(p.y), mat[4 - k] if lit else mat[3 - mini(k, 3)])


# ============================================================ surfaces

## Colour of a roof-tile texel at (x, y), [param y_top] being the roof top and [param base] the base tone.
static func _tile_shade(x: int, y: int, y_top: int, base: float, mat: Array[Color] = TERRA) -> Color:
	var row_h: int = 7
	var tile_w: int = 9
	var ry: int = posmod(y - y_top, row_h)
	var row: int = (y - y_top) / row_h
	var xo: int = x + (row % 2) * (tile_w / 2)
	var tx: float = float(posmod(xo, tile_w)) / float(tile_w)
	var curve: float = 1.0 - absf(tx - 0.35) * 1.8
	var t: float = base + 0.22 * curve - 0.12 + 0.1 * (_hash(int(floor(float(xo) / float(tile_w))) * 31 + row * 7) - 0.5)
	if ry >= row_h - 2:
		t -= 0.28
	elif ry == 0:
		t += 0.1
	return _ramp(mat, t + 0.04 * _nz(x * 0.8, y * 0.8), x, y)


## Teal slate-roof texel colour at (x, y): rows from [param y_top], tone [param base].
static func _slate_shade(x: int, y: int, y_top: int, base: float, mat: Array[Color] = TEAL) -> Color:
	var row_h: int = 6
	var tile_w: int = 8
	var ry: int = posmod(y - y_top, row_h)
	var row: int = (y - y_top) / row_h
	var xo: int = x + (row % 2) * (tile_w / 2)
	var t: float = base + 0.12 * (_hash(int(floor(float(xo) / float(tile_w))) * 13 + row * 5) - 0.5)
	if ry == row_h - 1 or posmod(xo, tile_w) == 0:
		t -= 0.26
	elif ry == 0:
		t += 0.08
	return _ramp(mat, t, x, y)


## Fills a rectangle with cut stone blocks of [param bw] x [param bh], varied by [param seed].
static func _ashlar(img: Image, x0: int, y0: int, w: int, h: int, mat: Array[Color], bw: int, bh: int, base: float, seed: int) -> void:
	for y in h:
		var row: int = y / bh
		var ry: int = y % bh
		var off: int = (row % 2) * (bw / 2)
		for x in w:
			var col: int = (x + off) / bw
			var rx: int = (x + off) % bw
			var t: float
			if ry == bh - 1 or rx == bw - 1:
				t = base - 0.34
			else:
				t = base + 0.16 * (_hash(col * 97 + row * 31 + seed) - 0.5)
				if ry == 0:
					t += 0.13
				elif rx == 0:
					t += 0.07
				elif ry == bh - 2:
					t -= 0.08
				t += 0.05 * _nz(float(x0 + x) * 0.9, float(y0 + y) * 0.9)
			t -= 0.1 * float(x) / float(maxi(w, 1))
			_put(img, x0 + x, y0 + y, _ramp(mat, t, x0 + x, y0 + y))


## Fills a rectangle with plaster, varied by [param seed].
static func _plaster(img: Image, x0: int, y0: int, w: int, h: int, mat: Array[Color], seed: int) -> void:
	for y in h:
		for x in w:
			var t: float = 0.6 + 0.08 * _nz(float(x0 + x) * 0.35 + seed, float(y0 + y) * 0.35) + 0.04 * _nz(float(x) * 2.0, float(y) * 2.0) - 0.12 * float(x) / float(maxi(w, 1))
			_put(img, x0 + x, y0 + y, _ramp(mat, t, x0 + x, y0 + y))


## Fills a rectangle from ramp [param mat] with tone [param base] and noise [param noise].
static func _rect_shaded(img: Image, x0: int, y0: int, w: int, h: int, mat: Array[Color], base: float, noise: float) -> void:
	for y in h:
		for x in w:
			var t: float = base - 0.12 * float(x) / float(maxi(w, 1)) + noise * _nz(float(x0 + x) * 1.1, float(y0 + y) * 1.1)
			_put(img, x0 + x, y0 + y, _ramp(mat, t, x0 + x, y0 + y))


## Darkens the opaque texels of a rectangle toward [constant INK]: strongest at the top (by [param amt]), fading to nothing at the bottom.
static func _gradient_dark(img: Image, x0: int, y0: int, w: int, h: int, amt: float) -> void:
	for y in h:
		var k: float = amt * (1.0 - float(y) / float(h))
		for x in w:
			var c: Color = img.get_pixel(x0 + x, y0 + y) if _in(img, x0 + x, y0 + y) else Color(0, 0, 0, 0)
			if c.a > 0.5:
				img.set_pixel(x0 + x, y0 + y, c.lerp(INK, k))


# ============================================================ shapes

## Lit ellipse: normal-mapped from LIGHT; [param bias] lifts or drops its tone.
static func _ball(img: Image, cx: float, cy: float, rx: float, ry: float, mat: Array[Color], bias: float) -> void:
	for y in range(int(cy - ry), int(cy + ry) + 1):
		for x in range(int(cx - rx), int(cx + rx) + 1):
			var nx: float = (float(x) + 0.5 - cx) / rx
			var ny: float = (float(y) + 0.5 - cy) / ry
			var d: float = nx * nx + ny * ny
			if d > 1.0:
				continue
			var nz: float = sqrt(1.0 - d)
			var l: float = nx * LIGHT.x + ny * LIGHT.y + nz * LIGHT.z
			_put(img, x, y, _ramp(mat, 0.18 + 0.62 * l + bias, x, y))


## A flat-ish disc lit like _ball but flatter ([param base] its middle tone); [param top_only]
## keeps the upper half (arches).
static func _disc(img: Image, cx: float, cy: float, rx: float, ry: float, mat: Array[Color], base: float, top_only: bool = false) -> void:
	for y in range(int(cy - ry), int(cy + ry) + 1):
		if top_only and float(y) > cy:
			continue
		for x in range(int(cx - rx), int(cx + rx) + 1):
			var nx: float = (float(x) + 0.5 - cx) / maxf(rx, 0.5)
			var ny: float = (float(y) + 0.5 - cy) / maxf(ry, 0.5)
			var d: float = nx * nx + ny * ny
			if d > 1.0:
				continue
			var t: float = base + 0.22 * (-nx * 0.6 - ny * 0.7) * (0.4 + d)
			if d > 0.82:
				t -= 0.18
			_put(img, x, y, _ramp(mat, t, x, y))


## A lit capsule from [param a] to [param b], radius [param r1] to [param r2].
static func _limb(img: Image, a: Vector2, b: Vector2, r1: float, r2: float, mat: Array[Color]) -> void:
	var lo: Vector2 = Vector2(minf(a.x, b.x) - maxf(r1, r2), minf(a.y, b.y) - maxf(r1, r2))
	var hi: Vector2 = Vector2(maxf(a.x, b.x) + maxf(r1, r2), maxf(a.y, b.y) + maxf(r1, r2))
	var ab: Vector2 = b - a
	var ll: float = maxf(ab.length_squared(), 0.001)
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var s: float = clampf((p - a).dot(ab) / ll, 0.0, 1.0)
			var q: Vector2 = a + ab * s
			var r: float = lerpf(r1, r2, s)
			var dv: Vector2 = (p - q) / r
			var d: float = dv.length_squared()
			if d > 1.0:
				continue
			var nz: float = sqrt(1.0 - d)
			var l: float = dv.x * LIGHT.x + dv.y * LIGHT.y + nz * LIGHT.z
			_put(img, x, y, _ramp(mat, 0.2 + 0.6 * l, x, y))


## Fills a trapezoid between [param y_top] and [param y_bot]; [param shade] is a Callable (x, y) -> Color.
static func _trap(img: Image, y_top: int, y_bot: int, xl_t: int, xr_t: int, xl_b: int, xr_b: int, shade: Callable) -> void:
	for y in range(y_top, y_bot):
		var v: float = float(y - y_top) / float(maxi(y_bot - y_top, 1))
		var xl: float = lerpf(float(xl_t), float(xl_b), v)
		var xr: float = lerpf(float(xr_t), float(xr_b), v)
		for x in range(int(xl), int(xr) + 1):
			var u: float = (float(x) - xl) / maxf(xr - xl, 1.0)
			_put(img, x, y, shade.call(x, y, u, v))


## Fills the quad a-b-c-d; [param shade] is a Callable (x, y) -> Color.
static func _quad(img: Image, a: Vector2, b: Vector2, c: Vector2, d: Vector2, shade: Callable) -> void:
	var poly := PackedVector2Array([a, b, c, d])
	var lo: Vector2 = Vector2(minf(minf(a.x, b.x), minf(c.x, d.x)), minf(minf(a.y, b.y), minf(c.y, d.y)))
	var hi: Vector2 = Vector2(maxf(maxf(a.x, b.x), maxf(c.x, d.x)), maxf(maxf(a.y, b.y), maxf(c.y, d.y)))
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x, y), poly):
				_put(img, x, y, shade.call(x, y, (float(x) - lo.x) / maxf(hi.x - lo.x, 1.0), (float(y) - lo.y) / maxf(hi.y - lo.y, 1.0)))


## Fills the triangle a-b-c; [param shade] is a Callable (x, y) -> Color.
static func _tri(img: Image, a: Vector2, b: Vector2, c: Vector2, shade: Callable) -> void:
	var poly := PackedVector2Array([a, b, c])
	var lo: Vector2 = Vector2(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)))
	var hi: Vector2 = Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)))
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x, y), poly):
				_put(img, x, y, shade.call(x, y))


## Fills an ellipse; [param shade] is a Callable (x, y) -> Color.
static func _ellipse_fill(img: Image, cx: float, cy: float, rx: float, ry: float, shade: Callable) -> void:
	for y in range(int(cy - ry), int(cy + ry) + 1):
		for x in range(int(cx - rx), int(cx + rx) + 1):
			var nx: float = (float(x) - cx) / rx
			var ny: float = (float(y) - cy) / ry
			var d: float = nx * nx + ny * ny + 0.08 * _nz(x * 0.8, y * 0.8)
			if d <= 1.0:
				_put(img, x, y, shade.call(x, y))


## Paints a soft elliptical contact shadow on the ground.
static func _ground_shadow(img: Image, cx: int, cy: int, rx: int, ry: int) -> void:
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			var nx: float = float(x - cx) / float(rx)
			var ny: float = float(y - cy) / float(ry)
			var d: float = nx * nx + ny * ny
			if d > 1.0:
				continue
			if d > 0.7 and _dith(x, y) < (d - 0.7) / 0.3:
				continue
			_put(img, x, y, SHADOW)


## Fills a rectangle with flat colour [param c].
static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	var r := Rect2i(x, y, w, h).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if r.has_area():
		img.fill_rect(r, c)


## Darkens the rim of every opaque shape against the empty or shadowed ground: a hue-shifted
## selective outline, not a black line.
static func _outline(img: Image) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var src: Image = img.duplicate()
	for y in h:
		for x in w:
			var c: Color = src.get_pixel(x, y)
			if c.a < 0.9:
				continue
			var edge: bool = false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or src.get_pixel(q.x, q.y).a < 0.5:
					edge = true
					break
			if edge:
				img.set_pixel(x, y, c.darkened(0.45).lerp(INK, 0.35))


# ============================================================ low level

## New transparent image of [param w] x [param h] world pixels (times [constant ART] texels).
static func _canvas(w: int, h: int) -> Image:
	return Image.create_empty(w * ART, h * ART, false, Image.FORMAT_RGBA8)


## Wraps [param img] as an ImageTexture carrying the meta "art_scale" = [constant ART] (Building.gd reads it to size the sprite).
static func _tex(img: Image) -> ImageTexture:
	# -> Building.gd reads the "art_scale" meta to size the sprite
	var t := ImageTexture.create_from_image(img)
	t.set_meta("art_scale", ART)
	return t


## True when (x, y) lies inside [param img].
static func _in(img: Image, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height()


## Sets one texel, alpha-blending when [param c] is translucent; ignores texels outside the image.
static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if not _in(img, x, y):
		return
	if c.a >= 0.99:
		img.set_pixel(x, y, c)
		return
	var b: Color = img.get_pixel(x, y)
	if b.a < 0.01:
		img.set_pixel(x, y, c)
	else:
		var m: Color = b.lerp(Color(c.r, c.g, c.b, 1.0), c.a)
		m.a = maxf(b.a, c.a)
		img.set_pixel(x, y, m)


## A tone of [param tones] at 0..1 [param t]: hard steps with a narrow ordered dither only
## at each step.
static func _ramp(tones: Array[Color], t: float, x: int, y: int) -> Color:
	# pick a tone; the dither only shows near the boundary between two tones
	var n: int = tones.size()
	var v: float = clampf(t, 0.0, 0.999) * float(n - 1)
	var i: int = int(v)
	var f: float = v - float(i)
	var k: float = clampf((f - 0.5) * 3.0 + 0.5, 0.0, 1.0)
	if k > _dith(x, y):
		i += 1
	return tones[mini(i, n - 1)]


## Ordered-dither threshold (0..1) for texel (x, y), from [constant BAYER].
static func _dith(x: int, y: int) -> float:
	return (BAYER[(y & 3) * 4 + (x & 3)] + 0.5) / 16.0


## Deterministic pseudo-random 0..1 from integer [param n].
static func _hash(n: int) -> float:
	# integer hash scrambled to 0..1, deterministic
	var h: int = (n * 374761393 + 668265263) & 0x7fffffff
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0


## Shared simplex noise (-1..1) at (x, y).
static func _nz(x: float, y: float) -> float:
	# lazy-create the shared noise on first use
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		_noise.frequency = 0.08
		_noise.seed = 9137
	return _noise.get_noise_2d(x, y)
