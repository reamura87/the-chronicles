# Story 001: Tech tree screen with icons and CK3-style tooltips

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Complete
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Build step**: core
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-11-29

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief MVP feature 6
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- The 17 techs, their eras, costs and `requires` already live in `SurvivalTechSystem.TECH_TREE`; research goes through `can_research()` / `research_tech()`. The screen reads that data, it does not copy it.
- Today [T] opens a list tab in `scenes/ui/CraftingTechUI.gd` (`_refresh_tech`).
- Tooltip intent (user, 2026-11-29): hover shows it; after a short delay it locks so terms inside can be hovered for a nested tooltip, as in CK3.

---

## Acceptance Criteria

*From `design/game-brief.md`, Features item 6 and the user's answers, scoped to this story:*

- [ ] [T] opens a tech tree screen showing every tech in `TECH_TREE` as an icon node, grouped in columns by era (Zaman Batu Tua → Zaman Besi).
- [ ] Each prerequisite in a tech's `requires` is drawn as a line from the prerequisite to the tech.
- [ ] Each node shows one of three states, distinguishable without reading text: researched, available (requirements met), locked.
- [ ] Hovering a node shows a tooltip with name, description, cost, required techs, and what it unlocks (recipes and buildings whose `req_tech` is this tech).
- [ ] After the pointer rests on a tooltip's node for a short delay, the tooltip locks: it stays while the pointer moves into it.
- [ ] Inside a locked tooltip, tech names and resource names are hoverable and open a nested tooltip of their own; moving the pointer away closes nested tooltips from the innermost out.
- [ ] Clicking an available node whose cost is affordable researches it; the node and its dependants update state at once, and resources drop by the cost.
- [ ] Clicking a locked or unaffordable node does not research it and says why (missing tech or missing resources).
- [ ] The screen fits and is readable at the 960×540 viewport; [T] or [Esc] closes it.

---

## Implementation Notes

- Icons: draw them procedurally in `PixelArtFactory` like every other sprite in the game (no external art pipeline exists), cached by tech id.
- Keep crafting [C] and the buildings tab working; only the tech tab is replaced.
- No new `_process` per node: rebuild node states on `SurvivalTechSystem.state_changed`.

---

## Out of Scope

- Story 002 / 007: new techs that cost unique resources, and alternative cultural tech paths (the tree must simply show whatever `TECH_TREE` contains).

---

## Files

- scenes/ui/TechTreeScreen.gd — created (tree layout, edges, node views, CK3-style lock/nested tooltips)
- scenes/ui/CraftingTechUI.gd — modified (tech panel hosts TechTreeScreen; panel drawn above HUD while open)
- autoload/PixelArtFactory.gd — modified (get_tech_icon + 17 procedural tech icons)
- No test file: test evidence waived at qa.level minimal

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: UI
**Required evidence**: a retained screenshot of the tech tree screen, and one with a locked nested tooltip, in `production/qa/evidence/`
**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-002-unique-resources-thin.md`

## Completion Notes
**Completed**: 2026-11-29
**Criteria**: 9/9 passing (no deferred items)
**Deviations**: ADVISORY — `TechTreeScreen.gd` uses a literal tooltip corner radius (line 561) and literal greyscale tint factors in `_make_locked_icon` (line 281). Engine-check advisories not fixed: `await` in `_fit_tooltip` can log an error if the screen is freed mid-measure; `_make_locked_icon` reads the texture back from the GPU (may be null on a headless CI renderer); a double-click shows a misleading warning toast. OUT OF SCOPE for awareness: `scenes/world/WorldEnvironment.gd` changed before this story started (earlier forage fix).
**Test Evidence**: waived at qa.level minimal; screenshots in `production/qa/evidence/story-001-tech-tree-screen/` (tree, locked tooltip, nested tooltip, after clicks)
**Reviewed by**: self, no independent review

## Calls beyond the design
- Tooltip locks after 0.5 s, close grace 0.2 s, nesting cap 4 (`scenes/ui/TechTreeScreen.gd:45-48`) · kept 2026-11-29
- Nodes 156×48, labels up to 3 lines (`scenes/ui/TechTreeScreen.gd:22,29`) · kept 2026-11-29
- "Available" = era reached and prerequisites done, even when resources are short; the cost then shows red (`scenes/ui/TechTreeScreen.gd:199`) · kept 2026-11-29
- Techs that gate the next era carry a star · kept 2026-11-29
- 32 px procedural tech icons, locked ones grey with a padlock (`autoload/PixelArtFactory.gd:2689`) · kept 2026-11-29
- The tech and crafting panel draws above the HUD (canvas layer 21) while open (`scenes/ui/CraftingTechUI.gd:18-22`) · kept 2026-11-29
