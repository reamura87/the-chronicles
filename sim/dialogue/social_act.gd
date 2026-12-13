class_name SocialAct
extends RefCounted
## One social act: who does what to whom, about what, and in what tone
## (design/vision/DIALOGUE_SYSTEM.md 4.1). The simulation only knows acts; text and faces
## are realised from them and never change state. Player and NPC acts share this shape.
##
## No Node or scene tree here (sim/ boundary, DIALOGUE_SYSTEM.md 14.1).
##
## Runs as: plain data object (RefCounted), created with [method make], never added to the tree.
## Uses: nothing (data only).
## Used by: NPCDialogueUI.gd (builds one per player act in the social hub).
## Add here: new fields that describe an act as it is performed (e.g. a new tone axis).
## Not here: what an act means (face threat, responses) -> act_registry.gd; picking the reply ->
## response_chooser.gd; the words -> realizer.gd.

## Actor and target ids (PlayerAffection.key_of for villagers, "player" for the player).
var actor: String = ""
var target: String = ""
## Act id from the ActRegistry ("greet", "insult"...).
var act: String = ""
## What the act is about: a topic id, a resource, a person; "" when none.
var topic: String = ""
## Tone axes, 0..1 (4.2). Step 1 sends the defaults; the composer sets them later.
var manner: Dictionary = {"warmth": 0.5, "dominance": 0.5, "directness": 0.5, "humor": 0.0, "intensity": 0.5}
## Turn number within the conversation.
var turn: int = 0


## Builds an act. [param p_actor] and [param p_target] are ids, [param p_act] an ActRegistry id,
## [param p_turn] the turn in the conversation, [param p_topic] optional subject. Manner keeps its defaults.
static func make(p_actor: String, p_target: String, p_act: String, p_turn: int, p_topic: String = "") -> SocialAct:
	var a := SocialAct.new()
	a.actor = p_actor
	a.target = p_target
	a.act = p_act
	a.turn = p_turn
	a.topic = p_topic
	return a
