# Story 004: Religion, culture and politics (thin)

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: M
> **Build step**: thin — religion, culture, politics (GDD)
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief Your systems: religion, culture, politics (GDD)
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- The brief names this system only, marked `later`; its Out of scope puts religion and politics in GDD phases 3–4. Thin here means a data skeleton others can hang on, nothing more.
- Story 002's cultural path is the first culture value; this story gives every village a place to hold it.

---

## Acceptance Criteria

*From `design/game-brief.md` (Your systems), scoped to this story:*

- [ ] Every village (player's and neighbours') carries a culture id, a religion id and a leader reference in its data.
- [ ] The player's village culture is the cultural path from Story 002 when one is chosen.
- [ ] The village dialogue/info UI shows the village's culture, religion and leader.
- [ ] These values survive save and load; older saves load with defaults.
- [ ] No gameplay rule reads them yet beyond display (rules come with Story 009's design).

---

## Implementation Notes

- Neighbour village records live in `VillageDiplomacyManager.villages`; add the fields there with defaults.

---

## Out of Scope

- Story 009: spreading religion, culture conflict, titles, coups, diplomacy rules.

---

## Files

- `autoload/VillageDiplomacyManager.gd`
- `autoload/GameManager.gd`
- `autoload/NPCDialogueUI.gd`

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**: waived at qa.level minimal (advisory)
**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-002-unique-resources-thin.md`
- Unlocks: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-009-religion-culture-politics-deepen.md`
