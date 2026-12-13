# The Chronicles

**A second life, in any era.** The Chronicles is an open-source simulation of a whole
world and the people in it. Be a forager in the Stone Age, a farmer's child who rises to
emperor, a soldier in a war of empires, or a student in a modern city. Lead, or just live.
The world goes on without you, remembers what you did, and answers in kind.

> **Status:** early development. The first scenario, *Dunia Purba* (the real ancient
> world, Stone Age to Middle Ages), is playable as a 2D top-down game. Most of the design in
> [`design/vision/`](design/vision/) is not built yet.

## What makes it different

The product is **the system**, not one game:

- **Every person is someone.** Every villager has a name, a family, a culture, a faith and
  a history that persist across saves.
- **The world is autonomous.** Villages, families and dynasties exist from the start and
  live on whether or not you are near.
- **Ordinary life is a full game.** A job, a family and a home are as much a way to play as
  ruling a kingdom.
- **Deeds have consequences.** No rules are imposed on the player; the world reacts.
- **Worlds are data.** Eras, cultures, religions, jobs and whole scenarios are JSON rulesets
  anyone can write.
- **AI helps, never rules.** The simulation runs fully without any AI service; AI can only
  propose.

Because the system is the product, the community can build new eras, new scenarios, and
new clients on it: 3D, VR, or something no one has built yet.

## Play it

1. Install [Godot 4.5.1](https://godotengine.org/download/archive/4.5.1-stable/).
2. Clone this repository and open `project.godot` in Godot.
3. Press **F5**.

Controls: WASD move · Space/F/click act · E talk · C crafting · T technology · B build ·
H eat · F3 coordinates · Esc menu.

## Contribute

Read [`CONTRIBUTING.md`](CONTRIBUTING.md), then [`CANON.md`](CANON.md): the laws every
contribution keeps. Using an AI assistant? Point it at [`AGENTS.md`](AGENTS.md) first.

- Which file to change for which feature: [`docs/CODE_MAP.md`](docs/CODE_MAP.md)
- Design vision: [`design/vision/`](design/vision/)
- Writing rulesets and scenarios: [`docs/modding/rulesets.md`](docs/modding/rulesets.md)
- The world file (saves): [`docs/modding/world-file.md`](docs/modding/world-file.md)
- What is never built: [`forbidden.md`](forbidden.md)

## Licence

GNU General Public License v3.0 ([LICENSE](LICENSE)). Anyone who shares a modified version
must share its source under the same licence. Credits for engines, ideas and code:
[`CREDITS.md`](CREDITS.md).

The development workflow uses the
[Claude Code Game Studios](https://github.com/Donchitos/Claude-Code-Game-Studios) framework
(MIT, © 2026 Donchitos; see [`docs/framework/`](docs/framework/)).
