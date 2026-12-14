# THE CHRONICLES — Grand Design

**Document:** `THE_CHRONICLES_GRAND_DESIGN.md`
**Status:** Design draft, summarising the follow-up architecture discussions
**Complements:** `THE_CHRONICLES_ARCHITECTURE.md` (the initial specification; not yet in the repo)

---

## 0. How to read this document

Every decision is given a status:

| Tag | Meaning |
|---|---|
| **[Decided]** | Explicitly chosen by the project owner |
| **[Proposed]** | Result of design discussion, recommended but not yet locked |
| **[Open]** | Not yet decided; needs a decision before the related implementation |

Important notes:

- All numbers, coefficients and worked examples are **illustrative hand calculations**. They have not been calibrated and have not been run as code.
- Code fragments (Rust/pseudo-code/RON) illustrate structure; they are not tested implementations.
- The core's implementation language has not been decided; the pseudo-code uses Rust-like syntax purely as notation.

---

## 1. Vision and design principles

The Chronicles is an open-source simulation of an autonomous world and its lives. Players choose their own identity and path through life, the world keeps running without the player, and creations by both players and NPCs can change culture and history.

### 1.1 Principles from the initial specification **[Decided]**

1. The world does not revolve around the player.
2. Ordinary life is a first-class experience.
3. Every NPC has a persistent individual identity.
4. The simulation runs on its own.
5. Meaningful actions produce consequences.
6. Culture and civilisation can evolve.
7. Player and NPC creativity can change the world.
8. Creative works have a structured, persistent representation.
9. AI may assist, but is never the authority over world state.
10. The simulation must work without external AI services.
11. Rendering and simulation logic are kept separate.
12. Performance optimisation must not break individual identity or historical consistency.

### 1.2 Additional principles from the follow-up discussion **[Proposed]**

13. **Facts are kept, details are reconstructed.** Level of detail may change *how* something happens; it may not change *whether* it happens.
14. **All actors use the same path.** Players, NPCs and institutions all issue `Command`s. The player is not a special case.
15. **Emotion is a continuous state.** Emotion labels (anger, fear and so on) are only derived outputs for display and are never an input to decisions.
16. **Words are data.** Diction, register and taboo are simulation variables, not just display text.
17. **The world holds the truth; speech is only a claim.** Players and NPCs can change what people believe, not reality itself.
18. **AI output contract.** All AI output is a structured *proposal* validated by the simulation, and whatever is accepted is recorded as an event so that replay stays deterministic.

---

## 2. Core architecture decisions

| Aspect | Decision | Status |
|---|---|---|
| NPC simulation | Individual | **[Decided]** |
| World generation | Spherical planet | **[Decided]** |
| AI architecture | Hybrid | **[Decided]** |
| Initial presentation | Godot 2D | **[Decided]** |
| Simulation model | Autonomous world | **[Decided]** |
| Development | Open-source, community contributions | **[Decided]** |
| Core form | Headless library with a message-based API | **[Proposed]** |
| Time model | Multi-rate + discrete event | **[Proposed]** |
| Planet grid | Hierarchical geodesic | **[Proposed]** |
| Dialogue | Based on structured social actions + lexicon, with no LLM required | **[Proposed]** (direction chosen; an LLM was judged too risky on-device) |
| Portrait expression | Continuous `FaceParams` | **[Decided]** |

---

## 3. System architecture

### 3.1 Simulation as a pure function **[Proposed]**

```
(State, Commands) → (State', Events)
```

- The **Core** runs *headless* and does not know Godot exists.
- The **Client** (Godot) sends `Command`s, receives a stream of `Event`s, and reads `Snapshot`/`Query`.
- NPCs, institutions and the player use the same Command path.

**The Godot ↔ core boundary.** The core is an in-process library (for example via GDExtension), but its API is designed as though it lived in another process: messages only (command/event/query), with no shared pointers or objects. That way a headless server, the 100-year benchmark, and a future 3D/VR client are just new clients, not a refactor.

### 3.2 Module map

```
┌───────────────────────── Client (Godot / other) ─────────────────────────┐
│ Creative Canvas · Dialogue composer · Portrait (FaceParams) · Local map  │
└───────────────▲──────────────────────────────┬───────────────────────────┘
		Event / Snapshot / Query            Command
┌───────────────┴──────────────────────────────▼───────────────────────────┐
│                          SIMULATION CORE (headless)                      │
│  Time & LOD ── Planet/Ecology ── Economy/Politics ── Culture/Religion    │
│  NPC: affect · relationships · memory/belief · conversation · research   │
│  Creativity: blueprint · validator · variation · diffusion               │
│  Persistence: snapshot + event log + historical record                   │
│  AI interface (provider-agnostic, may be empty)                          │
└──────────────────────────────────────────────────────────────────────────┘
```

### 3.3 Data model: hot, warm, cold **[Proposed]**

| Class | Contents | Storage |
|---|---|---|
| Hot | position, needs, current activity | column arrays (ECS/struct-of-arrays), scanned every tick |
| Warm | relationships, job, family | sparse graph, accessed when an event occurs |
| Cold | biography, old memories, history | records, read when needed (dialogue, UI, retrieval) |

- NPC identity uses a **persistent 64-bit ID**, not an array index, so it stays stable across saves and across LOD.
- Institutions (governments, religions, businesses) are **actor entities** with the same decision interface as NPCs, not separate global systems.

### 3.4 Persistence **[Proposed]**

- **Authoritative state:** periodic binary snapshots + a command/event log since the last snapshot.
- **Historical record:** indexed tables (SQLite for the early stage) holding meaningful events, biographies and provenance, read by the UI and the "world historian".
- Full event sourcing for 10,000 NPCs × 100 years would balloon. The log records only meaningful events; routine detail is summarised.
- Accepted AI output is recorded as an event.

### 3.5 Extensibility **[Proposed]**

- Content (species, cultures, jobs, social actions, lexicon, grammar, presets) as **schema-backed, versioned data** (RON/JSON).
- For rules that cannot be expressed as data, consider **WASM**-based plugins: sandboxed, safe for community contributions, and easier to keep deterministic than free-form scripts.

---

## 4. Determinism **[Proposed]**

The three main causes of broken determinism and their countermeasures:

1. **Execution order affects the RNG.** Use a *counter-based* RNG with streams derived from `(seed, subsystem, entity_id, tick/event_id)`. Results do not depend on processing order, so parallelism is safe.
2. **Hash map iteration.** Forbidden on the simulation path; use ordered structures or sorted IDs.
3. **Cross-platform floats.** Use integers/fixed-point for the economy and discrete logic. Floats are allowed for world generation and physics, but are tested via a per-tick *state hash* (golden hash in CI).

Phase-based parallelism: every system reads frozen state, writes to a command buffer, and the buffers are then *committed* in a fixed order.

The determinism target is **determinism with respect to the command log**, not invariance with respect to the LOD schedule.

---

## 5. Time, LOD, and NPC materialisation

### 5.1 Principle **[Proposed]**

Data is split in two:

- **Facts (ledger):** identity, lineage, meaningful relationships, job, residence, ownership, health conditions, important events, personality, goals. Must never be lost or changed because of LOD.
- **Detail (ephemeral):** exact position, momentary needs, mood, activity, trivial conversations. May be discarded when resolution drops and regenerated when it rises.

**Life-event processes use the same semantics at every level.** Death, birth, marriage, job change and migration are modelled as *hazard rate*–based processes scheduled as events, not as different rules per level.

### 5.2 Fidelity levels

| Level | Contents | Used for |
|---|---|---|
| **F0 Full** | Per tick: movement, actions, dialogue, perception, detailed episodic memory | NPCs around the player, active scenes |
| **F1 Schedule** | Daily activity from templates; position is a function of `(npc, time)` | Towns/villages that are "alive" but not directly watched |
| **F2 Event** | Only life-event processes and per-period relationship drift | Most of the world |
| **F3 Latent** | Only cohort aggregates; individuals derived deterministically from `(seed, region, index)` | Only when scale exceeds hundreds of thousands |

For the 10,000-NPC target, F2 for everyone is already cheap; F3 is not needed in the early stage. Latent individuals who interact are "promoted" and their identity is recorded permanently.

### 5.3 Fidelity allocation

```
priority(npc) = max over sources of weight(source) * decay(distance(source, npc))
```

Sources of interest: player focus, observed entities, the player's relatives and close acquaintances (distance in the social graph), parties to active commitments, institutions in crisis, and manual markers.

- Allocation uses a **budget**: fill F0 slots up to quota, then F1, the rest F2.
- **Hysteresis** (promotion threshold lower than the demotion threshold, plus a minimum dwell time) keeps NPCs from flickering between levels.

### 5.4 Coarse simulation

- Life events are scheduled at times sampled from the hazard rate using an RNG keyed on `(npc_id, process_type, sequence_number)`. Events are cancelled and resampled when conditions change.
- Relationships move through per-period *drift*.
- Memories form only from sufficiently *salient* events; the rest become semantic summaries.
- Multi-step commitments (building a house, moving away to seek work) become **continuation events**.

### 5.5 Materialisation (raising resolution)

1. Load facts from the ledger and compute the time elapsed since the last fine simulation.
2. Generate in dependency order and **per group**: place → household → workplace → individual → crowd.
3. Reconstruct detail from deterministic functions seeded with `(npc_id, materialization_epoch)` (position, needs, mood, activity).
4. Respect the record of "details that have been observed" so there are no contradictions.
5. **Commit rule:** generated detail is free until someone observes it meaningfully; once the player sees or interacts, the relevant detail is *committed* to the ledger (preventing retcons).

### 5.6 Dematerialisation (lowering resolution)

- Write a ledger delta for everything meaningful.
- Consolidate low-salience episodic memories into semantic summaries, keeping provenance.
- Turn running plans and **open threads** into continuation events.
- Turn promises and commitments made to the player into hard events that guarantee the NPC is raised in resolution on time.
- Discard position, momentary needs and activity.

### 5.7 Cross-level interaction and synchronisation

- **Lazy promotion:** a command targeting an F2 NPC promotes it, with a depth limit and a budget.
- **Abstract services:** a market has stock and capacity from the coarse economy; a specific merchant is materialised only when needed.
- **One global clock, different step sizes:** a region's coarse step must not exceed the minimum inter-region latency (travel time of letters, merchants, refugees), following the *conservative parallel DES* principle.
- **Fast-forward** means the whole world drops to F2 with large steps.

### 5.8 Subsystem contract

```rust
trait LodParticipant {
	fn summarize(live: &LiveState)                      -> FactsDelta;
	fn expand(facts: &Facts, rng: &mut Rng, t: Time)    -> LiveState;
	fn advance_coarse(facts: &Facts, dt: Duration, rng) -> Vec<Event>;
}
```

Every subsystem (movement, needs, relationships, memory, belief, economy) implements all three. The LOD manager only calls them and does not know what is inside.

---

## 6. Planet and world generation

### 6.1 Representation **[Proposed]**

A latitude-longitude grid has polar distortion and non-uniform cells. Use a **hierarchical geodesic grid** (icosahedral or cube-sphere, in the style of H3/HEALPix):

- **Coarse level:** geology, climate, hydrology, biome.
- **Fine level:** local maps for gameplay, generated *on demand* from the seed + parent-cell data, plus **deltas** for changes (buildings, erosion, crops).
- Godot 2D only displays a local window on the tangent plane. Wrap-around and circumnavigation are resolved in the core.

### 6.2 Generation pipeline

Geology → hydrology → climate → biome → ecology → population → civilisation → history, modelled as a **DAG** with versioned, cached artifacts, so that a change to the climate algorithm does not force geology to be regenerated. The seed determines only the initial conditions; later changes are recorded as persistent state.

### 6.3 Scale decision **[Open]**

An Earth-scale planet makes 20 settlements far too sparse. Consider a compressed scale so that travelling around the world stays reasonable.

---

## 7. NPC system: affect, appraisal, and action

Goal: every NPC reacts differently to the same event (staying silent, asking, running, crying, retaliating) as a result of time, environment, culture, background and mental health, not an emotion enum.

### 7.1 Five data layers **[Proposed]**

| Layer | Rate of change | Contents |
|---|---|---|
| Temperament and traits | Very slow | threat sensitivity, impulsivity, empathy, openness, need for affiliation, attachment style, scepticism |
| Background | Only grows | upbringing, loss, childhood adversity (abstract parameters, not events), experience of violence as an adult, economic status (ledger) |
| Culture | Slow, per community | honour norms, deference, legitimacy of violence, emotional display rules, help-seeking norms, self-disclosure norms |
| Mental health | Medium | stress load, regulation capacity, baseline mood, trauma sensitisation, social support, sleep quality |
| Momentary state | Fast | valence, arousal, dominance, fatigue, needs, surrounding context |

Conditions such as depression or trauma are not flags; they emerge from a combination of parameters. A name is only a derived label when the game needs one.

### 7.2 Flow from event to reaction

```
Perception → Appraisal → Affect update → Generate options → Choose action → Execute → Learn
```

**Appraisal** (based on the NPC's *belief*, not the world's truth):

```
threat_eff   = clamp(threat_raw * (1 + 0.5 * sensitization(trigger)))
intent       = belief(actor.intentional)
norm_viol    = culture.norm_distance(event)
fight_pot    = f(strength_rel, allies_nearby, weapon, injury)
escape_pot   = f(exits, speed_rel, mobility)
support_pot  = f(known_allies_in_range, authority_trust)
arousal      = clamp(0.5*threat_eff + 0.3*novelty + 0.2*norm_viol + stress_carry)
valence      = -(0.6*threat_eff + 0.4*unfairness) + mood_baseline*0.3
```

Dimensions: relevance, novelty, intent, norm violation, fairness, potential to fight/flee/seek help (kept separate), expectation of recurrence, and relevance of the actor. For social actions, add: `face_threat`, `intimacy_claim`, `power_claim`, `humor_fit`, `reciprocity_expectation`, `register_mismatch`, `taboo_offense`, `accommodation`, `comprehension`.

### 7.3 Drives

| Drive | Formula (illustrative) |
|---|---|
| retaliate | `intent * (0.4*unfair + 0.3*norm_viol + 0.3*honor) * (1 - 0.5*agreeableness)` |
| protect | `threat_eff * (0.5 + 0.5*threat_sensitivity)` |
| appease | `threat_eff * (1 - fight_pot) * dependence_on_actor` |
| seek_help | `threat_eff * support_pot * help_seeking_norm` |
| understand | `novelty * (1 - 0.5*threat_eff) * openness * (1 - arousal)` |
| express | `arousal * abs(valence) * (1 - regulation)` |

### 7.4 Action repertoire and utility

Actions are defined as **data** (a "serves" matrix per drive):

| Action | retaliate | protect | appease | seek_help | understand | express | Feasibility |
|---|---|---|---|---|---|---|---|
| freeze | 0 | 0.5 | 0.1 | 0 | 0 | 0.1 | 1 |
| flee | 0 | 1.0 | 0 | 0 | 0 | 0 | escape_pot |
| fight | 1.0 | 0.4 | 0 | 0 | 0 | 0 | fight_pot |
| cry | 0 | 0 | 0.2 | 0.3 | 0 | 1.0 | 1 |
| ask_why | 0 | 0 | 0.2 | 0 | 1.0 | 0 | 1 |
| appease | 0 | 0.3 | 1.0 | 0 | 0 | 0 | 1 |
| call_help | 0 | 0 | 0 | 1.0 | 0 | 0 | support_pot |

```
U(a) = feasibility(a) * Σ_k drive_k * serves[a][k]
	   - display_cost(a, audience, culture) - risk_cost(a) + habit(a)

T    = 0.15 + 0.5 * arousal * impulsivity * (1 - regulation)
P(a) = softmax(U(a) / T)          // RNG keyed on (npc_id, event_id)
```

- `display_cost` represents cultural display rules (crying in public, running from a challenge).
- `habit` is a small bias from actions that worked for that NPC in the past.
- A reaction is a **sequence**: re-evaluate every 0.5 to 1 second. Example: freeze → cry → flee.

### 7.5 Illustrative example: the player hits someone in public

Two profiles (hand calculation, not calibrated):

| Action | P for NPC A (honour culture, impulsive, friends present) | P for NPC B (trauma history, no support) |
|---|---|---|
| fight | ~37% | ~2% |
| freeze | ~20% | ~31% |
| flee | ~8% | ~26% |
| cry | ~9% | ~23% |
| appease | ~6% | ~11% |
| ask_why | ~11% | ~4% |
| call_help | ~8% | ~3% |

Even the NPC most inclined to retaliate only hits back about a third of the time.

### 7.6 Fast and slow paths

- **Fast (seconds):** appraisal → immediate reaction. Leaves traces (grievance, injury, conditioned fear).
- **Slow (minutes to years):** deliberation, goals, plans (revenge, reporting, recovery). Reads those traces.

### 7.7 Learning and trait change

Repeated events shift slow parameters, within limits and in a direction that depends on the profile: *learned helplessness*, hardening, sensitisation, or increased resilience. Sensitisation is stored as associations in memory (places, sounds or people linked to a traumatic event trigger a harsher appraisal).

### 7.8 Mandatory engineering **[Proposed]**

1. **Explainability:** every decision keeps a short trace (main appraisal, driving/restraining factors, chosen option).
2. **Legibility:** reactions must have signals (gesture, expression, tone) so they do not feel random.
3. **Few-to-many coupling:** each modulator touches at most two terms of a formula.
4. **Population and sensitivity tests:** see Section 13.
5. **LOD:** the full pipeline only runs for F0/F1; at F2 what moves is grievance, relationship vectors, and mental-health parameters per period.
6. **Sensitive content:** because the system models violence, trauma and loss realistically, provide content settings and theme warnings. The mental-health model is treated as dynamics, not stereotype.

---

## 8. Relationships, grudges, and traumatic bonds

### 8.1 Relationship as a vector **[Proposed]**

```
Relationship { trust, affection, fear, grudge, dependence, respect, perceived_power }
```

### 8.2 Grievance and grudges

```
Grievance { target, intensity, attribution(intentional?), harm,
			rumination, last_triggered }
```

- Intensity rises through rumination (triggered by remembering, seeing the perpetrator, being taunted) and falls through decay, social support, apologies and life changes.
- A grievance becomes a **revenge goal** when intensity is high, there is an opportunity (relative strength, allies), cultural norms permit it, and traits support it.
- The plan is built with GOAP and scheduled as a continuation event, so revenge years later is cheap and consistent with LOD.
- The opposite paths: forgiveness, reconciliation, displacement onto another target.

### 8.3 Traumatic bonding (Stockholm syndrome)

Not implemented as a status; it emerges when the following conditions come together:

- a high power asymmetry and the NPC cannot leave,
- dependence (food, shelter, protection) on the perpetrator,
- social isolation,
- intermittent reinforcement (violence mixed with kindness),
- cognitive dissonance that triggers rationalisation,
- a vulnerable attachment style and history.

Affection and fear can rise together. Other NPCs with support, a way out, or different cultural norms will report, flee or retaliate.

### 8.4 Social: friendship, inclusive/exclusive, "good/evil"

- **Friendship** = repeated exposure × value compatibility × reciprocity × need for affiliation, minus barriers (social anxiety, betrayal, group norms).
- **Inclusive/exclusive** is the result of attachment style, history, temperament and culture.
- **There is no good/evil alignment.** Harmful behaviour emerges from low empathy, pressing needs, opportunity, moral justification and group pressure. "Evil" is an observer's judgement based on their beliefs, just like reputation.

---

## 9. Interaction and dialogue

### 9.1 Problem and approach **[Proposed]**

A menu that lists every action grows multiplicatively (actions × contexts × tones). The solution: separate **intent**, **input** and **presentation**.

```
INPUT (composer/suggestions/free text/world action) → SocialAct → SIMULATION
                                                                      ↓
                       Reply SocialAct + NPC affective state
                              ↓                       ↓
                      Text realisation          Portrait expression
```

### 9.2 SocialAct

```
SocialAct {
  actor, target,
  act:     Greet | Ask | Tell | Request | Command | Offer | Promise | Threaten |
           Insult | Compliment | Joke | Flirt | Confess | Apologize | Forgive |
           Gossip | Persuade | Deceive | Comfort | Refuse | Invite | Trade | Claim ...
  topic:   Proposition / object / person / action (optional)
  manner:  { warmth, dominance, directness, humor, intensity }   // -1..1
  channel: Speech | Gesture | Touch | Gift | Physical
  diction: DictionProfile
}
```

A few dozen action types plus a handful of tone parameters cover befriending, hostility, joking, romance and giving orders. "Ordering kindly" and "ordering threateningly" are one `Command` with a different `manner`. NPCs use the same structure when replying or interacting with other NPCs; at low LOD, NPC↔NPC interaction runs as SocialActs with no text.

### 9.3 Input layers

1. **Contextual suggestions (3–6 choices)**, ranked by relationship stage, NPC mood, last topic, culture and recent events.
2. **Verb browser** with categories and quick search.
3. **Tone modifiers** (gentle, firm, joking, cutting).
4. **World actions** (hitting, giving, touching) via the character's context menu.
5. **Free text (optional)**: a lexicon matcher detects marked lexemes and builds a diction profile; preview chips show the result and the player confirms.

All social options stay available; risk hints come from the player's own knowledge, and real consequences come from the simulation.

### 9.4 Diction as a simulation variable

Socially sensitive words or phrases are stored as marked **lexemes**:

```
Lexeme {
  concept,                           // meaning, independent of form
  surface: { dialect_id → string },
  register: 0..1,                    // 0 = kasar/familiar (coarse/familiar), 1 = very refined/respectful (respectful)
  social_marker: Peasant | Warrior | Noble | Priest | Child | Elder | Neutral,
  warmth: -1..1, intimacy: 0..1, vulgarity: 0..1,
  taboo: { culture_id → severity },
  metaphor_domain: Nature | Hunt | Sacred | Body | Craft | None,
  era_min
}
```

An initial coverage of 300–1,000 lexemes per language pack is enough for greetings, pronouns, kinship terms, request markers, politeness particles, terms of endearment, insults, taboo words, euphemisms and metaphors. Other content words may be neutral. Tiered speech levels (like ngoko/krama) are modelled as one `concept` with several `surface`s of different register. For procedural cultures, written forms are generated by a phonotactic generator, while social features come from culture parameters.

**Diction profile on an utterance:**

```
diction: { register_level, address_form, honorific_use(Correct|Absent|Wrong),
           vulgarity, directness, hedging, taboo_hits[], dialect_markers, metaphor_domain }
```

**How NPCs judge it:**

- **Register mismatch:**
  ```
  expected    = f(status_gap, relationship, setting, audience)
  delta       = actual_register - expected
  face_threat = max(0,-delta) * (0.5 + 0.5*status_gap) * (0.6 + 0.4*audience) * culture.deference
  ```
  Too low reads as rude; too high can read as sarcasm, flattery, or keeping one's distance.
- **Taboo:** `offense = Σ severity(culture) * conservatism * context * (1 - intimacy)`. Cultures also have approach scripts (for example courting indirectly through nature metaphors), so `directness` and `metaphor_domain` are judged too.
- **Accommodation:** using the same dialect and idioms raises affection and trust; overdoing it reads as mockery.
- **Comprehension:** dialect distance and foreign vocabulary lower `comprehension`; misunderstanding becomes a source of conflict or comedy.

**Player language competence:** the player only sees the registers and vocabulary their character has mastered, and can slip (`honorific_use = Wrong`) when competence is low. The player can learn new vocabulary and registers through experience.

### 9.5 NPCs speaking: idiolect

```
Idiolect { formality_bias, verbosity, directness_bias, favored_variants[concept→lexeme],
		   fillers, catchphrases, metaphor_domain_weights, taboo_avoidance,
		   dialect_id, vocab_size, sentence_pattern_weights }
```

Generated from background and the `npc_id` seed, then adjusted by `manner` and affective state (anger shortens sentences, fear adds hedging). Because words are data, **words can spread** through the cultural diffusion system: new slang, dialect divergence between villages, words becoming taboo or polite across generations.

### 9.6 Text realisation

- **Content planning** from the NPC's belief store (only what they know, with its sources).
- **Surface realisation** by a grammar-based generator with slots conditioned on cultural and era register, idiolect, affect, relationship, and a memory of recently used templates.
- A **frame realizer** turns propositions into sentences with **evidentiality** markers taken from provenance ("I saw it myself", "they say", "I heard from ...").
- **Gesture narration** as its own channel, derived from body and affect.
- Text never changes state.

### 9.7 Portrait expression **[Decided]**

Portraits are generated procedurally with no hand-made image assets. Expression is driven by continuous parameters:

```
FaceParams { brow_height, brow_tilt, brow_furrow, eye_open, gaze_x, gaze_y,
             mouth_curve, mouth_open, mouth_tension, cheek_flush, tear, head_tilt }
```

Three-layer mapping:

1. **Base** from affect (`valence/arousal/dominance`).
2. **Action modifiers** (a smirk when joking, a lowered gaze when refusing).
3. **Cultural suppression:** display rules reduce visible expression, with some of it "leaking" through micro-expressions (a stiff jaw, rapid blinking).

Additionally: per-parameter inertia, blinking, eye micro-movements, breathing. Recommended implementation is a 2D deformation mesh or a shader on the face layer, not a sprite per expression.

---

## 10. Knowledge, conversation, claims, and research

### 10.1 Foundations **[Proposed]**

```
Proposition { kind: Event|State|Relation|Causal|Capability|Invention,
              subject, predicate, object, polarity, magnitude, time, causes[] }

Belief  { prop, confidence, provenance(saw/heard/inferred, from whom),
          learned_at, salience, valence, sensitivity, thread: Open|Closed }

Claim   { prop, speaker, listener, time, truth_hidden }
```

The world holds the **truth**. Speech is a claim. Reputation is not stored; it is computed from observers' beliefs about someone. Additional SocialActs: `Tell(prop)`, `Ask(prop)`, `Claim(prop)`.

### 10.2 NPCs raising topics

```
topic_score = salience * stake(NPC, prop) * relevance(listener, prop)
			  * appropriateness(context, culture) * disclosure_ok(prop)
```

- `stake` comes from the NPC's job and situation (farmers and merchants care more about food prices).
- Events spread through the social graph; an NPC only discusses what has reached them.
- **Causal attribution:** the economic simulation records the causes of large shocks (`price_delta ← event_id, share`). NPCs hold `Causal` beliefs that can be correct, partial or wrong according to the lens of their job, education and culture (merchant: trade routes; farmer: prices fell; priest: the wrath of the gods).

### 10.3 Sensitive topics and disclosure

Every belief carries a `sensitivity` derived from the appraisal when it was formed (loss, shame, guilt, secrets).

```
willingness = σ( a1*trust + a2*intimacy + a3*need_to_share + a4*tact(manner, diction)
                 + a5*culture.disclosure_norm - a6*sensitivity*(1 - intimacy)
                 - a7*audience - a8*trigger_arousal )
```

Possible responses: answering fully, answering partially or with euphemism, deflecting, staying silent, crying, getting angry at being pried into, asking back, or lying. A refusal is information the player can read (gesture, expression). Reciprocal self-disclosure raises intimacy; questions that trigger trauma raise sensitisation and lower trust.

### 10.4 NPCs asking the player

- **Open threads:** beliefs about something still ongoing (for example the player's child being ill) with an expectation of updates. `followup_score = care * thread_age_factor * closeness`. Scheduled as a follow-up event to stay consistent with LOD.
- **Questions that demand an answer:** `Ask` creates a `PendingQuestion` with a time window. The player's answer options are filled from the **world's truth**, plus evading, refusing or lying. Not answering is an action (`Ignore`) that is read according to culture.
- Lies are recorded as a `Claim`. If the NPC later gets a contradicting belief from another source, lie detection happens: trust and reputation drop.

### 10.5 Free claims and discovery

**Honest limitation:** without an ML model, the system does not understand arbitrary free sentences. Three reliable paths:

1. **Technology composer** (part of the Creative Canvas): a claim is assembled from concepts (material, process, tool, principle) into a *Technology Blueprint*.
2. **Keyword matching** against the concept graph for free text.
3. **Fantastical/unparseable claims:** still produce a social reaction (confusion, laughter, being thought mad) with no technological effect.

**Credibility assessment:**

```
logit(b') = logit(prior) + w1*cred(speaker) + w2*evidence + w3*group_belief
			+ w4*benefit_to_NPC - w5*skepticism*implausibility
```

`prior` and `implausibility` come from the claim's distance to the NPC's world model and its fit with religion and tradition.

**Research does not require belief:**

```
EV = b * benefit - cost(experiment)       // experiment if EV > 0
```

Illustrative example (the claim "red stone can be smelted into metal", `prior=0.05`): a sceptical shaman is ~3.5% convinced with a negative EV (scolds or reports); a curious craftsperson is ~10% convinced with a positive EV (tries it); an admiring follower is ~18% convinced (spreads it as a rumour).

Reaction actions: Laugh, Scold, Dismiss, AskEvidence, Believe, Investigate, Report, Exploit.

**From claim to technological progress:**

```
IdeaSeed        { claim, concept_graph, originator, cred }
ResearchProject { owner, hypothesis, requirements: materials/tools/knowledge/skills,
				  progress, attempts }
```

- Each attempt is resolved by a **domain validator** (material properties, simple physics) with an RNG keyed on `(npc, project, attempt)`.
- Outcomes: failure (the NPC learns why, possibly discovering a prerequisite), partial (a variant), success, or accidental discovery.
- There are no rigid era gates, but prerequisite costs keep leaps from being free.
- **Technology is knowledge held by people**, not a global unlock; it can be lost when its holders die. It spreads using the cultural diffusion model, with resistance from religious or political institutions.
- Provenance keeps the lineage ("the idea came from a player's claim at time T").

---

## 11. Creative systems and cultural evolution

(Expands Sections 7–9 of the initial specification.)

### 11.1 Creative Blueprint **[Proposed reinforcement]**

- **Content-addressed:** blueprint ID = hash of its contents; derivatives are tracked as a DAG (`parent_hash`), so provenance and style lineage come for free.
- **Typed schema per category** (architecture, cuisine, clothing, objects, technology) with a common core: components, parameters, constraints, materials, variation ranges.
- **Validators as per-domain plugins**, all returning `valid | valid-with-adjustments | rejected + reason`.
- **Variation** is a pure function `(blueprint, local_seed, context) → instance` within the blueprint's parameter ranges.
- **Editor:** a component/parametric approach is far more reliable than interpreting free drawings; free drawing becomes an optional layer whose result must still pass the validator.

### 11.2 Cultural diffusion and adoption **[Proposed]**

- Adoption decision = personal utility (aesthetics, cost, benefit, cultural fit) + social influence (a *threshold* or Bass model).
- Local adaptation = mutation of blueprint parameters against local materials and technology, producing new derivatives in the DAG.
- "The signature style of town X" can be analysed as a cluster of blueprint derivatives.
- The same mechanism spreads **words**, **technology** and **trends**.

### 11.3 Creative economy and ownership

As in the initial specification: ownership, licensing, copying and attribution as world rules that are configurable and differ between societies.

---

## 12. Hybrid AI layer

### 12.1 NPC decision levels **[Proposed]**

1. **Utility AI** for daily decisions (almost all NPCs, almost all of the time).
2. **GOAP/HTN** for multi-step plans (building a house, moving away to seek work, revenge).
3. **LLM** only for dialogue and optional creative interpretation, never in the simulation loop.

### 12.2 Three tiers of dialogue technology

| Tier | Contents | Cost | Status |
|---|---|---|---|
| 0 | Lexicon + grammar + composer, no ML | Microseconds, KB in size | Foundation, mandatory |
| 1 | Small classifier for free text → SocialAct proposal | A few MB | Optional |
| 2 | Local/API LLM only to polish sentences | Large | Optional, does not change state |

### 12.3 Rules for all AI output

- Runs asynchronously and does not block the tick.
- Output = structured `Proposal` → validated → becomes a Command.
- Whatever is accepted is **recorded as an event** (a requirement for deterministic replay).
- Generic provider interface: local, API, or a *null-provider* that returns "no suggestion".

---

## 13. Testing and benchmarks

**Determinism and LOD**

- **Fact round-trip:** `facts → expand → summarize` must not change facts (property test).
- **Statistical equivalence:** the same population at F0 and at F2 over several decades produces equivalent distributions, within tolerance, of age at death, age at marriage, number of children and job mobility.
- **Observation consistency:** look at an NPC, leave, come back; committed details must be the same.
- **Observer dependence:** different camera paths with no player intervention should ideally produce identical facts in untouched regions (a target; any difference must be measurable and explainable).
- **Boundary robustness:** NPCs at the edge of a zone do not cause duplicated or lost events.
- **Per-tick state hash** (cross-platform golden hash in CI).

**NPC and dialogue systems**

- **Population test:** one event applied to 1,000 NPCs with varied profiles; reactions must be diverse, plausibly correlated (more history of exposure to violence or adversity → more freezing/fleeing; more honour → more fighting), and not dominated by a single reaction.
- **Sensitivity test:** perturb each input by ±10%; the reaction distribution changes smoothly and does not jump.
- **Text variation:** measure repetition (unique n-grams per 1,000 dialogues) and rewrite the templates that appear most often.
- **Claims:** the same claim to 1,000 NPCs must produce a mix of laughter, rejection, doubt and a few researchers.
- **Threads and claims across LOD:** a thread saved when an NPC is demoted must reappear when it is materialised.

**100-year benchmark** (from the initial specification): 1 planet, 20 settlements, 10,000 NPCs, 100 years, no player, external AI off. Recommended as a regression test from the start, with scale raised step by step.

---

## 14. Main risks

1. **Very large scope.** The combination of ecology, individual NPCs, politics, culture and creative editors.
2. **Excessive coupling between NPC variables** produces behaviour like random mush. Controlled through coupling limits and population tests.
3. **Coefficient calibration** (affect, credibility, disclosure, diction) needs a harness that runs thousands of events and shows the distributions.
4. **Content authoring cost:** lexicon, grammar and social actions. Start with the highest-impact slots.
5. **Limited free-text expressiveness** without ML; sarcasm and irony are better handled through explicit `manner`.
6. **Players "breaking" the world** through clever claims. Controlled through prerequisite costs, validators, and credibility earned through evidence.
7. **The cost of chain promotion** in the scenario of teleporting into a dense city.
8. **The "observer-independence" promise** is hard to keep fully.
9. **Sensitive content** (violence, trauma, grief) needs content settings and theme warnings.
10. **UX across roles** (student, king, restaurant owner) has not been designed yet.

---

## 15. Decisions to lock and further topics

### 15.1 Decisions that are hard to change later **[Open]**

1. Core language and integration form (in-process library with a message API).
2. Planet representation and scale.
3. LOD policy and materialisation rules.
4. Determinism strategy (fixed-point vs float, counter-based RNG).
5. Core blueprint schema and validator contract.
6. `Proposition/Belief/Claim` and `SocialAct` schemas.
7. Recording AI output as events.
8. Sensitive-content policy and the level of realism of the trauma model.

### 15.2 Topics that still need deeper work

- Ledger schema and salience policy (what must be stored).
- Relationship model and detailed rules for how relationship vectors change.
- Lexicon schema and an initial catalogue of social actions (about 30 actions) with examples from two cultures.
- Grammar engine and frame realisation.
- Rules for belief propagation, rumours and lie verification.
- `ResearchProject` model and technology validators.
- Mapping affect to `FaceParams` and the portrait generator's standard landmarks.
- Player interface for very different roles.

---

## Appendix A. Glossary

| Term | Meaning |
|---|---|
| Ledger | The set of facts about NPCs, the world and history that must never be lost |
| LOD | Level of detail; here, the simulation fidelity level per NPC/region |
| Materialisation | Raising an NPC's resolution from a summary to full detail |
| Appraisal | An NPC's evaluation of an event along psychological dimensions |
| SocialAct | The single structure for player and NPC social actions |
| Lexeme | A word/phrase marked with social features (register, taboo, warmth) |
| Idiolect | One NPC's personal speech style |
| Proposition/Belief/Claim | A structured statement, an NPC's belief about it, and the log of utterances |
| Open thread | A topic whose status is still ongoing and worth asking about again |
| Blueprint | A structured, versioned definition of a creative work |
