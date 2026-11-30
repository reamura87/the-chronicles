# Story 002: Unique resources and cultural paths (thin)

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Complete
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Build step**: thin — unique resources & cultural paths
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief MVP feature 7 · Brief Your systems: unique resources & cultural paths
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- Today `GameManager.resources` holds only kayu, makanan, batu; bronze and iron recipes cost kayu and batu.
- User intent: without a unique resource you can still research and build, by a different road that gives a different culture and building style; trade opens the standard road. Both (answer 2026-11-29).
- *(guessed)* in the brief: tembaga as the third resource; deposits tied to biome.
- Thin = there and wired to the rest, at its simplest. Story 007 builds it out.

---

## Acceptance Criteria

*From `design/game-brief.md`, Features item 7, scoped to this story:*

- [ ] `besi`, `emas` and `tembaga` exist as resources: shown in the HUD/inventory, spendable through the existing `has_resources` / cost dictionaries.
- [ ] Deposits of each appear in the world in at least one biome each, and are mined with a beliung like batu besar.
- [ ] At least one tech, one building and one era upgrade cost a unique resource.
- [ ] For each unique-resource cost added, a local-material alternative exists: the same tier is reachable without that resource, through a different tech or recipe.
- [ ] Taking the alternative records a cultural path on the player's village, and at least one building is drawn in a different style for that path.
- [ ] At least one neighbour village offers a unique resource in barter.
- [ ] Unique resources, the chosen path and mined deposits survive save and load; saves made before this story still load (missing keys default to 0 / no path).

---

## Implementation Notes

- Data-driven: resource ids, deposit biome table, and alternative-path pairs go in one data table, not scattered literals.
- Deposits are added to chunk data the way `_add_ground_forage` does (appended after the biome pass) so existing resource uids stay stable.

---

## Out of Scope

- Story 007: the full set of cultural paths, balance, and every tech that uses these resources.
- Story 001: how the tech tree draws these techs.

---

## Files

- scenes/world/UniqueResources.gd — created (data table: tembaga/besi/emas, ore biomes and chances, mining rules, barter prices)
- autoload/GameManager.gd — modified (unique resources in inventory, unique_seen, path_choices + culture path, era costs with besi and the local alt cost, save/load and old-save defaults, Bengkel Batu Hitam + bengkel_perunggu tembaga cost)
- autoload/survival_tech_system.gd — modified (ore gather rules, metalurgi_perunggu tembaga cost, kerajinan_obsidian tech, obsidian tools, gate/requirement alternatives, era upgrade path argument, get_era_upgrade_checklist for the tech panel)
- scenes/world/ResourceNode.gd — modified (ore deposits mined like big rocks; villagers skip ores)
- scenes/world/WorldEnvironment.gd — modified (_add_ore_deposits per biome, clearing-zone helpers)
- scenes/ui/HUD.gd — modified (unique-resource chips; era button goes through SurvivalTechSystem; Bengkel Batu Hitam footprint)
- scenes/ui/CraftingTechUI.gd — modified (local-road era button next to the standard one; short button texts, a coloured research/resource checklist under each road and in its tooltip, because the old long text was clipped)
- scenes/ui/TechTreeScreen.gd — modified (alternative requirements in states/tooltips, star for gate alternatives, ROW_PITCH 64 -> 58)
- autoload/VillageDiplomacyManager.gd — modified (each village barters one unique resource)
- autoload/PixelArtFactory.gd — modified (ore sprites, unique icons, Bengkel Batu Hitam sprite, obsidian held item, Kerajinan Batu Hitam icon)
- scenes/world/Building.gd — modified (Bengkel Batu Hitam shape)
- No test file: test evidence waived at qa.level minimal

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**: waived at qa.level minimal (advisory); a run-and-observe screenshot of the HUD with unique resources still goes in `production/qa/evidence/`
**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-001-tech-tree-screen.md`
- Unlocks: `production/epics/chronicle-of-dynasties-fase-1-jejak-peradaban-purba/story-007-unique-resources-deepen.md`

---

## Completion Notes
**Completed**: 2026-11-30
**Criteria**: 7/7 passing (none deferred); AC-3 and AC-7 rest on the owner's confirmation, without an image or test
**Deviations**: the engine specialist's check was not run for the Jalur Lokal button fix (parse-checked only); the owner's exact on-screen text for the locked button was never confirmed, the clipped button text is the reproduced cause
**Test Evidence**: tests waived at qa.level minimal; screenshots in `production/qa/evidence/story-002-unique-resources-thin/` (9 images, stamp `UNCHANGED` for all 11 code files)
**Reviewed by**: self, no independent review (solo mode; QL-TEST-COVERAGE and LP-CODE-REVIEW skipped)

## Calls beyond the design
- The standard era button is named "Jalur Logam" when the era has two roads; the road requirements show as two coloured lines (Riset, Sumber daya) under each button and in its tooltip; the Jalur Lokal button exists only in Zaman Perunggu (`scenes/ui/CraftingTechUI.gd`, `autoload/survival_tech_system.gd`) · kept 2026-11-30
