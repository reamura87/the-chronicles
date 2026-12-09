# Story 006: Villager jobs (deepen)

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Ready
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M
> **Build step**: deepen — villager jobs
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief Your systems: villager jobs
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- No design doc exists yet: run `/design-system villager jobs` first; it writes `design/gdd/villager-jobs.md`.
- Built today (thin stand-in): `VillagerWorker` roles otomatis / penebang / penambang / pengumpul, search radius 450, work interval 1.35 s, damage 3, gated by `villagers_can_chop/mine`.

---

## Acceptance Criteria

- [ ] Built out as `design/gdd/villager-jobs.md` describes.

---

## Out of Scope

- Story 008: villagers aging and having families.

---

## Files

- `scenes/world/VillagerWorker.gd`
- `scenes/world/VillagerNPC.gd`
- `autoload/survival_tech_system.gd`

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: Test: waived at qa.level minimal
**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: None
