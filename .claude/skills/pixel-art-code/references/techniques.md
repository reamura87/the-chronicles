# Pixel art from code: the technique set

The working example of everything here is `scenes/ui/TitleArt.gd` (the title backdrop,
2026-12-13). Read the function named in each section there before writing a new one;
copy and adapt rather than reinvent. The snippets below are trimmed from it.

## Canvas

```gdscript
const W: int = 428
const H: int = 240
var buf := PackedColorArray()        # W * H colours, row by row
func _put(x: int, y: int, c: Color) -> void:
	if x >= 0 and x < W and y >= 0 and y < H:
		buf[y * W + x] = c
```

Convert once at the end: build a `PackedByteArray` of RGB8 and call
`Image.create_from_data(W, H, false, Image.FORMAT_RGB8, bytes)`. Show it with a
`TextureRect` (`texture_filter = NEAREST`, `stretch_mode = KEEP_ASPECT_COVERED`), or
`img.resize(W * 3, H * 3, Image.INTERPOLATE_NEAREST)` for a probe.

Painting a 428x240 picture takes about 0.6 s in GDScript. In a running game, paint on
`WorkerThreadPool` and cache the PNG in `user://cache/` keyed by the inputs plus a
`VERSION` constant (bump it whenever the art changes). See `TitleScene.show_scene()`.

## Ramps and dither

```gdscript
const BAYER: Array[float] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
func _dith(x: int, y: int) -> float:
	return (BAYER[(y & 3) * 4 + (x & 3)] + 0.5) / 16.0

## Tone t (0..1) from a dark-to-light ramp; dither only in a narrow band at each step.
func _ramp(tones: Array, t: float, x: int, y: int, sharp: float = 2.6) -> Color:
	var n: int = tones.size() - 1
	var f: float = clampf(t, 0.0, 0.9999) * n
	var i: int = int(f)
	var frac: float = clampf((f - i - 0.5) * sharp + 0.5, 0.0, 1.0)
	if i < n and frac > _dith(x, y):
		return tones[i + 1]
	return tones[i]
```

- `sharp` 2.5-3.5 for solid objects, 7-12 for skies (clean bands, little dither).
- Ramps of 4-6 tones per material, hue-shifted (darks toward blue/purple, lights toward
  yellow). Skies get 8-11 tones.
- Never blend with `lerp` for shading on objects: pick ramp tones. `lerp` is only for haze
  and grading, which are meant to be soft.

## Light

One `LIGHT := Vector3(-0.62, -0.62, 0.48)` (from upper left, toward the viewer). For a
roughly round mass, treat each pixel as a point on a sphere and take the dot product:

```gdscript
var nz: float = sqrt(maxf(0.0, 1.0 - dist * dist))
var lam: float = dx * LIGHT.x + dy * LIGHT.y + nz * LIGHT.z
var t: float = 0.5 + 0.55 * lam + bias + tex * fine.get_noise_2d(x * f, y * f)
```

Flat faces: lit face (facing left or up) high `t`, side face mid, underside and the strip
under eaves low. Cast shadows go down-right (`_ground_shadow`), drawn as a dithered
darkening toward the palette's shadow colour (`_shade`), plus a 1-2 px contact shadow
where anything touches the ground.

## Organic masses: clumps

`_clump(cx, cy, r, tones, rough, tex, bias, haze, sx, flat_below, tex_freq)` draws one
lumpy, lit, textured blob with a noisy edge and a dark rim on the shadow side. Everything
soft is **many** of them:

- Tree crown: 5-7 clumps for a distant tree, 60+ for a framing tree; back ones first with
  negative `bias` (darker), front-left ones last with positive `bias`.
- Bush: 3-4 clumps, `flat_below` at the ground line so it sits on it.
- Cloud: clumps in a row, flat bottom, cloud ramp, light from the sun side.
- Rock: 1-2 clumps with the rock ramp, `sx` 1.3, low `rough`.
- Conifer bough: a run of small clumps (r 2-3.5) that droops and thins to the tip.

A single clump alone always reads as a circle. Overlap them.

## Mountains (`_range`)

Peaks list, each with 0-2 lower shoulder peaks beside it. For each column the front-most
peak owns it. Inside, a ridge line runs down from the peak and wanders with noise; left of
it is the lit face (high `t`), right is shade. Gullies follow the fall line (down-left on
the lit face, down-right on the shade) as darker streaks. Snow above a ragged line, thicker
on the lit face. Haze increases toward the foot.

## Hard surfaces

- **Thatch:** column by column, strands from noise stretched vertically, a darker line
  every 3-4 px for layers, ragged dark fringe at the eave, lit near the ridge.
- **Tile:** rows of 4 px; top row of each lighter, bottom row darker; offset every other
  row; a dark seam every 4 px across.
- **Brick / stone:** courses with offset joints, joints a tone darker, top edge of each
  course a tone lighter, a few chipped or darker stones.
- **Wood:** planks with a dark seam, grain from noise stretched along the plank.
- **Openings:** dark interior, lit frame on top and left, sill shadow below.
- **Posts and stilts:** 2 px, lit left, dark right, shadow under the floor.

## People at small sizes

About 12 px tall in a 240 px backdrop: 3 px legs, 3 px wrap or tunic, 3 px torso with 1 px
arms, 3 px head with hair on top. Skin ramp lit left. Clothing from the era and climate
(bare chest and wrap in the tropics, hide over the whole body in cold lands). A 4 px
shadow down-right. Place them doing something: by the fire, on the path, at the work.

## Ground and field

- Ground tone from two noise frequencies, plus darker patches (worn grass), darker toward
  the viewer.
- A dirt path that bends toward the subject, wider at the front.
- Scatter bushes, stones and small trees, never on the path, never on the subject.
- A foreground frame: a big tree or rock on one side, dark bushes and tall grass blades
  along the bottom edge.

## Light and air pass (last)

- Warm wash near the sun, stepped with dither (no smooth gradients).
- Grade: lights a little warmer, darks a little cooler.
- Vignette at the corners.
- A dark, calm area where UI text sits (better as a UI overlay than baked in, so the
  picture can be reused).

## Pitfalls seen so far

- Per-column noise in a slope term makes vertical stripes. Shade by faces, not by a
  per-column derivative.
- Thin regular repeats (branches every N px, posts every N px) read as combs or fences.
  Randomise spacing and size.
- Trunks under a distant tree row become a picket fence. Hide trunks when hazed.
- A sun glow that is a circle reads as a hill. Stretch it sideways.
- A busy picture under menu text: shade it in the UI, and check in the real scene.
