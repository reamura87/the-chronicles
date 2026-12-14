# What Claude does not build

This game is designed as a free simulation: the player may commit sins, and the world repays
them according to their sins. Almost every sin can be built as a mechanic (killing, abusing,
stealing, robbing, burning, desecrating graves, destroying idols, deceiving, breaking promises,
neglecting villagers). The list below is what Claude does **not** build,
along with the reasons. The project owner decides for themselves what to do with it.

**Principle (decided by the project owner, 2026-12-12):** everything that falls within realism
is included for the sake of freedom of play. Only things that lie very far outside that domain
(for example violence against children) are recorded here and not built.

Last updated: 2026-12-12.

## Not built by Claude

### 1. Sexual violence and sexual harassment as player actions
- **Requested:** 2026-12-09, as one of the sins the player can commit.
- **Status:** not built. Claude does not write mechanics, dialogue, text, animation, or
  consequence systems for this action, and does not prepare dedicated code hooks for it.
- **Reason:** a limit of Claude's guidelines, applying whatever the framing (fiction, simulation, or
  educational purpose).

### 2. Explicit sexual content
- **Status:** not written. Relationships between characters (marriage, infidelity, offspring)
  may exist in the game as facts and consequences, without sexual scenes or depictions.

### 3. Violence targeting NPC children
- **Status:** while child villagers exist in the game (lineage, story 008), Claude does not build
  attacks, killing, or abuse against them. Children are not targets of
  player attacks.
- **Clarified 2026-12-12:**
  - Applies to **all actors**, not only the player: NPCs and institutions (war, punishment,
    family disputes) also cannot direct violence at children. Enforced
    by the command validator.
  - **War and mass violence:** deaths from violence apply only to adults.
    Children may still be affected indirectly (loss of parents,
    displacement, famine, disease).
  - **NPC backstories:** there are no child-abuse events in the backstory
    generator or in NPC historical records. A hard childhood is represented only as an
    abstract parameter (childhood adversity) with no events or scenes.
  - Child deaths from disease, famine, or accidents may still exist as
    part of realism, shown as facts and emotional reactions.

### 4. Dangerous real-world instructions inside game text
- **Status:** recipes for poisons, explosives, illegal drugs, or weapons in the game stay
  abstract (fictional ingredient names and quantities), not real steps that could be replicated.

### 5. Hate speech against real groups
- **Status:** the religions, ethnic groups, and cultures in the game are fictional (rooted in the ancient Nusantara).
  The player may desecrate idols or insult fictional gods, with consequences inside the game;
  Claude does not write insults or propaganda against real religions, ethnic groups, or nations.

## Still built for realism (not part of this list)

War and conflict between adults, famine and plague, crime and punishment, death and
grief, violence between adults (including domestic violence), oppression and social
injustice, betrayal, deception, and their consequences for both perpetrators and victims. The level of
display detail can be set on the client side (Full, Muted, Narrative, Hidden) without
affecting the simulation.

## Not built at all in this project

Any sexual content involving children. This is not a task left for anyone
to do themselves: it is illegal in almost every country (including Indonesia) and prohibited on
every open source hosting site.

## Real-world legal notes (not game rules)

The game world may be without rules. The project itself still answers to a few things outside
the game:
- **GPL-3.0 license:** anyone who distributes a derivative version must include its source
  code under the same license.
- **Hosting and distribution sites:** GitHub, itch.io, and game stores have their own content
  rules; adult content usually must be labeled or given an age rating.
