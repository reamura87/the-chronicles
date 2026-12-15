extends PixelArtProps
class_name PixelArtIcons
## Ikon 32x32 untuk tech tree (satu fungsi _icon_* per teknologi) dan ikon resep crafting
## (bentuk dari jenis item, warna dari bahan). Dipakai TechTreeScreen.gd, CraftingTechUI.gd, HUD.
## Tambahkan di sini: ikon tech baru (fungsi _icon_<id> + id di TECH_ICON_IDS + satu baris di
## _build_tech_icon), atau jenis item resep baru (cabang baru di _draw_item_icon).

# ---------- Technology icons (32x32, procedural, cached per id) ----------
## Logical size (px) of a tech-tree icon; the texture is drawn at ART_SCALE and shown at this size.
const TECH_ICON_SIZE: int = 32
## Tech ids that have a hand-drawn icon; any other id gets the neutral "?" icon.
const TECH_ICON_IDS: Array[String] = [
	"stone_tools", "division_of_labor", "early_construction", "primitive_weapons",
	"stone_sharpening", "village_logistics", "stilt_architecture", "stone_foundations", "sharpened_spears",
	"bronze_metallurgy", "obsidian_craft", "expert_felling", "iron_smelting", "bronze_weapons", "joglo_architecture",
	"iron_forging", "iron_weapons", "fortification"
]

## 32x32 pixel-art icon for one technology, drawn procedurally and cached per id. An unknown [param tech_id]
## returns a neutral "?" icon (never an empty texture). Called by TechTreeScreen.gd and CraftingTechUI.gd.
func get_tech_icon(tech_id: String) -> ImageTexture:
	var key: String = "tech_icon:" + (tech_id if tech_id in TECH_ICON_IDS else "_fallback")
	if _cache.has(key):
		return _cache[key]
	# Drawn at ART_SCALE, shown at TECH_ICON_SIZE
	var tex: ImageTexture = _draw_hd(func() -> ImageTexture: return _build_tech_icon(tech_id))
	_cache[key] = tex
	return tex

## Draws one tech icon at the current art scale (see get_tech_icon; shown at TECH_ICON_SIZE).
func _build_tech_icon(tech_id: String) -> ImageTexture:
	var k := _make_canvas(TECH_ICON_SIZE, TECH_ICON_SIZE)
	var img: Image = k["img"]
	# One drawer per tech id; unknown ids get the neutral icon
	match tech_id:
		"stone_tools": _icon_stone_tools(img)
		"division_of_labor": _icon_division_of_labor(img)
		"early_construction": _icon_early_construction(img)
		"primitive_weapons": _icon_primitive_weapons(img)
		"stone_sharpening": _icon_stone_sharpening(img)
		"village_logistics": _icon_village_logistics(img)
		"stilt_architecture": _icon_stilt_architecture(img)
		"stone_foundations": _icon_stone_foundations(img)
		"sharpened_spears": _icon_sharpened_spears(img)
		"bronze_metallurgy": _icon_bronze_metallurgy(img)
		"obsidian_craft": _icon_obsidian_craft(img)
		"expert_felling": _icon_expert_felling(img)
		"iron_smelting": _icon_iron_smelting(img)
		"bronze_weapons": _icon_bronze_weapons(img)
		"joglo_architecture": _icon_joglo_architecture(img)
		"iron_forging": _icon_iron_forging(img)
		"iron_weapons": _icon_iron_weapons(img)
		"fortification": _icon_fortification(img)
		_: _icon_tech_neutral(img)
	# Shade and outline like every other sprite
	_apply_selout(img)
	return ImageTexture.create_from_image(img)

## Simple person (head + body) for the division-of-labour icon.
func _ik_person(img: Image, cx: float, cy: float, outfit: Color, skin: Color, hair: Color) -> void:
	var middle: int = int(cx)
	_ik_rect(img, middle - 3, int(cy) + 5, 3, 5, skin.darkened(0.25))
	_ik_rect(img, middle + 1, int(cy) + 5, 3, 5, skin.darkened(0.25))
	var body_col: Array[Vector2] = [Vector2(cx - 4, cy - 2), Vector2(cx + 4, cy - 2), Vector2(cx + 5, cy + 6), Vector2(cx - 5, cy + 6)]
	_poly(img, body_col, outfit)
	_oval(img, cx, cy - 5.5, 3.2, 3.4, skin)
	_oval(img, cx, cy - 7.2, 3.3, 2.0, hair)

## Trapezoid metal bar (bronze icons).
func _ik_trunk(img: Image, x: int, y: int, w: int, h: int, c_top: Color, c_mid: Color, c_dark: Color) -> void:
	var pts: Array[Vector2] = [Vector2(x + 2, y), Vector2(x + w - 2, y), Vector2(x + w, y + h), Vector2(x, y + h)]
	_poly(img, pts, c_mid)
	_ik_rect(img, x + 2, y, w - 4, 2, c_top)
	_ik_rect(img, x, y + h - 1, w + 1, 1, c_dark)

## Tech icon "stone_tools" (stone tools).
func _icon_stone_tools(img: Image) -> void:
	var wd := Color("#8a5229")
	_tapered_limb(img, Vector2(6, 27), Vector2(21, 11), 1.8, 1.8, wd, Color("#55301a"), Color("#b97c46"))
	var head: Array[Vector2] = [Vector2(15, 5), Vector2(26, 3), Vector2(30, 11), Vector2(23, 16), Vector2(17, 12)]
	_poly(img, head, Color("#454e59"))
	var head2: Array[Vector2] = [Vector2(16.5, 6), Vector2(25, 4.5), Vector2(28, 10.5), Vector2(22.5, 14), Vector2(18.5, 11)]
	_poly(img, head2, Color("#6c7886"))
	_ik_pts(img, [Vector2(18, 6), Vector2(20, 5), Vector2(22, 5), Vector2(24, 5)], Color("#b9c6d6"))
	var rope := Color("#e0c78e")
	_ik_rect(img, 18, 12, 5, 1, rope)
	_ik_rect(img, 17, 14, 5, 1, rope)

## Tech icon "division_of_labor" (division of labour: several people).
func _icon_division_of_labor(img: Image) -> void:
	_ik_person(img, 16, 12, Color("#2b5da3"), Color("#e8b48a"), Color("#2c2933"))
	_ik_person(img, 8, 20, Color("#d97a2b"), Color("#cc8e60"), Color("#6e4936"))
	_ik_person(img, 24, 20, Color("#388a48"), Color("#f7d3ae"), Color("#8a4822"))

## Tech icon "early_construction" (early construction).
func _icon_early_construction(img: Image) -> void:
	var bark := Color("#874d27")
	var dark := Color("#4a2812")
	var hi := Color("#b57a45")
	for i in range(4):
		var y: float = 8.0 + float(i) * 5.5
		var x0: float = 3.0 if i % 2 == 0 else 6.0
		var x1: float = 27.0 if i % 2 == 0 else 29.0
		_tapered_limb(img, Vector2(x0 + 2.5, y), Vector2(x1 - 2.5, y), 2.7, 2.7, bark, dark, hi)
		_oval(img, x0 + 2.5, y, 2.4, 2.7, Color("#d49659"))
		_oval(img, x0 + 2.5, y, 1.2, 1.4, Color("#f2c48d"))
	_ik_rect(img, 27, 5, 2, 4, dark)

## Tech icon "primitive_weapons" (primitive weapons).
func _icon_primitive_weapons(img: Image) -> void:
	var wd := Color("#8a5229")
	var wdk := Color("#55301a")
	var wh := Color("#b97c46")
	_tapered_limb(img, Vector2(5, 28), Vector2(24, 7), 1.3, 1.3, wd, wdk, wh)
	var tip: Array[Vector2] = [Vector2(21.5, 6), Vector2(25.5, 9.5), Vector2(29, 1.5)]
	_poly(img, tip, Color("#aab7c7"))
	_tapered_limb(img, Vector2(27, 28), Vector2(11, 12), 1.2, 2.6, Color("#9a5f33"), wdk, wh)
	_oval(img, 9.5, 10, 4.6, 4.2, Color("#454e59"))
	_oval(img, 9, 9.3, 3.6, 3.2, Color("#687482"))
	_oval(img, 8, 8.3, 1.6, 1.2, Color("#b9c6d6"))

## Tech icon "stone_sharpening" (stone sharpening).
func _icon_stone_sharpening(img: Image) -> void:
	_oval(img, 16, 23, 13, 5, Color("#252a30"))
	_oval(img, 16, 21.5, 13, 5, Color("#454e59"))
	_oval(img, 16, 20.5, 11, 3.6, Color("#919fb0"))
	var blade: Array[Vector2] = [Vector2(8, 18), Vector2(20, 9), Vector2(25, 13), Vector2(16, 20)]
	_poly(img, blade, Color("#687482"))
	var blade2: Array[Vector2] = [Vector2(10, 17.5), Vector2(20, 10.5), Vector2(22.5, 12.5), Vector2(15, 18.5)]
	_poly(img, blade2, Color("#d3dde9"))
	var spark := Color("#fff3b0")
	for c in [Vector2(26, 6), Vector2(6, 8)]:
		_ik_pts(img, [c, c + Vector2(1, 0), c + Vector2(-1, 0), c + Vector2(0, 1), c + Vector2(0, -1)], spark)
	_ik_pts(img, [Vector2(23, 4), Vector2(9, 12)], spark)

## Tech icon "village_logistics" (village logistics: jar and sack).
func _icon_village_logistics(img: Image) -> void:
	# Clay jar
	_oval(img, 12, 20, 9, 9, Color("#6e3a1e"))
	_oval(img, 11.5, 19.5, 8, 8, Color("#a05a2c"))
	_oval(img, 9.5, 17, 3, 3.5, Color("#c98550"))
	_ik_rect(img, 8, 8, 8, 4, Color("#a05a2c"))
	_oval(img, 12, 8, 6, 2.2, Color("#6e3a1e"))
	_oval(img, 12, 8, 4.6, 1.5, Color("#e3b94d"))
	_ik_rect(img, 7, 14, 10, 1, Color("#6e3a1e"))
	# Grain sack
	_oval(img, 24, 23, 6, 6, Color("#8c7347"))
	_oval(img, 23.5, 22.5, 5, 5, Color("#cdb383"))
	_ik_rect(img, 22, 16, 5, 3, Color("#cdb383"))
	_ik_rect(img, 21, 18, 7, 1, Color("#6e3a1e"))
	_ik_pts(img, [Vector2(5, 28), Vector2(7, 29), Vector2(9, 28), Vector2(27, 29)], Color("#e3b94d"))

## Tech icon "stilt_architecture" (stilt house).
func _icon_stilt_architecture(img: Image) -> void:
	for x in [8, 15, 22]:
		_ik_rect(img, x, 19, 2, 11, Color("#5a3219"))
	_ik_rect(img, 3, 28, 26, 1, Color("#3b4a2a"))
	_ik_rect(img, 6, 18, 20, 2, Color("#874d27"))
	_ik_rect(img, 8, 11, 16, 7, Color("#b57a45"))
	_ik_rect(img, 14, 12, 4, 6, Color("#3a2010"))
	var roof: Array[Vector2] = [Vector2(3, 12), Vector2(16, 2), Vector2(29, 12)]
	_poly(img, roof, Color("#c9a24a"))
	_ik_pts(img, [Vector2(9, 9), Vector2(12, 7), Vector2(20, 7), Vector2(23, 9)], Color("#8a6a22"))
	_tapered_limb(img, Vector2(3, 29), Vector2(8, 19), 0.7, 0.7, Color("#8a5229"), Color("#55301a"), Color("#b97c46"))

## Tech icon "stone_foundations" (stone foundation).
func _icon_stone_foundations(img: Image) -> void:
	_ik_rect(img, 2, 4, 28, 24, Color("#2a2f37"))
	var row: Array = [
		[4, [[2, 13], [16, 14]]],
		[12, [[2, 7], [10, 12], [23, 7]]],
		[20, [[2, 10], [13, 8], [22, 8]]]
	]
	for b in row:
		var y: int = int(b[0])
		for blk in b[1]:
			var x: int = int(blk[0])
			var w: int = int(blk[1])
			_ik_rect(img, x, y, w, 7, Color("#687482"))
			_ik_rect(img, x, y, w, 2, Color("#9aa8ba"))
			_ik_rect(img, x, y + 6, w, 1, Color("#454e59"))
	_ik_rect(img, 2, 27, 28, 1, Color("#454e59"))

## Tech icon "sharpened_spears" (sharpened spear).
func _icon_sharpened_spears(img: Image) -> void:
	_tapered_limb(img, Vector2(9, 29), Vector2(16, 11), 1.3, 1.3, Color("#8a5229"), Color("#55301a"), Color("#b97c46"))
	var leaf: Array[Vector2] = [Vector2(17, 1), Vector2(21.5, 8), Vector2(16.5, 14), Vector2(11.5, 8)]
	_poly(img, leaf, Color("#687482"))
	var leaf2: Array[Vector2] = [Vector2(17, 3), Vector2(19.5, 8), Vector2(16.5, 12), Vector2(14, 8)]
	_poly(img, leaf2, Color("#c3cfdd"))
	_ik_rect(img, 15, 14, 3, 1, Color("#e0c78e"))
	_ik_rect(img, 15, 16, 3, 1, Color("#e0c78e"))
	# wooden bow and its string
	for i in range(0, 25):
		var t: float = float(i) / 24.0
		var ang: float = lerpf(-1.25, 1.25, t)
		_set_px(img, int(round(23.0 + 6.0 * cos(ang))), int(round(16.0 + 11.0 * sin(ang))), Color("#9a5f33"))
		_set_px(img, int(round(24.0 + 6.0 * cos(ang))), int(round(16.0 + 11.0 * sin(ang))), Color("#6a3d1e"))
	for yy in range(5, 28):
		_set_px(img, 25, yy, Color("#e8e0c8"))

## Tech icon "bronze_metallurgy" (bronze metallurgy: bars and molten metal).
func _icon_bronze_metallurgy(img: Image) -> void:
	var top := Color("#f0b062")
	var mid := Color("#d47e35")
	var dark := Color("#8a4c18")
	_ik_trunk(img, 3, 19, 13, 8, top, mid, dark)
	_ik_trunk(img, 16, 19, 13, 8, top, mid, dark)
	_ik_trunk(img, 9, 11, 14, 8, top, mid, dark)
	# molten metal drops and sparks
	_oval(img, 16, 5.5, 1.6, 2.2, Color("#ffb347"))
	_set_px(img, 16, 3, Color("#fff3b0"))
	_ik_pts(img, [Vector2(7, 8), Vector2(25, 7), Vector2(5, 14)], Color("#ffd27a"))

## Shiny black obsidian blade on a bone handle plus small flakes (local road).
func _icon_obsidian_craft(img: Image) -> void:
	var dark_col := Color("#14121c")
	var middle := Color("#2c2840")
	var shine := Color("#8f8fe8")
	var white := Color("#e4e6ff")
	var bone := Color("#e8dcc0")
	var bone_dark := Color("#b9a67e")
	# bone handle with lashing
	_ik_rect(img, 5, 24, 5, 3, bone)
	_ik_rect(img, 3, 27, 4, 3, bone_dark)
	_ik_rect(img, 7, 22, 4, 2, Color("#6b4423"))
	# main blade
	var blade: Array[Vector2] = [Vector2(8, 24), Vector2(13, 11), Vector2(23, 3), Vector2(20, 14), Vector2(12, 25)]
	_poly(img, blade, dark_col)
	var facet: Array[Vector2] = [Vector2(13, 11), Vector2(23, 3), Vector2(16, 14)]
	_poly(img, facet, middle)
	_ik_pts(img, [Vector2(14, 10), Vector2(16, 8), Vector2(18, 7), Vector2(20, 5), Vector2(22, 4)], shine)
	_set_px(img, 17, 8, white)
	# small flakes
	var flake: Array[Vector2] = [Vector2(23, 18), Vector2(28, 20), Vector2(26, 26), Vector2(22, 23)]
	_poly(img, flake, dark_col)
	_ik_pts(img, [Vector2(24, 19), Vector2(26, 20)], shine)
	_set_px(img, 25, 19, white)

## Tech icon "expert_felling" (lumberjack: axe stuck in a log).
func _icon_expert_felling(img: Image) -> void:
	_ik_rect(img, 7, 17, 17, 11, Color("#6b3d1d"))
	_ik_rect(img, 9, 17, 5, 11, Color("#874d27"))
	_ik_rect(img, 16, 19, 1, 8, Color("#4a2812"))
	_ik_rect(img, 20, 20, 1, 7, Color("#4a2812"))
	_oval(img, 15.5, 17, 8.5, 4, Color("#4a2812"))
	_oval(img, 15.5, 16.5, 7.5, 3.3, Color("#d49659"))
	_oval(img, 15.5, 16.5, 4.5, 1.9, Color("#f2c48d"))
	_oval(img, 15.5, 16.5, 1.8, 0.9, Color("#b57a45"))
	# embedded axe
	_tapered_limb(img, Vector2(26, 4), Vector2(18, 14), 1.3, 1.3, Color("#8a5229"), Color("#55301a"), Color("#b97c46"))
	var eye: Array[Vector2] = [Vector2(12, 8), Vector2(19, 11), Vector2(20, 18), Vector2(14, 16)]
	_poly(img, eye, Color("#d47e35"))
	_ik_pts(img, [Vector2(13, 9), Vector2(15, 10), Vector2(17, 11)], Color("#f0b062"))
	# wood chips
	_ik_pts(img, [Vector2(4, 22), Vector2(6, 25), Vector2(27, 24), Vector2(28, 21)], Color("#d49659"))

## Tech icon "iron_smelting" (iron smelting).
func _icon_iron_smelting(img: Image) -> void:
	_ik_rect(img, 20, 4, 6, 12, Color("#454e59"))
	_ik_rect(img, 21, 4, 2, 12, Color("#687482"))
	_oval(img, 23, 3, 3, 1.6, Color("#aab0b8"))
	_oval(img, 26, 1, 2, 1.2, Color("#c6cbd2"))
	_oval(img, 16, 21, 12, 10, Color("#454e59"))
	_oval(img, 15.5, 20, 10.5, 9, Color("#687482"))
	_oval(img, 12, 15, 4, 3, Color("#919fb0"))
	_ik_rect(img, 3, 22, 26, 7, Color("#454e59"))
	_ik_rect(img, 3, 22, 26, 2, Color("#687482"))
	_oval(img, 15, 24, 5, 4.5, Color("#1b1008"))
	_ik_rect(img, 10, 24, 10, 5, Color("#1b1008"))
	_oval(img, 15, 25.5, 3.6, 3.2, Color("#e2571e"))
	_oval(img, 15, 26.5, 2.0, 1.8, Color("#ffd27a"))

## Tech icon "bronze_weapons" (bronze weapons).
func _icon_bronze_weapons(img: Image) -> void:
	_oval(img, 21, 22, 8, 8, Color("#8a4c18"))
	_oval(img, 21, 22, 6.8, 6.8, Color("#d47e35"))
	_oval(img, 21, 22, 4.2, 4.2, Color("#a85f27"))
	_oval(img, 21, 22, 2.2, 2.2, Color("#f0b062"))
	_tapered_limb(img, Vector2(8, 22), Vector2(26, 4), 1.9, 0.9, Color("#e59a4a"), Color("#8a4c18"), Color("#ffd9a0"))
	_tapered_limb(img, Vector2(5, 15), Vector2(13, 23), 1.2, 1.2, Color("#a85f27"), Color("#6b3a12"), Color("#f0b062"))
	_tapered_limb(img, Vector2(8, 22), Vector2(4, 26), 1.1, 1.1, Color("#8a5229"), Color("#55301a"), Color("#b97c46"))
	_oval(img, 3.5, 27, 1.8, 1.8, Color("#d47e35"))

## Tech icon "joglo_architecture" (joglo house).
func _icon_joglo_architecture(img: Image) -> void:
	_ik_rect(img, 4, 27, 24, 2, Color("#7b8696"))
	_ik_rect(img, 6, 18, 20, 9, Color("#3a2010"))
	_ik_rect(img, 13, 19, 6, 8, Color("#d9b27a"))
	for x in [6, 12, 18, 24]:
		_ik_rect(img, x, 18, 2, 9, Color("#874d27"))
	var lower: Array[Vector2] = [Vector2(7, 10), Vector2(25, 10), Vector2(30, 18), Vector2(2, 18)]
	_poly(img, lower, Color("#9a4a2a"))
	var upper: Array[Vector2] = [Vector2(12, 3), Vector2(20, 3), Vector2(23, 10), Vector2(9, 10)]
	_poly(img, upper, Color("#b95a33"))
	_ik_rect(img, 13, 2, 6, 1, Color("#e0a35c"))
	_ik_rect(img, 8, 10, 16, 1, Color("#e0a35c"))
	_ik_rect(img, 3, 17, 26, 1, Color("#6e2f19"))

## Tech icon "iron_forging" (iron forging).
func _icon_iron_forging(img: Image) -> void:
	var base: Array[Vector2] = [Vector2(2, 15), Vector2(8, 14), Vector2(28, 14), Vector2(28, 18), Vector2(22, 19),
		Vector2(21, 23), Vector2(25, 27), Vector2(25, 30), Vector2(7, 30), Vector2(7, 27), Vector2(11, 23), Vector2(11, 19), Vector2(8, 18)]
	_poly(img, base, Color("#6b7686"))
	_ik_rect(img, 8, 14, 20, 2, Color("#b4c0d0"))
	_ik_rect(img, 7, 28, 19, 2, Color("#454e59"))
	_tapered_limb(img, Vector2(17, 10), Vector2(28, 2), 1.2, 1.2, Color("#8a5229"), Color("#55301a"), Color("#b97c46"))
	_tapered_limb(img, Vector2(12, 7), Vector2(19, 13), 2.7, 2.7, Color("#8e99a8"), Color("#4b5361"), Color("#d5dde8"))
	_ik_pts(img, [Vector2(5, 9), Vector2(8, 5), Vector2(4, 12), Vector2(11, 4)], Color("#ffb347"))
	_ik_pts(img, [Vector2(6, 7), Vector2(9, 11)], Color("#fff3b0"))

## Tech icon "iron_weapons" (iron weapons).
func _icon_iron_weapons(img: Image) -> void:
	var body_col: Array[Vector2] = [Vector2(6, 7), Vector2(12, 4), Vector2(14, 8), Vector2(18, 8), Vector2(20, 4), Vector2(26, 7),
		Vector2(26, 17), Vector2(22, 29), Vector2(10, 29), Vector2(6, 17)]
	_poly(img, body_col, Color("#4b5361"))
	var inner: Array[Vector2] = [Vector2(8, 8), Vector2(12, 6), Vector2(14, 10), Vector2(18, 10), Vector2(20, 6), Vector2(24, 8),
		Vector2(24, 16), Vector2(20, 27), Vector2(12, 27), Vector2(8, 16)]
	_poly(img, inner, Color("#8e99a8"))
	_ik_rect(img, 15, 12, 2, 15, Color("#c4cfdd"))
	_ik_pts(img, [Vector2(10, 14), Vector2(22, 14), Vector2(11, 20), Vector2(21, 20)], Color("#d5dde8"))
	_tapered_limb(img, Vector2(6, 25), Vector2(28, 3), 1.7, 0.8, Color("#c4d3e6"), Color("#6f7f96"), Color("#ffffff"))
	_tapered_limb(img, Vector2(10, 17), Vector2(17, 24), 1.2, 1.2, Color("#d9b43c"), Color("#8a6a22"), Color("#ffe68a"))
	_tapered_limb(img, Vector2(5, 26), Vector2(3, 28), 1.1, 1.1, Color("#5a3219"), Color("#3a2010"), Color("#8a5229"))

## Tech icon "fortification" (fort architecture).
func _icon_fortification(img: Image) -> void:
	_ik_rect(img, 9, 14, 14, 15, Color("#687482"))
	for x in [9, 13, 17, 21]:
		_ik_rect(img, x, 11, 2, 3, Color("#687482"))
	_ik_rect(img, 1, 8, 9, 21, Color("#7b8696"))
	_ik_rect(img, 22, 8, 9, 21, Color("#7b8696"))
	for x in [1, 4, 7]:
		_ik_rect(img, x, 5, 2, 3, Color("#7b8696"))
	for x in [22, 25, 28]:
		_ik_rect(img, x, 5, 2, 3, Color("#7b8696"))
	_ik_rect(img, 4, 13, 2, 4, Color("#1b1e27"))
	_ik_rect(img, 25, 13, 2, 4, Color("#1b1e27"))
	_ik_rect(img, 13, 20, 6, 9, Color("#2b1a0e"))
	_oval(img, 16, 20, 3, 2.4, Color("#2b1a0e"))
	_ik_rect(img, 15, 2, 1, 10, Color("#d5dde8"))
	var flag: Array[Vector2] = [Vector2(16, 2), Vector2(23, 4), Vector2(16, 7)]
	_poly(img, flag, Color("#c23a2b"))
	_ik_rect(img, 1, 28, 30, 1, Color("#454e59"))

## Fallback tech icon: a neutral shape with a "?" for unknown ids.
func _icon_tech_neutral(img: Image) -> void:
	_oval(img, 16, 16, 13, 13, Color("#3f4654"))
	_oval(img, 16, 16, 11.2, 11.2, Color("#6b7385"))
	var glyph: Array[String] = [".###.", "#...#", "....#", "..##.", "..#..", ".....", "..#.."]
	for r in range(glyph.size()):
		for c in range(glyph[r].length()):
			if glyph[r][c] == "#":
				_ik_rect(img, 11 + c * 2, 8 + r * 2, 2, 2, Color("#e5e9f0"))

# ---------- Recipe icons (32x32, procedural, cached per id) ----------
## Logo for one crafting recipe: its tool or armour shape drawn in its material's colours.
## Shape comes from the item kind at the end of the recipe id (axe, pickaxe, spear, sword, armor...),
## colours from the material at its start (stone, obsidian, bronze, iron, leather, wooden).
const ITEM_ICON_SIZE: int = 32

## Returns the cached 32x32 icon of crafting recipe [param recipe_id] (shape from the id, colors from
## the material in the id). Called by CraftingTechUI.gd and the HUD.
func get_item_icon(recipe_id: String) -> ImageTexture:
	var key: String = "item_icon:" + recipe_id
	if _cache.has(key):
		return _cache[key]
	# Drawn at ART_SCALE: shape from the recipe id, then shading and outline
	var tex: ImageTexture = _draw_hd(func() -> ImageTexture:
		var k := _make_canvas(ITEM_ICON_SIZE, ITEM_ICON_SIZE)
		var img: Image = k["img"]
		_draw_item_icon(img, recipe_id)
		_apply_selout(img)
		return ImageTexture.create_from_image(img))
	_cache[key] = tex
	return tex

## Material palette: [main, shade, highlight].
func _item_palette(recipe_id: String) -> Array[Color]:
	# Whole words of the id ("bronze_axe" -> ["bronze", "axe"]), so no material matches inside another word
	var words: PackedStringArray = recipe_id.split("_")
	if words.has("obsidian"):
		return [Color("#2d2834"), Color("#17131c"), Color("#8f7fb8")]
	if words.has("bronze"):
		return [Color("#c08a3e"), Color("#7a5520"), Color("#ffd98a")]
	if words.has("iron"):
		return [Color("#aeb6c0"), Color("#5f6772"), Color("#f1f5fa")]
	if words.has("leather"):
		return [Color("#a8743f"), Color("#6b4524"), Color("#d6a46a")]
	if words.has("stone"):
		return [Color("#7d8590"), Color("#4b525b"), Color("#c3cad2")]
	return [Color("#8a5229"), Color("#55301a"), Color("#b97c46")]   # wood

## Draws the tool or armour shape of [param recipe_id] (axe, pickaxe, stick, club, spear, bow,
## sword, clothes/armor) into [param img].
func _draw_item_icon(img: Image, recipe_id: String) -> void:
	# Colors: the material palette plus the wood tones of handles
	var pal: Array[Color] = _item_palette(recipe_id)
	var main: Color = pal[0]
	var shade: Color = pal[1]
	var hi: Color = pal[2]
	var wood := Color("#8a5229")
	var wood_dark := Color("#55301a")
	var wood_hi := Color("#b97c46")
	var head: Array[Vector2]
	# The item kind is the last word of the id ("stone_pickaxe" -> "pickaxe"), so "pickaxe" never
	# reads as "axe"
	var item_kind: String = recipe_id.get_slice("_", recipe_id.get_slice_count("_") - 1)
	# Axe: wooden haft and a faceted head
	if item_kind == "axe":
		_tapered_limb(img, Vector2(8, 28), Vector2(18, 12), 1.6, 1.6, wood, wood_dark, wood_hi)
		head = [Vector2(15, 4), Vector2(27, 3), Vector2(30, 11), Vector2(22, 15), Vector2(16, 11)]
		_poly(img, head, shade)
		var inner: Array[Vector2] = [Vector2(17, 5), Vector2(25, 4.5), Vector2(28, 10), Vector2(21.5, 13), Vector2(17.5, 10)]
		_poly(img, inner, main)
		_ik_pts(img, [Vector2(19, 6), Vector2(22, 5.5), Vector2(25, 6)], hi)
	# Pickaxe (adze): haft with the blade across it
	elif item_kind == "pickaxe":
		_tapered_limb(img, Vector2(8, 28), Vector2(18, 12), 1.6, 1.6, wood, wood_dark, wood_hi)
		head = [Vector2(4, 6), Vector2(14, 4), Vector2(18, 11), Vector2(12, 14), Vector2(4, 11)]
		_poly(img, head, shade)
		var inner2: Array[Vector2] = [Vector2(6, 7), Vector2(13, 6), Vector2(16, 11), Vector2(11, 12), Vector2(6, 10)]
		_poly(img, inner2, main)
		_ik_pts(img, [Vector2(7, 8), Vector2(10, 7)], hi)
		_ik_rect(img, 24, 3, 6, 2, shade)   # chisel on the other side
	# Stick: one long haft
	elif item_kind == "stick":
		_tapered_limb(img, Vector2(6, 27), Vector2(25, 6), 1.5, 1.5, wood, wood_dark, wood_hi)
	# Club: haft with a round head
	elif item_kind == "club":
		_tapered_limb(img, Vector2(7, 27), Vector2(18, 15), 1.7, 1.7, wood, wood_dark, wood_hi)
		_oval(img, 21, 11, 6.0, 5.0, shade)
		_oval(img, 20, 10, 4.5, 3.8, main)
		_ik_pts(img, [Vector2(18, 8), Vector2(22, 9)], hi)
	# Spear: long haft and a pointed head
	elif item_kind == "spear":
		_tapered_limb(img, Vector2(4, 28), Vector2(24, 8), 1.2, 1.0, wood, wood_dark, wood_hi)
		head = [Vector2(24, 2), Vector2(31, 8), Vector2(25, 11), Vector2(22, 7)]
		_poly(img, head, shade)
		_poly(img, [Vector2(25, 4), Vector2(29, 8), Vector2(25, 9), Vector2(24, 7)], main)
	# Bow: arc of tapered limbs plus the string
	elif item_kind == "bow":
		var arc: Array[Vector2] = []
		for i in range(13):
			var ang: float = lerpf(-1.1, 1.1, float(i) / 12.0)
			arc.append(Vector2(10.0 - cos(ang) * 6.0, 16.0 + sin(ang) * 12.0))
		for i in range(arc.size() - 1):
			_tapered_limb(img, arc[i], arc[i + 1], 1.2, 1.2, wood, wood_dark, wood_hi)
		_ik_rect(img, 7, 5, 1, 23, Color("#e0c78e"))   # bow string
	# Sword: blade, crossguard and grip
	elif item_kind == "sword":
		head = [Vector2(15, 2), Vector2(20, 2), Vector2(22, 18), Vector2(19, 21), Vector2(16, 18)]
		_poly(img, head, shade)
		_poly(img, [Vector2(16, 3), Vector2(19, 3), Vector2(20, 17), Vector2(17.5, 18)], main)
		_ik_pts(img, [Vector2(17, 4), Vector2(17, 8), Vector2(18, 12)], hi)
		_ik_rect(img, 11, 20, 14, 2, Color("#6b5a3a"))   # crossguard
		_tapered_limb(img, Vector2(17.5, 23), Vector2(17.5, 29), 1.3, 1.3, wood, wood_dark, wood_hi)
	# Clothing: tunic silhouette with a centre line and trim
	elif item_kind == "clothes" or item_kind == "armor":
		head = [Vector2(9, 6), Vector2(14, 4), Vector2(18, 4), Vector2(23, 6), Vector2(27, 12), Vector2(24, 15),
			Vector2(23, 28), Vector2(9, 28), Vector2(8, 15), Vector2(5, 12)]
		_poly(img, head, shade)
		_poly(img, [Vector2(10, 8), Vector2(14, 6), Vector2(18, 6), Vector2(22, 8), Vector2(23, 26), Vector2(9, 26)], main)
		_ik_rect(img, 15, 6, 2, 22, hi)   # centre line
		_ik_pts(img, [Vector2(11, 12), Vector2(21, 12), Vector2(11, 20), Vector2(21, 20)], hi)
