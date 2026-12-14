# Security Policy

## Supported versions

The Chronicles is in early development. Security fixes go to the `main` branch only;
forks and older commits are not supported.

## Reporting a vulnerability

**Do not report security vulnerabilities in public GitHub issues.**

Email **citanaofficial@gmail.com** with the subject `[Security] The Chronicles`, and
include:

- what the problem is and which files or features it affects;
- the steps to reproduce it (a save file, world file or ruleset that triggers it helps);
- what an attacker could do with it;
- a fix, if you have one in mind.

The project has one maintainer, so please be patient. The aim is to acknowledge a report
within a week and to agree on a fix and a disclosure date with you after that.

## What is in scope

The game runs locally and offline. The realistic risks come from files players share and
from code that contributors add.

- **Shared files.** A save file, world file (`infinite_world.dat`) or ruleset (mod) from
  someone else that crashes the game in a way that can be exploited, reads or writes files
  outside the game's user folder, or runs code.
- **Contributed code** that makes undisclosed network requests, collects personal data,
  or reads or writes outside the game's own folders.
- **The development tooling** in `.claude/` (hooks, skills and agent definitions) that
  runs shell commands or makes network requests that are not disclosed, reads secrets or
  environment variables it does not need, or lets an AI assistant bypass the user's
  confirmation.

## Out of scope

- Bugs in the Godot engine itself: report them to the
  [Godot security team](https://github.com/godotengine/godot/security/policy).
- The behaviour of Claude or Claude Code: report it to
  [Anthropic](https://www.anthropic.com/security).
- Cheating in your own single-player game, such as editing your own save.
- Problems that need physical access to the player's machine.

## Disclosure

Please give the maintainer a reasonable time to ship a fix before you disclose a
vulnerability publicly; 90 days is the usual upper limit. Reporters are credited in the
changelog unless they ask to stay anonymous.
