extends Node2D
## Neutral camps (village mode): 1-2 small villages per map, placed at
## random but seeded by the map and city, so a map always gets the same
## ones. Each is a 2x2 hall ("camp" terrain) in a ring of camp land (radius
## `ring`) where the player can't build. 3 melee + 3 ranged guards
## (army units with a "camp" field) walk round the ring.
##
## They fight only when one of them is hit by a player unit, or a player
## soldier walks into the ring: then the camp is hostile. It calms down
## after `calm_after` s with no player soldier inside and no guard hit.
## When every guard is dead the camp joins you: the hall becomes your
## Camp Hall building (influence 6, pop 4), its land is yours to build on,
## and it pays a reward. Numbers: data/village.json "camps".
##
## Placement rules: the ring fits on the map, its centre is at least
## `min_from_start` tiles from the map's start tile (so the Keep's ring
## never touches it), it keeps `cave_gap` tiles from every cave's leash
## and `camp_gap` from other camps, the hall tiles are free, and at least
## `open_share` of the ring is open ground. No building may stand on it.

signal camp_won(camp: Dictionary, paid: Dictionary)
signal camp_hostile_changed(camp: Dictionary)

const TILE := 16
const CHECK_EVERY := 0.25
const BUILDING_DIR := "res://assets/sprites/buildings/"
const Tex := preload("res://scripts/tex_cache.gd")
const COL_RING := DuskColours.BROWN4      ## palette brown4: camp land edge
const COL_RING_HOT := DuskColours.RED3  ## palette orange: hostile camp
const COL_SHADE := DuskColours.OUTLINE
const NO_CELL := Vector2i(-9999, -9999)   ## "no cell fits" return of _free_land_cell
const PLAN_PATH := "res://data/settlements_build.json"
const DEFAULT_PLAN := {"walls": 6, "order": ["farm", "woodcutter", "quarry"], "cycle": true}

var town: RefCounted              ## town.gd
var cfg: Dictionary = {}
var camps: Array = []             ## [{id, name, origin, center, hostile, won, calm, paid}]
var _left := 0.0
var _tex: Texture2D


## Builds the camps of city `t` (fresh). `avoid_buildings` also keeps them
## off existing buildings and the player's land (older saves).
## `place` = false: no camps yet (a save is loading; load_state places them).
func setup(t: RefCounted, p_cfg: Dictionary, avoid_buildings := false, place := true) -> void:
	town = t
	cfg = p_cfg
	name = "Camps"
	show_behind_parent = true
	var p := BUILDING_DIR + "camp_hall_camp.png"
	_tex = load(p) if ResourceLoader.exists(p) else null
	for id in cfg.get("units", {}):
		var d: Dictionary = Dictionary(cfg.units[id]).duplicate(true)
		town.army.defs[str(id)] = d
	town.army.camp_hostile = is_hostile
	town.army.camp_owns_cell = wall_at
	if town.economy != null:   # a living camp's piece: Demolish removes it with no refund (economy.try_remove)
		town.economy.camp_wall = wall_at
		town.economy.camp_forget = forget_piece
	town.army.camp_hit.connect(_on_camp_hit)
	town.army.unit_died.connect(_on_unit_died)
	if place:
		place_all(avoid_buildings)


func ring() -> float:
	return float(cfg.get("ring", 5))


# --- Placement -------------------------------------------------------------------

## Seeded picks for this map + city. Returns how many camps were placed.
func place_all(avoid_buildings := false) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:camps:%d" % [town.map_id, town.index])
	var cr: Array = cfg.get("count", [1, 2])
	var want := rng.randi_range(int(cr[0]), int(cr[1]))
	var cands := candidates(avoid_buildings)
	for i in range(cands.size() - 1, 0, -1):   # seeded shuffle
		var j := rng.randi_range(0, i)
		var tmp = cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	var names: Array = cfg.get("names", ["Camp"])
	for o in cands:
		if camps.size() >= want:
			break
		var c := Vector2(o) + Vector2.ONE
		var ok := true
		for other in camps:
			if c.distance_to(other.center) < ring() * 2.0 + float(cfg.get("camp_gap", 4)):
				ok = false
		if not ok:
			continue
		var nm := str(names[(rng.randi() + camps.size()) % names.size()])
		_add_camp({"id": "c%d" % camps.size(), "name": nm, "origin": o, "center": c,
			"hostile": false, "won": false, "calm": 0.0, "paid": {}}, true)
	_sync()
	return camps.size()


## Map growth (village mode): up to `want` camps on the new land of step `k`
## (hall tiles inside `scan` and outside `old_land`: the old land and its clear
## strip), clear of buildings, of the
## player's land, of caves and of other camps; seeded by the map and the step.
## Their guards' HP and damage are x`mult`. Returns the camps added.
func place_land(k: int, scan: Rect2i, old_land: Rect2i, want: int, mult: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:camps:land:%d" % [town.map_id, k])
	var cands := candidates(true, scan, old_land, 2)
	for i in range(cands.size() - 1, 0, -1):   # seeded shuffle
		var j := rng.randi_range(0, i)
		var tmp = cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	var names: Array = cfg.get("names", ["Camp"])
	var added: Array = []
	for o in cands:
		if added.size() >= want:
			break
		var c := Vector2(o) + Vector2.ONE
		var ok := true
		for other in camps:
			if c.distance_to(other.center) < ring() * 2.0 + float(cfg.get("camp_gap", 4)):
				ok = false
		if not ok:
			continue
		var camp := {"id": next_id(), "name": str(names[(rng.randi() + camps.size()) % names.size()]),
			"origin": o, "center": c, "hostile": false, "won": false, "calm": 0.0, "paid": {},
			"built": [], "build_at": Bots.build_every()}
		if mult != 1.0:
			camp["mult"] = mult
		_add_camp(camp, true)
		added.append(camp)
	_sync()
	return added


## A camp id nobody has used ("c0", "c1", ...).
func next_id() -> String:
	var n := 0
	for c in camps:
		var s := str(c.id)
		if s.begins_with("c") and s.substr(1).is_valid_int():
			n = maxi(n, int(s.substr(1)) + 1)
	return "c%d" % n


## Hall origins (2x2) where a camp may go. `scan`: where hall tiles may be
## (empty = the whole land); `outside`: no hall tile in this rectangle (map
## growth: the old land); `stride`: look at every n-th origin only (map growth:
## 2, the band of a big land is wide).
func candidates(avoid_buildings := false, scan := Rect2i(), outside := Rect2i(), stride := 1) -> Array:
	var model: GridModel = town.model
	var r := ring()
	var land := model.bounds
	if scan.size == Vector2i.ZERO:
		scan = land
	scan = scan.intersection(land)
	var st: Array = town.map_data.get("start_camera_tile", [model.width / 2, model.height / 2])
	var start := Vector2(int(st[0]), int(st[1])) + Vector2(0.5, 0.5)
	var out: Array = []
	for y in range(scan.position.y, scan.end.y - 1, stride):
		for x in range(scan.position.x, scan.end.x - 1, stride):
			var o := Vector2i(x, y)
			if outside.size != Vector2i.ZERO and outside.intersects(Rect2i(o, Vector2i(2, 2))):
				continue
			var c := Vector2(o) + Vector2.ONE
			if c.x - r < land.position.x + 1 or c.y - r < land.position.y + 1 \
					or c.x + r > land.end.x - 1 or c.y + r > land.end.y - 1:
				continue
			if c.distance_to(start) < float(cfg.get("min_from_start", 14)):
				continue
			var near_cave := false
			for cave in town.caves.caves:
				if c.distance_to(cave.center) < r + float(cave.leash_radius) + float(cfg.get("cave_gap", 3)):
					near_cave = true
			if near_cave:
				continue
			var hall_ok := true
			for cell in model.footprint(o, Vector2i(2, 2)):
				if model.terrain_at(cell) != "" or model.building_at(cell) != GridModel.NO_BUILDING:
					hall_ok = false
			if not hall_ok:
				continue
			var open := 0
			var total := 0
			var blocked := false
			for cell in land_cells(c):
				total += 1
				if model.terrain_at(cell) == "":
					open += 1
				if avoid_buildings and (model.building_at(cell) != GridModel.NO_BUILDING or town.territory.is_inside(cell)):
					blocked = true
			if blocked or total == 0 or float(open) / total < float(cfg.get("open_share", 0.7)):
				continue
			out.append(o)
	return out


## Tiles of camp land around centre `c` (tiles).
func land_cells(c: Vector2) -> Array:
	var out: Array = []
	var r := ring()
	for y in range(floori(c.y - r) - 1, ceili(c.y + r) + 1):
		for x in range(floori(c.x - r) - 1, ceili(c.x + r) + 1):
			var cell := Vector2i(x, y)
			if town.model.in_bounds(cell) and (Vector2(cell) + Vector2(0.5, 0.5)).distance_to(c) <= r:
				out.append(cell)
	return out


## Stage 2/3 (docs/SETTLEMENTS_PLAN.md): a settlement grows its base one piece
## at a time — walls first, in one connected run, then its supply (data/
## settlements_build.json). Returns true when something was placed (so the
## clock can restart).
func _build_next(c: Dictionary) -> bool:
	if c.get("built", []).size() >= Bots.max_buildings():
		return false
	var type_id := _next_type(c)
	if type_id == "":
		return false
	var t: Dictionary = town.catalog.get_type(type_id)
	if t.is_empty():
		return false
	var cell := _free_land_cell(c, t.size)
	if cell == NO_CELL:
		return false
	if town.model.place(type_id, cell, t.size) == GridModel.NO_BUILDING:
		return false
	c.built.append({"type": type_id, "cell": cell})
	town.army.rebuild_nav()
	return true


## The build order: `walls` of wall, then the `order` list (cycling).
static var _plan: Dictionary = {}


func plan() -> Dictionary:
	if _plan.is_empty():
		_plan = DEFAULT_PLAN.duplicate(true)
		if FileAccess.file_exists(PLAN_PATH):
			var f := FileAccess.open(PLAN_PATH, FileAccess.READ)
			var data = JSON.parse_string(f.get_as_text())
			if data is Dictionary:
				_plan = data
	return _plan


func _next_type(c: Dictionary) -> String:
	var p := plan()
	var walls := 0
	for b in c.get("built", []):
		if str(b.get("type", "")) == "wall":
			walls += 1
	if walls < int(p.get("walls", 6)):
		return "wall"
	var order: Array = p.get("order", [])
	if order.is_empty():
		return "wall"
	var i: int = c.get("built", []).size() - walls
	if bool(p.get("cycle", true)):
		i = i % order.size()
	elif i >= order.size():
		return ""
	return str(order[i])


## A free spot of the camp's own land that touches the piece built last (the
## hall first), nearest the centre first: the walls grow as one connected run
## and the supply sits against the base, not out in the fields.
func _free_land_cell(c: Dictionary, size := Vector2i(1, 1)) -> Vector2i:
	var land := land_cells(c.center)
	var anchors: Array = []
	if not c.get("built", []).is_empty():
		anchors.append(c.built[c.built.size() - 1].cell)
	else:
		anchors = town.model.footprint(c.origin, Vector2i(2, 2))
	var best := NO_CELL
	var best_d := INF
	for a in anchors:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var o: Vector2i = a + d
			if not _fits(o, size, land):
				continue
			var dist := (Vector2(o) + Vector2(size) * 0.5).distance_squared_to(c.center)
			if dist < best_d:
				best_d = dist
				best = o
	if best != NO_CELL:
		return best
	# nothing fits against the base: anywhere free on the camp's own land
	for cell in land:
		if _fits(Vector2i(cell), size, land) and Vector2(cell).distance_squared_to(c.center) < best_d:
			best_d = Vector2(cell).distance_squared_to(c.center)
			best = Vector2i(cell)
	return best


## Room for a `size` footprint at `o`: every tile on the camp's land and free.
func _fits(o: Vector2i, size: Vector2i, land: Array) -> bool:
	for cell in town.model.footprint(o, size):
		if not land.has(cell) or not town.model.is_free(cell):
			return false
	return true


## True while the town's wolf hunts camp `c` (wolf.gd hunts_camp).
func _wolf_hunts(c: Dictionary) -> bool:
	var wolf = town.get("wolf")
	return wolf != null and wolf.hunts_camp(str(c.id))


## The camp whose base holds a piece at `cell` ({} = none: the player's own).
## Only a living camp (neither won nor lost) owns what it built: once the camp
## is won its pieces are the player's, and an overrun camp has lost them
## (settlements stage 5, docs/SETTLEMENTS_PLAN.md).
func camp_of_cell(cell: Vector2i) -> Dictionary:
	for c in camps:
		if c.won or c.get("lost", false):
			continue
		for p in c.get("built", []):
			if Vector2i(p.get("cell", NO_CELL)) == cell:
				return c
	return {}


## The living camp whose hall (its 2 x 2 origin block) covers `cell` ({} = none).
## Read-only lookup for the click inspector (Dusk A-select, scripts/inspect.gd).
func camp_hall_at(cell: Vector2i) -> Dictionary:
	for c in camps:
		if c.won or c.get("lost", false):
			continue
		if Rect2i(Vector2i(c.origin), Vector2i(2, 2)).has_point(cell):
			return c
	return {}


## True when `cell` holds a piece a living camp built (the player's own
## buildings are not in any camp's `built` list). Economy.camp_wall asks this
## before a demolition: a living settlement's piece is not the player's to sell,
## so Demolish removes it with no refund (Jamie, 2026-12-19). A won camp's pieces
## ARE the player's (demolished with the normal refund), and an overrun camp's
## are gone.
func wall_at(cell: Vector2i) -> bool:
	for c in camps:
		if c.won or c.get("lost", false):
			continue
		for p in c.get("built", []):
			if Vector2i(p.get("cell", NO_CELL)) == cell:
				return true
	return false


## A living camp's piece on `cell` was demolished: the camp drops it from its
## `built` list at once (its own tick would too, but a save in between would
## keep the gone piece in the list). The camp builds again on its own clock.
func forget_piece(cell: Vector2i) -> void:
	for c in camps:
		if c.won or c.get("lost", false):
			continue
		var kept: Array = c.get("built", []).filter(func(p): return Vector2i(p.get("cell", NO_CELL)) != cell)
		if kept.size() != c.get("built", []).size():
			c["built"] = kept


## Puts camp `c` on the map (hall terrain, leash, patrol), with fresh guards
## if `spawn`. Growing map chat (step 6): only the hall's 4 tiles are set
## again in the army's grids (the full rebuild it did took ~36 ms per camp at
## 168 x 140; tests/test_big_map.gd checks the grids equal a full rebuild).
## load_state() still ends with one full rebuild (clear_all() leaves old hall
## tiles to it).
func _add_camp(c: Dictionary, spawn: bool) -> void:
	if not c.has("built"):
		c["built"] = []                    # older save / a camp made before stage 1
	if not c.has("build_at"):
		c["build_at"] = Bots.build_every()
	camps.append(c)
	if c.won or c.get("lost", false):
		return
	var hall: Array = town.model.footprint(c.origin, Vector2i(2, 2))
	for cell in hall:
		town.model.set_terrain(cell, "camp")
	town.army.update_cells(hall)
	town.army.register_leash(leash_id(c), c.center, ring() + 1.5)
	if spawn:
		spawn_guards(c)


static func leash_id(c: Dictionary) -> String:
	return "camp:" + str(c.id)


## Patrol waypoints: 8 tiles round the ring (1 tile inside it).
func waypoints(c: Dictionary) -> Array:
	var out: Array = []
	var g: AStarGrid2D = town.army.leash[leash_id(c)].astar
	for k in 8:
		var a := TAU * k / 8.0
		var p: Vector2 = c.center + Vector2(cos(a), sin(a)) * (ring() - 1.0)
		var t := Vector2i(floori(p.x), floori(p.y))
		if town.army.grid_ok(g, t) and not out.has(t):
			out.append(t)
	return out


func spawn_guards(c: Dictionary) -> void:
	var army: Node2D = town.army
	var pts := waypoints(c)
	var kinds: Array = []
	for i in int(cfg.get("melee", 3)):
		kinds.append("camp_melee")
	for i in int(cfg.get("ranged", 3)):
		kinds.append("camp_ranged")
	var start: Vector2i = pts[0] if not pts.is_empty() else Vector2i(c.center)
	var tiles: Array[Vector2i] = army.free_tiles_near(start, kinds.size(), [], army.leash[leash_id(c)].astar, 600, true)
	for i in mini(tiles.size(), kinds.size()):
		var wp: int = (i * pts.size()) / maxi(kinds.size(), 1) if not pts.is_empty() else 0
		var extra := {"camp": str(c.id), "cave": leash_id(c),
			"home": tiles[i], "order": "patrol", "patrol": pts.duplicate(), "wp": wp}
		if c.has("mult"):
			extra["mult"] = float(c.mult)   # a grown map's newer land: stronger guards
		var u: Dictionary = army.spawn(kinds[i], tiles[i], extra)
		u["base_hp"] = u.max_hp
		u.max_hp = army.scaled(u.base_hp, army.enemy_scale * float(u.get("mult", 1.0)))
		u.hp = u.max_hp


# --- Rules -----------------------------------------------------------------------

func get_camp(id: String) -> Dictionary:
	for c in camps:
		if c.id == id:
			return c
	return {}


func is_hostile(id: String) -> bool:
	return bool(get_camp(id).get("hostile", false))


func guards(c: Dictionary) -> Array:
	return town.army.units.filter(func(u): return str(u.get("camp", "")) == str(c.id))


## Wall sections standing on living camps (neither won nor overrun): the same
## rule as `wall_at`. A won camp hands its land — and the walls on it — to the
## player, so they feed no clan; an overrun camp has lost its base.
func wall_count() -> int:
	var n := 0
	for c in camps:
		if bool(c.get("won", false)) or bool(c.get("lost", false)):
			continue
		for b in c.get("built", []):
			var t := str(b.get("type", ""))
			if t == "wall" or t == "stone_wall":
				n += 1
	return n


func won_count() -> int:
	return camps.filter(func(c): return c.won).size()


func has_unwon() -> bool:
	return camps.any(func(c): return not c.won and not c.get("lost", false))


func _on_camp_hit(id: String, _src: Dictionary) -> void:
	var c := get_camp(id)
	if not c.is_empty() and not c.won:
		c.calm = 0.0
		_set_hostile(c, true)


func _set_hostile(c: Dictionary, on: bool) -> void:
	if c.hostile == on:
		return
	c.hostile = on
	camp_hostile_changed.emit(c)
	queue_redraw()


func _on_unit_died(u: Dictionary) -> void:
	if not u.has("camp"):
		return
	var c := get_camp(str(u.camp))
	if c.is_empty() or c.won or c.get("lost", false):
		return
	if guards(c).is_empty():
		if str(u.get("last_hit_side", "")) == "enemy":
			_overrun(c)
		else:
			_win(c)


func _process(delta: float) -> void:
	tick(delta)


## Entry and calm-down checks (tests call this directly).
func tick(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	var step := CHECK_EVERY - _left
	_left = CHECK_EVERY
	_doze()
	for c in camps:
		if c.won or c.get("lost", false):
			continue
		var reach := (ring() + 0.5) * TILE
		# The wolf (wolf.gd) answers to no one: walking through camp land is no
		# intrusion, unless it hunts this camp (its Den's Hunt job).
		var intruders: Array = town.army.units.filter(func(u): return u.side == "player" \
			and (not u.has("wolf") or _wolf_hunts(c)) and u.pos.distance_to(c.center * TILE) <= reach)
		if not intruders.is_empty():
			c.calm = 0.0
			_set_hostile(c, true)
			_defend(c, intruders)
		elif c.hostile:
			var fighting := guards(c).any(func(g): return town.army.time - float(g.last_combat) < 1.0)
			c.calm = 0.0 if fighting else c.calm + step
			if c.calm >= float(cfg.get("calm_after", 10)):
				c.calm = 0.0
				_set_hostile(c, false)
		# Stage 2 (docs/SETTLEMENTS_PLAN.md): the base grows on its own clock,
		# and the difficulty sets how often (Bots.build_every()).
		# A piece whose wall no longer stands (a demolition from before the guard,
		# a raider) is forgotten here, so the camp still reaches its cap.
		var standing: Array = c.get("built", []).filter(func(p): return town.model.building_at(Vector2i(p.get("cell", NO_CELL))) != GridModel.NO_BUILDING)
		if standing.size() != c.get("built", []).size():
			c["built"] = standing
		c["build_at"] = float(c.get("build_at", 0.0)) - step
		if float(c.build_at) <= 0.0:
			c.build_at = Bots.build_every() if _build_next(c) else 0.0


## Camps of a grown map's newer land (those with a "mult") sleep while calm,
## off screen and with no soldier or raider within ring + WAKE_TILES tiles:
## their guards stand still (army.asleep) instead of patrolling unseen. The
## map's own camps never sleep, so nothing changes on a map that never grew.
const WAKE_TILES := 12.0


func _doze() -> void:
	var army: Node2D = town.army
	var cam_rect := Rect2()
	var cam: Camera2D = town.main.get("camera") if town.main else null
	if cam and cam.get("cam") != null:
		var size: Vector2 = cam.visible_world() if cam.has_method("visible_world") else Vector2(cam.view_size)
		cam_rect = Rect2(Vector2(cam.cam), size).grow((ring() + 2.0) * TILE)
	for c in camps:
		if not c.has("mult"):
			continue
		var id := str(c.id)
		var awake: bool = c.won or c.get("lost", false) or c.hostile
		var center: Vector2 = c.center * TILE
		if not awake and cam_rect.has_area() and cam_rect.has_point(center):
			awake = true
		if not awake:
			var reach := (ring() + WAKE_TILES) * TILE
			for u in army.units:
				if (u.side == "player" or u.has("raid")) and u.pos.distance_to(center) <= reach:
					awake = true
					break
		if awake:
			army.asleep.erase(id)
		else:
			army.asleep[id] = true


## Guards that aren't fighting go for the nearest intruder.
func _defend(c: Dictionary, intruders: Array) -> void:
	for g in guards(c):
		if g.order == "attack" and town.army.is_alive(int(g.target)):
			continue
		var best: Dictionary = intruders[0]
		for u in intruders:
			if u.pos.distance_to(g.pos) < best.pos.distance_to(g.pos):
				best = u
		g.order = "attack"
		g.target = best.uid
		g.repath = 0.0


## Every guard is dead: the camp joins the city. What it built stays where it
## stands and is the player's from now on (wall_at / camp_of_cell stop knowing
## it, stage 5), so it can be demolished and a raider's loss reads like any of
## the player's.
func _win(c: Dictionary) -> void:
	c.won = true
	c.hostile = false
	# The wolf that won it hunts no more: a won camp is nobody's quarry, and
	# wolf.gd's _is_hunted_building reads `built`, which stays in the save.
	var wolf = town.get("wolf")
	if wolf != null and str(wolf.hunt_camp) == str(c.id):
		wolf.hunt_camp = ""
	for cell in town.model.footprint(c.origin, Vector2i(2, 2)):
		town.model.set_terrain(cell, "")
	town.army.leash.erase(leash_id(c))
	var hall: Dictionary = town.catalog.get_type(str(cfg.get("hall", "camp_hall")))
	if not hall.is_empty():
		town.model.place(str(hall.id), c.origin, hall.size)
	town.army.update_cells(town.model.footprint(c.origin, Vector2i(2, 2)))   # only the hall's tiles
	var paid := {}
	var rw: Dictionary = cfg.get("reward", {})
	for r in rw:
		paid[str(r)] = floori(town.economy.resources.add(str(r), float(rw[r])))
	c.paid = paid
	_sync()
	camp_won.emit(c, paid)
	queue_redraw()


## A hostile party defeated the neutral garrison: remove the camp without
## granting its player capture reward or placing its hall. Its base goes too —
## every piece still standing comes off the grid and the list is emptied
## (stage 5): an overrun camp leaves nothing for the player to inherit.
func _overrun(c: Dictionary) -> void:
	c.lost = true
	c.hostile = false
	c.calm = 0.0
	for guard in guards(c).duplicate():
		town.army.remove_unit(guard)
	var taken := 0
	for p in c.get("built", []):
		if town.model.remove_at(Vector2i(p.get("cell", NO_CELL))):
			taken += 1
	c["built"] = []
	for cell in town.model.footprint(c.origin, Vector2i(2, 2)):
		town.model.set_terrain(cell, "")
	town.army.leash.erase(leash_id(c))
	town.army.update_cells(town.model.footprint(c.origin, Vector2i(2, 2)))   # only the hall's tiles
	if taken > 0:
		town.army.rebuild_nav_full()   # the freed tiles open up (once per camp: the cheap way is enough)
	_sync()
	town.notify("%s was overrun!" % c.name, 5.0)
	queue_redraw()


## Camp land of unwon camps -> Territory.foreign.
func _sync() -> void:
	var f: Array = []
	for c in camps:
		if not c.won and not c.get("lost", false):
			f.append({"center": c.center, "radius": ring()})
	town.territory.foreign = f
	town.territory._dirty = true
	queue_redraw()


# --- Save games ------------------------------------------------------------------

func save_state() -> Array:
	var out: Array = []
	for c in camps:
		var e := {"id": c.id, "name": c.name, "origin": c.origin, "center": c.center,
			"hostile": c.hostile, "won": c.won, "lost": c.get("lost", false),
			"calm": c.calm, "paid": c.paid.duplicate(),
			"built": c.get("built", []).duplicate(true), "build_at": float(c.get("build_at", 0.0))}
		if c.has("mult"):
			e["mult"] = c.mult   # save version 8: a camp of a grown map's newer land
		out.append(e)
	return out


## Replace the camps with saved ones (their guards come back with the army).
## `list` null = an older save without camps: fresh ones that avoid the
## buildings already there.
func load_state(list) -> void:
	clear_all()
	if list == null:
		for u in town.army.units.filter(func(u): return u.has("camp")):
			town.army.remove_unit(u)
		town.army.rebuild_nav_full()
		place_all(true)
		return
	for s in list:
		var c := {"id": str(s.id), "name": str(s.get("name", "Camp")), "origin": s.origin,
			"center": s.center, "hostile": bool(s.get("hostile", false)), "won": bool(s.get("won", false)),
			"lost": bool(s.get("lost", false)), "calm": float(s.get("calm", 0.0)),
			"paid": Dictionary(s.get("paid", {})),
			"built": Array(s.get("built", [])).duplicate(true),
			"build_at": float(s.get("build_at", Bots.build_every()))}
		if s.has("mult"):
			c["mult"] = float(s.mult)
		_add_camp(c, false)
	town.army.rebuild_nav_full()
	_sync()


## Take every camp off the map (terrain, leash, land); guards stay with the
## army. Before a save's buildings are placed (a won camp's hall stands on
## the same tiles) and in load_state.
func clear_all() -> void:
	for c in camps:
		if not c.won and not c.get("lost", false):
			for cell in town.model.footprint(c.origin, Vector2i(2, 2)):
				town.model.set_terrain(cell, "")
		town.army.leash.erase(leash_id(c))
	camps.clear()
	town.army.asleep.clear()
	_sync()


# --- Drawing ---------------------------------------------------------------------

func _draw() -> void:
	for c in camps:
		if c.won or c.get("lost", false):
			continue
		var at := Vector2(c.origin * TILE)
		if _tex:
			var hall := Rect2(at + Vector2(0, 32 - _tex.get_height()), _tex.get_size())
			Tex.draw_shadow(self, _tex, hall)
			draw_texture(_tex, hall.position)
		else:
			draw_rect(Rect2(at, Vector2(32, 32)), DuskColours.BROWN2)
		_draw_ring(c)


## 1 px edge round the camp land (tan; orange while hostile), dark outside.
func _draw_ring(c: Dictionary) -> void:
	var land := {}
	for cell in land_cells(c.center):
		land[cell] = true
	var col := COL_RING_HOT if c.hostile else COL_RING
	for cell in land:
		var p := Vector2(cell * TILE)
		if not land.has(cell + Vector2i.UP):
			draw_rect(Rect2(p, Vector2(TILE, 1)), col)
			draw_rect(Rect2(p - Vector2(0, 1), Vector2(TILE, 1)), COL_SHADE)
		if not land.has(cell + Vector2i.DOWN):
			draw_rect(Rect2(p + Vector2(0, TILE - 1), Vector2(TILE, 1)), col)
			draw_rect(Rect2(p + Vector2(0, TILE), Vector2(TILE, 1)), COL_SHADE)
		if not land.has(cell + Vector2i.LEFT):
			draw_rect(Rect2(p, Vector2(1, TILE)), col)
			draw_rect(Rect2(p - Vector2(1, 0), Vector2(1, TILE)), COL_SHADE)
		if not land.has(cell + Vector2i.RIGHT):
			draw_rect(Rect2(p + Vector2(TILE - 1, 0), Vector2(1, TILE)), col)
			draw_rect(Rect2(p + Vector2(TILE, 0), Vector2(1, TILE)), COL_SHADE)
