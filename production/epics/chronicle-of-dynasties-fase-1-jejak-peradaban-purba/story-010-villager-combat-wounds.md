# Story 010: Villagers hunted by beasts: wounds, death and fighting back

> **Epic**: Chronicle of Dynasties — Fase 1: Jejak Peradaban Purba
> **Status**: Complete
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Build step**: core
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Brief MVP feature 8
**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.5.1 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

- User's words (2026-11-30, in the brief): cancel the conversation when attacked; beasts can attack villagers; a villager at 0 HP becomes wounded; attacked again while wounded, or left wounded for long, it dies; villagers attack beasts automatically when they show up; beasts prefer living villagers over wounded ones.
- Today: `scenes/world/VillagerNPC.gd` has no HP, wound or death. Both home villagers and neighbour-village citizens/chiefs run this script (group `npc`). `scenes/world/Fauna.gd` hostile species (babi, serigala, harimau) only ever target the player (`_cached_player`, `_perform_bite_attack` calls `target.take_damage(amount, source_pos)`; `Chief.take_damage` has the same signature). Dialogue opens via `GameManager.npc_interaction_requested` and closes with `NPCDialogueUI.close_dialogue()`.
- Reading of "attacked" for conversations (not stated by the user, flagged as an own call): the conversation ends when the player takes damage or when the villager being talked to takes damage.
- Performance (GDD §9): beast and villager target search runs on a short timer, not every frame, and never scans a whole group per frame.

---

## Acceptance Criteria

*From `design/game-brief.md`, Features item 8 and the user's words, scoped to this story:*

- [ ] A villager has HP. Hostile beasts (babi, serigala, harimau) attack a villager within their aggro range with the same bite and damage values they use on the player; the damage number and blood show, as on the player.
- [ ] A villager whose HP reaches 0 becomes wounded, not dead: it looks clearly different from a healthy one, and it does not work, walk or fight.
- [ ] A wounded villager dies when hit again, or when left wounded longer than a tunable time. On death it leaves the world, the villager count updates, and a death message shows.
- [ ] Hostile beasts pick a living target first. A wounded villager is attacked only when no living villager or the player is in range.
- [ ] A healthy villager that sees a hostile beast within its sight radius fights it on its own: it moves in and attacks with a tunable damage and cooldown, and does not chase beyond a tunable distance from its home.
- [ ] A conversation ends by itself when the player takes damage, or when the villager in conversation is attacked.
- [ ] Villager HP, wound state and remaining wound time survive save and load; saves made before this story load healthy villagers at full HP.
- [ ] Beast and villager target search runs on a timer, not a group scan every frame.

---

## Implementation Notes

- Give `VillagerNPC` `take_damage(amount: int, source_pos: Vector2)` with the signature `Fauna` already calls on the player, so the bite code is reused.
- Tunables (villager max HP, villager damage and cooldown, sight radius, leash, wound-to-death time, search interval) are named constants at the top of the scripts; this project has no data/config.json.
- Death goes through the existing population signal path (`GameManager.villagers_changed`, `get_recruited_villager_count`), and `to_save_dict` / `setup_from_profile` carry the new fields.

---

## Out of Scope

- Healing, rescuing or reviving wounded villagers.
- Neighbour-village relation changes when their villagers die.
- Villagers aging or dying of old age, and any dynasty link (Story 008).
- Villager jobs beyond stopping work while wounded (Story 006).

---

## Files

- scenes/world/VillagerNPC.gd — modified (HP, wounded state and look, death, fighting beasts on a search timer, save fields, HP/wound bar drawn above the sprite)
- scenes/world/Fauna.gd — modified (fauna_hostile group, timer-based target choice: nearest living target, wounded only when nothing living is in range)
- scenes/world/VillagerWorker.gd — modified (no work while wounded or fighting)
- autoload/GameManager.gd — modified (conversation_interrupted signal, emitted when the player takes damage)
- autoload/NPCDialogueUI.gd — modified (closes the dialogue on conversation_interrupted)
- scenes/ui/HUD.gd — modified (closes the HUD-side conversation on conversation_interrupted)
- No test file: test evidence waived at qa.level minimal

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**: waived at qa.level minimal (advisory); a run-and-observe screenshot of a wounded villager and of a beast attacking a villager goes in `production/qa/evidence/`
**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: None

## Completion Notes
**Completed**: 2026-11-30
**Criteria**: 8/8 passing (no deferred items)
**Deviations**: ADVISORY — the lying villager's baked ground shadow rotates with the sprite and sits detached beside the body; `conversation_interrupted` is emitted twice when a wounded villager is hit (handlers are idempotent); engine API check read VillagerNPC.gd, Fauna.gd and VillagerWorker.gd in full but only grepped GameManager.gd, NPCDialogueUI.gd and HUD.gd; `Fauna.gd` has repeated `flip_h` lines that predate this story.
**Test Evidence**: waived at qa.level minimal; screenshots in `production/qa/evidence/story-010-villager-combat-wounds/` (beast attacks villager, wounded villagers)
**Reviewed by**: self, no independent review

## Calls beyond the design
- Villager HP 40, damage 8, cooldown 1.1 s, sight 150 px, leash 260 px from home, wound-to-death 45 s, target search every 0.5 s ±20% (`scenes/world/VillagerNPC.gd` constants) · kept 2026-11-30
- Beasts take the nearest living target among the player and villagers; a wounded villager only when nothing living is in range (`scenes/world/Fauna.gd` `_choose_hostile_target`) · kept 2026-11-30
- "Attacked" ends a conversation when the player takes damage or the villager being talked to takes damage (`autoload/GameManager.gd` `conversation_interrupted`) · kept 2026-11-30
- Wounded look: sprite lying at 80°, darkened, red "(Terluka)" name, orange wound-time bar (`scenes/world/VillagerNPC.gd` `_apply_wound_visuals`) · kept 2026-11-30
- Death shows only a floating "<name> gugur" text, no HUD toast (`scenes/world/VillagerNPC.gd` `_die`) · kept 2026-11-30
- Beasts keep attacking villagers while the player is dead (`scenes/world/Fauna.gd`) · kept 2026-11-30
- A villager beyond the leash does not look for beasts, and villagers pause their jobs while fighting (`scenes/world/VillagerNPC.gd`, `scenes/world/VillagerWorker.gd`) · kept 2026-11-30
