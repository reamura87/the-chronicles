# The social ladder: from commoner to emperor

Status: design, 2026-12-09, decided with the project owner. Built so far: pieces 1 (family), 2 and 3; see §9.
Workflow is `minimal`: this is a design note beside `design/game-brief.md`.
Related: [dynasty-traits-eras.md](dynasty-traits-eras.md) (succession, traits, eras),
[docs/modding/world-file.md](../docs/modding/world-file.md) (the world data),
[forbidden.md](../forbidden.md).

The player no longer starts as a village chief. They start as an ordinary person and can
climb or fall: slave, follower, craftsman, merchant, beggar, teacher, priest, chief,
king, emperor. Every rung is reachable, and none is required.

## 1. Start

- The player is born an **ordinary villager** in a village of the generated world.
- They have **parents and siblings**: characters with ids in the world file. Looks are
  inherited (dynasty-traits-eras.md §2), so the family's skin and hair match the player's.
- The family lives in the village. The player's house is the family's house, and the
  player owns no land.
- Other starting backgrounds (born a slave, a chief's child, a wanderer) come later, as
  options on the new-character screen.

## 2. Jobs

The player can take any job a place offers, or none. A job brings:
- **income** (food, goods, payment);
- **a place in society**, which shapes how people treat them;
- **traits over time**, so a craftsman grows skilled and a priest grows learned;
- **popularity** with the people the job serves.

| Kind | Jobs |
|---|---|
| Work | gatherer, hunter, woodcutter, miner, farmer, fisher |
| Craft and trade | craftsman, smith, builder, merchant, trader between villages |
| Learning and faith | teacher (needs a place of learning, dynasty-traits-eras.md §3), priest or shaman |
| Arms | warrior, guard, soldier, mercenary |
| Bound | follower of a leader, servant, slave |
| Rule | chief, king, emperor, and their officials (later) |
| On the margins | beggar, wanderer, outlaw |

The player can quit a job. They can also lose it: dismissed, driven out, enslaved, or
promoted.

## 3. Crafting and building

- **Crafting** (tools, weapons, armour) the player can do alone, as now.
- **Building** is hard alone. The player can raise simple things, such as a fire, a lean-to
  or a tent, slowly. **Complex buildings need followers.**
- A building is a **site**. Haul its materials to the site, then work it by clicking to
  raise its progress. Every follower who works the site adds to the progress, so more
  followers build faster.
- A site with missing materials stops. An unattended site waits. An abandoned site decays.
- How much work each building needs is ruleset data (`rules.json`), not code.

## 4. Followers

- NPCs do **not** appear from buildings. A follower comes from an event:
  - **recruiting** someone from another village (affection, payment, a shared cause);
  - **rescuing** someone lost, hurt or in trouble (a hunter lost in the forest, a family
    after a flood);
  - **buying** a slave (§8);
  - **birth**: NPCs marry NPCs, and their children grow up as followers of the
    household's leader, automatically;
  - **conquest** (§6): people of a taken village who stay.
- A follower can leave: when affection falls, when they are treated badly, when a better
  leader calls, or when the leader dies and they do not accept the heir.

## 5. Status path

Each rung keeps the jobs of the ones below, and adds more.

| Status | How you get there | What it gives |
|---|---|---|
| **Villager** (*warga*) | Start | Family, a home, any job the village offers |
| **Nomad** (*nomaden*) | Leave your birth village with followers | Freedom; no land; the group travels, forages, trades and raids |
| **Village chief** (*kepala desa*) | Claim land (an unclaimed place) as a nomad; or take over a village (§6, §7) | A village to build, workers to command, relations with neighbours |
| **King** (*raja*) | Rule several villages (conquered, sworn or inherited). **The number needed grows with the era**, as ruleset data per era | A kingdom: vassal villages, tribute, armies |
| **Emperor** (*kaisar*) | Conquer or subordinate kingdoms | An empire: kings beneath you |

Other ways up and down:
- **Serving:** become a follower of a village or kingdom, rise in its service (warrior,
  official, the ruler's trusted one), stay loyal, or take it over from within (§7).
- **Quieter lives:** merchant, craftsman, teacher, priest, beggar. They are complete lives,
  not failures, and each builds popularity in its own circle.
- **Falling:** a ruler can be overthrown, a free person enslaved, a chief left with no
  followers.

## 6. War and conquest

- A leader with followers can **form a force**: armed followers who can fight, from a
  raiding party to an army.
- **Raids** take goods or captives. A **war** aims to take a village.
- **Taking a village:** defeat its fighters. Its chief yields, flees or dies. The village
  becomes yours, as a vassal under its own chief or under your direct rule.
- Its people may stay (they become yours, with low affection at first), flee, or be
  captured.
- **Children are never targets.** In raids and wars, children are not attacked,
  captured or harmed (forbidden.md #3). A taken village's children stay with their
  families.
- The world answers in kind (brief, *Freedom & consequence*): kin seek revenge, neighbours
  fear or ally against an aggressor, and the conquered remember.

## 7. Politics

**Early: affection.** Every NPC has an affection value for the player, and for other
NPCs (villager bonds already exist). It moves with gifts, help, insults, sins witnessed,
shared faith and culture, and living together. Followers, recruits, marriages and loyalty
all read it.

**Later: popularity.** With thousands of NPCs, per-person affection is too fine-grained.
Popularity is then kept **per group**: a village, a social class (slaves, commoners,
craftsmen, warriors, priests, nobles), a faith, a culture. It comes from the player's
deeds, job and reputation. Individual affection stays for the people near the player.

**The political form follows the era and the government:**

| Government (rises with era and techs) | Who decides | What matters |
|---|---|---|
| Band (elders) | The eldest, by custom | Affection of the band |
| Council | Elders together | Affection of the elders |
| Chiefdom | A chief for life, then their heir | Legitimacy, the warriors' and elders' affection |
| Kingdom | A king, vassal chiefs, officials | Vassals' loyalty, popularity by class |
| Empire | An emperor, kings beneath | Kings' loyalty, popularity by region and class |
| Later forms (late game) | Assemblies, parties, a state | Popularity across the whole realm |

**Taking power from within:** a follower or official with enough popularity, loyalty from
the right people, or a crisis to use can take over the ruler's village or kingdom. The
ways in are succession, election by elders, a coup, or a rebellion.

**Revolution and other events:** a kingdom in crisis (famine, a hated ruler, a lost war,
an era of change) can have a revolution. In a revolution, **popularity counts more than
rank**: a beggar, slave, teacher or priest with enough popularity among the rising groups
can end up the ruler.

## 8. Slavery

Fictional and historical: this world's societies may keep slaves, as many ancient
societies did. The world answers it like any other choice.

**How a person becomes a slave:**
- **captured** as an adult in a raid or war;
- **debt or punishment**: unpaid debts or fines, such as a thief who cannot repay;
- **sold** by an owner;
- **born to slaves**: a child of enslaved parents is born with slave status.

**Leaving slavery:**
- **freed** by the owner;
- **buying freedom** with saved goods;
- **escaping** (pursuit, a price on their head, and a new life elsewhere);
- **through a revolution** or a conquest that frees them.

**Owning slaves:**
- Slaves work like followers.
- Their affection starts low and moves with how they are treated.
- Mistreatment is a sin, and the world answers it: escapes, revolts, and the anger of
  their kin and faith.

**Guardrails** (forbidden.md #3):
- A child with slave status is **not put to forced work, not punished and not sold apart
  from their parents** until they are grown.
- Slave status is never sexual in any way (forbidden.md #1 and #2). The game has no such
  content.

The player can be enslaved too, and can climb out.

## 9. Order of work

These come after world-file steps 2 (cultures and religions) and 3 (population with ids),
because the family, followers and villages are characters and villages in the world file.

| # | Piece | Needs |
|---|---|---|
| 1 | Start as a villager with parents and siblings; the chief's role becomes an NPC's. *Family done 2026-12-09; the player still leads the village until jobs (2) and followers (4) give a villager something to do, then the role passes to an NPC* | world-file 3 |
| 2 | Jobs: take, quit, lose; income; job-shaped traits. *Done 2026-12-13 (jobs.json, JobBoard)* | 1 |
| 3 | Affection for the player (from existing bonds). *Done 2026-12-13: starts from family, home-village bonds and village relation; blows, killings and healing move it; kin and friends of the dead hold a grudge and take revenge; a hated player is refused talk (PlayerAffection, rules.json "affection")* | 1 |
| 4 | Followers from events: recruit, rescue, buy, birth; NPC marriage and children | 3, world-file 5 (history) |
| 5 | Building sites: materials and click progress, sped up by followers | 4 |
| 6 | Nomad status; claiming land: village chief | 4, 5 |
| 7 | Forces, raids, war and taking villages | 6 |
| 8 | Kings and emperors: thresholds per era (ruleset data) | 7 |
| 9 | Popularity by group; government forms by era | 8, world-file 6 (simulation) |
| 10 | Taking power from within; revolutions | 9 |
| 11 | Slavery: capture, debt, sale, birth, freedom | 4, 7 |
| 12 | Other starting backgrounds | 1 |

## Open questions

- Village counts needed for king per era, and kingdoms for emperor (balance; ruleset data).
- How many follower-clicks a complex building takes (balance; ruleset data).
- When popularity takes over from affection: a fixed number of people, or the government
  form? The current answer is the government form; to confirm at step 9.
- What happens to the existing save worlds, where the player is a chief: they are loaded
  with the player as that village's chief (a supported rung), so they keep working.
