# World file: one world as readable JSON

Status: design, 2026-12-09. Steps are marked as they land.
Related: [rulesets.md](rulesets.md) (the definitions this file points at).

## Why

Every generated world is written as one JSON file that a person can open in an IDE or
notepad. Every person, village, dynasty, culture and religion in it has an id, and
they point at each other by id, the way Crusader Kings keeps its world. The game's code
holds no colours, names or lists of looks: a character's skin is `"skin": "light_tan"`,
and the colour behind that id lives in the ruleset.

Debugging happens in the file, not in game: start the game with `--debug-world` and the
file is written out, pretty-printed, while you play.

## Two layers

| Layer | Where | What | Who changes it |
|---|---|---|---|
| Definitions | `rulesets/<id>/*.json` | what can exist: races, skin and hair colours, hair styles, faces, outfits, cultures, religions | modders |
| World | the save (`world.json`) | what does exist in one world: these people, these villages, this history | the game, as it is played and simulated |

A world refers to definitions by their id (`"race": "human"`, `"skin": "light_tan"`).
A world's own things have world ids with a prefix and a number:

| Prefix | Thing | Example |
|---|---|---|
| `chr_` | character, living or dead | `chr_000031` |
| `vil_` | village or town | `vil_0007` |
| `dyn_` | dynasty (family line) | `dyn_0012` |
| `cul_` | a culture as it lives in this world (points at a culture definition) | `cul_0003` |
| `rel_` | a religion as it lives in this world | `rel_0001` |
| `evt_` | a history event | `evt_000102` |

World ids are never reused, even after the thing is gone: a razed village or a dead
ancestor keeps its id, so history can still point at it.

## Definitions (ruleset)

- `races.json`: every skin colour, hair colour, hair style, face and outfit has an `id`.
  **(Step 1, done.)**
- `cultures.json`: id, name, type, home biomes, hearths, expansionism, races, the
  religions it follows (weighted), names for people and villages. **(Step 2, done;**
  format in [rulesets.md](rulesets.md#culturesjson).**)** Common outfits and hair styles,
  and how it grows, come with later steps.
- `religions.json`: tenets, and religions with type, form, spirit, deities, tenets,
  expansionism. **(Step 2, done.)**

## The world file

```json
{
  "format": 1,
  "seed": 777,
  "ruleset": {"id": "ancient_world", "version": "1.0.0"},
  "date": {"year": 0, "day": 14},
  "cultures": {
    "cul_0003": {"def": "pesisir", "name": "Pesisir", "era": 0, "tech": [],
                 "has_writing": false, "forgotten": false}
  },
  "religions": {"rel_0001": {"def": "ancestor", "name": "Pemuja Leluhur"}},
  "dynasties": {"dyn_0012": {"name": "House of Arga", "founder": "chr_000031", "culture": "cul_0003"}},
  "villages": {
    "vil_0007": {"name": "Watu Lor", "region": [12, 40], "pos": [4120, 9800],
                 "culture": "cul_0003", "religion": "rel_0001", "chief": "chr_000031",
                 "people": 9, "tier": "camp", "status": "alive", "founded": -120}
  },
  "characters": {
    "chr_000031": {"name": "Arga", "gender": "male", "born": -32, "died": null,
                   "race": "human", "culture": "cul_0003", "religion": "rel_0001",
                   "dynasty": "dyn_0012", "village": "vil_0007",
                   "father": null, "mother": null, "spouse": null,
                   "look": {"skin": "light_tan", "hair": "charcoal_black", "style": "tribal_braid",
                            "face": "stern_dignified", "outfit": "leopard_skin"},
                   "traits": ["Pemberani"]}
  },
  "events": [
    {"id": "evt_000102", "year": -40, "type": "village_founded", "village": "vil_0007", "by": "chr_000019"}
  ],
  "player": {"character": "chr_000001", "village": "vil_0001", "culture": "cul_0001"},
  "game": {"era": 0, "resources": {}, "chunks": {}}
}
```

`"game"` holds what the save holds today (resources, tech state, chunk changes, time).

## Who exists from the start

When a world is created:

- **Every village site** (the world has 80 × 80 regions, one possible village each) is
  placed from the seed, with its culture, religion, size and tier. Only regions with
  good inland ground get a village: a world has about 250 villages.
- **Every village's chief and the chief's family** (spouse, children, parents) are
  characters with ids. The chief's father founds a dynasty ("House of <name>"); the chief
  heads it, and the chief's children belong to it. A spouse who married in has none yet.
  That is about 1,300 characters, built in well under a second
  (`scenes/world/WorldPopulation.gd`).
- **Looks are inherited:** a child takes skin, hair colour and face from one parent or
  the other; one child in five has skin one shade lighter or darker. A hair colour with
  `"age_min"` (grey) is only for people that old, and is not inherited.
- **The player's home village** is a village like the others, with its own chief and
  family. The player is one more character there, with a father and mother and 0-3
  brothers and sisters (up to 10 years older or younger). The parents are made to fit the
  look the player chose: one has the player's skin, the other a shade beside it, one has
  the player's hair colour; the siblings inherit from the parents. The house is the
  father's ("House of <father>"); the player belongs to it. Living parents and grown
  siblings stand in the home village and are known to the player from the start.
- **Year 0** is the year the world begins; people born before it have a negative `born`.
- The save holds the population (step 4). An old `.dat` save has none: its population is
  built again from the seed and the player's start, the same people with the same ids,
  and the next save writes it.
- **Ordinary residents** are a number per village (`"people": 9`). A resident becomes a
  character with an id when the player meets them, and stays one.

## Simulation: the world lives without the player (later steps)

The world moves on whether or not the player is near. A cheap yearly tick runs over the
whole world in the background; nothing is drawn for places the player cannot see.

- **Villages grow and change tier:** camp (tents and a fire) → hamlet → village → town →
  city, with roads, a market, walls or a fort and a palace. A city's layout can be up to
  about 100 times the footprint of a stone-age camp. What a village looks like when the
  player arrives is decided by its tier, its era and its culture, not by when it was
  first seen.
- **Villages merge, are razed and are forgotten:** a strong village absorbs a weak
  neighbour; a raid can raze one; a razed village stays in the file as `"status":
  "razed"` and drops out of memory when no living culture remembers it.
- **Cultures advance and can be forgotten:** each culture has an era and techs of its
  own. A culture with no living people left is marked `"forgotten": true`.
- **Characters are born, marry, have children and die.** Dead characters stay in the
  file: they are the ancestors.
- **Lore from history:** when a culture has writing (`"has_writing": true`), its people
  can tell the player about ancestors and events from the `events` list, including
  people from the stone age whom the player never met. Without writing, they remember
  only a generation or two.

## Culture timeline (later step)

A screen with a time axis that shows the player's culture's era and techs beside the
average of the world's cultures (and the nearest ones). It tells the player when their
people are ahead of the villages around them, which is when expansion, trade on unequal
terms and colonising become possible.

## Debug mode

- Start the game with `--debug-world` (user argument, after `--`):
  `godot --path . -- --debug-world`. In the editor: Project Settings → Editor → Run →
  Main Run Args, `-- --debug-world`.
- The world file is written to `user://debug/<world name>/world.json` on every save and
  every 30 seconds (`GameManager.DEBUG_WORLD_INTERVAL`); its absolute path is printed to
  the console the first time. On Windows that is
  `%APPDATA%\Godot\app_userdata\geminigame\debug\<world name>\world.json`.
- The debug copy lives only as long as a save stands behind it. It is removed when the
  player leaves a world that was never saved (main menu, quit, closing the window), when
  that world's last save is deleted, and at the main menu for any world with no save left.
- Every save is the same kind of file: `user://saves/autosave.json` and
  `manual_<n>.json` open in any editor too. Saves are written as one compact line to keep
  them small (the debug copy is indented, for reading). When a slot is first saved as JSON,
  its old `.dat` file is removed.
- Nothing about ids is shown in game.

## How values are written

- Ids, names, numbers and text are plain JSON.
- Values JSON has no type for are text starting with `@`, in Godot's notation:
  `"@Vector2(201347.5, -46147.93)"`, `"@Vector2i(783, -184)"`. A whole-number decimal is
  `"@100.0"` so it stays a decimal. A key that is not text is written the same way
  (`"@Vector2i(783, -184)": {...}`). Text that starts with `@` is written with `@@`.
- Only vectors, rectangles, colours and packed arrays are read back from `@` values;
  anything else (an object, a resource) is refused, so a shared save cannot make the
  game build objects.
- The layout has a `"format"` number (now 1); a game refuses a newer format.
- The code: `scenes/world/WorldFile.gd`.

## Hand-painted hair (`player.look.custom_hair`)

The player may paint the front of their hair in the character screen. The style is stored
once, inside the player's look (`player.look.custom_hair`; not copied into the character
entry). It is plain JSON, so it needs no image file next to the save:

```json
"custom_hair": {
  "v": 1, "id": "1f3a9c0e5b7d2a44", "by": "local", "seed": 7,
  "front": "<base64 PNG, 64x80 RGBA>",
  "views": {"d42": "<base64 PNG>", "side": "...", "d138": "...", "back": "..."},
  "plan": {"back_len": 71, "curtain": true, "volume": 0.35, "tie": "none", "tie_len": 12,
           "streaks": 0.5, "shade": 0.2, "notes": ""}
}
```

- `front` is what the player painted (cells over the face outline, see `sim/hair/custom_hair.gd`).
  `views` are the sides made from it (`HairSynth`), kept so the look never changes between runs.
  `plan` says how they were made. `by` is `"local"` (image maths, no AI) or `"ai"` (an AI
  proposed the plan; the pixels are still made by code).
- Views that are missing or damaged are rebuilt from `front` and `plan`. A style that cannot be
  read at all is dropped on load and the built-in `hair_style` is used. A save without
  `custom_hair` (every older save) loads and looks as before.
- The heir inherits the painted style with the rest of the chief's look.
- `plan.parting` is `"none"`, `"center"` or `"side"`. `by` is `"manual"` when the player
  edited the plan on the preview page. With `plan.tie == "topknot"`, `views.front` holds the
  painting with the knot added (otherwise the front view is `front` itself).
- The chief's head accessory (feather, headband, crown) is drawn over a painted style, as over
  the built-in ones.
- Styles the player saves to the shelf (`user://hair_styles/<name>.json`) are outside every
  world; each file holds one `custom_hair` object as above.
- `by: "ai"` only appears when the player switched the online helper on
  (`[hair_ai]` in `user://settings.cfg`); the game never needs it.

## Old saves

- `.dat` saves (before 2026-12-09) still load: the slot shows them until it is saved
  again, which writes `<slot>.json`. The `.dat` file is left in place; deleting the slot
  in game deletes both.

## Steps

1. **Look ids.** Every skin, hair, hair style, face and outfit in `races.json` gets an
   id; saves store looks by id; old saves still load and look the same. *(done 2026-12-09)*
2. **Cultures and religions** as definitions, and as world entries. *(done 2026-12-09:
   definitions, validation, a culture map from the world seed, and every village's
   culture and religion, its name and its people's names; the world entries
   `cul_`/`rel_` are written with step 4)*
3. **Population from the start:** all village sites, chiefs, families and dynasties made
   at world creation. *(done 2026-12-09: villages on the map, their chiefs and the
   chief's grown family as NPCs, come from it; residents are still counts)*
4. **Save as JSON** in the world-file layout, old `.dat` saves converted on load;
   `--debug-world`. *(done 2026-12-09)*
5. **History:** events list; births, marriages and deaths over time.
6. **Simulation tick:** villages grow, merge, are razed; cultures advance or are
   forgotten.
7. **Settlement tiers on the map:** what a town and a city look like.
8. **Lore from history** in dialogue.
9. **Culture timeline** screen.
10. **Expansion and colonising** (needs its own design).

## Systems that build on this file

Succession, traits, education, era intervention and the rule AI with an optional LLM
layer are designed in [design/dynasty-traits-eras.md](../../design/dynasty-traits-eras.md);
its section 6 says which step of this file each one waits for. Two of its rules shape
this file now: a character's `traits` are never inherited (children get looks only), and
the world's average era rises by at most one era per player character except through
world events.

## Open questions

- How fast the background tick may run without costing frame time (step 6 measures it).
- How a city 100 times a camp's size fits the chunk system (step 7).
- Whether cultures split (a colony becoming its own culture) — step 6 or later.
