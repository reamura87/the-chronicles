class_name TechTreeScreen
extends Control
## The technology tree window content ([T]): one icon node per tech in SurvivalTechSystem.TECH_TREE,
## arranged in one column per era, with prerequisite arrows routed through the gaps between nodes (drawn above
## the nodes). Node states: researched (green frame + tick), researchable (yellow frame, full-colour icon),
## locked (grey frame, grey icon + padlock). Hovering a node opens a CK3-style tooltip; after a short pause the
## tooltip "locks" so the pointer can enter it, and tech/resource names inside can open nested tooltips.
## There is no _process: everything is driven by signals and one-shot Timers.
##
## Runs as: a Control created with TechTreeScreen.new() by CraftingTechUI.gd and added to the tech window.
## Uses: SurvivalTechSystem autoload (passed to setup(): TECH_TREE, ERAS, costs, research_tech, can_research),
##       GameManager (resources), PixelArtFactory (tech icons).
## Used by: CraftingTechUI.gd (calls setup() and refresh(); refresh on state_changed / resources_changed).
## Add here: changes to how techs are laid out, drawn, hovered or clicked.
## Not here: tech definitions and research rules -> autoload/survival_tech_system.gd; the era-advance cards -> era_roads_panel.gd.

# ---------- Tree layout ----------
## Size of one tech node card in px.
const NODE_SIZE: Vector2 = Vector2(156.0, 48.0)
## Width in px of the gap between era columns (where vertical arrow lanes run).
const COLUMN_GAP: float = 78.0
## Free space in px right of the last column (arrows between techs of the same column run there).
const TREE_RIGHT_MARGIN: float = 58.0
## Vertical distance in px between node rows (58 so 6 rows plus the buttons fit 960x540).
const ROW_PITCH: float = 58.0
## Height in px of the era column titles.
const HEADER_HEIGHT: float = 20.0
## Padding in px of each column's background band.
const BACKDROP_PAD: float = 6.0
## Font size of the tech name on a node.
const NODE_LABEL_FONT_SIZE: int = 11
## Most lines the tech name may take before it is cut with an ellipsis.
const NODE_LABEL_MAX_LINES: int = 3
## Extra line spacing (px) of the node label; negative packs the lines tighter.
const NODE_LABEL_LINE_SPACING: int = -2
## Top-left of the icon inside a node (px).
const NODE_ICON_POS: Vector2 = Vector2(8.0, 8.0)
## Dark square behind the icon (px, relative to the node).
const NODE_ICON_WELL: Rect2 = Rect2(5.0, 5.0, 38.0, 38.0)
## Centre of the tick / padlock badge on a node (px).
const NODE_BADGE_CENTER: Vector2 = Vector2(38.0, 38.0)
## Radius of the tick / padlock badge (px).
const NODE_BADGE_RADIUS: float = 6.5
## Left edge of the name label inside a node (px), right of the icon.
const NODE_TEXT_LEFT: float = 50.0
## Space kept right of the name label (px).
const NODE_TEXT_RIGHT_PAD: float = 4.0
## Corner radius of a node card (px).
const NODE_CORNER_RADIUS: int = 6
## Brightness factor (0..1) used to grey out the icon of a locked tech.
const NODE_LOCKED_ICON_DARKEN: float = 0.75
## Thickness of prerequisite arrows (px).
const LINE_WIDTH: float = 2.0
## Length of an arrow head (px).
const ARROW_LENGTH: float = 6.0
## Half the width of an arrow head (px).
const ARROW_HALF_WIDTH: float = 3.5
## Font size of the era column titles.
const HEADER_FONT_SIZE: int = 12

# ---------- Tooltip timing and size ----------
## Seconds the pointer must rest on the source before the tooltip locks (so the pointer can enter it).
const TOOLTIP_LOCK_DELAY: float = 0.5
## Seconds of tolerance before a tooltip closes (lets the pointer cross the gap).
const TOOLTIP_CLOSE_GRACE: float = 0.2
## Seconds between closing nested tooltips, innermost first.
const TOOLTIP_CLOSE_STEP: float = 0.1
## Most nested tooltip levels (the node plus 3 levels of terms).
const TOOLTIP_MAX_DEPTH: int = 4
## Tooltip width in px.
const TOOLTIP_WIDTH: float = 290.0
## Horizontal inner margin of a tooltip (px).
const TOOLTIP_MARGIN_X: float = 10.0
## Vertical inner margin of a tooltip (px).
const TOOLTIP_MARGIN_Y: float = 8.0
## Smallest distance (px) between a tooltip and the viewport edge.
const TOOLTIP_SCREEN_MARGIN: float = 6.0
## Gap (px) between a node and its tooltip.
const TOOLTIP_NODE_GAP: float = 6.0
## Offset (px) of a nested tooltip from the pointer position where it opened.
const TOOLTIP_CURSOR_OFFSET: Vector2 = Vector2(8.0, 10.0)
## Tooltip font size.
const TOOLTIP_FONT_SIZE: int = 12
## Frames to wait for the RichTextLabel layout before the tooltip is measured and shown.
const TOOLTIP_FIT_FRAMES: int = 3
## Z index of tooltips so they draw above the tree.
const TOOLTIP_Z_INDEX: int = 50

# ---------- Colours ----------
## Frame colour of a researched node.
const C_DONE: Color = Color("#4ade80")
## Frame colour of a researchable node the player can afford.
const C_AVAIL: Color = Color("#fbbf24")
## Frame colour of a researchable node that is too expensive right now.
const C_AVAIL_DIM: Color = Color("#a8842c")
## Frame colour of a locked node.
const C_LOCKED: Color = Color("#444b5c")
## Background of a researched node.
const C_NODE_DONE_BG: Color = Color("#16281e")
## Background of an affordable researchable node.
const C_NODE_AVAIL_BG: Color = Color("#3a2f12")
## Background of a researchable node that is too expensive.
const C_NODE_AVAIL_DIM_BG: Color = Color("#2a2618")
## Background of a locked node.
const C_NODE_LOCKED_BG: Color = Color("#1b1e27")
## Icon well colour, researched node.
const C_WELL_DONE: Color = Color("#0d1a12")
## Icon well colour, researchable node.
const C_WELL_AVAIL: Color = Color("#221b09")
## Icon well colour, locked node.
const C_WELL_LOCKED: Color = Color("#101218")
## Name colour, researched node.
const C_TEXT_DONE: Color = Color("#d1fae5")
## Name colour, affordable researchable node.
const C_TEXT_AVAIL: Color = Color("#fff7dd")
## Name colour, researchable node that is too expensive.
const C_TEXT_AVAIL_DIM: Color = Color("#e6d9b0")
## Name colour, locked node.
const C_TEXT_LOCKED: Color = Color("#7b8396")
## Outline glow around an affordable researchable node.
const C_GLOW: Color = Color(0.98, 0.75, 0.14, 0.45)
## Fill of the star marking an era-gate tech.
const C_STAR: Color = Color("#facc15")
## Outline of that star.
const C_STAR_EDGE: Color = Color("#5c4400")
## Tick badge background.
const C_BADGE_DONE_BG: Color = Color("#14532d")
## Padlock badge background.
const C_BADGE_LOCK_BG: Color = Color("#0f1218")
## Padlock colour.
const C_LOCK_METAL: Color = Color("#aab0be")
## Arrow colour: prerequisite not researched.
const C_EDGE_DIM: Color = Color("#3b4358")
## Arrow colour: prerequisite done, this tech not yet.
const C_EDGE_ACTIVE: Color = Color("#fbbf24")
## Arrow colour: both researched.
const C_EDGE_DONE: Color = Color("#3f9d66")
## Background band of an era column.
const C_BACKDROP: Color = Color(1.0, 1.0, 1.0, 0.035)
## Background band of the player's current era column.
const C_BACKDROP_CURRENT: Color = Color(0.98, 0.8, 0.08, 0.07)
## Column title colour, current era.
const C_HEADER_CURRENT: Color = Color("#facc15")
## Column title colour, past eras.
const C_HEADER_PAST: Color = Color("#cbd5e1")
## Column title colour, future eras.
const C_HEADER_FUTURE: Color = Color("#6b7280")
## Tooltip background.
const C_TT_BG: Color = Color(0.07, 0.09, 0.13, 0.97)
## Tooltip border (unlocked).
const C_TT_BORDER: Color = Color("#5b6478")
## Tooltip border once locked (the pointer may enter it).
const C_TT_BORDER_LOCKED: Color = Color("#fbbf24")
## Tooltip title colour.
const C_TT_TITLE: Color = Color("#fbbf24")
## Tooltip secondary text colour.
const C_TT_MUTED: Color = Color("#9ca3af")
## Tooltip colour for met requirements / affordable costs.
const C_TT_GOOD: Color = Color("#4ade80")
## Tooltip colour for unmet requirements / missing resources.
const C_TT_BAD: Color = Color("#f87171")
## Tooltip colour for the 'cannot research yet' line.
const C_TT_WARN: Color = Color("#fbbf24")
## Tooltip colour of hoverable resource terms.
const C_TT_TERM: Color = Color("#7dd3fc")
## Colour of the toast shown when research is refused.
const C_WARN_TOAST: Color = Color("#fbbf24")

# ---------- Player-facing texts (no localisation system yet; kept together here) ----------
## Player-facing text labels (Indonesian) for tooltips and toasts, in order: era gate, cost, tech requirement, unlocks,
## recipes, buildings, done, not done, researched, can research, cannot research, owned, have, short, need era, need tech, need resources.
const TXT_ERA_GATE: String = "Syarat naik zaman"
const TXT_COST: String = "Biaya"
const TXT_REQUIRES: String = "Syarat teknologi"
const TXT_UNLOCKS: String = "Membuka"
const TXT_RECIPES: String = "Resep"
const TXT_BUILDINGS: String = "Bangunan"
const TXT_DONE: String = "selesai"
const TXT_NOT_DONE: String = "belum"
const TXT_RESEARCHED: String = "Sudah diteliti"
const TXT_CAN_RESEARCH: String = "Klik untuk meneliti"
const TXT_CANNOT_RESEARCH: String = "Belum bisa diteliti"
const TXT_OWNED: String = "Dimiliki"
const TXT_HAVE: String = "punya"
const TXT_SHORT: String = "kurang"
const TXT_NEED_ERA: String = "Zaman belum tercapai"
const TXT_NEED_TECH: String = "Butuh teknologi"
const TXT_NEED_RES: String = "Sumber daya kurang"

# ---------- Tooltip keys and arrow status ----------
## Tooltip key prefix for a tech (followed by the tech id).
const KEY_TECH: String = "tech:"
## Tooltip key prefix for a resource (followed by the resource id).
const KEY_RES: String = "res:"
## Arrow status: prerequisite not researched.
const EDGE_DIM: int = 0
## Arrow status: prerequisite researched, target not yet.
const EDGE_ACTIVE: int = 1
## Arrow status: both researched.
const EDGE_DONE: int = 2

## The SurvivalTechSystem this tree shows; set by setup().
var _sys: Node = null
## The tech dictionaries of SurvivalTechSystem.TECH_TREE (references, not copies).
var _techs: Array[Dictionary] = []
## tech_id -> Vector2i(column = era, row) grid cell.
var _cells: Dictionary = {}
## tech_id -> its TechNodeView.
var _nodes: Dictionary = {}
## Prerequisite arrows: {from, to, points, dir, status}.
var _edges: Array[Dictionary] = []
## tech_id -> true for techs that gate an era advance (or satisfy such a gate); they show a star.
var _era_gate_ids: Dictionary = {}
## tech_id -> grey version of the icon; only cleared in _build() (the nodes hold their own copy).
var _locked_icons: Dictionary = {}
## Era column title labels, one per column.
var _headers: Array[Label] = []
## Overlay that draws the arrows above the nodes.
var _edge_layer: EdgeLayer = null
## Number of era columns.
var _col_count: int = 0
## Number of rows in the tallest column.
var _row_count: int = 1
## The player's current era index, read in refresh().
var _current_era: int = 0
## Open tooltips; the index is the nesting depth (0 = the node's own tooltip).
var _chain: Array[TooltipEntry] = []
## One-shot timer that locks the innermost tooltip after TOOLTIP_LOCK_DELAY.
var _lock_timer: Timer = null
## One-shot timer that closes tooltips the pointer has left.
var _grace_timer: Timer = null
## Last pointer position, taken from mouse-motion events (no polling).
var _pointer: Vector2 = Vector2.ZERO

## Creates the two one-shot timers and reacts to the tree being hidden by closing tooltips.
func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_lock_timer = Timer.new()
	_lock_timer.one_shot = true
	_lock_timer.timeout.connect(_on_lock_timeout)
	add_child(_lock_timer)
	_grace_timer = Timer.new()
	_grace_timer.one_shot = true
	_grace_timer.timeout.connect(_on_grace_timeout)
	add_child(_grace_timer)
	visibility_changed.connect(_on_visibility_changed)

# ==============================================================================
# PUBLIC
# ==============================================================================

## Builds the tree from [param sys] (SurvivalTechSystem) and refreshes it. Safe to call repeatedly with the same system.
func setup(sys: Node) -> void:
	if sys == null or sys == _sys:
		return
	_sys = sys
	_build()
	refresh()

## Updates node states, arrow colours, column titles and any open tooltips.
## Called by CraftingTechUI.gd on SurvivalTechSystem.state_changed / GameManager.resources_changed.
func refresh() -> void:
	if _sys == null:
		return
	_current_era = int(_sys.current_era)
	for t in _techs:
		var id: String = str(t["id"])
		# -> SurvivalTechSystem / GameManager: node state and whether the player can afford the tech.
		var view: TechNodeView = _nodes[id]
		view.set_visual_state(_state_of(t), GameManager.has_resources(_sys.tech_cost(t)))
	for e in _edges:
		# Arrow status from the two ends: both done = green, only the source done = active (yellow), else dim.
		var from_done: bool = _sys.is_tech_unlocked(str(e["from"]))
		var to_done: bool = _sys.is_tech_unlocked(str(e["to"]))
		e["status"] = (EDGE_DONE if to_done else EDGE_ACTIVE) if from_done else EDGE_DIM
	for c in range(_headers.size()):
		# Column titles: current era highlighted, past eras light, future eras dim.
		_headers[c].text = _sys.get_era_name(c)
		var col: Color = C_HEADER_FUTURE
		if c == _current_era:
			col = C_HEADER_CURRENT
		elif c < _current_era:
			col = C_HEADER_PAST
		_headers[c].add_theme_color_override("font_color", col)
	if _edge_layer != null:
		_edge_layer.queue_redraw()
	queue_redraw()
	for e in _chain:
		_render_tooltip(e)
		_fit_tooltip(e)

# ==============================================================================
# STATUS
# ==============================================================================
## Display state (TechNodeView.STATE_*) of [param tech]: researched, locked (era not reached or a requirement missing) or researchable.
func _state_of(tech: Dictionary) -> int:
	var id: String = str(tech["id"])
	if _sys.is_tech_unlocked(id):
		return TechNodeView.STATE_RESEARCHED
	if int(_sys.current_era) < int(tech["era"]):
		return TechNodeView.STATE_LOCKED
	for rid in tech.get("requires", []):
		if not _sys.is_requirement_met(tech, str(rid)):
			return TechNodeView.STATE_LOCKED
	return TechNodeView.STATE_AVAILABLE

## The tech dictionary with id [param tech_id], or {} if there is none.
func _find_tech(tech_id: String) -> Dictionary:
	for t in _techs:
		if str(t["id"]) == tech_id:
			return t
	return {}

# ==============================================================================
# BUILD: layout, nodes, arrows
# ==============================================================================
## Rebuilds everything: gate set, grid layout, column titles, nodes and arrows (arrows layer last so it draws above the nodes).
func _build() -> void:
	_close_from(0)
	for ch in get_children():
		if ch != _lock_timer and ch != _grace_timer:
			remove_child(ch)
			ch.queue_free()
	_nodes.clear()
	_cells.clear()
	_edges.clear()
	_headers.clear()
	_locked_icons.clear()
	_techs.clear()
	_era_gate_ids.clear()
	for t in _sys.TECH_TREE:
		_techs.append(t)
	for e in range(_sys.ERAS.size()):
		for rid in _sys.ERAS[e]["req_techs"]:
			_era_gate_ids[str(rid)] = true
	# Alternative techs that 'satisfy' a gate also get the star.
	for t in _techs:
		if _era_gate_ids.has(str(t.get("satisfies", ""))):
			_era_gate_ids[str(t["id"])] = true

	_layout_cells()
	custom_minimum_size = Vector2(
		_col_x(_col_count - 1) + NODE_SIZE.x + TREE_RIGHT_MARGIN,
		HEADER_HEIGHT + float(_row_count) * ROW_PITCH)

	for c in range(_col_count):
		var hdr := Label.new()
		hdr.position = Vector2(_col_x(c), 0.0)
		hdr.size = Vector2(NODE_SIZE.x, HEADER_HEIGHT)
		hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hdr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hdr.add_theme_font_size_override("font_size", HEADER_FONT_SIZE)
		hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(hdr)
		_headers.append(hdr)

	for t in _techs:
		var id: String = str(t["id"])
		var icon: Texture2D = PixelArtFactory.get_tech_icon(id)
		var view := TechNodeView.new()
		view.configure(id, str(t["name"]), icon, _make_locked_icon(icon), _era_gate_ids.has(id))
		view.position = _node_pos(_cells[id])
		view.hover_started.connect(_on_node_hover_started)
		view.hover_ended.connect(_on_node_hover_ended)
		view.activated.connect(_on_node_activated)
		add_child(view)
		_nodes[id] = view

	_build_edges()
	_edge_layer = EdgeLayer.new()
	_edge_layer.edges = _edges
	_edge_layer.position = Vector2.ZERO
	_edge_layer.size = custom_minimum_size
	add_child(_edge_layer)   # added last so it is drawn above the nodes

## Returns a darkened, bluish-grey copy of [param tex] used for locked nodes.
func _make_locked_icon(tex: Texture2D) -> Texture2D:
	var img: Image = tex.get_image()
	img.convert(Image.FORMAT_RGBA8)
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.0:
				var l: float = c.get_luminance() * NODE_LOCKED_ICON_DARKEN
				img.set_pixel(x, y, Color(l * 0.95, l * 0.98, l * 1.08, c.a))
	return ImageTexture.create_from_image(img)

## X position (px) of the left edge of era column [param col].
func _col_x(col: int) -> float:
	return float(col) * (NODE_SIZE.x + COLUMN_GAP)

## Top-left position (px) of the node in grid cell [param cell].
func _node_pos(cell: Vector2i) -> Vector2:
	return Vector2(_col_x(cell.x), HEADER_HEIGHT + float(cell.y) * ROW_PITCH + (ROW_PITCH - NODE_SIZE.y) * 0.5)

## X (px) where the gap right of column [param channel] starts.
func _channel_left(channel: int) -> float:
	return _col_x(channel) + NODE_SIZE.x

## Width (px) of the gap right of column [param channel] (the last one uses the right margin).
func _channel_width(channel: int) -> float:
	return COLUMN_GAP if channel < _col_count - 1 else TREE_RIGHT_MARGIN

## Assigns every tech a grid cell: the column is its era; within a column rows are ordered by the average row of
## prerequisites in earlier columns (short arrows), with same-column prerequisites placed before their dependants.
## Fills [member _cells], [member _col_count] and [member _row_count].
func _layout_cells() -> void:
	var era_of: Dictionary = {}
	var max_era: int = int(_sys.ERAS.size()) - 1
	for t in _techs:
		era_of[str(t["id"])] = int(t["era"])
		max_era = maxi(max_era, int(t["era"]))
	_col_count = max_era + 1
	_row_count = 1
	var row_of: Dictionary = {}
	for c in range(_col_count):
		var ids: Array[String] = []
		for t in _techs:
			if int(t["era"]) == c:
				ids.append(str(t["id"]))
		var orig: Dictionary = {}
		for i in range(ids.size()):
			orig[ids[i]] = i
		var keys: Dictionary = {}
		var pending: Array[String] = []
		for id in ids:
			var rows: Array[float] = []
			var has_same_col: bool = false
			for rid in _find_tech(id).get("requires", []):
				var r: String = str(rid)
				if int(era_of.get(r, c)) < c and row_of.has(r):
					rows.append(float(row_of[r]))
				elif int(era_of.get(r, -1)) == c:
					has_same_col = true
			if not rows.is_empty():
				var sum: float = 0.0
				for v in rows:
					sum += v
				keys[id] = sum / float(rows.size())
			elif has_same_col:
				pending.append(id)
			else:
				keys[id] = float(orig[id])
		var guard: int = pending.size() + 1
		while not pending.is_empty() and guard > 0:
			guard -= 1
			for id in pending.duplicate():
				var best: float = -1.0
				var ready: bool = true
				for rid in _find_tech(id).get("requires", []):
					var r: String = str(rid)
					if int(era_of.get(r, -1)) == c:
						if keys.has(r):
							best = maxf(best, float(keys[r]))
						else:
							ready = false
				if ready:
					keys[id] = best + 0.01
					pending.erase(id)
		for id in pending:
			keys[id] = float(orig[id])
		ids.sort_custom(func(a: String, b: String) -> bool:
			if is_equal_approx(float(keys[a]), float(keys[b])):
				return int(orig[a]) < int(orig[b])
			return float(keys[a]) < float(keys[b])
		)
		var changed: bool = true
		var passes: int = ids.size() * ids.size() + 1
		while changed and passes > 0:
			changed = false
			passes -= 1
			for i in range(ids.size()):
				var last_prereq: int = -1
				for rid in _find_tech(ids[i]).get("requires", []):
					last_prereq = maxi(last_prereq, ids.find(str(rid)))
				if last_prereq > i:
					var moved: String = ids[i]
					ids.remove_at(i)
					ids.insert(last_prereq, moved)
					changed = true
					break
		for r in range(ids.size()):
			row_of[ids[r]] = r
			_cells[ids[r]] = Vector2i(c, r)
		_row_count = maxi(_row_count, ids.size())

## Creates the arrow routes. Vertical runs stay in the gaps between columns (each arrow gets its own lane) and
## horizontal runs between columns only pass between rows, so no arrow crosses a node. Fills [member _edges].
func _build_edges() -> void:
	var specs: Array[Dictionary] = []
	# channel -> list of [arrow index, role] that need a lane in that gap.
	var usage: Dictionary = {}   # channel -> Array of [spec index, role]
	for t in _techs:
		var to_id: String = str(t["id"])
		for rid in t.get("requires", []):
			var from_id: String = str(rid)
			if not _cells.has(from_id) or not _cells.has(to_id):
				continue
			var pc: Vector2i = _cells[from_id]
			var tc: Vector2i = _cells[to_id]
			var kind: String = "back"
			if tc.x == pc.x:
				kind = "same"
			elif tc.x == pc.x + 1:
				kind = "straight" if tc.y == pc.y else "adjacent"
			elif tc.x > pc.x + 1:
				kind = "skip"
			var spec: Dictionary = {"from": from_id, "to": to_id, "kind": kind, "pc": pc, "tc": tc}
			var idx: int = specs.size()
			specs.append(spec)
			if kind == "same" or kind == "adjacent" or kind == "skip":
				_add_usage(usage, pc.x, idx, "a")
			if kind == "skip":
				_add_usage(usage, tc.x - 1, idx, "b")
	for ch in usage.keys():
		var list: Array = usage[ch]
		for k in range(list.size()):
			var x: float = roundf(_channel_left(int(ch)) + _channel_width(int(ch)) * float(k + 1) / float(list.size() + 1))
			specs[int(list[k][0])]["lane_" + str(list[k][1])] = x
	for spec in specs:
		_edges.append(_route_edge(spec))

## Records that arrow [param spec_index] needs a lane in gap [param channel] with the given [param role] ('a' or 'b').
func _add_usage(usage: Dictionary, channel: int, spec_index: int, role: String) -> void:
	if not usage.has(channel):
		usage[channel] = []
	(usage[channel] as Array).append([spec_index, role])

## Turns an arrow spec (kind straight / adjacent / same / skip) into the polyline and arrow-head direction; returns the edge dictionary.
func _route_edge(spec: Dictionary) -> Dictionary:
	var pc: Vector2i = spec["pc"]
	var tc: Vector2i = spec["tc"]
	var p_pos: Vector2 = _node_pos(pc)
	var t_pos: Vector2 = _node_pos(tc)
	var start: Vector2 = Vector2(p_pos.x + NODE_SIZE.x, roundf(p_pos.y + NODE_SIZE.y * 0.5))
	var end_left: Vector2 = Vector2(t_pos.x, roundf(t_pos.y + NODE_SIZE.y * 0.5))
	var end_right: Vector2 = Vector2(t_pos.x + NODE_SIZE.x, end_left.y)
	var pts: PackedVector2Array = PackedVector2Array()
	var dir: Vector2 = Vector2.RIGHT
	match str(spec["kind"]):
		"straight":
			pts = PackedVector2Array([start, end_left])
		"adjacent":
			var xa: float = float(spec["lane_a"])
			pts = PackedVector2Array([start, Vector2(xa, start.y), Vector2(xa, end_left.y), end_left])
		"same":
			var xs: float = float(spec["lane_a"])
			pts = PackedVector2Array([start, Vector2(xs, start.y), Vector2(xs, end_right.y), end_right])
			dir = Vector2.LEFT
		"skip":
			var gap_index: int = tc.y + 1 if pc.y > tc.y else tc.y
			var yg: float = HEADER_HEIGHT + float(gap_index) * ROW_PITCH
			var xa2: float = float(spec["lane_a"])
			var xb: float = float(spec["lane_b"])
			pts = PackedVector2Array([start, Vector2(xa2, start.y), Vector2(xa2, yg), Vector2(xb, yg), Vector2(xb, end_left.y), end_left])
		_:
			pts = PackedVector2Array([start, end_left])
	return {"from": spec["from"], "to": spec["to"], "points": pts, "dir": dir, "status": EDGE_DIM}

## Draws the background band of each era column (the current era is highlighted).
func _draw() -> void:
	# Background band per era column (visual grouping)
	var h: float = custom_minimum_size.y
	for c in range(_col_count):
		var col: Color = C_BACKDROP_CURRENT if c == _current_era else C_BACKDROP
		draw_rect(Rect2(_col_x(c) - BACKDROP_PAD, 0.0, NODE_SIZE.x + BACKDROP_PAD * 2.0, h), col)

# ==============================================================================
# NODE INTERACTION
# ==============================================================================
## Node clicked: researches it (SurvivalTechSystem.research_tech) when allowed, else shows the reason as a toast via status_message.
func _on_node_activated(tech_id: String) -> void:
	var chk: Dictionary = _sys.can_research(tech_id)
	if bool(chk["ok"]):
		_sys.research_tech(tech_id)
		refresh()
		return
	_sys.status_message.emit(_explain_block(tech_id, str(chk["reason"])), C_WARN_TOAST)

## Full reason a tech cannot be researched yet (era, missing techs, missing resources), joined with bullets; [param base_reason] when nothing specific is found.
func _explain_block(tech_id: String, base_reason: String) -> String:
	var t: Dictionary = _find_tech(tech_id)
	if t.is_empty() or _sys.is_tech_unlocked(tech_id):
		return base_reason
	var parts: Array[String] = []
	if int(_sys.current_era) < int(t["era"]):
		parts.append("%s: %s" % [TXT_NEED_ERA, _sys.get_era_name(int(t["era"]))])
	var missing_techs: Array[String] = []
	for rid in t.get("requires", []):
		if not _sys.is_requirement_met(t, str(rid)):
			missing_techs.append(_sys.get_requirement_name(t, str(rid)))
	if not missing_techs.is_empty():
		parts.append("%s: %s" % [TXT_NEED_TECH, ", ".join(missing_techs)])
	var missing_res: Array[String] = []
	var cost: Dictionary = _sys.tech_cost(t)
	for k in cost.keys():
		var lack: int = int(cost[k]) - GameManager.get_resource(str(k))
		if lack > 0:
			missing_res.append("%d %s" % [lack, _res_name(str(k))])
	if not missing_res.is_empty():
		parts.append("%s: %s %s" % [TXT_NEED_RES, TXT_SHORT, ", ".join(missing_res)])
	if parts.is_empty():
		return base_reason
	return "  •  ".join(parts)

## Pointer entered a node: keeps its tooltip if already open, else closes the others and opens it.
func _on_node_hover_started(tech_id: String) -> void:
	var key: String = KEY_TECH + tech_id
	if not _chain.is_empty() and _chain[0].key == key:
		if _chain.size() == 1 and not _chain[0].locked:
			_lock_timer.start(TOOLTIP_LOCK_DELAY)
		_schedule_evaluation()
		return
	_close_from(0)
	_open_tooltip(key, 0, _nodes[tech_id], Vector2.ZERO)

## Pointer left a node: schedules a check on whether tooltips should close.
func _on_node_hover_ended(_tech_id: String) -> void:
	_schedule_evaluation()

## Tracks the pointer; any move out of the tooltip chain schedules the close check (event-driven, closing does not depend on mouse_exited).
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer = (event as InputEventMouseMotion).position
		# Closing does not depend on the mouse_exited signal: every pointer move that leaves the tooltip chain
		# schedules a check (event-driven, not polling).
		if not _chain.is_empty() and not _is_held(_chain.size() - 1):
			_schedule_evaluation()

## Closes all tooltips when the tree is hidden.
func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_close_from(0)

# ==============================================================================
# TOOLTIP: nested chain, locking, closing from the inside out
# ==============================================================================
## Opens the tooltip [param key] at nesting [param depth]: a top-level panel with a RichTextLabel, positioned later by _fit_tooltip().
## [param source] is the hovered node (depth 0 only); [param anchor] the pointer position for nested tooltips.
func _open_tooltip(key: String, depth: int, source: Control, anchor: Vector2) -> void:
	var e := TooltipEntry.new()
	e.key = key
	e.depth = depth
	e.source_node = source
	e.anchor = anchor
	var panel := PanelContainer.new()
	panel.top_level = true
	panel.z_index = TOOLTIP_Z_INDEX
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _tooltip_style(false))
	panel.custom_minimum_size = Vector2(TOOLTIP_WIDTH, 0.0)
	panel.modulate.a = 0.0   # shown once measured
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rtl.focus_mode = Control.FOCUS_NONE
	rtl.custom_minimum_size = Vector2(TOOLTIP_WIDTH - TOOLTIP_MARGIN_X * 2.0, 0.0)
	rtl.add_theme_font_size_override("normal_font_size", TOOLTIP_FONT_SIZE)
	rtl.add_theme_font_size_override("bold_font_size", TOOLTIP_FONT_SIZE + 1)
	rtl.meta_hover_started.connect(func(meta: Variant) -> void: _on_meta_hover_started(e, meta))
	rtl.meta_hover_ended.connect(func(_meta: Variant) -> void: _on_meta_hover_ended(e))
	panel.mouse_exited.connect(_schedule_evaluation)
	panel.mouse_entered.connect(_schedule_evaluation)
	panel.add_child(rtl)
	add_child(panel)
	e.panel = panel
	e.rtl = rtl
	_chain.append(e)
	_render_tooltip(e)
	_fit_tooltip(e)
	_lock_timer.start(TOOLTIP_LOCK_DELAY)

## Tooltip frame; the border is gold once [param locked].
func _tooltip_style(locked: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_TT_BG
	sb.border_color = C_TT_BORDER_LOCKED if locked else C_TT_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = TOOLTIP_MARGIN_X
	sb.content_margin_right = TOOLTIP_MARGIN_X
	sb.content_margin_top = TOOLTIP_MARGIN_Y
	sb.content_margin_bottom = TOOLTIP_MARGIN_Y
	return sb

## Fills tooltip [param e] with BBCode for its tech or resource key.
func _render_tooltip(e: TooltipEntry) -> void:
	var allow_terms: bool = e.depth < TOOLTIP_MAX_DEPTH - 1
	if e.key.begins_with(KEY_TECH):
		e.rtl.text = _tech_tooltip_text(e.key.substr(KEY_TECH.length()), allow_terms)
	elif e.key.begins_with(KEY_RES):
		e.rtl.text = _resource_tooltip_text(e.key.substr(KEY_RES.length()))

## Waits a few frames for the RichTextLabel to lay out, then measures, places and shows tooltip [param e].
func _fit_tooltip(e: TooltipEntry) -> void:
	for i in range(TOOLTIP_FIT_FRAMES):
		if e.closed or not is_inside_tree():
			return
		await get_tree().process_frame
	if e.closed or not is_instance_valid(e.panel):
		return
	e.panel.reset_size()
	_place_tooltip(e)
	e.panel.modulate.a = 1.0

## Positions tooltip [param e] beside its node (depth 0) or the pointer, flipping and clamping to stay inside the viewport.
func _place_tooltip(e: TooltipEntry) -> void:
	var vp: Vector2 = get_viewport_rect().size
	var sz: Vector2 = e.panel.size
	var pos: Vector2 = Vector2.ZERO
	if e.depth == 0 and e.source_node != null and is_instance_valid(e.source_node):
		var r: Rect2 = e.source_node.get_global_rect()
		pos = Vector2(r.end.x + TOOLTIP_NODE_GAP, r.position.y)
		if pos.x + sz.x > vp.x - TOOLTIP_SCREEN_MARGIN:
			pos.x = r.position.x - TOOLTIP_NODE_GAP - sz.x
	else:
		pos = e.anchor + TOOLTIP_CURSOR_OFFSET
		if pos.x + sz.x > vp.x - TOOLTIP_SCREEN_MARGIN:
			pos.x = e.anchor.x - TOOLTIP_CURSOR_OFFSET.x - sz.x
		if pos.y + sz.y > vp.y - TOOLTIP_SCREEN_MARGIN:
			pos.y = e.anchor.y - TOOLTIP_CURSOR_OFFSET.y - sz.y
	pos.x = clampf(pos.x, TOOLTIP_SCREEN_MARGIN, maxf(TOOLTIP_SCREEN_MARGIN, vp.x - sz.x - TOOLTIP_SCREEN_MARGIN))
	pos.y = clampf(pos.y, TOOLTIP_SCREEN_MARGIN, maxf(TOOLTIP_SCREEN_MARGIN, vp.y - sz.y - TOOLTIP_SCREEN_MARGIN))
	e.panel.global_position = pos

## A term inside tooltip [param e] was hovered: opens (or keeps) the nested tooltip for [param meta] one level deeper.
func _on_meta_hover_started(e: TooltipEntry, meta: Variant) -> void:
	if e.closed:
		return
	var key: String = str(meta)
	var next_depth: int = e.depth + 1
	if next_depth >= TOOLTIP_MAX_DEPTH:
		return
	if _chain.size() > next_depth:
		if _chain[next_depth].key == key:
			e.hovered_term = key
			if _chain.size() == next_depth + 1 and not _chain[next_depth].locked:
				_lock_timer.start(TOOLTIP_LOCK_DELAY)
			_schedule_evaluation()
			return
		_close_from(next_depth)
	_open_tooltip(key, next_depth, null, _pointer)
	e.hovered_term = key

## The pointer left a term inside tooltip [param e].
func _on_meta_hover_ended(e: TooltipEntry) -> void:
	e.hovered_term = ""
	_schedule_evaluation()

## The pointer rested long enough: locks the innermost tooltip so the pointer can move into it.
func _on_lock_timeout() -> void:
	if _chain.is_empty():
		return
	var last: int = _chain.size() - 1
	var e: TooltipEntry = _chain[last]
	if e.locked or not _source_held(last):
		return
	e.locked = true
	e.panel.mouse_filter = Control.MOUSE_FILTER_STOP
	e.rtl.mouse_filter = Control.MOUSE_FILTER_STOP
	e.panel.add_theme_stylebox_override("panel", _tooltip_style(true))

## Starts the grace timer (if idle) so the chain is checked shortly for tooltips to close.
func _schedule_evaluation() -> void:
	if not _chain.is_empty() and _grace_timer.is_stopped():
		_grace_timer.start(TOOLTIP_CLOSE_GRACE)

## Closes the innermost tooltip if the pointer no longer holds it, then keeps stepping outward.
func _on_grace_timeout() -> void:
	if _chain.is_empty():
		return
	var last: int = _chain.size() - 1
	if _is_held(last):
		return
	_close_from(last)
	if not _chain.is_empty() and not _is_held(_chain.size() - 1):
		_grace_timer.start(TOOLTIP_CLOSE_STEP)

## True while tooltip [param from_index] or any deeper one is still 'held': the pointer is on its source, inside its locked panel, or on a deeper one.
func _is_held(from_index: int) -> bool:
	for j in range(from_index, _chain.size()):
		var e: TooltipEntry = _chain[j]
		if e.locked and Rect2(e.panel.global_position, e.panel.size).has_point(_pointer):
			return true
		if _source_held(j):
			return true
	return false

## True if the pointer is on the source of tooltip [param index] (the node, or the term in the tooltip one level up).
func _source_held(index: int) -> bool:
	var e: TooltipEntry = _chain[index]
	if index == 0:
		return e.source_node != null and is_instance_valid(e.source_node) \
			and e.source_node.get_global_rect().has_point(_pointer)
	return _chain[index - 1].hovered_term == e.key

## Closes tooltips from [param index] to the innermost; stops both timers once none are left.
func _close_from(index: int) -> void:
	while _chain.size() > index:
		var e: TooltipEntry = _chain.pop_back()
		e.closed = true
		if is_instance_valid(e.panel):
			e.panel.hide()
			e.panel.queue_free()
	if _chain.is_empty():
		_lock_timer.stop()
		_grace_timer.stop()

# ==============================================================================
# TOOLTIP CONTENT (BBCode)
# ==============================================================================
## [param c] as a '#rrggbb' string for BBCode.
func _hex(c: Color) -> String:
	return "#" + c.to_html(false)

## Escapes '[' so text is not read as BBCode.
func _esc(s: String) -> String:
	return s.replace("[", "[lb]")

## Display name of resource [param res_id].
func _res_name(res_id: String) -> String:
	return res_id.capitalize()

## BBCode for a coloured term; a hoverable link (opens a nested tooltip with [param key]) when [param allow_terms], else plain coloured text.
func _term(key: String, text: String, color: Color, allow_terms: bool) -> String:
	if allow_terms:
		return "[url=%s][color=%s]%s[/color][/url]" % [key, _hex(color), _esc(text)]
	return "[color=%s]%s[/color]" % [_hex(color), _esc(text)]

## BBCode body of the tooltip for tech [param tech_id]: name, era, description, cost, requirements, unlocks and research status.
## [param allow_terms] false at the deepest level (no further nested links).
func _tech_tooltip_text(tech_id: String, allow_terms: bool) -> String:
	var t: Dictionary = _find_tech(tech_id)
	if t.is_empty():
		return _esc(tech_id)
	var muted: String = _hex(C_TT_MUTED)
	var lines: Array[String] = []
	lines.append("[b][color=%s]%s[/color][/b]" % [_hex(C_TT_TITLE), _esc(str(t["name"]))])
	var era_line: String = _esc(_sys.get_era_name(int(t["era"])))
	if _era_gate_ids.has(tech_id):
		era_line += "  •  " + TXT_ERA_GATE
	lines.append("[color=%s]%s[/color]" % [muted, era_line])
	lines.append(_esc(str(t["desc"])))
	lines.append("")

	# Cost: green = affordable, red = short; a 'have N' note is added so it is not colour only.
	var cost: Dictionary = _sys.tech_cost(t)
	var cost_parts: Array[String] = []
	for k in cost.keys():
		var rid: String = str(k)
		var need: int = int(cost[k])
		var have: int = GameManager.get_resource(rid)
		var ok: bool = have >= need
		var label: String = "%d " % need
		var piece: String = "[color=%s]%s[/color]" % [_hex(C_TT_GOOD if ok else C_TT_BAD), label] \
			+ _term(KEY_RES + rid, _res_name(rid), C_TT_GOOD if ok else C_TT_BAD, allow_terms)
		if not ok:
			piece += "[color=%s] (%s %d)[/color]" % [_hex(C_TT_BAD), TXT_HAVE, have]
		cost_parts.append(piece)
	lines.append("[color=%s]%s:[/color] %s" % [muted, TXT_COST, ", ".join(cost_parts)])

	# Required technologies.
	var requires: Array = t.get("requires", [])
	if not requires.is_empty():
		lines.append("[color=%s]%s:[/color]" % [muted, TXT_REQUIRES])
		for rid in requires:
			var done: bool = _sys.is_requirement_met(t, str(rid))
			var col: Color = C_TT_GOOD if done else C_TT_BAD
			var req_txt: String = _term(KEY_TECH + str(rid), _sys.get_tech_name(str(rid)), col, allow_terms)
			# Local-path alternatives accepted instead ("accepts_alt"): shown as "A / B".
			if bool(t.get("accepts_alt", false)):
				for alt_id in _sys.get_alternatives_for(str(rid)):
					req_txt += " / " + _term(KEY_TECH + str(alt_id), _sys.get_tech_name(str(alt_id)), col, allow_terms)
			lines.append("   %s [color=%s]— %s[/color]" % [
				req_txt, _hex(col), TXT_DONE if done else TXT_NOT_DONE])

	# What it unlocks (recipes and buildings whose req_tech is this tech).
	var unlocks: Dictionary = _sys.get_tech_unlocks(tech_id)
	var recipes: Array = unlocks["recipes"]
	var buildings: Array = unlocks["buildings"]
	if not recipes.is_empty() or not buildings.is_empty():
		lines.append("[color=%s]%s:[/color]" % [muted, TXT_UNLOCKS])
		if not recipes.is_empty():
			lines.append("   %s: %s" % [TXT_RECIPES, _esc(", ".join(PackedStringArray(recipes)))])
		if not buildings.is_empty():
			lines.append("   %s: %s" % [TXT_BUILDINGS, _esc(", ".join(PackedStringArray(buildings)))])

	# Status line: researched, can research, or why not.
	lines.append("")
	if _sys.is_tech_unlocked(tech_id):
		lines.append("[color=%s]%s[/color]" % [_hex(C_TT_GOOD), TXT_RESEARCHED])
	else:
		var chk: Dictionary = _sys.can_research(tech_id)
		if bool(chk["ok"]):
			lines.append("[color=%s]%s[/color]" % [_hex(C_TT_GOOD), TXT_CAN_RESEARCH])
		else:
			lines.append("[color=%s]%s: %s[/color]" % [_hex(C_TT_WARN), TXT_CANNOT_RESEARCH,
				_esc(_explain_block(tech_id, str(chk["reason"])))])
	return "\n".join(PackedStringArray(lines))

## BBCode body of the tooltip for resource [param res_id]: its name and how many the player owns.
func _resource_tooltip_text(res_id: String) -> String:
	return "[b][color=%s]%s[/color][/b]\n%s: %d" % [_hex(C_TT_TERM), _esc(_res_name(res_id)), TXT_OWNED, GameManager.get_resource(res_id)]

# ==============================================================================
# INNER CLASSES
# ==============================================================================

## One tooltip in the chain (its index in the chain is its depth).
class TooltipEntry extends RefCounted:
	## Tooltip key: KEY_TECH or KEY_RES prefix plus id.
	var key: String = ""
	## Nesting level, 0 = the node's own tooltip.
	var depth: int = 0
	## The floating panel.
	var panel: PanelContainer = null
	## The BBCode text inside the panel.
	var rtl: RichTextLabel = null
	## The hovered node (depth 0 only).
	var source_node: Control = null        # depth 0 only
	## Pointer position when opened (for nested tooltips).
	var anchor: Vector2 = Vector2.ZERO     # pointer position when opened (nested tooltips)
	## True once locked, i.e. the pointer may enter it.
	var locked: bool = false
	## True once closed; stops pending async placement.
	var closed: bool = false
	## Key of the term inside this tooltip that is currently hovered.
	var hovered_term: String = ""          # term inside this tooltip that is hovered


## Layer that draws the prerequisite arrows above all nodes; it ignores the mouse.
class EdgeLayer extends Control:
	## Edge dictionaries shared with TechTreeScreen._edges (the same array, so status changes show on redraw).
	var edges: Array[Dictionary] = []

	## Makes the layer mouse-transparent.
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Draws every arrow (polyline plus head), grouped by status so active arrows draw over dim ones.
	func _draw() -> void:
		for status: int in [TechTreeScreen.EDGE_DIM, TechTreeScreen.EDGE_ACTIVE, TechTreeScreen.EDGE_DONE]:
			var col: Color = TechTreeScreen.C_EDGE_DIM
			if status == TechTreeScreen.EDGE_ACTIVE:
				col = TechTreeScreen.C_EDGE_ACTIVE
			elif status == TechTreeScreen.EDGE_DONE:
				col = TechTreeScreen.C_EDGE_DONE
			for e in edges:
				if int(e["status"]) != status:
					continue
				var pts: PackedVector2Array = e["points"]
				draw_polyline(pts, col, TechTreeScreen.LINE_WIDTH)
				var tip: Vector2 = pts[pts.size() - 1]
				var dir: Vector2 = e["dir"]
				var perp: Vector2 = Vector2(-dir.y, dir.x)
				var back: Vector2 = tip - dir * TechTreeScreen.ARROW_LENGTH
				draw_colored_polygon(PackedVector2Array([
					tip, back + perp * TechTreeScreen.ARROW_HALF_WIDTH, back - perp * TechTreeScreen.ARROW_HALF_WIDTH]), col)


## One tech node: a card with icon, name, a frame by state, and a tick or padlock badge.
class TechNodeView extends Control:
	## Pointer entered the node. [param tech_id] identifies it.
	signal hover_started(tech_id: String)
	## Pointer left the node.
	signal hover_ended(tech_id: String)
	## Node was left-clicked.
	signal activated(tech_id: String)

	## State: already researched.
	const STATE_RESEARCHED: int = 0
	## State: can be researched (requirements met).
	const STATE_AVAILABLE: int = 1
	## State: not available yet.
	const STATE_LOCKED: int = 2

	## Id of the tech this node shows.
	var tech_id: String = ""
	## One of the STATE_* values.
	var tech_state: int = STATE_LOCKED
	## Whether the player has the resources for it (affects the frame and glow).
	var affordable: bool = false
	## Whether to draw the era-gate star.
	var is_era_gate: bool = false
	## Full-colour icon.
	var _icon: Texture2D = null
	## Grey icon used while locked.
	var _icon_locked: Texture2D = null
	## True while the pointer is over the node (brightens it).
	var _hovered: bool = false
	## Name label.
	var _label: Label = null

	## Builds the card: fixed size, the wrapped name label, and the hover signals.
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = TechTreeScreen.NODE_SIZE
		size = TechTreeScreen.NODE_SIZE
		_label = Label.new()
		_label.position = Vector2(TechTreeScreen.NODE_TEXT_LEFT, 2.0)
		_label.size = Vector2(TechTreeScreen.NODE_SIZE.x - TechTreeScreen.NODE_TEXT_LEFT - TechTreeScreen.NODE_TEXT_RIGHT_PAD,
			TechTreeScreen.NODE_SIZE.y - 4.0)
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_label.max_lines_visible = TechTreeScreen.NODE_LABEL_MAX_LINES
		_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.add_theme_font_size_override("font_size", TechTreeScreen.NODE_LABEL_FONT_SIZE)
		_label.add_theme_constant_override("line_spacing", TechTreeScreen.NODE_LABEL_LINE_SPACING)
		add_child(_label)
		mouse_entered.connect(_on_mouse_entered)
		mouse_exited.connect(_on_mouse_exited)

	## Sets the node's identity once at build time: id, icons, name text and whether it is an era gate.
	func configure(id: String, display_name: String, icon: Texture2D, icon_locked: Texture2D, era_gate: bool) -> void:
		tech_id = id
		_icon = icon
		_icon_locked = icon_locked
		is_era_gate = era_gate
		_label.text = display_name
		_apply_label_color()
		queue_redraw()

	## Changes the shown state; redraws only when something changed.
	func set_visual_state(new_state: int, new_affordable: bool) -> void:
		if new_state == tech_state and new_affordable == affordable:
			return
		tech_state = new_state
		affordable = new_affordable
		_apply_label_color()
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if tech_state == STATE_AVAILABLE else Control.CURSOR_ARROW
		queue_redraw()

	## Colours the name by state and affordability.
	func _apply_label_color() -> void:
		var col: Color = TechTreeScreen.C_TEXT_LOCKED
		if tech_state == STATE_RESEARCHED:
			col = TechTreeScreen.C_TEXT_DONE
		elif tech_state == STATE_AVAILABLE:
			col = TechTreeScreen.C_TEXT_AVAIL if affordable else TechTreeScreen.C_TEXT_AVAIL_DIM
		_label.add_theme_color_override("font_color", col)

	## Marks the node hovered and emits hover_started.
	func _on_mouse_entered() -> void:
		_hovered = true
		queue_redraw()
		hover_started.emit(tech_id)

	## Clears the hover mark and emits hover_ended.
	func _on_mouse_exited() -> void:
		_hovered = false
		queue_redraw()
		hover_ended.emit(tech_id)

	## Left click emits activated (the tree decides whether research is allowed).
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			activated.emit(tech_id)

	## Draws the card: background and frame by state (brighter on hover), glow, icon in its well, tick or padlock badge, and the era-gate star.
	func _draw() -> void:
		var bg: Color = TechTreeScreen.C_NODE_LOCKED_BG
		var border: Color = TechTreeScreen.C_LOCKED
		var well: Color = TechTreeScreen.C_WELL_LOCKED
		var bw: int = 2
		var tint: Color = Color(1.0, 1.0, 1.0, 1.0)
		var tex: Texture2D = _icon_locked
		match tech_state:
			STATE_RESEARCHED:
				bg = TechTreeScreen.C_NODE_DONE_BG
				border = TechTreeScreen.C_DONE
				well = TechTreeScreen.C_WELL_DONE
				tex = _icon
			STATE_AVAILABLE:
				bg = TechTreeScreen.C_NODE_AVAIL_BG if affordable else TechTreeScreen.C_NODE_AVAIL_DIM_BG
				border = TechTreeScreen.C_AVAIL if affordable else TechTreeScreen.C_AVAIL_DIM
				well = TechTreeScreen.C_WELL_AVAIL
				bw = 3 if affordable else 2
				tex = _icon
				if not affordable:
					tint = Color(0.82, 0.82, 0.82, 1.0)
		if _hovered:
			bg = bg.lightened(0.12)
			border = border.lightened(0.25)
		# Card: frame colours by state, brighter on hover, plus a glow when researchable and affordable.
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(bw)
		sb.set_corner_radius_all(TechTreeScreen.NODE_CORNER_RADIUS)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		if tech_state == STATE_AVAILABLE and affordable:
			draw_rect(Rect2(Vector2(-2.0, -2.0), size + Vector2(4.0, 4.0)), TechTreeScreen.C_GLOW, false, 1.0)
		draw_rect(TechTreeScreen.NODE_ICON_WELL, well)
		if tex != null:
			# Fixed size: icons may carry several texels per UI pixel (art_scale)
			var isz := Vector2(PixelArtFactory.TECH_ICON_SIZE, PixelArtFactory.TECH_ICON_SIZE)
			draw_texture_rect(tex, Rect2(TechTreeScreen.NODE_ICON_POS, isz), false, tint)
		var c: Vector2 = TechTreeScreen.NODE_BADGE_CENTER
		var r: float = TechTreeScreen.NODE_BADGE_RADIUS
		# Badge: tick when researched, padlock when locked.
		if tech_state == STATE_RESEARCHED:
			draw_circle(c, r, TechTreeScreen.C_BADGE_DONE_BG)
			draw_arc(c, r, 0.0, TAU, 20, TechTreeScreen.C_DONE, 1.5)
			draw_polyline(PackedVector2Array([c + Vector2(-3.0, 0.0), c + Vector2(-1.0, 2.5), c + Vector2(3.5, -2.5)]), Color.WHITE, 2.0)
		elif tech_state == STATE_LOCKED:
			draw_circle(c, r, TechTreeScreen.C_BADGE_LOCK_BG)
			draw_arc(c, r, 0.0, TAU, 20, TechTreeScreen.C_LOCKED, 1.5)
			draw_rect(Rect2(c + Vector2(-3.0, -0.5), Vector2(6.0, 4.5)), TechTreeScreen.C_LOCK_METAL)
			draw_arc(c + Vector2(0.0, -0.5), 2.2, PI, TAU, 8, TechTreeScreen.C_LOCK_METAL, 1.4)
		# Star at the top-left corner for techs that gate an era advance.
		if is_era_gate:
			var sc: Vector2 = Vector2(7.0, 7.0)
			var star: PackedVector2Array = PackedVector2Array()
			for i in range(10):
				var rad: float = 5.5 if i % 2 == 0 else 2.4
				var ang: float = -PI * 0.5 + float(i) * PI / 5.0
				star.append(sc + Vector2(cos(ang), sin(ang)) * rad)
			draw_colored_polygon(star, TechTreeScreen.C_STAR)
			var outline: PackedVector2Array = star.duplicate()
			outline.append(star[0])
			draw_polyline(outline, TechTreeScreen.C_STAR_EDGE, 1.0)
