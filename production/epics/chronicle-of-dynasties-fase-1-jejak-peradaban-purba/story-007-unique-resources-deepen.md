# Story 007: Unique resources and cultural paths (deepen)

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Build step**: deepen — unique resources & cultural paths
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief Your systems: unique resources & cultural paths
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- No design doc exists yet: run `/design-system unique resources & cultural paths` first; it writes `design/gdd/unique-resources-cultural-paths.md`. Settle there the brief's two guesses (tembaga; biome-tied deposits).

---

## Acceptance Criteria

- [ ] Built out as `design/gdd/unique-resources-cultural-paths.md` describes.

---

## Out of Scope

- Story 009: culture spreading between villages.

---

## Files

- `autoload/survival_tech_system.gd`
- `autoload/GameManager.gd`
- `scenes/world/WorldEnvironment.gd`
- `autoload/PixelArtFactory.gd`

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
- Unlocks: None
