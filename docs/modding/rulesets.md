# Rulesets — Modding Design

**Status:** accepted by the owner, 2026-12-09
**Applies to:** The Chronicles (Godot 4.5.1, GDScript, GPL-3.0)

A **ruleset** is a folder of JSON files that defines a game's races, world,
rules and text. The game's code is the engine; a ruleset is the content.
Anyone can write a ruleset — an elven forest, a desert empire, another
continent — without touching the code.

The base ruleset, **Nusantara Purba**, is the owner's original work and the
origin of this game. Every other ruleset builds on or beside it.

## Decisions

| Topic | Decision |
|---|---|
| Engine | Godot stays. It is MIT-licensed, free, needs no account, and fits GPL-3.0. |
| Data format | JSON: editable in any text editor, readable in diffs and pull requests. |
| Code language | Identifiers and comments in English, renamed file by file as each is tidied. Player-facing text stays Indonesian in `text/id.json`. |
| What a ruleset may change | Everything: races & characters, world, game rules, text & dialogue. |
| Art | Still drawn by code. A ruleset picks existing drawing recipes and sets their parameters (colours, sizes, proportions); it ships no image files. |
| Credit | The game always shows "Berdasarkan The Chronicles oleh [owner]" in the main menu and credits. The text lives in code, not in JSON, so no ruleset can remove it. |

## Folder layout

```
res://rulesets/nusantara_purba/   base ruleset, shipped with the game
  ruleset.json   identity
  races.json     races and characters
  cultures.json  cultures: where they live, their faiths, their names
  religions.json tenets and religions
  world.json     world generation
  rules.json     eras, tech, crafting, buildings, affection
  jobs.json      jobs a village offers (optional)
  text/id.json   player-facing text and dialogue (more languages: text/<lang>.json)

user://rulesets/<id>/             rulesets installed by players, same layout
```

## ruleset.json

```json
{
  "id": "hutan_elf",
  "name": "Hutan Elf",
  "version": "1.0.0",
  "authors": ["..."],
  "license": "GPL-3.0-or-later",
  "base": "nusantara_purba",
  "game_version": ">=1.4.0",
  "description": "..."
}
```

- `base` (optional): inherit every file from another ruleset, then override.
  Objects merge by key; lists of entries with an `id` merge by `id`; an entry
  with `"remove": true` deletes the inherited one. Without `base`, every file
  must be complete.
- `id` is lowercase `a-z0-9_`, unique; it is stored in saves.

## races.json

One entry per race; the first is the default. Base values: `rulesets/nusantara_purba/races.json`.

```json
{
  "races": [{
    "id": "elf",
    "name": "Elf",
    "desc": "...",
    "ears": "pointed",
    "npc_weight": 1,
    "skin":  [{"id": "gading_bulan", "name": "Gading Bulan", "hex": "#f3e2cf"}],
    "hair":  [{"id": "perak_bulan", "name": "Perak Bulan", "hex": "#d9dde6"}],
    "hair_styles": [{"id": "terurai_panjang", "name": "Terurai Panjang", "style": 0}],
    "faces": [{"id": "tenang", "name": "Tenang", "face": 0}],
    "outfits": [{"id": "jubah_lumut", "name": "Jubah Lumut", "chief": ["#4f7a3a", "#2c4a22", "#7aa65a"],
                 "npc": ["#5a7d45", "#34502a", "#86aa68"]}],
    "names": {"male": ["Ilvaren"], "female": ["Lyria"]},
    "traits": ["Pemanah Jitu"]
  }]
}
```

- `ears`: `round` or `pointed`.
- `hair[].age_min` (optional): a hair colour only people this old or older get, such as
  grey; children never inherit it.
- `hair_styles[].style` (0-4) and `faces[].face` (0-3): the drawing recipes the race offers.
- `outfits[].chief` / `npc`: `[mid, dark, light]` colours; later eras tint them.
- `npc_weight`: how often villagers and villages get this race when a ruleset has several.
- Every skin, hair, hair style, face and outfit entry has an `"id"` (lower-case letters,
  digits, `_`), unique within its list. Saves store looks by these ids
  (`{"race": "elf", "skin": "gading_bulan", ...}`), so a mod may reorder or add entries
  without changing existing characters; an id a mod removes falls back to the race's
  first entry. Because the lists have ids, a mod that overrides a race merges them by id
  like any other list: it can add one colour without repeating the others.
  See [world-file.md](world-file.md).
- Not yet: body proportions (height, limb length). The character rig has a fixed canvas;
  this comes with a later renderer step.
- Sample: `rulesets/hutan_elf/` replaces the human race with elves and inherits the rest.
  Start it with `godot --path . -- --ruleset=hutan_elf` until the menu has a ruleset picker.

## cultures.json

Where peoples live and what they are called. Every village of the world belongs to one
culture and follows one religion; both follow from the world seed and the village's
place, so they are never saved.

```json
{"cultures": [
  {
    "id": "ombak_biru",
    "name": "Kaum Ombak Biru",
    "desc": "Pelaut dan penangkap ikan di pesisir.",
    "type": "naval",
    "biomes": ["Pesisir Pantai", "Kepulauan"],
    "hearths": 4,
    "expansionism": 2,
    "races": ["manusia"],
    "religions": [{"id": "penghormat_laut", "weight": 4}, {"id": "pemuja_leluhur", "weight": 1}],
    "names": {"male": ["Bahar", "Arung"], "female": ["Mutiara", "Nila"]},
    "village_names": {"prefixes": ["Tanjung", "Muara"], "suffixes": ["Biru", "Camar"]}
  }
]}
```

- `type`: `generic`, `naval`, `lake`, `river`, `highland`, `hunting` or `nomadic`
  (after Azgaar's Fantasy Map Generator; see CREDITS.md).
- `hearths`: how many places in the world the culture began. They are scattered by the
  world seed; a village belongs to the culture whose hearth pulls it most.
- `biomes`: biome names (or parts of them, such as `Sungai`) where the culture pulls 3×
  harder. `expansionism`: each point adds a quarter to its pull (0 stays close to home).
- `races`: the races its villages are drawn from; empty or missing means any race.
- `religions`: the faiths its villages follow, by weight.
- `village_names`: a village is `prefix suffix` ("Tanjung Biru"); a suffix written in
  lowercase joins the prefix as one word ("Lir" + "andor" = "Lirandor").

## religions.json

```json
{
  "tenets": [
    {"id": "perang", "name": "Perang", "desc": "...", "opposes": "damai"}
  ],
  "religions": [
    {
      "id": "pemuja_leluhur", "name": "Pemuja Leluhur", "desc": "...",
      "type": "folk", "form": "ancestor_worship",
      "spirit": "Para Leluhur", "deities": ["Nini Wangi", "Aki Tuah"],
      "tenets": ["kekerabatan", "damai"], "expansionism": 0
    }
  ]
}
```

- `type`: `folk`, `organized`, `cult` or `heresy`. `form`: `animism`,
  `ancestor_worship`, `nature_worship`, `totemism`, `shamanism`, `polytheism`,
  `monotheism`, `dualism`, `pantheism` or `philosophy`.
- A religion cannot hold two tenets that oppose each other.
- Tenets and `expansionism` are read by later steps (spread, conversion, opinions).

Both lists merge by `id` like races: a mod adds a culture by id, changes one, or removes
it with `{"id": "...", "remove": true}` (see `rulesets/hutan_elf/`).

## world.json

```json
{
  "size_tiles": 32000,
  "land_fraction": 0.38,
  "biomes": [{
    "id": "rainforest",
    "name_key": "biome.rainforest",
    "climate": { "temp": [0.7, 1.0], "wet": [0.7, 1.0] },
    "ground": { "pattern": "jungle", "colors": ["#...", "#..."] },
    "flora":  [{ "recipe": "tree_broadleaf", "weight": 6, "colors": {} }],
    "fauna":  [{ "id": "babi_hutan", "weight": 2 }],
    "resources": [{ "id": "kayu", "chance": 0.06 }]
  }],
  "fauna": [{ "id": "babi_hutan", "recipe": "boar", "hp": 30, "colors": {} }]
}
```

- `ground.pattern`, `flora[].recipe`, `fauna[].recipe`: ids of drawing recipes
  in the art code. Adding a new recipe is a code contribution.

## rules.json

Eras, tech tree, crafting recipes, buildings and their costs, starting
resources — today's `ERAS`, `TECH_TREE` and `CRAFTING_RECIPES` tables in
`autoload/survival_tech_system.gd`, moved as they are.

Each era may name a `settlement` style: `camp`, `village`, `town` or `city`. The
main menu draws the last save's home in that style (`scenes/ui/TitleScene.gd`); an
era without one uses the style at its own position in that list.

### affection (optional)

How much people like the player, how it starts and how it moves
(`scenes/world/PlayerAffection.gd`, design/social-ladder.md piece 3). Every key is
an optional number; a missing key takes the value in `PlayerAffection.DEFAULTS`, and an
unknown key is a load error.

| Key | Meaning |
|---|---|
| `family_start` | Start for the player's parents and siblings (0..100) |
| `home_start`, `home_spread` | Start for a neighbour in the home village, plus 0..spread per person |
| `family_friend_bonus` | Added when that neighbour's bond to a family member is at least `close_bond` |
| `foreign_base`, `foreign_from_village` | Start for someone of another village: base + village relation (-100..100) x factor |
| `hit_victim`, `hit_witness` | Lost by the one the player starts a fight with, and by each onlooker |
| `kill_per_bond` | A killing costs each person bond x this when their bond to the dead is at least `close_bond` (kin count as 90); they hold a grudge |
| `kill_witness` | Lost by each onlooker of a killing (at least this much) |
| `kill_village_relation` | Lost from the dead one's village relation |
| `heal_patient`, `heal_close` | Gained by the one the player heals, and by each person close to them |
| `close_bond` | Bond (0..100) that counts as close |
| `witness_radius` | How far an onlooker sees (px) |
| `refuse_below` | Under this, a person will not talk with the player |
| `revenge_below`, `revenge_sight` | A person with a grudge and affection under this attacks the player seen within this distance (px) |

## jobs.json (optional)

The jobs a village offers (design/social-ladder.md piece 2). `jobs` is a list:

| Field | Meaning |
|---|---|
| `id`, `name`, `desc` | Id, name shown, one-line description |
| `era_min` | First era index the job is offered in |
| `quota` | Resources owed to the village each month (`{"makanan": 12}`) |
| `pay` | What the village pays when the quota is met |
| `skill` | `{"resource", "source"}`: what the job trains (`source` is `pungut` or `buru`) |

`settings` holds: `min_relation` (village relation needed to be hired),
`misses_to_dismiss`, `relation_paid`, `relation_quit`, `relation_dismissed`,
`skill_months_per_level`, `skill_bonus_per_level` and `skill_levels` (titles per level).

## text/<lang>.json

A flat map from key to string, plus dialogue lines grouped by situation:

```json
{
  "race.manusia": "Manusia",
  "era.0": "Zaman Batu Tua",
  "dialogue": { "greet": ["...", "..."] }
}
```

A missing key falls back to the base ruleset, then shows the key itself.

## Loading

- A `Rulesets` autoload lists `res://rulesets/` and `user://rulesets/`, reads
  each `ruleset.json`, resolves `base`, validates every file, and serves the
  active ruleset's data to the game.
- The main menu picks the ruleset for a new world.
- A ruleset with errors is not loadable: the menu lists its errors
  (file, path, problem) and the base ruleset stays selected.
- A save stores the ruleset `id` and `version`; it loads only with that
  ruleset installed. A different major version warns before loading.

## Limits

- No scripts in rulesets: JSON only, so a ruleset cannot run code.
- `forbidden.md` applies to everything in this repository, the base ruleset
  included. The code adds no feature, recipe or hook for those items.

## Work order

1. **Loader + rules:** `Rulesets` autoload, `ruleset.json`, `rules.json`
   (eras, tech, crafting, buildings). *(done)*
2. **Races:** character renderer reads `races.json`; sample `hutan_elf`
   ruleset (pointed ears, own palettes, styles and names) proves it. *(done)*
3. **World:** biomes, ground, flora, fauna from `world.json`.
4. **Text:** player-facing strings and dialogue into `text/id.json`.

Each step splits and renames the files it touches; for example
`autoload/PixelArtFactory.gd` becomes `art/characters`, `art/flora`,
`art/terrain`, `art/buildings`, `art/fauna`, `art/icons`. After step 4: main
menu redesign with ruleset and race pickers, then profile-led optimisation.
