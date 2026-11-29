extends SceneTree
## Barracks training, population, selection, orders, path-finding, spacing,
## combat and HP text, through the real main scene. Run:
##   godot --headless --path . -s res://tests/test_army.gd

var _fails := 0
var _passes := 0
var cam: Camera2D


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", label)


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)


func button(idx: MouseButton, p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.position = p
	e.global_position = p
	e.pressed = pressed
	root.push_input(e)


func click(idx: MouseButton, p: Vector2) -> void:
	motion(p)
	button(idx, p, true)
	button(idx, p, false)


func key(k: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.pressed = pressed
		root.push_input(e)


## Window position of a world point / tile with the camera where it is.
func scr(world: Vector2) -> Vector2:
	return world - Vector2(cam.cam)


func tile(x: int, y: int) -> Vector2:
	return scr(Vector2(x * 16 + 8, y * 16 + 8))


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func new_main() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	cam = main.camera
	return main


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
	check(e.try_place(cat.get_type("keep"), Vector2i(22, 18)) == "", "Keep")
	for id in e.resources.ids:
		e.resources.stock[id] = 140.0
	check(e.try_place(cat.get_type("house"), Vector2i(19, 17)) == "", "House")
	check(e.try_place(cat.get_type("barracks"), Vector2i(26, 18)) == "", "Barracks (30W 10S)")
	cam.set_cam(Vector2i(256, 216))
	await test_train_party(main)
	await test_population(main)
	await test_queue(main)
	await test_select_click_and_box(main)
	await test_army_buttons(main)
	await test_move_paths_around(main)
	await test_no_stacking(main)
	await test_melee_kills(main)
	await test_ranged_hits_from_range(main)
	await test_hp_text(main)
	await test_pause(main)
	print("army tests: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func barracks_id(main: Node) -> int:
	return main.model.building_at(Vector2i(26, 18))


func test_train_party(main: Node) -> void:
	var e: Economy = main.economy
	var army = main.army
	var bid := barracks_id(main)
	click(MOUSE_BUTTON_LEFT, tile(27, 19))
	check(main.toolbar.train_open() and main.open_barracks == bid, "clicking the Barracks shows its train row")
	check(main.toolbar.train_buttons().size() == 2, "two train buttons: Melee party, Ranged party")
	await frames(1)   # let the new row lay out before clicking it
	var before := e.resources.snapshot()
	var pop := e.pop_used()
	click(MOUSE_BUTTON_LEFT, main.toolbar.train_buttons()[0].get_global_rect().get_center())
	var p: Dictionary = army.party_def("melee")
	check(main.barracks.queue_of(bid).size() == 1, "clicking Train queues a Melee party")
	check(e.resources.get_amount("food") == before.food - p.cost.food and
		e.resources.get_amount("wood") == before.wood - p.cost.wood, "its cost (%s) is paid at once" % e.amounts_text(p.cost))
	check(e.pop_used() == pop + 3, "3 population held while it trains (%d -> %d)" % [pop, e.pop_used()])
	main.barracks.tick(float(p.train_seconds) - 0.5)
	check(army.soldier_count() == 0, "not ready before %ds" % int(p.train_seconds))
	main.barracks.tick(0.6)
	var s: Array = army.soldiers()
	check(s.size() == 3 and s.all(func(u): return u.kind == "melee"), "after %ds: a party of 3 Melee soldiers" % int(p.train_seconds))
	check(s[0].party != 0 and s.all(func(u): return u.party == s[0].party), "the three share one party")
	check(e.soldiers == 3 and e.reserved == 0 and e.pop_used() == pop + 3, "they now count as population (soldiers 3)")
	var tiles := {}
	for u in s:
		tiles[army.tile_of(u)] = true
	check(tiles.size() == 3, "they appear on 3 different tiles")
	check(is_equal_approx(e.upkeep_rates().food, 0.05 * e.eaters()) and e.eaters() == e.workers_used() + 3,
		"soldiers eat Food like workers (%.2f/s)" % e.upkeep_rates().food)
	key(KEY_ESCAPE)
	check(not main.toolbar.train_open(), "Esc closes the train row")


func test_population(main: Node) -> void:
	var e: Economy = main.economy
	var army = main.army
	var bid := barracks_id(main)
	# Keep 2 + House 4 = 6; 3 soldiers -> only one more party fits.
	check(e.population_capacity() == 6, "capacity 6 (Keep 2 + House 4)")
	check(main.barracks.enqueue(bid, "ranged") == "", "a Ranged party fits (pop 6/6 with it)")
	check(main.barracks.can_train(bid, "melee").begins_with("Need a House"), "the next one needs a House (%s)" %
		main.barracks.can_train(bid, "melee"))
	main.barracks.tick(20.0)
	check(army.soldiers().filter(func(u): return u.kind == "ranged").size() == 3, "Ranged party ready")
	var victim: Dictionary = army.soldiers()[0]
	army.damage(victim, 999)
	check(not army.is_alive(victim.uid) and e.soldiers == 5 and e.pop_used() == 5, "a dead soldier frees his place (pop %d)" % e.pop_used())
	check(main.hud.melee_button.text == "2" and main.hud.ranged_button.text == "3", "army buttons count the living (%s / %s)" %
		[main.hud.melee_button.text, main.hud.ranged_button.text])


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
	check(e.try_place(main.catalog.get_type("barracks"), Vector2i(19, 21)) == "", "second Barracks")
	var b2: int = main.model.building_at(Vector2i(19, 21))
	wood = e.resources.get_amount("wood")
	check(main.barracks.enqueue(b2, "ranged") == "", "queue at the second Barracks")
	var wood_after := e.resources.get_amount("wood")
	e.try_remove(Vector2i(19, 21))
	check(e.reserved == reserved and e.resources.get_amount("wood") >= wood_after + 25,
		"demolishing it refunds its queue and frees the held population")
	main.barracks.queues.clear()
	e.reserved = 0


func test_select_click_and_box(main: Node) -> void:
	var army = main.army
	var melee: Array = army.soldiers().filter(func(u): return u.kind == "melee")
	main._message_left = 0.0   # main's frame timer is off in this test
	click(MOUSE_BUTTON_LEFT, scr(melee[0].pos))
	var sel: Array = army.selected_units()
	check(sel.size() == melee.size() and sel.all(func(u): return u.party == melee[0].party),
		"clicking a soldier selects his party (%d)" % sel.size())
	await frames(1)
	check(main.toolbar._status.text.begins_with("%d selected" % sel.size()), "status shows the selection")
	click(MOUSE_BUTTON_LEFT, tile(25, 25))
	check(army.selected_units().is_empty(), "clicking empty ground clears it")
	# Box around everyone.
	var all: Array = army.soldiers()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for u in all:
		lo = lo.min(u.pos)
		hi = hi.max(u.pos)
	button(MOUSE_BUTTON_LEFT, scr(lo - Vector2(6, 6)), true)
	motion(scr((lo + hi) / 2.0))
	check(army.box_rect.size != Vector2.ZERO, "dragging shows a selection box")
	motion(scr(hi + Vector2(6, 6)))
	button(MOUSE_BUTTON_LEFT, scr(hi + Vector2(6, 6)), false)
	check(army.selected_units().size() == all.size() and army.box_rect.size == Vector2.ZERO,
		"a box selects every soldier inside it (%d/%d)" % [army.selected_units().size(), all.size()])


func test_army_buttons(main: Node) -> void:
	var army = main.army
	army.clear_selection()
	key(KEY_Q)
	var sel: Array = army.selected_units()
	check(sel.size() == 2 and sel.all(func(u): return u.kind == "melee"), "Q selects every Melee soldier")
	key(KEY_E)
	sel = army.selected_units()
	check(sel.size() == 3 and sel.all(func(u): return u.kind == "ranged"), "E selects every Ranged soldier")
	click(MOUSE_BUTTON_LEFT, main.hud.melee_button.get_global_rect().get_center())
	check(army.selected_units().all(func(u): return u.kind == "melee") and army.selected_units().size() == 2,
		"the Melee Army button does the same")
	check(main.model.occupied_count() == 9 + 4 + 4, "clicking army buttons builds nothing")
	click(MOUSE_BUTTON_LEFT, main.hud.ranged_button.get_global_rect().get_center())
	check(army.selected_units().all(func(u): return u.kind == "ranged") and army.selected_units().size() == 3,
		"the Ranged Army button selects archers")


func test_move_paths_around(main: Node) -> void:
	var army = main.army
	var e: Economy = main.economy
	e.base_population = 30
	# A wall of Storehouses between the archers and the target.
	for y in range(20, 27):
		e.try_place(main.catalog.get_type("storehouse"), Vector2i(25, y))
	var sel: Array = army.selected_units()
	var target := Vector2i(13, 23)   # far side of the lake at x 11-16, y 17-21
	click(MOUSE_BUTTON_RIGHT, tile(29, 25))   # first a short move to the east of the wall
	run(army, 8.0)
	cam.set_cam(Vector2i(100, 200))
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
		"they walk round the wall and the lake and arrive (%.1f s)" % t)


func test_no_stacking(main: Node) -> void:
	var army = main.army
	var everyone: Array = army.soldiers()
	army._select(everyone, false)
	army.order_move(everyone, Vector2i(20, 28))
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


func test_melee_kills(main: Node) -> void:
	var army = main.army
	var melee: Array = army.soldiers().filter(func(u): return u.kind == "melee")
	var foe: Dictionary = army.spawn("burrowling", Vector2i(21, 31))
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
		if int(d.hp) < 6 or int(d.hp) > 15 or int(d.damage) != float(d.damage):
			whole = false
	check(whole, "every unit has a small whole-number HP (6-15) and whole damage")
	check(army.text_width("10/10") == 19, "\"10/10\" is 19 px wide in the 3x5 digit font")
	# Text only on selected, hovered or hurt units; the bar is on everyone.
	var full: Dictionary = army.spawn("melee", army.free_tiles_near(Vector2i(30, 26), 1)[0])
	army.clear_selection()
	army.hover_uid = 0
	check(not army.shows_hp_text(full), "a healthy, unselected unit shows only its bar")
	full.hp -= 1
	check(army.shows_hp_text(full), "a hurt unit shows \"%s\"" % army.hp_text(full))
	full.hp = full.max_hp
	army._select([full], false)
	check(army.shows_hp_text(full), "a selected unit shows its text")
	army.clear_selection()
	motion(scr(full.pos))
	check(army.hover_uid == full.uid and army.shows_hp_text(full), "the unit under the mouse shows its text")
	motion(scr(full.pos + Vector2(64, 0)))
	check(army.hover_uid != full.uid and not army.shows_hp_text(full), "and hides it when the mouse leaves")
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
