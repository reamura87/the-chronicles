# THE CHRONICLES — Content Boundaries and Filtering

**Document:** `CONTENT_BOUNDARIES.md`
**Status:** Design draft
**Related:** `forbidden.md` (list of items that are not built), `NPC_SYSTEM.md` section 15, `THE_CHRONICLES_GRAND_DESIGN.md`

---

## 0. How to read this document

| Tag | Meaning |
|---|---|
| **[Decided]** | Explicitly chosen by the project owner |
| **[Proposed]** | Outcome of design discussion, recommended but not yet locked |
| **[Open]** | Not yet decided |

- **Source of the list:** the items that are not built are written only in `forbidden.md`. This document does not repeat its contents; it explains **how the engine behaves toward that absence**.
- Code snippets illustrate structure; they have not been compiled or run.

---

## 1. Goals

This game is a free simulation: the world repays the player according to their deeds. Some things are not built at all. The goals of this document:

1. Content that is not built **does not appear in the display, the data, or the AI output path**.
2. Its absence **does not disrupt the system**: no holes in the logic, no crashes, no odd NPC behavior.
3. These limits are **enforced by the engine and CI**, not only by contributors' good intentions.

---

## 2. Principles **[Proposed]**

1. **Absence is a normal condition, not an error.** An action or event type that is not registered is the same as not existing in the world.
2. **All actions and event types come from a closed data registry.** Subsystems read the registry; there is no branching on fixed lists in code, so there are no "empty" branches.
3. **No hooks or placeholders** for things that are not built. The mechanisms in this document are general and do not prepare structure for prohibited categories.
4. **Filtering happens before state changes.** What is blocked never becomes an event, memory, relationship, or consequence. Not "it happens and is then hidden".
5. **Presentation does not affect the simulation.** Disguising or hiding the display happens only on the client, so determinism, saves, and replays are unaffected.
6. **One path for all actors.** The player, NPCs, and institutions use the same validator, so the limits apply to all of them.
7. **Full freedom for realism [Decided].** Everything that falls within realism (war, famine, crime, punishment, death, grief, violence between adults) is included for the sake of freedom of play. Only things very far outside that domain are recorded in `forbidden.md` and not built.

---

## 3. Five layers of guards

### 3.1 Closed registry

```rust
// illustration
struct ActionDef { id: ActionId, target_constraints: Constraints, ... }
registry: HashMap<ActionId, ActionDef>      // the only source of action kinds
```

- Appraisal, utility, legal consequences, memory, and text realization all read the registry.
- **Event types, NPC backstory categories, and ledger entry types** also come from the registry. A category that is not registered cannot appear in the ledger, does not exist in the backstory generator, and does not exist in the relationship impact table.
- Iteration over the registry must be ordered (sorted IDs) so it stays deterministic.

### 3.2 Command validator

```
validate(cmd) → Allowed | Rejected(reason_code)
```

- A command with an unregistered `act` is rejected with no effect.
- `target_constraints` are enforced **for all actors**. Example: harmful-type actions carry the constraint `target.life_stage >= Adult`. NPCs and institutions use the same validator, so no NPC can attack a child, not only the player.
- A rejection **records nothing** to the ledger, does not trigger appraisal, and is not known to NPCs. The world behaves as if the command was never sent.

### 3.3 Free-text parser

- Lexicon matching maps only to registered `act`s. Text that does not match, or matches something unregistered, produces `NoAct`.
- The interface shows a neutral, uniform message, for example "That action is not available in this world", **without repeating or explaining** the blocked content.
- `NoAct` does not change state, does not make NPCs react, and is not recorded as a claim or memory.

### 3.4 AI path

- Output from the classifier (Tier 1) and the LLM (Tier 2) are **proposals** that pass through the same registry and validator.
- LLM output for text refinement is filtered against the lexicon and content rules; if it fails the filter, the grammar-generated version is used.
- The real enforcement is in the validator, not in model compliance.

### 3.5 Content packs and mods

- Content packs (lexicon, actions, cultures, presets) are validated against the schema and registry **at load time and in CI**.
- A pack that tries to add actions or categories outside what is allowed is **rejected in full** with a clear report, not partially accepted.
- These limits are referenced in `CONTRIBUTING.md`, `CANON.md` and `AGENTS.md` so that community contributions and AI assistance follow the same rules.

---

## 4. Relationships between characters: facts and consequences, not scenes **[Proposed]**

- Marriage, infidelity, and offspring are C0 ledger entries: `Union`, `Betrayal` (with a large relationship impact), and `Birth` from a *hazard rate* process. There is no "scene" stage between them.
- The interface shows outcomes (partner status, birth news, gossip, family reactions). Time passes through neutral jumps ("a few months later").
- The text realizer uses frames from facts (who, what, when) and does not depict scenes.
- There is no explicit sexual content in the data, text, or display.

---

## 5. Children **[Decided]**

- **The age of adulthood** is an engine constant (`ADULT_AGE`, default 18), not a culture parameter, and cannot be overridden by mods.
- Harmful-type actions reject targets below that limit through `target_constraints`, with no per-culture exceptions.
- **Teen romance [Decided 2026-12-13]:** below `ADULT_AGE`, there is only attraction, confession, and simple dating, and **only between peers** (both below `ADULT_AGE`, an age gap of at most `TEEN_PEER_MAX_GAP`, default 2 years). No intimate touching and no scenes. Never between an adult and a child. All other romantic actions are only for two adult parties. Enforced by the validator for all actors; consistent with `NPC_SYSTEM.md` 14.8 and 15.3.
- Historical cultures that practiced betrothal from childhood are modeled only as an **abstract alliance contract between families**. There is no simulation of romance or intimacy until both parties are adults.
- **Child deaths** may still exist as realism (disease, famine, accidents), as in the case of a mother who loses a child. That is a natural process on the *hazard rate*, not the result of an attack.
- **Grief narration** is shown as facts and emotional reactions, without detailed depiction.
- **[Decided]** Violence against children is not built and is recorded in `forbidden.md`. The hazard of death from violence (including war and mass violence) applies only to adults; children are affected indirectly (loss of parents, displacement, famine, disease).
- **NPC backstories:** there are no child-abuse events in the backstory generator, the ledger, or the relationship impact table. Difficult childhood experiences are represented only as **childhood adversity**, an abstract parameter that shifts temperament, regulation, and attachment, with no events or scenes.
- These provisions apply to all actors, including NPCs and institutions (war, punishment, family disputes).

---

## 6. Sins that are still built: tiered display **[Proposed]**

Deeds such as killing, abusing, burning, desecrating graves, or stealing remain part of the simulation. How they are displayed can be configured without touching state:

```
Event.presentation = Full | Muted | Narrative | Hidden      // chosen by the client, not the sim
```

| Level | Content |
|---|---|
| Full | full animation and effects (for example wound and blood effects) |
| Muted | effects toned down, without wound detail |
| Narrative | only brief text and gesture signals |
| Hidden | only the outcome in the interface and journal |

- Per-category settings (violence, grief, death) in the player settings, with defaults set by the project owner.
- Because this is only in the display layer, changing it does not affect simulation results or replays.

---

## 7. Dangerous instructions and hate speech **[Proposed]**

- **Recipes, poisons, explosives, and weapons** are modeled through **fictional ingredients and effects** (fictional ingredient names and quantities, results as game properties). There are no real-world ingredients or procedures in the data, and no reaction chains that imitate real chemistry. The technology and culinary blueprint validators work on these fictional properties.
- **Lexicon, cultures, and religions** contain only fictional entities (rooted in the ancient Nusantara). Free text that names real groups has no counterpart in the concept graph, so it is treated as a neutral word with no charge and is not turned into insults or propaganda.
- Desecrating idols and insulting fictional gods may still exist, with consequences inside the game.

---

## 8. Additional safety nets

- **Automatic content manifest:** at build time, generate `content_manifest.json` listing the themes that actually exist (violence, death, grief, theft, and so on) from the registry. Makes labeling on GitHub, itch.io, and game stores easier.
- **Legal notes outside the game:** the GPL-3.0 license and hosting-site rules still apply, including labeling or age ratings for adult content.
- **AI assistant system messages** include the same limits, as an extra layer on top of the validator.

---

## 9. Testing **[Proposed]**

| Test | Checks |
|---|---|
| Command fuzzing | random commands (random actors and targets) never reach a prohibited path |
| Age property test | for all actors and targets, a harmful-type action against a target below `ADULT_AGE` is always `Rejected`; romantic actions are always `Rejected` unless both parties are adults, or both are peers below `ADULT_AGE` for attraction, confession, and simple dating only |
| Long simulation | after 100 world years, there is no event or ledger entry with a type outside the registry |
| Content pack regression | a sample pack with actions outside the registry is rejected in full |
| `NoAct` | unmapped text does not change state, memory, or NPC behavior |
| Determinism | the validator and registry are pure functions of data and state |
| Display | changing the presentation level does not change the simulation state hash |

---

## 10. Risks and open items

| Item | Status | Notes |
|---|---|---|
| Violence hazard for adults only | **[Decided]** | Set by the project owner; recorded in `forbidden.md` (section 5) |
| Leakage through mod packs | Risk | Validate packs in CI and at load time; reject the entire pack if it violates |
| Leakage through AI output | Risk | Registry + validator + output filter; fall back to grammar |
| Ambiguous free text | Risk | `NoAct` when unmapped; do not guess toward a heavier action |
| Default display of dark content | **[Open]** | Set by the project owner per category |
| Labeling on distribution platforms | Risk | Use `content_manifest.json` to compose descriptions and ratings |
| The `forbidden.md` list changes | Risk | Changes to the list must be followed by updates to the registry, tests, and this document |
