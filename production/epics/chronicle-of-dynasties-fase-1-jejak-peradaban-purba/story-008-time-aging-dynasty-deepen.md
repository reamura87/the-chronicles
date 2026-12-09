# Story 008: Time, aging, death and dynasty (deepen)

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Ready
> **Layer**: Core
> **Type**: Integration
> **Estimate**: L
> **Build step**: deepen — time, aging, death & dynasty (GDD)
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief Your systems: time, aging, death & dynasty (GDD)
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- No design doc exists yet: run `/design-system time, aging, death & dynasty` first; it writes `design/gdd/time-aging-death-dynasty.md`. That design must answer the brief's open question: does a combat death end the chief's line?
- Long-range source: GDD PDF §1 (Aging & Life Cycle, NPC Generator) and §5 (Aging & Time).

---

## Acceptance Criteria

- [ ] Built out as `design/gdd/time-aging-death-dynasty.md` describes.

---

## Out of Scope

- Story 009: titles and succession politics.

---

## Files

- `autoload/TimeManager.gd`
- `autoload/GameManager.gd`
- `scenes/player/Chief.gd`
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

- Depends on: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-003-time-aging-dynasty-thin.md`
- Unlocks: None
