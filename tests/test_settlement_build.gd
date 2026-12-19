extends "res://tests/test_base.gd"
## Stage 1 of docs/SETTLEMENTS_PLAN.md: a settlement remembers what it built and
## when it builds next, across save/load. Run:
##   godot --headless --path . -s res://tests/test_settlement_build.gd

const PATH := "user://test_settlement_build.cfg"
const Village := preload("res://scripts/village.gd")


func _initialize() -> void:
	SettingsStore.default_path = PATH
	Village.forced = 1
	var main: Node = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	main.raids.set_process(false)
	var camps = main.towns[0].camps
	check(camps != null, "the home town has camps")
	check(camps.camps.size() > 0, "there is at least one camp (%d)" % camps.camps.size())
	var c: Dictionary = camps.camps[0]
	check(c.has("built") and c.built is Array and c.built.is_empty(),
		"a fresh camp has built == [] (%s)" % str(c.get("built")))
	check(c.has("build_at") and float(c.build_at) > 0.0,
		"and a build clock (%s)" % str(c.get("build_at")))
	c.built.append({"type": "wall", "cell": c.origin + Vector2i(2, 0)})
	c.build_at = 12.5
	var saved: Array = camps.save_state()
	camps.load_state(saved)
	var back: Dictionary = camps.get_camp(str(c.id))
	check(back.built.size() == 1 and str(back.built[0].type) == "wall",
		"a built entry survives save/load (%s)" % str(back.get("built")))
	check(is_equal_approx(float(back.build_at), 12.5),
		"the build clock survives (%s)" % str(back.get("build_at")))
	var old: Array = saved.duplicate(true)
	for e in old:
		e.erase("built")
		e.erase("build_at")
	camps.load_state(old)
	var older: Dictionary = camps.get_camp(str(c.id))
	check(older.built is Array and older.built.is_empty(), "an old save loads with built == []")
	check(float(older.build_at) > 0.0, "and a fresh build clock (%s)" % str(older.get("build_at")))
	var b: float = Bots.build_every("beginner")
	var m: float = Bots.build_every("intermediate")
	var e: float = Bots.build_every("expert")
	check(b > m and m > e, "the build clock is a ladder: beginner %ss, intermediate %ss, expert %ss" % [b, m, e])
	check(Bots.max_buildings("beginner") < Bots.max_buildings("intermediate")
		and Bots.max_buildings("intermediate") < Bots.max_buildings("expert"),
		"so is the cap: %d / %d / %d" % [Bots.max_buildings("beginner"),
			Bots.max_buildings("intermediate"), Bots.max_buildings("expert")])

	# --- stage 2: the camp walls itself in ---
	var model = main.towns[0].model
	var c2: Dictionary = camps.camps[0]
	c2.built.clear()
	c2.build_at = 1.0
	var every: float = Bots.build_every()
	camps.tick(every + 1.0)
	check(c2.built.size() == 1, "one build tick puts up one building (%d)" % c2.built.size())
	var first: Dictionary = c2.built[0] if c2.built.size() > 0 else {}
	check(str(first.get("type", "")) == "wall", "the first thing a camp builds is a wall (%s)" % str(first.get("type")))
	check(model.building_at(first.get("cell", Vector2i.ZERO)) > 0,
		"and the wall is on the map at %s" % str(first.get("cell")))
	check(camps.land_cells(c2.center).has(first.get("cell", Vector2i.ZERO)), "on the camp's own land")
	check(float(c2.build_at) > 0.0, "the build clock resets (%s s)" % str(c2.build_at))
	# --- a living camp's wall: Demolish removes it with no refund (Jamie,
	# 2026-12-19; until then D2 refused it) and the camp forgets the piece ---
	var wall_cell := Vector2i(first.get("cell", Vector2i.ZERO))
	var wood_before: float = float(main.economy.resources.stock.get("wood", 0.0))
	check(main.economy.camp_wall.is_valid() and main.economy.camp_forget.is_valid(),
		"the economy asks the camps before a demolition")
	var reason: String = main.economy.try_remove(wall_cell)
	check(reason == "", "demolishing a living camp's wall works ('%s')" % reason)
	check(model.building_at(wall_cell) == GridModel.NO_BUILDING,
		"the camp's wall at %s is gone" % str(wall_cell))
	check(is_equal_approx(float(main.economy.resources.stock.get("wood", 0.0)), wood_before),
		"and nothing is paid back (%.1f -> %.1f)" % [wood_before, float(main.economy.resources.stock.get("wood", 0.0))])
	check(c2.built.is_empty(), "the camp forgets the piece (%d left)" % c2.built.size())
	# walls stop at the plan's count, then come farm, woodcutter, quarry
	var plan_walls := int(camps.plan().get("walls", 6))
	for k in plan_walls - c2.built.size():
		camps.tick(every + 1.0)
	var walls := 0
	for bb in c2.built:
		if str(bb.type) == "wall":
			walls += 1
	check(walls == plan_walls, "it walls its base first (%d of %d)" % [walls, plan_walls])
	# connected run: every wall after the first shares an edge with the one before
	var prev: Dictionary = {}
	var loose := 0
	for w in c2.built:
		if str(w.type) != "wall":
			continue
		if not prev.is_empty():
			var gap: Vector2i = Vector2i(w.cell) - Vector2i(prev.cell)
			if absi(gap.x) + absi(gap.y) != 1:
				loose += 1
		prev = w
	check(loose == 0, "the walls form one connected run (%d loose pieces)" % loose)
	# --- stage 3: supply after the walls ---
	var order: Array = camps.plan().get("order", [])
	for k in order.size():
		camps.tick(every + 1.0)
		var got := str(c2.built[-1].type)
		check(got == str(order[k]), "build %d after the walls is a %s (%s)" % [k + 1, order[k], got])
		check(model.building_at(Vector2i(c2.built[-1].cell)) > 0, "and it is on the map")
		check(camps.land_cells(c2.center).has(Vector2i(c2.built[-1].cell)), "on the camp's own land")
	for k in int(Bots.max_buildings()) + 6:
		camps.tick(every + 1.0)
	check(c2.built.size() <= int(Bots.max_buildings()),
		"it stops at the level's cap (%d built, cap %d)" % [c2.built.size(), Bots.max_buildings()])
	check(c2.built.size() > walls, "and it built its supply before the cap (%d pieces)" % c2.built.size())
	camps.load_state(camps.save_state())
	var after: Dictionary = camps.get_camp(str(c2.id))
	check(after.built.size() == c2.built.size(), "the walls it built survive save/load (%d)" % after.built.size())
	after.won = true
	var kept: int = after.built.size()
	after.build_at = 1.0
	camps.tick(every + 1.0)
	check(after.built.size() == kept, "a won camp builds nothing more (%d)" % after.built.size())
	main.free()
	# --- stage 6a (docs/SETTLEMENTS_PLAN.md): the plan's "Done when", proved --
	await _test_maps()
	await _test_ladder()
	await _test_save_load()
	await _test_capture()
	Village.forced = -1
	Bots.level = "intermediate"
	finish("settlement build (stages 1-6a)")


# --- Stage 6a: the plan's "Done when" end to end on the three New game maps ------

const MAPS := ["meadow", "glacier_teeth", "ashfall_caldera"]
const LEVELS := ["beginner", "intermediate", "expert"]
const DT := 1.0   ## s fed to camps.tick() per step (the camp's clock is per check)

var m: Node


## A fresh village game on `map_id` with `level` in force, its camps back at
## t = 0: nothing built, a full build clock (main._ready applies the settings'
## level, so the level is set again here, as a New game would).
func boot(map_id: String, level: String) -> Node:
	MapCatalog.pending_new = map_id
	var node: Node = await new_main()
	node.army.animate = false
	node.caves.set_process(false)
	node.dungeons.set_process(false)
	node.raids.set_process(false)
	Bots.level = level
	for c in node.towns[0].camps.camps:
		c.built.clear()
		c.build_at = Bots.build_every(level)
	return node


## Feeds the camps' own clock (camps.tick, what the game calls) `DT` at a time
## until `c` holds `want` pieces or `limit` s have gone by; returns the seconds
## fed. One piece per check, exactly as in play.
func advance(camps: Node2D, c: Dictionary, want: int, limit: float) -> float:
	var t := 0.0
	while t < limit and c.get("built", []).size() < want:
		camps.tick(DT)
		t += DT
	return t


## (a) Each New game map, Intermediate: the first camp walls itself over the
## first few minutes — its first wall inside 150 s, its 6 walls by 15:00 — every
## piece on its own ring, in bounds, on a free cell.
func _test_maps() -> void:
	for id in MAPS:
		m = await boot(id, "intermediate")
		var camps: Node2D = m.towns[0].camps
		var model = m.towns[0].model
		check(camps.camps.size() > 0, "%s: the map has a camp to grow" % id)
		if camps.camps.is_empty():
			m.free()
			continue
		var c: Dictionary = camps.camps[0]
		var t := advance(camps, c, 1, 300.0)
		var first_at := t
		var first: Dictionary = c.built[0] if not c.built.is_empty() else {}
		check(not first.is_empty() and str(first.get("type", "")) == "wall",
			"%s: the first thing it builds is a wall (%s)" % [id, str(first.get("type", ""))])
		check(t > 0.0 and t <= 150.0, "%s: and it stands at %.0f s, inside 150 s" % [id, t])
		t += advance(camps, c, 999, 900.0 - t)
		var walls := 0
		for p in c.built:
			if str(p.get("type", "")) == "wall":
				walls += 1
		check(walls == 6 and t <= 900.0, "%s: all 6 walls stand by %.0f s (15:00)" % [id, t])
		var land: Array = camps.land_cells(c.center)
		var off := 0
		var gone := 0
		var twice := 0
		var cells := {}
		for p in c.built:
			var cell := Vector2i(p.get("cell", Vector2i(-1, -1)))
			if not model.in_bounds(cell) or not land.has(cell):
				off += 1
			if model.building_at(cell) == GridModel.NO_BUILDING:
				gone += 1
			if cells.has(cell):
				twice += 1
			cells[cell] = true
		check(off == 0, "%s: every piece is in bounds and on the camp's own ring (%d off)" % [id, off])
		check(gone == 0, "%s: every piece stands on the map (%d gone)" % [id, gone])
		check(twice == 0, "%s: one piece per free cell, nothing built twice (%d)" % [id, twice])
		print("A %s: first wall %.0f s, %d walls by %.0f s, %d pieces, centre %s"
			% [id, first_at, walls, t, c.built.size(), str(c.center)])
		m.free()


## (b) The ladder as behaviour: the same 20 minutes at each level on one map,
## and each level stops at its own cap. (c) The raiders raids.gd would send with
## no walls and with the walls the camp built: the bonus follows
## `built_bonus_per` / `built_bonus_max`.
func _test_ladder() -> void:
	var pieces := {}
	var caps := {}
	var walls := {}
	for level in LEVELS:
		m = await boot("meadow", level)
		var camps: Node2D = m.towns[0].camps
		var c: Dictionary = camps.camps[0]
		advance(camps, c, 99999, 1200.0)
		pieces[level] = c.built.size()
		advance(camps, c, Bots.max_buildings(level), 3000.0)
		caps[level] = c.built.size()
		walls[level] = c.built.filter(func(p): return str(p.get("type", "")) == "wall").size()
		print("B %s: %d pieces in 20:00, %d at its cap of %d (%d walls, %.0f s each)"
			% [level, pieces[level], caps[level], Bots.max_buildings(level),
				walls[level], Bots.build_every(level)])
		# (c) The party the clan would send: with no walls of its own, then with
		# the walls this camp built. Other camps' pieces are cleared first so the
		# count is this camp's alone.
		for other in camps.camps:
			if other.id != c.id:
				other.built.clear()
		var kept: Array = c.built.duplicate(true)
		c.built.clear()
		var none: int = m.raids._faction_party_size()
		c.built = kept
		var walled: int = m.raids._faction_party_size()
		var tune: Dictionary = m.raids._tune()
		var per := maxi(1, int(tune.get("built_bonus_per", 0)))
		var cap := int(tune.get("built_bonus_max", 0))
		var want := mini(cap, int(walls[level]) / per)
		check(walled - none == want and walled > none,
			"%s: its %d walls put +%d raiders in the party (%d -> %d; per %d, cap %d)"
			% [level, walls[level], want, none, walled, per, cap])
		for i in 24:
			c.built.append({"type": "wall", "cell": c.origin + Vector2i(i % 6, 8 + i / 6)})
		var many: int = m.raids._faction_party_size()
		check(many - none == cap, "%s: 30 walls still add only its cap (+%d, party %d)"
			% [level, cap, many])
		m.free()
	check(int(pieces.beginner) < int(pieces.intermediate) and int(pieces.intermediate) < int(pieces.expert),
		"20 minutes on meadow: beginner %d < intermediate %d < expert %d pieces"
		% [pieces.beginner, pieces.intermediate, pieces.expert])
	check(int(pieces.expert) >= 2 * int(pieces.beginner),
		"expert builds at least twice beginner's base in the same time (%d vs %d)"
		% [pieces.expert, pieces.beginner])
	for level in LEVELS:
		check(int(caps[level]) == Bots.max_buildings(level),
			"%s stops at its own max_buildings (%d of %d)"
			% [level, caps[level], Bots.max_buildings(level)])


## (d) A grown base survives save and load: same types and cells, and the next
## build carries on from the saved clock instead of restarting.
func _test_save_load() -> void:
	m = await boot("meadow", "intermediate")
	var camps: Node2D = m.towns[0].camps
	var model = m.towns[0].model
	var c: Dictionary = camps.camps[0]
	advance(camps, c, 4, 2000.0)
	check(c.built.size() >= 4, "a base of %d pieces to save" % c.built.size())
	advance(camps, c, 9999, 60.0)
	var clock := float(c.build_at)
	var pieces: Array = c.built.duplicate(true)
	check(clock > 0.0 and clock < Bots.build_every(),
		"the camp is %.0f s into its next build, short of %.0f" % [clock, Bots.build_every()])
	camps.load_state(camps.save_state())
	var back: Dictionary = camps.get_camp(str(c.id))
	check(back.built.size() == pieces.size(), "the %d pieces come back (%d)" % [pieces.size(), back.built.size()])
	var same := 0
	var standing := 0
	for p in pieces:
		for q in back.get("built", []):
			if Vector2i(q.cell) == Vector2i(p.cell) and str(q.type) == str(p.type):
				same += 1
		if model.building_at(Vector2i(p.cell)) != GridModel.NO_BUILDING:
			standing += 1
	check(same == pieces.size(), "each piece is back with its own type and cell (%d of %d)" % [same, pieces.size()])
	check(standing == pieces.size(), "and still stands on the map (%d of %d)" % [standing, pieces.size()])
	check(is_equal_approx(float(back.build_at), clock),
		"its build clock carried on (%s s, not a fresh %.0f)" % [str(back.get("build_at")), Bots.build_every()])
	var t := advance(camps, back, pieces.size() + 1, 400.0)
	check(back.built.size() == pieces.size() + 1 and absf(t - clock) <= 2.0,
		"the next piece comes %.0f s later, the saved clock and not a whole %.0f s"
		% [t, Bots.build_every()])
	m.free()


## (e) Beating the grown camp with player soldiers leaves every piece standing
## as the player's (stage 5's rule).
func _test_capture() -> void:
	m = await boot("meadow", "intermediate")
	var camps: Node2D = m.towns[0].camps
	var c: Dictionary = camps.camps[0]
	advance(camps, c, 6, 3000.0)
	var pieces: Array = c.built.duplicate(true)
	check(pieces.size() >= 4, "a grown camp to take (%d pieces)" % pieces.size())
	var ids := piece_ids(pieces)
	var claimed := 0
	for p in pieces:
		if camps.wall_at(Vector2i(p.cell)):
			claimed += 1
	check(claimed == pieces.size(), "while the camp lives every piece is its own (%d of %d)"
		% [claimed, pieces.size()])
	kill_guards(c)
	check(c.won, "all 6 guards fall to player soldiers: the camp is won")
	var kept := 0
	for p in pieces:
		if same_piece(p, ids):
			kept += 1
	check(kept == pieces.size(), "every piece still stands at its cell, same type (%d of %d)"
		% [kept, pieces.size()])
	check(unclaimed(pieces) == pieces.size(), "the base is the player's: no camp claims it (%d of %d)"
		% [unclaimed(pieces), pieces.size()])
	check(removable(pieces) == pieces.size(), "the player may demolish every piece (%d of %d)"
		% [removable(pieces), pieces.size()])
	m.free()


# --- Stage 6a helpers (the same rules test_neutral_camps uses for stage 5) --------

func soldier_at(tile: Vector2i) -> Dictionary:
	return m.army.spawn("melee", tile)


## Kill every guard of `c` with one player soldier's blows.
func kill_guards(c: Dictionary) -> void:
	var camps: Node2D = m.towns[0].camps
	var gs: Array = camps.guards(c).duplicate()
	var s := soldier_at(Vector2i(c.center + Vector2(camps.ring() + 6, 0)))
	for g in gs:
		m.army.damage(g, 99999, s)


## Pieces of `c`: {cell: building id} as they stand now.
func piece_ids(pieces: Array) -> Dictionary:
	var out := {}
	for p in pieces:
		out[Vector2i(p.cell)] = m.towns[0].model.building_at(Vector2i(p.cell))
	return out


## The same piece, same type, at the same cell.
func same_piece(p: Dictionary, ids: Dictionary) -> bool:
	var cell := Vector2i(p.cell)
	var model = m.towns[0].model
	var id: int = model.building_at(cell)
	return id != GridModel.NO_BUILDING and id == int(ids.get(cell, GridModel.NO_BUILDING)) \
		and str(model.get_building(id).get("type", "")) == str(p.type)


## How many of `pieces` no camp claims any more.
func unclaimed(pieces: Array) -> int:
	var camps: Node2D = m.towns[0].camps
	var n := 0
	for p in pieces:
		var cell := Vector2i(p.cell)
		if not camps.wall_at(cell) and camps.camp_of_cell(cell).is_empty():
			n += 1
	return n


## How many of `pieces` the player may demolish.
func removable(pieces: Array) -> int:
	var n := 0
	for p in pieces:
		if m.economy.check_remove(Vector2i(p.cell)) == "":
			n += 1
	return n
