# Similar open-source games: evaluation

Date: 2026-12-09. Searched on GitHub, GitLab, itch.io, the Godot Asset Library and developer
blogs. Licences were checked through the GitHub and GitLab APIs, and for the three main
projects by reading their LICENSE files. This is a wide search, not a complete one.
No code has been copied or downloaded into this repository.
Credits for everything below: [CREDITS.md](../../CREDITS.md).

## Finding

No open-source game combines what this game is aiming for: one playable character from the
stone age, dynastic succession across eras, a world that lives on its own, and era
intervention. Some projects do parts of it well. Merging whole projects makes no sense:
they are written in other languages (Rust, TypeScript, Kotlin, Haxe), target other Godot
versions, and follow other designs. What makes sense is **porting specific algorithms to
GDScript**, with credit, at the step of [world-file.md](../modding/world-file.md) that
needs them.

## Licence rule for this repository (GPL-3.0)

| Licence of the source | May we port its code? | What we must do |
|---|---|---|
| MIT, BSD, CC0, public domain | yes | Keep the copyright line and licence text: in the ported file's header and in CREDITS.md |
| GPL-3.0, GPL-2.0-or-later | yes | Keep the copyright notice; the ported file stays GPL-3.0 (it already is) |
| MPL-2.0 | yes | Files taken whole stay MPL-2.0 and say so; usually we only take ideas or data formats |
| EUPL-1.2 | yes, as a separate library (GPL-3.0 is on its compatibility list) | Keep it as its own component with its licence |
| No licence | **no** (all rights reserved) | Ideas only, written from scratch |
| Proprietary (CK3, Old World, Dwarf Fortress) | **no** | Ideas and genre only, no names, art or text |

Ideas, mechanics and genres are not protected by copyright. Code, text, art and names
are.

## The three projects read in depth

### Hearthward: MIT, GDScript (Godot 4.7.2) with a C++ core
<https://github.com/dakotabuell/Hearthward>. © 2026 The Hearthward contributors.

A watch-only god game: bands of hunter-gatherers become villages, kingdoms and seafaring
peoples; a chronicle tells the story. It is the closest in theme and engine. Read:
`world/eras.gd`, `cultures.gd`, `language.gd`, `faiths.gd`, `leaders.gd`, `knowledge.gd`,
`chronicle.gd`, `fast_forward.gd`, `world_simulation.gd`, and the headers of `towns.gd`
and `humans.gd`.

| What it does | How | Use for us | Step |
|---|---|---|---|
| World era as a people-weighted average | Each town has an era score from "hallmark" techs (a fraction per tech); the world's era is its towns' scores weighted by population; the chronicle notes the first town in an era and when most people reach it (`eras.gd`) | The **culture timeline** (our era vs the world average) and the "average era" rule in design/dynasty-traits-eras.md §1 | 6, 9 |
| Languages from a seed | Sound sets (onsets, vowels, codas) drawn from the seed; people, person and town names come from those sounds, so neighbours sound alike and strangers do not; nothing is saved but the seed (`language.gd`) | Culture-specific names for villages and people without storing them | 2, 3 |
| Cultures as seeds | A people is a seed: language, name and building style follow from it (`cultures.gd`) | Our `cul_` entries can store a seed and derive what they can | 2 |
| Faiths that are born and spread | A faith is born from what a town lives with (its spirit: deer, waters, ancestors), with two tenets; each month the strongest pull from known towns (kin, trade, overlord, zeal) competes with the faith's hold (shrine, temple, shaman); schisms after quarrels; same faith likes each other more (`faiths.gd`) | Religion definitions (spirits, tenets) and the simulation of how they spread | 2, 6 |
| Leaders and ruling houses | Rule goes from eldest, to council, to chief, as techs are learned; houses run through the mother; legitimacy drifts monthly towards a level set by rule, faith, hunger and wars; with no heir a new house is founded or the town splits (`leaders.gd`) | Village chiefs, dynasties and succession crises in the background simulation | 5, 6 |
| Learning by doing | Each work trip moves the techs it teaches; towns also learn from towns they know, fastest from their own people (`knowledge.gd`) | Cultures advancing on their own, and a base for education and era intervention | 6 |
| Chronicle | A list of events by day and kind, capped in size (`chronicle.gd`) | Our `events` list; we keep all events, since lore needs old ones | 5 |
| Fast-forward on a worker thread | The world runs exactly as it would at any speed; a yearly check of its bookkeeping catches the first day something breaks (`fast_forward.gd`) | **Time skips** when the player rises to the next era with a descendant | 6 |
| Work spread over days | Yearly and monthly visits each fall on their own day, so no single day does much; everything random comes from seed + date (`world_simulation.gd`) | Keeping the background tick off the frame-time budget | 6 |

Caveats: a new project (no stars yet), Godot 4.7 APIs (we are on 4.5.1), and a hex-tile
world where ours uses chunks. Port logic, not files.

### Azgaar's Fantasy Map Generator: MIT, TypeScript
<https://github.com/Azgaar/Fantasy-Map-Generator>. © 2017-2024 Max Haniyeu (Azgaar).

Mature (6,000+ stars). It generates cultures, religions, states and towns over a map.
Read: `src/model/society/names/names-generator.ts`, `religions-generator.ts`,
`cultures-generator.ts`.

| What it does | How | Use for us | Step |
|---|---|---|---|
| Culture types from geography | Where a culture's centre lies picks its type: Nomadic (open dry land), Highland, Lake, Naval (coast, islands), River, Hunting (forest), Generic; the type sets how it expands and what it pays to cross terrain | Our cultures get a type from the biome around their first village; the type shapes growth and expansion | 2, 6 |
| Religion types and forms | Folk (shamanism, animism, polytheism, ancestor worship, nature worship, totemism), Organized, Cult, Heresy, each with weighted forms and naming patterns; expansionism by type (folk 0, organized high) | `religions.json` definitions: our fictional faiths get a type and a form; folk faiths stay local, organized ones spread | 2, 6 |
| Names from Markov chains | Each culture has a "name base" (lists of real-sounding names); new names are walked off the chain of that list, with sound rules | An alternative to Hearthward's syllables for village and person names; our bases would be our own Nusantara-flavoured lists | 2, 3 |

### TownGeneratorOS (Medieval Fantasy City Generator): GPL-3.0, Haxe
<https://github.com/watabou/TownGeneratorOS>. © watabou.

Read: `building/Model.hx` and the ward list.

| What it does | How | Use for us | Step |
|---|---|---|---|
| City size tiers | A city is a number of patches: small town 6, large town 10, small city 15, large city 24, metropolis 40 | Our settlement tiers (camp → hamlet → village → town → city) map to a patch count | 7 |
| Layout | Points on a spiral → Voronoi patches → relaxed centre → plaza, citadel and curtain wall (each optional) → streets from the gates to the centre, roads outside | How a town grows to "100× a camp" with roads, a market, walls, a fort and a palace | 7 |
| Wards | Patches become wards by a weighted list: craftsmen, merchants, market, cathedral, administration, patricians, military, slums, parks, farms outside the walls | Building kinds per ward, drawn by our era and culture styles | 7 |

GPL-3.0 like us: its code can be ported to GDScript keeping its notice.

## Others, from their READMEs and docs

| Project | Licence | Worth taking | Step |
|---|---|---|---|
| [The Human Box](https://github.com/1homsi/thehumanbox) (Rust → WASM) | MIT | 45 eras; tribes invent languages, religions and culture passed across generations; all without an LLM. A model for how far a rule-based simulation can go | 6 |
| [Veloren](https://gitlab.com/veloren/veloren) "rtsim" (Rust) | GPL-3.0+ | A low-detail simulation of the whole world running beside the game; its data is plain tables of id → record, which is what our world file is; site economies | 4, 6 |
| [Unciv](https://github.com/yairm210/Unciv) (Kotlin) | MPL-2.0 | A JSON ruleset mod system proven by thousands of modders: a reference for our ruleset format and validation | rulesets |
| [NobodyWho](https://github.com/nobodywho-ooo/nobodywho) (Rust GDExtension) | EUPL-1.2 | Local LLM dialogue in Godot: a candidate for the optional LLM layer. Our first choice stays a plain HTTP call to an OpenAI-compatible endpoint, with no dependency | 8 |
| [Noko](https://github.com/nthnn/noko) (GDScript) | MIT | A small Ollama client for Godot: a reference for that HTTP call | 8 |
| [MrHakan/WorldForge](https://github.com/MrHakan/WorldForge) (JS) | GPL-3.0 | A deterministic living-world sandbox with cultures and religions planned | 6 |
| [Crowns & Centuries](https://github.com/DanyalKhan95/Crusader-Kings-Clone) (TS) | GPL-3.0 | An early CK-like grand strategy, country- rather than dynasty-focused | — |
| [Freeciv](https://github.com/freeciv/freeciv) (C) | GPL-2.0-or-later | Stone age to space age with moddable rulesets: a reference for late eras | late game |

## Ideas only (no licence or proprietary)

[Strata](https://github.com/laurentlb/strata) is a Dwarf Fortress-style history whose
every event knows its causes. That idea suits our lore: events can store `"because":
["evt_…"]`. Other projects with no licence: dynasty-sim, CivSim2, royalty-chatter-sim,
WorldSim, nento-village. Commercial games: Crusader Kings 3, Old World, Dwarf Fortress,
Before Cities, One Hour One Life (its code is public domain, but nothing in it fits).

## Plan

1. **Step 2 (cultures and religions):**
   - Culture types from geography and religion types and forms, after Azgaar.
   - Spirits and tenets, after Hearthward.
   - Culture-specific names from a seed (Hearthward's syllables), over our own name lists.
   - Written in GDScript for our data model, crediting both.
2. **Step 6 (simulation):**
   - People-weighted world era, faith spreading and legitimacy, after Hearthward.
   - The fast-forward thread for time skips, after Hearthward.
   - Spreading work over days, after Hearthward and Veloren's rtsim.
3. **Step 7 (settlement tiers):** port TownGeneratorOS's layout (patches, walls, streets,
   wards) to GDScript, keeping watabou's GPL-3.0 notice.
4. **Every port:** a header in the ported file naming the source file, the author, the
   licence, and what was changed; a line in CREDITS.md.
