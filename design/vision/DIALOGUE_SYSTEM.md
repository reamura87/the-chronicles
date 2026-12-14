# THE CHRONICLES — Dialogue and Social Interaction System

**Document:** `DIALOGUE_SYSTEM.md`
**Status:** Detailed design draft. Step 1 built 2026-12-13: `SocialAct`, the closed action registry, the response selector (utility + softmax, keyed RNG splitmix64/FNV-1a), 9 player actions and 7 response actions in `rulesets/<id>/social.json`, the village service in "Urusan Lain" (Other Matters). Differences from sections 14.1 and 15: action data and their sentences are stored in a single `social.json` inside the ruleset (the existing content pack), not yet in `content/acts/` and a separate language pack. NPC affect state is still represented by affection, resentment, wounds, and traits. Step 2 built 2026-12-13: `Realizer` and `Idiolect` (sections 9, 10) with the lexicon and sentence patterns in `rulesets/<id>/speech.json`; gesture narration still comes from `social.json` lines, only speech is realized. Not yet: dialects, taboos, metaphor domains, proposition frames (10.5), and idiolect drift (9.3).
**Related:** `NPC_SYSTEM.md` (sections 11, 13, 14), `CONTENT_BOUNDARIES.md`, `THE_CHRONICLES_GRAND_DESIGN.md`, `forbidden.md`

---

## 0. How to read this document

| Tag | Meaning |
|---|---|
| **[Decided]** | Explicitly chosen by the project owner |
| **[Proposed]** | Outcome of design discussion, recommended but not yet locked |
| **[Open]** | Not yet decided |

Important notes:

- All numbers, coefficients, and worked calculations are **hand-calculated illustrations**. They have not been calibrated or run.
- Code fragments (typed GDScript, JSON, pseudo-code) illustrate structure and are **not yet compiled or tested**.
- Example words and sentences use Indonesian as a stand-in. The languages and cultures in the game are fictional (rooted in ancient Nusantara), so the real lexicon content will differ.
- This document assumes the simulation is separated from presentation via Command/Event and a closed registry (see `CONTENT_BOUNDARIES.md`). The core implementation language is still **[Open]**, and the code skeletons in section 14 use GDScript as an early stage.

---

## 1. Problem and goals

### 1.1 Problem

The current prototype shows dialogue as a text box and a fixed list of choices (for example the list of jobs from the village head). With dozens of social actions the player might take (befriending, feuding, joking, romance, ordering, asking, bargaining, and so on), this approach breaks down:

1. **The menu grows multiplicatively** (action × context × tone). Every new NPC, culture, or situation adds cases.
2. **Text must be varied.** Conversations must not feel uniform across NPCs.
3. **Words carry social meaning.** Coarse language to a noble, a taboo word while declaring love, or a wrong form of address must affect the relationship and the speaker's safety.
4. **Portraits need many expressions** without making an image asset per expression (portraits are generated procedurally).
5. **An LLM is too risky** as a requirement (device load, non-determinism, and social features must stay explicit anyway).

### 1.2 Goals **[Decided, unless stated otherwise]**

- The player can express varied social intents without a bloated menu.
- Word choice (diction) has a real effect on NPC reactions.
- Every NPC speaks differently (a personal language) and reacts differently.
- Dialogue and expressions arise from simulation state (affect, relationships, culture, beliefs), not scripts.
- The whole system works **without an LLM**; ML or an LLM is only optional.
- Portraits get continuous expressions through `FaceParams`.

### 1.3 Non-goals

- Fully understanding arbitrary natural language.
- Letting text determine world state. Text is always derived from simulation decisions.
- Requiring an LLM.

---

## 2. Design principles **[Proposed]**

1. **Intent is separated from input and from presentation.** The simulation knows only `SocialAct`.
2. **Words are data.** Diction, register, taboo, and dialect are simulation variables computed from a tagged lexicon.
3. **Text is a realization, not the source of truth.** Text never changes state.
4. **Actions and words are added through data**, not code (one file per action, lexeme, sentence pattern).
5. **One path for all actors.** NPCs use the same `SocialAct` when replying and when interacting with other NPCs.
6. **No labeled emotions as decision inputs.** Expression and tone are derived from a continuous affective state.
7. **Absence is the normal condition.** An unregistered action or text produces `NoAct` with no effect (`CONTENT_BOUNDARIES.md`).
8. **Determinism.** All selection (patterns, lexemes, micro-expressions) uses keyed RNG so replays are consistent.

---

## 3. System overview

### 3.1 Data flow

```
INPUT                        INTENT                  SIMULATION                       OUTPUT
composer / suggestions / ┌───────────────┐      ┌────────────────────────┐      ┌────────────────────┐
verb browser /        ─► │  SocialAct +  │ ───► │ diction profile →       │ ───► │ reply SocialAct    │
free text / world        │  Utterance    │      │ appraisal → affect →    │      │ + affective state  │
action                   └───────────────┘      │ utility →               │      └─────────┬──────────┘
                                                │ relation/belief/ledger  │                │
                                                └────────────────────────┘                │
                                                                         ┌────────────────┴─────────────┐
                                                                         ▼                              ▼
                                                                  Text realization               Portrait expression
                                                              (grammar + lexicon              (FaceParams + gesture
                                                               + idiolect + frames)            narration)
```

### 3.2 Responsibilities per layer

| Layer | Knows | Must not know |
|---|---|---|
| Input | how the player expresses intent (UI, typing) | world state beyond what the player sees |
| SocialAct | the structure of intent: action, tone, topic, diction | display text, UI widgets |
| Simulation | beliefs, relationships, culture, affect, ledger | how input was given, presentation form |
| Text realization | SocialAct, NPC style features, beliefs that may be mentioned | changing state |
| Presentation | FaceParams, text, gesture narration | determining simulation outcomes |

### 3.3 Flow of one turn (short example)

1. The player picks the `Confess` action, then builds a sentence in the composer.
2. The composer produces a `SocialAct` with an `Utterance` (chosen slots + diction profile).
3. The Command validator checks that the action is registered, the authority, and target constraints.
4. NPC appraisal uses the social-action dimensions (`face_threat`, `intimacy_claim`, ...) plus the diction dimensions (`register_mismatch`, `taboo_offense`, `accommodation`, `comprehension`).
5. NPC affect is updated, then the NPC chooses a reply via utility and softmax.
6. The reply is a `SocialAct` (for example a gentle `Accept` or a harsh `Refuse`).
7. The Realizer builds a sentence from the grammar, lexicon, the NPC's idiolect, and affect.
8. The mapping from affect to `FaceParams` and gesture narration follows in parallel.
9. The result updates relationships, beliefs, and the ledger.

A full example with numbers is in Appendix A.

---

## 4. SocialAct

### 4.1 Schema **[Proposed]**

```
SocialAct {
  id: int                       # event sequence number
  actor: int                    # npc_id (the player also has an id)
  target: int                   # npc_id or group
  act: StringName               # registry key, e.g. &"Joke"
  topic: Proposition?           # optional
  manner: Manner                # tone
  channel: Speech | Gesture | Touch | Gift
  utterance: Utterance?         # only for the Speech channel
  context: { place_id, audience: [npc_id], setting, tick }
}

Manner {
  warmth:     float  # -1 cold .. +1 warm
  dominance:  float  # -1 submissive .. +1 dominating
  directness: float  # -1 implicit .. +1 direct
  humor:      float  # -1 serious .. +1 playful
  intensity:  float  #  0 weak   ..  1 strong
}
```

Physical actions in the world (giving items, touching, driving someone away, and so on) live in the world action registry and use their own appraisal path (see 4.6). `SocialAct` focuses on communication.

### 4.2 Tone axes (manner)

| Axis | −1 / 0 / +1 | Main effect on the simulation | Effect on presentation |
|---|---|---|---|
| warmth | cold / neutral / warm | `affection`, `trust`, judgment of sincerity | choice of warm lexemes, mouth and cheek expression |
| dominance | submissive / equal / dominating | `power_claim`, `face_threat` toward a higher-status listener | choice of address, posture in narration |
| directness | implicit / balanced / direct | fit with the cultural script (especially romance and requests) | sentence patterns, use of metaphor |
| humor | serious / neutral / playful | `humor_fit`, risk of being misread | playful particles, expression |
| intensity | weak / – / strong | multiplier on impact to relationship and affect | punctuation, sentence length, gesture |

Tone does not create new actions: "ordering kindly" and "ordering threateningly" are one `Command` with different `warmth` and `intensity`.

### 4.3 Actions defined as data

One file per action (JSON; the final format choice is in section 15):

```json
{
  "id": "Joke",
  "group": "relationship",
  "manner_axes": { "warmth": 0.3, "dominance": 0.0, "humor": 0.6 },
  "appraisal": {
	"face_threat": 0.2,
	"intimacy_claim": 0.4,
	"power_claim": 0.1,
	"humor_fit_weight": 1.0,
	"reciprocity": 0.2
  },
  "channels": ["Speech", "Gesture"],
  "preconditions": ["actor.can_speak", "target.awake", "not target.in_combat"],
  "target_constraints": [],
  "responses": ["Joke", "Accept", "Deflect", "Refuse", "Challenge"],
  "slots": ["address", "core", "particle"],
  "grammar": "joke.*",
  "expression_cue": { "mouth_curve": 0.3, "brow_height": 0.1 },
  "gesture_tags": ["smile_small", "glance_audience"],
  "hint_tags": ["risk_status_gap", "risk_audience"],
  "cooldown_ticks": 30
}
```

Field meanings:

- `manner_axes`: the axes meaningful for this action, with their default values (the UI shows only relevant axes).
- `appraisal`: the base profile fed into appraisal before correction by diction and tone.
- `preconditions` and `target_constraints`: evaluated by the simulation and the validator. Harmful-type actions reject targets under adult age.
- `responses`: the repertoire of plausible responses (adjacency pairs, 4.5).
- `slots` and `grammar`: material for the composer and the realizer.
- `hint_tags`: risk hints that may be shown to the player when the player's knowledge supports it (section 13).

### 4.4 Initial catalog (37 actions) **[Proposed]**

The `ft` (face_threat), `int` (intimacy_claim), and `pow` (power_claim) values are illustrative base profiles.

| Action | Group | Relevant axes | ft | int | pow | Notes |
|---|---|---|---|---|---|---|
| Greet | relationship | warmth, dominance | 0.0 | 0.1 | 0.0 | opener; register most noticeable |
| Farewell | relationship | warmth | 0.0 | 0.1 | 0.0 | closer; can be cold |
| SmallTalk | relationship | warmth, humor | 0.0 | 0.2 | 0.0 | maintaining familiarity |
| Compliment | relationship | warmth, directness | 0.0 | 0.3 | 0.0 | sincerity is judged |
| Thank | relationship | warmth | 0.0 | 0.2 | 0.0 | pays off `obligation_balance` |
| Joke | relationship | warmth, humor, dominance | 0.2 | 0.4 | 0.1 | `humor_fit` and status matter |
| Tease | relationship | warmth, humor, dominance | 0.4 | 0.5 | 0.2 | easily misread |
| Confide | relationship | warmth, directness | 0.1 | 0.7 | 0.0 | self-disclosure |
| Ask | information | directness | 0.1 | 0.2 | 0.1 | a question demands an answer |
| Tell | information | directness | 0.0 | 0.2 | 0.1 | conveys a proposition |
| Gossip | information | warmth | 0.2 | 0.5 | 0.0 | spreads beliefs about a third party |
| Boast | information | dominance | 0.2 | 0.1 | 0.4 | status claim |
| Complain | information | warmth | 0.2 | 0.4 | 0.0 | voices a grievance |
| Warn | information | intensity | 0.1 | 0.3 | 0.3 | warning of danger |
| Request | directive | dominance, directness | 0.3 | 0.2 | 0.2 | asks for an action |
| Command | directive | dominance, intensity | 0.5 | 0.0 | 0.8 | role and authority decide |
| Persuade | directive | warmth, directness | 0.3 | 0.3 | 0.4 | coaxes with reasons |
| Offer | directive | warmth | 0.0 | 0.3 | 0.1 | offers an item or help |
| Bargain | directive | directness | 0.1 | 0.1 | 0.2 | haggling |
| Invite | directive | warmth | 0.1 | 0.4 | 0.0 | invites to an activity |
| Promise | commissive | warmth | 0.0 | 0.4 | 0.0 | creates a `Commitment` |
| Threaten | commissive | dominance, intensity | 0.8 | 0.0 | 0.9 | verbal threat; adult target |
| Apologize | repair | warmth | 0.0 | 0.3 | 0.0 | quality is judged (9.6 NPC_SYSTEM) |
| Forgive | repair | warmth | 0.0 | 0.4 | 0.2 | lowers `resentment` |
| Comfort | repair | warmth | 0.0 | 0.5 | 0.0 | supports an NPC in grief |
| Insult | conflict | dominance, intensity | 0.9 | 0.0 | 0.4 | damages the relationship |
| Mock | conflict | humor, dominance | 0.7 | 0.0 | 0.5 | belittles |
| Flirt | romantic | warmth, humor, directness | 0.2 | 0.7 | 0.1 | the cultural script decides |
| Confess | romantic | warmth, directness | 0.3 | 0.9 | 0.1 | declaring feelings; script and taboo |
| Accept | response | warmth | 0.0 | 0.3 | 0.0 | accepts a request or confession |
| Refuse | response | warmth, directness | 0.3 | 0.0 | 0.2 | the way of refusing is judged |
| Deflect | response | directness | 0.1 | 0.0 | 0.0 | changes the subject |
| Challenge | conflict | dominance, intensity | 0.7 | 0.0 | 0.8 | challenges honor |
| Claim | knowledge | directness | 0.2 | 0.1 | 0.3 | claims a fact or discovery |
| Deceive | knowledge | (disguised) | – | – | – | appears as another action; the hidden truth is recorded |
| Admit | knowledge | warmth | 0.3 | 0.5 | 0.0 | admits a mistake |
| Entreat | directive | warmth, intensity | 0.2 | 0.4 | 0.0 | begs; throws oneself on the other's mercy |

Unregistered actions do not exist in the world (closed registry rule). Adding a new action means adding one data file.

### 4.5 Adjacency pairs (plausible responses)

The registry defines a response repertoire per action so that NPCs do not choose nonsensical responses. The final choice still goes through utility and softmax.

| Player action | Possible responses |
|---|---|
| Greet | Greet, Deflect (ignoring), Refuse (refusing to talk) |
| Ask | Tell, Deflect, Refuse, Ask back, Claim (answering with a claim) |
| Request | Accept, Refuse, Bargain, Deflect, Challenge |
| Command | Accept (obey), Refuse, Challenge, Entreat, Deflect |
| Offer | Accept, Refuse, Thank, Bargain |
| Joke / Tease | Joke back, Accept (laugh), Deflect, Refuse (not funny), Challenge |
| Compliment | Thank, Deflect (self-deprecating), Compliment back, Refuse (disbelief) |
| Confess | Accept, Defer to family (when the script requires it), gentle Refuse, harsh Refuse, Deflect |
| Insult / Mock | Insult back, Challenge, Deflect, Apologize, Entreat, Refuse to talk |
| Threaten | Entreat, Challenge, Accept (comply), Deflect, call for help (world action) |
| Apologize | Forgive, Refuse, Deflect, Bargain (ask for compensation) |
| Claim | Accept, Refuse, Ask (ask for proof), Mock, Challenge |
| Confide | Comfort, Accept, Deflect, Gossip (betraying the confidence) |

### 4.6 Social actions versus world actions

| Aspect | SocialAct | World action |
|---|---|---|
| Content | communication (words, gestures, tone) | physical change (giving, touching, driving away, hitting) |
| Registry | social action registry | world action registry |
| Appraisal | base profile + diction + tone | world profile (threat, benefit) |
| Source in the UI | composer, suggestions, verb browser, free text | context menu on characters and the world |

Both pass through the same validator, with target constraints that apply to all actors (`CONTENT_BOUNDARIES.md`).

### 4.7 Conversation as a sequence of turns

```
ConversationState {
  participants: [id], place, setting,
  topic_stack: [Proposition],        # active and pending topics
  pending_questions: [PendingQuestion],
  turn: int, last_acts: ring<SocialAct>,
  mood_trace: [valence per turn]     # mood trend
}
```

- **Turns:** the player sends a `SocialAct`, the NPC responds within a certain window (which may be silence or a gesture). NPCs can also initiate (opening a topic from a belief, asking about an open thread).
- **Interruption:** world events (threats, a third person, urgent needs) can cut the conversation short.
- **Ending:** `Farewell`, distance, interruption, or the NPC decides to leave because the conversation's utility drops below a threshold (boredom, another urgent goal, discomfort).
- **Loop prevention:** a repetition penalty on actions and topics, and a limit on turns without progress.

---

## 5. Input layer: many paths to the same SocialAct

All paths produce the same structure and pass through the same validator. The player may use any path at any time.

### 5.1 Contextual suggestions (3–6 choices) **[Proposed]**

A short list of the actions most relevant right now, computed by the simulation (only from information the player legitimately knows):

```
score(act) = w1 * stage_fit(act, relationship_stage)
           + w2 * topic_continuity(act, topic_stack)
           + w3 * mood_fit(act, visible_npc_mood_trace)
           + w4 * opportunity(act, situation)      # a question is waiting, there is an item to haggle over, etc.
		   + w5 * player_habit(act)                # the player's habits (small)
		   - w6 * repetition_penalty(act, last_acts)
		   - w7 * known_risk(act, NPC)             # risks the player already knows
```

- Questions awaiting an answer (`PendingQuestion`) get a large weight so that responding to the NPC is always easy to reach.
- Results map to the number shortcuts already in the interface (1–6).

### 5.2 Verb browser

A "More" button opens categories (Social, Ask, Bargain, Challenge, Romantic, Relationship, Information) based on the `group` in the action definition, with quick search. All registered actions are available; display order only follows relevance. Actions whose preconditions are not yet met are shown dimmed with a short reason.

### 5.3 Tone modifier

After choosing an action, the player can shift the tone with modifier buttons or a small slider. Only the axes in that action's `manner_axes` appear. Quick presets make it easier: `gentle` "gentle" (warmth +, intensity −), `tegas` "firm" (dominance +, directness +), `joking` "joking" (humor +), `cutting` "cutting" (warmth −, directness +, intensity +). Presets are only shortcuts to axis values.

### 5.4 Structured composer (the main path for speech) **[Proposed]**

For actions that involve speech, the sentence is built from swappable slots:

| Slot | Content | Example options (illustration) |
|---|---|---|
| address | form of address or second-person pronoun | "kau", "kamu", "engkau", "Tuan" (Indonesian "you" forms from intimate/blunt to honorific "Sir/Lord") |
| core | the core statement (from the action definition and topic) | "I like being near you" |
| particle | politeness or emphasis particle | "ya", "lho", "mohon" (tag "right?", emphatic "you know", formal "please") |
| metaphor | optional metaphor (domains: nature, hunt, sacred, craft) | "like the morning dew" |
| closer | closing | "if it pleases you", "that is all" |

Composer behavior:

1. **Slots are filled automatically** from the **player character's default style** (the player's idiolect, derived from background and status). The player only changes what matters, so the composer does not feel like a form.
2. **Options are labeled** ("refined", "familiar", "coarse", "taboo here") according to the player's knowledge; a label appears only when the player character knows it (for example when the local culture has been learned).
3. **The character's language competence:** only registers and vocabulary the character has mastered are available. When competence is low, there is a chance of a **slip**: a slot is filled with the wrong form (`honorific_use = Wrong`). The player can learn new vocabulary and registers through experience (hearing, being taught, reading), so social progress takes the form of language ability.
4. **A sentence preview** is always shown before sending, with risk hints for slots known to be dangerous.
5. Slots that are meaningless for the action are not shown.

### 5.5 World actions

Giving, touching, driving away, hitting, and the like are triggered from the context menu on characters in the world, not from the dialogue box. They go into the world action registry and pass through the same validator (section 4.6).

### 5.6 Free text (optional) **[Proposed]**

ML-free pipeline:

```
raw text
 → normalization (lowercase, tidy spaces and punctuation)
 → tokenization
 → light morphological normalization (strip common affixes, per language pack)
 → lexicon matching (trie, longest match)
 → collect tagged lexemes → build diction profile
 → action detection (rules: hints from lexemes, question marks, imperative forms, patterns)
 → preview (chip): "You mean: Invite, warm, familiar register"
 → player confirms or corrects → SocialAct
```

- **Action detection** uses scores from `act_hint` on lexemes, sentence markers (question mark → `Ask`, imperative form + request particle → `Request`, a word declaring feelings + second-person pronoun → `Confess`), and conversation context (an answer to a `PendingQuestion`).
- **Unknown words** are treated as neutral. There is no attempt to understand the full sentence; only socially meaningful things are detected.
- **Ambiguous or unmapped:** the result is `NoAct` with a uniform neutral message, without guessing toward a heavier action and without any effect on state.
- **The player may correct** the action or tone on the chip before sending.
- Optional tier: a small classifier to improve action detection (its output is still a proposal that gets validated, and is recorded as an event when accepted).

---

## 6. Lexicon: words as tagged data

### 6.1 Lexeme schema **[Proposed]**

```json
{
  "id": "addr.kau.v1",
  "concept": "sapaan_kamu",
  "lang": "id-fiksi",
  "dialect": "cakra",
  "surface": "kau",
  "slot": "address",
  "pos": "pronoun",
  "register": 0.15,
  "social_marker": "neutral",
  "warmth": 0.0,
  "intimacy": 0.5,
  "vulgarity": 0.1,
  "taboo": { "cakra": 0.0, "bukit": 0.0 },
  "metaphor_domain": "none",
  "era_min": 1,
  "act_hint": ["Greet"],
  "known_by_default": ["peasant", "warrior", "noble", "elder", "child"],
  "learn_cost": 0.0
}
```

Field meanings:

- `concept`: the meaning, independent of form. One concept has many `surface` forms (dialects, registers).
- `slot`: where the lexeme usually appears (`address`, `core`, `particle`, `closer`, `metaphor`).
- `register`: 0 = coarse/familiar, 1 = very refined/respectful.
- `social_marker`: the speaker group that typically uses it (Peasant, Warrior, Noble, Priest, Child, Elder, Neutral).
- `warmth` (−1..1), `intimacy` (0..1, appropriate only for those who are close), `vulgarity` (0..1).
- `taboo`: taboo level per culture (0..1). Cultures not listed count as 0.
- `metaphor_domain`: Nature, Hunt, Sacred, Body, Craft, None.
- `era_min`: the earliest era in which the word exists (Stone Age vocabulary is short and concrete).
- `act_hint`: action hints for the free-text parser.
- `known_by_default` and `learn_cost`: part of the player's language competence model.

### 6.2 Example: one concept, many forms (illustration)

| Concept | Form | register | Marker | Notes |
|---|---|---|---|---|
| `address_you` ("you") | kau | 0.15 | neutral | familiar or demeaning, depending on status |
| `address_you` | kamu | 0.35 | neutral | common |
| `address_you` | engkau | 0.55 | elder/priest | somewhat formal |
| `address_you` | Tuan / Nyai (titles, "Sir" / "Madam") | 0.90 | noble | mandatory for nobles in certain cultures |
| `request` ("please") | tolong | 0.45 | neutral | request particle |
| `request` | mohon | 0.75 | noble | asking respectfully |

Tiered speech styles (like Javanese ngoko and krama) are modeled exactly this way: one concept, several forms with different registers.

### 6.3 Prioritized lexeme categories

Start with words that **carry social meaning**; other content words may be neutral:

1. forms of address and personal pronouns,
2. titles and kinship terms,
3. request and command markers,
4. politeness and emphasis particles,
5. terms of endearment,
6. insults,
7. taboo words and euphemisms,
8. greetings and closings,
9. metaphors (nature, hunt, sacred, craft),
10. markers of uncertainty or evasion (hedging).

For the initial version, 300–1,000 lexemes per language pack are estimated to cover most social effects.

### 6.4 Language and culture packs

- A **language pack** (`lang`) contains lexemes, grammar patterns, and light morphology rules.
- **Culture** (`culture`) is separate from language: it holds register norms, taboos, courtship scripts, display rules, and a deference scale.
- One language can be used by several cultures (different taboos and norms), and one culture can command several dialects.
- **Dialects** have a distance computed from vocabulary overlap and favorite lexeme choices; this distance affects comprehension (section 8.4).
- For procedural cultures, written forms are generated by a phonotactic generator, while social features (register, taboo) come from culture parameters. The simulation does not care how the word sounds.

### 6.5 Courtship scripts and register norms per culture

```json
{
  "id": "cakra",
  "base_register": { "public": 0.45, "private": 0.30, "ritual": 0.80 },
  "deference": 0.9,
  "courtship": {
	"expected_directness": -0.5,
	"metaphor_pref": ["nature", "hunt"],
	"intermediary": "family",
	"family_approval_required": true
  },
  "taboo_notes": ["menyebut name ayah gadis secara langsung"],
  "display_rules": { "cry_public": 0.6, "anger_public": 0.5, "laugh_loud_elder": 0.7 }
}
```

(Fictional example; the game's cultures are written separately. The `taboo_notes` entry reads "saying the girl's father's name directly".)

---

## 7. Diction profile: from words to features

### 7.1 Profile fields

```
DictionProfile {
  register_level   # weighted average (0..1)
  address_form     # the address lexeme used (or none)
  honorific_use    # Correct | Absent | Wrong
  vulgarity        # 0..1
  directness       # -1..1
  hedging          # 0..1
  taboo_hits       # [(lexeme, taboo_level_in_listener_culture)]
  dialect_markers  # dialect markers
  metaphor_domain  # dominant domain
  unknown_ratio    # share of unknown tokens (for free text)
}
```

The simulation reads only this profile. Surface text is stored only as a source in memory ("they called me 'kau' in public", i.e. used the blunt "you").

### 7.2 Calculation

Register weights by slot (illustration): `address 0.35 · pronoun 0.20 · particle 0.15 · core verb 0.20 · other 0.10`.

```
register_level = Σ (slot_weight * mean_register_of_lexemes_in_slot) / Σ weights_of_filled_slots
```

- `honorific_use`:
  - `Absent` when the `address` slot is empty even though the listener's status requires one,
  - `Wrong` when the form used is below the minimum required for that listener,
  - `Correct` when it meets the requirement.
- `directness`: shifts toward implicit when there are metaphors and hedging markers, toward direct when the core statement has no softeners.
- `taboo_hits`: lexemes that are taboo for the **listener's culture** (not the speaker's).
- `hedging`: density of softening markers (particles, "maybe", "if it pleases you").

### 7.3 Typed GDScript skeleton (illustration, not yet run)

```gdscript
class_name DictionProfiler
extends RefCounted

var _lex: LexiconIndex

func profile(tokens: Array[String], listener: NpcView, ctx: ConvContext) -> DictionProfile:
	var female := DictionProfile.new()
	var weighted_sum := 0.0
	var weight_total := 0.0
	var unknown := 0
	for tok in tokens:
		var lx: Lexeme = _lex.match(tok, listener.dialect)
		if lx == null:
			unknown += 1
			continue
		var w: float = SlotWeights.get_weight(lx.slot)
		weighted_sum += w * lx.register
		weight_total += w
		female.vulgarity = maxf(female.vulgarity, lx.vulgarity)
		var tab: float = lx.taboo_for(listener.culture_id)
		if tab > 0.0:
			female.taboo_hits.append([lx.id, tab])
		if lx.slot == &"address":
			female.address_form = lx.id
	female.register_level = weighted_sum / weight_total if weight_total > 0.0 else -1.0
	female.unknown_ratio = float(unknown) / maxf(1.0, tokens.size())
	female.honorific_use = _honorific(female, listener, ctx)
	return female
```

---

## 8. How NPCs judge diction

The four mechanisms below add appraisal dimensions (`register_mismatch`, `taboo_offense`, `accommodation`, `comprehension`) to the path that already exists in `NPC_SYSTEM.md`.

### 8.1 Register mismatch

```
expected = clamp( base_register(culture, setting)
				  + 0.4 * status_gap          # + when the listener is higher than the speaker
				  + 0.25 * (0.5 - intimacy)
				  + 0.1  * (audience - 0.5) )
delta    = register_level - expected          # negative = too low
```

The status gap and audience components refer to the NPC's beliefs about status and onlookers, not to world truth.

Face threat from words:

```
ft_words  = max(0, -delta) * (0.5 + 0.5*status_gap) * (0.6 + 0.4*audience) * culture.deference
```

Too high (a large positive `delta`) is read as sarcasm, flattery, or keeping one's distance, with an impact on `trust` and `sincerity_belief`.

**Example (illustration):** a peasant addresses a noble as "kau" (the blunt, familiar "you") in public. `base_register=0.40`, `status_gap=0.8`, `intimacy=0.1`, `audience=1.0` give `expected = 0.40 + 0.32 + 0.10 + 0.05 = 0.87`. The utterance register is `0.20`, so `delta = −0.67`. With `deference=0.9`:
`ft_words = 0.67 × 0.90 × 1.0 × 0.9 ≈ 0.54`.
This value enters appraisal as high `face_threat` and `norm_violation`. The NPC chooses a reply from its repertoire (rebuke, ignore, call the guards, punish), and witnesses form the belief "this person is insolent", so reputation emerges without a script.

### 8.2 Face from tone and action

Besides words, tone and action affect face threat:

```
allowed_dominance = 0.3 - 0.8 * status_gap_signed        # + when the speaker is higher
ft_manner         = 0.5 * max(0, manner.dominance - allowed_dominance)
face_threat       = ( act.base_ft + ft_manner ) * (0.6 + 0.4*audience) * culture.deference
					+ ft_words
```

**Example (illustration):** the player jokes (`Joke`, `base_ft=0.2`) with Sekar (a chieftain; `status_gap=0.7`, `audience=0.8`, `deference=0.9`), `allowed_dominance = 0.3 − 0.56 = −0.26`:

| Player tone | dominance | ft_manner | face_threat (without ft_words) |
|---|---|---|---|
| Humble | −0.3 | 0 | 0.2 × 0.92 × 0.9 ≈ **0.17** |
| Dominating | +0.7 | 0.5 × 0.96 = 0.48 | (0.2 + 0.48) × 0.92 × 0.9 ≈ **0.56** |

The same action and words become familiarity or insult depending on tone, status, and onlookers.

### 8.3 Taboo and courtship scripts

```
offense = Σ severity(listener_culture) * npc_conservatism * context(public/private) * (1 - intimacy_with_actor)
```

For romantic actions, judging a confession uses script fit: `script_fit` from `directness`, `metaphor_domain`, channel (direct or through an intermediary), and timing. Acceptance utility uses `script_fit` and `taboo_offense` (the full formula is in `NPC_SYSTEM.md` 14.3). The illustrative example there: a direct confession with a taboo word is accepted ≈ 16% of the time, while an indirect confession with a nature metaphor that fits the script ≈ 85%.

Safe fictional taboo examples: **saying the girl's father's name directly**, **praising loose hair in public**, or **comparing a partner to a sacred game animal**.

### 8.4 Accommodation and comprehension

- **Accommodation:** using the same dialect, idioms, or metaphors as the NPC raises affection and trust, multiplied by perceived sincerity. Excessive imitation in a short time is read as mockery (`overdo`).

  ```
  accommodation = overlap(npc_favored_variants, lexemes_used) * (1 - overdo)
  Δaffection   += k_acc * accommodation * sincerity_belief
  ```

- **Comprehension:**

  ```
  dialect_dist  = distance(speaker_dialect, npc_dialect)        # 0..1
  comprehension = clamp(1 - 0.5*dialect_dist - 0.5*unknown_ratio_for_npc)
  ```

  `comprehension < 1` makes the NPC ask for a repeat or mishear. Such misunderstandings are a legitimate source of conflict or comedy, and the content the NPC receives can differ from what the player meant.

### 8.5 Preventing diction exploits

- **Spamming polite words:** a register far above expectation without a relationship is read as flattery or sarcasm; `sincerity_belief` drops.
- **Repetition:** the same phrase repeated loses its effect (a repetition penalty on sincerity).
- **Sneaking taboo words past in a hidden language:** taboo is computed for the listeners actually present, and witnesses also judge according to their own culture.
- **Population test:** the same utterance to 1,000 NPCs with different profiles must produce a plausible distribution of responses.

---

### 8.6 Implementation notes (2026-12-13)

- `sim/dialogue/diction_judge.gd` runs 8.1 and 8.2 as written, plus the taboo of 8.3 and the flattery of 8.5. The result replaces the action's `face_threat` and multiplies the affection gained.
- The player picks a tone from `social.json` "tones" through the "Nada" (Tone) choice in the menu (5.3, presets only; no slider yet).
- Each culture holds `base_register`, `deference`, `conservatism` and `taboos` in `cultures.json` "speech".
- Words that hurt too much make the NPC "offended" (`tersinggung`; affect term `affronted`) for several days.
- The player's family (parents, siblings, spouse, children) have their own opening greetings, actions, labels, sentences and forms of address. They are never treated as strangers.
- Not yet built: accommodation and comprehension (8.4), onlookers as witnesses who shape reputation, and the 5.4 composer.

## 9. Idiolect: each NPC's personal language

### 9.1 Schema **[Proposed]**

```
Idiolect {
  formality_bias: float          # -0.3..+0.3, shift from the expected register
  verbosity: float               # 0..1
  directness_bias: float         # -1..1
  favored_variants: Dictionary   # concept -> weight per lexeme
  fillers: Array[String]         # "anu", "begini", ... (Indonesian fillers, like "um", "so, like")
  catchphrases: Array[String]    # signature phrases (rare, consistent)
  metaphor_domain_weights: Dictionary  # {Nature, Hunt, Sacred, Body, Craft}
  taboo_avoidance: float         # 0..1, how strongly taboo/vulgar words are avoided
  dialect_id: StringName
  vocab_size: float              # 0..1, breadth of vocabulary (education, age)
  sentence_pattern_weights: Dictionary  # sentence pattern -> weight
}
```

### 9.2 Generation from background

Entirely deterministic from the seed `hash(world_seed, npc_id, "idiolect", key)`:

```
formality_bias = clamp( 0.5*status_norm + 0.3*education + 0.2*culture.formality - 0.5 + N(0, 0.08) ) * 0.6
verbosity      = clamp( 0.4*extraversion + 0.2*age_factor + 0.2*education + N(0, 0.12) )
directness_bias= culture.directness_base + 0.3*(assertiveness - 0.5) + N(0, 0.1)
vocab_size     = clamp( 0.5*education + 0.3*age_factor + 0.2*occupation_verbal + N(0, 0.1) )
```

- `favored_variants`: for every concept that has ≥ 2 forms in the NPC's dialect,

  ```
  w_i ∝ exp( -(register_i - (expected_register + formality_bias))^2 / (2σ²) )
		  * dialect_match_i * (1 + ε_i)             # ε_i from a seed per (npc, lexeme)
  ```

  NPCs used to formality lean toward refined forms, familiar ones toward casual forms, with unique preferences per person.
- `catchphrases`: 0 to 3 phrases from the culture's pool, chosen by traits and occupation.
- `metaphor_domain_weights`: hunters lean toward the hunt domain, farmers toward seasons and harvest, priests toward the sacred.
- **Children** inherit an initial idiolect from their caregivers (`NPC_SYSTEM.md` 14.6) and drift through their social circles.

### 9.3 Change and spread

- **Long-term accommodation:** when an NPC often talks with a speaker they respect or are close to, the `favored_variants` weights shift slowly toward that speaker. New words can be added to the vocabulary.
- **Word diffusion:** the spread of slang, dialect change between villages, and words becoming taboo or refined across generations use the same cultural diffusion model as other creations.
- The idiolect is **not changed by a single utterance**; its drift is slow and recorded in the ledger as slow state.

### 9.4 The player's idiolect

The player character also has an idiolect derived from background (status, culture of origin, education). This idiolect becomes the **composer's automatic fill** (5.4) and keeps the player's speech consistent with the character's identity. The player can replace it per slot or entirely, but language competence still limits the options.

---

## 10. Text realization: from SocialAct to sentence

The Realizer is a pure function of `(reply SocialAct, affective state, idiolect, culture, beliefs that may be mentioned, seed)`. It does not change state.

### 10.1 Stages

```
1. Content planning   → choose a Message frame from the SocialAct + beliefs (what may be said)
2. Target register    → r* for speaker→listener
3. Pattern selection  → a sentence pattern from the grammar (weighted)
4. Lexeme selection   → fill slots (register, dialect, idiolect, warmth, repetition penalty)
5. Frame realization  → content clauses (proposition, evidentiality, attitude)
6. Affect modulation  → shortening, hedging, repetition, pauses
7. Finishing          → capitalization, punctuation
8. Gesture narration  → separate channel (section 11)
```

### 10.2 Target register

```
r* = clamp( expected_register(speaker→listener, setting)
            + idiolect.formality_bias
            + affect_shift )

affect_shift = -0.25 * max(0, arousal - 0.6) * (1 - regulation)     # angry/triggered tends toward coarse
               -0.10 * max(0, -valence)                              # a bad mood lowers politeness
               +0.15 * fear_like * (1 - dominance)                   # fear of the powerful tends toward more formal
```

Because `affect_shift` comes from a continuous state, calm and triggered NPCs speak with different refinement without emotion labels. `fear_like` here is only a derived feature (`threat_eff × (1 − dominance)`), not a decision input.

### 10.3 Sentence patterns (feature grammar)

File format (JSON; Tracery style with feature conditions):

```json
{
  "id": "greet.basic",
  "act": "Greet",
  "conditions": { "manner.warmth": [-1, 1], "setting": ["public", "private"] },
  "patterns": [
    { "w": 3.0, "tpl": "{address}{sep}{greeting}{particle}" },
    { "w": 1.0, "tpl": "{greeting}, {address}{particle}" },
    { "w": 0.5, "tpl": "{greeting}{particle}" }
  ],
  "slots": {
    "address":  { "concept": "sapaan_lawan", "pick": "by_relation" },
    "greeting": { "concept": "greeting",        "pick": "by_register" },
    "particle": { "concept": "partikel_sopan", "optional": 0.6, "pick": "by_register" }
  },
  "modifiers": {
    "arousal_high": "truncate",
    "fear": "hedge",
    "intensity_high": "emphasize"
  }
}
```

Slot selection modes:

| Mode | Behavior |
|---|---|
| `by_register` | the candidate closest to `r*` is chosen, weighed by idiolect preference |
| `by_relation` | address by relationship and status (title, kinship term, name) |
| `by_metaphor` | chooses a metaphor from `metaphor_domain_weights` |
| `fixed` | a fixed form (for example a ritual greeting) |

### 10.4 Lexeme selection

Candidates are filtered (dialect, era, taboo according to `taboo_avoidance`), then scored:

```
score(male) = - a * |register(male) - r*|
           + b * idiolect.pref(male)
           + c * warmth_match(male, manner.warmth)
           - d * repetition_penalty(male, speaker_history)
           + e * (1 - vulgarity_penalty)
```

The choice uses softmax with a small temperature and keyed RNG:

```
seed = hash(world_seed, speaker_id, act_event_id, slot_index)
```

With this seed, a replay produces the same text, while two NPCs (or two occurrences) still vary.

### 10.5 Proposition frame realization

For `Tell` and world topics, the content comes from **frames** (not direct text):

```
Frame Event(war, actor=Kerajaan_A, target=Kerajaan_B)
Frame Change(good="biji-bijian", direction=down, magnitude=large)
Frame Causal(cause=Event(war), effect=Change(...))
```

Each frame type has a lexicalization per language, an attitude (from affect and stake), and an **evidentiality marker** from the belief's provenance:

| Provenance | Marker (illustration) |
|---|---|
| saw it myself | "I saw it with my own eyes...", "I was a witness" |
| heard from a trusted source | "the trader says...", "I heard from ..." |
| rumor | "they say...", "people are saying..." |
| own inference | "I reckon...", "it must be because..." |

That way, the kind of knowledge an NPC has shows directly in the sentence.

### 10.6 Affect modulation

| State feature | Effect on text |
|---|---|
| high arousal, low regulation | short, broken sentences, repetition, exclamation marks |
| low dominance | hedging, softening particles, unfinished sentences |
| low valence, low arousal | short answers, pauses ("..."), minimal detail |
| frozen (chosen action `freeze`) | no answer; gesture narration only |
| high arousal, high dominance | direct statements, commands |

### 10.7 Anti-repetition and variation

- **Usage history:** a ring buffer of the last N patterns and lexemes per speaker–listener pair; recently used ones get a penalty.
- **Variation comes from combination:** 30 patterns × register × idiolect × content give a far larger space than writing every sentence.
- **Measurement:** unique n-grams per 1,000 dialogues and the repetition rate (section 18).

### 10.8 GDScript skeleton (illustration, not yet run)

```gdscript
class_name Realizer
extends RefCounted

var _grammar: GrammarDB
var _lex: LexiconIndex

func realize(reply: SocialAct, speaker: NpcView, listener: NpcView, ctx: ConvContext) -> Utterance:
	var rng := KeyedRng.new(ctx.world_seed, speaker.id, reply.id)
	var r_star := RegisterModel.target(speaker, listener, ctx)
	var gr: Grammar = _grammar.pick(reply.act, reply.manner, ctx, rng)
	var pattern: String = gr.pick_pattern(speaker.idiolect, rng)
	var out := pattern
	for slot_name in gr.slots_in(pattern):                     # fixed order
		var cand := _lex.candidates(gr.slot(slot_name), speaker, listener)
		var chosen := _pick_lexeme(cand, r_star, speaker.idiolect, reply.manner, rng)
		out = out.replace("{%s}" % slot_name, chosen.surface)
	out = AffectModulator.apply(out, speaker.affect, speaker.idiolect, rng)
	return Utterance.new(out, r_star)
```

Rule: no references to Nodes or the scene tree. Iterate only over ordered structures.

---

## 11. Gesture narration and world topics

### 11.1 Gesture narration as a separate channel

A sentence like "The Village Head sits upright on a pile of bearskins, eyes narrowing as he sizes you up" is a channel of its own, derived from body and affect, not from a script. Rule table (illustration):

| Condition (continuous features) | Gesture tag | Example phrase |
|---|---|---|
| high dominance, low arousal | `posture_upright` | "sits upright" |
| low trust toward the player, high attention | `eyes_narrow` | "eyes narrow, sizing you up" |
| low dominance, low valence | `posture_slump`, `gaze_down` | "shoulders drop, gaze falls to the ground" |
| high arousal, low regulation | `fidget`, `breath_fast` | "fingers fidget restlessly" |
| high valence, high intimacy | `lean_in`, `smile_small` | "leans slightly toward you, with a small smile" |
| high cultural suppression (holding back expression) | `jaw_tight`, `blink_fast` | "jaw tightens, blinks rapidly" |
| frozen | `still` | "goes silent, motionless" |

Tags are chosen through feature rules, then realized by the `gesture.*` grammar with idiolect variation and repetition penalties. Gestures can appear without speech (the NPC chooses silence).

### 11.2 World topics and questions back

World dialogue (a war that drops food prices, a grieving NPC, an NPC asking after the player's child, player claims) uses the proposition and belief layer in `NPC_SYSTEM.md` (11.3 and `THE_CHRONICLES_GRAND_DESIGN.md` section 10). How it connects to dialogue:

- **Topic selection** by an NPC produces a `Tell` or `Ask` whose `topic` is a proposition. The Realizer turns it into text through frames (10.5).
- **`PendingQuestion`** appears as a high-weight contextual suggestion (5.1). Answer options are built from world truth, plus evading, refusing, or lying in a given tone.
- **Sensitive topics:** willingness to answer is computed from `willingness` (trust, intimacy, `sensitivity`, onlookers, disclosure norms). A refusal in the form of silence or a gesture is information for the player.
- **Player claims** are recorded as `Claim`, judged by the credibility model, and produce varied reactions (laughing, scolding, asking for proof, believing).

---

## 12. Portrait expression: FaceParams

### 12.1 Parameters **[Decided]**

```
FaceParams { brow_height, brow_tilt, brow_furrow, eye_open, gaze_x, gaze_y,
             mouth_curve, mouth_open, mouth_tension, cheek_flush, tear, head_tilt }
```

| Parameter | Range | Neutral | Meaning |
|---|---|---|---|
| brow_height | −1..1 | 0 | brows lowered (−) to raised (+) |
| brow_tilt | −1..1 | 0 | inner ends down (−, stern/angry look) to inner ends up (+, anxious/sad) |
| brow_furrow | 0..1 | 0 | furrow between the brows |
| eye_open | 0..1 | ≈ 0.6 | lids closed (0) to wide open (1) |
| gaze_x, gaze_y | −1..1 | 0, 0 | gaze shift away from direct eye contact (y − = downward) |
| mouth_curve | −1..1 | 0 | mouth corners down (−) to up (+) |
| mouth_open | 0..1 | 0 | mouth closed to open (speech and surprise) |
| mouth_tension | 0..1 | 0 | lips tensed or pressed together |
| cheek_flush | 0..1 | 0 | cheek blush (embarrassment, romance, anger) |
| tear | 0..1 | 0 | from welling up to tears flowing |
| head_tilt | −1..1 | 0 | head tilt (curiosity, doubt, empathy); side from the NPC seed |

### 12.2 Derived features for presentation

The mapping uses features derived from appraisal and affect. These are **not emotion labels used as decision inputs**; they are computed only for presentation:

| Feature | Definition (illustration) |
|---|---|
| surprise_f | `novelty` |
| anger_f | `unfairness × intent × dominance` |
| worry_f | `threat_eff × (1 − dominance)` |
| shame_f | `face_threat_diterima × (1 − dominance)` (face threat received) |
| grief_f | `loss_magnitude × (1 − 0.6 × regulation)` |
| delight_f | `max(0, valence) × arousal` |
| romantic_f | `romantic_interest × arousal` |
| effort_f | the `understand` drive or concentration |
| smirk | `humor_aksi × (1 − face_threat)` (the action's humor) |

### 12.3 Base mapping (a starting point, not a calibration)

```
brow_height   = clamp(  0.6*surprise_f + 0.3*(arousal - 0.5) - 0.35*anger_f )
brow_tilt     = clamp(  0.8*worry_f + 0.5*grief_f - 0.8*anger_f )
brow_furrow   = clamp(  0.7*anger_f + 0.4*effort_f + 0.3*pain )
eye_open      = clamp(  0.6 + 0.35*surprise_f + 0.2*(arousal - 0.5) - 0.3*fatigue - 0.15*grief_f )
gaze_y        = clamp( -0.7*shame_f - 0.3*grief_f )
gaze_x        = side * clamp( 0.8 * max(shame_f, 0.6*worry_f) )
mouth_curve   = clamp(  0.9*delight_f - 0.7*max(0, -valence) + 0.3*smirk )
mouth_open    = clamp(  0.5*surprise_f + 0.3*arousal*speech_gate )
mouth_tension = clamp(  0.6*suppression + 0.5*anger_f + 0.3*worry_f )
cheek_flush   = clamp(  0.6*shame_f*arousal + 0.5*romantic_f )
tear          = smoothstep(0.5, 0.9, grief_f*(1 - 0.6*regulation) + 0.3*worry_f )
head_tilt     = side * clamp( 0.5*effort_f + 0.3*doubt )
```

`side` (−1 or +1) comes from the NPC seed so it stays consistent. The coefficients need tuning through a preview tool (affect slider → face) before use.

### 12.4 Cultural display rules (suppression and leakage)

```
suppression_p = clamp( culture.display_rules[expression_class] * (0.5 + 0.5*audience) * (0.3 + 0.7*regulation) )
shown_p       = neutral_p + (raw_p - neutral_p) * (1 - suppression_p)
```

- **Leakage (micro-expressions):** for parameters in the set `{brow_furrow, mouth_tension, eye_open}`, with a per-second chance of `≈ suppression × arousal`, a brief pulse (120–250 ms) appears at ≈ 40% of the raw value. This lets an observant player read hidden emotions.
- These rules are **presentation**: derived from simulation state, they do not change it.

### 12.5 Time dynamics

Each parameter is smoothed with a different time constant:

```
female += (target - female) * (1 - exp(-dt / tau_p))
```

| Parameter | tau (seconds) |
|---|---|
| brows | 0.08 |
| eyelids (blink) | 0.05 |
| gaze | 0.15 |
| mouth corners | 0.12 |
| mouth open (speech) | 0.06 |
| lip tension | 0.20 |
| head tilt | 0.40 |
| cheek blush | 1.5 |
| tears | 2.5 |

Additional life elements:

- **Blinking:** interval `lerp(6 s, 2 s, arousal)` with seed-based jitter, duration ≈ 0.15 s.
- **Breathing:** subtle shoulder or chest motion whose rate rises with arousal.
- **Micro-saccades:** tiny gaze tremors (amplitude ≈ 0.02) several times per second.
- **Simple lip-sync:** `mouth_open` follows a syllable pattern while text is displayed, without audio.

### 12.6 Implementation in Godot 2D

Portraits are built in layers (skin, hair, face, clothing). Because the face is already procedural, the cheapest approach is to **draw facial features from code** according to the parameters, with no asset per expression:

| Element | Implementation |
|---|---|
| Left and right brows | `Line2D` with 3 points; `brow_height`, `brow_tilt`, `brow_furrow` move the points |
| Lids and eyes | pupil as an offset on the sprite, upper lid as a curve or mask; `eye_open`, `gaze_*` |
| Mouth | 5-point `Line2D` for the lips, an inner polygon for `mouth_open`; `mouth_curve`, `mouth_tension` |
| Cheek blush | semi-transparent layer with alpha = `cheek_flush` |
| Tears | small layer or particles along the cheek with intensity = `tear` |
| Head tilt | rotation of the head layer around the neck pivot (a few degrees) |

So that the portrait generator and the face rig stay compatible, define **standard anchors** that every face shape exposes:

```
FaceAnchors { brow_l[3], brow_r[3], eye_l, eye_r, lid_l, lid_r,
			  mouth_l, mouth_r, lip_upper, lip_lower, cheek_l, cheek_r, jaw, neck_pivot }
```

Skeleton (illustration; the UI part may use Nodes):

```gdscript
class_name FaceRig
extends Node2D

var _smoothed := FaceParams.new()

func apply(target: FaceParams, dt: float) -> void:
	_smoothed.smooth_toward(target, dt)          # time constant per parameter
	_update_brows(_smoothed)
	_update_eyes(_smoothed)
	_update_mouth(_smoothed)
	_update_overlays(_smoothed)                  # blush, tears
	$Head.rotation_degrees = _smoothed.head_tilt * 6.0
```

The affect → `FaceParams` mapping (12.2–12.4) is a pure function in the simulation package with no Nodes; `FaceRig` only draws.

---

## 13. Player interface

### 13.1 Proposed layout **[Proposed]**

```
┌──────────────────────────────────────────────────────────────┐
│ [Portrait] Name · title · relation            (world context  │
│ [FaceRig] ───────────────────────────         dimmed)         │
│           Gesture narration (its own channel)                 │
│ ┌──────────────────────────────────────────────────────────┐ │
│ │ NPC speech (text from the realizer)                      │ │
│ └──────────────────────────────────────────────────────────┘ │
│ Response bar: [1 Suggest] [2 Suggest] [3 Suggest] [More] [⌨] │
│ Composer (appears when a speech action is chosen):            │
│   [address ▾] [core ▾] [particle ▾] [metaphor ▾]  Tone: ◄─►  │
│   Sentence preview + risk hints                               │
└──────────────────────────────────────────────────────────────┘
```

### 13.2 Behavior

- **Response bar:** 3–6 contextual suggestions with number shortcuts (already in the interface), a "More" button (verb browser), and an optional free-text field.
- **Composer:** appears only for speech actions; default slots are filled automatically from the player's idiolect; the preview is always shown.
- **Free-text preview chip:** shows the detected action and tone; the player can correct them before sending.
- **Risk hints:** an icon and short text (for example "might be considered insolent"), only when the player knows it (the culture has been learned, a similar incident has been seen). No numbers. Not dependent on color alone.
- **Domain services** (for example the job list) appear as a panel while the topic or action is `Request(job)` (a job), not as a main menu.
- **Debug panel (developer):** the NPC's decision trace, diction profile, appraisal contributions, `FaceParams`; not shown to the player.
- **Accessibility:** adjustable text size, sufficient contrast, keyboard and gamepad navigation, an option to speed up or skip text animation.

### 13.3 Fixes from the current prototype

- World labels and text behind the dialogue overlay are still visible; dim or hide them while dialogue mode is active.
- The job list overlaps the NPC profile panel on the right; move it to a service panel that does not cover profile information.

---

## 14. Implementation in GDScript (early stage) **[Proposed]**

This section assumes the early-stage architecture decision: simulation and presentation are separated by a message boundary, and the simulation does not depend on the scene tree. If the core is moved to another language later, the message interface below still applies.

### 14.1 Folder structure

```
sim/
  core/        command.gd  event.gd  registry.gd  keyed_rng.gd  sim_clock.gd
  dialogue/    social_act_def.gd  social_act.gd  utterance.gd
			   lexicon_index.gd  lexicon_matcher.gd  diction_profiler.gd
			   register_model.gd  idiolect.gd  grammar_db.gd  realizer.gd
			   frame_realizer.gd  gesture_rules.gd  suggestion_ranker.gd
  face/        face_params.gd  face_mapper.gd
content/
  acts/        *.json
  lexicon/<lang>/  *.json
  grammar/<lang>/  *.json
  cultures/    *.json
ui/
  dialogue/    dialogue_panel.tscn  composer.tscn  face_rig.gd  response_bar.tscn
tools/
  validate_content.gd   golden_tests/   population_tests/
```

**Boundary rule:** no references to `Node`, `Control`, `SceneTree`, or `get_node` inside `sim/`. The UI only sends `Command` and reads `Event` and `Snapshot`. One code review rule is enough to keep it: "no UI classes in the `sim/` folder".

### 14.2 Main classes

| Class | Responsibility |
|---|---|
| `ActRegistry` | loads and provides action definitions; single source of action types |
| `LexiconIndex` | lexeme index by concept, dialect, slot; fast lookup |
| `LexiconMatcher` | trie for free text (longest match) |
| `DictionProfiler` | text or slots → `DictionProfile` |
| `RegisterModel` | `expected_register` and `target` for the realizer |
| `Idiolect` / `IdiolectFactory` | generates and manages NPC speech styles |
| `GrammarDB` | loads feature sentence patterns, chooses by action and conditions |
| `Realizer` / `FrameRealizer` | SocialAct and frames → text |
| `GestureRules` | continuous features → gesture tags → narration |
| `SuggestionRanker` | contextual suggestions |
| `FaceMapper` | affect and appraisal → `FaceParams` (pure function) |
| `KeyedRng` | deterministic keyed RNG |

### 14.3 Data structures (illustration)

```gdscript
class_name SocialAct
extends RefCounted

var id: int
var actor: int
var target: int
var act: StringName
var manner: Manner
var channel: StringName
var topic: Proposition          # optional
var utterance: Utterance        # optional
var context: ConvContext
```

```gdscript
class_name KeyedRng
extends RefCounted
# Deterministic RNG keyed by (world_seed, keys...). The implementation (splitmix64 or xoshiro)
# must be written and TESTED with golden vectors. Technical notes to verify:
# - GDScript int is 64-bit; the >> operator is an arithmetic shift, so masking is needed
#   to emulate a logical shift.
# - do not rely on the built-in hash(); its order or values are not guaranteed stable across versions.
func _init(world_seed: int, k1: int, k2: int = 0, k3: int = 0) -> void: pass
func next_u32() -> int: return 0
func next_float() -> float: return 0.0
func pick_weighted(weights: PackedFloat32Array) -> int: return 0
```

### 14.4 Determinism and performance guidelines in GDScript

- Iterate only over arrays or sorted keys; do not depend on `Dictionary` iteration order.
- Use integers or fixed-point for discrete logic; floats for continuous values that are averaged, and test state hashes across platforms.
- Column-based data (`PackedFloat32Array`, `PackedInt32Array`) for frequently scanned structures; `RefCounted` objects for rarely used data.
- Lexicon and grammar indexes are built at load time, not at realization time.
- Statically typed GDScript throughout `sim/`.
- The simulation runs headless through test scripts, with hash regression tests and small benchmarks.

### 14.5 Message interface

```
Command:  SendSocialAct(act: SocialAct)  |  ConfirmFreeText(parse_id) | CancelFreeText(parse_id)
Event:    SocialActPerformed(act)  |  NpcReplied(reply_act, utterance, face_params, gesture_text)
		  |  FreeTextParsed(parse_id, candidate_act, preview)  |  NoAct(reason_code)
Query:    SuggestedActs(npc_id)  |  ComposerOptions(act_id, npc_id)  |  Snapshot(npc_id)
```

The UI never calls functions inside `sim/` except through this interface.

---

## 15. Data format and content structure **[Proposed]**

- **Format:** JSON for the early stage (easy to parse in GDScript and contributor-friendly); another format can be used later as long as the schema is the same.
- **One file per large entry** (action, culture); lexemes can be grouped into files by category for easy review.
- **ID convention:** `addr.kau.v1` (category.form.version); IDs are stable because they are referenced from the ledger and memory.
- **Schema version:** every file contains `schema_version`; the loader rejects unknown versions.
- **Content packs:** a manifest with `id`, `version`, `lang`, `depends_on`, and the file list. Packs are validated at load time and in CI; a pack that violates the registry is rejected entirely.
- **The validator (`tools/validate_content.gd`)** checks:
  - value ranges (`register`, `warmth`, `taboo`, and so on),
  - unique IDs and valid references (concepts, cultures, grammars),
  - every concept used by a grammar has at least one form in every supported dialect,
  - grammars are not cyclic and all slots resolve,
  - every action references an existing grammar and registered responses.
- **Encoding:** UTF-8; player text is normalized before matching.
- **Localization:** language packs are separate from action definitions (which are language-neutral).

---

## 16. Performance budget (rough estimates, not yet measured)

| Operation | Illustrative target | Notes |
|---|---|---|
| Realizing one utterance | < 1 ms | lexicon and grammar indexes built at load time |
| Diction profile (short free text) | < 0.5 ms | trie, no large allocations |
| Contextual suggestions | < 2 ms | computed when the turn changes, not every frame |
| `FaceParams` mapping | a few microseconds | pure function, updated when affect changes |
| Lexicon memory (1,000 lexemes) | hundreds of KB | estimate, depends on representation |

- Realization and diction are computed only for F0 and F1 interactions; NPC↔NPC interactions at F2 are summarized as action + tone without text.
- All numbers in the table are design budgets only. Measure with small benchmarks from the start, and adjust.

---

## 17. Content limits and filtering

A summary of `CONTENT_BOUNDARIES.md` as it applies to the dialogue system. The list of items that are not built remains only in `forbidden.md`.

- **Closed registry:** only registered actions, lexemes, and grammar patterns exist in the world. Unmapped text produces `NoAct` with a uniform neutral message, without echoing the content, and with no effect on state, memory, or NPC reactions.
- **The Command validator** applies to all actors. Harmful-type actions (including `Threaten`) reject targets under adult age through `target_constraints`.
- **Lexicon content:** fictional entities only (fictional religions, peoples, cultures). No lexeme refers to a real group or works as an insult against a real group. Content packs are reviewed by humans and linted in CI; a pack that violates this is rejected entirely.
- **ML and LLM paths (optional):** output is a proposal that passes through the registry and validator; text-polishing output is filtered and falls back to grammar text on failure.
- **Relationships between characters** exist only as facts and consequences (status, news, reactions), with no scenes. Teen romance is limited to attraction, confession, and simple dates, and does not involve interaction across age boundaries.
- **Display of permitted dark content** (violence between adults, grief) can be configured per category in the client and does not affect the simulation.

---

## 18. Testing

| Test | Checks |
|---|---|
| Content validation | value ranges, unique IDs, valid references, non-cyclic grammars, concept coverage per dialect |
| Text golden tests | for a fixed seed and state, realizer output is identical on all platforms |
| Determinism | `KeyedRng` passes golden vectors; realizer and `FaceMapper` results are pure functions of state and seed |
| Register monotonicity | a higher `expected_register` produces lexeme choices that are no coarser |
| Diction population | the same utterance to 1,000 NPCs with varied profiles produces a plausible distribution of responses, not dominated by one response |
| Taboo and scripts | a confession with taboo words or an overly direct style consistently lowers the chance of acceptance in the relevant cultures |
| Anti-exploit | spamming polite words and repeating phrases do not yield unlimited relationship gains |
| Text variation | unique n-grams per 1,000 dialogues, repetition rate, number of patterns never chosen |
| Free-text parser | action and tone accuracy on a set of labeled sentences; ambiguous sentences produce `NoAct` or a correction, not a heavy guess |
| `NoAct` | unmapped text does not change state and does not trigger NPC reactions |
| Command fuzzing | random actions and targets never reach a forbidden path; harmful actions against under-age targets are always rejected |
| FaceParams | valid ranges, no unnatural spikes, cultural suppression reduces expression in the right direction, leakage only in the specified set |
| UI | shortcuts, keyboard navigation, no overlapping text or panels, risk hints appear only when known to the player |
| Performance | realization and diction profiling within budget (section 16) on target devices |
| Sensitivity | a ±10% perturbation of diction and affect coefficients does not make the response distribution jump |

---

## 19. Risks and open questions

| Item | Status | Notes |
|---|---|---|
| Cost of writing the lexicon and grammar | Risk | start from the most impactful slots, one language and two cultures, then expand |
| Text quality without an LLM feels flat | Risk | measure repetition, rewrite the most frequent patterns, add idiolect and register layers |
| Free-text parser errors | Risk | preview and confirmation mandatory; `NoAct` when ambiguous |
| The composer feels like a form | Risk | automatic fill from the player's idiolect; show only meaningful slots |
| Pragmatic expressiveness (sarcasm, irony) | Risk | not readable from words; capture it through an explicitly chosen tone |
| Face mesh and rig not uniform across portrait styles | Risk | define standard anchors (`FaceAnchors`) in the portrait generator |
| Coefficient calibration (diction, affect, expression) | **[Open]** | needs a harness and a preview tool |
| The game's main language (modern Indonesian, a fictional language, or a mix) | **[Open]** | affects the lexicon, morphology, and writing |
| Number of dialects and their distances | **[Open]** | affects comprehension and player competence |
| Register model (continuous 0–1 or several discrete levels) | **[Open]** | proposal: continuous in data, discrete levels only for label display |
| Free text in the initial release or postponed | **[Open]** | the composer and suggestions are enough for core function |
| Final data format (JSON or other) | **[Open]** | JSON for the early stage |
| Core implementation language | **[Open]** | code skeletons here are GDScript; the message interface still applies if the core moves |
| Player vocabulary learning (how it is acquired and its limits) | **[Open]** | needs a social progression design decision |
| Voice | Out of scope | not yet discussed; text and expression only |

---

## Appendix A. End-to-end example: declaring feelings (illustration)

All numbers are hand-calculated illustrations, not calibrated.

**Characters:** Wira (player, 24 years old, farmer, Cakra culture) and Laras (22 years old, Cakra culture, conservative, family approval required). Private setting (no onlookers).

### A.1 Two ways to compose the utterance

| | Option 1 | Option 2 |
|---|---|---|
| Action | `Confess` | `Confess` |
| Tone | directness +0.8, warmth +0.4 | directness −0.5, warmth +0.6 |
| Slots | address: "kau" (blunt "you"); core: "Laras, daughter of Ki Arga, I want to be your companion" | address: "engkau" (formal "you"); metaphor: "like dew on the morning slope"; core: "will you walk with me in the harvest season" |
| Diction profile | `register ≈ 0.30`, `honorific = Correct`, `directness ≈ +0.8`, `taboo_hits = [(menyebut name ayah langsung, 0.7)]` (naming the father directly) | `register ≈ 0.55`, `directness ≈ −0.5`, `metaphor = Nature`, no taboo |

SocialAct for option 2 (condensed):

```json
{
  "act": "Confess", "actor": 1, "target": 42,
  "manner": { "warmth": 0.6, "dominance": 0.0, "directness": -0.5, "humor": 0.0, "intensity": 0.5 },
  "channel": "Speech",
  "utterance": {
	"slots": { "address": "addr.engkau.v1", "metaphor": "met.nature.embun.v1", "core": "core.ajak_musim_panen.v1" },
	"diction": { "register_level": 0.55, "honorific_use": "Correct", "directness": -0.5,
				 "metaphor_domain": "Nature", "taboo_hits": [] }
  },
  "context": { "setting": "private", "audience": [] }
}
```

### A.2 Laras's judgment

Laras's parameters: `interest = 0.55`, `family_approval = 0.4`, `readiness = 0.6`, `sincerity = 0.8`, `opportunity_cost = 0.2`, `social_risk = 0.5`. The acceptance utility formula is in `NPC_SYSTEM.md` 14.3.

| | script_fit | taboo_offense | U | P(accept or defer) |
|---|---|---|---|---|
| Option 1 | 0.2 | 0.7 | 0.49 | ≈ 16% |
| Option 2 | 0.85 | 0 | 1.52 | ≈ 85% |

If family approval is required by the cultural script, part of the probability mass on "accept" shifts to the **Defer to family** response.

### A.3 Response and realization

Sampled result (fixed seed): option 2 produces an `Accept` response in Defer form, and option 1 produces a harsh `Refuse`.

The Realizer produces different text depending on idiolect and affect:

- **Laras** (high formality, verbosity 0.7, nature metaphor domain): "Your words are soothing as the dew, Wira. Speak with my father after the harvest."
- **A neighbor named Sari** (low formality, terse, direct) in the same situation: "Hm. Sure. But talk to my family first, okay?"
- **Laras for option 1** (arousal rising, a taboo violation present): "Do not speak my father's name like that."

Gesture narration (separate channel): option 2: "Laras lowers her head for a moment, the corners of her lips lifting." Option 1: "Laras's jaw tightens; she turns her face away."

### A.4 Laras's FaceParams (result of the 12.3 mapping)

Derived features for option 2: `surprise_f=0.3`, `worry_f=0.05`, `shame_f=0.15`, `romantic_f=0.30`, `effort_f=0.1`, `valence=+0.4`, `arousal=0.5`, `suppression=0.3`. Option 1: `surprise_f=0.2`, `anger_f=0.24`, `worry_f=0.04`, `shame_f=0.16`, `effort_f=0.1`, `valence=−0.3`, `arousal=0.6`, `suppression=0.4`.

| Parameter | Option 2 (warm) | Option 1 (offended) |
|---|---|---|
| brow_height | 0.18 | 0.07 |
| brow_tilt | 0.04 | −0.16 |
| brow_furrow | 0.04 | 0.21 |
| eye_open | 0.71 | 0.69 |
| gaze_y | −0.11 | −0.11 |
| mouth_curve | 0.18 | −0.21 |
| mouth_tension | 0.20 | 0.37 |
| cheek_flush | 0.20 | 0.06 |

Cultural display rules reduce the visible expression by `suppression`, and in option 1 `brow_furrow` and `mouth_tension` can "leak" as micro-expressions when the expression is suppressed.

### A.5 Effect on state

- **Option 2:** `romantic_interest` rises, `trust` rises slightly, a `Commitment` to meet the family after the harvest is recorded (an open thread and a follow-up event, which persist when Laras is reduced in resolution).
- **Option 1:** `resentment` and `fear` rise slightly, `affection` drops, the belief "Wira does not know proper custom" forms (source: direct experience). With no onlookers, there are no witnesses to spread the news.

---

## Appendix B. Glossary

| Term | Meaning |
|---|---|
| SocialAct | the single structure for communicative actions by the player and NPCs |
| Manner | tone: warmth, dominance, directness, humor, intensity |
| Utterance | an utterance: chosen slots + diction profile |
| Lexeme | a word or phrase tagged with social features |
| Register | a word's level of refinement or familiarity (0–1) |
| Diction profile | a summary of an utterance's social features, read by the simulation |
| Idiolect | one NPC's personal speech style |
| Accommodation | a speaker adjusting their language toward the listener |
| Frame | a meaning structure (event, change, cause-effect) before it becomes a sentence |
| Evidentiality | a marker of the source of knowledge (saw, heard, rumor, inference) |
| FaceParams | continuous facial expression parameters |
| FaceAnchors | standard anchors on the procedural face for the rig |
| NoAct | the result for text that does not map to a registered action; no effect |
| Closed registry | the only source of permitted action types, lexemes, and entries |
| PendingQuestion | a question awaiting the player's answer |
| Adjacency pair | a plausible action-and-response pair (for example Request → Accept or Refuse) |
