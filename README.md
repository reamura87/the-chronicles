# The Chronicles

*By Komang Satria Bagas Bramantara ([@reamura87](https://github.com/reamura87))*

**A system for a second life.** Call it a game, or call it something else: that part is up
to you.

The Chronicles is for anyone who has ever wanted a second, playable life. Live as a
Homo sapiens in the Paleolithic, a merchant in Sumer, a philosopher in ancient Athens, a
general in Rome, a churchman in the medieval world, a samurai in the Sengoku era, a
musician in the age of rock and roll, or go back to school and live your teenage years
again. Every part of life is meant to be playable.

And not only lives, but work. Be an architect, a governor, a president, a fashion
designer, a programmer, a strategist or a scientist. Whatever you can imagine making, the
aim is that you can simulate it here.

> **Status: early development.** Today you can play *Ancient World*, a 2D top-down world
> from the Stone Age through twelve eras to the present day, with villages that grow into
> towns and modern cities, and *Student in the Modern City*, where you start as a 16-year-old
> high-school student in a contemporary city. Most of the design in
> [`design/vision/`](design/vision/) is not built yet.

## A world we build together

Honestly, this project is far too big for one person, even with AI. That is the point: I
want it to become a second world for all of us, one we shape together. Everyone is welcome
to contribute, patch it and mod it however they like.

**The Chronicles is free, and it will always be free.**

## What makes it different

The product is **the system**, not one game:

- **Every person is someone.** Every villager has a name, a family, a culture, a faith and
  a history that persist across saves.
- **The world is autonomous.** Villages, families and dynasties exist from the start and
  live on whether or not you are near.
- **Ordinary life is a full game.** A job, a family, school and a home are as much a way to
  play as ruling a kingdom.
- **Deeds have consequences.** No rules are imposed on the player; the world reacts.
- **Worlds are data.** Eras, cultures, religions, jobs and whole scenarios are JSON rulesets
  anyone can write.
- **Every picture is drawn by code.** Characters, buildings, vehicles and terrain are
  painted procedurally as lit pixel art; there are no image files to license.
- **AI helps, never rules.** The simulation runs fully without any AI service; AI can only
  propose.

Because the system is the product, the community can build new eras, new scenarios, and
new clients on it: 3D, VR, or something no one has built yet.

## Play it

1. Install [Godot 4.5.1](https://godotengine.org/download/archive/4.5.1-stable/).
2. Clone this repository and open `project.godot` in Godot.
3. Press **F5**, then pick a world (*Ancient World* or *Student in the Modern City*) in the menu.

Controls: WASD move · Space/F/click act · E talk · C crafting · T technology · B build ·
H eat · F3 coordinates · Esc menu · `` ` `` debug console (`debug-fly` = free flight to check biomes; `NPC id=91023 get affection = 100` sets an NPC's affection).

## Contribute

Read [`CONTRIBUTING.md`](CONTRIBUTING.md), then [`CANON.md`](CANON.md): the laws every
contribution keeps. Using an AI assistant? Point it at [`AGENTS.md`](AGENTS.md) first.

- Which file to change for which feature: [`docs/CODE_MAP.md`](docs/CODE_MAP.md)
- Design vision: [`design/vision/`](design/vision/)
- Writing rulesets and scenarios: [`docs/modding/rulesets.md`](docs/modding/rulesets.md)
- The world file (saves): [`docs/modding/world-file.md`](docs/modding/world-file.md)
- What is never built: [`forbidden.md`](forbidden.md)

## Using parts of it in your own game

Game developers are welcome to take parts of The Chronicles for their own games, including
**commercial** ones: the procedural sprite and portrait generators, the pixel-art
building and vehicle painters, the city and village growth rules, the dialogue system, or
anything else.

The licence is the **GNU GPL v3.0**, so in short:

- **You may sell it.** Commercial use is allowed.
- **Your game must stay open too.** A game that includes code from this repository must be
  released with its source code under the GPL-3.0.
- **Keep the notices and credit us.** Keep the copyright and licence notices in the files
  you take, and name this repository in your game's credits:
  `The Chronicles — https://github.com/reamura87/the-chronicles`

Crediting the repository matters beyond the licence: players who see it may come and help
build this world, and every fix you send back makes the parts better for your game too.
The full guide, including a ready-made instruction file for AI coding assistants, is in
[`REUSING.md`](REUSING.md).

## Contact

Bugs, ideas and questions: open an issue in this repository. For anything else
(collaboration, press, or games built with these parts), write to
**citanaofficial@gmail.com**.

## Licence

GNU General Public License v3.0 ([LICENSE](LICENSE)). Anyone who shares a modified version,
or a game that includes this code, must share its source under the same licence. Credits
for engines, ideas and code: [`CREDITS.md`](CREDITS.md).

The development workflow uses the
[Claude Code Game Studios](https://github.com/Donchitos/Claude-Code-Game-Studios) framework
(MIT, © 2026 Donchitos; see [`docs/framework/`](docs/framework/)).
