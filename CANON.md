# The Chronicles — Canon

This file is the contract every contribution keeps, whether a person or an AI wrote it.
If your change follows the canon, it fits the world. If it breaks the canon, it is
rejected however good it is, or the canon is changed first (see "Changing the canon").

Read it before you write code, data or design for this project. AI assistants: this file
and [`AGENTS.md`](AGENTS.md) are your instructions.

## 1. What The Chronicles is

The Chronicles is an open-source simulation of a whole world and the lives in it. The
player picks who they are and how they live, in any era: a stone-age forager, a peasant
who rises to emperor, a general in a Napoleonic war, a high-school student in a modern
city. The world runs on without the player, remembers what they did, and answers in kind.

What we are building is **the system**, not one game: a simulation core, a data format
for worlds and eras, and rules any community can extend. The 2D sprite game in this
repository is the first client. A 3D client, a VR one, or something no one has built yet
can come later on the same system.

The first scenario is **Dunia Purba** (`rulesets/dunia_purba/`): the real ancient world, from
the Stone Age to the Middle Ages. Each world seed makes its own peoples, languages and faiths.
(It replaced the earlier archipelago-only scenario, Nusantara Purba, on 2026-12-13.)

## 2. Sources of truth, in order

When two of these disagree, the higher one wins. Fix the lower one in the same change.

1. [`forbidden.md`](forbidden.md): what is never built.
2. **This file** (`CANON.md`).
3. The vision documents in [`design/vision/`](design/vision/): the
   [Grand Design](design/vision/THE_CHRONICLES_GRAND_DESIGN.md), the
   [NPC system](design/vision/NPC_SYSTEM.md) and the
   [content boundaries](design/vision/CONTENT_BOUNDARIES.md). Only items tagged
   **[Keputusan]** (decided) bind. **[Usulan]** (proposed) is the intended direction;
   **[Terbuka]** (open) must be decided before it is built.
4. Design documents in [`design/`](design/) and modding docs in [`docs/modding/`](docs/modding/).
5. The code.

The vision documents are written in Indonesian. The canon is in English so contributors
everywhere can read it; a term in both languages appears in the glossary (§9).

## 3. Laws of the world

Each law is something a reviewer can check. "Target" marks a law the current code does
not keep everywhere yet: new code keeps it, old code moves towards it.

**L1. The world does not revolve around the player.** The player is one actor among
many. Rules that apply to the player apply to NPCs too, and the reverse. No system
exists only to serve the player's story. *(Target: every actor acts through the same
Command path; today the player and NPCs still have separate code paths.)*

**L2. Ordinary life is first class.** Farming, a job, a family, school, growing old are
whole ways to play, not filler between "real" content. A feature that only works for
rulers or heroes is incomplete.

**L3. Every person is someone.** Every character, village, culture, religion and
dynasty has a persistent id (`chr_000123`, `vil_0004`, `dyn_0007`, `cul_0002`,
`rel_0001`). Ids are never reused or renumbered, and they survive saves, loading and any
level of detail.

**L4. Facts are kept; details are rebuilt.** Who was born, married, died, owned, did or
promised is a fact and is never lost. Exact positions, passing moods and small talk are
details: they may be dropped when no one is looking and rebuilt from the seed later.
Level of detail may change *how* something happened, never *whether* it happened.

**L5. The world holds the truth; speech is a claim.** People act on what they believe,
not on what is true. Lies, rumours and misunderstandings come from that, not from
scripts.

**L6. Feelings are continuous.** No NPC decides from a label such as "angry" or
"afraid". Labels are only for display. There is no good/evil alignment: harm comes from
needs, opportunity, low empathy, pressure and beliefs, and "evil" is a judgement other
people make.

**L7. Deeds have consequences in kind.** There are no player-only rules and no
invisible walls on behaviour beyond `forbidden.md`. The world answers: witnesses
remember, word spreads, kin take revenge, trust falls.

**L8. AI suggests; the simulation decides.** Any AI (classifier, LLM, anything else)
only proposes a structured action or polishes text. The proposal passes the same
validation as any other action, and an accepted one is recorded as an event. The game
must run fully with every AI service off.

**L9. The same seed gives the same world.** Simulation randomness comes from a
`RandomNumberGenerator` seeded from the world seed plus a key that names what it is for
(see `WorldPopulation._rng("population:%d:%s")`). Never use the global `randi()` /
`randf()` in simulation code. Never let the result depend on dictionary iteration order or
frame timing. Prefer integers for amounts of goods and money. *(Target: world generation
and the population keep this today; some older NPC behaviour still uses the global
generator.)*

**L10. Content is data, not code.** Eras, cultures, religions, races, jobs, recipes,
buildings and numbers live in ruleset JSON files with a schema and validation
(`autoload/Rulesets.gd`). Code reads them; it does not list them. A new culture or job is
a JSON change, not a code change.

**L11. Closed registries.** Every kind of action, event and record comes from a
registry. Something not in a registry does not exist in the world: it is refused before
it changes anything, with no effect, no memory and no reaction.

**L12. Presentation is not simulation.** How the game shows something (detail level,
camera, sprites, the text of a line) never changes what happens. A display setting can
hide blood; it cannot change who died.

**L13. Assets are made by code.** The game ships no painted art and no recorded audio:
sprites, portraits and sounds are generated. This keeps every asset under the project's
licence and lets any client rebuild them from parameters. *(Target: an optional
`res://audio/*` loader in `AudioManager` is still to be removed.)*

## 4. Content boundaries

- [`forbidden.md`](forbidden.md) lists what is never built, with reasons. Nothing in it
  is built, prepared for, hooked or stubbed.
- **Realism is in.** War, famine, plague, crime and punishment, death and grief, and
  violence between adults all belong, with their consequences.
- **`ADULT_AGE` = 18** is an engine constant. No culture, scenario or mod can change it.
- **Children are never targets of violence**, by any actor: player, NPC or institution.
  War and mass violence kill adults only. Children are affected indirectly (loss of
  parents, flight, hunger, disease). Children may die of illness, hunger or accident, shown
  as fact and grief, never in detail.
- **Romance** (decided 2026-12-13): under `ADULT_AGE`, only attraction, confession and
  simple dates, only between peers (both under `ADULT_AGE`, at most `TEEN_PEER_MAX_GAP`
  years apart, default 2), with no intimate touch and no scenes. Never between an adult and
  a minor. Every other romantic action needs two adults. Relationships between characters
  are facts and consequences (a marriage, an affair, a birth), never scenes. Nothing sexually
  explicit, ever.
- **Dangerous real-world know-how stays fictional.** Poisons, explosives, drugs and weapons
  use fictional ingredients and game effects, never real steps.
- **No hate against real groups.** The base world's cultures and religions are fictional.
  Players may desecrate a fictional idol or insult a fictional god, with consequences in
  the game.
- **[Terbuka] Real history.** Scenario packs set in real history (Napoleonic Europe, modern
  Japan) need a rule for real people, peoples and faiths. Until the owner decides it, no
  scenario pack depicts a real religion or ethnic group.

## 5. Architecture

Decided 2026-12-13: **GDScript first, with a hard line between simulation and
presentation.** A separate simulation core (for example Rust through GDExtension) stays
possible later, which is why the line matters now.

- **Engine:** Godot 4.5.1, GDScript. Do not use APIs from 4.6 or later; check
  [`docs/engine-reference/godot/`](docs/engine-reference/godot/) before using any engine API.
- **Simulation code** is plain classes (`extends RefCounted`) that take their inputs as
  arguments and return results. They touch no nodes, scenes, input or UI. Examples:
  `WorldPopulation`, `WorldFile`, `CultureMap`, `JobBoard`. New simulation code is
  written this way.
- **Presentation code** (nodes under `scenes/`, the HUD, portraits, sounds) reads
  simulation state and sends requests to change it. It never holds the only copy of a fact.
- **Autoloads** (`autoload/`) glue the two today. New rules go into simulation classes, not
  into autoloads.
- **Target:** the simulation becomes `(state, commands) -> (state', events)`, and the
  client only sends commands and reads events and snapshots (Grand Design §3).

## 6. Data, rulesets and scenarios

- A **ruleset** is a folder in `rulesets/<id>/` with a `ruleset.json` manifest and data
  files (`rules`, `races`, `cultures`, `religions`, `jobs`). A ruleset can build on another
  through `"base"`. Formats: [`docs/modding/rulesets.md`](docs/modding/rulesets.md).
- A **scenario** (an era, a setting) is a ruleset. New eras and worlds arrive as rulesets,
  not as code branches.
- Every data file has a schema in `Rulesets.SCHEMA` and is validated when it loads. A
  ruleset that fails validation is refused as a whole, with the errors listed.
- The **world file** (save and debug format) is JSON:
  [`docs/modding/world-file.md`](docs/modding/world-file.md). Its format number is raised
  on any breaking change, and old saves keep loading.

## 7. Code conventions

- Identifiers, comments and documentation: **English**. Player-facing text: **Indonesian**
  for now (localization comes later; keep player text in one place per feature so it can
  be extracted).
- Data ids: `snake_case`. Character and world ids: the prefixed forms in L3.
- Static typing everywhere (`var x: int`, typed arrays, typed returns).
- A doc comment (`##`) on every public function, class and constant.
- Gameplay numbers live in ruleset data or a named constant with a comment saying why, never
  as a bare literal in logic.
- Commits: [Conventional Commits](https://www.conventionalcommits.org) (`feat:`, `fix:`,
  `docs:`, `refactor:`, `test:`, `chore:`), with the design document or story they serve in
  the body.

## 8. Proving a change works

- **Parse check** every changed script:
  `godot --headless --path . -s res://.claude/scripts/godot-parse-check.gd -- res://<file>.gd`.
  After adding a `class_name`, run `godot --headless --path . --import` first.
- **Run it.** Anything a player can see is launched and looked at, and the screenshot is kept
  in `production/qa/evidence/<change>/`. A parse check is not a run.
- **Determinism:** a change to world generation or simulation shows that the same seed
  still gives the same result.
- **Old saves:** a change to saved data shows that a save from before the change still loads.

## 9. Glossary

| Term | Indonesian | Meaning |
|---|---|---|
| Actor | aktor | Anyone who acts: the player, an NPC, an institution |
| Character | tokoh | A person with an id in the world file |
| Village / settlement | desa / pemukiman | A place people live, with an id |
| Culture | budaya | Shared ways, names and norms of a people (`cultures.json`) |
| Religion | kepercayaan / agama | Beliefs, deities and tenets (`religions.json`) |
| Dynasty / house | wangsa | A family line with a founder and a head |
| Era | zaman | A period with its techs and buildings |
| Ruleset / scenario | ruleset / skenario | A data folder that defines a world to play |
| World file | berkas dunia | The JSON save that holds the world |
| Fact / ledger | fakta / ledger | What must never be lost (L4) |
| Command / Event | perintah / peristiwa | A request to change the world / a record that it changed |
| Level of detail | tingkat fidelitas | How finely a person or place is simulated now |

## 10. Changing the canon

The canon changes only by decision of the project owner (`@reamura87`), who has the final
word on what the world is, in the way Linux has a maintainer. To propose a change:

1. Open an issue that names the law or section, what should change and why.
2. Discuss. The owner decides.
3. The decision is added to the log below, and the canon, the vision documents and the code
   are brought in line together.

### Decision log

| Date | Decision |
|---|---|
| 2026-12-09 | Open source under GPL-3.0. No rules imposed on the player; the world reacts in kind. `forbidden.md` lists what is not built. Assets made by code only. |
| 2026-12-12 | Everything that belongs to realism is in; only what is far outside it goes to `forbidden.md`. Violence never targets children, for any actor. |
| 2026-12-13 | Renamed from *Chronicle of Dynasties* to **The Chronicles**: a second-life simulation of any era and any role, where the system is the product. |
| 2026-12-13 | Architecture: GDScript first, with a hard line between simulation and presentation (§5). |
| 2026-12-13 | Romance under 18: peers only, attraction, confession and simple dates, no intimacy (§4). |
