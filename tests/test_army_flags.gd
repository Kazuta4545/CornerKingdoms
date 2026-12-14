extends "res://tests/test_base.gd"
## The world flag, driven by real mouse events: clicking a military building
## arms its roof flag, a second click-and-drag pulls it (its orders paid for and
## queued at that building), the flag fills as they train, clicking it selects
## it and right click orders the whole army - and no click or drag anywhere
## selects a single soldier. The old ring gesture is gone: dragging a placed
## flag no longer sizes it, and dropping it on its own military building
## disbands it.
##   godot --headless --path . -s res://tests/test_army_flags.gd

const PATH := "user://test_army_flags.cfg"
const Village := preload("res://scripts/village.gd")

var main: Node
var a: Armies


func _initialize() -> void:
	SettingsStore.default_path = PATH
	Village.forced = 0
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	a = main.armies
	main.toolbar.deselect()   # no building tool in hand: a press is the flag's
	for r in main.economy.resources.ids:
		main.economy.resources.caps[r] = 1.0e9
		main.economy.resources.stock[r] = 5000.0
	main.economy.base_population = 200
	main.army.queue_max = 60
	await _tests()
	main.queue_free()
	finish("army flag tests")


func drag(from: Vector2, to: Vector2) -> void:
	motion(from)
	button(MOUSE_BUTTON_LEFT, from, true)
	motion(from + (to - from) * 0.5)
	motion(to)
	button(MOUSE_BUTTON_LEFT, to, false)


## A clear block of `size` tiles for the Barracks, near the middle of the view
## (so every click below is at a position on the 256 x 256 window).
func find_spot(size: Vector2i) -> Vector2i:
	var b: Rect2i = main.model.bounds
	var mid := Vector2i(main.camera.cam / 16.0)
	for y in range(maxi(b.position.y + 1, mid.y - 6), mini(b.end.y - 6, mid.y + 12)):
		for x in range(maxi(b.position.x + 1, mid.x - 6), mini(b.end.x - 6, mid.x + 12)):
			var ok := true
			for dy in size.y:
				for dx in size.x:
					var c := Vector2i(x + dx, y + dy)
					if not main.model.is_free(c) or not main.army.walkable(c):
						ok = false
						break
				if not ok:
					break
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## The gesture: arm with the first click, grab and drag with the second.
func pull_to(bar_px: Vector2, bid: int, target: Vector2i) -> Dictionary:
	var before: int = a.flags.size()
	click(MOUSE_BUTTON_LEFT, scr(bar_px))
	check(main.view.armed_building == bid, "a first click arms the building")
	drag(scr(bar_px), tile(target.x, target.y))
	return a.flags[before] if a.flags.size() > before else {}


func _tests() -> void:
	# Somewhere to stand: 6 Shieldmen and 4 Archers, free (a pull drafts nobody).
	var b: Rect2i = main.model.bounds
	var mid := Vector2i(main.camera.cam / 16.0)
	var tiles: Array = main.army.free_tiles_near(mid + Vector2i(-6, 4), 10, [], null, 900, true)
	var melee: Array = []
	var ranged: Array = []
	for i in tiles.size():
		if i < 6:
			melee.append(main.army.spawn("melee", tiles[i]))
		else:
			ranged.append(main.army.spawn("ranged", tiles[i]))
	check(a.free_count("melee") == 6 and a.free_count("ranged") == 4, "10 free soldiers ready (%d / %d)" % [a.free_count("melee"), a.free_count("ranged")])

	# A Barracks to pull a flag from.
	var size: Vector2i = main.catalog.get_type("barracks").size
	var spot := find_spot(size)
	check(spot != Vector2i(-1, -1), "a clear block for the Barracks")
	main.model.place("barracks", spot, size)
	var bid: int = main.model.building_at(spot)
	var bar_px: Vector2 = (Vector2(spot) + Vector2(size) / 2.0) * 16.0
	check(main.catalog.get_type("barracks").has("trains"), "the Barracks is the building that makes armies")

	# The caps: eight armies of ten, and one drag is never more than one army.
	check(Armies.MAX_ARMIES == 8 and Armies.MAX_ARMY == 10,
		"eight armies of ten (%d x %d)" % [Armies.MAX_ARMIES, Armies.MAX_ARMY])
	check(Barracks.PULL_MAX == Armies.MAX_ARMY,
		"a roof-flag drag queues one army's worth, not more (%d)" % Barracks.PULL_MAX)

	# 1. Click, click, drag: one empty flag with its orders paid for.
	var drop := spot + Vector2i(size.x + 2, 0)
	var dist := bar_px.distance_to(Vector2(drop.x * 16 + 8, drop.y * 16 + 8))
	var asked: int = a.size_for_distance(dist)
	# One pull holds at most Barracks.PULL_MAX orders, however far the drag went.
	var want: int = mini(asked, mini(Barracks.PULL_MAX, Armies.MAX_ARMY))
	check(asked > want, "a long drag asks for %d, one pull holds at most %d (%d)" % [asked, want, Barracks.PULL_MAX])
	var food0 := float(main.economy.resources.stock["food"])
	var f: Dictionary = pull_to(bar_px, bid, drop)
	check(not f.is_empty(), "dragging off the Barracks made a flag (%d)" % a.flags.size())
	if f.is_empty():
		return
	var id := int(f.id)
	check(str(f.kind) == "melee", "a Barracks pull is Shieldmen (%s)" % f.kind)
	check(a.count_of(id) == 0, "it starts empty (%d soldiers)" % a.count_of(id))
	check(a.pending_of(id) == want, "%d on order (%d)" % [a.pending_of(id), want])
	check(main.barracks.queue_of(bid).size() == want, "the Barracks queued them all (%d)" % main.barracks.queue_of(bid).size())
	check(main.barracks.queue_of(bid).all(func(item): return int(item.get("army", 0)) == id),
		"every order belongs to the flag")
	check(is_equal_approx(float(main.economy.resources.stock["food"]), food0 - 7.0 * want),
		"the men were paid for at once (%dF)" % int(food0 - float(main.economy.resources.stock["food"])))
	check(a.selected_id == id, "the new flag is selected")

	# 2. The count rises as they train; dragging a placed flag no longer sizes it.
	for i in 3:
		main.barracks.tick(4.0)
	await frames(2)
	check(a.count_of(id) == 3 and a.pending_of(id) == want - 3,
		"three came out: 3 up, %d pending" % a.pending_of(id))
	check(main.army.selected_units().size() == 3, "and a selected flag's new soldiers are selected too")
	var centre: Vector2 = a.center_of(f.tile)
	drag(scr(centre), scr(centre + Vector2(a.ring_radius(4) + 2, 0)))
	check(a.count_of(id) == 3 and not a.flag_of(id).is_empty(),
		"dragging a placed flag on open ground no longer sizes or disbands it")
	check(a.pending_of(id) == want - 3, "nor touches its orders (%d)" % a.pending_of(id))

	# 3. Dropped on its own Barracks it disbands and cancels its orders.
	drag(scr(centre), scr(bar_px))
	check(a.flags.is_empty(), "dragging the flag onto its Barracks disbands it (%d flags)" % a.flags.size())
	check(main.barracks.queue_of(bid).is_empty(), "and its queued orders are cancelled")

	# 4. Make one with the drag again, then select it by clicking the flag.
	var f2: Dictionary = pull_to(bar_px, bid, drop + Vector2i(0, 2))
	check(not f2.is_empty(), "a second pull made a flag")
	if f2.is_empty():
		return
	for i in 3:
		main.barracks.tick(4.0)
	await frames(2)
	var id2 := int(f2.id)
	a.clear_selection()
	check(a.selected_id == 0 and main.army.selected_units().is_empty(), "nothing selected")
	click(MOUSE_BUTTON_LEFT, scr(a.center_of(f2.tile)))
	check(a.selected_id == id2, "a click on the world flag selects the army")
	check(main.army.selected_units().size() == 3, "its 3 trained soldiers are selected")

	# 4b. A SECOND click on that flag brings the camera to it, as the corner flag does.
	a.clear_selection()
	var flag_world: Vector2 = a.center_of(f2.tile)
	var half: Vector2 = main.camera.visible_world() / 2.0
	main.camera.set_cam(Vector2i((flag_world - half - Vector2(70, 30)).round()))
	var moved_from: Vector2i = main.camera.cam
	click(MOUSE_BUTTON_LEFT, scr(flag_world))
	check(a.selected_id == id2, "the first click selects the flag's army again")
	check(main.camera.cam == moved_from, "and leaves the camera where it was")
	click(MOUSE_BUTTON_LEFT, scr(flag_world))
	main.camera.ease_tick(1.0)   # D3: "go to army" eases over 0.25 s; let it land
	var off: Vector2 = flag_world - (Vector2(main.camera.cam) + half)
	check(main.camera.cam != moved_from, "the second click moves the camera (%s -> %s)" % [moved_from, main.camera.cam])
	check(off.length() <= 1.0, "and centres it on the flag (off by %.2f px)" % off.length())
	main.camera.set_cam(moved_from)   # the rest of the suite clicks in the old view

	# 5. Clicking a soldier does nothing special; nor does dragging a box.
	var soldier: Dictionary = main.army.soldiers().filter(func(u): return int(u.get("army", 0)) == 0)[0]
	click(MOUSE_BUTTON_LEFT, scr(soldier.pos))
	check(main.army.selected_units().is_empty(), "clicking a free soldier selects nothing (%d selected)" % main.army.selected_units().size())
	check(a.selected_id == 0, "and no army is selected")
	var p1: Vector2 = main.army.soldiers()[0].pos
	drag(scr(p1 - Vector2(20, 20)), scr(p1 + Vector2(40, 40)))
	check(main.army.selected_units().is_empty(), "dragging a box over soldiers selects nothing (%d)" % main.army.selected_units().size())

	# 6. Orders go to the whole army, not to one soldier.
	a.select(id2)
	var target := spot + Vector2i(size.x + 6, 4)
	var before_orders: int = main.army.soldiers().filter(func(u): return u.order == "move").size()
	click(MOUSE_BUTTON_RIGHT, tile(target.x, target.y))
	var moving: int = a.soldiers_of(id2).filter(func(u): return not u.path.is_empty() or u.order == "move").size()
	check(moving == a.count_of(id2), "every soldier of the army took the move order (%d of %d)" % [moving, a.count_of(id2)])
	check(main.army.soldiers().filter(func(u): return u.order == "move").size() == before_orders + a.count_of(id2), "no free soldier was ordered")

	# 7. Q / E cycle the armies of a kind.
	pull_to(bar_px, bid, drop + Vector2i(0, 4))
	check(a.flags.size() == 2, "a second army exists (%d)" % a.flags.size())
	var first: int = a.cycle("melee")
	var second: int = a.cycle("melee")
	check(first != 0 and second != 0 and first != second, "Q/E step through Shieldman armies (%d then %d)" % [first, second])
	check(a.cycle("ranged") == 0, "with no Archer army, E selects none")

	# 7b. Eight corner flags under the minimap: all inside the screen, none
	# overlapping, each the same 40 x 14 px button it always was, one colour
	# each, and each still selects its army.
	var grid: Array[Vector2i] = main.army.free_tiles_near(Vector2i(main.camera.cam / 16.0), 12, [], null, 900, true)
	for t in grid:
		if a.flags.size() >= a.max_armies:
			break
		a.create_pending("melee", t, 1)
	await frames(3)
	var eight: Array = main.hud.flag_buttons.filter(func(e): return e.button.visible)
	check(eight.size() == 8, "eight corner flags under the minimap (%d)" % eight.size())
	var screen := Rect2(Vector2.ZERO, Vector2(256, 256))
	var inside := 0
	var smallest := Vector2(1.0e9, 1.0e9)
	var clashes := 0
	for i in eight.size():
		var r: Rect2 = eight[i].button.get_global_rect()
		if screen.encloses(r):
			inside += 1
		smallest = Vector2(minf(smallest.x, r.size.x), minf(smallest.y, r.size.y))
		for j in range(i + 1, eight.size()):
			if r.intersects(eight[j].button.get_global_rect()):
				clashes += 1
	check(inside == 8, "every corner flag lies fully inside the 256 x 256 screen (%d of 8)" % inside)
	check(clashes == 0, "no two corner flags overlap (%d pairs)" % clashes)
	check(smallest.x >= 40.0 and smallest.y >= 14.0,
		"each tap area is at least today's 40 x 14 game px (%s)" % smallest)
	var colours := {}
	for fl in a.flags:
		colours[str(fl.colour)] = int(colours.get(str(fl.colour), 0)) + 1
	check(colours.size() == a.flags.size(), "the eight armies have eight different colours (%d)" % colours.size())
	a.clear_selection()
	click(MOUSE_BUTTON_LEFT, eight[7].button.get_global_rect().get_center())
	check(a.selected_id == int(eight[7].id), "the eighth corner flag selects its army too")
	# Q / E reach all eight, not just the first four.
	var visited := {}
	var back := 0
	for i in 8:
		back = a.cycle("melee")
		visited[back] = true
	check(visited.size() == 8, "Q cycles through all eight Shieldman armies (%d)" % visited.size())
	check(back != 0 and a.selected_id == back, "and wraps round to a real, selected army (%d)" % back)

	# 8. Its flag and corner icon work in the dungeon view too.
	var id3: int = a.cycle("melee")
	a.resize(id3, 2)
	var w: Node2D = main.dungeons.world("hollow")
	for u in a.units_in(main.army, id3):
		main.army.remove_unit(u)
		w.enter(u)
	main.dungeons.show_view("hollow")
	await frames(1)
	var shown2: Array = main.hud.flag_buttons.filter(func(e): return e.button.visible)
	check(shown2.size() == 1 and shown2[0].button.text == "2",
		"the dungeon's corner shows its flag with its count (%d buttons, %s)" % [shown2.size(), shown2[0].button.text if shown2.size() > 0 else "-"])
	check(w.flags != null and w.flags.source == w.army, "the dungeon draws its own world flag")
	a.clear_selection()
	click(MOUSE_BUTTON_LEFT, shown2[0].button.get_global_rect().get_center())
	check(a.selected_id == id3 and w.army.selected_units().size() == 2,
		"the corner flag selects the army down in the dungeon")
	a.clear_selection()
	var mine: Array = a.units_in(w.army, id3)
	click(MOUSE_BUTTON_LEFT, scr(mine[0].pos + Vector2(0, 60)))
	check(w.army.selected_units().is_empty(), "clicking the dungeon floor (not the flag) selects nothing")
	w.army.clear_selection()
	main.dungeons.show_view("")
