# Dynasty, traits and eras

Status: design, 2026-12-09. Decided with the project owner in conversation; nothing here
is built yet. Workflow is `minimal`, so this is a design note beside
`design/game-brief.md`, not a GDD.
Related: [docs/modding/world-file.md](../docs/modding/world-file.md) (the world data these
systems live in), [forbidden.md](../forbidden.md).

## 1. One character, one era, and succession

A player character lives in one era. When the character dies, the player chooses how
to go on:

| Choice | What happens | Available when |
|---|---|---|
| **Continue as your child** (*Lanjut sebagai anak*) | Play one of the character's children at once. Same era, no time skip. | The character has a living child. |
| **Rise with your descendants** (*Naik zaman dengan keturunan*) | Time skips to the next era. The whole world is simulated through the skip (births, deaths, villages growing, merging, razed, cultures advancing or forgotten). Play a descendant: a grandchild, great-grandchild or later. | The character married or had children, and the line survives the skip. |
| **Another character** (*Karakter lain*) | Play any other character in the same world. | Always. |

Rules:

- With no spouse and no child, the first two choices are shown but unavailable, with the
  reason.
- **The era-raiser stays.** A character who raises their own culture to the next era
  keeps living in the new era. This is the one way a character sees two eras.
- **The world's average era** rises by at most one era per player character.
- **World events** are the exception to that limit: a historical event can move the
  whole world forward at once. They belong to the late game (an industrial revolution, a
  modern age), which is not built. The rule is written down now so the simulation leaves
  room for it.

## 2. Traits

### At the start
The player designs their character's traits, in the spirit of Crusader Kings 3 but
deeper:
- A point budget. Strong traits cost points, and flaws give points back.
- Layers:
  - **temperament** (watak): brave, patient, wrathful;
  - **skills** (kemampuan): hunting, craft, speech, learning;
  - **beliefs** (keyakinan): how they see ancestors, gods and strangers;
  - **habits** (kebiasaan).
- Traits can conflict and combine. The trait list lives in the ruleset (`traits.json`),
  so mods can add their own.

### Children
- Children inherit their **looks** from their parents (skin, hair and face, with a little
  chance). They inherit **no traits**.
- A child's traits form from three sources over their childhood:
  1. **Upbringing by the player:**
     - what the child is taught;
     - who teaches them (a parent, an elder, a school);
     - what the child is allowed to do.
  2. **Culture:** what the culture prizes, and its customs.
  3. **Surroundings:**
     - the village and its tier;
     - what the child lives through, such as famine, war, a death or a festival;
     - the people around them.
- The same applies to every character in the world, simulated by rules. A child raised
  in a warlike culture through a famine grows up differently from one raised in a
  trading town.

## 3. Era progress from people, not only resources

Raising a culture's era costs natural resources (as today) **and educated people**:
- Buildings for learning come in tiers: a place of learning, a school, a college, a
  university, and a *kemahaguruan*. Each culture names them its own way, by era.
- Educated people are a resource. An era needs a number of them, and techs need people
  with the matching knowledge.
- A player who starts or continues as a child can go to school, and their schooling
  shapes their traits (section 2).
- [forbidden.md](../forbidden.md) holds for every child, the player's own included:
  children are never targets of violence.

## 4. Era intervention (anachronism)

When the player brings an object, or talks about knowledge, far ahead of the local
culture's era, that culture gains **anachronism pressure**:
- The pressure gives the culture a chance of an **unnatural leap**: a tech it has no
  prerequisites for. For example, an iron-age culture works out firearms because the
  player carried one.
- How strong the push is depends on:
  - how far ahead the object or idea is;
  - how much of it the culture saw: a glimpse, use, or the object left behind;
  - how many people saw it;
  - how learned the culture is (section 3).
- A leap has costs:
  - the knowledge is half-formed (weaker, unreliable);
  - it can destabilise the culture (unrest, the old order resisting);
  - it spreads to neighbours through trade and rumour;
  - it is written into history (an `events` entry), so later generations remember who
    brought it.
- This is a sin-and-consequence system like the others (see the brief, *Freedom &
  consequence*). The player is free to do it, and the world answers.

## 5. AI

The game is too complex to script by hand, so decisions are made by AI in two layers.

**Rule AI: the core, always on**
- Rules and scores decide:
  - the world simulation (section 1's time skips and the background tick);
  - what villages do (grow, merge, raze, trade, war);
  - how traits form (section 2);
  - the outcome of era intervention (section 4).
- It works offline and is deterministic from the world seed (the same seed and choices
  give the same history).
- Its weights live in ruleset JSON, so mods can tune it.

**LLM: optional, on top**
- A language model, run locally (for example through Ollama) or with the player's own
  API key, can:
  - write ancestor lore and history as people tell it;
  - give characters freer dialogue;
  - judge era-intervention cases the rules do not cover.
- **The game is complete without it.** Every LLM use has a rule or template fallback,
  and the LLM never decides anything the save depends on without the result being
  written to the world file.
- Nothing is sent anywhere unless the player configures a model.

## 6. Order of work

These systems need the world file first. They join its steps
([world-file.md](../docs/modding/world-file.md)):

| This design | Needs world-file step | Join point |
|---|---|---|
| Succession choices (1) | 3, population with ids; 5, history | after step 5 |
| Time skip with simulation (1) | 6, simulation tick | with step 6 |
| Trait design at start (2) | 2, culture definitions | after step 2 |
| Traits forming in children (2) | 5, history | after step 5 |
| Education buildings and educated people (3) | 6, simulation tick | after step 6 |
| Era intervention (4) | 6, cultures with their own techs | after step 6 |
| Rule AI (5) | grows with steps 3, 6, 7 | throughout |
| Optional LLM (5) | 8, lore from history | with step 8 |
| World events, late game (1) | late eras in the ruleset | later |

## Open questions

- Era length in years, and how long a time skip simulates (balance; measured in step 6).
- How many traits a character has at most, and the point budget (balance).
- Which LLM interface: one local endpoint (OpenAI-compatible) covers Ollama and most
  others. This needs deciding before the LLM step.
