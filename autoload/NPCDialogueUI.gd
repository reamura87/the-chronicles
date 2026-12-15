extends CanvasLayer

## Full-screen visual-novel style dialogue overlay shown when the player talks to a villager: a
## portrait of the speaker, a typewriter text box, and choice buttons that branch through the
## conversation menus (greeting, hub, social acts, jobs, gifts, duties, band orders, village politics).
##
## Everything is drawn in code (no extra art): the look follows the era (paleolithic cave and fire,
## neolithic field and sunlight, chosen by _detect_era / _build_themes), the portrait breathes, talks
## and blinks, text types out with a procedural blip sound.
##
## Runs as: autoload "NPCDialogueUI" (project.godot), a CanvasLayer at layer 30 that works while paused.
## Uses: GameManager (npc_interaction_requested / conversation_interrupted signals, stock, bag, jobs,
##       houses, bands, markets, affection), NPCPortraitGenerator (portrait frames per expression),
##       Rulesets (social acts, speech, cultures), VillageDiplomacyManager (village relations),
##       TimeManager (season), AudioManager is not used (blips are generated here).
## Used by: nobody calls it directly; it opens itself when GameManager emits npc_interaction_requested
##          (sent by the villager scripts in scenes/world when the player presses the talk key).
## Add here: a new conversation menu or node (see _get_node and the _node_* functions), a new action
##           (_on_choice_pressed / _do_*), new dialogue lines (the data consts above), new theme colours
##           (_build_themes), or new decoration drawing.
## Not here: villager behaviour, mood and needs (scenes/world VillagerNPC scripts); the rules of
##           gifts/jobs/bonds themselves (GameManager.gd); social act definitions (rulesets social.json);
##           the face drawing (NPCPortraitGenerator / FaceRenderer).
##
## Era detection reads GameManager.current_era (int: 0 = paleolithic, 1+ = neolithic; or an era name).
## To add a new era theme: add an entry in _build_themes() and handle it in _normalize_era().

## Whether the typewriter plays its procedural talking blip.
const ENABLE_BLIP := true
## Theme key of the paleolithic look (cave, fire, ochre).
const ERA_PALEO := "paleolithic"
## Theme key of the neolithic look (field, wheat, pottery, sunlight).
const ERA_NEO := "neolithic"

## Left edge (px) of the portrait frame.
const PORTRAIT_L := 20.0
## Right edge (px) of the portrait frame.
const PORTRAIT_R := 330.0
## Top of the dialogue card, in px relative to the bottom of the screen (negative = above it).
const BOX_TOP := -146.0
## Bottom of the dialogue card, in px relative to the bottom of the screen.
const BOX_BOTTOM := -22.0
## Top of the portrait frame; its bottom tucks a few pixels behind the dialogue card
## (story 012: no gap between the portrait and the card).
const PORTRAIT_TOP := -500.0
const PORTRAIT_BOTTOM := BOX_TOP + 6.0
## Menu node ids that are never pushed onto the back-navigation stack (they are one-step pages).
const NO_PUSH := ["lore_next", "lore_moral"]
## Groups of sibling menu nodes: moving between nodes of the same family does not grow the back stack.
const NAV_FAMILIES := [["news_food", "news_safe", "news_season"], ["fv_history", "fv_customs", "fv_threat"]]

## Legacy job menu data: era -> job kind (food, wood, stone, guard, craft) -> {name, icon, desc} shown to the player.
const JOBS := {
	"paleolithic": {
		"food": {"name": "Hunter", "icon": "", "desc": "hunting and gathering food"},
		"wood": {"name": "Wood Gatherer", "icon": "", "desc": "finding firewood and building material"},
		"stone": {"name": "Stone Breaker", "icon": "", "desc": "splitting flint and making tools"},
		"guard": {"name": "Fire Keeper", "icon": "", "desc": "keeping watch by the fire and the cave mouth"},
		"craft": {"name": "Hide Tanner", "icon": "", "desc": "tanning hides and making clothes"}
	},
	"neolithic": {
		"food": {"name": "Farmer", "icon": "", "desc": "working the fields and bringing in the harvest"},
		"wood": {"name": "Woodcutter", "icon": "", "desc": "felling timber for huts and fences"},
		"stone": {"name": "Quarryman", "icon": "", "desc": "digging and carving stone"},
		"guard": {"name": "Gate Keeper", "icon": "", "desc": "guarding the gate, the fence and the granary"},
		"craft": {"name": "Potter", "icon": "", "desc": "shaping pots and weaving fibre"}
	}
}

## Duties the player can ask of a villager: id -> {min_rel (relationship needed), <era>: {name, desc}}.
const DUTIES := {
	"watch": {"min_rel": 15,
		"paleolithic": {"name": "Night Watch", "desc": "keeping watch by the fire and the cave mouth every night"},
		"neolithic": {"name": "Granary Watch", "desc": "keeping watch over the granary and the fence every night"}},
	"commune": {"min_rel": 10,
		"paleolithic": {"name": "Shared Labour", "desc": "pitching in to mend the shelters and the tools"},
		"neolithic": {"name": "Shared Labour", "desc": "pitching in to build huts, fences and water channels"}},
	"tithe": {"min_rel": 35,
		"paleolithic": {"name": "Share of the Hunt", "desc": "handing part of the kill over to the common store"},
		"neolithic": {"name": "Share of the Harvest", "desc": "handing part of the harvest over to the village granary"}},
	"teach": {"min_rel": 45,
		"paleolithic": {"name": "Teach the Children", "desc": "teaching the children to light fires and read tracks"},
		"neolithic": {"name": "Teach the Children", "desc": "teaching the children to plant, weave and make pottery"}}
}

## How a villager answers a hostile social act (scold, punish, insult, threat, hostile, apology),
## by temperament (fierce, meek, calm). Text uses {name}; [i]..[/i] is narration.
const REACT := {
	"scold": {
		"fierce": "“You scold me? Fine, I heard you. But don't think I'll stay quiet if this goes on.”",
		"meek": "[i]{name} bows their head low.[/i] “S-sorry... I'll be more careful.”",
		"calm": "[i]{name} takes a breath and nods.[/i] “I understand. I'll put it right.”"
	},
	"punish": {
		"fierce": "[i]{name}'s jaw tightens.[/i] “This isn't fair! Anyone treated like this remembers it.”",
		"meek": "[i]{name}'s eyes fill with tears.[/i] “I only wanted to survive. Forgive me...”",
		"calm": "[i]{name} is silent for a long while.[/i] “If that's your decision, I accept it. But my heart won't forget.”"
	},
	"insult": {
		"fierce": "[i]{name}'s eyes flash.[/i] “Say that once more, and you'll be sorry!”",
		"meek": "[i]{name} steps back, shoulders trembling.[/i] “Why would you say that to me...?”",
		"calm": "[i]{name} looks at you flatly.[/i] “Your words say more about you than about me.”"
	},
	"threat": {
		"fierce": "“Threatening me? You think I'll run? Go on, try it.”",
		"meek": "[i]{name} trembles and backs away.[/i] “D-don't... I don't want any trouble...”",
		"calm": "[i]{name} does not move an inch.[/i] “Threats rarely settle anything. Think it over.”"
	},
	"hostile": {
		"fierce": "“Then we're enemies! From this day on, don't expect any help from me.”",
		"meek": "[i]Tears well up in {name}'s eyes.[/i] “I never thought it would come to this. Please don't hurt me.”",
		"calm": "[i]{name} closes their eyes for a moment.[/i] “Very well. We are no longer friends. I hope you don't regret it.”"
	},
	"apology": {
		"fierce": "“Hmph. All right, I accept. But don't do it again.”",
		"meek": "[i]{name} wipes their eyes and gives a small smile.[/i] “Th-thank you for saying sorry.”",
		"calm": "“I accept your apology. Let's move on.”"
	}
}

## How a village answers the player's demands and insults: era -> reaction kind -> list of lines
## (uses {name} and {village}).
const VREACT := {
	"paleolithic": {
		"demand_ok": ["[i]{name} gives a sign; the hunters drag a few bundles of dried meat before you.[/i]", "“Take it. But we give this meat out of fear, not respect. Remember that.”"],
		"demand_no": ["[i]The hunters of {village} raise their spears as one.[/i]", "“You dare ask us for tribute?! Leave before we forget the custom of guests!”"],
		"insult": ["[i]An angry murmur spreads among the people of {village}.[/i]", "“We will tell of your words at every campfire—as the tale of someone with no manners.”"],
		"hostile": ["[i]{name} snaps a twig in front of your feet.[/i]", "“So be it. From today, {village} is no friend of yours. Watch your back in the forest.”"]
	},
	"neolithic": {
		"demand_ok": ["[i]{name} nods grimly; a few baskets of grain are carried out of the granary.[/i]", "“Take it. But remember, forced tribute never grew a friendship.”"],
		"demand_no": ["[i]The farmers of {village} stand before the gate with their hoes raised.[/i]", "“Tribute? You think our granary is yours? Get off our land!”"],
		"insult": ["[i]The weavers and farmers whisper to each other with sour faces.[/i]", "“We will remember your insult every sowing season. Don't expect a warm welcome again.”"],
		"hostile": ["[i]{name} slams the fence gate shut.[/i]", "“Very well. From today, {village} and your village are at odds. Watch your fields closely.”"]
	}
}

## What a villager says about their dream and their fear, per era: list of [dream line, fear line].
const DREAMS := {
	"paleolithic": [
		["“My dream? To bring down a mammoth alone—and have everyone singing around the fire.”", "“I fear only one thing: that one night the fire goes out and nobody wakes to light it again.”"],
		["“I want to paint on the cave wall, so the children will know my face one day.”", "“I worry winter will come before we are ready.”"],
		["“I want to see the mountain beyond the forest. They say there is black stone there, very sharp.”", "“I fear new land means new fangs. But I want to know more than I fear.”"]
	],
	"neolithic": [
		["“I want to plant a field that feeds the whole village, until nobody goes hungry ever again.”", "“What I fear is a failed harvest. One bad season can wipe out a year of work.”"],
		["“I want to make a jar as big as a man, so we can keep seed for two whole seasons.”", "“I worry about floods. The river is kind, but sometimes it forgets its banks.”"],
		["“I want the village children to weave and plant without fearing wolves or raiders.”", "“I'm afraid our village will grow too fast and we'll forget how to know one another.”"]
	]
}

## Farewell lines when the player expels a follower, per era.
const EXPEL := {
	"paleolithic": ["[i]{name} looks at you for a long time, then picks up a stone axe and a single hide.[/i]", "“So this is how it ends. The fire we lit together, you now split apart. I will go... but the earth is wide.”"],
	"neolithic": ["[i]{name} sets down the granary key and slowly closes the door of their hut.[/i]", "“I leave behind the field I planted. I hope you don't come to regret this day.”"]
}


# ------------------------------------------------------------------------------
# ---- Dialogue data. Placeholders in lines: {name} {trait} {village} {food} {wood}.
# [i]...[/i] is narration, text in curly quotes is speech. ----
# ------------------------------------------------------------------------------
## Greetings that replace the usual one while the villager's mood says more than the
## relationship does (VillagerNPC.mood_expression). "%s" is the one they grieve or hold a
## grudge over. Two choices per mood; one is picked at random.
const MOOD_GREETINGS := {
	"in_pain": [
		["[i]{name} winces, holding the wound.[/i]", "“Make it quick... I still hurt.”"],
		["[i]{name} takes short breaths, holding back the pain.[/i]", "“What is it? Just talk, I can't move much.”"],
	],
	"grieving": [
		["[i]{name} stares at the ground. Their eyes are swollen.[/i]", "“Sorry... my mind is still on %s.”"],
		["[i]{name} does not answer for a long time, then slowly turns.[/i]", "“Since %s left us, everything feels so quiet.”"],
	],
	"sneering": [
		["[i]{name} snorts and looks you up and down.[/i]", "“You still dare show your face to me, after %s?”"],
		["[i]{name} gives a crooked smile without a trace of warmth.[/i]", "“I haven't forgotten about %s. I never will.”"],
	],
	"suspicious": [
		["[i]{name} eyes you sideways. Their hand stays close to a weapon.[/i]", "“What do you want?”"],
		["[i]{name} steps half a pace back, keeping their distance.[/i]", "“Say what you want. Quickly.”"],
	],
	"tired": [
		["[i]{name} lets out a long sigh.[/i]", "“I've no strength left for village work. If you just want to talk, talk.”"],
		["[i]{name} sits on the ground, listless.[/i]", "“Work, work, and for what? Fine, what is it?”"],
	],
}

## Opening lines per era and standing ("stranger" for non-followers, "friend" for recruited villagers): lists of [narration, speech] pairs.
const GREETINGS := {
	"paleolithic": {
		"stranger": [
			["[i]{name} watches you warily, a stone axe gripped tight under a fur cloak.[/i]", "“Your smoke smells strange... I am {name}. They say I am [b]{trait}[/b]. Speak low—don't make the beasts look this way.”"],
			["[i]{name} shifts closer to the fire, making room for you.[/i]", "“You again. This fire is big enough for two, so sit. Any news from the wilds?”"],
			["[i]{name}'s face lights up at the sight of you.[/i]", "“Friend! Every time you pass, the night feels a little safer. What can I do for you?”"],
			["[i]{name} strikes their chest twice—the hunters' salute of honour.[/i]", "“My blood and yours are like one fire. Just say it, I stand at your side.”"]
		],
		"friend": [
			["[i]{name} rises from the fireside, unsure whether to bow.[/i]", "“Chief... I follow you for fire and food. I hope that is enough for us to trust each other.”"],
			["[i]{name} is sharpening a flint spearhead.[/i]", "“Chief. Tonight is my watch. The cave is warm enough—but the sounds outside make me uneasy.”"],
			["[i]{name} smiles, a smudge of charcoal still on their cheek.[/i]", "“Chief! The children copy the way you hold a spear. This place is starting to feel like home.”"],
			["[i]{name} presses an ochre-smeared palm to the cave wall, then turns to you.[/i]", "“Your hand and mine will stay on this wall forever. Whatever you ask, I am here.”"]
		],
		"foreign_citizen": [
			["[i]Someone from {village} blocks your way, spear held across.[/i]", "“Stop, stranger. I am {name}, [b]{trait}[/b]. We don't know yet if your smoke brings peace or war.”"],
			["[i]{name} lowers the spear a little.[/i]", "“You have shared a fire with {village}, so you are not quite a stranger. For big matters, see our Chief.”"],
			["[i]{name} waves and calls the children over to see you.[/i]", "“A friend of {village} is here! Sit, eat. Our Chief will be glad to see you.”"]
		],
		"foreign_chief": [
			["[i]The Chief of {village} sits tall on a pile of bear hides, eyes narrowed, weighing you up.[/i]", "“A leader from beyond the forest... I am {name}. Say what you came for, and don't waste breath on lies.”"],
			["[i]{name} nods, shoulders easing a little.[/i]", "“You are honest enough for a stranger. {village} will hear your offer—trade or words.”"],
			["[i]{name} stands and opens their arms wide.[/i]", "“Friend of {village}! Our fire is your fire. Sit, and let us talk like two tribes of one blood.”"]
		]
	},
	"neolithic": {
		"stranger": [
			["[i]{name} stops pulling weeds and looks at you from under a woven hat.[/i]", "“Oh, someone new? I'm {name}. People say I'm [b]{trait}[/b]. Mind the beds, will you—I've only just sown them.”"],
			["[i]{name} wipes their hands on a woven cloth and smiles faintly.[/i]", "“You again! Come, sit by the hearth. The porridge is nearly done, you can have a taste.”"],
			["[i]{name} waves cheerfully from the middle of the field.[/i]", "“Friend! This year's harvest feels sweeter since you started dropping by. Anything I can help with?”"],
			["[i]{name} sets down a basket and takes both your hands.[/i]", "“My home is your home. My granary, your granary. Just tell me what you need.”"]
		],
		"friend": [
			["[i]{name} straightens the thatch on their hut, glancing at you now and then.[/i]", "“Chief... I'm still learning how to live in one place. But this roof is sturdy enough—thank you.”"],
			["[i]{name} is spinning fibre in front of the house.[/i]", "“Chief. My share of the field is weeded. If there's another task, just say.”"],
			["[i]{name} holds out a handful of glossy grain.[/i]", "“Look, Chief! The grain is plump. Our village will prosper if this keeps up.”"],
			["[i]{name} sets a home-made jar at your feet as a gift.[/i]", "“The first jar that doesn't leak—for you. Whatever you plan for this village, I'm with you.”"]
		],
		"foreign_citizen": [
			["[i]Someone from {village} carefully shuts the wooden fence gate.[/i]", "“What brings you here, traveller? I'm {name}, [b]{trait}[/b]. Our granary is well guarded—forgive me if that sounds rude.”"],
			["[i]{name} opens the gate halfway.[/i]", "“You're the one who once brought good news to {village}, aren't you? Come in. Trade is a matter for our Chief.”"],
			["[i]{name} trots over to greet you with a jar of water.[/i]", "“Welcome back, friend of {village}! Have a drink first. Our Chief will surely want to see you.”"]
		],
		"foreign_chief": [
			["[i]The Chief of {village} watches you from behind the gate fence, harvest staff in hand.[/i]", "“A leader from a far land... I am {name}. Trade if you like, but don't expect us to open our granary just like that.”"],
			["[i]{name} invites you to sit on a wooden bench.[/i]", "“{village} is beginning to trust you. Is there something you'd trade, or would you talk about the future of our two villages?”"],
			["[i]{name} greets you with a garland of wheat.[/i]", "“Friend of {village}! Two villages at peace are a granary that is never empty. Please, what shall we talk about?”"]
		]
	}
}

## Lines shown when the player returns to the main topic menu, per era.
const HUB_PROMPTS := {
	"paleolithic": [
		"“Hm. Anything else to talk about? The fire is still big.”",
		"[i]{name} throws a piece of wood on the fire.[/i] “Go on, I'm listening.”",
		"“If you still want to talk, talk. The night is long.”"
	],
	"neolithic": [
		"“Anything else? No one's in a hurry—the harvest is a long way off.”",
		"[i]{name} stirs the porridge on the hearth.[/i] “What else shall we talk about?”",
		"“Go ahead, go ahead. I can work and chat at the same time.”"
	]
}

## Villager talk about the weather and season, per era: list of [narration, speech] pairs.
const SEASON_LINES := {
	"paleolithic": [
		["[i]{name} looks up, sniffing the wind.[/i]", "“The wind smells of snow. The elders say winter will come early. We must store up hides and meat.”"],
		["[i]{name} points to deer tracks in the damp earth.[/i]", "“The herd is moving to the valley. If we're lucky, we can make a big hunt before the full moon.”"],
		["[i]{name} gazes at the orange sky in the west.[/i]", "“Red sky tonight. A good sign for the hunt, or a sign of the spirits' anger. I'm not sure which yet.”"]
	],
	"neolithic": [
		["[i]{name} touches the soil of the field and squeezes it.[/i]", "“The soil is getting damp. The rains will come soon—the best time to sow the barley.”"],
		["[i]{name} wipes away sweat, looking at the yellowing ears.[/i]", "“Harvest is close. If the weather is kind, our granary could stay full until winter is over.”"],
		["[i]{name} points at grey clouds over the hill.[/i]", "“Those clouds are too dark. Better move the drying fibre and the unfired pots under a roof.”"]
	]
}

## Ancestor stories per era: list of {title, pages, moral}, told in the lore menu.
const LORE := {
	"paleolithic": [
		{
			"title": "How Fire Came",
			"pages": [
				"[i]{name} picks up a piece of charcoal and turns it between their fingers.[/i]",
				"“Long ago, the elders say, the sky grew angry and threw a fang of light at an old tree. The forest burned all night. The brave ones who went near came back with burning branches—and since then we no longer freeze to death.”",
				"“That's why fire belongs to no one. It is a loan from the sky. Guard it, or it will leave.”"
			],
			"moral": "“What it means? The most precious one is not the strongest or the fastest, but the one who keeps watch most faithfully. A fire keeper will go without sleep for the whole tribe.”"
		},
		{
			"title": "The Mammoth Hunt",
			"pages": [
				"[i]{name} spreads both arms as wide as they can.[/i]",
				"“The mammoth stood as tall as three men. One spear could not pierce its hide. But the ancestors drove it to the cliff—a dozen people, shouting as one, torches in hand.”",
				"“Some came home. Some did not. But the tribe ate until the next winter.”"
			],
			"moral": "“From that we learned: alone we are prey, together we are hunters.”"
		},
		{
			"title": "Hands on the Cave Wall",
			"pages": [
				"[i]{name} touches the cave wall with softly trembling fingers.[/i]",
				"“See the hand marks there? Those are the ancestors. They blew ochre from their mouths over their hands, then took their hands away. Only the shadow is left.”",
				"“The elders say that as long as those shadows remain, their spirits watch over us in the dark.”"
			],
			"moral": "“It means we want to be remembered. Not out of pride—but because we want those who come after to know: we were here, and we endured.”"
		},
		{
			"title": "The Long Ice",
			"pages": [
				"[i]{name} pulls their fur cloak tighter, as if the cold were still there.[/i]",
				"“There was one winter when the snow did not melt for months. The deer herds vanished. People began to eat boiled hides.”",
				"“But one elder shared the last stores equally, even with a lost stranger. They all lived until the snow began to thin.”"
			],
			"moral": "“The lesson is simple: those who share in hard times are remembered in good times.”"
		}
	],
	"neolithic": [
		{
			"title": "The First Seed",
			"pages": [
				"[i]{name} opens their palm to show a single small seed.[/i]",
				"“They say a gathering woman dropped a handful of seeds near her dwelling. The next season, that spot was green and full of grain. She thought the spirit of the earth was being kind.”",
				"“From then on she planted on purpose. From that habit the first villages were born.”"
			],
			"moral": "“What it means? Patience. Plant today, eat later. That is the difference between those who chase and those who grow.”"
		},
		{
			"title": "The Jar from River Mud",
			"pages": [
				"[i]{name} raps a clay jar with a knuckle; it gives a deep hollow sound.[/i]",
				"“The first pottery was found by accident. A child shaped river mud into a little bowl and set it near the fire. The next day the bowl was hard as stone.”",
				"“After that the mice no longer ate the grain, and water could be carried far. It was like having two extra hands.”"
			],
			"moral": "“From the jar we learned to store. Whoever knows how to store has no fear of the lean season.”"
		},
		{
			"title": "The Sheep That Wanted to Follow",
			"pages": [
				"[i]{name} chuckles, looking at the pen at the edge of the village.[/i]",
				"“Long ago, a hunter found a lamb all alone and took it home out of pity. The lamb grew up, had lambs of its own, and would not go anywhere without him.”",
				"“People began to do the same. And we no longer had to chase our prey—the prey came home with us.”"
			],
			"moral": "“We look after them, they look after us with milk and wool. Looking after each other—that's the heart of settled life.”"
		},
		{
			"title": "The Great Stone of the Ancestors",
			"pages": [
				"[i]{name} points at the outline of a standing stone on a far hill.[/i]",
				"“Hundreds of people hauled that stone with fibre ropes and wooden rollers, for years. Nobody knows exactly why. Some say to call the rain, some say to remember the dead.”",
				"“What's certain is that no one could have done it alone.”"
			],
			"moral": "“Working together, Chief. Things that look impossible become possible when everyone pulls the rope the same way.”"
		}
	]
}

## Personality lines: entries {keys: [trait words], <era>: line}; the first entry whose keys match the
## villager's trait (lower-cased display text) is used by _trait_line().
const TRAIT_FLAVOR := [
	{"keys": ["friendly", "cheerful", "jolly"],
		"paleolithic": "“I like sharing meat around the fire. Laughing faces make the night feel shorter.”",
		"neolithic": "“I like inviting the neighbours to the hearth when the porridge is ready. A busy house feels like a real home.”"},
	{"keys": ["shy", "quiet", "reserved"],
		"paleolithic": "“I'd rather listen to the wind than to my own voice. That doesn't mean I don't care.”",
		"neolithic": "“I'm calmer working the field alone. Plants don't ask me to talk much.”"},
	{"keys": ["brave", "bold", "tough"],
		"paleolithic": "“I'm the one who usually goes first when claw marks turn up near where we sleep.”",
		"neolithic": "“I'm the one who usually checks the fence when the animals get restless at night.”"},
	{"keys": ["diligent", "worker", "persistent", "tenacious", "hardworking"],
		"paleolithic": "“My hands can't sit idle. There's always a hide to tan or a spearhead to sharpen.”",
		"neolithic": "“I'm in the field before the sun is up. Land that is looked after never lets you down.”"},
	{"keys": ["lazy", "relaxed"],
		"paleolithic": "“Why hurry? Prey comes on its own if we sit patiently by the fire.”",
		"neolithic": "“Plants still grow if we take a little nap, don't they?”"},
	{"keys": ["wise", "clever", "smart", "critical"],
		"paleolithic": "“I watch how smoke rises, how animals move. If you want to live, learn to read the signs.”",
		"neolithic": "“I keep in my head when the rain falls and when the grain ripens. That pattern is worth more than gold.”"},
	{"keys": ["greedy", "stingy", "avaricious"],
		"paleolithic": "“The meat I store keeps my children safe. Don't blame me for counting.”",
		"neolithic": "“A full granary is never too full. I always count again, in case something got lost.”"},
	{"keys": ["fear", "fearful", "wary", "anxious", "timid"],
		"paleolithic": "“I always hear something moving in the bushes. Maybe only the wind—but I'd rather be careful.”",
		"neolithic": "“I like checking the door three times before sleep. Floods, wolves, raiders... who knows?”"},
	{"keys": ["angry", "hot_tempered", "hot-tempered", "harsh", "fierce", "stern"],
		"paleolithic": "“Don't get me wrong, I'm hard because I care. A small mistake can get someone killed.”",
		"neolithic": "“If my voice gets loud, it's because I hate seeing hard work thrown away.”"}
]

# ------------------------------------------------------------------------------
# ---- UI nodes (created in _build_dialogue_ui) ----
# ------------------------------------------------------------------------------
## Root Control of the whole overlay; hidden while no conversation is open.
var _root: Control
## Full-screen dark overlay behind the portrait and card.
var _dim_bg: ColorRect
## Dark-edge vignette texture.
var _vignette: TextureRect
## Control that draws the era scenery (cave paintings, wheat, ...) via _draw_scene.
var _scene_deco: Control
## Soft coloured glow (fire or sun) in one corner.
var _glow: TextureRect
## Drifting embers (paleo) or pollen/leaves (neo).
var _particles: CPUParticles2D
## Container that moves/scales the portrait for the open and "pop" animations.
var _portrait_holder: Control
## Control that draws the frame around the portrait.
var _portrait_deco: Control
## TextureRect showing the current portrait frame of the speaker.
var _portrait_rect: TextureRect
## Small debug-style label at the top left: the composite portrait recipe badge.
var _recipe_lbl: Label
## Banner showing the era name when the conversation opens.
var _era_banner: PanelContainer
## Text of the era banner.
var _era_banner_lbl: Label
## The dialogue card holding the name tab, text and choices.
var _dialogue_box: PanelContainer
## Decoration drawn behind the card contents.
var _deco_back: Control
## Decoration drawn over the card contents.
var _deco_front: Control
## Tab above the card with the speaker's name.
var _name_tab: PanelContainer
## Era icon next to the name.
var _era_icon_lbl: Label
## Speaker's name.
var _name_lbl: Label
## Speaker's trait line.
var _trait_lbl: Label
## Text of the relationship line ("Relation <value> · <status>").
var _rel_lbl: Label
## Relationship bar (0..100).
var _rel_bar: ProgressBar
## Rich text with the typewriter text of the current page.
var _dialogue_text: RichTextLabel
## Blinking marker shown when the player can advance to the next page.
var _next_indicator: Label
## Column holding the choice buttons.
var _choices_vbox: VBoxContainer
## Key hint line (advance, choose, close).
var _hint_lbl: Label
## Plays the talking blip.
var _blip_player: AudioStreamPlayer

## Theme table built by _build_themes(): era key -> colours and style values.
var _themes: Dictionary = {}
## The theme of the current era (an entry of _themes).
var _theme: Dictionary = {}
## Current era key (ERA_PALEO or ERA_NEO).
var _era: String = ERA_PALEO
## StyleBoxFlat of the dialogue card, rebuilt by _apply_era_theme.
var _box_style: StyleBoxFlat
## Generated blip sounds, by voice type (see _build_blip_streams).
var _blip_streams: Dictionary = {}

# ------------------------------------------------------------------------------
# ---- Conversation state ----
# ------------------------------------------------------------------------------
## The villager being talked to (null when closed).
var _current_npc: Node2D = null
## Name of the expression shown on the portrait ("neutral" by default).
var _current_expression: String = "neutral"
## Cached NPCPortraitGenerator autoload (see _get_portrait_gen).
var _portrait_gen_cache: Node = null

## Pages (BBCode strings) of the node being shown.
var _pages: Array = []
## Index of the page now typing/shown.
var _page_idx: int = 0
## Choices of the current node, built into buttons after the last page.
var _pending_choices: Array = []
## The current page without BBCode tags (for counting typed letters).
var _plain_text: String = ""
## Float count of letters already revealed by the typewriter.
var _visible_chars: float = 0.0
## Whole letters shown last frame (to play one blip per new letter).
var _last_count: int = 0
## Seconds left of the pause after punctuation.
var _pause_t: float = 0.0
## True while the typewriter is still revealing the page.
var _is_typing: bool = false
## The choice buttons now on screen.
var _choice_buttons: Array[Button] = []
## Index of the keyboard-highlighted choice.
var _selected_choice_idx: int = 0
## Engine time (ms) before which choice input is ignored (stops an accidental click-through).
var _choice_ready_ms: int = 0

## Once-per-conversation flags (praise, rest, alliance, duty asked, conflict...); cleared when a conversation opens.
var _flags: Dictionary = {}
## Index of the ancestor story being told (-1 = none).
var _lore_idx: int = -1
## Menu node ids visited, for the Back choice.
var _nav_stack: Array = []
## Turn counter of the social acts made in this conversation (keys the reply RNG).
var _social_turn: int = 0
## Index into social.json "tones" the player speaks in; it stays between conversations.
var _tone: int = 0
## How the last social act was answered: act, response, probabilities, drives, affection
## change. For probes and a developer debug panel; never shown to the player.
var last_social_trace: Dictionary = {}
## Person key -> the lexeme ids they said lately, so they do not repeat a word at once
## (DIALOGUE_SYSTEM.md 10.7). Kept for the play session only.
var _recent_words: Dictionary = {}
## Id of the menu node shown now ("hub" is the main topic menu).
var _current_node_id: String = "hub"
## Prompt text of the current menu node.
var _menu_text: String = ""
## Label showing the menu title.
var _menu_title: Label
## True while the close animation plays.
var _closing: bool = false
## Blip pitch multiplier of the current speaker (1.25 for women, 0.9 for men).
var _voice_pitch: float = 1.0

## Running time (s) for the breathing/idle animations.
var _anim_time: float = 0.0
## 0..1 how much the portrait is "talking" right now (eases up while typing).
var _talk: float = 0.0
## Portrait frames: the mouth follows the typed letters (vowels open it wider), eyes blink
## at random. The frame shown is always one the generator already has built.
## Seconds the mouth stays on one frame while talking.
const MOUTH_STEP_SEC: float = 0.09
## Seconds a blink lasts.
const BLINK_TIME: float = 0.13
## Shortest wait (s) between blinks.
const BLINK_GAP_MIN: float = 2.8
## Longest wait (s) between blinks.
const BLINK_GAP_MAX: float = 6.0
## Letters that open the mouth wider while typing.
const VOWELS: String = "aiueoAIUEOéèàâ"
## Mouth frame shown now ("" = closed).
var _mouth_variant: String = ""
## Seconds until the mouth frame may change.
var _mouth_t: float = 0.0
## Seconds left of the current blink (0 = eyes open).
var _blink_left: float = 0.0
## Seconds until the next blink.
var _blink_cd: float = 3.5
## Key of the portrait frame last applied (to skip redundant texture changes).
var _frame_key: String = ""
## 0..1 "pop" impulse that scales the portrait when the expression changes.
var _punch: float = 0.0
## Tween of the open animation.
var _open_tween: Tween
## Tween of the close animation.
var _close_tween: Tween
## Tween of the era banner fade.
var _banner_tween: Tween

# ==============================================================================
# LIFECYCLE
# ==============================================================================
## Builds the whole overlay UI and blip sounds (hidden), then listens to GameManager: a talk request opens the
## conversation, an interruption closes it, era-change signals (if any) retheme it, and a viewport resize re-lays the scene.
func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_themes = _build_themes()
	_theme = _themes[ERA_PALEO]
	_build_dialogue_ui()
	_build_blip_streams()
	_root.visible = false

	if GameManager.has_signal("npc_interaction_requested"):
		GameManager.npc_interaction_requested.connect(_open_dialogue_for_npc)
	if GameManager.has_signal("conversation_interrupted"):
		GameManager.conversation_interrupted.connect(_on_conversation_interrupted)
	for sig in ["era_changed", "age_changed"]:
		if GameManager.has_signal(sig):
			GameManager.connect(sig, Callable(self, "_on_era_signal"))
	get_viewport().size_changed.connect(_layout_scene)

## Re-applies the era theme when GameManager reports an era change while the overlay is open.
func _on_era_signal(_a = null, _b = null) -> void:
	if _root.visible:
		_apply_era_theme(_detect_era())

# ==============================================================================
# ERA & THEME
# ==============================================================================
## The era key for the theme: reads the first era-like property GameManager has (current_era, era, ...).
func _detect_era() -> String:
	for prop in ["current_era", "era", "current_age", "era_name", "current_epoch"]:
		var v: Variant = GameManager.get(prop)
		if v != null:
			return _normalize_era(v)
	return ERA_PALEO

## Maps an era given as number or text ("neo", "bronze_age"...) to ERA_PALEO or ERA_NEO.
func _normalize_era(v: Variant) -> String:
	if v is int or v is float:
		return ERA_PALEO if int(v) <= 0 else ERA_NEO
	var s: String = str(v).to_lower()
	if "neo" in s:
		return ERA_NEO
	if "paleo" in s or "palaeo" in s or "meso" in s:
		return ERA_PALEO
	for k in ["mega", "bronze", "iron", "metal"]:
		if k in s:
			return ERA_NEO
	return ERA_PALEO

## The visual theme table: era key -> colours, label, particle speed, corner radii and border width.
func _build_themes() -> Dictionary:
	return {
		ERA_PALEO: {
			"label": "OLD STONE AGE  ·  Paleolithic",
			"icon": "",
			"dim": Color(0.035, 0.02, 0.015, 0.58),
			"glow": Color(1.0, 0.42, 0.10, 0.30),
			"bg": Color("#231a15"),
			"border": Color("#8f6b47"),
			"accent": Color("#fb923c"),
			"text": Color("#f3e6d3"),
			"name_text": Color("#ffd9a0"),
			"trait_text": Color("#d6b894"),
			"tab_bg": Color("#3a2c22"),
			"choice_bg": Color(0.19, 0.14, 0.105, 0.95),
			"choice_edge": Color("#b9854d"),
			"choice_hover": Color("#a1301a"),
			"rel_fill": Color("#e2572b"),
			"rel_bg": Color("#150f0c"),
			"particle": Color(1.0, 0.62, 0.22, 0.95),
			"speed": 38.0,
			"radius": [3, 14, 5, 12],
			"border_w": 5
		},
		ERA_NEO: {
			"label": "NEW STONE AGE  ·  Neolithic",
			"icon": "",
			"dim": Color(0.04, 0.07, 0.03, 0.40),
			"glow": Color(1.0, 0.88, 0.45, 0.22),
			"bg": Color("#1f2a1c"),
			"border": Color("#d8b45a"),
			"accent": Color("#facc15"),
			"text": Color("#fbf6e4"),
			"name_text": Color("#fde68a"),
			"trait_text": Color("#bfd49a"),
			"tab_bg": Color("#33452a"),
			"choice_bg": Color(0.13, 0.19, 0.12, 0.94),
			"choice_edge": Color("#c9a24a"),
			"choice_hover": Color("#4d7c0f"),
			"rel_fill": Color("#a3c64b"),
			"rel_bg": Color("#121a10"),
			"particle": Color(0.84, 0.92, 0.45, 0.9),
			"speed": 46.0,
			"radius": [16, 16, 16, 16],
			"border_w": 5
		}
	}

## Colour (or value) [param key] of the current theme; white when missing.
func _c(key: String) -> Color:
	return _theme.get(key, Color.WHITE)

## [param paleo] in the paleolithic era, otherwise [param neo].
func _pick(paleo: Variant, neo: Variant) -> Variant:
	return paleo if _era == ERA_PALEO else neo

## Restyles the whole overlay (card, name tab, relationship bar, banner, glow, particles) for [param era].
func _apply_era_theme(era: String) -> void:
	_era = era
	_theme = _themes.get(era, _themes[ERA_PALEO])

	_dim_bg.color = _c("dim")

	# Dialogue card style
	_box_style = StyleBoxFlat.new()
	_box_style.bg_color = _c("bg")
	_box_style.border_color = _c("border")
	_box_style.set_border_width_all(int(_theme["border_w"]))
	var rr: Array = _theme["radius"]
	_box_style.corner_radius_top_left = int(rr[0])
	_box_style.corner_radius_top_right = int(rr[1])
	_box_style.corner_radius_bottom_right = int(rr[2])
	_box_style.corner_radius_bottom_left = int(rr[3])
	var sh: Color = _c("accent")
	sh.a = 0.26
	_box_style.shadow_color = sh
	_box_style.shadow_size = 12
	_box_style.content_margin_left = 26
	_box_style.content_margin_right = 60
	_box_style.content_margin_top = 16
	_box_style.content_margin_bottom = 10
	_dialogue_box.add_theme_stylebox_override("panel", _box_style)
	_dialogue_text.add_theme_color_override("default_color", _c("text"))

	# Nameplate
	var tab_style := StyleBoxFlat.new()
	tab_style.bg_color = _c("tab_bg")
	tab_style.border_color = _c("border")
	tab_style.set_border_width_all(3)
	tab_style.corner_radius_top_left = int(rr[0])
	tab_style.corner_radius_top_right = int(rr[1])
	tab_style.corner_radius_bottom_left = 4
	tab_style.corner_radius_bottom_right = 4
	tab_style.content_margin_left = 14
	tab_style.content_margin_right = 14
	tab_style.content_margin_top = 4
	tab_style.content_margin_bottom = 4
	_name_tab.add_theme_stylebox_override("panel", tab_style)
	_name_lbl.add_theme_color_override("font_color", _c("name_text"))
	_trait_lbl.add_theme_color_override("font_color", _c("trait_text"))
	_era_icon_lbl.text = str(_theme["icon"])

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = _c("rel_bg")
	bar_bg.set_corner_radius_all(5)
	bar_bg.border_color = _c("border")
	bar_bg.set_border_width_all(1)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = _c("rel_fill")
	bar_fill.set_corner_radius_all(5)
	_rel_bar.add_theme_stylebox_override("background", bar_bg)
	_rel_bar.add_theme_stylebox_override("fill", bar_fill)

	# Era banner style
	var bn := StyleBoxFlat.new()
	bn.bg_color = _c("tab_bg")
	bn.border_color = _c("accent")
	bn.set_border_width_all(2)
	bn.set_corner_radius_all(int(rr[1]))
	bn.content_margin_left = 22
	bn.content_margin_right = 22
	bn.content_margin_top = 5
	bn.content_margin_bottom = 5
	_era_banner.add_theme_stylebox_override("panel", bn)
	_era_banner_lbl.text = str(_theme["label"])
	_era_banner_lbl.add_theme_color_override("font_color", _c("name_text"))

	_recipe_lbl.add_theme_color_override("font_color", _c("name_text"))
	_hint_lbl.add_theme_color_override("font_color", Color(_c("accent"), 0.75))
	_next_indicator.add_theme_color_override("font_color", _c("accent"))
	_menu_title.add_theme_color_override("font_color", _c("name_text"))

	_glow.modulate = _c("glow")
	_particles.color = _c("particle")
	_layout_scene()
	_configure_particles()

## Positions the glow and the particle emitter for the current era and screen size.
func _layout_scene() -> void:
	if _glow == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if _era == ERA_PALEO:
		_glow.position = Vector2(-160.0, vp.y - 640.0)
		_glow.size = Vector2(820.0, 820.0)
	else:
		_glow.position = Vector2(vp.x - 620.0, -380.0)
		_glow.size = Vector2(860.0, 860.0)
	if _particles:
		_particles.position = Vector2(vp.x * 0.5, vp.y + 6.0) if _era == ERA_PALEO else Vector2(vp.x * 0.5, -8.0)
		_particles.emission_rect_extents = Vector2(vp.x * 0.5, 4.0)

## Sets up the drifting particles: rising embers (paleo) or falling pollen and leaves (neo), then restarts them.
func _configure_particles() -> void:
	var p := _particles
	p.local_coords = false
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.amount = 46
	p.preprocess = 4.0
	if _era == ERA_PALEO:   # embers rise
		p.lifetime = 5.5
		p.direction = Vector2(0.25, -1.0)
		p.spread = 22.0
		p.gravity = Vector2(6.0, -14.0)
		p.initial_velocity_min = 24.0
		p.initial_velocity_max = 70.0
		p.scale_amount_min = 1.2
		p.scale_amount_max = 3.2
		p.angular_velocity_min = -60.0
		p.angular_velocity_max = 60.0
	else:                   # pollen and leaves drift down
		p.lifetime = 8.0
		p.direction = Vector2(-0.5, 1.0)
		p.spread = 30.0
		p.gravity = Vector2(-6.0, 10.0)
		p.initial_velocity_min = 14.0
		p.initial_velocity_max = 40.0
		p.scale_amount_min = 1.8
		p.scale_amount_max = 4.0
		p.angular_velocity_min = -120.0
		p.angular_velocity_max = 120.0
	_layout_scene()
	p.emitting = true
	p.restart()

# ==============================================================================
# BUILD UI
# ==============================================================================
## A radial gradient texture: a vignette (clear centre, dark edge) when [param inverted], else a glow (bright
## centre, clear edge).
func _make_radial(inverted: bool) -> GradientTexture2D:
	var g := Gradient.new()
	if inverted:   # vignette: clear centre, dark edge
		g.offsets = PackedFloat32Array([0.45, 1.0])
		g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.78)])
	else:          # light: bright centre, clear edge
		g.offsets = PackedFloat32Array([0.0, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	return gt

## Creates every UI node of the overlay in code (portrait on the left, choices on the right, dialogue card with
## name tab at the bottom, era banner at the top, blip player) and stores them in the _ vars above.
func _build_dialogue_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# ---- Background: dimmer, vignette, scene decoration, glow, particles ----
	_dim_bg = ColorRect.new()
	_dim_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim_bg.color = Color(0.05, 0.04, 0.03, 0.4)
	_dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim_bg.gui_input.connect(_on_dialogue_box_gui_input)
	_root.add_child(_dim_bg)

	_vignette = TextureRect.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.texture = _make_radial(true)
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_vignette)

	_scene_deco = Control.new()
	_scene_deco.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scene_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene_deco.draw.connect(_draw_scene)
	_root.add_child(_scene_deco)

	_glow = TextureRect.new()
	_glow.texture = _make_radial(false)
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_glow)

	_particles = CPUParticles2D.new()
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	_particles.color_ramp = ramp
	_root.add_child(_particles)

	# ---- NPC portrait (left) ----
	_portrait_holder = Control.new()
	_portrait_holder.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_portrait_holder.offset_left = PORTRAIT_L
	_portrait_holder.offset_top = PORTRAIT_TOP
	_portrait_holder.offset_right = PORTRAIT_R
	_portrait_holder.offset_bottom = PORTRAIT_BOTTOM
	_portrait_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_portrait_holder)

	_portrait_deco = Control.new()
	_portrait_deco.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_deco.draw.connect(_draw_portrait_frame)
	_portrait_holder.add_child(_portrait_deco)

	_portrait_rect = TextureRect.new()
	_portrait_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# Story 012: the organic portrait is a painted illustration; smooth filtering keeps it
	# from turning blocky when the frame scales it.
	_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_holder.add_child(_portrait_rect)

	_recipe_lbl = Label.new()
	_recipe_lbl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_recipe_lbl.offset_left = 12
	_recipe_lbl.offset_top = 2
	_recipe_lbl.add_theme_font_size_override("font_size", 10)
	_recipe_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	_recipe_lbl.add_theme_constant_override("outline_size", 3)
	_root.add_child(_recipe_lbl)

	# ---- Choices (right) ----
	_choices_vbox = VBoxContainer.new()
	_choices_vbox.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_choices_vbox.offset_left = -392
	_choices_vbox.offset_top = -520
	_choices_vbox.offset_right = -24
	_choices_vbox.offset_bottom = -160
	_choices_vbox.alignment = BoxContainer.ALIGNMENT_END
	_choices_vbox.add_theme_constant_override("separation", 4)
	_root.add_child(_choices_vbox)

	_menu_title = Label.new()
	_menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_menu_title.add_theme_font_size_override("font_size", 13)
	_menu_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_menu_title.add_theme_constant_override("outline_size", 4)
	_menu_title.visible = false
	_menu_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choices_vbox.add_child(_menu_title)

	# ---- Dialogue card ----
	_dialogue_box = PanelContainer.new()
	_dialogue_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dialogue_box.offset_left = 24
	_dialogue_box.offset_right = -24
	_dialogue_box.offset_top = BOX_TOP
	_dialogue_box.offset_bottom = BOX_BOTTOM
	_dialogue_box.gui_input.connect(_on_dialogue_box_gui_input)
	_root.add_child(_dialogue_box)

	_deco_back = Control.new()
	_deco_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deco_back.draw.connect(_draw_box_back)
	_dialogue_box.add_child(_deco_back)

	var text_margin := MarginContainer.new()
	text_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialogue_box.add_child(text_margin)

	_dialogue_text = RichTextLabel.new()
	_dialogue_text.bbcode_enabled = true
	_dialogue_text.fit_content = false
	_dialogue_text.scroll_active = false
	_dialogue_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialogue_text.add_theme_font_size_override("normal_font_size", 17)
	_dialogue_text.add_theme_font_size_override("bold_font_size", 17)
	_dialogue_text.add_theme_font_size_override("italics_font_size", 16)
	text_margin.add_child(_dialogue_text)

	_deco_front = Control.new()
	_deco_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_deco_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deco_front.draw.connect(_draw_box_front)
	_root.add_child(_deco_front)

	_next_indicator = Label.new()
	_next_indicator.text = "▼"
	_next_indicator.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_next_indicator.offset_left = -64
	_next_indicator.offset_top = -52
	_next_indicator.offset_right = -44
	_next_indicator.offset_bottom = -30
	_next_indicator.add_theme_font_size_override("font_size", 17)
	_root.add_child(_next_indicator)

	_hint_lbl = Label.new()
	_hint_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_lbl.offset_left = 30
	_hint_lbl.offset_right = -30
	_hint_lbl.offset_top = -20
	_hint_lbl.offset_bottom = -4
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_lbl.add_theme_font_size_override("font_size", 11)
	_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint_lbl)

	# ---- Nameplate ----
	_name_tab = PanelContainer.new()
	_name_tab.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_name_tab.offset_left = 30
	_name_tab.offset_top = -190
	_name_tab.offset_right = 540
	_name_tab.offset_bottom = -150
	_root.add_child(_name_tab)

	var tab_hbox := HBoxContainer.new()
	tab_hbox.add_theme_constant_override("separation", 8)
	_name_tab.add_child(tab_hbox)

	_era_icon_lbl = Label.new()
	_era_icon_lbl.add_theme_font_size_override("font_size", 16)
	tab_hbox.add_child(_era_icon_lbl)

	_name_lbl = Label.new()
	_name_lbl.add_theme_font_size_override("font_size", 16)
	tab_hbox.add_child(_name_lbl)

	_trait_lbl = Label.new()
	_trait_lbl.add_theme_font_size_override("font_size", 12)
	tab_hbox.add_child(_trait_lbl)

	_rel_lbl = Label.new()
	_rel_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rel_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rel_lbl.add_theme_font_size_override("font_size", 12)
	_rel_lbl.add_theme_color_override("font_color", Color("#fda4af"))
	tab_hbox.add_child(_rel_lbl)

	_rel_bar = ProgressBar.new()
	_rel_bar.min_value = 0
	_rel_bar.max_value = 100
	_rel_bar.show_percentage = false
	_rel_bar.custom_minimum_size = Vector2(64, 10)
	_rel_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tab_hbox.add_child(_rel_bar)

	# ---- Era banner (top centre) ----
	_era_banner = PanelContainer.new()
	_era_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_era_banner.offset_left = -165
	_era_banner.offset_right = 165
	_era_banner.offset_top = 16
	_era_banner.offset_bottom = 52
	_era_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_era_banner)

	_era_banner_lbl = Label.new()
	_era_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_era_banner_lbl.add_theme_font_size_override("font_size", 14)
	_era_banner.add_child(_era_banner_lbl)

	# ---- Audio blip ----
	_blip_player = AudioStreamPlayer.new()
	_blip_player.volume_db = -17.0
	add_child(_blip_player)

	_apply_era_theme(ERA_PALEO)

# ==============================================================================
# PROCEDURAL AUDIO
# ==============================================================================
## Builds a short mono 16-bit tone [param dur] seconds long at [param freq] Hz (square wave when [param square],
## else a soft sine) with a fading envelope; used as the talking blip.
func _make_blip(freq: float, dur: float, square: bool) -> AudioStreamWAV:
	var rate: int = 22050
	var n: int = int(float(rate) * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var env: float = 1.0 - float(i) / float(n)
		var ph: float = TAU * freq * float(i) / float(rate)
		var s: float = (signf(sin(ph)) * 0.45) if square else (sin(ph) * 0.55 + sin(ph * 2.0) * 0.12)
		data.encode_s16(i * 2, int(clampf(s * env * 0.6, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w

## Creates the blip of each era (low square for paleo, higher soft tone for neo).
func _build_blip_streams() -> void:
	_blip_streams[ERA_PALEO] = _make_blip(150.0, 0.05, true)
	_blip_streams[ERA_NEO] = _make_blip(260.0, 0.05, false)

## Plays the era's blip at [param pitch] (slightly randomised); does nothing when blips are off.
func _play_blip(pitch: float = 1.0) -> void:
	if not ENABLE_BLIP or _blip_player == null:
		return
	var st: Variant = _blip_streams.get(_era, null)
	if st == null:
		return
	_blip_player.stream = st
	_blip_player.pitch_scale = pitch * randf_range(0.92, 1.1)
	_blip_player.play()

# ==============================================================================
# DECORATION DRAWING (all procedural)
# ==============================================================================
## Cheap deterministic pseudo-random 0..1 from integer [param i] (stable decoration shapes).
func _hash(i: int) -> float:
	return fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)

## Polygon points of an ellipse at [param center] with [param radii], rotated by [param rot], using [param n] points.
func _ellipse_pts(center: Vector2, radii: Vector2, rot: float = 0.0, n: int = 22) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y).rotated(rot))
	return pts

## Draws a filled ellipse on canvas item [param c].
func _fill_ellipse(c: CanvasItem, center: Vector2, radii: Vector2, col: Color, rot: float = 0.0) -> void:
	c.draw_colored_polygon(_ellipse_pts(center, radii, rot), col)

## Draws the era scenery on _scene_deco every frame: cave stalactites (paleo) or sun rays (neo).
func _draw_scene() -> void:
	var sz: Vector2 = _scene_deco.size
	var t: float = _anim_time
	if _era == ERA_PALEO:
		# Cave stalactites hang from the ceiling
		var col := Color(0.035, 0.025, 0.02, 0.78)
		var x: float = -20.0
		var i: int = 0
		while x < sz.x + 40.0:
			var h: float = 36.0 + 90.0 * _hash(i + 3)
			var w: float = 44.0 + 44.0 * _hash(i + 11)
			var tip_x: float = x + w * 0.5 + (_hash(i) - 0.5) * 10.0
			_scene_deco.draw_colored_polygon(PackedVector2Array([Vector2(x, -2), Vector2(x + w, -2), Vector2(tip_x, h)]), col)
			x += w * 0.78
			i += 1
	else:
		# Sun and slowly swaying light rays
		var origin := Vector2(sz.x * 0.86, -60.0)
		for k in range(6):
			var a: float = PI * 0.5 + 0.18 + float(k) * 0.16 + sin(t * 0.35 + float(k)) * 0.025
			var dir := Vector2(cos(a), sin(a))
			var perp := Vector2(-dir.y, dir.x)
			var ln: float = sz.y * 1.5
			var w2: float = 40.0 + 12.0 * float(k)
			var col2 := Color(1.0, 0.92, 0.55, 0.035 + 0.02 * sin(t * 0.9 + float(k) * 1.7))
			_scene_deco.draw_colored_polygon(PackedVector2Array([origin, origin + dir * ln + perp * w2, origin + dir * ln - perp * w2]), col2)
		_scene_deco.draw_circle(Vector2(sz.x * 0.86, 10.0), 52.0, Color(1.0, 0.9, 0.5, 0.10))
		_scene_deco.draw_circle(Vector2(sz.x * 0.86, 10.0), 34.0, Color(1.0, 0.92, 0.55, 0.14))

## Draws the frame around the portrait every frame: a cave mouth with a flickering fire (paleo) or a wreath of
## leaves and wheat (neo), over a ground shadow.
func _draw_portrait_frame() -> void:
	var c: Control = _portrait_deco
	var sz: Vector2 = c.size
	var t: float = _anim_time
	var cx: float = sz.x * 0.5
	# Ground shadow
	_fill_ellipse(c, Vector2(cx, sz.y - 12.0), Vector2(sz.x * 0.30, 10.0), Color(0, 0, 0, 0.40))

	if _era == ERA_PALEO:
		# Cave-mouth arch and flickering campfire
		var center := Vector2(cx, sz.y * 0.46)
		var r: float = sz.x * 0.46
		var pts := PackedVector2Array()
		for i in range(31):
			var a: float = PI + PI * float(i) / 30.0
			pts.append(center + Vector2(cos(a) * r, sin(a) * r))
		pts.append(Vector2(cx + r, sz.y - 8.0))
		pts.append(Vector2(cx - r, sz.y - 8.0))
		c.draw_colored_polygon(pts, Color(0.055, 0.035, 0.028, 0.80))
		var flick: float = 0.65 + 0.20 * sin(t * 9.0) + 0.10 * sin(t * 15.3 + 1.1)
		for k in range(6):
			var rad: float = 30.0 + 26.0 * float(k)
			c.draw_circle(Vector2(cx, sz.y - 28.0), rad, Color(1.0, 0.45, 0.12, 0.045 * flick * (1.0 - float(k) * 0.12)))
		# Stones along the arch
		for i in range(26):
			var a2: float = PI + PI * float(i) / 25.0
			var pos: Vector2 = center + Vector2(cos(a2), sin(a2)) * (r + 2.0)
			var rad2: float = 5.0 + 4.0 * _hash(i + 5)
			var sh: float = 0.30 + 0.35 * _hash(i + 21)
			c.draw_circle(pos, rad2, Color(0.32 + sh * 0.3, 0.26 + sh * 0.24, 0.20 + sh * 0.18))
		# Two small fires at the foot of the arch
		for side in [-1.0, 1.0]:
			var fx: float = cx + side * (r - 14.0)
			var fh: float = 14.0 + 5.0 * sin(t * 11.0 + side)
			c.draw_colored_polygon(PackedVector2Array([Vector2(fx - 6, sz.y - 10), Vector2(fx + 6, sz.y - 10), Vector2(fx + sin(t * 8.0 + side) * 3.0, sz.y - 10 - fh)]), Color(1.0, 0.6, 0.15, 0.85))
	else:
		# Slowly turning wreath of leaves and wheat
		var center2 := Vector2(cx, sz.y * 0.48)
		var r2: float = sz.x * 0.42
		c.draw_circle(center2, r2, Color(0.20, 0.33, 0.16, 0.55))
		c.draw_circle(center2, r2 * 0.80, Color(1.0, 0.95, 0.70, 0.07))
		c.draw_arc(center2, r2, 0.0, TAU, 72, Color("#d8b45a"), 5.0, true)
		for i in range(20):
			var a3: float = TAU * float(i) / 20.0 + t * 0.15
			var pos2: Vector2 = center2 + Vector2(cos(a3), sin(a3)) * (r2 + 3.0)
			var col: Color = Color(0.45, 0.68, 0.22, 0.95) if i % 2 == 0 else Color(0.90, 0.72, 0.30, 0.95)
			_fill_ellipse(c, pos2, Vector2(12.0, 4.5), col, a3 + PI * 0.5 * (1.0 if i % 2 == 0 else 0.0) + 0.5)

## Draws decoration behind the dialogue card contents (ochre cave paintings or woven patterns).
func _draw_box_back() -> void:
	var c: Control = _deco_back
	var sz: Vector2 = c.size
	var t: float = _anim_time
	if _era == ERA_PALEO:
		var ochre := Color(0.85, 0.38, 0.20, 0.12)
		var hand := Color(0.92, 0.64, 0.36, 0.12)
		var bx: float = sz.x - 250.0
		var by: float = sz.y * 0.60
		_draw_bison(c, Vector2(bx, by), 0.9, ochre, t)
		_draw_hunter(c, Vector2(bx - 130.0, by + 8.0), ochre, t)
		_draw_hand(c, Vector2(sz.x - 62.0, sz.y * 0.30), 0.8, hand, -0.2)
		_draw_hand(c, Vector2(sz.x - 400.0, sz.y * 0.26), 0.65, hand, 0.35)
	else:
		var col := Color(0.98, 0.80, 0.35, 0.10)
		for band in range(2):
			var y0: float = sz.y - 12.0 - float(band) * 10.0
			var pts := PackedVector2Array()
			var x: float = 0.0
			var up: bool = (band == 1)
			while x <= sz.x:
				pts.append(Vector2(x, y0 + (0.0 if up else 7.0)))
				x += 12.0
				up = not up
			c.draw_polyline(pts, col, 2.0)
		# Slowly turning spiral
		var sp := PackedVector2Array()
		var ctr := Vector2(sz.x - 90.0, sz.y * 0.5)
		var th: float = 0.0
		while th < TAU * 3.0:
			var rr: float = 3.0 + th * 3.4
			sp.append(ctr + Vector2(cos(th + t * 0.25), sin(th + t * 0.25)) * rr)
			th += 0.3
		c.draw_polyline(sp, col, 2.0)
		# Small sun with rays
		var sun := Vector2(sz.x - 330.0, sz.y * 0.32)
		c.draw_arc(sun, 14.0, 0.0, TAU, 24, col, 2.0)
		for k in range(10):
			var a: float = TAU * float(k) / 10.0 + t * 0.2
			c.draw_line(sun + Vector2(cos(a), sin(a)) * 20.0, sun + Vector2(cos(a), sin(a)) * 30.0, col, 2.0)

## Draws a cave-painting handprint at [param p], scaled by [param s], rotated by [param rot].
func _draw_hand(c: CanvasItem, p: Vector2, s: float, col: Color, rot: float) -> void:
	c.draw_circle(p, 12.0 * s, col)
	var angs: Array = [-160.0, -115.0, -90.0, -65.0, -30.0]
	var lens: Array = [16.0, 22.0, 25.0, 22.0, 17.0]
	for k in range(5):
		var dir := Vector2.from_angle(deg_to_rad(float(angs[k]))).rotated(rot)
		var tip: Vector2 = p + dir * float(lens[k]) * s * 1.35
		c.draw_line(p + dir * 6.0 * s, tip, col, 5.0 * s)
		c.draw_circle(tip, 2.6 * s, col)

## Draws a cave-painting bison at [param p] (scale [param s]); [param t] animates it.
func _draw_bison(c: CanvasItem, p: Vector2, s: float, col: Color, t: float) -> void:
	_fill_ellipse(c, p, Vector2(46, 24) * s, col)
	_fill_ellipse(c, p + Vector2(-16, -14) * s, Vector2(26, 22) * s, col)
	_fill_ellipse(c, p + Vector2(50, 6) * s, Vector2(16, 13) * s, col)
	c.draw_arc(p + Vector2(56, -6) * s, 9.0 * s, -PI * 0.9, -PI * 0.1, 8, col, 3.0)
	var xs: Array = [-30.0, -14.0, 18.0, 34.0]
	for i in range(4):
		var ph: float = sin(t * 3.0 + float(i) * 1.6) * 7.0
		c.draw_line(p + Vector2(float(xs[i]), 18.0) * s, p + Vector2(float(xs[i]) + ph, 44.0) * s, col, 6.0 * s)
	c.draw_line(p + Vector2(-46, -4) * s, p + Vector2(-60.0, 8.0 + sin(t * 5.0) * 4.0) * s, col, 3.0)

## Draws a cave-painting hunter figure at [param p]; [param t] animates it.
func _draw_hunter(c: CanvasItem, p: Vector2, col: Color, t: float) -> void:
	var s: float = 1.2
	c.draw_circle(p + Vector2(0, -30) * s, 5.0 * s, col)
	c.draw_line(p + Vector2(0, -24) * s, p, col, 3.0)
	c.draw_line(p + Vector2(0, -18) * s, p + Vector2(18, -26) * s, col, 3.0)
	c.draw_line(p + Vector2(4, -28) * s, p + Vector2(50, -42) * s, col, 2.0)
	var sw: float = sin(t * 6.0) * 6.0
	c.draw_line(p, p + Vector2(-8.0 + sw, 18) * s, col, 3.0)
	c.draw_line(p, p + Vector2(10.0 - sw, 18) * s, col, 3.0)

## Draws a bone between points [param a] and [param b].
func _draw_bone(c: CanvasItem, a: Vector2, b: Vector2, col: Color) -> void:
	c.draw_line(a, b, col, 5.0)
	var perp: Vector2 = (b - a).normalized().rotated(PI * 0.5) * 3.2
	for e in [a, b]:
		c.draw_circle(e + perp, 4.0, col)
		c.draw_circle(e - perp, 4.0, col)

## Draws a wheat stalk from [param base] at angle [param ang], length [param ln].
func _draw_wheat(c: CanvasItem, base: Vector2, ang: float, ln: float, col: Color) -> void:
	var dir := Vector2.from_angle(ang)
	var tip: Vector2 = base + dir * ln
	c.draw_line(base, tip, Color(0.55, 0.62, 0.25), 2.5)
	var perp := Vector2(-dir.y, dir.x)
	for k in range(6):
		var f: float = 0.42 + 0.10 * float(k)
		var pos: Vector2 = base + dir * ln * f
		_fill_ellipse(c, pos + perp * 4.5, Vector2(7.5, 3.0), col, ang - 0.6)
		_fill_ellipse(c, pos - perp * 4.5, Vector2(7.5, 3.0), col, ang + 0.6)
	_fill_ellipse(c, tip, Vector2(7.0, 3.0), col, ang)

## Draws decoration over the card (edge ornaments: tooth/bone border for paleo, woven or wheat border for neo).
func _draw_box_front() -> void:
	if _dialogue_box == null:
		return
	var c: Control = _deco_front
	var r: Rect2 = _dialogue_box.get_rect()
	var top: float = r.position.y
	var t: float = _anim_time
	if _era == ERA_PALEO:
		var n: int = int(r.size.x / 20.0)
		for i in range(n):
			var x: float = r.position.x + 14.0 + float(i) * 20.0 + (_hash(i) - 0.5) * 6.0
			var rad: float = 3.0 + 3.5 * _hash(i + 40)
			var sh: float = 0.35 + 0.35 * _hash(i + 7)
			var col := Color(0.45 + 0.25 * sh, 0.36 + 0.20 * sh, 0.28 + 0.15 * sh)
			c.draw_circle(Vector2(x, top + (_hash(i + 80) - 0.5) * 3.0), rad, col)
			c.draw_circle(Vector2(x, r.end.y + (_hash(i + 90) - 0.5) * 3.0), rad * 0.8, col)
		var bone := Color("#e8dcc0")
		_draw_bone(c, r.position + Vector2(-4, -4), r.position + Vector2(24, 24), bone)
		_draw_bone(c, Vector2(r.end.x + 4, r.position.y - 4), Vector2(r.end.x - 24, r.position.y + 24), bone)
		_draw_bone(c, Vector2(r.position.x - 4, r.end.y + 4), Vector2(r.position.x + 24, r.end.y - 24), bone)
		_draw_bone(c, r.end + Vector2(4, 4), r.end - Vector2(24, 24), bone)
	else:
		var band := Rect2(r.position.x + 18.0, top - 5.0, r.size.x - 36.0, 10.0)
		c.draw_rect(band, Color("#d9b04a"))
		var x: float = band.position.x
		var flip: bool = false
		while x < band.end.x - 14.0:
			var col2: Color = Color("#b4532a") if flip else Color("#5a7a2a")
			c.draw_colored_polygon(PackedVector2Array([Vector2(x, band.end.y), Vector2(x + 8.0, band.position.y), Vector2(x + 16.0, band.end.y)]), col2)
			x += 16.0
			flip = not flip
		var sway: float = sin(t * 1.5) * 0.05
		_draw_wheat(c, Vector2(r.position.x + 14.0, top + 2.0), -PI * 0.62 + sway, 52.0, Color("#e9c35a"))
		_draw_wheat(c, Vector2(r.position.x + 30.0, top + 2.0), -PI * 0.50 - sway, 40.0, Color("#d4aa45"))
		_draw_wheat(c, Vector2(r.end.x - 14.0, top + 2.0), -PI * 0.38 - sway, 52.0, Color("#e9c35a"))
		_draw_wheat(c, Vector2(r.end.x - 30.0, top + 2.0), -PI * 0.50 + sway, 40.0, Color("#d4aa45"))

# ==============================================================================
# NPC CONTEXT (read from the villager being talked to)
# ==============================================================================
## Name of the current villager ("Villager" when none).
func _npc_name() -> String:
	if not is_instance_valid(_current_npc): return "Villager"
	var v: Variant = _current_npc.get("npc_name")
	return str(v) if v != null else "Villager"

## Trait text of the current villager ("Friendly" when none).
func _npc_trait() -> String:
	if not is_instance_valid(_current_npc): return "Friendly"
	var v: Variant = _current_npc.get("trait_name")
	return str(v) if v != null else "Friendly"

## A villager who belongs to a village of the world rather than to the player. The
## player's own family is never foreign, though they live in a village (social-ladder.md 1).
func _is_foreign() -> bool:
	# One who joined the player's band or village is no longer a stranger, wherever they came from.
	return is_instance_valid(_current_npc) and _current_npc.has_meta("village_id") and _kin_role() == "" and not _is_recruited()

## What the current villager is to the player (ActRegistry.KIN_ROLES), "" for anyone else.
func _kin_role() -> String:
	if not is_instance_valid(_current_npc) or GameManager.population == null:
		return ""
	return GameManager.population.kin_role(PlayerAffection.key_of(_current_npc))

## The player's gender ("male" / "female"), for words said to them.
func _player_gender() -> String:
	return str(GameManager.player_appearance.get("gender", "male"))

## True when the villager has joined the player's band or village.
func _is_recruited() -> bool:
	return is_instance_valid(_current_npc) and _current_npc.get("is_recruited") == true

## True when the villager is the chief of their village.
func _is_chief() -> bool:
	if not is_instance_valid(_current_npc): return false
	return (_current_npc.get_meta("is_village_chief", false) == true) or _current_npc.is_in_group("village_chiefs")

## Id of the villager's village in VillageDiplomacyManager ("" when none).
func _village_id() -> String:
	return str(_current_npc.get_meta("village_id", "")) if is_instance_valid(_current_npc) else ""

## Name of the villager's village ("Neighbours" when unknown).
func _village_name() -> String:
	return str(_current_npc.get_meta("village_name", "Neighbours")) if is_instance_valid(_current_npc) else "Neighbours"

## The VillageDiplomacyManager autoload, or null.
func _vmgr() -> Node:
	return get_node_or_null("/root/VillageDiplomacyManager")

## The villager's personal relationship with the player (0..100; 15 when unset).
func _relationship() -> int:
	if not is_instance_valid(_current_npc): return 0
	var v: Variant = _current_npc.get("relationship")
	return int(v) if v != null else 15

## Relation of the villager's village with the player (falls back to the personal relationship).
func _village_relation() -> int:
	var rel: int = _relationship()
	var vm: Node = _vmgr()
	var vid: String = _village_id()
	if vm and vm.get("villages") is Dictionary and (vm.get("villages") as Dictionary).has(vid):
		var vd: Dictionary = (vm.get("villages") as Dictionary)[vid]
		rel = int(vd.get("relation", rel))
	return rel

## The relationship number to show and act on: village relation for foreigners, personal otherwise.
func _rel_value() -> int:
	return _village_relation() if _is_foreign() else _relationship()

## Amount of resource [param key] the player can use (GameManager.get_resource: stock plus bag).
func _res(key: String) -> int:
	return GameManager.get_resource(key)

## Placeholder values for dialogue text: {name}, {trait}, {village}, {food}, {wood}.
func _ctx() -> Dictionary:
	return {
		"name": _npc_name(),
		"trait": _npc_trait(),
		"village": _village_name(),
		"food": _res("food"),
		"wood": _res("wood")
	}

## Fills the {placeholders} of every page text in [param pages] and returns the new array.
func _fmt_pages(pages: Array) -> Array:
	var ctx: Dictionary = _ctx()
	var out: Array = []
	for p in pages:
		out.append(str(p).format(ctx))
	return out

## One line of speech matching the villager's trait (TRAIT_FLAVOR), or a generic line.
func _trait_line() -> String:
	var tl: String = _npc_trait().to_lower()
	for entry in TRAIT_FLAVOR:
		for k in entry["keys"]:
			if str(k) in tl:
				return str(entry[_era]).format(_ctx())
	return str(_pick("“I'm just one of many trying to get through today.”", "“I'm just one of many trying to make a life grow on this land.”"))

# ==============================================================================
# OPEN / CLOSE
# ==============================================================================
## Opens a conversation with [param npc] (connected to GameManager.npc_interaction_requested): refuses if the
## villager hates the player, resets the conversation state, themes the UI, shows the portrait, plays the open
## animation and shows the greeting node with the hub choices.
func _open_dialogue_for_npc(npc: Node2D) -> void:
	if not is_instance_valid(npc):
		return
	# Someone who has come to hate the player turns away (PlayerAffection, refuse_below).
	if npc.has_method("refuses_player") and npc.call("refuses_player"):
		npc.call("_spawn_floating_text", "%s won't talk to you" % str(npc.get("npc_name")), Color("#f87171"))
		return
	if _close_tween and _close_tween.is_valid():
		_close_tween.kill()
	_closing = false
	_root.modulate.a = 1.0
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP

	_current_npc = npc
	GameManager.mark_npc_known(str(npc.get("npc_id")))
	_flags.clear()
	_lore_idx = -1
	_nav_stack.clear()
	_social_turn = 0
	_current_node_id = "hub"
	_current_expression = _shown_face("neutral")
	_root.visible = true

	_apply_era_theme(_detect_era())

	var gender: String = str(npc.get("gender") if npc.get("gender") != null else "female")
	_voice_pitch = 1.25 if gender == "female" else 0.9

	_refresh_npc_header_and_portrait()
	# Story 012: build the other expressions in the background (one per frame).
	var portrait_gen: Node = _get_portrait_gen()
	if portrait_gen != null and portrait_gen.has_method("request_expression_prebuilds"):
		portrait_gen.call("request_expression_prebuilds", npc)
	_play_open_animation()

	var rel: int = _rel_value()
	var expr: String = _greeting_expression(rel)
	_show_node({"pages": _get_greeting_pages(), "expr": expr, "choices": _hub_choices(), "menu": "Choose a Topic"})

## Greeting face: the villager's own affect shown through their culture
## (VillagerNPC.face_expression: pain, grief, suspicion, a grudge...); other NPCs smile
## at a friend.
func _greeting_expression(rel: int) -> String:
	var npc: Node = _current_npc
	if is_instance_valid(npc) and npc.has_method("face_expression"):
		return str(npc.call("face_expression"))
	if is_instance_valid(npc) and (npc.get("is_wounded") == true or int(npc.get("hp")) < int(npc.get("MAX_HP"))):
		return "in_pain"
	return "happy" if rel >= 50 else "neutral"

## Tweens the dim layer, portrait, card, name tab and era banner into place.
func _play_open_animation() -> void:
	if _open_tween and _open_tween.is_valid():
		_open_tween.kill()
	_dim_bg.modulate.a = 0.0
	_portrait_holder.modulate.a = 0.0
	_portrait_holder.offset_left = PORTRAIT_L - 46.0
	_portrait_holder.offset_right = PORTRAIT_R - 46.0
	_dialogue_box.modulate.a = 0.0
	_dialogue_box.offset_top = BOX_TOP + 90.0
	_dialogue_box.offset_bottom = BOX_BOTTOM + 90.0
	_name_tab.modulate.a = 0.0
	_name_tab.offset_left = -30.0
	_name_tab.offset_right = 480.0
	_era_banner.modulate.a = 0.0
	_era_banner.offset_top = -30.0
	_era_banner.offset_bottom = 6.0

	var tw := create_tween().set_parallel(true)
	_open_tween = tw
	tw.tween_property(_dim_bg, "modulate:a", 1.0, 0.30)
	tw.tween_property(_portrait_holder, "modulate:a", 1.0, 0.28)
	tw.tween_property(_portrait_holder, "offset_left", PORTRAIT_L, 0.40).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_portrait_holder, "offset_right", PORTRAIT_R, 0.40).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_dialogue_box, "modulate:a", 1.0, 0.25)
	tw.tween_property(_dialogue_box, "offset_top", BOX_TOP, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_dialogue_box, "offset_bottom", BOX_BOTTOM, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_name_tab, "modulate:a", 1.0, 0.30).set_delay(0.12)
	tw.tween_property(_name_tab, "offset_left", 30.0, 0.38).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_name_tab, "offset_right", 540.0, 0.38).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	# Era banner: slides down, stays briefly, then fades
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	var bt := create_tween()
	_banner_tween = bt
	bt.set_parallel(true)
	bt.tween_property(_era_banner, "modulate:a", 1.0, 0.35).set_delay(0.2)
	bt.tween_property(_era_banner, "offset_top", 22.0, 0.45).set_delay(0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	bt.tween_property(_era_banner, "offset_bottom", 56.0, 0.45).set_delay(0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	bt.chain().tween_property(_era_banner, "modulate:a", 0.0, 0.8).set_delay(2.4)

## Story-010: ends the conversation when the player was hurt (npc_node null) or when the
## villager in conversation was attacked or died.
func _on_conversation_interrupted(npc_node: Node) -> void:
	if npc_node == null or npc_node == _current_npc:
		close_dialogue()

## Ends the conversation: forgets the villager and fades the overlay out. Safe to call when already closed.
func close_dialogue() -> void:
	_current_npc = null
	if _closing or not _root.visible:
		return
	_closing = true
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_close_tween = create_tween()
	_close_tween.tween_property(_root, "modulate:a", 0.0, 0.18)
	_close_tween.tween_callback(func() -> void:
		if not _closing:
			return
		_root.visible = false
		_root.modulate.a = 1.0
		_dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
		_root.mouse_filter = Control.MOUSE_FILTER_STOP
		_closing = false
	)

# ==============================================================================
# REMOVE OLD HUD POPUPS
# ==============================================================================
## The NPCPortraitGenerator autoload (cached); creates a fallback instance from its script when not registered.
func _get_portrait_gen() -> Node:
	if is_instance_valid(_portrait_gen_cache):
		return _portrait_gen_cache
	var autoload_node := get_node_or_null("/root/NPCPortraitGenerator")
	if autoload_node:
		_portrait_gen_cache = autoload_node
		return _portrait_gen_cache
	if ResourceLoader.exists("res://autoload/NPCPortraitGenerator.gd"):
		var script_res := load("res://autoload/NPCPortraitGenerator.gd") as Script
		if script_res:
			_portrait_gen_cache = script_res.new()
			_portrait_gen_cache.name = "NPCPortraitGeneratorFallback"
			add_child(_portrait_gen_cache)
	return _portrait_gen_cache

## The face a dialogue node's expression [param expr] is drawn with: for a villager, that
## expression shown through their culture's display rules (VillagerNPC.face_expression);
## a face already shown that way, or another NPC's, is kept as it is.
func _shown_face(expr: String) -> String:
	if expr.begins_with(FaceExpressionModel.SHOWN_PREFIX) or not is_instance_valid(_current_npc) or not _current_npc.has_method("face_expression"):
		return expr
	return str(_current_npc.call("face_expression", expr))

# ==============================================================================
# HEADER & PORTRAIT
# ==============================================================================
## Fills the name tab, trait, relationship line and bar, and the portrait texture for the current expression;
## also asks the portrait generator to prebuild variants.
func _refresh_npc_header_and_portrait() -> void:
	if not is_instance_valid(_current_npc):
		return

	var gen := _get_portrait_gen()
	if gen:
		var recipe: Dictionary = gen.call("resolve_portrait_recipe", _current_npc)
		_portrait_rect.texture = gen.call("get_npc_portrait", _current_npc, _current_expression)
		gen.call("request_variant_prebuilds", _current_npc, _current_expression)
		_frame_key = ""
		_update_portrait_frame(0.0)
		_recipe_lbl.text = "Composite Portrait: " + str(gen.call("format_recipe_badge", recipe))

	var gender: String = str(_current_npc.get("gender") if _current_npc.get("gender") != null else "female")
	var nm: String = _npc_name()
	_trait_lbl.text = "• " + _npc_trait()

	var rel_shown: int = 0
	if _is_foreign():
		var vm: Node = _vmgr()
		rel_shown = _village_relation()
		var status_v: String = str(vm.call("get_relation_status_label", rel_shown)) if (vm and vm.has_method("get_relation_status_label")) else "Neutral"
		_name_lbl.text = "%s%s" % [nm, " ★ Chief" if _is_chief() else ""]
		_rel_lbl.text = "Relation %d · %s" % [rel_shown, status_v]
	else:
		rel_shown = _relationship()
		var rel_title: String = str(_current_npc.call("get_relationship_title")) if _current_npc.has_method("get_relationship_title") else "Acquaintance"
		_name_lbl.text = "%s%s" % [nm, (" • Villager" if GameManager.settled else " • Follower") if _is_recruited() else ""]
		_rel_lbl.text = "Relation %d · %s" % [rel_shown, rel_title]

	var tw := create_tween()
	tw.tween_property(_rel_bar, "value", float(rel_shown), 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## Gives the portrait a short "pop" (scale punch) when its expression changes.
func _pop_portrait() -> void:
	_punch = 1.0
	var tw := create_tween()
	tw.tween_property(self, "_punch", 0.0, 0.40).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

## Shows a floating text [param txt] in colour [param col] over the portrait (relationship change feedback).
func _spawn_float(txt: String, col: Color) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gr: Rect2 = _portrait_holder.get_global_rect()
	lbl.position = Vector2(gr.position.x + gr.size.x * 0.5 - 30.0, gr.position.y + 40.0)
	_root.add_child(lbl)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 70.0, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.1).set_delay(0.35)
	tw.chain().tween_callback(lbl.queue_free)

# ==============================================================================
# DIALOGUE SYSTEM: NODES, PAGES, CHOICES
# ==============================================================================
## Builds a choice button that goes to menu node [param node_id]. [param hint] is the tooltip line (why disabled).
func _go(label: String, node_id: String, enabled: bool = true, hint: String = "") -> Dictionary:
	return {"label": label, "goto": node_id, "enabled": enabled, "hint": hint}

## Builds a choice button that runs action [param action] in _on_choice_pressed ("name|argument" form for some).
func _act(label: String, action: String, enabled: bool = true, hint: String = "") -> Dictionary:
	return {"label": label, "action": action, "enabled": enabled, "hint": hint}

## The opening pages: a mood greeting if the villager's mood calls for it, a family greeting for kin, else a
## GREETINGS line picked by standing (stranger/friend or foreign chief/citizen) and relationship tier.
func _get_greeting_pages() -> Array:
	var mood_pages: Array = _mood_greeting()
	if not mood_pages.is_empty():
		return _fmt_pages(mood_pages)
	# family greet the player as family, never as a stranger (social.json "open:<role>")
	var kin: String = _kin_role()
	if kin != "":
		var kin_lines: Array = Rulesets.social().lines_for("open", kin, "")
		if not kin_lines.is_empty():
			return _fmt_pages((kin_lines[randi() % kin_lines.size()] as Array).duplicate())
	var db: Dictionary = GREETINGS[_era]
	var pages: Array = []
	if _is_foreign():
		var key: String = "foreign_chief" if _is_chief() else "foreign_citizen"
		var rel: int = _village_relation()
		var tier: int = 0 if rel < 30 else (1 if rel < 60 else 2)
		pages = (db[key] as Array)[tier]
	else:
		var key2: String = "friend" if _is_recruited() else "stranger"
		var rel2: int = _relationship()
		var tier2: int = 0 if rel2 < 20 else (1 if rel2 < 50 else (2 if rel2 < 80 else 3))
		pages = (db[key2] as Array)[tier2]
	return _fmt_pages(pages)

## The mood greeting for the current villager, or [] when their mood adds nothing to the
## usual greeting. Suspicion speaks only for home villagers: a foreign village's greeting
## already turns on how its people regard yours.
func _mood_greeting() -> Array:
	var npc: Node = _current_npc
	if not is_instance_valid(npc) or not npc.has_method("mood_expression"):
		return []
	var mood: String = str(npc.call("mood_expression"))
	if not MOOD_GREETINGS.has(mood) or (mood == "suspicious" and _is_foreign()):
		return []
	var options: Array = MOOD_GREETINGS[mood]
	var pages: Array = (options[randi() % options.size()] as Array).duplicate()
	var about: String = ""
	if mood == "grieving":
		about = str(npc.get("grieving_for"))
	elif mood == "sneering":
		about = GameManager.affection.grudge_for(npc)
	for i in pages.size():
		if "%s" in str(pages[i]):
			pages[i] = str(pages[i]) % (about if about != "" else "that")
	return pages

## The hub: the social acts the player can make now (social.json, DIALOGUE_SYSTEM.md 4),
## then "Other Matters" for the village services (jobs, diplomacy, conflict; 13.2), then the
## farewell. A ruleset without social acts keeps the old hub.
func _hub_choices() -> Array:
	var reg: ActRegistry = Rulesets.social()
	var acts: Array[String] = reg.player_acts()
	if acts.is_empty():
		return _legacy_hub_choices()
	var c: Array = []
	var last: Array = []
	for id in acts:
		var d: Dictionary = reg.def(id)
		if not _act_offered(d) or not reg.offered_to(id, _kin_role()):
			continue
		var ch: Dictionary = _act(reg.label(id, _kin_role()), "social|" + id)
		if bool(d.get("ends", false)):
			last.append(ch)
		else:
			c.append(ch)
	if not reg.tones.is_empty():
		c.append(_act("Tone: %s  ▸" % str(_tone_def().get("label", "")), "tone"))
	if _rom_offered():
		c.append(_go("Romance ♥", "romance"))
	c.append(_go("Orders & Matters" if _is_recruited() else "Other Matters", "services"))
	c.append_array(last)
	return c

## The tone the player speaks in now (social.json "tones"); {} when the ruleset has none.
func _tone_def() -> Dictionary:
	var tones: Array = Rulesets.social().tones
	return tones[_tone % tones.size()] if not tones.is_empty() else {}

## How the current villager reads act [param id] said in the player's tone
## (DictionJudge.judge): their culture's norms, where the player stands to them, how close
## they are, and who is listening. {} when the ruleset has no tones.
func _judge_words(id: String, liking: float) -> Dictionary:
	var reg: ActRegistry = Rulesets.social()
	var tone: Dictionary = _tone_def()
	var npc: Node = _current_npc
	if tone.is_empty() or not is_instance_valid(npc):
		return {}
	var s: Dictionary = DictionJudge.DEFAULTS.duplicate()
	for k in reg.settings:
		s[k] = reg.settings[k]
	var info: Dictionary = npc.get("info") if npc.get("info") is Dictionary else {}
	var pop: WorldPopulation = GameManager.population
	var home_culture: String = str(pop.villages.get(pop.home_village, {}).get("culture_def", "")) if pop != null else ""
	var culture: Dictionary = Rulesets.culture(str(info.get("culture", home_culture)))
	var kin: String = _kin_role()
	var elder: bool = NpcInfoCard.npc_age(npc) >= int(s["elder_age"])
	var gap: float = 0.0
	if kin != "":
		gap = float(s.get("status_" + kin, 0.0)) if kin != "spouse" else 0.0
	elif _is_chief():
		gap = float(s["status_chief"])
	elif _is_recruited():
		gap = float(s["status_follower"])
	if elder and kin == "":
		gap += float(s["status_elder"])
	var heard: int = GameManager._onlookers((npc as Node2D).global_position, npc, float(s["audience_radius"])).size() if npc is Node2D else 0
	var ctx: Dictionary = {
		"status_gap": clampf(gap, -1.0, 1.0),
		"intimacy": maxf(liking, float(s["intimacy_kin"]) if kin != "" else 0.0),
		"audience": clampf(float(heard) * float(s["audience_per_onlooker"]), 0.0, 1.0),
		"grieving": npc.has_method("is_grieving") and bool(npc.call("is_grieving")),
		"elder": elder,
		"kin": kin != "",
	}
	var j: Dictionary = DictionJudge.judge(reg.def(id), id, tone, ctx, DictionJudge.norm_of(culture), s)
	j["ctx"] = ctx
	j["tone"] = str(tone.get("id", ""))
	return j

## Whether a player act is offered now, by its "when" (ActRegistry.WHEN).
func _act_offered(d: Dictionary) -> bool:
	match str(d.get("when", "always")):
		"first_turn":
			return _social_turn == 0
		"not_recruited":
			# family are asked as family, not recruited like strangers
			return not _is_foreign() and not _is_recruited() and _kin_role() == ""
		"wronged":
			var npc: Node = _current_npc
			var s: Dictionary = ResponseChooser.settings_of(Rulesets.social())
			var insulted: int = GameManager.affection.act_day(PlayerAffection.key_of(npc), "insult")
			return GameManager.affection.has_grudge(npc) or int(npc.get("relationship")) < 30 \
				or (insulted >= 0 and GameManager.game_day() - insulted <= int(s["wronged_days"]))
	return true

## The village services that are not conversation: diplomacy, jobs, village matters, conflict.
func _node_services() -> Dictionary:
	var c: Array = []
	if _is_foreign():
		c.append(_go("The Village & Diplomacy", "fv_village"))
		if _is_chief():
			c.append(_go("Work", "pjob"))
		# a town's merchant trades with anyone at peace with the village
		if GameManager.job_of(_current_npc) == "merchant" or GameManager.market_near((_current_npc as Node2D).global_position) != null:
			c.append(_act("Trade", "band|trade"))
	elif _is_recruited():
		c.append_array(_band_choices())
		c.append(_go("About the Village", "village"))
	c.append(_go("Conflict", "conflict"))
	c.append(_back_choice())
	return {"pages": _fmt_pages(["[i]What matter do you want to discuss?[/i]"]), "expr": _current_expression, "choices": c, "menu": "Orders & Matters" if _is_recruited() else "Other Matters", "menu_only": true}

## The villager's state as the response chooser reads it (ResponseChooser.drives).
func _social_state(npc: Node) -> Dictionary:
	var mood: String = str(npc.call("mood_expression")) if npc.has_method("mood_expression") else "neutral"
	return {
		"liking": clampf(float(npc.get("relationship")) / 100.0, 0.0, 1.0),
		"grudge": 1.0 if GameManager.affection.has_grudge(npc) else 0.0,
		"hurt": 1.0 if mood in ["in_pain", "grieving", "afraid"] else 0.0,
		"bold": {"fierce": 1.0, "calm": 0.5, "meek": 0.0}[_trait_kind()],
		"kin": 1.0 if _kin_role() != "" else 0.0,
	}

## The player makes social act [param id]: the villager picks a reply, affection moves,
## the reply is realised as text and a face, and acts that open something (topics, a gift,
## a request to join) continue into it. An unregistered id does nothing.
func _do_social(id: String) -> void:
	var reg: ActRegistry = Rulesets.social()
	var npc: Node = _current_npc
	if not reg.has(id) or not is_instance_valid(npc):
		return
	var d: Dictionary = reg.def(id)
	var key: String = PlayerAffection.key_of(npc)
	var state: Dictionary = _social_state(npc)
	var liking: float = state["liking"]
	var act: SocialAct = SocialAct.make("player", key, id, _social_turn)
	var rng: KeyedRng = KeyedRng.for_keys([GameManager.world_seed, key, GameManager.game_day(), act.turn, id])
	_social_turn += 1
	var opens: String = str(d.get("opens", ""))
	var recruit: Dictionary = {}
	var exclude: Array = []
	if opens == "recruit":
		# the game's own recruit roll decides; the reply only gives it a voice
		recruit = npc.call("attempt_recruit") if npc.has_method("attempt_recruit") else {}
		if recruit.get("success", false) == true:
			exclude = (d.get("responses", []) as Array).filter(func(r): return r != "accept")
		else:
			exclude = ["accept"]
	var judged: Dictionary = _judge_words(id, liking)
	var pick: Dictionary = ResponseChooser.choose(reg, id, state, rng, exclude, judged)
	var resp: String = str(pick["id"])
	if resp == "":
		return
	var day: int = GameManager.game_day()
	var last: int = GameManager.affection.act_day(key, id)
	var gain_ok: bool = last < 0 or day - last >= int(ResponseChooser.settings_of(reg)["gain_every_days"])
	var delta: int = ResponseChooser.affection_delta(reg, id, resp, liking, gain_ok, judged)
	var js: Dictionary = DictionJudge.DEFAULTS.duplicate()
	for k in reg.settings:
		js[k] = reg.settings[k]
	if float(judged.get("face_threat", 0.0)) >= float(js["affront_from"]):
		# the words stung: it shows on their face for a few days
		npc.set_meta("affronted_until", GameManager.game_day() + int(js["affront_days"]))
	GameManager.affection.mark_act(key, id, day)
	if resp == "forgive":
		# forgiven: the insult no longer needs an apology
		(GameManager.affection.acts_days.get(key, {}) as Dictionary).erase("insult")
	if delta != 0 and npc.has_method("shift_affection"):
		npc.call("shift_affection", delta)
	var band: String = ResponseChooser.band(liking, ResponseChooser.settings_of(reg))
	var options: Array = reg.lines_for(id, resp, band, _kin_role())
	var chosen: Array = (options[rng.pick_weighted(options.map(func(_o): return 1.0))] as Array).duplicate() if not options.is_empty() else []
	_voice_lines(chosen, npc, key, id, resp, band, state, act.turn)
	var pages: Array = _fmt_pages(chosen)
	var face: String = reg.face_for(resp, band)
	if str(judged.get("taboo_note", "")) != "":
		pages.insert(0, "[i]%s's face tightens: %s.[/i]" % [str(npc.get("npc_name")), str(judged["taboo_note"])])
	elif float(judged.get("ft_words", 0.0)) + float(judged.get("ft_manner", 0.0)) >= float(js["affront_from"]) * 0.5:
		pages.insert(0, "[i]%s frowns at the way you speak.[/i]" % str(npc.get("npc_name")))
	elif float(judged.get("flattery", 0.0)) >= 0.4:
		pages.insert(0, "[i]%s eyes you doubtfully, as if weighing how sincere you are.[/i]" % str(npc.get("npc_name")))
	last_social_trace = {"act": id, "response": resp, "p": pick["p"], "drives": pick["drives"], "affection": delta, "band": band, "turn": act.turn, "judged": judged}

	if bool(d.get("ends", false)):
		_show_node({"pages": pages, "expr": face, "choices": [_act("Leave the Conversation", "close")], "menu": ""})
		return
	if opens == "topics" and resp == "tell":
		_open_with(("fv_casual" if _is_foreign() else "casual"), pages, face)
		return
	if opens == "gift" and resp != "refuse":
		_open_with("gift", pages, face)
		return
	if opens == "recruit" and recruit.get("success", false) == true:
		pages.append(str(recruit.get("msg", "")))
		face = "joyful"
	_current_node_id = "hub"
	_nav_stack.clear()
	_show_node({"pages": pages, "expr": face, "choices": _hub_choices(), "menu": "Choose a Topic"})

## Put the villager's own words in place of the spoken part of the authored reply
## [param pages] (in place): the gesture narration stays, a silent reply stays silent, and
## the speech is realised from speech.json in this person's idiolect and mood
## (DIALOGUE_SYSTEM.md 9, 10). No pattern for the reply keeps the authored words.
func _voice_lines(pages: Array, npc: Node, key: String, act_id: String, resp: String, band: String, state: Dictionary, turn: int) -> void:
	var rz: Realizer = Rulesets.speech()
	var kin: String = _kin_role()
	if not rz.has_grammar(act_id, resp, band, kin):
		return
	var idio: Idiolect = _idiolect_of(npc, key)
	var mood: Dictionary = {"band": band, "hostile": resp in ["insult", "challenge"] or (resp == "refuse" and act_id == "insult"), "hurt": float(state.get("hurt", 0.0)) > 0.0,
		"kin": kin, "to": _player_gender()}
	var rng: KeyedRng = KeyedRng.for_keys([GameManager.world_seed, key, GameManager.game_day(), turn, act_id, "words"])
	if not _recent_words.has(key):
		_recent_words[key] = []
	var quote := RegEx.create_from_string("“[^”]*”")
	for i in pages.size():
		var m: RegExMatch = quote.search(str(pages[i]))
		if m == null:
			continue
		var said: String = rz.realize(act_id, resp, mood, idio, rng, _recent_words[key])
		if said != "":
			pages[i] = str(pages[i]).substr(0, m.get_start()) + said + str(pages[i]).substr(m.get_end())
		return

## The idiolect of [param npc], generated from who they are (never stored).
func _idiolect_of(npc: Node, key: String) -> Idiolect:
	var rz: Realizer = Rulesets.speech()
	var facts: Dictionary = {
		"age": NpcInfoCard.npc_age(npc),
		"chief": _is_chief(),
		"bold": {"fierce": 1.0, "calm": 0.5, "meek": 0.0}[_trait_kind()],
	}
	return Idiolect.generate(GameManager.world_seed, key, facts, rz.ids_of("filler"), rz.ids_of("interjection"))

## Go to node [param node_id] from the hub, with the reply [param pages] said first.
func _open_with(node_id: String, pages: Array, face: String) -> void:
	_nav_stack.clear()
	_nav_stack.append("hub")
	_current_node_id = node_id
	var node: Dictionary = _get_node(node_id).duplicate()
	node["pages"] = pages + (node.get("pages", []) as Array if not node.get("menu_only", false) else [])
	node["expr"] = face
	node["menu_only"] = false
	_show_node(node)

## Orders the player gives one of their own people: a house, and whether to follow or wait.
func _band_choices() -> Array:
	var c: Array = []
	if not _is_recruited() or not is_instance_valid(_current_npc):
		return c
	if GameManager.house_of(_current_npc) == null:
		c.append(_act("Give a House", "band|house"))
	else:
		c.append(_act("Move to Another House", "band|rehouse"))
	if _current_npc.call("is_following") == true:
		c.append(_act("Wait Here", "band|wait"))
	else:
		c.append(_act("Follow Me", "band|follow"))
	if GameManager.current_era >= int(Rulesets.rules().get("jobs_era", 99)):
		c.append(_go("Give a Job", "jobs"))
		if GameManager.job_of(_current_npc) == "sculptor":
			c.append(_go("Carve a Statue", "statue"))
	return c

## Jobs the player can give a follower: each says what it needs when it cannot be given yet.
func _node_jobs() -> Dictionary:
	var c: Array = []
	var now: String = GameManager.job_of(_current_npc)
	for id in GameManager.jobs():
		var jd: Dictionary = GameManager.jobs()[id]
		var chk: Dictionary = GameManager.job_check(str(id))
		var label: String = str(jd.get("name", id))
		if str(id) == now:
			label += " (current)"
		c.append(_act(label, "band|job:%s" % id, bool(chk["ok"]) and str(id) != now, str(chk["msg"])))
	if now != "":
		c.append(_act("Release from Job", "band|job:"))
	c.append(_back_choice())
	var lines: Array[String] = []
	for id in GameManager.jobs():
		lines.append("[b]%s[/b]: %s" % [str(GameManager.jobs()[id].get("name", id)), str(GameManager.jobs()[id].get("desc", ""))])
	return {"pages": _fmt_pages(["\n".join(lines)]), "expr": _current_expression, "choices": c, "menu": "Give a Job", "menu_only": true}

## What a sculptor can carve.
func _node_statue() -> Dictionary:
	var c: Array = []
	for sid in GameManager.STATUE_SUBJECTS:
		c.append(_act(str(GameManager.STATUE_SUBJECTS[sid][0]), "band|statue:%s" % sid))
	c.append(_back_choice())
	var cost: Dictionary = (GameManager.jobs().get("sculptor", {}) as Dictionary).get("statue_cost", {})
	return {"pages": _fmt_pages(["“Good stone I can turn into any likeness you want. I need %d stone.”" % int(cost.get("stone", 0))]), "expr": "happy", "choices": c, "menu": "Carve a Statue", "menu_only": true}

## Runs a band order [param what] on the current follower (house, rehouse, wait, follow, trade, job:<id>,
## statue:<id>), then re-shows the services menu with the result message. Rules live in GameManager.gd.
func _do_band(what: String) -> void:
	var nm: String = _npc_name()
	var info: Dictionary = _current_npc.get("info")
	var msg: String = ""
	var expr: String = "neutral"
	match what:
		"house", "rehouse":
			if what == "rehouse":
				GameManager.release_house(_current_npc)
			var r: Dictionary = GameManager.assign_house(_current_npc)
			msg = str(r["msg"])
			expr = "happy" if bool(r["ok"]) else "doubtful"
		"wait":
			info["band_order"] = "wait"
			info["wait_pos"] = (_current_npc as Node2D).global_position
			_current_npc.call("apply_band_order")
			msg = "%s: “All right, I'll wait here.”" % nm
		"follow":
			info["band_order"] = "follow" if GameManager.settled else ""
			_current_npc.call("apply_band_order")
			msg = "%s: “I'll come with you.”" % nm
			expr = "happy"
		"trade":
			var hud: Node = get_tree().get_first_node_in_group("hud")
			var market: Node = GameManager.market_near((_current_npc as Node2D).global_position)
			close_dialogue()
			if hud != null and hud.has_method("open_market"):
				hud.open_market(market if market != null else _current_npc)
			return
		_:
			if what.begins_with("job:"):
				var r2: Dictionary = GameManager.assign_job(_current_npc, what.substr(4))
				msg = str(r2["msg"])
				expr = "happy" if bool(r2["ok"]) else "doubtful"
			elif what.begins_with("statue:"):
				var r3: Dictionary = GameManager.carve_statue(_current_npc as Node2D, what.substr(7))
				msg = str(r3["msg"])
				expr = "proud" if bool(r3["ok"]) else "doubtful"
	GameManager.band_changed.emit()
	var nd: Dictionary = _node_services()
	_show_node({"pages": _fmt_pages([msg]), "expr": expr, "choices": nd["choices"], "menu": nd["menu"]})

## The old fixed topic menu, used only when the ruleset has no social acts.
func _legacy_hub_choices() -> Array:
	var c: Array = []
	if _is_foreign():
		c.append(_go("Casual Talk", "fv_casual"))
		c.append(_go("Give a Gift (Tribute)", "gift"))
		c.append(_go("The Village & Diplomacy", "fv_village"))
		if _is_chief():
			c.append(_go("Work", "pjob"))
		c.append(_go("Conflict", "conflict"))
	elif _is_recruited():
		c.append(_go("Casual Talk", "casual"))
		c.append_array(_band_choices())
		c.append(_go("Give a Gift", "gift"))
		c.append(_go("About the Village", "village"))
		c.append(_go("Conflict", "conflict"))
	else:
		var chance: int = int(_current_npc.call("get_recruit_chance_percent")) if _current_npc.has_method("get_recruit_chance_percent") else 25
		c.append(_go("Casual Talk", "casual"))
		c.append(_go("Give a Gift", "gift"))
		c.append(_act(("Invite to Move to My Village (%d%%)" if GameManager.settled else "Invite to Join My Band (%d%%)") % chance, "recruit"))
		c.append(_go("Conflict", "conflict"))
	c.append(_act("Leave", "close"))
	return c

## The "Back" choice, which pops the menu stack.
func _back_choice() -> Dictionary:
	return _go("Back", "__back")

## A menu node with an era-dependent prompt ([param p_paleo] / [param p_neo]), [param choices] and title [param menu].
func _menu_node(p_paleo: String, p_neo: String, choices: Array, menu: String) -> Dictionary:
	return {"pages": _fmt_pages([str(_pick(p_paleo, p_neo))]), "expr": "neutral", "choices": choices, "menu": menu, "menu_only": true}

# ---- Helper data ----
## The villager's temperament from their trait words: "fierce", "meek" or "calm" (keys of REACT).
## Matches substrings of the lower-cased trait display text.
func _trait_kind() -> String:
	var tl: String = _npc_trait().to_lower()
	for k in ["angry", "hot-tempered", "hot_tempered", "harsh", "fierce", "stern", "brave", "bold", "tough"]:
		if k in tl:
			return "fierce"
	for k in ["fear", "timid", "shy", "quiet", "wary", "anxious"]:
		if k in tl:
			return "meek"
	return "calm"

## First non-null property of the current villager among [param names] (tolerates different NPC scripts), or null.
func _prop(names: Array) -> Variant:
	if not is_instance_valid(_current_npc):
		return null
	for n in names:
		var v: Variant = _current_npc.get(n)
		if v != null:
			return v
	return null

## Maps free job text (job titles or ids like "hunter", "woodcutter") to a legacy job kind: food, wood, stone, guard, craft or "".
## Checked in this order, so "Wood Gatherer" is wood and "Fire Keeper" is guard.
func _job_from_text(txt: String) -> String:
	var t: String = txt.to_lower()
	if "hunt" in t or "farm" in t or "food" in t or "herd" in t or "forag" in t or "shepherd" in t:
		return "food"
	if "wood" in t or "chop" in t or "lumber" in t or "fell" in t:
		return "wood"
	if "stone" in t or "mine" in t or "miner" in t or "quarr" in t:
		return "stone"
	if "guard" in t or "soldier" in t or "keeper" in t or "watch" in t:
		return "guard"
	if "leather" in t or "tann" in t or "potter" in t or "craft" in t or "weav" in t:
		return "craft"
	return ""

## The legacy job kind of the current villager (from meta "job_id" or a job-like property), or "".
func _get_job_id() -> String:
	if not is_instance_valid(_current_npc):
		return ""
	var m: String = str(_current_npc.get_meta("job_id", ""))
	if m != "":
		return m
	var v: Variant = _prop(["job", "profession", "role", "current_job", "occupation"])
	return _job_from_text(str(v)) if v != null else ""

## Display name of legacy job kind [param jid] in the current era, or [param fallback].
func _job_name(jid: String, fallback: String) -> String:
	var jobs: Dictionary = JOBS[_era]
	return str((jobs[jid] as Dictionary)["name"]) if jobs.has(jid) else fallback

## Gives the villager legacy job/task [param job_id] by calling whichever setter their script has, falling back
## to setting a property; [param permanent] = a job, else the day's task. Emits a GameManager signal if it exists.
func _assign_job(job_id: String, permanent: bool) -> void:
	var npc: Node2D = _current_npc
	var methods: Array = ["set_job", "change_job", "assign_job", "assign_task"] if permanent else ["assign_task", "set_task", "set_job"]
	var called: bool = false
	for m in methods:
		if npc.has_method(m):
			npc.call(m, job_id)
			called = true
			break
	if not called:
		var props: Array = ["job", "profession"] if permanent else ["current_task", "task"]
		for pn in props:
			if npc.get(pn) is String:
				npc.set(pn, _job_name(job_id, job_id) if permanent else job_id)
				break
	npc.set_meta("job_id" if permanent else "task_id", job_id)
	var sig: String = "npc_job_changed" if permanent else "npc_task_assigned"
	if GameManager.has_signal(sig):
		GameManager.emit_signal(sig, npc, job_id)

## Expels the villager from the village: calls their expel method if any, clears recruited, marks them expelled,
## drops the relationship by 40.
func _expel_npc() -> void:
	var npc: Node2D = _current_npc
	for m in ["expel_from_village", "kick_out", "leave_village", "remove_from_village", "expel"]:
		if npc.has_method(m):
			npc.call(m)
			break
	if npc.get("is_recruited") == true:
		npc.set("is_recruited", false)
	npc.set_meta("expelled", true)
	_change_rel(-40, false)
	if GameManager.has_signal("npc_expelled"):
		GameManager.emit_signal("npc_expelled", npc)

# ---- Menu nodes: each returns {pages, expr, choices, menu, ...} for _show_node ----
## Casual-talk menu: background, status, dreams, news, ancestor stories.
func _node_casual() -> Dictionary:
	var c: Array = [
		_go("Background", "about"),
		_go("Status & Condition", "status"),
		_go("Dreams & Worries", "dream"),
		_go("Ask for News", "news"),
		_go("Ancestor Tales", "lore"),
		_back_choice()
	]
	return _menu_node("“Want to talk? Sit by the fire, we'll talk easy.”", "“Take it easy. What do you want to talk about?”", c, "Casual Talk")

## Casual-talk menu with someone from a foreign village: village chat, history, customs, threats, a story.
func _node_fv_casual() -> Dictionary:
	var c: Array = [
		_act("Chat About the Village (+4)", "village_chat"),
		_go("Village History", "fv_history"),
		_go("Customs & Ways", "fv_customs"),
		_go("Dangers Nearby", "fv_threat"),
		_go("Hear a Story", "lore"),
		_go("About Them", "about"),
		_back_choice()
	]
	return _menu_node("“You want to trade news? Go ahead, guest.”", "“Let's talk. What would you like to know?”", c, "Casual Talk")

## Village matters menu for a follower: tasks, job changes, duties, reports, advice, praise. Mentions a recent death first.
func _node_village() -> Dictionary:
	var c: Array = [
		_go("Give Today's Task", "task"),
		_go("Change Job", "transfer"),
		_go("Village Duties", "duty"),
		_go("Work & Village Report", "report"),
		_go("Ask for Advice", "advice"),
		_act("Give Praise (+5 relation)", "praise", not _flags.get("praise", false), "Only once per conversation"),
		_back_choice()
	]
	# Story 011: a recent death in the village is the first thing they bring up
	var death_line: String = GameManager.death_talk_line()
	if death_line != "":
		return _menu_node("“%s”" % death_line, "“%s”" % death_line, c, "About the Village")
	return _menu_node("“Tribe business, is it? Speak, Chief.”", "“Village matters? I'm ready for your orders.”", c, "About the Village")

## Foreign village menu: barter, alliance talk, knowledge exchange.
func _node_fv_village() -> Dictionary:
	var kn: String = str(_pick("Share Knowledge: Fire & Hunting (+6)", "Share Knowledge: Seeds (+6)"))
	var c: Array = [
		_act("Barter", "village_trade"),
		_go("Talk About an Alliance", "fv_alliance"),
		_act(kn, "village_knowledge", not _flags.get("knowledge", false), "Only once per conversation"),
		_back_choice()
	]
	return _menu_node("“Business between villages? All right, let's talk.”", "“Business between villages? Please, sit down.”", c, "Village & Diplomacy")

## The player's job with this chief's village (design/social-ladder.md §2): offers when the
## player has none, the month's quota and quitting when they work here.
func _node_player_job() -> Dictionary:
	var jb: JobBoard = GameManager.job
	var vid: String = _village_id()
	var c: Array = []
	var page: String = ""
	if jb.job_id == "":
		if _village_relation() < int(Rulesets.job_settings().get("min_relation", 0)):
			page = "“Work? For someone we don't trust yet? No.”"
		else:
			page = "“Our village always needs hands. Meet the target each month, and I'll pay your wage at the end of it.”"
			var era: int = int(_vmgr().villages.get(vid, {}).get("era", 0)) if _vmgr() != null else 0
			for j in JobBoard.offers(era):
				var requirements: Array[String] = []
				var resource_quota: Dictionary = j.get("quota", {})
				var craft_quota: Dictionary = j.get("craft_quota", {})
				if not resource_quota.is_empty():
					requirements.append("deliver " + _res_icons(resource_quota))
				if not craft_quota.is_empty():
					requirements.append("make " + _craft_icons(craft_quota))
				c.append(_act("%s: %s, wage %s" % [jb.title(str(j["id"])), "; ".join(requirements), _res_icons(j["pay"])], "pjob_take|%s" % j["id"]))
	elif jb.village_id == vid:
		var j: Dictionary = jb.current()
		var quota: Dictionary = j.get("quota", {})
		var craft_quota: Dictionary = j.get("craft_quota", {})
		var prog: Array[String] = []
		var can_deliver: bool = false
		for r in quota:
			prog.append("%d/%d %s" % [int(jb.delivered.get(r, 0)), int(quota[r]), r])
			if jb.remaining().has(r) and GameManager.get_resource(r) > 0:
				can_deliver = true
		for recipe_id in craft_quota:
			prog.append("%d/%d %s made" % [int(jb.crafted.get(recipe_id, 0)), int(craft_quota[recipe_id]), _recipe_name(str(recipe_id))])
		page = "“You're our %s. This month's target: %s. Your wage: %s.”" % [jb.title(jb.job_id), ", ".join(prog), _res_list(j["pay"])]
		if not quota.is_empty():
			c.append(_act("Hand Over Materials", "pjob_deliver", can_deliver, "Materials already delivered in full" if jb.remaining().is_empty() else "You aren't carrying the materials"))
		c.append(_act("Quit the Job", "pjob_quit"))
	else:
		page = "“Aren't you already working for %s? Finish your business there first.”" % jb.village_name
	c.append(_back_choice())
	return {"pages": _fmt_pages([page]), "expr": "neutral", "choices": c, "menu": "Work"}


## Display name of recipe [param recipe_id], using the active crafting ruleset when available.
func _recipe_name(recipe_id: String) -> String:
	var tech: Node = get_node_or_null("/root/SurvivalTechSystem")
	if tech != null and tech.has_method("get_item_name"):
		return str(tech.call("get_item_name", recipe_id))
	return recipe_id


## Compact display of craft requirements, e.g. "1x Stone Axe, 1x Stone Pickaxe".
func _craft_icons(d: Dictionary) -> String:
	var parts: Array[String] = []
	for recipe_id in d:
		parts.append("%dx %s" % [int(d[recipe_id]), _recipe_name(str(recipe_id))])
	return ", ".join(parts)


## Short resource suffixes used in compact button text (_res_icons).
const RES_ICONS: Dictionary = {"wood": " wood", "food": " food", "stone": " stone"}


## "20🪵 8🍖" for resource amounts [param d]: short enough for a choice button.
static func _res_icons(d: Dictionary) -> String:
	var parts: Array[String] = []
	for r in d:
		parts.append("%d%s" % [int(d[r]), RES_ICONS.get(r, " " + str(r))])
	return " ".join(parts)


## "20 wood, 8 food" for resource amounts [param d].
static func _res_list(d: Dictionary) -> String:
	var parts: Array[String] = []
	for r in d:
		parts.append("%d %s" % [int(d[r]), r])
	return ", ".join(parts)


## Gift menu: gifts for a villager, or tribute for a foreign village; options are disabled when the stock is short.
func _node_gift() -> Dictionary:
	var f: int = _res("food")
	var w: int = _res("wood")
	var s: int = _res("stone")
	var nope: String = "Not enough in stock"
	var c: Array = []
	if _is_foreign():
		c = [
			_act("Food Tribute ×5 (+12 Relation) • %d" % f, "tribute|food|5|12", f >= 5, nope),
			_act("Great Tribute ×15 (+30 Relation) • %d" % f, "tribute|food|15|30", f >= 15, nope),
			_act("Wood Tribute ×5 (+9 Relation) • %d" % w, "tribute|wood|5|9", w >= 5, nope),
			_act("Stone Tribute ×5 (+9 Relation) • %d" % s, "tribute|stone|5|9", s >= 5, nope),
			_back_choice()
		]
		return _menu_node("“You've brought tribute? Set it down here.”", "“Tribute? We welcome a sincere gift.”", c, "Tribute of Friendship")
	c = [
		_act("Food ×3 • stock %d" % f, "gift|food|3", f >= 3, nope),
		_act("Big Provisions ×10 • stock %d" % f, "gift|food|10", f >= 10, nope),
		_act("Wood ×3 • stock %d" % w, "gift|wood|3", w >= 3, nope),
		_act("Wood ×10 • stock %d" % w, "gift|wood|10", w >= 10, nope),
		_act("Stone ×3 • stock %d" % s, "gift|stone|3", s >= 3, nope),
		_act("Stone ×10 • stock %d" % s, "gift|stone|10", s >= 10, nope),
		_back_choice()
	]
	return _menu_node("[i]{name} glances at your hands, curious.[/i] “Brought something?”", "[i]{name} raises an eyebrow, smiling.[/i] “Is that for me?”", c, "Give a Gift")

## Menu to give a follower today's task (legacy job kinds) or let them rest.
func _node_task() -> Dictionary:
	var c: Array = []
	for jid in ["food", "wood", "stone", "guard", "craft"]:
		var j: Dictionary = (JOBS[_era] as Dictionary)[jid]
		c.append(_act(str(j["name"]), "task|" + jid, true, "Task: " + str(j["desc"])))
	c.append(_act("Day Off Today (+1 relation)", "task|rest", not _flags.get("rest", false), "Only once per conversation"))
	c.append(_back_choice())
	return _menu_node("“What task do you give me today?”", "“What should I work on today?”", c, "Give Today's Task")

## Menu to change a follower's permanent legacy job.
func _node_transfer() -> Dictionary:
	var cur: String = _get_job_id()
	var c: Array = []
	for jid in ["food", "wood", "stone", "guard", "craft"]:
		var j: Dictionary = (JOBS[_era] as Dictionary)[jid]
		c.append(_act("Make %s" % j["name"], "job|" + jid, cur != jid, "Already in this role" if cur == jid else "Field: " + str(j["desc"])))
	c.append(_back_choice())
	var title: String = "Change Job • Now: " + _job_name(cur, "none yet")
	return _menu_node("“You want to move me to another standing task?”", "“You want me to change jobs?”", c, title)

## Menu of village duties a follower can be asked to take on (needs enough relationship).
func _node_duty() -> Dictionary:
	var c: Array = []
	for did in DUTIES.keys():
		var d: Dictionary = DUTIES[did]
		var info: Dictionary = d[_era]
		var active: bool = _current_npc.get_meta("duty_" + str(did), false) == true
		var asked: bool = _flags.get("duty_asked_" + str(did), false) == true
		var lbl: String = "%s %s" % ["●" if active else "○", info["name"]]
		c.append(_act(lbl, "duty|" + str(did), (not active) and (not asked), "Needs relation ≥ %d • %s" % [int(d["min_rel"]), info["desc"]]))
	c.append(_back_choice())
	return _menu_node("“What duty do you set for me?”", "“Which village duty should I carry?”", c, "Village Duties")

## The follower's report: their job, duties, the village stores and what is most needed.
func _node_report() -> Dictionary:
	var jid: String = _get_job_id()
	var jname: String = _job_name(jid, "not set")
	var dnames: Array = []
	for did in DUTIES.keys():
		if _current_npc.get_meta("duty_" + str(did), false) == true:
			dnames.append(str(((DUTIES[did] as Dictionary)[_era] as Dictionary)["name"]))
	var duty_txt: String = ", ".join(dnames) if dnames.size() > 0 else "no special duties yet"
	var f: int = _res("food")
	var w: int = _res("wood")
	var s: int = _res("stone")
	var need: String = "food" if (f <= w and f <= s) else ("wood" if w <= s else "stone")
	var pages: Array = [
		"[i]{name} gathers their thoughts before reporting.[/i]",
		"“My post: [b]%s[/b]. Duties: %s.”" % [jname, duty_txt],
		"“Village stores: food {food}, wood {wood}, stone %d. What we need most: [b]%s[/b].”" % [s, need]
	]
	return {"pages": _fmt_pages(pages), "expr": "neutral", "choices": [_go("Ask for Advice", "advice"), _back_choice()], "menu": "Work Report"}

## The villager's status page: name, trait, job, relationship and any health/energy/hunger/mood values they expose.
func _node_status() -> Dictionary:
	var jid: String = _get_job_id()
	var rel: int = _relationship()
	var title: String = str(_current_npc.call("get_relationship_title")) if _current_npc.has_method("get_relationship_title") else "Acquaintance"
	var job_txt: String = _job_name(jid, "not set") if _is_recruited() else "— (not joined)"
	var p1: String = "[b]%s[/b]  •  Trait: %s\nJob: %s\nRelationship: %d/100 (%s)" % [_npc_name(), _npc_trait(), job_txt, rel, title]
	var pairs: Array = [
		["Health", ["health", "hp"]],
		["Energy", ["energy", "stamina"]],
		["Hunger", ["hunger"]],
		["Mood", ["mood", "happiness", "morale"]]
	]
	var lines: Array = []
	for pr in pairs:
		var v: Variant = _prop(pr[1])
		if v != null and (v is int or v is float or v is String):
			lines.append("%s %s" % [pr[0], String.num(float(v), 1) if v is float else str(v)])
	var p2: String = ("Condition: " + ", ".join(lines) + ".") if lines.size() > 0 else _npc_name() + " looks healthy and fairly lively today."
	return {"pages": [p1, p2, _trait_line()], "expr": "neutral", "choices": [_go("Background", "about"), _back_choice()], "menu": "Status & Condition"}

## A random dream and fear of the villager (DREAMS).
func _node_dream() -> Dictionary:
	var db: Array = DREAMS[_era]
	var pair: Array = db[randi() % db.size()]
	var pages: Array = [str(_pick("[i]{name} stares into the fire for a long while before answering.[/i]", "[i]{name} gazes at the horizon for a long while before answering.[/i]")), pair[0], pair[1]]
	return {"pages": _fmt_pages(pages), "expr": "pensive", "choices": [_go("Hear Another", "dream"), _back_choice()], "menu": "Dreams & Worries"}

## Conflict menu: scold, punish, insult, threaten, declare hostility, apologise, expel (different for foreign villages).
func _node_conflict() -> Dictionary:
	var apology_ok: bool = _flags.get("conflict", false) == true
	var c: Array = []
	if _is_foreign():
		c = [
			_act("Demand Tribute from This Village", "conflict|demand"),
			_act("Insult Its People & Customs (-12)", "conflict|insult"),
			_go("Declare Hostility Between Villages", "confirm_hostile"),
			_act("Ask for Peace (+5 Relation)", "conflict|apology", apology_ok, "Only after a conflict"),
			_back_choice()
		]
	else:
		var own: bool = _is_recruited()
		c.append(_act("Scold Harshly (-3)" if own else "Insult (-4)", "conflict|scold" if own else "conflict|insult"))
		if own:
			c.append(_act("Punish & Cut Rations (-6)", "conflict|punish"))
		else:
			c.append(_act("Threaten (-8)", "conflict|threat"))
		c.append(_go("Declare Hostility (-25)", "confirm_hostile"))
		c.append(_act("Apologise / Make Peace (+4)", "conflict|apology", apology_ok, "Only after a conflict"))
		if own:
			c.append(_go("Expel from the Village", "confirm_expel"))
		c.append(_back_choice())
	return _menu_node("[i]The mood suddenly turns tense.[/i]", "[i]The air feels heavier.[/i]", c, "Conflict")

## Confirmation page before declaring hostility.
func _node_confirm_hostile() -> Dictionary:
	var pages: Array
	if _is_foreign():
		pages = ["[i]All eyes are on you.[/i]", "Declaring hostility on {village} will damage relations and close off trade and diplomacy. Continue?"]
	else:
		pages = ["[i]Words like these are not easily taken back.[/i]", "Declaring hostility on {name} will wreck your relationship. Continue?"]
	return {"pages": _fmt_pages(pages), "expr": "anxious", "choices": [_act("Yes, Declare Hostility", "conflict|hostile"), _go("Cancel", "__back")], "menu": "Confirm", "menu_only": true}

## Confirmation page before expelling a follower.
func _node_confirm_expel() -> Dictionary:
	var pages: Array = ["[i]This decision will change {name}'s life.[/i]", "{name} will be driven out of the village and your relationship badly damaged. Are you sure?"]
	return {"pages": _fmt_pages(pages), "expr": "anxious", "choices": [_act("Yes, Drive Them Out", "expel"), _go("Cancel", "__back")], "menu": "Confirm", "menu_only": true}

# ---- Parameterised actions: each returns {msg, expr} for the result page ----
## Gives [param amt] of [param res_key] to the villager (through their interact_gift if present, else a plain
## transfer from the player's stock and a small relationship gain). Returns {msg, expr}.
func _do_gift(res_key: String, amt: int) -> Dictionary:
	if _res(res_key) < amt:
		return {"msg": ["Not enough %s in stock for this gift." % res_key], "expr": "doubtful"}
	var rel_before: int = _relationship()
	var r: Dictionary = {}
	if _current_npc.has_method("interact_gift"):
		var rv: Variant = _current_npc.call("interact_gift", res_key, amt)
		if rv is Dictionary:
			r = rv
	if r.is_empty():
		GameManager.spend_resource(res_key, amt)
		GameManager.resources_changed.emit()
		_change_rel(maxi(1, int(ceil(float(amt) / 3.0))), false)
		r = {"ok": true, "msg": "{name} gladly accepts %d %s." % [amt, res_key]}
	var txt: String = str(r.get("msg", ""))
	if txt == "":
		txt = "{name} accepts your gift."
	return {"msg": _fmt_pages([txt]), "expr": _gift_face(r.get("ok", false) == true, amt, rel_before)}

## Gift size from which the receiver is surprised.
const GIFT_LARGE: int = 10
## Relationship from which a close friend is shy when given a gift.
const GIFT_SHY_FROM: int = 70
## Face on receiving a gift: surprise from someone who expected nothing from the player (suspicious) or at a large
## gift, shyness from a close friend, doubt when the gift failed, else a smile.
func _gift_face(ok: bool, amt: int, rel_before: int) -> String:
	if not ok:
		return "doubtful"
	if rel_before < 20 or amt >= GIFT_LARGE:
		return "surprised"
	if rel_before >= GIFT_SHY_FROM:
		return "shy"
	return "happy"

## Pays tribute of [param amt] [param res_key] to the foreign village and raises its relation by [param gain].
func _do_tribute(res_key: String, amt: int, gain: int) -> Dictionary:
	GameManager.spend_resource(res_key, amt)
	GameManager.resources_changed.emit()
	var vm: Node = _vmgr()
	var vid: String = _village_id()
	var new_rel: int = int(vm.call("modify_village_relation", vid, gain)) if (vm and vid != "") else gain
	var st: String = str(vm.call("get_relation_status_label", new_rel)) if (vm and vm.has_method("get_relation_status_label")) else "Neutral"
	return {"msg": ["[i]The tribute is set before the village envoy.[/i]",
		"%s welcomes your tribute! Relations between the villages are now %d/100 (%s)." % [_village_name(), new_rel, st]], "expr": "happy"}

## Gives the villager task [param tid] ("rest" gives a day off, +1 relationship). Reply depends on temperament.
func _do_task(tid: String) -> Dictionary:
	if tid == "rest":
		_flags["rest"] = true
		_change_rel(1, false)
		return {"msg": _fmt_pages([str(_pick("[i]{name} lies down by the fire and closes their eyes.[/i]", "[i]{name} sits under the thatched roof and sips some water.[/i]")), "“It's been a long time since anyone told me to rest. Thank you.”"]), "expr": "shy"}
	var j: Dictionary = (JOBS[_era] as Dictionary)[tid]
	_assign_job(tid, false)
	var tones: Dictionary = {
		"fierce": "“Give me any task, however heavy—I'll finish it faster than anyone.”",
		"meek": "“O-okay. I'll do my very best, please don't be disappointed.”",
		"calm": "“Ready. I'll do it as well as I can.”"
	}
	return {"msg": _fmt_pages(["[i]{name} nods firmly.[/i]", "“Today I'm on duty as [b]%s[/b]: %s.”" % [j["name"], j["desc"]], str(tones[_trait_kind()])]), "expr": "happy"}

## Gives the villager the permanent legacy job [param jid]; they like it less when the relationship is below 30.
func _do_job(jid: String) -> Dictionary:
	var j: Dictionary = (JOBS[_era] as Dictionary)[jid]
	var rel: int = _relationship()
	_assign_job(jid, true)
	if rel >= 30:
		_change_rel(1, false)
		return {"msg": _fmt_pages(["[i]{name} takes the new post eagerly.[/i]", "“From now on I'm [b]%s[/b]. I'll learn fast!”" % j["name"]]), "expr": "happy"}
	_change_rel(-2, false)
	return {"msg": _fmt_pages(["[i]{name} frowns.[/i]", "“Moved again...? Fine, I'll be [b]%s[/b]. But ask me first next time.”" % j["name"]]), "expr": "doubtful"}

## Asks the villager to take duty [param did]; accepted when the relationship reaches the duty's min_rel.
func _do_duty(did: String) -> Dictionary:
	_flags["duty_asked_" + did] = true
	var d: Dictionary = DUTIES[did]
	var info: Dictionary = d[_era]
	if _relationship() >= int(d["min_rel"]):
		_current_npc.set_meta("duty_" + did, true)
		_change_rel(1, false)
		return {"msg": _fmt_pages(["[i]{name} nods without argument.[/i]", "“Very well, Chief. From now on I'll be %s.”" % info["desc"]]), "expr": "happy"}
	return {"msg": _fmt_pages(["[i]{name} doesn't move.[/i]", "“For %s... I don't trust you enough yet. Give me time, and show me you care first.”" % info["desc"]]), "expr": "doubtful"}

## Carries out conflict action [param kind] (demand, insult, hostile, apology, scold, punish, threat): changes
## relations (village or personal) and returns the reaction {msg, expr}.
func _do_conflict(kind: String) -> Dictionary:
	var vm: Node = _vmgr()
	var vid: String = _village_id()
	var msg: Array = []
	var expr: String = "doubtful"
	if kind != "apology":
		_flags["conflict"] = true
	if _is_foreign():
		var vr: Dictionary = VREACT[_era]
		match kind:
			"demand":
				if _village_relation() >= 50:
					GameManager.add_resource("food", 5)
					GameManager.resources_changed.emit()
					_change_rel(-8, false)
					msg = vr["demand_ok"]
				else:
					_change_rel(-10, false)
					msg = vr["demand_no"]
			"insult":
				_change_rel(-12, false)
				msg = vr["insult"]
			"hostile":
				if vm and vm.has_method("declare_hostility"):
					vm.call("declare_hostility", vid)
				_change_rel(-40, false)
				msg = vr["hostile"]
			"apology":
				_flags["conflict"] = false
				_change_rel(5, false)
				msg = ["[i]{name} weighs your apology with a flat face.[/i]", "“Apology accepted... slowly. Trust doesn't come back overnight.”"]
				expr = "neutral"
	else:
		var amounts: Dictionary = {"scold": -3, "punish": -6, "insult": -4, "threat": -8, "hostile": -25, "apology": 4}
		_change_rel(int(amounts.get(kind, -2)), false)
		msg = [str((REACT[kind] as Dictionary)[_trait_kind()])]
		if kind == "apology":
			_flags["conflict"] = false
			expr = "neutral"
	return {"msg": _fmt_pages(msg), "expr": expr}

## Expels the villager and shows the farewell lines.
func _expel_flow() -> void:
	_expel_npc()
	var pages: Array = _pick(EXPEL["paleolithic"], EXPEL["neolithic"])
	_show_node({"pages": _fmt_pages(pages), "expr": "grieving", "choices": [_act("Leave the Conversation", "close")], "menu": ""})

## The menu node for [param id]: a Dictionary {pages, expr, choices, menu, menu_only?, rel_delta?, once?}.
## Most ids call a _node_* function; the others (hub, news*, work, lore*, advice, about, fv_*) are built inline below.
## To add a new topic: add a case here and a _go(label, id) choice in one of the menus.
func _get_node(id: String) -> Dictionary:
	var f: int = _res("food")
	var w: int = _res("wood")
	var rel: int = _relationship()
	match id:
		"casual": return _node_casual()
		"fv_casual": return _node_fv_casual()
		"village": return _node_village()
		"fv_village": return _node_fv_village()
		"pjob": return _node_player_job()
		"gift": return _node_gift()
		"services": return _node_services()
		"jobs": return _node_jobs()
		"statue": return _node_statue()
		"task": return _node_task()
		"transfer": return _node_transfer()
		"duty": return _node_duty()
		"report": return _node_report()
		"status": return _node_status()
		"dream": return _node_dream()
		"romance": return _node_romance()
		"place": return _node_place()
		"conflict": return _node_conflict()
		"confirm_hostile": return _node_confirm_hostile()
		"confirm_expel": return _node_confirm_expel()
		"hub":
			var lines: Array = HUB_PROMPTS[_era]
			return {"pages": _fmt_pages([lines[randi() % lines.size()]]), "expr": "neutral", "choices": _hub_choices(), "menu": "Choose a Topic", "menu_only": true}

		# ---- News ----
		"news":
			var q: String = str(_pick("[i]{name} nods, signalling you to ask.[/i]", "[i]{name} brushes the dust off their hands and turns to you.[/i]"))
			return {"pages": _fmt_pages([q, str(_pick("“What news do you want to hear?”", "“What news are you after?”"))]), "expr": "neutral",
				"choices": [_go("About Food Stores", "news_food"), _go("About Safety & Wood", "news_safe"), _go("About Weather & Seasons", "news_season"), _back_choice()]}
		"news_food":
			var mood: int = 0 if f < 8 else (1 if f < 30 else 2)
			var paleo_txt: Array = [
				["[i]{name} rubs their belly and slowly shakes their head.[/i]", "“The dried meat is nearly gone—only {food} portions left. The hunters come back empty-handed. If the game doesn't come, we'll be chewing bitter roots.”"],
				["“Enough for a few nights ({food} portions). But don't get careless; the deer herd can move any time.”"],
				["[i]{name} laughs and points at the pile of smoked meat.[/i]", "“The stores are full—{food} portions! No child cries from hunger tonight. May the spirits of the hunt stay kind to us.”"]
			]
			var neo_txt: Array = [
				["[i]{name} opens the granary and shows the nearly empty bottom of the basket.[/i]", "“The granary has only {food} portions left. The harvest isn't here yet, and the mouths to feed keep growing.”"],
				["“Supplies are enough ({food} portions), as long as the harvest doesn't fail. But I'd rest easier with a fuller granary.”"],
				["[i]{name} pats the neat rows of storage jars.[/i]", "“The granary is overflowing—{food} portions! We can share, even trade the surplus with other villages.”"]
			]
			var all: Array = _pick(paleo_txt, neo_txt)
			return {"pages": _fmt_pages(all[mood]), "expr": ["doubtful", "neutral", "happy"][mood],
				"choices": [_go("About Safety & Wood", "news_safe"), _go("About Weather & Seasons", "news_season"), _back_choice()]}
		"news_safe":
			var low_wood: bool = w < 10
			var p_txt: Array = [
				["[i]{name} throws the last twig on the fire and looks at the dark outside the cave.[/i]", "“Firewood is running low—{wood} pieces. A small fire invites eyes in the dark. The leopard smells weakness.”"],
				["“The fire burns big ({wood} wood in store). The leopard only dares to watch from far off. Sleep well tonight.”"]
			]
			var n_txt: Array = [
				["[i]{name} checks the fence, leaning on a few sides.[/i]", "“Only {wood} pieces of wood, and the fence isn't finished. Wolves have circled the animal pen a few times already.”"],
				["“The fence is sturdy and there's enough wood ({wood}). The animals are safe, and so are the children playing at the edge of the field.”"]
			]
			var set_txt: Array = _pick(p_txt, n_txt)
			var idx: int = 0 if low_wood else 1
			return {"pages": _fmt_pages(set_txt[idx]), "expr": "anxious" if low_wood else "proud",
				"choices": [_go("About Food Stores", "news_food"), _go("About Weather & Seasons", "news_season"), _back_choice()]}
		"news_season":
			var sl: Array = SEASON_LINES[_era]
			var pages: Array = (sl[randi() % sl.size()] as Array).duplicate()
			pages.append(_trait_line())
			return {"pages": _fmt_pages(pages), "expr": "neutral",
				"choices": [_go("About Food Stores", "news_food"), _go("About Safety & Wood", "news_safe"), _back_choice()]}

		# ---- Work ----
		"work":
			var need: String = "food" if f < 15 else ("wood" if w < 15 else "none")
			var txt: Dictionary = {
				ERA_PALEO: {
					"food": ["[i]{name} rubs a spearhead and sighs.[/i]", "“My work is following tracks, sharpening stone, and waiting. But we have more mouths than meat. If you can, send more people to hunt.”"],
					"wood": ["[i]{name} points at the shrinking pile of sticks.[/i]", "“I look for dry wood every day, but the fire is hungry. Please, put more hands on gathering wood.”"],
					"none": ["[i]{name} shows off flakes of freshly split flint.[/i]", "“Today is quiet. I'm getting hide, bone and stone ready for new tools. If there's a tool you need, tell me.”"]
				},
				ERA_NEO: {
					"food": ["[i]{name} wipes away sweat, looking at beds still young and green.[/i]", "“I've weeded and watered since morning. But fields take time, and the granary is running low. Add more farmers and don't miss the sowing season.”"],
					"wood": ["[i]{name} points at an unfinished house post.[/i]", "“Another hut is planned, but there isn't enough wood. Please, send people to fell trees in the forest.”"],
					"none": ["[i]{name} turns a simple potter's wheel, smiling.[/i]", "“Work is going well. I'm trying a new pattern for the jars—maybe we can trade them with the neighbouring village.”"]
				}
			}
			var mood2: int = {"food": 0, "wood": 0, "none": 2}[need]
			return {"pages": _fmt_pages(txt[_era][need]), "expr": "anxious" if need != "none" else "happy",
				"choices": [
					_act("Promise to Sort Out Supplies (+2 relation)", "work_promise", not _flags.get("promise", false), "Only once per conversation"),
					_act("Tell Them to Rest a While (+1 relation)", "work_rest", not _flags.get("rest", false), "Only once per conversation"),
					_back_choice()]}

		# ---- Ancestor stories ----
		"lore", "lore_next":
			var db: Array = LORE[_era]
			var pick: int = randi() % db.size()
			if db.size() > 1:
				while pick == _lore_idx:
					pick = randi() % db.size()
			_lore_idx = pick
			var entry: Dictionary = db[pick]
			return {"pages": _fmt_pages(entry["pages"]), "expr": "neutral",
				"choices": [_go("What Does the Story Mean?", "lore_moral"), _go("Tell Another Story", "lore_next"), _back_choice()]}
		"lore_moral":
			var entry2: Dictionary = (LORE[_era] as Array)[maxi(_lore_idx, 0)]
			return {"pages": _fmt_pages([entry2["moral"]]), "expr": "proud",
				"rel_delta": 2, "once": "lore_bonus",
				"choices": [_go("Tell Another Story", "lore_next"), _back_choice()]}

		# ---- Advice ----
		"advice":
			var pages2: Array
			if w < 10:
				pages2 = _pick(
					["[i]{name} looks at the weak fire.[/i]", "“My advice is simple: never let the fire die. Keep more than ten pieces of wood. Without fire, nothing is safe—not from the cold, not from fangs.”"],
					["[i]{name} touches a rotting fence post.[/i]", "“Don't put it off: wood is the base of everything—houses, fences, the hearth. Keep more than ten pieces before you build anything else.”"])
			elif f < 10:
				pages2 = _pick(
					["[i]{name} thinks, scratching their head.[/i]", "“Hunger makes people reckless and weak. Put food before anything else. Full bellies, calm tribe.”"],
					["[i]{name} kneels and picks up a handful of soil.[/i]", "“Put the fields and the granary first. With food secure, the village can think about tools, jars and trade.”"])
			else:
				pages2 = _pick(
					["[i]{name} gazes at the starry sky for a long time.[/i]", "“We still live off what nature gives us today. If one day we learn to plant and to tame animals, we won't have to follow the tracks of our prey anymore.”", "“That would be a big change. But maybe you'll be the one to lead it.”"],
					["[i]{name} looks far off toward the hills.[/i]", "“Our village is steady now. But the neighbouring village is growing too—and a full granary invites envy. Think about trade and fences, not just the harvest.”"])
			return {"pages": _fmt_pages(pages2), "expr": "proud",
				"choices": [_go("Hear an Ancestor Tale", "lore"), _back_choice()]}

		# ---- Getting to know someone ----
		"about":
			var back_story: String = str(_pick(
				"“I was born when the last snow melted. My tribe was broken up by a wolf pack. Since then I've wandered, looking for a fire that won't go out.”",
				"“We used to harvest together in the river valley. A flood swept our granary away. Since then I've looked for fertile land that doesn't change so easily.”"))
			var ch: Array = [_go("Hear a Story", "lore")]
			if not _is_recruited():
				ch.append(_act("Invite to Join the Village", "recruit"))
			ch.append(_back_choice())
			return {"pages": _fmt_pages(["[i]{name} thinks for a moment, choosing their words.[/i]", _trait_line(), back_story]), "expr": "pensive", "choices": ch}

		# ---- Foreign village talk ----
		"fv_about":
			return {"pages": _fmt_pages([str(_pick("“What do you want to know about {village}? Ask, but mind your words.”", "“Ask about {village} if you like. We don't have many secrets—except how full the granary is.”"))]), "expr": "neutral",
				"choices": [_go("Village History", "fv_history"), _go("Customs & Ways", "fv_customs"), _go("Dangers Nearby", "fv_threat"), _back_choice()]}
		"fv_history":
			var h_p: Array = [
				["[i]{name} stares into the fire as if seeing the past.[/i]", "“{village} began with three families who lived through a long winter. We survived because we didn't leave the weak behind.”"],
				["“Our elders once clashed with the tribe across the river. Peace came after the two leaders shared meat in the middle of the valley.”"]
			]
			var h_n: Array = [
				["[i]{name} runs a hand along the ageing wooden fence.[/i]", "“{village} was built after a flood forced us out of the valley. We chose high ground, and we haven't lost our seed since.”"],
				["“Our first chief was a woman weaver. She traded cloth and jars for seed from far-off villages.”"]
			]
			var hh: Array = _pick(h_p, h_n)
			return {"pages": _fmt_pages(hh[randi() % hh.size()]), "expr": "proud", "choices": [_go("Customs & Ways", "fv_customs"), _go("Dangers Nearby", "fv_threat"), _back_choice()]}
		"fv_customs":
			var cu_p: Array = ["[i]{name} shows the necklace of fangs around their neck.[/i]", "“Every hunter who brings down big prey gets one fang. This necklace is the story of my life. A stranger who brings meat as a gift is always welcome.”"]
			var cu_n: Array = ["[i]{name} points at the woven pattern on the hut wall.[/i]", "“Every family has its own pattern on its pots and cloth. Trading a jar with another family's pattern is the highest sign of friendship in our village.”"]
			return {"pages": _fmt_pages(_pick(cu_p, cu_n)), "expr": "happy", "choices": [_go("Village History", "fv_history"), _go("Dangers Nearby", "fv_threat"), _back_choice()]}
		"fv_threat":
			var vr: int = _village_relation()
			var open_up: bool = vr >= 40
			var th_p: Array = [
				["[i]{name} glances left and right before answering.[/i]", "“That's not for a stranger's ears. Come back when our fires know each other.”"],
				["[i]{name} lowers their voice.[/i]", "“A big wolf pack circles the western valley. Don't go that way at dusk. We lost two hunters there.”"]
			]
			var th_n: Array = [
				["[i]{name} glances left and right before answering.[/i]", "“I can't reveal how the village is defended to someone we don't know.”"],
				["[i]{name} lowers their voice.[/i]", "“There's a band of hungry wanderers in the northern forest. Twice they've tried to steal seed from our granary. Be careful.”"]
			]
			var tt: Array = _pick(th_p, th_n)
			return {"pages": _fmt_pages(tt[1 if open_up else 0]), "expr": "anxious" if open_up else "doubtful",
				"choices": [_go("Village History", "fv_history"), _go("Customs & Ways", "fv_customs"), _back_choice()]}
		"fv_alliance":
			var vr2: int = _village_relation()
			if not _is_chief():
				return {"pages": _fmt_pages([str(_pick("“I'm only a hunter. Bonds between tribes... talk to our Chief.”", "“Pacts between villages aren't my place. Talk to our Chief.”"))]), "expr": "doubtful", "choices": [_back_choice()]}
			if vr2 < 30:
				return {"pages": _fmt_pages(["[i]{name} shakes their head firmly.[/i]", str(_pick("“An alliance? You've never even shared meat with us. Prove your good intent first.”", "“An alliance? We haven't even traded seed yet. Friendship is planted, not asked for.”"))]), "expr": "doubtful", "choices": [_back_choice()]}
			if vr2 < 60:
				return {"pages": _fmt_pages(["[i]{name} thinks for a long time, fidgeting with their fingers.[/i]", str(_pick("“We're starting to trust you, but not enough. A tribute or two more, and maybe our council will agree.”", "“We're weighing it up. A few more fair trades, and I'll talk the elders into agreeing.”"))]), "expr": "neutral", "choices": [_go("How Can I Earn Your Trust?", "fv_trust_hint"), _back_choice()]}
			return {"pages": _fmt_pages(["[i]{name} stands, looks at you for a long time, then nods.[/i]", str(_pick("“Our blood and yours have shared a fire. If you propose a pact, I'll take it to the council with pride.”", "“Our village and yours have shared a lot. I'm ready to take this pact of friendship to the elders.”"))]), "expr": "happy",
				"choices": [_act("Propose a Pact of Friendship", "village_alliance", not _flags.get("alliance", false)), _back_choice()]}
		"fv_trust_hint":
			return {"pages": _fmt_pages([str(_pick("“Bring meat as a gift, listen to our stories, and share what you know about fire and hunting. People trust the generous.”", "“Trade fairly, send tribute from your harvest, and swap knowledge of seeds. Trust is like a plant—it needs water every day.”"))]), "expr": "proud", "choices": [_back_choice()]}
	return {"pages": ["..."], "expr": "neutral", "choices": [_back_choice()]}

# ------------------------------------------------------------------------------
## Shows menu node [param node]: sets pages, choices, menu title and expression, refreshes the header, plays the
## portrait pop and starts typing page 0. A "menu_only" node presents its choices at once. [param node] may carry
## rel_delta (relationship change) with an optional "once" flag name.
func _show_node(node: Dictionary) -> void:
	_pages = node.get("pages", ["..."])
	_page_idx = 0
	_pending_choices = node.get("choices", [])
	_menu_text = str(node.get("menu", ""))
	_current_expression = _shown_face(str(node.get("expr", _current_expression)))
	_clear_choices()
	_apply_node_effects(node)
	_refresh_npc_header_and_portrait()
	_pop_portrait()
	_show_page(0)
	if node.get("menu_only", false) == true:
		_present_choices()

## Applies a node's relationship change (rel_delta), once per conversation when it has a "once" flag.
func _apply_node_effects(node: Dictionary) -> void:
	var d: int = int(node.get("rel_delta", 0))
	if d == 0:
		return
	var once: String = str(node.get("once", ""))
	if once != "":
		if _flags.get(once, false):
			return
		_flags[once] = true
	_change_rel(d)

## Changes the relationship by [param d]: the village relation for a foreigner (VillageDiplomacyManager), else the
## villager's own. With [param show] a floating +/- number appears.
func _change_rel(d: int, show: bool = true) -> void:
	if not is_instance_valid(_current_npc):
		return
	var before: int = _rel_value()
	if _is_foreign():
		var vm: Node = _vmgr()
		if vm and _village_id() != "":
			vm.call("modify_village_relation", _village_id(), d)
	elif _current_npc.has_method("change_relationship"):
		_current_npc.call("change_relationship", d)
	var after: int = _rel_value()
	if show:
		_show_rel_delta(after - before)

## Floating number for a relationship change [param delta] (pink for gains, red for losses).
func _show_rel_delta(delta: int) -> void:
	if delta > 0:
		_spawn_float("+%d" % delta, Color("#fda4af"))
	elif delta < 0:
		_spawn_float("%d" % delta, Color("#f87171"))

## Shows page [param i] and starts typing it; the hint line says how to advance or, on the last page, choose.
func _show_page(i: int) -> void:
	_page_idx = i
	var is_last: bool = (i >= _pages.size() - 1)
	_hint_lbl.text = ("[Click / Space] Continue" if not is_last else "[↑↓] Choose  •  [Enter] Confirm  •  [1-9] Shortcut  •  [Esc] Close")
	_start_typewriter(str(_pages[i]))

## Starts revealing [param text_str] letter by letter.
func _start_typewriter(text_str: String) -> void:
	_dialogue_text.text = text_str
	_dialogue_text.visible_characters = 0
	_plain_text = _dialogue_text.get_parsed_text()
	_visible_chars = 0.0
	_last_count = 0
	_pause_t = 0.0
	_is_typing = true

## Reveals the whole page at once and runs the end-of-typing step.
func _finish_typing() -> void:
	_dialogue_text.visible_characters = -1
	_is_typing = false
	_on_typing_finished()

## After the last page has been typed, shows the choices.
func _on_typing_finished() -> void:
	if _page_idx >= _pages.size() - 1 and _choice_buttons.is_empty():
		_present_choices()

## Click/Space: finishes typing the page, or goes to the next page.
func _advance() -> void:
	if _is_typing:
		_finish_typing()
	elif _page_idx < _pages.size() - 1:
		_play_blip(0.8)
		_show_page(_page_idx + 1)

# ------------------------------------------------------------------------------
# CHOICES
# ------------------------------------------------------------------------------
## Removes all choice buttons (the menu title label is kept).
func _clear_choices() -> void:
	for child in _choices_vbox.get_children():
		if child == _menu_title:
			continue
		child.queue_free()
	_choice_buttons.clear()
	_menu_title.visible = false

## Builds a button for each pending choice with a staggered fade-in, highlights the first enabled one, and ignores
## input for 250 ms so a click on the last page does not pick a choice.
func _present_choices() -> void:
	_clear_choices()
	var list: Array = _pending_choices.duplicate()
	if list.is_empty():
		list.append(_act("End the Conversation", "close"))
	if _menu_text != "":
		_menu_title.text = _menu_text
		_menu_title.visible = true
	for i in range(list.size()):
		var ch: Dictionary = list[i]
		var btn := _create_choice_button(str(ch.get("label", "")), ch.get("enabled", true) == true, i)
		var hint: String = str(ch.get("hint", ""))
		btn.tooltip_text = hint if hint != "" else str(ch.get("label", ""))
		btn.pressed.connect(func() -> void: _on_choice_pressed(ch))
		btn.mouse_entered.connect(func() -> void:
			_selected_choice_idx = i
			_refresh_choice_highlights()
		)
		btn.modulate.a = 0.0
		btn.scale = Vector2(0.88, 1.0)
		btn.pivot_offset = Vector2(btn.custom_minimum_size.x, 15.0)
		_choices_vbox.add_child(btn)
		_choice_buttons.append(btn)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(btn, "modulate:a", 1.0, 0.20).set_delay(0.04 * float(i))
		tw.tween_property(btn, "scale:x", 1.0, 0.26).set_delay(0.04 * float(i)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_selected_choice_idx = 0
	for j in range(_choice_buttons.size()):
		if not _choice_buttons[j].disabled:
			_selected_choice_idx = j
			break
	_choice_ready_ms = Time.get_ticks_msec() + 250
	_refresh_choice_highlights()

## One styled choice button ([param label_txt], [param is_enabled], 0-based [param idx]) in the current era's look.
func _create_choice_button(label_txt: String, is_enabled: bool, idx: int) -> Button:
	var btn := Button.new()
	btn.set_meta("label", label_txt)
	btn.set_meta("idx", idx)
	btn.text = "   %d  %s" % [idx + 1, label_txt]
	btn.disabled = not is_enabled
	btn.custom_minimum_size = Vector2(372, 30)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_NONE
	btn.clip_text = true
	btn.add_theme_font_size_override("font_size", 13)

	var rr: Array = _theme["radius"]
	var st_normal := StyleBoxFlat.new()
	st_normal.bg_color = _c("choice_bg")
	st_normal.border_color = Color(_c("choice_edge"), 0.65)
	st_normal.border_width_left = 7
	st_normal.border_width_bottom = 3
	if _era == ERA_NEO:
		st_normal.border_width_top = 1
		st_normal.border_width_right = 1
		st_normal.set_corner_radius_all(12)
	else:
		st_normal.corner_radius_top_left = 2
		st_normal.corner_radius_top_right = int(rr[1]) - 4
		st_normal.corner_radius_bottom_right = 3
		st_normal.corner_radius_bottom_left = int(rr[3]) - 4
	st_normal.content_margin_left = 16
	st_normal.content_margin_right = 14
	st_normal.content_margin_top = 4
	st_normal.content_margin_bottom = 4

	var st_hover: StyleBoxFlat = st_normal.duplicate()
	st_hover.bg_color = _c("choice_hover")
	st_hover.border_color = _c("accent")
	st_hover.border_width_left = 10

	var st_disabled: StyleBoxFlat = st_normal.duplicate()
	st_disabled.bg_color = Color(0.12, 0.12, 0.13, 0.7)
	st_disabled.border_color = Color(0.4, 0.4, 0.4, 0.35)

	btn.set_meta("st_normal", st_normal)
	btn.set_meta("st_hover", st_hover)
	btn.add_theme_stylebox_override("normal", st_normal)
	btn.add_theme_stylebox_override("hover", st_hover)
	btn.add_theme_stylebox_override("pressed", st_hover)
	btn.add_theme_stylebox_override("disabled", st_disabled)
	btn.add_theme_color_override("font_color", _c("text"))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color("#8b8f98"))
	return btn

## Marks the keyboard/mouse-selected choice with an arrow and the hover style.
func _refresh_choice_highlights() -> void:
	for i in range(_choice_buttons.size()):
		var btn: Button = _choice_buttons[i]
		if not is_instance_valid(btn) or btn.disabled:
			continue
		var is_selected: bool = (i == _selected_choice_idx)
		btn.add_theme_stylebox_override("normal", btn.get_meta("st_hover") if is_selected else btn.get_meta("st_normal"))
		btn.text = "%s%d  %s" % ["▶ " if is_selected else "   ", i + 1, str(btn.get_meta("label"))]

# ------------------------------------------------------------------------------
# ACTIONS
# ------------------------------------------------------------------------------
## A choice button was pressed: "goto" choices change menu node, others run their action string.
func _on_choice_pressed(ch: Dictionary) -> void:
	if _closing:
		return
	_play_blip(0.7)
	if ch.has("goto"):
		_navigate(str(ch["goto"]))
		return
	_run_action(str(ch.get("action", "")))

## True when menu nodes [param a] and [param b] belong to the same NAV_FAMILIES group.
func _in_same_family(a: String, b: String) -> bool:
	for fam in NAV_FAMILIES:
		if a in fam and b in fam:
			return true
	return false

## Goes to menu node [param target] ("__back" pops the stack, "hub" clears it) and shows it.
func _navigate(target: String) -> void:
	if target == "__back":
		target = str(_nav_stack.pop_back()) if not _nav_stack.is_empty() else "hub"
	elif not (target in NO_PUSH) and target != _current_node_id and not _in_same_family(_current_node_id, target):
		_nav_stack.append(_current_node_id)
	if target == "hub":
		_nav_stack.clear()
	_current_node_id = "lore" if target == "lore_next" else target
	_show_node(_get_node(target))

## Shows the result [param msg_pages] of an action, then the choices of the menu it came from (confirm pages
## fall back to the conflict menu).
func _show_result(msg_pages: Array, expr: String) -> void:
	var nid: String = _current_node_id
	if nid == "confirm_hostile" or nid == "confirm_expel":
		nid = "conflict"
		_current_node_id = nid
		if not _nav_stack.is_empty():
			_nav_stack.pop_back()
	var nd: Dictionary = _get_node(nid)
	_show_node({"pages": msg_pages, "expr": expr, "choices": nd.get("choices", []), "menu": nd.get("menu", "")})

## Runs action string [param action] ("name" or "name|arg|arg"): social acts, band orders, tone switch, expel,
## village trade/chat/knowledge/alliance, player jobs, recruit, praise, and the parameterised _do_* actions.
## Shows the result with the relationship change.
func _run_action(action: String) -> void:
	if not is_instance_valid(_current_npc):
		close_dialogue()
		return

	var p: PackedStringArray = action.split("|")
	var vm: Node = _vmgr()
	var vid: String = _village_id()
	var vname: String = _village_name()
	var before: int = _rel_value()
	var msg: Array = []
	var expr: String = "neutral"

	match p[0]:
		"close":
			close_dialogue()
			return
		"social":
			_do_social(str(p[1]))
			return
		"band":
			_do_band(str(p[1]))
			return
		"rom":
			_do_romance(str(p[1]), str(p[2]) if p.size() > 2 else "")
			return
		"tone":
			var n: int = maxi(Rulesets.social().tones.size(), 1)
			_tone = (_tone + 1) % n
			_show_node({"pages": _fmt_pages(["[i]You will speak in a %s tone.[/i]" % _tone_def().get("label", "plain").to_lower()]), "expr": _current_expression, "choices": _hub_choices(), "menu": "Choose a Topic"})
			return
		"expel":
			_expel_flow()
			return
		"village_trade":
			close_dialogue()
			if vm and vid != "":
				vm.call("open_trade_window", vid)
			return
		"pjob_take":
			if GameManager.take_job(str(p[1]), vid):
				msg = ["“Good. From today you're %s for %s. Meet the work target every month; I'll pay your wage at the end of it.”" % [str(Rulesets.job(str(p[1]))["name"]), vname]]
				expr = "happy"
			else:
				msg = ["“Not now. We don't know you well enough yet.”"]
				expr = "doubtful"
		"pjob_deliver":
			var taken: Dictionary = GameManager.deliver_job_quota()
			if taken.is_empty():
				msg = ["[i]You haven't brought anything to hand over yet.[/i]"]
				expr = "doubtful"
			else:
				var resource_remaining: Dictionary = GameManager.job.remaining()
				var craft_remaining: Dictionary = GameManager.job.remaining_crafts()
				var progress_message: String = ""
				if resource_remaining.is_empty() and craft_remaining.is_empty():
					progress_message = "This month's whole target is met."
				elif not resource_remaining.is_empty() and not craft_remaining.is_empty():
					progress_message = "Still short %s, and you still need to make %s." % [_res_list(resource_remaining), _craft_icons(craft_remaining)]
				elif not resource_remaining.is_empty():
					progress_message = "Still short %s." % _res_list(resource_remaining)
				else:
					progress_message = "The materials are all in. You still need to make %s." % _craft_icons(craft_remaining)
				msg = ["[i]You hand over %s.[/i]" % _res_list(taken), "“Good. %s”" % progress_message]
				expr = "happy"
		"pjob_quit":
			var old: String = GameManager.job.title(GameManager.job.job_id)
			GameManager.quit_job()
			msg = ["“So you're quitting as %s? What a shame.”" % old]
			expr = "doubtful"
		"village_chat":
			var nr: int = int(vm.call("modify_village_relation", vid, 4)) if (vm and vid != "") else 4
			msg = ["The people of %s enjoy trading news with you! Village relations are now %d/100." % [vname, nr]]
			expr = "proud"
		"village_knowledge":
			_flags["knowledge"] = true
			if vm and vid != "":
				vm.call("modify_village_relation", vid, 6)
			msg = _fmt_pages([
				str(_pick("[i]You crouch around the fire together, showing each other how to strike sparks and drive game.[/i]", "[i]You compare seeds and pottery patterns, trading little secrets.[/i]")),
				str(_pick("“Clever trick! Our tribe will talk about this for days.”", "“Your way of keeping seed is excellent. Our planters will be delighted.”"))])
			expr = "happy"
		"village_alliance":
			_flags["alliance"] = true
			var res_a: Variant = null
			if vm and vm.has_method("propose_alliance"):
				res_a = vm.call("propose_alliance", vid)
			if res_a is Dictionary and (res_a as Dictionary).has("msg"):
				msg = [str((res_a as Dictionary)["msg"])]
			else:
				if vm and vid != "":
					vm.call("modify_village_relation", vid, 5)
				msg = ["[i]The council of %s confers, then one by one they nod in agreement.[/i]" % vname, "A pact of friendship is agreed! The bond between the two villages grows stronger."]
			expr = "happy"
		"chat":
			var reply: String = str(_current_npc.call("interact_chat")) if _current_npc.has_method("interact_chat") else "Nice talking with you!"
			msg = [reply]
			expr = "proud"
		"recruit":
			var res3: Dictionary = _current_npc.call("attempt_recruit") if _current_npc.has_method("attempt_recruit") else {}
			var ok: bool = (res3.get("success", false) == true)
			msg = [str(res3.get("msg", ""))]
			if not ok:
				msg.append(str(_pick("[i]{name} slowly shakes their head. Maybe with more trust—food, wood, or a good talk—they'll change their mind.[/i]", "[i]{name} slowly shakes their head. Maybe with more trust—gifts or a good talk—they'll change their mind.[/i]")).format(_ctx()))
			expr = "happy" if ok else "doubtful"
		"praise":
			_flags["praise"] = true
			_change_rel(5, false)
			msg = ["%s: “Thank you for the kind words, Chief! It makes me want to work even harder!”" % _npc_name()]
			expr = "happy"
		"gift", "tribute", "task", "job", "duty", "conflict":
			var r: Dictionary = {}
			match p[0]:
				"gift": r = _do_gift(str(p[1]), int(p[2]))
				"tribute": r = _do_tribute(str(p[1]), int(p[2]), int(p[3]))
				"task": r = _do_task(str(p[1]))
				"job": r = _do_job(str(p[1]))
				"duty": r = _do_duty(str(p[1]))
				"conflict": r = _do_conflict(str(p[1]))
			msg = r.get("msg", [])
			expr = str(r.get("expr", "neutral"))
		_:
			return

	_show_rel_delta(_rel_value() - before)
	_show_result(msg, expr)

# ==============================================================================
# PER-FRAME PROCESSING
# ==============================================================================
## Pick the frame to show: a blink while the eyes are closed, else the mouth frame for the
## letter being typed, else the expression's still face. Only frames already built are
## shown; the rest are queued by the generator and appear when ready.
func _update_portrait_frame(delta: float) -> void:
	if not is_instance_valid(_current_npc) or _portrait_rect == null:
		return
	var gen := _get_portrait_gen()
	if gen == null:
		return
	# blink timer
	_blink_cd -= delta
	if _blink_left > 0.0:
		_blink_left -= delta
	elif _blink_cd <= 0.0 and delta > 0.0:
		_blink_left = BLINK_TIME
		_blink_cd = randf_range(BLINK_GAP_MIN, BLINK_GAP_MAX)
	# mouth follows the typed letters: a vowel opens wide, another letter a little, a space
	# or punctuation closes; changes are spaced so the mouth does not flicker
	_mouth_t -= delta
	if _mouth_t <= 0.0:
		_mouth_t = MOUTH_STEP_SEC
		if _is_typing and _last_count > 0 and _last_count <= _plain_text.length():
			var ch: String = _plain_text.substr(_last_count - 1, 1)
			if ch == " " or ch == "." or ch == "," or ch == "!" or ch == "?" or ch == "-" or ch == "
":
				_mouth_variant = ""
			elif VOWELS.find(ch) >= 0:
				_mouth_variant = "m2"
			else:
				_mouth_variant = "m1"
		else:
			_mouth_variant = ""
	var want: String = _current_expression
	if _blink_left > 0.0:
		want = _current_expression + "#b"
	elif _mouth_variant != "":
		want = _current_expression + "#" + _mouth_variant
	if want == _frame_key:
		return
	var tex: Variant = gen.call("get_cached_portrait", _current_npc, want)
	if tex == null:
		return
	_frame_key = want
	_portrait_rect.texture = tex

## Per frame while the overlay is visible: animates the portrait (breathing, talking bounce, blinks), flickers the
## glow, redraws the decorations, bobs the "next page" marker and runs the typewriter with punctuation pauses and blips.
func _process(delta: float) -> void:
	if not _root.visible:
		return

	_anim_time += delta
	var t: float = _anim_time

	# Portrait: breathe, talk, sway
	_talk = lerpf(_talk, 1.0 if _is_typing else 0.0, minf(1.0, delta * 8.0))
	_update_portrait_frame(delta)
	_portrait_rect.pivot_offset = Vector2(_portrait_rect.size.x * 0.5, _portrait_rect.size.y)
	var breathe: float = sin(t * 2.2)
	_portrait_rect.scale = Vector2(1.0 - breathe * 0.004 + _punch * 0.05, 1.0 + breathe * 0.010 - _punch * 0.06)
	_portrait_rect.position.y = -absf(sin(t * 14.0)) * 2.2 * _talk + sin(t * 2.6) * 1.5
	_portrait_rect.rotation = sin(t * 1.3) * 0.004 + sin(t * 11.0) * 0.006 * _talk

	# Light: flickering fire (paleo) or breathing sun (neo)
	var flick: float
	if _era == ERA_PALEO:
		flick = 0.78 + 0.14 * sin(t * 7.3) + 0.08 * sin(t * 13.1 + 1.3) + 0.05 * sin(t * 23.7)
	else:
		flick = 0.92 + 0.08 * sin(t * 0.8)
	var gc: Color = _c("glow")
	_glow.modulate = Color(gc.r, gc.g, gc.b, gc.a * flick)
	if _box_style:
		_box_style.shadow_size = int(10.0 + 5.0 * flick)

	# Decorations are redrawn every frame (they animate)
	_scene_deco.queue_redraw()
	_portrait_deco.queue_redraw()
	_deco_back.queue_redraw()
	_deco_front.queue_redraw()

	# "More pages" indicator
	var more: bool = (not _is_typing) and (_page_idx < _pages.size() - 1)
	_next_indicator.visible = more
	if more:
		var bob: float = sin(t * 7.0) * 3.0
		_next_indicator.offset_top = -52.0 + bob
		_next_indicator.offset_bottom = -30.0 + bob

	# Typewriter: pauses after punctuation, a blip every second letter
	if _is_typing:
		if _pause_t > 0.0:
			_pause_t -= delta
		else:
			_visible_chars += delta * float(_theme.get("speed", 42.0))
			var target: int = int(_visible_chars)
			var total: int = _dialogue_text.get_total_character_count()
			while _last_count < target and _last_count < total:
				var ch: String = _plain_text.substr(_last_count, 1)
				_last_count += 1
				if ch != " " and ch != "\n" and _last_count % 2 == 0:
					_play_blip(_voice_pitch)
				if ch in ".!?…":
					_pause_t = 0.22
					_visible_chars = float(_last_count)
					break
				elif ch in ",;:—":
					_pause_t = 0.10
					_visible_chars = float(_last_count)
					break
			if _last_count >= total:
				_finish_typing()
			else:
				_dialogue_text.visible_characters = _last_count

# ==============================================================================
# INPUT
# ==============================================================================
## A left click on the dialogue card advances the text.
func _on_dialogue_box_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_advance()
		get_viewport().set_input_as_handled()

## Presses the highlighted choice (ignored in the first 250 ms after the choices appear).
func _activate_selected() -> void:
	if Time.get_ticks_msec() < _choice_ready_ms:
		return
	if _selected_choice_idx >= 0 and _selected_choice_idx < _choice_buttons.size():
		var btn: Button = _choice_buttons[_selected_choice_idx]
		if is_instance_valid(btn) and not btn.disabled:
			btn.pressed.emit()

## Keyboard control while open: Esc closes, Up/W and Down/S move the highlight, Space/Enter/E advance or confirm,
## 1-9 pick a choice directly (once the text is fully shown).
func _input(event: InputEvent) -> void:
	if not _root.visible or _closing:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var kc: int = event.keycode
		if kc == KEY_ESCAPE:
			close_dialogue()
			get_viewport().set_input_as_handled()
		elif kc in [KEY_UP, KEY_W]:
			if _choice_buttons.size() > 0:
				_selected_choice_idx = (_selected_choice_idx + _choice_buttons.size() - 1) % _choice_buttons.size()
				_refresh_choice_highlights()
				_play_blip(1.3)
			get_viewport().set_input_as_handled()
		elif kc in [KEY_DOWN, KEY_S]:
			if _choice_buttons.size() > 0:
				_selected_choice_idx = (_selected_choice_idx + 1) % _choice_buttons.size()
				_refresh_choice_highlights()
				_play_blip(1.3)
			get_viewport().set_input_as_handled()
		elif kc in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E]:
			if _is_typing or _page_idx < _pages.size() - 1:
				_advance()
			else:
				_activate_selected()
			get_viewport().set_input_as_handled()
		elif kc >= KEY_1 and kc <= KEY_9:
			var n: int = kc - KEY_1
			if not _is_typing and _page_idx >= _pages.size() - 1 and n < _choice_buttons.size():
				_selected_choice_idx = n
				_refresh_choice_highlights()
				_activate_selected()
			get_viewport().set_input_as_handled()

# ==============================================================================
# Romance (the "Student in the Modern City" scenario; rules in sim/social/romance.gd)
# ==============================================================================
## The romance settings of the ruleset (rules.json "romcom" over Romance.DEFAULTS).
func _rom_settings() -> Dictionary:
	return Romance.settings(Rulesets.rules().get("romcom", {}))

## True when the player may court the current villager: a student scenario, not family, and
## Romance.allowed for the two ages (peers under 18 at most 2 years apart; never adult-minor).
func _rom_offered() -> bool:
	if not GameManager.is_student() or not is_instance_valid(_current_npc) or _kin_role() != "":
		return false
	return Romance.allowed(GameManager.get_chief_age(), NpcInfoCard.npc_age(_current_npc), _rom_settings())

## The current villager's romance record (created on first use).
func _rom() -> Dictionary:
	var key: String = PlayerAffection.key_of(_current_npc)
	if not GameManager.romance.has(key):
		GameManager.romance[key] = {"feeling": 0, "partner": false, "last": {}, "dates": 0, "name": _npc_name()}
	return GameManager.romance[key]

## Hours since the world began: the day count and the hour of the day.
func _rom_now() -> float:
	return float(GameManager.game_day()) * 24.0 + TimeManager.hour

## True when act [param kind] was done with the current villager less than its cooldown ago.
func _rom_resting(kind: String) -> bool:
	var last: Variant = (_rom()["last"] as Dictionary).get(kind, null)
	return last != null and _rom_now() - float(last) < float((_rom_settings()["cooldown_hours"] as Dictionary).get(kind, 0.0))

## One authored passage of rules.json "romcom" "lines" [param key], the name filled in.
func _rom_lines(key: String) -> Array:
	var opts: Array = (_rom_settings()["lines"] as Dictionary).get(key, [])
	if opts.is_empty():
		return ["..."]
	var out: Array = []
	for line in opts[randi() % opts.size()]:
		out.append(str(line).replace("{name}", _npc_name()))
	return out

## The romance menu: chat, compliment, ask out, confess or, for a sweetheart, part as friends.
func _node_romance() -> Dictionary:
	var r: Dictionary = _rom()
	var s: Dictionary = _rom_settings()
	var feeling: int = int(r["feeling"])
	var c: Array = []
	c.append(_act("Just hang out and chat", "rom|chat", not _rom_resting("chat"), "You just chatted; maybe later."))
	if not bool(r["partner"]):
		c.append(_act("Pay them a compliment", "rom|praise", not _rom_resting("praise"), "Not too often, or it gets weird."))
	c.append(_act("Ask them out", "rom|date", not _rom_resting("date"), "You already went out together today."))
	if not bool(r["partner"]):
		c.append(_act("Confess your feelings", "rom|confess", feeling >= int(s["confess_from"]), "Not close enough yet (need ♥ %d)." % int(s["confess_from"])))
	else:
		c.append(_act("Break up on good terms", "rom|break_up"))
	c.append(_back_choice())
	var status: String = "Your sweetheart ♥" if bool(r["partner"]) else "%s · ♥ %d" % [Romance.band(feeling, s), feeling]
	return {"pages": [ "[i]%s — %s[/i]" % [_npc_name(), status]], "expr": "neutral", "choices": c, "menu": "Romance", "menu_only": true}

## The date places: each a choice; the price, if any, from rules.json "romcom" "costs".
func _node_place() -> Dictionary:
	var s: Dictionary = _rom_settings()
	var costs: Dictionary = s.get("costs", {})
	var c: Array = []
	for id in (s["places"] as Dictionary):
		var cost: int = int(costs.get(id, 0))
		var label: String = str(s["places"][id]) + ("  (%d coins)" % cost if cost > 0 else "")
		c.append(_act(label, "rom|place|" + str(id), GameManager.get_resource("coin") >= cost, "Not enough pocket money."))
	c.append(_back_choice())
	return {"pages": ["“Where do you want to go?”"], "expr": "happy", "choices": c, "menu": "Choose a Place", "menu_only": true}

## Runs romance act [param kind] ([param arg]: the date place) and shows how it went.
func _do_romance(kind: String, arg: String) -> void:
	if not _rom_offered():
		return
	var r: Dictionary = _rom()
	var s: Dictionary = _rom_settings()
	var feeling: int = int(r["feeling"])
	var pages: Array = []
	var face: String = "neutral"
	var roll: float = randf()
	match kind:
		"chat":
			var ok: bool = Romance.lands(feeling, roll)
			if bool(r["partner"]):
				pages = _rom_lines("partner>chat")
				face = "joyful"
			else:
				pages = _rom_lines("chat>warm" if ok else ("chat>plain" if roll < 0.9 else "chat>awkward"))
				face = "happy" if ok else "neutral"
			r["feeling"] = Romance.after(feeling, "chat", true, s) if ok or bool(r["partner"]) else feeling
			(r["last"] as Dictionary)["chat"] = _rom_now()
		"praise":
			var ok2: bool = Romance.lands(feeling, roll)
			pages = _rom_lines("praise>flustered" if ok2 else ("praise>plain" if feeling >= 20 else "praise>uneasy"))
			face = "shy" if ok2 else ("happy" if feeling >= 20 else "doubtful")
			r["feeling"] = Romance.after(feeling, "praise", ok2 or feeling >= 20, s)
			(r["last"] as Dictionary)["praise"] = _rom_now()
		"date":
			if not Romance.date_time(TimeManager.hour, s):
				_rom_show(_rom_lines("date>bad_time"), "doubtful")
				return
			if not bool(r["partner"]) and (feeling < 20 or not Romance.lands(feeling, roll)):
				(r["last"] as Dictionary)["date"] = _rom_now()
				_rom_show(_rom_lines("date>no"), "doubtful")
				return
			_nav_stack.append("romance")
			_current_node_id = "place"
			var n: Dictionary = _node_place()
			n["pages"] = _rom_lines("date>yes")
			n["menu_only"] = false
			n["expr"] = "shy"
			_show_node(n)
			return
		"place":
			var cost: int = int((s.get("costs", {}) as Dictionary).get(arg, 0))
			if cost > 0 and not GameManager.pay({"coin": cost}):
				return
			pages = _rom_lines("place>" + arg)
			face = "joyful"
			r["feeling"] = Romance.after(feeling, "date", true, s)
			r["dates"] = int(r.get("dates", 0)) + 1
			(r["last"] as Dictionary)["date"] = _rom_now()
			TimeManager.hour = fposmod(TimeManager.hour + float(s["date_hours"]), 24.0)
			GameManager.resources_changed.emit()
		"confess":
			# a letter they left already says yes
			var yes: bool = bool(r.get("letter", false)) or roll < Romance.confess_chance(feeling, s)
			if yes:
				r["partner"] = true
				pages = _rom_lines("confess>accepted")
				face = "shy"
			else:
				r["feeling"] = maxi(feeling - int(s["refuse_loss"]), 0)
				pages = _rom_lines("confess>rejected")
				face = "doubtful"
		"break_up":
			r["partner"] = false
			r["feeling"] = mini(feeling, 40)
			r.erase("letter")
			pages = _rom_lines("break_up")
			face = "grieving"
	var gained: int = int(r["feeling"]) - feeling
	if gained > 0:
		_spawn_float("♥ +%d" % gained, Color("#fda4af"))
	_rom_show(pages, face)

## Shows [param pages] with face [param face], then the romance menu again.
func _rom_show(pages: Array, face: String) -> void:
	_nav_stack.clear()
	_nav_stack.append("hub")
	_current_node_id = "romance"
	var n: Dictionary = _node_romance()
	n["pages"] = pages
	n["expr"] = face
	n["menu_only"] = false
	_show_node(n)
