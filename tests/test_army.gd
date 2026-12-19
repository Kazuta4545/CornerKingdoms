extends "res://tests/test_base.gd"
## Barracks training, population, selection, orders, path-finding, spacing,
## combat and HP text, through the real main scene. Run:
##   godot --headless --path . -s res://tests/test_army.gd


## Window position of a world point / tile with the camera where it is.


## Run the army for `seconds` in 1/30 s steps; stop early when `done` says so.
func run(army, seconds: float, done: Callable = Callable()) -> float:
	var t := 0.0
	while t < seconds:
		army.step(1.0 / 30.0)
		t += 1.0 / 30.0
		if done.is_valid() and done.call():
			break
	return t


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	var main := await new_main()
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	main.army.animate = false      # tests drive the army with step()
	main.caves.set_process(false)  # and keep cave enemies out of the way
	main.set_process(false)        # barracks.tick() is called by hand too
	check(e.try_place(cat.get_type("keep"), Vector2i(22, 38)) == "", "Keep")
	for id in e.resources.ids:
		e.resources.stock[id] = 140.0
	check(e.try_place(cat.get_type("house"), Vector2i(19, 37)) == "", "House")
	check(e.try_place(cat.get_type("barracks"), Vector2i(26, 38)) == "", "Barracks (30W 10S)")
	cam.set_cam(Vector2i(256, 536))   # the fixture block moved down 20 rows
	await test_train_party(main)
	await test_population(main)
	await test_queue(main)
	await test_no_individual_selection(main)
	await test_army_flags(main)
	await test_move_paths_around(main)
	await test_queued_waypoints(main)
	await test_no_stacking(main)
	await test_melee_kills(main)
	await test_ranged_hits_from_range(main)
	await test_hp_text(main)
	await test_pause(main)
	finish("army tests")


func barracks_id(main: Node) -> int:
	return main.model.building_at(Vector2i(26, 38))


func test_train_party(main: Node) -> void:
	var e: Economy = main.economy
	var army = main.army
	var bid := barracks_id(main)
	click(MOUSE_BUTTON_LEFT, tile(27, 39))
	check(main.open_barracks == bid and not main.toolbar.train_open(),
		"clicking the Barracks opens it with no train row at all")
	check(main.toolbar.train_buttons().is_empty(), "no train buttons exist: the roof flag is the one way to recruit")
	check(int(main.view.get("armed_building")) == int(bid),
		"the click arms the roof flag (%s)" % str(main.view.get("armed_building")))
	await frames(1)
	var before := e.resources.snapshot()
	var pop := e.pop_used()
	check(main.barracks.queue_of(bid).is_empty(), "nothing is queued until the flag is pulled")
	var p: Dictionary = army.party_def("melee")
	var made: int = main.barracks.enqueue_pull(bid, "melee", 1, 0)
	check(made == 1 and main.barracks.queue_of(bid).size() == 1, "the flag pull queues one Shieldman (%d made)" % made)
	check(e.resources.get_amount("food") == before.food - p.cost.food and
		e.resources.get_amount("wood") == before.wood - p.cost.wood, "its cost (%s) is paid at once" % e.amounts_text(p.cost))
	check(e.pop_used() == pop + 1, "one population held while it trains (%d -> %d)" % [pop, e.pop_used()])
	main.barracks.tick(float(p.train_seconds) - 0.5)
	check(army.soldier_count() == 0, "not ready before %ds" % int(p.train_seconds))
	main.barracks.tick(0.6)
	var s: Array = army.soldiers()
	check(s.size() == 1 and s.all(func(u): return u.kind == "melee"), "after %ds: exactly one Shieldman" % int(p.train_seconds))
	check(s[0].party != 0, "the soldier keeps a party id for save and dungeon compatibility")
	check(e.soldiers == 1 and e.reserved == 0 and e.pop_used() == pop + 1, "he now counts as population (soldiers 1)")
	var tiles := {}
	for u in s:
		tiles[army.tile_of(u)] = true
	check(tiles.size() == 1, "the soldier appears on one tile")
	check(is_equal_approx(e.upkeep_rates().food, 0.05 * e.eaters()) and e.eaters() == e.workers_used() + 1,
		"soldiers eat Food like workers (%.2f/s)" % e.upkeep_rates().food)
	key(KEY_ESCAPE)
	check(main.open_barracks == GridModel.NO_BUILDING and not main.toolbar.train_open(),
		"Esc closes the building")


func test_population(main: Node) -> void:
	var e: Economy = main.economy
	var army = main.army
	var bid := barracks_id(main)
	# Keep 2 + House 4 = 6; each training order takes one population.
	check(e.population_capacity() == 6, "capacity 6 (Keep 2 + House 4)")
	for i in 5:
		check(main.barracks.enqueue(bid, "melee") == "", "Shieldman order %d fits" % (i + 1))
		main.barracks.tick(20.0)
	check(army.soldiers().filter(func(u): return u.kind == "melee").size() == 6, "five more Shieldman orders train five soldiers")
	check(main.barracks.can_train(bid, "melee").begins_with("Need a House"), "the next soldier needs more room (%s)" %
		main.barracks.can_train(bid, "melee"))
	var victim: Dictionary = army.soldiers().filter(func(u): return u.kind == "melee")[0]
	army.damage(victim, 999)
	check(not army.is_alive(victim.uid) and e.soldiers == 5 and e.pop_used() == 5, "a dead soldier frees his place (pop %d)" % e.pop_used())
	check(main.armies.free_count("melee") == 5 and main.armies.free_count("ranged") == 0,
		"free soldiers count the living: %d Shieldmen / %d Archers" % [main.armies.free_count("melee"), main.armies.free_count("ranged")])


func test_queue(main: Node) -> void:
	var e: Economy = main.economy
	var bid := barracks_id(main)
	e.base_population = 30
	for id in e.resources.ids:
		e.resources.stock[id] = 140.0
	var qmax: int = main.army.queue_max
	for i in qmax:
		check(main.barracks.enqueue(bid, "melee") == "", "queue slot %d/%d" % [i + 1, qmax])
	check(main.barracks.enqueue(bid, "melee") == "Queue full (%d/%d)" % [qmax, qmax], "a %dth party is refused" % (qmax + 1))
	var q: Array = main.barracks.queue_of(bid)
	main.barracks.tick(3.0)
	check(q[0].left < q[1].left and q[1].left == q[2].left, "only the first party in the queue trains")
	e.resources.stock["food"] = 0.0
	var left: float = q[0].left
	main.barracks.tick(5.0)
	check(e.is_hungry() and q[0].left == left, "training pauses while the town is out of Food")
	e.resources.stock["food"] = 140.0
	# Demolishing a Barracks gives back what is still queued.
	var wood := e.resources.get_amount("wood")
	var reserved := e.reserved
	check(e.try_place(main.catalog.get_type("barracks"), Vector2i(19, 41)) == "", "second Barracks")
	var b2: int = main.model.building_at(Vector2i(19, 41))
	wood = e.resources.get_amount("wood")
	check(main.barracks.enqueue(b2, "melee") == "", "queue at the second Barracks")
	var wood_after := e.resources.get_amount("wood")
	e.try_remove(Vector2i(19, 41))
	check(e.reserved == reserved and e.resources.get_amount("wood") >= wood_after + 5,
		"demolishing it refunds its queue and frees the held population")
	main.barracks.queues.clear()
	e.reserved = 3
	main.barracks.queues[bid] = [{"party": "melee", "left": 1.0}]  # v4 save format
	var soldiers_before: int = main.army.soldier_count()
	main.barracks.tick(2.0)
	check(main.army.soldier_count() == soldiers_before + 3 and e.reserved == 0,
		"an older save's queued party finishes with its original three soldiers")
	main.barracks.queues.clear()


func test_no_individual_selection(main: Node) -> void:
	var army = main.army
	main._message_left = 0.0   # main's frame timer is off in this test
	var melee: Array = army.soldiers().filter(func(u): return u.kind == "melee")
	click(MOUSE_BUTTON_LEFT, scr(melee[0].pos))
	check(army.selected_units().is_empty(), "clicking a soldier selects nothing (%d)" % army.selected_units().size())
	check(main.armies.selected_id == 0, "and no army is selected")
	# A box around everyone does nothing either: only a flag selects.
	var all: Array = army.soldiers()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for u in all:
		lo = lo.min(u.pos)
		hi = hi.max(u.pos)
	button(MOUSE_BUTTON_LEFT, scr(lo - Vector2(6, 6)), true)
	motion(scr((lo + hi) / 2.0))
	motion(scr(hi + Vector2(6, 6)))
	button(MOUSE_BUTTON_LEFT, scr(hi + Vector2(6, 6)), false)
	check(army.selected_units().is_empty() and main.armies.selected_id == 0,
		"a drag box over %d soldiers selects nothing (%d)" % [all.size(), army.selected_units().size()])


func test_army_flags(main: Node) -> void:
	var army = main.army
	var a: Armies = main.armies
	army.clear_selection()
	key(KEY_Q)
	check(army.selected_units().is_empty() and a.selected_id == 0, "Q with no army selects nothing")
	key(KEY_E)
	check(army.selected_units().is_empty() and a.selected_id == 0, "E with no army selects nothing")
	# One Shieldman army and one Archer army, on free tiles near the town.
	# (The Barracks trains Shieldmen only now: the Archers are spawned free.)
	var tiles: Array = army.free_tiles_near(Vector2i(22, 46), 6)
	for i in 4:
		army.spawn("ranged", tiles[2 + i])
	var fm: Dictionary = a.create("melee", tiles[0], 4)
	var fr: Dictionary = a.create("ranged", tiles[1], 4)
	check(not fm.is_empty() and not fr.is_empty(), "made a Shieldman army and an Archer army")
	key(KEY_Q)
	var sel: Array = army.selected_units()
	check(a.selected_id == int(fm.id) and sel.size() == 4 and sel.all(func(u): return u.kind == "melee"),
		"Q selects the Shieldman army (%d soldiers)" % sel.size())
	key(KEY_E)
	sel = army.selected_units()
	check(a.selected_id == int(fr.id) and sel.size() == 4 and sel.all(func(u): return u.kind == "ranged"),
		"E selects the Archer army (%d soldiers)" % sel.size())
	# The corner flags select too, and a click builds nothing.
	await frames(1)
	var shown: Array = main.hud.flag_buttons.filter(func(e): return e.button.visible)
	check(shown.size() == 2, "two corner flags under the minimap (%d)" % shown.size())
	a.clear_selection()
	click(MOUSE_BUTTON_LEFT, shown[0].button.get_global_rect().get_center())
	check(a.selected_id == int(shown[0].id), "a corner flag click selects its army")
	check(main.model.occupied_count() == 9 + 4 + 4, "clicking corner flags builds nothing")
	click(MOUSE_BUTTON_LEFT, shown[1].button.get_global_rect().get_center())
	check(a.selected_id == int(shown[1].id) and army.selected_units().all(func(u): return u.kind == "ranged") and army.selected_units().size() == 4,
		"the other corner flag selects the Archers")


func test_move_paths_around(main: Node) -> void:
	var army = main.army
	var e: Economy = main.economy
	e.base_population = 30
	# A wall of Storehouses between the archers and the target.
	for y in range(40, 47):
		e.try_place(main.catalog.get_type("storehouse"), Vector2i(25, y))
	var sel: Array = army.selected_units()
	var target := Vector2i(13, 43)   # far side of the Storehouse wall at x 25
	click(MOUSE_BUTTON_RIGHT, tile(29, 45))   # first a short move to the east of the wall
	run(army, 8.0)
	cam.set_cam(Vector2i(100, 520))
	click(MOUSE_BUTTON_RIGHT, tile(target.x, target.y))
	var ok := true
	var bad := []
	for u in sel:
		for c in u.path:
			if not army.walkable(c):
				ok = false
				bad.append(c)
		if u.order != "move":
			ok = false
	check(ok, "right click: every path avoids buildings and water %s" % [bad])
	var t := run(army, 40.0, func(): return sel.all(func(u): return not army.is_moving(u)))
	check(sel.all(func(u): return army.tile_of(u).distance_to(target) <= 3.0),
		"they walk round the wall and arrive (%.1f s)" % t)


func test_no_stacking(main: Node) -> void:
	var army = main.army
	var everyone: Array = army.soldiers()
	army._select(everyone, false)
	army.order_move(everyone, Vector2i(20, 48))
	run(army, 40.0, func(): return everyone.all(func(u): return not army.is_moving(u)))
	var tiles := {}
	var goals := {}
	for u in everyone:
		tiles[army.tile_of(u)] = true
		goals[u.goal] = true
	check(tiles.size() == everyone.size() and goals.size() == everyone.size(),
		"%d units end on %d different tiles" % [everyone.size(), tiles.size()])
	var touching := 0
	for a in tiles:
		for b in tiles:
			if a != b and absi(a.x - b.x) + absi(a.y - b.y) == 1:
				touching += 1
	check(touching == 0, "the group stands loosely: no two side by side (%d)" % (touching / 2))


func test_queued_waypoints(main: Node) -> void:
	var army = main.army
	var u: Dictionary = army.spawn("melee", Vector2i(9, 45))
	army.order_move([u], Vector2i(12, 45))
	army.order_move([u], Vector2i(15, 45), true)
	check(u.waypoints.size() == 1 and u.waypoints[0].tile == Vector2i(15, 45),
		"Shift-style movement appends a saved waypoint")
	run(army, 10.0, func(): return not army.is_moving(u) and u.waypoints.is_empty())
	check(army.tile_of(u).distance_to(Vector2i(15, 45)) <= 1.0 and u.waypoints.is_empty(),
		"the soldier completes the first move, then follows the queued waypoint")
	army.order_move([u], Vector2i(12, 47))
	army.order_move([u], Vector2i(16, 48), true)
	army.order_move([u], Vector2i(14, 48))
	check(u.waypoints.is_empty() and army.tile_of(u) != Vector2i(16, 48),
		"a normal move replaces the current route and clears queued waypoints")


func test_melee_kills(main: Node) -> void:
	var army = main.army
	var melee: Array = army.soldiers().filter(func(u): return u.kind == "melee")
	var foe: Dictionary = army.spawn("burrowling", Vector2i(21, 51))
	var died := []
	army.unit_died.connect(func(u): died.append(u.uid))
	army.order_attack(melee, foe)
	var hp_before: int = foe.hp
	run(army, 3.0, func(): return foe.hp < hp_before)
	check(foe.hp < hp_before, "melee soldiers walk up and hit the enemy")
	var close := true
	for u in melee:   # whoever has just swung (cooldown running) must be next to it
		if u.cooldown > 0.0 and u.pos.distance_to(foe.pos) > float(army.defs.melee.range) * 16 + 1:
			close = false
	check(close, "melee only hits from the next tile (range %s tile)" % army.defs.melee.range)
	run(army, 30.0, func(): return not army.is_alive(foe.uid))
	check(not army.is_alive(foe.uid) and died.has(foe.uid), "the enemy dies at 0 HP")
	run(army, 1.0)
	check(melee.all(func(u): return u.order == "idle"), "the soldiers go back to idle %s" % [melee.map(func(u): return [u.order, u.target, army.get_unit(u.target).get("kind", "")])])


func test_ranged_hits_from_range(main: Node) -> void:
	var army = main.army
	var archers: Array = army.soldiers().filter(func(u): return u.kind == "ranged")
	var a: Dictionary = archers[0]
	var at: Vector2i = army.tile_of(a) + Vector2i(4, 0)
	if not army.walkable(at) or army.claimed_by(at) != 0:
		at = army.free_tiles_near(at, 1)[0]
	var foe: Dictionary = army.spawn("burrowling", at)
	foe.scan = 999.0   # stands still until hit, so the range is easy to see
	for o in army.soldiers():
		if o.uid != a.uid:
			o.scan = 999.0   # the others stay out of it
	var dist_at_shot := -1.0
	var saw_arrow := false
	var hp0: int = foe.hp
	army.order_attack([a], foe)
	for _i in 300:
		army.step(1.0 / 30.0)
		if not army.projectiles.is_empty() and dist_at_shot < 0.0:
			dist_at_shot = a.pos.distance_to(foe.pos) / 16.0
			saw_arrow = true
		if foe.hp < hp0:
			break
	check(saw_arrow, "the archer fires a visible arrow")
	check(dist_at_shot > 2.0 and dist_at_shot <= float(army.defs.ranged.range) + 0.1,
		"from a distance (%.1f tiles, range %s)" % [dist_at_shot, army.defs.ranged.range])
	check(foe.hp == hp0 - int(army.defs.ranged.damage) and army.projectiles.is_empty(),
		"the arrow hits when it arrives (%d -> %d HP)" % [hp0, foe.hp])
	army.kill(foe)


func test_hp_text(main: Node) -> void:
	var army = main.army
	var u: Dictionary = army.soldiers()[0]
	check(army.hp_text(u) == "%d/%d" % [u.hp, u.max_hp], "HP text is cur/max (%s)" % army.hp_text(u))
	u.hp = u.max_hp
	army.damage(u, 3)
	check(army.hp_text(u) == "%d/%d" % [u.max_hp - 3, u.max_hp], "after 3 damage: %s" % army.hp_text(u))
	var whole := true
	for id in army.defs:
		var d: Dictionary = army.defs[id]
		if int(d.hp) < 6 or int(d.hp) > 20 or int(d.damage) != float(d.damage):
			whole = false
	check(whole, "every unit has a small whole-number HP (6-20) and whole damage")
	check(army.text_width("10/10") == 19, "\"10/10\" is 19 px wide in the 3x5 digit font")
	# U5 (Dusk A-select): the bar is on everyone, the "cur/max" digits only on
	# the inspected or selected unit (selected soldiers count as selected).
	var full: Dictionary = army.spawn("melee", army.free_tiles_near(Vector2i(30, 46), 1)[0])
	army.clear_selection()
	army.hover_uid = 0
	army.inspect_uid = 0
	check(not army.shows_hp_text(full), "a healthy, unselected unit shows only its bar")
	full.hp -= 1
	check(not army.shows_hp_text(full), "a hurt unit that is neither inspected nor selected shows only its bar")
	full.hp = full.max_hp
	army._select([full], false)
	check(army.shows_hp_text(full), "a selected unit shows its text")
	army.clear_selection()
	motion(scr(full.pos))
	check(army.hover_uid == full.uid and not army.shows_hp_text(full), "the unit under the mouse keeps its digits off the screen")
	motion(scr(full.pos + Vector2(64, 0)))
	check(army.hover_uid != full.uid and not army.shows_hp_text(full), "and hides it when the mouse leaves")
	army.hover_uid = 0
	army.inspect_uid = full.uid
	check(army.shows_hp_text(full), "the inspected unit shows its text")
	army.inspect_uid = 0
	check(not army.shows_hp_text(full), "and hides it when the inspection clears")
	army.kill(full)
	# Heals 1 HP at a time when out of combat.
	army.time += 100.0
	var hp: int = u.hp
	army.step(float(army.regen_every) + 0.01)
	check(u.hp == hp + 1, "out of combat a soldier heals 1 HP every %ss (%d -> %d)" % [army.regen_every, hp, u.hp])


func test_pause(main: Node) -> void:
	var army = main.army
	army.animate = true
	main.caves.set_process(true)
	main.set_process(true)
	var bid := barracks_id(main)
	main.economy.resources.stock["food"] = 140.0
	main.barracks.enqueue(bid, "melee")
	await frames(3)
	main.open_menu()
	await frames(1)
	var t: float = army.time
	var left: float = main.barracks.queue_of(bid)[0].left
	var cave_state: Array = main.caves.caves.map(func(c): return [c.wave, c.alive.size(), c.delay])
	var poses: Array = army.units.map(func(u): return u.pos)
	await frames(30)
	check(army.time == t and army.units.map(func(u): return u.pos) == poses, "combat and movement freeze while paused")
	check(main.barracks.queue_of(bid)[0].left == left, "training freezes while paused")
	check(main.caves.caves.map(func(c): return [c.wave, c.alive.size(), c.delay]) == cave_state, "waves freeze while paused")
	main.menu.close()
	await frames(5)
	check(army.time > t and main.barracks.queue_of(bid)[0].left < left, "everything runs again after Resume")
