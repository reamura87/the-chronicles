# Credits

Chronicle of Dynasties (Jejak Peradaban Purba) is free software under the GNU General Public
License v3.0 ([LICENSE](LICENSE)). Created by reamura87.

## Engine

- **[Godot Engine](https://godotengine.org)**: © 2014-present Godot Engine contributors,
  © 2007-2014 Juan Linietsky, Ariel Manzur. MIT License. Its bundled libraries are listed
  at <https://godotengine.org/license>.

## Code ported from other projects

None yet. Each port gets an entry here with the source file, the author, the licence and
what changed. The ported file keeps the original copyright and licence notice in its
header. See [docs/research/similar-games.md](docs/research/similar-games.md) for how that
is done.

## Studied, and planned to port from

This game's design learned from these open-source projects. They are credited here
because their ideas shape it, before any line of their code is ported.

- **[Hearthward](https://github.com/dakotabuell/Hearthward)**: © 2026 The Hearthward
  contributors. MIT License.
  - World era as a population-weighted average.
  - Languages and names from a seed.
  - Faiths born from what a people lives with, and how they spread.
  - Ruling houses and legitimacy.
  - Learning by doing.
  - The chronicle.
  - Fast-forwarding the world.
- **[Fantasy Map Generator](https://github.com/Azgaar/Fantasy-Map-Generator)**:
  © 2017-2024 Max Haniyeu (Azgaar). MIT License.
  - Culture types from geography: used in `cultures.json` and `scenes/world/CultureMap.gd`
    (our own code, no lines ported).
  - Religion types and forms: used in `religions.json` (names of the types and forms only).
  - Names from Markov chains.
- **[TownGeneratorOS / Medieval Fantasy City Generator](https://github.com/watabou/TownGeneratorOS)**:
  © watabou. GNU GPL v3.0.
  - City size tiers.
  - Walls, gates, streets and wards.
- **[The Human Box](https://github.com/1homsi/thehumanbox)**: © its contributors. MIT
  License. How far a rule-based civilisation simulation can go without an LLM.
- **[Veloren](https://gitlab.com/veloren/veloren)**: © the Veloren contributors. GNU GPL
  v3.0 or later. Its "rtsim" world simulation, which runs at low detail beside the game.
- **[Unciv](https://github.com/yairm210/Unciv)**: © its contributors. Mozilla Public
  License 2.0. Its JSON ruleset mod system.
- **[Strata](https://github.com/laurentlb/strata)**: by laurentlb. History whose events
  know their causes. Idea only; the repository has no licence, so none of its code is
  used.

## Inspiration (commercial games, ideas and genre only)

Crusader Kings III (Paradox Interactive), Dwarf Fortress (Bay 12 Games), Old World
(Mohawk Games). No code, art, text or names from these games are used.
