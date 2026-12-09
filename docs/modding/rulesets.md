# Rulesets — Modding Design

**Status:** accepted by the owner, 2026-12-09
**Applies to:** Chronicle of Dynasties (Godot 4.5.1, GDScript, GPL-3.0)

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
| Credit | The game always shows "Berdasarkan Chronicle of Dynasties oleh [owner]" in the main menu and credits. The text lives in code, not in JSON, so no ruleset can remove it. |

## Folder layout

```
res://rulesets/nusantara_purba/   base ruleset, shipped with the game
  ruleset.json   identity
  races.json     races and characters
  world.json     world generation
  rules.json     eras, tech, crafting, buildings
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

One entry per race. Values shown are the base ruleset's current constants.

```json
{
  "races": [{
    "id": "manusia",
    "name_key": "race.manusia",
    "body": { "height": 1.0, "thigh": 10.7, "shin": 10.5, "hip_y": 35.6, "head": 1.0 },
    "ears": "round",
    "skin_palette": ["#f2c29b", "#d99b6c", "#a86b43", "#6e4228", "#fae0c8"],
    "hair_palette": ["#1f1916", "#54331d", "#d4a437", "#9e331e", "#e2e8f0"],
    "hair_styles": ["jabrik_rimba", "..."],
    "faces": ["ramah_tenang", "..."],
    "outfits": { "0": [["#c27038", "#7c3f16", "#e39259"]] },
    "names": { "male": ["Raka", "Bima"], "female": ["Sari", "Tara"] },
    "traits": ["Pekerja Keras", "Pemburu Ulung"]
  }]
}
```

- `ears`: one of the shapes the renderer draws (`round`, `pointed`, `long`).
- `hair_styles`, `faces`: ids of recipes in the character renderer.
- `outfits`: per era index, a list of `[mid, dark, light]` colour triples.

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
   (eras, tech, crafting, buildings).
2. **Races:** character renderer reads `races.json`; sample `hutan_elf`
   ruleset (pointed ears, taller body, own palettes and names) proves it.
3. **World:** biomes, ground, flora, fauna from `world.json`.
4. **Text:** player-facing strings and dialogue into `text/id.json`.

Each step splits and renames the files it touches; for example
`autoload/PixelArtFactory.gd` becomes `art/characters`, `art/flora`,
`art/terrain`, `art/buildings`, `art/fauna`, `art/icons`. After step 4: main
menu redesign with ruleset and race pickers, then profile-led optimisation.
