# Story 003: Time, aging, death and dynasty (thin)

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: In Progress
> **Layer**: Foundation
> **Type**: Integration
> **Estimate**: L
> **Build step**: thin — time, aging, death & dynasty (GDD)
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief Your systems: time, aging, death & dynasty (GDD)
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- The brief's Out of scope lists this as "next after this brief's features"; it is built here at its simplest because the Your systems list marks it `later`.
- Brief build order step 4: "time, aging, death and play-as-heir".
- **OPEN QUESTION (INTENT UNKNOWN in the brief):** does a combat death end the chief's line, or only death of old age? Today the chief respawns. Do not decide this in code: ask the user before implementing the death rule, and keep respawn-on-combat-death until answered.

---

## Acceptance Criteria

*From `design/game-brief.md` (Your systems, Build order step 4), scoped to this story:*

- [ ] One time source (autoload) owns the in-game calendar (day, month, year); its speed is a single tunable value and it pauses when the game is paused.
- [ ] The HUD shows the current date and the chief's age.
- [ ] Other systems receive day/month/year ticks by signal; none keeps its own clock.
- [ ] The chief has a birth date and ages with the calendar.
- [ ] The chief dies of old age at an age drawn from a tunable range.
- [ ] On that death, play continues as an heir: the heir inherits resources, techs, era and buildings; if no heir exists one is created at its simplest.
- [ ] Calendar, chief birth date and heir survive save and load; older saves load with a default birth date.

---

## Implementation Notes

- The GDD (§5 "Aging & Time") asks for one time manager, signal-driven, no per-system timers; batch work across frames when NPC counts grow.
- Keep the tick signals coarse (day / month / year), so later systems subscribe without per-frame cost.

---

## Out of Scope

- Story 008: aging NPCs, families, marriage, trait inheritance, the full dynasty view.
- The combat-death rule until the open question above is answered.

---

## Files

- `autoload/TimeManager.gd` — created (the one calendar: day/month/year, tick signals, speed, age maths, save state)
- `autoload/GameManager.gd` — modified (chief birth date and age of death, heir, old-age and combat death, continue_as_heir, save and load with old-save defaults)
- `scenes/ui/HUD.gd` — modified (date and age panel, succession screen for both deaths)
- `project.godot` — modified (TimeManager autoload)

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**: waived at qa.level minimal (advisory); a run-and-observe screenshot of the HUD date/age goes in `production/qa/evidence/`
**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-008-time-aging-dynasty-deepen.md`
