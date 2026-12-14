class_name Romance
extends RefCounted
## The rules of romance between the player and a villager (design/vision/NPC_SYSTEM.md 15.3):
## who may court whom, how fondness ("rasa", 0..100) grows, what it is called, and how likely
## a confession is to be answered yes.
##
## The invariant is enforced here for every caller: under [constant ADULT_AGE] there are only
## crushes, confessions and simple dates, and only between peers (both under the age, at least
## [code]min_age[/code], at most [code]peer_max_gap[/code] years apart). An adult and someone
## under the age are never a pair. Nothing intimate exists to be offered.
##
## No Node or scene tree here (sim/ boundary).
##
## Runs as: static helpers over plain data.
## Uses: nothing.
## Used by: autoload/NPCDialogueUI.gd (the "Romansa" menu), scenes/world/StudentLife.gd (letters),
##          GameManager.gd (the saved state).
## Add here: a new romance rule. Not here: the words -> rules.json "romcom" "lines".

## The age of adulthood: an engine constant, not a cultural setting (NPC_SYSTEM.md 15.3).
const ADULT_AGE: int = 18
## No setting may let anyone younger than this court at all.
const MIN_AGE_FLOOR: int = 13
## Settings and their defaults (rules.json "romcom" overrides them).
const DEFAULTS: Dictionary = {
	"min_age": 15, "peer_max_gap": 2,
	"gain": {"ngobrol": 4, "puji": 5, "kencan": 12},
	"cooldown_hours": {"ngobrol": 3.0, "puji": 6.0, "kencan": 20.0},
	"date_from": 14.0, "date_until": 21.0, "date_hours": 2.0,
	"confess_from": 40, "confess_base": 0.05, "confess_per_point": 0.016,
	"letter_from": 70, "refuse_loss": 15,
	"bands": [[0, "Kenalan"], [20, "Teman"], [45, "Akrab"], [70, "Naksir kamu"]],
	"places": {}, "lines": {},
}


## Settings [param d] (rules.json "romcom") over [constant DEFAULTS].
static func settings(d: Variant) -> Dictionary:
	var s: Dictionary = DEFAULTS.duplicate(true)
	if d is Dictionary:
		for k in d:
			s[k] = d[k]
	return s


## True when two people aged [param a] and [param b] may court each other: both adults, or
## both under [constant ADULT_AGE] and at least "min_age", at most "peer_max_gap" apart.
## An unknown age (negative) is never allowed.
static func allowed(a: int, b: int, s: Dictionary) -> bool:
	if a < 0 or b < 0:
		return false
	var a_adult: bool = a >= ADULT_AGE
	var b_adult: bool = b >= ADULT_AGE
	if a_adult and b_adult:
		return true
	if a_adult != b_adult:
		return false
	return mini(a, b) >= maxi(int(s["min_age"]), MIN_AGE_FLOOR) and absi(a - b) <= peer_gap(s)


## The widest age gap between two courting peers: the setting may narrow it, never widen it
## past the design's 2 years.
static func peer_gap(s: Dictionary) -> int:
	return clampi(int(s["peer_max_gap"]), 0, 2)


## The name of fondness [param rasa] (the highest band it reaches).
static func band(rasa: int, s: Dictionary) -> String:
	var out: String = ""
	for b in s["bands"]:
		if rasa >= int(b[0]):
			out = str(b[1])
	return out


## Fondness after a [param kind] act that went [param ok] (true: it landed).
static func after(rasa: int, kind: String, ok: bool, s: Dictionary) -> int:
	var g: int = int((s["gain"] as Dictionary).get(kind, 0))
	return clampi(rasa + (g if ok else -g / 2), 0, 100)


## The chance a confession at fondness [param rasa] is answered yes; 0 below "confess_from".
static func confess_chance(rasa: int, s: Dictionary) -> float:
	if rasa < int(s["confess_from"]):
		return 0.0
	return clampf(float(s["confess_base"]) + float(rasa - int(s["confess_from"])) * float(s["confess_per_point"]) + 0.25, 0.0, 0.97)


## Whether an act that landed reads warm: the further fondness is, the likelier; [param roll]
## is 0..1.
static func lands(rasa: int, roll: float) -> bool:
	return roll < 0.35 + float(rasa) / 120.0


## True when hour [param h] is a time for a date (after school, before night).
static func date_time(h: float, s: Dictionary) -> bool:
	return h >= float(s["date_from"]) and h < float(s["date_until"])
