# Contributing to The Chronicles

Thank you for wanting to build this world with us. Contributions of every kind are
welcome: code, rulesets and scenarios, design, tests, bug reports and documentation.

## Before you start

1. Read [`CANON.md`](CANON.md). It is short, and every pull request is reviewed against it.
2. Read [`forbidden.md`](forbidden.md). Pull requests that touch anything on it are closed.
3. Using an AI assistant? Give it [`AGENTS.md`](AGENTS.md) before it writes anything. You
   are responsible for what it produces.
4. For anything bigger than a fix, open an issue first and say what you want to build. If
   it needs a decision the vision documents mark **[Terbuka]** (open), the owner decides it
   in the issue before code is written.

## What makes a good contribution

- **A new scenario or culture as data.** Rulesets are the easiest way to add to the world:
  [`docs/modding/rulesets.md`](docs/modding/rulesets.md).
- **A system from the vision documents**, built in small steps, each one playable.
- **Bug fixes** with the steps that reproduce the bug.
- **Tests and tools** that prove determinism, old-save loading and the content boundaries.

## Pull requests

- One change per pull request, with a clear title in
  [Conventional Commits](https://www.conventionalcommits.org) form (`feat: ...`, `fix: ...`).
- Fill in the checklist in the pull request template. It is the canon check.
- Show it working: the parse check output, and a screenshot for anything a player sees.
- Code you did not write: name its source and licence. Only GPL-3.0-compatible code is
  accepted (MIT, BSD, Apache-2.0, MPL-2.0, LGPL, GPL), with its notice kept and an entry in
  [`CREDITS.md`](CREDITS.md).

## How decisions are made

The project has one maintainer, `@reamura87`, who has the final word on what the world is
and what gets merged, the way Linux has a maintainer. The canon changes only through an
issue and a decision recorded in its decision log (`CANON.md` §10).

## Licence of contributions

By contributing you agree that your contribution is licensed under the GNU General Public
License v3.0, the licence of this project.
