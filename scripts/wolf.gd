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
##   ROAM   to a free tile within `roam_step` tiles of it, on the town's land or up
##          to `roam_beyond_land` tiles past its influence ring (never a cave's or a
##          camp's land: in_roam_area), then sits. Free will fights only there too.
##          Without a ring (no Keep): within `home_radius` tiles of the Den.
## ORDERS  (Jamie, 2026-12-14) come before all of it but the arrival and the leaving:
##          a click / tap on the wolf selects it (or the Den panel's Command), and a
##          right click / long press then gives it one (order_at): gather a tree or a
##          rock until it is gone or the stock is full, attack a foe anywhere (a camp's
##          guard or building: it hunts that camp while the order runs), help build a
##          site until it stands, or walk to a spot and guard it `orders.guard_seconds`.
##          Done, it goes back to its Den job; a job picked in the panel, Back to job,
##          its death or the Den's loss end it at once.
## Killed, it comes back after `respawn_seconds` (counting only while a Den
## stands). With no Den it walks off the nearest map edge and is gone (no death);
## a new Den calls it back at once.
##
## Saved: the wolf itself rides in army.save_state (its task, timers and load
## are plain fields on the unit); save_state() here holds the wait for its return,
## the time to the next dig, its tallies and its XP / level (save version 21;
## the optional "wolf" key; without it the dig waits its full time).

signal arrived
signal form_changed(old: String, new: String)
signal level_changed(old: int, new: int)
signal selection_changed       ## the wolf was selected or let go (main: the status line)

const DEFAULT_PATH := "res://data/wolf.json"
const WolfFxScript := preload("res://scripts/wolf_fx.gd")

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
## Its own levels (data/wolf.json "levels"; Jamie, 2026-12-14): every kill feeds
## XP (army.xp_value), each level raises its HP, bite and life steal.
var xp := 0.0
var level := 1
## Jobs and forms (WOLF_CREATURE_PLAN.md section 10): the job the Den's panel set
## ("free", "gather", "build", "hunt"; it outlives a death), the spirit (-max dark
## .. +max light) and the form it has grown into ("grey", "frost", "night").
var job := "free"
var spirit := 0.0
var form := "grey"
var falling_back := false      ## its job had nothing to do at the last pick: free will meanwhile
var hunt_camp := ""            ## the camp it hunts (camps.gd id; "" = none)
var wrecked := 0               ## camp buildings it brought down (wolf_sim)
var _recheck := 0.0            ## while falling back: seconds to the next look for its job's work
var pushed := {}               ## push kind -> spirit it moved in all (wolf_sim; + light, - dark)
## The forms' powers and perks (WOLF_CREATURE_PLAN.md 10.4-10.5):
var raise_cd := 0.0            ## seconds until the Frost Warden's Raise is ready
var dread_cd := 0.0            ## seconds until the Night Pelt's Dread is ready
var dread_left := 0.0          ## seconds of Dread still to go (0 = none)
var dread_tick := 0.0          ## seconds to its next pulse
var dread_n := 0               ## pulses still to come
var steal := 0.0               ## life steal's part of an HP, kept for the next bite
var watered := {}              ## Farm id -> seconds its watering lasts (economy.boost)
var raises := 0                ## sites raised in one go (wolf_sim)
var dreads := 0                ## times it bristled (wolf_sim)
var form_at := 0.0             ## army.time when it took its form
var _self_ask := false         ## on_the_way() leaves its own load out (while it weighs a load)
var fx: Node2D                 ## wolf_fx.gd: Dread's motes, the watered Farms' drops
## Direct orders (Jamie, 2026-12-14; see the top). `order` is {} or one of
##   {"kind": "gather", "tile": Vector2i, "res": "wood" | "stone"}
##   {"kind": "attack", "uid": int, "camp": String (only for a camp's guard)}
##   {"kind": "wreck", "id": building id, "camp": String}
##   {"kind": "build", "tile": Vector2i (the site's top-left: site ids do not survive a load)}
##   {"kind": "move", "tile": Vector2i, "guard": seconds of guard left (-1 = still walking)}
var selected := false          ## picked by a click / tap (never saved)
var order: Dictionary = {}
var orders_given := 0          ## (tests)
var _rng := RandomNumberGenerator.new()
var _den := 0
var _den_dirty := true
var _land: Array = []          ## territory.sources(), cached for in_roam_area
var _land_at := -999.0         ## army.time it was read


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
	fx = WolfFxScript.new()
	fx.setup(self)
	army.add_child(fx)
	if town.get("construction") != null:   # Help build: the wolf counts as a builder at its site
		town.construction.helper_rate = build_rate_at
	var crew = _crew()
	if crew != null:   # ...and the crew counts its loads
		crew.extra_on_the_way = on_the_way
	army.unit_died.connect(_on_unit_died)
	army.cleaved.connect(_on_cleaved)
	model.building_placed.connect(func(_id):
		_den_dirty = true
		_land_at = -999.0)
	model.building_removed.connect(func(_id, _info):
		_den_dirty = true
		_land_at = -999.0)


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
	var u := unit()
	if not order.is_empty():
		_end_order(u)   # the newest command wins: a job picked ends a direct order
	if j == job:
		return true
	job = j
	falling_back = false
	if j != "hunt":
		hunt_camp = ""
	if not u.is_empty() and not ["arrive", "leave", "carry", "drop"].has(str(u.get("wtask", ""))):
		_drop_fight(u)
		_set_task(u, "idle")   # a load for a site stays in its jaws: _decide takes it there first
	return true


## The job it is doing now: its own, or "free" while that has nothing to do.
func active_job() -> String:
	return "free" if job == "free" or falling_back else job


## True while it hunts (Hunt, with a camp picked).
func hunting() -> bool:
	return active_job() == "hunt" and hunt_camp != ""


## The camp it hunts now ("" = none): the one a direct order sends it against
## (a guard or a building of it), else Hunt's.
func quarry() -> String:
	var c := str(order.get("camp", ""))
	if c != "":
		return c
	return hunt_camp if hunting() else ""


## True when the wolf counts as an intruder of camp `id` (camps.gd): only the camp it
## hunts, and not while it walks home to heal.
func hunts_camp(id: String) -> bool:
	var q := quarry()
	if q == "" or id != q:
		return false
	var u := unit()
	return not u.is_empty() and not ["retreat", "heal", "arrive", "leave"].has(str(u.get("wtask", "")))


## Who the wolf may hit (WOLF_CREATURE_PLAN.md 10.1): an enemy unit always; a camp
## guard only while it hunts that camp; never a player unit or a map object.
func may_hit(o: Dictionary) -> bool:
	if o.is_empty() or o.get("static", false) or str(o.get("side", "")) == "player":
		return false
	if str(o.get("side", "")) == "enemy":
		return true
	var q := quarry()
	if not o.has("camp") or q == "" or str(o.camp) != q:
		return false
	var c := _camp(q)
	return not c.is_empty() and not c.won and not c.get("lost", false)


func _camp(id: String) -> Dictionary:
	var camps = town.get("camps")
	return camps.get_camp(id) if camps != null and id != "" else {}


## Spirit pushes (WOLF_CREATURE_PLAN.md 10.2): `amount` of action `kind` moves the
## spirit by `spirit.push[kind]` each (light +, dark -), within +/- `spirit.max`.
func push(kind: String, amount: float) -> void:
	var k := float(cfg.get("spirit", {}).get("push", {}).get(kind, 0.0))
	if k == 0.0 or amount <= 0.0:
		return
	pushed[kind] = float(pushed.get(kind, 0.0)) + k * amount
	set_spirit(spirit + k * amount)


## Set the spirit (clamped) and let the form follow it.
func set_spirit(v: float) -> void:
	var mx := float(cfg.get("spirit", {}).get("max", 100.0))
	spirit = clampf(v, -mx, mx)
	_update_form()


## The form follows the spirit with a gap: it turns Frost Warden at `frost_at` and
## leaves it at `frost_leave`; Night Pelt at `night_at`, leaving at `night_leave`.
## From one form to the other it passes through grey.
func _update_form() -> void:
	var sp: Dictionary = cfg.get("spirit", {})
	var next := form
	if form == "frost" and spirit <= float(sp.get("frost_leave", 35.0)):
		next = "grey"
	elif form == "night" and spirit >= float(sp.get("night_leave", -35.0)):
		next = "grey"
	if next != form:
		_set_form(next)
	if form == "grey":
		if spirit >= float(sp.get("frost_at", 60.0)):
			_set_form("frost")
		elif spirit <= float(sp.get("night_at", -60.0)):
			_set_form("night")


## Take form `f`: its sprite, a howl, a small dust puff and the news. Nothing flashes.
func _set_form(f: String) -> void:
	var old := form
	form = f
	form_at = army.time
	var u := unit()
	if not u.is_empty():
		_apply_look(u)
		_howl(u)
		if town.impacts != null:
			town.impacts.spawn("puff", u.pos + Vector2(0, 3))
	var news := {"frost": "The wolf has grown into a Frost Warden.", "night": "The wolf has grown into a Night Pelt.",
		"grey": "The wolf has faded back to a Grey Elder."}
	town.notify(str(news.get(f, "")), 4.0)
	form_changed.emit(old, f)


## The unit's sprite for its form (army.sprite_of reads "look"; grey = its own),
## and the Night Pelt's harder bite (army.damage_of reads "dmg_mult").
func _apply_look(u: Dictionary) -> void:
	if form == "grey" or str(form_cfg().get("sprite", "")) == "":
		u.erase("look")
	else:
		u.look = str(form_cfg().sprite)
	var k := float(form_cfg().get("damage_mult", 1.0)) * float(level_cfg().get("damage_mult", 1.0))
	if k != 1.0:
		u.dmg_mult = k
	else:
		u.erase("dmg_mult")


## The level table entry (data/wolf.json "levels"; index = level - 1).
func level_cfg(l := -1) -> Dictionary:
	var arr: Array = cfg.get("levels", [])
	if arr.is_empty():
		return {}
	return arr[clampi((level if l < 0 else l) - 1, 0, arr.size() - 1)]


func max_level() -> int:
	return maxi(1, cfg.get("levels", []).size())


## The level an XP total reaches (1-based).
func level_for_xp(v: float) -> int:
	var arr: Array = cfg.get("levels", [])
	var out := 1
	for i in arr.size():
		if v + 0.0001 >= float(arr[i].get("xp", 0)):
			out = i + 1
	return out


## XP still needed for the next level (0 at the top).
func xp_to_next() -> float:
	var arr: Array = cfg.get("levels", [])
	if level >= arr.size():
		return 0.0
	return maxf(0.0, float(arr[level].get("xp", 0.0)) - xp)


## Put a unit's HP and bite on its level (data/wolf.json "levels"). `heal` adds
## the HP it gained on a level-up; a load keeps the saved HP.
func _apply_level_stats(u: Dictionary, heal := true) -> void:
	if u.is_empty():
		return
	var lc := level_cfg()
	if lc.is_empty():
		return
	var want_hp := int(lc.get("hp", int(army.def_of(u).get("hp", 20))))
	var old_max := int(u.max_hp)
	u.max_hp = want_hp
	if heal:
		if want_hp > old_max:
			u.hp = mini(want_hp, int(u.hp) + (want_hp - old_max))
		u.hp = clampi(int(u.hp), 1, want_hp)
	_apply_look(u)


## Feed the wolf `amount` XP (a kill). True when it reached a new level.
func add_xp(amount: float) -> bool:
	if amount <= 0.0:
		return false
	xp += amount
	var want := clampi(level_for_xp(xp), 1, max_level())
	if want <= level:
		return false
	var old := level
	level = want
	var u := unit()
	if not u.is_empty():
		_apply_level_stats(u, true)
		town.notify("The wolf reached level %d!" % level, 4.0)
		if army.vfx != null:
			army.vfx.emit_wolf_level(u.pos, level)
	level_changed.emit(old, level)
	return true


## The Wood a tree gives the Woodcutters: their produces.wood rate over the
## tree's hits x hit_seconds (data/buildings.json + data/trees.json; no new
## constant). The wolf carries this whole amount when it gathers a tree.
func tree_wood() -> float:
	var trees = town.get("trees")
	var tc: Dictionary = trees.cfg if trees != null and trees.get("cfg") is Dictionary else {}
	if tc.is_empty():
		tc = _load("res://data/trees.json")
	var rate := float(catalog.get_type("woodcutter").get("produces", {}).get("wood", 0.0))
	return rate * float(tc.get("hits", 0)) * float(tc.get("hit_seconds", 0.0))


## A haul trip's load (the Frost Warden carries `load_mult` more).
func haul_load() -> int:
	return roundi(float(cfg.get("haul", {}).get("load", 10)) * float(form_cfg().get("load_mult", 1.0)))


## Seconds at a tree or a rock (the Frost Warden works `work_speed` faster).
func work_seconds() -> float:
	return float(cfg.get("haul", {}).get("work_seconds", 8.0)) / maxf(0.01, float(form_cfg().get("work_speed", 1.0)))


## army.damage: the wolf took `hp` HP from `t` (a foe it may hit).
func on_dealt(src: Dictionary, t: Dictionary, hp: int) -> void:
	if hp <= 0 or not may_hit(t):
		return
	push("damage_per_hp", float(hp))
	if army.vfx != null:
		army.vfx.emit_bite(t.pos, t.pos - src.get("pos", t.pos))
	var ls := float(form_cfg().get("life_steal", 0.0)) + float(level_cfg().get("life_steal", 0.0))   # the form and the level heal by a share of it
	if ls > 0.0 and army.is_alive(int(src.get("uid", 0))):
		steal += float(hp) * ls
		var whole := floori(steal + 0.0001)
		if whole > 0:
			steal -= float(whole)
			src.hp = mini(int(src.max_hp), int(src.hp) + whole)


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
	if not order.is_empty() and not ["arrive", "leave", "retreat", "heal"].has(task):
		return "Order: " + order_text()
	var res := str(u.get("carry", ""))
	var lead := "Nothing to do: free will. " if falling_back else ""
	match task:
		"arrive":
			return "The wolf is coming"
		"leave":
			return "The wolf is leaving"
		"fight":
			if active_job() == "hunt" and hunt_camp == "":
				return lead + "Hunting raiders"
			return lead + "Fighting"
		"fetch", "gather":
			return lead + "Fetching %s" % res.capitalize()
		"carry", "drop":
			return lead + "Carrying %s to the store" % res.capitalize()
		"load_up":
			return "Fetching %s for a building" % res.capitalize()
		"to_site":
			return "Carrying %s to a building" % res.capitalize()
		"build":
			return "Building the %s" % _site_name(int(u.get("site", 0)))
		"hunt_go", "wreck":
			return "Hunting %s" % str(_camp(hunt_camp).get("name", "a camp"))
		"retreat", "heal":
			return "Back to the den to heal"
		"water":
			return lead + "Watering a Farm"
	return lead + "Roaming the town"


# --- Town tick: the Den, the arrival, the return and the leaving ------------------

func tick(delta: float) -> void:
	if not watered.is_empty():
		_tick_watered(delta)
	var den := den_id()
	if den == 0:
		_tick_dig(delta)
		den = den_id()
	else:
		dig_left = _dig_after()
	var u := unit()
	if u.is_empty():
		if selected:
			select(false)
		if den == 0:
			return
		if respawn_left > 0.0:
			respawn_left = maxf(0.0, respawn_left - delta)
			if respawn_left > 0.0:
				return
		_spawn(den)
		return
	var task := str(u.get("wtask", "idle"))
	raise_cd = maxf(0.0, raise_cd - delta)
	dread_cd = maxf(0.0, dread_cd - delta)
	_tick_dread(u, delta)
	if task != "arrive" and task != "leave" and spirit != 0.0:   # the spirit drifts back toward 0
		var drift := float(cfg.get("spirit", {}).get("drift_per_minute", 1.0)) / 60.0 * delta
		set_spirit(signf(spirit) * maxf(0.0, absf(spirit) - drift))
	if den == 0 and task != "leave":
		order = {}   # no Den: it leaves the map, orders or not
		select(false)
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
	_apply_look(u)   # it comes back in the form it had
	_apply_level_stats(u, false)   # and in its level's body
	u.hp = u.max_hp   # comes back healthy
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
	if not order.is_empty():
		if not _order_valid(u):
			_end_order(u)   # done (its foe fell, the tree is gone, the site stands, the stock is full)
			task = str(u.get("wtask", "idle"))
		elif str(order.kind) == "move" and float(order.get("guard", -1.0)) >= 0.0:
			order.guard = maxf(0.0, float(order.guard) - delta)   # the guard runs out, fights or not
			if float(order.guard) <= 0.0:
				_end_order(u)
				task = str(u.get("wtask", "idle"))
	var attacking := ["attack", "wreck"].has(str(order.get("kind", "")))
	if (active_job() == "hunt" or attacking) and not ["retreat", "heal"].has(task) \
			and float(u.hp) < float(cfg.get("hunt", {}).get("retreat_hp", 0.35)) * float(u.max_hp):
		if attacking:
			_end_order(u)   # an attack order ends here: home to heal, then its job
			u.order_heal = true
		_drop_fight(u)   # hurt on the hunt: home to heal first
		u.erase("wreck")
		_set_task(u, "retreat")
		if den != 0:
			_go(u, _home_tile(den, int(u.uid)))
		return
	if falling_back and job != "free" and order.is_empty():
		_recheck -= delta
		if _recheck <= 0.0:
			_recheck = 2.0
			if ["roam", "sit", "rest", "fetch"].has(task) and _job_has_work(u, den):
				falling_back = false   # work for its job again: it goes back to it
				_set_task(u, "idle")
				task = "idle"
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
				_set_task(u, "gather", work_seconds())
				_face(u, Vector2(u.src))
			elif u.wt <= 0.0 or (u.path.is_empty() and not _arrived(u)):
				_set_task(u, "idle")
		"gather":
			if u.wt <= 0.0:
				if str(u.get("carry", "")) == "wood":
					# Jamie, 2026-12-14: the whole tree goes in one go and it carries
					# the full amount a tree gives the Woodcutters.
					if town.trees == null or not town.trees.fell_at(Vector2i(u.src)):
						_set_task(u, "idle", 0.0)
						return
					u.carry_n = tree_wood()
				else:
					u.carry_n = haul_load()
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
		"retreat":
			if _arrived(u) or u.path.is_empty() or u.wt <= 0.0:
				_set_task(u, "heal", 999.0)
		"heal":
			if float(u.hp) >= float(cfg.get("hunt", {}).get("return_hp", 0.9)) * float(u.max_hp) \
					or (active_job() != "hunt" and not u.get("order_heal", false)):
				u.erase("order_heal")
				_set_task(u, "idle")
		"hunt_go":
			if _arrived(u) or u.path.is_empty() or u.wt <= 0.0:
				_set_task(u, "idle")
		"wreck":
			_wreck(u)
		"water":
			_water_tick(u)
		"load_up":
			if _arrived(u):
				_take_for_site(u)
			elif u.wt <= 0.0 or u.path.is_empty():
				_set_task(u, "idle")
		"to_site":
			if not _is_site(int(u.get("site", 0))):
				_give_back(u)
				_set_task(u, "idle")
			elif _arrived(u):
				_deliver_to_site(u)
			elif u.wt <= 0.0 or u.path.is_empty():
				if not _go(u, _site_stand(u, int(u.site))):
					_give_back(u)
					_set_task(u, "idle")
				else:
					u.wt = TRAVEL_LIMIT
		"build":
			_build_tick(u, delta)
		"move_go":
			if _arrived(u):
				order.guard = float(cfg.get("orders", {}).get("guard_seconds", 30.0))
				_set_task(u, "guard", 999.0)
			elif u.wt <= 0.0 or u.path.is_empty():
				_set_task(u, "idle", 0.0)   # _decide_order walks on (or gives up)
		"guard":
			if u.path.is_empty() and not _arrived(u):
				_set_task(u, "idle", 0.0)   # pushed off its spot (a fight): back to it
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
	var task := str(u.get("wtask", ""))
	if task == "retreat":
		return {}   # hurt on the hunt: it runs home
	if not order.is_empty():
		return _foe_order(u)
	var aj := active_job()
	if aj == "hunt" and task != "heal":
		var c := _camp(hunt_camp)
		if not c.is_empty():
			return _foe_hunt(u, c)
		if _hunt_target(den).is_empty():
			var r := _hunt_raider(u, den)
			if not r.is_empty():
				return r   # no camp left: the raiders on the town's land are its prey
	if aj == "gather" or aj == "build":
		return _foe_self_defence(u)
	var home: Vector2 = _den_center(den) if den != 0 else u.pos
	var aggro := float(cfg.get("aggro", 7.0)) * TILE
	var guard := float(cfg.get("guard_radius", 12.0)) * TILE
	var hitter := int(u.get("last_hit_uid", 0))
	var hit_lately: bool = army.time - float(u.get("last_combat", -999.0)) < 5.0
	var cur: Dictionary = army.get_unit(int(u.get("target", 0)))
	var best := {}
	var best_d := INF
	for o in army.units:
		if o.get("static", false) or o.side == "player":
			continue
		var fair: bool = o.side == "enemy" and (o.has("raid") or str(o.get("cave", "")) == "")
		if not fair and not (int(o.uid) == hitter and hit_lately and may_hit(o)):
			continue   # (a camp guard that hit it is not fought back outside a hunt)
		if not in_roam_area(army.tile_of(o)):
			continue   # (Jamie 2026-12-14: its land, not `leash` tiles round the Den)
		var d: float = u.pos.distance_to(o.pos)
		if d > aggro and o.pos.distance_to(home) > guard and int(o.uid) != hitter:
			continue
		if not cur.is_empty() and int(o.uid) == int(cur.uid):
			return o   # stay on the one it is fighting
		if d < best_d:
			best_d = d
			best = o
	return best


## Gather and Help build seek no fight: only a foe that hit it lately (and that it
## may hit) is bitten back, while it stays within `defend_reach` tiles; a foe that
## backs off is let go (it never chases: the garrison's work, and a raid it chased
## would make the hauler a killer), and the wolf goes back to work.
func _foe_self_defence(u: Dictionary) -> Dictionary:
	var reach := float(cfg.get("defend_reach", 4.0)) * TILE
	if str(u.get("wtask", "")) == "fight":
		var cur: Dictionary = army.get_unit(int(u.get("target", 0)))
		if may_hit(cur) and u.pos.distance_to(cur.pos) <= reach:
			return cur
	if army.time - float(u.get("last_combat", -999.0)) >= 5.0:
		return {}
	var o: Dictionary = army.get_unit(int(u.get("last_hit_uid", 0)))
	if may_hit(o) and u.pos.distance_to(o.pos) <= reach:
		return o
	return {}


## On the hunt: a guard that hit it lately, then a guard close by (either one able
## to act: a stunned guard does not draw it off its wrecking), then a raider near
## it, then (once the camp's buildings are down) any guard on the camp's land.
## {} = no one: it wrecks a building or walks on (_try_hunt).
func _foe_hunt(u: Dictionary, c: Dictionary) -> Dictionary:
	var camps = town.camps
	var center: Vector2 = Vector2(c.center) * TILE
	var land := (float(camps.ring()) + float(cfg.get("hunt", {}).get("chase", 3.0))) * TILE
	var aggro := float(cfg.get("aggro", 7.0)) * TILE
	var hitter := int(u.get("last_hit_uid", 0))
	var hit_lately: bool = army.time - float(u.get("last_combat", -999.0)) < 5.0
	var cur: Dictionary = army.get_unit(int(u.get("target", 0)))
	var any_building := _camp_building(u, c) != 0
	var best := {}
	var best_p := 9
	var best_d := INF
	for o in army.units:
		if not may_hit(o):
			continue
		var d: float = u.pos.distance_to(o.pos)
		var p := 9
		if o.has("camp"):
			if o.pos.distance_to(center) > land:
				continue
			if not cur.is_empty() and int(o.uid) == int(cur.uid):
				return o
			var acts := float(o.get("stun", 0.0)) <= 0.0
			if acts and int(o.uid) == hitter and hit_lately:
				p = 0
			elif acts and d <= 2.5 * TILE:
				p = 1
			elif not any_building:
				p = 3
			else:
				continue
		else:
			if not cur.is_empty() and int(o.uid) == int(cur.uid) and d <= aggro * 1.5:
				return o
			if d > aggro and not (int(o.uid) == hitter and hit_lately):
				continue
			p = 2
		if p < best_p or (p == best_p and d < best_d):
			best = o
			best_p = p
			best_d = d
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
		if may_hit(o) and army.in_swing(u, o.pos):
			n += 1
	u.erase("swing")
	if keep_dir == null:
		u.erase("wind_dir")
	else:
		u.wind_dir = keep_dir
	return n


func _wind(u: Dictionary, kind: String, spec: Dictionary, arc: float, dir: Vector2) -> void:
	u.swing = {"kind": kind, "reach": float(spec.get("reach", 2.0)), "arc": arc,
		"damage": army.scaled(int(spec.get("damage", 4)), float(u.get("dmg_mult", 1.0))), "stun": float(spec.get("stun", 0.0))}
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
		order = {}   # an order dies with it
		select(false)
		_give_back(u)   # a load for a site was paid by the stock: it goes back
		respawn_left = float(cfg.get("respawn_seconds", 90.0))
		deaths += 1
		town.notify("The wolf has fallen. It will return.", 4.0)
		return
	var w := unit()
	if w.is_empty():
		return
	if int(u.get("last_hit_uid", 0)) == int(w.uid):
		kills += 1
		push("kill", 1.0)
		add_xp(army.xp_value(u))   # every kill feeds its levels
	if str(order.get("kind", "")) == "attack" and int(order.get("uid", 0)) == int(u.uid):
		_end_order(w)   # the foe it was sent at is down: back to its job
	if str(w.get("wtask", "")) == "fight" and int(w.get("target", 0)) == int(u.uid):
		_drop_fight(w)   # its foe is down: it looks for the next one or goes back to work
		_set_task(w, "idle")


# --- Hauling -----------------------------------------------------------------------

func _decide(u: Dictionary, den: int) -> void:
	if den == 0:
		_set_task(u, "sit", 2.0)
		return
	if not order.is_empty() and _decide_order(u):
		return
	if int(u.get("carry_n", 0)) > 0:
		if int(u.get("site", 0)) != 0:   # a load for a building site
			if _is_site(int(u.site)) and _go(u, _site_stand(u, int(u.site))):
				_set_task(u, "to_site")
			else:
				_give_back(u)
				_set_task(u, "idle", 1.0)
			return
		_to_store(u)
		return
	u.site = 0
	u.want = 0
	u.carry = ""
	falling_back = false
	match job:
		"gather":
			if _try_haul(u, den):
				return
		"build":
			if _try_build(u, den):
				return
		"hunt":
			if _try_hunt(u, den):
				return
	if job != "free":
		falling_back = true   # nothing to do for its job: free will meanwhile
		_recheck = 2.0
	if job != "gather" and _try_haul(u, den):
		return
	_roam(u, den)


## True when its job has something to do now (the look while falling back).
func _job_has_work(u: Dictionary, den: int) -> bool:
	if den == 0:
		return false
	match job:
		"gather":
			for r in _haul_wants():
				if _source(u, den, r) != NONE:
					return true
		"build":
			return _site_to_help(den) != 0
		"hunt":
			return not _hunt_target(den).is_empty() or not _hunt_raider(u, den).is_empty()
	return false


## Wood and Stone with room in the stock, the scarcer first.
func _haul_wants() -> Array:
	var haul: Dictionary = cfg.get("haul", {})
	var wants: Array = []
	for r in haul.get("resources", []):
		if economy.resources.stock.has(r) and not economy.resources.is_full(r):
			wants.append(str(r))
	wants.sort_custom(func(a, b): return economy.resources.get_amount(a) < economy.resources.get_amount(b))
	return wants


## A haul trip (free will and Gather): fetch the scarcer of Wood and Stone. False
## when nothing can be hauled (the stock is full, or no source in reach).
func _try_haul(u: Dictionary, den: int) -> bool:
	var haul: Dictionary = cfg.get("haul", {})
	if haul.is_empty():
		return false
	for r in _haul_wants():
		var src := _source(u, den, r)
		if src == NONE:
			continue
		var stand := _stand_by(u, src)
		if stand != NONE and _go(u, stand):
			u.src = src
			u.carry = r
			_set_task(u, "fetch")
			return true
	return false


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
	var best := _store_tile(u)
	if best == NONE or not _go(u, best):
		u.carry_n = 0     # nowhere to bring it: it drops the load
		u.carry = ""
		_set_task(u, "rest", float(cfg.haul.get("rest_seconds", 6.0)))
		return
	_set_task(u, "carry")


## A free tile beside the nearest Storehouse (or the Keep), NONE when none.
func _store_tile(u: Dictionary) -> Vector2i:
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
	return best


func _deliver(u: Dictionary) -> void:
	var res := str(u.get("carry", ""))
	var n := float(u.get("carry_n", 0))
	var added := 0.0
	if res != "" and n > 0.0:
		added = economy.resources.add(res, n)
		delivered[res] = int(delivered.get(res, 0)) + int(roundf(added))
		push("haul_per_unit", added)
	u.carry_n = 0
	u.carry = ""
	if added <= 0.0:
		_set_task(u, "rest", float(cfg.haul.get("rest_seconds", 6.0)))   # a full store: it rests
	elif not _try_water(u):
		var p: Array = cfg.haul.get("pause_seconds", [0.0, 0.0])
		var pause := _rng.randf_range(float(p[0]), float(p[1]))   # a breather by the store after each trip
		if str(order.get("kind", "")) == "gather":
			pause = float(cfg.get("orders", {}).get("pause_seconds", 2.0))   # ordered: a short one
		_set_task(u, "sit", pause)


# --- The Frost Warden waters the fields -------------------------------------------------

## After a delivery: the dry Farm nearest to it within `water.radius` tiles of the
## Den gets a visit. False when it is no Frost Warden or every Farm there is wet.
func _try_water(u: Dictionary) -> bool:
	var wa: Dictionary = form_cfg().get("water", {})
	var den := den_id()
	if wa.is_empty() or den == 0:
		return false
	var home := _den_center(den)
	var r := float(wa.get("radius", 10.0)) * TILE
	var all: Dictionary = model.buildings_view()
	var best := 0
	var best_d := INF
	for id in all:
		if str(all[id].type) != str(wa.get("type", "farm")) or watered.has(int(id)):
			continue
		var info: Dictionary = all[id]
		if army.building_distance(home, info) > r:
			continue
		var d: float = army.building_distance(u.pos, info)
		if d < best_d:
			best_d = d
			best = int(id)
	if best == 0:
		return false
	var stand: Vector2i = army.building_approach_tile(u, model.get_building(best))
	if stand == NONE or not _go(u, stand):
		return false
	u.farm = best
	u.erase("watering")
	_set_task(u, "water")
	return true


## Walk to the Farm, stand by it `water.work_seconds`, then it is watered.
func _water_tick(u: Dictionary) -> void:
	var farm := int(u.get("farm", 0))
	var wa: Dictionary = form_cfg().get("water", {})
	if wa.is_empty() or model.get_building(farm).is_empty():
		_set_task(u, "idle")
		return
	if not u.has("watering"):
		if _arrived(u):
			u.watering = true
			_set_task(u, "water", float(wa.get("work_seconds", 2.0)))
			_face(u, Vector2(model.get_building(farm).origin))
		elif u.wt <= 0.0 or u.path.is_empty():
			_set_task(u, "idle")
		return
	if u.wt > 0.0:
		return
	u.erase("watering")
	water(farm)
	var p: Array = cfg.haul.get("pause_seconds", [0.0, 0.0])
	_set_task(u, "sit", _rng.randf_range(float(p[0]), float(p[1])) * 0.5)


## Farm `id` makes `water.boost` more for `water.seconds` (economy.boost).
func water(id: int) -> void:
	var wa: Dictionary = cfg.get("forms", {}).get("frost", {}).get("water", {})
	watered[id] = float(wa.get("seconds", 90.0))
	economy.boost[id] = 1.0 + float(wa.get("boost", 0.25))
	push("water", 1.0)


func _tick_watered(delta: float) -> void:
	for id in watered.keys():
		watered[id] = float(watered[id]) - delta
		if float(watered[id]) <= 0.0 or model.get_building(int(id)).is_empty():
			watered.erase(id)
			economy.boost.erase(id)


# --- The Night Pelt's Dread ----------------------------------------------------------------

## With `min_foes` foes within `reach` tiles it bristles: every `every` s for
## `seconds` s each foe in reach (may_hit) takes `damage`. No strike, no flash; life
## steal and the spirit count it as any hit.
func _tick_dread(u: Dictionary, delta: float) -> void:
	var dr: Dictionary = form_cfg().get("dread", {})
	if dr.is_empty():
		dread_left = 0.0
		dread_n = 0
		return
	var reach := float(dr.get("reach", 2.5)) * TILE
	if dread_n <= 0:
		dread_left = 0.0
		if dread_cd > 0.0 or ["arrive", "leave", "retreat"].has(str(u.get("wtask", ""))):
			return
		var near := 0
		for o in army.units:
			if may_hit(o) and u.pos.distance_to(o.pos) <= reach:
				near += 1
		if near < int(dr.get("min_foes", 2)):
			return
		dread_left = float(dr.get("seconds", 6.0))
		dread_n = maxi(1, roundi(dread_left / float(dr.get("every", 1.0))))
		dread_tick = float(dr.get("every", 1.0))
		dread_cd = float(dr.get("cooldown", 30.0))
		dreads += 1
		return
	dread_left = maxf(0.0, dread_left - delta)
	dread_tick -= delta
	if dread_tick > 0.0001:
		return
	dread_tick += float(dr.get("every", 1.0))
	dread_n -= 1
	if dread_n <= 0:
		dread_left = 0.0
	for o in army.units.duplicate():
		if may_hit(o) and army.is_alive(int(o.uid)) and u.pos.distance_to(o.pos) <= reach:
			army.damage(o, int(dr.get("damage", 2)), u)


func _roam(u: Dictionary, den: int) -> void:
	var here: Vector2i = army.tile_of(u)
	var inside := in_roam_area(here)   # away (after an order or a far delivery): back toward the Den
	var step := int(cfg.get("roam_step", 10))
	var info := model.get_building(den)
	var r := int(cfg.get("home_radius", 5))
	for _i in 12:
		var c: Vector2i
		if inside:
			c = here + Vector2i(_rng.randi_range(-step, step), _rng.randi_range(-step, step))
		else:
			c = info.origin + Vector2i(_rng.randi_range(-r, info.size.x + r - 1), _rng.randi_range(-r, info.size.y + r - 1))
		if c == here or not in_roam_area(c) or not army.grid_ok(army.astar, c) or army.claimed_by(c, int(u.uid)) != 0:
			continue
		var path: Array[Vector2i] = army.path_for(u, c)
		if path.is_empty() or path[-1] != c or (inside and path.any(func(p): return not in_roam_area(p))):
			continue
		if _go(u, c):
			_set_task(u, "roam")
			return
	_set_task(u, "sit", 2.0)


# --- Hunt: the nearest unwon camp ---------------------------------------------------

## The camp Hunt goes for ({} = none): the one it hunts while that is still unwon,
## else the unwon camp nearest the Den within `hunt.radius` tiles.
func _hunt_target(den: int) -> Dictionary:
	var camps = town.get("camps")
	if camps == null or den == 0:
		return {}
	var keep := _camp(hunt_camp)
	if not keep.is_empty() and not keep.won and not keep.get("lost", false):
		return keep
	var home := _den_center(den) / TILE
	var r := float(cfg.get("hunt", {}).get("radius", 40.0))
	var best := {}
	var best_d := INF
	for c in camps.camps:
		if c.won or c.get("lost", false):
			continue
		var d := Vector2(c.center).distance_to(home)
		if d <= r and d < best_d:
			best_d = d
			best = c
	return best


## On the hunt with no unwon camp left: a raider (an enemy from a raid or the wilds, as
## free will's fair foe; never a camp guard or a cave's own) within `hunt.raid_radius`
## tiles of the Den (the town's land), nearest the wolf first; it stays on the one it
## fights. Free will reaches only `aggro` tiles from itself or `guard_radius` from the Den.
func _hunt_raider(u: Dictionary, den: int) -> Dictionary:
	if den == 0:
		return {}
	var home := _den_center(den)
	var r := float(cfg.get("hunt", {}).get("raid_radius", 20.0)) * TILE
	var cur: Dictionary = army.get_unit(int(u.get("target", 0)))
	var from: Vector2 = u.get("pos", home)
	var best := {}
	var best_d := INF
	for o in army.units:
		if o.get("static", false) or str(o.get("side", "")) != "enemy":
			continue
		if not (o.has("raid") or str(o.get("cave", "")) == "") or not may_hit(o):
			continue
		if o.pos.distance_to(home) > r:
			continue
		if not cur.is_empty() and int(o.uid) == int(cur.uid):
			return o
		var d: float = from.distance_to(o.pos)
		if d < best_d:
			best_d = d
			best = o
	return best


## Camp `c`'s standing buildings (its walls and supply), nearest to the wolf first.
func _camp_buildings(u: Dictionary, c: Dictionary) -> Array:
	var out: Array = []
	for p in c.get("built", []):
		var id := model.building_at(Vector2i(p.get("cell", NONE)))
		if id != GridModel.NO_BUILDING and not out.has(id):
			out.append(id)
	out.sort_custom(func(a, b): return army.building_distance(u.pos, model.get_building(a)) \
		< army.building_distance(u.pos, model.get_building(b)))
	return out


## The nearest standing building of camp `c`, 0 = none.
func _camp_building(u: Dictionary, c: Dictionary) -> int:
	var all := _camp_buildings(u, c)
	return int(all[0]) if not all.is_empty() else 0


## True for a building of the camp it hunts (never one of the player's).
func _is_hunted_building(id: int) -> bool:
	var c := _camp(quarry())
	if c.is_empty() or id == GridModel.NO_BUILDING:
		return false
	for p in c.get("built", []):
		if model.building_at(Vector2i(p.get("cell", NONE))) == id:
			return true
	return false


## A hunt errand: wreck the nearest camp building it can reach, else walk onto the
## camp's land (its guards are then fought by _foe_hunt). False with no camp to hunt.
func _try_hunt(u: Dictionary, den: int) -> bool:
	var c := _hunt_target(den)
	if c.is_empty():
		hunt_camp = ""
		return false
	hunt_camp = str(c.id)
	for id in _camp_buildings(u, c):
		var info := model.get_building(int(id))
		var stand: Vector2i = army.building_approach_tile(u, info)
		if stand != NONE and _go(u, stand):
			u.wreck = int(id)
			_set_task(u, "wreck", 20.0)
			return true
	var ring := int(town.camps.ring())
	var tiles: Array[Vector2i] = army.free_tiles_near(Vector2i(Vector2(c.center).floor()) + Vector2i(0, ring - 1), 1, [int(u.uid)])
	if not tiles.is_empty() and _go(u, tiles[0]):
		_set_task(u, "hunt_go", 3.0)
		return true
	return false


## Bite the building it wrecks; walk up to it first.
func _wreck(u: Dictionary) -> void:
	var id := int(u.get("wreck", 0))
	var info := model.get_building(id) if id != 0 else {}
	if info.is_empty() or quarry() == "" or not _is_hunted_building(id):
		u.erase("wreck")
		_set_task(u, "idle")
		return
	if army.building_distance(u.pos, info) <= army.building_range_of(u) * TILE:
		if not u.path.is_empty():
			u.path.clear()
			u.path_modes.clear()
			u.goal = army.tile_of(u)
		u.wt = 20.0
		if float(u.get("cooldown", 0.0)) <= 0.0:
			_bite_building(u, id, info)
		return
	if u.wt <= 0.0 or u.path.is_empty():
		var stand: Vector2i = army.building_approach_tile(u, info)
		if stand == NONE or not _go(u, stand):
			u.erase("wreck")
			_set_task(u, "idle", 1.0)
		else:
			u.wt = 20.0


func _bite_building(u: Dictionary, id: int, info: Dictionary) -> void:
	var hp = town.get("building_hp")
	var before: int = hp.hp_of(id) if hp != null else 0
	army._attack_building(u, id, info)
	if model.get_building(id).is_empty() or (hp != null and not hp.has_hp(id)):
		push("wreck_per_hp", float(before))
		wrecked += 1
		u.erase("wreck")
		_set_task(u, "idle")
	elif hp != null:
		push("wreck_per_hp", float(maxi(0, before - int(hp.hp_of(id)))))


# --- Help build: materials from the store to the site, then the work -----------------

func _con():
	return town.get("construction")


func _crew():
	var view = town.get("view")
	return view.get("builders") if view != null else null


func _is_site(id: int) -> bool:
	return id != 0 and _con() != null and _con().is_site(id)


func _site_name(id: int) -> String:
	return _con().target_name(id) if _is_site(id) else "building"


## What site `id` still needs that nobody brings or went to fetch (the crew's
## loads and the wolf's own counted).
func _uncommitted(id: int) -> Dictionary:
	var crew = _crew()
	if crew != null and crew.get("construction") != null:
		return crew.uncommitted(id)
	var out := {}
	var miss: Dictionary = _con().missing(id)
	for r in miss:
		var left := float(miss[r]) - on_the_way(id, str(r))
		if left >= 1.0 - 0.0001:
			out[r] = int(floorf(left + 0.0001))
	return out


## True when it could fetch something for site `id` now (needed and in stock).
func _fetchable(id: int) -> bool:
	for r in _uncommitted(id):
		if economy.resources.get_amount(str(r)) >= 1.0:
			return true
	return false


## True for a site worth going to: something to fetch, something to build with, or
## a load of the crew on its way.
func _wants_site(id: int) -> bool:
	if not _is_site(id):
		return false
	if _fetchable(id) or _con().can_build(id):
		return true
	return _crew_brings(id)   # the crew brings some of it: it goes to build with it


## True while a load for site `id` is on its way by the crew.
func _crew_brings(id: int) -> bool:
	var miss := 0
	var m: Dictionary = _con().missing(id)
	for r in m:
		miss += int(m[r])
	var open := 0
	var unc := _uncommitted(id)
	for r in unc:
		open += int(unc[r])
	return open < miss


## The oldest site within `build.radius` tiles of the Den it can help (0 = none).
func _site_to_help(den: int) -> int:
	var con = _con()
	if con == null or den == 0:
		return 0
	var home := _den_center(den) / TILE
	var r := float(cfg.get("build", {}).get("radius", 30.0))
	for id in con.sites:
		var rec: Dictionary = con.sites[id]
		var at := Vector2(rec.origin) + Vector2(rec.size) / 2.0
		if at.distance_to(home) <= r and _wants_site(int(id)):
			return int(id)
	return 0


## A free tile beside site `id` where it stands to work, nearest to it.
func _site_stand(u: Dictionary, id: int) -> Vector2i:
	var info := model.get_building(id)
	return army.building_approach_tile(u, info) if not info.is_empty() else NONE


## A Help-build errand: fetch what the site lacks from the store, or go and build.
## False when no site in reach can use it.
func _try_build(u: Dictionary, den: int) -> bool:
	var id := _site_to_help(den)
	if id == 0:
		return false
	return _try_build_site(u, id)


## Fetch what site `id` lacks from the store, or go and build there. False when it
## cannot help it now.
func _try_build_site(u: Dictionary, id: int) -> bool:
	u.site = id
	for r in _uncommitted(id):
		var want := mini(_build_load(), int(_uncommitted(id)[r]))
		if economy.resources.get_amount(str(r)) < 1.0 or want <= 0:
			continue
		var store := _store_tile(u)
		if store != NONE and _go(u, store):
			u.carry = str(r)
			u.want = want
			_set_task(u, "load_up")
			return true
	if not _con().can_build(id) and not _crew_brings(id):
		u.site = 0   # nothing to build with and no way to the store: free will meanwhile
		return false
	var stand := _site_stand(u, id)
	if stand != NONE and _go(u, stand):
		_set_task(u, "to_site")
		return true
	u.site = 0
	return false


## At the store: the stock pays for the load (never more than is still needed).
func _take_for_site(u: Dictionary) -> void:
	var id := int(u.get("site", 0))
	var r := str(u.get("carry", ""))
	var n := 0
	if _is_site(id) and r != "":
		_self_ask = true
		var need := int(_uncommitted(id).get(r, 0))
		_self_ask = false
		n = int(floorf(minf(float(mini(int(u.get("want", 0)), need)), economy.resources.get_amount(r))))
	u.want = 0
	if n <= 0:
		u.carry = ""
		_set_task(u, "idle", 1.0)
		return
	economy.resources.add(r, -float(n))
	u.carry_n = n
	if not _go(u, _site_stand(u, id)):
		_give_back(u)
		_set_task(u, "idle", 1.0)
		return
	_set_task(u, "to_site")


## Its load (for a building, scaled by its form in step 7).
func _build_load() -> int:
	return roundi(float(cfg.get("build", {}).get("load", 10)) * float(form_cfg().get("load_mult", 1.0)))


## At the site: the load is handed over (what the site no longer needs goes back to
## the stock), then it builds.
func _deliver_to_site(u: Dictionary) -> void:
	var id := int(u.get("site", 0))
	var r := str(u.get("carry", ""))
	var n := int(u.get("carry_n", 0))
	if n > 0 and r != "":
		var d := mini(n, int(_con().missing(id).get(r, 0)))
		if d > 0:
			_con().deliver(id, r, float(d))
			push("site_per_unit", float(d))
			town._on_load_delivered(id, r, float(d))
		if n - d > 0:
			economy.resources.add(r, float(n - d))
	u.carry_n = 0
	u.carry = ""
	_face(u, Vector2(model.get_building(id).origin))
	_set_task(u, "build", 5.0)


## Working at its site: construction.gd counts it as a builder while it stands
## there (build_rate_at). With nothing left to build with it fetches more, or waits
## a few seconds for the crew's loads, then picks again.
func _build_tick(u: Dictionary, delta: float) -> void:
	var id := int(u.get("site", 0))
	if not _is_site(id) or (active_job() != "build" and str(order.get("kind", "")) != "build"):
		u.site = 0
		_set_task(u, "idle")
		return
	if not u.path.is_empty():
		return
	if _try_raise(u, id):
		return
	if _con().can_build(id):
		u.wt = 5.0
		push("build_per_second", delta)
		return
	if _fetchable(id) or u.wt <= 0.0:
		_set_task(u, "idle")


## The Frost Warden's power: when it is ready and the stock holds everything site
## `id` still misses, the stock pays it, the site gets its whole build time and goes
## up on the next tick (construction.gd finishes it as usual: dust and news).
func _try_raise(u: Dictionary, id: int) -> bool:
	var rs: Dictionary = form_cfg().get("raise", {})
	if rs.is_empty() or raise_cd > 0.0 or not _is_site(id):
		return false
	var miss: Dictionary = _con().missing(id)
	if not economy.resources.can_afford(miss):
		return false
	economy.resources.spend(miss)
	_con().complete(id)
	raise_cd = float(rs.get("cooldown", 150.0))
	raises += 1
	push("raise", 1.0)
	u.wt = 5.0
	_howl(u)
	town.notify("The Frost Warden raised the %s in one go." % _site_name(id), 4.0)
	return true


## construction.gd's helper: the build rate the wolf adds at site `id` (0 unless it
## stands there on its "build" task).
func build_rate_at(id: int) -> float:
	var u := unit()
	if u.is_empty() or str(u.get("wtask", "")) != "build" or int(u.get("site", 0)) != id or not u.path.is_empty():
		return 0.0
	return float(cfg.get("build", {}).get("rate", 1.0)) * float(form_cfg().get("build_speed", 1.0))


## builders.gd's helper: what the wolf brings to site `id` of `r` (a load in its
## jaws, or one it went to fetch), so the crew fetches nothing twice.
func on_the_way(id: int, r: String) -> float:
	if _self_ask:
		return 0.0
	var u := unit()
	if u.is_empty() or int(u.get("site", 0)) != id or str(u.get("carry", "")) != r:
		return 0.0
	if int(u.get("carry_n", 0)) > 0:
		return float(u.carry_n)
	return float(u.get("want", 0)) if str(u.get("wtask", "")) == "load_up" else 0.0


## A load the stock paid for a site goes back (the site fell, the wolf fell or the
## job changed). A haul load (from a tree or a rock) is not the stock's.
func _give_back(u: Dictionary) -> void:
	if int(u.get("site", 0)) != 0 and int(u.get("carry_n", 0)) > 0 and str(u.get("carry", "")) != "":
		economy.resources.add(str(u.carry), float(u.carry_n))
		u.carry_n = 0
		u.carry = ""
	u.want = 0
	u.site = 0


# --- Direct orders (Jamie, 2026-12-14): a click picks the wolf, a right click orders it --

## Select the wolf (a click / tap on it, the Den panel's Command) or let it go.
func select(on := true) -> void:
	if on and unit().is_empty():
		on = false
	if on == selected:
		return
	selected = on
	selection_changed.emit()
	if army != null:
		army.queue_redraw()


## True when world point `p` is on the wolf (army.unit_at's body box, or its tile).
func is_at(p: Vector2) -> bool:
	var u := unit()
	if u.is_empty() or ["arrive", "leave"].has(str(u.get("wtask", ""))):
		return false
	var at: Vector2 = army.elevated_pos(u)
	return Rect2(at - Vector2(6, 11), Vector2(12, 15)).has_point(p) or army.tile_of(u) == army.tile_at(p)


## A right click / long press at world point `p` with the wolf selected: what is
## there decides the order (see the top). {"kind": the order's kind, "" when refused;
## "text": the status line's words, or why not}.
func order_at(p: Vector2) -> Dictionary:
	var u := unit()
	if u.is_empty() or den_id() == 0:
		return _said("", "The wolf is away")
	if ["arrive", "leave"].has(str(u.get("wtask", ""))):
		return _said("", "The wolf is not at its den yet")
	var tile: Vector2i = army.tile_at(p)
	var o: Dictionary = army.unit_at(p)
	if not o.is_empty() and not o.has("wolf") and not o.get("static", false) and str(o.get("side", "")) != "player":
		if o.has("camp"):
			var c := _camp(str(o.camp))
			if not c.is_empty() and not c.won and not c.get("lost", false):
				return _give(u, {"kind": "attack", "uid": int(o.uid), "camp": str(o.camp)},
					"The wolf hunts %s" % str(c.get("name", "the camp")))
		elif str(o.get("side", "")) == "enemy":
			return _give(u, {"kind": "attack", "uid": int(o.uid)}, "The wolf attacks")
	var id := model.building_at(tile)
	if id != GridModel.NO_BUILDING:
		if _is_site(id):
			return _give(u, {"kind": "build", "tile": Vector2i(model.get_building(id).origin)},
				"The wolf helps build the %s" % _site_name(id))
		var cid := _camp_of_building(id)
		if cid != "":
			return _give(u, {"kind": "wreck", "id": id, "camp": cid}, "The wolf hunts %s" % str(_camp(cid).get("name", "the camp")))
		return _move_order(u, army.building_approach_tile(u, model.get_building(id)))   # one of the town's: it goes there
	var tree := _tree_tile(tile)
	if tree != NONE:
		return _gather_order(u, tree, "wood")
	if model.terrain_at(tile) == "rock":
		return _gather_order(u, tile, "stone")
	return _move_order(u, tile)


## End the order now (the Den panel's Back to job): back to its job.
func clear_order() -> void:
	_end_order(unit())


## What the order does now, in a few words (the panel's last line: "Order: ...").
func order_text() -> String:
	var u := unit()
	var task := str(u.get("wtask", "")) if not u.is_empty() else ""
	var res := str(order.get("res", "")).capitalize()
	match str(order.get("kind", "")):
		"gather":
			if ["carry", "drop"].has(task):
				return "Carrying %s to the store" % res
			return "Gathering %s" % res
		"attack":
			if str(order.get("camp", "")) != "":
				return "Hunting %s" % str(_camp(str(order.camp)).get("name", "a camp"))
			return "Attacking"
		"wreck":
			return "Hunting %s" % str(_camp(str(order.get("camp", ""))).get("name", "a camp"))
		"build":
			var id := _order_site()
			if task == "load_up":
				return "Fetching %s for the %s" % [str(u.get("carry", "")).capitalize(), _site_name(id)]
			return "Building the %s" % _site_name(id)
		"move":
			if float(order.get("guard", -1.0)) >= 0.0:
				return "Guarding a spot (%d s)" % ceili(float(order.guard))
			return "On its way"
	return ""


func _said(kind: String, text: String) -> Dictionary:
	return {"kind": kind, "text": text}


## Take order `o` now: whatever it was doing stops (a load from the stock for a
## site goes back; a load of its own stays in its jaws and is delivered later).
func _give(u: Dictionary, o: Dictionary, text: String) -> Dictionary:
	if not order.is_empty():
		order = {}
	_give_back(u)
	u.erase("order_heal")
	u.erase("wreck")
	u.erase("watering")
	falling_back = false
	order = o
	if str(o.kind) == "move":
		order.guard = -1.0
	orders_given += 1
	_drop_fight(u)
	_set_task(u, "idle", 0.0)
	return _said(str(o.kind), text)


func _gather_order(u: Dictionary, tile: Vector2i, res: String) -> Dictionary:
	if not economy.resources.stock.has(res):
		return _said("", "Nothing to gather there")
	if economy.resources.is_full(res):
		return _said("", "The store is full of %s" % res.capitalize())
	if _stand_by(u, tile) == NONE:
		return _said("", "The wolf cannot reach that")
	return _give(u, {"kind": "gather", "tile": tile, "res": res}, "The wolf gathers %s there" % res.capitalize())


func _move_order(u: Dictionary, tile: Vector2i) -> Dictionary:
	if tile == NONE or not model.bounds.has_point(tile) or not army.grid_ok(army.astar, tile):
		return _said("", "The wolf cannot go there")
	return _give(u, {"kind": "move", "tile": tile}, "The wolf goes there")


## The grown tree at `tile`, or the one whose crown is drawn there (the tile below).
func _tree_tile(tile: Vector2i) -> Vector2i:
	if town.trees == null:
		return NONE
	for t in [tile, tile + Vector2i(0, 1)]:
		var tr: Dictionary = town.trees.tree_at(t)
		if not tr.is_empty() and str(tr.get("state", "")) == "grown":
			return t
	return NONE


## The camp whose standing building `id` is ("" = none, or a camp already won).
func _camp_of_building(id: int) -> String:
	var camps = town.get("camps")
	if camps == null:
		return ""
	for c in camps.camps:
		if c.won or c.get("lost", false):
			continue
		for p in c.get("built", []):
			if model.building_at(Vector2i(p.get("cell", NONE))) == id:
				return str(c.id)
	return ""


## The build order's site now (0 = none: it stands, or it fell).
func _order_site() -> int:
	var id := model.building_at(Vector2i(order.get("tile", NONE)))
	return id if id != GridModel.NO_BUILDING and _is_site(id) else 0


## False once the order is done or cannot be done any more.
func _order_valid(u: Dictionary) -> bool:
	match str(order.get("kind", "")):
		"gather":
			var res := str(order.res)
			if economy.resources.is_full(res) and int(u.get("carry_n", 0)) <= 0:
				return false   # the stock is full
			if res == "wood":
				return _tree_tile(Vector2i(order.tile)) == Vector2i(order.tile)   # felled
			return model.terrain_at(Vector2i(order.tile)) == "rock"
		"attack":
			var t: Dictionary = army.get_unit(int(order.uid))
			return not t.is_empty() and army.is_alive(int(order.uid)) and may_hit(t)
		"wreck":
			var c := _camp(str(order.camp))
			return not c.is_empty() and not c.won and not c.get("lost", false) \
				and not model.get_building(int(order.id)).is_empty() and _is_hunted_building(int(order.id))
		"build":
			return _order_site() != 0
		"move":
			return true
	return false


## The order is over: back to its job. A load in its jaws is delivered as usual.
func _end_order(u: Dictionary) -> void:
	if order.is_empty():
		return
	order = {}
	if u.is_empty():
		return
	u.erase("wreck")
	if not ["arrive", "leave", "carry", "drop", "retreat", "heal"].has(str(u.get("wtask", ""))):
		_drop_fight(u)
		_set_task(u, "idle", 0.0)


## The order's next errand (_decide, with nothing in hand). False = none: its job picks.
func _decide_order(u: Dictionary) -> bool:
	var carry := int(u.get("carry_n", 0))
	var site := int(u.get("site", 0))
	match str(order.kind):
		"gather":
			if carry > 0:
				if site != 0:
					_give_back(u)
				else:
					_to_store(u)
					return true
			u.site = 0
			u.want = 0
			var res := str(order.res)
			var src := Vector2i(order.tile)
			var stand := _stand_by(u, src)
			if stand != NONE and _go(u, stand):
				u.src = src
				u.carry = res
				_set_task(u, "fetch")
				return true
		"build":
			var id := _order_site()
			if id == 0:
				_end_order(u)
				return false
			if carry > 0:
				if site == id and _go(u, _site_stand(u, id)):
					_set_task(u, "to_site")
					return true
				if site != 0:
					_give_back(u)
				else:
					_to_store(u)
					return true
			u.carry = ""
			if _try_build_site(u, id):
				return true
			u.site = 0
			_set_task(u, "sit", 3.0)   # nothing in stock for it yet: it waits by
			return true
		"wreck":
			if site != 0:
				_give_back(u)
			var info := model.get_building(int(order.id))
			var stand: Vector2i = army.building_approach_tile(u, info) if not info.is_empty() else NONE
			if stand != NONE and _go(u, stand):
				u.wreck = int(order.id)
				_set_task(u, "wreck", 20.0)
				return true
		"move":
			if site != 0:
				_give_back(u)
			var spot := Vector2i(order.tile)
			var guarding := float(order.get("guard", -1.0)) >= 0.0
			if guarding and army.tile_of(u).distance_to(spot) <= 1.5:
				_set_task(u, "guard", 999.0)
				return true
			var dest := spot
			if army.claimed_by(spot, int(u.uid)) != 0:
				var near: Array[Vector2i] = army.free_tiles_near(spot, 1, [int(u.uid)])
				dest = near[0] if not near.is_empty() else spot
			if _go(u, dest):
				_set_task(u, "guard" if guarding else "move_go")
				return true
	_end_order(u)   # it cannot get there: back to its job
	return false


## The foe of an order: the one it was sent at; on guard, a raider near the spot;
## else only one that bites it (like Gather and Help build).
func _foe_order(u: Dictionary) -> Dictionary:
	match str(order.kind):
		"attack":
			var t: Dictionary = army.get_unit(int(order.uid))
			return t if may_hit(t) else {}
		"move":
			if float(order.get("guard", -1.0)) >= 0.0:
				return _foe_guard(u, army.center_of(Vector2i(order.tile)))
	return _foe_self_defence(u)


## On guard at `spot`: a foe (as free will's: from a raid or the wilds, or whoever
## hit it lately) within `aggro` tiles of the spot; it stays on the one it fights while
## that stays within half as far again.
func _foe_guard(u: Dictionary, spot: Vector2) -> Dictionary:
	var aggro := float(cfg.get("aggro", 7.0)) * TILE
	var hitter := int(u.get("last_hit_uid", 0))
	var hit_lately: bool = army.time - float(u.get("last_combat", -999.0)) < 5.0
	var cur: Dictionary = army.get_unit(int(u.get("target", 0)))
	var best := {}
	var best_d := INF
	for o in army.units:
		if o.get("static", false) or str(o.get("side", "")) == "player":
			continue
		var fair: bool = str(o.side) == "enemy" and (o.has("raid") or str(o.get("cave", "")) == "")
		if not fair and not (int(o.uid) == hitter and hit_lately and may_hit(o)):
			continue
		var from_spot: float = o.pos.distance_to(spot)
		if not cur.is_empty() and int(o.uid) == int(cur.uid) and from_spot <= aggro * 1.5:
			return o
		if from_spot > aggro:
			continue
		var d: float = u.pos.distance_to(o.pos)
		if d < best_d:
			best_d = d
			best = o
	return best


# --- The roam area: the town's land and `roam_beyond_land` tiles past its ring ------------

## True for a tile free will may wander to and fight on (Jamie, 2026-12-14): within
## `roam_beyond_land` tiles of the influence ring (territory.sources), never on a
## cave's or a camp's land (army.leash, territory.is_foreign). With no ring (no Keep):
## within `home_radius` tiles of the Den, as before.
func in_roam_area(tile: Vector2i) -> bool:
	var src := _land_sources()
	if src.is_empty():
		var den := den_id()
		if den == 0:
			return false
		var info := model.get_building(den)
		var r := int(cfg.get("home_radius", 5))
		return Rect2i(info.origin - Vector2i(r, r), info.size + Vector2i(2 * r, 2 * r)).has_point(tile)
	if not model.bounds.has_point(tile):
		return false
	var at := Vector2(tile) + Vector2(0.5, 0.5)
	var beyond := float(cfg.get("roam_beyond_land", 10))
	var near := false
	for s in src:
		if at.distance_to(s[0]) <= float(s[1]) + beyond:
			near = true
			break
	if not near:
		return false
	var px := at * TILE
	for L in army.leash.values():
		if army._in_leash_area(L, px):
			return false
	return town.territory == null or not town.territory.is_foreign(tile)


## The influence sources, read again when a building comes or goes or 5 s went by.
func _land_sources() -> Array:
	var ter = town.territory
	if ter == null or not ter.has_keep():
		return []
	if army.time - _land_at > 5.0 or army.time < _land_at:
		_land = ter.sources()
		_land_at = army.time
	return _land


# --- Sounds --------------------------------------------------------------------------

func _howl(u: Dictionary) -> void:
	_play("howl", u.pos)


func _play(key: String, at: Vector2) -> void:
	var sfx = town.main.get("sfx") if town.main != null else null
	if sfx == null or (town.impacts != null and town.impacts.get("muted") == true):
		return
	sfx.play(key, at)


# --- Saving --------------------------------------------------------------------------

## Save version 18: respawn, dig, kills, deaths, delivered. Version 19 (the jobs and
## forms): job, spirit, form, form_at, the power timers (raise_cd, dread_cd, dread_left,
## dread_tick, dread_n), steal, watered {Farm id: seconds}, hunt_camp, falling_back
## and the tallies (wrecked, raises, dreads, pushed). Version 20: the order (see
## `order`; a build order keeps its site's tile, never its id). Building ids survive a load; a
## site's do not (construction.gd), so a load for a site goes back to the stock.
func save_state() -> Dictionary:
	var wet := {}
	for id in watered:
		wet[str(id)] = float(watered[id])
	return {"respawn": respawn_left, "dig": dig_left, "kills": kills, "deaths": deaths, "delivered": delivered.duplicate(),
		"job": job, "spirit": spirit, "form": form, "form_at": form_at,
		"raise_cd": raise_cd, "dread_cd": dread_cd, "dread_left": dread_left, "dread_tick": dread_tick, "dread_n": dread_n,
		"steal": steal, "watered": wet, "hunt_camp": hunt_camp, "falling_back": falling_back,
		"wrecked": wrecked, "raises": raises, "dreads": dreads, "pushed": pushed.duplicate(),
		"order": _order_save(), "xp": xp, "level": level}


## Version 20: the order, its tiles as [x, y].
func _order_save() -> Dictionary:
	var o := order.duplicate()
	if o.has("tile"):
		o.tile = [int(o.tile.x), int(o.tile.y)]
	return o


func _order_load(d) -> Dictionary:
	if not (d is Dictionary) or not d.has("kind"):
		return {}
	var t = d.get("tile", null)
	var tile := Vector2i(int(t[0]), int(t[1])) if t is Array and t.size() == 2 else NONE
	match str(d.kind):
		"gather":
			if tile != NONE and ["wood", "stone"].has(str(d.get("res", ""))):
				return {"kind": "gather", "tile": tile, "res": str(d.res)}
		"attack":
			var o := {"kind": "attack", "uid": int(d.get("uid", 0))}
			if str(d.get("camp", "")) != "":
				o.camp = str(d.camp)
			return o
		"wreck":
			return {"kind": "wreck", "id": int(d.get("id", 0)), "camp": str(d.get("camp", ""))}
		"build":
			if tile != NONE:
				return {"kind": "build", "tile": tile}
		"move":
			if tile != NONE:
				return {"kind": "move", "tile": tile, "guard": float(d.get("guard", -1.0))}
	return {}


func load_state(s) -> void:
	var d: Dictionary = s if s is Dictionary else {}
	respawn_left = maxf(0.0, float(d.get("respawn", 0.0)))
	dig_left = float(d.get("dig", _dig_after()))
	kills = int(d.get("kills", 0))
	deaths = int(d.get("deaths", 0))
	# Version 21: its levels; an older save has no xp / level: level 1, 0 XP.
	xp = maxf(0.0, float(d.get("xp", 0.0)))
	level = clampi(int(d.get("level", level_for_xp(xp))), 1, max_level())
	job = str(d.get("job", cfg.get("jobs", {}).get("default", "free")))
	if not jobs().has(job):
		job = "free"
	delivered = {}
	var got = d.get("delivered", {})
	if got is Dictionary:
		for k in got:
			delivered[str(k)] = int(got[k])
	_den_dirty = true
	# Version 19; a version 18 save has none of it: a Grey Elder, spirit 0, no timers.
	var mx := float(cfg.get("spirit", {}).get("max", 100.0))
	spirit = clampf(float(d.get("spirit", cfg.get("spirit", {}).get("start", 0.0))), -mx, mx)
	form = str(d.get("form", "grey"))
	if not cfg.get("forms", {}).has(form):
		form = "grey"
	form_at = float(d.get("form_at", 0.0))
	raise_cd = maxf(0.0, float(d.get("raise_cd", 0.0)))
	dread_cd = maxf(0.0, float(d.get("dread_cd", 0.0)))
	dread_left = maxf(0.0, float(d.get("dread_left", 0.0)))
	dread_tick = float(d.get("dread_tick", 0.0))
	dread_n = maxi(0, int(d.get("dread_n", 0)))
	steal = clampf(float(d.get("steal", 0.0)), 0.0, 0.9999)
	hunt_camp = str(d.get("hunt_camp", ""))
	order = _order_load(d.get("order", {}))   # version 20; older saves: none
	selected = false
	falling_back = bool(d.get("falling_back", false))
	wrecked = int(d.get("wrecked", 0))
	raises = int(d.get("raises", 0))
	dreads = int(d.get("dreads", 0))
	pushed = {}
	var p = d.get("pushed", {})
	if p is Dictionary:
		for k in p:
			pushed[str(k)] = float(p[k])
	for id in watered:
		economy.boost.erase(id)
	watered = {}
	var wet = d.get("watered", {})
	var boost := 1.0 + float(cfg.get("forms", {}).get("frost", {}).get("water", {}).get("boost", 0.25))
	if wet is Dictionary:
		for k in wet:
			var id := int(k)
			if float(wet[k]) > 0.0 and not model.get_building(id).is_empty():
				watered[id] = float(wet[k])
				economy.boost[id] = boost
	var u := unit()
	if not u.is_empty():
		_apply_look(u)
		_apply_level_stats(u, false)
		if int(u.get("site", 0)) != 0:   # sites have new ids now: the stock gets the load back
			_give_back(u)
			if ["load_up", "to_site", "build"].has(str(u.get("wtask", ""))):
				_set_task(u, "idle")
