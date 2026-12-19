extends "res://tests/test_base.gd"
## Dusk C-ruins (K17): 2 ruins per played map on a new game, placed from the
## saved ruin_seed on open ground above the build band, with 3 skeleton guards
## each; every placement rule; same seed = same ruins, different seeds differ;
## trees under the footprint removed; guards aggro at 4 tiles, hold their
## 7-tile leash and never stand in the build area, walk home and heal; killing
## all 3 gives nothing (resources, Impress, XP, no Camp Hall, no camp) and is
## not needed to win; the click inspector (Ruin / N guards left, skeletons as
## enemies); save/load twice keeps positions and guards, the v22 upgrade from
## a REAL version 22 save (tests/fixtures/v22/meadow.json), broken keys
## refused; the night glow obeys darkness and Look.lights; Ruins.forced 0 (and
## -1 in a -s script) places none.
##   godot --headless --path . -s res://tests/test_ruins.gd

const Ruins := preload("res://scripts/ruins.gd")
const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const DayNight := preload("res://scripts/day_night.gd")
const PATH := "user://test_ruins.cfg"
const SAVE_FILE := "user://test_ruins_save.json"
const FIX := "res://tests/fixtures/v22/meadow.json"
const SEED_A := 12345
const SEED_B := 67890
const TILE := 16

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_cleanup()
	await _test_off()
	Village.forced = 1
	TreesScript.forced = 1
	Ruins.forced = 1
	await _test_all_maps()
	await _test_tree_removal()
	await _test_glow()
	await _test_guards()
	await _test_kill_no_reward()
	await _test_inspect()
	await _test_save_load()
	await _test_v22_upgrade()
	await _test_broken_keys()
	Ruins.forced = -1
	TreesScript.forced = -1
	Village.forced = -1
	Look.reset()
	_cleanup()
	finish("ruins tests")


func _cleanup() -> void:
	for p in [PATH, SAVE_FILE, "user://test_achievements.json", "user://test_savegame.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


## A new game on map `id` with the ruins' seed pinned.
func fresh(id: String, seed_val: int) -> Node:
	Ruins.set_next_seed(seed_val)
	MapCatalog.pending_new = id
	return await new_main()


func quiet(m: Node) -> void:
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)


# --- The switch ---------------------------------------------------------------------

func _test_off() -> void:
	var m: Node = await new_main()
	check(m.ruins == null, "Ruins.forced -1 in a -s script: no ruins")
	check(m.army.units.filter(func(u): return u.has("ruin")).is_empty(), "no ruin guards")
	check(not m.collect_state().has("ruin_seed") and not m.collect_state().has("ruin_guards"),
		"a game without ruins saves no ruin keys")
	m.free()
	Ruins.forced = 0
	m = await new_main()
	check(m.ruins == null, "Ruins.forced = 0 places none")
	check(m.army.units.filter(func(u): return u.has("ruin")).is_empty(), "Ruins.forced = 0: no guards")
	m.free()
	Ruins.forced = -1


# --- Placement on the played maps ---------------------------------------------------

func _test_all_maps() -> void:
	var counts := {}
	var rules_ok := true
	var same_ok := true
	var diff_ok := true
	for id in MapCatalog.ids():
		var m: Node = await fresh(id, SEED_A)
		var rs: Node2D = m.ruins
		counts[id] = rs.ruins.size()
		var band: int = rs.build_band_y()
		if band != 36:
			rules_ok = false
			print("  %s: build band %d, expected 36" % [id, band])
		var st: Array = m.map_data.get("start_camera_tile", [24, 40])
		var start := Vector2(int(st[0]), int(st[1])) + Vector2(0.5, 0.5)
		var grid := Vector2i(48, 64)
		for i in rs.ruins.size():
			var r: Dictionary = rs.ruins[i]
			var o: Vector2i = r.origin
			var c: Vector2 = r.center
			if c != Vector2(o) + Vector2(1.5, 1.5):
				rules_ok = false
				print("  %s %s: centre %s is not the 3x3 middle" % [id, r.id, c])
			if c.distance_to(start) <= 17.0:
				rules_ok = false
				print("  %s %s: %.1f tiles from the start (needs > 17)" % [id, r.id, c.distance_to(start)])
			for cell in m.model.footprint(o, Vector2i(3, 3)):
				if not m.model.in_bounds(cell):
					rules_ok = false
					rules_ok = _fail_rules(id, r, "out of bounds at %s" % cell)
				elif m.model.terrain_at(cell) != "":
					rules_ok = _fail_rules(id, r, "terrain '%s' at %s" % [m.model.terrain_at(cell), cell])
				elif m.model.building_at(cell) != GridModel.NO_BUILDING:
					rules_ok = _fail_rules(id, r, "building at %s" % cell)
				elif m.town.trees != null and not m.town.trees.tree_at(cell).is_empty():
					rules_ok = _fail_rules(id, r, "tree at %s" % cell)
				if cell.y >= band:
					rules_ok = _fail_rules(id, r, "in the build area at %s" % cell)
				if cell.x < 6 or cell.y < 6 or cell.x >= grid.x - 6 or cell.y >= grid.y - 6:
					rules_ok = _fail_rules(id, r, "less than 6 tiles from the map edge at %s" % cell)
			for cv in m.caves.caves:
				if c.distance_to(cv.center) < 6.0:
					rules_ok = _fail_rules(id, r, "%.2f tiles from cave %s" % [c.distance_to(cv.center), cv.id])
			var src: Dictionary = m.caves.raid_source
			if not src.is_empty() and c.distance_to(src.center) < 6.0:
				rules_ok = _fail_rules(id, r, "%.2f tiles from the raid source" % c.distance_to(src.center))
			if m.town.camps != null:
				for camp in m.town.camps.camps:
					if c.distance_to(camp.center) < 6.0:
						rules_ok = _fail_rules(id, r, "%.2f tiles from camp %s" % [c.distance_to(camp.center), camp.id])
			for j in rs.ruins.size():
				if j != i and c.distance_to(rs.ruins[j].center) < 6.0:
					rules_ok = _fail_rules(id, r, "%.2f tiles from ruin %s" % [c.distance_to(rs.ruins[j].center), rs.ruins[j].id])
			for yy in range(0, grid.y):
				for xx in range(0, grid.x):
					if m.model.terrain_at(Vector2i(xx, yy)) == "water" \
							and c.distance_to(Vector2(xx, yy) + Vector2(0.5, 0.5)) < 6.0:
						rules_ok = _fail_rules(id, r, "less than 6 tiles from water at (%d, %d)" % [xx, yy])
			# guards
			var g: Array = rs.guards(r)
			if g.size() != 3:
				rules_ok = _fail_rules(id, r, "%d guards, expected 3" % g.size())
			var carpet: Array = Ruins.carpet_tiles(r)
			var seen := {}
			for u in g:
				if str(u.get("ruin", "")) != str(r.id) or str(u.get("cave", "")) != "ruin:" + str(r.id):
					rules_ok = _fail_rules(id, r, "guard %s is not tagged for this ruin" % str(u.get("kind", "?")))
				if u.get("camp", null) != null or u.has("raid"):
					rules_ok = _fail_rules(id, r, "guard counts as a camp or a raider")
				if u.side != "enemy" or str(u.kind) != "skeleton@1":
					rules_ok = _fail_rules(id, r, "guard is %s / %s" % [str(u.side), str(u.kind)])
				var t: Vector2i = m.army.tile_of(u)
				if not carpet.has(t):
					rules_ok = _fail_rules(id, r, "guard stands at %s, not on the carpet %s" % [str(t), str(carpet)])
				if seen.has(t):
					rules_ok = _fail_rules(id, r, "two guards on one tile %s" % str(t))
				seen[t] = true
				if u.get("home", Vector2i(-99, -99)) != t:
					rules_ok = _fail_rules(id, r, "guard home %s is not its carpet tile %s" % [str(u.get("home", null)), str(t)])
				var d: Dictionary = m.army.def_of(u)
				if int(d.get("hp", 0)) != 7 or int(d.get("damage", 0)) != 2 or absf(float(d.get("range", 0)) - 1.5) > 0.001 \
						or absf(float(d.get("aggro", 0)) - 4.0) > 0.001 or str(d.get("name", "")) != "Skeleton":
					rules_ok = _fail_rules(id, r, "guard def is not the level-1 dungeon skeleton: %s" % str(d))
		# the same seed rolls the same ruins; another seed rolls other ruins
		var sig: Array = rs.ruins.map(func(r): return [r.origin, r.variant])
		m.free()
		var m2: Node = await fresh(id, SEED_A)
		if m2.ruins.ruins.map(func(r): return [r.origin, r.variant]) != sig:
			same_ok = false
		m2.free()
		var m3: Node = await fresh(id, SEED_B)
		if m3.ruins.ruins.map(func(r): return [r.origin, r.variant]) == sig:
			diff_ok = false
		m3.free()
	print("  ruins per map: ", counts)
	for id in counts:
		check(counts[id] == 2, "%s: pinned count is 2 ruins (%d)" % [id, counts[id]])
	check(rules_ok, "every footprint obeys every placement rule on the played maps; guards are 3 level-1 skeletons on the carpet")
	check(same_ok, "two new games with the same seed give the same ruins")
	check(diff_ok, "two new games with different seeds give different ruins")


func _fail_rules(id: String, r: Dictionary, why: String) -> bool:
	print("  %s %s: %s" % [id, str(r.id), why])
	return false


# --- Trees under the footprint ------------------------------------------------------

func _test_tree_removal() -> void:
	# trees are generated from the map id only: a run without ruins has them all
	Ruins.forced = 0
	MapCatalog.pending_new = "meadow"
	var m0: Node = await new_main()
	var before := {}
	for t in m0.town.trees.trees:
		before[t.tile] = true
	m0.free()
	Ruins.forced = 1
	check(before.size() > 20, "meadow has trees to test with (%d)" % before.size())
	var found := false
	var removed_ok := true
	var kept_ok := true
	var seed_used := SEED_A
	for k in 24:
		var sv := SEED_A + k
		var m: Node = await fresh("meadow", sv)
		var under := {}
		for r in m.ruins.ruins:
			for cell in m.model.footprint(Vector2i(r.origin), Vector2i(3, 3)):
				under[cell] = true
		var after := {}
		for t in m.town.trees.trees:
			after[t.tile] = true
		var hit := false
		for tile in under:
			if before.has(tile):
				hit = true
				if after.has(tile):
					removed_ok = false
					print("  seed %d: tree still stands under the ruin at %s" % [sv, str(tile)])
		for tile in before:
			if after.has(tile) or under.has(tile):
				continue
			kept_ok = false
			print("  seed %d: a tree outside the ruins disappeared at %s" % [sv, str(tile)])
		for tile in after:
			if not before.has(tile):
				kept_ok = false
				print("  seed %d: a tree appeared at %s" % [sv, str(tile)])
		m.free()
		if hit:
			found = true
			seed_used = sv
			break
	check(found, "a seed with a tree under a ruin footprint was found (seed %d)" % seed_used)
	check(removed_ok, "trees under the footprint are removed")
	check(kept_ok, "every tree outside the footprint is untouched")


# --- Night glow ---------------------------------------------------------------------

func _test_glow() -> void:
	DayNight.forced = 1
	var m: Node = await fresh("meadow", SEED_A)
	await frames(4)
	var rs: Node2D = m.ruins
	rs._ensure_glow()
	check(rs._glow != null, "the glow node sits on day_night's overlay layer")
	if rs._glow == null:
		m.free()
		DayNight.forced = -1
		return
	var g: Node2D = rs._glow
	m.day_night.set_process(false)   # hold the clock still: the glow's alpha must not drift
	m.day_night.time = 180.0   # noon
	m.day_night._update_look()
	await frames(2)
	check(not g.visible, "no glow by day")
	m.day_night.time = 480.0   # middle of the night
	m.day_night._update_look()
	await frames(2)
	check(g.visible and g.modulate.a > 0.05, "the curse glow fades in at night (alpha %.2f)" % g.modulate.a)
	check(g.modulate.a <= 0.6, "and stays faint (alpha %.2f)" % g.modulate.a)
	Look.lights = false
	await frames(2)
	check(not g.visible, "Look.lights off hides the glow")
	Look.lights = true
	Look.reduce_motion = true
	await frames(2)
	check(g.visible, "it comes back with Look.lights on")
	var a1 := g.modulate.a
	await frames(3)
	check(is_equal_approx(a1, g.modulate.a), "Reduce motion holds the glow's pulse still")
	Look.reset()
	check(rs.glow_points().size() == rs.ruins.size(), "glow_points lists one point per ruin (B-lights hook)")
	m.free()
	DayNight.forced = -1


# --- Guards: aggro, leash, home, heal ----------------------------------------------

func _open_spot(m: Node, around: Vector2, ruin_c: Vector2, lo: float, hi: float, want_south := false) -> Vector2i:
	## An open tile whose centre is `lo..hi` tiles from `around`, inside the
	## ruin's 7-tile leash (and comfortably inside 6.5), above the build band.
	var grid := Vector2i(48, 64)
	var band: int = m.ruins.build_band_y()
	var best := GridModel.NO_TILE
	var best_score := -INF
	for y in range(6, band):
		for x in range(6, grid.x - 6):
			var cell := Vector2i(x, y)
			if m.model.terrain_at(cell) != "" or m.model.building_at(cell) != GridModel.NO_BUILDING:
				continue
			var p := Vector2(cell) + Vector2(0.5, 0.5)
			var d: float = p.distance_to(around)
			if d < lo or d > hi:
				continue
			if p.distance_to(ruin_c) > 6.5:
				continue
			var score := p.y if want_south else -d
			if score > best_score:
				best_score = score
				best = cell
	return best


func _test_guards() -> void:
	main = await fresh("meadow", SEED_A)
	quiet(main)
	for u in main.army.units.duplicate():
		if not u.has("ruin"):
			main.army.remove_unit(u)
	var rs: Node2D = main.ruins
	var r: Dictionary = rs.ruins[0]
	var ruin_c: Vector2 = r.center
	var band: int = rs.build_band_y()
	var gs: Array = rs.guards(r)
	check(gs.size() == 3, "3 guards to test")
	var g0: Dictionary = gs[0]
	var g0_c := Vector2(main.army.tile_of(g0)) + Vector2(0.5, 0.5)
	# 1. a soldier 5 tiles away: outside the 4-tile aggro, nobody fights
	var far_tile := _open_spot(main, g0_c, ruin_c, 5.0, 5.8)
	check(far_tile != GridModel.NO_TILE, "a free tile 5 tiles from a guard was found")
	var s: Dictionary = main.army.spawn("melee", far_tile)
	for _i in 15:
		main.army.step(0.1)
	check(main.army.tile_of(g0) == main.army.tile_of(gs[0]) and int(s.hp) == int(s.max_hp) and g0.order == "idle",
		"5 tiles away: the guard stays home and does not attack (order %s)" % str(g0.order))
	main.army.remove_unit(s)
	# 2. inside 4 tiles on the south side: the guard chases inside its leash and never enters the build band
	var near_tile := _open_spot(main, g0_c, ruin_c, 2.0, 3.3, true)
	check(near_tile != GridModel.NO_TILE, "a free tile 2-3 tiles south of a guard was found")
	s = main.army.spawn("melee", near_tile)
	s.max_hp = 999
	s.hp = 999   # the test's soldier must outlast the short exchange
	var attacked := false
	var leash_ok := true
	var band_ok := true
	for _i in 45:
		main.army.step(0.1)
		if g0.order == "attack" and int(g0.target) == int(s.uid):
			attacked = true
		for u in gs:
			if Vector2(u.pos).distance_to(ruin_c * TILE) > 7.0 * TILE + 0.01:
				leash_ok = false
			if Vector2i(main.army.tile_of(u)).y >= band:
				band_ok = false
		if attacked and (int(g0.hp) < int(g0.max_hp) or int(s.hp) < 999):
			break
	check(attacked, "a soldier inside 4 tiles pulls the guard into a fight")
	check(leash_ok, "guards never leave their 7-tile leash")
	check(band_ok, "guards never stand in the build area (y < %d)" % band)
	var hurt := int(g0.hp) < int(g0.max_hp) or int(s.hp) < 999
	check(hurt, "the fight hurt someone (guard %d/%d, soldier %d/%d)" % [int(g0.hp), int(g0.max_hp), int(s.hp), int(s.max_hp)])
	# 3. pulled away: damage the guard, take the soldier away, the guard walks home and heals
	if int(g0.hp) >= int(g0.max_hp):
		g0.hp = int(g0.max_hp) - 2   # make sure it has something to heal
	else:
		main.army.damage(g0, 1, s)
	main.army.remove_unit(s)
	var returning := false
	for _i in 80:
		main.army.step(0.1)
		if g0.order == "return" or (g0.order == "move" and main.army.is_moving(g0)):
			returning = true
		if Vector2(g0.pos).distance_to(ruin_c * TILE) > 7.0 * TILE + 0.01:
			leash_ok = false
		if Vector2i(main.army.tile_of(g0)).y >= band:
			band_ok = false
	check(returning, "with the soldier gone the guard walks back home")
	check(leash_ok and band_ok, "still leashed and above the build band on the way home")
	# wait until it stands home and idle
	var home_tile: Vector2i = g0.home
	var at_home := false
	for _i in 120:
		main.army.step(0.1)
		if g0.order == "idle" and Vector2i(main.army.tile_of(g0)) == home_tile:
			at_home = true
			break
	check(at_home, "the guard is back on its carpet tile (%s, order %s)" % [str(main.army.tile_of(g0)), str(g0.order)])
	var hp_home := int(g0.hp)
	var healed := hp_home >= int(g0.max_hp)
	if not healed:
		for _i in 120:
			main.army.step(0.1)
			if int(g0.hp) > hp_home:
				healed = true
				break
	check(healed, "hurt while away, the guard heals at home (%d -> %d of %d)" % [hp_home, int(g0.hp), int(g0.max_hp)])
	check(int(g0.hp) <= int(g0.max_hp), "healing stops at max HP")
	# 4. no raid field and still home after a quiet stretch
	for _i in 50:
		main.army.step(0.1)
	check(not g0.has("raid") and Vector2(g0.pos).distance_to(ruin_c * TILE) <= 7.0 * TILE + 0.01,
		"guards do not raid and stay by their ruin")
	main.free()
	main = null


# --- Killing all 3: no reward, no Camp Hall, no Impress, not needed to win ----------

func _test_kill_no_reward() -> void:
	main = await fresh("meadow", SEED_A)
	quiet(main)
	var r0: Dictionary = main.ruins.ruins[0]
	var r1: Dictionary = main.ruins.ruins[1]
	var stock0 := {}
	for res in main.economy.resources.stock:
		stock0[res] = float(main.economy.resources.stock[res])
	var imp0: float = main.town.impress.value() if main.town.impress != null else 0.0
	var lvl0: int = main.town.impress.level if main.town.impress != null else 0
	var camps0: int = main.town.camps.camps.size() if main.town.camps != null else -1
	var foreign0: int = main.territory.foreign.size()
	var halls0: int = main.model.count_by_type("camp_hall")
	var builds0: int = main.model.get_all_buildings().size()
	var gs: Array = main.ruins.guards(r0)
	var tile: Vector2i = Ruins.carpet_tiles(r0)[1]
	var soldier: Dictionary = main.army.spawn("melee", tile)
	for u in gs:
		main.army.damage(u, 999, soldier)
	check(main.ruins.guards(r0).is_empty(), "all 3 guards of the ruin are dead")
	var same := true
	for res in stock0:
		if absf(float(main.economy.resources.stock[res]) - float(stock0[res])) > 0.0001:
			same = false
	check(same, "killing all 3 pays no resources")
	check(main.town.impress != null and is_equal_approx(main.town.impress.value(), imp0) and main.town.impress.level == lvl0,
		"Impress is unchanged (%.1f -> %.1f)" % [imp0, main.town.impress.value() if main.town.impress != null else -1.0])
	check(main.model.count_by_type("camp_hall") == halls0 and main.model.get_all_buildings().size() == builds0,
		"no Camp Hall and no new building")
	check((main.town.camps.camps.size() if main.town.camps != null else -1) == camps0 and main.territory.foreign.size() == foreign0,
		"no camp is won and no camp land appears")
	check(float(soldier.get("xp", 0.0)) == 0.0, "the kill gives no XP either (%s)" % str(soldier.get("xp", 0.0)))
	check(main.ruins.ruins.size() == 2 and main.ruins.guards(r1).size() == 3, "the ruin stays; the other ruin keeps its 3 guards")
	# not needed to win: every cave clears with the ruin's guards still standing
	for c in main.caves.caves.duplicate():
		clear_cave(main, str(c.id))
	check(main.town.all_caves_cleared(), "the caves are all cleared and the game can be won while the ruins' guards live")
	main.free()
	main = null


# --- Inspect (A-select) -------------------------------------------------------------

func _test_inspect() -> void:
	main = await fresh("meadow", SEED_A)
	quiet(main)
	var rs: Node2D = main.ruins
	var r: Dictionary = rs.ruins[0]
	var insp = main.view.inspect
	var corner := Vector2(Vector2i(r.origin) * TILE) + Vector2(4, 4)
	main.view._open_building_at(corner)
	check(insp.kind == "ruin" and str(insp.ruin_id) == str(r.id), "a click on a ruin inspects it (%s)" % str(insp.kind))
	var info: Dictionary = insp.info()
	check(str(info.get("title", "")) == "Ruin", "its title is Ruin (%s)" % str(info.get("title", "")))
	check(str(info.get("line", "")) == "3 guards left", "its line says 3 guards left (%s)" % str(info.get("line", "")))
	var gs: Array = rs.guards(r)
	main.view._open_building_at(gs[0].pos)
	check(insp.kind == "unit" and int(insp.uid) == int(gs[0].uid), "a click on its skeleton inspects the unit")
	check(insp.ring_color() == Color("b85934"), "the ruin's skeleton shows as an enemy (red ring: Dusk red3, B-codecolours)")
	check(str(insp.info().get("title", "")) == "Skeleton", "its title is Skeleton (%s)" % str(insp.info().get("title", "")))
	main.army.kill(gs[0])
	main.view._open_building_at(corner)
	check(insp.kind == "ruin" and str(insp.info().get("line", "")) == "2 guards left",
		"after one dies the line says 2 guards left (%s)" % str(insp.info().get("line", "")))
	main.free()
	main = null


# --- Save / load twice --------------------------------------------------------------

func _ruin_sig(rs: Node2D) -> Array:
	return rs.ruins.map(func(r): return [Vector2i(r.origin), int(r.variant)])


func _guards_on_carpet(m: Node, rs: Node2D) -> bool:
	for r in rs.ruins:
		var carpet: Array = Ruins.carpet_tiles(r)
		for u in rs.guards(r):
			if not carpet.has(Vector2i(m.army.tile_of(u))):
				return false
	return true


func _test_save_load() -> void:
	main = await fresh("meadow", SEED_A)
	quiet(main)
	var rs: Node2D = main.ruins
	var sig := _ruin_sig(rs)
	var g0: Array = rs.guards(rs.ruins[0])
	main.army.kill(g0[0])
	var st1: Dictionary = main.collect_state()
	check(st1.get("ruin_seed", null) == SEED_A, "collect_state saves the ruin seed (%s)" % str(st1.get("ruin_seed", null)))
	check(st1.get("ruin_guards", []) == [2, 3], "and the guards left per ruin: %s" % str(st1.get("ruin_guards", [])))
	check(SaveGame.check_state(st1) == "", "the state passes check_state")
	var path := ProjectSettings.globalize_path(SAVE_FILE)
	var why := SaveGame.write(path, st1, 1.0)
	check(why == "", "saved: %s" % why)
	var read := SaveGame.read(path)
	check(read.ok and int(read.version) == 23, "written and read back as version 23 (%s)" % str(read.get("error", "")))
	main.free()
	main = null
	# load 1
	var m1: Node = await new_main()
	quiet(m1)
	m1.apply_save(read.state)
	check(m1.ruins.seed == SEED_A, "load 1: seed %d" % m1.ruins.seed)
	check(_ruin_sig(m1.ruins) == sig, "load 1: same positions and variants")
	check(m1.ruins.guards(m1.ruins.ruins[0]).size() == 2 and m1.ruins.guards(m1.ruins.ruins[1]).size() == 3,
		"load 1: guards 2 and 3")
	check(m1.army.units.filter(func(u): return u.has("ruin")).size() == 5, "load 1: exactly 5 ruin guards, no duplicates")
	check(_guards_on_carpet(m1, m1.ruins), "load 1: every guard is back on the carpet")
	var st2: Dictionary = m1.collect_state()
	check(st2.get("ruin_seed", null) == SEED_A and st2.get("ruin_guards", []) == [2, 3],
		"load 1: saved again with the same seed and guards %s" % str(st2.get("ruin_guards", [])))
	m1.free()
	# load 2
	why = SaveGame.write(path, st2, 2.0)
	check(why == "", "saved a second time: %s" % why)
	var read2 := SaveGame.read(path)
	var m2: Node = await new_main()
	quiet(m2)
	m2.apply_save(read2.state)
	check(_ruin_sig(m2.ruins) == sig, "load 2: same positions and variants")
	check(m2.ruins.guards(m2.ruins.ruins[0]).size() == 2 and m2.ruins.guards(m2.ruins.ruins[1]).size() == 3,
		"load 2: guards still 2 and 3")
	check(_guards_on_carpet(m2, m2.ruins), "load 2: every guard is on the carpet")
	# killing the last guards and loading again keeps 0
	for u in m2.ruins.guards(m2.ruins.ruins[1]).duplicate():
		m2.army.kill(u)
	var st3: Dictionary = m2.collect_state()
	check(st3.get("ruin_guards", []) == [2, 0], "the save follows the guards left: %s" % str(st3.get("ruin_guards", [])))
	SaveGame.write(path, st3, 3.0)
	var read3 := SaveGame.read(path)
	var m3: Node = await new_main()
	quiet(m3)
	m3.apply_save(read3.state)
	check(m3.ruins.ruins.size() == 2 and m3.ruins.guards(m3.ruins.ruins[1]).is_empty() and m3.ruins.guards(m3.ruins.ruins[0]).size() == 2,
		"load 3: the cleared ruin stays empty, the other keeps 2")
	m3.free()
	m2.free()


# --- The v22 upgrade ----------------------------------------------------------------

func _test_v22_upgrade() -> void:
	var raw := FileAccess.get_file_as_string(FIX)
	check(raw.find("ruin_seed") < 0 and raw.find("ruin_guards") < 0, "the fixture is a real v22 file with no ruin keys")
	var r := SaveGame.read(FIX)
	check(r.ok, "the v22 fixture reads: %s" % str(r.get("error", "")))
	check(int(r.get("version", 0)) == 22, "it is version 22 (%d)" % int(r.get("version", 0)))
	var st: Dictionary = r.state
	check(st.get("ruin_seed", null) == hash("meadow"), "upgraded: ruin_seed = hash(map_id) (%s)" % str(st.get("ruin_seed", null)))
	check(st.get("ruin_guards", []) == [3, 3], "upgraded: full guards %s" % str(st.get("ruin_guards", [])))
	check(SaveGame.check_state(st) == "", "the upgraded state passes check_state")
	check(str(st.get("map", "")) == "meadow" and float(st.get("play_time", 0.0)) == 42.0, "the rest of the save is untouched")
	var m: Node = await new_main()
	quiet(m)
	m.apply_save(st)
	check(m.territory.has_keep(), "the v22 save's Keep is back")
	check(m.ruins.seed == hash("meadow"), "loaded with the upgraded seed")
	check(m.ruins.ruins.size() == 2, "two ruins on the meadow (%d)" % m.ruins.ruins.size())
	for rr in m.ruins.ruins:
		check(m.ruins.guards(rr).size() == 3, "ruin %s has full guards (%d)" % [str(rr.id), m.ruins.guards(rr).size()])
	check(_guards_on_carpet(m, m.ruins), "its guards stand on the carpet")
	var sig_v22 := _ruin_sig(m.ruins)
	m.free()
	# the same seed on a fresh new game gives the same ruins
	var m2: Node = await fresh("meadow", hash("meadow"))
	check(_ruin_sig(m2.ruins) == sig_v22, "the upgraded save's ruins match a new game at seed hash(map_id)")
	m2.free()


func _test_broken_keys() -> void:
	main = await fresh("meadow", SEED_A)
	var st: Dictionary = main.collect_state()
	main.free()
	main = null
	check(SaveGame.check_state(st) == "", "a ruins save passes check_state")
	var bad: Dictionary = st.duplicate(true)
	bad["ruin_seed"] = "x"
	check(SaveGame.check_state(bad) != "", "a non-number ruin_seed is refused")
	bad = st.duplicate(true)
	bad["ruin_guards"] = "x"
	check(SaveGame.check_state(bad) != "", "non-array ruin_guards is refused")
	bad = st.duplicate(true)
	bad["ruin_guards"] = [3, "a"]
	check(SaveGame.check_state(bad) != "", "a non-number guard count is refused")
	bad = st.duplicate(true)
	bad["ruin_guards"] = [3, -1]
	check(SaveGame.check_state(bad) != "", "a negative guard count is refused")
