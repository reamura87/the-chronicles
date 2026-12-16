# Code map: where each feature lives

This page is for anyone who wants to change The Chronicles without an AI agent. It says
what every GDScript file does and **which file to open when you want to add something**.
Every `.gd` file also starts with a header (`## Runs as / Uses / Used by / Add here /
Not here`) that repeats this for that file, and every variable, constant, signal and
function carries a `##` doc comment (shown in Godot's built-in help, F1).

Engine: **Godot 4.5.1**, GDScript. All art and sound are made by code: there are no image
or audio files to edit.

## How the game is put together

```
project.godot          autoloads (global singletons) and the main scene
autoload/              global systems, one instance each, reachable by name anywhere
scenes/world/          the world: terrain, chunks, villagers, animals, buildings, art
scenes/player/         the player character (Chief)
scenes/ui/             menus, HUD, panels, portraits
sim/                   pure rules with no nodes (dialogue, world growth, random keys)
rulesets/<id>/         the game's content as JSON: eras, techs, buildings, cultures...
data/                  tuning tables shared by every ruleset (affect, expressions)
shaders/               terrain and grass shaders
```

**Data first.** Most content is JSON in `rulesets/`. Adding an era, a building, a tech,
a resource, a job, a culture or a dialogue line is usually a JSON edit, not code. Code is
needed only when the new thing must *behave* differently or *look* new.

`rulesets/ancient_world/` is the base ruleset and holds every file. `rulesets/elf_forest/` is an
example mod: it inherits `ancient_world` (`"base"` in its `ruleset.json`) and overrides only
what differs. `rulesets/city_student/` is a scenario the same way: its `rules.json` adds
`start` (era, age, role), `school`, `romcom` and `time` (`seconds_per_day`). `autoload/Rulesets.gd` loads, merges and
validates them; every script reads content through it (`Rulesets.rules()`, `.races()`,
`.social()`, `.speech()` ...).

## "I want to add ..." → where to go

| I want to add ... | Data (JSON) | Code |
|---|---|---|
| An era | `rules.json` `eras` (+ `req_techs`, `upgrade_cost`) | era clamps in `PixelArtFactory.gd` only if it needs new clothes |
| A technology | `rules.json` `techs` | effect code where the effect happens (e.g. `survival_tech_system.gd`) |
| A building | `rules.json` `buildings` | art: `PixelArtFactory.gd` (`_build_sprite`) or, for town eras, `CityArt.gd`; behaviour/prompt: `Building.gd` |
| A resource | `rules.json` `resources` (+ `gather`, `market.values`) | icon: `PixelArtFactory.gd` |
| A recipe / tool | `rules.json` `recipes` | `survival_tech_system.gd` |
| A village building rule | `rules.json` `village_growth` | `sim/world/village_growth.gd` (rules), `VillageDiplomacyManager.gd` (placing) |
| A city rule (districts, eras of sidewalks/asphalt/rail, vehicles, hours) | `rules.json` `city` | `sim/world/city_plan.gd` (rules), `VillageDiplomacyManager.gd` (`_city_grow`, `_city_streets`), `CityTraffic.gd` (street life) |
| Market prices | `rules.json` `market` | `GameManager.gd` (`market_*`), panel in `scenes/ui/hud.gd` |
| A follower job (soldier, merchant ...) | `rules.json` `jobs`, `role_jobs` | effect: `GameManager.gd` (`job_*`); outfit: `PixelArtFactory.gd` (`_hm_kerja_*`) |
| A job on the job board | `jobs.json` | `scenes/world/JobBoard.gd` |
| A culture, race, religion | `cultures.json`, `races.json`, `religions.json` | names: `sim/world/name_language.gd`; world map: `sim/world/culture_forge.gd`, `scenes/world/CultureMap.gd` |
| A social act or dialogue line | `social.json`, `speech.json` | menu: `NPCDialogueUI.gd`; choosing a reply: `sim/dialogue/response_chooser.gd`; wording: `sim/dialogue/realizer.gd` |
| A dialogue menu or topic | — | `autoload/NPCDialogueUI.gd` (`_get_node` + a `_go` choice, actions in `_run_action`) |
| Something the player does (key, action) | — | `scenes/player/Chief.gd` |
| Something a villager does | — | `scenes/world/VillagerNPC.gd`; work targets: `VillagerWorker.gd` |
| An animal species | — | `scenes/world/Fauna.gd` (`SPECIES_CONFIG`, `SPAWN_WEIGHTS`) |
| A gatherable (tree, rock, ore) | `rules.json` `gather` | `scenes/world/ResourceNode.gd` |
| Ground work (ditch, field, road) | `rules.json` `terrain_edits` | rules: `sim/world/terrain_edits.gd`; art: `TerrainEditArt.gd`; applying: `WorldEnvironment.gd` |
| Terrain, biomes, rivers | — | `scenes/world/WorldGen.gd` (generation), `BiomeArt.gd` (look), `WorldEnvironment.gd` (chunks) |
| A save field | — | `GameManager.gd` (`_collect_current_state`, `load_from_path`); world chunks: `WorldEnvironment.gd`, `WorldFile.gd` |
| A HUD element or panel | — | `scenes/ui/hud.gd` |
| A main-menu option | — | `scenes/ui/MainMenu.gd` |
| A sound or music | — | `autoload/AudioManager.gd` |
| Lighting, shadows, post effects | — | `autoload/WorldGraphicsFX.gd` |
| A hair style the player paints (canvas, tools, how the sides are made, the AI helper) | `look["custom_hair"]` in the world file | painter: `scenes/ui/hair/hair_paint_editor.gd`; sides: `sim/hair/hair_synth.gd`, `hair_plan.gd`; storage: `sim/hair/custom_hair.gd`; drawn in `autoload/pixel_art/pa_hm_face.gd` (`_hm_custom_hair`) and `scenes/ui/portrait/character_composer.gd` (`_blit_custom_hair`); optional AI plan: `scenes/ui/hair/hair_ai_remote.gd`; shelf of saved styles: `scenes/ui/hair/hair_library.gd` |
| A portrait feature (face, hair, clothes) | `data/portrait/expressions.json` | `scenes/ui/portrait/*` |
| A world sprite (person, tree, item, icon) | — | `autoload/PixelArtFactory.gd` |
| Touch controls | — | `autoload/MobileTouchControls.gd` |

## Autoloads (global singletons, `project.godot`)

| Name | File | What it is |
|---|---|---|
| `Rulesets` | `autoload/Rulesets.gd` | Loads, merges and validates ruleset JSON; serves races, cultures, religions, jobs, rules |
| `TimeManager` | `autoload/TimeManager.gd` | The game calendar and its day/month/year signals |
| `GameManager` | `autoload/GameManager.gd` | Session state and rules hub: village stock and bag, era, buildings, saves, chief line, jobs, market, houses, statues, villages, affection |
| `SurvivalTechSystem` | `autoload/survival_tech_system.gd` | Tools, crafting, tech tree, gather rules, era upgrade, durability |
| `PixelArtFactory` | `autoload/PixelArtFactory.gd` | All world sprites drawn in code: the humanoid renderer (`_hm_*`), trees, resources, animals, buildings, terrain atlas, icons |
| `WorldGraphicsFx` | `autoload/WorldGraphicsFX.gd` | Sprite smoothing, silhouette shadows, water reflection, FXAA, lighting presets [L], fire lights |
| `NPCPortraitGenerator` | `autoload/NPCPortraitGenerator.gd` | Portrait cache, pre-build queue, wound stages |
| `NPCDialogueUI` | `autoload/NPCDialogueUI.gd` | The conversation overlay: portrait, typewriter text, menus, social acts, jobs, gifts, band orders |
| `MobileTouchControls` | `autoload/MobileTouchControls.gd` | Virtual joystick and buttons; [F9] preview on desktop |
| `VillageDiplomacyManager` | `autoload/VillageDiplomacyManager.gd` | Other villages and towns: spawning, growth, buildings, citizens, barter, relations |
| `AudioManager` | `autoload/AudioManager.gd` | Synthesised, era-aware music, effects, animal voices, ambience |
| `DisplaySetting` | `autoload/display_setting.gd` | [F11] fullscreen and window sizes |

## Every file

### autoload/

| File | Role | Add here |
|---|---|---|
| `AudioManager.gd` | Procedural music (one track per era, built on a worker thread), SFX, animal voices, water ambience, volume | A new SFX: key in `SFX_DURATIONS`, `SFX_PEAKS`, `PREBUILD_KEYS`, a `_sfx_<name>` function, a `match` arm in `_synthesize_era_sfx` |
| `GameManager.gd` | Global state and shared rules (see Autoloads) | Global player/session state, economy, save fields, rules many scripts ask |
| `MobileTouchControls.gd` | Touch joystick and buttons | Touch buttons, joystick behaviour |
| `NPCDialogueUI.gd` | Conversation overlay | Menu nodes, topics, actions, dialogue constants, era colour themes |
| `NPCPortraitGenerator.gd` | Portrait cache and wounds | Caching, wound stages, frame variants |
| `PixelArtFactory.gd` | Code-drawn world sprites; each house lot's own look painted on a worker thread (`house_look`) | New sprite or icon (`_build_sprite`, `HD_SPRITES` / `HD_BUILDINGS`), clothes, hair, faces, terrain tiles, a house's look options (`_hmain` / `_hsecond` / `_hpick`, `HOUSE_LOOKS`) |
| `Rulesets.gd` | Ruleset loading and validation | A new content file type (`FILES`, a getter, a `validate` hook) |
| `TimeManager.gd` | Calendar and the hour of the day (`hour`, a city day lasts `city.day_seconds`) | Calendar rules, date text, age maths |
| `VillageDiplomacyManager.gd` | Other villages and towns | Where villages are, how they grow (a town rebuilds its old houses in its era's style, `_renew_house`), what they trade, how they feel about the player |
| `WorldGraphicsFX.gd` | Global look | Lighting presets, post effects, shadow rules, light sources |
| `display_setting.gd` | Window mode | Window and resolution options |
| `survival_tech_system.gd` | Tools, crafting, research | Gear, crafting and research rules, gather requirements |

### scenes/player/

| File | Role | Add here |
|---|---|---|
| `Chief.gd` | The player: input, swing, gather, ground work, auto-deposit, sprite, damage, deck height | Player input and actions, animation, damage reaction |

### scenes/world/

| File | Role | Add here |
|---|---|---|
| `WorldEnvironment.gd` | The world manager: chunk load/save, terrain, edit layers, river bridges (`build_bridge`), resources, buildings, fauna, clearing | Chunk content, what is saved per chunk, applying ground work |
| `WorldGen.gd` | Seeded torus world generator and map preview: land and sea, climate, biome, elevation | Map shape, biome rules, elevation, world-map colours, spawn spots |
| `WorldFile.gd` | The world save file as readable JSON | Save layout, new encodable types, format version |
| `WorldPopulation.gd` | The people at world start: villages, chiefs, families, dynasties, the player's kin | Village and character records, dynasties, inherited looks, kin |
| `BiomeArt.gd` | Ground tiles and decoration for the newer biomes | Tiles and decoration for a new biome |
| `EnvironmentFX.gd` | Per-chunk cliffs, grass tufts and tree sway | Per-chunk effects, per-biome grass or cliff style |
| `TerrainEditArt.gd` | Art of ditches, mounds, fields, roads (dirt and stone), plank bridges, fences, crops, saplings | Art of a new ground mark or plant stage |
| `CultureMap.gd` | Where each culture and faith lies on the map | Culture and faith placement |
| `UniqueResources.gd` | Data table of copper, iron and gold | A new unique resource (`IDS` and `DATA`) |
| `CityArt.gd` | Town-era buildings, statues, plaza, coin icon; town houses assembled per lot from `house_params`; the later eras' houses (Renaissance to Contemporary, `ERA_HOUSES`) from `_rumah_zaman` | A new town building: id in `IDS` / `FOOT` / `SHAPE`, a recipe function, a `match` arm in `build_image()`; a new house option in `house_params` |
| `CityDistrictArt.gd` | The city's district buildings (shop, cafe, office, apartment, factory, warehouse, school, park, station) in three styles by era | A new district building or style |
| `VehicleArt.gd` | Carriage, car and bus sprites in three views | A new vehicle kind or view |
| `StudentLife.gd` | The student scenario: grows the home city at the start, classmates, the school day (present, skipped, pocket money), love letters, the line on screen | The school day (values in `rules.json` `start`, `school`) |
| `CityTraffic.gd` | A city's street life round the player: vehicles on the left lane, walkers, lamps and windows lit by the hour; villagers' daily `routine_anchor` | New street life, how lights switch |
| `Building.gd` | A building in the world: sprite, collision, x-ray, stairs/decks, [E] prompts (tent, market), its lot's house look (`lot_variant`) | Per-building visuals, collision, interaction prompts |
| `ResourceNode.gd` | Trees, rocks, branches, pebbles, bushes, ore: HP, yield, fall/shatter | New gatherables, hit reactions, yields |
| `Fauna.gd` | Wild animals: species table, AI, damage, meat | New species, animal AI |
| `MeatDrop.gd` | Meat pickup flying to the player | Pickup behaviour |
| `BloodFX.gd` | Blood, wounds, gore | Blood and wound visuals |
| `VillagerNPC.gd` | One villager: wander, work, talk, hurt, fight, grieve, die, recruit, mood, face | Anything one villager does or shows |
| `VillagerWorker.gd` | A villager's work target picking and harvesting | Work behaviour |
| `JobBoard.gd` | The player's job, quota, pay, skill (owned by GameManager) | Job rules |
| `VillagerBonds.gd` | Bonds between villagers, morale, grief, strikes | Bond and morale rules |
| `PlayerAffection.gd` | How much each person likes the player, grudges | Affection and grudge rules |
| `npc_affect.gd` | Affect maths (valence/arousal/dominance) from `data/npc/affect.json` | Affect formulas |

### scenes/ui/

| File | Role | Add here |
|---|---|---|
| `hud.gd` | In-game HUD (tracked as `HUD.gd`): chips, buttons, health, place, date, toasts, build placement, save menu, death screen, band and bag panel [R], market panel | HUD elements, panels, build placement rules |
| `MainMenu.gd` | Main menu, settings, world creation, save slots | Menu entries, creation options |
| `TitleScene.gd`, `TitleArt.gd` | Title backdrop and its painter | Title scenery |
| `AmbientBackground.gd` | Dusk backdrop for menu and loading | Backdrop layers |
| `LoadingScreen.gd` | Staged world loading | Loading steps, tips |
| `GameSettings.gd` | Saved options (`user://settings.cfg`) | New persisted options |
| `UIStyle.gd` | Shared UI styling helpers | Shared look, palette |
| `NpcInfoCard.gd` | Card about the nearby villager | Facts shown about a villager |
| `VillageAlmanac.gd` | Village almanac panel | Almanac sections |
| `CraftingTechUI.gd` | Crafting and technology windows | Crafting rows, tech buttons |
| `TechTreeScreen.gd` | Tech tree layout and tooltips | Tree layout, hover |
| `era_roads_panel.gd` | Era-advance panel | Era upgrade cards |
| `portrait/character_composer.gd` | Assembles a painted portrait: layers, pose, light | Layer order, pose |
| `portrait/face_renderer.gd` | Face shape, features, skin marks, wounds | Faces |
| `portrait/hair_renderer.gd` | Hair and head accessories | Hair styles |
| `portrait/clothing_renderer.gd` | Body, garments per era, jewellery | Clothes |
| `portrait/face_expression_model.gd` | Expression controls and muscle coupling | Expressions |
| `portrait/organic_path_renderer.gd` | Path drawing and rasterising | Drawing primitives |
| `portrait/painterly_shading_renderer.gd` | Ramps, shadows, brush strokes | Shading helpers |

### sim/ (rules only, no nodes)

| File | Role | Add here |
|---|---|---|
| `core/keyed_rng.gd` | Random numbers keyed by seed and name, so the same world always comes out the same | — |
| `dialogue/social_act.gd` | One social act as performed | Act fields |
| `dialogue/act_registry.gd` | The acts and lines of `social.json` | Act lookups, validation |
| `dialogue/diction_judge.gd` | How the listener judges the tone | Tone rules, taboos |
| `dialogue/response_chooser.gd` | Picks a reply and the change in affection | Reply drives |
| `dialogue/realizer.gd` | Turns a reply into words from `speech.json` | Wording rules |
| `dialogue/idiolect.gd` | Each person's own way of speaking | Speech habits |
| `world/village_growth.gd` | How a village grows on its own, towns, civic buildings, the street grid (blocks, 5-tile roads with full crossroads, lots) | Growth rules (values in `rules.json` `village_growth`) |
| `world/city_plan.gd` | A city from the Renaissance on: districts per block, eras of sidewalks, asphalt, rail and school, vehicles, shop and school hours, day and night, daily routine | City rules (values in `rules.json` `city`) |
| `social/romance.gd` | Who may court whom (adults, or peers under 18 at most 2 years apart; never adult-minor), fondness, bands, confession chance | Romance rules (values in `rules.json` `romcom`; menu in `NPCDialogueUI.gd` `_node_romansa`) |
| `world/terrain_edits.gd` | Rules of ditches, fields, mounds, roads | Ground work rules |
| `world/fertility.gd` | Land fertility and how a village makes its living | Fertility rules |
| `world/culture_forge.gd` | Generates a world's cultures from its seed | Culture generation |
| `world/name_language.gd` | Names in each culture's sound | Naming rules |

## Working on the code

- Run the game: open the folder in Godot 4.5.1 and press F5.
- Check a script parses: `godot --headless --path . -s res://.claude/scripts/godot-parse-check.gd -- res://<file>.gd`
- Keep new values in the ruleset JSON, not in code; give every new variable and function
  a `##` comment saying what it is and who uses it, as the rest of the code does.
- The lists of what the game will not contain are in `forbidden.md`.
