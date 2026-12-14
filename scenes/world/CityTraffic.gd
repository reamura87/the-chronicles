class_name CityTraffic
extends Node2D
## The life of a city's streets round the player: carriages, cars and buses driving its grid
## roads on the left (Indonesia keeps left) and turning at the crossroads, people walking its
## sidewalks and crossing at the zebras, and its lights: street lamps lit and windows glowing
## after dark, a shop's only while it is open (CityPlan hours, TimeManager.hour).
##
## Vehicles and walkers are only scenery: no collision, no save; they come and go round the
## player in the city they stand in, as many as CityPlan.vehicles and "walkers" give for its
## era, fewer at night.
##
## Runs as: one node added by WorldEnvironment._ready under the y-sorted world root.
## Uses: CityPlan, VillageGrowth (grid geometry), VillageDiplomacyManager (the villages),
##       VehicleArt, PixelArtFactory.draw_npc, the world manager's edit_at_tile.
## Used by: WorldEnvironment.gd (adds it), VillagerNPC.gd (routine_anchor).
## Add here: a new kind of street life, how lights switch.
## Not here: the art -> VehicleArt.gd / TerrainEditArt.gd; the hours -> CityPlan.

## How far from the player (px) vehicles and walkers are kept; further ones are removed.
const KEEP_RANGE: float = 800.0
## Where new ones may appear: at least this far from the player (off screen where it can).
const SPAWN_MIN: float = 290.0
## A vehicle stops when another going its way is closer than this ahead of it.
const GAP: float = 120.0
## Walking speed of the people on the sidewalks (px/s).
const WALK_SPEED: float = 30.0

var _wm: Node = null
var _player: Node2D = null
## The city the player stands in: its village id and grid ("" / {} when none).
var _city: String = ""
var _gr: Dictionary = {}
var _era: int = 0
var _tick: float = 0.0
## [{node, sprite, kind, paint, pts, d, at, next, speed, side, phase, look, step}]
var _movers: Array[Dictionary] = []

static var _walker_tex: Dictionary = {}


func _ready() -> void:
	y_sort_enabled = true
	_tick = 0.0


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		_lights()
		_find_city()
		_fill()
	for m in _movers:
		_move(m, delta)


# ------------------------------------------------------------------ lights

## Street lamps lit and windows glowing by the hour.
func _lights() -> void:
	var c: Dictionary = CityPlan.current()
	var h: float = TimeManager.hour
	var dark: bool = CityPlan.darkness(h, c) > 0.3
	for n in get_tree().get_nodes_in_group("city_glow"):
		(n as CanvasItem).visible = dark
	var asleep: bool = h >= 23.5 or h < 5.0
	for n in get_tree().get_nodes_in_group("city_window"):
		var id: String = str(n.get_meta("building_id", ""))
		var on: bool = dark
		if id in CityPlan.DISTRICT_IDS and id != "apartment":
			on = on and CityPlan.is_open(id, h, c)
		else:
			on = on and not asleep
		(n as CanvasItem).visible = on


# ------------------------------------------------------------------ the city and its grid

## The city round the player: the first grid town of the city era whose ground the player
## is on. Clears all movers when the player leaves it.
func _find_city() -> void:
	if not is_instance_valid(_wm):
		_wm = get_tree().get_first_node_in_group("world_manager")
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
	if _wm == null or _player == null:
		return
	var found: String = city_at(_player.global_position)
	if found != "":
		var v: Dictionary = VillageDiplomacyManager.villages[found]
		var cp: Vector2 = v["center_pos"]
		var s: Dictionary = VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))
		_gr = VillageGrowth.grid(Vector2i(int(floor(cp.x / 16.0)), int(floor(cp.y / 16.0))), s)
		_era = int(v.get("era", 0))
	if found != _city:
		_clear()
		_city = found


## The id of the city whose street grid covers [param pos] (a village of a city era laid out
## on the grid); "" outside every city. Also keeps wild animals out of cities
## (WorldEnvironment._spawn_fauna, StudentLife).
static func city_at(pos: Vector2) -> String:
	var c: Dictionary = CityPlan.current()
	var s: Dictionary = VillageGrowth.settings(Rulesets.rules().get("village_growth", {}))
	var pt := Vector2i(int(floor(pos.x / 16.0)), int(floor(pos.y / 16.0)))
	for vid in VillageDiplomacyManager.villages:
		var v: Dictionary = VillageDiplomacyManager.villages[vid]
		var era: int = int(v.get("era", 0))
		if not CityPlan.is_city(era, c) or not VillageDiplomacyManager._grid_mode(v, era, s):
			continue
		var cp: Vector2 = v["center_pos"]
		var gr: Dictionary = VillageGrowth.grid(Vector2i(int(floor(cp.x / 16.0)), int(floor(cp.y / 16.0))), s)
		if VillageGrowth.reserve_rect(gr, s).grow(int(gr["rw"])).has_point(pt):
			return str(vid)
	return ""


## Removes every vehicle and walker.
func _clear() -> void:
	for m in _movers:
		(m["node"] as Node).queue_free()
	_movers.clear()


## The world px centre of crossroads [param n] (road column n.x, road row n.y of the grid).
func _node_pos(n: Vector2i) -> Vector2:
	var t: Vector2i = _node_tile(n)
	return Vector2((float(t.x) + 0.5) * 16.0, (float(t.y) + 0.5) * 16.0)


func _node_tile(n: Vector2i) -> Vector2i:
	var o: Vector2i = _gr["o"]
	var rw: int = int(_gr["rw"])
	return Vector2i(o.x + n.x * int(_gr["px"]) + rw / 2, o.y + n.y * int(_gr["py"]) + rw / 2)


## The crossroads nearest world point [param p].
func _node_near(p: Vector2) -> Vector2i:
	var o: Vector2i = _gr["o"]
	var rw: int = int(_gr["rw"])
	return Vector2i(roundi((p.x / 16.0 - float(o.x) - float(rw) * 0.5) / float(_gr["px"])),
		roundi((p.y / 16.0 - float(o.y) - float(rw) * 0.5) / float(_gr["py"])))


## True when a road is laid from crossroads [param n] toward [param d] to the next one.
func _open(n: Vector2i, d: Vector2i) -> bool:
	var a: Vector2i = _node_tile(n)
	var half: int = (int(_gr["px"]) if d.x != 0 else int(_gr["py"])) / 2
	return _is_road(a + d * (int(_gr["rw"]) / 2 + 1)) and _is_road(a + d * half) and _is_road(a + d * (half * 2 - int(_gr["rw"]) / 2 - 1))


func _is_road(t: Vector2i) -> bool:
	var e: Dictionary = _wm.edit_at_tile(t.x, t.y)
	var k: String = str(e.get("k", ""))
	return k == "road" or k == "bridge" or (k == "rail" and bool(e.get("x", false)))


## The roads out of crossroads [param n].
func _ways(n: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		if _open(n, d):
			out.append(d)
	return out


## The side of a road on the left of heading [param d], one unit long.
static func _left(d: Vector2i) -> Vector2:
	return Vector2(d.y, -d.x)


# ------------------------------------------------------------------ vehicles and walkers

## Brings the numbers up to what the city has at this hour: vehicles of each kind its era
## drives, and walkers; removes those gone out of range.
func _fill() -> void:
	if _city == "" or _player == null:
		return
	var c: Dictionary = CityPlan.current()
	var dk: float = CityPlan.darkness(TimeManager.hour, c)
	for i in range(_movers.size() - 1, -1, -1):
		var m: Dictionary = _movers[i]
		if (m["node"] as Node2D).global_position.distance_to(_player.global_position) > KEEP_RANGE:
			(m["node"] as Node).queue_free()
			_movers.remove_at(i)
	var want: Dictionary = CityPlan.vehicles(_era, c).duplicate()
	want["pedestrian"] = int(c.get("walkers", 10))
	var have: Dictionary = {}
	for m in _movers:
		have[m["kind"]] = int(have.get(m["kind"], 0)) + 1
	for kind in want:
		var n: int = int(round(float(want[kind]) * (1.0 - 0.65 * dk)))
		for k in maxi(0, n - int(have.get(kind, 0))):
			if not _spawn(str(kind)):
				return


## Puts a new [param kind] ("pedestrian" a walker) on a road near the player, off screen when it
## can. False when no road is laid near.
func _spawn(kind: String) -> bool:
	var here: Vector2i = _node_near(_player.global_position)
	var spots: Array[Vector2i] = []
	var near: Array[Vector2i] = []
	for y in range(-2, 3):
		for x in range(-2, 3):
			var n: Vector2i = here + Vector2i(x, y)
			if _ways(n).is_empty():
				continue
			near.append(n)
			if _node_pos(n).distance_to(_player.global_position) >= SPAWN_MIN:
				spots.append(n)
	if spots.is_empty():
		spots = near
	if spots.is_empty():
		return false
	var n0: Vector2i = spots[randi() % spots.size()]
	var ways: Array[Vector2i] = _ways(n0)
	var d: Vector2i = ways[randi() % ways.size()]
	var walker: bool = kind == "pedestrian"
	var m: Dictionary = {"kind": kind, "d": d, "next": d, "at": n0, "pts": [], "side": 1.0,
		"paint": randi() % VehicleArt.PAINTS.size(), "phase": 0, "step": 0.0}
	var c: Dictionary = CityPlan.current()
	if walker:
		m["side"] = 1.0 if randf() < 0.5 else -1.0
		m["speed"] = WALK_SPEED * randf_range(0.85, 1.2)
		m["look"] = _walker_look()
	else:
		m["speed"] = float((c["vehicle_speed"] as Dictionary).get(kind, 60.0))
	var node := Node2D.new()
	var sp := Sprite2D.new()
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	node.add_child(sp)
	add_child(node)
	m["node"] = node
	m["sprite"] = sp
	node.global_position = _node_pos(n0) + _offset(m, d)
	_route(m)
	_look(m, Vector2(d))
	_movers.append(m)
	return true


## The offset from a road's middle of mover [param m] heading [param d]: a vehicle in the
## left lane, a walker on its sidewalk.
func _offset(m: Dictionary, d: Vector2i) -> Vector2:
	if m["kind"] == "pedestrian":
		return _left(d) * 32.0 * float(m["side"])
	return _left(d) * 16.0


## Plans [param m]'s way to the next crossroads and which way it leaves that one by:
## straight on, a turn (meeting the new lane at the corner) or, at a dead end, back.
func _route(m: Dictionary) -> void:
	var d: Vector2i = m["next"]
	m["d"] = d
	var nxt: Vector2i = (m["at"] as Vector2i) + d
	m["at"] = nxt
	var ways: Array[Vector2i] = _ways(nxt)
	var on: Array[Vector2i] = []
	for w in ways:
		if w != -d:
			on.append(w)
	var d2: Vector2i = -d
	if not on.is_empty():
		d2 = d if d in on and randf() < 0.55 else on[randi() % on.size()]
	m["next"] = d2
	var cpos: Vector2 = _node_pos(nxt)
	var pts: Array = []
	if d2 == d:
		pts.append(cpos + _offset(m, d))
	elif d2 == -d:
		pts.append(cpos + _offset(m, d))
		pts.append(cpos + _offset(m, d2))
	else:
		pts.append(cpos + _offset(m, d) + _offset(m, d2))
	m["pts"] = pts


## Moves [param m] toward its next point, keeping its distance behind the one ahead, and
## stopping for the player in its way.
func _move(m: Dictionary, delta: float) -> void:
	var node: Node2D = m["node"]
	if (m["pts"] as Array).is_empty():
		_route(m)
		return
	var target: Vector2 = m["pts"][0]
	var to: Vector2 = target - node.global_position
	var step: float = float(m["speed"]) * delta
	if m["kind"] != "pedestrian" and _blocked(m, to.normalized()):
		return
	if to.length() <= step:
		node.global_position = target
		(m["pts"] as Array).pop_front()
		if (m["pts"] as Array).is_empty():
			_route(m)
		return
	node.global_position += to.normalized() * step
	_look(m, to)
	if m["kind"] == "pedestrian":
		m["step"] = float(m["step"]) + delta
		if float(m["step"]) >= 0.2:
			m["step"] = 0.0
			m["phase"] = (int(m["phase"]) % 4) + 1
			_look(m, to)


## True when something stands close ahead of vehicle [param m] going [param dir].
func _blocked(m: Dictionary, dir: Vector2) -> bool:
	var p: Vector2 = (m["node"] as Node2D).global_position
	var ahead: Vector2 = _player.global_position - p
	if ahead.dot(dir) > 0.0 and ahead.dot(dir) < 56.0 and absf(ahead.cross(dir)) < 20.0:
		return true
	for o in _movers:
		if is_same(o, m) or o["kind"] == "pedestrian":
			continue
		var rel: Vector2 = (o["node"] as Node2D).global_position - p
		var along: float = rel.dot(dir)
		if along > 0.0 and along < GAP and absf(rel.cross(dir)) < 10.0:
			return true
	return false


## Points [param m]'s sprite the way it goes ([param v]).
func _look(m: Dictionary, v: Vector2) -> void:
	var sp: Sprite2D = m["sprite"]
	var side: bool = absf(v.x) >= absf(v.y)
	if m["kind"] == "pedestrian":
		var dir_name: String = "side" if side else ("up" if v.y < 0.0 else "down")
		sp.texture = _walker_texture(dir_name, int(m["phase"]), m["look"])
		sp.flip_h = side and v.x < 0.0
		sp.scale = Vector2.ONE / float(PixelArtFactory.WORLD_SCALE)
		sp.offset = Vector2(0, -27) * float(PixelArtFactory.WORLD_SCALE)
		return
	var view: String = "side" if side else ("back" if v.y < 0.0 else "front")
	var tex: ImageTexture = VehicleArt.texture(str(m["kind"]), view, int(m["paint"]), _era)
	sp.texture = tex
	sp.flip_h = side and v.x < 0.0
	sp.scale = Vector2.ONE / float(CityArt.ART)
	sp.offset = Vector2(0, -float(tex.get_height()) * 0.5 + 8.0)


## A passer-by's look: one of the city's people, in the clothes of its era.
func _walker_look() -> Dictionary:
	var v: Dictionary = VillageDiplomacyManager.villages.get(_city, {})
	var race: Dictionary = Rulesets.race_of(v.get("chief_appearance", {}) as Dictionary)
	var i: int = randi() % 64
	var look: Dictionary = {
		"gender": "female" if i % 2 == 0 else "male",
		"skin_index": i % maxi(1, (race.get("skin", [0]) as Array).size()),
		"hair_index": (i * 3 + 1) % maxi(1, (race.get("hair", [0]) as Array).size()),
		"hair_style": i % 4,
		"outfit_index": 3,
	}
	Rulesets.tag_race(look, race)
	return look


## The walking sprite of a passer-by, cached (few looks, four steps, three facings).
func _walker_texture(dir_name: String, phase: int, look: Dictionary) -> ImageTexture:
	var key: String = "%d|%s|%d|%d" % [_era, dir_name, phase, look.hash()]
	if not _walker_tex.has(key):
		_walker_tex[key] = PixelArtFactory.draw_npc(dir_name, phase, false, _era, look)
	return _walker_tex[key]


# ------------------------------------------------------------------ daily routine

## Where a city villager goes at this hour (CityPlan.routine): home at night, to work by
## day (a building of the city picked by its id, [param key]) or, for a [param pupil], to
## school; out to a park or a cafe in the evening. [param home] when not in a city or nothing fits.
static func routine_anchor(tree: SceneTree, era: int, home: Vector2, key: int, pupil: bool = false) -> Vector2:
	var c: Dictionary = CityPlan.current()
	if not CityPlan.is_city(era, c):
		return home
	var what: String = CityPlan.routine(pupil, TimeManager.hour, c)
	if what == "home":
		return home
	var ids: Array = ["park", "cafe"]
	if what == "work":
		ids = ["shop", "cafe", "office", "factory", "warehouse", "station", "school"]
	elif what == "school":
		ids = ["school"]
	var best: Array[Vector2] = []
	for b in tree.get_nodes_in_group("buildings"):
		if str(b.get("building_id")) in ids and (b as Node2D).global_position.distance_to(home) < 1400.0:
			best.append((b as Node2D).global_position + Vector2(0, 34))
	if best.is_empty():
		return home
	best.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x + a.y * 0.37 < b.x + b.y * 0.37)
	return best[posmod(key, best.size())]
