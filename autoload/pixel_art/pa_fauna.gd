extends PixelArtFlora
class_name PixelArtFauna
## Semua hewan di dunia: kelinci, ayam hutan, rusa, babi hutan, serigala, harimau gigi pedang,
## dan megafauna zaman es (mamut, singa gua, beruang gua, badak berbulu).
## Tiap hewan punya 2 frame animasi (parameter frame 0/1).
## Tambahkan di sini: hewan baru (lalu daftarkan "fauna_<nama>_1/2" di
## PixelArtFactory._get_sprite_legacy dan HD_BUILDINGS/HD_SPRITES).

# ---------- Safe fauna 1: ancient rabbit (24x20 px, small and quick) ----------
## Ancient rabbit sprite (24x20); [param frame] 0..1 is the hop animation frame. Sprites
## "fauna_rabbit_1/2", used by Fauna.gd.
func _make_fauna_rabbit(frame: int) -> ImageTexture:
	var k := _make_canvas(24, 20)
	var img: Image = k["img"]
	var bob: float = -1.0 if frame == 1 else 0.0

	var fur_dark := Color("#6b5344")
	var fur_mid := Color("#9c7e68")
	var fur_hi := Color("#cbb099")

	# White cotton tail on the left
	_oval(img, 4.5, 12.5 + bob, 2.2, 2.2, Color("#e5e7eb"))
	_set_px(img, 4, int(12 + bob), Color("#ffffff"))

	# Rounded body
	_oval(img, 10.5, 13.0 + bob, 5.2, 3.8, fur_dark)
	_oval(img, 10.5, 12.4 + bob, 4.6, 3.2, fur_mid)
	_oval(img, 10.0, 11.5 + bob, 3.2, 1.8, fur_hi)

	# Hind and front legs
	var leg_shift: float = 1.5 if frame == 1 else 0.0
	_oval(img, 7.5 - leg_shift, 16.5, 2.4, 1.6, fur_dark)
	_oval(img, 14.5 + leg_shift, 16.5, 1.8, 1.4, fur_mid)

	# Head and long ears
	_oval(img, 16.2, 10.2 + bob, 3.4, 3.0, fur_mid)
	_oval(img, 16.0, 9.5 + bob, 2.5, 2.0, fur_hi)
	_oval(img, 14.2, 5.2 + bob, 1.3, 3.4, fur_dark)
	_oval(img, 15.8, 4.8 + bob, 1.3, 3.6, fur_mid)
	_set_px(img, 16, int(5 + bob), Color("#f9a8d4"))   # Inner ear

	# Eye and nose
	_set_px(img, 17, int(10 + bob), Color("#111827"))
	_set_px(img, 19, int(11 + bob), Color("#f472b6"))

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Safe fauna 2: ancient jungle fowl (28x28 px, bright comb) ----------
## Ancient jungle fowl sprite (28x28); [param frame] is the animation frame. Sprites
## "fauna_chicken_1/2".
func _make_fauna_chicken(frame: int) -> ImageTexture:
	var k := _make_canvas(28, 28)
	var img: Image = k["img"]
	var bob: float = -1.0 if frame == 1 else 0.0

	# Slender yellow legs
	var l_off: int = -1 if frame == 1 else 1
	_set_px(img, 12 + l_off, 22, Color("#d97706"))
	_set_px(img, 12 + l_off, 23, Color("#f59e0b"))
	_set_px(img, 13 + l_off, 24, Color("#f59e0b"))
	_set_px(img, 16 - l_off, 22, Color("#d97706"))
	_set_px(img, 16 - l_off, 23, Color("#f59e0b"))
	_set_px(img, 17 - l_off, 24, Color("#f59e0b"))

	# Curved metallic green-blue tail feathers
	_oval(img, 6.5, 13.0 + bob, 3.2, 4.2, Color("#14532d"))
	_oval(img, 7.2, 12.2 + bob, 2.2, 3.0, Color("#15803d"))

	# Round body with warm plumage
	_oval(img, 13.5, 16.5 + bob, 5.6, 4.6, Color("#7c2d12"))
	_oval(img, 13.8, 15.8 + bob, 4.8, 3.8, Color("#c2410c"))
	_oval(img, 13.2, 15.6 + bob, 3.0, 2.2, Color("#ea580c"))   # Wing

	# Neck, head, red comb and beak
	_oval(img, 18.2, 11.2 + bob, 3.2, 3.4, Color("#ea580c"))
	_oval(img, 18.4, 10.2 + bob, 2.6, 2.4, Color("#f97316"))
	_oval(img, 18.0, 7.6 + bob, 2.0, 1.0, Color("#dc2626"))   # Comb: base plus 3 points
	for j in range(3):
		_oval(img, 16.8 + float(j) * 1.2, 6.4 + bob - (0.4 if j == 1 else 0.0), 0.75, 1.0, Color("#dc2626"))
	_set_px(img, 20, int(12 + bob), Color("#dc2626"))   # Wattle
	_set_px(img, 21, int(10 + bob), Color("#facc15"))   # Beak
	_set_px(img, 22, int(10 + bob), Color("#eab308"))
	_set_px(img, 19, int(9 + bob), Color("#111827"))   # Eye

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Safe fauna 3: ancient spotted deer (48x48 px, tall and antlered) ----------
## Ancient spotted deer sprite (48x48); [param frame] is the animation frame. Sprites
## "fauna_deer_1/2".
func _make_fauna_deer(frame: int) -> ImageTexture:
	var k := _make_canvas(48, 48)
	var img: Image = k["img"]
	var stride: float = 2.5 if frame == 1 else -1.5

	var coat_dark := Color("#6e3b1e")
	var coat_mid := Color("#a85d32")
	var coat_hi := Color("#cf7e4a")
	var belly := Color("#ebd0b0")

	# 4 long slender legs
	_tapered_limb(img, Vector2(15, 29), Vector2(14 - stride, 43), 2.3, 1.3, coat_dark, coat_dark, coat_mid)
	_tapered_limb(img, Vector2(18, 30), Vector2(19 + stride, 44), 2.4, 1.3, coat_mid, coat_dark, coat_hi)
	_tapered_limb(img, Vector2(29, 30), Vector2(28 - stride, 44), 2.2, 1.3, coat_dark, coat_dark, coat_mid)
	_tapered_limb(img, Vector2(32, 29), Vector2(33 + stride, 43), 2.3, 1.3, coat_mid, coat_dark, coat_hi)

	# Small white tail
	_oval(img, 11.5, 23.5, 2.0, 2.2, Color("#f3f4f6"))

	# Deer body, cream belly and white spots
	_oval(img, 23.5, 25.5, 11.0, 6.2, coat_dark)
	_oval(img, 23.5, 24.5, 10.2, 5.4, coat_mid)
	_oval(img, 23.5, 27.5, 7.5, 2.4, belly)
	for spot in [Vector2(18, 22), Vector2(22, 21), Vector2(26, 22), Vector2(20, 24), Vector2(25, 24), Vector2(29, 23)]:
		_set_px(img, int(spot.x), int(spot.y), Color("#fef3c7"))

	# Long neck and head
	_tapered_limb(img, Vector2(32, 23), Vector2(35, 14), 4.0, 2.8, coat_mid, coat_dark, coat_hi)
	_oval(img, 36.5, 13.5, 4.4, 3.2, coat_mid)
	_oval(img, 39.5, 14.5, 2.6, 2.0, belly)   # Muzzle
	_set_px(img, 41, 14, Color("#1f2937"))   # Black nose
	_set_px(img, 37, 13, Color("#111827"))   # Eye

	# Branched antlers
	var horn := Color("#e5d5b7")
	_tapered_limb(img, Vector2(34, 10), Vector2(31, 3), 1.3, 0.8, horn, Color("#9ca3af"), Color("#ffffff"))
	_tapered_limb(img, Vector2(33, 7), Vector2(36, 4), 1.0, 0.7, horn, Color("#9ca3af"), Color("#ffffff"))
	_tapered_limb(img, Vector2(32, 5), Vector2(28, 4), 1.0, 0.7, horn, Color("#9ca3af"), Color("#ffffff"))

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Hostile fauna 1: tusked wild boar (42x32 px, sturdy and aggressive) ----------
## Tusked boar sprite (42x32); [param frame] is the animation frame. Sprites "fauna_boar_1/2".
func _make_fauna_boar(frame: int) -> ImageTexture:
	var k := _make_canvas(42, 32)
	var img: Image = k["img"]
	var stride: float = 2.0 if frame == 1 else -1.5

	var fur_dark := Color("#291d18")
	var fur_mid := Color("#4a352b")
	var fur_hi := Color("#6e5143")

	# 4 short sturdy legs
	_tapered_limb(img, Vector2(12, 22), Vector2(11 - stride, 29), 2.6, 1.8, fur_dark, fur_dark, fur_mid)
	_tapered_limb(img, Vector2(16, 23), Vector2(17 + stride, 29), 2.6, 1.8, fur_mid, fur_dark, fur_hi)
	_tapered_limb(img, Vector2(27, 23), Vector2(26 - stride, 29), 2.6, 1.8, fur_dark, fur_dark, fur_mid)
	_tapered_limb(img, Vector2(31, 22), Vector2(32 + stride, 29), 2.6, 1.8, fur_mid, fur_dark, fur_hi)

	# Stocky coarse-furred body and back mane
	_oval(img, 21.0, 17.5, 11.5, 7.6, fur_dark)
	_oval(img, 21.0, 16.8, 10.6, 6.8, fur_mid)
	_oval(img, 20.0, 14.5, 8.0, 3.6, fur_hi)
	for sx in range(12, 29, 2):
		_set_px(img, sx, 9, fur_dark)
		_set_px(img, sx, 10, fur_hi)

	# Big head, flat snout and curved tusks
	_oval(img, 32.5, 17.5, 5.8, 5.2, fur_mid)
	_oval(img, 37.5, 19.0, 2.6, 2.8, Color("#9c6654"))   # Muzzle
	_set_px(img, 38, 18, Color("#1f2937"))
	_set_px(img, 33, 15, Color("#ef4444"))   # Fierce red eye

	# White tusks curving upward
	_tapered_limb(img, Vector2(35, 21), Vector2(39, 15), 1.4, 0.7, Color("#fef3c7"), Color("#d97706"), Color("#ffffff"))

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Hostile fauna 2: ancient wolf (46x34 px, fast and deadly) ----------
## Ancient wolf sprite (46x34); [param frame] is the animation frame. Sprites "fauna_wolf_1/2".
func _make_fauna_wolf(frame: int) -> ImageTexture:
	var k := _make_canvas(46, 34)
	var img: Image = k["img"]
	var stride: float = 2.8 if frame == 1 else -2.0

	var w_dark := Color("#272b33")
	var w_mid := Color("#4b5563")
	var w_hi := Color("#9ca3af")

	# Bushy tail at the back
	_tapered_limb(img, Vector2(11, 18), Vector2(3, 22 if frame == 1 else 20), 3.2, 1.6, w_mid, w_dark, w_hi)

	# 4 muscular legs
	_tapered_limb(img, Vector2(14, 22), Vector2(12 - stride, 31), 2.4, 1.4, w_dark, w_dark, w_mid)
	_tapered_limb(img, Vector2(18, 22), Vector2(20 + stride, 31), 2.4, 1.4, w_mid, w_dark, w_hi)
	_tapered_limb(img, Vector2(29, 22), Vector2(27 - stride, 31), 2.4, 1.4, w_dark, w_dark, w_mid)
	_tapered_limb(img, Vector2(33, 22), Vector2(35 + stride, 31), 2.4, 1.4, w_mid, w_dark, w_hi)

	# Lean muscular body and thick shoulder mane
	_oval(img, 23.0, 18.5, 11.2, 5.8, w_dark)
	_oval(img, 23.0, 17.8, 10.2, 5.0, w_mid)
	_oval(img, 28.5, 16.5, 5.5, 4.8, w_hi)   # Thick neck mane

	# Wolf head, pointed ears and fanged jaw
	_oval(img, 35.5, 14.5, 4.8, 3.8, w_mid)
	_oval(img, 40.2, 15.5, 3.0, 2.0, w_hi)   # Muzzle
	# Pointed ears (triangles, stay sharp at ART_SCALE)
	_poly(img, [Vector2(31.8, 12.6), Vector2(33.2, 6.8), Vector2(35.0, 12.0)] as Array[Vector2], w_dark)
	_poly(img, [Vector2(34.0, 12.2), Vector2(35.8, 6.6), Vector2(37.2, 12.0)] as Array[Vector2], w_mid)
	_set_px(img, 36, 13, Color("#facc15"))   # Glowing yellow eye
	_set_px(img, 42, 15, Color("#111827"))   # Nose
	_set_px(img, 40, 17, Color("#ffffff"))   # Sharp fang

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Hostile fauna 3: sabertooth / smilodon (56x40 px, apex predator) ----------
## Sabertooth sprite (56x40); [param frame] is the animation frame. Sprites "fauna_tiger_1/2".
func _make_fauna_tiger(frame: int) -> ImageTexture:
	var k := _make_canvas(56, 40)
	var img: Image = k["img"]
	var stride: float = 3.2 if frame == 1 else -2.2

	var t_dark := Color("#9a3412")
	var t_mid := Color("#ea580c")
	var t_hi := Color("#fb923c")
	var stripe := Color("#29170e")

	# Long tail with a dark tip
	_tapered_limb(img, Vector2(12, 20), Vector2(3, 15 if frame == 1 else 18), 2.4, 1.4, t_mid, t_dark, t_hi)

	# 4 big muscular legs
	_tapered_limb(img, Vector2(16, 25), Vector2(14 - stride, 37), 3.4, 2.2, t_dark, t_dark, t_mid)
	_tapered_limb(img, Vector2(21, 26), Vector2(23 + stride, 37), 3.4, 2.2, t_mid, t_dark, t_hi)
	_tapered_limb(img, Vector2(36, 26), Vector2(34 - stride, 37), 3.5, 2.2, t_dark, t_dark, t_mid)
	_tapered_limb(img, Vector2(41, 25), Vector2(43 + stride, 37), 3.5, 2.2, t_mid, t_dark, t_hi)

	# Long sturdy body and ancient tiger stripes
	_oval(img, 28.0, 21.5, 14.5, 7.5, t_dark)
	_oval(img, 28.0, 20.5, 13.5, 6.6, t_mid)
	_oval(img, 28.0, 24.5, 10.0, 2.6, Color("#fed7aa"))   # Light belly
	for lx in [19, 23, 27, 31, 35]:
		_tapered_limb(img, Vector2(lx, 15), Vector2(lx + 1, 21), 1.1, 0.7, stripe, stripe, stripe)

	# Big head, round ears and long saber fangs
	_oval(img, 44.5, 17.5, 6.2, 5.2, t_mid)
	_oval(img, 44.0, 16.5, 4.8, 3.8, t_hi)
	_oval(img, 49.5, 19.0, 3.2, 2.6, Color("#fed7aa"))
	_oval(img, 42.0, 12.2, 1.8, 1.8, t_dark)
	_set_px(img, 46, 16, Color("#fef08a"))   # Predator eye
	_set_px(img, 51, 18, Color("#111827"))   # Nose

	# Two long saber fangs reaching below the jaw
	_tapered_limb(img, Vector2(48, 21), Vector2(48, 27), 1.3, 0.5, Color("#f8fafc"), Color("#cbd5e1"), Color("#ffffff"))
	_tapered_limb(img, Vector2(50, 21), Vector2(50, 26), 1.2, 0.5, Color("#f8fafc"), Color("#cbd5e1"), Color("#ffffff"))

	_apply_selout(img)
	return ImageTexture.create_from_image(img)

# ---------- Ice-age megafauna (old and new stone age) ----------
## Shaggy hair hanging from the lower edge of a body oval (cx, cy, rx, ry): [param n] strands,
## long and tapering, in the ramp [param pal] (dark, mid, light); [param seed_val] keeps it fixed.
func _fur_fringe(img: Image, cx: float, cy: float, rx: float, ry: float, n: int, length: float,
		pal: Array[Color], seed_val: int) -> void:
	for i in n:
		var t: float = (float(i) + 0.5) / float(n)
		var ang: float = PI * (0.08 + 0.84 * t)
		var root := Vector2(cx + cos(ang) * rx * -1.0 + 0.0, cy + sin(ang) * ry * 0.92)
		root.x = cx - rx + 2.0 * rx * t
		var l: float = length * (0.6 + 0.6 * _hash2d(i, seed_val, 7))
		var sway: float = (_hash2d(i, seed_val, 9) - 0.5) * 3.0
		var c: Color = pal[i % 3]
		_tapered_limb(img, root, root + Vector2(sway, l), 1.5, 0.5, c, pal[0], pal[2])


## Light hair streaks over a body oval: short strokes running back and down.
func _fur_streaks(img: Image, cx: float, cy: float, rx: float, ry: float, n: int, col: Color, seed_val: int) -> void:
	for i in n:
		var x: float = cx + (_hash2d(i, seed_val, 1) - 0.5) * rx * 1.6
		var y: float = cy + (_hash2d(i, seed_val, 2) - 0.75) * ry * 1.2
		var dx: float = (x - cx) / rx
		var dy: float = (y - cy) / ry
		if dx * dx + dy * dy > 0.8:
			continue
		var c: Color = col if _hash2d(i, seed_val, 3) < 0.5 else col.darkened(0.45)
		_tapered_limb(img, Vector2(x, y), Vector2(x - 1.0, y + 2.6), 0.6, 0.3, c, c, c)


## Woolly mammoth (104x84): giant herd animal, calm until disturbed.
func _make_fauna_mammoth(frame: int) -> ImageTexture:
	var k := _make_canvas(104, 84)
	var img: Image = k["img"]
	var st: float = 3.0 if frame == 1 else -2.4
	var pal: Array[Color] = [Color("#2e1a10"), Color("#5c3820"), Color("#8f5f36")]
	var hi := Color("#b98652")
	var tusk := Color("#ede2c4")
	var tusk_d := Color("#a8956c")
	_oval(img, 52.0, 79.0, 38.0, 4.5, Color(0.05, 0.06, 0.03, 0.32))   # contact shadow
	# far legs, darker
	_tapered_limb(img, Vector2(30, 52), Vector2(29 - st, 77), 6.5, 5.4, pal[0], pal[0], pal[1])
	_tapered_limb(img, Vector2(66, 50), Vector2(67 + st, 77), 6.8, 5.6, pal[0], pal[0], pal[1])
	# body: sloping back, high domed shoulder
	_oval(img, 46.0, 46.0, 31.0, 21.0, pal[0])
	_oval(img, 46.0, 44.5, 29.5, 19.5, pal[1])
	_oval(img, 62.0, 35.0, 19.0, 17.0, pal[1])          # shoulder hump, one mass with the body
	_oval(img, 44.0, 34.0, 22.0, 7.0, pal[2])           # lit back
	_oval(img, 60.0, 25.0, 11.0, 5.0, pal[2])           # sun on the hump
	# head: dome forward of the hump
	_oval(img, 80.0, 36.0, 12.0, 13.0, pal[1])
	_oval(img, 78.0, 28.0, 8.0, 6.0, pal[2])
	_oval(img, 72.0, 38.0, 5.0, 7.0, pal[0])            # small ear
	# trunk curling down
	_tapered_limb(img, Vector2(88, 42), Vector2(91, 58), 4.6, 3.4, pal[1], pal[0], pal[2])
	_tapered_limb(img, Vector2(91, 58), Vector2(88, 72), 3.4, 2.0, pal[1], pal[0], pal[2])
	_tapered_limb(img, Vector2(88, 72), Vector2(85, 74), 2.0, 1.4, pal[0], pal[0], pal[1])
	# near legs
	_tapered_limb(img, Vector2(36, 54), Vector2(35 + st, 78), 7.0, 5.8, pal[1], pal[0], pal[2])
	_tapered_limb(img, Vector2(72, 52), Vector2(73 - st, 78), 7.2, 6.0, pal[1], pal[0], pal[2])
	_oval(img, 35.0 + st, 78.0, 6.0, 1.8, Color("#3a3530"))   # toenails
	_oval(img, 73.0 - st, 78.0, 6.2, 1.8, Color("#3a3530"))
	# long shaggy coat hanging off the belly and flanks
	_fur_fringe(img, 46.0, 50.0, 30.0, 14.0, 22, 14.0, pal, 11)
	_fur_fringe(img, 72.0, 44.0, 10.0, 10.0, 7, 12.0, pal, 12)
	_fur_streaks(img, 46.0, 42.0, 28.0, 17.0, 24, hi, 13)
	_fur_streaks(img, 62.0, 32.0, 15.0, 14.0, 9, hi, 14)
	# great curved tusks, sweeping out and up
	_tapered_limb(img, Vector2(86, 47), Vector2(94, 56), 2.6, 2.2, tusk, tusk_d, Color.WHITE)
	_tapered_limb(img, Vector2(94, 56), Vector2(101, 50), 2.2, 1.5, tusk, tusk_d, Color.WHITE)
	_tapered_limb(img, Vector2(101, 50), Vector2(100, 42), 1.5, 0.6, tusk, tusk_d, Color.WHITE)
	_set_px(img, 82, 31, Color("#120a06"))              # eye
	_set_px(img, 83, 30, Color("#e8d6b0"))
	_apply_selout(img)
	return ImageTexture.create_from_image(img)


## Cave lion (68x44): calm pale-furred hunter, almost maneless.
func _make_fauna_cave_lion(frame: int) -> ImageTexture:
	var k := _make_canvas(68, 44)
	var img: Image = k["img"]
	# Leg stride offset for the two animation frames, then the palette
	var st: float = 3.4 if frame == 1 else -2.6
	var d := Color("#7a5a32")
	var m := Color("#c19a62")
	var h := Color("#e4c690")
	var belly := Color("#efdcb6")
	# Ground shadow, tail, then the far legs
	_oval(img, 34.0, 41.5, 24.0, 2.6, Color(0.05, 0.06, 0.03, 0.30))
	_tapered_limb(img, Vector2(14, 22), Vector2(3, 17 if frame == 1 else 21), 2.2, 1.2, m, d, h)
	_oval(img, 3.0, 17.0 if frame == 1 else 21.0, 2.0, 2.0, Color("#3b2a18"))   # tail tuft
	_tapered_limb(img, Vector2(19, 28), Vector2(17 - st, 41), 3.6, 2.4, d, d, m)
	_tapered_limb(img, Vector2(46, 28), Vector2(48 + st, 41), 3.8, 2.6, d, d, m)
	# Body: dark rim, mid coat, light back and belly
	_oval(img, 32.0, 24.0, 17.0, 8.6, d)
	_oval(img, 32.0, 23.0, 16.0, 7.8, m)
	_oval(img, 30.0, 19.5, 12.0, 3.2, h)
	_oval(img, 32.0, 28.5, 12.0, 2.6, belly)
	_oval(img, 45.0, 21.0, 6.5, 7.5, m)                # shoulders
	# Near legs
	_tapered_limb(img, Vector2(24, 29), Vector2(25 + st, 41), 3.8, 2.6, m, d, h)
	_tapered_limb(img, Vector2(50, 28), Vector2(51 - st, 41), 4.0, 2.6, m, d, h)
	_oval(img, 54.0, 17.5, 7.0, 6.0, m)                # head
	_oval(img, 53.0, 15.5, 5.0, 3.6, h)
	_oval(img, 59.5, 20.0, 3.6, 2.8, belly)            # muzzle
	_oval(img, 50.5, 11.5, 2.0, 2.0, d)                # round ear
	_oval(img, 47.0, 19.0, 3.0, 5.0, Color("#a88452")) # faint ruff
	# Eye, nose
	_set_px(img, 56, 16, Color("#2a1a08"))
	_set_px(img, 57, 16, Color("#f6d36a"))
	_set_px(img, 62, 19, Color("#2a1a12"))
	# Fur streaks, then shading and outline
	_fur_streaks(img, 32.0, 22.0, 15.0, 7.0, 8, h, 21)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)


## Cave bear (70x54): humpbacked giant that guards its cave and territory.
func _make_fauna_cave_bear(frame: int) -> ImageTexture:
	var k := _make_canvas(70, 54)
	var img: Image = k["img"]
	# Leg stride offset for the two animation frames, then the palette
	var st: float = 2.4 if frame == 1 else -2.0
	var pal: Array[Color] = [Color("#24160e"), Color("#4a3020"), Color("#73503a")]
	var hi := Color("#94704f")
	# Ground shadow and the far legs
	_oval(img, 35.0, 51.0, 26.0, 3.0, Color(0.05, 0.06, 0.03, 0.32))
	_tapered_limb(img, Vector2(20, 34), Vector2(19 - st, 50), 5.4, 4.4, pal[0], pal[0], pal[1])
	_tapered_limb(img, Vector2(48, 33), Vector2(49 + st, 50), 5.6, 4.6, pal[0], pal[0], pal[1])
	# Body with the shoulder hump and lit back
	_oval(img, 32.0, 31.0, 20.0, 13.0, pal[0])
	_oval(img, 32.0, 30.0, 19.0, 12.0, pal[1])
	_oval(img, 44.0, 23.0, 11.0, 10.0, pal[1])         # shoulder hump
	_oval(img, 30.0, 23.5, 13.0, 4.6, pal[2])
	_oval(img, 43.0, 16.5, 7.0, 3.6, hi)
	# Near legs and claws
	_tapered_limb(img, Vector2(25, 36), Vector2(26 + st, 51), 5.8, 4.6, pal[1], pal[0], pal[2])
	_tapered_limb(img, Vector2(52, 34), Vector2(53 - st, 51), 6.0, 4.8, pal[1], pal[0], pal[2])
	_oval(img, 26.0 + st, 51.0, 4.6, 1.4, Color("#cfc2a8"))   # claws
	_oval(img, 53.0 - st, 51.0, 4.8, 1.4, Color("#cfc2a8"))
	# Head, muzzle and ears
	_oval(img, 57.0, 25.0, 8.5, 7.5, pal[1])           # big head
	_oval(img, 56.0, 22.0, 6.0, 4.0, pal[2])
	_oval(img, 64.0, 28.0, 4.0, 3.2, Color("#6b4c36")) # muzzle
	_oval(img, 51.5, 17.5, 2.4, 2.4, pal[0])           # ears
	_oval(img, 55.5, 16.5, 2.2, 2.2, pal[1])
	_set_px(img, 59, 23, Color("#0e0804"))
	_set_px(img, 67, 27, Color("#0e0804"))
	# Shaggy fur fringe and streaks
	_fur_fringe(img, 32.0, 36.0, 18.0, 8.0, 12, 6.0, pal, 31)
	_fur_streaks(img, 32.0, 28.0, 18.0, 11.0, 14, hi, 32)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)


## Woolly rhino (84x56): long curved horn, shaggy grey-brown coat.
func _make_fauna_woolly_rhino(frame: int) -> ImageTexture:
	var k := _make_canvas(84, 56)
	var img: Image = k["img"]
	var st: float = 2.6 if frame == 1 else -2.0
	var pal: Array[Color] = [Color("#2f2a22"), Color("#5e5444"), Color("#8c7f68")]
	var hi := Color("#b3a68a")
	var horn := Color("#d9cdb0")
	var horn_d := Color("#8a7b5c")
	_oval(img, 40.0, 53.0, 30.0, 3.0, Color(0.05, 0.06, 0.03, 0.32))
	_tapered_limb(img, Vector2(22, 36), Vector2(21 - st, 52), 5.0, 4.2, pal[0], pal[0], pal[1])
	_tapered_limb(img, Vector2(54, 36), Vector2(55 + st, 52), 5.2, 4.4, pal[0], pal[0], pal[1])
	_oval(img, 38.0, 32.0, 25.0, 13.0, pal[0])
	_oval(img, 38.0, 31.0, 24.0, 12.0, pal[1])
	_oval(img, 50.0, 24.0, 11.0, 9.0, pal[1])          # neck hump
	_oval(img, 34.0, 24.5, 17.0, 4.6, pal[2])
	_tapered_limb(img, Vector2(28, 38), Vector2(29 + st, 53), 5.4, 4.4, pal[1], pal[0], pal[2])
	_tapered_limb(img, Vector2(58, 37), Vector2(59 - st, 53), 5.6, 4.6, pal[1], pal[0], pal[2])
	_oval(img, 66.0, 34.0, 10.0, 7.0, pal[1])          # long low head
	_oval(img, 64.0, 31.0, 7.0, 3.6, pal[2])
	_oval(img, 58.0, 25.0, 2.0, 3.0, pal[0])           # ear
	_set_px(img, 66, 32, Color("#0e0b06"))
	# two horns: the great front one sweeps forward and up
	_tapered_limb(img, Vector2(73, 33), Vector2(79, 22), 3.0, 1.6, horn, horn_d, Color.WHITE)
	_tapered_limb(img, Vector2(79, 22), Vector2(82, 15), 1.6, 0.5, horn, horn_d, Color.WHITE)
	_tapered_limb(img, Vector2(68, 30), Vector2(70, 25), 1.8, 0.8, horn, horn_d, Color.WHITE)
	_fur_fringe(img, 38.0, 38.0, 23.0, 8.0, 16, 9.0, pal, 41)
	_fur_streaks(img, 38.0, 29.0, 23.0, 11.0, 16, hi, 42)
	_apply_selout(img)
	return ImageTexture.create_from_image(img)
