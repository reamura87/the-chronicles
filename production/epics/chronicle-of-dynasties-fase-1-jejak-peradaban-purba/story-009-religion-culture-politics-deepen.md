# Story 009: Religion, culture and politics (deepen)

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Build step**: deepen — religion, culture, politics (GDD)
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

- No design doc exists yet: run `/design-system religion, culture, politics` first; it writes `design/gdd/religion-culture-politics.md`.
- Long-range source: GDD PDF §1 (Religion & Culture, Political System) and §8 phase 3.

---

## Acceptance Criteria

- [ ] Built out as `design/gdd/religion-culture-politics.md` describes.

---

## Out of Scope

- War and conquest (GDD §7.3) unless that design doc pulls them in.

---

## Files

- `autoload/VillageDiplomacyManager.gd`
- `autoload/NPCDialogueUI.gd`
- `autoload/GameManager.gd`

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
