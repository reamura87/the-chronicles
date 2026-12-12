## What this changes

<!-- One or two sentences. Link the issue or design section it serves. -->

## Canon check

See [`CANON.md`](../CANON.md). Tick each line, or explain why it does not apply.

- [ ] Nothing from [`forbidden.md`](../forbidden.md) is built, prepared or hooked.
- [ ] The player gets no rule NPCs do not have, and NPCs get none the player does not (L1, L7).
- [ ] New content (cultures, jobs, eras, numbers) is ruleset data with a schema, not code (L10).
- [ ] Simulation randomness is seeded and keyed; the same seed gives the same world (L9).
- [ ] New simulation rules live in plain classes with no node or UI access (§5).
- [ ] No id is renumbered or reused, and saves from before this change still load (L3).
- [ ] No image or audio files are added; assets are made in code (L13).
- [ ] Any AI involvement only proposes; the game works with AI off (L8).
- [ ] Godot 4.5.1 APIs only; checked against `docs/engine-reference/godot/`.
- [ ] Reused code has a GPL-3.0-compatible licence, keeps its notice and is in `CREDITS.md`.

## Proof

<!-- Parse check output, a screenshot for anything visible, and for simulation changes,
the same-seed check. -->

## Written with AI?

- [ ] Yes — the assistant was given `AGENTS.md`, and I reviewed every line.
- [ ] No.
