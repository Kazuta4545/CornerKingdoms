extends "res://tests/test_base.gd"
## Walls: a soldier must never get stuck because an order, a re-route or a save
## caught it half-way on or off a wall. It must be able to pass another soldier
## along the top, and only ONE soldier may stop on a wall section (also after a
## group order, a queued order, an attack and a save/load).
##   godot --headless --path . -s res://tests/test_wall_stuck.gd

const PATH := "user://test_wall_stuck.cfg"
const LEN := 6


func new_main() -> Node:
	var main: Node = await super()
	main.army.animate = false
	main.caves.set_process(false)
	return main


## Open ground for a wall line: `LEN` tiles plus a free margin, inside the
## influence and with walkable ground around every tile.
func find_line(main: Node, margin := 2) -> Vector2i:
	for y in range(6, main.model.height - 8):
		for x in range(8, main.model.width - 12):
			var s := Vector2i(x, y)
			var ok := true
			for dx in range(-1, LEN + 1):
				for dy in range(-margin, margin + 1):
					var c := s + Vector2i(dx, dy)
					if not main.territory.cells().has(c) or not main.model.is_free(c) or not main.army.walkable(c):
						ok = false
						break
				if not ok:
					break
			if ok:
				return s
	return Vector2i(-1, -1)


func walk(army, seconds: float) -> void:
	for _i in int(seconds * 20):
		army.step(0.05)


func state(army, u: Dictionary) -> String:
	var c: Vector2i = army.tile_of(u)
	return "tile=%s wall=%s elevated=%s goal=%s order=%s path=%d" % [c, army.wall_at(c), u.elevated, u.goal, u.order, u.path.size()]


## Step until the unit has crossed into the next tile but has not "arrived":
## `elevated` and the tile under it then disagree (the stuck window).
func step_until_mismatch(army, u: Dictionary) -> bool:
	for _i in 400:
		army.step(0.05)
		if army.wall_at(army.tile_of(u)) != bool(u.elevated):
			return true
	return false


## Two soldiers resting on one wall section is the bug this file exists for.
func resting_share_a_tile(army) -> String:
	var seen := {}
	for u in army.units:
		if not u.get("elevated", false) or army.is_moving(u):
			continue
		var c: Vector2i = army.tile_of(u)
		if seen.has(c):
			return "units %d and %d both rest on %s" % [seen[c], u.uid, c]
		seen[c] = u.uid
	return ""


func _initialize() -> void:
	SettingsStore.default_path = PATH
	var main: Node = await new_main()
	var economy: Economy = main.economy
	var army = main.army
	economy.resources.stock["wood"] = 500.0
	check(economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18)) == "", "place Keep")
	var s := find_line(main)
	check(s != Vector2i(-1, -1), "found open ground for a wall line")
	if s == Vector2i(-1, -1):
		finish("wall stuck tests")
		return
	var wall: Dictionary = main.catalog.get_type("wall")
	for dx in LEN:
		check(economy.try_place(wall, s + Vector2i(dx, 0)) == "", "wall %d" % dx)

	# --- A: a new order while climbing UP (bug 1) --------------------------
	print("--- A: new order while climbing UP")
	var a: Dictionary = army.spawn("ranged", s + Vector2i(0, 1))
	army._order_wall_move([a], s)
	check(step_until_mismatch(army, a), "caught the archer halfway up")
	print("   halfway: ", state(army, a))
	army._order_wall_move([a], s + Vector2i(4, 0))
	walk(army, 15.0)
	print("   after wall order: ", state(army, a))
	check(a.elevated and army.tile_of(a) == s + Vector2i(4, 0), "A1 reaches the new wall section")
	army.order_move([a], s + Vector2i(4, 2))
	walk(army, 15.0)
	print("   after ground order: ", state(army, a))
	check(not a.elevated and army.tile_of(a) == s + Vector2i(4, 2), "A2 can still come down")
	army.kill(a)

	# --- B: a new order while climbing DOWN (bug 1) ------------------------
	print("--- B: new order while climbing DOWN")
	var b: Dictionary = army.spawn("ranged", s + Vector2i(0, 1))
	army._order_wall_move([b], s)
	walk(army, 5.0)
	check(b.elevated and army.tile_of(b) == s, "archer is up")
	army.order_move([b], s + Vector2i(0, 2))
	check(step_until_mismatch(army, b), "caught the archer halfway down")
	print("   halfway: ", state(army, b))
	army.order_move([b], s + Vector2i(3, 2))
	walk(army, 15.0)
	print("   after ground order: ", state(army, b))
	check(not b.elevated and army.tile_of(b) == s + Vector2i(3, 2), "B1 reaches the ground tile")
	army._order_wall_move([b], s + Vector2i(2, 0))
	walk(army, 15.0)
	print("   after wall order: ", state(army, b))
	check(b.elevated and army.tile_of(b) == s + Vector2i(2, 0), "B2 can still climb")
	army.kill(b)

	# --- C: control, order while settled ----------------------------------
	print("--- C: control, order given when settled")
	var c: Dictionary = army.spawn("ranged", s + Vector2i(0, 1))
	army._order_wall_move([c], s)
	walk(army, 5.0)
	army._order_wall_move([c], s + Vector2i(5, 0))
	walk(army, 15.0)
	print("   ", state(army, c))
	check(c.elevated and army.tile_of(c) == s + Vector2i(5, 0), "C walks the whole wall")
	army.kill(c)

	# --- D: walk past a soldier standing on the wall (bug 2) --------------
	print("--- D: another archer standing on the wall, open ground beside it")
	var holder: Dictionary = army.spawn("ranged", s + Vector2i(2, 1))
	army._order_wall_move([holder], s + Vector2i(2, 0))
	walk(army, 5.0)
	var m: Dictionary = army.spawn("ranged", s + Vector2i(0, 1))
	army._order_wall_move([m], s)
	walk(army, 5.0)
	army._order_wall_move([m], s + Vector2i(4, 0))
	var went_down := false
	for _i in 300:
		army.step(0.05)
		if not m.elevated:
			went_down = true
	print("   ", state(army, m), " climbed down on the way=", went_down)
	check(m.elevated and army.tile_of(m) == s + Vector2i(4, 0), "D gets past a standing archer")
	check(not went_down, "D passes along the top, without climbing down")
	army.kill(m)
	army.kill(holder)

	# --- E: a squad of three along the wall (bug 2) -----------------------
	print("--- E: squad of three moved along the wall")
	var squad := []
	for i in 3:
		var u: Dictionary = army.spawn("ranged", s + Vector2i(i, 1))
		army._order_wall_move([u], s + Vector2i(i, 0))
		walk(army, 5.0)
		squad.append(u)
	var res: String = army._order_wall_move(squad, s + Vector2i(5, 0))
	var downs := 0
	var was := squad.map(func(u): return true)
	for _i in 300:
		army.step(0.05)
		for i in 3:
			if was[i] and not squad[i].elevated:
				downs += 1
			was[i] = bool(squad[i].elevated)
	print("   order result=", res, " climb-downs=", downs)
	for u in squad:
		print("   ", state(army, u))
	check(squad.all(func(u): return u.elevated and army.wall_at(army.tile_of(u))), "E all three stay on the wall")
	check(downs == 0, "E nobody climbs down to get out of the way (%d)" % downs)
	check(resting_share_a_tile(army) == "", "E one section each (%s)" % resting_share_a_tile(army))
	var e_tiles := squad.map(func(u): return army.tile_of(u))
	check(e_tiles[0] != e_tiles[1] and e_tiles[1] != e_tiles[2] and e_tiles[0] != e_tiles[2],
		"E three different sections %s" % str(e_tiles))

	# --- F: a save made mid-climb loads into a soldier that can move ------
	print("--- F: save while half-way up, then load")
	for u in squad:
		army.kill(u)
	var f: Dictionary = army.spawn("ranged", s + Vector2i(0, 1))
	army._order_wall_move([f], s)
	check(step_until_mismatch(army, f), "F caught halfway up")
	var saved: Dictionary = army.save_state()
	var fuid: int = f.uid
	army.load_state(saved)
	f = army.get_unit(fuid)
	print("   loaded: ", state(army, f))
	army._order_wall_move([f], s + Vector2i(3, 0))
	walk(army, 15.0)
	print("   after order: ", state(army, f))
	check(f.elevated and army.wall_at(army.tile_of(f)) and army.tile_of(f) != s,
		"F a mid-climb save still moves along the wall (%s)" % str(army.tile_of(f)))
	army.kill(f)

	# --- G: units already stuck by an old save, both mismatches ----------
	print("--- G: old saves that left the flag and the tile disagreeing")
	var g1: Dictionary = army.spawn("ranged", s + Vector2i(1, 1))
	g1.pos = army.position_at(s + Vector2i(1, 0), false)   # on a wall, flag says ground
	g1.elevated = false
	g1.goal = army.tile_of(g1)
	army._order_wall_move([g1], s + Vector2i(4, 0))
	walk(army, 15.0)
	print("   up-mismatch: ", state(army, g1))
	check(g1.elevated and army.tile_of(g1) == s + Vector2i(4, 0), "G1 a wall tile with the flag off can move again")
	army.kill(g1)
	var g2: Dictionary = army.spawn("ranged", s + Vector2i(2, 2))
	g2.elevated = true                                     # on the ground, flag says wall
	g2.goal = army.tile_of(g2)
	army.order_move([g2], s + Vector2i(5, 2))
	walk(army, 15.0)
	print("   down-mismatch: ", state(army, g2))
	check(not g2.elevated and army.tile_of(g2) == s + Vector2i(5, 2), "G2 a ground tile with the flag on can move again")
	army.kill(g2)

	# --- H: a wall with no free ground on either side ---------------------
	print("--- H: no free ground either side, a soldier in the middle")
	var hs := s
	for dx in LEN:
		economy.try_place(wall, hs + Vector2i(dx, 0))
	for dx in range(-1, LEN + 1):
		economy.try_place(wall, hs + Vector2i(dx, -1))
		economy.try_place(wall, hs + Vector2i(dx, 1))
	var blocked_ok := true
	for dx in range(0, LEN):
		if main.army.walkable(hs + Vector2i(dx, -1)) or main.army.walkable(hs + Vector2i(dx, 1)):
			blocked_ok = false
	check(blocked_ok, "H the ground above and below the wall is solid")
	var hu: Dictionary = army.spawn("ranged", hs + Vector2i(2, 0), {"elevated": true})
	hu.pos = army.position_at(hs + Vector2i(2, 0), true)
	hu.goal = hs + Vector2i(2, 0)
	var hres: String = army._order_wall_move([hu], hs + Vector2i(5, 0))
	walk(army, 15.0)
	print("   order=", hres, " ", state(army, hu))
	check(hu.elevated and army.tile_of(hu) != hs + Vector2i(2, 0), "H walks along a wall nobody can step off")
	army.kill(hu)

	# --- I: only one soldier may STOP on a section ------------------------
	print("--- I: two orders for one section, then a save/load")
	var i1: Dictionary = army.spawn("ranged", s + Vector2i(1, 1))
	army._order_wall_move([i1], s + Vector2i(1, 0))
	walk(army, 5.0)
	var i2: Dictionary = army.spawn("ranged", s + Vector2i(3, 1))
	army._order_wall_move([i2], s + Vector2i(3, 0))
	walk(army, 5.0)
	var target: Vector2i = s + Vector2i(3, 0)
	army._set_goal(i1, target, true)
	army._set_goal(i2, target, true)
	walk(army, 10.0)
	var i_tiles := [army.tile_of(i1), army.tile_of(i2)]
	print("   ", state(army, i1))
	print("   ", state(army, i2))
	check(i_tiles[0] != i_tiles[1], "I they do not both rest on one section %s" % str(i_tiles))
	check(resting_share_a_tile(army) == "", "I no shared resting section (%s)" % resting_share_a_tile(army))
	var saved2: Dictionary = army.save_state()
	army.load_state(saved2)
	walk(army, 5.0)
	check(resting_share_a_tile(army) == "", "I still one section each after a save/load (%s)" % resting_share_a_tile(army))
	army.kill(i1)
	army.kill(i2)

	main.free()
	finish("wall stuck tests")
