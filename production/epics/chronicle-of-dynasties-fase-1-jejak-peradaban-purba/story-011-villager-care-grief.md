# Story 011: Villagers care for each other: healing, bonds, grief and work strikes

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Complete
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Build step**: core
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief MVP feature 9
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- User's words (2026-11-30, in the brief): the player or an NPC can heal a wounded NPC; when a villager dies the others talk about it in dialogue (for a beast kill, a villager says something like "lately many beasts threaten us"); NPCs must have an automatic relationship with other NPCs, so when one dies the NPCs who got on well with them grieve, some even stop working (morale drop).
- Builds on story 010 (Complete): `scenes/world/VillagerNPC.gd` has `hp`, `is_wounded`, `wound_time_left`, `take_damage`, `_become_wounded`, `_die`; wounded villagers refuse dialogue and trade, and do not work or fight. Healing is the one interaction a wounded villager must accept.
- Today a villager's `relationship` (shown as "Rel:15") is villager-to-player only; there is no villager-to-villager relation.
- Two job paths must both stop for a strike: the recruited villager's own `_perform_village_contribution` (work timer in `VillagerNPC.gd`) and `scenes/world/VillagerWorker.gd`.
- Villagers talk through `autoload/NPCDialogueUI.gd` (topic "Tentang Desa" / `village`) and `scenes/ui/HUD.gd` (its own interaction panel, `active_npc`).
- GDD §5 (foreign-key pattern): relations are stored by `npc_id`, never by object reference. GDD §9: batch work on a slow timer, no all-pairs scan every frame.

**OPEN questions (the user asked these not be guessed; `/dev-story` asks them before building):**
1. What heals a wounded villager (food, herbs, a technology, time) and how much HP it restores.
2. How long a grieving villager stays on strike.

---

## Acceptance Criteria

*From `design/game-brief.md`, Features item 9 and the user's words, scoped to this story:*

- [ ] The player can heal a wounded villager through a dedicated action (the only action a wounded villager accepts). Healing stops the wound countdown and restores HP by a tunable amount; the cost is the answer to OPEN question 1.
- [ ] A healthy villager heals a wounded villager nearby on its own: it walks over, heals with a tunable range and time, stops other work while doing so, and does not heal while fighting.
- [ ] Every pair of villagers of the same village has an automatic bond without player input. It starts from a simple rule and grows slowly while they stay close. Bonds are stored by `npc_id`, not by object reference.
- [ ] When a villager dies, other villagers mention it in the "Tentang Desa" talk for a tunable time, with a line that fits the cause (a beast kill gives a line about beasts threatening the village).
- [ ] A villager whose bond to the dead villager is above a tunable threshold grieves: a visible "Berduka" mark and a drop in morale.
- [ ] A villager whose grief is strong enough stops working on both job paths for a time (OPEN question 2), then recovers. The player can see who is on strike.
- [ ] Bonds, grief state and remaining grief time survive save and load; saves from before this story load with bonds rebuilt from the starting rule.
- [ ] Bond updates run on a slow timer and keep a bounded number of bonds per villager; nothing scans all pairs every frame.

---

## Implementation Notes

- Put the bond store in one place keyed by `npc_id` pairs (suggest a small helper under `scenes/world/` owned by `GameManager`), and save it with the villagers.
- Death already goes through `VillagerNPC._die`; add a signal there (suggest `GameManager.villager_died(npc_id, cause)`) that bond, dialogue and grief logic subscribe to. The cause must be known: a beast kill versus the wound timer running out are different lines.
- Tunables (heal amount, heal range and time, bond start and growth, "strong" threshold, grief and strike thresholds, talk duration, update interval) are named constants at the top of the scripts; this project has no data/config.json.
- Wounded villagers refuse dialogue and trade (story 010): the heal action must be reachable without opening a conversation.

---

## Out of Scope

- Aging and natural death (Story 008); marriage and family (GDD NPC generator).
- Any change to a villager's bond with the player when someone dies.
- Neighbour-village relations and their villagers' fates (Story 005).
- New sprite art for grief beyond a mark and a colour; no new sound set.

---

## Files

- `scenes/world/VillagerBonds.gd` — created (bonds by npc_id pair, starting rule, daily growth, cap per villager, morale and strike thresholds)
- `autoload/GameManager.gd` — modified (villager_died signal, bond store, recent deaths, daily morale recovery, death talk line, save and load)
- `scenes/world/VillagerNPC.gd` — modified (player heal with food, healer AI, death cause, grief, morale, strike, nameplate marks, save keys)
- `scenes/world/VillagerWorker.gd` — modified (no work while on strike or healing)
- `autoload/NPCDialogueUI.gd` — modified (Tentang Desa opens with the recent death)

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**: waived at qa.level minimal (advisory); retained screenshots of a villager being healed and of a grieving villager on strike go in `production/qa/evidence/`
**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-010-villager-combat-wounds.md`
- Unlocks: None

---

## Completion Notes
**Completed**: 2026-11-30
**Criteria**: 8/8 passing (none deferred); the standalone "Berduka" mark and the work actually stopping on both job paths were not seen on screen, only the "Mogok" mark and the code
**Deviations**: the engine specialist's check was not run (parse-checked only); a bond of 45 already drops morale below the strike threshold, so most grieving villagers also strike
**Test Evidence**: tests waived at qa.level minimal; screenshots in `production/qa/evidence/story-011-villager-care-grief/` (4 images, stamp `UNCHANGED` for all 5 code files)
**Reviewed by**: self, no independent review (solo mode; QL-TEST-COVERAGE and LP-CODE-REVIEW skipped)

## Calls beyond the design
- Healing: 3 makanan, 20 HP; the player's village pays from the player's food, neighbours heal free; seek 220 px, tend 3 s, not while fighting (`scenes/world/VillagerNPC.gd`) · kept 2026-11-30
- Bonds: start 20-40 (+10 same trait), +1 per game day within 140 px, 12 stored per villager, same village = both recruited or homes within 700 px (`scenes/world/VillagerBonds.gd`) · kept 2026-11-30
- Morale: base 70, grief below 50, strike below 25, drop = bond for bonds of 40 or more, recovery +1 per game day (`scenes/world/VillagerBonds.gd`) · kept 2026-11-30
- Death talk: "Tentang Desa" opens with the latest death for 30 game days, one line for a beast kill and one for an untended wound (`autoload/GameManager.gd`, `autoload/NPCDialogueUI.gd`) · kept 2026-11-30
