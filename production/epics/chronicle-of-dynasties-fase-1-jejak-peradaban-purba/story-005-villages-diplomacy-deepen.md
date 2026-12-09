# Story 005: Neighbour villages and diplomacy (deepen)

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Build step**: deepen — neighbour villages & diplomacy
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief Your systems: neighbour villages & diplomacy
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- No design doc exists yet: run `/design-system neighbour villages & diplomacy` first; it writes `design/gdd/neighbour-villages-diplomacy.md`.
- Built today (thin stand-in): procedural neighbour villages, relation value, gifts, barter by village specialty, recruiting, nearest-village compass [F8].

---

## Acceptance Criteria

- [ ] Built out as `design/gdd/neighbour-villages-diplomacy.md` describes.

---

## Out of Scope

- Story 009: religion and politics between villages.

---

## Files

- `autoload/VillageDiplomacyManager.gd`
- `autoload/NPCDialogueUI.gd`
- `scenes/world/VillagerNPC.gd`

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

- Depends on: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-004-religion-culture-politics-thin.md`
- Unlocks: None
