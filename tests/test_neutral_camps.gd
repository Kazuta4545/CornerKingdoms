extends "res://tests/test_base.gd"
## Village mode, part 4 (Villages chat): neutral camps. Seeded placement on
## all 20 maps, 3 + 3 guards patrolling the ring, no building on camp land,
## hostile when hit or entered, calm again later, joining you when beaten,
## difficulty scaling, and that nobody else attacks calm guards.
##   godot --headless --path . -s res://tests/test_neutral_camps.gd

const PATH := "user://test_neutral_camps.cfg"
const Village := preload("res://scripts/village.gd")
const TILE := 16

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	await _test_off()
	Village.forced = 1
	await _test_all_maps()
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.army.animate = false
	_test_guards()
	_test_patrol()
	await _test_inspect()
	_test_build_rules()
	_test_entry_and_calm()
	_test_hit()
	_test_scaling()
	_test_win()
	await _test_save_won()
	main.free()
	await _test_save_hostile_and_upgrade()
	main = null
	await _test_handover_win()
	await _test_handover_wolf()
	await _test_handover_overrun()
	await _test_handover_old_states()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("neutral camp tests")


func camps() -> Node2D:
	return main.town.camps


func first() -> Dictionary:
	return camps().camps[0]


func run(seconds: float, dt := 0.1) -> void:
	var n := int(seconds / dt)
	for i in n:
		main.army.step(dt)
		camps().tick(dt)


func _test_off() -> void:
	var m: Node = await new_main()
	check(m.towns[0].camps == null and m.army.units.filter(func(u): return u.has("camp")).is_empty(),
		"old-suite game: no camps, no guards")
	check(m.territory.foreign.is_empty(), "old-suite game: no camp land")
	m.free()


func _test_all_maps() -> void:
	var counts := {}
	var rules_ok := true
	var same := true
	for id in MapCatalog.ids():
		MapCatalog.pending_new = id
		var m: Node = await new_main()
		var cs: Node2D = m.towns[0].camps
		counts[id] = cs.camps.size()
		var st: Array = m.map_data.get("start_camera_tile", [24, 20])
		var start := Vector2(int(st[0]), int(st[1])) + Vector2(0.5, 0.5)
		for c in cs.camps:
			if c.center.distance_to(start) < 14.0:
				rules_ok = false
				print("  %s: camp too close to the start" % id)
			for cave in m.caves.caves:
				if c.center.distance_to(cave.center) < cs.ring() + cave.leash_radius + 3.0:
					rules_ok = false
					print("  %s: camp too close to cave %s" % [id, cave.id])
			for cell in m.model.footprint(c.origin, Vector2i(2, 2)):
				if m.model.terrain_at(cell) != "camp":
					rules_ok = false
			if cs.guards(c).size() != 6:
				rules_ok = false
				print("  %s: %d guards" % [id, cs.guards(c).size()])
		var origins: Array = cs.camps.map(func(c): return c.origin)
		m.free()
		if id == "meadow" or id == "glacier_teeth":
			var m2: Node = await new_main_on(id)
			if m2.towns[0].camps.camps.map(func(c): return c.origin) != origins:
				same = false
			m2.free()
	print("  camps per map: ", counts)
	check(counts.values().all(func(n): return n >= 1 and n <= 2), "every one of the 20 maps gets 1-2 camps")
	check(rules_ok, "camps keep 14 tiles from the start and clear of caves; hall is camp terrain; 6 guards each")
	check(same, "the same map always gets the same camps (seeded)")


func new_main_on(id: String) -> Node:
	MapCatalog.pending_new = id
	return await new_main()


func _test_guards() -> void:
	var c := first()
	var g: Array = camps().guards(c)
	check(g.filter(func(u): return u.kind == "camp_melee").size() == 3 and g.filter(func(u): return u.kind == "camp_ranged").size() == 3,
		"3 melee + 3 ranged guards")
	check(g.all(func(u): return u.side == "neutral" and u.cave == "camp:" + c.id and not u.patrol.is_empty()),
		"guards are neutral, leashed to the camp and have a patrol")
	check(main.territory.foreign.size() == camps().camps.size(), "camp land is known to the territory")


## Dusk A-select: a click on the camp hall inspects the camp (name, guards left).
func _test_inspect() -> void:
	var c := first()
	var ins = main.view.get("inspect")
	check(ins != null, "the view has the click inspector (scripts/inspect.gd)")
	if ins == null:
		return
	main.toolbar.deselect()
	main.armies.clear_selection()
	main.camera.jump_to(Vector2(c.origin * TILE) + Vector2(16, 16))
	await frames(2)
	var p: Vector2 = Vector2(c.origin * TILE) + Vector2(16, 16)
	click(MOUSE_BUTTON_LEFT, scr(p))
	await frames(2)
	check(ins.kind == "camp" and str(ins.camp_id) == str(c.id), "a click on the camp hall inspects the camp (%s)" % str(ins.kind))
	var info: Dictionary = ins.info()
	check(str(info.get("title", "")) == str(c.name) and str(info.get("line", "")) == "%d guards left" % camps().guards(c).size(),
		"the camp's name and guards left (%s / %s)" % [str(info.get("title", "")), str(info.get("line", ""))])
	check(main.army.selected_units().is_empty() and not c.hostile, "inspecting a camp selects nothing and does not make it hostile")
	ins.clear()


func _test_patrol() -> void:
	var c := first()
	var g: Array = camps().guards(c)
	var wps := {}
	var walked_before: float = g.map(func(u): return u.walked).reduce(func(a, b): return a + b, 0.0)
	var inside := true
	for i in 300:
		main.army.step(0.1)
		camps().tick(0.1)
		for u in g:
			wps[[u.uid, u.wp]] = true
			if u.pos.distance_to(c.center * TILE) > (camps().ring() + 1.6) * TILE:
				inside = false
	var walked: float = g.map(func(u): return u.walked).reduce(func(a, b): return a + b, 0.0)
	check(walked - walked_before > 6 * 3 * TILE, "guards walk (patrol) when calm")
	check(wps.size() >= 6 * 3, "each guard moves on through several waypoints")
	check(inside, "they stay round their ring")
	check(not c.hostile, "the camp stays calm on its own")


func _test_build_rules() -> void:
	var c := first()
	main.territory.bonus = 99.0
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.add(r, 90)
	var house: Dictionary = main.catalog.get_type("house")
	var keep: Dictionary = main.catalog.get_type("keep")
	var near := Vector2i(c.center) + Vector2i(2, 2)
	check(main.territory.check(keep, Vector2i(c.center) + Vector2i(4, 4)) == "Too close to a camp", "no Keep next to a camp")
	check(main.economy.try_place(keep, Vector2i(23, 39)) == "", "Keep at the start is fine")
	var spot := Vector2i(-1, -1)
	for cell in camps().land_cells(c.center):
		if main.model.can_place(cell, Vector2i(2, 2)) and main.territory.is_foreign(cell):
			spot = cell
			break
	check(spot.x >= 0 and main.economy.check_place(house, spot) == "Camp land: win the camp first", "no building on camp land")


func soldier_at(tile: Vector2i) -> Dictionary:
	return main.army.spawn("melee", tile)


func _test_entry_and_calm() -> void:
	var c := first()
	var out := Vector2i(c.center + Vector2(camps().ring() + 4, 0))
	var s := soldier_at(out)
	run(3.0)
	check(not c.hostile and s.order == "idle", "a soldier near (outside) the ring leaves the camp alone, and vice versa")
	var enemy_like := soldier_at(out + Vector2i(0, 1))
	check(main.army._nearest_foe(enemy_like, 99 * TILE).get("side", "") != "neutral", "soldiers don't pick calm guards")
	main.army.kill(enemy_like)
	s.pos = c.center * TILE + Vector2(TILE * 2.5, 8)
	s.goal = main.army.tile_at(s.pos)
	s.path.clear()
	run(0.5)
	check(c.hostile, "a soldier walking in makes the camp hostile")
	check(camps().guards(c).any(func(u): return u.order == "attack" and u.target == s.uid),
		"guards attack the intruder")
	run(3.0)
	# A lone idle soldier cannot hold a hostile camp: it is killed, or the fight
	# ends and it walks back to its guard post (so it is out of the ring).
	check(not main.army.is_alive(s.uid) or s.pos.distance_to(c.center * TILE) > (camps().ring() - 0.5) * TILE,
		"the intruder is dead or driven out of the ring")
	if main.army.is_alive(s.uid):
		main.army.kill(s)
	run(12.0)
	check(not c.hostile, "calm again after 10 s with nobody inside")
	check(camps().guards(c).all(func(u): return u.order == "patrol"), "guards go back to patrolling")


func _test_hit() -> void:
	var c := first()
	var g: Dictionary = camps().guards(c)[0]
	var s := soldier_at(Vector2i(c.center + Vector2(camps().ring() + 6, 0)))
	main.army.damage(g, 1, s)
	check(c.hostile and g.order == "attack" and g.target == s.uid, "hitting a guard makes the camp hostile; it hits back")
	check(main.army._nearest_foe(s, 99 * TILE).get("side", "") == "neutral", "now soldiers fight the guards")
	var cave_enemy: Dictionary = main.army.enemies()[0] if not main.army.enemies().is_empty() else {}
	if not cave_enemy.is_empty():
		var picks: Dictionary = main.army._nearest_foe(cave_enemy, 999 * TILE)
		check(picks.get("side", "player") != "neutral", "cave enemies never pick camp guards")
	else:
		print("  note: no cave enemy on this map, the pick rule was not asked")
	main.army.kill(s)
	run(12.0)
	check(not c.hostile, "calm again")


func _test_scaling() -> void:
	var g: Dictionary = camps().guards(first())[0]
	var base := int(g.base_hp)
	var melee: Dictionary = camps().guards(first()).filter(func(u): return u.kind == "camp_melee")[0]
	check(main.army.damage_of(melee) == 4, "an Orc Guard hits for its data's 4 (%d)" % main.army.damage_of(melee))
	main.set_difficulty(150)
	check(g.max_hp == roundi(base * 1.5), "difficulty scales guard HP")
	check(main.army.damage_of(melee) == 6, "and their damage: 4 x 1.5 = %d" % main.army.damage_of(melee))
	main.set_difficulty(100)
	check(g.max_hp == base, "back to normal")


func _test_win() -> void:
	var c := first()
	main.territory.bonus = 0.0
	main.territory._dirty = true
	var gold: float = main.economy.resources.get_amount("gold")
	var cells_before: int = main.territory.cells().size()
	for u in camps().guards(c):
		main.army.kill(u)
	check(c.won and camps().won_count() == 1, "all 6 guards dead: the camp is won")
	var id: int = main.model.building_at(c.origin)
	check(id != GridModel.NO_BUILDING and main.model.get_building(id).type == "camp_hall", "its hall is now your Camp Hall")
	check(main.model.terrain_at(c.origin) == "", "camp terrain gone")
	check(main.territory.foreign.size() == camps().camps.size() - 1, "its land is no longer foreign")
	check(main.territory.cells().size() > cells_before, "the Camp Hall grows your land (influence 6)")
	check(main.economy.resources.get_amount("gold") > gold, "reward paid")
	check(main.toolbar._status.text.begins_with(c.name + " joins you!"), "status line: <name> joins you!")
	main.village.quests.index = 11   # the camp quest is 12th since the Settlement quests went (growing map chat)
	main.village.quests.check()
	check(main.village.quests.index > 11, "the camp quest completes")
	main.village.achievements.check()
	check(main.village.achievements.is_unlocked("open_hand"), "Open Hand achievement")
	check(not main.economy.check_remove(c.origin).is_empty(), "the Camp Hall can't be demolished")


# --- Stage 5 (docs/SETTLEMENTS_PLAN.md): a won camp hands over the base it built ----

const HANDOVER_SAVE := "user://test_camps_handover.json"


## A fresh village game on Meadow, stepped by hand: no cave, raid or dungeon
## clock and no town tick, so a camp grows only when a check says so.
func fresh_map() -> Node:
	MapCatalog.pending_new = "meadow"
	var m: Node = await new_main()
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.dungeons.set_process(false)
	m.raids.set_process(false)
	return m


## Grow camp `c` to `n` pieces on its own clock (real data/bots.json).
func grow_camp(c: Dictionary, n: int) -> void:
	var every: float = Bots.build_every()
	var guard := 0
	while c.get("built", []).size() < n and guard < 3 * n + 10:
		camps().tick(every + 1.0)
		guard += 1


## Kill every guard of `c` with a player soldier; the last one with `last_src`
## instead when that is not empty (the wolf, an enemy raider).
func kill_guards(c: Dictionary, last_src: Dictionary) -> void:
	var gs: Array = camps().guards(c).duplicate()
	var s := soldier_at(Vector2i(c.center + Vector2(camps().ring() + 6, 0)))
	for i in gs.size():
		var src: Dictionary = last_src if (i == gs.size() - 1 and not last_src.is_empty()) else s
		main.army.damage(gs[i], 99999, src)


## Pieces of `c`: {cell: building id} as they stood before the win.
func piece_ids(pieces: Array) -> Dictionary:
	var out := {}
	for p in pieces:
		out[Vector2i(p.get("cell", Vector2i.ZERO))] = main.model.building_at(Vector2i(p.get("cell", Vector2i.ZERO)))
	return out


## The same piece, same type, at the same cell.
func same_piece(p: Dictionary, ids: Dictionary) -> bool:
	var cell := Vector2i(p.get("cell", Vector2i.ZERO))
	var id: int = main.model.building_at(cell)
	return id != GridModel.NO_BUILDING and id == int(ids.get(cell, GridModel.NO_BUILDING)) \
		and str(main.model.get_building(id).get("type", "")) == str(p.get("type", ""))


## How many of `pieces` nobody claims as a camp's any more.
func unclaimed(pieces: Array) -> int:
	var n := 0
	for p in pieces:
		var cell := Vector2i(p.get("cell", Vector2i.ZERO))
		if not camps().wall_at(cell) and camps().camp_of_cell(cell).is_empty():
			n += 1
	return n


## How many of `pieces` the player may demolish.
func removable(pieces: Array) -> int:
	var n := 0
	for p in pieces:
		if main.economy.check_remove(Vector2i(p.get("cell", Vector2i.ZERO))) == "":
			n += 1
	return n


## (a) and (d): a camp grown to walls and supply, its guards killed by player
## soldiers. Every piece stays put and becomes the player's: no camp claims it,
## it can be demolished with the normal refund, and it keeps its HP. Then the
## same through a save and a load.
func _test_handover_win() -> void:
	main = await fresh_map()
	var c := first()
	grow_camp(c, 7)
	var pieces: Array = c.get("built", []).duplicate(true)
	var types: Array = pieces.map(func(p): return str(p.get("type", "")))
	check(pieces.size() >= 4 and types.has("wall") and types.any(func(t): return t != "wall"),
		"the camp has a base to hand over (%d pieces: %s)" % [pieces.size(), str(types)])
	var ids := piece_ids(pieces)
	check(ids.values().all(func(id): return id != GridModel.NO_BUILDING), "every piece stands on the map")
	# Before the win they are the camp's, not the player's.
	check(camps().wall_at(Vector2i(pieces[0].cell)) and not camps().camp_of_cell(Vector2i(pieces[0].cell)).is_empty(),
		"a living camp's piece is its own (wall_at true, camp_of_cell %s)" % str(camps().camp_of_cell(Vector2i(pieces[0].cell)).get("id", "")))
	kill_guards(c, {})
	check(c.won, "all guards dead: the camp is won")
	var kept := 0
	for p in pieces:
		if same_piece(p, ids):
			kept += 1
	check(kept == pieces.size(), "every piece stays at its cell, same type (%d of %d)" % [kept, pieces.size()])
	check(unclaimed(pieces) == pieces.size(), "the won base is the player's: no camp claims it (%d of %d)" % [unclaimed(pieces), pieces.size()])
	check(removable(pieces) == pieces.size(), "the player may demolish every piece (%d of %d)" % [removable(pieces), pieces.size()])
	var hp := 0
	for p in pieces:
		if main.building_hp.has_hp(int(ids[Vector2i(p.cell)])):
			hp += 1
	check(hp == pieces.size(), "every piece keeps its HP (%d of %d)" % [hp, pieces.size()])
	# (d) saved and loaded: back at its cells, same types, still the player's.
	check(SaveGame.write(HANDOVER_SAVE, main.collect_state(), 1.0) == "", "a won camp with its base saves")
	var r: Dictionary = SaveGame.read(HANDOVER_SAVE)
	check(r.ok, "and reads back")
	var keep_main := main
	main = await fresh_map()
	main.apply_save(r.state)
	await frames(1)
	var c2: Dictionary = main.town.camps.get_camp(str(c.id))
	check(c2.won and c2.get("built", []).size() == pieces.size(),
		"the won camp is back with its %d pieces (%d)" % [pieces.size(), c2.get("built", []).size()])
	var back := 0
	for p in pieces:
		if same_piece(p, ids):
			back += 1
	check(back == pieces.size(), "each piece is back at its cell, same type (%d of %d)" % [back, pieces.size()])
	check(unclaimed(pieces) == pieces.size() and removable(pieces) == pieces.size(),
		"and still the player's: none claimed (%d), all removable (%d)" % [unclaimed(pieces), removable(pieces)])
	main.free()
	main = keep_main
	DirAccess.remove_absolute(ProjectSettings.globalize_path(HANDOVER_SAVE))
	# The demolish pays the normal refund (after the save test: the cells match).
	var wall: Dictionary = pieces.filter(func(p): return str(p.get("type", "")) == "wall")[0]
	var wcell := Vector2i(wall.cell)
	var refund: Dictionary = main.economy.refund_for(main.catalog.get_type("wall"))
	main.economy.base_storage = -1.0
	for res in ["wood", "stone", "gold", "food"]:
		main.economy.resources.caps.erase(res)
	var wood: float = float(main.economy.resources.stock.get("wood", 0.0))
	check(main.economy.try_remove(wcell) == "", "demolishing a handed wall works")
	check(main.model.building_at(wcell) == GridModel.NO_BUILDING, "and it is gone")
	check(is_equal_approx(float(main.economy.resources.stock.get("wood", 0.0)), wood + float(refund.get("wood", 0))),
		"and it refunds like any wall (%+.0f wood)" % float(refund.get("wood", 0)))


## (b) The wolf wins the camp: the same handover, and it never hunts the base it
## handed over again.
func _test_handover_wolf() -> void:
	main = await fresh_map()
	var c := first()
	grow_camp(c, 7)
	var pieces: Array = c.get("built", []).duplicate(true)
	var ids := piece_ids(pieces)
	var wolf = main.town.get("wolf")
	check(wolf != null, "the town has its wolf (scripts/wolf.gd)")
	if wolf == null:
		main.free()
		return
	# A Den for it (a fixture: no 180 s dig), then the wolf in from the edge.
	main.territory.bonus = 99.0
	for res in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[res] = 200.0
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(23, 39)) == "", "the Keep at the start (a Den needs the town's land)")
	var at := Vector2i(-1, -1)
	for cand in [Vector2i(26, 41), Vector2i(20, 41), Vector2i(26, 45), Vector2i(20, 45), Vector2i(28, 44)]:
		if wolf.dig_den(cand):
			at = cand
			break
	check(at.x >= 0, "the wolf's Den is down (%s)" % str(at))
	wolf.tick(0.1)
	var wu: Dictionary = wolf.unit()
	check(not wu.is_empty(), "the wolf is on the map")
	if wu.is_empty():
		main.free()
		return
	# On the hunt for this camp (the camp Hunt would pick: set here, standing).
	wolf.set_job("hunt")
	wolf.hunt_camp = str(c.id)
	wu.wtask = "idle"
	var gs: Array = camps().guards(c).duplicate()
	var first_id: int = main.model.building_at(Vector2i(pieces[0].cell))
	check(wolf.may_hit(gs[0]) and wolf._is_hunted_building(first_id),
		"on Hunt the wolf may hit this camp's guards and wreck its buildings")
	kill_guards(c, wu)
	check(c.won, "the wolf kills the last guard: the camp is won (a player-side kill)")
	check(not wolf.hunting() or str(wolf.hunt_camp) != str(c.id),
		"and the won camp is no longer its hunt (%s)" % str(wolf.hunt_camp))
	var hunted := 0
	for p in pieces:
		if wolf._is_hunted_building(main.model.building_at(Vector2i(p.cell))):
			hunted += 1
	check(hunted == 0, "no handed piece is a hunt target (%d of %d)" % [hunted, pieces.size()])
	check(not wolf.may_hit(gs[gs.size() - 1]), "and its guards are never hit by it again")
	var kept := 0
	for p in pieces:
		if same_piece(p, ids):
			kept += 1
	check(kept == pieces.size(), "every piece stays at its cell, same type (%d of %d)" % [kept, pieces.size()])
	check(unclaimed(pieces) == pieces.size() and removable(pieces) == pieces.size(),
		"the base is the player's: none claimed (%d), all removable (%d)" % [unclaimed(pieces), removable(pieces)])
	main.free()


## (c) Overrun: the last guard falls to an enemy, and the base goes with it.
func _test_handover_overrun() -> void:
	main = await fresh_map()
	var c := first()
	grow_camp(c, 4)
	var pieces: Array = c.get("built", []).duplicate(true)
	check(pieces.size() >= 4, "the camp has a base to lose (%d pieces)" % pieces.size())
	var foe: Dictionary = main.army.spawn("orc", Vector2i(c.center) + Vector2i(camps().ring() + 6, 0))
	check(not foe.is_empty(), "an enemy for the last guard")
	kill_guards(c, foe)
	check(c.get("lost", false) and not c.won, "the last guard falls to an enemy: the camp is overrun")
	var left := 0
	for p in pieces:
		if main.model.building_at(Vector2i(p.cell)) != GridModel.NO_BUILDING:
			left += 1
	check(left == 0, "no piece of its base is left on the map (%d of %d)" % [left, pieces.size()])
	check(c.get("built", []).size() == 0, "and its built list is empty (%d)" % c.get("built", []).size())
	var solid := 0
	for p in pieces:
		if main.army.astar.is_point_solid(Vector2i(p.cell)):
			solid += 1
	check(solid == 0, "the freed cells are walkable for the army (%d of %d solid)" % [solid, pieces.size()])
	main.free()


## (e) A camp state from before this stage: no `built` key at all, and a won
## camp with an empty `built`. Both load and win exactly as before.
func _test_handover_old_states() -> void:
	main = await fresh_map()
	var c := first()
	grow_camp(c, 4)
	var saved: Array = camps().save_state()
	var bare: Array = saved.duplicate(true)
	for e in bare:
		e.erase("built")
		e.erase("build_at")
	camps().load_state(bare)
	var b: Dictionary = camps().get_camp(str(c.id))
	check(b.get("built", null) is Array and b.get("built", []).is_empty(),
		"a camp state with no built key loads with built == [] (%s)" % str(b.get("built")))
	check(float(b.get("build_at", 0.0)) > 0.0, "and a fresh build clock (%s)" % str(b.get("build_at")))
	var gs: Array = camps().guards(b)
	check(gs.size() == 6, "and its 6 guards (%d)" % gs.size())
	var gold: float = main.economy.resources.get_amount("gold")
	for u in gs.duplicate():
		main.army.damage(u, 99999, {})
	var hall: Dictionary = main.model.get_building(main.model.building_at(b.origin))
	check(b.won and str(hall.get("type", "")) == "camp_hall", "it still wins: the Camp Hall goes down")
	check(main.economy.resources.get_amount("gold") > gold, "and still pays the reward")
	main.free()
	# A won camp with an empty `built` (the shape a won camp keeps after this stage).
	main = await fresh_map()
	var saved2: Array = camps().save_state()
	for e in saved2:
		e.won = true
		e.lost = false
		e.hostile = false
		e.built = []
	camps().load_state(saved2)
	var w: Dictionary = camps().get_camp(str(saved[0].id))
	check(not w.is_empty() and w.won and w.get("built", []).is_empty(), "a won camp with built == [] loads as won")
	check(camps().won_count() == saved2.size() and main.territory.foreign.is_empty(), "and its land is not foreign")
	main.free()


# --- Save version 5 ----------------------------------------------------------------

func _test_save_won() -> void:
	var c := first()
	main.village.shop.unlock(main.town, "market")
	var st: Dictionary = main.collect_state()
	check(st.has("quests") and st.has("shop") and st.has("camps"), "save has quests, shop and camps (version 5)")
	check(st.shop.has("market") and st.camps[0].won, "the unlock and the won camp are in it")
	var path := "user://test_camps_save.json"
	check(SaveGame.write(path, st, 1.0) == "", "written")
	var r: Dictionary = SaveGame.read(path)
	check(r.ok and r.version == SaveGame.VERSION and SaveGame.VERSION >= 5, "reads back as the current version (5 or newer; version 6 added the villager keys)")
	var keep_main := main
	main = await new_main()
	main.apply_save(r.state)
	await frames(1)
	var c2: Dictionary = main.town.camps.get_camp(c.id)
	check(c2.won and main.town.camps.won_count() == 1, "the won camp is back as won")
	var id: int = main.model.building_at(c2.origin)
	check(id != GridModel.NO_BUILDING and main.model.get_building(id).type == "camp_hall", "its Camp Hall is back")
	check(main.army.units.filter(func(u): return u.has("camp") and u.camp == c.id).is_empty(), "no guards of the won camp")
	check(main.village.quests.index == keep_main.village.quests.index, "quest progress back")
	check(main.town.shop_unlocked.has("market") and not main.toolbar.is_locked(main.toolbar.type_ids().find("market")),
		"shop unlocks back")
	main.free()
	main = keep_main
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_save_hostile_and_upgrade() -> void:
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.army.animate = false
	var c := first()
	var g: Dictionary = camps().guards(c)[0]
	var s := soldier_at(Vector2i(c.center + Vector2(camps().ring() + 6, 0)))
	main.army.damage(g, 3, s)
	var hp: int = g.hp
	var st: Dictionary = main.collect_state()
	var r: Dictionary = {}
	var path := "user://test_camps_save2.json"
	SaveGame.write(path, st, 1.0)
	r = SaveGame.read(path)
	var nm: Node = await new_main()
	nm.apply_save(r.state)
	await frames(1)
	var c2: Dictionary = nm.town.camps.get_camp(c.id)
	check(c2.hostile and not c2.won, "a hostile camp loads hostile")
	var gs: Array = nm.town.camps.guards(c2)
	check(gs.size() == 6 and gs.any(func(u): return u.uid == g.uid and u.hp == hp), "its 6 guards come back with their HP")
	check(gs.all(func(u): return u.patrol.all(func(p): return p is Vector2i)), "patrol waypoints survive the save")
	check(nm.model.terrain_at(c2.origin) == "camp" and nm.territory.foreign.size() == nm.town.camps.camps.size(),
		"hall terrain and camp land back")
	nm.free()
	# A version 3 save (no village keys): fresh camps that avoid the buildings.
	var old: Dictionary = st.duplicate(true)
	for k in ["quests", "shop", "camps"]:
		old.erase(k)
	old.army.units = old.army.units.filter(func(u): return not u.has("camp"))
	var up: Dictionary = SaveGame._upgrade(old, 3)
	check(up.quests == {} and SaveGame.check_state(up) == "", "a version 3 state upgrades and passes the checks")
	nm = await new_main()
	nm.apply_save(up)
	await frames(1)
	var cs: Node2D = nm.town.camps
	check(cs.camps.size() >= 1 and cs.camps.all(func(x): return cs.guards(x).size() == 6), "older save: fresh camps with 6 guards each")
	var clash := false
	for x in cs.camps:
		for cell in cs.land_cells(x.center):
			if nm.model.building_at(cell) != GridModel.NO_BUILDING:
				clash = true
	check(not clash, "no building on their land")
	nm.free()
	var bad: Dictionary = st.duplicate(true)
	bad.camps = [{"id": 5}]
	check(SaveGame.check_state(bad) == "Save file is broken", "broken camp data is refused")
	bad = st.duplicate(true)
	bad.quests = {"index": "x"}
	check(SaveGame.check_state(bad) == "Save file is broken", "broken quest data is refused")
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
