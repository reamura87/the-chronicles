# Using parts of The Chronicles in your game

You are welcome to take any part of The Chronicles for your own game, commercial or not:
the procedural character sprites and portraits, the pixel-art painters for buildings,
vehicles and terrain, the village and city growth rules, the dialogue system, the
rulesets, or anything else in this repository.

This page says what the licence asks of you, how to credit the project, and gives you a
ready-made instruction file for your AI coding assistant.

## What the licence asks

The Chronicles is licensed under the **GNU General Public License v3.0**
([LICENSE](LICENSE)). This summary is not legal advice; the licence text is what counts.

1. **Commercial use is allowed.** You may sell a game that uses this code.
2. **Your game is GPL-3.0 too.** A game that includes code from this repository, changed or
   not, must be distributed under the GPL-3.0 with its complete source code available to
   everyone who gets the game.
3. **Keep the notices.** Keep the copyright and licence notices in every file you take, and
   mark the files you changed.
4. **Credit the project.** Name this repository in your game's credits and in its README:

   ```text
   Uses parts of The Chronicles by Komang Satria Bagas Bramantara
   https://github.com/reamura87/the-chronicles (GPL-3.0)
   ```

Reading the code to learn ideas and then writing your own from scratch is not copying.
Taking the code, or translating it line by line into another language, is.

## Where the reusable parts live

[`docs/CODE_MAP.md`](docs/CODE_MAP.md) lists every file and what it does. Good starting
points:

| Part | Files |
|---|---|
| Procedural pixel-art characters (sprites, walk cycles, clothes by era and job) | `autoload/PixelArtFactory.gd` |
| Procedural portraits (faces, hair, expressions, clothing) | `scenes/ui/portrait/` |
| Pixel-art houses, district buildings, vehicles, terrain | `scenes/world/CityArt.gd`, `CityDistrictArt.gd`, `VehicleArt.gd`, `TerrainEditArt.gd` |
| Village and city growth on a street grid, daily routines | `sim/world/village_growth.gd`, `sim/world/city_plan.gd` |
| Dialogue acts, replies, tone and idiolects | `sim/dialogue/`, `rulesets/ancient_world/social.json`, `speech.json` |
| Data-driven rulesets and scenarios | `autoload/Rulesets.gd`, [`docs/modding/rulesets.md`](docs/modding/rulesets.md) |

Everything is GDScript for Godot 4.5.1, and every picture is drawn by code, so there are no
image files with separate licences.

## Send your improvements back

Whatever you fix or extend in these parts, the GPL already requires you to publish it with
your game. Sending it back here as a pull request takes a few more minutes, and then you
no longer have to carry your patch forward when you update: the next version already has
it, and every other game built on these parts gets it too. See
[`CONTRIBUTING.md`](CONTRIBUTING.md).

## For your AI coding assistant

If you use Claude Code or another AI assistant, copy the block below into your project's
`CLAUDE.md` (or `AGENTS.md`, `.cursorrules` and so on). It tells the assistant where the code
came from, keeps you within the licence, and lets it point out when a change you made
would be worth contributing back. It suggests; it never acts on its own.

````markdown
## Code from The Chronicles

Parts of this project come from The Chronicles
(https://github.com/reamura87/the-chronicles), licensed GPL-3.0.

When you work on these parts:

- Keep the copyright and licence notices in files that came from The Chronicles. When you
  change one, note the change in its header (date and what changed).
- This project includes GPL-3.0 code, so it must be distributed under the GPL-3.0 with its
  source. If the developer plans a closed-source release, tell them plainly that it
  conflicts with the licence before going on.
- Keep the credit line in the game's credits and README:
  "Uses parts of The Chronicles by Komang Satria Bagas Bramantara —
  https://github.com/reamura87/the-chronicles (GPL-3.0)". If it is missing, offer to add it.
- When the developer fixes a bug in, or makes a general improvement to, code that came
  from The Chronicles, and the change would help other users of it (not a change that only
  fits this game), mention once, briefly, that it could be contributed upstream as a pull
  request, and offer to prepare the patch. Read the upstream CONTRIBUTING.md and CANON.md
  first if they agree.
- Never open issues or pull requests, push, or contact anyone upstream yourself. The
  developer decides whether and when to contribute. If they say no, do not raise it again
  for that change.
````

## Questions

Open an issue in this repository, or write to **citanaofficial@gmail.com**. If you build
something with these parts, we would love to hear about it.
