extends Node2D
## Dusk A-select: what a plain left click / tap inspects and its ring (U5).
##
## The precedence lives in grid_view.gd `_open_building_at` (everything that
## does something on a click today first, then a unit, then a building that
## does nothing / a camp / a cave, then open ground). This node only remembers
## what is inspected (`kind`, `uid`, `building`, `camp_id`, `cave_id`), draws
## its 1 px dithered ring from palette colours with `_draw()`, tells the army
## which unit gets HP digits (`army.inspect_uid`) and which building gets them
## (`digit_building()`), times the ghost chip of a hurt building and feeds the
## info panel (`scripts/inspect_panel.gd`, `info()`).
##
## A panel / roof-flag building (Wolf Den, Research, Barracks, Archery Range)
## keeps doing exactly what it does today; `opened` is true while its own panel
## / armed roof flag is up, and it gets the gold ring and HP digits meanwhile.
## Nothing here ever selects a unit or gives an order.
##
## Reduce motion (`Look.reduce_motion`): no ghost-chip fade (the bar just drops).
## There is no ring pulse.

const TILE := 16
const COL_ENEMY := DuskColours.RED3   ## palette red3: enemies, camps, caves
const COL_OWN := DuskColours.GOLD2     ## palette gold2: own things
const GHOST_SECONDS := 0.4
const GHOST_LIGHT := 0.35            ## how much lighter the ghost chip is
const GHOST_BAR_FILL := DuskColours.GREEN4   ## palette green5 (grid_view's HP fill)

var main: Node
var panel = null                     ## inspect_panel.gd (set by main)
var kind := ""                       ## "" | "unit" | "wolf" | "villager" | "building" | "camp" | "cave" | "ruin"
var uid := 0                         ## unit uid ("unit" / "wolf")
var building := GridModel.NO_BUILDING
var opened := false                  ## building with its own panel / roof flag up
var camp_id := ""
var cave_id := ""
var ruin_id := ""                     ## Dusk C-ruins: which ruin (main.ruins)
var _walker: Dictionary = {}
var _carrier: Dictionary = {}
var _b_last := -1.0                  ## last fill fraction of the inspected building
var _ghost_frac := 0.0
var _ghost_age := -1.0               ## < 0 = no ghost chip


func setup(p_main: Node) -> void:
	main = p_main
	name = "Inspect"
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS   # the Esc menu pauses the tree: it still lets go
	if main.building_hp != null and main.building_hp.has_signal("damaged"):
		main.building_hp.damaged.connect(_on_building_damaged)


func is_active() -> bool:
	return kind != ""


## The ring colour: gold for the player's own things, red for everything else.
func ring_color() -> Color:
	match kind:
		"unit":
			var u: Dictionary = main.army.get_unit(uid)
			return COL_OWN if str(u.get("side", "")) == "player" else COL_ENEMY
		"wolf", "villager":
			return COL_OWN
		"building":
			return COL_ENEMY if _camp_piece(building) else COL_OWN
	return COL_ENEMY


func _camp_piece(id: int) -> bool:
	if id == GridModel.NO_BUILDING:
		return false
	var cs = main.town.camps if main.town != null else null
	if cs == null:
		return false
	var info: Dictionary = main.model.get_building(id)
	if info.is_empty():
		return false
	for cell in main.model.footprint(info.origin, info.size):
		if not cs.camp_of_cell(cell).is_empty():
			return true
	return false


## The building that shows the 3 x 5 HP digits (inspected or opened), 0 = none.
func digit_building() -> int:
	if kind != "building" or int(building) == GridModel.NO_BUILDING:
		return 0
	if main.model.get_building(building).is_empty():
		return 0
	if main.building_hp == null or not main.building_hp.has_hp(building):
		return 0
	return building


## The ghost chip of the inspected building: {} or {"frac": old fill, "age": s}.
func ghost() -> Dictionary:
	if _ghost_age < 0.0:
		return {}
	return {"frac": _ghost_frac, "age": _ghost_age}


# --- Picking ---------------------------------------------------------------------

func clear() -> void:
	var had := kind != "" or int(_army_uid()) != 0
	kind = ""
	uid = 0
	building = GridModel.NO_BUILDING
	opened = false
	camp_id = ""
	cave_id = ""
	ruin_id = ""
	_walker = {}
	_carrier = {}
	_ghost_age = -1.0
	_b_last = -1.0
	_set_army_uid(0)
	if visible:
		visible = false
	queue_redraw()
	if had and panel != null:
		panel.refresh()


func _army_uid() -> int:
	var a = main.army if main != null else null
	return int(a.inspect_uid) if a != null else 0


func _set_army_uid(u: int) -> void:
	if main != null and main.army != null:
		main.army.inspect_uid = u


func _begin() -> void:
	_walker = {}
	_carrier = {}
	_ghost_age = -1.0
	_b_last = -1.0
	visible = true
	queue_redraw()


## Rule 2: a unit under world point `p` (an army unit of any side, the wolf's
## unit, a villager, a carrier). False when there is none.
func pick_unit(p: Vector2) -> bool:
	if main == null or main.army == null:
		return false
	var u: Dictionary = main.army.unit_at(p, "")
	if not u.is_empty():
		if u.has("wolf"):
			var w = main.town.wolf if main.town != null else null
			if w != null and not w.unit().is_empty():
				_pick_wolf(w)
				return true
		_pick_unit(u)
		return true
	var wk = main.view.walkers if main.view != null else null
	if wk != null:
		var w: Dictionary = wk.walker_at(p)
		if not w.is_empty():
			clear()
			kind = "villager"
			_begin()
			_walker = w
			return true
	var car = main.view.carriers if main.view != null else null
	if car != null:
		for c in car.carriers:
			if not car.is_outside(c):
				continue
			if Rect2(c.pos - Vector2(4, 9), Vector2(8, 11)).has_point(p):
				clear()
				kind = "villager"
				_begin()
				_carrier = c
				return true
	return false


func _pick_unit(u: Dictionary) -> void:
	clear()
	kind = "unit"
	uid = int(u.uid)
	_set_army_uid(uid)
	_begin()


func _pick_wolf(w) -> void:
	clear()
	kind = "wolf"
	uid = int(w.unit().uid)
	_set_army_uid(uid)
	_begin()


## The wolf was selected (a click on it, the Den panel's Command): inspect it.
func set_wolf(w) -> void:
	if w == null or w.unit().is_empty():
		clear()
		return
	_pick_wolf(w)


## Rule 1: a building that opens a panel / arms its roof flag on a click today.
## `p_opened` = true (its panel / roof flag is up); ring + digits while it is.
func pick_building(id: int, p_opened := false) -> void:
	clear()
	if main.model.get_building(id).is_empty():
		return
	kind = "building"
	building = id
	opened = p_opened
	_b_last = _b_frac()
	_begin()


## Rule 3: a ruin, a camp hall or a cave over town tile `cell`.
func pick_place(_p: Vector2, cell: Vector2i) -> bool:
	if cell == GridModel.NO_TILE:
		return false
	var rs_ruin = main.get("ruins")
	if rs_ruin != null:
		var r: Dictionary = rs_ruin.ruin_at_cell(cell)
		if not r.is_empty():
			clear()
			kind = "ruin"
			ruin_id = str(r.id)
			_begin()
			return true
	var cs = main.town.camps if main.town != null else null
	if cs != null:
		var c: Dictionary = cs.camp_hall_at(cell)
		if not c.is_empty():
			clear()
			kind = "camp"
			camp_id = str(c.id)
			_begin()
			return true
	if main.caves != null:
		for c in main.caves.caves:
			if Rect2i(c.tile, Vector2i(2, 2)).has_point(cell):
				clear()
				kind = "cave"
				cave_id = str(c.id)
				_begin()
				return true
		var rs: Dictionary = main.caves.raid_source
		if not rs.is_empty() and Rect2i(Vector2i(rs.tile), Vector2i(2, 2)).has_point(cell):
			clear()
			kind = "cave"
			cave_id = str(rs.get("id", ""))
			_begin()
			return true
	return false


# --- Each frame: validate, ghost clock, redraw ------------------------------------

func _process(delta: float) -> void:
	if main == null:
		return
	var menu_open: bool = main.menu != null and main.menu.is_open()
	var in_dungeon: bool = main.dungeons != null and main.dungeons.viewing != ""
	if kind != "" and (menu_open or in_dungeon):
		clear()
	_tick(GameSpeed.real_delta(delta))
	if panel != null:
		panel.refresh()


## `dt` in real seconds: advance the ghost chip and drop the inspection when
## the thing died, was demolished or its panel closed (tests call this directly).
func _tick(dt: float) -> void:
	if kind == "":
		return
	_validate()
	if kind == "building":
		_b_last = _b_frac()
	if _ghost_age >= 0.0:
		_ghost_age += dt
		if _ghost_age >= GHOST_SECONDS:
			_ghost_age = -1.0
	if kind != "":
		queue_redraw()


func _validate() -> void:
	match kind:
		"unit":
			if main.army == null or not main.army.is_alive(uid):
				clear()
		"wolf":
			var w = main.town.wolf if main.town != null else null
			if w == null or w.unit().is_empty() or int(w.unit().uid) != uid or not w.selected:
				clear()
		"villager":
			if not _walker.is_empty():
				var ok := false
				for x in main.view.walkers.walkers:
					if is_same(x, _walker):
						ok = true
						break
				if not ok:
					clear()
			elif not _carrier.is_empty():
				var car = main.view.carriers
				var ok2 := false
				if car != null:
					for x in car.carriers:
						if is_same(x, _carrier):
							ok2 = true
							break
				if not ok2:
					clear()
			else:
				clear()
		"building":
			if main.model.get_building(building).is_empty() or int(building) == GridModel.NO_BUILDING:
				clear()
			elif opened and not _still_open():
				clear()
		"camp":
			var cs = main.town.camps if main.town != null else null
			if cs == null:
				clear()
			else:
				var c: Dictionary = cs.get_camp(camp_id)
				if c.is_empty() or bool(c.get("won", false)) or bool(c.get("lost", false)):
					clear()
		"cave":
			if main.caves == null:
				clear()
			else:
				var rs: Dictionary = main.caves.raid_source
				if main.caves.get_cave(cave_id).is_empty() and str(rs.get("id", "")) != cave_id:
					clear()
		"ruin":
			var rs_ruin = main.get("ruins")
			if rs_ruin == null or rs_ruin.get_ruin(ruin_id).is_empty():
				clear()
		_:
			clear()


## Is the panel / roof-flag building still the opened one?
func _still_open() -> bool:
	var type := str(main.model.get_building(building).type)
	if main.town.wolf != null and type == str(main.town.wolf.cfg.get("den", "wolf_den")):
		return main.den_panel != null and main.den_panel.is_open() and int(main.den_panel.den) == int(building)
	if main.research != null and type == str(main.research.building_type):
		return main.research_panel != null and main.research_panel.is_open()
	if main.barracks != null and main.barracks.is_barracks(building):
		return int(main.open_barracks) == int(building)
	return false


func _b_frac() -> float:
	if building == GridModel.NO_BUILDING or main.building_hp == null or not main.building_hp.state.has(building):
		return -1.0
	var s: Dictionary = main.building_hp.state[building]
	return float(s.hp) / maxf(float(s.max), 1.0)


func _on_building_damaged(id: int, hp: int, max_hp: int) -> void:
	if kind != "building" or id != int(building):
		return
	var now := float(hp) / maxf(float(max_hp), 1.0)
	if not Look.motion():
		_ghost_age = -1.0
		_b_last = now
		return
	if _b_last > now + 0.0001:
		_ghost_frac = _b_last
		_ghost_age = 0.0
	_b_last = now
	queue_redraw()


# --- The text the panel shows -----------------------------------------------------

## {"title", "hp", "line"} for the inspected thing; {} for nothing or for a
## building that has its own panel up.
func info() -> Dictionary:
	match kind:
		"unit":
			var u: Dictionary = main.army.get_unit(uid)
			if u.is_empty():
				return {}
			var d: Dictionary = main.army.def_of(u)
			return {"title": str(d.get("name", str(u.get("kind", "")).capitalize())),
				"hp": "HP %d/%d" % [int(u.hp), int(u.max_hp)], "line": _unit_line(u)}
		"wolf":
			var w = main.town.wolf if main.town != null else null
			if w == null or w.unit().is_empty():
				return {}
			var u: Dictionary = w.unit()
			var form: String = w.form_name()
			return {"title": form, "hp": "HP %d/%d" % [int(u.hp), int(u.max_hp)],
				"line": "%s - %s" % [str(w.job).capitalize(), form]}
		"villager":
			return {"title": "Villager", "hp": "", "line": _villager_line()}
		"building":
			if opened:
				return {}
			return _building_info()
		"camp":
			var cs = main.town.camps if main.town != null else null
			if cs == null:
				return {}
			var c: Dictionary = cs.get_camp(camp_id)
			if c.is_empty():
				return {}
			return {"title": str(c.get("name", camp_id)), "hp": "",
				"line": "%d guards left" % cs.guards(c).size()}
		"cave":
			return _cave_info()
		"ruin":
			var rs_ruin = main.get("ruins") if main != null else null
			if rs_ruin == null:
				return {}
			var r: Dictionary = rs_ruin.get_ruin(ruin_id)
			if r.is_empty():
				return {}
			return {"title": "Ruin", "hp": "", "line": "%d guards left" % rs_ruin.guards(r).size()}
	return {}


func _unit_line(u: Dictionary) -> String:
	if int(u.get("carry_n", 0)) > 0 and str(u.get("carry", "")) != "":
		return "Carrying %s" % str(u.carry).capitalize()
	var order := str(u.get("order", "idle"))
	if u.has("raid"):
		if str(u.get("raid_state", "")) == "leave":
			return "Leaving"
		if order == "attack":
			return "Fighting"
		if order == "raid":
			return "Raiding"
		return "Walking" if main.army.is_moving(u) else "Idle"
	match order:
		"attack":
			return "Fighting"
		"move", "return":
			return "Walking"
		"raid":
			return "Raiding"
		"patrol":
			return "Walking" if main.army.is_moving(u) else "Idle"
	return "Walking" if main.army.is_moving(u) else "Idle"


func _villager_line() -> String:
	if not _carrier.is_empty():
		var car = main.view.carriers
		if car != null:
			if car.has_item(_carrier):
				var res := str(_carrier.get("res", _carrier.get("item", "")))
				return "Carrying %s" % res.capitalize()
			return "Walking" if car.is_outside(_carrier) else "Idle"
		return "Idle"
	if _walker.is_empty():
		return "Idle"
	return "Walking" if main.view.walkers.is_outside(_walker) else "Idle"


func _building_info() -> Dictionary:
	var b: Dictionary = main.model.get_building(building)
	if b.is_empty():
		return {}
	var type: Dictionary = main.catalog.get_type(str(b.type))
	var title := str(type.get("name", str(b.type)))
	var hp := ""
	if main.building_hp != null and main.building_hp.has_hp(building):
		hp = "HP %d/%d" % [main.building_hp.hp_of(building), main.building_hp.max_of(building)]
	var con = main.town.get("construction") if main.town != null else null
	if con != null and con.is_site(building):
		var rec: Dictionary = con.record_of(building)
		var target := str(rec.get("target", ""))
		var tn: String = str(main.catalog.get_type(target).get("name", target))
		return {"title": tn if tn != "" else title, "hp": hp, "line": "Under construction"}
	var line := ""
	var parts: PackedStringArray = []
	var workers := int(type.get("workers", 0))
	if workers > 0:
		var filled := workers
		if main.economy.jobs != null:
			filled = main.economy.jobs.filled(building)
		else:
			filled = workers if main.economy.is_active(building) else 0
		parts.append("Workers %d/%d" % [filled, workers])
	var produces: Dictionary = type.get("produces", {})
	if not produces.is_empty() and main.economy.is_working(building):
		var f := float(main.economy.boost.get(building, 1.0))
		if main.economy.jobs != null:
			f *= main.economy.jobs.fraction(building) * main.economy.jobs.mood_mult(building)
		for r in produces:
			var rate: float = float(produces[r]) * f * float(main.economy.rate_mult.get(r, 1.0))
			if rate > 0.0:
				parts.append("+%s %s/min" % [Economy.num_text(rate * 60.0), str(r).capitalize()])
	if parts.is_empty():
		if int(type.get("population", 0)) > 0:
			line = "Houses %d" % int(type.population)
		elif int(type.get("storage", 0)) > 0:
			line = "Stores %d" % int(type.storage)
		elif type.get("keep", false):
			line = "Your Keep"
		elif type.get("wall", false):
			line = "Wall"
		elif type.has("tower"):
			line = "Tower"
	else:
		line = "  ".join(parts)
	return {"title": title, "hp": hp, "line": line}


func _cave_info() -> Dictionary:
	var c: Dictionary = main.caves.get_cave(cave_id) if main.caves != null else {}
	if not c.is_empty():
		var waves: Array = c.get("waves", [])
		var line := "Cleared" if bool(c.get("cleared", false)) else "Wave %d of %d" % [
			mini(int(c.get("wave", 0)) + 1, maxi(waves.size(), 1)), waves.size()]
		return {"title": str(c.get("name", c.id)), "hp": "", "line": line}
	var rs: Dictionary = main.caves.raid_source if main.caves != null else {}
	if str(rs.get("id", "")) == cave_id:
		return {"title": str(rs.get("name", "Cave")), "hp": "", "line": "Raiders"}
	return {}


# --- Drawing: the dithered ring, the building's digits and ghost chip -------------

func _draw() -> void:
	if kind == "" or main == null:
		return
	var col := ring_color()
	match kind:
		"unit":
			var u: Dictionary = main.army.get_unit(uid)
			if u.is_empty():
				return
			var p: Vector2 = main.army.elevated_pos(u).round()
			var foot := p + Vector2(0, 1 if u.get("elevated", false) else 5)
			_draw_ellipse(foot, 6, 2, col)
		"wolf":
			var w = main.town.wolf if main.town != null else null
			if w == null or w.unit().is_empty():
				return
			var p: Vector2 = main.army.elevated_pos(w.unit()).round()
			_draw_ellipse(p + Vector2(0, 5), 8, 3, col)
		"villager":
			var at: Vector2 = Vector2.ZERO
			if not _walker.is_empty():
				at = _walker.pos
			elif not _carrier.is_empty():
				at = _carrier.pos
			else:
				return
			_draw_ellipse(at.round(), 4, 2, col)
		"building":
			var b: Dictionary = main.model.get_building(building)
			if b.is_empty():
				return
			var r := Rect2(Vector2(b.origin * TILE), Vector2(b.size * TILE))
			_draw_footprint_ring(r, col)
			_draw_building_digits(b)
		"camp":
			var cs = main.town.camps if main.town != null else null
			if cs == null:
				return
			var c: Dictionary = cs.get_camp(camp_id)
			if c.is_empty():
				return
			_draw_footprint_ring(Rect2(Vector2(c.origin * TILE), Vector2(32, 32)), col)
		"cave":
			var tile = null
			if main.caves != null:
				var c: Dictionary = main.caves.get_cave(cave_id)
				if not c.is_empty():
					tile = c.tile
				elif str(main.caves.raid_source.get("id", "")) == cave_id:
					tile = main.caves.raid_source.tile
			if tile == null:
				return
			_draw_footprint_ring(Rect2(Vector2(Vector2i(tile) * TILE), Vector2(32, 32)), col)
		"ruin":
			var rs_ruin = main.get("ruins")
			if rs_ruin == null:
				return
			var r: Dictionary = rs_ruin.get_ruin(ruin_id)
			if r.is_empty():
				return
			_draw_footprint_ring(Rect2(Vector2(Vector2i(r.origin) * TILE), Vector2(48, 48)), col)


## 1 px dotted ellipse under the feet (top and bottom arcs, every other pixel).
func _draw_ellipse(c: Vector2, rx: int, ry: int, col: Color) -> void:
	var cx := int(c.x)
	var cy := int(c.y)
	for dx in range(-rx, rx + 1):
		var t := float(dx) / float(rx)
		var dy := int(roundf(float(ry) * sqrt(maxf(0.0, 1.0 - t * t))))
		if posmod(dx + dy, 2) == 0:
			draw_rect(Rect2(cx + dx, cy - dy, 1, 1), col)
			draw_rect(Rect2(cx + dx, cy + dy, 1, 1), col)


## 1 px dotted ring just outside a footprint rect (every other pixel along each edge).
func _draw_footprint_ring(r: Rect2, col: Color) -> void:
	var x0 := int(r.position.x) - 1
	var y0 := int(r.position.y) - 1
	var x1 := int(r.end.x)
	var y1 := int(r.end.y)
	for x in range(x0, x1 + 1):
		if posmod(x - x0, 2) == 0:
			draw_rect(Rect2(x, y0, 1, 1), col)
			draw_rect(Rect2(x, y1, 1, 1), col)
	for y in range(y0, y1 + 1):
		if posmod(y - y0, 2) == 0:
			draw_rect(Rect2(x0, y, 1, 1), col)
			draw_rect(Rect2(x1, y, 1, 1), col)


## The inspected / opened building's "cur/max" digits (the army's 3 x 5 font,
## same _draw_text call as the units) and the ghost chip of HP it just lost.
func _draw_building_digits(b: Dictionary) -> void:
	var id := int(digit_building())
	if id == 0:
		return
	var s: Dictionary = main.building_hp.state[id]
	var w := maxi(10, int(b.size.x) * TILE - 6)
	var origin: Vector2 = Vector2(b.origin * TILE)
	var at := origin + Vector2(roundi((b.size.x * TILE - w) / 2.0), 2)
	var fill := roundi(float(w) * float(s.hp) / maxf(float(s.max), 1.0))
	if _ghost_age >= 0.0 and Look.motion():
		var f0 := roundi(float(w) * _ghost_frac)
		if f0 > fill:
			var gc: Color = GHOST_BAR_FILL.lightened(GHOST_LIGHT)
			gc.a = clampf(1.0 - _ghost_age / GHOST_SECONDS, 0.0, 1.0)
			draw_rect(Rect2(at + Vector2(fill, 0), Vector2(f0 - fill, 2)), gc)
	var text := "%d/%d" % [int(s.hp), int(s.max)]
	var text_w: int = main.army.text_width(text)
	var top_left := Vector2(origin.x + floori((b.size.x * TILE - text_w) / 2.0), origin.y - 6)
	main.army._draw_text(text, top_left, self)
