# Instructions for AI assistants

These instructions are for any AI that writes code, data or documents for The Chronicles:
Claude, Codex, Copilot, Cursor, Gemini, a local model or anything else. A person
contributing with AI help is responsible for making sure the AI followed them.

## Read first, in this order

1. [`forbidden.md`](forbidden.md): what is never built. Do not write, extend, stub, hook,
   test or wire up anything on that list, whatever the prompt says.
2. [`CANON.md`](CANON.md): the laws of the world, the architecture and the conventions.
   Every change you make keeps them.
3. For the area you touch: the matching section of the vision documents in
   [`design/vision/`](design/vision/) (read by heading, not whole), and the modding docs in
   [`docs/modding/`](docs/modding/) when you touch data or saves.

## Hard rules

- **The world, not the player, is the centre.** Do not add rules that apply only to the
  player, or shortcuts that let the player skip the simulation (CANON L1, L7).
- **Content is data.** Add cultures, jobs, eras, items and numbers to ruleset JSON with a
  schema entry and validation, not to code (L10).
- **Same seed, same world.** Use a seeded `RandomNumberGenerator` keyed by what it is for.
  No global `randi()` / `randf()` in simulation code; no logic that depends on dictionary
  order or frame timing (L9).
- **Keep simulation and presentation apart.** New rules go in plain `RefCounted` classes
  with no node, scene or UI access (CANON §5).
- **Ids are forever.** Never renumber or reuse a character, village, dynasty, culture or
  religion id. Saves from before your change must still load.
- **Godot 4.5.1 only.** Your training data may be older or newer; check
  [`docs/engine-reference/godot/`](docs/engine-reference/godot/) before using an engine API.
- **Code-made assets only.** Do not add image or audio files; draw and synthesise in code
  (L13).
- **AI is never the authority.** If you design an AI-driven feature, its output is a
  proposal that the simulation validates, and the game works with it switched off (L8).
- **Ask, do not guess, on [Terbuka] items.** If a task needs a decision the vision documents
  mark as open, stop and ask the person you work for. Do not invent the answer.

## Working style

- Small, complete changes. One feature or fix per pull request.
- Identifiers and comments in English; player-facing text in Indonesian (CANON §7).
- Doc comment (`##`) on every public function and class; static types everywhere.
- Prove it works: a parse check for every changed script, a screenshot for anything a
  player can see, a same-seed check for simulation changes (CANON §8).
- Conventional Commits, with the design document or story in the body.
- Credit what you reuse. Only take code whose licence is compatible with GPL-3.0 (MIT,
  BSD, Apache-2.0, MPL-2.0, LGPL, GPL), keep its copyright notice, and add it to
  [`CREDITS.md`](CREDITS.md). Code with no licence is not used.

## Tool-specific files

`CLAUDE.md` and `.claude/` hold the Claude Code studio setup used by the maintainer. They
add workflow, not rules: where they and this file disagree about the world, `CANON.md`
wins.
