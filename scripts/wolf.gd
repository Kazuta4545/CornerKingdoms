extends RefCounted
## The wolf (ALIVE stage 7; WOLF_CREATURE_PLAN.md). Every number is in
## data/wolf.json; its body (HP, bite, speed, sprite) is the `wolf` unit of
## data/units.json.
##
## The Wolf Den has no build button (the phone build bar is full): the wolf
## digs it. `dig_after_seconds` after the Keep stands (and again that long after
## a Den is lost) it digs one on the free spot nearest `dig_near` tiles from the
## Keep's top-left, on the town's side away from the caves, within `dig_radius`,
## inside the town's land. A Den calls ONE wolf: it runs in from the nearest map
## edge to the Den and howls. The wolf is a unit of the town army (army.gd: "wolf": true), so
## it walks, paths, fights, has its HP bar, is hit by raiders and is saved with
## the army; army.step calls think() below instead of the soldier logic. It is
## never a soldier (army.soldiers(), clicks, boxes, flags and XP leave it out).
##
## Its own will, every step, in this order:
##   FIGHT  a raider (or any enemy outside a cave) within `aggro` tiles of it or
##          `guard_radius` tiles of the Den, or whoever just hit it; never past
##          `leash` tiles from the Den. The bite is the unit's normal hit. The
##          SWEEP (the Grave Warden's cleave: windup_started, then cleaved) and
##          the STOMP (all round, stuns, howls) are wind-ups with their own
##          cooldowns that need `min_foes` foes in reach. Hauling waits: a load
##          in its jaws is delivered after the fight.
##   HAUL   `haul.load` of the scarcer of `haul.resources` that has room in the
##          stock: wood from a grown tree, stone from a rock tile, the nearest one
##          within `haul.radius` tiles of the Den. It works `work_seconds` at the
##          source, carries the load to the nearest Storehouse (or the Keep) and
##          the stock gains it there. It never fells a tree or breaks a rock.
##   ROAM   to a free tile within `home_radius` tiles of the Den, then sits.
## Killed, it comes back after `respawn_seconds` (counting only while a Den
## stands). With no Den it walks off the nearest map edge and is gone (no death);
## a new Den calls it back at once.
##
## Saved: the wolf itself rides in army.save_state (its task, timers and load
## are plain fields on the unit); save_state() here holds the wait for its return,
## the time to the next dig and its tallies (save version 18, the optional "wolf"
## key; without it the dig waits its full time).

signal arrived

const DEFAULT_PATH := "res://data/wolf.json"

## The dig (the Den appearing by itself): -1 = automatic (the real game: the main
## loop has no script), 0 = off, 1 = on. Like trees.gd: suites and sims that set
## nothing run without it, so their towns and numbers stay as they were; the wolf's
## own suite and wolf_sim set forced = 1. dig_den() works either way.
static var forced := -1


static func digs() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null
const KIND := "wolf"
const TILE := 16
const NONE := Vector2i(-99999, -99999)
const TRAVEL_LIMIT := 40.0     ## seconds a walk may take before the wolf picks again

var town                       ## town.gd
var army                       ## army.gd
var model: GridModel
var catalog: BuildingCatalog
var economy: Economy
var cfg: Dictionary = {}
var respawn_left := 0.0        ## seconds until a killed wolf comes back
var dig_left := 0.0            ## seconds until it digs a Den (counts while a Keep stands and no Den does)
var kills := 0                 ## foes it finished (wolf_sim)
var deaths := 0
var delivered := {}            ## resource -> amount it brought in (wolf_sim)
## Jobs and forms (WOLF_CREATURE_PLAN.md section 10): the job the Den's panel set
## ("free", "gather", "build", "hunt"; it outlives a death), the spirit (-max dark
## .. +max light) and the form it has grown into ("grey", "frost", "night").
var job := "free"
var spirit := 0.0
var form := "grey"
var _rng := RandomNumberGenerator.new()
var _den := 0
var _den_dirty := true


func setup(p_town, path := DEFAULT_PATH) -> void:
	town = p_town
	army = town.army
	model = town.model
	catalog = town.catalog
	economy = town.economy
	cfg = _load(path)
	dig_left = _dig_after()
	job = str(cfg.get("jobs", {}).get("default", "free"))
	spirit = float(cfg.get("spirit", {}).get("start", 0.0))
	_rng.seed = hash("%s:wolf" % str(town.map_id))
	army.wolf_brain = self
	army.unit_died.connect(_on_unit_died)
	army.cleaved.connect(_on_cleaved)
	model.building_placed.connect(func(_id): _den_dirty = true)
	model.building_removed.connect(func(_id, _info): _den_dirty = true)


static func _load(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("wolf: cannot read %s" % path)
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


## The wolf unit, or {} when there is none.
func unit() -> Dictionary:
	for u in army.units:
		if u.has("wolf"):
			return u
	return {}


## The Wolf Den's building id (0 = none standing).
func den_id() -> int:
	if _den_dirty:
		_den_dirty = false
		_den = 0
		var want := str(cfg.get("den", "wolf_den"))
		var all: Dictionary = model.buildings_view()
		for id in all:
			if str(all[id].type) == want:
				_den = int(id)
				break
	return _den


func _den_center(den: int) -> Vector2:
	var info := model.get_building(den)
	return (Vector2(info.origin) + Vector2(info.size) / 2.0) * TILE


# --- Jobs and forms: what the Den's panel shows and sets ---------------------------

## The jobs the Den offers, in the panel's order.
func jobs() -> Array:
	return cfg.get("jobs", {}).get("list", ["free", "gather", "build", "hunt"])


## Pick a job (the Den's panel). False for a job that does not exist. A wolf busy
## with another job's errand drops it and picks again (a fight, the arrival, the
## leaving and a load already in its jaws go on).
func set_job(j: String) -> bool:
	if not jobs().has(j):
		return false
	if j == job:
		return true
	job = j
	var u := unit()
	if not u.is_empty() and not ["arrive", "leave", "fight", "carry", "drop"].has(str(u.get("wtask", ""))):
		_drop_fight(u)
		_set_task(u, "idle")
	return true


func form_cfg(f := "") -> Dictionary:
	return cfg.get("forms", {}).get(form if f == "" else f, {})


## "Grey Elder", "Frost Warden", "Night Pelt".
func form_name(f := "") -> String:
	var names := {"grey": "Grey Elder", "frost": "Frost Warden", "night": "Night Pelt"}
	var id := form if f == "" else f
	return str(form_cfg(id).get("name", names.get(id, id)))


## Which way it leans, in the panel's words: a Grey Elder "leans light" / "leans
## dark" past `spirit.lean`, else "balanced"; a form is "light" / "dark", or
## "fading to grey" within `spirit.lean` of the line where it leaves its form.
func lean_text() -> String:
	var sp: Dictionary = cfg.get("spirit", {})
	var band := float(sp.get("lean", 10.0))
	match form:
		"frost":
			return "fading to grey" if spirit <= float(sp.get("frost_leave", 35.0)) + band else "light"
		"night":
			return "fading to grey" if spirit >= float(sp.get("night_leave", -35.0)) - band else "dark"
	if spirit >= band:
		return "leans light"
	if spirit <= -band:
		return "leans dark"
	return "balanced"


## What the wolf is doing, in a few words (the panel's last line).
func status_text() -> String:
	if den_id() == 0:
		return "No den: the wolf is away"
	var u := unit()
	if u.is_empty():
		return "The wolf has fallen: back in %d s" % ceili(respawn_left) if respawn_left > 0.0 else "The wolf is coming"
	var task := str(u.get("wtask", "idle"))
	var res := str(u.get("carry", ""))
	match task:
		"arrive":
			return "The wolf is coming"
		"leave":
			return "The wolf is leaving"
		"fight":
			return "Fighting"
		"fetch", "gather":
			return "Fetching %s" % res.capitalize()
		"carry", "drop":
			return "Carrying %s to the store" % res.capitalize()
	return "Roaming by the den"


# --- Town tick: the Den, the arrival, the return and the leaving ------------------

func tick(delta: float) -> void:
	var den := den_id()
	if den == 0:
		_tick_dig(delta)
		den = den_id()
	else:
		dig_left = _dig_after()
	var u := unit()
	if u.is_empty():
		if den == 0:
			return
		if respawn_left > 0.0:
			respawn_left = maxf(0.0, respawn_left - delta)
			if respawn_left > 0.0:
				return
		_spawn(den)
		return
	var task := str(u.get("wtask", "idle"))
	if den == 0 and task != "leave":
		_drop_fight(u)
		_set_task(u, "leave")
		_go(u, _edge_tile(army.tile_of(u)))
	elif den != 0 and task == "leave":
		_set_task(u, "idle")


func _dig_after() -> float:
	return float(cfg.get("dig_after_seconds", 600.0))


func _tick_dig(delta: float) -> void:
	if not digs() or town.territory == null or not town.territory.has_keep():
		return
	dig_left -= delta
	if dig_left > 0.0:
		return
	var at := dig_spot()
	if at == NONE or not dig_den(at):
		dig_left = 15.0   # no room just now: it looks again a little later
		return
	town.notify("A great wolf has dug a den by the town.", 4.0)


## Dig the Den with its top-left at `at`. False where it may not stand: one per
## town, free tiles, inside the town's land (Economy.check_place; it costs nothing).
func dig_den(at: Vector2i) -> bool:
	var t := catalog.get_type(str(cfg.get("den", "wolf_den")))
	if t.is_empty() or economy.check_place(t, at) != "":
		return false
	if model.place(str(t.id), at, t.size) == GridModel.NO_BUILDING:
		return false
	army.update_cells(model.footprint(at, t.size))
	dig_left = _dig_after()
	return true


## Where the Den goes: the free spot nearest `dig_near` tiles from the Keep's
## top-left (ring by ring out to `dig_radius`), never above the Keep's top row
## (the caves are at the top of every map). NONE when there is none.
func dig_spot() -> Vector2i:
	var keep: int = town.territory.keep_id() if town.territory != null else GridModel.NO_BUILDING
	if keep == GridModel.NO_BUILDING:
		return NONE
	var top: Vector2i = model.get_building(keep).origin
	var near: Array = cfg.get("dig_near", [1, 7])
	var want := top + Vector2i(int(near[0]), int(near[1]))
	var t := catalog.get_type(str(cfg.get("den", "wolf_den")))
	for r in int(cfg.get("dig_radius", 10)) + 1:
		var best := NONE
		var best_d := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var at := want + Vector2i(dx, dy)
				if at.y < top.y or economy.check_place(t, at) != "":
					continue
				var d := Vector2(dx, dy).length_squared()
				if d < best_d:
					best_d = d
					best = at
		if best != NONE:
			return best
	return NONE


func _spawn(den: int) -> void:
	var home := _home_tile(den, 0)
	var start := _edge_tile(home)
	var u: Dictionary = army.spawn(KIND, start, {"wolf": true, "wtask": "arrive", "wt": TRAVEL_LIMIT * 2.0,
		"carry": "", "carry_n": 0, "src": NONE, "sweep_cd": 0.0, "stomp_cd": 0.0})
	u.face = 1 if home.x >= start.x else -1
	_go(u, home)


## A free tile beside the Den (where the wolf comes home to).
func _home_tile(den: int, uid: int) -> Vector2i:
	var info := model.get_building(den)
	var c: Vector2i = info.origin + info.size / 2
	var tiles: Array[Vector2i] = army.free_tiles_near(c, 1, [uid] if uid != 0 else [])
	return tiles[0] if not tiles.is_empty() else c


## The walkable map-edge tile nearest to `from` (the way in and out).
func _edge_tile(from: Vector2i) -> Vector2i:
	var b: Rect2i = model.bounds
	var best := from
	var best_d := INF
	for x in range(b.position.x, b.end.x):
		for y in [b.position.y, b.end.y - 1]:
			var c := Vector2i(x, y)
			var d := Vector2(c).distance_squared_to(Vector2(from))
			if d < best_d and army.grid_ok(army.astar, c):
				best_d = d
				best = c
	for y in range(b.position.y, b.end.y):
		for x in [b.position.x, b.end.x - 1]:
			var c := Vector2i(x, y)
			var d := Vector2(c).distance_squared_to(Vector2(from))
			if d < best_d and army.grid_ok(army.astar, c):
				best_d = d
				best = c
	return best


func _on_edge(t: Vector2i) -> bool:
	var b: Rect2i = model.bounds
	return t.x == b.position.x or t.y == b.position.y or t.x == b.end.x - 1 or t.y == b.end.y - 1


# --- The will (army.step calls this for the wolf) ----------------------------------

func think(u: Dictionary, delta: float) -> void:
	u.sweep_cd = maxf(0.0, float(u.get("sweep_cd", 0.0)) - delta)
	u.stomp_cd = maxf(0.0, float(u.get("stomp_cd", 0.0)) - delta)
	u.wt = float(u.get("wt", 0.0)) - delta
	var task := str(u.get("wtask", "idle"))
	var den := den_id()
	if task == "arrive":
		if _arrived(u):
			_set_task(u, "sit", 2.0)
			_howl(u)
			town.notify("A great wolf has come to the den.", 4.0)
			arrived.emit()
		elif u.path.is_empty() or u.wt <= 0.0:
			u.wt = TRAVEL_LIMIT
			if den != 0:
				_go(u, _home_tile(den, int(u.uid)))
		return
	if task == "leave":
		if _on_edge(army.tile_of(u)) and _arrived(u):
			army.remove_unit(u)
		elif u.path.is_empty():
			_go(u, _edge_tile(army.tile_of(u)))
		return
	var foe := _foe(u, den)
	if not foe.is_empty():
		if task != "fight":
			_set_task(u, "fight")
		u.order = "attack"
		u.target = foe.uid
		u.auto = true
		if not _special(u, foe):
			army._engage(u, foe, delta)
		return
	if task == "fight":
		_drop_fight(u)
		_set_task(u, "idle")
		task = "idle"
	match task:
		"fetch":
			if _arrived(u):
				_set_task(u, "gather", float(cfg.haul.get("work_seconds", 4.0)))
				_face(u, Vector2(u.src))
			elif u.wt <= 0.0 or (u.path.is_empty() and not _arrived(u)):
				_set_task(u, "idle")
		"gather":
			if u.wt <= 0.0:
				u.carry_n = int(cfg.haul.get("load", 12))
				_to_store(u)
		"carry":
			if _arrived(u):
				_set_task(u, "drop", float(cfg.haul.get("drop_seconds", 1.0)))
			elif u.wt <= 0.0 or u.path.is_empty():
				_to_store(u)
		"drop":
			if u.wt <= 0.0:
				_deliver(u)
		"roam":
			if _arrived(u) or u.wt <= 0.0 or u.path.is_empty():
				var s: Array = cfg.get("sit_seconds", [3.0, 6.0])
				_set_task(u, "sit", _rng.randf_range(float(s[0]), float(s[1])))
		"sit", "rest":
			if u.wt <= 0.0:
				_set_task(u, "idle")
		_:
			_decide(u, den)


func _set_task(u: Dictionary, task: String, secs := TRAVEL_LIMIT) -> void:
	u.wtask = task
	u.wt = secs


func _drop_fight(u: Dictionary) -> void:
	u.order = "idle"
	u.target = 0
	u.auto = false
	u.path.clear()
	u.path_modes.clear()
	u.goal = army.tile_of(u)


func _arrived(u: Dictionary) -> bool:
	return u.path.is_empty() and u.pos.distance_to(army.center_of(u.goal)) < 0.5


## Walk to `tile`. False when no complete path gets there.
func _go(u: Dictionary, tile: Vector2i) -> bool:
	if tile == NONE:
		return false
	return army._set_goal(u, tile)


func _face(u: Dictionary, tile: Vector2) -> void:
	var to: float = army.center_of(Vector2i(tile)).x - float(u.pos.x)
	if absf(to) > 0.5:
		u.face = 1 if to > 0.0 else -1


# --- Fighting ----------------------------------------------------------------------

## The foe to fight now, or {}: its current target while still fair game, else
## the nearest in reach.
func _foe(u: Dictionary, den: int) -> Dictionary:
	var home: Vector2 = _den_center(den) if den != 0 else u.pos
	var aggro := float(cfg.get("aggro", 7.0)) * TILE
	var guard := float(cfg.get("guard_radius", 12.0)) * TILE
	var leash := float(cfg.get("leash", 18.0)) * TILE
	var hitter := int(u.get("last_hit_uid", 0))
	var hit_lately: bool = army.time - float(u.get("last_combat", -999.0)) < 5.0
	var cur: Dictionary = army.get_unit(int(u.get("target", 0)))
	var best := {}
	var best_d := INF
	for o in army.units:
		if o.get("static", false) or o.side == "player":
			continue
		var fair: bool = o.side == "enemy" and (o.has("raid") or str(o.get("cave", "")) == "")
		if not fair and not (int(o.uid) == hitter and hit_lately):
			continue
		if o.pos.distance_to(home) > leash:
			continue
		var d: float = u.pos.distance_to(o.pos)
		if d > aggro and o.pos.distance_to(home) > guard and int(o.uid) != hitter:
			continue
		if not cur.is_empty() and int(o.uid) == int(cur.uid):
			return o   # stay on the one it is fighting
		if d < best_d:
			best_d = d
			best = o
	return best


## Start a stomp or a sweep when one is ready and enough foes stand in reach.
func _special(u: Dictionary, foe: Dictionary) -> bool:
	if float(u.get("windup", 0.0)) > 0.0:
		return true
	var dir: Vector2 = (foe.pos - u.pos).normalized() if foe.pos != u.pos else Vector2(u.face, 0)
	var st: Dictionary = cfg.get("stomp", {})
	if not st.is_empty() and float(u.stomp_cd) <= 0.0 and _count_in(u, st, 360.0, dir) >= int(st.get("min_foes", 2)):
		_wind(u, "stomp", st, 360.0, dir)
		u.stomp_cd = float(st.get("cooldown", 11.0))
		_howl(u)
		return true
	var sw: Dictionary = cfg.get("sweep", {})
	if not sw.is_empty() and float(u.sweep_cd) <= 0.0 \
			and _count_in(u, sw, float(sw.get("arc", 160.0)), dir) >= int(sw.get("min_foes", 2)):
		_wind(u, "sweep", sw, float(sw.get("arc", 160.0)), dir)
		u.sweep_cd = float(sw.get("cooldown", 7.0))
		_play("cleave_windup", u.pos)
		return true
	return false


## Enemies a swing of `spec` (arc degrees, facing `dir`) would hit now.
func _count_in(u: Dictionary, spec: Dictionary, arc: float, dir: Vector2) -> int:
	u.swing = {"reach": float(spec.get("reach", 2.0)), "arc": arc}
	var keep_dir = u.get("wind_dir", null)
	u.wind_dir = dir
	var n := 0
	for o in army.units:
		if o.side == "enemy" and not o.get("static", false) and army.in_swing(u, o.pos):
			n += 1
	u.erase("swing")
	if keep_dir == null:
		u.erase("wind_dir")
	else:
		u.wind_dir = keep_dir
	return n


func _wind(u: Dictionary, kind: String, spec: Dictionary, arc: float, dir: Vector2) -> void:
	u.swing = {"kind": kind, "reach": float(spec.get("reach", 2.0)), "arc": arc,
		"damage": int(spec.get("damage", 4)), "stun": float(spec.get("stun", 0.0))}
	u.windup = float(spec.get("windup", 0.5))
	u.wind_dir = dir
	if absf(dir.x) > 0.01:
		u.face = 1 if dir.x > 0.0 else -1
	u.path.clear()
	u.path_modes.clear()
	u.goal = army.tile_of(u)
	u.last_combat = army.time
	army.windup_started.emit(u)


func _on_cleaved(u: Dictionary, _hits: Array) -> void:
	if not u.has("wolf"):
		return
	_play("cleave" if str(u.get("last_swing", "")) == "sweep" else "melee_hit", u.pos)


func _on_unit_died(u: Dictionary) -> void:
	if u.has("wolf"):
		respawn_left = float(cfg.get("respawn_seconds", 90.0))
		deaths += 1
		town.notify("The wolf has fallen. It will return.", 4.0)
		return
	var w := unit()
	if w.is_empty():
		return
	if int(u.get("last_hit_uid", 0)) == int(w.uid):
		kills += 1
	if str(w.get("wtask", "")) == "fight" and int(w.get("target", 0)) == int(u.uid):
		_drop_fight(w)   # its foe is down: it looks for the next one or goes back to work
		_set_task(w, "idle")


# --- Hauling -----------------------------------------------------------------------

func _decide(u: Dictionary, den: int) -> void:
	if den == 0:
		_set_task(u, "sit", 2.0)
		return
	if int(u.get("carry_n", 0)) > 0:
		_to_store(u)
		return
	var haul: Dictionary = cfg.get("haul", {})
	var wants: Array = []
	for r in haul.get("resources", []):
		if economy.resources.stock.has(r) and not economy.resources.is_full(r):
			wants.append(str(r))
	wants.sort_custom(func(a, b): return economy.resources.get_amount(a) < economy.resources.get_amount(b))
	for r in wants:
		var src := _source(u, den, r)
		if src == NONE:
			continue
		var stand := _stand_by(u, src)
		if stand != NONE and _go(u, stand):
			u.src = src
			u.carry = r
			_set_task(u, "fetch")
			return
	_roam(u, den)


## The nearest wood or stone source within haul.radius of the Den.
func _source(u: Dictionary, den: int, res: String) -> Vector2i:
	var c := _den_center(den) / TILE
	var r := float(cfg.haul.get("radius", 14))
	var me: Vector2 = u.pos / TILE
	var best := NONE
	var best_d := INF
	if res == "wood":
		if town.trees == null:
			return NONE
		for t in town.trees.grown():
			var tile: Vector2i = t.tile
			var at := Vector2(tile) + Vector2(0.5, 0.5)
			if at.distance_to(c) <= r and at.distance_to(me) < best_d and _stand_by(u, tile) != NONE:
				best_d = at.distance_to(me)
				best = tile
		return best
	var ri := ceili(r)
	for dy in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			var tile := Vector2i(floori(c.x) + dx, floori(c.y) + dy)
			if model.terrain_at(tile) != "rock":
				continue
			var at := Vector2(tile) + Vector2(0.5, 0.5)
			if at.distance_to(c) <= r and at.distance_to(me) < best_d and _stand_by(u, tile) != NONE:
				best_d = at.distance_to(me)
				best = tile
	return best


## A free walkable tile touching `src` (where the wolf stands to work), nearest to it.
func _stand_by(u: Dictionary, src: Vector2i) -> Vector2i:
	var best := NONE
	var best_d := INF
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
			Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var c: Vector2i = src + d
		if not army.grid_ok(army.astar, c) or army.claimed_by(c, int(u.uid)) != 0:
			continue
		var dist: float = army.center_of(c).distance_to(u.pos)
		if dist < best_d:
			best_d = dist
			best = c
	return best


## Head for the nearest Storehouse (or the Keep) with the load.
func _to_store(u: Dictionary) -> void:
	var all: Dictionary = model.buildings_view()
	var best := NONE
	var best_d := INF
	for id in all:
		var t := catalog.get_type(str(all[id].type))
		if not (t.has("storage") or t.get("keep", false) or t.get("depot", false)):
			continue
		var info: Dictionary = all[id]
		var c: Vector2i = info.origin + info.size / 2
		var tiles: Array[Vector2i] = army.free_tiles_near(c, 1, [u.uid])
		if tiles.is_empty():
			continue
		var d: float = army.center_of(tiles[0]).distance_to(u.pos)
		if d < best_d:
			best_d = d
			best = tiles[0]
	if best == NONE or not _go(u, best):
		u.carry_n = 0     # nowhere to bring it: it drops the load
		u.carry = ""
		_set_task(u, "rest", float(cfg.haul.get("rest_seconds", 6.0)))
		return
	_set_task(u, "carry")


func _deliver(u: Dictionary) -> void:
	var res := str(u.get("carry", ""))
	var n := float(u.get("carry_n", 0))
	var added := 0.0
	if res != "" and n > 0.0:
		added = economy.resources.add(res, n)
		delivered[res] = int(delivered.get(res, 0)) + int(roundf(added))
	u.carry_n = 0
	u.carry = ""
	if added <= 0.0:
		_set_task(u, "rest", float(cfg.haul.get("rest_seconds", 6.0)))   # a full store: it rests
	else:
		var p: Array = cfg.haul.get("pause_seconds", [0.0, 0.0])
		_set_task(u, "sit", _rng.randf_range(float(p[0]), float(p[1])))   # a breather by the store after each trip


func _roam(u: Dictionary, den: int) -> void:
	var info := model.get_building(den)
	var r := int(cfg.get("home_radius", 5))
	var area := Rect2i(info.origin - Vector2i(r, r), info.size + Vector2i(2 * r, 2 * r))
	var home := area.has_point(army.tile_of(u))   # away (after a far delivery): any path back will do
	for _i in 12:
		var c := Vector2i(_rng.randi_range(area.position.x, area.end.x - 1), _rng.randi_range(area.position.y, area.end.y - 1))
		if c == army.tile_of(u) or not army.grid_ok(army.astar, c) or army.claimed_by(c, int(u.uid)) != 0:
			continue
		var path: Array[Vector2i] = army.path_for(u, c)
		if path.is_empty() or path[-1] != c or (home and path.any(func(p): return not area.has_point(p))):
			continue
		if _go(u, c):
			_set_task(u, "roam")
			return
	_set_task(u, "sit", 2.0)


# --- Sounds --------------------------------------------------------------------------

func _howl(u: Dictionary) -> void:
	_play("howl", u.pos)


func _play(key: String, at: Vector2) -> void:
	var sfx = town.main.get("sfx") if town.main != null else null
	if sfx == null or (town.impacts != null and town.impacts.get("muted") == true):
		return
	sfx.play(key, at)


# --- Saving --------------------------------------------------------------------------

func save_state() -> Dictionary:
	return {"respawn": respawn_left, "dig": dig_left, "kills": kills, "deaths": deaths, "delivered": delivered.duplicate(),
		"job": job}


func load_state(s) -> void:
	var d: Dictionary = s if s is Dictionary else {}
	respawn_left = maxf(0.0, float(d.get("respawn", 0.0)))
	dig_left = float(d.get("dig", _dig_after()))
	kills = int(d.get("kills", 0))
	deaths = int(d.get("deaths", 0))
	job = str(d.get("job", cfg.get("jobs", {}).get("default", "free")))
	if not jobs().has(job):
		job = "free"
	delivered = {}
	var got = d.get("delivered", {})
	if got is Dictionary:
		for k in got:
			delivered[str(k)] = int(got[k])
	_den_dirty = true
