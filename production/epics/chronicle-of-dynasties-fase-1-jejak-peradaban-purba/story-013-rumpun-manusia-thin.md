# Story 013: Rumpun manusia (thin)

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: M
> **Build step**: thin — rumpun manusia
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief Your systems: rumpun manusia
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- User's words and answer (2026-11-30): a race system to make the game more complex; "race" means human ancestry groups (rumpun manusia).
- The brief marks this system `later`; this story builds it at its simplest, there and wired to the rest. Story 014 builds it out from a design doc.
- The sprite already knows six groups through `tampilan["fitur"]`: 0 Nusantara, 1 Asia Timur, 2 Melanesia, 3 Asia Selatan, 4 Eropa, 5 Afrika, plus `tampilan["tekstur"]` for hair texture. Skin colour is deliberately not tied to the face group in the sprite today.
- GDD: appearance follows a probability distribution per culture and era (weighted pick).
- Villagers are made by `GameManager.generate_npc_profile` and neighbour villages by `VillageDiplomacyManager._create_village_record` / its citizen spawn.

---

## Acceptance Criteria

*From `design/game-brief.md` (Your systems: rumpun manusia), scoped to this story:*

- [ ] Every villager, home or neighbour, has a rumpun (one of the six groups) that survives save and load; villagers from older saves get a fixed one derived from their `npc_id`.
- [ ] A new villager's rumpun comes from its village: each village has one main rumpun and a tunable chance of others.
- [ ] Skin colour, hair colour and hair texture are picked from that rumpun's weighted table.
- [ ] The world sprite and the portrait both draw the villager's rumpun (face structure and hair texture).
- [ ] The rumpun's name shows in the villager's info or dialogue.
- [ ] All rumpun values live in one data table.

---

## Implementation Notes

- One data table holds the six groups, their names and their weighted skin, hair colour and hair texture tables; the profile stores the group id in `appearance["fitur"]` so both renderers read it.
- Tunables are named constants or entries in that table; this project has no data/config.json.

---

## Out of Scope

- Story 014: what rumpun means beyond looks (names, culture, traits, migration, mixing).
- Fantasy races (the user chose human ancestry groups).

---

## Files

- `scenes/world/Rumpun.gd` (new data table)
- `autoload/GameManager.gd`
- `autoload/VillageDiplomacyManager.gd`
- `scenes/world/VillagerNPC.gd`
- `autoload/NPCDialogueUI.gd`

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**: waived at qa.level minimal (advisory); a run-and-observe screenshot of villagers of different rumpun goes in `production/qa/evidence/`
**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-012-front-facing-portrait.md`
- Unlocks: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-014-rumpun-manusia-deepen.md`
