# THE CHRONICLES — NPC System

**Document:** `NPC_SYSTEM.md`
**Status:** Design draft, version 2 (adds needs, goals, relationships, ledger, romance and family, content limits)
**Part of:** `THE_CHRONICLES_GRAND_DESIGN.md` (references: Part 5 LOD, 7 NPC, 8 Relationships, 9 Interaction, 10 Knowledge)

---

## 0. How to read this document

| Tag | Meaning |
|---|---|
| **[Decided]** | Explicitly chosen by the project owner |
| **[Proposed]** | Outcome of design discussion, recommended but not yet locked |
| **[Open]** | Not yet decided |

Notes:

- All numbers, coefficients, and worked calculations are **hand-calculated illustrations**. They are not calibrated and have not been run as code.
- Code snippets (pseudo-Rust/RON) are only notation for structure, not tested implementation.
- The core implementation language has not been decided.

### Document map

| Part | Contents |
|---|---|
| 1–6 | goals, pipeline, NPC data, perception and memory, appraisal and affect, decisions |
| 7–8 | needs, values, goals, arbitration, planning |
| 9 | relationships, grudges, traumatic bonding, social networks |
| 10–12 | culture, interaction and conversation, learning |
| 13 | ledger, salience, memory consolidation |
| 14 | romance, family, inheritance |
| 15 | content limits and filtering |
| 16–19 | LOD, end-to-end example, testing, risks |

---

## 1. Goals and principles

### 1.1 Goals **[Decided]**

- Every NPC reacts to and forms a different opinion about the same event (falls silent and broods, questions the player, runs, cries, hits back).
- NPCs are **not driven by exact labelled emotions** (angry, afraid, cautious). Reactions depend on time, environment, culture, background, and mental health.
- NPCs can take revenge both soon and far in the future.
- NPCs can develop traumatic bonding (Stockholm syndrome) depending on conditions.
- NPCs may or may not have friends, live inclusively or exclusively, be kind or cruel, all as an outcome of conditions, not an initial choice.
- The player's diction has real impact (register, taboo, approach style).
- NPCs can discuss world events and their family, ask about the player's family, and react in varied ways to the player's strange claims.

### 1.2 Design principles **[Proposed]**

1. **Emotion is a continuous state.** Labels are only derived outputs for display (UI, dialogue, log), never an input to decisions.
2. **NPCs act on belief, not world truth.** Misunderstandings, rumours, and lies emerge automatically.
3. **All actors use the same `Command` path.** The player is not a special case; NPC↔NPC uses the same action structure as NPC↔player.
4. **Few-to-many coupling.** Each modulator touches at most two terms of a formula. "Everything depends on everything" produces behaviour like random mush that cannot be tuned.
5. **Facts are preserved, details are reconstructed.** LOD may change *how* something happens; it may not change *whether* it happens.
6. **Explainability.** Every decision stores a short trace so it can be debugged.
7. **AI does not decide.** AI only proposes or decorates the presentation; the simulation remains the authority and must work without AI.
8. **Closed registry.** All actions, event types, and ledger entry types come from a data registry; anything not registered does not exist in the world and is rejected by the validator with no effect (part 15).
9. **Presentation is separate from simulation.** The display detail level of dark content is set on the client and does not affect state.

---

## 2. Pipeline overview

```
Identity ──► Perception ──► Belief & Memory ──► Appraisal & Affect ──► Decision ──► Action
	 ▲                                                                              │
	 └─────────────── Learning (relationships, traits, habits, ledger) ◄── Consequences ◄──┘
```

Three decision tempos run at the same time:

| Tempo | Scale | Contents |
|---|---|---|
| Fast | seconds | immediate reactions (freeze, flee, fight back, cry, ask) |
| Medium | minutes to months | goals, plans, grudges, reporting, recovery |
| Slow | years | life course: education, work, marriage, migration, ageing, death |

---

## 3. NPC identity and data

### 3.1 Five data layers **[Proposed]**

| Layer | Speed | Example contents | Nature |
|---|---|---|---|
| Temperament and traits | Very slow | threat sensitivity, impulsivity, empathy, openness, scepticism, need for affiliation, attachment style | ledger |
| Background | Append-only | upbringing, losses, childhood adversity (abstract parameters, not events), experience of violence as an adult, economic status, education | ledger |
| Culture | Slow, per community | honour norms, deference, legitimacy of violence, emotional display rules, self-disclosure norms, help-seeking norms, lexical taboos | community data |
| Mental health | Medium | stress load, regulation, mood baseline, sensitization, sleep quality, social support | ledger |
| Momentary state | Fast | valence, arousal, dominance, fatigue, needs, position, activity | ephemeral (may be discarded when LOD drops) |

Additional to the five layers: body and physical health, work and economy, family, and idiolect (personal language style).

### 3.2 Identity

- Every NPC has a **persistent 64-bit ID** (not an array index), stable across saves and across LOD.
- Identity stays consistent even when update frequency is lowered.

### 3.3 No diagnosis flags

Conditions such as depression or trauma are not stored as flags. They emerge from a combination of parameters (low mood baseline, weak regulation, high sensitization). If the game needs to display a name, that name is only a derived label.

---

## 4. Perception, belief, and memory

### 4.1 Perception

NPCs do not see everything. Perception is limited by range, attention (a limited budget), and condition (fatigue, crowding). What comes in are **observations**, which are then interpreted. The actor's intent, for example, is judged from the NPC's belief about the actor, so an accidental blow can be read as an attack.

### 4.2 Belief store

```
Belief { prop, confidence, provenance(seen/heard/inferred + from whom),
		 learned_at, salience, valence, sensitivity, thread: Open|Closed }

Proposition { kind: Event|State|Relation|Causal|Capability|Invention,
			  subject, predicate, object, polarity, magnitude, time, causes[] }
```

Consequences:

- Eyewitnesses and rumour listeners have different knowledge states.
- Beliefs can be wrong, partial, or distorted.
- **Reputation is not stored.** It is computed from observers' beliefs about someone, so it is always contextual per NPC and community.

### 4.3 Memory

| Type | Contents | Dynamics |
|---|---|---|
| Episodic | events, participants, place, time, salience, valence, source | formed only if *salient* enough; decays without repetition |
| Semantic | summaries ("Budi is a hard worker"), world regularities | result of periodic (batch) consolidation of episodic memory |
| Social | what others did to me, who is close to whom | basis of relationships and grievances |

Cycle: formation → strengthening (repetition, rumination) → decay → consolidation → **distortion on recall** (mood bias, self-serving bias) → retrieval. Capacity is limited so that small things are forgotten naturally. Provenance is preserved during consolidation.

---

## 5. Appraisal and affective state

### 5.1 Affective state

```
Affect { valence[-1,1], arousal[0,1], dominance[0,1] /*sense of control*/, fatigue }
```

These three continuous axes drive facial expression, tone of voice, the impulsivity threshold, and the action-selection temperature.

**Already built (2026-12-13), early version:** `scenes/world/npc_affect.gd` (`NpcAffect`) computes `[valence, arousal, dominance]` per villager. The formula: base + personal temperament (a fixed offset derived from that person's ID) + sum of conditions × their weights (`data/npc/affect.json`). The conditions: bond with the player, wounded, disabled, fighting, seeking retribution, fleeing, grudge, refusing to talk, grieving, low morale, on strike. The numbers are still illustrations and not calibrated. This affect currently drives only the face. Tone of voice and action selection do not use it yet. Greeting text still picks the mood word with ordered rules (`VillagerNPC.mood_expression`), so that a "grieving" greeting always has someone being mourned. Environmental conditions (weather, night, village hunger) are not yet terms because their systems do not yet provide the values.

### 5.2 Appraisal dimensions

Every event is appraised on:

- personal relevance and novelty,
- actor's intent (from belief) and fairness,
- norm violation (computed against the NPC's own culture),
- coping potential, **split three ways**: fight, flee, seek help,
- expectation of repetition,
- the actor's relevance to the NPC.

For social actions, add: `face_threat`, `intimacy_claim`, `power_claim`, `humor_fit`, `reciprocity_expectation`, `register_mismatch`, `taboo_offense`, `accommodation`, `comprehension`.

### 5.3 Core formulas (illustration)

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

The same blow produces different appraisal vectors: an insult for a high-honour fighter, something "ordinary" that triggers freezing for someone who grew up in a harsh environment, barely felt by someone who is grieving.

### 5.4 Mental health dynamics

| Parameter | Raised by | Lowered by | Effect |
|---|---|---|---|
| Stress load | salience-weighted negative events, unmet needs | rest, social support, time | raises baseline arousal |
| Regulation | innate traits, support, enough sleep | chronic stress, fatigue | lowers effective impulsivity and extreme reactions |
| Sensitization (per trigger) | threatening events tied to the trigger | repeated safe exposure (extinction, slow) | raises `threat_eff` for that trigger |
| Mood baseline | slow moving average of valence | loss, isolation, poor sleep | shifts the valence of all events |
| Social support | computed from relationships (trust + affection of reachable people) | loss of close people, isolation | raises `support_pot`, lowers stress |

---

## 6. Decisions

### 6.1 Fast tempo: reactions

**Drives:**

| Drive | Formula (illustration) |
|---|---|
| retaliate | `intent * (0.4*unfair + 0.3*norm_viol + 0.3*honor) * (1 - 0.5*agreeableness)` |
| protect | `threat_eff * (0.5 + 0.5*threat_sensitivity)` |
| appease | `threat_eff * (1 - fight_pot) * dependence_on_actor` |
| seek_help | `threat_eff * support_pot * help_seeking_norm` |
| understand | `novelty * (1 - 0.5*threat_eff) * openness * (1 - arousal)` |
| express | `arousal * abs(valence) * (1 - regulation)` |

**Action repertoire** (data, not code; contributors add to it through content files):

| Action | retaliate | protect | appease | seek_help | understand | express | Feasibility |
|---|---|---|---|---|---|---|---|
| freeze | 0 | 0.5 | 0.1 | 0 | 0 | 0.1 | 1 |
| flee | 0 | 1.0 | 0 | 0 | 0 | 0 | escape_pot |
| fight | 1.0 | 0.4 | 0 | 0 | 0 | 0 | fight_pot |
| cry | 0 | 0 | 0.2 | 0.3 | 0 | 1.0 | 1 |
| ask_why | 0 | 0 | 0.2 | 0 | 1.0 | 0 | 1 |
| appease | 0 | 0.3 | 1.0 | 0 | 0 | 0 | 1 |
| call_help | 0 | 0 | 0 | 1.0 | 0 | 0 | support_pot |

**Utility and selection:**

```
U(a) = feasibility(a) * Σ_k drive_k * serves[a][k]
	   - display_cost(a, audience, culture) - risk_cost(a) + habit(a)

T    = 0.15 + 0.5 * arousal * impulsivity * (1 - regulation)
P(a) = softmax(U(a) / T)            // RNG keyed on (npc_id, event_id)
```

- `display_cost` carries the culture's display rules (crying in public, running from a challenge).
- `habit` is a small bias from actions that succeeded before; it gives each NPC a consistent "style".
- Low temperature means near-deterministic choice (calm, deliberate); high temperature spreads the choices (impulsive).
- **A reaction is a sequence.** Evaluation repeats every 0.5 to 1 second; example: freeze → cry → flee.
- Fast reactions leave **traces** (grievance, wounds, conditioned fear) that the slow tempo reads.

**Illustrative example: the player hits someone in public**

| Action | P for A (honour culture, impulsive, friends present) | P for B (trauma history, no support) |
|---|---|---|
| fight | ~37% | ~2% |
| freeze | ~20% | ~31% |
| flee | ~8% | ~26% |
| cry | ~9% | ~23% |
| appease | ~6% | ~11% |
| ask_why | ~11% | ~4% |
| call_help | ~8% | ~3% |

Even the NPC most inclined to retaliate only hits back about a third of the time.

### 6.2 Medium tempo: goals and plans

Needs, values, goal sources, arbitration, and planning are detailed in **parts 7 and 8**. In short: goals arise from needs, values, obligations, grievances, and opportunities; they are chosen at decision points with commitment inertia; and multi-step plans are stored as continuation events so they stay consistent across all LODs.

### 6.3 Slow tempo: life course

Birth, education, work, marriage, migration, ageing, and death are scheduled as *hazard rate*-based processes with the same semantics at every LOD level. Changing conditions (for example falling ill) cancel and resample scheduled events.

---

## 7. Needs and values

### 7.1 Principles **[Proposed]**

- Needs are **continuous satisfaction levels**, not a rigid hierarchy. Urgency arises from non-linear curves, so severe hunger overrides almost everything without a "physiological always wins" rule.
- Every need has a **per-individual weight** (traits, culture, life stage), so different people prioritise different things.
- Needs are satisfied through **affordances** provided by objects, places, people, and institutions. Affordances are data, not code.

### 7.2 Need schema

```
Need {
  id, level: 0..1,          // 1 = fully satisfied
  decay_rate,               // per hour; modulated by activity, age, health
  weight,                   // from traits, culture, life stage
  k,                        // steepness of the urgency curve
  theta_crit                // critical threshold (triggers a hard interrupt)
}

urgency(n) = weight_n * (1 - level_n)^k_n
```

| Need | Value source | k (illustration) | Modulated by |
|---|---|---|---|
| Food, drink | decays with time and activity | 3–4 (steep) | age, physical labour, health |
| Sleep | decays while awake | 2.5 | age, stress, environment |
| Warmth/shelter | computed from climate and dwelling | 2 | weather, clothing |
| Health/pain | from bodily condition | 3 | wounds, illness |
| Safety | from beliefs about danger and chronic insecurity | 2 | sensitization, history |
| Affiliation | decays while isolated | 1.5 | traits, attachment style |
| Intimacy/romance | from relationship status | 1.2 | life stage, culture |
| Status/being respected | computed from others' beliefs about them | 1.5 | culture, traits |
| Autonomy, competence | from room to choose and skill progress | 1.2 | traits, role |
| Meaning | from how well life fits values and beliefs | 1.0 | religion, values |
| Stimulation | decays during routine | 1.0 | openness |
| Caregiving | only when there are dependants | 2.5 | dependants' condition |

Physiological needs are steep (high k), while social and meaning needs are gentle: their shortfall is felt slowly but accumulates.

### 7.3 Satisfaction through affordances

```
Affordance {
  action, provider (benda | place | pedestrian | institusi),
  satisfies: { need → delta },
  requires: [...],            // tools, permission, relationship
  cost: { time, resources, risk, social_cost },
  social_context
}

delta_efektif = base * quality(provider, relasi) * (1 - saturation)
```

- `quality` for people depends on the relationship: chatting with a close friend satisfies affiliation far better than chatting with a stranger.
- `saturation` gives *diminishing returns*, so no single action can be exploited.
- Contributors add ways to satisfy needs (rituals, markets, parks) through data files, without touching core code.

### 7.4 Effect on mental health and affect

```
stress_load      += γ * Σ_n max(0, urgency_n - 0.5) * dt
baseline_valence -= c * Σ_n max(0, urgency_n - 0.3)
```

Unmet needs raise stress and shift mood, so fast-tempo reactions change too (higher baseline arousal, weaker regulation). This bridges needs and the affect system without extra coupling.

### 7.5 Desperation and harmful behaviour

Harmful behaviour is not given a flag. It emerges when pressing needs push down the norm cost:

```
norm_cost_eff = norm_cost * (1 - δ * desperation)      // desperation = maximum physiological urgency
														// δ ≤ 0.6, modulated by personal moral values
```

A starving person is more likely to steal, but not everyone: the δ cap and personal values (7.6) make some still refuse. Witnesses and norm enforcers react through the existing belief and consequence systems.

### 7.6 Value vector **[Proposed]**

```
Values { security, achievement, benevolence, tradition, power, hedonism, self_direction }
```

Generated from culture, background, and temperament; shifts only very slowly (faster in adolescence, then stable). Values are used to:

1. weight the **importance** of goals,
2. judge actions morally (norm and fairness appraisal),
3. determine **inner conflict**: two conflicting values raise stress and produce rumination without a special script.

---

## 8. Goals, arbitration, and planning

### 8.1 Goal structure and sources **[Proposed]**

```
Goal {
  id, kind, target,
  desired_state: Proposition,
  urgency, importance,
  deadline?, commitment, origin,
  parent?, status: Active|Suspended|Done|Failed|Abandoned
}
```

| Source | Example |
|---|---|
| Needs | eat, sleep, look for friends |
| Values and ambition | become chief, build a business, raise a family |
| Obligations | promises, debts, role duties, open threads, family obligations |
| Reactive | escape, report, take revenge (from grievance) |
| Opportunity | job offers, visible affordances |

Goals are layered: **life** (years), **project** (days to months), and **action** (minutes to hours). Life-stage transitions (adolescent, adult, elder) produce new candidate goals: identity and belonging, partner and livelihood, legacy.

### 8.2 Goal score

```
S(g) = ( a*urgency + b*importance ) * P_success * norm_support
	   + inertia(g) - switch_cost
```

- `P_success` is computed from the NPC's beliefs about ability and conditions, not world truth.
- `norm_support` reflects cultural support, including the norm cost already softened by desperation (7.5).
- `inertia` gives a bonus to the goal currently being worked on and decays when it stalls or fails repeatedly. This stops NPCs switching goals every tick, and also stops them persisting forever.
- Future value uses hyperbolic discounting `v / (1 + k*delay)`, with `k` as a trait. Impulsive means high `k`, so procrastination or choosing quick gratification emerges naturally.

### 8.3 When arbitration runs

Not every tick, but at **decision points**:

- a need crosses a threshold,
- a relevant new belief,
- a plan step completes or fails,
- an interrupt from a SocialAct or event,
- a periodic pause (interval adjusts to the LOD level).

**Hard interrupts** (a need below `theta_crit`, threat, pain) bypass normal arbitration. Selection among candidates uses top-K with softmax and a temperature from traits, so behaviour varies but stays explainable.

### 8.4 Arbitration example (illustration, not yet run)

Sari is harvesting. She is starting to get hungry, her child is ill, and she holds a small grudge against a neighbour. Weights `a=0,6`, `b=0,4`.

| Goal | urgency | importance | P_success | norm | inertia/cost | Score |
|---|---|---|---|---|---|---|
| G1 Keep harvesting | 0.4 | 0.6 | 0.9 | 1.0 | +0.10 (inertia) | 0.53 |
| G2 Eat | 0.7 | 0.7 | 0.95 | 1.0 | −0.05 (switch) | 0.62 |
| G3 Visit sick child | 0.5 | 0.9 | 1.0 | 1.0 | −0.05 | 0.61 |
| G4 Take revenge on neighbour | 0.2 | 0.4 | 0.4 | 0.6 | −0.05 | 0.02 |

G2 and G3 are nearly tied. Two mechanisms resolve this:

1. **Plan merging:** the planner looks for a plan that satisfies both ("get food, then bring it to the child while visiting").
2. **Unresolved conflict** raises stress and rumination. If an important goal fails to be met, the NPC experiences frustration: dominance drops, `habit` shifts, and the goal may be postponed or abandoned.

### 8.5 Planning

```
PlanAction { id, preconds (up belief), effects, cost{time,energy,risk,social_cost},
			 duration, skill_req }
```

- GOAP/HTN with a **budget**: maximum depth (for example 6 steps) and the number of node expansions are capped. Common goals use *cached* HTN methods.
- Preconditions are evaluated against the NPC's **beliefs**. Plans can fail because the world is not as expected, and failure updates beliefs and `habit`.
- Replan at most twice, then the goal is marked frustrated and importance is recalibrated (or it is abandoned, with a sunk-cost bias according to traits).
- **Routines:** action sequences that often succeed are compressed into routines. These are also the source of the F1 schedule templates.

### 8.6 Shared goals and commitments

Plans that involve other parties (marriage, trade, hunting together) are negotiated through SocialActs (`Offer`, `Promise`) and stored as:

```
Commitment { id, parties, terms: Proposition, deadline, penalty, created_by, status }
```

Commitments involving the player go into the permanent-class ledger (C0) and become hard events in LOD, so the NPC is guaranteed to be raised in resolution on time.

### 8.7 Social roles

Roles and jobs produce **scheduled obligations** and behavioural norms. This is the source of goals that make people look "alive": farmers, guards, and teachers have different rhythms.

### 8.8 Link to appraisal

Two additional appraisal dimensions:

```
goal_relevance   = overlap(event, NPC active goals)
goal_congruence  = -1..1  // helps or hinders goals
valence          += k * goal_congruence * importance(goal)
dominance        += m * goal_congruence
```

The same event can make two NPCs react differently purely because their active goals differ, and goal progress or failure moves mood in a natural way.

---

## 9. Relationships, grudges, and traumatic bonding

### 9.1 Principles **[Proposed]**

1. **Relationships are directed.** A's view of B is not the same as B's view of A.
2. **A relationship is a summary of experience**, updated by events and SocialActs weighed by appraisal and belief, not an invented variable.
3. **Events are judged through attribution.** Intentional harm weighs heavily, accidental harm lightly.
4. **Cross-dimension coupling is limited and explicit** (9.7). Other dimensions move on their own.
5. **Decline is faster than recovery** (negativity bias), modulated by traits and attachment style.

### 9.2 Schema

```
Relation (terarah, jarang/sparse) {
  // core dimensions
  trust: Beta(alpha, beta),    // mean = alpha/(alpha+beta); alpha+beta = certainty
  affection, fear, resentment, dependence, respect, perceived_power,   // 0..1
  familiarity,                 // cumulative exposure (0..1, log)
  obligation_balance,          // -1..1: who owes a favour to whom
  romantic_interest,           // 0..1, only when there is a preference and norms allow it
  // internal per-relationship state
  rationalization,             // 0..1: justification of mistreatment
  believed_reciprocity,        // the NPC's guess about the other's feelings
  // structure
  structural_ties: [Kin | Spouse | Employer | Lord | Neighbor | ...],
  last_interaction, bond_strength
}

Impression (belief about another person's traits, with confidence) {
  warmth, competence, honesty, danger
}
```

- **Trust as a Beta** gives both the level of trust and *how certain* the NPC is. A stranger at `Beta(2,2)` has a mean of 0.5 but shifts easily; someone known for a long time is hard to sway.
- **Impression** is a belief about traits (warm, capable, honest, dangerous). It is the source of `intent` in appraisal and explains why reputation spreads through gossip.
- **Labels** (acquaintance, friend, close friend, rival, enemy, lover) are computed from the vector and structural type, with hysteresis. Labels are only for UI and dialogue, never an input to decisions.

### 9.3 General form of the update rule

```
Δdim = lr_dim(NPC) * w_event * impact_dim(event_class, appraisal)
	   * attribution(event) * surprise(event) * (1 - saturation_dim)
	   * context(audience, culture)
```

- **lr_dim(NPC)** comes from traits and attachment. Anxious attachment raises fear and clinginess faster; avoidant attachment raises affection more slowly.
- **attribution**: `intent_belief` for harm or benefit. Accidental ≈ 0.2×.
- **surprise** = `|aktual − ekspektasi|`. Kindness from someone thought to be bad (and vice versa) weighs more.
- **saturation** gives *diminishing returns*, so repeated gifts do not automatically buy affection.
- **context**: public events weigh more for respect and power; culture modulates (public humiliation is far heavier in honour cultures).

**Trust as a Beta, with negativity bias:**

```
benefit event:  alpha += w_pos * value * sincerity
harm event:     beta  += w_neg * severity * intent
				 w_neg ≈ 3 * w_pos           // negativity bias (illustration)
```

One betrayal erases many kindnesses, and restoring trust takes many good events in a row.

### 9.4 Event impact table (data, not code)

Direction and relative magnitude (illustration):

| Event | trust | affection | fear | resentment | respect | perceived_power | obligation |
|---|---|---|---|---|---|---|---|
| Help given | ++ (α) | + | 0 | − | + | 0 | indebted |
| Gift | + | + (saturates quickly) | 0 | 0 | 0 | 0 | indebted (small) |
| Intentional harm | −−− (β) | − | ++ | ++ | − | + (if the actor is strong) | 0 |
| Betrayal | −−−− | −− | + | +++ | −− | 0 | 0 |
| Public humiliation | − | − | 0 | ++ | −− (depending on culture) | 0 | 0 |
| Joke well received | + (small) | ++ | 0 | 0 | 0 | 0 | 0 |
| Self-disclosure | + | ++ | 0 | 0 | 0 | 0 | 0 |
| Promise kept | + (α) | + | 0 | 0 | + | 0 | 0 |
| Promise broken | −− (β) | − | 0 | + | − | 0 | 0 |
| Lie exposed | −−− (β) | − | 0 | ++ | − | 0 | 0 |
| Protection/rescue | +++ | ++ | −− | −− | ++ | 0 | indebted (large) |
| Shared experience (working, hunting) | + | + | 0 | − (small) | + | 0 | 0 |
| Beating | −−− | − | +++ | +++ | − | + | 0 |

Contributors add new event classes through a single data entry.

### 9.5 Special mechanisms

**Exposure and familiarity.**

```
familiarity += lr_f * (1 - familiarity) * quality_of_contact
```

Mere exposure raises affection slightly for NPCs with a high need for affiliation, only when there has been no bad experience. Familiarity slows the decay of other dimensions and widens the range of topics that are appropriate to discuss.

**Reciprocity and debts of gratitude.**

```
obligation_balance += (nilai_bantuan_diterima - nilai_bantuan_diberikan) * reciprocity_norm(culture)
```

A large positive balance produces gratitude (an urge to repay); a large negative balance produces irritation in the party who keeps giving. A giver who "keeps score" is read as transactional, so affection grows more slowly.

**Decay.** Each dimension decays toward baseline with a different half-life:

| Dimension | Half-life (illustration) | Notes |
|---|---|---|
| affection | weeks for shallow bonds, years for strong bonds (`bond_strength`) | decays slowly without contact |
| trust | very slow | does not decay on its own, only shifts with evidence |
| fear | depends on sensitization | decays quickly when safe, slowly when sensitization is high |
| resentment | months, but **kept alive by rumination** | held in place as long as the grievance keeps being dwelt on |
| familiarity | very slow | never zero after knowing someone a long time |

**Reputation and hearsay (indirect updates).**

```
w_effective = w_event * trust(sumber) * discount_secondhand * (1 - kepercayaan_diri_pada_impresi_lama)
```

Gossip from a trusted person weighs more, but still less than direct experience. Rumour distortion can make an impression wrong, which is corrected when the NPC meets that person themselves.

**Hidden motives and flattery.**

```
sincerity_belief = 1 - ulterior_motive_estimate       // from impression, context, scepticism
```

A gift that clearly benefits the giver and appears suddenly lowers `sincerity_belief`, so the rise in affection and trust is heavily discounted and can trigger suspicion. Repeated gifts are also subject to saturation.

### 9.6 Betrayal, apology, and recovery

```
betrayal_impact = base * (0.5 + 0.5*trust_prior) * (0.5 + 0.5*intimacy)

apology_quality = sincerity * costliness * acknowledgment_of_harm * culture.repair_norm
Δresentment    = - r * apology_quality * (1 - severity_factor)
trust: alpha  += small * apology_quality     // much smaller than the harm weight
```

- The closer and more trusting, the deeper the wound of betrayal.
- Cheap, repeated apologies without a change in behaviour lose their effect. Compensation and consistent subsequent behaviour are stronger than words.
- Forgiveness only happens when `resentment` is below a threshold and the NPC is willing (traits, culture, values).
- After a betrayal, a relationship rarely returns to where it was.

### 9.7 Cross-dimension coupling (the only ones allowed)

| Coupling | Rule |
|---|---|
| `resentment` → `affection` | high `resentment` brakes the growth of affection: multiplier `(1 − 0,5*resentment)` |
| `trust` → disclosure | trust limits the depth of topics one is willing to discuss |
| `fear` → `respect` | fear can raise a false respect toward the strong (via `perceived_power`), not affection |
| Traumatic bonding | see 9.9 |
| Protection → `fear`, `affection` | a rescuer lowers fear and raises affection and respect |
| Triangle loyalty | see 9.11 |

### 9.8 Grievances and grudges

```
Grievance { target, intensity, attribution(intended?), harm,
			rumination, last_triggered_at }
```

- **Rises** through rumination (remembering, seeing the actor, being mocked).
- **Falls** through decay, social support, apology, life changes.
- Becomes a **revenge goal** when intensity is high, there is an opportunity (relative strength, allies), cultural norms allow it, and traits support it (impulsivity, low empathy, patience).
- Can end as forgiveness, reconciliation, or displacement onto another target.
- Plans are made with GOAP and scheduled as continuation events, so revenge years later is cheap and consistent with LOD.

### 9.9 Traumatic bonding

Not implemented as a status. The pattern emerges when these come together: high power asymmetry and the NPC cannot leave, dependence on the perpetrator, social isolation, random reinforcement (violence mixed with kindness), cognitive dissonance that triggers rationalization, and a vulnerable attachment style and history.

```
dissonance = harm_recent * (1 - escape_pot) * dependence * isolation
rationalization += σ * dissonance                       // σ ≈ 0.35 (illustration)
resentment_gain  = base_harm * (1 - rationalization)    // justification dampens the grudge
affection_gain  *= (1 + κ * recent_harm * dependence)   // relief effect when kindness appears after harm
```

All variables already exist in other systems: `escape_pot` from appraisal, `dependence` from relationships or economy, `isolation = 1 − social_support`. When `dependence` or `isolation` is low, dissonance approaches zero and the pattern does not form. `rationalization` also changes behaviour through action utility (defending the perpetrator, self-blame, refusing help), not through a separate rule.

**Illustrative example** (not calibrated): three cycles of beating followed by giving food. B depends on the player and is isolated (`dependence=0,7`, `isolation=0,9`, `escape_pot=0,2`). A is independent (`dependence=0`, `isolation=0,3`, `escape_pot=0,8`).

| Variable after 3 cycles | NPC B | NPC A |
|---|---|---|
| `rationalization` | ≈ 0.32 | 0 |
| `resentment` | ≈ 0.64 | ≈ 0.81 |
| `fear` | ≈ 0.83 | ≈ 0.58 |
| `affection` | ≈ 0.46 | ≈ 0.26 |
| `trust` (mean) | ≈ 0.32 | ≈ 0.32 |
| `dependence` | 0.70 | 0 |

B becomes afraid, keeps a fair amount of affection, and B's grudge is partly dampened by justification: fear and affection rise together, and B tends to defend the perpetrator. A accumulates a grudge with low affection and is not bonded, so A tends toward avoidance, reporting, or revenge. Trust stays low in both: traumatic bonding is not about trust, but about fear and dependence.

### 9.10 Friendship, inclusive/exclusive, "good/evil"

- **Friendship** = repeated exposure × value compatibility × reciprocity × need for affiliation, minus barriers (social anxiety, betrayal, group norms). Withdrawal after betrayal or violence can persist or recover.
- **Inclusive/exclusive** is the result of attachment, history, temperament, and culture.
- **There is no good/evil alignment.** Harmful behaviour emerges from low empathy, pressing needs, opportunity, moral justification, and group pressure. "Evil" is an observer's judgement based on their beliefs.

### 9.11 Social networks and groups

- **Size limits:** active relationships are capped (illustration: inner circle ≈ 5, close ≈ 15, friends ≈ 50, acquaintances ≈ 150). Relationships beyond the cap are pruned based on `bond_strength` and last contact. The graph stays sparse and cheap.
- **Transitivity:** friends of friends tend to become known and liked; enemies of friends tend to be suspected (small rate, to produce clusters).
- **Ally defence:** if A harms B and C is close to B:

  ```
  Δresentment(C→A) = affection(C→B) * empathy(C) * norm_support * severity
  ```

  Disputes spread and form factions without a script.
- **Group bias:** a cultural parameter that shifts the weight of harm and kindness toward members of other groups.
- **Role structure:** structural ties (parent–child, spouses, employer–worker, ruler–follower) carry normative expectations. A mismatch between the actual vector and the expectation becomes a source of conflict and decisions.

### 9.12 How relationships affect other parts

| Dimension | Affects |
|---|---|
| `trust`, `impression.honesty` | intent-attribution prior; acceptance of gossip; credibility of claims; willingness to disclose |
| `resentment` | retaliate drive, grievance rumination, avoidance behaviour |
| `fear`, `perceived_power` | appease and protect drives, obedience to commands |
| `affection`, `familiarity` | affiliation satisfaction, helping behaviour, topic choice, tolerance of mistakes |
| `dependence` | appease, persistence of harmful relationships, traumatic bonding |
| `respect` | deference, acceptance of advice, status |
| `obligation_balance` | urge to repay a favour or demand repayment |
| `romantic_interest` | romantic actions, sensitivity to approach scripts and taboos |
| `believed_reciprocity` | decision to confess feelings, anticipated risk of rejection |

---

## 10. Culture as a modulator

Culture has only a limited set of points of influence:

| Point | Effect |
|---|---|
| `norm_distance` | how much an event is considered a violation |
| `display_cost` | makes certain actions expensive or cheap in front of an audience |
| `violence_legitimacy`, `honor_weight` | shift the retaliate drive |
| `deference` | scales face threat from register mismatch |
| `disclosure_norm`, `help_seeking_norm` | shift willingness to confide and to seek help |
| lexical taboos, approach scripts | determine which diction is offensive or appropriate |

**Expression display rules (built 2026-12-13):** each culture may have a `display` in `cultures.json`:

| Key | Meaning |
|---|---|
| `expressiveness` | how far feelings show on the face (1 = as they are) |
| `mask_negative` | how much bad feeling is held back in front of the player; decreases the closer that person is to the player |
| `leak` | the part of what is held back that still leaks out, only on one side of the face (that person's favoured side), so the face is asymmetric |

Strong feelings break through the mask: when arousal passes `mask_break_from`, the holding back weakens (`data/portrait/expressions.json` `affect_blend`). Cultures that do not write their own rules use `display_default` in `data/npc/affect.json`. Initial numbers: `wind_plains` and `blue_wave` are open, `northern_mist`, `fire_peak` and `old_roots` hold back, `river_current` is in the middle.

---

## 11. Social interaction and conversation

### 11.1 SocialAct

```
SocialAct {
  actor, target,
  act:     Greet | Ask | Tell | Request | Command | Offer | Promise | Threaten |
		   Insult | Compliment | Joke | Flirt | Confess | Apologize | Forgive |
		   Gossip | Persuade | Deceive | Comfort | Refuse | Invite | Trade | Claim ...
  topic:   Proposition / benda / pedestrian / tindakan
  manner:  { warmth, dominance, directness, humor, intensity }
  channel: Speech | Gesture | Touch | Gift | Physical
  diction: DictionProfile
}
```

A few dozen actions × tone parameters cover befriending, hostility, joking, romance, and giving orders without multiplying menus. NPCs reply with the same structure through the same utility engine.

### 11.2 Diction and idiolect

- Socially sensitive words are **marked lexemes** (register, social marker, warmth, intimacy, per-culture taboo, metaphor domain).
- **Register mismatch:** `face_threat = max(0,-delta) * (0.5 + 0.5*status_gap) * (0.6 + 0.4*audience) * deference`, with `delta = register_aktual - register_diharapkan`.
- **Taboo:** `offense = Σ severity(culture) * conservatism * context * (1 - intimacy)`; an approach style that is too direct is also judged according to the cultural script.
- **Accommodation and comprehension:** shared dialect and idioms raise affection; dialect distance lowers `comprehension`.
- **Per-NPC idiolect:** formality weight, favourite words, sentence patterns, metaphor domains, taboo avoidance. Style changes with affect (anger shortens sentences). Words can spread through the cultural diffusion system.

### 11.3 Knowledge in conversation

- **Topics** are chosen from beliefs: `salience × stake × relevansi × kepantasan × kesediaan mengungkap`. An NPC discusses war or food prices according to the stakes for their job, with a cause-and-effect explanation through their own lens (correct, partial, or mistaken).
- **Sensitive topics** (for example grief over losing a child) have a `sensitivity`. Willingness to answer:

  ```
  willingness = σ( a1*trust + a2*intimacy + a3*need_to_share + a4*tact(manner, diction)
				   + a5*culture.disclosure_norm - a6*sensitivity*(1 - intimacy)
				   - a7*audience - a8*trigger_arousal )
  ```

  Responses: answer fully, partially, deflect, stay silent, cry, get angry at the intrusion, or lie. A refusal is information the player can read.
- **Open threads:** beliefs about things still in progress (for example the player's child being ill) are scheduled as follow-up events so the NPC can ask again ("Is Budi well?"). `Ask` creates a `PendingQuestion`; the player answers from world truth or chooses to evade or lie. Not answering is an action.
- **Claims and lies** are recorded (`Claim` with `truth_hidden`). If the NPC later acquires a contradicting belief, the lie is detected and trust and reputation drop.
- **Claim credibility:**

  ```
  logit(b') = logit(prior) + w1*cred(speaker) + w2*evidence + w3*group_belief
			  + w4*benefit_to_NPC - w5*skepticism*implausibility
  ```

  Research is triggered by positive expected value (`EV = b * benefit - cost(experiment)`), not full belief. A partially accepted claim can become an `IdeaSeed` and a `ResearchProject` resolved by a domain validator (see Grand Design part 10.5). Reactions to claims use the same utility engine with the actions Laugh, Scold, Dismiss, AskEvidence, Believe, Investigate, Report, Exploit.

### 11.4 Presentation

- Text is a realization of a SocialAct (grammar + lexicon + idiolect + evidentiality from provenance) and **never changes state**.
- Portrait expression uses continuous `FaceParams` **[Decided]**:

  ```
  FaceParams { brow_height, brow_tilt, brow_furrow, eye_open, gaze_x, gaze_y,
			   mouth_curve, mouth_open, mouth_tension, cheek_flush, tear, head_tilt }
  ```

  Mapped from affect (base), action (modifier), and the culture's expression rules (suppression, with some emotion "leaking" through micro-expressions).

  **Already built (2026-12-13):** the portrait reads `gaze_x`, `gaze_y`, mouth width (`mouth_w`, part of `mouth_tension`) and nose wrinkle (`sneer`) alongside the existing brow, eyelid, mouth, tear, pallor, and flush parameters (`scenes/ui/portrait/face_renderer.gd`). There are 20 named expressions: `neutral` (neutral), `happy` (pleased), `joyful` (happy), `ragu` (doubtful), `proud` (proud), `crying` (crying), `trauma` (trauma), `angry` (angry), `tired` (tired), `in_pain` (in pain), `takut` (afraid), `surprised` (surprised), `suspicious` (suspicious), `sneering` (cynical), `disgusted` (disgusted), `shy` (ashamed), `grieving` (grieving), `anxious` (anxious), `furious` (furious), `pensive` (pensive). While continuous affect (5.1) did not yet exist, `VillagerNPC.mood_expression()` picked the expression name from existing states (wounds, fighting, fleeing, fondness, grudge, grief, strike). That name is only for display, in line with principle 1.2. Since a later version on the same day, villagers' faces are no longer taken from the label. Each named expression has a `vad` anchor (valence, arousal, dominance), and the face is blended from the two expressions nearest to the villager's affect state, weighted `exp(-d²/width²)`. The result is then filtered by their culture's display rules (part 10). Bodily pain is a separate channel overlaid on the face, not an emotion. Expressions requested by dialogue (reactions to a SocialAct) are also filtered by the same culture. The moment changes with the in-game day (a cycle of `moment_cycle` days), so the same mood does not always produce exactly the same face. Faces of this kind are given names prefixed with `~` (`FaceExpressionModel.shown_name`) and their values are rounded, so that nearby states share a single portrait in the cache. Since the same day, expressions are built per facial part (`scenes/ui/portrait/face_expression_model.gd`, data `data/portrait/expressions.json`). There are 19 controls on a -100..100 scale, five of them per left and right side (inner brow, outer brow, eyelid, cheek, mouth corner). Each expression is a range per control, and each person has their own position within that range (personal style 65%, the rest per expression). Marker controls are made narrow so the expression stays readable, while free controls are made wide. Facial parts are linked through muscle coupling: a big smile lifts the cheeks and narrows the eyes, a nose wrinkle lifts the upper lip and lowers the brows. Movement is computed in that face's own measurements (brow-to-eye distance, mouth width, face length, eye height), so it adapts to each race's proportions. Races differ in proportions, not species, so the bone structure is kept human. Head width and the face length:width ratio are limited to the human range, the facial thirds are kept (brow–nose base roughly equal to nose base–chin, mouth about one third of the nose–chin distance), and nose length is capped. The skull is not narrower than the face. Hair is placed from the anatomical hairline, one third above the brows, and hugs the skull (thick at the crown, narrowing toward the temples); the hair shadow on the forehead follows that line. Hair shape is taken from that face's own skull line and facial contour (not hanging loose, not leaving bare skin gaps), and the hairline is a soft M shape. The distance between the eyes is about one eye width and the outer corner of the eye always leaves a margin from the facial contour; eyes too large for their face are scaled down. The lower lip is a band as thick as the lip itself that follows the base of the mouth opening, so it does not stretch when the mouth opens. The eyelid shadow on the iris follows the iris shape, and eyelashes grow upward from the eyelid line (`face_renderer.gd` `HEAD_W_*`, `FACE_RATIO_*`, `NOSE_*`, `MOUTH_THIRD_*`, `HAIRLINE_*`; `hair_renderer.gd`).

---

## 12. Learning: traits shift with experience

| Repeated experience | Possible shift |
|---|---|
| Violence with no way out | perceived control drops (*learned helplessness*) |
| Violence that was returned or successfully resisted | hardening: empathy drops, aggression rises |
| Places, sounds, or people tied to bad events | sensitization: trigger threshold drops |
| Support and positive experiences | resilience rises, regulation improves |
| Actions that succeed | the `habit` for that action strengthens |

The limits and direction of the shift depend on the profile (traits, history, support). Two people with the same experience can develop differently.

---

## 13. Ledger, salience, and memory consolidation

### 13.1 Role of the ledger **[Proposed]**

The ledger is the collection of durable facts that serves as the **source of truth** for materialization, memory, reputation, and history. It is not a log of every event: it holds only what needs to persist, in a form that can be compacted.

### 13.2 Content categories

| Category | Contents | Mutability |
|---|---|---|
| Core identity | id, birth, parents, culture, birthplace, appearance seed | almost never changes |
| Slow state | traits, values, mental health parameters, skills, health conditions | slow |
| Relationships | relationship vectors + summary of meaningful history | changes per event |
| Property and rights | ownership, office, titles | changes per event |
| Goals and commitments | life/project goals, promises, debts, open threads | changes |
| Significant beliefs | beliefs with enough confidence and salience | changes |
| Memory | salient episodic (limited) + semantic summaries | decays and is compacted |
| Biography | meaningful life events | append-only |
| Committed observations | attributes the player has seen or experienced | append-only |

### 13.3 Entry shape

```
LedgerEntry {
  id, kind, subject,
  payload,
  t_start, t_end?,
  source_event,            // pointer to the shared Event (13.9)
  importance,              // salience score locked at creation
  retention: C0 | C1 | C2,
  visibility               // who may know (private, public, specific witnesses)
}
```

`kind` comes from the closed registry (part 15): entry types that are not registered cannot be created.

### 13.4 Salience score

Appraisal already computes most of the ingredients, so salience is almost free:

```
salience = clamp(
    w1 * emotional_intensity          // |valence| * arousal
  + w2 * goal_relevance
  + w3 * surprise                     // novelty / expectation mismatch
  + w4 * social_significance          // involves close people, norm violation, status
  + w5 * magnitude                    // irreversibility: death, wounds, major loss
  + w6 * self_relevance               // perpetrator/victim vs only a witness
  + w7 * player_involvement )         // the player saw, spoke, or interacted
```

`w7` is deliberately large: anything that concerns the player must be consistent between visits.

### 13.5 Retention classes

| Class | Contents | Treatment |
|---|---|---|
| **C0 Permanent** | birth, death, marriage, major wounds, serious crimes suffered or committed, major changes of role and property, promises to the player, trauma, committed observations | never deleted or compacted without a trace |
| **C1 Long-lived** | salient episodic memories | decays; when strength falls below a threshold, compacted into a semantic summary with the top examples kept |
| **C2 Temporary** | routines and trivial events | not stored; only statistical aggregates ("often stops by the morning market") |

### 13.6 Memory strength dynamics

```
strength(t) = s0 * exp(-λ_eff * Δt)
λ_eff       = λ0 * (1 - 0.7*emotional_intensity) / (1 + 0.5*rehearsals)
```

Emotional events last longer, and repetition (rumination, retelling) slows decay. This fits with grievances growing through rumination.

### 13.7 Consolidation (periodic batch)

At a coarse tempo (weekly or monthly in game time):

1. Group low-strength C1 memories by `(tipe, peserta, place)`.
2. Produce a semantic summary, for example "Budi is a hard worker (evidence 14, confidence 0.8)". This also forms the NPC's *impressions* of other people.
3. Keep the *k* most salient examples together with their provenance.
4. Delete the rest.

The cost is linear in the number of memories and capped by a per-NPC budget (`memory_budget` depends on age and traits). Consolidation must be idempotent.

### 13.8 Recall and distortion must be committed

Memories are distorted on recall (mood bias, self-serving bias). So that an NPC does not tell a different version every time they are asked, **the version told is committed**:

```
retell(npc, memory, epoch) = distort(memory, seed = (npc_id, memory_id, epoch))
→ simpan sebagai MemoryVersion
```

An NPC's story is consistent unless they actually change it (for example because of a new belief), and that change is recorded.

### 13.9 Shared events (deduplication)

Public events are stored **once** at world level:

```
Event { id, type, participants, place, time, severity, truth }
```

NPC memory stores only a pointer to `event_id` plus a small subjective layer `{valence, interpretasi, distorsi, sumber}`. Ten witnesses do not mean ten copies of the event, and differences in point of view are preserved.

### 13.10 Observation commit policy

Details generated at materialization are free until someone observes them meaningfully. Commits are made per **attribute**, not per pixel:

```
Observed { npc, attribute, value, t, observer }
```

| Trigger | What is committed |
|---|---|
| The player focuses on the NPC (camera, hover, duration) | visible appearance (hair, clothing, carried items) |
| Dialogue | gist of the conversation, diction profile, promises, beliefs changed |
| Physical interaction | its outcome (wounds, exchange of items) |

### 13.11 Size budget (rough estimate, not yet measured)

Assumptions per NPC: core and slow state ≈ 1 KB, relationships 30 × 48 B, significant beliefs 100 × 40 B, episodic memories 100 × 48 B, biography 60 × 48 B, goals and commitments ≈ 1 KB. The total is about 15 KB per NPC, or ≈150 MB for 10,000 NPCs. With tiered storage (active in RAM, cold on disk/SQLite) this is realistic, but the real figures must be measured with a 100-year benchmark.

### 13.12 Death and legacy

- The NPC's biography is archived into world history.
- Memories that were ever told live on as other people's beliefs; those never shared are lost with their owner.
- Property, obligations, and offices are inherited according to cultural rules (part 14.7).
- **Grievances** can be inherited by kin when cultural norms support it.
- Technical knowledge is lost when its holder dies without passing it on.

---

## 14. Romance, family, and inheritance

High-school romance and marriages between nobles use the **same system**; only the cultural script, roles, and stakes differ. The content limits for this part are in part 15 and `CONTENT_BOUNDARIES.md`.

### 14.1 Principles **[Proposed]**

1. **Romance is an additional dimension on existing relationships**, not a separate module. It uses the same appraisal, beliefs, diction, and cultural scripts.
2. **No stereotypes.** Romantic preferences, orientation, and capacity are individual parameters. Culture sets norms and stigma through `display_cost`, social risk, and legal consequences.
3. **The simulation respects rejection.** An approach that keeps being rejected lowers affection, raises fear and resentment, and triggers social consequences; it is not "won" through repetition.
4. **Family is a social and economic structure**, not just a relationship: it has resources, obligations, and collective memory.
5. **Family facts (birth, marriage, death, descent) are C0 ledger** and must not be lost at any LOD.
6. **Facts and consequences, not scenes.** Relationships between characters are shown as status, news, and reactions, with no depiction of intimate scenes.

### 14.2 Romantic attraction

```
RomanticProfile {
  romantic_drive: 0..1,            // baseline tendency to seek romantic bonds
  attraction_classes: set,         // classes of target that can attract them
  preferences: { physical_traits, values_similarity, status, humor, ... },  // weights
  attachment_style, desired_commitment, readiness (tahap hidup, kondisi)
}
```

A low `romantic_drive` covers the asexual/aromantic spectrum without a special case. Physical preference is only one of many weights.

```
Δinterest = lr * [ w1*similarity(values, interests) + w2*complementarity(traits)
                 + w3*proximity_exposure + w4*shared_positive_experience
                 + w5*arousal_misattribution + w6*status_fit(culture)
                 + w7*believed_reciprocity + w8*physical_pref_match ]
            * (1 - 0.5*resentment) * (0.5 + 0.5*trust)
            * eligibility(NPC, target)
```

- `arousal_misattribution`: a shared tense experience (danger, a festival) raises momentary attraction.
- `believed_reciprocity` can be wrong, which makes it a natural source of misunderstanding and comedy.

**Eligibility filter (`eligibility`)**, zero if any layer is violated:

| Layer | Example | Changeable? |
|---|---|---|
| Engine invariants | adult age limit, content validator (part 15) | No |
| Cultural law/custom | kinship taboos, class or caste, marital status, interfaith bans | Yes, per culture |
| Personal | not attracted, moral values, already committed | Yes, per individual |

### 14.3 Courtship as a process

Stages are **computed from the relationship vector** (with hysteresis), not a forced state machine:

```
Awareness → Interest → Courtship → Mutual recognition → Commitment → Union → Maintenance/Strain → Dissolution
```

**Per-culture courtship script:**

```
CourtshipScript {
  allowed_channels, expected_directness, metaphor_domain_pref,
  intermediary: None | Matchmaker | Family,
  chaperone, gift_norms, timeline_norms,
  family_approval_required, exchange: None | BrideService | BridePrice | Dowry
}
```

This script is what becomes `script_fit` in the evaluation of a confession, and what the lexicon refers to (taboos, register, metaphor).

**Confession evaluation** uses the same utility engine (responses: Accept, Defer to family, gentle Reject, harsh Reject, Misunderstand, Evade):

```
U_accept = a1*interest + a2*script_fit + a3*family_approval + a4*readiness
         + a5*believed_sincerity - a6*opportunity_cost - a7*social_risk
         - a8*taboo_offense
P(accept) = σ((U_accept - θ) / τ)       // remaining mass is split among the other responses
```

Illustrative example (`a = [1,2; 0,5; 0,6; 0,4; 0,5; 0,5; 0,7; 1,0]`, `θ = 1,0`, `τ = 0,3`; an NPC with `interest=0,55`, `family_approval=0,4`, `readiness=0,6`, `sincerity=0,8`, `opportunity_cost=0,2`, `social_risk=0,5`):

| Player's approach | script_fit | taboo_offense | U | P(accept) |
|---|---|---|---|---|
| Direct, using a taboo word | 0.2 | 0.7 | 0.49 | ≈ 16% |
| Indirect, nature metaphor matching the script | 0.85 | 0 | 1.52 | ≈ 85% |

The same words in different packaging produce different odds, so diction becomes a trigger of affection through structure, not through a script.

**Rejection and boundaries.** The way of rejecting is chosen from the same repertoire (gentle when empathy and care for the relationship are high, harsh when there is anger). The rejected party chooses a response from affect and traits (withdrawing, grief, anger, redirecting). Continued pursuit is flagged as a boundary violation: the target's `fear` and `resentment` rise, witnesses form negative beliefs about the pursuer, and family or authorities may react. This applies equally to the player and NPCs.

### 14.4 Union: couples, marriage, and alliances

```
Union {
  id, parties[], form: Monogamy | Polygyny | Polyandry | Polyamory | Betrothal | ...,
  terms: { residence: Patri|Matri|Neo|Ambi, property_regime, exchange,
           obligations, inheritance_rights, child_affiliation, dissolution_rules },
  status, created_at, witnesses, institution_recognition
}
```

- Forms and terms are cultural data. A union is recognised by institutions (custom, religion, state), so divorce, polygamy, or cross-cultural marriage have different legal consequences.
- **Arranged marriages and alliance marriages:** a noble marriage is a union between households with political terms (dowry, territory, alliance, succession rights). When individual preference conflicts with the family's decision, a **value conflict** occurs: utility weighs loyalty, honour, and personal desire. The outcome may be eloping, complying while holding a grudge, negotiating, or resigning oneself and growing a bond through familiarity. There is no guarantee that "an arranged match always becomes love".
- **Dynamics:** relationships within a marriage are updated by the same 9.x rules. Strain comes from differing values, unmet needs, infertility, poverty, infidelity, or interference from the extended family. Infidelity is an action with relationship consequences (betrayal, 9.6), not a script.
- **Dissolution:** divorce, separation, annulment, or death are governed by cultural rules (who may file, social cost, division of property, custody). Changes to property and custody are recorded in the ledger.

### 14.5 Family

**Kinship graph:**

```
Kin { a, b, type: Parent|Child|Sibling|Half|Step|Adoptive|Foster|Spouse|InLaw|... , legitimacy }
```

- Lineage is **acyclic** and verified by an invariant (no grandfather who is also his own grandchild).
- Kinship relations carry normative expectations used by appraisal (a child who does not respect their parents is judged deviant).
- Adoption, fosterage, and orphanhood are structural types, not special cases.

**The household as a unit:**

```
Household {
  members[], head?, roles, resources, dwelling, labor_allocation,
  decision_rule: Head | Consensus | Council | ByRole,
  reputation_collective
}
```

- Has **shared resources** and decides allocation (who works, who goes to school, who marries) according to cultural rules.
- Is the unit of materialization: members are generated together.
- An NPC's social support is computed from household and kin, so the collapse of a family immediately shifts mental health.

**Family honour and hereditary feuds:** reputation and honour are also held by families. Grievances can be inherited when cultural norms support it, with the same mechanism as individual grudges but with heirs and groups as the parties.

### 14.6 Reproduction, trait inheritance, and upbringing

**Reproduction:**

```
fertility(NPC, t) = f(age, health, nutrition, stress, culture.contraception/abstinence)
```

- Pregnancy, birth, and infant/maternal death are *hazard rate* processes that depend on era, nutrition, and health services.
- The decision to have children is influenced by values, cultural norms, economic conditions, and the partners' agreement. No global birth rate is forced.

**Trait inheritance (light genetics):**

```
trait_child = h * mix(trait_ayah, trait_ibu) + (1 - h) * environment + noise(seed)
```

- `h` is moderate (illustration 0.3–0.5) for temperament; environment determines the rest.
- Mixing and noise use an RNG keyed on `(anak_id, sifat)` so they are deterministic.
- Appearance follows the procedural portrait system, with feature inheritance as a parameter.

**Upbringing and child development:**

- **Parenting style** emerges from the parents' traits and culture (warmth, control, consistency), not picked from a list.
- **Attachment** forms in the early years from the caregiver's responsiveness and becomes the child's `attachment_style`.
- **Early experiences** (loss, poverty, affection) enter the ledger as background and shift temperament and regulation according to the learning rules.
- **Enculturation:** children learn language, vocabulary, norms, and skills from their caregivers and surroundings. A child's idiolect is initialised from the caregiver's idiolect, so a family's dialect and characteristic words are passed down automatically.
- **Adolescents:** identity, peer influence, conformity to or rebellion against parental values.
- **Elders:** care needs and kin obligations; cultural norms decide who provides the care.

### 14.7 Inheritance and succession

```
InheritanceRule { culture, estate_division: Primogeniture | Ultimogeniture | Partible | Matrilineal | Patrilineal | Will | Council,
				  eligible_heirs, spouse_rights, illegitimacy_rules, title_succession }
```

- Property and offices pass on at death according to cultural rules, with **conservation of value**: total assets before and after inheritance are the same (except for recorded taxes, fees, and losses).
- A will is a commitment in the ledger and can be contested.
- **Inheritance disputes** become a natural source of conflict: heirs who feel wronged acquire a grievance that can lead to lawsuits, family splits, or dynastic conflict. At the political level, succession without a clear heir triggers a crisis.

### 14.8 High-school romantic comedy as a special case

This experience emerges without a separate mode:

- **The school environment** provides familiarity (classes, clubs), shared experiences (festivals, group work), and an audience (peers, rumours).
- **Misunderstandings** arise from mistaken beliefs (wrong `believed_reciprocity`, misread intentions, distorted rumours), not from a script.
- **Cultural scripts** determine the form of a confession (direct, through an intermediary, a letter, a particular place) and how the surroundings react.
- **Social status** (popularity, clubs, achievements) becomes `status_fit`, and reputation moves through gossip.
- **Parents and family** exert influence through approval, curfew rules, and career expectations.
- Everything is limited by the invariants in part 15: teen romance consists only of attraction, confession, and simple dates between peers, with no intimacy (15.3, decision of 2026-12-13).

---

## 15. Content limits and filtering

Summary of `CONTENT_BOUNDARIES.md`. The list of items that are not built remains only in `forbidden.md`. This part governs **how the engine handles their absence** so that there are no holes, crashes, or odd behaviour.

### 15.1 Principles **[Proposed]**

1. **All actions and event types come from a closed data registry.** What is not registered does not exist in the world, so no code needs to handle it.
2. **No hooks or placeholders** for things that are not built. Mechanisms are generic, unnamed, and do not prepare structures for forbidden categories.
3. **Filtering happens before state changes.** What is blocked never becomes an event, memory, relationship, or consequence.
4. **Presentation does not affect the simulation.** Blurring or hiding the display only happens on the client; determinism, saves, and replays stay intact.

### 15.2 Guard layers

| Layer | Mechanism |
|---|---|
| Closed registry | actions, event types, background categories, and ledger entry types come only from the registry; subsystems read the registry, there is no `match` on a fixed list |
| Command validator | one path for all actors (player, NPC, institution); unregistered actions are rejected with no effect; `target_constraints` are enforced for all actors |
| Free-text parser | text that does not match, or that matches something unregistered, becomes `NoAct`; a uniform neutral message, without repeating the content; no effect on state, memory, or NPC reactions |
| AI path | ML/LLM output is a proposal that goes through the same registry and validator; text-polishing output is filtered and falls back to grammar-generated text if it fails |
| Content packs and mods | validated against the schema and registry at load time and in CI; a pack that violates them is rejected entirely |

### 15.3 Engine invariants

- **The adult age limit** is an engine constant (`ADULT_AGE`, default 18), not a cultural parameter.
- Actions of a harmful type reject targets below that limit through `target_constraints`, for all actors.
- **Teen romance [Decided 2026-12-13]:** below `ADULT_AGE`, there is only attraction, confession, and simple dates, and **only between peers** (both below `ADULT_AGE`, an age gap of at most `TEEN_PEER_MAX_GAP`, default 2 years). No intimate touching and no scenes. Never between an adult and a child. All other romantic actions are only for two adult parties. Enforced by the validator for all actors; replaces the old wording that rejected all romantic actions below that limit, which contradicted 14.8.
- **No explicit sexual content.** Relationships between characters are modelled as facts and consequences (14.1).
- Historical cultures that practised betrothal from childhood are modelled only as an **abstract alliance contract between families**; there is no romance or intimacy until both parties are adults.
- Child death may exist as a natural process (illness, starvation, accident). **[Decided]** Violence against children is not built and is recorded in `forbidden.md`: the death hazard from violence (including war) applies only to adults, children are affected indirectly, and NPC backgrounds do not include child-abuse events (childhood adversity is only an abstract parameter).
- **Freedom principle [Decided]:** everything within the scope of realism is included for the sake of freedom of play; only things very far outside that domain go into `forbidden.md`.

### 15.4 Tiered presentation for permitted dark content

```
Event.presentation = Full | Muted | Narrative | Hidden      // chosen by the client, not the sim
```

Settings per category (violence, grief, death) are in the player's settings. Because they exist only in the presentation layer, changing them does not affect simulation results or replays.

### 15.5 Testing

- **Command fuzzing** with random actors and targets: no forbidden path is reached.
- **Property test:** for all actors and targets, a harmful-type action against a target below adult age is always `Rejected`.
- **Long simulation test:** after 100 world years, there are no events or ledger entries of a type outside the registry.
- **Content pack regression test:** a sample pack containing actions outside the registry must be rejected.

---

## 16. Behaviour at each LOD level

| Level | NPC behaviour |
|---|---|
| F0 | full pipeline: perception, appraisal, utility, dialogue, expression; hourly need dynamics; goal arbitration at decision points; relationships updated per SocialAct and event |
| F1 | activity from routines and role schedules; needs computed coarsely per slot; relationships updated from scheduled contact (co-workers, neighbours, school); appraisal only for interactions that occur |
| F2 | life-event processes and a **deprivation index** per period; relationship drift and meaningful relationship events from hazard rates; pair formation and family events from hazard rates; changes to grievances and mental health parameters per period; continuation events; no per-event appraisal |
| F3 | latent individuals derived from the seed when needed, then promoted and recorded in the ledger; only cohort aggregates (demographics, social networks per region) |

**Deprivation index (F2).** Per period, compute the share of time needs went unmet from real conditions: household food access (from the economy), shelter, regional safety, and social ties (from the relationship graph). The result updates stress, health, mood baseline, and produces high-level goals (look for work, move, ask for help, or harmful behaviour per 7.5). A food disaster in F2 still produces NPCs who are traumatised, ill, or migrating without hourly simulation.

**Relationship and family drift (F2).** For pairs who share a home, workplace, or neighbourhood, compute the expected change from the distribution of typical events, then sample **meaningful relationship events** (befriending, quarrelling, proposing, divorcing, becoming enemies) and family events (marriage, birth, death of a spouse) from hazard rates. Expected values in F2 must be statistically consistent with F0 outcomes.

- Facts (meaningful relationships, grievances, important beliefs, open threads, promises to the player, family events) always go into the ledger. Momentary details are regenerated from deterministic functions at materialization, and **committed** as soon as someone observes them meaningfully.
- Long-term goals and commitments are stored in the ledger; action-level goals are discarded when resolution drops and regenerated from needs and schedules when it rises.
- Materialization generates families and households together, not per individual.
- Promises and commitments with the player become hard events that guarantee the NPC is raised in resolution on time.

Contract per subsystem (needs, goals, relationships, memory, beliefs, affect, family):

```rust
trait LodParticipant {
    fn summarize(live: &LiveState)                      -> FactsDelta;
    fn expand(facts: &Facts, rng: &mut Rng, t: Time)    -> LiveState;
    fn advance_coarse(facts: &Facts, dt: Duration, rng) -> Vec<Event>;
}
```

---

## 17. End-to-end example: the player hits NPC B (trauma history, no support)

1. **Seconds 0 to 0.5.** Perception: a blow by the player in public. Appraisal: `threat_eff` spikes due to sensitization (≈0.84), intent is judged high, fight potential low (0.2), flee moderate (0.5), support low (0.1).
2. **Seconds 0.5 to 2.** The `protect` drive dominates and `express` is high. Sampling outcome (illustration): freeze ~31%, flee ~26%, cry ~23%, appease the attacker ~11%, fight back ~2%. Say freeze is chosen; then arousal drops due to fatigue and B cries.
3. **Minutes to hours.** A high-salience episodic memory forms with the source "I experienced it directly", along with the belief "the player is dangerous" (high confidence). Rumination keeps the grievance and fear active.
4. **Days to weeks.** The relationship shifts: trust drops, fear rises. B avoids the area of the incident and the player's face (sensitization increases). B may tell someone they trust, so the belief spreads as a rumour and affects the player's reputation.
5. **Months.** Slow parameters shift: support and time can restore regulation; isolation worsens it. If B depends economically on the player and is isolated, the conditions for traumatic bonding start to be met. If not, B reports it, moves away, or holds the grudge for the right moment.

NPC A, hit the same way, has a different distribution: hits back only about a third of the time, and their long-term trajectory (revenge, or reconciliation through an apology) is not the same.

---

## 18. Explainability and testing

**General**

- **Decision trace:** every decision stores the top 3 utility contributors (for example "protect +0.40, honour cost −0.30"). Relationship changes store a similar trace ("trust −0.22: betrayal, intent 0.9").
- **Determinism:** RNG keyed on `(seed, subsistem, npc_id, event_id)`; state hash per tick in CI.
- **Sensitivity test:** a ±10% perturbation of inputs and coefficients does not make distributions jump.

**Reactions and dialogue**

- **Population test:** one event applied to 1,000 NPCs with varied profiles; reactions are varied, plausibly correlated (more history of exposure to violence or adversity → more freezing/fleeing; higher honour → more fighting back), and not dominated by one kind.
- **Text and claim variation:** measure n-gram repetition; the same claim made to 1,000 NPCs produces a mix of laughter, rejection, doubt, and a few investigators.

**Needs and goals**

- **Arbitration plausibility:** across 1,000 NPCs in the same conditions, the distribution of choices is plausible and not dominated by one goal.
- **Plan merging:** a conflict between two goals produces a merged plan when one is available.
- **F2 deprivation:** a food disaster in F2 produces distributions of stress, illness, and migration consistent with the F0 simulation.

**Relationships**

- **Bounds and monotonicity:** all dimensions stay within range; harm never raises trust, kindness never lowers it.
- **Asymmetry:** trust falls faster than it rises; an apology does not fully restore it.
- **Anti-exploitation:** repeated gifts or compliments do not produce unbounded affection.
- **Traumatic bonding ablation:** without the 9.9 coupling the pattern does not appear; with the coupling, it appears only with high `dependence` and `isolation` and low `escape_pot`.
- **Network statistics:** degree distribution, clustering, reciprocity, and number of enemies per NPC are realistic after 20 years.
- **Label stability:** relationship labels do not oscillate (hysteresis works).

**Ledger and memory**

- **No loss of facts:** all C0 entries survive consolidation, LOD going up and down, and long simulation.
- **Consolidation idempotence:** running it twice does not change the result.
- **Bounded size:** per-NPC ledger size stays under budget at 100 years (p50/p95/p99 percentiles).
- **Materialization round-trip:** `facts → expand → summarize` preserves facts.
- **Consistency of observations and stories:** committed details are not contradicted; `retell` with the same epoch produces the same version; stored threads reappear after materialization.
- **LOD equivalence:** the same population at F0 and F2 produces life distributions (age at death, age at marriage, number of children, job mobility, relationship events) that are equivalent within tolerance.

**Romance and family**

- **Demographics:** birth rates, age at marriage, sex ratio, spacing between children, and number of siblings are realistic for the era and culture; the population does not explode or go extinct without cause.
- **Kinship consistency:** no lineage cycles or kinship-taboo violations; genealogy stays consistent after LOD.
- **Conservation:** assets are not created or lost during inheritance or divorce.
- **Arranged marriages:** the share of arranged couples who develop affection follows a plausible distribution (not 0% or 100%).
- **Rejection:** repeated pursuit lowers the target's affection and triggers social consequences.
- **Trait inheritance:** the distribution of children's traits matches the configured heritability.
- **Confession responses:** across 1,000 NPCs with varied profiles, produce a plausible mix of accept, defer, and reject.

**Content limits** (see 15.5): command fuzzing, age property tests, long simulation with no types outside the registry, content pack regression.

---

## 19. Risks and open items

| Item | Status | Notes |
|---|---|---|
| Coefficient calibration (affect, relationships, needs, salience, romance) | **[Open]** | Needs a harness that runs thousands of events and displays their distributions |
| Number of needs and urgency curves | **[Open]** | Too many makes NPCs look busy working through a checklist, too few makes them flat |
| Planner complexity | Risk | GOAP without a budget can become a bottleneck; caching HTN methods and routines is key |
| Salience weights | **[Open]** | Too low makes materialization generic; too high bloats the ledger; needs tunable parameters and size metrics |
| Memory distortion | Risk | Must be subtle so it feels human without making NPCs seem to lie at random |
| Value conflicts making NPCs stall | Risk | Inertia, the replan limit, and importance reduction need testing |
| Sensitization association structure | **[Open]** | Triggers (places, sounds, people) → trauma; designed together with the memory system |
| Excessive coupling | Risk | Controlled through coupling limits and population tests |
| Readability for the player | Risk | Reactions and relationship changes must have signals (gesture, expression, tone); provide a trace debug panel |
| Complexity of cultural schemas (marriage, inheritance, courtship scripts) | Risk | Start with two contrasting cultures so the schemas are tested before multiplying them |
| Long-term population stability | Risk | The balance of births and deaths needs calibration and ecological and economic feedback |
| Relationship explosion (extended families, polygamy) | Risk | Active network limits and pruning of weak relationships |
| Institutions as parties in relationships | **[Open]** | NPC toward government or religion not yet defined; proposal: the same schema with adjustments |
| Player's global reputation | **[Open]** | Cheap aggregation (per-region statistics) to avoid scanning all NPCs |
| Violence hazard for adults only | **[Decided]** | Set by the project owner and recorded in `forbidden.md` (15.3) |
| Leakage through mod packs or AI output | Risk | Closed registry, validator, and CI checks (part 15) |
| Sensitive content (violence, grief, trauma, family) | Risk | Content settings, theme markers, `content_manifest.json`; mental health modelled as dynamics, not stereotypes |
| Cost of chained promotion (LOD) | Risk | Teleporting the player into a dense city triggers many promotions at once |

---

## Appendix A. Glossary

| Term | Meaning |
|---|---|
| Appraisal | An NPC's evaluation of an event along psychological dimensions |
| Affect | Continuous emotional state (valence, arousal, dominance) |
| Belief | An NPC's belief in a proposition, with a source and a confidence level |
| Grievance | A complaint against a specific target that can grow into a grudge |
| Sensitization | Increased reactivity to triggers associated with bad experiences |
| Idiolect | One NPC's personal language style |
| Ledger | The collection of facts that must not be lost when LOD drops |
| Open thread | A topic whose status is still in progress and worth asking about again |
| SocialAct | The single structure for social actions by the player and NPCs |
| Need / Affordance | A need with an urgency curve / a way the world provides to satisfy it |
| Goal / Commitment | An NPC's layered goal / promises and obligations between parties |
| Impression | An NPC's belief about another person's traits (warm, capable, honest, dangerous) |
| Salience | An event's meaningfulness score, which determines its ledger retention class |
| C0 / C1 / C2 | Retention classes: permanent / long-lived and compactable / temporary |
| Union / Household / Kin | Couple or alliance bond / shared household / kinship graph |
| Closed registry | The single data list for actions, events, and entries; what is not registered does not exist in the world |
| NoAct | Parser result for text that does not produce a registered action; no effect on the world |
