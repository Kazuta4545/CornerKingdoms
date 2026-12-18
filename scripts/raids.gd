extends Node
## Revenge raids (raids + biomes chat). A dungeon run that ends WITHOUT the
## boss dying (everyone died, or everyone left) angers that cave: after
## `delay` seconds, `count` enemies climb out next to it and march on ONE
## building of the town. Numbers in data/raids.json.
##
## Who: picked at random (seeded with cave id + run number, so the same game
##   gives the same raiders) from that dungeon's units that aren't the boss or
##   the door (skeleton, bone caller), with the dungeon's CURRENT level stats.
##   They are side "enemy" in the town army, so the difficulty slider scales
##   them like every other enemy.
## Target: the destructible player building nearest to the cave mouth (centre
## to centre, lowest id on a tie), walls / stone walls / gates excluded, the
## Keep just another building; when it falls, the next nearest. A hostile
## settlement party uses the same rule from each raider's spawn tile. Neutral
## camps and their pieces are never targets (Jamie, 2026-12-14). Chosen when
## they climb out.
## How they act (army.gd, units with a "raid" field): walk to the target and
##   hit it; fight a soldier who hits them or comes within `notice` tiles,
##   until he dies or gets 3 tiles past their aggro range; then carry on. When
##   the target is gone they walk back to the cave and go down (removed, no
##   death, no reward). No leash: caves are solid terrain, so they can never
##   enter a cave, and only soldiers ever enter dungeons.
## Warning: status line "3 skeletons climb out of Hollow Crypt!" + horn; the
##   minimap blinks raiders. Lookouts (tech): a warning as soon as the run
##   fails and the cave blinks on the minimap during the countdown.
## Pausing stops the countdown (pausable node) and the raiders (army).

signal raid_warned(cave: Dictionary, seconds: float)
signal raid_started(cave: Dictionary, units: Array)

const DEFAULT_PATH := "res://data/raids.json"
const HOSTILE_PATH := "res://data/hostile_settlements.json"
const TILE := 16

var main: Node                  ## main.gd (messages, sounds)
## The city these raids hit (town.gd; main itself if unset).
var town
var data: Dictionary = {}
var delay := 8.0
var count := 3
var notice := 2.0
var lookouts := false           ## tech: early warning + minimap countdown marker
## Countdowns: [{"cave", "left", "level", "kinds": [unit ids], "name"}]
var pending: Array = []
## Raider unit types registered in the town army: "skeleton@2" -> def.
var raider_defs: Dictionary = {}
var started := 0                ## raids that climbed out (for tests)
var hostile: Dictionary = {}    ## data-driven northern settlement and tuning
var faction_state: Dictionary = {}


func setup(p_main: Node, path := DEFAULT_PATH) -> void:
	main = p_main
	name = "Raids"
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		data = d
		delay = float(d.get("delay", delay))
		count = int(d.get("count", count))
		notice = float(d.get("notice", notice))
	if town == null:
		town = main
	town.army.raid_notice = notice
	town.army.raid_target = pick_target_from_tile
	var hostile_data = JSON.parse_string(FileAccess.get_file_as_string(HOSTILE_PATH))
	if hostile_data is Dictionary:
		hostile = hostile_data
	faction_state = _default_faction_state()


## Status-line news, with the city's name when it is off screen. Raid news is
## important (polish D4b): it holds the status line for its full time.
func _say(text: String, seconds: float) -> void:
	if town == main:
		main.show_message(text, seconds, main.PRIO_URGENT)
	else:
		town.notify(text, seconds, main.PRIO_URGENT)


## dungeons.gd: run of world `w` ended without the boss dying.
func on_run_failed(w: Node2D) -> void:
	var units: Array = []
	for id in w.data.get("units", {}):
		var u: Dictionary = w.data.units[id]
		if u.get("static", false) or str(id) == "boss" or int(u.get("damage", 0)) <= 0:
			continue
		units.append(str(id))
	units.sort()
	if units.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:raid:%d" % [w.cave_id, w.runs])
	var kinds: Array = []
	for i in count:
		kinds.append(units[rng.randi_range(0, units.size() - 1)])
	var p := {"cave": w.cave_id, "left": delay, "level": w.level, "kinds": kinds, "name": w.title,
		"noun": str(w.data.get("raid_noun", "raiders"))}
	pending.append(p)
	if lookouts:
		_say("Lookouts: %s stirs! Raid in %ds" % [w.title, ceili(delay)], main.NEWS_SECONDS)
		raid_warned.emit(town.caves.get_cave(w.cave_id), delay)


func _process(delta: float) -> void:
	tick(delta)


## Count down and let raids climb out (tests call this directly).
func tick(delta: float) -> void:
	for p in pending.duplicate():
		p.left -= delta
		if p.left <= 0.0:
			pending.erase(p)
			spawn(p)
	_tick_faction(delta)


## The settlement's numbers with the chosen bot level's overrides on top
## (scripts/bots.gd). "intermediate" changes nothing: it is today's game.
func _tune() -> Dictionary:
	return Bots.tune(hostile, Bots.current())


## How many raiders the last send_faction_party() actually spawned (tests read
## this, since the party can grow between a question and the answer).
var _faction_party_size_sent := 0


func _default_faction_state() -> Dictionary:
	var source: Dictionary = town.caves.raid_source if town and town.caves else {}
	return {"id": "northbarrow", "name": str(hostile.get("faction", "Ironjaw Clan")),
		"source_tile": source.get("tile", Vector2i(-1, -1)), "elapsed": 0.0,
		"next_in": float(_tune().get("first_raid", 75.0)), "stage": 0, "sent": 0}


func _faction_stage_cap() -> int:
	var tune := _tune()
	var base := int(tune.get("party_size", 2))
	var max_party := int(tune.get("maximum_party", 6))
	var party_cap := maxi(0, max_party - base)
	var interval_step := maxf(float(tune.get("interval_step", 12.0)), 1.0)
	var interval_cap := ceili(maxf(0.0, float(tune.get("interval", 120.0))
		- float(tune.get("minimum_interval", 60.0))) / interval_step)
	return mini(party_cap, interval_cap)


func _tick_faction(delta: float) -> void:
	if hostile.is_empty() or faction_state.is_empty():
		return
	# No bot / Beginner: the clan never raids, so the clock never starts.
	if not Bots.has_raids():
		return
	# The clock (first raid, growth stages, interval) starts when the city's
	# Keep/Outpost is placed: nothing to defend, nothing to raid.
	if town.territory == null or not town.territory.has_keep():
		return
	faction_state.elapsed = float(faction_state.get("elapsed", 0.0)) + delta
	var progress_every := maxf(float(_tune().get("progress_every", 240.0)), 1.0)
	var next_stage := mini(floori(float(faction_state.elapsed) / progress_every), _faction_stage_cap())
	if next_stage > int(faction_state.get("stage", 0)):
		faction_state.stage = next_stage
		var size := _faction_party_size()
		var interval := _faction_interval()
		_say("%s grows bolder: %d raiders every %ds" % [faction_state.name, size, interval], main.NEWS_SECONDS)
	faction_state.next_in = float(faction_state.get("next_in", 0.0)) - delta
	if faction_state.next_in <= 0.0:
		if not send_faction_party():
			faction_state.next_in = 15.0
		else:
			faction_state.next_in = _faction_interval()


## Walls the settlements have raised make the clan send bigger parties: one
## more raider per `built_bonus_per` wall sections standing on living camps, up
## to `built_bonus_max`. Data-driven, so a level that names nothing keeps
## today's parties and Beginner can feed the war slower than Expert.
func _built_bonus() -> int:
	var tune := _tune()
	var per := int(tune.get("built_bonus_per", 0))
	var cap := int(tune.get("built_bonus_max", 0))
	if per <= 0 or cap <= 0:
		return 0
	if town == null or town.camps == null:
		return 0
	return mini(cap, int(town.camps.wall_count()) / per)


func _faction_party_size() -> int:
	var tune := _tune()
	var bonus := _built_bonus()
	return mini(int(tune.get("maximum_party", 6)) + bonus, int(tune.get("party_size", 2))
		+ int(faction_state.get("stage", 0)) * int(tune.get("party_step", 1)) + bonus)


func _faction_interval() -> float:
	var tune := _tune()
	return maxf(float(tune.get("minimum_interval", 60.0)), float(tune.get("interval", 120.0))
		- int(faction_state.get("stage", 0)) * float(tune.get("interval_step", 12.0)))


## Land growth level of the home map (0 = the map as it is; 1 = the first
## expansion). Raids only pick a random side of the town once it has grown.
func _growth_level() -> int:
	if town == null:
		return 0
	var m = town.get("main")
	if m == null:
		return 0
	var g = m.get("growth")
	return int(g.level) if g != null else 0


## How many directions one raid may come from: 1 before the first expansion,
## then `sides` + one per `sides_every` stages + `sides_growth` per growth
## step, capped at `max_sides`. The numbers are the settlement's (data/
## hostile_settlements.json) with the level's overrides (data/bots.json); the
## code defaults are today's single side.
func _faction_sides() -> int:
	if _growth_level() < 1:
		return 1
	var tune := _tune()
	var base := maxi(1, int(tune.get("sides", 1)))
	var cap := maxi(base, int(tune.get("max_sides", base)))
	var every := maxi(1, int(tune.get("sides_every", 2)))
	var per_growth := maxi(0, int(tune.get("sides_growth", 0)))
	var more := floori(float(faction_state.get("stage", 0)) / float(every))
	more += per_growth * maxi(0, _growth_level() - 1)
	return clampi(base + more, base, cap)


## Tiles out from the built area a raid spawns on (data `raid_side_distance`).
func _side_distance() -> int:
	return maxi(1, int(_tune().get("raid_side_distance", 6)))


## The rectangle the player's buildings cover: "around the town" means around
## this, not around the whole (grown) map.
func _built_bounds() -> Rect2i:
	var all: Dictionary = town.model.get_all_buildings()
	var out := Rect2i()
	var first := true
	for id in all:
		var info: Dictionary = all[id]
		var r := Rect2i(Vector2i(info.origin), Vector2i(info.size))
		out = r if first else out.merge(r)
		first = false
	return out if not first else Rect2i(town.model.bounds.get_center(), Vector2i.ONE)


## Open ground: in bounds, walkable by the army's rules (water, rock, cave,
## objects), no terrain and no building on it (a wall is walkable but is still
## a building).
func _free_spawn_tile(c: Vector2i) -> bool:
	return town.model.in_bounds(c) and town.army.walkable(c) \
		and town.model.terrain_at(c) == "" and town.model.building_at(c) == GridModel.NO_BUILDING


## Is `c` on `side` (0 N, 1 E, 2 S, 3 W) of the built area?
func _on_side(c: Vector2i, side: int, built: Rect2i) -> bool:
	match side:
		0: return c.y < built.position.y
		1: return c.x >= built.end.x
		2: return c.y >= built.end.y
		_: return c.x < built.position.x


## Up to `n` free walkable tiles on `side` of the built area, `dist` tiles out.
## Empty when that side is blocked (water, rock, the map edge).
func side_spawn_tiles(side: int, n: int, dist: int) -> Array[Vector2i]:
	var built := _built_bounds()
	var band := Rect2i(built.position.x - dist, built.position.y - dist, built.size.x + dist * 2, dist)
	match side:
		1: band = Rect2i(built.end.x, built.position.y - dist, dist, built.size.y + dist * 2)
		2: band = Rect2i(built.position.x - dist, built.end.y, built.size.x + dist * 2, dist)
		3: band = Rect2i(built.position.x - dist, built.position.y - dist, dist, built.size.y + dist * 2)
	band = band.intersection(town.model.bounds)
	var anchors: Array[Vector2i] = []
	for y in range(band.position.y, band.end.y):
		for x in range(band.position.x, band.end.x):
			var c := Vector2i(x, y)
			if _free_spawn_tile(c):
				anchors.append(c)
	if anchors.is_empty():
		return []
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var tries := mini(6, anchors.size())
	for i in tries:
		var at: Vector2i = anchors[rng.randi_range(0, anchors.size() - 1)]
		var tiles: Array[Vector2i] = town.army.free_tiles_near(at, n, [], null, 600, true)
		var out: Array[Vector2i] = []
		for t in tiles:
			if _free_spawn_tile(t) and _on_side(t, side, built):
				out.append(t)
		if out.size() >= n or (not out.is_empty() and i == tries - 1):
			return out
	return []


## The sides this raid uses: random, and never last raid's side(s) while
## another one is free, so consecutive raids come from different directions.
func _choose_sides(n: int) -> Array:
	var want := mini(_faction_sides(), maxi(1, n))
	var last: Array = faction_state.get("last_sides", [])
	var pool: Array = [0, 1, 2, 3]
	if want < pool.size():
		var others := pool.filter(func(s): return not last.has(s))
		if others.size() >= want:
			pool = others
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var out: Array = []
	for i in want:
		var k := rng.randi_range(0, pool.size() - 1)
		out.append(pool[k])
		pool.remove_at(k)
	out.sort()
	return out


## One shared targeting rule for every raider (Jamie, 2026-12-14): the nearest
## destructible PLAYER building to `from` (the cave mouth or the spawn tile),
## centre to centre, lowest id on a tie. Walls, stone walls and gates are not
## targets (they are only hit when they block the way or shelter an archer);
## the Keep is just another building. Living neutral camps' own pieces are not
## the player's and are never picked. GridModel.NO_BUILDING when none is left.
func pick_target_from_tile(from: Vector2i) -> int:
	var origin := Vector2(from) + Vector2(0.5, 0.5)
	var all: Dictionary = town.model.get_all_buildings()
	var ids := all.keys()
	ids.sort()
	var best := GridModel.NO_BUILDING
	var best_d := INF
	for id in ids:
		if not town.building_hp.has_hp(id):
			continue
		var info: Dictionary = all[id]
		if town.catalog.get_type(str(info.type)).get("wall", false):
			continue
		if _camp_owns(info):
			continue
		var d := (Vector2(info.origin) + Vector2(info.size) / 2.0).distance_to(origin)
		if d < best_d:
			best_d = d
			best = int(id)
	return best


## True when a living neutral camp built (and still owns) this piece.
func _camp_owns(info: Dictionary) -> bool:
	if town.camps == null:
		return false
	for cell in town.model.footprint(info.origin, info.size):
		if not town.camps.camp_of_cell(cell).is_empty():
			return true
	return false


## The building a hostile-settlement party from the northern cave goes for:
## the same nearest-not-wall rule as the cave raiders, from the clan's source
## tile. Never a neutral camp (Jamie, 2026-12-14). {} when nothing is left.
func pick_faction_target() -> Dictionary:
	var id := pick_target_from_tile(Vector2i(faction_state.get("source_tile", Vector2i(-1, -1))))
	if id == GridModel.NO_BUILDING:
		return {}
	var info: Dictionary = town.model.get_building(id)
	if info.is_empty():
		return {}
	var def: Dictionary = town.catalog.get_type(str(info.type))
	return {"kind": "building", "id": id, "name": str(def.get("name", info.type)),
		"pos": Vector2(info.origin) + Vector2(info.size) / 2.0}


## The unit kinds a party of `n` raiders is made of, in order: raider `i` is
## `units[i % size]` of the settlement's data (`["orc", "orc_archer", "orc"]`:
## 1 is a warrior, 2 a warrior and an archer (Jamie, 2026-12-11: the first raid
## already has an archer), 3 two warriors and an archer). A settlement that
## names only the older single `unit` key sends that kind for every raider.
func faction_party_kinds(n: int) -> Array:
	var out: Array = []
	var mix: Array = hostile.get("units", [])
	if mix is Array and not mix.is_empty():
		for i in n:
			out.append(str(mix[i % mix.size()]))
		return out
	var single := str(hostile.get("unit", "orc"))
	for i in n:
		out.append(single)
	return out


## Send one hostile party from the northern cave. Failed or blocked routes are
## handled by army.gd and make a unit retreat rather than remain stuck.
func send_faction_party() -> bool:
	if not Bots.has_raids():
		return false
	var source: Dictionary = town.caves.raid_source
	if source.is_empty() or Vector2i(source.tile) == Vector2i(-1, -1):
		return false
	var target := pick_faction_target()
	if target.is_empty():
		return false
	var n := _faction_party_size()
	var kinds := faction_party_kinds(n)
	for kind in kinds:
		if not town.army.defs.has(str(kind)):
			return false
	# From the first land expansion on a raid can come in from any side of the
	# town instead of always from the northern cave (Jamie, 2026-12-09).
	var spots: Array = []
	var sides_used: Array = []
	if _growth_level() >= 1:
		var want: Array = _choose_sides(n)
		var dist := _side_distance()
		# Split the party evenly: each side gets n / k and the first n % k sides
		# one more, so 4 over 3 sides is 2 + 1 + 1. (A ceil share per side
		# filled the first sides and left the last one empty but recorded.)
		var k := want.size()
		for j in k:
			var share := n / k + (1 if j < n % k else 0)
			if share <= 0:
				continue
			var on_side: Array[Vector2i] = side_spawn_tiles(int(want[j]), share, dist)
			if on_side.is_empty():
				continue
			sides_used.append(int(want[j]))
			for t in on_side.slice(0, share):
				spots.append({"tile": t, "side": int(want[j])})
	if spots.is_empty():
		var tiles: Array[Vector2i] = town.army.free_tiles_near(source.tile, n, [], null, 600, true)
		if tiles.is_empty():
			return false
		for t in tiles:
			spots.append({"tile": t, "side": -1})
	var out: Array = []
	var first_target := GridModel.NO_BUILDING
	for i in mini(n, spots.size()):
		var at: Dictionary = spots[i]
		# Each raider goes for the nearest player building to its own spawn tile.
		var tgt := pick_target_from_tile(Vector2i(at.tile))
		if tgt == GridModel.NO_BUILDING:
			continue
		if first_target == GridModel.NO_BUILDING:
			first_target = tgt
		var extra := {"raid": tgt,
			"raid_home": at.tile, "raid_cave": str(source.id), "raid_state": "march",
			"raid_stuck": 0.0, "order": "raid"}
		if int(at.side) >= 0:
			extra["raid_side"] = int(at.side)
		var u: Dictionary = town.army.spawn(str(kinds[i]), at.tile, extra)
		out.append(u)
	if out.is_empty():
		return false
	var target_info: Dictionary = town.model.get_building(first_target)
	var target_name := str(town.catalog.get_type(str(target_info.get("type", ""))).get("name", "your town"))
	if not sides_used.is_empty():
		faction_state["last_sides"] = sides_used
	_faction_party_size_sent = out.size()
	faction_state.sent = int(faction_state.get("sent", 0)) + 1
	started += 1
	if town.viewed:
		main.sfx.play("raid_horn", Vector2(source.tile * 16))
	else:
		main.sfx.play("raid_horn")
	_say("%s sends %d raiders toward %s" % [faction_state.name, out.size(), target_name], main.NEWS_SECONDS)
	return true


## Nearby cave enemies become a short, visible threat when a player building
## is completed. The eight-tile radius keeps distant cave waves out of it.
func on_building_placed(id: int) -> int:
	var info: Dictionary = town.model.get_building(id)
	if info.is_empty() or str(info.type) == "camp_hall":
		return 0
	var center := (Vector2(info.origin) + Vector2(info.size) / 2.0) * TILE
	var radius := float(hostile.get("construction_threat_radius", 8.0)) * TILE
	var threats: Array = []
	for u in town.army.units:
		if u.side != "enemy" or str(u.get("cave", "")) == "" or u.has("raid") or u.has("ruin"):
			continue   # Dusk C-ruins' guards (side enemy, cave "ruin:<id>") never turn raider
		if u.pos.distance_to(center) <= radius:
			threats.append(u)
	for u in threats:
		u["raid"] = id
		u["raid_home"] = u.home
		u["raid_cave"] = u.cave
		u["raid_from_cave"] = true
		u["raid_state"] = "march"
		u["raid_stuck"] = 0.0
		u["order"] = "raid"
		u["target"] = 0
		u["repath"] = 0.0
		u.get("waypoints", []).clear()
	if not threats.is_empty():
		_say("Nearby hostiles attack your %s!" % town.catalog.get_type(str(info.type)).get("name", info.type),
			main.NEWS_SECONDS)
	return threats.size()


## Unit type id for dungeon unit `unit` at `level` (registered in the town army).
func kind_for(cave_id: String, unit: String, level: int) -> String:
	var kid := "%s@%d" % [unit, level]
	if not town.army.defs.has(kid):
		var w: Node2D = town.dungeons.world(cave_id)
		var def: Dictionary = w.scaled_def(unit, level) if w else {}
		def.erase("cave")
		def["raider"] = true
		raider_defs[kid] = def
		town.army.defs[kid] = def
	return kid


## The building raiders from `cave` go for: the shared nearest-not-wall rule
## from the cave mouth (GridModel.NO_BUILDING = none left).
func pick_target(cave: Dictionary) -> int:
	var mouth: Vector2i = town.dungeons.mouth_of(cave)
	return pick_target_from_tile(mouth)


func spawn(p: Dictionary) -> Array:
	var cave: Dictionary = town.caves.get_cave(str(p.cave))
	if cave.is_empty():
		return []
	var mouth: Vector2i = town.dungeons.mouth_of(cave)
	var tiles: Array[Vector2i] = town.army.free_tiles_near(mouth, p.kinds.size(), [], null, 600, true)
	var target := pick_target(cave)
	var out := []
	for i in mini(tiles.size(), p.kinds.size()):
		var kid := kind_for(str(p.cave), str(p.kinds[i]), int(p.level))
		var extra := {"raid": target, "raid_home": mouth,
			"raid_cave": str(p.cave), "order": "raid", "raid_state": "march" if target != 0 else "leave"}
		if cave.has("mult"):
			extra["mult"] = cave.mult   # a cave of a grown map's newer land
		var u: Dictionary = town.army.spawn(kid, tiles[i], extra)
		out.append(u)
	started += 1
	main.sfx.play("raid_horn", Vector2(mouth * 16))
	_say("%d %s climb out of %s!" % [out.size(), p.noun, p.name], main.NEWS_SECONDS)
	raid_started.emit(cave, out)
	return out


## Raiders alive in the town.
func raiders() -> Array:
	return town.army.units.filter(func(u): return u.has("raid"))


func save_state() -> Dictionary:
	return {"pending": pending.duplicate(true), "defs": raider_defs.duplicate(true), "started": started,
		"faction": faction_state.duplicate(true)}


## Put countdowns back and re-register raider stats BEFORE the army loads its
## units (a saved raider's kind must exist in the town army).
func load_state(s: Dictionary) -> void:
	pending = Array(s.get("pending", [])).duplicate(true)
	started = int(s.get("started", 0))
	raider_defs = Dictionary(s.get("defs", {})).duplicate(true)
	faction_state = _default_faction_state()
	var saved_faction: Dictionary = s.get("faction", {})
	# The name is not restored: it is the settlement data's ("Ironjaw Clan"), so
	# a save written when the clan was called something else shows the new name,
	# while its id, source and clock carry on.
	for key in ["id", "source_tile", "elapsed", "next_in", "stage", "sent", "last_sides"]:
		if saved_faction.has(key):
			faction_state[key] = saved_faction[key]
	faction_state.elapsed = maxf(0.0, float(faction_state.elapsed))
	faction_state.next_in = maxf(0.0, float(faction_state.next_in))
	faction_state.stage = clampi(int(faction_state.stage), 0, _faction_stage_cap())
	faction_state.sent = maxi(0, int(faction_state.sent))
	for kid in raider_defs:
		town.army.defs[kid] = raider_defs[kid]
