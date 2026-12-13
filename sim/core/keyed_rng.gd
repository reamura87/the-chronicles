class_name KeyedRng
extends RefCounted
## Deterministic random numbers keyed by values (design/vision/DIALOGUE_SYSTEM.md 14.3):
## the same keys give the same sequence on every run, machine and Godot version.
##
## splitmix64 for the stream, FNV-1a 64 over UTF-8 for text keys. Never Godot's hash():
## its values are not guaranteed stable between versions. GDScript ints are signed 64-bit
## and wrap on overflow; >> is arithmetic, so every right shift is masked to act as a
## logical shift. Golden values: tests in production/qa/evidence/dialogue-acts-*/.
##
## Runs as: static helper class plus small RefCounted stream objects (KeyedRng.for_keys(...)); never an autoload.
## Uses: nothing (pure integer math).
## Used by: sim/dialogue/idiolect.gd, realizer.gd, response_chooser.gd (stable word choices), scenes/world/npc_affect.gd,
##          scenes/ui/portrait/face_expression_model.gd, autoload/NPCDialogueUI.gd (per-villager variation).
## Add here: new deterministic random helpers (pick, shuffle, ranges) built on next_u64().
## Not here: gameplay randomness that need not repeat across runs -> use RandomNumberGenerator in the calling script;
##           world generation noise -> scenes/world/WorldGen.gd.

## splitmix64 constants as signed 64-bit ints (0x9E3779B97F4A7C15, 0xBF58476D1CE4E5B9,
## 0x94D049BB133111EB), and FNV-1a 64 offset basis and prime.
## splitmix64 increment added to the state on every draw.
const GOLDEN_GAMMA: int = -7046029254386353131
## splitmix64 finaliser multiplier 1.
const MIX_1: int = -4658895280553007687
## splitmix64 finaliser multiplier 2.
const MIX_2: int = -7723592293110705685
## FNV-1a 64 starting hash.
const FNV_OFFSET: int = -3750763034362895579
## FNV-1a 64 multiplier.
const FNV_PRIME: int = 1099511628211

## Current splitmix64 state; advances by GOLDEN_GAMMA on every draw. Set by from_state()/for_keys().
var _state: int = 0


## A stream started from a raw 64-bit state.
static func from_state(state: int) -> KeyedRng:
	var r := KeyedRng.new()
	r._state = state
	return r


## A stream keyed by [param keys]: ints are taken as they are, everything else as text.
## Order matters: [a, b] and [b, a] are different streams.
static func for_keys(keys: Array) -> KeyedRng:
	# Fold each key into the state: ints as they are, anything else hashed as text.
	var s: int = 0
	for k in keys:
		var v: int = int(k) if k is int else fnv1a64(str(k))
		s = mix(s ^ v)
	return from_state(s)


## FNV-1a 64 of the UTF-8 bytes of [param text].
static func fnv1a64(text: String) -> int:
	# FNV-1a: xor in each byte, then multiply.
	var h: int = FNV_OFFSET
	for b in text.to_utf8_buffer():
		h = (h ^ b) * FNV_PRIME
	return h


## Logical right shift of a 64-bit value.
static func shr(x: int, n: int) -> int:
	return (x >> n) & ((1 << (64 - n)) - 1)


## The splitmix64 output function (finaliser) of [param z].
static func mix(z: int) -> int:
	z = (z ^ shr(z, 30)) * MIX_1
	z = (z ^ shr(z, 27)) * MIX_2
	return z ^ shr(z, 31)


## Next 64-bit value of the stream.
func next_u64() -> int:
	_state += GOLDEN_GAMMA
	return mix(_state)


## Next value in [0, 1), from the top 53 bits.
func next_float() -> float:
	return float(shr(next_u64(), 11)) / 9007199254740992.0


## Index picked in proportion to [param weights] (all >= 0); -1 when they sum to 0.
func pick_weighted(weights: Array) -> int:
	# Sum of the non-negative weights.
	var total: float = 0.0
	for w in weights:
		total += maxf(float(w), 0.0)
	if total <= 0.0:
		return -1
	# Land a random point inside the total weight, then walk the slots until it falls in one.
	var x: float = next_float() * total
	for i in weights.size():
		x -= maxf(float(weights[i]), 0.0)
		if x < 0.0:
			return i
	return weights.size() - 1
