# Story 014: Rumpun manusia (deepen)

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Build step**: deepen — rumpun manusia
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

- No design doc exists yet: run `/design-system rumpun manusia` first; it writes `design/gdd/rumpun-manusia.md`, so this story is built from the user's choices and not guesses.
- Built by Story 013 (thin stand-in): six groups, a rumpun per villager by village, looks picked from weighted tables.
- Long-range source: GDD PDF §1 (NPC Generator: appearance per culture and era, inheritance) and §1 Religion & Culture (culture spread through marriage, trade and conquest).

---

## Acceptance Criteria

- [ ] Built out as `design/gdd/rumpun-manusia.md` describes.

---

## Out of Scope

- Fantasy races (the user chose human ancestry groups).

---

## Files

- `scenes/world/Rumpun.gd`
- `autoload/GameManager.gd`
- `autoload/VillageDiplomacyManager.gd`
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

- Depends on: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-013-rumpun-manusia-thin.md`
- Unlocks: None
