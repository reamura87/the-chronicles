class_name Idiolect
extends RefCounted
## A villager's own way of speaking (design/vision/DIALOGUE_SYSTEM.md 9): how formal, how
## wordy, which variant of a word they like, their filler words and their saying.
## Generated, never stored: the same world seed, person and facts always give the same
## idiolect (9.2). Step 2 covers formality, verbosity, word preference, fillers and one
## saying; dialect, metaphor domains and slow drift (9.3) come later.
##
## No Node or scene tree here (sim/ boundary).
##
## Runs as: plain data object (RefCounted) built by [method generate]; not an autoload or node.
## Uses: KeyedRng (sim/core/keyed_rng.gd, deterministic randomness from world seed + person key).
## Used by: NPCDialogueUI.gd (_idiolect_of builds one per villager), realizer.gd (reads it to pick words).
## Add here: new per-person speech traits (dialect, metaphor domain, drift).
## Not here: the words themselves and sentence patterns -> realizer.gd; the tone judged by the
## listener -> diction_judge.gd.

## Shift from the expected register, -0.3..0.3 (+ more formal).
var formality_bias: float = 0.0
## 0..1: how often optional words (fillers, particles, a saying) are spoken.
var verbosity: float = 0.5
## Lexeme ids of the filler words this person uses ("Um,", "Well,"); may be empty.
var fillers: Array[String] = []
## Lexeme id of this person's saying, or "" for none.
var saying: String = ""
## Seed of the per-word preferences ([method pref]).
var _seed: int = 0


## The idiolect of person [param key] in world [param world_seed]:
## facts = {"age": years, "chief": bool, "bold": 0..1}; [param fillers] and [param sayings]
## are the lexeme ids the language offers for each.
## Deterministic: the same inputs always return the same idiolect (no stored state).
## [param filler_ids] and [param saying_ids] are the lexeme ids of the "filler" and "interjection" concepts.
## Returns a new Idiolect.
static func generate(world_seed: int, key: String, facts: Dictionary, filler_ids: Array, saying_ids: Array) -> Idiolect:
	# Keyed RNG: same (seed, person) always draws the same numbers.
	var rng: KeyedRng = KeyedRng.for_keys([world_seed, key, "idiolect"])
	var id := Idiolect.new()
	# Older, higher-status and less bold people speak more formally and at more length.
	var age_f: float = clampf((float(facts.get("age", 30)) - 15.0) / 50.0, 0.0, 1.0)
	var status: float = 1.0 if bool(facts.get("chief", false)) else 0.0
	var bold: float = float(facts.get("bold", 0.5))
	var noise: float = (rng.next_float() - 0.5) * 0.25
	id.formality_bias = clampf(0.25 * status + 0.25 * age_f - 0.15 * bold - 0.05 + noise, -0.3, 0.3)
	id.verbosity = clampf(0.25 + 0.35 * rng.next_float() + 0.2 * age_f + 0.15 * (1.0 - bold), 0.0, 1.0)
	# Pick 0-2 distinct filler words from the language's pool.
	var n_fill: int = int(floor(rng.next_float() * 3.0))
	var pool: Array = filler_ids.duplicate()
	for i in mini(n_fill, pool.size()):
		var j: int = int(floor(rng.next_float() * pool.size()))
		id.fillers.append(str(pool[j]))
		pool.remove_at(j)
	# 60% of people own one saying.
	if not saying_ids.is_empty() and rng.next_float() < 0.6:
		id.saying = str(saying_ids[int(floor(rng.next_float() * saying_ids.size()))])
	# Separate seed so per-word preferences do not depend on the draws above.
	id._seed = KeyedRng.for_keys([world_seed, key, "idiolect-words"]).next_u64()
	return id


## This person's liking for lexeme [param lexeme_id], 0..1, stable for life.
## Used by Realizer._word as a tie-breaker between near-equal synonyms.
func pref(lexeme_id: String) -> float:
	return KeyedRng.from_state(_seed ^ KeyedRng.fnv1a64(lexeme_id)).next_float()
