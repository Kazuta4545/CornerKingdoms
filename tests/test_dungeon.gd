extends SceneTree
## Cave dungeons through the real main scene. Run:
##   godot --headless --path . -s res://tests/test_dungeon.gd
## Covers: caves clickable only once cleared, only the selected soldiers go
## down, "Select soldiers first", the town keeps producing and training while
## soldiers are inside, enemy stats from data, the mage's ranged bolt, the door
## blocking the boss room until broken, the telegraphed cleave hitting the arc
## only, reward once per clear (cap, level scaling), harder next level, wipe =
## reset with no reward, leaving next to the cave, Town/Dungeon view (camera,
## minimap, clicks), pause freezing both maps, and the light bands (CPU side;
## the on-screen pixel-block check is tests/light_check.gd, needs a window).

const TILE := 16
var _fails := 0
var _passes := 0
var cam: Camera2D
var data: Dictionary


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


func scr(world: Vector2) -> Vector2:
	return world - Vector2(cam.cam)


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func new_main() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	cam = main.camera
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	return main


## Freeze every dungeon world's own clock: the tests drive them with sim().
func prep(main: Node) -> void:
	for w in main.dungeons.worlds.values():
		w.army.animate = false
		w.set_process(false)


## Run town army + every dungeon for `seconds` in 1/30 s steps.
func sim(main: Node, seconds: float, done: Callable = Callable()) -> float:
	var t := 0.0
	var dt := 1.0 / 30.0
	while t < seconds:
		prep(main)
		main.army.step(dt)
		for w in main.dungeons.worlds.values():
			w.army.step(dt)
			w.tick(dt)
		main.dungeons.tick()
		t += dt
		if done.is_valid() and done.call():
			break
	return t


func town(main: Node) -> void:
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	for id in e.resources.ids:
		e.resources.stock[id] = 140.0
	e.try_place(cat.get_type("keep"), Vector2i(22, 18))
	main.territory.bonus = 99.0
	main.territory._dirty = true
	e.try_place(cat.get_type("house"), Vector2i(19, 17))
	e.try_place(cat.get_type("house"), Vector2i(19, 21))
	e.try_place(cat.get_type("barracks"), Vector2i(26, 18))


func clear_cave(main: Node, id: String) -> Dictionary:
	var c: Dictionary = main.caves.get_cave(id)
	var guard := 0
	while not c.cleared and guard < 20:
		for u in main.army.enemies().filter(func(x): return x.cave == id):
			main.army.kill(u)
		main.caves.tick(10.0)
		guard += 1
	return c


func cave_px(c: Dictionary) -> Vector2:
	return Vector2(c.tile * TILE) + Vector2(TILE, TILE)


## Real mouse click on the cave (camera moved over it first). Entering a
## dungeon is a RIGHT click, so that is the default.
func click_cave(main: Node, c: Dictionary, idx: MouseButton = MOUSE_BUTTON_RIGHT) -> void:
	main.camera.jump_to(cave_px(c))
	await frames(1)
	click(idx, scr(cave_px(c)))
	await frames(2)


## Real touch long press (0.6 s, finger still) on the cave: touch_input.gd
## turns it into a right click.
func long_press_cave(main: Node, c: Dictionary) -> void:
	main.camera.jump_to(cave_px(c))
	await frames(1)
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = scr(cave_px(c))
		e.pressed = pressed
		Input.parse_input_event(e)
		await frames(1)
		if pressed:
			await create_timer(0.6).timeout
	await frames(2)


func select(main: Node, list: Array) -> void:
	main.army._select(list, false)


## Move `u` (already in world `w`) to `tile`, standing idle.
func place(w: Node2D, u: Dictionary, tile: Vector2i) -> void:
	w.army.remove_unit(u)
	w.army.adopt(u, tile)


func enemies_of(w: Node2D, kind: String) -> Array:
	return w.army.enemies().filter(func(u): return u.kind == kind)


## Leave only the units in `keep` (uids) among enemies (boss/door/others gone).
func only_enemies(w: Node2D, keep: Array) -> void:
	for u in w.army.enemies():
		if not keep.has(u.uid):
			w.army.remove_unit(u)


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/dungeons.json"))
	var main := await new_main()
	town(main)
	await test_click_rules(main)
	await test_production_while_inside(main)
	await test_view_toggle(main)
	await test_pause(main)
	test_stats(main)
	test_light(main)
	test_mage(main)
	test_door(main)
	test_cleave(main)
	test_sounds(main)
	test_reward_and_level(main)
	test_wipe(main)
	main.queue_free()
	await frames(2)
	print("dungeon tests: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


# --- Entering / leaving ------------------------------------------------------------

func test_click_rules(main: Node) -> void:
	var c: Dictionary = main.caves.get_cave("hollow")
	var near: Vector2i = c.tile + Vector2i(-2, 5)
	var a: Array = main.army.spawn_party("melee", 3, near)
	var b: Array = main.army.spawn_party("ranged", 3, near + Vector2i(-3, 0))
	check(a.size() == 3 and b.size() == 3, "two parties of 3 near Mossy Hollow")
	# Not cleared yet, left click: the old ground click (clears the selection).
	select(main, a)
	await click_cave(main, c, MOUSE_BUTTON_LEFT)
	check(not c.cleared and main.dungeons.entering.is_empty(), "uncleared cave: left click sends nobody")
	check(main.army.selected_units().is_empty(), "uncleared cave: left click acts like ground (selection cleared, as before)")
	check(not main.toolbar._status.text.contains("Select soldiers"), "uncleared cave: no dungeon message")
	# Not cleared yet, right click: a normal move order towards the cave.
	var a_start := a.map(func(u): return u.goal)
	select(main, a)
	await click_cave(main, c)
	check(main.dungeons.entering.is_empty(), "uncleared cave: right click sends nobody in")
	check(a.all(func(u): return u.order == "move" and u.selected), "uncleared cave: right click = move order, selection kept")
	check(a.map(func(u): return u.goal) != a_start, "...they really got new goals near the cave")
	check(not main.toolbar._status.text.contains("Select soldiers"), "uncleared cave right click: no dungeon message")
	check(main.dungeons.worlds.is_empty(), "no dungeon world exists before any is entered")
	# Put A back where it stood (idle) before the cave enemies notice.
	main.army.clear_selection()
	for i in a.size():
		main.army.remove_unit(a[i])
		main.army.adopt(a[i], a_start[i])
	# Cleared, nothing selected.
	clear_cave(main, "hollow")
	check(c.cleared, "Mossy Hollow cleared")
	main._message_left = 0.0
	await click_cave(main, c)
	check(main.toolbar._status.text == "Select soldiers first", "cleared cave, nothing selected, right click: 'Select soldiers first' (%s)" % main.toolbar._status.text)
	check(main.dungeons.entering.is_empty(), "...and nobody heads in")
	# Cleared, A selected, LEFT click: a plain ground click (selection cleared, nobody goes).
	select(main, a)
	await click_cave(main, c, MOUSE_BUTTON_LEFT)
	check(main.dungeons.entering.is_empty() and main.army.selected_units().is_empty(),
		"cleared cave, left click: nobody heads in, selection cleared like a ground click")
	check(a.all(func(u): return u.order == "idle"), "...and nobody was ordered anywhere")
	# Hover hint over a cleared cave.
	main._message_left = 0.0
	main.set_process(true)
	motion(scr(cave_px(c)))
	await frames(3)
	check(main.toolbar._status.text.contains("right click to send selected"), "hovering a cleared cave shows a right-click hint (%s)" % main.toolbar._status.text)
	motion(scr(cave_px(c) + Vector2(0, 80)))
	await frames(2)
	main.set_process(false)
	# Cleared, party A selected, right click: only A goes, and stays selected.
	var b_goals := b.map(func(u): return u.goal)
	select(main, a)
	await click_cave(main, c)
	check(main.dungeons.entering.size() == 3 and a.all(func(u): return main.dungeons.entering.has(u.uid)),
		"cleared cave + party A selected, right click: exactly A heads in")
	check(main.army.selected_units().size() == 3 and a.all(func(u): return u.selected),
		"...and the selection is not lost")
	await sim(main, 20.0, func(): return main.dungeons.worlds.has("hollow") and main.dungeons.worlds.hollow.soldier_count() == 3)
	var w: Node2D = main.dungeons.worlds.get("hollow")
	check(w != null and w.soldier_count() == 3, "the 3 selected soldiers are in the dungeon")
	check(a.all(func(u): return not main.army.is_alive(u.uid) and w.army.is_alive(u.uid)), "...and out of the town army (same unit ids)")
	check(b.all(func(u): return main.army.is_alive(u.uid)), "party B stayed in the town")
	check(b.map(func(u): return u.goal) == b_goals, "party B didn't move")
	check(main.dungeons.viewing == "hollow", "the first arrival switched the view to the dungeon")
	check(main.economy.soldiers == 6, "population still counts all 6 soldiers (%d)" % main.economy.soldiers)
	check(main.hud.melee_button.text == "3" and main.hud.ranged_button.text == "3", "army buttons still count everyone")
	for u in a:
		check(maxi(absi(w.army.tile_of(u).x - w.stair.x), absi(w.army.tile_of(u).y - w.stair.y)) <= 2
			and w.army.tile_of(u) != w.stair, "soldier %d arrived next to the stair" % u.uid)
	check(w.run_active and w.enemy_count() == 7, "a level-1 run started: 3 skeletons + 3 mages + boss (%d) + the door" % w.enemy_count())
	check(w.army.get_unit(w.door_uid).hp == int(data.units.door.hp), "the door is up")
	# Leaving: one soldier walks onto the stair.
	var leaver: Dictionary = a[0]
	w.army.order_move([leaver], w.stair)
	await sim(main, 6.0, func(): return main.army.is_alive(leaver.uid))
	check(main.army.is_alive(leaver.uid) and not w.army.is_alive(leaver.uid), "a soldier who walks onto the stair comes out")
	var lt: Vector2i = main.army.tile_of(leaver)
	check(Rect2i(c.tile - Vector2i(3, 3), Vector2i(8, 8)).has_point(lt), "...next to the cave (%s, cave %s)" % [lt, c.tile])
	check(main.army.walkable(lt) and leaver.order == "idle", "...on a free town tile, idle")
	check(main.economy.soldiers == 6, "population unchanged by leaving")
	check(w.run_active, "the run goes on while 2 are still inside")
	# Leave order (L) for the rest.
	w.army._select(w.army.soldiers(), false)
	key(KEY_L)
	await frames(2)
	await sim(main, 10.0, func(): return w.soldier_count() == 0)
	check(w.soldier_count() == 0 and a.all(func(u): return main.army.is_alive(u.uid)), "L: the selected soldiers walk out")
	check(not w.run_active and w.enemy_count() == 0, "everyone left before the boss died: the dungeon reset")
	check(w.level == 1, "...and stays level 1 (no reward)")
	check(main.dungeons.viewing == "", "the view went back to the town when the last soldier left")
	check(main.camera.map_size == Vector2i(48 * TILE, 40 * TILE), "town camera limits back")
	# Touch: a long press on the cleared cave sends the selected party too.
	main.army.clear_selection()
	var b_tiles := b.map(func(u): return main.army.tile_of(u))
	select(main, b)
	await long_press_cave(main, c)
	check(main.dungeons.entering.size() == 3 and b.all(func(u): return main.dungeons.entering.has(u.uid)),
		"long press on a cleared cave: the selected party heads in")
	check(b.all(func(u): return u.selected), "...and stays selected after the finger lifts")
	# Call them back (the next tests start with everyone in the town).
	main.dungeons.entering.clear()
	main.army.clear_selection()
	for i in b.size():
		main.army.remove_unit(b[i])
		main.army.adopt(b[i], b_tiles[i])


func test_production_while_inside(main: Node) -> void:
	var c: Dictionary = main.caves.get_cave("hollow")
	var a: Array = main.army.soldiers().slice(0, 3)
	select(main, a)
	await click_cave(main, c)
	await sim(main, 20.0, func(): return main.dungeons.worlds.hollow.soldier_count() == 3)
	var w: Node2D = main.dungeons.worlds.hollow
	check(main.dungeons.viewing == "hollow", "viewing the dungeon")
	# Queue a party and let the real game run a little (economy + barracks tick in main._process).
	var bid: int = main.model.building_at(Vector2i(26, 18))
	check(main.barracks.enqueue(bid, "melee") == "", "a party queued at the Barracks")
	var left_before: float = main.barracks.queue_of(bid)[0].left
	var stock_before: Dictionary = main.economy.resources.stock.duplicate()
	main.set_process(true)
	var t0 := Time.get_ticks_msec()
	await frames(60)
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	main.set_process(false)
	var left_after: float = main.barracks.queue_of(bid)[0].left if not main.barracks.queue_of(bid).is_empty() else 0.0
	check(left_after < left_before, "training kept counting down while the dungeon is viewed (%.2f -> %.2f in %.2f s)" % [left_before, left_after, secs])
	check(main.economy.resources.stock != stock_before, "the stockpile kept changing (production / food upkeep)")
	check(main.economy.eaters() >= 6, "soldiers underground still eat (eaters %d)" % main.economy.eaters())
	# Town soldiers outside keep their AI: one standing near a cave enemy... (town army still steps).
	var outside: Dictionary = main.army.soldiers()[0]
	main.army.order_move([outside], main.army.tile_of(outside) + Vector2i(3, 0))
	await sim(main, 3.0)
	check(outside.order == "idle" and main.army.tile_of(outside) == outside.goal, "a town soldier outside still walks his orders while the dungeon runs")


func test_view_toggle(main: Node) -> void:
	var w: Node2D = main.dungeons.worlds.hollow
	check(main.dungeons.viewing == "hollow" and w.visible and not main.view.visible, "dungeon shown, town hidden")
	check(main.camera.map_size == w.map_size_px(), "camera limits = dungeon size %s" % main.camera.map_size)
	check(main.camera.max_cam() == Vector2i(24 * TILE - 256, 20 * TILE - 208), "dungeon scroll range %s" % main.camera.max_cam())
	check(main.hud.minimap.model == w.model and main.hud.minimap.px_per_tile == 2, "minimap shows the dungeon at 2 px per tile")
	check(main.hud.minimap.custom_minimum_size == Vector2(52, 44), "minimap keeps its size")
	check(main.hud.view_button.is_visible_in_tree() and main.hud.view_button.text == "Town", "HUD button says Town")
	check(main.toolbar.train_open(), "toolbar shows the dungeon buttons")
	check(not main.view.is_processing_unhandled_input() and w.view.is_processing_unhandled_input(), "clicks go to the dungeon view")
	check(main.touch.view == w.view, "touch long-press goes to the dungeon too")
	# Right click in the dungeon orders dungeon soldiers.
	var sold: Array = w.army.soldiers()
	w.army._select(sold, false)
	var target: Vector2i = w.stair + Vector2i(2, 1)
	if not w.army.walkable(target):
		target = w.stair + Vector2i(1, 1)
	click(MOUSE_BUTTON_RIGHT, scr(w.army.center_of(target)))
	await frames(2)
	check(sold.any(func(u): return u.order == "move"), "right click in the dungeon view moves the dungeon soldiers")
	# Building keys do nothing here.
	key(KEY_1)
	await frames(1)
	check(not main.toolbar.has_selection(), "1 picks no building in a dungeon")
	key(KEY_T)
	await frames(2)
	check(main.dungeons.viewing == "" and main.view.visible and not w.visible, "T: back to the town")
	check(main.camera.map_size == Vector2i(48 * TILE, 40 * TILE) and main.hud.minimap.px_per_tile == 1, "town camera + minimap back")
	check(main.hud.view_button.is_visible_in_tree() and main.hud.view_button.text == "Dungeon", "HUD button now says Dungeon (soldiers are inside)")
	check(main.view.is_processing_unhandled_input() and not w.view.is_processing_unhandled_input(), "clicks go to the town again")
	main.hud.view_button.pressed.emit()
	await frames(1)
	check(main.dungeons.viewing == "hollow", "the HUD button switches to the dungeon")
	key(KEY_T)
	await frames(1)


func test_pause(main: Node) -> void:
	var w: Node2D = main.dungeons.worlds.hollow
	var d: Dictionary = w.army.soldiers()[0]
	var t: Dictionary = main.army.soldiers()[0]
	w.army.order_move([d], w.stair + Vector2i(3, 1))
	main.army.order_move([t], main.army.tile_of(t) + Vector2i(0, 3))
	w.army.animate = true
	w.set_process(true)
	main.army.animate = true
	main.set_process(true)
	await frames(5)
	main.open_menu()
	await frames(2)
	var dp: Vector2 = d.pos
	var tp: Vector2 = t.pos
	var stock: Dictionary = main.economy.resources.stock.duplicate()
	var wt: float = w.time
	await frames(30)
	check(paused, "menu open = paused")
	check(d.pos == dp, "pause freezes the dungeon (soldier stays at %s)" % dp)
	check(t.pos == tp, "pause freezes the town army")
	check(main.economy.resources.stock == stock, "pause freezes the economy")
	check(w.time == wt, "pause freezes the torch flicker")
	main.menu.close()
	await frames(10)
	check(d.pos != dp or t.pos != tp, "resume: things move again")
	w.army.animate = false
	w.set_process(false)
	main.army.animate = false
	main.set_process(false)


# --- Fights -------------------------------------------------------------------------

func test_stats(main: Node) -> void:
	var w: Node2D = main.dungeons.worlds.hollow
	if not w.run_active:
		w.start_run()
	for kind in ["skeleton", "skeleton_mage"]:
		var list := enemies_of(w, kind)
		check(not list.is_empty() and list.all(func(u): return u.max_hp == int(data.units[kind].hp) and u.hp == u.max_hp),
			"%s HP from data (%d)" % [kind, int(data.units[kind].hp)])
		check(w.army.def_of(list[0]).damage == data.units[kind].damage and w.army.def_of(list[0]).range == data.units[kind].range,
			"%s damage/range from data" % kind)
	var boss: Dictionary = w.army.get_unit(w.boss_uid)
	check(boss.max_hp == int(data.units.boss.hp) and boss.max_hp >= 60 and boss.max_hp <= 100, "boss HP %d from data (60-100)" % boss.max_hp)
	check(boss.get("body", 0) == 1, "boss is big (claims the 3x3 around it)")
	check(w.army.def_of(boss).windup == data.units.boss.windup, "cleave wind-up from data")
	var door: Dictionary = w.army.get_unit(w.door_uid)
	check(door.max_hp == int(data.units.door.hp) and door.get("static", false), "door HP %d from data, it never moves" % door.max_hp)
	check(w.army.hp_text(boss) == "%d/%d" % [boss.max_hp, boss.max_hp], "HP text 'cur/max' like every unit")
	check(int(data.units.skeleton.hp) >= 8 and int(data.units.skeleton.hp) <= 12, "skeleton HP in 8-12")


func test_light(main: Node) -> void:
	var w: Node2D = main.dungeons.worlds.hollow
	w.tick(0.0)
	var L: Node2D = w.light
	var whole := true
	for l in L.lights:
		if l.x != roundf(l.x) or l.y != roundf(l.y) or l.z != roundf(l.z):
			whole = false
	check(whole and L.lights.size() >= w.torches.size() + w.soldier_count(), "light centres and radii are whole pixels (%d lights)" % L.lights.size())
	var tp: Vector2 = w.torch_light_pos(w.torches[0])
	check(w.light_at(tp) == 3, "torch centre fully lit")
	check(w.light_at(Vector2(1, 1)) == 0, "a far corner is dark")
	var s: Dictionary = w.army.soldiers()[0]
	check(w.light_at(s.pos + Vector2(0, -3)) == 3, "each soldier carries his own light")
	# Only 4 levels, hard steps along a line from a torch.
	var seen := {}
	var runs := 0
	var prev := -1
	for x in range(int(tp.x) - 60, int(tp.x) + 61):
		var lv: int = w.light_at(Vector2(x, tp.y))
		seen[lv] = true
		if lv != prev:
			runs += 1
			prev = lv
	check(seen.size() <= 4, "at most 4 light levels (%d)" % seen.size())
	check(L.LEVEL_ALPHA.size() == 4, "4 darkness values in the shader table")
	# Same pixel = same level, whatever the sub-pixel point.
	var same := true
	for i in 20:
		var p := Vector2(tp.x + 20 + i, tp.y + 7)
		if w.light_at(p) != w.light_at(p + Vector2(0.37, 0.81)):
			same = false
	check(same, "light is constant inside each pixel (no sub-pixel edges)")
	var radii := {}
	for step in 40:
		w.time = step * 0.1
		radii[w.torch_radius(0)] = true
	var base := int(data.torch_radius)
	check(radii.keys().all(func(r): return absi(r - base) <= 1), "torch flicker changes the radius by whole pixels only %s" % [radii.keys()])
	w.time = 0.0


func test_mage(main: Node) -> void:
	var w: Node2D = main.dungeons.worlds.hollow
	w.start_run()
	var mage: Dictionary = enemies_of(w, "skeleton_mage")[0]
	only_enemies(w, [mage.uid, w.door_uid, w.boss_uid])
	place(w, mage, Vector2i(12, 10))
	mage.home = Vector2i(12, 10)
	var sold: Dictionary = w.army.soldiers()[0]
	var others: Array = w.army.soldiers().filter(func(o): return o.uid != sold.uid)
	var spots: Array[Vector2i] = w.army.free_tiles_near(w.stair + Vector2i(2, 0), others.size())
	for i in others.size():
		place(w, others[i], spots[i])
	place(w, sold, Vector2i(16, 10))
	var hp0: int = sold.hp
	var fired := {}
	var on_shot := func(u, t):
		if u.uid == mage.uid and fired.is_empty():
			fired["dist"] = u.pos.distance_to(t.pos)
	w.army.shot.connect(on_shot)
	await_sim(main, 4.0, func(): return not fired.is_empty())
	check(not fired.is_empty(), "the mage shoots")
	check(fired.get("dist", 0.0) >= 3.5 * TILE, "...from range (%.1f tiles)" % (fired.get("dist", 0.0) / TILE))
	var bolts: Array = w.army.projectiles.filter(func(p): return p.sprite == "bolt" and p.from == mage.uid)
	check(bolts.size() == 1, "a visible bolt is in flight")
	check(ResourceLoader.exists("res://assets/sprites/fx/bolt_%d.png" % w.army.dir8(bolts[0].dir)) if not bolts.is_empty() else false, "...with its sprite")
	w.tick(0.0)
	check(w.light.lights.any(func(l): return l.w == 2), "...and its own small light")
	check(sold.hp == hp0, "no damage before the bolt arrives")
	await_sim(main, 3.0, func(): return sold.hp < hp0)
	check(sold.hp == hp0 - int(data.units.skeleton_mage.damage), "the bolt hits for its damage (%d -> %d)" % [hp0, sold.hp])
	w.army.shot.disconnect(on_shot)
	# Too close: the mage backs off.
	place(w, mage, Vector2i(12, 10))
	place(w, sold, Vector2i(13, 10))
	mage.order = "attack"
	mage.target = sold.uid
	mage.cooldown = 1.0
	await_sim(main, 0.6)
	var gd: float = w.army.center_of(mage.goal).distance_to(sold.pos)
	check(gd >= float(data.units.skeleton_mage.min_range) * TILE, "a mage with a soldier next to it steps back (goal %.1f tiles away)" % (gd / TILE))


## sim() without awaiting (it never awaits).
func await_sim(main: Node, seconds: float, done: Callable = Callable()) -> void:
	sim(main, seconds, done)


func test_door(main: Node) -> void:
	var w: Node2D = main.dungeons.worlds.hollow
	w.start_run()
	only_enemies(w, [w.door_uid, w.boss_uid])
	var g: AStarGrid2D = w.army.astar
	check(g.is_point_solid(w.door_tile), "the door tile is solid for path-finding")
	check(g.get_id_path(w.stair, w.boss_tile).is_empty(), "no path from the stair into the boss room while the door stands")
	var sold: Array = w.army.soldiers()
	var outside: Vector2i = w.door_tile + Vector2i(0, -2)
	for i in sold.size():
		place(w, sold[i], outside + Vector2i(i - 1, 0))
	w.army.order_move([sold[0]], w.boss_tile)
	await_sim(main, 4.0)
	check(not w.boss_room.has_point(w.army.tile_of(sold[0])), "a soldier told to walk to the boss stops outside the room")
	var door: Dictionary = w.army.get_unit(w.door_uid)
	w.army._select(sold, false)
	check(w.army.order_at(w.army.center_of(w.door_tile)) == "attack", "right click on the door = attack order")
	check(sold.all(func(u): return u.target == door.uid), "...every selected soldier targets the door")
	var hp0: int = door.hp
	await_sim(main, 3.0)
	check(door.hp < hp0, "soldiers damage the door (%d -> %d)" % [hp0, door.hp])
	check(w.army.shows_hp_text(door), "the hurt door shows 'cur/max'")
	await_sim(main, 30.0, func(): return w.door_open)
	check(w.door_open and not w.army.is_alive(door.uid), "the door breaks at 0 HP")
	var p2: Array = g.get_id_path(w.stair, w.boss_tile)
	check(not g.is_point_solid(w.door_tile) and not p2.is_empty(), "then the boss room is open to path-finding (solid %s, path %d, stair solid %s boss solid %s)" % [g.is_point_solid(w.door_tile), p2.size(), g.is_point_solid(w.stair), g.is_point_solid(w.boss_tile)])
	# Idle soldiers never pick the door by themselves.
	w.start_run()
	only_enemies(w, [w.door_uid])
	for i in sold.size():
		place(w, sold[i], outside + Vector2i(i - 1, 0))
	await_sim(main, 2.0)
	check(sold.all(func(u): return u.order != "attack") and w.army.get_unit(w.door_uid).hp == int(data.units.door.hp),
		"idle soldiers next to the door leave it alone (only a right click attacks it)")


func test_cleave(main: Node) -> void:
	var w: Node2D = main.dungeons.worlds.hollow
	w.start_run()
	var boss: Dictionary = w.army.get_unit(w.boss_uid)
	only_enemies(w, [w.boss_uid, w.door_uid])
	# 4 melee soldiers: 3 in front (east), 1 behind (west), all in the room.
	var sold: Array = w.army.soldiers()
	while sold.size() < 4:
		var extra: Dictionary = w.army.spawn("melee", w.stair + Vector2i(2, 0))
		sold = w.army.soldiers()
	sold = sold.slice(0, 4)
	for u in w.army.soldiers():
		if not sold.has(u):
			place(w, u, w.stair + Vector2i(1, 1))
	var b: Vector2i = w.boss_tile
	var front := [sold[0], sold[1], sold[2]]
	var behind: Dictionary = sold[3]
	place(w, front[0], b + Vector2i(2, 0))
	place(w, front[1], b + Vector2i(2, -1))
	place(w, front[2], b + Vector2i(2, 1))
	place(w, behind, b + Vector2i(-2, 0))
	for u in sold:
		u.hp = u.max_hp
	boss.order = "attack"
	boss.target = front[0].uid
	boss.cooldown = 0.0
	var started := []
	var hits := []
	var on_w := func(u): started.append(u.uid)
	var on_c := func(u, h): hits.append_array(h.map(func(x): return x.uid))
	w.army.windup_started.connect(on_w)
	w.army.cleaved.connect(on_c)
	var hp := sold.map(func(u): return u.hp)
	await_sim(main, 1.0, func(): return not started.is_empty())
	check(started == [boss.uid], "the boss starts a wind-up")
	check(absf(boss.windup - float(data.units.boss.windup)) < 0.05, "wind-up lasts %.1f s" % float(data.units.boss.windup))
	check(sold.map(func(u): return u.hp) == hp, "nobody is hurt yet during the wind-up")
	var warn: Array = w.army.swing_tiles(boss)
	check(front.all(func(u): return warn.has(w.army.tile_of(u))), "the red warning covers the soldiers in front")
	check(not warn.has(w.army.tile_of(behind)), "...but not the one behind the boss")
	check(warn.all(func(t): return w.boss_room.has_point(t)), "the warning stays inside the boss room")
	w.overlay.queue_redraw()
	var pos0: Vector2 = boss.pos
	await_sim(main, float(data.units.boss.windup) + 0.1, func(): return not hits.is_empty())
	check(boss.pos == pos0, "the boss stands still while winding up")
	var dmg := int(data.units.boss.damage)
	check(front.all(func(u): return hits.has(u.uid)), "the cleave hits every soldier in the arc (%d hit)" % hits.size())
	check(front.all(func(u): return u.hp <= u.max_hp - dmg), "...each loses at least %d HP" % dmg)
	check(not hits.has(behind.uid), "the soldier behind the boss is not hit by the cleave")
	check(dmg >= 4, "it's a big hit (%d)" % dmg)
	w.army.windup_started.disconnect(on_w)
	w.army.cleaved.disconnect(on_c)
	for u in w.army.soldiers():
		u.hp = u.max_hp


func test_reward_and_level(main: Node) -> void:
	var w: Node2D = main.dungeons.worlds.hollow
	var e: Economy = main.economy
	w.level = 1
	w.start_run()
	var lvl1_hp := enemies_of(w, "skeleton").map(func(u): return u.max_hp)
	var lvl1_count: int = w.enemy_count()
	var reward1: Dictionary = w.reward_for(1)
	check(reward1.keys().all(func(k): return int(reward1[k]) == int(data.dungeons[0].reward[k])) and reward1.size() == data.dungeons[0].reward.size(), "level-1 reward from data %s" % reward1)
	e.resources.stock["gold"] = 0.0
	e.resources.stock["stone"] = 0.0
	var paid_signals := []
	var on_clear := func(_d, paid, _r): paid_signals.append(paid)
	w.run_cleared.connect(on_clear)
	main._message_left = 0.0
	w.army.kill(w.army.get_unit(w.boss_uid))
	check(paid_signals.size() == 1, "boss dead: cleared once")
	check(int(e.resources.stock.gold) == int(reward1.gold) and int(e.resources.stock.stone) == int(reward1.stone), "reward paid into the stock (%s)" % e.stock_text())
	check(main.toolbar._status.text.begins_with("Hollow Crypt cleared! +") and not main.toolbar._status.text.contains("store full"),
		"status: %s" % main.toolbar._status.text)
	check(w.level == 2, "level went up to 2")
	await_sim(main, 2.0)
	check(paid_signals.size() == 1 and int(e.resources.stock.gold) == int(reward1.gold), "paid only once")
	# Everyone leaves -> next run is level 2.
	for u in w.army.soldiers():
		w.leave(u)
	check(not w.run_active and w.enemy_count() == 0, "left after the clear: dungeon resets for the next run")
	var c: Dictionary = main.caves.get_cave("hollow")
	var party: Array = main.army.soldiers().slice(0, 3)
	select(main, party)
	await_click_cave(main, c)
	await_sim(main, 20.0, func(): return w.soldier_count() == party.size())
	check(w.run_active and w.level == 2, "entered again at level 2")
	var lvl2_hp := enemies_of(w, "skeleton").map(func(u): return u.max_hp)
	check(lvl2_hp.min() > lvl1_hp.min(), "skeletons are tougher (%d -> %d HP)" % [lvl1_hp.min(), lvl2_hp.min()])
	check(w.enemy_count() == lvl1_count + 1, "one more enemy (%d -> %d)" % [lvl1_count, w.enemy_count()])
	check(w.army.get_unit(w.boss_uid).max_hp > int(data.units.boss.hp), "the boss is tougher")
	check(w.army.def_of(w.army.get_unit(w.boss_uid)).damage >= int(data.units.boss.damage), "the boss hits at least as hard")
	var reward2: Dictionary = w.reward_for()
	check(int(reward2.gold) > int(reward1.gold), "bigger reward at level 2 (%s)" % reward2)
	# Cap: only room for 5 gold.
	var cap := e.storage_capacity()
	e.resources.stock["gold"] = cap - 5.0
	main._message_left = 0.0
	w.army.kill(w.army.get_unit(w.boss_uid))
	check(int(paid_signals[-1].gold) == 5 and int(e.resources.stock.gold) == int(cap), "the reward stops at the storage cap (paid %d gold)" % int(paid_signals[-1].gold))
	check(main.toolbar._status.text.contains("store full"), "status says (store full): %s" % main.toolbar._status.text)
	check(w.level == 3, "level 3 next")
	w.run_cleared.disconnect(on_clear)


## click_cave without awaiting the extra frames inside a sync test.
func await_click_cave(main: Node, c: Dictionary) -> void:
	main.dungeons.on_cave_click(c.tile)


func test_wipe(main: Node) -> void:
	var w: Node2D = main.dungeons.worlds.hollow
	if w.soldier_count() == 0:
		return
	for u in w.army.soldiers():
		w.leave(u)
	var c: Dictionary = main.caves.get_cave("hollow")
	var party: Array = main.army.soldiers().slice(0, 3)
	select(main, party)
	await_click_cave(main, c)
	await_sim(main, 20.0, func(): return w.soldier_count() == party.size())
	var lvl: int = w.level
	var stock: Dictionary = main.economy.resources.stock.duplicate()
	var pop_before: int = main.economy.soldiers
	main._message_left = 0.0
	for u in w.army.soldiers():
		w.army.kill(u)
	check(not w.run_active and w.enemy_count() == 0, "everyone died: the run failed and the dungeon reset")
	check(w.level == lvl, "no level gained")
	check(main.economy.resources.stock.gold == stock.gold and main.economy.resources.stock.stone == stock.stone, "no reward paid")
	check(main.economy.soldiers == pop_before - party.size(), "dead soldiers free their population (%d -> %d)" % [pop_before, main.economy.soldiers])
	check(main.toolbar._status.text.contains("Party lost"), "status: %s" % main.toolbar._status.text)
	check(main.dungeons.viewing == "", "back to the town view")


func test_sounds(main: Node) -> void:
	const SfxScript := preload("res://scripts/sfx.gd")
	var sfx: Node = main.sfx
	for k in SfxScript.EXTRA_SOUNDS:
		check(sfx.streams.get(k) is AudioStreamWAV, "%s.wav loads" % k)
	check(SfxScript.SOUNDS.size() == 17, "the town list still has its 17 sounds")
	var w: Node2D = main.dungeons.worlds.hollow
	w.start_run()
	main.dungeons.show_view("hollow")
	check(w.viewed and not w.impacts.muted and main.impacts.muted, "viewing the dungeon: its sounds on, the town's combat sounds off")
	sfx.clear_log()
	var sk: Dictionary = enemies_of(w, "skeleton")[0]
	main.camera.jump_to(sk.pos)
	w.army.kill(sk)
	check(sfx.count("bone_rattle") == 1, "a skeleton falls apart: bone_rattle")
	var mage: Dictionary = enemies_of(w, "skeleton_mage")[0]
	var s: Dictionary = w.army.soldiers()[0]
	main.camera.jump_to(mage.pos)
	w.army._attack(mage, s)
	check(sfx.count("bolt_cast") == 1 and sfx.count("arrow_fire") == 0, "a mage casts: bolt_cast (not the bow sound)")
	var door: Dictionary = w.army.get_unit(w.door_uid)
	main.camera.jump_to(door.pos)
	w.army.damage(door, 1, s)
	w.army.struck.emit(door, s, false, Vector2.UP)
	check(sfx.count("door_hit") >= 1, "hitting the door: door_hit")
	w.army.kill(door)
	check(sfx.count("door_break") == 1, "the door breaks: door_break")
	var boss: Dictionary = w.army.get_unit(w.boss_uid)
	main.camera.jump_to(boss.pos)
	w.army._attack(boss, s)
	check(sfx.count("cleave_windup") == 1, "the boss winds up: cleave_windup")
	w.army.step(1.0)
	check(sfx.count("cleave") == 1, "the swing lands: cleave")
	sfx.clear_log()
	main.dungeons.show_view("")
	w.army.kill(enemies_of(w, "skeleton")[0])
	check(sfx.count("bone_rattle") == 0, "town on screen: no dungeon combat sounds")
	for u in w.army.soldiers():
		u.hp = u.max_hp
